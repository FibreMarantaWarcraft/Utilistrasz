local _, addon = ...
local catcher = addon.errorCatcher
if not catcher then
    return
end

local window
local state = {
    selectedAddon = nil,
    selectedRecordID = nil,
    addonOffset = 0,
    errorOffset = 0,
    reportText = nil,
}

local ADDON_ROWS = 14
local ERROR_ROWS = 7
local ADDON_PAGE_SIZE = ADDON_ROWS
local ERROR_PAGE_SIZE = ERROR_ROWS
local DETAIL_SCROLL_STEP = 36

local createWindow
local refreshWindow
local refreshDetailHeight
local clampDetailScroll
local setDetailRecord
local createPanelButton
local createAddonRow
local createErrorRow
local createListRow
local setRowSelected
local buildAddonEntries
local findSelectedRecord
local setPageText
local printStats
local resolveAddonName
local totalOccurrences
local firstLine
local shorten
local trim
local chat

function catcher:RegisterSettings()
    if self.settingsRegistered then
        return true
    end

    if type(Settings) ~= "table"
        or type(Settings.RegisterAddOnSetting) ~= "function"
        or type(addon.RegisterFeatureSettingsCategory) ~= "function"
        or type(addon.RegisterBooleanSetting) ~= "function" then
        return false
    end

    local db = self:GetDatabase()
    local category = addon:RegisterFeatureSettingsCategory("errorCatcher", "Error Catcher")

    addon:RegisterBooleanSetting(
        category,
        "UtilistraszErrorCatcherEnabled",
        "enabled",
        db,
        "Record Lua errors",
        true,
        "Keeps a bounded, persistent error history grouped by addon. /uerrors opens the viewer.",
        function(value)
            self:SetEnabled(value)
        end
    )

    addon:RegisterBooleanSetting(
        category,
        "UtilistraszErrorCatcherMinimapButton",
        "showMinimapButton",
        db,
        "Show minimap button",
        true,
        "Shows a draggable minimap button that opens the Error Catcher.",
        function(value)
            if type(self.SetMinimapButtonShown) == "function" then
                self:SetMinimapButtonShown(value)
            else
                db.showMinimapButton = value ~= false
            end
        end
    )

    self.settingsRegistered = true
    return true
end

function catcher:ShowWindow(addonName)
    if addonName ~= nil then
        state.selectedAddon = addonName
        state.selectedRecordID = nil
        state.errorOffset = 0
        state.reportText = nil
    end

    local frame = createWindow()
    refreshWindow()
    frame:Show()
end

function catcher:ToggleWindow()
    if window and window:IsShown() then
        window:Hide()
        return
    end

    self:ShowWindow()
end

function catcher:RefreshWindow()
    refreshWindow()
end

function catcher:RefreshWindowIfVisible()
    if window and window:IsShown() then
        refreshWindow()
    end
end

local function handleSlash(message)
    local command, rest = trim(message):match("^(%S*)%s*(.-)$")
    command = (command or ""):lower()
    rest = trim(rest)

    if command == "" or command == "ui" then
        catcher:ToggleWindow()
        return
    end

    if command == "show" then
        if rest == "" then
            catcher:ShowWindow()
            return
        end

        local addonName = resolveAddonName(rest)
        if not addonName then
            chat("No stored errors for addon '" .. rest .. "'.")
            return
        end

        catcher:ShowWindow(addonName)
        return
    end

    if command == "stats" or command == "status" then
        printStats()
        return
    end

    if command == "on" then
        catcher:SetEnabled(true)
        chat("Persistent recording enabled.")
        return
    end

    if command == "off" then
        catcher:SetEnabled(false)
        chat("Persistent recording disabled. Existing records are kept.")
        return
    end

    if command == "minimap" then
        local db = catcher:GetDatabase()
        local setting = rest:lower()
        local shown

        if setting == "on" or setting == "show" then
            shown = true
        elseif setting == "off" or setting == "hide" then
            shown = false
        elseif setting == "" then
            shown = db.showMinimapButton == false
        else
            chat("Use /uerrors minimap, /uerrors minimap on, or /uerrors minimap off.")
            return
        end

        if type(catcher.SetMinimapButtonShown) == "function" then
            catcher:SetMinimapButtonShown(shown)
        else
            db.showMinimapButton = shown
        end

        chat("Minimap button " .. (shown and "shown." or "hidden."))
        return
    end

    if command == "clear" then
        if rest:lower() == "all" then
            catcher:Clear()
            chat("Cleared all stored error records.")
            return
        end

        local addonName = resolveAddonName(rest)
        if not addonName then
            chat("Use /uerrors clear all or /uerrors clear <exact addon name>.")
            return
        end

        catcher:Clear(addonName)
        chat("Cleared stored errors for " .. addonName .. ".")
        return
    end

    chat("Commands: /uerrors, show <addon>, stats, on|off, minimap [on|off], clear <addon>|all")
end

createWindow = function()
    if window then
        return window
    end

    local frame = CreateFrame(
        "Frame",
        "UtilistraszErrorCatcherFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    frame:SetSize(960, 650)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(owner)
        owner:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(owner)
        owner:StopMovingOrSizing()
    end)
    frame:SetScript("OnShow", refreshWindow)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("Utilistrasz Error Catcher")
    end

    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -39)
    status:SetPoint("RIGHT", frame, "RIGHT", -224, 0)
    status:SetJustifyH("LEFT")
    frame.status = status

    local refresh = createPanelButton(frame, "Refresh", 78)
    refresh:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -32, -33)
    refresh:SetScript("OnClick", refreshWindow)
    frame.refreshButton = refresh

    local recordingToggle = createPanelButton(frame, "Pause", 78)
    recordingToggle:SetPoint("RIGHT", refresh, "LEFT", -6, 0)
    recordingToggle:SetScript("OnClick", function()
        catcher:SetEnabled(not catcher:IsEnabled())
    end)
    frame.recordingToggle = recordingToggle

    local addonHeader = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    addonHeader:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -68)
    addonHeader:SetText("Addons")

    local addonHint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    addonHint:SetPoint("TOPRIGHT", frame, "TOPLEFT", 262, -69)
    addonHint:SetJustifyH("RIGHT")
    addonHint:SetText("unique / total")

    local errorHeader = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    errorHeader:SetPoint("TOPLEFT", frame, "TOPLEFT", 288, -68)
    errorHeader:SetText("Errors")

    local errorContext = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    errorContext:SetPoint("LEFT", errorHeader, "RIGHT", 10, 0)
    errorContext:SetPoint("RIGHT", frame, "RIGHT", -28, 0)
    errorContext:SetJustifyH("LEFT")
    frame.errorContext = errorContext

    local addonPane = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    addonPane:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -84)
    addonPane:SetSize(250, 535)
    addonPane:EnableMouseWheel(true)
    addonPane:SetScript("OnMouseWheel", function(_, delta)
        state.addonOffset = math.max(0, state.addonOffset - delta)
        refreshWindow()
    end)
    frame.addonPane = addonPane

    local errorPane = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    errorPane:SetPoint("TOPLEFT", frame, "TOPLEFT", 282, -84)
    errorPane:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -20, -84)
    errorPane:SetHeight(278)
    errorPane:EnableMouseWheel(true)
    errorPane:SetScript("OnMouseWheel", function(_, delta)
        state.errorOffset = math.max(0, state.errorOffset - delta)
        refreshWindow()
    end)
    frame.errorPane = errorPane

    frame.addonRows = {}
    for index = 1, ADDON_ROWS do
        local row = createAddonRow(addonPane)
        row:SetPoint("TOPLEFT", addonPane, "TOPLEFT", 8, -8 - ((index - 1) * 31))
        row:SetPoint("TOPRIGHT", addonPane, "TOPRIGHT", -8, -8 - ((index - 1) * 31))
        row:SetScript("OnClick", function(button)
            state.selectedAddon = button.entry and button.entry.addon or nil
            state.selectedRecordID = nil
            state.errorOffset = 0
            state.reportText = nil
            refreshWindow()
        end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta)
            state.addonOffset = math.max(0, state.addonOffset - delta)
            refreshWindow()
        end)
        frame.addonRows[index] = row
    end

    frame.errorRows = {}
    for index = 1, ERROR_ROWS do
        local row = createErrorRow(errorPane)
        row:SetPoint("TOPLEFT", errorPane, "TOPLEFT", 8, -8 - ((index - 1) * 34))
        row:SetPoint("TOPRIGHT", errorPane, "TOPRIGHT", -8, -8 - ((index - 1) * 34))
        row:SetScript("OnClick", function(button)
            state.selectedRecordID = button.record and button.record.id or nil
            state.reportText = nil
            refreshWindow()
        end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta)
            state.errorOffset = math.max(0, state.errorOffset - delta)
            refreshWindow()
        end)
        frame.errorRows[index] = row
    end

    local addonPrev = createPanelButton(addonPane, "<", 42)
    addonPrev:SetPoint("BOTTOMLEFT", addonPane, "BOTTOMLEFT", 8, 8)
    addonPrev:SetScript("OnClick", function()
        state.addonOffset = math.max(0, state.addonOffset - ADDON_PAGE_SIZE)
        refreshWindow()
    end)
    frame.addonPrev = addonPrev

    local addonNext = createPanelButton(addonPane, ">", 42)
    addonNext:SetPoint("LEFT", addonPrev, "RIGHT", 6, 0)
    addonNext:SetScript("OnClick", function()
        state.addonOffset = state.addonOffset + ADDON_PAGE_SIZE
        refreshWindow()
    end)
    frame.addonNext = addonNext

    local addonPage = addonPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    addonPage:SetPoint("LEFT", addonNext, "RIGHT", 8, 0)
    addonPage:SetPoint("RIGHT", addonPane, "RIGHT", -10, 0)
    addonPage:SetJustifyH("LEFT")
    frame.addonPage = addonPage

    local errorPrev = createPanelButton(errorPane, "<", 42)
    errorPrev:SetPoint("BOTTOMLEFT", errorPane, "BOTTOMLEFT", 8, 8)
    errorPrev:SetScript("OnClick", function()
        state.errorOffset = math.max(0, state.errorOffset - ERROR_PAGE_SIZE)
        refreshWindow()
    end)
    frame.errorPrev = errorPrev

    local errorNext = createPanelButton(errorPane, ">", 42)
    errorNext:SetPoint("LEFT", errorPrev, "RIGHT", 6, 0)
    errorNext:SetScript("OnClick", function()
        state.errorOffset = state.errorOffset + ERROR_PAGE_SIZE
        refreshWindow()
    end)
    frame.errorNext = errorNext

    local errorPage = errorPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    errorPage:SetPoint("LEFT", errorNext, "RIGHT", 8, 0)
    errorPage:SetJustifyH("LEFT")
    frame.errorPage = errorPage

    local detailsHeader = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    detailsHeader:SetPoint("TOPLEFT", frame, "TOPLEFT", 288, -372)
    detailsHeader:SetText("Selected error")

    local clearAddon = createPanelButton(frame, "Clear Addon", 96)
    clearAddon:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -20, -365)
    clearAddon:SetScript("OnClick", function()
        if not state.selectedAddon then
            return
        end

        local addonName = state.selectedAddon
        state.selectedAddon = nil
        state.selectedRecordID = nil
        state.addonOffset = 0
        state.errorOffset = 0
        state.reportText = nil
        catcher:Clear(addonName)
    end)
    frame.clearAddon = clearAddon

    local clearError = createPanelButton(frame, "Clear Error", 92)
    clearError:SetPoint("RIGHT", clearAddon, "LEFT", -6, 0)
    clearError:SetScript("OnClick", function()
        if not state.selectedRecordID then
            return
        end

        local recordID = state.selectedRecordID
        state.selectedRecordID = nil
        state.reportText = nil
        catcher:ClearRecord(recordID)
    end)
    frame.clearError = clearError

    local selectText = createPanelButton(frame, "Select Text", 92)
    selectText:SetPoint("RIGHT", clearError, "LEFT", -6, 0)
    selectText:SetScript("OnClick", function()
        if not state.reportText and not state.selectedRecordID then
            return
        end

        if type(frame.detail.SetFocus) == "function" then
            frame.detail:SetFocus()
        end
        frame.detail:HighlightText()
    end)
    frame.selectText = selectText

    local selectReport = createPanelButton(frame, "Share Report", 104)
    selectReport:SetPoint("RIGHT", selectText, "LEFT", -6, 0)
    selectReport:SetScript("OnClick", function()
        local report = catcher:FormatDiagnosticReport(state.selectedAddon)
        if type(report) ~= "string" or report == "" then
            return
        end

        state.reportText = report
        refreshWindow()
        if type(frame.detail.SetFocus) == "function" then
            frame.detail:SetFocus()
        end
        frame.detail:HighlightText()
    end)
    frame.selectReport = selectReport

    local copyHint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    copyHint:SetPoint("LEFT", detailsHeader, "RIGHT", 10, 0)
    copyHint:SetPoint("RIGHT", selectReport, "LEFT", -10, 0)
    copyHint:SetJustifyH("LEFT")
    copyHint:SetText("Private text; review")
    frame.copyHint = copyHint
    frame.detailsHeader = detailsHeader

    local detailPane = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    detailPane:SetPoint("TOPLEFT", frame, "TOPLEFT", 282, -390)
    detailPane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 28)
    frame.detailPane = detailPane

    local detailScroll = CreateFrame(
        "ScrollFrame",
        "UtilistraszErrorCatcherDetailScroll",
        detailPane,
        "UIPanelScrollFrameTemplate"
    )
    detailScroll:SetPoint("TOPLEFT", detailPane, "TOPLEFT", 10, -10)
    detailScroll:SetPoint("BOTTOMRIGHT", detailPane, "BOTTOMRIGHT", -30, 10)
    detailScroll:EnableMouseWheel(true)
    detailScroll:SetScript("OnMouseWheel", function(scroll, delta)
        local maximum = math.max(0, frame.detail:GetHeight() - scroll:GetHeight())
        local nextOffset = (scroll:GetVerticalScroll() or 0) - (delta * DETAIL_SCROLL_STEP)
        scroll:SetVerticalScroll(math.max(0, math.min(maximum, nextOffset)))
    end)
    frame.detailScroll = detailScroll

    local detail = CreateFrame("EditBox", nil, detailScroll)
    detail:SetWidth(602)
    detail:SetHeight(1)
    detail:SetMultiLine(true)
    detail:SetAutoFocus(false)
    detail:SetFontObject(ChatFontNormal)
    detail:SetMaxLetters(16000)
    detail:SetTextInsets(2, 2, 2, 2)
    detail:SetScript("OnEscapePressed", function(edit)
        edit:ClearFocus()
    end)
    detail:SetScript("OnEditFocusGained", function(edit)
        edit:HighlightText()
    end)
    detail:SetScript("OnTextChanged", refreshDetailHeight)
    detailScroll:SetScrollChild(detail)
    frame.detail = detail

    window = frame

    if type(UISpecialFrames) == "table" then
        UISpecialFrames[#UISpecialFrames + 1] = "UtilistraszErrorCatcherFrame"
    end

    return frame
end

refreshWindow = function()
    if not window then
        return
    end

    local summaries = catcher:GetAddonSummaries()
    local allRecords = catcher:GetRecords()
    local addonEntries = buildAddonEntries(summaries, allRecords)

    local selectedStillExists = state.selectedAddon == nil
    for _, summary in ipairs(summaries) do
        if summary.addon == state.selectedAddon then
            selectedStillExists = true
            break
        end
    end

    if not selectedStillExists then
        state.selectedAddon = nil
        state.selectedRecordID = nil
        state.addonOffset = 0
        state.errorOffset = 0
        state.reportText = nil
    end

    local maxAddonOffset = math.max(0, #addonEntries - ADDON_ROWS)
    state.addonOffset = math.max(0, math.min(state.addonOffset, maxAddonOffset))

    for rowIndex, row in ipairs(window.addonRows) do
        local entry = addonEntries[state.addonOffset + rowIndex]
        row.entry = entry
        if entry then
            row.name:SetText(shorten(entry.label, 25))
            row.count:SetText(string.format("%d / %d", entry.unique, entry.occurrences))
            setRowSelected(row, entry.addon == state.selectedAddon)
            row:Show()
        else
            row:Hide()
        end
    end

    setPageText(window.addonPage, state.addonOffset, ADDON_ROWS, #addonEntries)
    window.addonPrev:SetEnabled(state.addonOffset > 0)
    window.addonNext:SetEnabled(state.addonOffset < maxAddonOffset)

    local records = catcher:GetRecords(state.selectedAddon)
    local maxErrorOffset = math.max(0, #records - ERROR_ROWS)
    state.errorOffset = math.max(0, math.min(state.errorOffset, maxErrorOffset))

    local selected = findSelectedRecord(records)
    state.selectedRecordID = selected and selected.id or nil

    for rowIndex, row in ipairs(window.errorRows) do
        local record = records[state.errorOffset + rowIndex]
        row.record = record
        if record then
            row.number:SetText("#" .. tostring(record.id or 0))
            row.message:SetText(shorten(firstLine(record.message), 82))
            row.count:SetText("x" .. tostring(record.count or 1))
            setRowSelected(row, record.id == state.selectedRecordID)
            row:Show()
        else
            row:Hide()
        end
    end

    setPageText(window.errorPage, state.errorOffset, ERROR_ROWS, #records)
    window.errorPrev:SetEnabled(state.errorOffset > 0)
    window.errorNext:SetEnabled(state.errorOffset < maxErrorOffset)
    window.errorContext:SetText(state.selectedAddon or "All Addons")

    setDetailRecord(selected)

    local recordingEnabled = catcher:IsEnabled()
    window.recordingToggle:SetText(recordingEnabled and "Pause" or "Resume")
    window.selectReport:SetEnabled(#records > 0)
    window.selectText:SetEnabled(state.reportText ~= nil or selected ~= nil)
    window.clearError:SetEnabled(selected ~= nil)
    window.clearAddon:SetEnabled(state.selectedAddon ~= nil and #records > 0)
    window.detailsHeader:SetText(state.reportText and "Privacy-reduced report" or "Selected error (private)")
    window.copyHint:SetText(state.reportText and "Review, then Ctrl+C" or "Private text; review")

    window.status:SetText(string.format(
        "Recording: %s   •   Handler: %s   •   Stored: %d unique / %d occurrences",
        recordingEnabled and "|cff65d36eON|r" or "|cffff7777OFF|r",
        catcher:GetHandlerStatus(),
        #allRecords,
        totalOccurrences(allRecords)
    ))

    if type(catcher.RefreshMinimapButton) == "function" then
        catcher:RefreshMinimapButton()
    end
end

setDetailRecord = function(record)
    if not window then
        return
    end

    local renderKey
    if state.reportText then
        renderKey = state.reportText
    else
        renderKey = record and record.id or nil
    end

    local changed = renderKey ~= window.renderedDetailKey
    window.renderedDetailKey = renderKey

    if state.reportText then
        window.detail:SetText(state.reportText)
    elseif record then
        window.detail:SetText(catcher:FormatRecord(record))
    else
        window.detail:SetText("No captured errors in this view.")
    end

    refreshDetailHeight()

    if changed then
        window.detailScroll:SetVerticalScroll(0)
    else
        clampDetailScroll()
    end
end

refreshDetailHeight = function()
    if not window or not window.detail or not window.detailScroll then
        return
    end

    local viewportHeight = math.max(1, window.detailScroll:GetHeight() or 1)
    local lineCount = 1
    local fontHeight = 12
    local spacing = 0

    if type(window.detail.GetNumLines) == "function" then
        local measuredLines = window.detail:GetNumLines()
        if type(measuredLines) == "number" then
            lineCount = math.max(1, measuredLines)
        end
    end

    if type(window.detail.GetFont) == "function" then
        local _, measuredHeight = window.detail:GetFont()
        if type(measuredHeight) == "number" and measuredHeight > 0 then
            fontHeight = measuredHeight
        end
    end

    if type(window.detail.GetSpacing) == "function" then
        local measuredSpacing = window.detail:GetSpacing()
        if type(measuredSpacing) == "number" then
            spacing = measuredSpacing
        end
    end

    local textHeight = (lineCount * (fontHeight + spacing)) + 12
    window.detail:SetHeight(math.max(viewportHeight, textHeight))

    if type(window.detailScroll.UpdateScrollChildRect) == "function" then
        window.detailScroll:UpdateScrollChildRect()
    end

    clampDetailScroll()
end

clampDetailScroll = function()
    if not window or not window.detail or not window.detailScroll then
        return
    end

    local maximum = math.max(0, window.detail:GetHeight() - window.detailScroll:GetHeight())
    local current = window.detailScroll:GetVerticalScroll() or 0
    window.detailScroll:SetVerticalScroll(math.max(0, math.min(maximum, current)))
end

createPanelButton = function(parent, textValue, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(textValue)
    return button
end

createAddonRow = function(parent)
    local row = createListRow(parent, 27)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row, "LEFT", 7, 0)
    row.name:SetPoint("RIGHT", row, "RIGHT", -66, 0)
    row.name:SetJustifyH("LEFT")

    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.count:SetPoint("RIGHT", row, "RIGHT", -7, 0)
    row.count:SetWidth(58)
    row.count:SetJustifyH("RIGHT")

    return row
end

createErrorRow = function(parent)
    local row = createListRow(parent, 30)

    row.number = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.number:SetPoint("LEFT", row, "LEFT", 7, 0)
    row.number:SetWidth(48)
    row.number:SetJustifyH("LEFT")

    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.count:SetPoint("RIGHT", row, "RIGHT", -7, 0)
    row.count:SetWidth(42)
    row.count:SetJustifyH("RIGHT")

    row.message = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.message:SetPoint("LEFT", row.number, "RIGHT", 2, 0)
    row.message:SetPoint("RIGHT", row.count, "LEFT", -8, 0)
    row.message:SetJustifyH("LEFT")

    return row
end

createListRow = function(parent, height)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(height)

    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row)
    hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hover:SetBlendMode("ADD")
    hover:SetAlpha(0.35)

    local selected = row:CreateTexture(nil, "BACKGROUND")
    selected:SetAllPoints(row)
    selected:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    selected:SetAlpha(0.55)
    selected:Hide()
    row.selectedTexture = selected

    return row
end

setRowSelected = function(row, selected)
    if selected then
        row.selectedTexture:Show()
    else
        row.selectedTexture:Hide()
    end
end

buildAddonEntries = function(summaries, allRecords)
    local entries = {
        {
            addon = nil,
            label = "All Addons",
            unique = #allRecords,
            occurrences = totalOccurrences(allRecords),
        },
    }

    for _, summary in ipairs(summaries) do
        entries[#entries + 1] = {
            addon = summary.addon,
            label = summary.addon,
            unique = summary.unique,
            occurrences = summary.occurrences,
        }
    end

    return entries
end

findSelectedRecord = function(records)
    if state.selectedRecordID then
        for _, record in ipairs(records) do
            if record.id == state.selectedRecordID then
                return record
            end
        end
    end

    return records[1]
end

setPageText = function(label, offset, pageSize, total)
    if total == 0 then
        label:SetText("0 / 0")
        return
    end

    label:SetText(string.format(
        "%d–%d of %d",
        math.min(total, offset + 1),
        math.min(total, offset + pageSize),
        total
    ))
end

printStats = function()
    local summaries = catcher:GetAddonSummaries()
    local records = catcher:GetRecords()
    chat(string.format(
        "%d unique error(s), %d total occurrence(s), recording %s, handler %s.",
        #records,
        totalOccurrences(records),
        catcher:IsEnabled() and "ON" or "OFF",
        catcher:GetHandlerStatus()
    ))

    local limit = math.min(#summaries, 20)
    for index = 1, limit do
        local summary = summaries[index]
        chat(string.format(
            "%s: %d unique / %d occurrence(s).",
            summary.addon,
            summary.unique,
            summary.occurrences
        ))
    end

    if #summaries > limit then
        chat(string.format(
            "...and %d more addon group(s). Open /uerrors for the full view.",
            #summaries - limit
        ))
    end
end

resolveAddonName = function(name)
    local wanted = trim(name):lower()
    if wanted == "" then
        return nil
    end

    for _, summary in ipairs(catcher:GetAddonSummaries()) do
        if summary.addon:lower() == wanted then
            return summary.addon
        end
    end

    return nil
end

totalOccurrences = function(records)
    local total = 0
    for _, record in ipairs(records) do
        total = total + (record.count or 1)
    end
    return total
end

firstLine = function(text)
    return tostring(text or ""):match("([^\r\n]+)") or ""
end

shorten = function(text, length)
    text = tostring(text or "")
    if #text <= length then
        return text
    end
    return text:sub(1, math.max(1, length - 3)) .. "..."
end

trim = function(text)
    return tostring(text or ""):match("^%s*(.-)%s*$")
end

chat = function(message)
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0Utilistrasz Errors:|r " .. tostring(message))
    end
end

if type(SlashCmdList) == "table" then
    SLASH_UTILISTRASZERRORS1 = "/uerrors"
    SLASH_UTILISTRASZERRORS2 = "/uerror"
    SlashCmdList.UTILISTRASZERRORS = handleSlash
end
