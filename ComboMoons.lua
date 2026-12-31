local _, MB = ...

local Compat = MB.Compat
local DB = MB.DB

local ComboMoons = {}
MB.ComboMoons = ComboMoons

local TEX_FLASH = "Interface\\AddOns\\moonbar\\Media\\MoonFlash"

local BASE_SIZE_BAR = 32
local BASE_SIZE_PORTRAIT = 18
local GLOW_SCALE = 1.55   -- Must match glow padding scale in scripts/process_nano_assets.py
local FLASH_SCALE = 1.35
local MAX_SLOTS = 10

local MOON_TIERS = {
    [32] = {
        active = "Interface\\AddOns\\moonbar\\Media\\MoonActive32",
        glow = "Interface\\AddOns\\moonbar\\Media\\MoonGlow32",
        inactive = "Interface\\AddOns\\moonbar\\Media\\MoonInactive32",
    },
    [64] = {
        active = "Interface\\AddOns\\moonbar\\Media\\MoonActive64",
        glow = "Interface\\AddOns\\moonbar\\Media\\MoonGlow64",
        inactive = "Interface\\AddOns\\moonbar\\Media\\MoonInactive64",
    },
    [128] = {
        active = "Interface\\AddOns\\moonbar\\Media\\MoonActive",
        glow = "Interface\\AddOns\\moonbar\\Media\\MoonGlow",
        inactive = "Interface\\AddOns\\moonbar\\Media\\MoonInactive",
    },
}

local function getMoonTierForSize(moonSize)
    if moonSize < 22 then
        return 32, MOON_TIERS[32]
    elseif moonSize < 40 then
        return 64, MOON_TIERS[64]
    end
    return 128, MOON_TIERS[128]
end

local arcFrame = nil
local SLOTS = {}
local LAST_ACTIVE = {}

local HIDDEN_FRAMES = setmetatable({}, { __mode = "k" })
local HIDDEN_TEX = setmetatable({}, { __mode = "k" })
local POINT_HIGHLIGHT = {}

local hidingGuard = false
local globalHooked = false
local previewMode = false

local function safeSetBlendMode(region, mode)
    if region and region.SetBlendMode then
        pcall(region.SetBlendMode, region, mode)
    end
end

local function safeCall(fn, ...)
    if fn then
        return pcall(fn, ...)
    end
    return false
end

local function lockTextureInvisible(tex)
    if not tex or HIDDEN_TEX[tex] then
        return
    end
    HIDDEN_TEX[tex] = true

    local function clear()
        if hidingGuard or not DB:Get("enabled") then return end
        hidingGuard = true
        if tex.SetAlpha then
            safeCall(tex.SetAlpha, tex, 0)
        end
        if tex.SetColorTexture then
            safeCall(tex.SetColorTexture, tex, 0, 0, 0, 0)
        elseif tex.SetTexture then
            safeCall(tex.SetTexture, tex, nil)
        end
        hidingGuard = false
    end

    clear()

    local hooksecurefunc = _G.hooksecurefunc
    if hooksecurefunc then
        if tex.SetAlpha then
            hooksecurefunc(tex, "SetAlpha", function(_, a)
                if hidingGuard or not DB:Get("enabled") then return end
                if a ~= 0 then
                    clear()
                end
            end)
        end
        if tex.SetTexture then
            hooksecurefunc(tex, "SetTexture", function(_, val)
                if hidingGuard or not DB:Get("enabled") then return end
                if val ~= nil then
                    clear()
                end
            end)
        end
        if tex.SetAtlas then
            hooksecurefunc(tex, "SetAtlas", function()
                if hidingGuard or not DB:Get("enabled") then return end
                clear()
            end)
        end
    end
end

local function lockFrameAlphaZero(frame)
    if not frame or HIDDEN_FRAMES[frame] then
        return
    end
    HIDDEN_FRAMES[frame] = true

    local function suppress()
        if hidingGuard or not DB:Get("enabled") then return end
        hidingGuard = true
        if frame.SetAlpha then
            safeCall(frame.SetAlpha, frame, 0)
        end
        hidingGuard = false
    end

    suppress()

    local hooksecurefunc = _G.hooksecurefunc
    if hooksecurefunc then
        if frame.SetAlpha then
            hooksecurefunc(frame, "SetAlpha", function(_, a)
                if hidingGuard or not DB:Get("enabled") then return end
                if a ~= 0 then
                    suppress()
                end
            end)
        end
        if frame.Show then
            hooksecurefunc(frame, "Show", function()
                suppress()
                ComboMoons:Update()
            end)
        end
    end
end

local function suppressNativePoint(point, index)
    if not point then return end

    -- Record native highlight reference before hiding so IsShown() stays usable as a secret fallback
    local hl = point.Highlight or _G["ComboPoint" .. index .. "Highlight"] or point.Point_Icon or point.Circle
    if hl and not POINT_HIGHLIGHT[index] then
        POINT_HIGHLIGHT[index] = hl
    end

    lockFrameAlphaZero(point)

    if point.GetRegions then
        local ok, regions = pcall(function() return { point:GetRegions() } end)
        if ok and type(regions) == "table" then
            for _, reg in ipairs(regions) do
                if reg and (reg.SetTexture or reg.SetAtlas or (reg.GetObjectType and reg:GetObjectType() == "Texture")) then
                    lockTextureInvisible(reg)
                end
            end
        end
    end

    local named = {
        point.Highlight,
        point.Shine,
        _G["ComboPoint" .. index .. "Highlight"],
        _G["ComboPoint" .. index .. "Shine"],
        point.Point_Icon,
        point.BGActive,
        point.BGInactive,
        point.BGShadow,
        point.Circle,
        point.Glow,
        point.Icon,
    }
    for _, tex in ipairs(named) do
        if tex and (tex.SetTexture or tex.SetAtlas) then
            lockTextureInvisible(tex)
        end
    end
end

function ComboMoons:HideBlizzardFrames()
    if not DB:Get("enabled") then
        return
    end

    local frames = Compat.GetBlizzardComboFrames()
    for _, frame in ipairs(frames) do
        lockFrameAlphaZero(frame)

        if frame.SetAlpha then
            hidingGuard = true
            safeCall(frame.SetAlpha, frame, 0)
            hidingGuard = false
        end

        if frame.GetRegions then
            local ok, regions = pcall(function() return { frame:GetRegions() } end)
            if ok and type(regions) == "table" then
                for _, reg in ipairs(regions) do
                    if reg and (reg.SetTexture or reg.SetAtlas or (reg.GetObjectType and reg:GetObjectType() == "Texture")) then
                        lockTextureInvisible(reg)
                    end
                end
            end
        end

        if type(frame.ComboPoints) == "table" then
            for i = 1, #frame.ComboPoints do
                suppressNativePoint(frame.ComboPoints[i], i)
            end
        end

        if type(frame.classResourceButtonTable) == "table" then
            for i = 1, #frame.classResourceButtonTable do
                suppressNativePoint(frame.classResourceButtonTable[i], i)
            end
        end
    end

    for i = 1, MAX_SLOTS do
        local pt = _G["ComboPoint" .. i]
        if pt then
            suppressNativePoint(pt, i)
        end
    end
end

local function isSlotLitFromHighlight(index)
    local hl = POINT_HIGHLIGHT[index]
    if not hl then
        return false
    end
    local shown = hl.IsShown and hl:IsShown() == true
    return shown == true
end

local function countFallbackComboPoints(maxPts)
    local lit = 0
    for i = 1, maxPts do
        if isSlotLitFromHighlight(i) then
            lit = lit + 1
        end
    end
    return lit
end

local function createMoonSlot(parent, index)
    local slot = _G.CreateFrame("Frame", "MoonbarMoonSlot" .. index, parent)
    slot:SetSize(BASE_SIZE_BAR, BASE_SIZE_BAR)
    if slot.EnableMouse then
        slot:EnableMouse(false)
    end

    local inactive = slot:CreateTexture(nil, "ARTWORK", nil, 0)
    Compat.SetSmoothTexture(inactive, MOON_TIERS[64].inactive)
    inactive:SetAllPoints(slot)

    -- Child container for active moon + glow so ignite/extinguish fades do not fight pulseGroup alpha
    local lit = _G.CreateFrame("Frame", nil, slot)
    lit:SetAllPoints(slot)
    if lit.EnableMouse then
        lit:EnableMouse(false)
    end
    lit:SetAlpha(0)
    lit:Hide()

    local glow = lit:CreateTexture(nil, "ARTWORK", nil, 1)
    Compat.SetSmoothTexture(glow, MOON_TIERS[64].glow)
    safeSetBlendMode(glow, "ADD")
    glow:SetPoint("CENTER", lit, "CENTER", 0, 0)
    glow:SetSize(BASE_SIZE_BAR * GLOW_SCALE, BASE_SIZE_BAR * GLOW_SCALE)

    local active = lit:CreateTexture(nil, "ARTWORK", nil, 2)
    Compat.SetSmoothTexture(active, MOON_TIERS[64].active)
    active:SetAllPoints(lit)

    local flash = slot:CreateTexture(nil, "OVERLAY", nil, 2)
    Compat.SetSmoothTexture(flash, TEX_FLASH)
    safeSetBlendMode(flash, "ADD")
    flash:SetPoint("CENTER", slot, "CENTER", 0, 0)
    flash:SetSize(BASE_SIZE_BAR * FLASH_SCALE, BASE_SIZE_BAR * FLASH_SCALE)
    flash:SetAlpha(0)
    flash:Hide()

    local pulseGroup = nil
    if glow.CreateAnimationGroup then
        pulseGroup = glow:CreateAnimationGroup()
        if pulseGroup.SetLooping then
            pulseGroup:SetLooping("REPEAT")
        end
        local down = pulseGroup:CreateAnimation("Alpha")
        down:SetFromAlpha(1.0)
        down:SetToAlpha(0.70)
        down:SetDuration(0.95)
        down:SetOrder(1)
        if down.SetSmoothing then down:SetSmoothing("IN_OUT") end

        local up = pulseGroup:CreateAnimation("Alpha")
        up:SetFromAlpha(0.70)
        up:SetToAlpha(1.0)
        up:SetDuration(0.95)
        up:SetOrder(2)
        if up.SetSmoothing then up:SetSmoothing("IN_OUT") end
    end

    local igniteFade = nil
    if lit.CreateAnimationGroup then
        igniteFade = lit:CreateAnimationGroup()
        local fadeIn = igniteFade:CreateAnimation("Alpha")
        fadeIn:SetFromAlpha(0.0)
        fadeIn:SetToAlpha(1.0)
        fadeIn:SetDuration(0.22)
        fadeIn:SetOrder(1)
        if fadeIn.SetSmoothing then fadeIn:SetSmoothing("OUT") end

        if igniteFade.SetScript then
            igniteFade:SetScript("OnPlay", function()
                lit:SetAlpha(0)
                lit:Show()
            end)
            igniteFade:SetScript("OnFinished", function()
                lit:SetAlpha(1)
                lit:Show()
            end)
        end
    end

    local extinguishFade = nil
    if lit.CreateAnimationGroup then
        extinguishFade = lit:CreateAnimationGroup()
        local fadeOut = extinguishFade:CreateAnimation("Alpha")
        fadeOut:SetFromAlpha(1.0)
        fadeOut:SetToAlpha(0.0)
        fadeOut:SetDuration(0.18)
        fadeOut:SetOrder(1)
        if fadeOut.SetSmoothing then fadeOut:SetSmoothing("IN") end

        if extinguishFade.SetScript then
            extinguishFade:SetScript("OnFinished", function()
                lit:SetAlpha(0)
                lit:Hide()
                if pulseGroup and pulseGroup:IsPlaying() then
                    pulseGroup:Stop()
                end
            end)
        end
    end

    local popGroup = nil
    if slot.CreateAnimationGroup then
        popGroup = slot:CreateAnimationGroup()
        local popUp = popGroup:CreateAnimation("Scale")
        if popUp.SetScaleFrom then
            popUp:SetScaleFrom(0.72, 0.72)
            popUp:SetScaleTo(1.18, 1.18)
        elseif popUp.SetScale then
            popUp:SetScale(1.18, 1.18)
        end
        popUp:SetDuration(0.11)
        popUp:SetOrder(1)
        if popUp.SetSmoothing then popUp:SetSmoothing("OUT") end

        local popDown = popGroup:CreateAnimation("Scale")
        if popDown.SetScaleFrom then
            popDown:SetScaleFrom(1.18, 1.18)
            popDown:SetScaleTo(1.0, 1.0)
        elseif popDown.SetScale then
            popDown:SetScale(1 / 1.18, 1 / 1.18)
        end
        popDown:SetDuration(0.13)
        popDown:SetOrder(2)
        if popDown.SetSmoothing then popDown:SetSmoothing("IN_OUT") end
    end

    local flashGroup = nil
    if flash.CreateAnimationGroup then
        flashGroup = flash:CreateAnimationGroup()
        local fIn = flashGroup:CreateAnimation("Alpha")
        fIn:SetFromAlpha(0.0)
        fIn:SetToAlpha(0.95)
        fIn:SetDuration(0.06)
        fIn:SetOrder(1)

        local fOut = flashGroup:CreateAnimation("Alpha")
        fOut:SetFromAlpha(0.95)
        fOut:SetToAlpha(0.0)
        fOut:SetDuration(0.26)
        fOut:SetOrder(2)
        if fOut.SetSmoothing then fOut:SetSmoothing("OUT") end

        if flashGroup.SetScript then
            flashGroup:SetScript("OnPlay", function()
                flash:Show()
            end)
            flashGroup:SetScript("OnFinished", function()
                flash:SetAlpha(0)
                flash:Hide()
            end)
            flashGroup:SetScript("OnStop", function()
                flash:SetAlpha(0)
                flash:Hide()
            end)
        end
    end

    slot.inactive = inactive
    slot.lit = lit
    slot.glow = glow
    slot.active = active
    slot.flash = flash
    slot.pulseGroup = pulseGroup
    slot.igniteFade = igniteFade
    slot.extinguishFade = extinguishFade
    slot.popGroup = popGroup
    slot.flashGroup = flashGroup
    slot.index = index
    slot.texTier = 64

    LAST_ACTIVE[index] = false
    return slot
end

local function ensureArcFrame()
    if arcFrame then
        return arcFrame
    end
    if not _G.CreateFrame then
        return nil
    end

    local parent = _G.TargetFrame or _G.UIParent
    arcFrame = _G.CreateFrame("Frame", "MoonbarComboArc", parent)
    arcFrame:SetSize(160, 44)
    if arcFrame.EnableMouse then
        arcFrame:EnableMouse(false)
    end
    if arcFrame.SetFrameLevel and parent and parent.GetFrameLevel then
        arcFrame:SetFrameLevel((parent:GetFrameLevel() or 1) + 12)
    end
    arcFrame:Hide()

    for i = 1, 5 do
        SLOTS[i] = createMoonSlot(arcFrame, i)
    end

    return arcFrame
end

local function getLayoutMode()
    local mode = DB:Get("moonLayout")
    if mode == "portrait" then
        return "portrait"
    end
    return "bar"
end

local function anchorArcFrame()
    if not arcFrame then return end

    local layout = getLayoutMode()
    local ox = tonumber(DB:Get("moonOffsetX")) or 0
    local oy = (layout == "bar") and (tonumber(DB:Get("moonOffsetY")) or 4) or 0
    local tf = _G.TargetFrame

    local targetVisible = tf and (not tf.IsShown or tf:IsShown() == true)
    if previewMode and not targetVisible and _G.UIParent then
        if arcFrame.SetParent then
            arcFrame:SetParent(_G.UIParent)
        end
        if arcFrame.SetFrameLevel and _G.UIParent.GetFrameLevel then
            arcFrame:SetFrameLevel((_G.UIParent:GetFrameLevel() or 1) + 20)
        end
        arcFrame:ClearAllPoints()
        arcFrame:SetPoint("CENTER", _G.UIParent, "CENTER", ox, 120 + oy)
        return
    end

    if tf and arcFrame.SetParent then
        arcFrame:SetParent(tf)
        if arcFrame.SetFrameLevel and tf.GetFrameLevel then
            arcFrame:SetFrameLevel((tf:GetFrameLevel() or 1) + 12)
        end
    end

    if layout == "portrait" then
        local portraitAnchor, fbX, fbY = Compat.GetTargetPortraitAnchor()
        if portraitAnchor then
            arcFrame:ClearAllPoints()
            arcFrame:SetPoint("CENTER", portraitAnchor, "CENTER", fbX or 0, fbY or 0)
        elseif _G.UIParent then
            arcFrame:ClearAllPoints()
            arcFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 120)
        end
        return
    end

    local anchor, fallbackX = Compat.GetTargetBarAnchor()
    if anchor then
        arcFrame:ClearAllPoints()
        arcFrame:SetPoint("BOTTOM", anchor, "TOP", ox + (fallbackX or 0), oy)
    elseif _G.UIParent then
        arcFrame:ClearAllPoints()
        arcFrame:SetPoint("CENTER", _G.UIParent, "CENTER", ox, 120 + oy)
    end
end

function ComboMoons:GetArcFrame()
    return arcFrame
end

function ComboMoons:ApplyStyle()
    local arc = ensureArcFrame()
    if not arc then return end

    anchorArcFrame()

    local maxPts = Compat.GetMaxComboPoints()
    if maxPts > MAX_SLOTS then maxPts = MAX_SLOTS end
    while #SLOTS < maxPts do
        local idx = #SLOTS + 1
        SLOTS[idx] = createMoonSlot(arc, idx)
    end

    local layout = getLayoutMode()
    local scale = Compat.Clamp(tonumber(DB:Get("moonScale")) or 1.0, 0.5, 2.5)
    local baseSize = (layout == "portrait") and BASE_SIZE_PORTRAIT or BASE_SIZE_BAR
    local spacing = Compat.Clamp(tonumber(DB:Get("moonSpacing")) or 30, 14, 68)

    local moonSize = baseSize * scale
    local glowSize = moonSize * GLOW_SCALE
    local flashSize = moonSize * FLASH_SCALE
    local tier, tierPaths = getMoonTierForSize(moonSize)

    local mt = DB:Get("moonTint")
    local gc = DB:Get("moonGlowColor")
    local gi = Compat.Clamp(tonumber(DB:Get("moonGlowIntensity")) or 0.95, 0.1, 1.5)

    local mid = (maxPts + 1) / 2

    if layout == "portrait" then
        -- Dynamic non-overlapping circular arc around TargetFrame's circular portrait
        local radius = 35 + math.max(0, (moonSize - 14) * 0.58)
        local minChord = moonSize * 0.98
        local sinHalf = math.min(0.49, minChord / (2 * radius))
        local stepRad = math.max(math.rad(25), 2 * math.asin(sinHalf))
        local centerRad = math.rad(22)

        arc:SetSize(radius * 2 + moonSize, radius * 2 + moonSize)

        for i = 1, #SLOTS do
            local slot = SLOTS[i]
            if i <= maxPts then
                if slot.texTier ~= tier then
                    Compat.SetSmoothTexture(slot.active, tierPaths.active)
                    Compat.SetSmoothTexture(slot.glow, tierPaths.glow)
                    Compat.SetSmoothTexture(slot.inactive, tierPaths.inactive)
                    slot.texTier = tier
                end

                local angle = centerRad - (i - mid) * stepRad
                local x = math.cos(angle) * radius
                local y = math.sin(angle) * radius

                slot:SetSize(moonSize, moonSize)
                slot:ClearAllPoints()
                slot:SetPoint("CENTER", arc, "CENTER", x, y)

                slot.active:SetVertexColor(mt.r, mt.g, mt.b, 1)
                slot.glow:SetSize(glowSize, glowSize)
                slot.glow:SetVertexColor(gc.r, gc.g, gc.b, math.min(1.0, gi))
                slot.flash:SetSize(flashSize, flashSize)
                slot.flash:SetVertexColor(
                    math.min(1, gc.r * 0.65 + 0.35),
                    math.min(1, gc.g * 0.65 + 0.35),
                    1.0,
                    1
                )
                slot:Show()
            else
                slot:Hide()
            end
        end
        return
    end

    -- Strictly horizontal left-to-right row above enemy bar (direct pixel spacing)
    local totalWidth = math.max(moonSize, (maxPts - 1) * spacing + moonSize)
    arc:SetSize(totalWidth, moonSize)

    for i = 1, #SLOTS do
        local slot = SLOTS[i]
        if i <= maxPts then
            if slot.texTier ~= tier then
                Compat.SetSmoothTexture(slot.active, tierPaths.active)
                Compat.SetSmoothTexture(slot.glow, tierPaths.glow)
                Compat.SetSmoothTexture(slot.inactive, tierPaths.inactive)
                slot.texTier = tier
            end

            local x = (i - mid) * spacing
            slot:SetSize(moonSize, moonSize)
            slot:ClearAllPoints()
            slot:SetPoint("BOTTOM", arc, "BOTTOM", x, 0)

            slot.active:SetVertexColor(mt.r, mt.g, mt.b, 1)
            slot.glow:SetSize(glowSize, glowSize)
            slot.glow:SetVertexColor(gc.r, gc.g, gc.b, math.min(1.0, gi))
            slot.flash:SetSize(flashSize, flashSize)
            slot.flash:SetVertexColor(
                math.min(1, gc.r * 0.65 + 0.35),
                math.min(1, gc.g * 0.65 + 0.35),
                1.0,
                1
            )
            slot:Show()
        else
            slot:Hide()
        end
    end
end

function ComboMoons:Update(overrideCount)
    local arc = ensureArcFrame()
    if not arc then return end

    if not DB:Get("enabled") then
        arc:Hide()
        for i = 1, #SLOTS do
            local slot = SLOTS[i]
            if slot.pulseGroup then slot.pulseGroup:Stop() end
        end
        return
    end

    self:HideBlizzardFrames()
    anchorArcFrame()

    local maxPts = Compat.GetMaxComboPoints()
    if maxPts > MAX_SLOTS then maxPts = MAX_SLOTS end
    if #SLOTS < maxPts then
        self:ApplyStyle()
    end

    local cp
    local usingFallback = false
    if type(overrideCount) == "number" then
        cp = overrideCount
    else
        cp = Compat.GetComboPoints()
        if cp == nil then
            usingFallback = true
            cp = countFallbackComboPoints(maxPts)
        end
    end

    local showEmpty = DB:Get("showEmptyOnTarget")
    local shouldShow = previewMode
        or (cp > 0)
        or (showEmpty and Compat.CanAttackTarget())

    if not shouldShow then
        arc:Hide()
        for i = 1, #SLOTS do
            local slot = SLOTS[i]
            if slot.pulseGroup and slot.pulseGroup:IsPlaying() then
                slot.pulseGroup:Stop()
            end
            if slot.igniteFade and slot.igniteFade:IsPlaying() then
                slot.igniteFade:Stop()
            end
            if slot.extinguishFade and slot.extinguishFade:IsPlaying() then
                slot.extinguishFade:Stop()
            end
            slot.lit:SetAlpha(0)
            slot.lit:Hide()
            LAST_ACTIVE[i] = false
        end
        return
    end

    arc:Show()

    local isFull = (cp >= maxPts and cp > 0)
    local wantPulse = DB:Get("moonPulse")
    local wantFlash = DB:Get("moonGainFlash") and (overrideCount == nil)
    local gi = Compat.Clamp(tonumber(DB:Get("moonGlowIntensity")) or 0.95, 0.1, 1.5)
    local gc = DB:Get("moonGlowColor")

    for i = 1, #SLOTS do
        local slot = SLOTS[i]
        if i > maxPts then
            slot:Hide()
            if slot.pulseGroup then slot.pulseGroup:Stop() end
            LAST_ACTIVE[i] = false
        else
            slot:Show()
            slot.inactive:Show()

            local isActive
            if usingFallback and overrideCount == nil then
                isActive = isSlotLitFromHighlight(i)
            else
                isActive = (i <= cp)
            end

            local wasActive = LAST_ACTIVE[i] == true

            if isActive then
                local alphaBoost = isFull and math.min(1.0, gi * 1.15) or math.min(1.0, gi)
                slot.glow:SetVertexColor(gc.r, gc.g, gc.b, alphaBoost)

                if slot.extinguishFade and slot.extinguishFade:IsPlaying() then
                    slot.extinguishFade:Stop()
                end

                if not wasActive then
                    if wantFlash and slot.igniteFade then
                        slot.igniteFade:Stop()
                        slot.igniteFade:Play()
                    else
                        slot.lit:SetAlpha(1)
                        slot.lit:Show()
                    end
                    if wantFlash and slot.popGroup then
                        slot.popGroup:Stop()
                        slot.popGroup:Play()
                    end
                    if wantFlash and slot.flashGroup then
                        slot.flashGroup:Stop()
                        slot.flashGroup:Play()
                    end
                else
                    if not (slot.igniteFade and slot.igniteFade:IsPlaying()) then
                        slot.lit:SetAlpha(1)
                        slot.lit:Show()
                    end
                end

                if wantPulse and slot.pulseGroup then
                    if not slot.pulseGroup:IsPlaying() then
                        slot.pulseGroup:Play()
                    end
                elseif slot.pulseGroup and slot.pulseGroup:IsPlaying() then
                    slot.pulseGroup:Stop()
                end
            else
                if slot.igniteFade and slot.igniteFade:IsPlaying() then
                    slot.igniteFade:Stop()
                end
                if slot.flashGroup and slot.flashGroup:IsPlaying() then
                    slot.flashGroup:Stop()
                end

                if wasActive then
                    if slot.extinguishFade then
                        slot.extinguishFade:Stop()
                        slot.extinguishFade:Play()
                    else
                        if slot.pulseGroup and slot.pulseGroup:IsPlaying() then
                            slot.pulseGroup:Stop()
                        end
                        slot.lit:SetAlpha(0)
                        slot.lit:Hide()
                    end
                else
                    if not (slot.extinguishFade and slot.extinguishFade:IsPlaying()) then
                        if slot.pulseGroup and slot.pulseGroup:IsPlaying() then
                            slot.pulseGroup:Stop()
                        end
                        slot.lit:SetAlpha(0)
                        slot.lit:Hide()
                    end
                end
            end

            LAST_ACTIVE[i] = isActive
        end
    end
end

function ComboMoons:IsPreviewing()
    return previewMode
end

function ComboMoons:SetPreview(enabled)
    if enabled and Compat.IsInCombat() then
        return false, "combat"
    end
    previewMode = enabled == true

    ensureArcFrame()
    self:ApplyStyle()
    if previewMode then
        self:Update(4)
    else
        self:Update()
    end
    return true
end

function ComboMoons:SetupPoints()
    self:HideBlizzardFrames()
    ensureArcFrame()
    self:ApplyStyle()
end

function ComboMoons:Init()
    self:SetupPoints()
    self:Update()

    if not globalHooked and _G.hooksecurefunc then
        globalHooked = true
        if _G.ComboFrame_Update then
            _G.hooksecurefunc("ComboFrame_Update", function()
                ComboMoons:HideBlizzardFrames()
                if previewMode then
                    ComboMoons:Update(4)
                else
                    ComboMoons:Update()
                end
            end)
        end
    end
end
