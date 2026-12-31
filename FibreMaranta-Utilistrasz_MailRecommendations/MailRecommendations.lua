local addonName, module = ...
local mailPreparation = assert(_G["FibreMaranta-LibMailPreparation-1.0"], "Mail Preparation library must load first")

local MAX_RECOMMENDATIONS = 8
local GENERIC_BAG_FAMILY = 0
local CONTAINER_CLASS_ID = 1

local function readable(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then return false end
    end
    return true
end

local function cleanName(name)
    if not readable(name) or type(name) ~= "string" then return nil end
    name = name:match("^%s*(.-)%s*$")
    if name == "" or #name > 100 or name:find("[%c|]") then return nil end
    return name
end

local function sameName(left, right)
    left, right = cleanName(left), cleanName(right)
    return left and right and string.lower(left) == string.lower(right) or false
end

local function bagMaxIndex()
    local value = Constants and Constants.InventoryConstants
        and Constants.InventoryConstants.NumBagSlots
    if type(value) == "number" and value >= 0 then return math.floor(value) end
    if type(NUM_BAG_SLOTS) == "number" and NUM_BAG_SLOTS >= 0 then return math.floor(NUM_BAG_SLOTS) end
    return 4
end

local function containerSlots(bag)
    local getter = C_Container and C_Container.GetContainerNumSlots
    if type(getter) ~= "function" then getter = GetContainerNumSlots end
    if type(getter) ~= "function" then return 0 end
    local ok, count = pcall(getter, bag)
    if ok and readable(count) and type(count) == "number" and count >= 0 then
        return math.floor(count)
    end
    return 0
end

local function containerItem(bag, slot)
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and readable(info) and type(info) == "table"
            and readable(info.itemID) and type(info.itemID) == "number" then
            return {
                itemID = info.itemID,
                count = readable(info.stackCount) and type(info.stackCount) == "number" and info.stackCount or nil,
                unlocked = readable(info.isLocked) and info.isLocked == false,
                unbound = readable(info.isBound) and info.isBound == false,
                link = readable(info.hyperlink) and type(info.hyperlink) == "string" and info.hyperlink or nil,
                icon = readable(info.iconFileID) and info.iconFileID or nil,
            }
        end
    elseif type(GetContainerItemInfo) == "function" then
        local ok, icon, count, locked, _, _, link, _, _, itemID, bound =
            pcall(GetContainerItemInfo, bag, slot)
        if ok and readable(itemID) and type(itemID) == "number" then
            return {
                itemID = itemID,
                count = readable(count) and type(count) == "number" and count or nil,
                unlocked = readable(locked) and locked == false,
                unbound = readable(bound) and bound == false,
                link = readable(link) and type(link) == "string" and link or nil,
                icon = readable(icon) and icon or nil,
            }
        end
    end
end

local function instantInfo(item)
    local getter = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if type(getter) ~= "function" then return nil end
    local ok, itemID, itemType, itemSubType, equipLoc, icon, classID, subClassID =
        pcall(getter, item)
    if not ok or not readable(itemID) then return nil end
    return {
        itemID = itemID,
        itemType = readable(itemType) and itemType or nil,
        itemSubType = readable(itemSubType) and itemSubType or nil,
        equipLoc = readable(equipLoc) and equipLoc or nil,
        icon = readable(icon) and icon or nil,
        classID = readable(classID) and classID or nil,
        subClassID = readable(subClassID) and subClassID or nil,
    }
end

local function itemFamily(item)
    local getter = C_Item and C_Item.GetItemFamily or GetItemFamily
    if type(getter) ~= "function" then return nil end
    local ok, family = pcall(getter, item)
    if ok and readable(family) and type(family) == "number" then return family end
end

local function itemName(itemID, link)
    local getter = C_Item and C_Item.GetItemInfo or GetItemInfo
    if type(getter) == "function" then
        local ok, name = pcall(getter, itemID)
        if ok and readable(name) and type(name) == "string" and name ~= "" then return name end
    end
    if type(link) == "string" then
        local name = link:match("%[([^%]]+)%]")
        if name then return name end
    end
    return "Bag " .. tostring(itemID)
end

local feature = {
    maxRecommendations = MAX_RECOMMENDATIONS,
    status = nil,
}
module.feature = feature

function feature:GetCharacterManager()
    local manager = Utilistrasz and Utilistrasz.characterRoles
    if type(manager) == "table"
        and type(manager.GetMailRecipients) == "function"
        and type(manager.IsKnownMailRecipient) == "function"
        and type(manager.IsMailContextCurrent) == "function"
        and type(manager.GetKnownBagCapacity) == "function" then
        return manager
    end
end

function feature:GetLocalMailName()
    local manager = self:GetCharacterManager()
    if manager and type(manager.GetLocalMailName) == "function" then
        local ok, value = pcall(manager.GetLocalMailName, manager)
        if ok then return cleanName(value) end
    end

    local name, realm
    if type(UnitFullName) == "function" then
        local ok, first, second = pcall(UnitFullName, "player")
        if ok and readable(first) and type(first) == "string" then
            name = first
            if readable(second) and type(second) == "string" and second ~= "" then realm = second end
        end
    end
    name = cleanName(name)
    if not name then return nil end
    if realm and not name:find("-", 1, true) then return cleanName(name .. "-" .. realm) end
    return name
end

function feature:IsGenericBagItem(itemID)
    local info = instantInfo(itemID)
    if not info or info.equipLoc ~= "INVTYPE_BAG" then return false end
    local containerClass = Enum and Enum.ItemClass and Enum.ItemClass.Container or CONTAINER_CLASS_ID
    if info.classID ~= nil and info.classID ~= containerClass then return false end
    return itemFamily(itemID) == GENERIC_BAG_FAMILY, info
end

-- The exact variant and a single, explicitly unbound/unlocked bag must be
-- observed. Missing evidence is not permission to attach.
local function safeSpare(item)
    return item and item.unbound and item.unlocked and item.count == 1
        and type(item.link) == "string" and #item.link <= 2048
        and tonumber(item.link:match("|Hitem:(%d+):[^|]*|h") or item.link:match("|Hitem:(%d+)|h")) == item.itemID
end

function feature:GetCurrentSpareBags()
    local manager = self:GetCharacterManager()
    local rows = {}
    if not manager then return rows end

    for bag = 0, bagMaxIndex() do
        for slot = 1, containerSlots(bag) do
            local item = containerItem(bag, slot)
            if safeSpare(item) then
                local generic, info = self:IsGenericBagItem(item.itemID)
                if generic then
                    rows[#rows + 1] = {
                        bag = bag,
                        slot = slot,
                        itemID = item.itemID,
                        link = item.link,
                        count = item.count,
                        icon = item.icon or (info and info.icon),
                        name = itemName(item.itemID, item.link),
                        capacity = manager:GetKnownBagCapacity(item.itemID),
                    }
                end
            end
        end
    end

    table.sort(rows, function(left, right)
        local lc, rc = left.capacity or -1, right.capacity or -1
        if lc ~= rc then return lc > rc end
        if left.itemID ~= right.itemID then return left.itemID < right.itemID end
        if left.bag ~= right.bag then return left.bag < right.bag end
        return left.slot < right.slot
    end)
    return rows
end

local function targetNeeds(character)
    local needs = {}
    for _, bag in ipairs(character.bags or {}) do
        if not bag.isBackpack and type(bag.bagID) == "number" and bag.bagID >= 1 and bag.bagID <= 4 then
            if type(bag.slots) ~= "number" or bag.slots <= 0 then
                needs[#needs + 1] = {
                    kind = "empty",
                    bagID = bag.bagID,
                    slots = 0,
                    family = bag.family,
                }
            elseif bag.family == GENERIC_BAG_FAMILY then
                needs[#needs + 1] = {
                    kind = "upgrade",
                    bagID = bag.bagID,
                    slots = bag.slots,
                    family = bag.family,
                }
            end
        end
    end
    return needs
end

function feature:BuildRecommendations()
    local manager = self:GetCharacterManager()
    if not manager then
        self.status = "Enable Character Management to build recommendations."
        return {}
    end

    if not manager:IsMailContextCurrent() then
        self.status = "Mail ruleset is unavailable; no recipients can be verified."
        return {}
    end
    local spareBags = self:GetCurrentSpareBags()
    if #spareBags == 0 then
        self.status = "No spare generic bags were found in your carried inventory."
        return {}
    end

    local localName = self:GetLocalMailName()
    local opportunities = {}
    for _, character in ipairs(manager:GetMailRecipients()) do
        if not sameName(character.mailName, localName) and type(character.bags) == "table" and #character.bags > 0 then
            for _, need in ipairs(targetNeeds(character)) do
                for _, spare in ipairs(spareBags) do
                    if need.kind == "empty" then
                        opportunities[#opportunities + 1] = {
                            score = 200000 + (spare.capacity or 0),
                            character = character,
                            need = need,
                            spare = spare,
                        }
                    elseif spare.capacity and spare.capacity > need.slots then
                        local gain = spare.capacity - need.slots
                        opportunities[#opportunities + 1] = {
                            score = 100000 + gain * 100 + spare.capacity,
                            character = character,
                            need = need,
                            spare = spare,
                            gain = gain,
                        }
                    end
                end
            end
        end
    end

    table.sort(opportunities, function(left, right)
        if left.score ~= right.score then return left.score > right.score end
        local ll, rl = left.character.lastSeen or 0, right.character.lastSeen or 0
        if ll ~= rl then return ll > rl end
        if left.character.mailName ~= right.character.mailName then
            return string.lower(left.character.mailName) < string.lower(right.character.mailName)
        end
        if left.need.bagID ~= right.need.bagID then return left.need.bagID < right.need.bagID end
        if left.spare.bag ~= right.spare.bag then return left.spare.bag < right.spare.bag end
        return left.spare.slot < right.spare.slot
    end)

    local recommendations, usedSpare, usedCharacter = {}, {}, {}
    for _, opportunity in ipairs(opportunities) do
        local spareKey = tostring(opportunity.spare.bag) .. ":" .. tostring(opportunity.spare.slot)
        local characterKey = string.lower(opportunity.character.mailName)
        if not usedSpare[spareKey] and not usedCharacter[characterKey] then
            local need, spare = opportunity.need, opportunity.spare
            local reason
            if need.kind == "empty" then
                reason = "Empty bag slot"
                if spare.capacity then reason = reason .. " • " .. tostring(spare.capacity) .. "-slot bag" end
            else
                reason = string.format("%d -> %d slots (+%d)", need.slots, spare.capacity, opportunity.gain)
            end
            recommendations[#recommendations + 1] = {
                recipient = opportunity.character.mailName,
                mailScope = manager.mailScope,
                character = opportunity.character,
                targetBagID = need.bagID,
                targetSlots = need.slots,
                kind = need.kind,
                sourceBag = spare.bag,
                sourceSlot = spare.slot,
                itemID = spare.itemID,
                itemLink = spare.link,
                itemCount = spare.count,
                itemName = spare.name,
                icon = spare.icon,
                capacity = spare.capacity,
                reason = reason,
            }
            usedSpare[spareKey] = true
            usedCharacter[characterKey] = true
            if #recommendations >= MAX_RECOMMENDATIONS then break end
        end
    end

    if #recommendations > 0 then
        self.status = string.format("%d bag recommendation%s from last-seen character data.",
            #recommendations, #recommendations == 1 and "" or "s")
    else
        self.status = "No safe bag upgrades match the character snapshots currently known."
    end
    return recommendations
end

function feature:IsMailboxOpen()
    return MailFrame and type(MailFrame.IsShown) == "function" and MailFrame:IsShown()
end

function feature:HasExistingDraft()
    return mailPreparation.HasExistingDraft(_G)
end

function feature:ShowSendMail()
    local tabs = _G.LibTabsMail
    if tabs and type(tabs.ShowNativeTab) == "function" then
        local ok, shown = pcall(tabs.ShowNativeTab, tabs, 2)
        if ok and shown and SendMailFrame and type(SendMailFrame.IsShown) == "function" then
            local paneOK, visible = pcall(SendMailFrame.IsShown, SendMailFrame)
            return paneOK and readable(visible) and visible == true
        end
    end
    return false
end

function feature:PickupBagItem(bag, slot)
    local pickup = C_Container and C_Container.PickupContainerItem or PickupContainerItem
    if type(pickup) ~= "function" then return false end
    return pcall(pickup, bag, slot)
end

local function cursorIs(expected)
    if type(CursorHasItem) ~= "function" then return false end
    local ok, busy = pcall(CursorHasItem)
    if not ok or not readable(busy) or busy ~= expected then return false end
    if not expected and type(GetCursorInfo) == "function" then
        local infoOK, kind = pcall(GetCursorInfo)
        if not infoOK or not readable(kind) or kind ~= nil then return false end
    end
    return true
end

local function editEquals(edit, value)
    if not edit or type(edit.GetText) ~= "function" then return false end
    local ok, text = pcall(edit.GetText, edit)
    return ok and readable(text) and text == value
end

function feature:PrepareRecommendation(recommendation)
    if type(recommendation) ~= "table" then return false, "Choose a recommendation first." end
    local function eligible()
        local manager = self:GetCharacterManager()
        return manager and manager:IsMailContextCurrent()
            and recommendation.mailScope == manager.mailScope
            and manager:IsKnownMailRecipient(recommendation.recipient)
            and not sameName(recommendation.recipient, self:GetLocalMailName())
    end
    local function exactBag()
        local item = containerItem(recommendation.sourceBag, recommendation.sourceSlot)
        return safeSpare(item) and item.itemID == recommendation.itemID
            and item.link == recommendation.itemLink and item.count == recommendation.itemCount
            and self:IsGenericBagItem(item.itemID)
    end
    if not eligible() then return false, "Recipient eligibility changed or is unavailable." end
    if not self:IsMailboxOpen() then return false, "Open a mailbox first." end
    if self:HasExistingDraft() then
        return false, "Send Mail already contains a draft. Send or clear it before preparing a recommendation."
    end
    if not exactBag() then
        self:RefreshIfVisible("bag-moved")
        return false, "That exact spare bag moved or is no longer verified. Recommendations were refreshed."
    end
    if not cursorIs(false) then return false, "Clear the cursor before preparing recommendation mail." end
    if type(ClickSendMailItemButton) ~= "function" or type(HasSendMailItem) ~= "function" then
        return false, "This client does not expose verifiable mail attachment slots."
    end
    if not SendMailNameEditBox or not SendMailSubjectEditBox
        or type(SendMailNameEditBox.SetText) ~= "function"
        or type(SendMailSubjectEditBox.SetText) ~= "function" then
        return false, "The client mail fields are unavailable."
    end
    self.awaitingSuccessfulSend = nil
    if not self:ShowSendMail() then return false, "The client's Send Mail pane is unavailable." end
    if not eligible() or not self:IsMailboxOpen() or self:HasExistingDraft()
        or not cursorIs(false) or not exactBag() then
        return false, "Mail or inventory changed during the native handoff. Review it manually."
    end
    local header = {recipient = recommendation.recipient, subject = "Bag upgrade"}
    local ok = pcall(SendMailNameEditBox.SetText, SendMailNameEditBox, header.recipient)
    if not ok or not editEquals(SendMailNameEditBox, header.recipient)
        or mailPreparation.HasExistingDraft(_G, {recipient = header.recipient, subject = ""}) then
        return false, "Recipient could not be verified. Review the native draft manually."
    end
    ok = pcall(SendMailSubjectEditBox.SetText, SendMailSubjectEditBox, header.subject)
    if not ok or not editEquals(SendMailSubjectEditBox, header.subject)
        or not editEquals(SendMailNameEditBox, header.recipient)
        or mailPreparation.HasExistingDraft(_G, header) or not eligible()
        or not self:IsMailboxOpen() or not SendMailFrame:IsShown()
        or not cursorIs(false) or not exactBag() then
        return false, "Preparation stopped after writing the header. Review the native draft manually."
    end
    if not self:PickupBagItem(recommendation.sourceBag, recommendation.sourceSlot) or not cursorIs(true) then
        return false, "Pickup was not confirmed. Review the native draft and cursor manually."
    end
    -- Never return an uncertain cursor payload to a possibly reused bag slot.
    if not eligible() or not self:IsMailboxOpen() or not SendMailFrame:IsShown()
        or not editEquals(SendMailNameEditBox, header.recipient)
        or not editEquals(SendMailSubjectEditBox, header.subject)
        or mailPreparation.HasExistingDraft(_G, header) then
        return false, "Mail changed after pickup. Review the native draft and cursor manually."
    end
    ok = pcall(ClickSendMailItemButton, 1)
    local verifyOK, attached = pcall(HasSendMailItem, 1)
    if not ok or not cursorIs(false) or not verifyOK or not readable(attached) or attached ~= true then
        return false, "Attachment was not confirmed. Review the native draft and cursor manually."
    end
    self.status = "Bag attached for " .. recommendation.recipient .. ". Review the draft and click Blizzard's Send."
    self.awaitingSuccessfulSend = true
    return true
end
function feature:RefreshIfVisible(reason)
    local tabs = _G.LibTabsMail
    if tabs and type(tabs.RefreshTab) == "function" then
        pcall(tabs.RefreshTab, tabs, "utilistrasz.recommendations", reason or "consumer")
    end
end

function feature:RefreshAfterMailSendSuccess()
    local generation = self.mailboxGeneration
    local preparedHere = self.awaitingSuccessfulSend == true
    self.awaitingSuccessfulSend = nil
    self.status = nil

    local function refresh()
        if generation ~= self.mailboxGeneration or not self:IsMailboxOpen() then return end
        local tabs = _G.LibTabsMail
        if preparedHere and tabs and type(tabs.GetSelectedTab) == "function"
            and type(tabs.SelectTab) == "function" then
            local selectedOK, selected = pcall(tabs.GetSelectedTab, tabs)
            local nativeTab = MailFrame and MailFrame.selectedTab
            -- Some Forever clients leave the native Send *tab* selected but
            -- hide its pane during the success reset (the reported black UI).
            -- Check Blizzard's selected tab first, then use pane visibility
            -- only as a fallback when selectedTab is unavailable.
            local stillOnSend = nativeTab == 2
                or (nativeTab ~= 1 and SendMailFrame
                    and type(SendMailFrame.IsShown) == "function"
                    and SendMailFrame:IsShown())
            -- Return only when the prepared mail was actually sent, Blizzard
            -- cleared the draft, and the player has not chosen Inbox/another tab.
            -- If a new draft exists, leave it visible and untouched.
            if selectedOK and selected == tabs.nativeTabID and stillOnSend
                and not self:HasExistingDraft() then
                local ok, restored = pcall(tabs.SelectTab, tabs, "utilistrasz.recommendations")
                if ok and restored then return end
            end
        end
        -- Also repair a page the player manually reselected before this event.
        self:RefreshIfVisible("mail_send_success")
    end

    if C_Timer and type(C_Timer.After) == "function" then
        -- Defer once until Blizzard's MAIL_SEND_SUCCESS handlers finish.
        C_Timer.After(0, refresh)
    else
        refresh()
    end
end

function feature:Enable()
    self:RegisterMailTab()
    local events = CreateFrame("Frame")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("MAIL_SHOW")
    events:RegisterEvent("MAIL_SEND_SUCCESS")
    events:RegisterEvent("MAIL_FAILED")
    events:RegisterEvent("MAIL_CLOSED")
    events:SetScript("OnEvent", function(_, event)
        if event == "MAIL_SHOW" then
            self.mailboxGeneration = (self.mailboxGeneration or 0) + 1
            self.awaitingSuccessfulSend = nil
            self:RegisterMailTab()
        elseif event == "MAIL_SEND_SUCCESS" then
            self:RefreshAfterMailSendSuccess()
            return
        elseif event == "MAIL_FAILED" or event == "MAIL_CLOSED" then
            self.mailboxGeneration = (self.mailboxGeneration or 0) + 1
            self.awaitingSuccessfulSend = nil
            return
        end
        self:RefreshIfVisible(string.lower(event))
    end)
    self.events = events
end

Utilistrasz:RegisterModule(addonName, feature)
