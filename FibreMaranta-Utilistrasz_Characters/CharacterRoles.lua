local addonName, namespace = ...

-- Shared account-wide character destinations. This addon knows assignments,
-- not whether an arbitrary character really has a profession.
local PROFESSION_NAMES = {
    [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy",
    [185] = "Cooking", [197] = "Tailoring", [202] = "Engineering",
    [333] = "Enchanting", [755] = "Jewelcrafting", [773] = "Inscription",
}
local RETAIL_PROFESSION_ORDER = { 164, 165, 171, 185, 197, 202, 333, 755, 773 }
local FOREVER_PROFESSION_ORDER = { 164, 165, 171, 185, 197, 202, 333 }
local MAX_KNOWN_CHARACTERS = 200

local BAG_FAMILY_NAMES = {
    [0] = "Bag",
    [1] = "Quiver",
    [2] = "Ammo pouch",
    [4] = "Soul bag",
    [8] = "Leatherworking bag",
    [16] = "Inscription bag",
    [32] = "Herb bag",
    [64] = "Enchanting bag",
    [128] = "Engineering bag",
    [512] = "Gem bag",
    [1024] = "Mining bag",
}

local function addonMetadata(field)
    local getter
    if C_AddOns and type(C_AddOns.GetAddOnMetadata) == "function" then
        getter = C_AddOns.GetAddOnMetadata
    elseif type(GetAddOnMetadata) == "function" then
        getter = GetAddOnMetadata
    end
    if not getter then return nil end

    local ok, value = pcall(getter, addonName, field)
    if ok and type(value) == "string" and value ~= "" then return value end
end

local function detectEdition()
    local declared = addonMetadata("X-Utilistrasz-Edition")
    if declared then
        declared = string.lower(declared)
        if declared == "forever" or declared == "retail" then return declared end
    end

    local interface = tonumber(addonMetadata("Interface"))
    if interface and interface >= 16000 and interface < 17000 then return "forever" end
    return "retail"
end

local EDITION = detectEdition()
local PROFESSION_ORDER = EDITION == "forever" and FOREVER_PROFESSION_ORDER or RETAIL_PROFESSION_ORDER
local PROFESSION_SET = {}
for _, skillLineID in ipairs(PROFESSION_ORDER) do PROFESSION_SET[skillLineID] = true end

local FOREVER_UNAVAILABLE_PROFESSIONS = {
    [755] = true, -- Jewelcrafting
    [773] = true, -- Inscription
    [794] = true, -- Archaeology
}

local function readable(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then return false end
    end
    return true
end

local function cleanName(name)
    if not readable(name) or type(name) ~= "string" then return nil end
    name = name:match("^%s*(.-)%s*$")
    if name == "" or #name > 100 or name:find("[%c|]") then return nil end
    return name
end

local function safeTime()
    if type(time) == "function" then
        local ok, value = pcall(time)
        if ok and readable(value) and type(value) == "number" then return value end
    end
end

local function characterKey(name)
    name = cleanName(name)
    return name and string.lower(name) or nil
end

local function composeLocalMailName(name, second)
    name = cleanName(name)
    second = cleanName(second)
    if not name then return nil end
    if not second then return name end

    if EDITION == "forever" then
        return cleanName(name .. " " .. second)
    end

    if not name:find("-", 1, true) then
        return cleanName(name .. "-" .. second)
    end
    return name
end

local function mergeKnownCharacter(target, source)
    if type(target) ~= "table" then target = {} end
    if type(source) ~= "table" then return target end

    target.professions = type(target.professions) == "table" and target.professions or {}
    for skillLineID, profession in pairs(source.professions or {}) do
        if target.professions[skillLineID] == nil then
            target.professions[skillLineID] = profession
        end
    end

    local sourceSeen = type(source.lastSeen) == "number" and source.lastSeen or 0
    local targetSeen = type(target.lastSeen) == "number" and target.lastSeen or 0
    if sourceSeen >= targetSeen then
        for _, field in ipairs({
            "mailName", "lastSeen", "ownCharacter", "className", "classFile",
            "classID", "level", "bags",
        }) do
            if source[field] ~= nil then target[field] = source[field] end
        end
    else
        target.ownCharacter = target.ownCharacter or source.ownCharacter
    end
    return target
end

local function numberOfBagSlots()
    local value = Constants and Constants.InventoryConstants
        and Constants.InventoryConstants.NumBagSlots
    if type(value) == "number" and value >= 0 then return math.floor(value) end
    if type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS >= 0 then
        return math.floor(NUM_BAG_SLOTS)
    end
    return 4
end

local function containerSlots(bagID)
    local getter = C_Container and C_Container.GetContainerNumSlots
    if type(getter) ~= "function" then getter = GetContainerNumSlots end
    if type(getter) ~= "function" then return nil end
    local ok, slots = pcall(getter, bagID)
    if ok and readable(slots) and type(slots) == "number" and slots >= 0 then
        return math.floor(slots)
    end
end

local function containerFamily(bagID)
    local getter = C_Container and C_Container.GetContainerNumFreeSlots
    if type(getter) ~= "function" then getter = GetContainerNumFreeSlots end
    if type(getter) ~= "function" then return nil end
    local ok, _, family = pcall(getter, bagID)
    if ok and readable(family) and type(family) == "number" and family >= 0 then
        return math.floor(family)
    end
end

local function containerInventoryID(bagID)
    if bagID == 0 then return nil end
    local getter = C_Container and C_Container.ContainerIDToInventoryID
    if type(getter) ~= "function" then return nil end
    local ok, inventoryID = pcall(getter, bagID)
    if ok and readable(inventoryID) and type(inventoryID) == "number" then
        return inventoryID
    end
end

local function inventoryValue(getter, inventoryID)
    if type(getter) ~= "function" or type(inventoryID) ~= "number" then return nil end
    local ok, value = pcall(getter, "player", inventoryID)
    if ok and readable(value) then return value end
end

local function bagName(bagID, itemID)
    if C_Container and type(C_Container.GetBagName) == "function" then
        local ok, name = pcall(C_Container.GetBagName, bagID)
        if ok and readable(name) and type(name) == "string" and name ~= "" then return name end
    end
    local getter = C_Item and C_Item.GetItemInfo or GetItemInfo
    if itemID and type(getter) == "function" then
        local ok, name = pcall(getter, itemID)
        if ok and readable(name) and type(name) == "string" and name ~= "" then return name end
    end
    if bagID == 0 then return type(BAG_NAME_BACKPACK) == "string" and BAG_NAME_BACKPACK or "Backpack" end
    return "Bag slot " .. tostring(bagID)
end

local function sameBagSnapshot(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    if #left ~= #right then return false end
    for index = 1, #left do
        local a, b = left[index], right[index]
        if type(a) ~= "table" or type(b) ~= "table"
            or a.bagID ~= b.bagID
            or a.inventoryID ~= b.inventoryID
            or a.itemID ~= b.itemID
            or a.itemLink ~= b.itemLink
            or a.icon ~= b.icon
            or a.slots ~= b.slots
            or a.family ~= b.family
            or a.name ~= b.name then
            return false
        end
    end
    return true
end

local roles = {
    professionNames = PROFESSION_NAMES,
    professionOrder = PROFESSION_ORDER,
    professionSet = PROFESSION_SET,
    edition = EDITION,
}
namespace.roles = roles

function roles:SelectMailContext(ready)
    local context, scope = Utilistrasz.mailRecipientPolicy:GetStorage(UtilistraszDB, EDITION, ready)
    if self.mailContext == context then return end
    self.mailContext, self.mailScope = context, scope
    local db = context.characterRoles
    if type(db) ~= "table" then
        db = {}
        context.characterRoles = db
    end
    db.global = type(db.global) == "table" and db.global or {}
    db.professions = type(db.professions) == "table" and db.professions or {}
    db.characters = type(db.characters) == "table" and db.characters or {}
    self.db = db
    self:MigrateCrafterRoles()
    db.schema = 3
    if EDITION == "forever" and db.nameFormatVersion ~= 2 then
        self:MigrateForeverLegacyNames()
        db.nameFormatVersion = 2
    end

end

function roles:Enable()
    if type(UtilistraszDB) ~= "table" then return end
    self:SelectMailContext(type(IsLoggedIn) == "function" and IsLoggedIn())
    Utilistrasz.characterRoles = self
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_LOGIN")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_LEVEL_UP")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    if EDITION == "forever" then events:RegisterEvent("MAIL_SHOW") end
    events:SetScript("OnEvent", function(_, event)
        local identityEvent = event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD"
            or event == "MAIL_SHOW"
        if identityEvent then self:SelectMailContext(true) end
        if identityEvent or event == "PLAYER_LEVEL_UP" then
            self:ObserveLocalCharacter()
        end
        if identityEvent then self:RecoverHistoricalIdentities() end
        if identityEvent or event == "BAG_UPDATE_DELAYED" then
            self:ObserveLocalBags()
        end
        if event == "PLAYER_LOGIN" then events:UnregisterEvent("PLAYER_LOGIN") end
    end)
    self.events = events
    if type(IsLoggedIn) == "function" and IsLoggedIn() then
        self:ObserveLocalCharacter()
        self:RecoverHistoricalIdentities()
        self:ObserveLocalBags()
        events:UnregisterEvent("PLAYER_LOGIN")
    end

    SLASH_UTILISTRASZCHARACTERS1 = "/uchars"
    SLASH_UTILISTRASZCHARACTERS2 = "/ucharacters"
    SlashCmdList.UTILISTRASZCHARACTERS = function() self:Open() end

    if type(self.InstallCharacterSheetIntegration) == "function" then
        self:InstallCharacterSheetIntegration()
    end
    if type(self.InstallCharacterDetailsIntegration) == "function" then
        self:InstallCharacterDetailsIntegration()
    end
    if type(self.InstallProfessionsIntegration) == "function" then
        self:InstallProfessionsIntegration()
    end
    if type(self.RegisterMailTab) == "function" then
        self:RegisterMailTab()
    end
end

function roles:MigrateCrafterRoles()
    if not self.db then return false end
    local changed = false

    -- The original preview misunderstood "Primary Crafter" as an account-wide
    -- role. Per-profession "crafter" assignments were already the useful data,
    -- so migrate those to the explicit primary slot. Preserve the old global
    -- value only as inert legacy data; it no longer participates in routing.
    for _, record in pairs(self.db.professions) do
        if type(record) == "table" then
            if not cleanName(record.primary) then
                local oldCrafter = cleanName(record.crafter)
                if oldCrafter then
                    record.primary = oldCrafter
                    changed = true
                end
            end
            if record.crafter ~= nil then
                record.crafter = nil
                changed = true
            end
        end
    end

    local legacy = cleanName(self.db.global.crafter)
    if legacy and not cleanName(self.db.legacyGlobalCrafter) then
        self.db.legacyGlobalCrafter = legacy
        changed = true
    end
    if self.db.global.crafter ~= nil then
        self.db.global.crafter = nil
        changed = true
    end
    return changed
end

function roles:MigrateCharacterMailName(oldName, newName)
    if not self.db then return false end
    oldName, newName = cleanName(oldName), cleanName(newName)
    local oldKey, newKey = characterKey(oldName), characterKey(newName)
    if not oldKey or not newKey or oldKey == newKey then return false end

    local characters = self.db.characters
    local source = characters[oldKey]
    if type(source) == "table" then
        local target = characters[newKey]
        target = mergeKnownCharacter(target, source)
        target.mailName = newName
        target.ownCharacter = target.ownCharacter or source.ownCharacter
        characters[newKey] = target
        characters[oldKey] = nil
    end

    local function replaceRole(record)
        if type(record) ~= "table" then return end
        for _, role in ipairs({ "primary", "secondary", "bank", "crafter" }) do
            local value = cleanName(record[role])
            if value and string.lower(value) == string.lower(oldName) then
                record[role] = newName
            end
        end
    end

    replaceRole(self.db.global)
    for _, record in pairs(self.db.professions) do replaceRole(record) end
    local legacy = cleanName(self.db.legacyGlobalCrafter)
    if legacy and string.lower(legacy) == string.lower(oldName) then
        self.db.legacyGlobalCrafter = newName
    end
    return true
end

function roles:MigrateForeverLegacyNames()
    if EDITION ~= "forever" or not self.db then return 0 end
    local changed = 0
    local seen = {}

    -- Profession Mail used to persist UnitFullName's second return as if it
    -- were a Retail realm. On Forever that value is the surname. Those saved
    -- records are strong evidence for aliases that Utilistrasz itself created.
    local professionMail = self.mailContext and self.mailContext.professionMail
    local characters = professionMail and professionMail.characters
    if type(characters) == "table" then
        for _, record in pairs(characters) do
            if type(record) == "table" and record.ownCharacter then
                local first = cleanName(record.name)
                local surname = cleanName(record.surname or record.realm)
                if first and surname then
                    local oldName = cleanName(first .. "-" .. surname)
                    local newName = cleanName(first .. " " .. surname)
                    local key = oldName and string.lower(oldName)
                    if oldName and newName and key and not seen[key] then
                        if self:MigrateCharacterMailName(oldName, newName) then
                            changed = changed + 1
                        end
                        seen[key] = true
                    end
                end
            end
        end
    end
    return changed
end

function roles:GetLocalMailName()
    local name, second
    if type(UnitFullName) == "function" then
        local ok, first, qualifier = pcall(UnitFullName, "player")
        if ok and readable(first) and type(first) == "string" then
            name = first
            if readable(qualifier) and type(qualifier) == "string" and qualifier ~= "" then
                second = qualifier
            end
        end
    end
    if not name and type(UnitName) == "function" then
        local ok, first, qualifier = pcall(UnitName, "player")
        if ok and readable(first) and type(first) == "string" then
            name = first
            if readable(qualifier) and type(qualifier) == "string" and qualifier ~= "" then
                second = qualifier
            end
        end
    end

    name = cleanName(name)
    if not name then return nil end

    local mailName = composeLocalMailName(name, second)
    if EDITION == "forever" and not second and type(GetUnitName) == "function" then
        local ok, full = pcall(GetUnitName, "player", true)
        if ok then mailName = cleanName(full) or mailName end
    end

    local legacyName
    if EDITION == "forever" and second then
        legacyName = cleanName(name .. "-" .. second)
    end
    return mailName, legacyName
end

-- Only a direct observation of the logged-in character can join mail identity to gear storage.
local function readPlayerGUID()
    if type(UnitGUID) ~= "function" then return nil end
    local ok, guid = pcall(UnitGUID, "player")
    if ok and readable(guid) and type(guid) == "string" and #guid <= 200
        and guid:match("^Player%-%d+%-%x+$") then return guid end
end

function roles:ObserveLocalCharacter()
    if not self:IsMailContextCurrent() then return end
    if not self.db then return end
    local mailName, legacyName = self:GetLocalMailName()
    if legacyName and mailName and legacyName ~= mailName then
        self:MigrateCharacterMailName(legacyName, mailName)
    end
    local key = characterKey(mailName)
    if not key then return end
    local record = self.db.characters[key]
    if type(record) ~= "table" then
        record = {}
        self.db.characters[key] = record
    end
    record.mailName = mailName
    record.lastSeen = safeTime()
    record.ownCharacter = true
    if EDITION == "retail" then Utilistrasz.mailRecipientPolicy:ObserveRetailCharacter(record) end

    local guid = EDITION == "forever" and readPlayerGUID()
    local observedClass, observedLevel
    if type(UnitClass) == "function" then
        local ok, className, classFile, classID = pcall(UnitClass, "player")
        if ok then
            if readable(className) and type(className) == "string" and className ~= "" then record.className = className end
            if readable(classFile) and type(classFile) == "string" and classFile ~= "" then
                record.classFile, observedClass = classFile, classFile
            end
            if readable(classID) and type(classID) == "number" then record.classID = classID end
        end
    end
    if type(UnitLevel) == "function" then
        local ok, level = pcall(UnitLevel, "player")
        if ok and readable(level) and type(level) == "number" and level >= 0 then
            record.level = level
            if level >= 1 and level <= 1000 and level == math.floor(level) then observedLevel = level end
        end
    end
    if EDITION == "forever" then
        record.gearIdentity = nil
        if guid and observedClass and observedClass:match("^[A-Z]+$") and observedLevel
            and readPlayerGUID() == guid and characterKey(self:GetLocalMailName()) == key
            and self:IsMailContextCurrent() then
            record.gearIdentity = {guid = guid, classFile = observedClass, level = observedLevel}
        end
    end
    self:PruneKnownCharacters()
    if self.panel and type(self.RefreshKnownCharacters) == "function" then
        self:RefreshKnownCharacters()
    end
    if self.characterSheetView and type(self.RefreshCharacterSheetView) == "function" then
        self:RefreshCharacterSheetView()
    end
    return record
end

-- Recover only identities previously captured directly by ObserveLocalCharacter.
-- lastSeen can also be advanced by bag/profession events: it is NOT identity time.
-- No existing route, character record or mail permission is changed.
function roles:RecoverHistoricalIdentities()
    local scope = self.mailScope
    if EDITION ~= "forever" or not scope or not self:IsMailContextCurrent()
        or not self.db or type(self.db.characters) ~= "table" then return nil end
    local registry = _G.LibCharacterInfo
    if type(registry) ~= "table" or type(registry.GetCurrentScope) ~= "function"
        or type(registry.GetCharacters) ~= "function"
        or type(registry.ImportHistorical) ~= "function" then return nil end
    if self.recoveredIdentityScope == scope and self.recoveredIdentityProvider == registry then return 0 end
    local ok, registryScope = pcall(registry.GetCurrentScope)
    if not ok or not readable(registryScope) or registryScope ~= scope then return nil end
    local listed, existing = pcall(registry.GetCharacters, scope)
    if not listed or not readable(existing) or type(existing) ~= "table" or #existing > 1000 then return nil end

    local registeredNames, registeredGUIDs = {}, {}
    for _, row in ipairs(existing) do
        if type(row) ~= "table" or row.scope ~= scope or type(row.guid) ~= "string" then return nil end
        local key = characterKey(row.name)
        if not key then return nil end
        registeredNames[key], registeredGUIDs[row.guid] = true, true
    end

    local candidates, nameCounts, guidCounts, count = {}, {}, {}, 0
    for key, record in pairs(self.db.characters) do
        count = count + 1
        if count > MAX_KNOWN_CHARACTERS then return nil end
        if type(record) == "table" then
            local name = cleanName(record.mailName)
            local nameKey = characterKey(name)
            if nameKey then nameCounts[nameKey] = (nameCounts[nameKey] or 0) + 1 end
            local identity = record.gearIdentity
            if type(identity) == "table" and type(identity.guid) == "string"
                and #identity.guid <= 100 and identity.guid:match("^Player%-%d+%-%x+$") then
                guidCounts[identity.guid] = (guidCounts[identity.guid] or 0) + 1
                if record.ownCharacter == true and nameKey and key == nameKey
                    and type(identity.classFile) == "string" and #identity.classFile <= 30
                    and identity.classFile:match("^[A-Z]+$") and record.classFile == identity.classFile
                    and type(identity.level) == "number" and identity.level >= 1 and identity.level <= 1000
                    and identity.level == math.floor(identity.level) and record.level == identity.level then
                    candidates[#candidates + 1] = {scope = scope, name = name, guid = identity.guid,
                        classFile = identity.classFile, level = identity.level}
                end
            end
        end
    end
    local imported, retry = 0, false
    local db = self.db
    for _, row in ipairs(candidates) do
        local key = characterKey(row.name)
        if nameCounts[key] == 1 and guidCounts[row.guid] == 1
            and not registeredNames[key] and not registeredGUIDs[row.guid] then
            if self.db ~= db or self.mailScope ~= scope or not self:IsMailContextCurrent() then return nil end
            local wrote, revision, reason = pcall(registry.ImportHistorical, row)
            if wrote and revision then
                imported = imported + 1
                registeredNames[key], registeredGUIDs[row.guid] = true, true
            elseif not wrote or reason ~= "already-known" then
                retry = true
            end
        end
    end
    if not retry and self.mailScope == scope and self:IsMailContextCurrent() then
        self.recoveredIdentityScope, self.recoveredIdentityProvider = scope, registry
    end
    return imported
end

function roles:GetBagFamilyName(family)
    family = tonumber(family)
    return BAG_FAMILY_NAMES[family] or (family and family > 0 and "Specialised bag" or "Bag")
end

function roles:CaptureLocalBags()
    local bags = {}
    local maximum = numberOfBagSlots()
    for bagID = 0, maximum do
        local slots = containerSlots(bagID)
        if slots == nil then return nil end
        local inventoryID = containerInventoryID(bagID)
        local itemID = inventoryValue(GetInventoryItemID, inventoryID)
        local itemLink = inventoryValue(GetInventoryItemLink, inventoryID)
        local icon = inventoryValue(GetInventoryItemTexture, inventoryID)
        local family = containerFamily(bagID)
        if family == nil and slots > 0 then family = 0 end

        bags[#bags + 1] = {
            bagID = bagID,
            inventoryID = inventoryID,
            itemID = type(itemID) == "number" and itemID or nil,
            itemLink = type(itemLink) == "string" and itemLink or nil,
            icon = (type(icon) == "number" or type(icon) == "string") and icon or nil,
            slots = slots,
            family = family,
            name = bagName(bagID, itemID),
            isBackpack = bagID == 0,
        }
    end
    return bags
end

function roles:ObserveLocalBags()
    if not self:IsMailContextCurrent() then return false end
    if not self.db then return false end
    local mailName, legacyName = self:GetLocalMailName()
    if legacyName and mailName and legacyName ~= mailName then
        self:MigrateCharacterMailName(legacyName, mailName)
    end
    local key = characterKey(mailName)
    if not key then return false end
    local bags = self:CaptureLocalBags()
    if not bags then return false end

    local record = self.db.characters[key]
    if type(record) ~= "table" then
        record = { mailName = mailName, ownCharacter = true }
        self.db.characters[key] = record
    end
    record.mailName = mailName
    record.ownCharacter = true

    if sameBagSnapshot(record.bags, bags) then return false end
    record.bags = bags
    record.bagsSeen = safeTime() or record.bagsSeen
    record.lastSeen = record.bagsSeen or record.lastSeen
    self:PruneKnownCharacters()

    if self.panel and type(self.RefreshKnownCharacters) == "function" then
        self:RefreshKnownCharacters()
    end
    if self.characterSheetView and type(self.RefreshCharacterSheetView) == "function" then
        self:RefreshCharacterSheetView()
    end
    return true
end

function roles:GetCharacterBags(mailName)
    local key = characterKey(mailName)
    local record = self.db and key and self.db.characters[key]
    return type(record) == "table" and type(record.bags) == "table" and record.bags or nil
end

function roles:GetKnownBagCapacity(itemID)
    itemID = tonumber(itemID)
    if not self.db or not itemID then return nil end
    local best
    for _, record in pairs(self.db.characters) do
        for _, bag in ipairs(type(record) == "table" and type(record.bags) == "table" and record.bags or {}) do
            if bag.itemID == itemID and type(bag.slots) == "number" and bag.slots > 0 then
                best = math.max(best or 0, bag.slots)
            end
        end
    end
    return best
end

function roles:ObserveProfessions(mailName, professions)
    if not self:IsMailContextCurrent() then return false end
    if not self.db or type(professions) ~= "table" then return false end
    mailName = cleanName(mailName)
    local key = characterKey(mailName)
    if not key then return false end
    local record = self.db.characters[key]
    if type(record) ~= "table" then
        record = { mailName = mailName, ownCharacter = true }
        self.db.characters[key] = record
    end
    record.mailName = mailName
    record.ownCharacter = true
    record.lastSeen = safeTime() or record.lastSeen
    record.professions = {}
    for skillLineID, profession in pairs(professions) do
        if self:IsObservableProfession(skillLineID)
            and type(profession) == "table" and profession.observed then
            record.professions[skillLineID] = {
                name = type(profession.name) == "string" and profession.name or PROFESSION_NAMES[skillLineID],
                skillLevel = type(profession.skillLevel) == "number" and profession.skillLevel or nil,
                maxSkillLevel = type(profession.maxSkillLevel) == "number" and profession.maxSkillLevel or nil,
            }
        end
    end
    self:PruneKnownCharacters()
    if self.panel and type(self.RefreshKnownCharacters) == "function" then
        self:RefreshKnownCharacters()
    end
    if self.characterSheetView and type(self.RefreshCharacterSheetView) == "function" then
        self:RefreshCharacterSheetView()
    end
    return true
end

function roles:PruneKnownCharacters()
    if not self.db or type(self.db.characters) ~= "table" then return end
    local total = 0
    local removable = {}
    for key, record in pairs(self.db.characters) do
        total = total + 1
        local mailName = type(record) == "table" and cleanName(record.mailName) or nil
        local assigned = mailName and #self:GetCharacterRoleLabels(mailName) > 0
        if not assigned then
            removable[#removable + 1] = {
                key = key,
                lastSeen = type(record) == "table" and type(record.lastSeen) == "number"
                    and record.lastSeen or 0,
            }
        end
    end
    if total <= MAX_KNOWN_CHARACTERS then return end
    table.sort(removable, function(a, b)
        if a.lastSeen ~= b.lastSeen then return a.lastSeen < b.lastSeen end
        return tostring(a.key) < tostring(b.key)
    end)
    local removeCount = math.min(total - MAX_KNOWN_CHARACTERS, #removable)
    for index = 1, removeCount do self.db.characters[removable[index].key] = nil end
end

function roles:GetKnownCharacters()
    local rows = {}
    if not self.db then return rows end
    for key, record in pairs(self.db.characters) do
        if type(record) == "table" then
            local mailName = cleanName(record.mailName)
            if mailName then
                rows[#rows + 1] = {
                    key = key,
                    mailName = mailName,
                    className = type(record.className) == "string" and record.className or nil,
                    classFile = type(record.classFile) == "string" and record.classFile or nil,
                    classID = type(record.classID) == "number" and record.classID or nil,
                    level = type(record.level) == "number" and record.level or nil,
                    lastSeen = type(record.lastSeen) == "number" and record.lastSeen or 0,
                    professions = type(record.professions) == "table" and record.professions or {},
                    bags = type(record.bags) == "table" and record.bags or {},
                    bagsSeen = type(record.bagsSeen) == "number" and record.bagsSeen or nil,
                }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.lastSeen ~= b.lastSeen then return a.lastSeen > b.lastSeen end
        return string.lower(a.mailName) < string.lower(b.mailName)
    end)
    return rows
end

function roles:GetCharacterRoleLabels(mailName)
    local key = characterKey(mailName)
    if not self.db or not key then return {} end
    local labels = {}

    local function add(role, skillLineID, label)
        local assigned = self:GetRole(role, skillLineID)
        if assigned and characterKey(assigned) == key then labels[#labels + 1] = label end
    end

    add("bank", nil, "Default bank")
    for _, skillLineID in ipairs(PROFESSION_ORDER) do
        local professionName = PROFESSION_NAMES[skillLineID]
        add("primary", skillLineID, professionName .. " primary")
        add("secondary", skillLineID, professionName .. " secondary")
        add("bank", skillLineID, professionName .. " bank")
    end
    return labels
end

function roles:IsProfessionAvailable(skillLineID)
    return type(skillLineID) == "number" and PROFESSION_SET[skillLineID] == true
end

function roles:IsObservableProfession(skillLineID)
    if type(skillLineID) ~= "number" then return false end
    return EDITION ~= "forever" or not FOREVER_UNAVAILABLE_PROFESSIONS[skillLineID]
end

function roles:CharacterKnowsProfession(mailName, skillLineID)
    if not self.db or not self:IsProfessionAvailable(skillLineID) then return false end
    local key = characterKey(mailName)
    local record = key and self.db.characters[key]
    return type(record) == "table"
        and type(record.professions) == "table"
        and type(record.professions[skillLineID]) == "table"
end

function roles:NormalizeRole(role, skillLineID)
    -- Compatibility for callers from the first Character Roles preview:
    -- profession "crafter" now means that profession's primary crafter.
    if role == "crafter" then
        if skillLineID == nil then return nil end
        role = "primary"
    end
    if role == "primary" or role == "secondary" then
        return self:IsProfessionAvailable(skillLineID) and role or nil
    end
    if role == "bank" then
        if skillLineID == nil or self:IsProfessionAvailable(skillLineID) then return role end
    end
    return nil
end

function roles:IsMailContextCurrent()
    return Utilistrasz.mailRecipientPolicy:IsCurrentScope(self.mailScope)
end

function roles:CanMailRecipient(name, context)
    if not self.db or not self:IsMailContextCurrent() then return false end
    local policy = Utilistrasz.mailRecipientPolicy
    if EDITION == "forever" then
        return policy:CanMailForever(self.mailScope)
            and policy:IsForeverRecipientInScope(UtilistraszDB, self.mailScope, characterKey(name))
    end
    context = context or policy:CaptureRetailContext()
    local key = policy:RetailRecipientKey(name, context, false)
    return key ~= nil and policy:CanMailRetail(name, self.db.characters[key], context)
end

function roles:IsKnownMailRecipient(name)
    if not self:CanMailRecipient(name) then return false end
    local key = characterKey(name)
    local record = key and self.db.characters[key]
    return type(record) == "table" and record.ownCharacter == true
end

-- Detached identity rows for a future Upgrades Mail consumer. Legacy records and
-- aliases are never assigned a GUID by inference. Duplicate GUIDs are ambiguous.
function roles:GetObservedGearRecipients()
    if EDITION ~= "forever" or not self:IsMailContextCurrent()
        or not Utilistrasz.mailRecipientPolicy:CanMailForever(self.mailScope) then return {} end
    local rows, counts = {}, {}
    for _, row in ipairs(self:GetMailRecipients()) do
        local record = self.db.characters[row.key]
        local identity = type(record) == "table" and record.gearIdentity
        if type(identity) == "table" and record.ownCharacter == true
            and type(identity.guid) == "string" and #identity.guid <= 200
            and identity.guid:match("^Player%-%d+%-%x+$")
            and type(identity.classFile) == "string" and identity.classFile:match("^[A-Z]+$")
            and identity.classFile == row.classFile and identity.level == row.level
            and type(identity.level) == "number" and identity.level >= 1
            and identity.level <= 1000 and identity.level == math.floor(identity.level) then
            counts[identity.guid] = (counts[identity.guid] or 0) + 1
            rows[#rows + 1] = {
                mailName = row.mailName, guid = identity.guid,
                classFile = identity.classFile, level = identity.level,
            }
        end
    end
    local result = {}
    local currentGUID = readPlayerGUID()
    local currentKey = characterKey(self:GetLocalMailName())
    if not currentGUID or not currentKey then return result end
    for _, row in ipairs(rows) do
        if counts[row.guid] == 1 and row.guid ~= currentGUID
            and characterKey(row.mailName) ~= currentKey then
            result[#result + 1] = row
        end
    end
    return result
end

function roles:GetMailRecipients()
    if not self:IsMailContextCurrent() then return {} end
    if EDITION == "forever" and not Utilistrasz.mailRecipientPolicy:CanMailForever(self.mailScope) then
        return {}
    end
    local rows = self:GetKnownCharacters()
    if EDITION == "forever" then
        local eligible = {}
        for _, row in ipairs(rows) do
            if Utilistrasz.mailRecipientPolicy:IsForeverRecipientInScope(UtilistraszDB, self.mailScope, row.key) then
                eligible[#eligible + 1] = row
            end
        end
        return eligible
    end
    local context = Utilistrasz.mailRecipientPolicy:CaptureRetailContext()
    local eligible = {}
    if not context then return eligible end
    for _, row in ipairs(rows) do
        if self:CanMailRecipient(row.mailName, context) then eligible[#eligible + 1] = row end
    end
    return eligible
end

-- The registry is discovery evidence, not mail authority. Only enrich
-- already eligible own-character rows, and never persist a name-inferred GUID.
function roles:GetClassMailRecipients()
    local result, info = {}, {registry = "unavailable", missingClass = 0, registryOnly = 0,
        conflicts = 0, historical = 0, registryCount = 0, ownCount = 0, mailHeld = 0}
    if EDITION ~= "forever" or not self:IsMailContextCurrent() then
        info.context = "unavailable"
        return result, info
    end
    if not Utilistrasz.mailRecipientPolicy:CanMailForever(self.mailScope) then
        info.context = "restricted"
        return result, info
    end
    info.context = "available"
    local scope = self.mailScope
    local known = self:GetKnownCharacters()
    if #known > MAX_KNOWN_CHARACTERS then
        info.context = "record-limit"
        return result, info
    end
    local byName, byGUID, ambiguous, guidCounts, localGUIDCounts = {}, {}, {}, {}, {}
    local registry = _G.LibCharacterInfo
    if type(registry) == "table" and type(registry.GetCurrentScope) == "function"
        and type(registry.GetCharacters) == "function" then
        local ok, observedScope = pcall(registry.GetCurrentScope)
        if ok and readable(observedScope) and observedScope == scope then
            local listed, records = pcall(registry.GetCharacters, scope)
            info.registry = "not-ready"
            if listed and readable(records) and type(records) == "table" and #records <= 1000 then
                info.registry = "available"
                for _, record in ipairs(records) do
                    if type(record) == "table" and record.scope == scope
                        and type(record.guid) == "string" and #record.guid <= 100
                        and record.guid:match("^Player%-%d+%-%x+$")
                        and type(record.classFile) == "string" and #record.classFile <= 30
                        and record.classFile:match("^[A-Z]+$") then
                        local name = characterKey(record.name)
                        if name then
                            info.registryCount = info.registryCount + 1
                            if record.provenance == "historical-local" then info.historical = info.historical + 1 end
                            guidCounts[record.guid] = (guidCounts[record.guid] or 0) + 1
                            if byName[name] then ambiguous[name] = true end
                            byName[name], byGUID[record.guid] = record, name
                        end
                    end
                end
            end
        else
            info.registry = "scope-unavailable"
        end
    end
    for _, row in ipairs(known) do
        local record = self.db.characters[row.key]
        local identity = record.gearIdentity
        if record.ownCharacter == true then info.ownCount = info.ownCount + 1 end
        if type(identity) == "table" and type(identity.guid) == "string" then
            localGUIDCounts[identity.guid] = (localGUIDCounts[identity.guid] or 0) + 1
        end
    end
    local eligible = {}
    for _, row in ipairs(known) do
        local record = self.db.characters[row.key]
        if self:IsKnownMailRecipient(row.mailName) then
            local name = characterKey(row.mailName)
            eligible[name] = true
            local identity = record.gearIdentity
            local id = type(identity) == "table" and identity.guid
            local observed = byName[name]
            local conflict = id and ((localGUIDCounts[id] or 0) > 1
                or (byGUID[id] and (byGUID[id] ~= name or guidCounts[id] ~= 1)))
            if not conflict and observed then
                if ambiguous[name] or guidCounts[observed.guid] ~= 1
                    or (identity ~= nil and id ~= observed.guid) then
                    conflict = true
                elseif row.classFile == nil or row.classFile == "" then
                    row.classFile = observed.classFile
                    row.classSource = "registry"
                elseif row.classFile ~= observed.classFile then
                    conflict = true
                end
            end
            if conflict then
                row.classFile = nil
                info.conflicts = info.conflicts + 1
            elseif not row.classFile or row.classFile == "" then
                info.missingClass = info.missingClass + 1
            end
            result[#result + 1] = row
        elseif record.ownCharacter == true then
            info.mailHeld = info.mailHeld + 1
        end
    end
    for name in pairs(byName) do
        if not eligible[name] then info.registryOnly = info.registryOnly + 1 end
    end
    if not self:IsMailContextCurrent() or self.mailScope ~= scope then
        info.context = "changed"
        return {}, info
    end
    return result, info
end

function roles:GetMailRole(role, skillLineID, context)
    local name = self:GetRole(role, skillLineID)
    if name and self:CanMailRecipient(name, context) then return name end
end

function roles:GetKnownCharactersForRole(role, skillLineID)
    local normalized = self:NormalizeRole(role, skillLineID)
    if not normalized then return {} end
    local rows = self:GetMailRecipients()
    local assignedKey = characterKey(self:GetRole(normalized, skillLineID))
    for _, row in ipairs(rows) do
        row.assigned = assignedKey ~= nil and row.key == assignedKey
        row.matchesProfession = (normalized == "primary" or normalized == "secondary")
            and self:CharacterKnowsProfession(row.mailName, skillLineID) or false
        row.roleLabels = self:GetCharacterRoleLabels(row.mailName)
    end
    table.sort(rows, function(a, b)
        if a.assigned ~= b.assigned then return a.assigned end
        if a.matchesProfession ~= b.matchesProfession then return a.matchesProfession end
        if a.lastSeen ~= b.lastSeen then return a.lastSeen > b.lastSeen end
        return string.lower(a.mailName) < string.lower(b.mailName)
    end)
    return rows
end

function roles:ValidateRole(role, skillLineID)
    return self:NormalizeRole(role, skillLineID) ~= nil
end

function roles:GetRole(role, skillLineID)
    if not self.db then return nil end
    role = self:NormalizeRole(role, skillLineID)
    if not role then return nil end
    local record
    if skillLineID ~= nil then
        record = self.db.professions[tostring(skillLineID)]
    else
        record = self.db.global
    end
    return type(record) == "table" and cleanName(record[role]) or nil
end

function roles:SetRole(role, skillLineID, name)
    if not self:IsMailContextCurrent() then return false, "Mail ruleset could not be verified." end
    if not self.db then return false, "Character roles are unavailable." end
    role = self:NormalizeRole(role, skillLineID)
    if not role then
        return false, "Select a valid character role and profession."
    end

    -- nil/empty text explicitly clears; malformed non-empty names are refused.
    if name ~= nil and not readable(name) then return false, "Invalid character name." end
    if name ~= nil and type(name) ~= "string" then return false, "Invalid character name." end
    local trimmed = name and name:match("^%s*(.-)%s*$") or ""
    local cleaned = trimmed ~= "" and cleanName(name) or nil
    if trimmed ~= "" and not cleaned then return false, "Invalid character name." end
    if EDITION == "forever" and cleaned and not Utilistrasz.mailRecipientPolicy:IsForeverRecipientInScope(
        UtilistraszDB, self.mailScope, characterKey(cleaned)) then
        return false, "This character was remembered in another mail ruleset."
    end

    local record
    if skillLineID then
        local key = tostring(skillLineID)
        record = self.db.professions[key]
        if type(record) ~= "table" then
            record = {}
            self.db.professions[key] = record
        end
    else
        record = self.db.global
    end
    record[role] = cleaned
    if skillLineID and not next(record) then
        self.db.professions[tostring(skillLineID)] = nil
    end
    if self.mailView and type(self.RefreshMailView) == "function" then
        self:RefreshMailView(self.mailView)
    end
    if self.characterSheetView and type(self.RefreshCharacterSheetView) == "function" then
        self:RefreshCharacterSheetView()
    end
    return true
end

-- Crafting destinations are per profession. "primary" is the default; callers
-- may explicitly request the secondary crafter or storage/bank destination.
function roles:ResolveRecipient(skillLineID, purpose)
    if not self.db or not self:IsProfessionAvailable(skillLineID) then return nil end
    local order
    if purpose == "storage" then
        order = {
            { "bank", skillLineID, "profession bank alt" },
            { "bank", nil, "default bank alt" },
            { "primary", skillLineID, "primary crafter" },
            { "secondary", skillLineID, "secondary crafter" },
        }
    elseif purpose == "secondary" then
        order = {
            { "secondary", skillLineID, "secondary crafter" },
            { "primary", skillLineID, "primary crafter fallback" },
            { "bank", skillLineID, "profession bank alt" },
            { "bank", nil, "default bank alt" },
        }
    else
        order = {
            { "primary", skillLineID, "primary crafter" },
            { "secondary", skillLineID, "secondary crafter fallback" },
            { "bank", skillLineID, "profession bank alt" },
            { "bank", nil, "default bank alt" },
        }
    end
    local context = EDITION == "retail" and Utilistrasz.mailRecipientPolicy:CaptureRetailContext()
    if EDITION == "retail" and not context then return nil end
    for _, choice in ipairs(order) do
        local recipient = self:GetMailRole(choice[1], choice[2], context)
        if recipient then return recipient, choice[3] end
    end
    return nil
end

Utilistrasz:RegisterModule(addonName, roles)
