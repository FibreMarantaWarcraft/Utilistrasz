local _, namespace = ...
local roles = assert(namespace.roles, "Character Roles model must load first")

local TAB_ID = "UTILISTRASZ_CHARACTERS"
local TAB_ICON = "Interface\\Icons\\INV_Misc_GroupLooking"

function roles:GetProfessionsTabLibrary()
    return _G["LibTabsProfessions-1.0"] or _G.LibTabsProfessions
end

function roles:InstallProfessionsIntegration()
    if self.professionsTabRegistered then return true end
    local lib = self:GetProfessionsTabLibrary()
    if not lib or type(lib.RegisterTab) ~= "function" then return false end

    lib:RegisterTab(TAB_ID, {
        label = "Character Management",
        order = 20,
        icon = TAB_ICON,
        tooltip = "Character Management",
        description = "Account characters, professions, crafting roles and bank destinations.",
        build = function(view, professionsFrame)
            self:BuildCharacterSheetView(view, professionsFrame)
            view.utilistraszManagerHost = "professions"
        end,
        onShow = function(view)
            -- The manager reuses one navigation model. Keep only one embedded
            -- copy selected at a time so two Blizzard windows cannot point the
            -- shared navigation state at different roots.
            local characterLib = self:GetCharacterTabLibrary()
            if characterLib and type(characterLib.GetSelectedTab) == "function"
                and characterLib:GetSelectedTab() == TAB_ID
                and type(characterLib.SelectNative) == "function" then
                characterLib:SelectNative("professions-manager")
            end
            self.characterSheetView = view
            self.characterSheetActive = true
            self:ShowCharacterSheetPage("assignments")
        end,
        onHide = function(view)
            if self.characterSheetView == view then
                self.characterSheetActive = false
            end
        end,
        refresh = function(view)
            self.characterSheetView = view
            self:RefreshCharacterSheetView()
        end,
    })

    self.professionsTabRegistered = true
    return true
end

function roles:ShowProfessionsManager()
    if not self.professionsTabRegistered and not self:InstallProfessionsIntegration() then
        return false
    end
    local lib = self:GetProfessionsTabLibrary()
    if not lib or type(lib.SelectTab) ~= "function" then return false end
    return lib:SelectTab(TAB_ID)
end

function roles:HideProfessionsManager()
    local lib = self:GetProfessionsTabLibrary()
    if lib and type(lib.GetSelectedTab) == "function" and lib:GetSelectedTab() == TAB_ID
        and type(lib.SelectNative) == "function" then
        lib:SelectNative("character-manager")
    end
end
