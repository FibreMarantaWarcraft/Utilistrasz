local _, addon = ...
local log = addon.updateLog
local button
local hooked = {}
local pending

-- Blizzard changes the available micro buttons between editions.
local microButtons = {
    "CharacterMicroButton", "PlayerSpellsMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "QuestLogMicroButton",
    "GuildMicroButton", "LFDMicroButton", "CollectionsMicroButton",
    "EJMicroButton", "HousingMicroButton", "MainMenuMicroButton", "HelpMicroButton",
    "SocialsMicroButton", "ProfessionMicroButton", "StoreMicroButton",
}

local function schedulePosition()
    if pending then return end
    pending = true
    local function position()
        pending = nil
        log:PositionButton()
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0, position)
    else
        position()
    end
end

function log:PositionButton()
    if InCombatLockdown and InCombatLockdown() then
        self.positionDeferred = true
        return
    end
    self.positionDeferred = nil

    local left, right, minX, maxX
    for _, name in ipairs(microButtons) do
        local candidate = _G[name]
        if candidate and type(candidate.GetLeft) == "function" then
            if not hooked[candidate] and type(candidate.HookScript) == "function" then
                hooked[candidate] = true
                candidate:HookScript("OnShow", schedulePosition)
                candidate:HookScript("OnHide", schedulePosition)
            end
            local x1, x2 = candidate:GetLeft(), candidate:GetRight()
            if candidate:IsShown() and x1 and x2 then
                if not minX or x1 < minX then left, minX = candidate, x1 end
                if not maxX or x2 > maxX then right, maxX = candidate, x2 end
            end
        end
    end

    local side = self:GetSettings().buttonSide == "RIGHT" and "RIGHT" or "LEFT"
    local anchor = side == "RIGHT" and right or left
    if not anchor then
        if button then button:Hide() end
        return
    end

    if not button then
        button = CreateFrame("Button", "UtilistraszUpdateLogMicroButton", UIParent)
        button:SetSize(24, 30)
        button:RegisterForClicks("LeftButtonUp")
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetTexture("Interface\\Icons\\INV_Misc_Note_05")
        icon:SetSize(19, 19)
        icon:SetPoint("CENTER")
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        highlight:SetBlendMode("ADD")
        highlight:SetAllPoints(button)
        button:SetScript("OnClick", function()
            log:ShowWindow(log:GetList(false))
        end)
        button:SetScript("OnEnter", function(owner)
            if not GameTooltip then return end
            GameTooltip:SetOwner(owner, "ANCHOR_TOP")
            GameTooltip:SetText("Utilistrasz - What's New")
            GameTooltip:AddLine("Open addon updates", 1, 1, 1)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end

    button:ClearAllPoints()
    if side == "RIGHT" then
        button:SetPoint("LEFT", right, "RIGHT", 2, 0)
    else
        button:SetPoint("RIGHT", left, "LEFT", -2, 0)
    end
    button:Show()
end
