local _, namespace = ...
local roles = assert(namespace.roles, "Character Roles model must load first")

local MAIL_TAB_ID = "utilistrasz.characters"

-- This presentation is Forever-only. Retail's original mailbox UI is kept
-- independently under retail/, while role assignments and their storage remain shared.
local PROFESSION_ICONS = {
    [164] = "Interface\\Icons\\Trade_BlackSmithing",
    [165] = "Interface\\Icons\\Trade_LeatherWorking",
    [171] = "Interface\\Icons\\Trade_Alchemy",
    [185] = "Interface\\Icons\\INV_Misc_Food_15",
    [197] = "Interface\\Icons\\Trade_Tailoring",
    [202] = "Interface\\Icons\\Trade_Engineering",
    [333] = "Interface\\Icons\\Trade_Engraving",
    [755] = "Interface\\Icons\\INV_Misc_Gem_01",
    [773] = "Interface\\Icons\\INV_Inscription_Tradeskill01",
}
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local BANK_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local ROW_HEIGHT = 28
local ROW_STRIDE = 30

local function safeWidth(frame)
    if not frame or type(frame.GetWidth) ~= "function" then return nil end
    local ok, width = pcall(frame.GetWidth, frame)
    if ok and type(width) == "number" and width >= 280 then return width end
end

local function contentWidth(parent)
    local width = safeWidth(parent)
    if width then return math.max(280, math.floor(width) - 8) end
    width = safeWidth(MailFrame)
    if width then return math.max(280, math.floor(width) - 44) end
    return 470
end

local function makeText(parent, width, height, x, y, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    text:SetSize(width, height)
    text:SetPoint("TOPLEFT", x, y)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("MIDDLE")
    if type(text.SetWordWrap) == "function" then text:SetWordWrap(false) end
    if type(text.SetMaxLines) == "function" then text:SetMaxLines(1) end
    return text
end

local function showTooltip(control)
    if not GameTooltip or type(GameTooltip.SetOwner) ~= "function" then return end
    GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
    if type(GameTooltip.SetText) == "function" then
        GameTooltip:SetText(control.tooltipTitle or "")
    end
    if type(GameTooltip.AddLine) == "function" then
        for _, line in ipairs(control.tooltipLines or {}) do
            GameTooltip:AddLine(line, 1, 1, 1, true)
        end
    end
    if type(GameTooltip.Show) == "function" then GameTooltip:Show() end
end

local function hideTooltip(control)
    if GameTooltip and type(GameTooltip.IsOwned) == "function"
        and GameTooltip:IsOwned(control) and type(GameTooltip.Hide) == "function" then
        GameTooltip:Hide()
    end
end

-- Buttons are used only as accessible click targets. Visually these are
-- selectable Character Management-style rows, never a wall of red buttons.
local function makeRow(parent, width, x, y, callback)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(width, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", x, y)
    row:SetScript("OnClick", callback)

    if type(row.CreateTexture) == "function" then
        local background = row:CreateTexture(nil, "BACKGROUND")
        if type(background.SetAllPoints) == "function" then background:SetAllPoints(row) end
        local atlas = type(background.SetAtlas) == "function"
            and pcall(background.SetAtlas, background, "UI-Character-Info-Line-Bounce2", false)
        if not atlas and type(background.SetColorTexture) == "function" then
            background:SetColorTexture(0.06, 0.05, 0.04, 0.38)
        end
        row.background = background
    end

    if type(row.SetHighlightTexture) == "function" then
        row:SetHighlightTexture(
            "Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar-Blue", "ADD")
    end

    -- Explicit widths and nonwrapping text prevent full Forever names from
    -- overlapping adjacent labels; tooltip always retains the complete names.
    row.title = makeText(row, math.floor(width * 0.46), ROW_HEIGHT, 9, 0, "GameFontNormalSmall")
    local valueX = 13 + math.floor(width * 0.46)
    row.value = makeText(row, width - valueX - 12, ROW_HEIGHT, valueX, 0)
    row.value:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", hideTooltip)
    return row
end

local function setRow(row, title, value, tooltipTitle, tooltipLines)
    row.title:SetText(title)
    row.value:SetText(value)
    row.tooltipTitle = tooltipTitle
    row.tooltipLines = tooltipLines
end

local function roleName(role)
    if role == "primary" then return "Primary crafter" end
    if role == "secondary" then return "Secondary crafter" end
    return "Profession bank"
end

function roles:RegisterMailTab()
    if self.mailTabRegistered then return true end
    local lib = _G.LibTabsMail
    if type(lib) ~= "table" or type(lib.RegisterTab) ~= "function" then return false end
    lib:RegisterTab(MAIL_TAB_ID, {
        label = "Characters",
        tooltip = "Character Management",
        iconUnit = "player",
        icon = "Interface\\Icons\\INV_Misc_GroupLooking",
        order = 10,
        build = function(view) self:BuildMailView(view) end,
        onShow = function(view) self:RefreshMailView(view) end,
        refresh = function(view) self:RefreshMailView(view) end,
    })
    self.mailTabRegistered = true
    return true
end

function roles:OpenRole(role, skillLineID)
    self:Open(role, skillLineID)
end

function roles:BuildMailView(panel)
    local width = contentWidth(panel)
    panel.contentWidth = width

    panel.heading = makeText(panel, width - 8, 24, 4, -2, "GameFontNormalLarge")
    panel.heading:SetText("Character Management")

    panel.status = makeText(panel, width - 8, 22, 4, -29)
    panel.accountTitle = makeText(panel, width - 8, 18, 4, -54, "GameFontNormal")
    panel.accountTitle:SetText("Account default")

    panel.defaultBank = makeRow(panel, width - 8, 4, -75, function()
        self:OpenRole("bank", nil)
    end)

    panel.professionTitle = makeText(panel, width - 8, 18, 4, -111, "GameFontNormal")
    panel.professionTitle:SetText("Profession crafters")

    panel.professionRows = {}
    for index, skillLineID in ipairs(self.professionOrder) do
        local row = makeRow(panel, width - 8, 4, -136 - (index - 1) * ROW_STRIDE,
            function()
                panel.selectedProfession = skillLineID
                self:RefreshMailView(panel)
            end)
        row.skillLineID = skillLineID
        panel.professionRows[#panel.professionRows + 1] = row
    end

    panel.back = CreateFrame("Button", nil, panel)
    panel.back:SetSize(68, 23)
    panel.back:SetPoint("TOPLEFT", 4, -2)
    panel.back.label = makeText(panel.back, 68, 23, 0, 0, "GameFontNormalSmall")
    panel.back.label:SetText("< Back")
    panel.back:SetScript("OnClick", function()
        panel.selectedProfession = nil
        self:RefreshMailView(panel)
    end)

    panel.detailTitle = makeText(panel, width - 80, 24, 80, -2, "GameFontNormalLarge")
    panel.detailHelp = makeText(panel, width - 8, 20, 4, -39)
    panel.detailHelp:SetText("Choose a destination to edit its character.")
    panel.detailHeading = makeText(panel, width - 8, 22, 4, -76, "GameFontNormal")
    panel.detailHeading:SetText("Destinations")

    panel.roleRows = {}
    for index, role in ipairs({ "primary", "secondary", "bank" }) do
        local row = makeRow(panel, width - 8, 4, -104 - (index - 1) * 39,
            function() self:OpenRole(role, panel.selectedProfession) end)
        row.role = role
        panel.roleRows[index] = row
    end

    panel.manager = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.manager:SetSize(125, 25)
    panel.manager:SetPoint("TOPRIGHT", panel, "TOPLEFT", width - 4, -242)
    panel.manager:SetText("Full manager")
    panel.manager:SetScript("OnClick", function() self:Open() end)

    panel.detailFootnote = makeText(panel, width - 8, 25, 4, -275)
    panel.detailFootnote:SetText("Destinations are manual; no crafter is assigned automatically.")
    self.mailView = panel
    return panel
end

function roles:RefreshMailView(panel)
    if not panel then return end
    local selected = panel.selectedProfession
    local inDetail = selected ~= nil
    for _, control in ipairs({
        panel.heading, panel.status, panel.accountTitle, panel.defaultBank,
        panel.professionTitle,
    }) do control:SetShown(not inDetail) end
    for _, row in ipairs(panel.professionRows) do row:SetShown(not inDetail) end
    for _, control in ipairs({
        panel.back, panel.detailTitle, panel.detailHelp, panel.detailHeading,
        panel.manager, panel.detailFootnote,
    }) do control:SetShown(inDetail) end
    for _, row in ipairs(panel.roleRows) do row:SetShown(inDetail) end

    if inDetail then
        local name = self.professionNames[selected] or "Profession"
        panel.detailTitle:SetText(name)
        for _, row in ipairs(panel.roleRows) do
            local value = self:GetMailRole(row.role, selected)
            setRow(row, roleName(row.role), (value or "Not assigned") .. " >",
                name .. " " .. roleName(row.role),
                { value or "No character assigned.", "Click to edit this destination." })
        end
        return
    end

    local known = self:GetMailRecipients()
    panel.status:SetText(string.format(
        "%d remembered character%s | Manual assignments",
        #known, #known == 1 and "" or "s"))
    local defaultBank = self:GetMailRole("bank")
    setRow(panel.defaultBank,
        "|T" .. BANK_ICON .. ":17:17|t Default bank",
        (defaultBank or "Not assigned") .. " >",
        "Account default bank",
        { defaultBank or "No default bank assigned.", "Click to change the default bank." })

    for _, row in ipairs(panel.professionRows) do
        local id = row.skillLineID
        local name = self.professionNames[id] or "Profession"
        local primary = self:GetMailRole("primary", id)
        local secondary = self:GetMailRole("secondary", id)
        local bank = self:GetMailRole("bank", id)
        local count = (primary and 1 or 0) + (secondary and 1 or 0) + (bank and 1 or 0)
        local icon = PROFESSION_ICONS[id] or FALLBACK_ICON
        setRow(row,
            "|T" .. icon .. ":17:17|t " .. name,
            count > 0 and (count .. " assigned >") or "No roles set >",
            name .. " destinations", {
                "Primary: " .. (primary or "Not assigned"),
                "Secondary: " .. (secondary or "Not assigned"),
                "Bank: " .. (bank or "Not assigned"),
                "Click to view and edit destinations.",
            })
    end
end
