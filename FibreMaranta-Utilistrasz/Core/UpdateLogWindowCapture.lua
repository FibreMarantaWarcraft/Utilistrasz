local _, addon = ...
local log = addon.updateLog
local attached = {}
local baseNotes = {}
local watcher
local loginStarted

local function clean(value)
    if type(issecretvalue) == "function" and issecretvalue(value) then return nil end
    if type(value) ~= "string" or #value > 16000 then return nil end
    value = value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    value = value:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return value:gsub("|n", "\n"):gsub("|", ""):gsub("\r", "")
end

local function identifier(value)
    return type(value) == "string" and #value <= 120 and value:match("^[%a_][%w_]*$") ~= nil
end

local function field(frame, path)
    if type(path) ~= "string" or #path > 100 or path:find("[^%w_.]") then return nil end
    local object, depth = frame, 0
    for part in path:gmatch("[^.]+") do
        depth = depth + 1
        local kind = type(object)
        if not identifier(part) or depth > 4 or (kind ~= "table" and kind ~= "userdata") then return nil end
        object = object[part]
    end
    if depth == 0 then return nil end
    return object
end

local function readText(frame, path)
    local region = field(frame, path)
    local kind = type(region)
    if (kind ~= "table" and kind ~= "userdata") or type(region.GetText) ~= "function" then return nil end
    local ok, value = pcall(region.GetText, region)
    return ok and clean(value) or nil
end

local function isNotesTitle(title)
    if not title or #title > 120 then return false end
    local lower = title:lower()
    return lower:find("changelog", 1, true) or lower:find("change log", 1, true)
        or lower:find("what's new", 1, true) or lower:find("whats new", 1, true)
        or lower:find("release notes", 1, true) or lower:find("update notes", 1, true)
end

local function versionFor(name)
    local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    if type(metadata) ~= "function" then return nil end
    local ok, version = pcall(metadata, name, "Version")
    return ok and clean(version) or nil
end

local function fingerprint(value)
    local hash = 5381
    for i = 1, #value do hash = (hash * 33 + value:byte(i)) % 2147483647 end
    return tostring(hash)
end

local function linesFrom(body)
    local lines = {}
    for line in (body .. "\n"):gmatch("([^\n]*)\n") do
        line = line:match("^%s*(.-)%s*$")
        if #line > 0 and #line <= 500 then lines[#lines + 1] = line end
        if #lines == 30 then break end
    end
    return lines
end

local function publish(name, capture)
    local changes = {}
    for _, item in ipairs(log:GetList(false)) do
        if item.name == name and item.revision:match("^external%-") then
            local saved = { revision = item.revision, changes = {} }
            for _, entry in ipairs(item.entries) do
                for _, change in ipairs(entry.changes) do
                    if #saved.changes < 29 then saved.changes[#saved.changes + 1] = change end
                end
            end
            baseNotes[name] = saved
            break
        end
    end
    local base = baseNotes[name]
    local revision = "window-" .. capture.hash
    if base then
        revision = revision .. "-" .. base.revision
        for _, change in ipairs(base.changes) do changes[#changes + 1] = change end
    end
    for _, line in ipairs(capture.lines) do
        if #changes < 30 then changes[#changes + 1] = line end
    end
    if #changes == 0 then return false end
    return log:RegisterExternal(name, {
        title = capture.title, revision = revision,
        entries = { { version = capture.version or "Captured release notes", changes = changes } },
    })
end

local function exists(name)
    local api = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
    if type(api) ~= "function" then return false end
    local ok, actual = pcall(api, name)
    return ok and actual == name
end

local function loaded(name)
    local api = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if type(api) ~= "function" then return false end
    local ok, result = pcall(api, name)
    return ok and result == true
end

local function safeFrame(frame)
    local kind = type(frame)
    if (kind ~= "table" and kind ~= "userdata") or type(frame.Hide) ~= "function" or type(frame.HookScript) ~= "function"
        or type(frame.IsShown) ~= "function" then return false end
    if frame.GetObjectType and frame:GetObjectType() ~= "Frame" then return false end
    if frame.IsForbidden and frame:IsForbidden() then return false end
    if frame.IsProtected and frame:IsProtected() then return false end
    return true
end

local function captureWindow(name, rule, frame, force)
    local db = log:GetSettings()
    if db.trackOtherAddons == false or (not force and (not db.windowRules or db.windowRules[name] ~= rule)) then
        return false
    end
    if not loaded(name) or not safeFrame(frame) or not frame:IsShown() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if not force and GetTime and loginStarted and GetTime() - loginStarted > 20 then return false end
    local title = readText(frame, rule.titleField)
    if title ~= rule.title or not isNotesTitle(title) then return false end
    local body = readText(frame, rule.bodyField)
    if not body or body == title or field(frame, rule.titleField) == field(frame, rule.bodyField) then return false end
    local lines = linesFrom(body)
    if #lines == 0 then return false end
    local version = versionFor(name)
    local capture = {
        title = rule.displayName or name, version = version, lines = lines,
        hash = fingerprint((version or "") .. "\n" .. title .. "\n" .. table.concat(lines, "\n")),
    }
    if not publish(name, capture) then return false end
    db.windowCaptures = db.windowCaptures or {}
    db.windowCaptures[name] = capture
    local hidden = pcall(frame.Hide, frame)
    return hidden
end

local function attach(name, rule)
    local frame = _G[rule.frameName]
    if not loaded(name) or not safeFrame(frame) then return false end
    attached[name] = attached[name] or setmetatable({}, { __mode = "k" })
    if attached[name][frame] then return true end
    frame:HookScript("OnShow", function()
        local function capture()
            local db = log:GetSettings()
            local active = db.windowRules and db.windowRules[name]
            if active and _G[active.frameName] == frame then captureWindow(name, active, frame, false) end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0, capture) else capture() end
    end)
    attached[name][frame] = true
    if frame:IsShown() then captureWindow(name, rule, frame, false) end
    return true
end

function log:StartWindowCapture()
    local db = self:GetSettings()
    if db.trackOtherAddons == false or type(db.windowRules) ~= "table" or not GetTime then return end
    loginStarted = GetTime()
    for name, capture in pairs(db.windowCaptures or {}) do
        if db.windowRules[name] and exists(name) and type(capture) == "table" and capture.version == versionFor(name)
            and type(capture.lines) == "table" and type(capture.hash) == "string" then
            publish(name, capture)
        end
    end
    local pending = false
    for name, rule in pairs(db.windowRules) do
        if type(rule) == "table" and identifier(rule.frameName) and not attach(name, rule) then pending = true end
    end
    if not pending or watcher then return end
    watcher = CreateFrame("Frame")
    watcher:RegisterEvent("ADDON_LOADED")
    watcher:SetScript("OnEvent", function(_, _, loadedName)
        local rule = db.windowRules[loadedName]
        if rule and identifier(rule.frameName) then
            local function retry() attach(loadedName, rule) end
            if C_Timer and C_Timer.After then C_Timer.After(0, retry) else retry() end
        end
    end)
    if C_Timer and C_Timer.After then
        C_Timer.After(20, function()
            if watcher then watcher:UnregisterAllEvents() end
        end)
    end
end

local function findFields(frame)
    local paths = {
        "TitleText", "Title", "title", "Header", "header", "Text", "text", "Body", "body",
        "Content.Text", "content.text", "ScrollFrame.Text", "scrollFrame.text", "ScrollChild.Text",
    }
    local titlePath, bodyPath, titleRegion, bodyRegion
    for _, path in ipairs(paths) do
        local region = field(frame, path)
        local value = readText(frame, path)
        if value and value:match("%S") then
            if isNotesTitle(value) and not value:find("\n") then
                if titleRegion and titleRegion ~= region then return nil end
                titlePath, titleRegion = path, region
            else
                if bodyRegion and bodyRegion ~= region then return nil end
                bodyPath, bodyRegion = path, region
            end
        end
    end
    return titlePath, bodyPath
end

function log:WindowCommand(message)
    local command, rest = message:match("^%s*(%S+)%s*(.-)%s*$")
    local function say(text) print("Utilistrasz: " .. text) end
    local db = self:GetSettings()
    db.windowRules = db.windowRules or {}
    if command == "watches" then
        for name, rule in pairs(db.windowRules) do say(name .. " → " .. rule.frameName) end
        return
    end
    if command == "unwatch" and rest:match("^[%w_%-]+$") then
        db.windowRules[rest] = nil
        if db.windowCaptures then db.windowCaptures[rest] = nil end
        say("Rule removed. The window will no longer be captured.")
        return
    end
    local name, frameName, titleField, bodyField = rest:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)$")
    if not name then name, frameName = rest:match("^(%S+)%s+(%S+)$") end
    if command ~= "watch" or not name or #name > 120 or not name:match("^[%w_%-]+$") or not identifier(frameName)
        or frameName:match("^StaticPopup") or name:lower():match("^blizzard_")
        or name:lower():match("^fibremaranta%-utilistrasz") or name:lower():match("^utilistrasz") then
        say("Use /uupdates watch AddonID FrameName [TitleField BodyField], /uupdates watches or /uupdates unwatch AddonID.")
        return
    end
    local frame = _G[frameName]
    if not safeFrame(frame) or not frame:IsShown() then
        say("The named changelog window must be visible and unprotected.")
        return
    end
    if not titleField then
        titleField, bodyField = findFields(frame)
        if not titleField or not bodyField then
            say("Could not identify unique title and body fields. Supply TitleField and BodyField explicitly.")
            return
        end
    end
    local title = readText(frame, titleField)
    if not isNotesTitle(title) or not readText(frame, bodyField) then
        say("The title must identify release notes and the body must contain readable text.")
        return
    end
    local info = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
    local ok, actual, displayName = false
    if type(info) == "function" then ok, actual, displayName = pcall(info, name) end
    if not ok or actual ~= name then
        say("Addon ID could not be verified.")
        return
    end
    displayName = clean(displayName)
    if not displayName or #displayName > 100 or displayName:find("[\r\n]") then displayName = name end
    local rule = { frameName = frameName, titleField = titleField, bodyField = bodyField,
        title = title, displayName = displayName }
    if captureWindow(name, rule, frame, true) then
        db.windowRules[name] = rule
        if loginStarted then attach(name, rule) end
        say("Changelog captured. This window will be consolidated during login for 20 seconds.")
    else
        say("The window could not be captured safely. It was left open.")
    end
end
