local addonName, addon = ...

addon.name = addonName
addon.modules = addon.modules or {}
_G.Utilistrasz = addon

local pendingModules = {}
local coreLoaded = false
local events = CreateFrame("Frame")

function addon:InitialiseSavedVariables()
    if type(UtilistraszDB) ~= "table" then
        UtilistraszDB = {}
    end

    -- The cancelled Delve pull feature no longer uses saved button positions.
    UtilistraszDB.delvePull = nil

    if self.errorCatcher and type(self.errorCatcher.InitialiseSavedVariables) == "function" then
        self.errorCatcher:InitialiseSavedVariables()
    end
end

function addon:RegisterModule(moduleAddonName, module)
    assert(type(moduleAddonName) == "string" and moduleAddonName ~= "", "module addon name is required")
    assert(type(module) == "table" and type(module.Enable) == "function", "module must provide Enable()")

    self.modules[moduleAddonName] = module
    pendingModules[moduleAddonName] = module
    events:RegisterEvent("ADDON_LOADED")
end

local function enableModule(moduleAddonName)
    local module = pendingModules[moduleAddonName]
    if not module then
        return
    end

    pendingModules[moduleAddonName] = nil
    module:Enable()
    if addon.playerLoggedIn and addon.updateLog then
        addon.updateLog:QueueNotice()
    end
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(frame, event, loadedAddon)
    if event == "ADDON_LOADED" then
        if loadedAddon == addonName then
            addon:InitialiseSavedVariables()
            coreLoaded = true
        elseif coreLoaded then
            enableModule(loadedAddon)
        end

        if coreLoaded and next(pendingModules) == nil then
            frame:UnregisterEvent("ADDON_LOADED")
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD" or event == "UI_SCALE_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        if addon.updateLog and (event ~= "PLAYER_REGEN_ENABLED" or addon.updateLog.positionDeferred) then
            addon.updateLog:PositionButton()
        end
        return
    end

    if event == "PLAYER_LOGIN" then
        addon.playerLoggedIn = true
        addon:RegisterSettingsCategory()

        if addon.errorCatcher then
            if type(addon.errorCatcher.TryIntegrateWithBugGrabber) == "function" then
                addon.errorCatcher:TryIntegrateWithBugGrabber()
            end

            if type(addon.errorCatcher.RegisterSettings) == "function" then
                addon.errorCatcher:RegisterSettings()
            end

            if type(addon.errorCatcher.InitialiseMinimapButton) == "function" then
                addon.errorCatcher:InitialiseMinimapButton()
            end
        end

        if addon.updateLog then
            if type(addon.updateLog.ScanOtherAddons) == "function" then
                addon.updateLog:ScanOtherAddons()
            end
            if type(addon.updateLog.StartWindowCapture) == "function" then
                addon.updateLog:StartWindowCapture()
            end
            addon.updateLog:RegisterSettings()
            addon.updateLog:PositionButton()
            addon.updateLog:QueueNotice()
            frame:RegisterEvent("PLAYER_ENTERING_WORLD")
            frame:RegisterEvent("UI_SCALE_CHANGED")
            frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        end

        frame:UnregisterEvent("PLAYER_LOGIN")
    end
end)
