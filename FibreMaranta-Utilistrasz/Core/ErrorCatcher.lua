local _, addon = ...

local catcher = {}
addon.errorCatcher = catcher

local SCHEMA_VERSION = 1
local MAX_RECORDS = 300
local MAX_RECORDS_PER_ADDON = 75
local MAX_MESSAGE_BYTES = 4096
local MAX_STACK_BYTES = 8192
local MAX_REPORT_BYTES = 14000

local indexByFingerprint = {}
local indexReady = false
local handlingError = false
local installedOnce = false
local installBlocked = false
local previousErrorHandler
local externalSource
local changeNotificationPending = false

local function isSecretValue(value)
    if type(issecretvalue) ~= "function" then
        return false
    end

    local ok, secret = pcall(issecretvalue, value)
    return ok and secret == true
end

local function safeToString(value)
    if isSecretValue(value) then
        return "<restricted value>"
    end

    local ok, text = pcall(tostring, value)
    if ok and type(text) == "string" and not isSecretValue(text) then
        return text
    end
    return "<unprintable error>"
end

local function truncate(text, limit)
    text = safeToString(text)
    if #text <= limit then
        return text
    end
    return text:sub(1, limit - 18) .. "\n...[truncated]"
end

local function timestamp()
    if type(time) == "function" then
        local ok, value = pcall(time)
        if ok and type(value) == "number" then
            return value
        end
    end

    if type(GetServerTime) == "function" then
        local ok, value = pcall(GetServerTime)
        if ok and type(value) == "number" then
            return value
        end
    end

    return 0
end

local function normalisePath(text)
    return safeToString(text):gsub("\\", "/")
end

local function addonFromText(text)
    local path = normalisePath(text)
    local name = path:match("[Ii]nterface/[Aa]dd[Oo]ns/([^/]+)/")
        or path:match("[Aa]dd[Oo]ns/([^/]+)/")

    if type(name) == "string" and name ~= "" then
        return name
    end

    if path:match("[Ii]nterface/[Ff]rame[Xx][Mm][Ll]/")
        or path:match("[Ii]nterface/[Ss]hared[Xx][Mm][Ll]/") then
        return "Blizzard UI"
    end

    return nil
end

local function makeFingerprint(record)
    return table.concat({
        record.addon or "Unknown",
        record.message or "",
        record.stack or "",
    }, "\31")
end

local function ensureDatabase()
    if type(UtilistraszDB) ~= "table" then
        UtilistraszDB = {}
    end

    if type(UtilistraszDB.errorCatcher) ~= "table" then
        UtilistraszDB.errorCatcher = {}
    end

    local db = UtilistraszDB.errorCatcher
    db.version = SCHEMA_VERSION

    if db.enabled == nil then
        db.enabled = true
    else
        db.enabled = db.enabled ~= false
    end

    if type(db.records) ~= "table" then
        db.records = {}
    end

    if type(db.nextID) ~= "number" or db.nextID < 1 then
        db.nextID = 1
    end

    if db.showMinimapButton == nil then
        db.showMinimapButton = true
    else
        db.showMinimapButton = db.showMinimapButton ~= false
    end

    if type(db.minimapAngle) ~= "number" then
        db.minimapAngle = 225
    end

    return db
end

local function rebuildIndex()
    local db = ensureDatabase()
    local cleaned = {}
    local highestID = 0

    for _, record in ipairs(db.records) do
        if type(record) == "table" and type(record.message) == "string" then
            record.id = type(record.id) == "number" and record.id or (highestID + 1)
            record.addon = type(record.addon) == "string" and record.addon ~= "" and record.addon or "Unknown"
            record.stack = type(record.stack) == "string" and record.stack or ""
            record.count = type(record.count) == "number" and math.max(1, math.floor(record.count)) or 1
            record.firstSeen = type(record.firstSeen) == "number" and record.firstSeen or 0
            record.lastSeen = type(record.lastSeen) == "number" and record.lastSeen or record.firstSeen
            cleaned[#cleaned + 1] = record
            if record.id > highestID then
                highestID = record.id
            end
        end
    end

    db.records = cleaned
    db.nextID = math.max(db.nextID, highestID + 1)
    indexByFingerprint = {}

    for _, record in ipairs(db.records) do
        indexByFingerprint[makeFingerprint(record)] = record
    end

    indexReady = true
end

local function ensureIndex()
    if not indexReady then
        rebuildIndex()
    end
end

local function dispatchChangeNotification()
    changeNotificationPending = false

    if type(catcher.RefreshWindowIfVisible) == "function" then
        pcall(catcher.RefreshWindowIfVisible, catcher)
    end

    if type(catcher.RefreshMinimapButton) == "function" then
        pcall(catcher.RefreshMinimapButton, catcher)
    end
end

local function notifyChanged()
    if changeNotificationPending then
        return
    end

    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        changeNotificationPending = true
        local ok = pcall(C_Timer.After, 0, dispatchChangeNotification)
        if ok then
            return
        end
        changeNotificationPending = false
    end

    dispatchChangeNotification()
end

local function removeAt(records, index)
    table.remove(records, index)
    indexReady = false
end

local function pruneOldest(records, addonName)
    local oldestIndex
    local oldestSeen
    local oldestID

    for index, record in ipairs(records) do
        if not addonName or record.addon == addonName then
            local seen = record.lastSeen or 0
            local id = record.id or 0
            if oldestIndex == nil
                or seen < oldestSeen
                or (seen == oldestSeen and id < oldestID) then
                oldestIndex = index
                oldestSeen = seen
                oldestID = id
            end
        end
    end

    if oldestIndex then
        removeAt(records, oldestIndex)
        return true
    end

    return false
end

local function enforceLimits(addonName)
    local db = ensureDatabase()
    local records = db.records

    local perAddon = 0
    for _, record in ipairs(records) do
        if record.addon == addonName then
            perAddon = perAddon + 1
        end
    end

    while perAddon > MAX_RECORDS_PER_ADDON do
        if not pruneOldest(records, addonName) then
            break
        end
        perAddon = perAddon - 1
    end

    while #records > MAX_RECORDS do
        if not pruneOldest(records) then
            break
        end
    end

    if not indexReady then
        rebuildIndex()
    end
end

local function captureStack()
    if type(debugstack) ~= "function" then
        return ""
    end

    local ok, stack = pcall(debugstack, 3, 20, 20)
    if not ok then
        ok, stack = pcall(debugstack)
    end

    if not ok or isSecretValue(stack) then
        return ""
    end

    local text = safeToString(stack)
    if text == "<restricted value>" or text == "<unprintable error>" then
        return ""
    end

    return text
end

function catcher:InitialiseSavedVariables()
    ensureDatabase()
    rebuildIndex()
end

function catcher:GetDatabase()
    return ensureDatabase()
end

function catcher:GetLimits()
    return MAX_RECORDS, MAX_RECORDS_PER_ADDON, MAX_MESSAGE_BYTES, MAX_STACK_BYTES
end

function catcher:SetEnabled(enabled)
    ensureDatabase().enabled = enabled ~= false
    notifyChanged()
end

function catcher:IsEnabled()
    return ensureDatabase().enabled ~= false
end

function catcher:Record(message, stack)
    local db = ensureDatabase()
    if db.enabled == false then
        return nil
    end

    ensureIndex()

    local messageText = truncate(message, MAX_MESSAGE_BYTES)
    local stackText = truncate(stack or "", MAX_STACK_BYTES)
    local addonName = addonFromText(messageText) or addonFromText(stackText) or "Unknown"
    local now = timestamp()
    local candidate = {
        addon = addonName,
        message = messageText,
        stack = stackText,
    }
    local fingerprint = makeFingerprint(candidate)
    local existing = indexByFingerprint[fingerprint]

    if existing then
        existing.count = (existing.count or 1) + 1
        existing.lastSeen = now
        notifyChanged()
        return existing
    end

    local record = {
        id = db.nextID,
        addon = addonName,
        message = messageText,
        stack = stackText,
        count = 1,
        firstSeen = now,
        lastSeen = now,
    }

    db.nextID = db.nextID + 1
    db.records[#db.records + 1] = record
    indexByFingerprint[fingerprint] = record
    enforceLimits(addonName)
    notifyChanged()
    return record
end

function catcher:GetRecords(addonName)
    ensureIndex()

    local records = {}
    for _, record in ipairs(ensureDatabase().records) do
        if not addonName or record.addon == addonName then
            records[#records + 1] = record
        end
    end

    table.sort(records, function(a, b)
        local aSeen, bSeen = a.lastSeen or 0, b.lastSeen or 0
        if aSeen == bSeen then
            return (a.id or 0) > (b.id or 0)
        end
        return aSeen > bSeen
    end)

    return records
end

function catcher:GetAddonSummaries()
    ensureIndex()

    local byAddon = {}
    for _, record in ipairs(ensureDatabase().records) do
        local summary = byAddon[record.addon]
        if not summary then
            summary = {
                addon = record.addon,
                unique = 0,
                occurrences = 0,
                lastSeen = 0,
            }
            byAddon[record.addon] = summary
        end

        summary.unique = summary.unique + 1
        summary.occurrences = summary.occurrences + (record.count or 1)
        summary.lastSeen = math.max(summary.lastSeen, record.lastSeen or 0)
    end

    local summaries = {}
    for _, summary in pairs(byAddon) do
        summaries[#summaries + 1] = summary
    end

    table.sort(summaries, function(a, b)
        local al, bl = a.addon:lower(), b.addon:lower()
        if al == bl then
            return a.addon < b.addon
        end
        return al < bl
    end)

    return summaries
end

function catcher:ClearRecord(recordID)
    if type(recordID) ~= "number" then
        return false
    end

    local db = ensureDatabase()
    for index = #db.records, 1, -1 do
        if db.records[index].id == recordID then
            table.remove(db.records, index)
            indexReady = false
            rebuildIndex()
            notifyChanged()
            return true
        end
    end

    return false
end

function catcher:Clear(addonName)
    local db = ensureDatabase()

    if not addonName then
        if #db.records == 0 then
            return
        end

        db.records = {}
        indexReady = false
        rebuildIndex()
        notifyChanged()
        return
    end

    local removed = false
    for index = #db.records, 1, -1 do
        if db.records[index].addon == addonName then
            table.remove(db.records, index)
            removed = true
        end
    end

    if not removed then
        return
    end

    indexReady = false
    rebuildIndex()
    notifyChanged()
end

local function formatTime(value)
    if type(value) ~= "number" or value <= 0 or type(date) ~= "function" then
        return "unknown"
    end

    local ok, formatted = pcall(date, "%Y-%m-%d %H:%M:%S", value)
    if ok and type(formatted) == "string" then
        return formatted
    end

    return tostring(value)
end

local function safeOptionalText(value)
    if value == nil or isSecretValue(value) then
        return nil
    end

    local text = safeToString(value)
    if text == "" or text == "<restricted value>" or text == "<unprintable error>" then
        return nil
    end

    return text
end

local function currentAddonVersion(addonName)
    if type(addonName) ~= "string"
        or addonName == ""
        or addonName == "Unknown"
        or addonName == "Blizzard UI" then
        return nil
    end

    local metadata
    if type(C_AddOns) == "table" and type(C_AddOns.GetAddOnMetadata) == "function" then
        metadata = C_AddOns.GetAddOnMetadata
        local ok, value = pcall(metadata, addonName, "Version")
        if ok then
            return safeOptionalText(value)
        end
        return nil
    end

    if type(GetAddOnMetadata) == "function" then
        local ok, value = pcall(GetAddOnMetadata, addonName, "Version")
        if ok then
            return safeOptionalText(value)
        end
    end

    return nil
end

local function currentBuildContext()
    if type(GetBuildInfo) ~= "function" then
        return nil
    end

    local ok, version, buildNumber, buildDate, interfaceVersion = pcall(GetBuildInfo)
    if not ok then
        return nil
    end

    return {
        version = safeOptionalText(version),
        buildNumber = safeOptionalText(buildNumber),
        buildDate = safeOptionalText(buildDate),
        interfaceVersion = safeOptionalText(interfaceVersion),
    }
end

local function countOccurrences(records)
    local total = 0
    for _, record in ipairs(records) do
        total = total + (record.count or 1)
    end
    return total
end

function catcher:FormatRecord(record)
    if type(record) ~= "table" then
        return ""
    end

    return table.concat({
        "Addon: " .. (record.addon or "Unknown"),
        "Occurrences: " .. tostring(record.count or 1),
        "First seen: " .. formatTime(record.firstSeen),
        "Last seen: " .. formatTime(record.lastSeen),
        "",
        record.message or "",
        "",
        record.stack or "",
    }, "\n")
end

-- Shareable reports deliberately omit arbitrary error text and stack payloads.
-- Keep raw records available locally; pattern-based redaction cannot reliably
-- recognise every character name, chat message or private value.
local function reportAddonName(name)
    if type(name) ~= "string" or isSecretValue(name) then
        return "[unrecognised addon]"
    end
    if name == "All Addons" or name == "Blizzard UI" or name == "Unknown" then
        return name
    end
    if #name <= 100 and name:match("^[%w_%-]+$") then
        return name
    end
    return "[unrecognised addon]"
end

local function reportVersion(value)
    if type(value) ~= "string" or isSecretValue(value) or #value > 48 then
        return nil
    end
    if value:match("^%d[%d.]*$") then
        return value
    end
    local number, suffix = value:match("^(%d[%d.]*)%-([a-z]+%d*)$")
    if number and (suffix == "dev" or suffix:match("^alpha%d*$")
        or suffix:match("^beta%d*$") or suffix:match("^rc%d*$")) then
        return value
    end
    return nil
end

local function reportSourceLocations(record)
    local locations, seen = {}, {}
    local function collect(text)
        if type(text) ~= "string" or isSecretValue(text) then
            return
        end
        text = text:gsub("\\", "/")
        for path, line in text:gmatch("[Ii]nterface/[Aa]dd[Oo]ns/([%w_%-]+/[%w_/%-%.]+%.lua):(%d+)") do
            if #locations >= 12 then
                return
            end
            if #path <= 160 and #line <= 8 and not path:find("..", 1, true)
                and not path:find("//", 1, true) then
                local location = path .. ":" .. line
                if not seen[location] then
                    seen[location] = true
                    locations[#locations + 1] = location
                end
            end
        end
    end
    collect(record.message)
    collect(record.stack)
    return locations
end

local function reportErrorKind(message)
    if type(message) ~= "string" or isSecretValue(message) then
        return "unclassified"
    end
    for _, kind in ipairs({
        "attempt to index", "attempt to call", "attempt to compare",
        "attempt to perform arithmetic", "attempt to concatenate",
        "bad argument", "stack overflow", "assertion failed",
    }) do
        if message:find(kind, 1, true) then
            return kind
        end
    end
    return "unclassified"
end

local function formatShareableRecord(record)
    local parts = {
        "Addon: " .. reportAddonName(record.addon),
        "Occurrences: " .. tostring(record.count or 1),
        "Error category: " .. reportErrorKind(record.message),
        "Source locations (up to 12):",
    }
    local locations = reportSourceLocations(record)
    if #locations == 0 then
        parts[#parts + 1] = "[no recognised addon source location]"
    else
        for _, location in ipairs(locations) do
            parts[#parts + 1] = location
        end
    end
    return table.concat(parts, "\n")
end

function catcher:GetDiagnosticReportLimit()
    return MAX_REPORT_BYTES
end

function catcher:FormatDiagnosticReport(addonName)
    local records = self:GetRecords(addonName)
    local viewName = reportAddonName(addonName or "All Addons")
    local header = {
        "Utilistrasz Error Catcher diagnostic report",
        "Privacy-reduced report: review addon names and source paths before sharing.",
        "Raw messages, stack text and occurrence timestamps omitted.",
        "View: " .. viewName,
    }

    local targetVersion = reportVersion(currentAddonVersion(addonName))
    if targetVersion then
        header[#header + 1] = "Current addon version: " .. targetVersion
    elseif addonName and addonName ~= "Unknown" and addonName ~= "Blizzard UI" then
        header[#header + 1] = "Current addon version: unavailable"
    end

    local catcherVersion = reportVersion(currentAddonVersion("FibreMaranta-Utilistrasz"))
    if catcherVersion then
        header[#header + 1] = "Current Utilistrasz version: " .. catcherVersion
    end

    local build = currentBuildContext()
    if build then
        build.version = reportVersion(build.version)
        build.buildNumber = reportVersion(build.buildNumber)
        build.interfaceVersion = reportVersion(build.interfaceVersion)
        local client = "Current client:"
        if build.version then
            client = client .. " " .. build.version
        end
        if build.buildNumber then
            client = client .. " build " .. build.buildNumber
        end
        header[#header + 1] = client

        if build.interfaceVersion then
            header[#header + 1] = "Current interface: " .. build.interfaceVersion
        end
    end

    header[#header + 1] = "Handler: " .. self:GetHandlerStatus()
    header[#header + 1] = "Recording: " .. (self:IsEnabled() and "ON" or "OFF")
    header[#header + 1] = string.format(
        "Stored in view: %d unique / %d occurrences",
        #records,
        countOccurrences(records)
    )
    header[#header + 1] =
        "Note: client/addon versions are current report context; persistent errors may predate them."

    local parts = {
        table.concat(header, "\n"),
    }
    local currentLength = #parts[1]

    if #records == 0 then
        parts[#parts + 1] = "\n\nNo stored errors in this view."
        return table.concat(parts), false, 0
    end

    local truncationReserve = 140
    local included = 0
    local truncatedReport = false

    for index, record in ipairs(records) do
        local section = string.format(
            "\n\n===== Error %d of %d =====\n%s",
            index,
            #records,
            formatShareableRecord(record)
        )

        if currentLength + #section > MAX_REPORT_BYTES - truncationReserve then
            truncatedReport = true
            break
        end

        parts[#parts + 1] = section
        currentLength = currentLength + #section
        included = included + 1
    end

    if truncatedReport then
        parts[#parts + 1] = string.format(
            "\n\n[Report truncated: %d of %d unique errors included. Full stored details remain local; review before sharing.]",
            included,
            #records
        )
    end

    local report = table.concat(parts)
    if #report > MAX_REPORT_BYTES then
        report = truncate(report, MAX_REPORT_BYTES)
        truncatedReport = true
    end

    return report, truncatedReport, included
end

local function errorHandler(message)
    -- Keep the guard active across recording AND the previous handler.
    -- A handler or observer that reports its own failure must not recurse.
    if handlingError then return end
    handlingError = true
    local stackOK, stack = pcall(captureStack)
    pcall(catcher.Record, catcher, message, stackOK and stack or "")

    local ok, result
    if type(previousErrorHandler) == "function" and previousErrorHandler ~= errorHandler then
        ok, result = pcall(previousErrorHandler, message)
    end
    handlingError = false
    if ok then return result end
end

local function recordBugGrabberError(_, errorObject)
    if type(errorObject) == "string"
        and _G and type(_G.BugGrabber) == "table"
        and type(_G.BugGrabber.GetErrorByID) == "function" then
        local ok, resolved = pcall(_G.BugGrabber.GetErrorByID, _G.BugGrabber, errorObject)
        if ok then
            errorObject = resolved
        end
    end

    if type(errorObject) ~= "table" then
        return
    end

    pcall(catcher.Record, catcher, errorObject.message, errorObject.stack)
end

function catcher:Install()
    if type(geterrorhandler) ~= "function" or type(seterrorhandler) ~= "function" then
        return false, "unsupported"
    end

    local current = geterrorhandler()
    if current == errorHandler then
        return true, "active"
    end

    if installedOnce then
        return false, installBlocked and "blocked" or "replaced"
    end

    previousErrorHandler = current
    seterrorhandler(errorHandler)
    installedOnce = true

    local installed = geterrorhandler() == errorHandler
    installBlocked = not installed
    return installed, installed and "active" or "blocked"
end

function catcher:TryIntegrateWithBugGrabber()
    if externalSource then
        return true, externalSource
    end

    if self:GetHandlerStatus() == "active" then
        return false, "handler-active"
    end

    local bugGrabber = _G and _G.BugGrabber
    if type(bugGrabber) ~= "table" then
        return false, "unavailable"
    end

    if not bugGrabber.RegisterCallback and type(bugGrabber.setupCallbacks) == "function" then
        pcall(bugGrabber.setupCallbacks)
    end

    if type(bugGrabber.RegisterCallback) == "function" then
        local ok = pcall(
            bugGrabber.RegisterCallback,
            catcher,
            "BugGrabber_BugGrabbed",
            recordBugGrabberError
        )
        if ok then
            externalSource = "BugGrabber"
            return true, externalSource
        end
    end

    if type(EventRegistry) == "table"
        and type(EventRegistry.RegisterCallback) == "function" then
        local ok = pcall(
            EventRegistry.RegisterCallback,
            EventRegistry,
            "BugGrabber.BugGrabbed",
            recordBugGrabberError
        )
        if ok then
            if type(EventRegistry.TriggerEvent) == "function" then
                pcall(EventRegistry.TriggerEvent, EventRegistry, "BugGrabber.DisplayRegistered")
            end
            externalSource = "BugGrabber"
            return true, externalSource
        end
    end

    return false, "unsupported"
end

function catcher:GetHandlerStatus()
    if externalSource then
        return externalSource
    end

    if type(geterrorhandler) ~= "function" then
        return "unsupported"
    end

    if geterrorhandler() == errorHandler then
        return "active"
    end

    if installedOnce then
        return installBlocked and "blocked" or "replaced"
    end

    return "inactive"
end

catcher:Install()
