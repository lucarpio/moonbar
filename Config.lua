local _, MB = ...

local Compat = MB.Compat
local DB = MB.DB

local Config = {}
MB.Config = Config

local PREFIX = "|cffc099ff[Moonbar]|r "
local TEX_MOON_ACTIVE_64 = "Interface\\AddOns\\moonbar\\Media\\MoonActive64"
local TEX_MOON_GLOW_64 = "Interface\\AddOns\\moonbar\\Media\\MoonGlow64"
local TEX_MOON_INACTIVE_64 = "Interface\\AddOns\\moonbar\\Media\\MoonInactive64"
local TEX_ENERGY_FILL = "Interface\\AddOns\\moonbar\\Media\\EnergyFill"
local TEX_ENERGY_GLOW = "Interface\\AddOns\\moonbar\\Media\\EnergyGlow"
local TEX_ENERGY_SPARK = "Interface\\AddOns\\moonbar\\Media\\EnergySpark"
local TEX_WHITE = "Interface\\Buttons\\WHITE8x8"

local configFrame = nil
local refreshCallbacks = {}

local function printMsg(msg)
    if _G.print then
        _G.print(PREFIX .. tostring(msg))
    end
end

local function safeSetBlendMode(region, mode)
    if region and region.SetBlendMode then
        pcall(region.SetBlendMode, region, mode)
    end
end

local function registerLeftClick(btn)
    if btn and btn.RegisterForClicks then
        btn:RegisterForClicks("LeftButtonUp")
    end
end

local function refreshAll()
    if MB.EnergyBar and MB.EnergyBar.Apply then
        MB.EnergyBar:Apply()
    end
    if MB.ComboMoons then
        if MB.ComboMoons.ApplyStyle then
            MB.ComboMoons:ApplyStyle()
        end
        if MB.ComboMoons.Update then
            if MB.ComboMoons.IsPreviewing and MB.ComboMoons:IsPreviewing() then
                MB.ComboMoons:Update(4)
            else
                MB.ComboMoons:Update()
            end
        end
    end
    for _, fn in ipairs(refreshCallbacks) do
        fn()
    end
end

local function setBackdrop(frame, bgR, bgG, bgB, bgA, bdR, bdG, bdB, bdA)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = TEX_WHITE,
            edgeFile = TEX_WHITE,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        frame:SetBackdropColor(bgR, bgG, bgB, bgA)
        frame:SetBackdropBorderColor(bdR, bdG, bdB, bdA)
    else
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(frame)
        bg:SetColorTexture(bgR, bgG, bgB, bgA)
    end
end

local function createLabel(parent, text, fontObject, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontHighlightSmall")
    fs:SetText(text)
    if r and g and b then
        fs:SetTextColor(r, g, b, 1)
    end
    return fs
end

local function createCloseButton(parent)
    local btn = _G.CreateFrame("Button", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(22, 22)
    btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -10, -9)
    registerLeftClick(btn)
    setBackdrop(btn, 0.14, 0.08, 0.22, 0.90, 0.48, 0.30, 0.80, 0.70)

    local glyph = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    glyph:SetPoint("CENTER", btn, "CENTER", 0, 1)
    glyph:SetText("x")
    glyph:SetTextColor(0.86, 0.80, 0.98, 1)

    btn:SetScript("OnEnter", function(selfBtn)
        if selfBtn.SetBackdropColor then
            selfBtn:SetBackdropColor(0.38, 0.14, 0.46, 1.0)
            selfBtn:SetBackdropBorderColor(0.82, 0.56, 1.0, 1.0)
        end
        glyph:SetTextColor(1, 1, 1, 1)
    end)
    btn:SetScript("OnLeave", function(selfBtn)
        if selfBtn.SetBackdropColor then
            selfBtn:SetBackdropColor(0.14, 0.08, 0.22, 0.90)
            selfBtn:SetBackdropBorderColor(0.48, 0.30, 0.80, 0.70)
        end
        glyph:SetTextColor(0.86, 0.80, 0.98, 1)
    end)
    btn:SetScript("OnClick", function() parent:Hide() end)
    return btn
end

-- Live inline preview widget inside MoonbarConfigFrame (4/5 moons + 85% cosmic energy bar)
local function createLivePreview(parent, yOffset)
    local box = _G.CreateFrame("Frame", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(264, 76)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)
    setBackdrop(box, 0.04, 0.03, 0.07, 0.95, 0.44, 0.28, 0.78, 0.75)

    local moonSlots = {}
    local moonSize = 26
    local glowSize = moonSize * 1.55
    local spacing = 32
    for i = 1, 5 do
        local slot = _G.CreateFrame("Frame", nil, box)
        slot:SetSize(moonSize, moonSize)
        slot:SetPoint("TOP", box, "TOP", (i - 3) * spacing, -12)

        local inactive = slot:CreateTexture(nil, "ARTWORK", nil, 0)
        Compat.SetSmoothTexture(inactive, TEX_MOON_INACTIVE_64)
        inactive:SetAllPoints(slot)

        local glow = slot:CreateTexture(nil, "ARTWORK", nil, 1)
        Compat.SetSmoothTexture(glow, TEX_MOON_GLOW_64)
        safeSetBlendMode(glow, "ADD")
        glow:SetPoint("CENTER", slot, "CENTER", 0, 0)
        glow:SetSize(glowSize, glowSize)

        local active = slot:CreateTexture(nil, "ARTWORK", nil, 2)
        Compat.SetSmoothTexture(active, TEX_MOON_ACTIVE_64)
        active:SetAllPoints(slot)

        local pulseGroup = nil
        if i <= 4 and glow.CreateAnimationGroup then
            pulseGroup = glow:CreateAnimationGroup()
            if pulseGroup.SetLooping then
                pulseGroup:SetLooping("REPEAT")
            end
            local down = pulseGroup:CreateAnimation("Alpha")
            down:SetFromAlpha(1.0)
            down:SetToAlpha(0.68)
            down:SetDuration(0.95)
            down:SetOrder(1)
            if down.SetSmoothing then down:SetSmoothing("IN_OUT") end

            local up = pulseGroup:CreateAnimation("Alpha")
            up:SetFromAlpha(0.68)
            up:SetToAlpha(1.0)
            up:SetDuration(0.95)
            up:SetOrder(2)
            if up.SetSmoothing then up:SetSmoothing("IN_OUT") end
        end

        if i <= 4 then
            glow:Show()
            active:Show()
        else
            glow:Hide()
            active:Hide()
        end

        moonSlots[i] = {
            slot = slot,
            inactive = inactive,
            glow = glow,
            active = active,
            pulseGroup = pulseGroup,
        }
    end

    -- Mini 85% cosmic Energy bar preview (224x14)
    local barW = 224
    local barH = 14
    local fillW = math.floor(barW * 0.85 + 0.5)

    local barFrame = _G.CreateFrame("Frame", nil, box, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    barFrame:SetSize(barW + 2, barH + 2)
    barFrame:SetPoint("BOTTOM", box, "BOTTOM", 0, 11)
    setBackdrop(barFrame, 0.05, 0.02, 0.09, 1.0, 0.50, 0.36, 0.78, 0.85)

    local barFill = barFrame:CreateTexture(nil, "ARTWORK", nil, 1)
    barFill:SetSize(fillW, barH)
    barFill:SetPoint("LEFT", barFrame, "LEFT", 1, 0)
    barFill:SetTexture(TEX_ENERGY_FILL)

    local barGlow = barFrame:CreateTexture(nil, "OVERLAY", nil, 1)
    barGlow:SetAllPoints(barFill)
    barGlow:SetTexture(TEX_ENERGY_GLOW)
    safeSetBlendMode(barGlow, "ADD")

    local barSpark = barFrame:CreateTexture(nil, "OVERLAY", nil, 3)
    barSpark:SetSize(18, 26)
    barSpark:SetPoint("CENTER", barFill, "RIGHT", -1, 0)
    barSpark:SetTexture(TEX_ENERGY_SPARK)
    safeSetBlendMode(barSpark, "ADD")

    local function sync()
        local mt = DB:Get("moonTint")
        local gc = DB:Get("moonGlowColor")
        local gi = Compat.Clamp(tonumber(DB:Get("moonGlowIntensity")) or 0.95, 0.1, 1.2)
        local wantPulse = DB:Get("moonPulse") == true

        for i = 1, 4 do
            local ms = moonSlots[i]
            ms.active:SetVertexColor(mt.r, mt.g, mt.b, 1)
            ms.glow:SetVertexColor(gc.r, gc.g, gc.b, math.min(1.0, gi))
            if wantPulse and ms.pulseGroup then
                if not ms.pulseGroup:IsPlaying() then
                    ms.pulseGroup:Play()
                end
            elseif ms.pulseGroup and ms.pulseGroup:IsPlaying() then
                ms.pulseGroup:Stop()
            end
        end

        local ec = DB:Get("energyColor")
        local useCustomTex = DB:Get("energyUseCustomTexture") == true
        local wantEnergyGlow = DB:Get("energyGlow") == true
        local wantSpark = DB:Get("energySpark") == true

        if useCustomTex then
            barFill:SetTexture(TEX_ENERGY_FILL)
        else
            barFill:SetTexture(TEX_WHITE)
        end
        if barFill.SetTexCoord then
            pcall(barFill.SetTexCoord, barFill, 0, 1, 0, 1)
        end
        barFill:SetVertexColor(ec.r, ec.g, ec.b, 1)

        if useCustomTex and wantEnergyGlow then
            local ga = Compat.Clamp(tonumber(DB:Get("energyGlowAlpha")) or 0.65, 0.0, 1.0)
            barGlow:SetVertexColor(
                math.min(1.0, ec.r * 0.8 + 0.35),
                math.min(1.0, ec.g * 0.7 + 0.30),
                1.0,
                ga
            )
            barGlow:Show()
        else
            barGlow:Hide()
        end

        local sc = DB:Get("energySparkColor")
        barSpark:SetVertexColor(sc.r, sc.g, sc.b, 1)
        if wantSpark then
            barSpark:Show()
        else
            barSpark:Hide()
        end
    end

    box._moonSlots = moonSlots
    box._barFill = barFill
    box._barGlow = barGlow
    box._barSpark = barSpark
    box._sync = sync

    sync()
    refreshCallbacks[#refreshCallbacks + 1] = sync
    return box
end

local function createColorSwatch(parent, labelText, dbKey, yOffset)
    local label = createLabel(parent, labelText, "GameFontHighlightSmall", 0.88, 0.84, 0.96)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)

    local btn = _G.CreateFrame("Button", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(52, 20)
    btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, yOffset + 3)
    registerLeftClick(btn)
    setBackdrop(btn, 0.12, 0.08, 0.18, 1, 0.56, 0.36, 0.92, 0.85)

    local swatch = btn:CreateTexture(nil, "ARTWORK")
    swatch:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    swatch:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)

    local hexText = createLabel(parent, "", "GameFontDisableSmall", 0.72, 0.66, 0.84)
    hexText:SetPoint("RIGHT", btn, "LEFT", -8, 0)

    local function sync()
        local c = DB:Get(dbKey)
        swatch:SetColorTexture(c.r, c.g, c.b, 1)
        hexText:SetText(Compat.ColorToHex(c))
    end

    btn:SetScript("OnClick", function()
        local c = DB:Get(dbKey)
        Compat.OpenColorPicker(c.r, c.g, c.b,
            function(nr, ng, nb)
                DB:Set(dbKey, { r = nr, g = ng, b = nb })
                refreshAll()
            end,
            function(pr, pg, pb)
                DB:Set(dbKey, { r = pr, g = pg, b = pb })
                refreshAll()
            end
        )
    end)

    sync()
    refreshCallbacks[#refreshCallbacks + 1] = sync
    return btn
end

-- 100% self-contained custom horizontal slider (no XML template dependency)
local function createSlider(parent, labelText, dbKey, minVal, maxVal, step, fmt, yOffset)
    local TRACK_W = 264
    local TRACK_H = 6

    local label = createLabel(parent, labelText, "GameFontHighlightSmall", 0.88, 0.84, 0.96)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)

    local valLabel = createLabel(parent, "", "GameFontHighlightSmall", 0.78, 0.60, 1.0)
    valLabel:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -18, yOffset)

    local slider = _G.CreateFrame("Slider", nil, parent)
    slider:SetSize(TRACK_W, 18)
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset - 16)
    if slider.SetOrientation then
        slider:SetOrientation("HORIZONTAL")
    end
    if slider.EnableMouse then
        slider:EnableMouse(true)
    end
    if slider.EnableMouseWheel then
        slider:EnableMouseWheel(true)
    end
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end

    local trackBorder = slider:CreateTexture(nil, "BACKGROUND", nil, 0)
    trackBorder:SetSize(TRACK_W, TRACK_H + 2)
    trackBorder:SetPoint("CENTER", slider, "CENTER", 0, 0)
    trackBorder:SetColorTexture(0.46, 0.30, 0.78, 0.75)

    local trackBg = slider:CreateTexture(nil, "BACKGROUND", nil, 1)
    trackBg:SetSize(TRACK_W - 2, TRACK_H)
    trackBg:SetPoint("CENTER", slider, "CENTER", 0, 0)
    trackBg:SetColorTexture(0.11, 0.06, 0.18, 0.95)

    local trackFill = slider:CreateTexture(nil, "ARTWORK", nil, 1)
    trackFill:SetHeight(TRACK_H)
    trackFill:SetPoint("LEFT", trackBg, "LEFT", 0, 0)
    trackFill:SetColorTexture(0.66, 0.30, 1.0, 0.92)
    trackFill:SetWidth(1)

    local thumb = slider:CreateTexture(nil, "OVERLAY", nil, 2)
    thumb:SetSize(12, 16)
    thumb:SetColorTexture(0.90, 0.84, 1.0, 1.0)
    if slider.SetThumbTexture then
        slider:SetThumbTexture(thumb)
    end

    local isEnabled = true
    local updating = false

    local function updateFill(val)
        local span = maxVal - minVal
        local frac = (span > 0) and Compat.Clamp((val - minVal) / span, 0, 1) or 0
        local fillW = math.max(1, math.floor((TRACK_W - 2) * frac + 0.5))
        trackFill:SetWidth(fillW)
    end

    local function sync()
        updating = true
        local v = Compat.Clamp(tonumber(DB:Get(dbKey)) or minVal, minVal, maxVal)
        slider:SetValue(v)
        updateFill(v)
        if isEnabled then
            valLabel:SetText(string.format(fmt, v))
        else
            valLabel:SetText("(Above Bar only)")
        end
        updating = false
    end

    local function setEnabled(enabled)
        isEnabled = enabled == true
        if slider.EnableMouse then
            slider:EnableMouse(isEnabled)
        end
        if isEnabled then
            if slider.Enable then slider:Enable() end
            label:SetTextColor(0.88, 0.84, 0.96, 1)
            valLabel:SetTextColor(0.78, 0.60, 1.0, 1)
            trackBorder:SetColorTexture(0.46, 0.30, 0.78, 0.75)
            trackFill:SetColorTexture(0.66, 0.30, 1.0, 0.92)
            thumb:SetColorTexture(0.90, 0.84, 1.0, 1.0)
        else
            if slider.Disable then slider:Disable() end
            label:SetTextColor(0.46, 0.42, 0.54, 1)
            valLabel:SetTextColor(0.46, 0.42, 0.54, 1)
            trackBorder:SetColorTexture(0.26, 0.22, 0.34, 0.55)
            trackFill:SetColorTexture(0.32, 0.24, 0.44, 0.55)
            thumb:SetColorTexture(0.44, 0.40, 0.54, 0.70)
        end
        sync()
    end

    slider:SetScript("OnValueChanged", function(_, value)
        if updating or not isEnabled then return end
        local snapped = math.floor(value / step + 0.5) * step
        snapped = Compat.Clamp(snapped, minVal, maxVal)
        DB:Set(dbKey, snapped)
        updateFill(snapped)
        valLabel:SetText(string.format(fmt, snapped))
        refreshAll()
    end)

    slider:SetScript("OnMouseWheel", function(selfSlider, delta)
        if not isEnabled then return end
        local cur = selfSlider:GetValue() or minVal
        local nextVal = Compat.Clamp(cur + (delta > 0 and step or -step), minVal, maxVal)
        selfSlider:SetValue(nextVal)
    end)

    slider._label = label
    slider._valLabel = valLabel
    slider._trackBg = trackBg
    slider._trackFill = trackFill
    slider._trackBorder = trackBorder
    slider._thumb = thumb
    slider.SetControlEnabled = setEnabled
    slider.IsControlEnabled = function() return isEnabled end

    sync()
    refreshCallbacks[#refreshCallbacks + 1] = sync
    return slider
end

-- 100% self-contained custom checkbox (no XML template dependency)
local function createCheckbox(parent, labelText, dbKey, yOffset)
    local row = _G.CreateFrame("Button", nil, parent)
    row:SetSize(264, 22)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)
    registerLeftClick(row)
    if row.EnableMouse then
        row:EnableMouse(true)
    end

    local box = _G.CreateFrame("Frame", nil, row, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(16, 16)
    box:SetPoint("LEFT", row, "LEFT", 0, 0)
    if box.EnableMouse then
        box:EnableMouse(false)
    end
    setBackdrop(box, 0.11, 0.06, 0.18, 0.96, 0.50, 0.34, 0.84, 0.85)

    local fill = box:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", box, "TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -2, 2)
    fill:SetColorTexture(0.68, 0.32, 1.0, 0.95)
    fill:Hide()

    local check = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    check:SetPoint("CENTER", box, "CENTER", 0, 0)
    check:SetText("v")
    check:SetTextColor(1, 1, 1, 1)
    check:Hide()

    local label = createLabel(row, labelText, "GameFontHighlightSmall", 0.90, 0.87, 0.96)
    label:SetPoint("LEFT", box, "RIGHT", 8, 0)

    local function sync()
        local checked = DB:Get(dbKey) == true
        if checked then
            fill:Show()
            check:Show()
        else
            fill:Hide()
            check:Hide()
        end
    end

    row:SetScript("OnClick", function()
        DB:Set(dbKey, not (DB:Get(dbKey) == true))
        refreshAll()
    end)

    row:SetScript("OnEnter", function()
        if box.SetBackdropBorderColor then
            box:SetBackdropBorderColor(0.84, 0.62, 1.0, 1.0)
        end
        label:SetTextColor(1, 0.97, 1, 1)
    end)

    row:SetScript("OnLeave", function()
        if box.SetBackdropBorderColor then
            box:SetBackdropBorderColor(0.50, 0.34, 0.84, 0.85)
        end
        label:SetTextColor(0.90, 0.87, 0.96, 1)
    end)

    row._box = box
    row._fill = fill
    row._check = check
    sync()
    refreshCallbacks[#refreshCallbacks + 1] = sync
    return row
end

local function createActionButton(parent, text, width, height)
    local btn = _G.CreateFrame("Button", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(width, height)
    registerLeftClick(btn)
    setBackdrop(btn, 0.18, 0.10, 0.28, 0.95, 0.58, 0.34, 0.96, 0.90)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(text)
    btn.text = fs

    btn:SetScript("OnEnter", function(selfBtn)
        if not selfBtn._active and selfBtn.SetBackdropColor then
            selfBtn:SetBackdropColor(0.28, 0.16, 0.44, 1.0)
        end
    end)
    btn:SetScript("OnLeave", function(selfBtn)
        if not selfBtn._active and selfBtn.SetBackdropColor then
            selfBtn:SetBackdropColor(0.18, 0.10, 0.28, 0.95)
        end
    end)

    return btn
end

function Config:BuildFrame()
    if configFrame then
        return configFrame
    end
    if not _G.CreateFrame then
        return nil
    end

    local f = _G.CreateFrame("Frame", "MoonbarConfigFrame", _G.UIParent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(300, 662)
    f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    setBackdrop(f, 0.06, 0.04, 0.10, 0.96, 0.54, 0.36, 0.96, 0.90)
    f:Hide()

    if type(_G.UISpecialFrames) == "table" then
        local exists = false
        for _, name in ipairs(_G.UISpecialFrames) do
            if name == "MoonbarConfigFrame" then
                exists = true
                break
            end
        end
        if not exists then
            _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "MoonbarConfigFrame"
        end
    end

    local title = createLabel(f, "|cffc099ffMoonbar|r  |cff9b8cb8Rogue Moon Theme|r", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)

    createCloseButton(f)

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -38)
    divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -38)
    divider:SetColorTexture(0.54, 0.36, 0.96, 0.45)

    -- Live inline preview box (always visible at top of settings)
    local livePreview = createLivePreview(f, -48)

    -- Layout Position Selector
    local layoutLabel = createLabel(f, "Moon Position", "GameFontHighlightSmall", 0.88, 0.84, 0.96)
    layoutLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -134)

    local barBtn = createActionButton(f, "Above Bar", 128, 24)
    barBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -152)

    local portraitBtn = createActionButton(f, "Around Portrait", 128, 24)
    portraitBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -152)

    -- Colors
    createColorSwatch(f, "Energy Bar Color", "energyColor", -192)
    createColorSwatch(f, "Moon Tint", "moonTint", -222)
    createColorSwatch(f, "Moon Glow Color", "moonGlowColor", -252)

    -- Sliders (tight 38px vertical rhythm to fit all 5 cleanly)
    local sizeSlider = createSlider(f, "Moon Size", "moonScale", 0.6, 2.0, 0.05, "%.2fx", -284)
    local glowSlider = createSlider(f, "Glow Intensity", "moonGlowIntensity", 0.2, 1.2, 0.05, "%.2f", -322)
    local offsetYSlider = createSlider(f, "Vertical Offset", "moonOffsetY", -20, 40, 1, "%d px", -360)
    local offsetXSlider = createSlider(f, "Horizontal Offset", "moonOffsetX", -60, 60, 1, "%d px", -398)
    local spacingSlider = createSlider(f, "Moon Spacing", "moonSpacing", 14, 68, 1, "%d px", -436)

    local function syncLayoutUI()
        local isBar = (DB:Get("moonLayout") ~= "portrait")
        barBtn._active = isBar
        portraitBtn._active = not isBar

        if barBtn.SetBackdropColor then
            if isBar then
                barBtn:SetBackdropColor(0.46, 0.22, 0.72, 1.0)
                barBtn:SetBackdropBorderColor(0.86, 0.66, 1.0, 1.0)
                portraitBtn:SetBackdropColor(0.14, 0.08, 0.22, 0.90)
                portraitBtn:SetBackdropBorderColor(0.42, 0.28, 0.68, 0.70)
            else
                portraitBtn:SetBackdropColor(0.46, 0.22, 0.72, 1.0)
                portraitBtn:SetBackdropBorderColor(0.86, 0.66, 1.0, 1.0)
                barBtn:SetBackdropColor(0.14, 0.08, 0.22, 0.90)
                barBtn:SetBackdropBorderColor(0.42, 0.28, 0.68, 0.70)
            end
        end

        offsetYSlider.SetControlEnabled(isBar)
        offsetXSlider.SetControlEnabled(isBar)
        spacingSlider.SetControlEnabled(isBar)
    end

    barBtn:SetScript("OnClick", function()
        DB:Set("moonLayout", "bar")
        refreshAll()
    end)

    portraitBtn:SetScript("OnClick", function()
        DB:Set("moonLayout", "portrait")
        refreshAll()
    end)

    refreshCallbacks[#refreshCallbacks + 1] = syncLayoutUI
    syncLayoutUI()

    -- Toggles
    local cbEnergyTex = createCheckbox(f, "Energy Nebula Texture", "energyUseCustomTexture", -480)
    local cbEnergyGlow = createCheckbox(f, "Energy Nebula Glow", "energyGlow", -503)
    local cbEnergySpark = createCheckbox(f, "Energy Glow Spark", "energySpark", -526)
    local cbMoonPulse = createCheckbox(f, "Moon Glow Pulse", "moonPulse", -549)
    local cbMoonFlash = createCheckbox(f, "Moon Gain Flash", "moonGainFlash", -572)
    local cbShowEmpty = createCheckbox(f, "Show Empty Moons at 0 CP", "showEmptyOnTarget", -595)

    -- Action buttons
    local previewBtn = createActionButton(f, "Preview (4/5 Moons)", 142, 26)
    previewBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 16)

    local function syncPreviewLabel()
        if MB.ComboMoons and MB.ComboMoons.IsPreviewing and MB.ComboMoons:IsPreviewing() then
            previewBtn.text:SetText("Stop Preview")
        else
            previewBtn.text:SetText("Preview (4/5 Moons)")
        end
    end
    refreshCallbacks[#refreshCallbacks + 1] = syncPreviewLabel

    previewBtn:SetScript("OnClick", function()
        if not MB.ComboMoons then return end
        local target = not MB.ComboMoons:IsPreviewing()
        local ok, reason = MB.ComboMoons:SetPreview(target)
        if not ok and reason == "combat" then
            printMsg("Preview is unavailable while in combat.")
        end
        syncPreviewLabel()
    end)

    local resetBtn = createActionButton(f, "Reset Defaults", 112, 26)
    resetBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 16)
    resetBtn:SetScript("OnClick", function()
        DB:Reset()
        if MB.ComboMoons and MB.ComboMoons.IsPreviewing and MB.ComboMoons:IsPreviewing() then
            MB.ComboMoons:SetPreview(false)
        end
        refreshAll()
        printMsg("Defaults restored.")
    end)

    f:SetScript("OnShow", function()
        for _, fn in ipairs(refreshCallbacks) do
            fn()
        end
    end)

    f:SetScript("OnHide", function()
        if MB.ComboMoons and MB.ComboMoons.IsPreviewing and MB.ComboMoons:IsPreviewing() then
            MB.ComboMoons:SetPreview(false)
        end
        syncPreviewLabel()
    end)

    f._previewBtn = previewBtn

    f._livePreview = livePreview
    f._barBtn = barBtn
    f._portraitBtn = portraitBtn
    f._sizeSlider = sizeSlider
    f._glowSlider = glowSlider
    f._offsetSlider = offsetYSlider
    f._offsetYSlider = offsetYSlider
    f._offsetXSlider = offsetXSlider
    f._spacingSlider = spacingSlider
    f._cbEnergyTex = cbEnergyTex
    f._cbEnergyGlow = cbEnergyGlow
    f._cbEnergySpark = cbEnergySpark
    f._cbMoonPulse = cbMoonPulse
    f._cbMoonFlash = cbMoonFlash
    f._cbShowEmpty = cbShowEmpty

    configFrame = f
    return f
end

function Config:Toggle()
    local f = self:BuildFrame()
    if not f then return end
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end

function Config:HandleSlash(rawMsg)
    local msg = (type(rawMsg) == "string") and rawMsg or ""
    msg = msg:gsub("^%s+", ""):gsub("%s+$", "")

    if msg == "" or msg:lower() == "config" or msg:lower() == "options" then
        self:Toggle()
        return true
    end

    local cmd, arg = msg:match("^(%S+)%s*(.-)$")
    cmd = (cmd or ""):lower()

    if cmd == "preview" then
        if not MB.ComboMoons then return false end
        local target = not MB.ComboMoons:IsPreviewing()
        local ok, reason = MB.ComboMoons:SetPreview(target)
        if not ok and reason == "combat" then
            printMsg("Preview is unavailable while in combat.")
            return false
        end
        printMsg(target and "Preview ON (4/5 moons)." or "Preview OFF.")
        refreshAll()
        return true
    elseif cmd == "layout" then
        local mode = (arg or ""):lower()
        if mode ~= "bar" and mode ~= "portrait" then
            printMsg("Usage: /moonbar layout <bar|portrait>")
            return false
        end
        DB:Set("moonLayout", mode)
        refreshAll()
        printMsg("Moon layout set to " .. mode .. ".")
        return true
    elseif cmd == "scale" then
        local num = tonumber(arg)
        if not num then
            printMsg("Usage: /moonbar scale <0.6-2.0>")
            return false
        end
        num = Compat.Clamp(num, 0.6, 2.0)
        DB:Set("moonScale", num)
        refreshAll()
        printMsg(string.format("Moon scale set to %.2fx.", num))
        return true
    elseif cmd == "offset" then
        local xs, ys = arg:match("^([%-]?%d+%.?%d*)%s+([%-]?%d+%.?%d*)$")
        local ox, oy = tonumber(xs), tonumber(ys)
        if not ox or not oy then
            printMsg("Usage: /moonbar offset <x> <y>")
            return false
        end
        DB:Set("moonOffsetX", Compat.Clamp(ox, -60, 60))
        DB:Set("moonOffsetY", Compat.Clamp(oy, -20, 40))
        refreshAll()
        printMsg(string.format("Arc offset set to %d, %d.", DB:Get("moonOffsetX"), DB:Get("moonOffsetY")))
        return true
    elseif cmd == "spacing" then
        local num = tonumber(arg)
        if not num then
            printMsg("Usage: /moonbar spacing <14-68>")
            return false
        end
        num = Compat.Clamp(num, 14, 68)
        DB:Set("moonSpacing", num)
        refreshAll()
        printMsg(string.format("Moon spacing set to %d px.", num))
        return true
    elseif cmd == "energy" or cmd == "glow" or cmd == "moon" then
        local r, g, b = Compat.ParseHexColor(arg)
        if not r then
            printMsg("Usage: /moonbar " .. cmd .. " <#RRGGBB>")
            return false
        end
        local key = (cmd == "energy" and "energyColor")
            or (cmd == "glow" and "moonGlowColor")
            or "moonTint"
        DB:Set(key, { r = r, g = g, b = b })
        refreshAll()
        printMsg(cmd .. " color set to " .. Compat.ColorToHex({ r = r, g = g, b = b }) .. ".")
        return true
    elseif cmd == "spark" then
        local nextVal = not DB:Get("energySpark")
        DB:Set("energySpark", nextVal)
        refreshAll()
        printMsg("Energy spark " .. (nextVal and "enabled." or "disabled."))
        return true
    elseif cmd == "pulse" then
        local nextVal = not DB:Get("moonPulse")
        DB:Set("moonPulse", nextVal)
        refreshAll()
        printMsg("Moon glow pulse " .. (nextVal and "enabled." or "disabled."))
        return true
    elseif cmd == "empty" then
        local nextVal = not DB:Get("showEmptyOnTarget")
        DB:Set("showEmptyOnTarget", nextVal)
        refreshAll()
        printMsg("Show empty moons at 0 CP " .. (nextVal and "enabled." or "disabled."))
        return true
    elseif cmd == "reset" then
        DB:Reset()
        if MB.ComboMoons and MB.ComboMoons.IsPreviewing and MB.ComboMoons:IsPreviewing() then
            MB.ComboMoons:SetPreview(false)
        end
        refreshAll()
        printMsg("Defaults restored.")
        return true
    elseif cmd == "help" then
        printMsg("Commands: /moonbar (or /mb)")
        printMsg("  config | preview | layout <bar|portrait>")
        printMsg("  scale <0.6-2.0> | offset <x> <y> | spacing <14-68>")
        printMsg("  energy <#hex> | glow <#hex> | moon <#hex>")
        printMsg("  spark | pulse | empty | reset | help")
        return true
    end

    printMsg("Unknown command. Type /moonbar help.")
    return false
end

function Config:Init()
    _G.SLASH_MOONBAR1 = "/moonbar"
    _G.SLASH_MOONBAR2 = "/mb"
    _G.SlashCmdList = _G.SlashCmdList or {}
    _G.SlashCmdList["MOONBAR"] = function(msg)
        Config:HandleSlash(msg)
    end
end
