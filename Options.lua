-- RuneHero options, built on the Retail Settings API.

local addonName, RH = ...

RH.settings = {}

local function Register(category, key, varType, label)
    local variable = "RuneHero_" .. key
    local setting = Settings.RegisterAddOnSetting(
        category, variable, key, RH.db, varType, label, RH.DEFAULTS[key])

    if setting.SetValueChangedCallback then
        setting:SetValueChangedCallback(function() RH.Apply(key) end)
    else
        Settings.SetOnValueChangedCallback(variable, function() RH.Apply(key) end)
    end

    RH.settings[key] = setting
    return setting
end

local function Checkbox(category, key, label, tooltip)
    local s = Register(category, key, Settings.VarType.Boolean, label)
    Settings.CreateCheckbox(category, s, tooltip)
end

local function Slider(category, key, label, minV, maxV, step, tooltip, formatter)
    local s = Register(category, key, Settings.VarType.Number, label)
    local opts = Settings.CreateSliderOptions(minV, maxV, step)
    opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter)
    Settings.CreateSlider(category, s, opts, tooltip)
end

local function Dropdown(category, key, label, getOptions, tooltip)
    local s = Register(category, key, Settings.VarType.String, label)
    Settings.CreateDropdown(category, s, getOptions, tooltip)
end

local function Whole(v)
    return tostring(math.floor(v + 0.5))
end

local function BladeOptions()
    local container = Settings.CreateControlTextContainer()
    for _, b in ipairs(RH.BLADES) do
        container:Add(b.key, b.label)
    end
    return container:GetData()
end

local function VisibilityOptions()
    local container = Settings.CreateControlTextContainer()
    for _, v in ipairs(RH.VISIBILITY) do
        container:Add(v.key, v.label)
    end
    return container:GetData()
end

local function SoundOptions()
    local container = Settings.CreateControlTextContainer()
    for _, s in ipairs(RH.SOUNDS) do
        if RH.ValidSound(s.key) then
            container:Add(s.key, s.label)
        end
    end
    return container:GetData()
end

function RH.BuildOptions()
    local category = Settings.RegisterVerticalLayoutCategory("RuneHero")

    -- Runeblade
    Checkbox(category, "bladeEnabled", "Show Runeblade", "Show the sword display.")
    Checkbox(category, "locked", "Lock Runeblade", "Uncheck to drag the blade anywhere on screen.")
    Dropdown(category, "visibility", "When to Show", VisibilityOptions,
        "Always, only in combat, in combat or when you target an enemy, or always but faded out of combat. An unlocked blade always shows so you can move it.")
    Slider(category, "fadeAlpha", "Out of Combat Fade", 0, 100, 5,
        "How visible the blade is out of combat when using the faded mode.", function(v)
        return string.format("%d%%", v + 0.5)
    end)
    Dropdown(category, "blade", "Blade Style", BladeOptions, "Pick the blade artwork.")
    Slider(category, "scale", "Runeblade Scale", 0.3, 2, 0.05, "Overall size of the Runeblade.", function(v)
        return string.format("%d%%", v * 100 + 0.5)
    end)
    Slider(category, "scrollWidth", "Rune Travel Distance", 100, 450, 5, "How far a spent rune travels up the blade.", Whole)
    Slider(category, "runeX", "Rune Start Offset", 0, 200, 1, "Where ready runes sit along the blade.", Whole)

    -- Proc alerts
    Checkbox(category, "procGlow", "Proc Glow", "The blade glows while a tracked proc is active.")
    Checkbox(category, "procPulse", "Proc Pulse", "The blade flares once when a tracked proc is gained.")
    Checkbox(category, "procText", "Proc Name", "Show the name of the active proc across the top of the blade.")
    Checkbox(category, "procSound", "Proc Sounds", "Play each proc's sound when it is gained. Refreshes and stacks do not replay it.")

    for _, proc in ipairs(RH.PROCS) do
        Checkbox(category, proc.key, "Track " .. proc.label,
            "Glow, pulse and play a sound for " .. proc.label .. ".")
        Dropdown(category, proc.key .. "Sound", proc.label .. " Sound", SoundOptions,
            "Sound played when " .. proc.label .. " is gained. Picking one plays a preview.")
    end

    Settings.RegisterAddOnCategory(category)
    RH.category = category
end

function RH.SetOption(key, value)
    local setting = RH.settings[key]
    if setting then
        setting:SetValue(value)
        return
    end

    -- Options panel missing: write the value and apply it directly.
    RH.db[key] = value
    RH.Apply(key)
end

function RH.OpenOptions()
    if not RH.category then
        RH.Print("options panel is unavailable. Type /rh help for slash commands, /rh debug for details.")
        return
    end
    if InCombatLockdown() then
        RH.Print("options will open after combat.")
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            Settings.OpenToCategory(RH.category:GetID())
        end)
        return
    end
    Settings.OpenToCategory(RH.category:GetID())
end
