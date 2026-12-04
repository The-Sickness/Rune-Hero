-- RuneHero Rune Pack display (formerly the RunePack addon by Hrygar)
-- Six pack shaped rune tracker. Spent runes slide outward and fade until ready.

local addonName, RH = ...

local Pack = {}
RH.Pack = Pack

local NUM_RUNES = RH.NUM_RUNES

local RUNE_X   = { 6,   28,  6,   28,  6,   28  }
local RUNE_Y   = { -6,  -6,  -50, -50, -28, -28 }
local RUNE_DIR = { -80, 80,  -80, 80,  -80, 80  }

local SPEC_TEX = {
    [1] = RH.PACK_TEX .. "blood.tga",
    [2] = RH.PACK_TEX .. "frost.tga",
    [3] = RH.PACK_TEX .. "unholy.tga",
}

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------

local frame = CreateFrame("Frame", "RuneHeroPackFrame", UIParent)
frame:SetSize(56, 110)
frame:SetFrameStrata("LOW")
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:Hide()
Pack.frame = frame

local back = frame:CreateTexture(nil, "BACKGROUND")
back:SetSize(55, 112)
back:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
back:SetTexture(RH.PACK_TEX .. "back.tga")

local rpText = frame:CreateFontString(nil, "OVERLAY")
rpText:SetFont("Fonts\\FRIZQT__.TTF", 16, "THICKOUTLINE")
rpText:SetTextColor(1, 1, 0)
rpText:SetSize(90, 40)
rpText:SetJustifyH("CENTER")
rpText:SetPoint("TOP", frame, "TOP", -1, 28)

local runes = {}
for i = 1, NUM_RUNES do
    local r = CreateFrame("Frame", nil, frame)
    r:SetSize(18, 18)
    r:SetFrameLevel(frame:GetFrameLevel() + 2 + i)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(27, 27)
    r.icon:SetPoint("CENTER")
    runes[i] = r
end

local dragButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
dragButton:SetSize(48, 20)
dragButton:SetPoint("CENTER", frame, "TOP", -2, -36)
dragButton:SetText("Drag")
dragButton:SetFrameLevel(frame:GetFrameLevel() + 20)
dragButton:RegisterForDrag("LeftButton")
dragButton:Hide()

------------------------------------------------------------------------
-- Position and appearance
------------------------------------------------------------------------

local function ApplyPosition()
    local db = RH.db
    frame:ClearAllPoints()
    frame:SetPoint(db.packPoint, UIParent, db.packRelPoint, db.packX, db.packY)
end

local function SavePosition()
    local db = RH.db
    local x, y = frame:GetCenter()
    if x and y then
        db.packPoint, db.packRelPoint, db.packX, db.packY = "CENTER", "BOTTOMLEFT", x, y
    end
end

dragButton:SetScript("OnDragStart", function()
    if not RH.db.packLocked then frame:StartMoving() end
end)

dragButton:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false)
    SavePosition()
    ApplyPosition()
end)

function Pack.ApplyRuneArt()
    local tex = SPEC_TEX[RH.GetSpec()]
    for _, r in ipairs(runes) do
        r.icon:SetTexture(tex)
    end
end

function Pack.ApplyAlpha()
    local db = RH.db
    if not db then return end
    if RH.inCombat then
        frame:SetAlpha(1)
    else
        frame:SetAlpha(db.packOocOpacity / 100)
    end
end

function Pack.ApplyBackground()
    back:SetAlpha(RH.db.packBgOpacity / 100)
end

function Pack.ApplyLock()
    dragButton:SetShown(not RH.db.packLocked)
end

function Pack.ApplyHideRp()
    rpText:SetShown(not RH.db.packHideRp)
end

function Pack.ApplyScale()
    local db = RH.db
    local cx, cy = frame:GetCenter()
    local oldScale = frame:GetEffectiveScale()
    frame:SetScale(db.packScale / 5)
    if cx and cy then
        local newScale = frame:GetEffectiveScale()
        db.packPoint, db.packRelPoint = "CENTER", "BOTTOMLEFT"
        db.packX, db.packY = cx * oldScale / newScale, cy * oldScale / newScale
        ApplyPosition()
    end
end

function Pack.ApplyEnabled()
    frame:SetShown(RH.isDK and RH.db.packEnabled)
end

function Pack.ResetPosition()
    local d = RH.DEFAULTS
    local db = RH.db
    db.packPoint, db.packRelPoint, db.packX, db.packY = d.packPoint, d.packRelPoint, d.packX, d.packY
    ApplyPosition()
end

function Pack.Init()
    frame:SetScale(RH.db.packScale / 5)
    ApplyPosition()
    Pack.ApplyBackground()
    Pack.ApplyLock()
    Pack.ApplyHideRp()
    Pack.ApplyRuneArt()
    Pack.ApplyAlpha()
    Pack.ApplyEnabled()
end

------------------------------------------------------------------------
-- Live update (called by Core every frame while enabled)
------------------------------------------------------------------------

function Pack.Update(power, secret)
    local db = RH.db
    local remain = RH.remain

    for i = 1, NUM_RUNES do
        local value = remain[i]
        local r = runes[i]
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", frame, "TOPLEFT", RUNE_X[i] + value * RUNE_DIR[i], RUNE_Y[i])
        r:SetAlpha(value > 0 and 0.5 or 1)
    end

    if db.packHideRp then return end

    if secret then
        rpText:SetTextColor(1, 1, 0)
        pcall(rpText.SetText, rpText, power)
        return
    end

    if power > 89 then
        rpText:SetTextColor(1, 0, 0)       -- red
        rpText:SetText(power)
    elseif power > 39 then
        rpText:SetTextColor(0, 1, 0)       -- green
        rpText:SetText(power)
    elseif power > 0 then
        rpText:SetTextColor(1, 1, 0)       -- yellow
        rpText:SetText(power)
    else
        rpText:SetText("")
    end
end

------------------------------------------------------------------------
-- Debug
------------------------------------------------------------------------

function Pack.Debug()
    local db = RH.db
    RH.Print("Rune Pack enabled: " .. tostring(db.packEnabled) .. ", shown: " .. tostring(frame:IsShown()) .. ", scale: " .. tostring(db.packScale))
    RH.Print("  background: " .. tostring(back:GetTexture()))
    RH.Print("  point: " .. string.format("%s %s %.0f, %.0f", tostring(db.packPoint), tostring(db.packRelPoint), db.packX or 0, db.packY or 0))
end
