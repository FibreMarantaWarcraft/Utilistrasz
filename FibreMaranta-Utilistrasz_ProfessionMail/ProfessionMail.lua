local addonName, module = ...
local mailPreparation = assert(_G["FibreMaranta-LibMailPreparation-1.0"], "Mail Preparation library must load first")

local TRADE_GOODS_CLASS = 7
local GEM_CLASS = 3
local WEAPON_CLASS = 2
local ARMOR_CLASS = 4
local ENCHANTING_SKILL = 333
local UNCOMMON_QUALITY = 2
local BIND_ON_EQUIP = 2
local BOE_EQUIPMENT_CANDIDATES = { ENCHANTING_SKILL }
local UNSUITABLE_EQUIP_LOC = {
    INVTYPE_BODY = true, INVTYPE_TABARD = true,
    INVTYPE_BAG = true, INVTYPE_QUIVER = true,
}
local RECIPE_CLASS = 9
local DEFAULT_MAX_BAG = 4
local MAX_RECIPIENT_LENGTH = 100

local PROFESSIONS = {
    [129] = "First Aid",
    [164] = "Blacksmithing",
    [165] = "Leatherworking",
    [171] = "Alchemy",
    [182] = "Herbalism",
    [185] = "Cooking",
    [186] = "Mining",
    [197] = "Tailoring",
    [202] = "Engineering",
    [333] = "Enchanting",
    [356] = "Fishing",
    [393] = "Skinning",
    [755] = "Jewelcrafting",
    [773] = "Inscription",
    [794] = "Archaeology",
}

local RETAIL_MAIL_PROFESSIONS = { 164, 165, 171, 185, 197, 202, 333, 755, 773 }
local FOREVER_MAIL_PROFESSIONS = { 164, 165, 171, 185, 197, 202, 333 }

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
local MAIL_PROFESSIONS = EDITION == "forever" and FOREVER_MAIL_PROFESSIONS or RETAIL_MAIL_PROFESSIONS
local FOREVER_PROFESSION_SET = {
    [129] = true, [164] = true, [165] = true, [171] = true,
    [182] = true, [185] = true, [186] = true, [197] = true,
    [202] = true, [333] = true, [356] = true, [393] = true,
}

-- Base profession spell IDs are stable across the supported client families
-- and give us Blizzard's own profession artwork without shipping textures.
local PROFESSION_SPELLS = {
    [164] = 2018,  -- Blacksmithing
    [165] = 2108,  -- Leatherworking
    [171] = 2259,  -- Alchemy
    [185] = 2550,  -- Cooking
    [197] = 3908,  -- Tailoring
    [202] = 4036,  -- Engineering
    [333] = 7411,  -- Enchanting
    [755] = 25229, -- Jewelcrafting
    [773] = 45357, -- Inscription
}
local FALLBACK_PROFESSION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local MAIL_PROFESSION_SET = {}
for _, skillLineID in ipairs(MAIL_PROFESSIONS) do
    MAIL_PROFESSION_SET[skillLineID] = true
end

-- Only categories with a single strong destination are automatic. Shared raw
-- materials are deliberately left unassigned until the player chooses once.
local DEFAULT_SUBCLASS_ROUTES = {
    [1] = 202, -- Parts -> Engineering
    [4] = 755, -- Jewelcrafting
    [5] = 197, -- Cloth -> Tailoring
    [6] = 165, -- Leather -> Leatherworking
    [8] = 185, -- Cooking
    [12] = 333, -- Enchanting
    [16] = 773, -- Inscription
}

local SHARED_SUBCLASS_ROUTES = {
    [7] = { 164, 202, 755 }, -- Metal & Stone
    [9] = { 171, 773 }, -- Herbs
}

-- Forever's mineable raw gems are Trade Goods / Other (often subclass 0 or 11),
-- NOT the item-class 3 socket gems or Retail's Jewelcrafting materials. A
-- subclass-only lookup therefore misses them completely. These item IDs and
-- candidate crafts are based on Forever client recipe reagents (1.60.1.70938):
-- https://tierhall.app/wow/items/1210
-- https://tierhall.app/wow/items/1529
-- https://raiddex.com/en/wow-forever/items/blue-sapphire
-- https://foreverdiff.com/items/arcane-crystal-12363/
-- Only a verified single-profession candidate may route automatically.
-- Otherwise leave gems unassigned for an explicit per-item decision.
local FOREVER_GEM_CANDIDATES = {
    [774] = { 164, 202 },                  -- Malachite
    [818] = { 164, 202 },                  -- Tigerseye
    [1206] = { 164, 165, 202 },            -- Moss Agate
    [1210] = { 164, 165, 197, 202, 333 }, -- Shadowgem
    [1529] = { 164, 165, 197, 202 },      -- Jade
    [1705] = { 164, 202 },                -- Lesser Moonstone
    [3864] = { 164, 165, 197, 202 },      -- Citrine
    [7909] = { 164, 202, 333 },           -- Aquamarine
    [7910] = { 164, 197, 202 },           -- Star Ruby
    [12361] = { 164, 165, 202, 333 },     -- Blue Sapphire
    [12363] = { 171, 202, 333 },          -- Arcane Crystal
    [12364] = { 164, 165, 197, 202 },     -- Huge Emerald
    [12799] = { 164, 165, 202 },          -- Large Opal
    [12800] = { 164, 165, 197, 202 },     -- Azerothian Diamond
}

-- Some real Forever crafting reagents are filed as Trade Goods / Other (11)
-- rather than Parts, Leather, Herbs, or another meaningful subclass. List
-- only item IDs with independently verifiable profession recipes; never
-- treat the entire "Other" subclass (which contains ordinary loot) as
-- crafting material. Multiple uses remain unassigned until chosen.
-- Forever client 1.60.1.70938 recipe records:
-- https://tierhall.app/wow/items/5635  (Sharp Claw: Blacksmithing, Alchemy)
-- https://zephras.com/forever/enUS/item/5637/ (Large Fang: five professions)
-- Sharp Claw can ALSO be needed for the Barbaric Battlements quest. Routing
-- must never implicitly send the player's quest requirements away.
local FOREVER_OTHER_REAGENT_CANDIDATES = {
    [5635] = { 164, 171 },                -- Sharp Claw
    [5637] = { 164, 165, 171, 185, 333 }, -- Large Fang
}

local function getForeverReagentCandidates(itemID)
    return FOREVER_GEM_CANDIDATES[itemID]
        or FOREVER_OTHER_REAGENT_CANDIDATES[itemID]
end

-- Recipe item subclasses are profession-specific. The names players use vary
-- (plans, patterns, schematics, formulas, recipes, designs, techniques), but
-- class 9 + subclass is stable and avoids guessing from localized item names.
local RECIPE_SUBCLASS_ROUTES = {
    [1] = 165, -- Leatherworking
    [2] = 197, -- Tailoring
    [3] = 202, -- Engineering
    [4] = 164, -- Blacksmithing
    [5] = 185, -- Cooking
    [6] = 171, -- Alchemy
    [8] = 333, -- Enchanting
    [10] = 755, -- Jewelcrafting
    [11] = 773, -- Inscription
}

-- Route tables are shared source, but only professions available in this
-- packaged client may be offered. A shared category that becomes unambiguous
-- after filtering is safe to route automatically.
for subClassID, skillLineID in pairs(DEFAULT_SUBCLASS_ROUTES) do
    if not MAIL_PROFESSION_SET[skillLineID] then DEFAULT_SUBCLASS_ROUTES[subClassID] = nil end
end
for subClassID, skillLineID in pairs(RECIPE_SUBCLASS_ROUTES) do
    if not MAIL_PROFESSION_SET[skillLineID] then RECIPE_SUBCLASS_ROUTES[subClassID] = nil end
end
for subClassID, candidates in pairs(SHARED_SUBCLASS_ROUTES) do
    local available = {}
    for _, skillLineID in ipairs(candidates) do
        if MAIL_PROFESSION_SET[skillLineID] then available[#available + 1] = skillLineID end
    end
    if #available == 0 then
        SHARED_SUBCLASS_ROUTES[subClassID] = nil
    elseif #available == 1 then
        SHARED_SUBCLASS_ROUTES[subClassID] = nil
        DEFAULT_SUBCLASS_ROUTES[subClassID] = available[1]
    else
        SHARED_SUBCLASS_ROUTES[subClassID] = available
    end
end

local function readable(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then
            return false
        end
    end
    return true
end

local function cleanRecipient(name)
    if not readable(name) or type(name) ~= "string" then
        return nil
    end
    name = name:match("^%s*(.-)%s*$")
    if name == "" or #name > MAX_RECIPIENT_LENGTH or name:find("[%c|]") then
        return nil
    end
    return name
end

local function recipientKey(name)
    name = cleanRecipient(name)
    return name and string.lower(name) or nil
end

local function composeLocalMailName(name, second)
    name = cleanRecipient(name)
    second = cleanRecipient(second)
    if not name then return nil end
    if not second then return name end

    if EDITION == "forever" then
        -- Forever's second UnitName/UnitFullName return is the surname, not a
        -- realm. Preserve the two-part character name instead of applying the
        -- Retail Character-Realm convention.
        return cleanRecipient(name .. " " .. second)
    end

    if not name:find("-", 1, true) then
        return cleanRecipient(name .. "-" .. second)
    end
    return name
end

local function mergeProfessionRecords(target, source)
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
        for _, field in ipairs({ "name", "surname", "realm", "mailName", "ownCharacter", "lastSeen" }) do
            if source[field] ~= nil then target[field] = source[field] end
        end
    else
        target.ownCharacter = target.ownCharacter or source.ownCharacter
    end
    return target
end

local function safeTime()
    if type(time) == "function" then
        local ok, value = pcall(time)
        if ok and readable(value) and type(value) == "number" then
            return value
        end
    end
end

local function say(message)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff80d4ffUtilistrasz Profession Mail:|r " .. message)
    elseif type(print) == "function" then
        print("Utilistrasz Profession Mail: " .. message)
    end
end

local function contains(values, wanted)
    for _, value in ipairs(values or {}) do
        if value == wanted then return true end
    end
    return false
end

-- Gear with different random suffixes can share an itemID. Route by exact
-- item-string variant rather than sending every future copy of that itemID.
-- This key is only held in memory, never in account SavedVariables.
local function equipmentLinkKey(link)
    if not readable(link) or type(link) ~= "string" or #link > 512 then return nil end
    local key = link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|]+)$")
    if not key or #key > 220 or not key:match("^item:%d+") then return nil end
    return key
end

local feature = {
    professions = PROFESSIONS,
    mailProfessions = MAIL_PROFESSIONS,
    edition = EDITION,
    status = nil,
}
module.feature = feature

function feature:SelectMailContext(ready)
    local context, scope = Utilistrasz.mailRecipientPolicy:GetStorage(UtilistraszDB, EDITION, ready)
    if self.mailContext == context then return end
    self.mailContext, self.mailScope = context, scope
    self.activeMail = nil
    self.localCharacter, self.localCharacterKey = nil, nil
    local database = context.professionMail
    if type(database) ~= "table" then
        database = {}
        context.professionMail = database
    end
    database.schema = 2
    database.characters = type(database.characters) == "table" and database.characters or {}
    database.lastRecipient = type(database.lastRecipient) == "table" and database.lastRecipient or {}
    database.lastRecipientByDestination = type(database.lastRecipientByDestination) == "table"
        and database.lastRecipientByDestination or {}
    database.itemRoutes = type(database.itemRoutes) == "table" and database.itemRoutes or {}
    database.itemDestinations = type(database.itemDestinations) == "table"
        and database.itemDestinations or {}
    self.database = database
    self.confirmedSentHeader = nil -- transient permission, never SavedVariables
    -- An explicit BoE gear decision lasts only while that exact item variant
    -- remains in the bags. Never persist a high-value equipment auto-route.
    self.equipmentRoutes = {}
    self.equipmentDestinations = {}
    if EDITION == "forever" and database.nameFormatVersion ~= 2 then
        self:MigrateForeverLegacyNames()
        database.nameFormatVersion = 2
    end
    self.bagSnapshot = {}
end

function feature:Enable()
    if type(UtilistraszDB) ~= "table" then return end
    self:SelectMailContext(type(IsLoggedIn) == "function" and IsLoggedIn())
    local events = CreateFrame("Frame")
    events:RegisterEvent("MAIL_SHOW")
    events:RegisterEvent("MAIL_CLOSED")
    events:RegisterEvent("MAIL_SEND_SUCCESS")
    events:RegisterEvent("MAIL_FAILED")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("PLAYER_LOGIN")
    self:RegisterOptionalEvent(events, "SKILL_LINES_CHANGED")
    self:RegisterOptionalEvent(events, "TRADE_SKILL_UPDATE")
    events:SetScript("OnEvent", function(_, event)
        self:OnEvent(event)
    end)
    self.events = events

    if type(IsLoggedIn) == "function" and IsLoggedIn() then
        self:ObserveLocalProfessions()
    end
end

function feature:RegisterOptionalEvent(frame, event)
    if not frame or type(frame.RegisterEvent) ~= "function" then
        return false
    end
    local ok = pcall(frame.RegisterEvent, frame, event)
    return ok
end

function feature:OnEvent(event)
    if event == "PLAYER_LOGIN" then
        self:SelectMailContext(true)
        self:ObserveLocalProfessions()
        if self.events then
            self.events:UnregisterEvent("PLAYER_LOGIN")
        end
    elseif event == "SKILL_LINES_CHANGED" or event == "TRADE_SKILL_UPDATE" then
        self:ObserveLocalProfessions()
        self:RefreshProfessionListIfVisible()
    elseif event == "MAIL_SHOW" then
        self:SelectMailContext(true)
        self.confirmedSentHeader = nil
        self:ObserveLocalProfessions()
        self:RefreshBagSnapshot()
        self:InstallMailboxUI()
        self:RefreshProfessionListIfVisible()
    elseif event == "MAIL_CLOSED" then
        self.activeMail = nil
        self.confirmedSentHeader = nil
        self.status = nil
        self:HideProfessionPanel()
    elseif event == "BAG_UPDATE_DELAYED" then
        if self:IsMailboxOpen() then
            self:RefreshBagSnapshot()
            local tabs = _G.LibTabsMail
            if tabs and type(tabs.RefreshTab) == "function" then
                -- A late native mail/bag event can hide the selected overlay.
                -- RefreshTab repairs its visibility as well as its content.
                tabs:RefreshTab("utilistrasz.professionmail", "bag_update")
            else
                self:RefreshProfessionListIfVisible()
            end
        end
    elseif event == "MAIL_SEND_SUCCESS" then
        if self.activeMail and self.confirmedSentHeader then return end
        if self.activeMail then
            -- A successful Blizzard send (not preparation) is the only proof
            -- that we may later clear our own leftover recipient/subject.
            self.confirmedSentHeader = {
                recipient = self.activeMail.recipient,
                subject = "Materials: " .. self:GetProfessionName(self.activeMail.profession),
            }
        end
        self:ContinueAfterSuccessfulSend()
    elseif event == "MAIL_FAILED" then
        self.confirmedSentHeader = nil
        if self.activeMail then
            self.status = "Mail was not sent. The prepared draft is still yours to review."
        end
    end
end

function feature:IsProfessionSupported(skillLineID)
    if type(skillLineID) ~= "number" then return false end
    return EDITION ~= "forever" or FOREVER_PROFESSION_SET[skillLineID] == true
end

function feature:GetProfessionIcon(skillLineID)
    local character = self.localCharacter
    local observed = character and character.professions and character.professions[skillLineID]
    if type(observed) == "table" and readable(observed.icon)
        and (type(observed.icon) == "number" or type(observed.icon) == "string") then
        return observed.icon
    end

    local spellID = PROFESSION_SPELLS[skillLineID]
    if spellID and type(GetSpellTexture) == "function" then
        local ok, texture = pcall(GetSpellTexture, spellID)
        if ok and readable(texture)
            and (type(texture) == "number" or (type(texture) == "string" and texture ~= "")) then
            return texture
        end
    end
    return FALLBACK_PROFESSION_ICON
end

function feature:GetProfessionName(skillLineID)
    if C_TradeSkillUI and type(C_TradeSkillUI.GetProfessionInfoBySkillLineID) == "function" then
        local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, skillLineID)
        if ok and readable(info) and type(info) == "table"
            and readable(info.professionName) and type(info.professionName) == "string"
            and info.professionName ~= "" then
            return info.professionName
        end
    end
    return PROFESSIONS[skillLineID] or ("Profession " .. tostring(skillLineID))
end

function feature:DetectProfessions()
    local detected = {}

    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local ok, indexes = pcall(function()
            return { GetProfessions() }
        end)
        if ok and type(indexes) == "table" then
            -- GetProfessions can be sparse (an unlearned first profession is nil).
            for position = 1, 5 do
                local index = indexes[position]
                if readable(index) and type(index) == "number" then
                    local infoOK, name, icon, skillLevel, maxSkillLevel, _, _, skillLineID =
                        pcall(GetProfessionInfo, index)
                    if infoOK and readable(skillLineID) and type(skillLineID) == "number"
                        and self:IsProfessionSupported(skillLineID) then
                        detected[skillLineID] = {
                            name = readable(name) and type(name) == "string" and name or self:GetProfessionName(skillLineID),
                            icon = readable(icon) and type(icon) == "number" and icon or nil,
                            skillLevel = readable(skillLevel) and type(skillLevel) == "number" and skillLevel or nil,
                            maxSkillLevel = readable(maxSkillLevel) and type(maxSkillLevel) == "number" and maxSkillLevel or nil,
                        }
                    end
                end
            end
            if next(detected) then
                return detected, true
            end
        end
    end

    if type(GetNumSkillLines) ~= "function" or type(GetSkillLineInfo) ~= "function" then
        return detected, false
    end

    local localized = {}
    for skillLineID in pairs(PROFESSIONS) do
        if self:IsProfessionSupported(skillLineID) then
            localized[string.lower(self:GetProfessionName(skillLineID))] = skillLineID
            localized[string.lower(PROFESSIONS[skillLineID])] = skillLineID
        end
    end

    local ok, count = pcall(GetNumSkillLines)
    if not ok or not readable(count) or type(count) ~= "number" then
        return detected, false
    end

    local complete = true
    for index = 1, math.min(math.floor(count), 200) do
        local infoOK, name, header, _, skillLevel, _, _, maxSkillLevel = pcall(GetSkillLineInfo, index)
        if not infoOK or not readable(name) or not readable(header) then
            complete = false
        elseif type(name) == "string" and not header then
            local skillLineID = localized[string.lower(name)]
            if skillLineID then
                detected[skillLineID] = {
                    name = name,
                    skillLevel = readable(skillLevel) and type(skillLevel) == "number" and skillLevel or nil,
                    maxSkillLevel = readable(maxSkillLevel) and type(maxSkillLevel) == "number" and maxSkillLevel or nil,
                }
            end
        end
    end

    return detected, complete
end

function feature:MigrateForeverLegacyNames()
    if EDITION ~= "forever" or not self.database then return 0 end

    local characters = self.database.characters
    local migrations = {}
    for key, record in pairs(characters) do
        if type(record) == "table" and record.ownCharacter then
            local first = cleanRecipient(record.name)
            local surname = cleanRecipient(record.surname or record.realm)
            local oldMailName = cleanRecipient(record.mailName)
            local expectedOld = first and surname and cleanRecipient(first .. "-" .. surname) or nil
            local newMailName = first and surname and cleanRecipient(first .. " " .. surname) or nil
            if oldMailName and expectedOld and newMailName
                and string.lower(oldMailName) == string.lower(expectedOld)
                and string.lower(oldMailName) ~= string.lower(newMailName) then
                migrations[#migrations + 1] = {
                    oldKey = key,
                    oldMailName = oldMailName,
                    newMailName = newMailName,
                    first = first,
                    surname = surname,
                    record = record,
                }
            end
        end
    end

    local changed = 0
    for _, migration in ipairs(migrations) do
        local oldKey = migration.oldKey
        local newKey = recipientKey(migration.newMailName)
        local record = migration.record
        if newKey then
            record.name = migration.first
            record.surname = migration.surname
            record.realm = nil
            record.mailName = migration.newMailName

            if newKey ~= oldKey then
                local target = characters[newKey]
                if type(target) == "table" and target ~= record then
                    target = mergeProfessionRecords(target, record)
                    target.name = migration.first
                    target.surname = migration.surname
                    target.realm = nil
                    target.mailName = migration.newMailName
                    target.ownCharacter = true
                    characters[newKey] = target
                else
                    characters[newKey] = record
                end
                characters[oldKey] = nil
            end

            for skillLineID, recipient in pairs(self.database.lastRecipient) do
                local cleaned = cleanRecipient(recipient)
                if cleaned and string.lower(cleaned) == string.lower(migration.oldMailName) then
                    self.database.lastRecipient[skillLineID] = migration.newMailName
                end
            end

            local roles = Utilistrasz and Utilistrasz.characterRoles
            if roles and type(roles.MigrateCharacterMailName) == "function" then
                pcall(roles.MigrateCharacterMailName, roles,
                    migration.oldMailName, migration.newMailName)
            end
            changed = changed + 1
        end
    end
    return changed
end

function feature:GetLocalCharacter()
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

    name = cleanRecipient(name)
    if not name then return nil end

    local mailName = composeLocalMailName(name, second)
    if EDITION == "forever" and not second and type(GetUnitName) == "function" then
        local ok, full = pcall(GetUnitName, "player", true)
        if ok then mailName = cleanRecipient(full) or mailName end
    end
    if not mailName then return nil end

    local realm, surname
    if EDITION == "forever" then
        surname = second
    else
        realm = second
    end
    return name, realm, mailName, recipientKey(mailName), surname
end

function feature:ObserveLocalProfessions()
    if not Utilistrasz.mailRecipientPolicy:IsCurrentScope(self.mailScope) then return end
    if not self.database then
        return
    end
    local name, realm, mailName, key, surname = self:GetLocalCharacter()
    if not key then
        return
    end

    local characters = self.database.characters
    local record = characters[key]
    if type(record) ~= "table" then
        record = { professions = {} }
        characters[key] = record
    end
    record.name = name
    record.realm = realm
    record.surname = surname
    record.mailName = mailName
    record.ownCharacter = true
    record.lastSeen = safeTime()
    if EDITION == "retail" then Utilistrasz.mailRecipientPolicy:ObserveRetailCharacter(record) end
    record.professions = type(record.professions) == "table" and record.professions or {}

    local detected, complete = self:DetectProfessions()
    -- An unavailable API is not proof that a character unlearned everything.
    -- Preserve prior observations on failed scans and incomplete modern data.
    if complete then
        for skillLineID, profession in pairs(record.professions) do
            if type(profession) == "table" then
                profession.observed = nil
                if not profession.manual then
                    record.professions[skillLineID] = nil
                end
            end
        end
    end
    for skillLineID, info in pairs(detected) do
        local profession = record.professions[skillLineID]
        if type(profession) ~= "table" then
            profession = {}
            record.professions[skillLineID] = profession
        end
        profession.observed = true
        profession.name = info.name or self:GetProfessionName(skillLineID)
        profession.icon = info.icon
        profession.skillLevel = info.skillLevel
        profession.maxSkillLevel = info.maxSkillLevel
    end
    self.localCharacterKey = key
    self.localCharacter = record

    local roles = Utilistrasz and Utilistrasz.characterRoles
    if roles and type(roles.ObserveProfessions) == "function" then
        pcall(roles.ObserveProfessions, roles, mailName, record.professions)
    end
end

function feature:AssignProfession(recipient, skillLineID, rememberLast)
    if not Utilistrasz.mailRecipientPolicy:IsCurrentScope(self.mailScope) then
        return false, "Mail ruleset could not be verified."
    end
    recipient = cleanRecipient(recipient)
    skillLineID = tonumber(skillLineID)
    if not recipient or not MAIL_PROFESSION_SET[skillLineID] then
        return false, "Choose a valid recipient and crafting profession."
    end
    local key = recipientKey(recipient)
    if EDITION == "forever" and not Utilistrasz.mailRecipientPolicy:IsForeverRecipientInScope(
        UtilistraszDB, self.mailScope, key) then
        return false, "This character was remembered in another mail ruleset."
    end
    local record = self.database.characters[key]
    if type(record) ~= "table" then
        record = { name = recipient, mailName = recipient, professions = {} }
        self.database.characters[key] = record
    end
    record.name = record.name or recipient
    record.mailName = recipient
    record.professions = type(record.professions) == "table" and record.professions or {}
    local profession = record.professions[skillLineID]
    if type(profession) ~= "table" then
        profession = {}
        record.professions[skillLineID] = profession
    end
    profession.manual = true
    profession.name = self:GetProfessionName(skillLineID)
    if rememberLast ~= false then
        self.database.lastRecipient[tostring(skillLineID)] = recipient
    end
    return true
end

function feature:ForgetProfession(recipient, skillLineID)
    local key = recipientKey(recipient)
    local record = key and self.database.characters[key]
    local profession = record and record.professions and record.professions[skillLineID]
    if not profession then
        return false
    end
    profession.manual = nil
    if not profession.observed then
        record.professions[skillLineID] = nil
    end
    return true
end

function feature:CanMailRecipient(name, context)
    local policy = Utilistrasz.mailRecipientPolicy
    if not policy:IsCurrentScope(self.mailScope) then return false end
    name = cleanRecipient(name)
    if not name then return false end
    if EDITION == "forever" then
        return policy:CanMailForever(self.mailScope)
            and policy:IsForeverRecipientInScope(UtilistraszDB, self.mailScope, recipientKey(name))
    end
    context = context or policy:CaptureRetailContext()
    if not context then return false end
    local key = policy:RetailRecipientKey(name, context, false)
    if not key then return false end
    local record = self.database.characters[key]
    if policy:CanMailRetail(name, record, context) then return true end
    local roles = Utilistrasz.characterRoles
    return roles and type(roles.CanMailRecipient) == "function"
        and roles:CanMailRecipient(name, context) or false
end

function feature:GetRecipients(skillLineID)
    local rows = {}
    if not Utilistrasz.mailRecipientPolicy:IsCurrentScope(self.mailScope) then return rows end
    local policy = Utilistrasz.mailRecipientPolicy
    if EDITION == "forever" and not policy:CanMailForever(self.mailScope) then return rows end
    local context = EDITION == "retail" and policy:CaptureRetailContext()
    if EDITION == "retail" and not context then return rows end
    for key, record in pairs(self.database.characters) do
        if key ~= self.localCharacterKey and type(record) == "table" and type(record.professions) == "table"
            and record.professions[skillLineID] then
            local mailName = cleanRecipient(record.mailName or record.name)
            local eligible = mailName and (EDITION == "forever"
                and policy:IsForeverRecipientInScope(UtilistraszDB, self.mailScope, key)
                or EDITION == "retail" and self:CanMailRecipient(mailName, context))
            if eligible then
                rows[#rows + 1] = {
                    key = key,
                    name = record.name or mailName,
                    mailName = mailName,
                    ownCharacter = record.ownCharacter == true,
                }
            end
        end
    end
    table.sort(rows, function(a, b)
        return string.lower(a.mailName) < string.lower(b.mailName)
    end)
    return rows
end

function feature:NormalizeDestination(destination)
    if destination == nil or destination == "crafting" then return "primary" end
    if destination == "primary" or destination == "secondary" or destination == "storage" then
        return destination
    end
end

function feature:GetLastRecipient(skillLineID, purpose)
    purpose = self:NormalizeDestination(purpose)
    if not purpose or not Utilistrasz.mailRecipientPolicy:IsCurrentScope(self.mailScope) then return nil end

    -- Central Character Management is authoritative. Local Profession Mail
    -- addresses remain fallbacks so the companion can still work independently.
    local roles = Utilistrasz and Utilistrasz.characterRoles
    if roles and type(roles.ResolveRecipient) == "function" then
        local ok, name, source = pcall(roles.ResolveRecipient, roles, skillLineID, purpose)
        if ok then
            name = cleanRecipient(name)
            if name and self:CanMailRecipient(name) then
                return name, type(source) == "string" and source or "character role"
            end
        end
    end

    local key = tostring(skillLineID)
    local byDestination = self.database.lastRecipientByDestination[key]
    local fallback = type(byDestination) == "table" and cleanRecipient(byDestination[purpose]) or nil
    if fallback and self:CanMailRecipient(fallback) then return fallback, "last used" end
    if purpose == "primary" then
        fallback = cleanRecipient(self.database.lastRecipient[key])
        if fallback and self:CanMailRecipient(fallback) then return fallback, "last used" end
    end
end

function feature:SetLastRecipient(skillLineID, recipient, purpose)
    if not Utilistrasz.mailRecipientPolicy:IsCurrentScope(self.mailScope) then return false end
    recipient = cleanRecipient(recipient)
    purpose = self:NormalizeDestination(purpose)
    if not recipient or not purpose or not MAIL_PROFESSION_SET[skillLineID] then return false end
    if EDITION == "forever" and not Utilistrasz.mailRecipientPolicy:IsForeverRecipientInScope(
        UtilistraszDB, self.mailScope, recipientKey(recipient)) then return false end

    local key = tostring(skillLineID)
    local record = self.database.lastRecipientByDestination[key]
    if type(record) ~= "table" then
        record = {}
        self.database.lastRecipientByDestination[key] = record
    end
    record[purpose] = recipient
    if purpose == "primary" then
        self.database.lastRecipient[key] = recipient -- compatibility with the first preview
    end
    return true
end

function feature:GetBagMaxIndex()
    local maximum = tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(NUM_BAG_SLOTS) or DEFAULT_MAX_BAG
    if maximum < 0 then maximum = DEFAULT_MAX_BAG end
    return math.min(math.floor(maximum), 5)
end

function feature:GetBagSlotCount(bag)
    if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
        local ok, value = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and readable(value) and type(value) == "number" then
            return math.max(0, math.floor(value))
        end
    elseif type(GetContainerNumSlots) == "function" then
        local ok, value = pcall(GetContainerNumSlots, bag)
        if ok and readable(value) and type(value) == "number" then
            return math.max(0, math.floor(value))
        end
    end
    return 0
end

function feature:GetBagItem(bag, slot)
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and readable(info) and type(info) == "table" and readable(info.itemID) then
            return {
                itemID = info.itemID,
                count = readable(info.stackCount) and info.stackCount or 1,
                locked = readable(info.isLocked) and info.isLocked == true,
                bound = readable(info.isBound) and info.isBound == true,
                boundKnown = readable(info.isBound) and type(info.isBound) == "boolean",
                link = readable(info.hyperlink) and info.hyperlink or nil,
            }
        end
    elseif type(GetContainerItemInfo) == "function" then
        local ok, _, count, locked, _, _, _, link, _, _, itemID, bound = pcall(GetContainerItemInfo, bag, slot)
        if ok and readable(itemID) and type(itemID) == "number" then
            return {
                itemID = itemID,
                count = readable(count) and count or 1,
                locked = readable(locked) and locked == true,
                bound = readable(bound) and bound == true,
                boundKnown = readable(bound) and type(bound) == "boolean",
                link = readable(link) and link or nil,
            }
        end
    end
end

function feature:GetItemClass(itemID)
    local getter
    if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        getter = C_Item.GetItemInfoInstant
    elseif type(GetItemInfoInstant) == "function" then
        getter = GetItemInfoInstant
    end
    if not getter then
        return nil
    end
    local ok, _, _, _, _, _, classID, subClassID = pcall(getter, itemID)
    if ok and readable(classID) and readable(subClassID)
        and type(classID) == "number" and type(subClassID) == "number" then
        return classID, subClassID
    end
end

-- The cached full item-link metadata is required: quality >= green, actual
-- weapon/armour equipment slot and bindType == BoE. Bag isBound must be
-- explicitly false; missing/secret binding metadata is NOT a safe assumption.
-- We deliberately do not guess from colour, tooltip words or item class alone.
function feature:GetBoEEquipmentQuality(item)
    if EDITION ~= "forever" or not item or item.boundKnown ~= true or item.bound then
        return nil
    end
    local key = equipmentLinkKey(item.link)
    -- The item's reported bag ID and the full-link ID must agree. Otherwise
    -- cached link metadata could describe a different weapon or armour piece.
    if not key or type(item.itemID) ~= "number"
        or tonumber(key:match("^item:(%d+)")) ~= item.itemID then
        return nil
    end

    local getter
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        getter = C_Item.GetItemInfo
    elseif type(GetItemInfo) == "function" then
        getter = GetItemInfo
    end
    if not getter then return nil end

    local ok, quality, equipLoc, bindType = pcall(function()
        local _, _, itemQuality, _, _, _, _, _, location, _, _, _, _, binding = getter(item.link)
        return itemQuality, location, binding
    end)
    if not ok or not readable(quality) or not readable(equipLoc) or not readable(bindType)
        or type(quality) ~= "number" or quality < UNCOMMON_QUALITY
        or type(equipLoc) ~= "string" or equipLoc == ""
        or UNSUITABLE_EQUIP_LOC[equipLoc] or bindType ~= BIND_ON_EQUIP then
        return nil
    end
    return quality, key
end

function feature:GetItemIcon(itemID)
    itemID = tonumber(itemID)
    if not itemID then return "Interface\\Icons\\INV_Misc_QuestionMark" end

    if C_Item and type(C_Item.GetItemIconByID) == "function" then
        local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
        if ok and readable(icon)
            and (type(icon) == "number" or (type(icon) == "string" and icon ~= "")) then
            return icon
        end
    end

    if type(GetItemIcon) == "function" then
        local ok, icon = pcall(GetItemIcon, itemID)
        if ok and readable(icon)
            and (type(icon) == "number" or (type(icon) == "string" and icon ~= "")) then
            return icon
        end
    end

    local getter
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        getter = C_Item.GetItemInfo
    elseif type(GetItemInfo) == "function" then
        getter = GetItemInfo
    end
    if getter then
        local ok, _, _, _, _, _, _, _, _, _, icon = pcall(getter, itemID)
        if ok and readable(icon)
            and (type(icon) == "number" or (type(icon) == "string" and icon ~= "")) then
            return icon
        end
    end

    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function feature:GetItemName(itemID, link)
    local getter
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        getter = C_Item.GetItemInfo
    elseif type(GetItemInfo) == "function" then
        getter = GetItemInfo
    end
    if getter then
        local ok, name = pcall(getter, itemID)
        if ok and readable(name) and type(name) == "string" and name ~= "" then
            return name
        end
    end
    if readable(link) and type(link) == "string" then
        local name = link:match("%[([^%]]+)%]")
        if name then return name end
    end
    return "Item " .. tostring(itemID)
end

function feature:GetExplicitItemRoute(itemID, equipmentLink)
    if equipmentLink ~= nil then
        local key = equipmentLinkKey(equipmentLink)
        return key and self.equipmentRoutes
            and self.equipmentRoutes[key] == ENCHANTING_SKILL
            and ENCHANTING_SKILL or nil
    end
    local route = self.database.itemRoutes[tostring(itemID)]
    route = tonumber(route)
    return MAIL_PROFESSION_SET[route] and route or nil
end

function feature:GetItemDestination(itemID, equipmentLink)
    if equipmentLink ~= nil then
        local key = equipmentLinkKey(equipmentLink)
        return key and self.equipmentDestinations
            and self.equipmentDestinations[key] == "secondary"
            and "secondary" or "primary"
    end
    local destination = self.database.itemDestinations[tostring(itemID)]
    return destination == "secondary" and "secondary" or "primary"
end

function feature:SetItemDestination(itemID, destination, equipmentLink)
    itemID = tonumber(itemID)
    destination = self:NormalizeDestination(destination)
    if not itemID or itemID <= 0 or (destination ~= "primary" and destination ~= "secondary") then
        return false
    end

    itemID = math.floor(itemID)
    if equipmentLink ~= nil then
        local key = equipmentLinkKey(equipmentLink)
        if not key or not self.equipmentRoutes[key] then return false end
        self.equipmentDestinations[key] = destination == "secondary" and "secondary" or nil
        self:UpdateSnapshotDestination(itemID, destination, key)
        return true
    end
    local key = tostring(itemID)
    self.database.itemDestinations[key] = destination == "secondary" and "secondary" or nil

    -- Target changes do not alter bag contents, classification, profession
    -- ownership, lock state or stack counts. Keep the current snapshot hot
    -- instead of re-querying every container slot for a presentation-only
    -- Primary/Secondary switch.
    self:UpdateSnapshotDestination(itemID, destination)
    return true
end

function feature:UpdateSnapshotDestination(itemID, destination, equipmentKey)
    local changed = 0
    for _, item in ipairs(self.bagSnapshot or {}) do
        if item.itemID == itemID and (
            (equipmentKey ~= nil and item.kind == "equipment" and item.linkKey == equipmentKey)
            or (equipmentKey == nil and item.kind ~= "equipment")) then
            item.destination = destination
            changed = changed + 1
        end
    end
    return changed
end

function feature:GetItemRoute(itemID, subClassID)
    local explicit = self:GetExplicitItemRoute(itemID)
    if explicit then return explicit end

    if EDITION == "forever" then
        local candidates = getForeverReagentCandidates(itemID)
        if candidates then
            -- Shared or quest-relevant reagents are not assigned from their
            -- broad subclass or from mere presence in a recipe catalogue.
            return #candidates == 1 and candidates[1] or nil
        end
    end

    return DEFAULT_SUBCLASS_ROUTES[subClassID]
end

-- Report only competing routes known to Profession Mail, not an exhaustive
-- catalogue of all possible crafting uses. Unknown metadata or scope is nil.
function feature:GetClassMailConflict(itemID, scope)
    local policy = Utilistrasz.mailRecipientPolicy
    if EDITION ~= "forever" or scope ~= self.mailScope or not policy:CanMailForever(scope)
        or type(self.database) ~= "table" or type(self.database.itemRoutes) ~= "table" then return nil end
    if type(itemID) ~= "number" or itemID <= 0 or itemID ~= math.floor(itemID) then return nil end
    if self.database.itemRoutes[tostring(itemID)] ~= nil then return true end
    local classID, subClassID = self:GetItemClass(itemID)
    if classID == nil then return nil end
    if getForeverReagentCandidates(itemID) then return true end
    if classID == TRADE_GOODS_CLASS then
        return self:GetItemRoute(itemID, subClassID) ~= nil or SHARED_SUBCLASS_ROUTES[subClassID] ~= nil
    end
    if classID == RECIPE_CLASS then return true end
    if classID == ARMOR_CLASS or classID == WEAPON_CLASS then return true end
    return false
end

-- Explicit route arbitration for equipment, not the broad reagent conflict
-- predicate. No automatic disenchant route is inferred merely from BoE quality.
function feature:GetUpgradeMailConflict(itemID, link, scope)
    local policy = Utilistrasz.mailRecipientPolicy
    if EDITION ~= "forever" or type(policy) ~= "table" or scope ~= self.mailScope
        or not policy:CanMailForever(scope) or type(self.database) ~= "table"
        or type(self.database.itemRoutes) ~= "table" or type(self.equipmentRoutes) ~= "table"
        or type(itemID) ~= "number" or itemID <= 0 or itemID ~= math.floor(itemID) then return nil end
    local key = equipmentLinkKey(link)
    if not key or tonumber(key:match("^item:(%d+)")) ~= itemID then return nil end
    local class = self:GetItemClass(itemID)
    if class ~= ARMOR_CLASS and class ~= WEAPON_CLASS then return nil end
    if self.database.itemRoutes[tostring(itemID)] ~= nil or self.equipmentRoutes[key] ~= nil then
        return true
    end
    -- Active preparation cannot establish an unclaimed item; no new authority.
    if self.activeMail then return nil end
    return false
end

function feature:GetRecipeRoute(subClassID)
    subClassID = tonumber(subClassID)
    return subClassID and RECIPE_SUBCLASS_ROUTES[subClassID] or nil
end

function feature:SetItemRoute(itemID, skillLineID, equipmentLink)
    itemID, skillLineID = tonumber(itemID), tonumber(skillLineID)
    if not itemID or itemID <= 0 or not MAIL_PROFESSION_SET[skillLineID] then
        return false
    end
    if equipmentLink ~= nil then
        local key = equipmentLinkKey(equipmentLink)
        if skillLineID ~= ENCHANTING_SKILL or not key then return false end
        -- Only currently verified bag equipment can be opted into routing.
        local found = false
        for _, item in ipairs(self.bagSnapshot or {}) do
            if item.kind == "equipment" and item.itemID == itemID and item.linkKey == key then
                found = true
                break
            end
        end
        if not found then return false end
        self.equipmentRoutes[key] = skillLineID
        self:RefreshBagSnapshot()
        return true
    end
    self.database.itemRoutes[tostring(math.floor(itemID))] = skillLineID
    self:RefreshBagSnapshot()
    return true
end

function feature:ClearItemRoute(itemID, equipmentLink)
    itemID = tonumber(itemID)
    if not itemID then return false end
    if equipmentLink ~= nil then
        local key = equipmentLinkKey(equipmentLink)
        if not key then return false end
        self.equipmentRoutes[key] = nil
        self.equipmentDestinations[key] = nil
        self:RefreshBagSnapshot()
        return true
    end
    local key = tostring(math.floor(itemID))
    self.database.itemRoutes[key] = nil
    self.database.itemDestinations[key] = nil
    self:RefreshBagSnapshot()
    return true
end

function feature:RefreshBagSnapshot()
    local snapshot = {}
    local boundRecipes = {}
    for bag = 0, self:GetBagMaxIndex() do
        for slot = 1, self:GetBagSlotCount(bag) do
            local item = self:GetBagItem(bag, slot)
            if item and type(item.itemID) == "number" then
                if item.bound then
                    if EDITION == "forever" then
                        -- Show why a known recipe is absent, without ever adding
                        -- soulbound items to the mailable snapshot or route list.
                        local classID, subClassID = self:GetItemClass(item.itemID)
                        local profession = classID == RECIPE_CLASS and self:GetRecipeRoute(subClassID)
                        if profession then
                            local excluded = boundRecipes[profession]
                            if not excluded then
                                excluded = { items = 0, stacks = 0 }
                                boundRecipes[profession] = excluded
                            end
                            excluded.items = excluded.items + (type(item.count) == "number" and item.count or 1)
                            excluded.stacks = excluded.stacks + 1
                        end
                    end
                else
                    local classID, subClassID = self:GetItemClass(item.itemID)
                    local route, candidates, kind

                    -- The item ID is trusted only in the expected item class.
                    -- Raw gems may also be class 3; ordinary Other reagents
                    -- must remain actual Trade Goods (class 7).
                    local specialCandidates
                    if EDITION == "forever" then
                        if classID == TRADE_GOODS_CLASS then
                            specialCandidates = getForeverReagentCandidates(item.itemID)
                        elseif classID == GEM_CLASS then
                            specialCandidates = FOREVER_GEM_CANDIDATES[item.itemID]
                        end
                    end
                    if specialCandidates then
                        route = self:GetItemRoute(item.itemID, subClassID)
                        candidates = specialCandidates
                        kind = "material"
                    elseif classID == TRADE_GOODS_CLASS then
                        route = self:GetItemRoute(item.itemID, subClassID)
                        candidates = SHARED_SUBCLASS_ROUTES[subClassID]
                        kind = "material"
                    elseif EDITION == "forever"
                        and (classID == WEAPON_CLASS or classID == ARMOR_CLASS) then
                        local quality, key = self:GetBoEEquipmentQuality(item)
                        if quality and key then
                            item.quality = quality
                            item.linkKey = key
                            route = self:GetExplicitItemRoute(item.itemID, item.link)
                            candidates = BOE_EQUIPMENT_CANDIDATES
                            kind = "equipment"
                        end
                    elseif classID == RECIPE_CLASS then
                        route = self:GetRecipeRoute(subClassID)
                        kind = route and "recipe" or nil
                    end

                    if kind then
                        item.bag = bag
                        item.slot = slot
                        item.classID = classID
                        item.subClassID = subClassID
                        item.kind = kind
                        item.route = route
                        item.candidates = candidates
                        item.destination = self:GetItemDestination(
                            item.itemID, kind == "equipment" and item.link or nil)
                        item.name = kind == "equipment"
                            and (item.link:match("%[([^%]]+)%]") or self:GetItemName(item.itemID, item.link))
                            or self:GetItemName(item.itemID, item.link)
                        snapshot[#snapshot + 1] = item
                    end
                end
            end
        end
    end
    self.bagSnapshot = snapshot
    self.boundRecipes = boundRecipes

    -- Forget per-variant one-time permissions once all eligible matching
    -- copies leave bags (including when put into a pending native mail draft).
    -- Unsent gear returned to bags must be explicitly re-selected.
    if EDITION == "forever" then
        local present = {}
        for _, item in ipairs(snapshot) do
            if item.kind == "equipment" then present[item.linkKey] = true end
        end
        for key in pairs(self.equipmentRoutes or {}) do
            if not present[key] then
                self.equipmentRoutes[key] = nil
                self.equipmentDestinations[key] = nil
            end
        end
    end
    return snapshot
end

function feature:GetMaterialSummary(skillLineID)
    local summary = {
        items = 0,
        stacks = 0,
        lockedStacks = 0,
        materialItems = 0,
        materialStacks = 0,
        equipmentItems = 0,
        equipmentStacks = 0,
        unassignedEquipmentItems = 0,
        unassignedEquipmentStacks = 0,
        recipeItems = 0,
        recipeStacks = 0,
        boundRecipeItems = 0,
        boundRecipeStacks = 0,
        primaryItems = 0,
        primaryStacks = 0,
        secondaryItems = 0,
        secondaryStacks = 0,
        unassignedItems = 0,
        unassignedStacks = 0,
    }
    for _, item in ipairs(self.bagSnapshot or {}) do
        local count = type(item.count) == "number" and item.count or 1
        if item.route == skillLineID then
            summary.items = summary.items + count
            summary.stacks = summary.stacks + 1
            if item.kind == "recipe" then
                summary.recipeItems = summary.recipeItems + count
                summary.recipeStacks = summary.recipeStacks + 1
            elseif item.kind == "equipment" then
                summary.equipmentItems = summary.equipmentItems + count
                summary.equipmentStacks = summary.equipmentStacks + 1
            else
                summary.materialItems = summary.materialItems + count
                summary.materialStacks = summary.materialStacks + 1
            end
            if item.destination == "secondary" then
                summary.secondaryItems = summary.secondaryItems + count
                summary.secondaryStacks = summary.secondaryStacks + 1
            else
                summary.primaryItems = summary.primaryItems + count
                summary.primaryStacks = summary.primaryStacks + 1
            end
            if item.locked then summary.lockedStacks = summary.lockedStacks + 1 end
        elseif (item.kind == "material" or item.kind == "equipment")
            and not item.route and contains(item.candidates, skillLineID) then
            summary.unassignedItems = summary.unassignedItems + count
            summary.unassignedStacks = summary.unassignedStacks + 1
            if item.kind == "equipment" then
                summary.unassignedEquipmentItems = summary.unassignedEquipmentItems + count
                summary.unassignedEquipmentStacks = summary.unassignedEquipmentStacks + 1
            end
        end
    end
    local excluded = self.boundRecipes and self.boundRecipes[skillLineID]
    if excluded then
        summary.boundRecipeItems = excluded.items
        summary.boundRecipeStacks = excluded.stacks
    end
    return summary
end

function feature:GetDestinationSummary(skillLineID, destination)
    destination = self:NormalizeDestination(destination)
    local summary = { items = 0, stacks = 0, lockedStacks = 0 }
    if not destination then return summary end
    for _, item in ipairs(self.bagSnapshot or {}) do
        if item.route == skillLineID
            and (destination == "storage" or item.destination == destination) then
            local count = type(item.count) == "number" and item.count or 1
            summary.items = summary.items + count
            summary.stacks = summary.stacks + 1
            if item.locked then summary.lockedStacks = summary.lockedStacks + 1 end
        end
    end
    return summary
end

function feature:GetRoutingCandidates(skillLineID)
    local byItem = {}
    for _, item in ipairs(self.bagSnapshot or {}) do
        local relevant = item.route == skillLineID
            or ((item.kind == "material" or item.kind == "equipment")
                and contains(item.candidates, skillLineID))
        if relevant then
            local isEquipment = item.kind == "equipment"
            local rowKey = isEquipment and item.linkKey or item.itemID
            local row = byItem[rowKey]
            if not row then
                local link = isEquipment and item.link or nil
                local explicit = self:GetExplicitItemRoute(item.itemID, link)
                row = {
                    link = link,
                    linkKey = isEquipment and item.linkKey or nil,
                    quality = isEquipment and item.quality or nil,
                    itemID = item.itemID,
                    name = item.name,
                    icon = self:GetItemIcon(item.itemID),
                    count = 0,
                    stacks = 0,
                    kind = item.kind,
                    effectiveRoute = item.route,
                    currentRoute = explicit,
                    autoRoute = item.route == skillLineID and explicit == nil,
                    destination = self:GetItemDestination(item.itemID, link),
                }
                byItem[rowKey] = row
            end
            row.count = row.count + (type(item.count) == "number" and item.count or 1)
            row.stacks = row.stacks + 1
        end
    end
    local rows = {}
    for _, row in pairs(byItem) do rows[#rows + 1] = row end
    local function priority(row)
        if row.destination == "secondary" then return 1 end
        if row.kind == "recipe" then return 2 end
        if row.currentRoute ~= nil or row.effectiveRoute == nil then return 3 end
        return 4
    end
    table.sort(rows, function(a, b)
        local ap, bp = priority(a), priority(b)
        if ap ~= bp then return ap < bp end
        local aName, bName = string.lower(a.name), string.lower(b.name)
        if aName ~= bName then return aName < bName end
        -- Two random-suffix BoE variants can have the same visible name.
        -- pairs(byItem) supplies no guaranteed order: break ties with the
        -- stable item ID and exact variant key so rows do not shift pages
        -- on successive refreshes while the player chooses a route.
        if a.itemID ~= b.itemID then return a.itemID < b.itemID end
        if a.kind ~= b.kind then return a.kind < b.kind end
        return (a.linkKey or "") < (b.linkKey or "")
    end)
    return rows
end

function feature:GetReadyItems(skillLineID, destination)
    destination = destination and self:NormalizeDestination(destination) or nil
    local rows = {}
    for _, item in ipairs(self.bagSnapshot or {}) do
        if item.route == skillLineID and not item.locked
            and (destination == nil or destination == "storage" or item.destination == destination) then
            rows[#rows + 1] = item
        end
    end
    table.sort(rows, function(a, b)
        if a.kind ~= b.kind then
            -- Patterns/recipes are usually low-count, high-value mail and should
            -- not sit behind a full first batch of ordinary material stacks.
            return a.kind == "recipe"
        end
        if a.bag == b.bag then return a.slot < b.slot end
        return a.bag < b.bag
    end)
    return rows
end

-- Kept as a compatibility alias for callers from the first Profession Mail preview.
function feature:GetReadyMaterials(skillLineID)
    return self:GetReadyItems(skillLineID)
end

function feature:HasExistingDraft(confirmedHeader)
    -- Classic exposes the message body under a different name.
    local body = _G.MailEditBox
    if not readable(body) then return true end
    if body and body ~= _G.SendMailBodyEditBox then
        if (type(body) ~= "table" and type(body) ~= "userdata") or type(body.GetText) ~= "function" then return true end
        local ok, value = pcall(body.GetText, body)
        if not ok or not readable(value) or value ~= "" then return true end
    end
    return mailPreparation.HasExistingDraft(_G, confirmedHeader)
end

-- On some Forever clients, the native Send form retains the recipient and
-- generated subject after MAIL_SEND_SUCCESS. Never treat those *confirmed*
-- addon-owned fields as a user's unsent letter, but also never call the broad
-- Blizzard SendMailFrame_Reset (which could destroy a genuine draft).
--
-- Every other native field must be readable and empty, both header fields
-- must still be exactly ours or already blank, and the matching send success
-- must have occurred in this mailbox session. Any uncertainty fails closed.
function feature:ClearConfirmedSentHeader()
    local header = self.confirmedSentHeader
    if not header or self:HasExistingDraft(header) then return false end
    local recipientBox, subjectBox = SendMailNameEditBox, SendMailSubjectEditBox
    if not recipientBox or not subjectBox
        or type(recipientBox.GetText) ~= "function"
        or type(subjectBox.GetText) ~= "function"
        or type(recipientBox.SetText) ~= "function"
        or type(subjectBox.SetText) ~= "function" then
        return false
    end

    local okName, currentName = pcall(recipientBox.GetText, recipientBox)
    local okSubject, currentSubject = pcall(subjectBox.GetText, subjectBox)
    if not okName or not okSubject
        or type(currentName) ~= "string" or type(currentSubject) ~= "string"
        or (currentName ~= "" and currentName ~= header.recipient)
        or (currentSubject ~= "" and currentSubject ~= header.subject) then
        return false
    end

    if currentName ~= "" and not pcall(recipientBox.SetText, recipientBox, "") then
        return false
    end
    if currentSubject ~= "" and not pcall(subjectBox.SetText, subjectBox, "") then
        return false
    end
    if self:HasExistingDraft() then return false end
    self.confirmedSentHeader = nil
    return true
end

function feature:IsMailboxOpen()
    return MailFrame and type(MailFrame.IsShown) == "function" and MailFrame:IsShown()
end

function feature:ShowSendMailFrame()
    local function sendPaneShown()
        if not SendMailFrame or type(SendMailFrame.IsShown) ~= "function" then return false end
        local ok, shown = pcall(SendMailFrame.IsShown, SendMailFrame)
        return ok and readable(shown) and shown == true
    end

    local tabs = _G.LibTabsMail
    if tabs and type(tabs.ShowNativeTab) == "function" then
        local ok, shown = pcall(tabs.ShowNativeTab, tabs, 2)
        if ok and shown and sendPaneShown() then return true end
    end
    if MailFrameTab2 and type(MailFrameTab2.Click) == "function" then
        pcall(MailFrameTab2.Click, MailFrameTab2)
        if sendPaneShown() then return true end
    end
    if type(MailFrameTab_OnClick) == "function" then
        pcall(MailFrameTab_OnClick, MailFrameTab2, 2)
        if sendPaneShown() then return true end
        pcall(MailFrameTab_OnClick, nil, 2)
        if sendPaneShown() then return true end
    end
    -- A click that did not throw may still leave Forever's Send pane hidden.
    -- Never populate attachments into a black/native-hidden mail surface.
    return false
end

function feature:SetMailFields(skillLineID, recipient)
    if not SendMailNameEditBox or not SendMailSubjectEditBox then
        return false, "The client mail fields are unavailable."
    end
    SendMailNameEditBox:SetText(recipient)
    SendMailSubjectEditBox:SetText("Materials: " .. self:GetProfessionName(skillLineID))
    return true
end

function feature:PickupBagItem(bag, slot)
    if C_Container and type(C_Container.PickupContainerItem) == "function" then
        return pcall(C_Container.PickupContainerItem, bag, slot)
    elseif type(PickupContainerItem) == "function" then
        return pcall(PickupContainerItem, bag, slot)
    end
    return false
end

function feature:AttachBagItem(item, attachmentIndex)
    -- Bag slots can be updated by the client or another addon after our
    -- snapshot was built. Check *every* selected material/recipe/BoE against
    -- the live slot immediately before pickup, not just valuable equipment.
    -- Unknown links are tolerated only when neither item had a link to
    -- compare; a once-known link disappearing must never broaden identity.
    local present = self:GetBagItem(item.bag, item.slot)
    if not present or present.itemID ~= item.itemID
        or present.locked or present.bound
        or (item.link and present.link ~= item.link) then
        return false, "The selected item's bag slot, binding or lock state changed. Refresh and review before preparing mail."
    end
    if item.kind == "equipment" then
        -- BoE also requires verified full-link quality and binding metadata,
        -- including its exact random-suffix variant, on the current slot.
        local quality, key = self:GetBoEEquipmentQuality(present)
        if not quality or key ~= item.linkKey then
            return false, "The selected BoE item changed or its binding cannot be verified."
        end
    end
    if type(CursorHasItem) == "function" then
        local ok, busy = pcall(CursorHasItem)
        if not ok or not readable(busy) then
            return false, "Could not safely inspect the cursor; no item was moved."
        end
        if busy then
            return false, "Clear the cursor before preparing profession mail."
        end
    end
    if not self:PickupBagItem(item.bag, item.slot) then
        return false, "Could not pick up " .. item.name .. "."
    end
    if type(ClickSendMailItemButton) ~= "function" then
        self:PickupBagItem(item.bag, item.slot)
        return false, "This client does not expose mail attachment slots."
    end
    local ok = pcall(ClickSendMailItemButton, attachmentIndex)
    if not ok then
        self:PickupBagItem(item.bag, item.slot)
        return false, "Could not attach " .. item.name .. ".", true
    end
    if type(CursorHasItem) == "function" then
        local cursorOK, busy = pcall(CursorHasItem)
        if not cursorOK or not readable(busy) then
            return false, "The item may be attached, but the client did not expose a readable cursor state.", true
        end
        if busy then
            self:PickupBagItem(item.bag, item.slot)
            return false, "The mail attachment was rejected; the item was returned to its bag.", true
        end
    end
    if type(HasSendMailItem) ~= "function" then
        return false, "The item may be attached, but the client cannot verify the mail attachment.", true
    end
    local verifyOK, hasItem = pcall(HasSendMailItem, attachmentIndex)
    if not verifyOK or not readable(hasItem) then
        return false, "The item may be attached, but the client could not verify the mail attachment.", true
    end
    if not hasItem then
        return false, "The client did not confirm the mail attachment.", true
    end
    return true
end

function feature:StartMail(skillLineID, recipient, destination)
    skillLineID = tonumber(skillLineID)
    recipient = cleanRecipient(recipient)
    destination = self:NormalizeDestination(destination)
    if not MAIL_PROFESSION_SET[skillLineID] or not recipient or not destination then
        return false, "Choose a profession, destination and recipient first."
    end
    if not self:CanMailRecipient(recipient) then
        return false, "Recipient eligibility is unknown or restricted. Use native Send Mail for manual verification."
    end
    local _, _, localMailName = self:GetLocalCharacter()
    local sameCharacter = localMailName and string.lower(localMailName) == string.lower(recipient)
    if not sameCharacter and EDITION == "retail" then
        local policy = Utilistrasz.mailRecipientPolicy
        sameCharacter = policy:IsSameRetailRecipient(localMailName, recipient, policy:CaptureRetailContext())
    end
    if sameCharacter then return false, "Choose another character as the recipient." end
    if not self:IsMailboxOpen() then
        return false, "Open a mailbox first."
    end
    -- A prior mail may have succeeded while Forever retained the header.
    -- Only a verified successful send permits clearing those exact own fields.
    if self.confirmedSentHeader then self:ClearConfirmedSentHeader() end
    if self:HasExistingDraft() then
        return false, "Send Mail already contains a draft. Send or clear it before preparing another profession mail."
    end
    self.activeMail = { profession = skillLineID, recipient = recipient, destination = destination }

    -- Keep the custom page visible until the native Send pane is known to
    -- be displayed. Deselecting Profession Mail early used to restore a stale
    -- native Send selection, making the second Prepare click a black pane on
    -- clients that ignore clicks to the already-selected native tab.
    local prepared, reason = self:PrepareNextMail()
    if prepared and self.activeMail then
        -- "Last used" means a draft was actually prepared, not merely attempted.
        self:SetLastRecipient(skillLineID, recipient, destination)
    end
    return prepared, reason
end

function feature:PrepareNextMail()
    local active = self.activeMail
    if active and not self:CanMailRecipient(active.recipient) then
        self.activeMail = nil
        return false, "Recipient eligibility changed or is unavailable."
    end
    if not active then return false, "No profession-mail batch is active." end
    if not self:IsMailboxOpen() then
        self.activeMail = nil
        return false, "The mailbox is closed."
    end

    self:RefreshBagSnapshot()
    local ready = self:GetReadyItems(active.profession, active.destination)
    local summary = self:GetDestinationSummary(active.profession, active.destination)

    -- After Blizzard confirms a successful send, allow a cleanup of ONLY
    -- our untouched recipient/subject when every other draft field is empty.
    -- Ordinary user-authored or failed drafts still block preparation.
    if self.confirmedSentHeader then self:ClearConfirmedSentHeader() end
    if self:HasExistingDraft() then
        self.activeMail = nil
        self.status = "A Send Mail draft is already present; it was left untouched."
        self:RefreshBackButton()
        return false, self.status
    end

    if #ready == 0 then
        self.activeMail = nil
        if summary.stacks > 0 and summary.lockedStacks >= summary.stacks then
            self.status = "Remaining items for this destination are locked; try again after they unlock."
        else
            local destinationName = active.destination == "secondary" and "Secondary"
                or (active.destination == "storage" and "Bank" or "Primary")
            self.status = "No more " .. destinationName .. " materials or patterns for "
                .. self:GetProfessionName(active.profession) .. "."
        end
        self:ShowProfessionList()
        return true
    end

    if not self:ShowSendMailFrame() then
        self.activeMail = nil
        self.status = "The client's Send Mail pane is unavailable; no draft was changed."
        self:ShowProfessionList()
        return false, self.status
    end

    local fieldsOK, fieldsReason = self:SetMailFields(active.profession, active.recipient)
    if not fieldsOK then
        self.activeMail = nil
        return false, fieldsReason
    end

    local maximum = mailPreparation.AttachmentLimit(_G)
    local attached = 0
    for index = 1, math.min(maximum, #ready) do
        local ok, reason, draftMayHaveChanged = self:AttachBagItem(ready[index], index)
        if not ok then
            -- Never keep automatic continuation armed after a partial or
            -- ambiguous preparation. If anything may already be in the native
            -- draft, leave Send Mail visible so the player can inspect it.
            self.activeMail = nil
            self:RefreshBagSnapshot()
            -- The recipient and subject were populated before pickup.
            -- Even when zero attachments moved, they form a real native
            -- draft. Never hide Send Mail behind our custom page and then
            -- mistake that invisible, still-populated form for a later
            -- user-created draft on the next Prepare.
            if attached > 0 or draftMayHaveChanged or self:HasExistingDraft() then
                local prefix = attached > 0 and string.format(
                    "%d stack%s attached. ",
                    attached,
                    attached == 1 and "" or "s"
                ) or ""
                self.status = prefix .. "Preparation stopped: " .. reason
                    .. " Review the Send Mail draft manually; automatic continuation is disabled."
                self:RefreshBackButton()
                return false, self.status
            end

            self.status = reason
            self:ShowProfessionList()
            return false, reason
        end
        attached = attached + 1
    end

    self:RefreshBagSnapshot()
    local remaining = self:GetDestinationSummary(active.profession, active.destination)
    self.status = string.format(
        "%d stack%s attached for %s. Review the mail and click Send.%s",
        attached,
        attached == 1 and "" or "s",
        active.recipient,
        remaining.stacks > 0 and (" " .. remaining.stacks .. " stack(s) remain for this destination.") or ""
    )
    self:RefreshBackButton()
    return true
end

function feature:ContinueAfterSuccessfulSend()
    local active = self.activeMail
    if not active then return end

    local header = self.confirmedSentHeader
    if not header then return end
    local delays = {0.1, 0.1, 0.2, 0.4, 0.8, 1.6}
    local function continueWhenNativeReset(attempt)
        if self.activeMail ~= active or self.confirmedSentHeader ~= header or not self:IsMailboxOpen() then return end

        -- Send confirmation and native slot removal are asynchronous.
        -- Wait only for occupied slots, never remove items or reset a draft.
        local occupied = false
        for slot = 1, mailPreparation.AttachmentLimit(_G) do
            local ok, present = pcall(_G.HasSendMailItem, slot)
            if not ok or not readable(present) or present then
                occupied = true
                break
            end
        end
        if occupied and delays[attempt+1] and C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(delays[attempt+1], function() continueWhenNativeReset(attempt + 1) end)
            return
        end
        if occupied or not self:ClearConfirmedSentHeader() then
            self.activeMail, self.confirmedSentHeader = nil, nil
            self.status = "Send confirmed. The Send pane has not cleared. Check your bags before sending again."
            say(self.status)
            self:RefreshBackButton()
            return
        end

        -- Repaint stale attachment icons from verified empty slots, before
        -- returning to the profession list. Never call Reset.
        if type(_G.SendMailFrame_Update) == "function" then pcall(_G.SendMailFrame_Update) end
        if self.activeMail ~= active or not self:IsMailboxOpen() then return end
        -- One deliberate Prepare per draft. A fresh batch with the same
        -- header and similar stacks looks just like a failed native reset.
        self.activeMail = nil
        if self:HasExistingDraft() then return end
        if SendMailFrame and type(SendMailFrame.IsShown) == "function"
            and not SendMailFrame:IsShown() then return end
        self.status = "Mail sent. Choose Prepare for another batch."
        self:ShowProfessionList()

        local tabs = _G.LibTabsMail
        if not tabs or type(tabs.RefreshTab) ~= "function" then return end
        local reconcile = function()
            -- Every batch returns to Profession Mail. A second finite
            -- reconciliation protects that already-selected page if Blizzard
            -- finishes another native frame reset after our return.
            tabs:RefreshTab("utilistrasz.professionmail", "mail_send_complete")
        end
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0, reconcile)
        else
            reconcile()
        end
    end

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0, function() continueWhenNativeReset(0) end)
    else
        continueWhenNativeReset(#delays)
    end
end

function feature:BackToProfessionList()
    self.confirmedSentHeader = nil
    self.activeMail = nil
    self.status = "Prepared Send Mail draft left untouched."
    self:ShowProfessionList()
end

function feature:GetTrackedLocalProfessionText()
    local record = self.localCharacter
    if not record or type(record.professions) ~= "table" then
        return "This character: profession data unavailable"
    end
    local names = {}
    for skillLineID, profession in pairs(record.professions) do
        if type(profession) == "table" and profession.observed then
            names[#names + 1] = profession.name or self:GetProfessionName(skillLineID)
        end
    end
    table.sort(names)
    return #names > 0 and ("This character: " .. table.concat(names, ", "))
        or "This character: no professions detected"
end

Utilistrasz:RegisterModule(addonName, feature)
