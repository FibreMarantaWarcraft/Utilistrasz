-- Independent mail preparation primitives. Native writes only via explicit caller adapters.
local MAJOR, MINOR = "FibreMaranta-LibMailPreparation-1.0", 2
local existing = _G[MAJOR]
if type(existing) == "table" and type(existing.minor) == "number" and existing.minor >= MINOR then
    return existing
end
local lib = {major = MAJOR, minor = MINOR}
local DEFAULT_MAX, MAX_ATTACHMENTS = 12, 24

local function readable(api, value)
    if type(api.issecretvalue) ~= "function" then return true end
    local ok, secret = pcall(api.issecretvalue, value)
    return ok and secret == false
end

local function read(api, fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn, ...)
    if not ok or not readable(api, value) then return false end
    return true, value
end

local function integer(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum
        and value == math.floor(value)
end

function lib.AttachmentLimit(api)
    local value = api.ATTACHMENTS_MAX_SEND
    if not readable(api, value) or (type(value) ~= "number" and type(value) ~= "string") then
        return DEFAULT_MAX
    end
    value = tonumber(value)
    if not value or value ~= value or math.abs(value) == math.huge then return DEFAULT_MAX end
    return math.max(1, math.min(math.floor(value), MAX_ATTACHMENTS))
end

local function hasMoney(api, getter)
    if getter == nil then return false end -- optional on some supported clients
    local ok, amount = read(api, getter)
    return not ok or type(amount) ~= "number" or amount ~= 0
end

local function hasText(api, edit, confirmed, strict)
    if edit == nil then return strict == true end
    if not readable(api, edit) or (type(edit) ~= "table" and type(edit) ~= "userdata") then return true end
    local ok, value = read(api, edit.GetText, edit)
    if not ok or type(value) ~= "string" then return true end
    if confirmed ~= nil then return value ~= "" and value ~= confirmed end
    if strict then return value ~= "" end
    return value:match("%S") ~= nil
end

-- Compatibility mode mirrors existing consumers' optional fields and whitespace
-- semantics. New preparation callers should use strict=true. A confirmed header
-- is supplied only by the consumer after a matching native send success.
-- This function never edits fields and does not itself establish send ownership.
function lib.HasExistingDraft(api, confirmedHeader, strict)
    if type(api) ~= "table" then return true end
    if confirmedHeader ~= nil then
        if type(confirmedHeader) ~= "table" or type(confirmedHeader.recipient) ~= "string"
            or type(confirmedHeader.subject) ~= "string" then return true end
    end
    if hasMoney(api, api.GetSendMailMoney) or hasMoney(api, api.GetSendMailCOD) then return true end
    if strict and (type(api.GetSendMailMoney) ~= "function" or type(api.GetSendMailCOD) ~= "function") then
        return true
    end
    for index = 1, lib.AttachmentLimit(api) do
        local ok, value = read(api, api.HasSendMailItem, index)
        if not ok or (value ~= false and value ~= nil) or (strict and value ~= false) then return true end
    end
    return hasText(api, api.SendMailNameEditBox, confirmedHeader and confirmedHeader.recipient, strict)
        or hasText(api, api.SendMailSubjectEditBox, confirmedHeader and confirmedHeader.subject, strict)
        or hasText(api, api.SendMailBodyEditBox, nil, strict)
end

-- New consumers must supply normalized, positive bag evidence and exact links.
-- No guessing from an absent binding flag or a cached item ID alone.
local function validStack(item)
    return type(item) == "table" and integer(item.bag, 0, 20)
        and integer(item.slot, 1, 1000) and integer(item.itemID, 1, 2147483647)
        and integer(item.count, 1, 100000) and type(item.link) == "string" and #item.link <= 2048
        and tonumber(item.link:match("|Hitem:(%d+):[^|]*|h") or item.link:match("|Hitem:(%d+)|h")) == item.itemID
        and item.bound == false and item.locked == false and item.mailable == true
end

function lib.CheckStack(expected, observed)
    if not validStack(expected) or not validStack(observed) then return false, "unsafe-stack" end
    if expected.bag ~= observed.bag or expected.slot ~= observed.slot
        or expected.itemID ~= observed.itemID or expected.link ~= observed.link
        or expected.count ~= observed.count then return false, "stack-changed" end
    return true
end

-- Explicit caller-provided batch. Validate all selections before any mutation.
-- The caller owns recipient policy and re-reads normalized live stack evidence.
-- This is not a reservation; each stack still requires a second check at pickup.
function lib.CheckBatch(api, rows, readStack)
    if type(api) ~= "table" or type(rows) ~= "table" or type(readStack) ~= "function" then
        return false, "invalid-batch"
    end
    local limit, count = lib.AttachmentLimit(api), 0
    for index in pairs(rows) do
        count = count + 1
        if count > limit or not integer(index, 1, limit) then return false, "batch-limit" end
    end
    if count == 0 then return false, "empty-batch" end
    local seen = {}
    for index = 1, count do
        local item = rows[index]
        if not validStack(item) then return false, "unsafe-stack", index end
        local slotKey = item.bag .. ":" .. item.slot
        if seen[slotKey] then return false, "duplicate-slot", index end
        seen[slotKey] = true
        local ok, observed = read(api, readStack, item.bag, item.slot)
        if not ok then return false, "stack-unavailable", index end
        local same, reason = lib.CheckStack(item, observed)
        if not same then return false, reason, index end
    end
    return true
end

-- Player-requested preparation only. Adapter methods are synchronous and
-- receive normalized readable evidence; no timers, reset, send or blind rollback.
local preparing = false

local function validText(value, limit)
    return type(value) == "string" and #value > 0 and #value <= limit
        and value:match("%S") ~= nil and not value:find("[%c|]")
end

local function samePayload(expected, actual)
    return type(actual) == "table" and actual.itemID == expected.itemID
        and actual.link == expected.link and actual.count == expected.count
end

local function copySelection(rows, limit)
    if type(rows) ~= "table" or getmetatable(rows) then return nil end
    local count = 0
    for index in pairs(rows) do
        count = count + 1
        if count > limit or not integer(index, 1, limit) then return nil end
    end
    if count == 0 then return nil end
    local result, seen = {}, {}
    for index = 1, count do
        local row = rows[index]
        if not validStack(row) then return nil end
        local key = row.bag .. ":" .. row.slot
        if seen[key] then return nil end
        seen[key] = true
        result[index] = {bag = row.bag, slot = row.slot, itemID = row.itemID,
            link = row.link, count = row.count, bound = false, locked = false, mailable = true}
    end
    return result
end

local function positive(adapter, fn, ...)
    local ok, value = read(adapter, fn, ...)
    return ok and value == true
end

-- Check the entire native surface, not just the next attachment. False is
-- the only accepted empty cursor/slot marker; nil is unavailable evidence.
local function checkState(adapter, recipient, subject, rows, attached, cursor, requireSend, limit)
    local ok, state = read(adapter, adapter.readState)
    if not ok or type(state) ~= "table" or state.mailOpen ~= true
        or (requireSend and state.sendVisible ~= true)
        or state.recipient ~= recipient or state.subject ~= subject or state.body ~= ""
        or state.money ~= 0 or state.cod ~= 0 or type(state.attachments) ~= "table" then
        return false
    end
    if cursor then
        if not samePayload(cursor, state.cursor) then return false end
    elseif state.cursor ~= false then return false end
    for index = 1, limit do
        local value = state.attachments[index]
        if index <= attached then
            if not samePayload(rows[index], value) then return false end
        elseif value ~= false then return false end
    end
    return true
end

local function prepare(adapter, request, progress)
    if type(adapter) ~= "table" or type(request) ~= "table"
        or request.playerRequested ~= true or not validText(request.recipient, 100)
        or not validText(request.subject, 128)
        or not validText(request.scope, 256) then return "invalid-request" end
    for _, name in ipairs({"readState", "readStack", "canPrepare", "showSend", "setHeader", "pickup", "attach"}) do
        if type(adapter[name]) ~= "function" then return "adapter-unavailable" end
    end
    local limit = adapter.attachmentLimit
    if not integer(limit, 1, MAX_ATTACHMENTS) then return "attachment-limit-unknown" end
    local rows = copySelection(request.rows, limit)
    if not rows then return "invalid-selection" end
    local recipient, subject, scope = request.recipient, request.subject, request.scope
    local function permitted()
        return positive(adapter, adapter.canPrepare, recipient, scope)
    end
    local function state(name, title, count, cursor, requireSend)
        return checkState(adapter, name, title, rows, count, cursor, requireSend, limit)
    end
    local function current(item)
        local ok, observed = read(adapter, adapter.readStack, item.bag, item.slot)
        return ok and lib.CheckStack(item, observed)
    end

    if not permitted() then return "recipient-unavailable" end
    if not state("", "", 0, nil, false) then return "draft-or-cursor-unavailable" end
    for _, item in ipairs(rows) do
        if not current(item) then return "stack-changed" end
    end
    -- showSend can run native hooks. Recheck after handoff before writing.
    if not positive(adapter, adapter.showSend) then return "send-pane-unavailable" end
    if not permitted() or not state("", "", 0, nil, true) then return "context-changed" end

    progress.review = true -- any subsequent failed write may leave a real draft
    if not positive(adapter, adapter.setHeader, recipient, subject) then return "header-unverified" end
    if not permitted() or not state(recipient, subject, 0, nil, true) then return "header-unverified" end
    for index, item in ipairs(rows) do
        if not permitted() or not state(recipient, subject, index - 1, nil, true) then
            return "context-changed"
        end
        if not current(item) then return "stack-changed" end
        progress.cursorUncertain = true
        if not positive(adapter, adapter.pickup, item.bag, item.slot) then return "pickup-unverified" end
        if not permitted() or not state(recipient, subject, index - 1, item, true) then
            return "cursor-or-draft-changed"
        end
        if not positive(adapter, adapter.attach, index) then return "attachment-unverified" end
        if not state(recipient, subject, index, nil, true) then return "attachment-unverified" end
        progress.attached = index
        progress.cursorUncertain = false
    end
    if not permitted() then return "recipient-unavailable" end
    return "prepared"
end

-- Only one synchronous attempt can run at once across library consumers.
-- Do not infer successful send from a prepared draft. On failure, preserve
-- every native field and cursor; a consumer must leave the draft reviewable.
function lib.Prepare(adapter, request)
    if preparing then return {status = "busy", attached = 0, review = false, cursorUncertain = false} end
    preparing = true
    local result = {attached = 0, review = false, cursorUncertain = false}
    local ok, status = pcall(prepare, adapter, request, result)
    preparing = false
    result.status = ok and status or "adapter-error"
    return result
end

_G[MAJOR] = lib
return lib
