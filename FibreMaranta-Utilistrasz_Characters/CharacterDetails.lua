local _, namespace = ...
local roles = assert(namespace.roles, "Character Roles model must load first")
local widgets = assert(_G["LibCharacterWidgets-1.0"], "LibCharacterWidgets must load first")

local TAB_ID = "UTILISTRASZ_CHARACTER_DETAILS"
local COMPACT_KEY = "compact"
local MARGIN = 12
local EMPTY_STATUS = "Choose a row or summary."
local FIELDS = {
    { "Name", "name", "INV_Misc_Note_01" },
    { "Guild", "guild", "INV_Misc_TabardPVP_01" },
    { "Class", "class", "INV_Sword_04" },
    { "Race", "race", "INV_Misc_Book_09" },
    { "Level", "level", "Spell_Holy_BlessingOfStrength" },
    { "Faction", "faction", "INV_Misc_GroupNeedMore" },
    { "Realm", "realm", "INV_Misc_Map_01" },
}

local function textColour(region, r, g, b)
    if type(region.SetTextColor) == "function" then region:SetTextColor(r, g, b) end
end

local function status(view, message, ready)
    textColour(view.copyStatus, ready and 1 or 0.78, ready and 0.84 or 0.71, ready and 0.48 or 0.6)
    view.copyStatus:SetText(message)
end

local function readValue(expectedType, getter, ...)
    if type(getter) ~= "function" then return nil end
    local ok, value = pcall(getter, ...)
    if not ok then return nil end
    if type(issecretvalue) == "function" then
        local readable, secret = pcall(issecretvalue, value)
        if not readable or secret then return nil end
    end
    if type(value) ~= expectedType then return nil end
    if expectedType == "number" then
        if value <= 0 or value >= math.huge or value ~= math.floor(value) then return nil end
        return tostring(value)
    end
    if value == "" or #value > 200
        or value:find("[%c|]") then return nil end
    value = value:match("^%s*(.-)%s*$")
    return value ~= "" and value or nil
end

function roles:InstallCharacterDetailsIntegration()
    if self.characterDetailsRegistered then return true end
    local lib = self:GetCharacterTabLibrary()
    if not lib or type(lib.RegisterTab) ~= "function" then return false end

    lib:RegisterTab(TAB_ID, {
        label = "Character Details",
        shortLabel = "Details",
        order = 25,
        icon = "Interface\\Icons\\INV_Misc_Note_01",
        tooltip = "Character Details",
        description = "Select your current character's details for copying.",
        contentMode = "full",
        build = function(view) self:BuildCharacterDetailsView(view) end,
        onShow = function(view) self:ShowCharacterDetails(view) end,
        onHide = function(view) self:HideCharacterDetails(view) end,
    })
    self.characterDetailsRegistered = true
    return true
end

function roles:BuildCharacterDetailsView(view)
    view.detailsHeader = widgets.CreateSectionHeader(view, 1, MARGIN, -8, "Character information")
    view.copyHelp = widgets.CreateText(view, 1, 18, MARGIN, -30, "Select a row, then use your copy shortcut.")
    textColour(view.copyHelp, 0.81, 0.74, 0.62)
    view.detailRows = {}

    for index, field in ipairs(FIELDS) do
        local label, key = field[1], field[2]
        local button = CreateFrame("Button", nil, view)
        button:SetScript("OnClick", function() self:SelectCharacterDetails(view, key) end)
        local background = button:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints(button)
        local accent = button:CreateTexture(nil, "ARTWORK")
        accent:SetPoint("TOPLEFT", 0, 0)
        accent:SetPoint("BOTTOMLEFT", 0, 0)
        accent:SetWidth(3)
        local hover = button:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints(button)
        hover:SetColorTexture(1, 0.80, 0.42, 0.12)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("LEFT", button, "LEFT", 9, 0)
        icon:SetTexture("Interface\\Icons\\" .. field[3])
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local caption = widgets.CreateText(button, 53, 22, 33, 0, label, "GameFontNormalSmall")
        local value = widgets.CreateText(button, 1, 22, 92, 0, "")
        if type(value.SetWordWrap) == "function" then value:SetWordWrap(false) end
        button:SetScript("OnEnter", function(control)
            local current = view.details and view.details[key]
            if current and GameTooltip then
                view.detailsTooltipOwner = control
                GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
                GameTooltip:SetText(label)
                GameTooltip:AddLine(current, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", function(control)
            if view.detailsTooltipOwner == control then self:HideCharacterDetailsTooltip(view) end
        end)
        view.detailRows[index] = { value = value, button = button, caption = caption,
            background = background, accent = accent, icon = icon, key = key }
    end

    view.copyAllButton = widgets.CreateActionButton(view, 1, 23, MARGIN, 0, "Full summary",
        function() self:SelectCharacterDetails(view) end)
    view.compactButton = widgets.CreateActionButton(view, 1, 23, MARGIN, 0, "One line",
        function() self:SelectCharacterDetails(view, COMPACT_KEY) end)
    view.mailNameButton = widgets.CreateActionButton(view, 1, 23, MARGIN, 0, "Mail name",
        function() self:SelectCharacterDetails(view, "mailName") end)
    view.previewHeader = widgets.CreateSectionHeader(view, 1, MARGIN, -263, "Copy preview")
    view.copyStatus = widgets.CreateText(view, 1, 20, MARGIN, -287, EMPTY_STATUS)
    local inset = CreateFrame("Frame", nil, view, "InsetFrameTemplate")
    view.copyInset = inset
    local backing = inset:CreateTexture(nil, "BACKGROUND")
    backing:SetPoint("TOPLEFT", inset, "TOPLEFT", 3, -3)
    backing:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -3, 3)
    backing:SetColorTexture(0.08, 0.06, 0.04, 0.94)
    view.previewBacking = backing
    local scroll = CreateFrame("ScrollFrame", "UtilistraszCharacterDetailsScroll", inset, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(frame, delta)
        local maximum = math.max(0, view.copyBox:GetHeight() - frame:GetHeight())
        frame:SetVerticalScroll(math.max(0, math.min(maximum, (frame:GetVerticalScroll() or 0) - delta * 30)))
    end)
    view.copyScroll = scroll
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetSize(1, 1)
    edit:SetFontObject("GameFontHighlightSmall")
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetTextInsets(2, 2, 2, 2)
    textColour(edit, 0.94, 0.87, 0.73)
    edit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    edit:SetScript("OnEditFocusLost", function()
        if view.detailsActive and view.copyText ~= "" then
            self:ClearCharacterDetailsSelection(view, "Select a field again to copy.", true)
        end
    end)
    edit:SetScript("OnTextChanged", function(box, userInput)
        if userInput then
            box:SetText(view.copyText ~= "" and view.copyText or view.previewText or "")
            box:HighlightText()
        end
        self:ResizeCharacterDetailsPreview(view)
    end)
    view.copyBox = edit
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function() self:ResizeCharacterDetailsPreview(view) end)
    view.copyText = ""
    view:SetScript("OnEvent", function()
        if view.detailsActive then self:RefreshCharacterDetails(view) end
    end)
    view:SetScript("OnSizeChanged", function() self:LayoutCharacterDetails(view) end)
    self:LayoutCharacterDetails(view)
end

function roles:LayoutCharacterDetails(view)
    local width = widgets.GetWidth(view) or 340
    if width < 1 then return end
    local inner = math.max(1, math.floor(width) - MARGIN * 2)
    local height = math.floor(view:GetHeight())
    local split = inner >= 536
    local left = split and math.floor(inner * 0.51) or inner
    local right = split and inner - left - 16 or inner
    local x = split and MARGIN + left + 16 or MARGIN
    local step = split and math.min(52, math.max(26, math.floor((height - 62) / #FIELDS))) or 26
    local function place(widget, offset, y, size)
        widget:ClearAllPoints()
        widget:SetPoint("TOPLEFT", offset, y)
        widget:SetWidth(math.max(1, size))
    end
    view.detailsHeader:SetWidth(left)
    view.copyHelp:SetWidth(left)
    for index, row in ipairs(view.detailRows) do
        place(row.button, MARGIN, -49 - (index - 1) * step, left)
        row.button:SetHeight(step - 3)
        row.caption:SetHeight(step - 3)
        row.value:SetHeight(step - 3)
        row.value:SetWidth(math.max(1, left - 102))
    end
    place(view.previewHeader, x, split and -8 or -263, right)
    place(view.copyStatus, x, split and -29 or -286, right)
    local previewHeight = split and math.max(40, step * #FIELDS - 97)
        or math.max(1, math.min(132, height - 321))
    place(view.copyInset, x, split and -49 or -309, right)
    view.copyInset:SetHeight(previewHeight)
    local actionWidth = split and right or math.floor((inner - 8) / 3)
    for index, button in ipairs({ view.copyAllButton, view.compactButton, view.mailNameButton }) do
        local offset = split and x or MARGIN + (index - 1) * (actionWidth + 4)
        local y = split and -59 - previewHeight - (index - 1) * 30 or -235
        place(button, offset, y, actionWidth)
        button:SetHeight(split and 27 or 23)
    end
    self:ResizeCharacterDetailsPreview(view)
end

function roles:ResizeCharacterDetailsPreview(view)
    local edit, scroll = view.copyBox, view.copyScroll
    if not edit or not scroll then return end
    local width = math.max(1, scroll:GetWidth())
    local height = math.max(1, scroll:GetHeight())
    if edit:GetWidth() ~= width then edit:SetWidth(width) end
    local lines = type(edit.GetNumLines) == "function" and edit:GetNumLines()
    if type(lines) ~= "number" or lines < 1 then
        -- Conservative fallback for older clients without line measurement.
        local columns = math.max(1, math.floor((width - 4) / 12))
        lines = 0
        for line in (edit:GetText() .. "\n"):gmatch("(.-)\n") do
            lines = lines + math.max(1, math.ceil(#line / columns))
        end
    end
    local fontHeight, spacing = 12, 0
    if type(edit.GetFont) == "function" then
        local _, size = edit:GetFont()
        if type(size) == "number" and size > 0 then fontHeight = size end
    end
    if type(edit.GetSpacing) == "function" then spacing = edit:GetSpacing() or 0 end
    local desiredHeight = math.max(height, lines * (fontHeight + spacing) + 12)
    if edit:GetHeight() ~= desiredHeight then edit:SetHeight(desiredHeight) end
    if type(scroll.UpdateScrollChildRect) == "function" then scroll:UpdateScrollChildRect() end
    local maximum = math.max(0, edit:GetHeight() - height)
    scroll:SetVerticalScroll(math.max(0, math.min(maximum, scroll:GetVerticalScroll() or 0)))
end

function roles:ShowCharacterDetails(view)
    view.detailsActive = true
    view:RegisterEvent("PLAYER_GUILD_UPDATE")
    view:RegisterEvent("PLAYER_LEVEL_UP")
    view:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:LayoutCharacterDetails(view)
    self:RefreshCharacterDetails(view)
end

function roles:HideCharacterDetailsTooltip(view)
    local owner = view.detailsTooltipOwner
    view.detailsTooltipOwner = nil
    if owner and GameTooltip and type(GameTooltip.GetOwner) == "function" and GameTooltip:GetOwner() == owner then
        GameTooltip:Hide()
    end
end

function roles:HideCharacterDetails(view)
    if not view or not view.copyBox then return end
    view.detailsActive = false
    self:HideCharacterDetailsTooltip(view)
    view:UnregisterEvent("PLAYER_GUILD_UPDATE")
    view:UnregisterEvent("PLAYER_LEVEL_UP")
    view:UnregisterEvent("PLAYER_ENTERING_WORLD")
    self:ClearCharacterDetailsSelection(view, EMPTY_STATUS)
    view.details = nil
    for _, row in ipairs(view.detailRows) do row.value:SetText("") end
end

local function markRows(view, selected)
    for _, row in ipairs(view.detailRows) do
        local available = view.details and view.details[row.key] ~= nil
        local chosen = available and row.key == selected
        if chosen then
            row.background:SetColorTexture(0.30, 0.20, 0.10, 1)
            row.accent:SetColorTexture(1, 0.78, 0.36, 1)
            textColour(row.caption, 1, 0.85, 0.49)
            textColour(row.value, 1, 0.95, 0.82)
        elseif available then
            row.background:SetColorTexture(0.13, 0.10, 0.07, 0.96)
            row.accent:SetColorTexture(0.62, 0.45, 0.24, 0.8)
            textColour(row.caption, 0.85, 0.71, 0.46)
            textColour(row.value, 0.95, 0.90, 0.82)
        else
            row.background:SetColorTexture(0.08, 0.07, 0.06, 0.7)
            row.accent:SetColorTexture(0.35, 0.31, 0.26, 0.5)
            textColour(row.caption, 0.58, 0.55, 0.50)
            textColour(row.value, 0.60, 0.57, 0.53)
        end
        if type(row.icon.SetDesaturated) == "function" then row.icon:SetDesaturated(not available) end
        if type(row.icon.SetVertexColor) == "function" then
            local brightness = available and 1 or 0.50
            row.icon:SetVertexColor(brightness, brightness, brightness)
        end
    end
end

function roles:ClearCharacterDetailsSelection(view, message, showPreview)
    -- Clear the selection before releasing focus: the focus-lost callback
    -- must not re-enter this transition or resurrect an invalid selection.
    view.copyKey = nil
    view.copyText = ""
    view.copyBox:ClearFocus()
    markRows(view)
    view.previewText = showPreview and view.detailsActive and view.details
        and self:FormatCharacterDetails(view.details) or nil
    view.copyBox:SetText(view.previewText or "")
    self:ResizeCharacterDetailsPreview(view)
    view.copyScroll:SetVerticalScroll(0)
    status(view, message, false)
end

function roles:SelectCharacterDetails(view, key)
    if not view.detailsActive then return end
    self:RefreshCharacterDetails(view)
    local text = self:FormatCharacterDetails(view.details, key)
    if text == "" then
        self:ClearCharacterDetailsSelection(view, "No readable details to copy.", true)
        return
    end
    markRows(view, key)
    view.copyKey = key
    view.previewText = nil
    view.copyText = text
    view.copyBox:SetText(text)
    view.copyBox:SetFocus()
    view.copyBox:HighlightText()
    self:ResizeCharacterDetailsPreview(view)
    view.copyScroll:SetVerticalScroll(0)
    status(view, "Ready: press Ctrl+C / Cmd+C.", true)
end

function roles:RefreshCharacterDetails(view)
    local details = self:ReadCharacterDetails()
    local previous = view.details
    if previous then
        local changed = previous.mailName ~= details.mailName
        for _, field in ipairs(FIELDS) do
            local key = field[2]
            if previous[key] ~= details[key] then changed = true; break end
        end
        -- Guild/level/world events can arrive without changing this character.
        -- Still read the live values, but do not repaint, move the edit cursor,
        -- rebuild scrolling geometry or close a valid hover on a no-op update.
        if not changed then return end
    end
    self:HideCharacterDetailsTooltip(view)
    view.details = details
    for index, field in ipairs(FIELDS) do
        local value = view.details[field[2]]
        view.detailRows[index].value:SetText(value or "Unavailable")
        if value then
            view.detailRows[index].button:Enable()
        else
            view.detailRows[index].button:Disable()
        end
    end
    markRows(view, view.copyKey)
    local summary = self:FormatCharacterDetails(view.details)
    if view.copyText == "" then
        view.previewText = summary
        view.copyBox:SetText(summary)
        self:ResizeCharacterDetailsPreview(view)
    end
    if summary ~= "" then
        view.copyAllButton:Enable()
        view.compactButton:Enable()
    else
        view.copyAllButton:Disable()
        view.compactButton:Disable()
    end
    if view.details.mailName then view.mailNameButton:Enable() else view.mailNameButton:Disable() end
    if view.copyText ~= "" and self:FormatCharacterDetails(view.details, view.copyKey) ~= view.copyText then
        self:ClearCharacterDetailsSelection(view, "Details changed - select again.", true)
    end
end

function roles:ReadCharacterDetails()
    local mailName = readValue("string", self.GetLocalMailName, self)
    local name = mailName
    if self.edition ~= "forever" then
        name = readValue("string", UnitName, "player") or readValue("string", UnitFullName, "player")
        if mailName and not mailName:find("-", 1, true) then
            local realm = readValue("string", GetNormalizedRealmName)
            if realm and #mailName + #realm < 200 then mailName = mailName .. "-" .. realm end
        end
    end

    return {
        name = name,
        mailName = mailName,
        guild = readValue("string", GetGuildInfo, "player"),
        class = readValue("string", UnitClass, "player"),
        race = readValue("string", UnitRace, "player"),
        level = readValue("number", UnitLevel, "player"),
        faction = readValue("string", UnitFactionGroup, "player"),
        realm = readValue("string", GetRealmName),
    }
end

function roles:FormatCharacterDetails(details, key)
    if key and key ~= COMPACT_KEY then return details[key] or "" end
    local lines = {}
    for _, field in ipairs(FIELDS) do
        local value = details[field[2]]
        if value then lines[#lines + 1] = field[1] .. ": " .. value end
    end
    return table.concat(lines, key == COMPACT_KEY and "; " or "\n")
end
