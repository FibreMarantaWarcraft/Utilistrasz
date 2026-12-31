local _, namespace = ...
local roles = assert(namespace.roles, "Character Roles model must load first")

local TAB_ID = "UTILISTRASZ_CHARACTERS"
local TAB_ICON = "Interface\\Icons\\INV_Misc_GroupLooking"
local ACCOUNT_CRAFTER_ICON = "Interface\\Icons\\INV_Misc_GroupLooking"
local ACCOUNT_BANK_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local CLASS_ICON_TEXTURE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local BACKPACK_ICON = "Interface\\Buttons\\Button-Backpack-Up"
local EMPTY_BAG_ICON = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
local BAG_SLOT_BORDER = "Interface\\Buttons\\UI-Quickslot2"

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

local PICKER_ROWS = 7
local CHARACTER_ROWS = 9

-- Keep the role model here; share only presentation primitives.
local widgets = assert(_G["LibCharacterWidgets-1.0"], "LibCharacterWidgets must load first")
local setShown = widgets.SetShown
local safeWidth = widgets.GetWidth
local makeText = widgets.CreateText
local makeNativeDivider = widgets.CreateDivider
local makeActionButton = widgets.CreateActionButton
local makeTextLink = widgets.CreateTextLink
local setTextLinkSelected = widgets.SetTextLinkSelected
local makeSectionHeader = widgets.CreateSectionHeader
local makeListRow = widgets.CreateListRow

local function setTexture(texture, path)
    if texture and type(texture.SetTexture) == "function" then texture:SetTexture(path) end
end

local function setClassIcon(texture, classFile)
    if not texture then return false end
    local coords = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[classFile]
    if coords then
        setTexture(texture, CLASS_ICON_TEXTURE)
        if type(texture.SetTexCoord) == "function" then texture:SetTexCoord(unpack(coords)) end
        texture:Show()
        return true
    end
    setTexture(texture, TAB_ICON)
    if type(texture.SetTexCoord) == "function" then texture:SetTexCoord(0, 1, 0, 1) end
    texture:Show()
    return false
end

local function roleLabel(role, skillLineID)
    if skillLineID then
        local suffix = role == "secondary" and " secondary crafter"
            or (role == "bank" and " bank alt" or " primary crafter")
        return roles.professionNames[skillLineID] .. suffix
    end
    return "default bank alt"
end

local function formatAssignmentSummary(primary, secondary, bank)
    local values = {}
    if primary then values[#values + 1] = "P: " .. primary end
    if secondary then values[#values + 1] = "S: " .. secondary end
    if bank then values[#values + 1] = "B: " .. bank end
    return #values > 0 and table.concat(values, "   ") or "No roles set"
end

local function bagLayoutSummary(row)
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
    return table.concat(parts, " • ")
end

local function formatCharacterDetail(row)
    local detail = {}
    if row.level and row.className then
        detail[#detail + 1] = "Level " .. tostring(row.level) .. " " .. row.className
    elseif row.className then
        detail[#detail + 1] = row.className
    elseif row.level then
        detail[#detail + 1] = "Level " .. tostring(row.level)
    end

    local professionCount = 0
    for _ in pairs(row.professions or {}) do professionCount = professionCount + 1 end
    if professionCount > 0 then
        detail[#detail + 1] = professionCount .. (professionCount == 1 and " profession" or " professions")
    end

    local roleCount = row.roleLabels and #row.roleLabels or 0
    if roleCount > 0 then
        detail[#detail + 1] = roleCount .. (roleCount == 1 and " role" or " roles")
    end

    local bags = bagLayoutSummary(row)
    if bags then detail[#detail + 1] = bags end
    return #detail > 0 and table.concat(detail, "  •  ") or "Seen on this account"
end

local function tooltipForCharacter(owner, row)
    if not GameTooltip or type(GameTooltip.SetOwner) ~= "function" then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if type(GameTooltip.SetText) == "function" then GameTooltip:SetText(row.mailName) end
    if type(GameTooltip.AddLine) == "function" then
        GameTooltip:AddLine(formatCharacterDetail(row), 1, 1, 1, true)
        local professions = {}
        for skillLineID, profession in pairs(row.professions or {}) do
            local name = type(profession) == "table" and profession.name or roles.professionNames[skillLineID]
            if name then professions[#professions + 1] = name end
        end
        table.sort(professions)
        if #professions > 0 then GameTooltip:AddLine("Professions: " .. table.concat(professions, ", "), 0.9, 0.9, 0.9, true) end
        if row.roleLabels and #row.roleLabels > 0 then
            GameTooltip:AddLine("Roles: " .. table.concat(row.roleLabels, ", "), 0.9, 0.9, 0.9, true)
        end
        local bags = bagLayoutSummary(row)
        if bags then GameTooltip:AddLine("Bags: " .. bags, 0.9, 0.9, 0.9, true) end
    end
    if type(GameTooltip.Show) == "function" then GameTooltip:Show() end
end

function roles:GetCharacterTabLibrary()
    return _G["LibTabsCharacter-1.0"] or _G.LibTabsCharacter
end

function roles:InstallCharacterSheetIntegration()
    if self.characterSheetTabRegistered then return true end
    local lib = self:GetCharacterTabLibrary()
    if not lib or type(lib.RegisterTab) ~= "function" then return false end

    lib:RegisterTab(TAB_ID, {
        label = "Character Management",
        shortLabel = "Manage",
        order = 20,
        icon = TAB_ICON,
        tooltip = "Character Management",
        description = "Account characters, crafting roles and bank destinations.",
        -- A unified content panel must cover the default native pane divider.
        contentMode = "full",
        build = function(view, characterFrame)
            self:BuildCharacterSheetView(view, characterFrame)
        end,
        onShow = function(view)
            local professionsLib = type(self.GetProfessionsTabLibrary) == "function"
                and self:GetProfessionsTabLibrary() or nil
            if professionsLib and type(professionsLib.GetSelectedTab) == "function"
                and professionsLib:GetSelectedTab() == TAB_ID
                and type(professionsLib.SelectNative) == "function" then
                professionsLib:SelectNative("character-manager")
            end
            self.characterSheetView = view
            self.characterSheetActive = true
            self:ShowCharacterSheetPage("assignments")
        end,
        onHide = function(view)
            if self.characterSheetView == view then
                self.characterSheetActive = false
            end
        end,
        refresh = function(view)
            self.characterSheetView = view
            self:RefreshCharacterSheetView()
        end,
    })
    self.characterSheetTabRegistered = true
    return true
end

function roles:ShowCharacterSheetManager(role, skillLineID)
    if self:ValidateRole(role, skillLineID) then
        self.pendingCharacterRole = role
        self.pendingCharacterProfession = skillLineID
    end
    if not self.characterSheetTabRegistered and not self:InstallCharacterSheetIntegration() then return false end
    local lib = self:GetCharacterTabLibrary()
    if not lib or type(lib.SelectTab) ~= "function" then return false end
    local shown = lib:SelectTab(TAB_ID)
    if shown and self:ValidateRole(role, skillLineID) then
        self:OpenCharacterSheetPicker(role, skillLineID)
    end
    return shown
end

function roles:HideCharacterSheetManager()
    local lib = self:GetCharacterTabLibrary()
    if lib and type(lib.GetSelectedTab) == "function" and lib:GetSelectedTab() == TAB_ID
        and type(lib.SelectNative) == "function" then
        lib:SelectNative("character-manager")
    end
end

function roles:BuildCharacterSheetView(view, characterFrame)
    self.characterSheetView = view

    local width = safeWidth(view) or ((safeWidth(characterFrame) or 374) - 20)
    width = math.max(300, math.floor(width))
    view.layoutWidth = width
    view.margin = 12
    view.innerWidth = width - 24

    -- CharacterFrame itself already owns the page title. Keep the body header
    -- deliberately quiet so the custom page reads like another Blizzard
    -- Character mode rather than a second framed addon window.
    view.context = makeText(view, math.max(150, view.innerWidth - 150), 18, 12, -8,
        "Account-wide roles and remembered characters", "GameFontHighlightSmall")

    view.assignmentsLink = makeTextLink(view, 62, 22, width - 136, -7, "Roles", function()
        self:ShowCharacterSheetPage("assignments")
    end)
    view.charactersLink = makeTextLink(view, 70, 22, width - 72, -7, "Characters", function()
        self:ShowCharacterSheetPage("characters")
    end)
    view.topDivider = makeNativeDivider(view, 12, -32, view.innerWidth)

    self:CreateAssignmentsPage(view)
    self:CreateProfessionPage(view)
    self:CreatePickerPage(view)
    self:CreateCharactersPage(view)
    self:CreateCharacterDetailPage(view)
    self:ShowCharacterSheetPage("assignments")
    return view
end

function roles:CreateAssignmentsPage(view)
    local page = CreateFrame("Frame", nil, view)
    page:SetPoint("TOPLEFT", 0, -38)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    view.assignmentsPage = page

    local width, margin = view.innerWidth, view.margin
    page.accountHeader = makeSectionHeader(page, width, margin, -2, "Account default")

    page.defaultBank = self:CreateAssignmentRow(page, width, margin, -24,
        "Default bank", ACCOUNT_BANK_ICON, function()
            self:OpenCharacterSheetPicker("bank", nil)
        end)

    page.professionHeader = makeSectionHeader(page, width, margin, -60, "Profession crafters")
    page.professionRows = {}
    for index, skillLineID in ipairs(self.professionOrder) do
        local row = makeListRow(page, width, 27, margin, -83 - (index - 1) * 28, function()
            self:OpenCharacterSheetProfession(skillLineID)
        end)
        row.skillLineID = skillLineID
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(22, 22)
        row.icon:SetPoint("LEFT", 4, 0)
        setTexture(row.icon, PROFESSION_ICONS[skillLineID])

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetSize(105, 24)
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetText(self.professionNames[skillLineID])

        row.summary = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.summary:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
        row.summary:SetPoint("RIGHT", row, "RIGHT", -14, 0)
        row.summary:SetJustifyH("RIGHT")

        row.chevron = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.chevron:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.chevron:SetText(">")
        page.professionRows[#page.professionRows + 1] = row
    end
end

function roles:CreateAssignmentRow(parent, width, x, y, title, icon, callback)
    local row = makeListRow(parent, width, 30, x, y, callback)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 4, 0)
    setTexture(row.icon, icon)
    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.title:SetSize(122, 24)
    row.title:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
    row.title:SetJustifyH("LEFT")
    row.title:SetText(title)
    row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.value:SetPoint("LEFT", row.title, "RIGHT", 4, 0)
    row.value:SetPoint("RIGHT", row, "RIGHT", -14, 0)
    row.value:SetJustifyH("RIGHT")
    row.chevron = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.chevron:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.chevron:SetText(">")
    return row
end

function roles:CreateProfessionPage(view)
    local page = CreateFrame("Frame", nil, view)
    page:SetPoint("TOPLEFT", 0, -38)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    view.professionPage = page

    page.back = makeTextLink(page, 58, 22, 8, -1, "< Roles", function()
        self:ShowCharacterSheetPage("assignments")
    end)
    page.icon = page:CreateTexture(nil, "ARTWORK")
    page.icon:SetSize(30, 30)
    page.icon:SetPoint("TOPLEFT", 16, -32)
    page.title = makeText(page, view.innerWidth - 52, 26, 54, -31, "", "GameFontNormalLarge")
    page.help = makeText(page, view.innerWidth - 8, 34, 16, -62,
        "Choose primary and secondary crafters for this profession, plus an optional bank destination.")
    page.help:SetJustifyV("TOP")

    page.primary = self:CreateAssignmentRow(page, view.innerWidth, 12, -103,
        "Primary crafter", ACCOUNT_CRAFTER_ICON, function()
            self:OpenCharacterSheetPicker("primary", self.characterSheetProfession)
        end)
    page.secondary = self:CreateAssignmentRow(page, view.innerWidth, 12, -138,
        "Secondary crafter", ACCOUNT_CRAFTER_ICON, function()
            self:OpenCharacterSheetPicker("secondary", self.characterSheetProfession)
        end)
    page.bank = self:CreateAssignmentRow(page, view.innerWidth, 12, -173,
        "Bank alt", ACCOUNT_BANK_ICON, function()
            self:OpenCharacterSheetPicker("bank", self.characterSheetProfession)
        end)

    page.note = makeText(page, view.innerWidth, 68, 12, -218,
        "Observed professions are suggestions only. Particular materials and patterns can be routed to Primary or Secondary from Profession Mail.")
    page.note:SetJustifyV("TOP")
end

function roles:CreatePickerPage(view)
    local page = CreateFrame("Frame", nil, view)
    page:SetPoint("TOPLEFT", 0, -38)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    view.pickerPage = page

    page.back = makeTextLink(page, 70, 22, 8, -1, "< Back", function()
        if self.pickerProfession then self:OpenCharacterSheetProfession(self.pickerProfession)
        else self:ShowCharacterSheetPage("assignments") end
    end)
    page.title = makeText(page, view.innerWidth - 12, 26, 12, -31, "", "GameFontNormalLarge")
    page.current = makeText(page, view.innerWidth - 12, 20, 12, -58, "")
    page.knownHeader = makeSectionHeader(page, view.innerWidth, 12, -84, "Known characters")

    page.rows = {}
    for index = 1, PICKER_ROWS do
        local row = makeListRow(page, view.innerWidth, 27, 12, -106 - (index - 1) * 28, function(control)
            self:SetCharacterSheetCandidate(control.mailName)
        end)
        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetSize(22, 22)
        row.classIcon:SetPoint("LEFT", 4, 0)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetPoint("LEFT", row.classIcon, "RIGHT", 7, 5)
        row.name:SetPoint("RIGHT", row, "RIGHT", -8, 5)
        row.name:SetJustifyH("LEFT")
        row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.detail:SetPoint("LEFT", row.classIcon, "RIGHT", 7, -7)
        row.detail:SetPoint("RIGHT", row, "RIGHT", -8, -7)
        row.detail:SetJustifyH("LEFT")
        widgets.CreateRowSelection(row)
        page.rows[index] = row
    end

    page.pagination = widgets.CreatePagination(page, 12, -307, PICKER_ROWS, function()
        self:RefreshCharacterSheetPickerPage()
    end)

    page.manualLabel = makeText(page, 92, 20, 12, -337, "Other character")
    page.nameBox = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    page.nameBox:SetSize(math.max(112, view.innerWidth - 205), 22)
    page.nameBox:SetPoint("TOPLEFT", 104, -337)
    page.nameBox:SetAutoFocus(false)
    page.nameBox:SetMaxLetters(100)
    page.nameBox:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)
    page.nameBox:SetScript("OnTextChanged", function(edit)
        if edit:GetText() ~= "" then self:SetCharacterSheetCandidate(nil) end
    end)
    page.assign = makeActionButton(page, 58, 22, view.layoutWidth - 132, -337, "Assign", function()
        self:CommitCharacterSheetPicker()
    end)
    page.clear = makeActionButton(page, 52, 22, view.layoutWidth - 70, -337, "Clear", function()
        self:ClearCharacterSheetPicker()
    end)
    page.message = makeText(page, view.innerWidth, 18, 12, -362, "")
    page.message:SetJustifyV("TOP")
end

function roles:CreateCharactersPage(view)
    local page = CreateFrame("Frame", nil, view)
    page:SetPoint("TOPLEFT", 0, -38)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    view.charactersPage = page

    page.help = makeText(page, view.innerWidth, 34, 12, -3,
        "Characters appear after you log into them with Utilistrasz enabled. Hover for professions and assigned roles.")
    page.help:SetJustifyV("TOP")
    page.rememberedHeader = makeSectionHeader(page, view.innerWidth, 12, -41, "Remembered characters")
    page.searchLabel = makeText(page, 60, 22, 12, -65, "Search")
    page.search = widgets.CreateSearchBox(page, view.innerWidth - 68, 80, -65, function()
        if self.characterSheetView ~= view then return end
        page.pagination:Update(0, 1)
        self:RefreshCharacterSheetCharactersPage()
    end)
    page.empty = makeText(page, view.innerWidth, 27, 12, -92, "")
    page.empty:Hide()

    page.rows = {}
    for index = 1, CHARACTER_ROWS do
        local row = makeListRow(page, view.innerWidth, 27, 12, -92 - (index - 1) * 28, function(control)
            if control.characterRow then self:OpenCharacterSheetCharacter(control.characterRow.mailName) end
        end)
        row.classIcon = row:CreateTexture(nil, "ARTWORK")
        row.classIcon:SetSize(22, 22)
        row.classIcon:SetPoint("LEFT", 4, 0)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetSize(138, 24)
        row.name:SetPoint("LEFT", row.classIcon, "RIGHT", 7, 0)
        row.name:SetJustifyH("LEFT")
        row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.detail:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
        row.detail:SetPoint("RIGHT", row, "RIGHT", -14, 0)
        row.detail:SetJustifyH("RIGHT")
        row.chevron = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.chevron:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.chevron:SetText(">")
        row:SetScript("OnEnter", function(control)
            if control.characterRow then tooltipForCharacter(control, control.characterRow) end
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip and type(GameTooltip.Hide) == "function" then GameTooltip:Hide() end
        end)
        page.rows[index] = row
    end

    page.pagination = widgets.CreatePagination(page, 12, -351, CHARACTER_ROWS, function()
        self:RefreshCharacterSheetCharactersPage()
    end)
end

function roles:CreateCharacterDetailPage(view)
    local page = CreateFrame("Frame", nil, view)
    page:SetPoint("TOPLEFT", 0, -38)
    page:SetPoint("BOTTOMRIGHT", 0, 0)
    view.characterDetailPage = page

    page.back = makeTextLink(page, 92, 22, 8, -1, "< Characters", function()
        self:ShowCharacterSheetPage("characters")
    end)
    page.classIcon = page:CreateTexture(nil, "ARTWORK")
    page.classIcon:SetSize(34, 34)
    page.classIcon:SetPoint("TOPLEFT", 16, -34)
    page.name = makeText(page, view.innerWidth - 60, 24, 58, -32, "", "GameFontNormalLarge")
    page.identity = makeText(page, view.innerWidth - 60, 18, 58, -55, "")

    page.bagsHeader = makeSectionHeader(page, view.innerWidth, 12, -82, "Bags")
    page.bagButtons = {}
    for index = 1, 5 do
        local button = CreateFrame("Button", nil, page)
        button:SetSize(48, 48)
        button:SetPoint("TOPLEFT", 18 + (index - 1) * 58, -110)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(38, 38)
        button.icon:SetPoint("CENTER")
        button.border = button:CreateTexture(nil, "OVERLAY")
        button.border:SetAllPoints(button)
        setTexture(button.border, BAG_SLOT_BORDER)
        button.slots = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        button.slots:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
        button:SetScript("OnEnter", function(control)
            local bag = control.bag
            if not bag or not GameTooltip or type(GameTooltip.SetOwner) ~= "function" then return end
            GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
            if bag.itemLink and type(GameTooltip.SetHyperlink) == "function" then
                pcall(GameTooltip.SetHyperlink, GameTooltip, bag.itemLink)
            elseif type(GameTooltip.SetText) == "function" then
                GameTooltip:SetText(bag.name or (bag.isBackpack and "Backpack" or "Bag slot"))
            end
            if type(GameTooltip.AddLine) == "function" then
                local kind = bag.isBackpack and "Backpack" or self:GetBagFamilyName(bag.family)
                if type(bag.slots) == "number" and bag.slots > 0 then
                    GameTooltip:AddLine(kind .. " • " .. tostring(bag.slots) .. " slots", 0.9, 0.9, 0.9, true)
                else
                    GameTooltip:AddLine("Empty bag slot", 0.9, 0.9, 0.9, true)
                end
            end
            if type(GameTooltip.Show) == "function" then GameTooltip:Show() end
        end)
        button:SetScript("OnLeave", function()
            if GameTooltip and type(GameTooltip.Hide) == "function" then GameTooltip:Hide() end
        end)
        page.bagButtons[index] = button
    end
    page.bagHelp = makeText(page, view.innerWidth - 12, 32, 12, -164,
        "Last observed equipped bag layout. Empty slots and smaller bags can be used by Mail Recommendations.")
    page.bagHelp:SetJustifyV("TOP")

    page.rolesHeader = makeSectionHeader(page, view.innerWidth, 12, -206, "Roles")
    page.roles = makeText(page, view.innerWidth - 20, 44, 20, -230, "None")
    page.roles:SetJustifyV("TOP")

    page.professionsHeader = makeSectionHeader(page, view.innerWidth, 12, -286, "Professions")
    page.professions = makeText(page, view.innerWidth - 20, 64, 20, -310, "None")
    page.professions:SetJustifyV("TOP")
end

function roles:ShowCharacterSheetPage(pageName)
    local view = self.characterSheetView
    if not view then return end
    pageName = pageName or "assignments"
    view.page = pageName
    setShown(view.assignmentsPage, pageName == "assignments")
    setShown(view.professionPage, pageName == "profession")
    setShown(view.pickerPage, pageName == "picker")
    setShown(view.charactersPage, pageName == "characters")
    setShown(view.characterDetailPage, pageName == "character")

    local topLevel = pageName == "assignments" or pageName == "characters"
    setShown(view.assignmentsLink, topLevel)
    setShown(view.charactersLink, topLevel)
    setTextLinkSelected(view.assignmentsLink, pageName == "assignments")
    setTextLinkSelected(view.charactersLink, pageName == "characters")

    if pageName == "assignments" then self:RefreshCharacterSheetAssignmentsPage()
    elseif pageName == "profession" then self:RefreshCharacterSheetProfessionPage()
    elseif pageName == "picker" then self:RefreshCharacterSheetPickerPage()
    elseif pageName == "characters" then self:RefreshCharacterSheetCharactersPage()
    elseif pageName == "character" then self:RefreshCharacterSheetCharacterPage() end
end

function roles:OpenCharacterSheetCharacter(mailName)
    if type(mailName) ~= "string" or mailName == "" then return end
    self.characterSheetCharacter = mailName
    self:ShowCharacterSheetPage("character")
end

function roles:OpenCharacterSheetProfession(skillLineID)
    if not self.professionNames[skillLineID] then return end
    self.characterSheetProfession = skillLineID
    self:ShowCharacterSheetPage("profession")
end

function roles:OpenCharacterSheetPicker(role, skillLineID)
    if not self:ValidateRole(role, skillLineID) then return end
    self.pickerRole = role
    self.pickerProfession = skillLineID
    self.pickerCandidate = nil
    if self.characterSheetView and self.characterSheetView.pickerPage then
        self.characterSheetView.pickerPage.pagination:Update(0, 1)
        self.characterSheetView.pickerPage.nameBox:SetText("")
        self.characterSheetView.pickerPage.message:SetText("")
    end
    self:ShowCharacterSheetPage("picker")
end

function roles:SetCharacterSheetCandidate(mailName)
    self.pickerCandidate = mailName
    local page = self.characterSheetView and self.characterSheetView.pickerPage
    if page then
        if mailName then page.nameBox:SetText("") end
        for _, row in ipairs(page.rows) do
            widgets.SetRowSelected(row, mailName ~= nil and row.mailName == mailName)
        end
    end
end

function roles:CommitCharacterSheetPicker()
    local page = self.characterSheetView and self.characterSheetView.pickerPage
    if not page then return end
    local manual = page.nameBox:GetText()
    local candidate = manual ~= "" and manual or self.pickerCandidate
    local ok, reason = self:SetRole(self.pickerRole, self.pickerProfession, candidate)
    if not ok then
        page.message:SetText(reason)
        return
    end
    page.message:SetText("Assignment saved.")
    if self.pickerProfession then self:OpenCharacterSheetProfession(self.pickerProfession)
    else self:ShowCharacterSheetPage("assignments") end
end

function roles:ClearCharacterSheetPicker()
    local page = self.characterSheetView and self.characterSheetView.pickerPage
    if not page then return end
    local ok, reason = self:SetRole(self.pickerRole, self.pickerProfession, nil)
    if not ok then
        page.message:SetText(reason)
        return
    end
    self.pickerCandidate = nil
    page.nameBox:SetText("")
    if self.pickerProfession then self:OpenCharacterSheetProfession(self.pickerProfession)
    else self:ShowCharacterSheetPage("assignments") end
end

function roles:RefreshCharacterSheetView()
    local view = self.characterSheetView
    if not view then return end
    local page = view.page
    if page == "profession" then self:RefreshCharacterSheetProfessionPage()
    elseif page == "picker" then self:RefreshCharacterSheetPickerPage()
    elseif page == "characters" then self:RefreshCharacterSheetCharactersPage()
    elseif page == "character" then self:RefreshCharacterSheetCharacterPage()
    else self:RefreshCharacterSheetAssignmentsPage() end
end

function roles:RefreshCharacterSheetAssignmentsPage()
    local page = self.characterSheetView and self.characterSheetView.assignmentsPage
    if not page then return end
    page.defaultBank.value:SetText(self:GetRole("bank") or "Choose")
    for _, row in ipairs(page.professionRows) do
        row.summary:SetText(formatAssignmentSummary(
            self:GetRole("primary", row.skillLineID),
            self:GetRole("secondary", row.skillLineID),
            self:GetRole("bank", row.skillLineID)
        ))
    end
end

function roles:RefreshCharacterSheetProfessionPage()
    local view = self.characterSheetView
    local page = view and view.professionPage
    local skillLineID = self.characterSheetProfession
    if not page or not skillLineID then return end
    page.title:SetText(self.professionNames[skillLineID])
    setTexture(page.icon, PROFESSION_ICONS[skillLineID])
    page.primary.value:SetText(self:GetRole("primary", skillLineID) or "Choose")
    page.secondary.value:SetText(self:GetRole("secondary", skillLineID) or "Choose")
    page.bank.value:SetText(self:GetRole("bank", skillLineID) or "Choose")
end

function roles:RefreshCharacterSheetPickerPage()
    local view = self.characterSheetView
    local page = view and view.pickerPage
    if not page or not self.pickerRole then return end

    local label = roleLabel(self.pickerRole, self.pickerProfession)
    page.title:SetText("Choose " .. label)
    local current = self:GetRole(self.pickerRole, self.pickerProfession)
    page.current:SetText("Current: " .. (current or "Not assigned"))

    local rows = self:GetKnownCharactersForRole(self.pickerRole, self.pickerProfession)
    local offset = page.pagination:Update(#rows)
    for index, control in ipairs(page.rows) do
        local row = rows[offset + index]
        if row then
            control.characterRow = row
            control.mailName = row.mailName
            control.name:SetText((row.assigned and "> " or (row.matchesProfession and "* " or "")) .. row.mailName)
            control.detail:SetText(formatCharacterDetail(row))
            setClassIcon(control.classIcon, row.classFile)
            widgets.SetRowSelected(control, self.pickerCandidate == row.mailName)
            control:Show()
        else
            control.characterRow = nil
            control.mailName = nil
            widgets.SetRowSelected(control, false)
            control:Hide()
        end
    end
end

function roles:RefreshCharacterSheetCharacterPage()
    local view = self.characterSheetView
    local page = view and view.characterDetailPage
    if not page or not self.characterSheetCharacter then return end

    local selected
    for _, row in ipairs(self:GetKnownCharacters()) do
        if row.mailName == self.characterSheetCharacter then selected = row break end
    end
    if not selected then
        self:ShowCharacterSheetPage("characters")
        return
    end

    selected.roleLabels = self:GetCharacterRoleLabels(selected.mailName)
    page.name:SetText(selected.mailName)
    local identity = {}
    if selected.level then identity[#identity + 1] = "Level " .. tostring(selected.level) end
    if selected.className then identity[#identity + 1] = selected.className end
    page.identity:SetText(#identity > 0 and table.concat(identity, " ") or "Remembered character")
    setClassIcon(page.classIcon, selected.classFile)

    local byBagID = {}
    for _, bag in ipairs(selected.bags or {}) do byBagID[bag.bagID] = bag end
    for index, button in ipairs(page.bagButtons) do
        local bagID = index - 1
        local bag = byBagID[bagID] or {
            bagID = bagID,
            slots = 0,
            family = nil,
            name = bagID == 0 and "Backpack" or ("Bag slot " .. tostring(bagID)),
            isBackpack = bagID == 0,
        }
        button.bag = bag
        local icon = bag.isBackpack and BACKPACK_ICON
            or (bag.icon or (bag.slots and bag.slots > 0 and ACCOUNT_BANK_ICON or EMPTY_BAG_ICON))
        setTexture(button.icon, icon)
        button.slots:SetText(type(bag.slots) == "number" and bag.slots > 0 and tostring(bag.slots) or "")
    end

    page.roles:SetText(selected.roleLabels and #selected.roleLabels > 0
        and table.concat(selected.roleLabels, "\n") or "No assigned roles")

    local professions = {}
    for skillLineID, profession in pairs(selected.professions or {}) do
        local name = type(profession) == "table" and profession.name or self.professionNames[skillLineID]
        if name then professions[#professions + 1] = name end
    end
    table.sort(professions)
    page.professions:SetText(#professions > 0 and table.concat(professions, ", ")
        or "No observed professions")
end

function roles:RefreshCharacterSheetCharactersPage()
    local view = self.characterSheetView
    local page = view and view.charactersPage
    if not page then return end
    local known = self:GetKnownCharacters()
    local query = page.search:GetQuery()
    local rows = known
    if query ~= "" then
        rows = {}
        for _, row in ipairs(known) do
            if widgets.MatchesSearch(query, row.mailName, row.className, row.classFile) then
                rows[#rows + 1] = row
            end
        end
    end
    page.rememberedHeader.label:SetText(string.format("Remembered characters (%d / %d)", #rows, #known))
    page.empty:SetText(query ~= "" and "No matching characters" or "No remembered characters")
    setShown(page.empty, #rows == 0)

    local offset = page.pagination:Update(#rows)
    for index, control in ipairs(page.rows) do
        local row = rows[offset + index]
        if row then
            row.roleLabels = self:GetCharacterRoleLabels(row.mailName)
            control.characterRow = row
            control.name:SetText(row.mailName)
            control.detail:SetText(formatCharacterDetail(row))
            setClassIcon(control.classIcon, row.classFile)
            control:Show()
        else
            control.characterRow = nil
            control:Hide()
        end
    end
end
