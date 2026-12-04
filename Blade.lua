-- RuneHero Runeblade display
-- Runes slide up the sword as they recharge, the blade fills with runic power,
-- and the blade glows, pulses, names the proc and plays a sound when a tracked proc is gained.

local addonName, RH = ...

local Blade = {}
RH.Blade = Blade

local NUM_RUNES = RH.NUM_RUNES
local ROW_START = -85
local ROW_GAP   = 15
local BLADE_W   = 512
local BLADE_H   = 256

local SPEC_RUNE = {
    [1] = { atlas = "DK-Blood-Rune-Ready",  icon = "Interface\\Icons\\Spell_Deathknight_BloodPresence" },
    [2] = { atlas = "DK-Frost-Rune-Ready",  icon = "Interface\\Icons\\Spell_Deathknight_FrostPresence" },
    [3] = { atlas = "DK-Unholy-Rune-Ready", icon = "Interface\\Icons\\Spell_Deathknight_UnholyPresence" },
}

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------

local frame = CreateFrame("Frame", "RuneHeroFrame", UIParent)
frame:SetSize(BLADE_W, BLADE_H)
frame:SetFrameStrata("LOW")
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:EnableMouse(false)
frame:Hide()
Blade.frame = frame

local blade = frame:CreateTexture(nil, "BACKGROUND")
blade:SetSize(BLADE_W, BLADE_H)
blade:SetPoint("TOPLEFT")

local bar = frame:CreateTexture(nil, "BORDER")
bar:SetPoint("TOPLEFT")
bar:SetHeight(BLADE_H)
bar:SetWidth(1)
bar:Hide()

-- Proc pulse: a bright copy of the proc art that flares and fades on proc gain
local pulse = frame:CreateTexture(nil, "ARTWORK")
pulse:SetSize(BLADE_W, BLADE_H)
pulse:SetPoint("CENTER", blade, "CENTER")
pulse:SetBlendMode("ADD")
pulse:SetAlpha(0)

local pulseAnim = pulse:CreateAnimationGroup()
pulseAnim:SetToFinalAlpha(true)

local flareIn = pulseAnim:CreateAnimation("Alpha")
flareIn:SetFromAlpha(0)
flareIn:SetToAlpha(1)
flareIn:SetDuration(0.12)
flareIn:SetOrder(1)

local growIn = pulseAnim:CreateAnimation("Scale")
growIn:SetScaleFrom(1, 1)
growIn:SetScaleTo(1.06, 1.06)
growIn:SetDuration(0.12)
growIn:SetOrder(1)

local flareOut = pulseAnim:CreateAnimation("Alpha")
flareOut:SetFromAlpha(1)
flareOut:SetToAlpha(0)
flareOut:SetDuration(0.5)
flareOut:SetOrder(2)

local shrinkOut = pulseAnim:CreateAnimation("Scale")
shrinkOut:SetScaleFrom(1.06, 1.06)
shrinkOut:SetScaleTo(1, 1)
shrinkOut:SetDuration(0.5)
shrinkOut:SetOrder(2)

-- Proc name shown across the top of the blade while a tracked proc is active
local procText = frame:CreateFontString(nil, "OVERLAY")
procText:SetFont(STANDARD_TEXT_FONT, 22, "OUTLINE")
procText:SetTextColor(1, 0.82, 0.2)
procText:SetShadowOffset(1, -1)
procText:SetJustifyH("CENTER")
procText:SetPoint("TOP", frame, "TOP", 0, -10)
procText:Hide()

local dragOverlay = frame:CreateTexture(nil, "OVERLAY")
dragOverlay:SetAllPoints()
dragOverlay:SetColorTexture(0.2, 0.6, 1, 0.25)
dragOverlay:Hide()

local dragLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
dragLabel:SetPoint("CENTER")
dragLabel:SetText("RuneHero\nDrag to move, /rh lock when done")
dragLabel:Hide()

local runes = {}
for i = 1, NUM_RUNES do
    local r = CreateFrame("Frame", nil, frame)
    r:SetSize(18, 18)
    r:SetFrameLevel(frame:GetFrameLevel() + 2 + i * 2)

    local mask = r:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetSize(20, 20)
    mask:SetPoint("CENTER")

    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetSize(20, 20)
    r.bg:SetPoint("CENTER")
    r.bg:SetColorTexture(0, 0, 0, 1)
    r.bg:AddMaskTexture(mask)

    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("CENTER")
    r.icon:AddMaskTexture(mask)

    r.border = r:CreateTexture(nil, "OVERLAY")
    r.border:SetSize(39, 39)
    r.border:SetPoint("CENTER")
    r.border:SetTexture("Interface\\CharacterFrame\\TotemBorder")
    r.border:SetDesaturated(true)

    runes[i] = r
end

------------------------------------------------------------------------
-- Position and appearance
------------------------------------------------------------------------

local function ApplyPosition()
    local db = RH.db
    frame:ClearAllPoints()
    frame:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
end

local function SavePosition()
    local db = RH.db
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if point then
        db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
    end
end

frame:SetScript("OnDragStart", function(self)
    if not RH.db.locked then self:StartMoving() end
end)

frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false)
    SavePosition()
end)

function Blade.ApplyRuneArt()
    local art = SPEC_RUNE[RH.GetSpec()]
    local hasAtlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(art.atlas)
    for _, r in ipairs(runes) do
        if hasAtlas then
            r.icon:SetAtlas(art.atlas)
        else
            r.icon:SetTexture(art.icon)
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    end
end

------------------------------------------------------------------------
-- Proc detection
------------------------------------------------------------------------

-- Localized proc names, filled on demand (spell data can arrive late after login)
local nameCache = {}

local function ProcName(proc)
    local id = proc.nameFrom
    if not id then return nil end
    if nameCache[id] == nil and C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and not RH.IsSecret(name) and type(name) == "string" and name ~= "" then
            nameCache[id] = name
        end
    end
    return nameCache[id]
end

local function AuraFound(fn, ...)
    local ok, aura = pcall(fn, ...)
    if not ok or RH.IsSecret(aura) then return false end
    return aura ~= nil
end

------------------------------------------------------------------------
-- Blizzard proc highlight events (work in combat)
------------------------------------------------------------------------

local buttonGlow = {}   -- spellID -> localized name, while its action button glows
local screenOverlay = {} -- spellID -> true, while its screen proc art shows
local glowNames = {}    -- glow spellID -> localized name cache

local function SpellName(id)
    if glowNames[id] == nil and C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and not RH.IsSecret(name) and type(name) == "string" and name ~= "" then
            glowNames[id] = name
        end
    end
    return glowNames[id]
end

local function UsableID(id)
    return id ~= nil and not RH.IsSecret(id) and type(id) == "number"
end

function Blade.OnButtonGlow(spellID, show)
    if not UsableID(spellID) then return end
    if show then
        buttonGlow[spellID] = SpellName(spellID) or true
    else
        buttonGlow[spellID] = nil
    end
    Blade.UpdateProc()
end

function Blade.OnScreenOverlay(spellID, show)
    if show then
        if not UsableID(spellID) then return end
        screenOverlay[spellID] = true
    elseif UsableID(spellID) then
        screenOverlay[spellID] = nil
    else
        -- A hide with no spell clears every overlay
        wipe(screenOverlay)
    end
    Blade.UpdateProc()
end

-- Rebuild glow state from scratch (login, loading screen, spec swap)
function Blade.ClearProcEvents()
    wipe(buttonGlow)
    wipe(screenOverlay)

    local isOverlayed = C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed
    if not isOverlayed then return end

    for _, proc in ipairs(RH.PROCS) do
        for _, id in ipairs(proc.glow) do
            local ok, on = pcall(isOverlayed, id)
            if ok and not RH.IsSecret(on) and on then
                buttonGlow[id] = SpellName(id) or true
            end
        end
    end
end

local function GlowActive(proc)
    for _, id in ipairs(proc.glow) do
        if buttonGlow[id] then return true end

        -- Talents can swap an ability for an override spell with a new ID
        -- but the same name, so match glowing spells by name too.
        local name = SpellName(id)
        if name then
            for _, glowingName in pairs(buttonGlow) do
                if glowingName == name then return true end
            end
        end
    end
    return false
end

local function OverlayActive(proc)
    for _, id in ipairs(proc.ids) do
        if screenOverlay[id] then return true end
    end
    return false
end

local function AuraActive(proc)
    if not C_UnitAuras then return false end

    if C_UnitAuras.GetPlayerAuraBySpellID then
        for _, id in ipairs(proc.ids) do
            if AuraFound(C_UnitAuras.GetPlayerAuraBySpellID, id) then
                return true
            end
        end
    end

    if C_UnitAuras.GetAuraDataBySpellName then
        local name = ProcName(proc)
        if name and AuraFound(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL") then
            return true
        end
    end

    return false
end

-- Returns active, source
local function ProcActive(proc)
    if GlowActive(proc) then return true, "button glow" end
    if OverlayActive(proc) then return true, "screen overlay" end
    if AuraActive(proc) then return true, "buff" end
    return false, nil
end

------------------------------------------------------------------------
-- Proc alerts: glow while active, pulse and sound only on gain
------------------------------------------------------------------------

function Blade.PlayPulse()
    if not frame:IsShown() then return end
    pulseAnim:Stop()
    pulse:SetAlpha(0)
    pulseAnim:Play()
end

-- Short display name: the client's localized buff name, or the label without its spec tag
local function DisplayName(proc)
    local name = ProcName(proc)
    if name then return name end
    return (proc.label:gsub("%s*%b()", ""))
end

local activeNames = {}
local lastText

local function UpdateProcText(names)
    local db = RH.db
    local text = (db.procText and #names > 0) and table.concat(names, "  +  ") or ""
    if text ~= lastText then
        lastText = text
        procText:SetText(text)
        procText:SetShown(text ~= "")
    end
end

local wasActive = {}
local lastGlow

-- force: reapply the glow texture even if nothing changed
-- silent: update state without pulse or sound (login, spec swap, option changes)
function Blade.UpdateProc(force, silent)
    local db = RH.db
    if not db or not RH.isDK then return end

    local anyActive = false
    local gained
    wipe(activeNames)

    for _, proc in ipairs(RH.PROCS) do
        local active = ProcActive(proc)
        local tracked = db[proc.key]

        if tracked and active then
            anyActive = true
            activeNames[#activeNames + 1] = DisplayName(proc)
            if not wasActive[proc.key] and not gained then
                gained = proc
            end
        end

        wasActive[proc.key] = active
    end

    if gained and not silent then
        if db.procPulse and db.bladeEnabled then
            Blade.PlayPulse()
        end
        if db.procSound then
            RH.PlayAlertSound(db[gained.key .. "Sound"])
        end
    end

    UpdateProcText(activeNames)

    local glow = (db.procGlow and db.bladeEnabled and anyActive) or false
    if glow ~= lastGlow or force then
        lastGlow = glow
        blade:SetTexture(RH.TEX .. db.blade .. (glow and "-proc" or ""))
    end
end

function Blade.TestAlert()
    local db = RH.db
    Blade.PlayPulse()

    local sound = "MAP_PING"
    for _, proc in ipairs(RH.PROCS) do
        local s = db[proc.key .. "Sound"]
        if db[proc.key] and s and s ~= "NONE" then
            sound = s
            break
        end
    end
    RH.PlayAlertSound(sound)
    RH.Print("test alert played.")
end

function Blade.ReportProcs()
    local db = RH.db
    local any = false
    RH.Print("in combat: " .. tostring(InCombatLockdown() and true or false))
    for _, proc in ipairs(RH.PROCS) do
        local active, source = ProcActive(proc)
        if active then any = true end
        RH.Print(string.format("%s: %s%s, sound %s, name \"%s\"",
            proc.label,
            active and ("|cff00ff00ACTIVE|r via " .. source) or "off",
            db[proc.key] and "" or " (not tracked)",
            tostring(db[proc.key .. "Sound"]),
            tostring(ProcName(proc))))
    end

    local glowing = {}
    for id, name in pairs(buttonGlow) do
        glowing[#glowing + 1] = (type(name) == "string" and name or "?") .. " (" .. id .. ")"
    end
    RH.Print("glowing buttons: " .. (#glowing > 0 and table.concat(glowing, ", ") or "none"))
    if not any then
        RH.Print("no procs active. Trigger one in combat and run /rh procs again to test.")
    end
end

------------------------------------------------------------------------
-- Apply functions (called by Core and the options panel)
------------------------------------------------------------------------

function Blade.ApplyBlade()
    local db = RH.db
    if not RH.ValidBlade(db.blade) then db.blade = RH.DEFAULTS.blade end
    blade:SetTexture(RH.TEX .. db.blade)
    bar:SetTexture(RH.TEX .. db.blade .. "-statusbar")
    pulse:SetTexture(RH.TEX .. db.blade .. "-proc")
    Blade.UpdateProc(true, true)
end

function Blade.ApplyScale()
    local cx, cy = frame:GetCenter()
    local oldScale = frame:GetEffectiveScale()
    frame:SetScale(RH.db.scale)
    if cx and cy then
        local newScale = frame:GetEffectiveScale()
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * oldScale / newScale, cy * oldScale / newScale)
        SavePosition()
    end
end

function Blade.ApplyLock()
    local unlocked = not RH.db.locked
    frame:EnableMouse(unlocked)
    if unlocked then
        frame:RegisterForDrag("LeftButton")
    else
        frame:RegisterForDrag()
    end
    dragOverlay:SetShown(unlocked)
    dragLabel:SetShown(unlocked)
    Blade.ApplyVisibility()
end

function Blade.ApplyText()
    lastText = nil
    Blade.UpdateProc(true, true)
end

------------------------------------------------------------------------
-- Visibility: always, in combat, in combat or with a target, faded
------------------------------------------------------------------------

local function HasAttackableTarget()
    if not UnitExists("target") then return false end
    local ok, canAttack = pcall(UnitCanAttack, "player", "target")
    if not ok or RH.IsSecret(canAttack) or not canAttack then return false end
    local okDead, dead = pcall(UnitIsDeadOrGhost, "target")
    if okDead and not RH.IsSecret(dead) and dead then return false end
    return true
end

function Blade.ApplyVisibility()
    local db = RH.db
    if not db then return end

    local show = RH.isDK and db.bladeEnabled
    local alpha = 1

    if show and db.locked then
        local mode = db.visibility
        if mode == "combat" then
            show = RH.inCombat
        elseif mode == "combatTarget" then
            show = RH.inCombat or HasAttackableTarget()
        elseif mode == "fade" and not RH.inCombat then
            alpha = db.fadeAlpha / 100
        end
    end

    frame:SetAlpha(alpha)
    if frame:IsShown() ~= (show and true or false) then
        frame:SetShown(show)
    end
end

function Blade.ApplyEnabled()
    Blade.ApplyVisibility()
    Blade.UpdateProc(true, true)
end

function Blade.ResetPosition()
    local d = RH.DEFAULTS
    local db = RH.db
    db.point, db.relPoint, db.x, db.y = d.point, d.relPoint, d.x, d.y
    ApplyPosition()
end

function Blade.Init()
    frame:SetScale(RH.db.scale)
    ApplyPosition()
    Blade.ApplyBlade()
    Blade.ApplyLock()
    Blade.ApplyText()
    Blade.ApplyRuneArt()
    Blade.ApplyEnabled()
end

------------------------------------------------------------------------
-- Live update (called by Core every frame while enabled)
------------------------------------------------------------------------

local order = { 1, 2, 3, 4, 5, 6 }

local function SortRunes(a, b)
    local remain = RH.remain
    if remain[a] ~= remain[b] then return remain[a] < remain[b] end
    return a < b
end

function Blade.Update(power, maxPower, secret)
    local db = RH.db
    local remain = RH.remain

    -- Ready runes sit at the hilt, the longest recharge rides furthest up the blade.
    table.sort(order, SortRunes)

    for row = 1, NUM_RUNES do
        local value = remain[order[row]]
        local btn = runes[row]
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", db.runeX + value * db.scrollWidth, ROW_START - (row - 1) * ROW_GAP)
        btn:SetAlpha(value > 0 and 0.75 or 1)
    end

    if secret then
        bar:Hide()
        return
    end

    local pct = (maxPower > 0) and (power / maxPower) or 0
    if pct > 1 then pct = 1 end

    if pct > 0 then
        bar:SetWidth(BLADE_W * pct)
        bar:SetTexCoord(0, pct, 0, 1)
        bar:Show()
    else
        bar:Hide()
    end
end

------------------------------------------------------------------------
-- Debug
------------------------------------------------------------------------

function Blade.Debug()
    local db = RH.db
    local point, _, relPoint, x, y = frame:GetPoint(1)
    RH.Print("Runeblade enabled: " .. tostring(db.bladeEnabled) .. ", blade: " .. tostring(db.blade))
    RH.Print("  texture: " .. tostring(blade:GetTexture()))
    RH.Print("  shown: " .. tostring(frame:IsShown()) .. ", visible: " .. tostring(frame:IsVisible()) .. ", scale: " .. tostring(db.scale))
    RH.Print("  point: " .. tostring(point) .. " " .. tostring(relPoint) .. " " .. string.format("%.0f, %.0f", x or 0, y or 0))
    RH.Print("  alerts: glow " .. tostring(db.procGlow) .. ", pulse " .. tostring(db.procPulse) .. ", sound " .. tostring(db.procSound))
end
