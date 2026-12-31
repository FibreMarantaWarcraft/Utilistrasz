local _, module = ...
local feature = assert(module.feature, "Profession Mail model must load first")

local RECIPIENT_ROWS = 5
local ROUTE_ROWS = 4
local MAIL_TAB_ID = "utilistrasz.professionmail"
-- Forever's native Send pane reserves more top/bottom space than this
-- custom list needs. Own only our consumer view, not shared native chrome.
local CONTENT_LEFT, CONTENT_RIGHT = 18, 18
local CONTENT_TOP, CONTENT_BOTTOM = 52, 36
local LIST_TOP, LIST_GAP = 122, 2

local ROUTED_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local RECIPE_ICON = "Interface\\Icons\\INV_Scroll_03"
local UNASSIGNED_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local RECIPIENT_ICON = "Interface\\MailFrame\\Mail-Icon"
local ROLES_ICON = "Interface\\Icons\\INV_Misc_GroupLooking"

local BOE_QUALITY_COLORS = {
    [2] = "|cff1eff00", -- Uncommon
    [3] = "|cff0070dd", -- Rare
    [4] = "|cffa335ee", -- Epic
    [5] = "|cffff8000", -- Legendary
}
local BOE_QUALITY_NAMES = {
    [2] = "Uncommon", [3] = "Rare", [4] = "Epic",
    [5] = "Legendary",
}

-- Known profession artwork is safer to show than a question mark when this
-- Forever client's spell texture API cannot resolve an unlearned profession.
local PROFESSION_ICON_FALLBACKS = {
    [164] = "Interface\\Icons\\Trade_BlackSmithing",
    [165] = "Interface\\Icons\\Trade_LeatherWorking",
    [171] = "Interface\\Icons\\Trade_Alchemy",
    [185] = "Interface\\Icons\\INV_Misc_Food_15",
    [197] = "Interface\\Icons\\Trade_Tailoring",
    [202] = "Interface\\Icons\\Trade_Engineering",
    [333] = "Interface\\Icons\\Trade_Engraving",
}

local function professionIcon(self, skillLineID)
    local icon = self:GetProfessionIcon(skillLineID)
    return icon == UNASSIGNED_ICON and (PROFESSION_ICON_FALLBACKS[skillLineID] or icon)
        or icon
end

local function textureMarkup(texture, size)
    if texture == nil then return "" end
    size = tonumber(size) or 16
    return string.format("|T%s:%d:%d|t", tostring(texture), size, size)
end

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

local function showTooltip(button)
    if not button or not GameTooltip
        or type(GameTooltip.SetOwner) ~= "function"
        or type(GameTooltip.SetText) ~= "function" then return end

    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(button.tooltipTitle or button:GetText() or "")
    if type(GameTooltip.AddLine) == "function" then
        for _, line in ipairs(button.tooltipLines or {}) do
            GameTooltip:AddLine(line, 1, 1, 1, true)
        end
    end
    if type(GameTooltip.Show) == "function" then GameTooltip:Show() end
end

local function hideTooltip(button)
    if GameTooltip and type(GameTooltip.IsOwned) == "function"
        and GameTooltip:IsOwned(button) and type(GameTooltip.Hide) == "function" then
        GameTooltip:Hide()
    end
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
    button.utilistraszWidth = width
    button.utilistraszHeight = height
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(label)
    button:SetScript("OnClick", callback)
    return button
end

-- Warm, native-mail inspired affordances; only this consumer's own regions.
local function paintChoice(control, selected, enabled)
    local r, g, b = 0.14, 0.10, 0.07
    if enabled == false then r, g, b = 0.09, 0.08, 0.07
    elseif selected then r, g, b = 0.32, 0.22, 0.10 end
    if control.background then control.background:SetColorTexture(r, g, b, 0.96) end
    if control.accent then
        if enabled == false then control.accent:SetColorTexture(0.32, 0.28, 0.23, 0.7)
        elseif selected then control.accent:SetColorTexture(1, 0.74, 0.32, 1)
        else control.accent:SetColorTexture(0.58, 0.40, 0.22, 0.8) end
    end
    if control.display and type(control.display.SetTextColor) == "function" then
        if enabled == false then control.display:SetTextColor(0.59, 0.56, 0.51)
        elseif selected then control.display:SetTextColor(1, 0.91, 0.68)
        else control.display:SetTextColor(0.94, 0.88, 0.76) end
    end
end

local function skinChoice(control)
    if type(control.CreateTexture) == "function" then
        control.background = control:CreateTexture(nil, "BACKGROUND")
        control.background:SetAllPoints(control)
        control.accent = control:CreateTexture(nil, "ARTWORK")
        control.accent:SetPoint("TOPLEFT", 0, 0)
        control.accent:SetPoint("BOTTOMLEFT", 0, 0)
        control.accent:SetWidth(2)
        local hover = control:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints(control)
        hover:SetColorTexture(1, 0.75, 0.38, 0.16)
        control.warmHover = hover
    end
    paintChoice(control, false, true)
end

-- Rows navigate; buttons act. Like the Character Management sheet, these
-- list entries use Blizzard highlights instead of red panel-button chrome.
local function makeListRow(parent, width, height, x, y, callback)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(width, height)
    row:SetPoint("TOPLEFT", x, y)
    row:SetScript("OnClick", callback)
    row.display = makeText(row, width - 16, height, 9, 0)
    -- makeText uses top-left anchors relative to its parent, so the text
    -- remains within the clickable row. Keep native SetText for older mocks.
    skinChoice(row)
    return row
end

-- A compact text action is appropriate for routing/cycling; only Save and
-- Prepare remain prominent commit buttons.
local function makeTextAction(parent, width, height, label, x, y, callback)
    local control = CreateFrame("Button", nil, parent)
    control:SetSize(width, height)
    control.utilistraszWidth = width
    control.utilistraszHeight = height
    control:SetPoint("TOPLEFT", x, y)
    control:SetText(label)
    control:SetScript("OnClick", callback)
    control.display = makeText(control, width, height, 0, 0, "GameFontNormalSmall")
    control.display:SetText(label)
    control.display:SetJustifyH("CENTER")
    skinChoice(control)
    return control
end

local function setRowText(row, text)
    row:SetText(text)
    if row.display then row.display:SetText(text) end
end

function feature:InstallMailboxUI()
    local lib = _G.LibTabsMail
    if type(lib) ~= "table" or type(lib.RegisterTab) ~= "function" then
        return false
    end

    if not self.mailTabRegistered then
        lib:RegisterTab(MAIL_TAB_ID, {
            label = "Profession Mail",
            tooltip = "Profession Mail",
            icon = "Interface\\MailFrame\\Mail-Icon",
            order = 20,
            build = function(view, mailFrame)
                self:BuildProfessionPanel(view, mailFrame)
            end,
            onShow = function()
                if self.activeMail then
                    self.activeMail = nil
                    self.status = "Prepared Send Mail draft left untouched."
                end
                self:SetDetailControlsShown(false)
                self:RefreshBagSnapshot()
                self:RefreshProfessionList()
            end,
            refresh = function()
                self:RefreshProfessionListIfVisible()
            end,
        })
        self.mailTabRegistered = true
    end

    if not self.sendMailBack then self:CreateSendMailBackButton() end
    return true
end

-- Reassert our own surface geometry at every visible refresh (including the
-- finite final-send reconciliation). Reopening a native Send pane must not
-- require rebuilding frames, shifting the mailbox or touching a draft.
function feature:LayoutProfessionSurface(panel)
    if not panel then return end
    local host = panel.professionMailHost
    if not host or host ~= MailFrame then return end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", host, "TOPLEFT", CONTENT_LEFT, -CONTENT_TOP)
    panel:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -CONTENT_RIGHT, CONTENT_BOTTOM)

    local rows = panel.professionRows
    if not rows or #rows == 0 then return end
    local height
    if type(host.GetHeight) == "function" then
        local ok, value = pcall(host.GetHeight, host)
        if ok and not (type(issecretvalue) == "function" and issecretvalue(value))
            and type(value) == "number" and value >= 250 and value <= 2000 then
            height = value - CONTENT_TOP - CONTENT_BOTTOM
        end
    end
    -- At the standard narrow mailbox size, reclaim the unused margins and
    -- compact only the overview rows if the native host is shorter.
    local rowHeight = height and math.max(18, math.min(28,
        math.floor((height - LIST_TOP - (#rows - 1) * LIST_GAP - 4) / #rows))) or 28
    for index, row in ipairs(rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 4, -LIST_TOP - (index - 1) * (rowHeight + LIST_GAP))
        row:SetSize(panel.contentWidth, rowHeight)
        if row.display then row.display:SetHeight(rowHeight) end
        if row.summary then row.summary:SetHeight(rowHeight) end
    end
end

function feature:BuildProfessionPanel(panel, mailFrame)
    panel.professionMailHost = mailFrame or MailFrame
    self:LayoutProfessionSurface(panel)
    local width = contentWidth(panel)
    panel.contentWidth = width
    if type(panel.CreateTexture) == "function" then
        panel.warmSurface = panel:CreateTexture(nil, "BACKGROUND")
        panel.warmSurface:SetAllPoints(panel)
        panel.warmSurface:SetColorTexture(0.075, 0.055, 0.035, 0.94)
    end

    panel.heading = makeText(panel, width - 38, 24, 4, -2, "GameFontNormalLarge")
    panel.heading:SetText("Materials by profession")
    panel.roles = makeTextAction(panel, 30, 24, textureMarkup(ROLES_ICON, 17), width - 30, -3, function()
        local manager = Utilistrasz and Utilistrasz.characterRoles
        if manager and type(manager.Open) == "function" then
            manager:Open()
        else
            self.status = "Enable Utilistrasz: Character Roles to manage shared destinations."
            self:RefreshProfessionListIfVisible()
        end
    end)
    if type(panel.roles.CreateTexture) == "function" then
        panel.roles.display:SetText("")
        local icon = panel.roles:CreateTexture(nil, "ARTWORK")
        icon:SetSize(19, 19)
        icon:SetPoint("CENTER")
        icon:SetTexture(ROLES_ICON)
    end
    panel.roles.tooltipTitle = "Character Management"
    panel.roles.tooltipLines = { "Manage crafters and bank destinations." }
    panel.roles:SetScript("OnEnter", showTooltip)
    panel.roles:SetScript("OnLeave", hideTooltip)

    panel.character = makeText(panel, width, 34, 4, -29)
    panel.character:SetJustifyV("TOP")
    panel.help = makeText(panel, width, 31, 4, -60)
    panel.help:SetJustifyV("TOP")
    panel.help:SetText("Choose a profession. Amber counts show materials needing a Route choice.")

    panel.listHeader = makeText(panel, width, 20, 4, -99, "GameFontNormal")
    panel.listHeader:SetText("Professions and available materials")
    panel.professionRows = {}
    for index, skillLineID in ipairs(self.mailProfessions) do
        local row = makeListRow(panel, width, 28, 4, -122 - (index - 1) * 31, function(button)
            self:ShowProfessionDetail(button.skillLineID)
        end)
        row.skillLineID = skillLineID
        -- Leave room for "ready" and "to route" to be visible together.
        -- A compact responsive right column avoids hiding long profession
        -- names in Forever's narrow native MailFrame.
        local summaryWidth = math.min(136, math.max(116, width - 160))
        row.display:SetSize(width - summaryWidth - 18, 28)
        row.summary = makeText(row, summaryWidth, 28, width - summaryWidth - 7, 0)
        row.summary:SetJustifyH("RIGHT")
        row:SetScript("OnEnter", showTooltip)
        row:SetScript("OnLeave", hideTooltip)
        panel.professionRows[index] = row
    end

    -- List messages share the help area instead of escaping beneath the
    -- mailbox's native Inbox/Send tabs at high UI scales.
    panel.status = makeText(panel, width, 31, 4, -60)
    panel.status:SetJustifyV("TOP")
    panel.status:Hide()

    panel.back = makeTextAction(panel, 58, 22, "< Back", 4, -2, function()
        self:ShowProfessionList()
    end)
    panel.detailTitle = makeText(panel, width - 68, 22, 68, -2, "GameFontNormalLarge")

    panel.recipientLabel = makeText(panel, 18, 22, 4, -36)
    panel.recipientLabel:SetText("To")

    panel.destinationKind = "primary"
    panel.destination = makeTextAction(panel, 78, 22, "Primary", 24, -36, function()
        if panel.destinationKind == "primary" then
            panel.destinationKind = "secondary"
        elseif panel.destinationKind == "secondary" then
            panel.destinationKind = "storage"
        else
            panel.destinationKind = "primary"
        end
        panel.recipient:SetText(self:GetLastRecipient(panel.selectedProfession, panel.destinationKind) or "")
        self:RefreshProfessionDetail()
    end)
    panel.destination.tooltipTitle = "Destination"
    panel.destination.tooltipLines = { "Cycle Primary crafter, Secondary crafter, and Bank." }
    panel.destination:SetScript("OnEnter", showTooltip)
    panel.destination:SetScript("OnLeave", hideTooltip)

    local saveWidth = 52
    local recipientX = 108
    local recipientWidth = math.max(96, width - recipientX - saveWidth - 6)
    panel.recipient = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    panel.recipient:SetSize(recipientWidth, 22)
    panel.recipient:SetPoint("TOPLEFT", recipientX, -36)
    panel.recipient:SetAutoFocus(false)
    panel.recipient:SetMaxLetters(100)
    panel.recipient:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)

    panel.remember = makeButton(panel, saveWidth, 22, "Save", width - saveWidth, -36, function()
        local recipient = panel.recipient:GetText()
        local manager = Utilistrasz and Utilistrasz.characterRoles
        local ok, reason
        if manager and type(manager.SetRole) == "function" then
            local role = panel.destinationKind == "storage" and "bank" or panel.destinationKind
            ok, reason = manager:SetRole(role, panel.selectedProfession, recipient)
            if ok and panel.destinationKind ~= "storage" then
                self:AssignProfession(recipient, panel.selectedProfession, false)
            end
        else
            ok, reason = self:AssignProfession(recipient, panel.selectedProfession)
        end
        if ok then
            self:SetLastRecipient(panel.selectedProfession, recipient, panel.destinationKind)
        else
            self.status = reason
        end
        self:RefreshProfessionDetail()
    end)
    panel.remember.tooltipTitle = "Save destination"
    panel.remember.tooltipLines = { "Save this character as the selected Primary, Secondary, or Bank destination." }
    panel.remember:SetScript("OnEnter", showTooltip)
    panel.remember:SetScript("OnLeave", hideTooltip)

    panel.savedLabel = makeText(panel, width, 18, 4, -66, "GameFontNormal")
    panel.savedLabel:SetText("Saved crafters")
    panel.recipientRows = {}
    for index = 1, RECIPIENT_ROWS do
        local row = makeListRow(panel, width, 21, 4, -86 - (index - 1) * 22, function(button)
            panel.recipient:SetText(button.mailName or "")
            panel.recipient:ClearFocus()
            self:SetLastRecipient(panel.selectedProfession, button.mailName, panel.destinationKind)
            self:RefreshProfessionDetail()
        end)
        row:SetScript("OnEnter", showTooltip)
        row:SetScript("OnLeave", hideTooltip)
        panel.recipientRows[index] = row
    end

    panel.routeLabel = makeText(panel, width, 18, 4, -104, "GameFontNormal")
    panel.routeLabel:SetText("Item routing")
    panel.routeRows = {}
    local routeButtonWidth, targetButtonWidth, actionGap = 52, 66, 3
    local routeTextWidth = width - routeButtonWidth - targetButtonWidth - actionGap - 10
    for index = 1, ROUTE_ROWS do
        local y = -126 - (index - 1) * 24
        local label = makeText(panel, routeTextWidth, 21, 4, y)
        local routeX = width - routeButtonWidth - targetButtonWidth - actionGap
        local route = makeTextAction(panel, routeButtonWidth, 21, "Route", routeX, y, function(button)
            if button.explicitHere then
                self:ClearItemRoute(button.itemID, button.itemLink)
            elseif not button.autoHere then
                self:SetItemRoute(button.itemID, panel.selectedProfession, button.itemLink)
            end
            self:RefreshProfessionDetail()
        end)
        route:SetScript("OnEnter", showTooltip)
        route:SetScript("OnLeave", hideTooltip)
        local target = makeTextAction(panel, targetButtonWidth, 21, "Primary", width - targetButtonWidth, y, function(button)
            local nextDestination = button.destination == "secondary" and "primary" or "secondary"
            self:SetItemDestination(button.itemID, nextDestination, button.itemLink)
            self:RefreshProfessionDetail()
        end)
        target:SetScript("OnEnter", showTooltip)
        target:SetScript("OnLeave", hideTooltip)
        panel.routeRows[index] = { text = label, route = route, target = target }
    end

    panel.routePrevious = makeTextAction(panel, 30, 20, "<", 4, -226, function()
        panel.routePage = math.max(1, (panel.routePage or 1) - 1)
        self:RefreshProfessionDetail()
    end)
    panel.routePageText = makeText(panel, 48, 18, 36, -226)
    panel.routePageText:SetJustifyH("CENTER")
    panel.routeNext = makeTextAction(panel, 30, 20, ">", 86, -226, function()
        panel.routePage = (panel.routePage or 1) + 1
        self:RefreshProfessionDetail()
    end)

    local prepareWidth = math.min(112, math.max(102, math.floor(width * 0.32)))
    panel.prepare = makeButton(panel, prepareWidth, 23, "Prepare", width - prepareWidth, -226, function()
        local recipient = panel.recipient:GetText()
        if recipient == "" then recipient = self:GetLastRecipient(panel.selectedProfession, panel.destinationKind) end
        local ok, reason = self:StartMail(panel.selectedProfession, recipient, panel.destinationKind)
        if not ok then
            self.status = reason
            self:RefreshProfessionDetail()
        end
    end)
    panel.prepare.tooltipTitle = "Prepare mail"
    panel.prepare.tooltipLines = {
        "Fill Blizzard's native attachment slots with routed materials.",
        "You still review the draft and click Send yourself.",
    }
    panel.prepare:SetScript("OnEnter", showTooltip)
    panel.prepare:SetScript("OnLeave", hideTooltip)

    panel.detailStatus = makeText(panel, width, 30, 4, -254)
    panel.detailStatus:SetJustifyV("TOP")

    self.mailPanel = panel
    self:SetDetailControlsShown(false)
    return panel
end
function feature:CreateSendMailBackButton()
    if not SendMailFrame then return end
    local button = makeTextAction(SendMailFrame, 116, 23, "< Professions", 0, 0, function()
        self:BackToProfessionList()
    end)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", SendMailFrame, "TOPRIGHT", -8, -7)
    self.sendMailBack = button
end

function feature:SetDetailControlsShown(shown)
    local panel = self.mailPanel
    if not panel then return end
    local controls = {
        panel.back, panel.detailTitle, panel.recipientLabel, panel.recipient, panel.remember,
        panel.savedLabel, panel.destination, panel.routeLabel, panel.routePrevious, panel.routePageText,
        panel.routeNext, panel.prepare, panel.detailStatus,
    }
    for _, row in ipairs(panel.recipientRows or {}) do controls[#controls + 1] = row end
    for _, row in ipairs(panel.routeRows or {}) do
        controls[#controls + 1] = row.text
        controls[#controls + 1] = row.route
        controls[#controls + 1] = row.target
    end
    for _, control in ipairs(controls) do
        if shown then control:Show() else control:Hide() end
    end
    panel.roles:SetShown(not shown)
    panel.heading:SetShown(not shown)
    panel.character:SetShown(not shown)
    panel.help:SetShown(not shown)
    panel.listHeader:SetShown(not shown)
    panel.status:SetShown(not shown)
    for _, row in ipairs(panel.professionRows or {}) do row:SetShown(not shown) end
end

function feature:HideProfessionPanel()
    local lib = _G.LibTabsMail
    if lib and type(lib.GetSelectedTab) == "function"
        and lib:GetSelectedTab() == MAIL_TAB_ID
        and type(lib.SelectNative) == "function" then
        lib:SelectNative("profession-mail-hide")
    elseif self.mailPanel then
        self.mailPanel:Hide()
    end
end

function feature:ShowProfessionList()
    if not self:InstallMailboxUI() then return end
    self.activeMail = nil
    local lib = _G.LibTabsMail
    if not lib or type(lib.SelectTab) ~= "function" or not lib:SelectTab(MAIL_TAB_ID) then
        return
    end
    self:SetDetailControlsShown(false)
    self:RefreshBagSnapshot()
    self:RefreshProfessionList()
end

function feature:RefreshProfessionListIfVisible()
    local panel = self.mailPanel
    if panel and panel:IsShown() then
        if panel.selectedProfession then self:RefreshProfessionDetail()
        else self:RefreshProfessionList() end
    end
end

function feature:RefreshProfessionList()
    local panel = self.mailPanel
    if not panel or not panel:IsShown() then return end
    self:LayoutProfessionSurface(panel)
    panel.selectedProfession = nil
    panel.character:SetText(self:GetTrackedLocalProfessionText())

    for index, skillLineID in ipairs(self.mailProfessions) do
        local summary = self:GetMaterialSummary(skillLineID)
        local recipient, recipientSource = self:GetLastRecipient(skillLineID)
        local row = panel.professionRows[index]
        local professionName = self:GetProfessionName(skillLineID)
        local professionIcon = textureMarkup(professionIcon(self, skillLineID), 17)
        local routed = textureMarkup(ROUTED_ICON, 14)
            .. string.format(" %d/%d", summary.materialItems, summary.materialStacks)
        if summary.materialStacks > 0 then
            routed = "|cff62e8a2" .. routed .. "|r"
        else
            routed = "|cff888888" .. routed .. "|r"
        end

        local recipes = ""
        if summary.recipeStacks > 0 then
            recipes = "  |cff80d4ff" .. textureMarkup(RECIPE_ICON, 14)
                .. " " .. tostring(summary.recipeItems) .. "|r"
        end

        local unassigned = ""
        if summary.unassignedStacks > 0 then
            unassigned = "  |cffffcc66" .. textureMarkup(UNASSIGNED_ICON, 14)
                .. string.format(" %d/%d", summary.unassignedItems, summary.unassignedStacks) .. "|r"
        end

        local hasRecipient = recipient and ("  |cffaaaaaa" .. textureMarkup(RECIPIENT_ICON, 14) .. "|r") or ""
        -- Keep the full explanatory summary on the control for compatible
        -- clients/tests and the native tooltip, but show a compact two-column
        -- row instead of cramming all the icons into a single line.
        setRowText(row, professionIcon .. " " .. professionName .. "   " .. routed .. recipes .. unassigned .. hasRecipient)
        row.display:SetText(professionIcon .. " " .. professionName)
        -- The old "No materials" state checked only already-routed raw
        -- material stacks. That hid known-but-unassigned gems and reagents,
        -- and also ignored ready profession recipes. Counts here are STACKS,
        -- not item quantities; shared stacks may appear under several
        -- candidate professions until a route is chosen.
        local readyStacks = summary.stacks -- materials + recipes
        local toRouteStacks = summary.unassignedStacks
        if readyStacks > 0 and toRouteStacks > 0 then
            row.summary:SetText(string.format(
                "|cff62e8a2%d ready|r |cffffcc66+%d route|r >",
                readyStacks, toRouteStacks))
        elseif toRouteStacks > 0 then
            row.summary:SetText(string.format("%d to route >", toRouteStacks))
        elseif readyStacks > 0 then
            row.summary:SetText(string.format("%d ready >", readyStacks))
        elseif summary.boundRecipeStacks > 0 then
            row.summary:SetText(string.format("%d soulbound >", summary.boundRecipeStacks))
        else
            row.summary:SetText("No materials >")
        end
        if type(row.summary.SetTextColor) == "function" then
            if readyStacks > 0 and toRouteStacks > 0 then
                row.summary:SetTextColor(1, 1, 1) -- inline colours per count
            elseif toRouteStacks > 0 then
                row.summary:SetTextColor(1, 0.8, 0.4)
            elseif readyStacks > 0 then
                row.summary:SetTextColor(0.52, 0.86, 0.64)
            else
                row.summary:SetTextColor(0.7, 0.7, 0.7)
            end
        end

        row.tooltipTitle = professionName
        row.tooltipLines = {
            string.format("Crafting materials routed: %d item%s / %d stack%s.",
                summary.materialItems, summary.materialItems == 1 and "" or "s",
                summary.materialStacks, summary.materialStacks == 1 and "" or "s"),
        }
        if summary.equipmentStacks > 0 or summary.unassignedEquipmentStacks > 0 then
            row.tooltipLines[#row.tooltipLines + 1] = string.format(
                "BoE equipment: %d routed, %d awaiting Route. Green quality or better; review before mailing.",
                summary.equipmentStacks, summary.unassignedEquipmentStacks)
        end
        if summary.recipeStacks > 0 then
            row.tooltipLines[#row.tooltipLines + 1] = string.format(
                "Patterns/recipes: %d item%s / %d stack%s; sent before materials.",
                summary.recipeItems, summary.recipeItems == 1 and "" or "s",
                summary.recipeStacks, summary.recipeStacks == 1 and "" or "s")
        end
        if summary.boundRecipeStacks > 0 then
            row.tooltipLines[#row.tooltipLines + 1] = string.format(
                "Excluded soulbound recipes: %d item%s / %d stack%s. Soulbound recipes cannot be mailed.",
                summary.boundRecipeItems, summary.boundRecipeItems == 1 and "" or "s",
                summary.boundRecipeStacks, summary.boundRecipeStacks == 1 and "" or "s")
        end
        local unassignedMaterials = summary.unassignedItems - summary.unassignedEquipmentItems
        local unassignedMaterialStacks = summary.unassignedStacks - summary.unassignedEquipmentStacks
        if unassignedMaterialStacks > 0 then
            row.tooltipLines[#row.tooltipLines + 1] = string.format(
                "Shared crafting reagents awaiting route: %d item%s / %d stack%s. Click to assign a profession before preparing mail.",
                unassignedMaterials, unassignedMaterials == 1 and "" or "s",
                unassignedMaterialStacks, unassignedMaterialStacks == 1 and "" or "s")
        end
        if recipient then
            row.tooltipLines[#row.tooltipLines + 1] = "Recipient: " .. recipient
                .. (recipientSource and (" (" .. recipientSource .. ")") or "") .. "."
        else
            row.tooltipLines[#row.tooltipLines + 1] = "Recipient: not assigned."
        end
        row.tooltipLines[#row.tooltipLines + 1] = "Click for routing and mail preparation."
    end

    local message = self.status
    local hasMessage = type(message) == "string" and message ~= ""
        and message ~= "Select a profession to route materials or prepare mail."
    panel.status:SetText(hasMessage and message or "")
    panel.status:SetShown(hasMessage)
    panel.help:SetShown(not hasMessage)
end

function feature:LayoutProfessionDetail(recipientCount, routeRowCount)
    local panel = self.mailPanel
    if not panel then return end

    recipientCount = math.min(tonumber(recipientCount) or 0, RECIPIENT_ROWS)
    routeRowCount = math.min(tonumber(routeRowCount) or 0, ROUTE_ROWS)
    local savedY = -66
    panel.savedLabel:ClearAllPoints()
    panel.savedLabel:SetPoint("TOPLEFT", 4, savedY)

    local firstRecipientY = -86
    for index, button in ipairs(panel.recipientRows) do
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 4, firstRecipientY - (index - 1) * 22)
    end

    local routeLabelY = recipientCount > 0
        and (firstRecipientY - recipientCount * 22 - 4)
        or -88
    panel.routeLabel:ClearAllPoints()
    panel.routeLabel:SetPoint("TOPLEFT", 4, routeLabelY)

    local firstRouteY = routeLabelY - 22
    for index, row in ipairs(panel.routeRows) do
        local y = firstRouteY - (index - 1) * 24
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", 4, y)
        row.route:ClearAllPoints()
        row.target:ClearAllPoints()
        local routeWidth = safeWidth(row.route) or row.route.utilistraszWidth or 52
        local targetWidth = safeWidth(row.target) or row.target.utilistraszWidth or 66
        row.target:SetPoint("TOPLEFT", panel.contentWidth - targetWidth, y)
        row.route:SetPoint("TOPLEFT", panel.contentWidth - targetWidth - routeWidth - 3, y)
    end

    local footerY = firstRouteY - routeRowCount * 24 - 4
    panel.routePrevious:ClearAllPoints()
    panel.routePrevious:SetPoint("TOPLEFT", 4, footerY)
    panel.routePageText:ClearAllPoints()
    panel.routePageText:SetPoint("TOPLEFT", 36, footerY)
    panel.routeNext:ClearAllPoints()
    panel.routeNext:SetPoint("TOPLEFT", 86, footerY)
    panel.prepare:ClearAllPoints()
    local prepareWidth = safeWidth(panel.prepare) or panel.prepare.utilistraszWidth or 112
    panel.prepare:SetPoint("TOPLEFT", panel.contentWidth - prepareWidth, footerY - 1)
    panel.detailStatus:ClearAllPoints()
    panel.detailStatus:SetPoint("TOPLEFT", 4, footerY - 27)
end

function feature:ShowProfessionDetail(skillLineID)
    if not self.mailPanel then return end
    self.mailPanel.selectedProfession = skillLineID
    self.mailPanel.routePage = 1
    self.mailPanel.destinationKind = "primary"
    setRowText(self.mailPanel.destination, "Primary")
    self.mailPanel.recipient:SetText(self:GetLastRecipient(skillLineID, "primary") or "")
    self:SetDetailControlsShown(true)
    self:RefreshProfessionDetail()
end

function feature:RefreshProfessionDetail()
    local panel = self.mailPanel
    local skillLineID = panel and panel.selectedProfession
    if not panel or not skillLineID or not panel:IsShown() then return end

    self:LayoutProfessionSurface(panel)
    self:RefreshBagSnapshot()
    local professionName = self:GetProfessionName(skillLineID)
    panel.detailTitle:SetText(textureMarkup(professionIcon(self, skillLineID), 17) .. " " .. professionName)

    local destinationLabel = panel.destinationKind == "secondary" and "Secondary"
        or (panel.destinationKind == "storage" and "Bank" or "Primary")
    local currentRecipient, currentSource = self:GetLastRecipient(skillLineID, panel.destinationKind)
    if not panel.recipient:HasFocus() and panel.recipient:GetText() == "" and currentRecipient then
        panel.recipient:SetText(currentRecipient)
    end
    setRowText(panel.destination, destinationLabel)
    panel.destination.tooltipLines = {
        "Cycle Primary crafter, Secondary crafter, and Bank.",
        currentRecipient and ("Current: " .. currentRecipient
            .. (currentSource and (" (" .. currentSource .. ")") or ""))
            or "Current: no default recipient.",
    }

    local recipients = self:GetRecipients(skillLineID)
    local visibleRecipients = math.min(#recipients, RECIPIENT_ROWS)
    for index, button in ipairs(panel.recipientRows) do
        local row = recipients[index]
        if row then
            button.mailName = row.mailName
            setRowText(button, row.mailName)
            button.tooltipTitle = row.mailName
            button.tooltipLines = {
                row.ownCharacter and "Your known character." or "Saved crafter.",
                "Click to use this recipient for " .. destinationLabel .. ".",
            }
            paintChoice(button, panel.recipient:GetText() == row.mailName, true)
            button:Show()
        else
            button.mailName = nil
            button.tooltipTitle = nil
            button.tooltipLines = nil
            button:Hide()
        end
    end
    panel.savedLabel:SetText(#recipients > 0
        and ("Known crafters (" .. tostring(#recipients) .. ")")
        or "Known crafters: none")

    local routes = self:GetRoutingCandidates(skillLineID)
    local pages = math.max(1, math.ceil(#routes / ROUTE_ROWS))
    panel.routePage = math.min(math.max(1, panel.routePage or 1), pages)
    local visibleRoutes = math.min(ROUTE_ROWS,
        math.max(0, #routes - (panel.routePage - 1) * ROUTE_ROWS))
    self:LayoutProfessionDetail(visibleRecipients, visibleRoutes)
    local summary = self:GetMaterialSummary(skillLineID)
    if summary.unassignedStacks > 0 then
        panel.routeLabel:SetText(string.format(
            "Items: route / crafter (%d) - %d to route",
            #routes, summary.unassignedStacks))
    elseif #routes > 0 then
        panel.routeLabel:SetText("Items: route / crafter (" .. tostring(#routes) .. ")")
    elseif summary.boundRecipeStacks > 0 then
        panel.routeLabel:SetText(string.format("No mailable items (%d soulbound)", summary.boundRecipeStacks))
    else
        panel.routeLabel:SetText("Items: none")
    end

    for index, row in ipairs(panel.routeRows) do
        local item = routes[(panel.routePage - 1) * ROUTE_ROWS + index]
        if item then
            local effectiveHere = item.effectiveRoute == skillLineID
            local explicitHere = item.currentRoute == skillLineID
            local autoHere = effectiveHere and item.currentRoute == nil
            local routeName
            if explicitHere then
                routeName = professionName .. " (explicit)"
            elseif autoHere then
                routeName = professionName .. " (automatic)"
            elseif item.currentRoute then
                routeName = self:GetProfessionName(item.currentRoute)
            else
                routeName = "Unassigned"
            end

            local boe = item.kind == "equipment" and " |cffdfbf88(BoE)|r" or ""
            local label = item.kind == "equipment"
                and BOE_QUALITY_COLORS[item.quality] and
                (BOE_QUALITY_COLORS[item.quality] .. item.name .. "|r") or item.name
            row.text:SetText(textureMarkup(item.icon, 17) .. " " .. label .. boe
                .. string.format("   %d/%d", item.count, item.stacks))

            row.route.itemID = item.itemID
            row.route.itemLink = item.kind == "equipment" and item.link or nil
            row.route.explicitHere = explicitHere
            row.route.autoHere = autoHere
            setRowText(row.route, explicitHere and "Clear" or (autoHere and "Auto" or "Route"))
            row.route:SetEnabled(not autoHere)
            paintChoice(row.route, explicitHere, not autoHere)
            row.route.tooltipTitle = item.name
            row.route.tooltipLines = {
                string.format("%d item%s / %d stack%s.",
                    item.count, item.count == 1 and "" or "s",
                    item.stacks, item.stacks == 1 and "" or "s"),
                "Profession route: " .. routeName .. ".",
                item.kind == "equipment"
                    and ("Verified BoE " .. (BOE_QUALITY_NAMES[item.quality] or "quality " .. tostring(item.quality))
                        .. ". Only route gear you want to give up; the item might not be disenchantable. "
                        .. "This route lasts only until it leaves your bags or you reload.")
                    or "Material or pattern routing.",
                explicitHere and "Clear this explicit profession route."
                    or (autoHere and "This item's profession is known automatically."
                        or ("Route this item to " .. professionName .. ".")),
            }

            row.target.itemID = item.itemID
            row.target.itemLink = item.kind == "equipment" and item.link or nil
            row.target.destination = item.destination
            setRowText(row.target, item.destination == "secondary" and "Secondary" or "Primary")
            row.target:SetEnabled(effectiveHere)
            paintChoice(row.target, effectiveHere, effectiveHere)
            row.target.tooltipTitle = item.name
            row.target.tooltipLines = {
                effectiveHere
                    and ("Send this item to the " .. (item.destination == "secondary" and "Secondary" or "Primary")
                        .. " " .. professionName .. " crafter.")
                    or ("Route this item to " .. professionName .. " before choosing its crafter."),
                effectiveHere and "Click to toggle Primary / Secondary." or "Crafter selection unavailable.",
            }

            row.text:Show()
            row.route:Show()
            row.target:Show()
        else
            row.text:Hide()
            row.route:Hide()
            row.target:Hide()
            for _, control in ipairs({ row.route, row.target }) do
                control.itemID = nil
                control.itemLink = nil
                control.tooltipTitle = nil
                control.tooltipLines = nil
            end
        end
    end

    local paginate = pages > 1
    panel.routePageText:SetText(string.format("%d/%d", panel.routePage, pages))
    panel.routePrevious:SetShown(paginate)
    panel.routePageText:SetShown(paginate)
    panel.routeNext:SetShown(paginate)
    panel.routePrevious:SetEnabled(panel.routePage > 1)
    panel.routeNext:SetEnabled(panel.routePage < pages)
    paintChoice(panel.routePrevious, false, panel.routePage > 1)
    paintChoice(panel.routeNext, false, panel.routePage < pages)

    local destinationSummary = self:GetDestinationSummary(skillLineID, panel.destinationKind)
    local ready = destinationSummary.stacks > destinationSummary.lockedStacks
    panel.prepare:SetEnabled(ready)

    local compactStatus = string.format("P %d/%d   S %d/%d",
        summary.primaryItems, summary.primaryStacks,
        summary.secondaryItems, summary.secondaryStacks)
    if summary.recipeStacks > 0 then
        compactStatus = compactStatus .. "   " .. textureMarkup(RECIPE_ICON, 14)
            .. " " .. tostring(summary.recipeItems)
    end
    if summary.unassignedStacks > 0 then
        compactStatus = compactStatus .. "   " .. textureMarkup(UNASSIGNED_ICON, 14)
            .. string.format(" %d/%d", summary.unassignedItems, summary.unassignedStacks)
    end
    if currentRecipient then
        compactStatus = compactStatus .. "   " .. textureMarkup(RECIPIENT_ICON, 14)
            .. " " .. (currentSource or "recipient")
    end
    if type(panel.detailStatus.SetTextColor) == "function" then
        panel.detailStatus:SetTextColor(1, 0.84, 0.53)
    end
    local guidance = ready and "Prepare draft; review then Send." or "Choose routed, unlocked items."
    panel.detailStatus:SetText(self.status or (guidance .. "\n" .. compactStatus))
end

function feature:RefreshBackButton()
    if self.sendMailBack then self.sendMailBack:Show() end
end
