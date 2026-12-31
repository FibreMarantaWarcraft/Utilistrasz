local _, namespace = ...
local roles = assert(namespace.roles, "Character Roles model must load first")
local KNOWN_ROWS = 8

local function joinLimited(values, maximum)
    if #values <= maximum then return table.concat(values, ", ") end
    local shown = {}
    for index = 1, maximum do shown[index] = values[index] end
    return table.concat(shown, ", ") .. " +" .. tostring(#values - maximum)
end

local function formatBagSummary(row)
    local equipped, empty, smallest, largest = 0, 0, nil, nil
    for _, bag in ipairs(row.bags or {}) do
        if not bag.isBackpack then
            if type(bag.slots) == "number" and bag.slots > 0 then
                equipped = equipped + 1
                smallest = math.min(smallest or bag.slots, bag.slots)
                largest = math.max(largest or bag.slots, bag.slots)
            else
                empty = empty + 1
            end
        end
    end
    if equipped == 0 and empty == 0 then return nil end
    local parts = {}
    if empty > 0 then parts[#parts + 1] = tostring(empty) .. " empty bag slot" .. (empty == 1 and "" or "s") end
    if smallest then
        parts[#parts + 1] = smallest == largest
            and (tostring(smallest) .. "-slot bags")
            or (tostring(smallest) .. "–" .. tostring(largest) .. " slots")
    end
    return table.concat(parts, ", ")
end

local function formatKnownCharacter(row)
    local lines = {}
    local identity = {}
    if row.level then identity[#identity + 1] = "Level " .. tostring(row.level) end
    if row.className then identity[#identity + 1] = row.className end
    lines[#lines + 1] = #identity > 0 and table.concat(identity, " ") or "Seen on this account"

    local professions = {}
    for skillLineID, profession in pairs(row.professions or {}) do
        local name = type(profession) == "table" and profession.name or roles.professionNames[skillLineID]
        if type(name) == "string" and name ~= "" then professions[#professions + 1] = name end
    end
    table.sort(professions)
    if #professions > 0 then lines[#lines + 1] = "Professions: " .. joinLimited(professions, 2) end

    if row.roleLabels and #row.roleLabels > 0 then
        lines[#lines + 1] = "Roles: " .. joinLimited(row.roleLabels, 2)
    end
    local bags = formatBagSummary(row)
    if bags then lines[#lines + 1] = "Bags: " .. bags end
    return table.concat(lines, "\n")
end

local function label(parent, width, x, y, text, font)
    local region = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    region:SetSize(width, 20)
    region:SetPoint("TOPLEFT", x, y)
    region:SetJustifyH("LEFT")
    region:SetText(text)
    return region
end

local function button(parent, width, x, y, text, action)
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetSize(width, 23)
    control:SetPoint("TOPLEFT", x, y)
    control:SetText(text)
    control:SetScript("OnClick", action)
    return control
end

function roles:Open(role, skillLineID)
    if not self.db then return end
    if not self.panel then self:CreatePanel() end
    if not self.panel then return end
    if self:ValidateRole(role, skillLineID) then
        self.selectedRole = self:NormalizeRole(role, skillLineID)
        self.selectedProfession = skillLineID
        self.panel.nameBox:SetText(self:GetRole(self.selectedRole, skillLineID) or "")
    end
    self:RefreshPanel()
    self.panel:Show()
end

function roles:CreatePanel()
    if type(CreateFrame) ~= "function" or not UIParent then return end
    local frame = CreateFrame("Frame", "UtilistraszCharacterRolesWindow", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(770, 554)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if type(InCombatLockdown) ~= "function" or not InCombatLockdown() then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:Hide()
    if frame.TitleText then frame.TitleText:SetText("Utilistrasz: Character Roles") end
    self.panel = frame

    label(frame, 510, 16, -37,
        "Account-wide mail destinations. Use Character-Realm for cross-realm mail.")
    label(frame, 510, 16, -56,
        "Choose a role below, enter a character, then Save or Clear.")

    frame.rows = {}
    local function addRow(skillID, role, x, y, width)
        local control = button(frame, width, x, y, "", function()
            self.selectedRole, self.selectedProfession = role, skillID
            frame.nameBox:SetText(self:GetRole(role, skillID) or "")
            self:RefreshPanel()
            frame.nameBox:SetFocus()
        end)
        frame.rows[#frame.rows + 1] = { button = control, skillID = skillID, role = role }
    end

    label(frame, 145, 16, -91, "Account default", "GameFontNormal")
    addRow(nil, "bank", 159, -88, 178)

    local professionWidth, roleWidth, gap = 112, 124, 4
    local primaryX = 16 + professionWidth + gap
    local secondaryX = primaryX + roleWidth + gap
    local bankX = secondaryX + roleWidth + gap
    label(frame, professionWidth, 16, -125, "Profession", "GameFontNormal")
    label(frame, roleWidth, primaryX, -125, "Primary", "GameFontNormal")
    label(frame, roleWidth, secondaryX, -125, "Secondary", "GameFontNormal")
    label(frame, roleWidth, bankX, -125, "Bank", "GameFontNormal")
    for index, skillID in ipairs(self.professionOrder) do
        local y = -148 - (index - 1) * 30
        label(frame, professionWidth, 16, y, self.professionNames[skillID])
        addRow(skillID, "primary", primaryX, y, roleWidth)
        addRow(skillID, "secondary", secondaryX, y, roleWidth)
        addRow(skillID, "bank", bankX, y, roleWidth)
    end

    frame.selected = label(frame, 510, 16, -428, "", "GameFontNormal")
    frame.nameBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    frame.nameBox:SetSize(294, 24)
    frame.nameBox:SetPoint("TOPLEFT", 23, -452)
    frame.nameBox:SetAutoFocus(false)
    frame.nameBox:SetMaxLetters(100)
    frame.nameBox:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)
    frame.nameBox:SetScript("OnEnterPressed", function(edit)
        self:SaveSelection()
        edit:ClearFocus()
    end)
    button(frame, 84, 328, -452, "Save", function() self:SaveSelection() end)
    button(frame, 84, 425, -452, "Clear", function()
        local ok, reason = self:SetRole(self.selectedRole, self.selectedProfession, nil)
        frame.message:SetText(ok and "Assignment cleared." or reason)
        if ok then frame.nameBox:SetText("") end
        self:RefreshPanel()
    end)
    frame.message = label(frame, 510, 16, -487, "")
    label(frame, 510, 16, -514,
        "Mail defaults to each profession's Primary; items can be routed to Secondary in Profession Mail.")

    label(frame, 190, 560, -37, "Known characters", "GameFontNormalLarge")
    frame.knownHelp = label(frame, 190, 560, -60, "Seen while Utilistrasz is enabled.")
    frame.knownRows = {}
    for index = 1, KNOWN_ROWS do
        local y = -88 - (index - 1) * 30
        local row = button(frame, 190, 560, y, "", function(control)
            if control.mailName then
                frame.nameBox:SetText(control.mailName)
                frame.message:SetText("Selected known character: " .. control.mailName)
                frame.knownInfo:SetText(control.details or "")
                frame.nameBox:ClearFocus()
            end
        end)
        frame.knownRows[index] = row
    end
    frame.knownInfo = label(frame, 190, 560, -338, "")
    frame.knownInfo:SetSize(190, 76)
    frame.knownInfo:SetJustifyH("LEFT")
    frame.knownInfo:SetJustifyV("TOP")
    frame.knownPage = 1
    frame.knownPrevious = button(frame, 42, 560, -430, "<", function()
        frame.knownPage = math.max(1, (frame.knownPage or 1) - 1)
        self:RefreshKnownCharacters()
    end)
    frame.knownPageText = label(frame, 90, 608, -430, "1/1")
    frame.knownPageText:SetJustifyH("CENTER")
    frame.knownNext = button(frame, 42, 708, -430, ">", function()
        frame.knownPage = (frame.knownPage or 1) + 1
        self:RefreshKnownCharacters()
    end)
    frame.knownLegend = label(frame, 190, 560, -470, "Click a known character to fill the selected role.")
    frame.knownLegend:SetSize(190, 40)
    frame.knownLegend:SetJustifyV("TOP")

    self.selectedRole, self.selectedProfession = "bank", nil
end

function roles:SaveSelection()
    local frame = self.panel
    if not frame then return end
    local ok, reason = self:SetRole(self.selectedRole, self.selectedProfession, frame.nameBox:GetText())
    frame.message:SetText(ok and "Assignment saved for all your characters." or reason)
    self:RefreshPanel()
end

function roles:RefreshKnownCharacters()
    local frame = self.panel
    if not frame then return end
    local characters = self:GetKnownCharactersForRole(self.selectedRole, self.selectedProfession)
    local pages = math.max(1, math.ceil(#characters / KNOWN_ROWS))
    frame.knownPage = math.min(math.max(1, frame.knownPage or 1), pages)
    for index, control in ipairs(frame.knownRows or {}) do
        local row = characters[(frame.knownPage - 1) * KNOWN_ROWS + index]
        if row then
            control.mailName = row.mailName
            control.details = formatKnownCharacter(row)
            local prefix = row.assigned and "> " or (row.matchesProfession and "* " or "")
            control:SetText(prefix .. row.mailName)
            control:Show()
        else
            control.mailName = nil
            control.details = nil
            control:Hide()
        end
    end
    if frame.knownPageText then frame.knownPageText:SetText(string.format("%d/%d", frame.knownPage, pages)) end
    if frame.knownHelp then
        if (self.selectedRole == "primary" or self.selectedRole == "secondary") and self.selectedProfession then
            frame.knownHelp:SetText("* knows " .. self.professionNames[self.selectedProfession] .. "; suggestions stay manual.")
        else
            frame.knownHelp:SetText("Seen while Utilistrasz is enabled.")
        end
    end
    if frame.knownLegend then
        frame.knownLegend:SetText("> currently assigned\n* observed profession match")
    end
    if frame.knownPrevious then
        if frame.knownPage > 1 then frame.knownPrevious:Show() else frame.knownPrevious:Hide() end
    end
    if frame.knownNext then
        if frame.knownPage < pages then frame.knownNext:Show() else frame.knownNext:Hide() end
    end
end

function roles:RefreshPanel()
    local frame = self.panel
    if not frame then return end
    for _, row in ipairs(frame.rows) do
        local value = self:GetRole(row.role, row.skillID) or "Not assigned"
        local selected = row.role == self.selectedRole and row.skillID == self.selectedProfession
        row.button:SetText((selected and "> " or "") .. value)
    end
    local title = self.selectedProfession and self.professionNames[self.selectedProfession] or "Account default"
    local roleName = self.selectedRole == "bank" and "Bank alt"
        or (self.selectedRole == "secondary" and "Secondary crafter" or "Primary crafter")
    frame.selected:SetText(title .. " — " .. roleName)
    self:RefreshKnownCharacters()
end
