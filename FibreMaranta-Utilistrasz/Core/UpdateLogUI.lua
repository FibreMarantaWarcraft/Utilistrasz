local _, addon = ...
local log = addon.updateLog
local window

local function label(parent, font, x, y, width)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, y)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    return text
end

local function panel(parent, layer, x, y, w, h, r, g, b, alpha)
    local fill = parent:CreateTexture(nil, layer)
    fill:SetPoint("TOPLEFT", x, y)
    fill:SetSize(w, h)
    fill:SetColorTexture(r, g, b, alpha)
    return fill
end

local function version(item)
    local current = item.entries[1].version
    if item.previous then return item.previous .. "  >  " .. current end
    if item.installKind == "installed" then return "Newly detected: " .. current end
    return current
end

-- Only metadata-only notices from the scanner belong in the version list.
-- Never infer a lack of notes by matching a third-party author's prose.
local function pagesFor(items)
    local notes, versions = {}, {}
    for _, item in ipairs(items) do
        if item.installKind and #item.entries == 1 and #item.entries[1].changes == 1 then
            versions[#versions + 1] = item
        else
            notes[#notes + 1] = item
        end
    end
    local pages = { { title = "Overview" } }
    if #versions > 0 and #notes > 0 then pages[2] = { title = "Version changes (" .. #versions .. ")", versions = versions } end
    for _, item in ipairs(notes) do pages[#pages + 1] = { title = item.title, item = item } end
    return pages, notes, versions
end

local function renderPage(page, notes, versions)
    local lines = {}
    local function add(value) lines[#lines + 1] = value end
    local function heading(value) add("|cffffd079" .. value .. "|r") end
    local function ledger()
        for _, row in ipairs(versions) do
            heading(row.title)
            add(version(row))
            add("")
        end
    end
    if page.item then
        local item = page.item
        for i, entry in ipairs(item.entries) do
            if i > 1 then add("") end
            heading(i == 1 and version(item) or entry.version)
            add("")
            local start = i == 1 and item.installKind and 2 or 1
            for n = start, #entry.changes do add("- " .. entry.changes[n]) end
        end
    elseif page.versions then
        add("Only version information was available for these addons.")
        add("")
        ledger()
    else
        if #notes + #versions == 0 then add("No updates to show.") end
        for _, row in ipairs(notes) do
            heading(row.title .. "|r   |cffd0beb0" .. version(row))
            add(row.entries[1].changes[row.installKind and 2 or 1] or "")
            add("")
        end
        if #versions > 0 then
            if #notes == 0 then
                heading("Version changes (" .. #versions .. ")")
                add("")
                ledger()
            else
                heading("Version changes (" .. #versions .. ")")
                add("Select Version changes to see updates without release notes.")
            end
        end
    end
    return table.concat(lines, "\n")
end

local function makeWindow()
    local frame = CreateFrame("Frame", "UtilistraszUpdateLogWindow", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(700, 460)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.TitleText:SetText("Utilistrasz - What's New")
    frame:Hide()
    tinsert(UISpecialFrames, "UtilistraszUpdateLogWindow")

    local tabs = CreateFrame("ScrollFrame", "UtilistraszUpdateLogTabs", frame, "UIPanelScrollFrameTemplate")
    tabs:SetPoint("TOPLEFT", 16, -77)
    tabs:SetSize(202, 332)
    local tabContent = CreateFrame("Frame", nil, tabs)
    tabContent:SetSize(202, 1)
    tabs:SetScrollChild(tabContent)

    local heading = label(frame, "GameFontNormalLarge", 264, -41, 390)
    heading:SetHeight(24)
    heading:SetWordWrap(false)
    panel(frame, "ARTWORK", 260, -68, 414, 1, 0.75, 0.54, 0.23, 0.9)
    panel(frame, "ARTWORK", 16, -416, 668, 1, 0.57, 0.40, 0.19, 0.75)
    local footer = label(frame, "GameFontHighlightSmall", 20, -430, 540)
    local body = CreateFrame("ScrollFrame", "UtilistraszUpdateLogBody", frame, "UIPanelScrollFrameTemplate")
    body:SetPoint("TOPLEFT", 260, -77)
    body:SetSize(398, 332)
    local bodyContent = CreateFrame("Frame", nil, body)
    bodyContent:SetSize(394, 1)
    body:SetScrollChild(bodyContent)
    local text = label(bodyContent, "GameFontHighlight", 5, -4, 383)
    text:SetWordWrap(true)
    text:SetNonSpaceWrap(true)
    text:SetSpacing(3)

    local done = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    done:SetSize(100, 24)
    done:SetPoint("BOTTOMRIGHT", -16, 12)
    done:SetText("Close")
    done:SetScript("OnClick", function() frame:Hide() end)

    local buttons = {}
    local function selectTab(index)
        if not frame.items or frame.selected == index then return end
        local page = frame.pages[index]
        if not page then return end
        frame.selected = index
        heading:SetText(page.title)
        text:SetText(renderPage(page, frame.notes, frame.versions))
        bodyContent:SetHeight(math.max(1, text:GetStringHeight() + 16))
        body:SetVerticalScroll(0)
        for i, button in ipairs(buttons) do
            if i == index then
                button.fill:SetColorTexture(0.34, 0.22, 0.07, 1)
                button.caption:SetTextColor(1, 0.85, 0.43)
                button.edge:Show()
            else
                button.fill:SetColorTexture(0.11, 0.08, 0.055, 0.95)
                button.caption:SetTextColor(0.94, 0.86, 0.71)
                button.edge:Hide()
            end
        end
    end

    local function makeRow(index)
        local first = index == 1
        local row = CreateFrame("Button", nil, first and frame or tabContent)
        row:SetSize(202, 29)
        row:SetPoint("TOPLEFT", first and 16 or 0, first and -37 or -(index - 2) * 33)
        row.fill = panel(row, "BACKGROUND", 0, 0, 202, 29, 0.11, 0.08, 0.055, 1)
        row.edge = panel(row, "BORDER", 0, 0, 3, 29, 1, 0.76, 0.25, 1)
        panel(row, "HIGHLIGHT", 0, 0, 202, 29, 1, 0.8, 0.4, 0.14)
        row.caption = label(row, "GameFontHighlightSmall", 11, -8, 184)
        row.caption:SetHeight(16)
        row.caption:SetWordWrap(false)
        row:SetScript("OnClick", function() selectTab(index) end)
        row:SetScript("OnEnter", function(self)
            local page = frame.pages and frame.pages[index]
            if not page or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(page.title)
            if page.item then GameTooltip:AddLine(version(page.item), 1, 0.88, 0.6, true) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self)
            if GameTooltip and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        return row
    end

    function frame:Display(items)
        self.items, self.selected = items, nil
        self.pages, self.notes, self.versions = pagesFor(items)
        for index, page in ipairs(self.pages) do
            if not buttons[index] then buttons[index] = makeRow(index) end
            buttons[index].caption:SetText(page.title)
            buttons[index]:Show()
        end
        for index = #self.pages + 1, #buttons do buttons[index]:Hide() end
        footer:SetText(#items .. (#items == 1 and " addon" or " addons") .. "    /    Closing marks these updates as read.")
        tabContent:SetHeight(math.max(1, (#self.pages - 1) * 33 - 4))
        tabs:SetVerticalScroll(0)
        selectTab(1)
        self:Show()
    end

    frame:SetScript("OnHide", function()
        if GameTooltip then
            local owner = GameTooltip:GetOwner()
            for _, row in ipairs(buttons) do
                if row == owner then GameTooltip:Hide(); break end
            end
        end
        if frame.items then
            log:Acknowledge(frame.items)
            frame.items, frame.pages, frame.notes, frame.versions = nil, nil, nil, nil
        end
        if log.noticeWhileOpen then
            log.noticeWhileOpen = nil
            log:QueueNotice()
        end
    end)
    return frame
end

function log:IsWindowOpen()
    return window ~= nil and window:IsShown()
end

function log:ShowWindow(items)
    if not window then window = makeWindow() end
    window:Display(items)
end
