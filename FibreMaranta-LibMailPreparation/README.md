# FibreMaranta LibMailPreparation Forever

FibreMaranta-LibMailPreparation helps addons prepare outgoing mail without overwriting existing drafts or attaching the wrong items. It never sends mail automatically.

# Features

- Checks for draft text, attachments, money and cash on delivery (COD)
- Detects the client’s attachment limit
- Checks each item’s bag slot, link and stack size
- Rejects duplicate slots, changed stacks and items that can’t be mailed
- Supports player-initiated draft preparation

# Example Usage

```lua
local Mail = _G["FibreMaranta-LibMailPreparation-1.0"]

SLASH_MYMAILCHECK1 = "/mymailcheck"
SlashCmdList.MYMAILCHECK = function()
    if not SendMailFrame or not SendMailFrame:IsVisible() then
        print("Open the Send Mail tab first.")
        return
    end

    print("Attachment limit:", Mail.AttachmentLimit(_G))

    if Mail.HasExistingDraft(_G, nil, true) then
        print("Draft in use or unable to confirm it's empty.")
    else
        print("The draft is empty.")
    end
end

prepareButton:SetScript("OnClick", function()
    onPrepareClick(adapter, recipient, scope, rows)
end)

local Mail = _G["FibreMaranta-LibMailPreparation-1.0"]

local function onPrepareClick(adapter, recipient, scope, rows)
    local result = Mail.Prepare(adapter, {
        playerRequested = true,
        recipient = recipient,
        subject = "Crafting materials",
        scope = scope,
        rows = rows,
    })

    if result.status == "prepared" then
        print("Stacks attached:", result.attached)
        print("Review the draft before sending.")
        return
    end

    print("Preparation stopped:", result.status)
    if result.review then print("Check the draft.") end
    if result.cursorUncertain then print("Check your cursor.") end
end
```

## Feedback

Please see https://github.com/FibreMarantaWarcraft/Utilistrasz/blob/main/README.md#feedback