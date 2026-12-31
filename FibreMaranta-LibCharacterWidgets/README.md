# FibreMaranta LibMailPreparation Forever

FibreMaranta-LibCharacterWidgets gives addon authors reusable controls for building panels that look and feel like WoW’s character window.

# Features

- Section headings, dividers and text labels
- Action buttons and clickable text links
- Selectable rows with highlighted selections
- Search boxes and text matching
- Scrollable lists and page navigation
- Support for Retail and Forever

# Example Usage

```lua
local widgets = assert(_G["LibCharacterWidgets-1.0"])
local panel = CreateFrame("Frame", nil, UIParent)
panel:SetSize(300, 112)
panel:SetPoint("CENTER")
panel:Hide()

local bg = panel:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0.05, 0.04, 0.03, 0.95)

widgets.CreateSectionHeader(panel, 276, 12, -12,
    "Character information")
local label = widgets.CreateText(panel, 276, 24, 12, -38, "")

widgets.CreateActionButton(panel, 90, 24, 12, -74,
    "Close", function() panel:Hide() end)

SLASH_MYDETAILS1 = "/mydetails"
SlashCmdList.MYDETAILS = function()
    local name = UnitName("player")
    local class = UnitClass("player")
    label:SetText(name .. " - " .. class)
    panel:Show()
end
```

## Feedback

Please see https://github.com/FibreMarantaWarcraft/Utilistrasz/blob/main/README.md#feedback