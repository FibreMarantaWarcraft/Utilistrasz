local _, module = ...
local feature = assert(module.feature, "Mail Recommendations model must load first")

local MAIL_TAB_ID = "utilistrasz.recommendations"
local ROW_COUNT = 8
local TAB_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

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
    return 475
end

local function makeText(parent, width, height, x, y, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    label:SetSize(width, height)
    label:SetPoint("TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    label:SetJustifyV("MIDDLE")
    return label
end

local function makeButton(parent, width, height, label, x, y, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(label)
    button:SetScript("OnClick", callback)
    return button
end

local function showTooltip(button)
    local row = button and button.recommendation
    if not row or not GameTooltip or type(GameTooltip.SetOwner) ~= "function" then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if row.itemLink and type(GameTooltip.SetHyperlink) == "function" then
        pcall(GameTooltip.SetHyperlink, GameTooltip, row.itemLink)
    elseif type(GameTooltip.SetText) == "function" then
        GameTooltip:SetText(row.itemName or "Bag recommendation")
    end
    if type(GameTooltip.AddLine) == "function" then
        GameTooltip:AddLine("Send to: " .. row.recipient, 1, 1, 1, true)
        GameTooltip:AddLine(row.reason, 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("Character bag data is last-seen, not live.", 0.65, 0.65, 0.65, true)
    end
    if type(GameTooltip.Show) == "function" then GameTooltip:Show() end
end

local function hideTooltip()
    if GameTooltip and type(GameTooltip.Hide) == "function" then GameTooltip:Hide() end
end

-- A recommendation is an observed bag+target pairing. Selection must follow
-- that exact pairing, never a row index that may change on the next refresh.
local function recommendationIdentity(row)
    if not row then return nil end
    return {
        recipient = row.recipient, targetBagID = row.targetBagID,
        itemID = row.itemID, itemLink = row.itemLink, itemCount = row.itemCount,
        mailScope = row.mailScope, sourceBag = row.sourceBag, sourceSlot = row.sourceSlot,
    }
end

local function sameRecommendation(identity, row)
    return identity and row
        and identity.recipient == row.recipient
        and identity.targetBagID == row.targetBagID
        and identity.itemID == row.itemID
        and identity.itemLink == row.itemLink
        and identity.itemCount == row.itemCount
        and identity.mailScope == row.mailScope
        and identity.sourceBag == row.sourceBag
        and identity.sourceSlot == row.sourceSlot
end

function feature:RegisterMailTab()
    if self.mailTabRegistered then return true end
    local lib = _G.LibTabsMail
    if type(lib) ~= "table" or type(lib.RegisterTab) ~= "function" then return false end

    lib:RegisterTab(MAIL_TAB_ID, {
        label = "Recommendations",
        tooltip = "Mail Recommendations",
        icon = TAB_ICON,
        order = 30,
        build = function(view) self:BuildRecommendationsView(view) end,
        onShow = function(view) self:RefreshRecommendationsView(view, "selected") end,
        refresh = function(view, _, reason) self:RefreshRecommendationsView(view, reason) end,
    })
    self.mailTabRegistered = true
    return true
end

function feature:BuildRecommendationsView(panel)
    local width = contentWidth(panel)
    panel.contentWidth = width

    panel.heading = makeText(panel, width, 24, 4, -2, "GameFontNormalLarge")
    panel.heading:SetText("Recommendations")

    panel.help = makeText(panel, width, 32, 4, -29)
    panel.help:SetJustifyV("TOP")
    panel.help:SetText("Select a suggested bag upgrade, then Prepare. You always send manually.")

    panel.rows = {}
    local rowWidth = width - 8
    for index = 1, ROW_COUNT do
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(rowWidth, 28)
        row:SetScript("OnClick", function(control)
            if not control.recommendation then return end
            panel.selectedKey = recommendationIdentity(control.recommendation)
            self:RefreshRecommendationsView(panel, "selection")
        end)
        if type(row.CreateTexture) == "function" then
            row.background = row:CreateTexture(nil, "BACKGROUND")
            if type(row.background.SetAllPoints) == "function" then
                row.background:SetAllPoints(row)
            end
            local atlas = type(row.background.SetAtlas) == "function"
                and pcall(row.background.SetAtlas, row.background,
                    "UI-Character-Info-Line-Bounce2", false)
            if not atlas and type(row.background.SetColorTexture) == "function" then
                row.background:SetColorTexture(0.08, 0.07, 0.06, 0.48)
            end
            row.selection = row:CreateTexture(nil, "ARTWORK")
            row.selection:SetSize(3, 25)
            row.selection:SetPoint("LEFT", row, "LEFT", 0, 0)
            if type(row.selection.SetColorTexture) == "function" then
                row.selection:SetColorTexture(1, 0.76, 0.28, 1)
            end
            row.selection:Hide()
        end
        if type(row.SetHighlightTexture) == "function" then
            row:SetHighlightTexture("Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar-Blue", "ADD")
        end
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(22, 22)
        row.icon:SetPoint("LEFT", 2, 0)
        row.target = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.target:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 5, -1)
        row.target:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.target:SetJustifyH("LEFT")
        row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.detail:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 5, 1)
        row.detail:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.detail:SetJustifyH("LEFT")
        row:SetScript("OnEnter", showTooltip)
        row:SetScript("OnLeave", hideTooltip)

        panel.rows[index] = row
    end

    panel.selectionText = makeText(panel, width - 140, 22, 4, -319)
    panel.selectionText:SetText("Select a recommendation.")
    panel.prepareSelected = makeButton(panel, 128, 23, "Prepare selected",
        width - 128, -319, function()
            if not panel.selectedRecommendation then return end
            local ok, reason = self:PrepareRecommendation(panel.selectedRecommendation)
            if not ok then
                self.status = reason
                self:RefreshRecommendationsView(panel, "prepare-failed")
            end
        end)
    panel.prepareSelected:SetEnabled(false)

    panel.emptyIcon = panel:CreateTexture(nil, "ARTWORK")
    panel.emptyIcon:SetSize(34, 34)
    panel.emptyIcon:SetPoint("TOPLEFT", 6, -78)
    panel.emptyIcon:SetTexture(TAB_ICON)

    panel.emptyTitle = makeText(panel, width - 48, 20, 46, -76, "GameFontNormal")
    panel.emptyTitle:SetText("No recommendations right now")
    panel.emptyDetail = makeText(panel, width - 48, 42, 46, -97)
    panel.emptyDetail:SetJustifyV("TOP")

    panel.status = makeText(panel, width, 26, 4, 0)
    panel.status:ClearAllPoints()
    panel.status:SetPoint("BOTTOMLEFT", 4, 34)
    panel.status:SetJustifyV("TOP")

    panel.note = makeText(panel, width, 28, 4, 0)
    panel.note:ClearAllPoints()
    panel.note:SetPoint("BOTTOMLEFT", 4, 4)
    panel.note:SetJustifyV("TOP")
    panel.note:SetText("Prepare fills Blizzard Send Mail only; review the draft and click Send yourself.")

    self.recommendationsView = panel
end

function feature:LayoutRecommendationRows(panel, visibleCount)
    if not panel then return end
    visibleCount = math.min(math.max(tonumber(visibleCount) or 0, 0), ROW_COUNT)
    local firstY = -72
    local stride = 30

    for index, row in ipairs(panel.rows or {}) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 4, firstY - (index - 1) * stride)
        -- One deliberate Prepare action lives below the selectable list.
    end

    local showEmpty = visibleCount == 0
    panel.emptyIcon:SetShown(showEmpty)
    panel.emptyTitle:SetShown(showEmpty)
    panel.emptyDetail:SetShown(showEmpty)
end

function feature:RefreshRecommendationsView(panel)
    if not panel then return end
    local rows = self:BuildRecommendations()
    self.recommendations = rows
    self:LayoutRecommendationRows(panel, #rows)

    panel.heading:SetText(#rows > 0
        and ("Recommendations (" .. tostring(#rows) .. ")")
        or "Recommendations")

    local selected
    for index, control in ipairs(panel.rows or {}) do
        local row = rows[index]
        control.recommendation = row
        if row then
            if type(control.icon.SetTexture) == "function" then
                control.icon:SetTexture(row.icon or FALLBACK_ICON)
            end
            control.target:SetText(row.recipient)
            local bagText = row.itemName or "Spare bag"
            if row.capacity then bagText = bagText .. " (" .. tostring(row.capacity) .. " slots)" end
            control.detail:SetText(bagText .. " - " .. row.reason)
            local isSelected = sameRecommendation(panel.selectedKey, row)
            if isSelected then selected = row end
            if control.selection then
                if isSelected then control.selection:Show() else control.selection:Hide() end
            end
            control:Show()
        else
            if control.selection then control.selection:Hide() end
            control:Hide()
        end
    end

    -- Losing the chosen pairing (bag moved, recipient changed or snapshot
    -- changed) invalidates the action rather than silently preparing row N.
    if not selected then panel.selectedKey = nil end
    panel.selectedRecommendation = selected
    panel.prepareSelected:SetEnabled(selected ~= nil)
    panel.selectionText:SetText(selected
        and ("Selected: " .. selected.recipient)
        or "Select a recommendation first.")
    if #rows == 0 then
        panel.emptyDetail:SetText(self.status or "Nothing safe to recommend from the character snapshots currently known.")
        panel.status:SetText("")
        panel.status:Hide()
    else
        panel.status:SetText(self.status or "")
        panel.status:Show()
    end
end
