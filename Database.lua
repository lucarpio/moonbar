local _, MB = ...

local DB = {}
MB.DB = DB

local DEFAULTS = {
    enabled = true,
    energyColor = { r = 0.72, g = 0.22, b = 1.00 },
    energyGlow = true,
    energyGlowAlpha = 0.65,
    energySpark = true,
    energySparkColor = { r = 0.94, g = 0.72, b = 1.00 },
    energyUseCustomTexture = true,
    moonLayout = "bar",
    moonScale = 1.0,
    moonOffsetX = 0,
    moonOffsetY = 4,
    moonArcHeight = 0,
    moonSpacing = 30,
    moonTint = { r = 0.94, g = 0.95, b = 1.00 },
    moonGlowColor = { r = 0.58, g = 0.28, b = 1.00 },
    moonGlowIntensity = 0.95,
    moonPulse = true,
    moonGainFlash = true,
    showEmptyOnTarget = true,
    stylePersonalResource = true,
}

local function deepCopy(src)
    if type(src) ~= "table" then
        return src
    end
    local out = {}
    for k, v in pairs(src) do
        out[k] = deepCopy(v)
    end
    return out
end

local function mergeDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            target[k] = deepCopy(v)
        elseif type(v) == "table" and type(target[k]) == "table" then
            mergeDefaults(target[k], v)
        end
    end
end

function DB:GetDefaults()
    return deepCopy(DEFAULTS)
end

function DB:Init()
    if type(_G.MoonbarDB) ~= "table" then
        _G.MoonbarDB = {}
    end
    mergeDefaults(_G.MoonbarDB, DEFAULTS)

    if type(_G.MoonbarCharDB) ~= "table" then
        _G.MoonbarCharDB = {}
    end

    self.profile = _G.MoonbarDB
    return self.profile
end

function DB:EnsureProfile()
    if not self.profile then
        self:Init()
    end
    return self.profile
end

function DB:Get(key)
    local profile = self:EnsureProfile()
    local val = profile[key]
    if val == nil then
        return deepCopy(DEFAULTS[key])
    end
    return val
end

function DB:Set(key, val)
    local profile = self:EnsureProfile()
    if type(val) == "table" then
        profile[key] = deepCopy(val)
    else
        profile[key] = val
    end
    return profile[key]
end

function DB:Reset()
    _G.MoonbarDB = deepCopy(DEFAULTS)
    self.profile = _G.MoonbarDB
    return self.profile
end
