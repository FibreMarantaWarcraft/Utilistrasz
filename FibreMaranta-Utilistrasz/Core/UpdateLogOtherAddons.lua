local _, addon = ...
local log = addon.updateLog

local function isSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

local function plainText(value, limit)
    if isSecret(value) or type(value) ~= "string" then return nil end
    value = value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    value = value:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    value = value:gsub("|", ""):gsub("[%c]", " "):match("^%s*(.-)%s*$")
    if value == "" or #value > limit then return nil end
    return value
end

local function otherAddon(name)
    if isSecret(name) or type(name) ~= "string" or #name > 120 or not name:match("^[%w_%-]+$") then
        return false
    end
    local lower = name:lower()
    return not lower:match("^blizzard_") and not lower:match("^fibremaranta%-utilistrasz")
        and not lower:match("^utilistrasz")
end

local function restoreNotice(name, record)
    if not record.kind or not record.serial then return end
    local message
    if record.kind == "installed" then
        message = "Newly detected addon, version " .. record.version .. "."
    else
        message = "Installed version changed from " .. record.previous .. " to " .. record.version .. "."
    end
    local changes = { message }
    if record.notes then changes[2] = record.notes end
    log:RegisterExternal(name, {
        title = record.title or name,
        installKind = record.kind, previous = record.previous,
        revision = "external-" .. tostring(record.serial),
        entries = { { version = record.version, changes = changes } },
    })
end

-- One inventory pass per login. Reading metadata never loads or enables an addon.
function log:ScanOtherAddons()
    local db = self:GetSettings()
    if db.trackOtherAddons == false then return end

    local api = C_AddOns or {}
    local count = api.GetNumAddOns or GetNumAddOns
    local info = api.GetAddOnInfo or GetAddOnInfo
    local metadata = api.GetAddOnMetadata or GetAddOnMetadata
    if type(count) ~= "function" or type(info) ~= "function" or type(metadata) ~= "function" then return end
    local ok, total = pcall(count)
    if not ok or isSecret(total) or type(total) ~= "number" or total < 0 or total > 5000 then return end

    local previous = type(db.externalVersions) == "table" and db.externalVersions or nil
    local rebaseline = not previous or db.externalRebaseline == true
    local nextVersions = {}
    local complete = true
    for index = 1, total do
        local infoOK, name, title = pcall(info, index)
        if not infoOK or isSecret(name) or type(name) ~= "string" then
            complete = false
        elseif otherAddon(name) then
            local old = previous and previous[name]
            if type(old) ~= "table" then old = nil end
            local versionOK, rawVersion = pcall(metadata, name, "Version")
            local version = versionOK and plainText(rawVersion, 80) or nil
            if version and not version:find("@", 1, true) then
                local record = {
                    version = version,
                    title = plainText(title, 100) or name,
                    serial = old and tonumber(old.serial) or 0,
                }
                if not rebaseline then
                    if not old then
                        record.kind = "installed"
                        record.serial = record.serial + 1
                    elseif old.version ~= version and type(old.version) == "string" then
                        record.kind = "changed"
                        record.previous = plainText(old.version, 80)
                        if not record.previous then record.kind = nil end
                        record.serial = record.serial + 1
                    elseif old.version == version then
                        record.kind, record.previous, record.notes = old.kind, old.previous, old.notes
                        if record.kind == "changed" and not plainText(record.previous, 80) then record.kind = nil end
                        if record.kind ~= "changed" and record.kind ~= "installed" then record.kind = nil end
                        if record.notes then record.notes = plainText(record.notes, 500) end
                    end
                    if record.kind and not record.notes then
                        local notesOK, notes = pcall(metadata, name, "X-WhatsNew")
                        if notesOK then record.notes = plainText(notes, 500) end
                    end
                end
                nextVersions[name] = record
                restoreNotice(name, record)
            else
                -- Remember the ID without inventing a version or a new installation.
                nextVersions[name] = old or {}
            end
        end
    end
    if not complete and previous then
        for name, record in pairs(previous) do
            if not nextVersions[name] then nextVersions[name] = record end
        end
    end
    db.externalVersions = nextVersions
    if complete then db.externalRebaseline = nil end
end
