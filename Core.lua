local addonName, MB = ...

local Compat = MB.Compat
local DB = MB.DB
local EnergyBar = MB.EnergyBar
local ComboMoons = MB.ComboMoons
local Config = MB.Config

local function printRogueOnly()
    if _G.print then
        _G.print("|cffc099ff[Moonbar]|r Active on Rogues only.")
    end
end

-- Rogue-only gate: on any other class, do not hook Blizzard frames or register combat/unit events.
if not Compat.IsRogue() then
    _G.SLASH_MOONBAR1 = "/moonbar"
    _G.SLASH_MOONBAR2 = "/mb"
    _G.SlashCmdList = _G.SlashCmdList or {}
    _G.SlashCmdList["MOONBAR"] = printRogueOnly
    return
end

local eventFrame = _G.CreateFrame and _G.CreateFrame("Frame", "MoonbarEventFrame")
if not eventFrame then
    return
end

local initializedUI = false

local function initUI()
    if initializedUI then
        EnergyBar:Apply()
        ComboMoons:HideBlizzardFrames()
        ComboMoons:Update()
        return
    end
    initializedUI = true
    DB:Init()
    Config:Init()
    EnergyBar:Init()
    ComboMoons:Init()
end

Compat.SafeRegisterEvent(eventFrame, "ADDON_LOADED")
Compat.SafeRegisterEvent(eventFrame, "PLAYER_LOGIN")
Compat.SafeRegisterEvent(eventFrame, "PLAYER_ENTERING_WORLD")
Compat.SafeRegisterEvent(eventFrame, "UNIT_POWER_UPDATE")
Compat.SafeRegisterEvent(eventFrame, "UNIT_POWER_FREQUENT")
Compat.SafeRegisterEvent(eventFrame, "UNIT_MAXPOWER")
Compat.SafeRegisterEvent(eventFrame, "UNIT_DISPLAYPOWER")
Compat.SafeRegisterEvent(eventFrame, "UPDATE_SHAPESHIFT_FORM")
Compat.SafeRegisterEvent(eventFrame, "PLAYER_TARGET_CHANGED")
Compat.SafeRegisterEvent(eventFrame, "PLAYER_REGEN_DISABLED")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName or arg1 == "moonbar" then
            DB:Init()
            Config:Init()
        end
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        initUI()
    elseif event == "UNIT_DISPLAYPOWER" or event == "UPDATE_SHAPESHIFT_FORM" then
        if event == "UPDATE_SHAPESHIFT_FORM" or arg1 == "player" then
            EnergyBar:Apply()
            ComboMoons:Update()
        end
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
        if arg1 == "player" then
            if ComboMoons:IsPreviewing() then
                ComboMoons:Update(4)
            else
                ComboMoons:Update()
            end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if ComboMoons:IsPreviewing() then
            ComboMoons:Update(4)
        else
            ComboMoons:Update()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ComboMoons:IsPreviewing() then
            ComboMoons:SetPreview(false)
        end
    end
end)
