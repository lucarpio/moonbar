local _, MB = ...

local Compat = {}
MB.Compat = Compat

local issecretvalue = _G.issecretvalue or function() return false end

Compat.POWER_TYPE_ENERGY = (_G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Energy) or 3
Compat.POWER_TYPE_COMBO_POINTS = (_G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.ComboPoints) or 4

function Compat.IsSecret(val)
    return issecretvalue(val) == true
end

function Compat.IsInCombat()
    return (_G.InCombatLockdown and _G.InCombatLockdown() == true) or false
end

function Compat.IsRogue()
    if not _G.UnitClass then
        return false
    end
    local _, classFile = _G.UnitClass("player")
    if Compat.IsSecret(classFile) or type(classFile) ~= "string" then
        return false
    end
    return classFile == "ROGUE"
end

function Compat.GetPlayerPowerType()
    if not _G.UnitPowerType then
        return nil
    end
    local ok, powerType = pcall(_G.UnitPowerType, "player")
    if not ok or Compat.IsSecret(powerType) or type(powerType) ~= "number" then
        return nil
    end
    return powerType
end

function Compat.GetMaxComboPoints()
    if _G.UnitPowerMax then
        local ok, maxPts = pcall(_G.UnitPowerMax, "player", Compat.POWER_TYPE_COMBO_POINTS)
        if ok and not Compat.IsSecret(maxPts) and type(maxPts) == "number" and maxPts >= 1 then
            if maxPts > 10 then
                maxPts = 10
            end
            return math.floor(maxPts)
        end
    end
    local fallback = _G.MAX_COMBO_POINTS
    if type(fallback) == "number" and fallback >= 1 then
        return math.floor(math.min(fallback, 10))
    end
    return 5
end

function Compat.GetComboPoints()
    -- Primary: Classic/Forever target-bound combo points API
    if _G.GetComboPoints then
        local ok, cp = pcall(_G.GetComboPoints, "player", "target")
        if ok and not Compat.IsSecret(cp) and type(cp) == "number" then
            if cp < 0 then cp = 0 end
            return math.floor(cp)
        end
    end
    -- Secondary: Unified UnitPower API (non-secret for secondary class resources in 12.0)
    if _G.UnitPower then
        local ok, cp = pcall(_G.UnitPower, "player", Compat.POWER_TYPE_COMBO_POINTS)
        if ok and not Compat.IsSecret(cp) and type(cp) == "number" then
            if cp < 0 then cp = 0 end
            return math.floor(cp)
        end
    end
    -- Both unavailable or unexpectedly returned a secret value
    return nil
end

function Compat.CanAttackTarget()
    if not _G.UnitExists then
        return false
    end
    local okExists, exists = pcall(_G.UnitExists, "target")
    if not okExists or Compat.IsSecret(exists) or exists ~= true then
        return false
    end
    if not _G.UnitCanAttack then
        return false
    end
    local okAtk, canAtk = pcall(_G.UnitCanAttack, "player", "target")
    if not okAtk or Compat.IsSecret(canAtk) then
        return false
    end
    return canAtk == true
end

function Compat.SafeRegisterEvent(frame, event)
    if not frame or not frame.RegisterEvent or type(event) ~= "string" then
        return false
    end
    local ok = pcall(frame.RegisterEvent, frame, event)
    return ok == true
end

function Compat.GetPlayerManaBar()
    local pf = _G.PlayerFrame
    if pf then
        local content = pf.PlayerFrameContent
        local main = content and content.PlayerFrameContentMain
        local area = main and main.ManaBarArea
        if area and area.ManaBar then
            return area.ManaBar
        end
        if pf.manabar then
            return pf.manabar
        end
    end
    return _G.PlayerFrameManaBar or nil
end

function Compat.GetPersonalResourceManaBar()
    if _G.ClassNameplateManaBarFrame then
        return _G.ClassNameplateManaBarFrame
    end
    if _G.NamePlateDriverFrame and _G.NamePlateDriverFrame.classNamePlatePowerBar then
        return _G.NamePlateDriverFrame.classNamePlatePowerBar
    end
    return nil
end

function Compat.GetTargetBarAnchor()
    local tf = _G.TargetFrame
    if tf then
        local content = tf.TargetFrameContent
        local main = content and content.TargetFrameContentMain
        if main then
            if main.ReputationColor then
                return main.ReputationColor, 0
            end
            if main.HealthBarsContainer then
                return main.HealthBarsContainer, 0
            end
        end
    end
    if _G.TargetFrameNameBackground then
        return _G.TargetFrameNameBackground, 0
    end
    if _G.TargetFrameHealthBar then
        return _G.TargetFrameHealthBar, 0
    end
    if tf then
        return tf, -28
    end
    return nil, 0
end

function Compat.GetBlizzardComboFrames()
    local candidates = {
        _G.ComboFrame,
        _G.TargetFrame and _G.TargetFrame.ComboFrame,
        _G.RogueComboPointBarFrame,
        _G.ComboPointPlayerFrame,
    }
    local out = {}
    local seen = {}
    for _, frame in ipairs(candidates) do
        if frame and not seen[frame] then
            seen[frame] = true
            out[#out + 1] = frame
        end
    end
    return out
end

function Compat.GetTargetPortraitAnchor()
    local tf = _G.TargetFrame
    if tf then
        local container = tf.TargetFrameContainer
        if container and container.Portrait then
            return container.Portrait, 0, 0
        end
        if tf.portrait then
            return tf.portrait, 0, 0
        end
    end
    if _G.TargetFramePortrait then
        return _G.TargetFramePortrait, 0, 0
    end
    if tf then
        return tf, 60, 0
    end
    return nil, 0, 0
end

function Compat.SetSmoothTexture(tex, path)
    if not tex or not tex.SetTexture then
        return
    end
    local ok = pcall(tex.SetTexture, tex, path, "CLAMPTOEDGE", "CLAMPTOEDGE", "TRILINEAR")
    if not ok then
        pcall(tex.SetTexture, tex, path)
    end
    if tex.SetSnapToPixelGrid then
        pcall(tex.SetSnapToPixelGrid, tex, false)
    end
    if tex.SetTexelSnappingBias then
        pcall(tex.SetTexelSnappingBias, tex, 0)
    end
end

function Compat.Clamp(val, lo, hi)
    if val < lo then return lo end
    if val > hi then return hi end
    return val
end

function Compat.ParseHexColor(hex)
    if type(hex) ~= "string" then
        return nil
    end
    local clean = hex:gsub("^%s+", ""):gsub("%s+$", "")
    clean = clean:gsub("^#", "")
    clean = clean:gsub("^0[xX]", "")
    if #clean == 3 then
        local r = clean:sub(1, 1)
        local g = clean:sub(2, 2)
        local b = clean:sub(3, 3)
        clean = r .. r .. g .. g .. b .. b
    end
    if #clean ~= 6 or not clean:match("^[0-9a-fA-F]+$") then
        return nil
    end
    local r = tonumber(clean:sub(1, 2), 16) / 255
    local g = tonumber(clean:sub(3, 4), 16) / 255
    local b = tonumber(clean:sub(5, 6), 16) / 255
    return r, g, b
end

function Compat.ColorToHex(color)
    if type(color) ~= "table" then
        return "#FFFFFF"
    end
    local r = math.floor(Compat.Clamp(tonumber(color.r) or 1, 0, 1) * 255 + 0.5)
    local g = math.floor(Compat.Clamp(tonumber(color.g) or 1, 0, 1) * 255 + 0.5)
    local b = math.floor(Compat.Clamp(tonumber(color.b) or 1, 0, 1) * 255 + 0.5)
    return string.format("#%02X%02X%02X", r, g, b)
end

function Compat.OpenColorPicker(r, g, b, onChange, onCancel)
    local cpf = _G.ColorPickerFrame
    if not cpf then
        return false
    end

    local prevR, prevG, prevB = r or 1, g or 1, b or 1

    if cpf.SetupColorPickerAndShow then
        local info = {
            r = prevR,
            g = prevG,
            b = prevB,
            hasOpacity = false,
            swatchFunc = function()
                if onChange then
                    local nr, ng, nb = cpf:GetColorRGB()
                    onChange(nr, ng, nb)
                end
            end,
            cancelFunc = function(prev)
                if onCancel then
                    if type(prev) == "table" then
                        onCancel(prev.r or prevR, prev.g or prevG, prev.b or prevB)
                    else
                        onCancel(prevR, prevG, prevB)
                    end
                end
            end,
        }
        cpf:SetupColorPickerAndShow(info)
        return true
    end

    -- Legacy ColorPickerFrame fallback
    cpf.hasOpacity = false
    cpf.previousValues = { r = prevR, g = prevG, b = prevB }
    cpf.func = function()
        if onChange then
            local nr, ng, nb = cpf:GetColorRGB()
            onChange(nr, ng, nb)
        end
    end
    cpf.opacityFunc = nil
    cpf.cancelFunc = function(prev)
        if onCancel then
            if type(prev) == "table" then
                onCancel(prev.r or prevR, prev.g or prevG, prev.b or prevB)
            else
                onCancel(prevR, prevG, prevB)
            end
        end
    end
    if cpf.SetColorRGB then
        cpf:SetColorRGB(prevR, prevG, prevB)
    end
    if cpf.Show then
        cpf:Show()
    end
    return true
end
