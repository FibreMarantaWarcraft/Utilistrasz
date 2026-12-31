local _, addon = ...
local catcher = addon.errorCatcher
if not catcher then
    return
end

local button
local BUTTON_RADIUS = 80

local updateDragPosition
local updateButtonPosition
local showTooltip
local hideTooltip
local atan2

function catcher:InitialiseMinimapButton()
    if button then
        self:RefreshMinimapButton()
        return button
    end

    if not Minimap or type(CreateFrame) ~= "function" then
        return nil
    end

    button = CreateFrame("Button", "UtilistraszErrorCatcherMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_05")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", -11, 11)

    local badge = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge:SetPoint("TOPRIGHT", button, "TOPRIGHT", 5, 5)
    badge:SetJustifyH("RIGHT")
    badge:SetTextColor(1, 0.25, 0.25)
    badge:SetShadowColor(0, 0, 0, 1)
    badge:SetShadowOffset(1, -1)
    badge:Hide()
    button.badge = badge

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints(button)

    button:SetScript("OnClick", function()
        catcher:ToggleWindow()
    end)

    button:SetScript("OnDragStart", function(owner)
        owner:SetScript("OnUpdate", updateDragPosition)
    end)

    button:SetScript("OnDragStop", function(owner)
        owner:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnEnter", showTooltip)
    button:SetScript("OnLeave", hideTooltip)

    updateButtonPosition()
    self:RefreshMinimapButton()
    return button
end

function catcher:SetMinimapButtonShown(shown)
    local db = self:GetDatabase()
    db.showMinimapButton = shown ~= false

    if db.showMinimapButton and not button then
        self:InitialiseMinimapButton()
        return
    end

    self:RefreshMinimapButton()
end

function catcher:RefreshMinimapButton()
    if not button then
        return
    end

    local uniqueCount = #self:GetRecords()
    if button.badge then
        if uniqueCount > 0 then
            button.badge:SetText(uniqueCount > 99 and "99+" or tostring(uniqueCount))
            button.badge:Show()
        else
            button.badge:Hide()
        end
    end

    if self:GetDatabase().showMinimapButton == false then
        button:Hide()
    else
        updateButtonPosition()
        button:Show()
    end

    if GameTooltip
        and type(GameTooltip.IsOwned) == "function"
        and GameTooltip:IsOwned(button) then
        showTooltip(button)
    end
end

updateDragPosition = function()
    if not button or not Minimap or type(GetCursorPosition) ~= "function" then
        return
    end

    local centerX, centerY = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()

    if type(centerX) ~= "number"
        or type(centerY) ~= "number"
        or type(scale) ~= "number"
        or scale <= 0
        or type(cursorX) ~= "number"
        or type(cursorY) ~= "number" then
        return
    end

    cursorX = cursorX / scale
    cursorY = cursorY / scale

    local angle = math.deg(atan2(cursorY - centerY, cursorX - centerX))
    catcher:GetDatabase().minimapAngle = angle
    updateButtonPosition()
end

updateButtonPosition = function()
    if not button or not Minimap then
        return
    end

    local angle = math.rad(catcher:GetDatabase().minimapAngle or 225)
    button:ClearAllPoints()
    button:SetPoint(
        "CENTER",
        Minimap,
        "CENTER",
        math.cos(angle) * BUTTON_RADIUS,
        math.sin(angle) * BUTTON_RADIUS
    )
end

showTooltip = function(owner)
    if not GameTooltip then
        return
    end

    local records = catcher:GetRecords()
    local occurrences = 0
    for _, record in ipairs(records) do
        occurrences = occurrences + (record.count or 1)
    end

    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText("Utilistrasz Error Catcher", 1, 0.82, 0)
    GameTooltip:AddLine(
        string.format("%d unique / %d occurrences", #records, occurrences),
        1,
        1,
        1
    )
    GameTooltip:AddLine(
        string.format(
            "Recording: %s   Handler: %s",
            catcher:IsEnabled() and "ON" or "OFF",
            catcher:GetHandlerStatus()
        ),
        0.72,
        0.82,
        1
    )
    GameTooltip:AddLine("Left-click to open or close the error viewer.", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Drag to move this button around the minimap.", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

hideTooltip = function()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

atan2 = function(y, x)
    if type(math.atan2) == "function" then
        return math.atan2(y, x)
    end

    if x > 0 then
        return math.atan(y / x)
    end
    if x < 0 and y >= 0 then
        return math.atan(y / x) + math.pi
    end
    if x < 0 and y < 0 then
        return math.atan(y / x) - math.pi
    end
    if x == 0 and y > 0 then
        return math.pi / 2
    end
    if x == 0 and y < 0 then
        return -math.pi / 2
    end

    return 0
end
