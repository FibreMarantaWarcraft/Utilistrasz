# FibreMaranta LibTabsMail Forever

FibreMaranta-LibTabsMail lets addons add custom tabs to the right side of WoW’s mailbox window.

# Features
- Compact icon tabs with hover tooltips
- Automatic spacing for tabs from multiple addons
- Standard WoW tab sounds
- Returns you to the last Inbox or Send Mail tab you used

# Example Usage

```toc
## Interface: 16001
## Title: My Postcard
## Dependencies: FibreMaranta-LibTabsMail

MyPostcard.lua
```

```lua
local addonName = ...
local tabID = addonName .. ".Postcard"

LibTabsMail:RegisterTab(tabID, {
    label = "Postcard",
    tooltip = "My Postcard",
    icon = "Interface\\Icons\\INV_Letter_15",

    build = function(view)
        local text = view:CreateFontString(
            nil, "OVERLAY", "GameFontNormalLarge"
        )
        text:SetPoint("CENTER")
        view.greeting = text
    end,

    refresh = function(view)
        local name = UnitName("player") or "traveller"
        view.greeting:SetText("Dear " .. name .. ",")
    end,
})
```

## Feedback

Please see https://github.com/FibreMarantaWarcraft/Utilistrasz/blob/main/README.md#feedback