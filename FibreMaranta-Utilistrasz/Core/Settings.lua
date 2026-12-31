local _, addon = ...

local rootCategory
local rootCategoryRegistered = false
local featureCategories = {}

local function registerAddonSetting(settingsCategory, variable, variableKey, variableTable, name, defaultValue, onChanged)
    local setting = Settings.RegisterAddOnSetting(
        settingsCategory,
        variable,
        variableKey,
        variableTable,
        type(defaultValue),
        name,
        defaultValue
    )

    if onChanged then
        setting:SetValueChangedCallback(function(_, value)
            onChanged(value)
        end)
    end

    return setting
end

function addon:GetSettingsCategory()
    if not rootCategory then
        rootCategory = Settings.RegisterVerticalLayoutCategory(self.name)
    end

    return rootCategory
end

function addon:RegisterFeatureSettingsCategory(key, name)
    local existing = featureCategories[key]
    if existing then
        return existing
    end

    local category = Settings.RegisterVerticalLayoutSubcategory(self:GetSettingsCategory(), name)
    featureCategories[key] = category

    if self.playerLoggedIn then
        self:RegisterSettingsCategory()
    end

    return category
end

function addon:RegisterBooleanSetting(settingsCategory, variable, variableKey, variableTable, name, defaultValue, tooltip, onChanged)
    local setting = registerAddonSetting(
        settingsCategory,
        variable,
        variableKey,
        variableTable,
        name,
        defaultValue,
        onChanged
    )

    Settings.CreateCheckbox(settingsCategory, setting, tooltip)
    return setting
end

function addon:RegisterSliderSetting(settingsCategory, variable, variableKey, variableTable, name, defaultValue, minimum, maximum, step, tooltip, onChanged)
    local setting = registerAddonSetting(
        settingsCategory,
        variable,
        variableKey,
        variableTable,
        name,
        defaultValue,
        onChanged
    )

    local options = Settings.CreateSliderOptions(minimum, maximum, step)
    Settings.CreateSlider(settingsCategory, setting, options, tooltip)
    return setting
end

function addon:RegisterColorSetting(settingsCategory, variable, variableKey, variableTable, name, defaultValue, tooltip, onChanged)
    local setting = registerAddonSetting(
        settingsCategory,
        variable,
        variableKey,
        variableTable,
        name,
        defaultValue,
        onChanged
    )

    Settings.CreateColorSwatch(settingsCategory, setting, tooltip)
    return setting
end

function addon:RegisterDropdownSetting(settingsCategory, variable, variableKey, variableTable, name, defaultValue, options, tooltip, onChanged)
    local setting = registerAddonSetting(
        settingsCategory,
        variable,
        variableKey,
        variableTable,
        name,
        defaultValue,
        onChanged
    )

    local function getOptions()
        local container = Settings.CreateControlTextContainer()

        for _, option in ipairs(options) do
            container:Add(option.value, option.label, option.tooltip)
        end

        return container:GetData()
    end

    Settings.CreateDropdown(settingsCategory, setting, getOptions, tooltip)
    return setting
end

function addon:RegisterSettingsCategory()
    if rootCategoryRegistered then
        return
    end

    -- The shared core also runs on its own (notably in WoW Forever).
    -- Creating the root category only from feature settings left it absent
    -- from Options > AddOns when no companion requested a settings page.
    Settings.RegisterAddOnCategory(self:GetSettingsCategory())
    rootCategoryRegistered = true
end
