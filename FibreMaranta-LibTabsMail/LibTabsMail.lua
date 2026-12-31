local addonName = ...

local MAJOR = "LibTabsMail-1.0"
local MINOR = 13

local lib = _G[MAJOR]
if type(lib) ~= "table" then
    lib = {}
    _G[MAJOR] = lib
end
_G.LibTabsMail = lib

if type(lib.minor) == "number" and lib.minor >= MINOR then
    return
end

lib.major = MAJOR
lib.minor = MINOR
lib.nativeTabID = "__BLIZZARD"
lib.tabs = lib.tabs or {}

-- Match Blizzard's CharacterFrame tab cue. Audio must never block navigation.
local function playTabSound()
    if type(PlaySound) ~= "function" then return end
    local kit = type(SOUNDKIT) == "table" and SOUNDKIT.IG_CHARACTER_INFO_TAB
    pcall(PlaySound, type(kit) == "number" and kit or 841)
end

local TEXT_TAB_WIDTH = 112
local TEXT_TAB_HEIGHT = 27
local TEXT_TAB_GAP = 3
local TEXT_TAB_TOP_OFFSET = -72

-- Both editions use compact side tabs when their artwork is available.
-- Keep the interface query for callers, not as a presentation gate.
local FOREVER_INTERFACE = 16001
local FOREVER_TAB_WIDTH = 43
local FOREVER_TAB_HEIGHT = 55
local FOREVER_TAB_GAP = 2
local FOREVER_TAB_TOP_OFFSET = -30

-- Consumer failures must reach the client error handler, but a consumer
-- cannot leave the Blizzard mailbox with neither its native pane nor its
-- custom page visible. No background retry or draft mutation is required.
local function reportConsumerError(stage, errorText)
    if type(geterrorhandler) ~= "function" then return end
    local ok, handler = pcall(geterrorhandler)
    if ok and type(handler) == "function" then
        pcall(handler, "LibTabsMail " .. stage .. ": " .. tostring(errorText))
    end
end

local function invokeConsumer(stage, callback, ...)
    if type(callback) ~= "function" then return true end
    local ok, err = pcall(callback, ...)
    if not ok then reportConsumerError(stage, err) end
    return ok
end

local function sortTabs(left, right)
    local leftOrder = type(left.order) == "number" and left.order or 100
    local rightOrder = type(right.order) == "number" and right.order or 100
    if leftOrder == rightOrder then return left.id < right.id end
    return leftOrder < rightOrder
end

local function clearTabHover(button)
    if button.HoverTexture then button.HoverTexture:Hide() end
    if GameTooltip and type(GameTooltip.IsOwned) == "function"
        and GameTooltip:IsOwned(button) and type(GameTooltip.Hide) == "function" then
        GameTooltip:Hide()
    end
end

local function hideTabButton(button)
    clearTabHover(button)
    button:Hide()
end

local function showTabButton(button)
    if type(button.IsShown) ~= "function" or not button:IsShown() then
        button:Show()
    end
end

local function setSelected(button, selected)
    selected = selected == true
    button.libTabsMailSelected = selected

    if button.libTabsMailForeverStyle then
        if selected and button.HoverTexture then button.HoverTexture:Hide() end
        if button.SelectedTexture and type(button.SelectedTexture.SetShown) == "function" then
            button.SelectedTexture:SetShown(selected)
        elseif button.SelectedTexture then
            if selected then button.SelectedTexture:Show() else button.SelectedTexture:Hide() end
        end
        return
    end

    if selected and type(button.LockHighlight) == "function" then
        button:LockHighlight()
    elseif not selected and type(button.UnlockHighlight) == "function" then
        button:UnlockHighlight()
    end
end

local function getInterfaceVersion()
    if type(GetBuildInfo) ~= "function" then return nil end
    local ok, value = pcall(function() return select(4, GetBuildInfo()) end)
    if not ok then return nil end
    return tonumber(value)
end

function lib:UsesForeverSideTabs()
    return getInterfaceVersion() == FOREVER_INTERFACE
end

local function setTextureAtlas(texture, atlas)
    if C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
        if not ok or not info then return false end
    end
    if texture and type(texture.SetAtlas) == "function" then
        local ok, applied = pcall(texture.SetAtlas, texture, atlas, true)
        return ok and applied ~= false
    end
    return false
end

local function applyTabIcon(button, specification)
    local icon = button and button.Icon
    if not icon then return false end

    if specification.iconUnit and type(SetPortraitTexture) == "function" then
        local ok, applied = pcall(SetPortraitTexture, icon, specification.iconUnit)
        if ok and applied ~= false then return true end
    end
    if type(specification.icon) == "string" and type(icon.SetTexture) == "function" then
        local ok, applied = pcall(icon.SetTexture, icon, specification.icon)
        if ok and applied ~= false then return true end
    end
    return false
end

function lib:GetSelectedTab()
    return self.host and self.host.selectedID or self.nativeTabID
end

function lib:GetRegisteredTabs()
    local rows = {}
    for id, specification in pairs(self.tabs) do
        rows[#rows + 1] = {
            id = id,
            label = specification.label,
            order = specification.order,
            icon = specification.icon,
            iconUnit = specification.iconUnit,
            tooltip = specification.tooltip,
        }
    end
    table.sort(rows, sortTabs)
    return rows
end

function lib:IsMailOpen()
    return MailFrame and type(MailFrame.IsShown) == "function" and MailFrame:IsShown()
end

local function getMailTitle(mailFrame)
    if not mailFrame or type(mailFrame.GetTitleText) ~= "function" then return nil end
    local ok, title = pcall(mailFrame.GetTitleText, mailFrame)
    if not ok or not title or type(title.GetText) ~= "function" then return nil end
    local textOK, text = pcall(title.GetText, title)
    if textOK and type(text) == "string" then return text end
end

local function setMailTitle(mailFrame, title)
    if mailFrame and type(mailFrame.SetTitle) == "function"
        and type(title) == "string" and title ~= "" then
        pcall(mailFrame.SetTitle, mailFrame, title)
    end
end

local function deselectNativeMailTab(button)
    if not button then return end
    if type(PanelTemplates_DeselectTab) == "function" then
        local ok = pcall(PanelTemplates_DeselectTab, button)
        if ok then return end
    end
    if type(button.UnlockHighlight) == "function" then button:UnlockHighlight() end
end

function lib:ApplyCustomChrome(host, specification)
    if not host or not specification then return end
    local mailFrame = host.mailFrame
    if not host.nativeChrome then
        host.nativeChrome = {
            selectedTab = mailFrame and mailFrame.selectedTab or nil,
            title = getMailTitle(mailFrame),
        }
    end

    deselectNativeMailTab(MailFrameTab1)
    deselectNativeMailTab(MailFrameTab2)
    if mailFrame then mailFrame.selectedTab = nil end
    setMailTitle(mailFrame, specification.title or specification.label)
end

function lib:RestoreNativeChrome(host)
    if not host or not host.nativeChrome then return end
    local chrome = host.nativeChrome
    host.nativeChrome = nil
    local mailFrame = host.mailFrame

    if chrome.selectedTab and mailFrame then
        if type(PanelTemplates_SetTab) == "function" then
            pcall(PanelTemplates_SetTab, mailFrame, chrome.selectedTab)
        else
            mailFrame.selectedTab = chrome.selectedTab
        end
    end
    if chrome.title then setMailTitle(mailFrame, chrome.title) end
end

function lib:ForgetCustomChrome(host)
    if host then host.nativeChrome = nil end
end

function lib:CreateIconTabButton(host, tabID, specification)
    -- Icon-only controls must never be anonymous. Use the readable text
    -- presentation if the consumer supplies no icon or artwork fails.
    if not specification.icon and not specification.iconUnit then return nil end
    local button = CreateFrame("Button", nil, host.mailFrame)
    if type(button.CreateTexture) ~= "function" then
        button:Hide()
        return nil
    end
    button.libTabsMailForeverStyle = true -- legacy flag also used for Retail icon tabs
    button.libTabsMailLabel = specification.label
    button.libTabsMailTooltip = specification.tooltip
    button:SetSize(FOREVER_TAB_WIDTH, FOREVER_TAB_HEIGHT)
    button:SetFrameLevel(host.mailFrame:GetFrameLevel() + 12)

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("CENTER")
    if not setTextureAtlas(background, "common-sidetab") then
        button:Hide()
        return nil
    end
    button.Background = background

    local selected = button:CreateTexture(nil, "OVERLAY")
    selected:SetPoint("CENTER")
    if not setTextureAtlas(selected, "common-sidetab-selected") then
        button:Hide()
        return nil
    end
    selected:Hide()
    button.SelectedTexture = selected

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("CENTER", -2, 0)
    button.Icon = icon
    if not applyTabIcon(button, specification) then
        button:Hide()
        return nil
    end

    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetPoint("CENTER")
    if setTextureAtlas(hover, "common-sidetab-selected") then
        if type(hover.SetAlpha) == "function" then hover:SetAlpha(0.35) end
        hover:Hide()
        button.HoverTexture = hover
    end

    button:SetScript("OnEnter", function(self)
        if self.HoverTexture and not self.libTabsMailSelected then self.HoverTexture:Show() end
        if GameTooltip and type(GameTooltip.SetOwner) == "function" and type(GameTooltip.SetText) == "function" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.libTabsMailTooltip or self.libTabsMailLabel)
            if type(GameTooltip.Show) == "function" then GameTooltip:Show() end
        end
    end)
    button:SetScript("OnLeave", clearTabHover)
    button:SetScript("OnHide", clearTabHover)
    return button
end

-- Retain the historical helper name for callers of the versioned library.
lib.CreateForeverTabButton = lib.CreateIconTabButton

function lib:CreateTabButton(host, tabID, specification)
    local button = host.buttons[tabID]
    if button then
        button.libTabsMailLabel = specification.label
        button.libTabsMailTooltip = specification.tooltip
        if not button.libTabsMailForeverStyle then
            button:SetText(specification.label)
            showTabButton(button)
            return button
        end
        if applyTabIcon(button, specification) then
            showTabButton(button)
            return button
        end
        -- A previously valid portrait may become unavailable. Retire the
        -- icon button and retain a readable, reusable text control instead.
        hideTabButton(button)
        button = nil
    else
        button = self:CreateIconTabButton(host, tabID, specification)
    end
    if not button then
        button = CreateFrame("Button", nil, host.mailFrame, "UIPanelButtonTemplate")
        button:SetSize(TEXT_TAB_WIDTH, TEXT_TAB_HEIGHT)
        button:SetText(specification.label)
        button:SetFrameLevel(host.mailFrame:GetFrameLevel() + 12)
    end

    button.libTabsMailLabel = specification.label
    button.libTabsMailTooltip = specification.tooltip
    button:SetScript("OnClick", function(self)
        if lib.host == host and host.buttons[tabID] == self then
            if lib:SelectTab(tabID) then playTabSound() end
        end
    end)
    host.buttons[tabID] = button
    return button
end

function lib:LayoutButtons(host)
    local previous
    for _, button in ipairs(host.orderedButtons) do
        button:ClearAllPoints()
        if previous then
            local gap = previous.libTabsMailForeverStyle and button.libTabsMailForeverStyle
                and FOREVER_TAB_GAP or TEXT_TAB_GAP
            button:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
        else
            local topOffset = button.libTabsMailForeverStyle and FOREVER_TAB_TOP_OFFSET or TEXT_TAB_TOP_OFFSET
            button:SetPoint("TOPLEFT", host.mailFrame, "TOPRIGHT", -4, topOffset)
        end
        previous = button
    end
end

function lib:RebuildTabs()
    local host = self.host
    if not host then return end

    -- Keep registered buttons visible during ordinary rebuilds.
    for id, button in pairs(host.buttons) do
        if not self.tabs[id] then hideTabButton(button) end
    end
    host.orderedButtons = {}

    for _, tab in ipairs(self:GetRegisteredTabs()) do
        local button = self:CreateTabButton(host, tab.id, tab)
        host.orderedButtons[#host.orderedButtons + 1] = button
    end

    if host.selectedID ~= self.nativeTabID and not self.tabs[host.selectedID] then
        self:ReturnToRememberedNative("tab-removed")
    end

    for id, button in pairs(host.buttons) do
        setSelected(button, id == host.selectedID)
    end
    self:LayoutButtons(host)
end

function lib:GetOrCreateView(tabID)
    local host = self.host
    if not host then return nil end
    local view = host.views[tabID]
    if view then return view end

    local specification = self.tabs[tabID]
    if not specification then return nil end

    if type(specification.build) == "function" then
        view = CreateFrame("Frame", nil, host.overlay)
        view:SetAllPoints(host.overlay)
        if not invokeConsumer("build " .. tabID, specification.build,
            view, host.mailFrame) then
            view:Hide()
            return nil
        end
    else
        if type(specification.create) == "function" then
            local ok, created = pcall(specification.create, host.overlay, host.mailFrame)
            if not ok then
                reportConsumerError("create " .. tabID, created)
                return nil
            end
            view = created
        end
        if not view then view = CreateFrame("Frame", nil, host.overlay) end
        view:SetAllPoints(host.overlay)
    end
    view:Hide()
    host.views[tabID] = view
    return view
end

function lib:HideNativeMailFrames()
    if InboxFrame and type(InboxFrame.Hide) == "function" then InboxFrame:Hide() end
    if SendMailFrame and type(SendMailFrame.Hide) == "function" then SendMailFrame:Hide() end
    if OpenMailFrame and type(OpenMailFrame.Hide) == "function" then OpenMailFrame:Hide() end
    if type(SetSendMailShowing) == "function" then
        pcall(SetSendMailShowing, false)
    end
end

function lib:SelectNative(reason, nativeAlreadyUpdated)
    local host = self.host
    if not host then return false end
    local previousID = host.selectedID

    if previousID and previousID ~= self.nativeTabID then
        local specification = self.tabs[previousID]
        local view = host.views[previousID]
        if view then view:Hide() end
        if specification and type(specification.onHide) == "function" then
            invokeConsumer("onHide " .. previousID,
                specification.onHide, view, host.mailFrame, reason or "native")
        end
    end

    host.selectedID = self.nativeTabID
    host.overlay:Hide()
    for _, button in pairs(host.buttons) do
        setSelected(button, false)
        if reason == "mail-closed" then clearTabHover(button) end
    end
    if nativeAlreadyUpdated then
        self:ForgetCustomChrome(host)
    else
        self:RestoreNativeChrome(host)
    end
    return true
end

-- Removing a visible consumer is a handoff, not just an overlay hide.
-- Restore the remembered native page without replaying a native click.
function lib:ReturnToRememberedNative(reason)
    local host = self.host
    local chrome = host and host.nativeChrome
    local tabID = chrome and chrome.selectedTab == 2 and 2 or 1
    local title = chrome and chrome.title
    self:SelectNative(reason)
    if not self:IsMailOpen() then return false end
    return self:RestoreNativePane(tabID, title)
end

function lib:RecoverFailedConsumer(host)
    -- Keep the player's last native Inbox/Send choice, including a Send draft.
    -- ShowNativeTab itself performs the verified Blizzard handoff and a
    -- conservative native-pane fallback when a native Click is a no-op.
    local remembered = host and host.nativeChrome and host.nativeChrome.selectedTab
    local nativeTab = remembered == 2 and 2 or 1
    if not self:ShowNativeTab(nativeTab) then
        self:SelectNative("consumer-failed")
        return false
    end
    return true
end

function lib:SelectTab(tabID)
    -- A consumer must not change native mail panes or create an overlay while
    -- the mailbox is closed. Only the player/native UI opens MailFrame.
    if not self:IsMailOpen() then return false end
    if not self.host then self:AttachMailFrame(MailFrame) end
    local host = self.host
    local specification = self.tabs[tabID]
    if not host or not specification then return false end

    local previousID = host.selectedID
    if previousID == tabID then
        -- Selection state can outlive visibility across Blizzard mailbox
        -- lifecycle transitions. Reselecting must restore the whole custom
        -- surface, not merely refresh a potentially hidden view.
        return self:RefreshTab(tabID, "reselected") == true
    end

    if previousID and previousID ~= self.nativeTabID then
        local previousSpec = self.tabs[previousID]
        local previousView = host.views[previousID]
        if previousView then previousView:Hide() end
        if previousSpec and type(previousSpec.onHide) == "function" then
            invokeConsumer("onHide " .. previousID,
                previousSpec.onHide, previousView, host.mailFrame, "switched")
        end
    end

    self:HideNativeMailFrames()
    self:ApplyCustomChrome(host, specification)
    host.selectedID = tabID
    host.overlay:Show()

    local view = self:GetOrCreateView(tabID)
    if not view then
        self:RecoverFailedConsumer(host)
        return false
    end
    view:Show()

    for id, button in pairs(host.buttons) do
        setSelected(button, id == tabID)
    end

    if not invokeConsumer("onShow " .. tabID,
        specification.onShow, view, host.mailFrame)
        or not invokeConsumer("refresh " .. tabID,
            specification.refresh, view, host.mailFrame, "selected") then
        self:RecoverFailedConsumer(host)
        return false
    end
    return true
end

function lib:RefreshTab(tabID, reason)
    if not self:IsMailOpen() then return false end
    local host = self.host
    if not host or host.selectedID ~= tabID then return false end
    local specification = self.tabs[tabID]
    if not specification then return false end

    -- Native MailFrame events (notably an asynchronous MAIL_SEND_SUCCESS)
    -- can finish after the player has already switched back to a custom tab.
    -- A consumer refresh is therefore also a finite visibility reconciliation:
    -- re-hide native mail panes and restore the selected custom root before
    -- asking the consumer to redraw. This is event-driven, never polling.
    self:HideNativeMailFrames()
    self:ApplyCustomChrome(host, specification)
    host.overlay:Show()

    local view = self:GetOrCreateView(tabID)
    if not view then
        self:RecoverFailedConsumer(host)
        return false
    end
    view:Show()

    for id, button in pairs(host.buttons) do
        setSelected(button, id == tabID)
    end

    if not invokeConsumer("refresh " .. tabID, specification.refresh,
        view, host.mailFrame, reason or "consumer") then
        self:RecoverFailedConsumer(host)
        return false
    end
    return true
end

local function getNativePane(tabID)
    if tabID == 1 then return InboxFrame end
    if tabID == 2 then return SendMailFrame end
end

local function nativePaneIsShown(tabID)
    local pane = getNativePane(tabID)
    if not pane or type(pane.IsShown) ~= "function" then return false end
    local ok, shown = pcall(pane.IsShown, pane)
    return ok and shown == true
end

-- Last-resort handoff updates only pane visibility and presentation.
-- Never clear, send or recreate a draft.
function lib:RestoreNativePane(tabID, title)
    if not self:IsMailOpen() or (tabID ~= 1 and tabID ~= 2) then return false end
    local pane = getNativePane(tabID)
    if not pane or type(pane.Show) ~= "function" then return false end
    local other = getNativePane(tabID == 1 and 2 or 1)
    if other and type(other.Hide) == "function" then other:Hide() end
    if OpenMailFrame and type(OpenMailFrame.Hide) == "function" then OpenMailFrame:Hide() end
    pane:Show()
    if not nativePaneIsShown(tabID) then return false end
    if type(PanelTemplates_SetTab) == "function" then
        pcall(PanelTemplates_SetTab, MailFrame, tabID)
    else
        MailFrame.selectedTab = tabID
    end
    setMailTitle(MailFrame, title or (tabID == 1 and _G.INBOX or _G.SENDMAIL))
    if type(SetSendMailShowing) == "function" then
        pcall(SetSendMailShowing, tabID == 2)
    end
    return true
end

function lib:ShowNativeTab(tabID)
    tabID = tonumber(tabID)
    if tabID ~= 1 and tabID ~= 2 then return false end
    if not self:IsMailOpen() then return false end
    if not self.host then self:AttachMailFrame(MailFrame) end

    -- Leaving a custom page must not *preselect* the old Blizzard tab.
    -- Forever can ignore a click on an already-selected Send tab, even when
    -- LibTabsMail has hidden its native Send pane. Restore selection through
    -- the native click itself, not PanelTemplates_SetTab beforehand.
    local host = self.host
    local wasCustom = host and host.selectedID ~= self.nativeTabID
    local chrome = host and host.nativeChrome
    local rememberedTitle = chrome and chrome.selectedTab == tabID and chrome.title or nil
    self:SelectNative("native-tab", true)

    if nativePaneIsShown(tabID) then
        if wasCustom then return self:RestoreNativePane(tabID, rememberedTitle) end
        return true
    end

    local button = _G["MailFrameTab" .. tostring(tabID)]
    if button and type(button.Click) == "function" then
        pcall(button.Click, button)
        if nativePaneIsShown(tabID) then return true end
    end

    if type(MailFrameTab_OnClick) == "function" then
        if button then
            pcall(MailFrameTab_OnClick, button, tabID)
            if nativePaneIsShown(tabID) then return true end
        end
        pcall(MailFrameTab_OnClick, nil, tabID)
        if nativePaneIsShown(tabID) then return true end
    end

    -- A no-throw native click is not proof that it displayed anything.
    return self:RestoreNativePane(tabID, rememberedTitle)
end

function lib:HookNativeTabs(host)
    if not host then return end
    host.hookedNativeTabs = host.hookedNativeTabs or setmetatable({}, { __mode = "k" })
    local function hook(button, tabID)
        if not button or type(button.HookScript) ~= "function"
            or host.hookedNativeTabs[button] then return end
        button:HookScript("OnClick", function()
            if lib.host ~= host or host.selectedID == lib.nativeTabID then return end
            -- A native click can silently do nothing on derivative clients.
            -- If the desired pane is still hidden, restore it directly rather
            -- than dismissing the custom overlay into a black mailbox.
            local chrome = host.nativeChrome
            local title = chrome and chrome.selectedTab == tabID and chrome.title or nil
            lib:SelectNative("native-click", true)
            if not nativePaneIsShown(tabID) or host.mailFrame.selectedTab ~= tabID then
                lib:RestoreNativePane(tabID, title)
            end
        end)
        host.hookedNativeTabs[button] = true
    end
    -- Independently discover either tab, including when the first is absent.
    hook(MailFrameTab1, 1)
    hook(MailFrameTab2, 2)
end

function lib:AttachMailFrame(mailFrame)
    if not mailFrame or type(CreateFrame) ~= "function" then return nil end
    if self.host and self.host.mailFrame == mailFrame then
        self:HookNativeTabs(self.host)
        self:RebuildTabs()
        return self.host
    end

    local host = {
        mailFrame = mailFrame,
        selectedID = self.nativeTabID,
        buttons = {},
        orderedButtons = {},
        views = {},
    }

    local overlay = CreateFrame("Frame", nil, mailFrame)
    overlay:SetPoint("TOPLEFT", mailFrame, "TOPLEFT", 18, -68)
    overlay:SetPoint("BOTTOMRIGHT", mailFrame, "BOTTOMRIGHT", -18, 52)
    overlay:SetFrameLevel(mailFrame:GetFrameLevel() + 8)
    overlay:EnableMouse(true)
    overlay:Hide()
    host.surface = overlay
    host.overlay = overlay

    self.host = host
    self:HookNativeTabs(host)

    if type(mailFrame.HookScript) == "function" then
        mailFrame:HookScript("OnShow", function()
            lib:RebuildTabs()
        end)
        mailFrame:HookScript("OnHide", function()
            lib:SelectNative("mail-closed")
        end)
    end

    self:RebuildTabs()
    return host
end

function lib:RegisterTab(tabID, specification)
    assert(type(tabID) == "string" and tabID ~= "", "tab ID is required")
    assert(self.tabs[tabID] == nil, "tab ID is already registered: " .. tabID)
    assert(type(specification) == "table", "tab specification is required")
    assert(type(specification.label) == "string" and specification.label ~= "", "tab label is required")
    assert(type(specification.build) == "function" or type(specification.create) == "function",
        "tab build or create callback is required")
    if specification.icon ~= nil then
        assert(
            type(specification.icon) == "string" and specification.icon ~= "",
            "tab icon must be a non-empty texture path"
        )
    end
    if specification.iconUnit ~= nil then
        assert(
            type(specification.iconUnit) == "string" and specification.iconUnit ~= "",
            "tab iconUnit must be a non-empty unit token"
        )
    end
    if specification.tooltip ~= nil then
        assert(type(specification.tooltip) == "string" and specification.tooltip ~= "", "tab tooltip must be non-empty")
    end

    specification.id = tabID
    self.tabs[tabID] = specification
    if MailFrame then self:AttachMailFrame(MailFrame) end
    self:RebuildTabs()
end

function lib:UnregisterTab(tabID)
    local specification = self.tabs[tabID]
    if not specification then return end

    local host = self.host
    if host and host.selectedID == tabID then
        self:ReturnToRememberedNative("unregistered")
    end
    if host then
        local view = host.views[tabID]
        if view then
            view:Hide()
            host.views[tabID] = nil
        end
        local button = host.buttons[tabID]
        if button then hideTabButton(button) end
        host.buttons[tabID] = nil
    end

    self.tabs[tabID] = nil
    self:RebuildTabs()
end

local events = CreateFrame("Frame")
events:RegisterEvent("MAIL_SHOW")
events:RegisterEvent("MAIL_CLOSED")
events:SetScript("OnEvent", function(_, event)
    if event == "MAIL_SHOW" then
        lib:AttachMailFrame(MailFrame)
    elseif event == "MAIL_CLOSED" and lib.host then
        lib:SelectNative("mail-closed")
    end
end)
lib.events = events

if MailFrame then lib:AttachMailFrame(MailFrame) end
