local _, addon = ...

local updates = {}
local order = {}
local external = {}
local log = {}
addon.updateLog = log

local function isLoaded(name)
    local api = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return type(api) == "function" and api(name) == true
end

local function database()
    _G.UtilistraszDB = type(UtilistraszDB) == "table" and UtilistraszDB or {}
    local db = UtilistraszDB.updateLog
    if type(db) ~= "table" then
        db = {}
        UtilistraszDB.updateLog = db
    end
    if type(db.seen) ~= "table" then db.seen = {} end
    return db
end

local function validText(value, limit)
    return type(value) == "string" and #value > 0 and #value <= limit
        and not value:find("[\r\n|]")
end

-- Register a revision of an addon's release notes. Copy input so later edits
-- cannot change what was displayed or acknowledged.
function log:Register(name, definition)
    if not validText(name, 120) or type(definition) ~= "table"
        or not validText(definition.title, 100) or not validText(definition.revision, 80)
        or type(definition.entries) ~= "table" or #definition.entries == 0
        or #definition.entries > 20 then
        return false
    end

    local entries = {}
    for _, entry in ipairs(definition.entries) do
        if type(entry) ~= "table" or not validText(entry.version, 80)
            or type(entry.changes) ~= "table" or #entry.changes == 0 or #entry.changes > 30 then
            return false
        end
        local changes = {}
        for _, change in ipairs(entry.changes) do
            if not validText(change, 500) then return false end
            changes[#changes + 1] = change
        end
        entries[#entries + 1] = { version = entry.version, changes = changes }
    end

    if not updates[name] then order[#order + 1] = name end
    updates[name] = { title = definition.title, revision = definition.revision, entries = entries }
    if addon.playerLoggedIn then self:QueueNotice() end
    return true
end

-- Used by the installed-addon scanner after it has verified an addon ID.
function log:RegisterExternal(name, definition)
    if updates[name] and not external[name] then return false end
    if not self:Register(name, definition) then return false end
    local item = updates[name]
    if definition.installKind == "installed" then
        item.installKind = "installed"
    elseif definition.installKind == "changed" and validText(definition.previous, 80) then
        item.installKind, item.previous = "changed", definition.previous
    end
    external[name] = true
    return true
end

function log:GetList(onlyUnread)
    local seen = database().seen
    local result = {}
    for _, name in ipairs(order) do
        local entry = updates[name]
        local unread = seen[name] ~= entry.revision
        if (not onlyUnread or unread) and (external[name] or isLoaded(name)) then
            result[#result + 1] = {
                name = name, title = entry.title, revision = entry.revision,
                entries = entry.entries, unread = unread,
                installKind = entry.installKind, previous = entry.previous,
            }
        end
    end
    table.sort(result, function(a, b)
        if a.title == b.title then return a.name < b.name end
        return a.title < b.title
    end)
    return result
end

function log:Acknowledge(snapshot)
    local seen = database().seen
    for _, item in ipairs(snapshot) do
        local current = updates[item.name]
        if current and current.revision == item.revision then
            seen[item.name] = item.revision
        end
    end
end

function log:QueueNotice()
    if not addon.playerLoggedIn or self.noticeQueued then return end
    self.noticeQueued = true
    local function show()
        self.noticeQueued = nil
        if database().autoShow == false then return end
        if self:IsWindowOpen() then
            self.noticeWhileOpen = true
            return
        end
        local unread = self:GetList(true)
        if #unread > 0 then self:ShowWindow(unread) end
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0, show)
    else
        show()
    end
end

function log:GetSettings()
    return database()
end

function log:RegisterSettings()
    if self.settingsRegistered or type(Settings) ~= "table"
        or type(Settings.RegisterAddOnSetting) ~= "function" then return end
    local db = database()
    if db.autoShow == nil then db.autoShow = true end
    if db.buttonSide ~= "RIGHT" then db.buttonSide = "LEFT" end
    local category = addon:RegisterFeatureSettingsCategory("updateLog", "What's New")
    addon:RegisterBooleanSetting(category, "UtilistraszUpdateLogAutoShow", "autoShow", db,
        "Show new updates on login", true, "Collect unread addon updates in one window.")
    addon:RegisterDropdownSetting(category, "UtilistraszUpdateLogButtonSide", "buttonSide", db,
        "Micro menu button side", "LEFT", {
            { value = "LEFT", label = "Left" },
            { value = "RIGHT", label = "Right" },
        }, "Choose which side of the micro menu shows the update button.", function()
            self:PositionButton()
        end)
    if db.trackOtherAddons == nil then db.trackOtherAddons = true end
    addon:RegisterBooleanSetting(category, "UtilistraszUpdateLogOtherAddons", "trackOtherAddons", db,
        "Track other addons", true, "Detect installed addon version changes on login. Changes take effect next login.",
        function(value)
            if value then db.externalRebaseline = true end
        end)
    self.settingsRegistered = true
end

_G.SLASH_UTILISTRASZUPDATES1 = "/uupdates"
_G.SlashCmdList = SlashCmdList or {}
SlashCmdList.UTILISTRASZUPDATES = function(message)
    if message and message:match("%S") and type(log.WindowCommand) == "function" then
        log:WindowCommand(message)
        return
    end
    log:ShowWindow(log:GetList(false))
end
