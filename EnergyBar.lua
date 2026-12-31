local _, MB = ...

local Compat = MB.Compat
local DB = MB.DB

local EnergyBar = {}
MB.EnergyBar = EnergyBar

local TEX_FILL = "Interface\\AddOns\\moonbar\\Media\\EnergyFill"
local TEX_GLOW = "Interface\\AddOns\\moonbar\\Media\\EnergyGlow"
local TEX_SPARK = "Interface\\AddOns\\moonbar\\Media\\EnergySpark"

local HOOKED_BARS = setmetatable({}, { __mode = "k" })
local BAR_STATE = setmetatable({}, { __mode = "k" })

local applying = false
local globalHooked = false

local function safeSetBlendMode(region, mode)
    if region and region.SetBlendMode then
        pcall(region.SetBlendMode, region, mode)
    end
end

local function safeGetColor(bar)
    if not bar or not bar.GetStatusBarColor then
        return nil
    end
    local ok, r, g, b, a = pcall(bar.GetStatusBarColor, bar)
    if not ok then
        return nil
    end
    return { r = r or 1, g = g or 1, b = b or 0, a = a or 1 }
end

local function safeGetAtlasOrTexture(bar)
    local texObj = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if not texObj then
        return nil, nil
    end
    local atlas = nil
    local texture = nil
    if texObj.GetAtlas then
        local ok, a = pcall(texObj.GetAtlas, texObj)
        if ok and type(a) == "string" and a ~= "" then
            atlas = a
        end
    end
    if texObj.GetTexture then
        local ok, t = pcall(texObj.GetTexture, texObj)
        if ok and t ~= nil and t ~= TEX_FILL then
            texture = t
        end
    end
    return atlas, texture
end

local function ensureState(bar)
    local state = BAR_STATE[bar]
    if state then
        return state
    end

    local origAtlas, origTexture = safeGetAtlasOrTexture(bar)
    state = {
        origColor = safeGetColor(bar),
        origAtlas = origAtlas,
        origTexture = origTexture,
        styled = false,
        backdrop = nil,
        glowHolder = nil,
        innerGlow = nil,
        sparkHolder = nil,
        spark = nil,
        fxTinted = false,
    }

    -- Dark obsidian-violet backdrop behind the bar fill (never resizes bar itself)
    if bar.CreateTexture then
        local bg = bar:CreateTexture(nil, "BACKGROUND", nil, -6)
        bg:SetAllPoints(bar)
        bg:SetColorTexture(0.05, 0.02, 0.09, 0.90)
        bg:Hide()
        state.backdrop = bg
    end

    if _G.CreateFrame then
        local baseLevel = (bar.GetFrameLevel and bar:GetFrameLevel()) or 1

        -- Additive cosmic inner glow overlay (nebula highlights + central beam + sparkles)
        local glowHolder = _G.CreateFrame("Frame", nil, bar)
        glowHolder:SetAllPoints(bar)
        if glowHolder.SetFrameLevel then
            glowHolder:SetFrameLevel(baseLevel + 3)
        end
        if glowHolder.EnableMouse then
            glowHolder:EnableMouse(false)
        end
        local innerGlow = glowHolder:CreateTexture(nil, "OVERLAY", nil, 1)
        innerGlow:SetTexture(TEX_GLOW)
        safeSetBlendMode(innerGlow, "ADD")
        innerGlow:Hide()
        state.glowHolder = glowHolder
        state.innerGlow = innerGlow

        -- Unclipped spark holder sitting above PlayerFrame borders so glow flare stays visible at 100%
        local sparkHolder = _G.CreateFrame("Frame", nil, bar)
        sparkHolder:SetAllPoints(bar)
        if sparkHolder.SetClipsChildren then
            sparkHolder:SetClipsChildren(false)
        end
        if sparkHolder.SetFrameLevel then
            sparkHolder:SetFrameLevel(baseLevel + 8)
        end
        if sparkHolder.EnableMouse then
            sparkHolder:EnableMouse(false)
        end
        local spark = sparkHolder:CreateTexture(nil, "OVERLAY", nil, 4)
        spark:SetTexture(TEX_SPARK)
        safeSetBlendMode(spark, "ADD")
        spark:SetSize(16, 22)
        spark:Hide()
        state.sparkHolder = sparkHolder
        state.spark = spark
    end

    BAR_STATE[bar] = state
    return state
end

local function anchorInnerGlow(bar, state)
    if not state.innerGlow then
        return
    end
    local fillTex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if not fillTex or not DB:Get("energyUseCustomTexture") or not DB:Get("energyGlow") then
        state.innerGlow:Hide()
        return
    end

    if state.glowHolder and state.glowHolder.SetFrameLevel and bar.GetFrameLevel then
        state.glowHolder:SetFrameLevel((bar:GetFrameLevel() or 1) + 3)
    end

    state.innerGlow:ClearAllPoints()
    state.innerGlow:SetAllPoints(fillTex)
    if state.innerGlow.SetHorizTile then
        pcall(state.innerGlow.SetHorizTile, state.innerGlow, false)
    end
    if state.innerGlow.SetVertTile then
        pcall(state.innerGlow.SetVertTile, state.innerGlow, false)
    end
    if state.innerGlow.SetTexCoord then
        pcall(state.innerGlow.SetTexCoord, state.innerGlow, 0, 1, 0, 1)
    end
    if not state.glowMasked and bar.ManaBarMask and state.innerGlow.AddMaskTexture then
        pcall(state.innerGlow.AddMaskTexture, state.innerGlow, bar.ManaBarMask)
        state.glowMasked = true
    end

    local ec = DB:Get("energyColor")
    local ga = Compat.Clamp(tonumber(DB:Get("energyGlowAlpha")) or 0.65, 0.0, 1.0)
    state.innerGlow:SetVertexColor(
        math.min(1.0, ec.r * 0.8 + 0.35),
        math.min(1.0, ec.g * 0.7 + 0.30),
        1.0,
        ga
    )
    state.innerGlow:Show()
end

local function anchorSpark(bar, state)
    if not state.spark then
        return
    end
    local fillTex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if not fillTex or not DB:Get("energySpark") then
        state.spark:Hide()
        return
    end

    local height = (bar.GetHeight and bar:GetHeight()) or 12
    if Compat.IsSecret(height) or type(height) ~= "number" or height <= 0 then
        height = 12
    end

    if state.sparkHolder and state.sparkHolder.SetFrameLevel and bar.GetFrameLevel then
        state.sparkHolder:SetFrameLevel((bar:GetFrameLevel() or 1) + 8)
    end

    state.spark:SetSize(math.max(14, math.floor(height * 1.4)), math.max(18, math.floor(height * 1.9)))
    state.spark:ClearAllPoints()
    state.spark:SetPoint("CENTER", fillTex, "RIGHT", -1, 0)

    local sc = DB:Get("energySparkColor")
    state.spark:SetVertexColor(sc.r, sc.g, sc.b, 1)
    state.spark:Show()
end

local function tintBarEffects(bar, state)
    local ec = DB:Get("energyColor")
    local targets = {
        bar.FullPowerFrame,
        bar.FeedbackFrame,
    }
    for _, frame in ipairs(targets) do
        if frame then
            local regions = { frame.PulseFrame, frame.SpikeFrame, frame.Flash, frame.BarTexture }
            for _, sub in ipairs(regions) do
                if sub and sub.SetVertexColor then
                    pcall(sub.SetVertexColor, sub, ec.r, ec.g, ec.b)
                end
            end
            if frame.GetRegions then
                local ok, list = pcall(function() return { frame:GetRegions() } end)
                if ok and type(list) == "table" then
                    for _, reg in ipairs(list) do
                        if reg and reg.SetVertexColor then
                            pcall(reg.SetVertexColor, reg, ec.r, ec.g, ec.b)
                        end
                    end
                end
            end
        end
    end
    state.fxTinted = true
end

local function isEnergyActive(bar)
    if not DB:Get("enabled") then
        return false
    end
    if bar ~= Compat.GetPlayerManaBar() and not DB:Get("stylePersonalResource") then
        return false
    end
    local powerType = Compat.GetPlayerPowerType()
    if powerType == nil then
        return false
    end
    return powerType == Compat.POWER_TYPE_ENERGY
end

function EnergyBar:RestoreBar(bar)
    local state = BAR_STATE[bar]
    if not state or not state.styled then
        return
    end
    if applying then
        return
    end
    applying = true

    if state.backdrop then
        state.backdrop:Hide()
    end
    if state.innerGlow then
        state.innerGlow:Hide()
    end
    if state.spark then
        state.spark:Hide()
    end

    if state.origAtlas and bar.SetStatusBarAtlas then
        pcall(bar.SetStatusBarAtlas, bar, state.origAtlas)
    elseif state.origTexture and bar.SetStatusBarTexture then
        pcall(bar.SetStatusBarTexture, bar, state.origTexture)
    end

    if state.origColor and bar.SetStatusBarColor then
        pcall(bar.SetStatusBarColor, bar, state.origColor.r, state.origColor.g, state.origColor.b, state.origColor.a or 1)
    end

    state.styled = false
    applying = false
end

function EnergyBar:ApplyToBar(bar)
    if not bar then
        return
    end
    if applying then
        return
    end

    local state = ensureState(bar)

    if not isEnergyActive(bar) then
        self:RestoreBar(bar)
        return
    end

    applying = true

    if DB:Get("energyUseCustomTexture") and bar.SetStatusBarTexture then
        pcall(bar.SetStatusBarTexture, bar, TEX_FILL)
        -- Reset atlas UV crop & tiling left behind by Blizzard's sprite-sheet atlas
        local fillTex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
        if fillTex then
            if fillTex.SetHorizTile then
                pcall(fillTex.SetHorizTile, fillTex, false)
            end
            if fillTex.SetVertTile then
                pcall(fillTex.SetVertTile, fillTex, false)
            end
            if fillTex.SetTexCoord then
                pcall(fillTex.SetTexCoord, fillTex, 0, 1, 0, 1)
            end
        end
    elseif not DB:Get("energyUseCustomTexture") then
        if state.origAtlas and bar.SetStatusBarAtlas then
            pcall(bar.SetStatusBarAtlas, bar, state.origAtlas)
        elseif state.origTexture and bar.SetStatusBarTexture then
            pcall(bar.SetStatusBarTexture, bar, state.origTexture)
        end
    end

    local ec = DB:Get("energyColor")
    if bar.SetStatusBarColor then
        pcall(bar.SetStatusBarColor, bar, ec.r, ec.g, ec.b, 1)
    end

    if state.backdrop then
        state.backdrop:Show()
    end

    anchorInnerGlow(bar, state)
    anchorSpark(bar, state)
    tintBarEffects(bar, state)

    state.styled = true
    applying = false
end

local function hookBar(bar)
    if not bar or HOOKED_BARS[bar] then
        return
    end
    HOOKED_BARS[bar] = true
    ensureState(bar)

    local hooksecurefunc = _G.hooksecurefunc
    if not hooksecurefunc then
        return
    end

    if bar.SetStatusBarColor then
        hooksecurefunc(bar, "SetStatusBarColor", function(selfBar)
            if applying then return end
            if isEnergyActive(selfBar) then
                EnergyBar:ApplyToBar(selfBar)
            end
        end)
    end

    if bar.SetStatusBarAtlas then
        hooksecurefunc(bar, "SetStatusBarAtlas", function(selfBar, atlas)
            if applying then return end
            local state = BAR_STATE[selfBar]
            if isEnergyActive(selfBar) then
                if DB:Get("energyUseCustomTexture") then
                    if state and type(atlas) == "string" and atlas ~= "" then
                        state.origAtlas = atlas
                    end
                    EnergyBar:ApplyToBar(selfBar)
                else
                    EnergyBar:ApplyToBar(selfBar)
                end
            elseif state and type(atlas) == "string" and atlas ~= "" then
                state.origAtlas = atlas
            end
        end)
    end

    if bar.SetStatusBarTexture then
        hooksecurefunc(bar, "SetStatusBarTexture", function(selfBar, tex)
            if applying then return end
            if isEnergyActive(selfBar) and tex ~= TEX_FILL and DB:Get("energyUseCustomTexture") then
                EnergyBar:ApplyToBar(selfBar)
            end
        end)
    end
end

function EnergyBar:Apply()
    local mainBar = Compat.GetPlayerManaBar()
    if mainBar then
        hookBar(mainBar)
        self:ApplyToBar(mainBar)
    end

    local prBar = Compat.GetPersonalResourceManaBar()
    if prBar then
        hookBar(prBar)
        if DB:Get("stylePersonalResource") then
            self:ApplyToBar(prBar)
        else
            self:RestoreBar(prBar)
        end
    end
end

function EnergyBar:Init()
    self:Apply()

    if not globalHooked and _G.hooksecurefunc and _G.UnitFrameManaBar_UpdateType then
        globalHooked = true
        _G.hooksecurefunc("UnitFrameManaBar_UpdateType", function(manaBar)
            if not manaBar then return end
            local mainBar = Compat.GetPlayerManaBar()
            local prBar = Compat.GetPersonalResourceManaBar()
            if manaBar == mainBar or manaBar == prBar then
                hookBar(manaBar)
                EnergyBar:ApplyToBar(manaBar)
            end
        end)
    end
end
