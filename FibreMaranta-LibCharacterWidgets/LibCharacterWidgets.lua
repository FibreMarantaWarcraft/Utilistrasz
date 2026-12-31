local MAJOR = "LibCharacterWidgets-1.0"
local MINOR = 4

local lib = _G[MAJOR]
if type(lib) ~= "table" then lib = {} end
_G[MAJOR] = lib
_G.LibCharacterWidgets = lib
if type(lib.minor) == "number" and lib.minor >= MINOR then return end
lib.major = MAJOR
lib.minor = MINOR

-- These constructors create only caller-owned children. No native frame
-- discovery, event registration, saved data or window-opening behaviour.

function lib.SetShown(region, shown)
    if not region then return end
    if type(region.SetShown) == "function" then
        region:SetShown(shown == true)
    elseif shown and type(region.Show) == "function" then
        region:Show()
    elseif not shown and type(region.Hide) == "function" then
        region:Hide()
    end
end

function lib.GetWidth(frame)
    if not frame or type(frame.GetWidth) ~= "function" then return nil end
    local ok, value = pcall(frame.GetWidth, frame)
    if ok and type(value) == "number" and value > 0 then return value end
end

function lib.CreateText(parent, width, height, x, y, text, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    label:SetSize(width, height)
    label:SetPoint("TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("MIDDLE")
    label:SetText(text or "")
    return label
end

local function setAtlas(texture, atlas)
    if not texture or type(texture.SetAtlas) ~= "function" then return false end
    local ok, result = pcall(texture.SetAtlas, texture, atlas, false)
    return ok and result ~= false
end

function lib.CreateDivider(parent, x, y, width)
    local divider = parent:CreateTexture(nil, "ARTWORK")
    divider:SetSize(width, 4)
    divider:SetPoint("TOPLEFT", x, y)
    if not setAtlas(divider, "UI-Character-Info-ScrollLine")
        and type(divider.SetColorTexture) == "function" then
        divider:SetColorTexture(0.48, 0.38, 0.20, 0.55)
    end
    return divider
end

function lib.CreateActionButton(parent, width, height, x, y, text, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(text or "")
    button:SetScript("OnClick", callback)
    return button
end

function lib.CreateTextLink(parent, width, height, x, y, text, callback)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button:SetPoint("TOPLEFT", x, y)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetAllPoints(button)
    button.label:SetJustifyH("CENTER")
    button.label:SetText(text)
    button.underline = button:CreateTexture(nil, "ARTWORK")
    button.underline:SetHeight(2)
    button.underline:SetPoint("BOTTOMLEFT", 4, 0)
    button.underline:SetPoint("BOTTOMRIGHT", -4, 0)
    if type(button.underline.SetColorTexture) == "function" then
        button.underline:SetColorTexture(0.85, 0.65, 0.20, 1)
    end
    button.underline:Hide()
    button:SetScript("OnClick", callback)
    return button
end

function lib.SetTextLinkSelected(button, selected)
    if not button then return end
    if button.underline then lib.SetShown(button.underline, selected) end
end

function lib.CreateSectionHeader(parent, width, x, y, text)
    local header = CreateFrame("Frame", nil, parent)
    header:SetSize(width, 22)
    header:SetPoint("TOPLEFT", x, y)

    header.background = header:CreateTexture(nil, "BACKGROUND")
    header.background:SetAllPoints(header)
    if not setAtlas(header.background, "UI-Character-Info-Title")
        and type(header.background.SetColorTexture) == "function" then
        header.background:SetColorTexture(0.12, 0.10, 0.07, 0.72)
    end

    header.label = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    header.label:SetPoint("LEFT", header, "LEFT", 10, 0)
    header.label:SetPoint("RIGHT", header, "RIGHT", -10, 0)
    header.label:SetJustifyH("LEFT")
    header.label:SetText(text)
    return header
end

function lib.CreateListRow(parent, width, height, x, y, callback)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(width, height)
    row:SetPoint("TOPLEFT", x, y)

    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints(row)
    if not setAtlas(row.background, "UI-Character-Info-Line-Bounce2")
        and type(row.background.SetColorTexture) == "function" then
        row.background:SetColorTexture(0.04, 0.04, 0.04, 0.30)
    end

    if type(row.SetHighlightTexture) == "function" then
        row:SetHighlightTexture("Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar-Blue", "ADD")
    end
    row:SetScript("OnClick", callback)
    return row
end

-- Opt-in selection art: ordinary clickable rows allocate no extra texture.
function lib.CreateRowSelection(row)
    if row.selected then return row.selected end
    local selected = row:CreateTexture(nil, "ARTWORK")
    selected:SetAllPoints(row)
    local applied = false
    if type(selected.SetTexture) == "function" then
        local ok, result = pcall(selected.SetTexture, selected,
            "Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar")
        applied = ok and result ~= false
    end
    if not applied and type(selected.SetColorTexture) == "function" then
        selected:SetColorTexture(0.75, 0.55, 0.15, 0.18)
    end
    selected:Hide()
    row.selected = selected
    return selected
end

function lib.SetRowSelected(row, selected)
    if not row then return end
    local texture = row.selected
    if selected and not texture then texture = lib.CreateRowSelection(row) end
    lib.SetShown(texture, selected)
end

local function isCount(value)
    return type(value) == "number" and value >= 0 and value < math.huge
        and value == math.floor(value)
end

local pagination = {}
pagination.__index = pagination

-- Update is silent: callers can refresh or shrink their data without
-- recursively notifying their own refresh callback. The returned offset
-- is zero-based; the caller owns the row pool and data.
function pagination:Update(itemCount, requestedPage)
    assert(isCount(itemCount), "itemCount must be a finite nonnegative integer")
    local pages = math.max(1, math.ceil(itemCount / self.pageSize))
    local page = requestedPage
    if page == nil then page = self.page end
    if not isCount(page) then page = 1 end
    page = math.min(math.max(1, page), pages)
    self.itemCount, self.page, self.pages = itemCount, page, pages
    self.pageText:SetText(string.format("%d / %d", page, pages))
    lib.SetShown(self.previous, page > 1)
    lib.SetShown(self.next, page < pages)
    return (page - 1) * self.pageSize
end

function pagination:Move(delta)
    if delta ~= -1 and delta ~= 1 then return false end
    local target = self.page + delta
    if target < 1 or target > self.pages then return false end
    self:Update(self.itemCount, target)
    if self.onChange then self.onChange(self.page) end
    return true
end

-- Three fixed controls; no polling or allocation on page changes.
function lib.CreatePagination(parent, x, y, pageSize, onChange)
    assert(isCount(pageSize) and pageSize > 0, "pageSize must be a positive integer")
    assert(onChange == nil or type(onChange) == "function", "onChange must be a function")
    local pager = setmetatable({ pageSize = pageSize, page = 1, onChange = onChange }, pagination)
    pager.previous = lib.CreateTextLink(parent, 34, 22, x, y, "<", function() pager:Move(-1) end)
    pager.pageText = lib.CreateText(parent, 66, 22, x + 36, y, "1 / 1")
    pager.pageText:SetJustifyH("CENTER")
    pager.next = lib.CreateTextLink(parent, 34, 22, x + 102, y, ">", function() pager:Move(1) end)
    pager:Update(0)
    return pager
end

-- Search is deliberately literal and byte-case-insensitive. Callers supply
-- the searchable fields; the widget never inspects or owns their records.
function lib.NormalizeSearch(value)
    if type(value) ~= "string" then return "" end
    return value:match("^%s*(.-)%s*$"):lower()
end

function lib.MatchesSearch(query, ...)
    if query == "" then return true end
    for index = 1, select("#", ...) do
        local value = select(index, ...)
        if type(value) == "string" and value:lower():find(query, 1, true) then
            return true
        end
    end
    return false
end

-- One input and one clear button. Silent programmatic changes avoid
-- recursive refreshes even on clients that fire OnTextChanged in SetText.
function lib.CreateSearchBox(parent, width, x, y, onChange)
    assert(type(width) == "number" and width >= 80, "search width must be at least 80")
    assert(onChange == nil or type(onChange) == "function", "onChange must be a function")
    local search = { query = "" }
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetSize(width - 30, 22)
    edit:SetPoint("TOPLEFT", x, y)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(80)
    search.edit = edit
    search.clear = lib.CreateActionButton(parent, 24, 22, x + width - 24, y, "X", function()
        search:SetQuery("", true)
        edit:ClearFocus()
    end)

    function search:GetQuery()
        return self.query
    end

    function search:SetQuery(value, notify)
        value = type(value) == "string" and value or ""
        local previous = self.query
        self.updating = true
        if edit:GetText() ~= value then edit:SetText(value) end
        self.updating = false
        self.query = lib.NormalizeSearch(edit:GetText())
        lib.SetShown(self.clear, self.query ~= "")
        if notify and previous ~= self.query and onChange then
            onChange(self.query)
        end
    end

    edit:SetScript("OnTextChanged", function()
        if not search.updating then search:SetQuery(edit:GetText(), true) end
    end)
    edit:SetScript("OnEscapePressed", function() edit:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function() edit:ClearFocus() end)
    search:SetQuery("")
    return search
end

-- The list owns a fixed number of row frames, not the caller's records.
-- Offsets are zero-based; each binding receives a one-based data index.
local scrollList = {}
scrollList.__index = scrollList

function scrollList:Update(itemCount, requestedOffset)
    assert(isCount(itemCount) and itemCount <= 2147483647, "invalid item count")
    local offset = requestedOffset
    if offset == nil then offset = self.offset end
    if not isCount(offset) then offset = 0 end
    local maximum = math.max(0, itemCount - self.visibleRows)
    self.count = itemCount
    self.maximum = maximum
    self.offset = math.min(offset, maximum)

    -- Native sliders may synchronously notify when their range/value changes.
    self.updating = true
    self.slider:SetMinMaxValues(0, math.max(1, maximum))
    self.slider:SetValue(self.offset)
    self.updating = false
    lib.SetShown(self.slider, maximum > 0)

    for slot, row in ipairs(self.rows) do
        local index = self.offset + slot
        if index <= itemCount then
            self.bindRow(row, index)
            row:Show()
        else
            self.bindRow(row, nil)
            row:Hide()
        end
    end
    return self.offset
end

function scrollList:ScrollTo(offset)
    if not isCount(offset) then return false end
    offset = math.min(offset, self.maximum)
    if offset == self.offset then return false end
    self:Update(self.count, offset)
    return true
end

function scrollList:ScrollBy(delta)
    if type(delta) ~= "number" or delta ~= delta or math.abs(delta) > 2147483647
        or delta ~= math.floor(delta) then return false end
    return self:ScrollTo(math.max(0, self.offset + delta))
end

-- The factory creates a fresh row under the supplied frame. The library
-- positions it; the binder refreshes all item-specific state (nil clears).
function lib.CreateScrollList(parent, width, x, y, visibleRows, rowHeight, createRow, bindRow)
    assert(isCount(visibleRows) and visibleRows >= 1 and visibleRows <= 64, "invalid row count")
    assert(type(width) == "number" and width >= 80 and width <= 4096, "invalid list width")
    assert(type(rowHeight) == "number" and rowHeight >= 12 and rowHeight <= 128, "invalid row height")
    assert(type(createRow) == "function" and type(bindRow) == "function", "row callbacks required")

    local list = setmetatable({ visibleRows = visibleRows, offset = 0, rows = {}, bindRow = bindRow }, scrollList)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, visibleRows * rowHeight)
    frame:SetPoint("TOPLEFT", x, y)
    list.frame = frame
    local rowWidth = width - 22
    for slot = 1, visibleRows do
        local row = assert(createRow(frame, rowWidth, rowHeight), "row factory must return a frame")
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(slot - 1) * rowHeight)
        row:SetSize(rowWidth, rowHeight)
        list.rows[slot] = row
    end

    local slider = CreateFrame("Slider", nil, frame)
    slider:SetSize(16, visibleRows * rowHeight)
    slider:SetPoint("TOPRIGHT", 0, 0)
    slider:SetOrientation("VERTICAL")
    slider:SetValueStep(1)
    if type(slider.SetObeyStepOnDrag) == "function" then slider:SetObeyStepOnDrag(true) end
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(slider)
    track:SetColorTexture(0.10, 0.08, 0.05, 0.65)
    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(16, math.min(24, rowHeight))
    thumb:SetColorTexture(0.65, 0.48, 0.23, 1)
    slider:SetThumbTexture(thumb)
    list.slider = slider
    slider:SetScript("OnValueChanged", function(_, value)
        if not list.updating and type(value) == "number" and value == value
            and value >= 0 and value < math.huge then
            list:ScrollTo(math.floor(value + 0.5))
        end
    end)

    local function wheel(_, delta)
        if type(delta) == "number" and delta ~= 0 and delta == delta then
            list:ScrollBy(delta > 0 and -1 or 1)
        end
    end
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", wheel)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", wheel)
    -- Rows are caller-created. Hook rather than replace any existing script.
    for _, row in ipairs(list.rows) do
        row:EnableMouseWheel(true)
        row:HookScript("OnMouseWheel", wheel)
    end
    list:Update(0)
    return list
end
