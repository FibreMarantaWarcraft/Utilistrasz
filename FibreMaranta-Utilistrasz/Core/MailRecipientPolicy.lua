-- Scope persisted mail identities to a verified delivery environment.
local policy = {}
Utilistrasz.mailRecipientPolicy = policy

local function isReadable(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, secret = pcall(issecretvalue, value)
    return ok and not secret
end

local function read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and isReadable(value) then return value end
end

function policy:GetForeverScope()
    local rules = Enum and Enum.GameRule
    local active = C_GameRules and C_GameRules.IsGameRuleActive
    if not rules or type(active) ~= "function" then return nil end
    if type(rules.HardcoreRuleset) ~= "number" or type(rules.RPRuleset) ~= "number"
        or type(rules.PvPRuleset) ~= "number" then return nil end
    local hardcore = read(active, rules.HardcoreRuleset)
    local rp = read(active, rules.RPRuleset)
    local pvp = read(active, rules.PvPRuleset)
    if type(hardcore) ~= "boolean" or type(rp) ~= "boolean" or type(pvp) ~= "boolean" then return nil end
    local mode = "normal"
    if hardcore then
        if rp or pvp then return nil end
        mode = "hardcore"
    elseif rp and pvp then
        mode = "rp-pvp"
    elseif rp then
        mode = "rp"
    elseif pvp then
        mode = "pvp"
    end
    local region = read(GetCurrentRegion)
    local faction = read(UnitFactionGroup, "player")
    if type(region) ~= "number" or region <= 0 or region % 1 ~= 0 then return nil end
    if faction ~= "Alliance" and faction ~= "Horde" then return nil end
    return "forever:" .. region .. ":" .. faction .. ":" .. mode
end

function policy:GetStorage(root, edition, ready)
    if edition ~= "forever" then return root, "retail" end
    local scope = ready and self:GetForeverScope()
    if not scope then return {}, nil end
    if type(root.mailContexts) ~= "table" then root.mailContexts = {} end
    if type(root.mailContexts[scope]) ~= "table" then root.mailContexts[scope] = {} end
    -- Legacy unscoped records stay untouched: names alone cannot establish their mode.
    return root.mailContexts[scope], scope
end

function policy:IsCurrentScope(scope)
    if scope == "retail" then return true end
    return scope ~= nil and self:GetForeverScope() == scope
end

-- Forever Hardcore/Self-Found mail rules have not been verified on the live
-- client. Remember its own characters, but do not prepare ordinary mail there.
function policy:CanMailForever(scope)
    if not self:IsCurrentScope(scope) or scope == "retail" or scope:match(":hardcore$") then return false end
    if read(IsTrialAccount) == true or read(IsVeteranTrialAccount) == true then return false end
    local selfFound = C_PlayerInfo and C_PlayerInfo.IsSelfFoundActive
    return type(selfFound) ~= "function" or read(selfFound) == false
end

local function hasObservedCharacter(context, key)
    if type(context) ~= "table" then return false end
    for _, storeName in ipairs({ "characterRoles", "professionMail" }) do
        local store = context[storeName]
        local records = type(store) == "table" and store.characters
        local record = type(records) == "table" and records[key]
        if type(record) == "table" and record.ownCharacter == true then return true end
    end
    return false
end

-- Manually entered names are not proof of delivery. In particular, do not
-- reintroduce a remembered alt from an incompatible scope via a manual route.
function policy:IsForeverRecipientInScope(root, scope, key)
    if not scope or not key or type(root) ~= "table" then return false end
    local contexts = root.mailContexts
    if type(contexts) ~= "table" then return false end
    if hasObservedCharacter(contexts[scope], key) then return true end
    for otherScope, context in pairs(contexts) do
        if otherScope ~= scope and hasObservedCharacter(context, key) then return false end
    end
    -- An explicit manual address with no observation remains a manual address.
    return true
end

local function normalizedRealm(value)
    if not isReadable(value) or type(value) ~= "string" or value == "" or value:find("[%c|]") then return nil end
    local result = value:gsub("[%s%-%.]", ""):lower()
    if result ~= "" then return result end
end

local function captureRetailIdentity()
    local realm = normalizedRealm(read(GetNormalizedRealmName))
    local region = read(GetCurrentRegion)
    local faction = read(UnitFactionGroup, "player")
    if not realm or type(region) ~= "number" or region <= 0 or region % 1 ~= 0
        or (faction ~= "Alliance" and faction ~= "Horde") then return nil end
    return { realm = realm, region = region, faction = faction }
end

function policy:CaptureRetailContext()
    local context = captureRetailIdentity()
    if not context then return nil end
    local connected = { [context.realm] = true }
    local getter = C_AutoComplete and C_AutoComplete.GetAutoCompleteRealms
    if type(getter) ~= "function" then getter = GetAutoCompleteRealms end
    local realms = read(getter)
    if type(realms) == "table" then
        for _, value in ipairs(realms) do
            local key = normalizedRealm(value)
            if key then connected[key] = true end
        end
    end
    context.connected = connected
    context.restricted = read(IsTrialAccount) ~= false or read(IsVeteranTrialAccount) ~= false
    return context
end

-- Only the current, observed character may acquire delivery evidence.
function policy:ObserveRetailCharacter(record)
    local context = captureRetailIdentity()
    if not context then return end
    record.mailRealm, record.mailRegion, record.mailFaction = context.realm, context.region, context.faction
end

function policy:RetailRecipientKey(name, context, allowBare)
    if not isReadable(name) or type(name) ~= "string" or not context
        or #name > 100 or name:find("[%c|]") then return nil end
    local character, realm = name:match("^([^%s%-]+)%-(.+)$")
    if not character and allowBare and name:match("^[^%s%-]+$") then
        character, realm = name, context.realm
    end
    realm = normalizedRealm(realm)
    if not character or not realm then return nil end
    return character:lower() .. "-" .. realm, realm
end

-- These consumers attach ordinary unbound goods, not account-bound items.
-- Same/connected realm is necessary. A cross-faction exception requires an
-- observed own character; an arbitrary name or guild membership is not proof.
function policy:IsSameRetailRecipient(first, second, context)
    local firstKey = self:RetailRecipientKey(first, context, false)
    return firstKey ~= nil and firstKey == self:RetailRecipientKey(second, context, false)
end

function policy:CanMailRetail(name, record, context)
    local key, realm = self:RetailRecipientKey(name, context, false)
    if not key or not context or context.restricted then return false end
    if not context.connected[realm] or type(record) ~= "table" then return false end
    local observedKey = self:RetailRecipientKey(record.mailName, context, false)
    if observedKey ~= key or record.mailRealm ~= realm or record.mailRegion ~= context.region then return false end
    if record.mailFaction ~= "Alliance" and record.mailFaction ~= "Horde" then return false end
    return record.mailFaction == context.faction or record.ownCharacter == true
end
