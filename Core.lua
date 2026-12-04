-- RuneHero Core (Retail only)
-- Shared data, saved variables, rune and power reading, events and slash commands.
-- The Runeblade display and proc alerts live in Blade.lua.

local addonName, RH = ...

RH.TEX       = "Interface\\AddOns\\RuneHero\\textures\\"
RH.NUM_RUNES = 6
RH.RUNIC     = Enum.PowerType.RunicPower
RH.isDK      = select(2, UnitClass("player")) == "DEATHKNIGHT"
RH.inCombat  = false

RH.BLADES = {
    { key = "runeblade",   label = "Runeblade" },
    { key = "runeblade2",  label = "Frostmourne" },
    { key = "bloodknight", label = "Blood Knight" },
    { key = "ashbringer",  label = "Ashbringer" },
}

-- Built in Blizzard sounds offered for proc alerts.
-- Stored by SOUNDKIT name so saved settings survive sound ID changes.
-- Any name missing from the client is skipped automatically.
-- When the Runeblade shows (while locked; an unlocked blade always shows so it can be moved)
RH.VISIBILITY = {
    { key = "always",       label = "Always" },
    { key = "combat",       label = "In Combat Only" },
    { key = "combatTarget", label = "In Combat or With a Target" },
    { key = "fade",         label = "Always, Faded Out of Combat" },
}

RH.SOUNDS = {
    { key = "NONE",                    label = "None" },
    { key = "MAP_PING",                label = "Map Ping" },
    { key = "TELL_MESSAGE",            label = "Whisper" },
    { key = "UI_BNET_TOAST",           label = "Toast" },
    { key = "READY_CHECK",             label = "Ready Check" },
    { key = "RAID_WARNING",            label = "Raid Warning" },
    { key = "ALARM_CLOCK_WARNING_2",   label = "Alarm 1" },
    { key = "ALARM_CLOCK_WARNING_3",   label = "Alarm 2" },
    { key = "IG_QUEST_LIST_COMPLETE",  label = "Quest Complete" },
    { key = "IG_PLAYER_INVITE",        label = "Invite Chime" },
}

-- Procs RuneHero watches (verified for patch 12.1).
-- ids: buff aura spell IDs. Also matched against Blizzard's screen proc overlay.
-- glow: abilities Blizzard lights up on your action bars while the proc is up.
--   These glow events keep working in combat, where Midnight hides buff data,
--   so they are the main in combat detector.
-- nameFrom: a spell whose localized name is used as a fallback buff match.
-- sound: the default alert sound for this proc.
RH.PROCS = {
    { key = "procKillingMachine",     label = "Killing Machine (Frost)",      ids = { 51124 },  glow = { 49020, 207230 }, nameFrom = 51124,   sound = "MAP_PING" },
    { key = "procRime",               label = "Rime (Frost)",                 ids = { 59052 },  glow = { 49184 },         nameFrom = 59052,   sound = "TELL_MESSAGE" },
    { key = "procSuddenDoom",         label = "Sudden Doom (Unholy)",         ids = { 81340 },  glow = { 47541, 207317 }, nameFrom = 81340,   sound = "MAP_PING" },
    { key = "procForbiddenKnowledge", label = "Forbidden Knowledge (Unholy)", ids = {},         glow = {},                nameFrom = 1242158, sound = "NONE" },
    { key = "procCrimsonScourge",     label = "Crimson Scourge (Blood)",      ids = { 81141 },  glow = { 43265 },         nameFrom = 81141,   sound = "MAP_PING" },
    { key = "procBoilingPoint",       label = "Boiling Point (Blood)",        ids = {},         glow = { 50842 },         nameFrom = 1265790, sound = "TELL_MESSAGE" },
    { key = "procExterminate",        label = "Exterminate (Deathbringer)",   ids = { 441416 }, glow = { 195182 },        nameFrom = 441378,  sound = "UI_BNET_TOAST" },
}

RH.DEFAULTS = {
    bladeEnabled   = true,
    visibility     = "always",
    fadeAlpha      = 30,
    point          = "BOTTOM",
    relPoint       = "BOTTOM",
    x              = 0,
    y              = 135,
    scale          = 1,
    runeX          = 65,
    scrollWidth    = 260,
    blade          = "runeblade",
    locked         = true,
    procText       = true,
    procGlow       = true,
    procPulse      = true,
    procSound      = true,
}

for _, p in ipairs(RH.PROCS) do
    RH.DEFAULTS[p.key] = true
    RH.DEFAULTS[p.key .. "Sound"] = p.sound
end

local db

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

-- Midnight secret value guard. Anything secret is never compared or used in math.
function RH.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

function RH.Print(msg)
    print("|cff66ccffRuneHero:|r " .. msg)
end

function RH.ValidBlade(key)
    for _, b in ipairs(RH.BLADES) do
        if b.key == key then return true end
    end
    return false
end

function RH.ValidSound(key)
    if key == "NONE" then return true end
    for _, s in ipairs(RH.SOUNDS) do
        if s.key == key then
            return SOUNDKIT ~= nil and SOUNDKIT[key] ~= nil
        end
    end
    return false
end

function RH.PlayAlertSound(key)
    if not key or key == "NONE" or not SOUNDKIT then return end
    local kit = SOUNDKIT[key]
    if kit then
        pcall(PlaySound, kit, "Master")
    end
end

function RH.GetSpec()
    local spec = GetSpecialization and GetSpecialization()
    if spec == 1 or spec == 2 or spec == 3 then return spec end
    return 1
end

------------------------------------------------------------------------
-- Rune and power reading
------------------------------------------------------------------------

-- RH.remain[i] is 0 when rune i is ready, up to 1 when it was just spent.
RH.remain = { 0, 0, 0, 0, 0, 0 }

function RH.ReadRunes()
    local now = GetTime()
    local IsSecret = RH.IsSecret
    for i = 1, RH.NUM_RUNES do
        local start, duration, ready = GetRuneCooldown(i)
        local r = 0
        if IsSecret(start) or IsSecret(duration) or IsSecret(ready) then
            r = 0
        elseif not ready and start and duration and duration > 0 then
            r = (start + duration - now) / duration
            if r < 0 then r = 0 elseif r > 1 then r = 1 end
        end
        RH.remain[i] = r
    end
end

-- Returns power, maxPower, isSecret
function RH.ReadPower()
    local power = UnitPower("player", RH.RUNIC)
    local maxPower = UnitPowerMax("player", RH.RUNIC)
    if RH.IsSecret(power) or RH.IsSecret(maxPower) then
        return power, maxPower, true
    end
    return power or 0, maxPower or 0, false
end

------------------------------------------------------------------------
-- Apply table: one place that knows what to refresh when a setting changes
------------------------------------------------------------------------

local function Noop() end

local APPLY = {
    bladeEnabled = function() RH.Blade.ApplyEnabled() end,
    visibility   = function() RH.Blade.ApplyVisibility() end,
    fadeAlpha    = function() RH.Blade.ApplyVisibility() end,
    locked       = function() RH.Blade.ApplyLock() end,
    blade        = function() RH.Blade.ApplyBlade() end,
    scale        = function() RH.Blade.ApplyScale() end,
    scrollWidth  = Noop,
    runeX        = Noop,
    procText     = function() RH.Blade.ApplyText() end,
    procGlow     = function() RH.Blade.UpdateProc(true, true) end,
    procPulse    = function() if RH.db.procPulse then RH.Blade.PlayPulse() end end,
    procSound    = Noop,
}

for _, p in ipairs(RH.PROCS) do
    APPLY[p.key] = function() RH.Blade.UpdateProc(true, true) end
    -- Picking a sound in options plays it once as a preview
    APPLY[p.key .. "Sound"] = function() RH.PlayAlertSound(RH.db[p.key .. "Sound"]) end
end

function RH.Apply(key)
    local fn = APPLY[key]
    if fn then fn() end
end

------------------------------------------------------------------------
-- Saved variables
------------------------------------------------------------------------

local function InitDB()
    if type(RuneHero_Saved) ~= "table" then RuneHero_Saved = {} end
    db = RuneHero_Saved

    -- Drop settings left over from the 4.0.0 Rune Pack
    for k in pairs(db) do
        if type(k) == "string" and strsub(k, 1, 4) == "pack" then db[k] = nil end
    end

    -- Carry old 2.x position keys forward
    if db.anchor then
        db.point    = db.anchor
        db.relPoint = db.rel or db.anchor
    end
    db.anchor, db.rel, db.parent, db.runebladeSelectorTitle = nil, nil, nil, nil

    -- The runic power number was replaced by the proc name in 4.5.0
    db.showText = nil

    for k, v in pairs(RH.DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end

    -- Clamp anything an older version may have stored out of range
    if type(db.scale) ~= "number" or db.scale < 0.3 or db.scale > 2 then db.scale = 1 end
    if type(db.scrollWidth) ~= "number" or db.scrollWidth < 50 or db.scrollWidth > 450 then db.scrollWidth = 260 end
    if type(db.runeX) ~= "number" or db.runeX < 0 or db.runeX > 200 then db.runeX = 65 end
    if not RH.ValidBlade(db.blade) then db.blade = RH.DEFAULTS.blade end

    local validVis = false
    for _, v in ipairs(RH.VISIBILITY) do
        if v.key == db.visibility then validVis = true end
    end
    if not validVis then db.visibility = RH.DEFAULTS.visibility end
    if type(db.fadeAlpha) ~= "number" or db.fadeAlpha < 0 or db.fadeAlpha > 100 then db.fadeAlpha = 30 end

    for _, p in ipairs(RH.PROCS) do
        local soundKey = p.key .. "Sound"
        if not RH.ValidSound(db[soundKey]) then db[soundKey] = "NONE" end
    end

    RH.db = db
end

------------------------------------------------------------------------
-- Driver
------------------------------------------------------------------------

local driver = CreateFrame("Frame")

local function OnUpdate()
    if not db.bladeEnabled then return end

    RH.ReadRunes()
    local power, maxPower, secret = RH.ReadPower()
    RH.Blade.Update(power, maxPower, secret)
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")

        InitDB()

        -- Display first, so an options panel problem can never hide it.
        if RH.isDK then
            RH.Blade.Init()

            self:RegisterEvent("PLAYER_ENTERING_WORLD")
            self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
            self:RegisterEvent("PLAYER_REGEN_DISABLED")
            self:RegisterEvent("PLAYER_TARGET_CHANGED")
            self:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
            self:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
            self:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
            self:RegisterEvent("SPELL_ACTIVATION_OVERLAY_HIDE")
            self:RegisterUnitEvent("UNIT_AURA", "player")

            driver:SetScript("OnUpdate", OnUpdate)
        end

        local ok, err = pcall(RH.BuildOptions)
        if not ok then
            RH.optionsError = err
            RH.Print("options panel failed to build, the blade still works. Type /rh debug and send the output.")
        end

    elseif event == "PLAYER_ENTERING_WORLD" then
        RH.inCombat = InCombatLockdown() and true or false
        RH.Blade.ApplyVisibility()
        RH.Blade.ClearProcEvents()
        RH.Blade.ApplyRuneArt()
        -- Silent pass: procs already up after a loading screen do not alert
        RH.Blade.UpdateProc(true, true)

    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        RH.Blade.ClearProcEvents()
        RH.Blade.ApplyRuneArt()
        RH.Blade.UpdateProc(true, true)

    elseif event == "PLAYER_REGEN_DISABLED" then
        RH.inCombat = true
        RH.Blade.ApplyVisibility()

    elseif event == "PLAYER_REGEN_ENABLED" then
        RH.inCombat = false
        RH.Blade.ApplyVisibility()
        -- Buff data unlocks when combat ends. Sync silently so procs that were
        -- hidden during the fight do not alert after it.
        RH.Blade.UpdateProc(true, true)

    elseif event == "PLAYER_TARGET_CHANGED" then
        RH.Blade.ApplyVisibility()

    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
        RH.Blade.OnButtonGlow(arg1, true)

    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        RH.Blade.OnButtonGlow(arg1, false)

    elseif event == "SPELL_ACTIVATION_OVERLAY_SHOW" then
        RH.Blade.OnScreenOverlay(arg1, true)

    elseif event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
        RH.Blade.OnScreenOverlay(arg1, false)

    elseif event == "UNIT_AURA" then
        RH.Blade.UpdateProc()
    end
end)

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------

local function Toggle(key, label)
    local value = not db[key]
    RH.SetOption(key, value)
    RH.Print(label .. (value and " shown." or " hidden."))
end

local function SlashHandler(msg)
    msg = strlower(strtrim(msg or ""))

    if not RH.isDK and msg ~= "debug" then
        RH.Print("only runs on Death Knights.")
        return
    end

    if msg == "lock" or msg == "unlock" then
        local lock = msg == "lock"
        RH.SetOption("locked", lock)
        RH.Print(lock and "locked." or "unlocked. Drag the blade to move it.")

    elseif msg == "reset" then
        RH.SetOption("scale", 1)
        RH.Blade.ResetPosition()
        RH.Print("position and scale reset.")

    elseif msg == "sword" then
        Toggle("bladeEnabled", "Runeblade")

    elseif strsub(msg, 1, 5) == "blade" then
        local key = strtrim(strsub(msg, 6))
        if RH.ValidBlade(key) then
            RH.SetOption("blade", key)
            RH.Print("blade set to " .. key .. ".")
        else
            RH.Print("blades: runeblade, runeblade2, bloodknight, ashbringer")
        end

    elseif msg == "procs" then
        RH.Blade.ReportProcs()

    elseif msg == "test" then
        RH.Blade.TestAlert()

    elseif msg == "debug" then
        RH.Print("class DK: " .. tostring(RH.isDK) .. ", spec: " .. tostring(RH.GetSpec()))
        RH.Blade.Debug()
        RH.Print("options error: " .. tostring(RH.optionsError or "none"))

    elseif msg == "help" then
        RH.Print("/rh  opens options")
        RH.Print("/rh sword  toggles the Runeblade")
        RH.Print("/rh blade <name>  runeblade, runeblade2, bloodknight, ashbringer")
        RH.Print("/rh procs  shows which procs are active right now")
        RH.Print("/rh test  plays a sample proc pulse and sound")
        RH.Print("/rh lock, /rh unlock, /rh reset, /rh debug")

    else
        RH.OpenOptions()
    end
end

SLASH_RUNEHERO1 = "/runehero"
SLASH_RUNEHERO2 = "/rh"
SlashCmdList.RUNEHERO = SlashHandler
