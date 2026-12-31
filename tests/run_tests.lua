-- Offline Lua unit tests for Moonbar (Lua 5.1 - 5.4 compatible)
-- Run with: lua tests/run_tests.lua

local realPrint = print

local function Assert(cond, msg)
    if not cond then
        error("ASSERTION FAILED: " .. tostring(msg), 2)
    end
end

local function AssertEq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("ASSERTION FAILED (%s): expected [%s], got [%s]",
            tostring(msg), tostring(expected), tostring(actual)), 2)
    end
end

local function AssertNear(actual, expected, eps, msg)
    eps = eps or 0.005
    if math.abs(actual - expected) > eps then
        error(string.format("ASSERTION FAILED (%s): expected ~%s, got %s",
            tostring(msg), tostring(expected), tostring(actual)), 2)
    end
end

local SECRET_TOKEN = {}

local function createWorld(opts)
    opts = opts or {}
    local world = {
        class = opts.class or "ROGUE",
        powerType = opts.powerType ~= nil and opts.powerType or 3,
        comboPoints = opts.comboPoints or 0,
        maxComboPoints = opts.maxComboPoints or 5,
        inCombat = opts.inCombat or false,
        canAttack = (opts.canAttack == nil) and true or opts.canAttack,
        targetExists = (opts.targetExists == nil) and true or opts.targetExists,
        targetShown = (opts.targetShown == nil) and true or opts.targetShown,
        secretCombo = opts.secretCombo or false,
        secretPowerType = opts.secretPowerType or false,
        secretEnergy = opts.secretEnergy or false,
        prints = {},
        frames = {},
        hooks = {},
        colorHookCalls = 0,
        missingEvents = { UNIT_POWER_FREQUENT = opts.missingFrequentEvent or false },
    }

    local function installHooks(target, key)
        local list = world.hooks[target]
        if not list then
            list = {}
            world.hooks[target] = list
        end
        if not list[key] then
            local orig = target[key]
            local callbacks = {}
            list[key] = callbacks
            target[key] = function(...)
                local r1, r2, r3, r4
                if orig then
                    r1, r2, r3, r4 = orig(...)
                end
                for i = 1, #callbacks do
                    callbacks[i](...)
                end
                return r1, r2, r3, r4
            end
        end
        return list[key]
    end

    local function makeAnimGroup()
        local g = {
            _playing = false,
            _playCount = 0,
            _loop = nil,
            _anims = {},
            _scripts = {},
        }
        function g:SetLooping(mode) self._loop = mode end
        function g:CreateAnimation(kind)
            local a = { _kind = kind }
            function a:SetFromAlpha(v) self._from = v end
            function a:SetToAlpha(v) self._to = v end
            function a:SetScaleFrom(x, y) self._sx0, self._sy0 = x, y end
            function a:SetScaleTo(x, y) self._sx1, self._sy1 = x, y end
            function a:SetScale(x, y) self._sx, self._sy = x, y end
            function a:SetDuration(d) self._dur = d end
            function a:SetOrder(o) self._order = o end
            function a:SetSmoothing(s) self._smooth = s end
            self._anims[#self._anims + 1] = a
            return a
        end
        function g:SetScript(ev, fn) self._scripts[ev] = fn end
        function g:Play()
            self._playing = true
            self._playCount = self._playCount + 1
            if self._scripts.OnPlay then self._scripts.OnPlay(self) end
        end
        function g:Finish()
            self._playing = false
            if self._scripts.OnFinished then self._scripts.OnFinished(self) end
        end
        function g:Stop()
            self._playing = false
            if self._scripts.OnStop then self._scripts.OnStop(self) end
        end
        function g:IsPlaying() return self._playing end
        return g
    end

    local function makeRegion(kind, parent)
        local r = {
            _type = kind,
            _parent = parent,
            _shown = true,
            _alpha = 1,
            _tex = nil,
            _atlas = nil,
            _color = nil,
            _vertex = { 1, 1, 1, 1 },
            _points = {},
            _w = 0,
            _h = 0,
            _blend = "BLEND",
        }
        function r:GetObjectType() return self._type end
        function r:Show() self._shown = true end
        function r:Hide() self._shown = false end
        function r:IsShown() return self._shown end
        function r:SetAlpha(a) self._alpha = a end
        function r:GetAlpha() return self._alpha end
        function r:SetSize(w, h) self._w, self._h = w, h end
        function r:SetWidth(w) self._w = w end
        function r:SetHeight(h) self._h = h end
        function r:GetHeight() return self._h end
        function r:GetWidth() return self._w end
        function r:SetAllPoints(p) self._allPoints = p end
        function r:ClearAllPoints() self._points = {} end
        function r:SetPoint(...) self._points[#self._points + 1] = { ... } end
        function r:SetTexture(t) self._tex = t; self._atlas = nil; self._color = nil end
        function r:GetTexture() return self._tex end
        function r:SetAtlas(a) self._atlas = a; self._tex = nil end
        function r:GetAtlas() return self._atlas end
        function r:SetColorTexture(cr, cg, cb, ca) self._color = { cr, cg, cb, ca or 1 }; self._tex = nil end
        function r:SetVertexColor(cr, cg, cb, ca) self._vertex = { cr, cg, cb, ca or 1 } end
        function r:GetVertexColor() return self._vertex[1], self._vertex[2], self._vertex[3], self._vertex[4] end
        function r:SetBlendMode(m) self._blend = m end
        function r:GetBlendMode() return self._blend end
        function r:SetText(t) self._text = t end
        function r:GetText() return self._text end
        function r:SetTextColor(cr, cg, cb, ca) self._textColor = { cr, cg, cb, ca or 1 } end
        function r:SetTexCoord(l, ri, t, b) self._texCoord = { l, ri, t, b } end
        function r:GetTexCoord()
            if not self._texCoord then return nil end
            return self._texCoord[1], self._texCoord[2], self._texCoord[3], self._texCoord[4]
        end
        function r:SetHorizTile(v) self._horizTile = v end
        function r:SetVertTile(v) self._vertTile = v end
        function r:SetSnapToPixelGrid(v) self._snap = v end
        function r:SetTexelSnappingBias(v) self._bias = v end
        function r:CreateAnimationGroup() return makeAnimGroup() end
        return r
    end

    local function makeFrame(frameType, name, parent, template)
        local f = {
            _type = frameType or "Frame",
            _name = name,
            _parent = parent,
            _template = template,
            _shown = true,
            _alpha = 1,
            _level = parent and (parent._level + 1) or 1,
            _w = 120,
            _h = 12,
            _regions = {},
            _children = {},
            _scripts = {},
            _events = {},
            _points = {},
            _clips = false,
            _enabled = true,
            _mouse = false,
            _barColor = { 1, 1, 0, 1 },
            _value = 0,
            _min = 0,
            _max = 100,
        }
        if parent and parent._children then
            parent._children[#parent._children + 1] = f
        end
        function f:GetObjectType() return self._type end
        function f:Show() self._shown = true end
        function f:Hide()
            local wasShown = self._shown
            self._shown = false
            if wasShown and self._scripts.OnHide then
                self._scripts.OnHide(self)
            end
        end
        function f:IsShown() return self._shown end
        function f:SetAlpha(a) self._alpha = a end
        function f:GetAlpha() return self._alpha end
        function f:SetParent(p) self._parent = p end
        function f:GetParent() return self._parent end
        function f:SetSize(w, h) self._w, self._h = w, h end
        function f:GetWidth() return self._w end
        function f:GetHeight() return self._h end
        function f:SetFrameLevel(l) self._level = l end
        function f:GetFrameLevel() return self._level end
        function f:SetFrameStrata(s) self._strata = s end
        function f:SetClipsChildren(v) self._clips = v end
        function f:SetAllPoints(p) self._allPoints = p end
        function f:ClearAllPoints() self._points = {} end
        function f:SetPoint(...) self._points[#self._points + 1] = { ... } end
        function f:GetPoint(i)
            local p = self._points[i or 1]
            if not p then return nil end
            return p[1], p[2], p[3], p[4], p[5]
        end
        function f:SetMovable(v) self._movable = v end
        function f:EnableMouse(v) self._mouse = v end
        function f:EnableMouseWheel(v) self._mouseWheel = v end
        function f:RegisterForClicks(...) self._clicks = { ... } end
        function f:Enable() self._enabled = true end
        function f:Disable() self._enabled = false end
        function f:IsEnabled() return self._enabled end
        function f:SetOrientation(o) self._orient = o end
        function f:SetThumbTexture(t) self._thumbTex = t end
        function f:GetThumbTexture() return self._thumbTex end
        function f:RegisterForDrag() end
        function f:StartMoving() end
        function f:StopMovingOrSizing() end
        function f:SetBackdrop(bd) self._backdrop = bd end
        function f:SetBackdropColor(...) self._bdColor = { ... } end
        function f:SetBackdropBorderColor(...) self._bdBorder = { ... } end
        function f:SetScript(ev, fn) self._scripts[ev] = fn end
        function f:GetScript(ev) return self._scripts[ev] end
        function f:RegisterEvent(ev)
            if world.missingEvents[ev] then
                error("Attempt to register unknown event: " .. ev, 2)
            end
            self._events[ev] = true
        end
        function f:UnregisterEvent(ev) self._events[ev] = nil end
        function f:CreateTexture()
            local t = makeRegion("Texture", self)
            self._regions[#self._regions + 1] = t
            return t
        end
        function f:CreateFontString()
            local fs = makeRegion("FontString", self)
            self._regions[#self._regions + 1] = fs
            return fs
        end
        function f:GetRegions()
            return table.unpack and table.unpack(self._regions) or unpack(self._regions)
        end
        function f:CreateAnimationGroup() return makeAnimGroup() end
        function f:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
        function f:SetValueStep(s) self._step = s end
        function f:SetObeyStepOnDrag() end
        function f:SetValue(v)
            self._value = v
            if self._scripts.OnValueChanged then
                self._scripts.OnValueChanged(self, v)
            end
        end
        function f:GetValue() return self._value end

        local fillTex = makeRegion("Texture", f)
        fillTex:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Energy")
        f._fillTex = fillTex
        function f:GetStatusBarTexture() return self._fillTex end
        function f:SetStatusBarTexture(t) self._fillTex:SetTexture(t) end
        function f:SetStatusBarAtlas(a) self._fillTex:SetAtlas(a) end
        function f:SetStatusBarColor(r, g, b, a)
            world.colorHookCalls = world.colorHookCalls + 1
            self._barColor = { r, g, b, a or 1 }
        end
        function f:GetStatusBarColor()
            return self._barColor[1], self._barColor[2], self._barColor[3], self._barColor[4]
        end

        if name then
            _G[name] = f
            world.frames[name] = f
        end
        return f
    end

    _G.MoonbarDB = nil
    _G.MoonbarCharDB = nil
    _G.UISpecialFrames = {}
    _G.SlashCmdList = {}
    _G.SLASH_MOONBAR1 = nil
    _G.SLASH_MOONBAR2 = nil
    _G.Enum = { PowerType = { Mana = 0, Rage = 1, Focus = 2, Energy = 3, ComboPoints = 4 } }
    _G.MAX_COMBO_POINTS = 5
    _G.BackdropTemplateMixin = {}
    -- Intentionally DO NOT define XML templates to simulate WoW Forever/12.0 environment!
    _G.OptionsSliderTemplate = nil
    _G.UICheckButtonTemplate = nil
    _G.UIPanelCloseButton = nil

    _G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[#parts + 1] = tostring(select(i, ...))
        end
        world.prints[#world.prints + 1] = table.concat(parts, " ")
    end

    _G.issecretvalue = function(v)
        return v == SECRET_TOKEN
    end

    _G.InCombatLockdown = function()
        return world.inCombat
    end

    _G.UnitClass = function()
        return world.class, world.class
    end

    _G.UnitPowerType = function()
        if world.secretPowerType then
            return SECRET_TOKEN
        end
        return world.powerType
    end

    _G.UnitPower = function(_, pType)
        if pType == 4 then
            if world.secretCombo then return SECRET_TOKEN end
            return world.comboPoints
        end
        if world.secretEnergy then return SECRET_TOKEN end
        return 85
    end

    _G.UnitPowerMax = function(_, pType)
        if pType == 4 then
            return world.maxComboPoints
        end
        return 100
    end

    _G.GetComboPoints = function()
        if world.secretCombo then
            return SECRET_TOKEN
        end
        return world.comboPoints
    end

    _G.UnitExists = function() return world.targetExists end
    _G.UnitCanAttack = function() return world.canAttack end

    _G.hooksecurefunc = function(a, b, c)
        if type(a) == "string" then
            local cbs = installHooks(_G, a)
            cbs[#cbs + 1] = b
        else
            local cbs = installHooks(a, b)
            cbs[#cbs + 1] = c
        end
    end

    _G.CreateFrame = makeFrame

    _G.UIParent = makeFrame("Frame", "UIParent")
    local manaBar = makeFrame("StatusBar", "PlayerFrameManaBar")
    manaBar:SetSize(124, 12)
    manaBar:SetStatusBarColor(1, 1, 0, 1)
    _G.PlayerFrame = {
        PlayerFrameContent = {
            PlayerFrameContentMain = {
                ManaBarArea = {
                    ManaBar = manaBar,
                },
            },
        },
        manabar = manaBar,
    }
    world.manaBar = manaBar

    local prBar = makeFrame("StatusBar", "ClassNameplateManaBarFrame")
    prBar:SetSize(110, 10)
    prBar:SetStatusBarColor(1, 1, 0, 1)
    world.prBar = prBar

    _G.UnitFrameManaBar_UpdateType = function(bar)
        if bar and bar.SetStatusBarColor then
            if world.powerType == 3 then
                bar:SetStatusBarColor(1, 1, 0, 1)
            else
                bar:SetStatusBarColor(0, 0.5, 1, 1)
            end
        end
    end

    local tf = makeFrame("Frame", "TargetFrame", _G.UIParent)
    if not world.targetShown then tf:Hide() end
    local repColor = makeFrame("Frame", nil, tf)
    repColor:SetSize(126, 18)
    local portrait = makeFrame("Frame", "TargetFramePortrait", tf)
    portrait:SetSize(64, 64)
    tf.TargetFrameContent = {
        TargetFrameContentMain = {
            ReputationColor = repColor,
        },
    }
    tf.TargetFrameContainer = {
        Portrait = portrait,
    }
    world.targetFrame = tf
    world.repColor = repColor
    world.portrait = portrait

    local cf = makeFrame("Frame", "ComboFrame", tf)
    cf:Hide()
    cf.ComboPoints = {}
    for i = 1, 5 do
        local pt = makeFrame("Frame", "ComboPoint" .. i, cf)
        local bgTex = pt:CreateTexture()
        bgTex:SetTexture("Interface\\ComboFrame\\ComboPoint")
        local hlTex = pt:CreateTexture()
        hlTex:SetTexture("Interface\\ComboFrame\\ComboPointHighlight")
        hlTex:Hide()
        hlTex:SetAlpha(0)
        local shineTex = pt:CreateTexture()
        shineTex:SetTexture("Interface\\ComboFrame\\ComboPointShine")
        shineTex:Hide()
        pt.Highlight = hlTex
        pt.Shine = shineTex
        _G["ComboPoint" .. i .. "Highlight"] = hlTex
        _G["ComboPoint" .. i .. "Shine"] = shineTex
        cf.ComboPoints[i] = pt
    end
    world.comboFrame = cf

    _G.ComboFrame_Update = function()
        if world.secretCombo then
            cf:Show()
            cf:SetAlpha(1)
            return
        end
        if world.comboPoints > 0 then
            cf:Show()
            cf:SetAlpha(1)
            for i = 1, 5 do
                local hl = cf.ComboPoints[i].Highlight
                if i <= world.comboPoints then
                    hl:Show()
                    hl:SetAlpha(1)
                else
                    hl:Hide()
                    hl:SetAlpha(0)
                end
            end
        else
            cf:Hide()
        end
    end

    local ns = {}
    world.ns = ns
    world.fireEvent = function(event, arg1)
        local ef = _G.MoonbarEventFrame
        if ef and ef._scripts.OnEvent and ef._events[event] then
            ef._scripts.OnEvent(ef, event, arg1)
        end
    end

    local files = {
        "Compat.lua",
        "Database.lua",
        "EnergyBar.lua",
        "ComboMoons.lua",
        "Config.lua",
        "Core.lua",
    }
    for _, file in ipairs(files) do
        local chunk, err = loadfile(file)
        if not chunk then
            error("Failed to load " .. file .. ": " .. tostring(err))
        end
        chunk("moonbar", ns)
    end

    return world
end

local function findOverlayTexture(bar, texPath)
    for _, child in ipairs(bar._children) do
        for _, reg in ipairs(child._regions) do
            if reg._type == "Texture" and reg._tex == texPath then
                return reg, child
            end
        end
    end
    return nil, nil
end

local passed = 0
local function test(name, fn)
    local ok, err = pcall(fn)
    _G.print = realPrint
    if not ok then
        error(err, 0)
    end
    passed = passed + 1
    realPrint("  [PASS] " .. name)
end

realPrint("Running Moonbar unit tests...")

test("Non-Rogue does not hook or modify ManaBar or ComboFrame", function()
    local w = createWorld({ class = "WARRIOR", powerType = 1 })
    AssertEq(_G.MoonbarEventFrame, nil, "No event frame created for non-Rogue")
    AssertEq(w.hooks[w.manaBar], nil, "ManaBar not hooked for non-Rogue")
    AssertEq(w.hooks[w.comboFrame], nil, "ComboFrame not hooked for non-Rogue")
    local r, g, b = w.manaBar:GetStatusBarColor()
    AssertNear(r, 1, 0.01, "ManaBar R untouched")
    AssertNear(g, 1, 0.01, "ManaBar G untouched")
    AssertNear(b, 0, 0.01, "ManaBar B untouched")
    _G.SlashCmdList.MOONBAR("")
    Assert(#w.prints == 1 and w.prints[1]:find("Rogues only"), "Non-Rogue slash prints notice")
end)

test("Rogue styles ManaBar with EnergyFill, additive EnergyGlow, and unclipped EnergySpark", function()
    local w = createWorld({ class = "ROGUE", powerType = 3 })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    local r, g, b = w.manaBar:GetStatusBarColor()
    AssertNear(r, 0.72, 0.01, "Energy R violet")
    AssertNear(g, 0.22, 0.01, "Energy G violet")
    AssertNear(b, 1.00, 0.01, "Energy B violet")
    local fillTex = w.manaBar:GetStatusBarTexture()
    AssertEq(fillTex:GetTexture(),
        "Interface\\AddOns\\moonbar\\Media\\EnergyFill", "Custom EnergyFill texture applied")
    local l, ri, t, b_ = fillTex:GetTexCoord()
    AssertEq(l, 0, "UV left reset to 0")
    AssertEq(ri, 1, "UV right reset to 1")
    AssertEq(t, 0, "UV top reset to 0")
    AssertEq(b_, 1, "UV bottom reset to 1")
    AssertEq(fillTex._horizTile, false, "Horizontal tile disabled")
    AssertEq(fillTex._vertTile, false, "Vertical tile disabled")

    local glowTex = findOverlayTexture(w.manaBar, "Interface\\AddOns\\moonbar\\Media\\EnergyGlow")
    Assert(glowTex ~= nil, "EnergyGlow overlay created")
    AssertEq(glowTex:IsShown(), true, "EnergyGlow shown")
    AssertEq(glowTex:GetBlendMode(), "ADD", "EnergyGlow uses ADD blend mode")
    AssertEq(glowTex._allPoints, fillTex, "EnergyGlow tracks fill texture")
    local gl, gr, gt, gb = glowTex:GetTexCoord()
    AssertEq(gl, 0, "Glow UV left reset to 0")
    AssertEq(gr, 1, "Glow UV right reset to 1")
    AssertEq(gt, 0, "Glow UV top reset to 0")
    AssertEq(gb, 1, "Glow UV bottom reset to 1")

    local sparkTex, sparkHolder = findOverlayTexture(w.manaBar, "Interface\\AddOns\\moonbar\\Media\\EnergySpark")
    Assert(sparkTex ~= nil, "EnergySpark overlay created")
    AssertEq(sparkTex:IsShown(), true, "EnergySpark shown")
    AssertEq(sparkTex:GetBlendMode(), "ADD", "EnergySpark uses ADD blend mode")
    AssertEq(sparkHolder._clips, false, "sparkHolder unclipped so glow shows at 100%")
    Assert(sparkHolder:GetFrameLevel() >= w.manaBar:GetFrameLevel() + 8, "sparkHolder above frame borders")
end)

test("Blizzard resetting ManaBar color or atlas re-applies violet without recursion", function()
    local w = createWorld({ class = "ROGUE", powerType = 3 })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    local beforeCalls = w.colorHookCalls
    w.manaBar:SetStatusBarColor(1, 1, 0, 1)
    local r, g, b = w.manaBar:GetStatusBarColor()
    AssertNear(r, 0.72, 0.01, "Violet restored after SetStatusBarColor(yellow)")
    Assert(w.colorHookCalls - beforeCalls <= 4, "No infinite recursion on SetStatusBarColor")

    w.manaBar:SetStatusBarAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Energy")
    AssertEq(w.manaBar:GetStatusBarTexture():GetTexture(),
        "Interface\\AddOns\\moonbar\\Media\\EnergyFill", "EnergyFill restored after SetStatusBarAtlas")

    _G.UnitFrameManaBar_UpdateType(w.manaBar)
    r, g, b = w.manaBar:GetStatusBarColor()
    AssertNear(r, 0.72, 0.01, "Violet restored after UnitFrameManaBar_UpdateType")
end)

test("Switching to non-Energy (vehicle) hides glow & spark and restores native bar", function()
    local w = createWorld({ class = "ROGUE", powerType = 3 })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    local glowTex = findOverlayTexture(w.manaBar, "Interface\\AddOns\\moonbar\\Media\\EnergyGlow")
    local sparkTex = findOverlayTexture(w.manaBar, "Interface\\AddOns\\moonbar\\Media\\EnergySpark")

    w.powerType = 0
    w.fireEvent("UNIT_DISPLAYPOWER", "player")
    local r, g, b = w.manaBar:GetStatusBarColor()
    AssertNear(r, 1, 0.01, "Original color restored on non-Energy")
    AssertNear(g, 1, 0.01, "Original color G restored")
    AssertNear(b, 0, 0.01, "Original color B restored")
    AssertEq(glowTex:IsShown(), false, "EnergyGlow hidden on non-Energy")
    AssertEq(sparkTex:IsShown(), false, "EnergySpark hidden on non-Energy")

    w.powerType = 3
    w.fireEvent("UNIT_DISPLAYPOWER", "player")
    AssertEq(glowTex:IsShown(), true, "EnergyGlow restored on Energy")
    AssertEq(sparkTex:IsShown(), true, "EnergySpark restored on Energy")
end)

test("Blizzard ComboFrame red dots stay alpha 0 even after SetAlpha(1) and ComboFrame_Update", function()
    local w = createWorld({ class = "ROGUE", powerType = 3, comboPoints = 3 })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    AssertEq(w.comboFrame:GetAlpha(), 0, "ComboFrame alpha forced to 0")
    w.comboFrame:SetAlpha(1)
    AssertEq(w.comboFrame:GetAlpha(), 0, "ComboFrame SetAlpha(1) suppressed")

    _G.ComboFrame_Update()
    AssertEq(w.comboFrame:GetAlpha(), 0, "ComboFrame alpha still 0 after ComboFrame_Update")
    for i = 1, 5 do
        local pt = w.comboFrame.ComboPoints[i]
        AssertEq(pt:GetAlpha(), 0, "ComboPoint" .. i .. " alpha forced to 0")
        AssertEq(pt.Highlight:GetAlpha(), 0, "Highlight" .. i .. " alpha forced to 0")
        Assert(pt.Highlight._color ~= nil and pt.Highlight._color[4] == 0, "Highlight" .. i .. " texture invisible")
    end
end)

test("Above Bar mode aligns all 5 moons strictly horizontally above TargetFrame bar", function()
    local w = createWorld({ class = "ROGUE", powerType = 3, comboPoints = 0, canAttack = true, targetExists = true })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    local arc = w.ns.ComboMoons:GetArcFrame()
    AssertEq(arc:IsShown(), true, "Arc shown at 0 CP on attackable target")

    local pt, rel, relPt, ox, oy = arc:GetPoint(1)
    AssertEq(pt, "BOTTOM", "Arc bottom anchor")
    AssertEq(rel, w.repColor, "Arc anchored to ReputationColor bar")
    AssertEq(relPt, "TOP", "Arc anchored to TOP of bar")
    AssertNear(ox, 0, 0.01, "Default X offset 0")
    AssertNear(oy, 4, 0.01, "Default Y offset 4")

    local xs, ys = {}, {}
    for i = 1, 5 do
        local slot = _G["MoonbarMoonSlot" .. i]
        AssertNear(slot:GetWidth(), 32, 0.1, "Bar mode base size 32px")
        local _, _, _, sx, sy = slot:GetPoint(1)
        xs[i], ys[i] = sx, sy
    end
    Assert(xs[1] < xs[2] and xs[2] < xs[3] and xs[3] < xs[4] and xs[4] < xs[5], "Slots ordered left to right")
    for i = 1, 5 do
        AssertNear(ys[i], 0, 0.001, "All 5 moons strictly horizontal (y=0)")
    end
end)

test("Around Portrait mode uses non-overlapping dynamic arc across 0.6x, 1.0x, and 2.0x scales", function()
    local w = createWorld({ class = "ROGUE", powerType = 3, comboPoints = 5 })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    Assert(w.ns.Config:HandleSlash("offset 18 25"), "Set custom offset")
    Assert(w.ns.Config:HandleSlash("spacing 60"), "Set custom spacing")
    Assert(w.ns.Config:HandleSlash("layout portrait"), "Switch to portrait layout")

    local arc = w.ns.ComboMoons:GetArcFrame()
    local pt, rel, relPt, ax, ay = arc:GetPoint(1)
    AssertEq(pt, "CENTER", "Portrait arc anchored CENTER")
    AssertEq(rel, w.portrait, "Portrait arc anchored to TargetFrameContainer.Portrait")
    AssertEq(relPt, "CENTER", "Portrait arc anchored to Portrait CENTER")
    AssertNear(ax, 0, 0.01, "moonOffsetX ignored in portrait mode")
    AssertNear(ay, 0, 0.01, "moonOffsetY ignored in portrait mode")

    -- Verify zero overlap & exact mip-tier texture selection at 0.6x, 1.0x, and 2.0x
    for _, case in ipairs({
        { scale = 0.6, expectTex = "MoonActive32" },
        { scale = 1.0, expectTex = "MoonActive32" }, -- 18 * 1.0 = 18 < 22 -> 32 tier
        { scale = 1.4, expectTex = "MoonActive64" }, -- 18 * 1.4 = 25.2 -> 64 tier
        { scale = 2.0, expectTex = "MoonActive64" }, -- 18 * 2.0 = 36 -> 64 tier
    }) do
        w.ns.Config:HandleSlash("scale " .. tostring(case.scale))
        local moonSize = 18 * case.scale
        local coords = {}
        for i = 1, 5 do
            local slot = _G["MoonbarMoonSlot" .. i]
            AssertNear(slot:GetWidth(), moonSize, 0.1, "Portrait size at scale " .. case.scale)
            Assert(slot.active:GetTexture():find(case.expectTex, 1, true) ~= nil,
                "Expected mip tier " .. case.expectTex .. " at scale " .. case.scale .. ", got " .. tostring(slot.active:GetTexture()))
            AssertEq(slot.active._snap, false, "Pixel grid snapping disabled")
            AssertEq(slot.active._bias, 0, "Texel snapping bias set to 0")
            local _, _, _, sx, sy = slot:GetPoint(1)
            coords[i] = { x = sx, y = sy }
        end
        for i = 1, 4 do
            local dx = coords[i + 1].x - coords[i].x
            local dy = coords[i + 1].y - coords[i].y
            local dist = math.sqrt(dx * dx + dy * dy)
            Assert(dist >= moonSize * 0.94,
                string.format("No overlap at scale %.1fx (dist=%.2f, min=%.2f)", case.scale, dist, moonSize * 0.94))
        end
    end

    -- Verify Bar mode picks 64 tier at 1.0x (32px) and 128 tier at 2.0x (64px)
    w.ns.Config:HandleSlash("layout bar")
    w.ns.Config:HandleSlash("scale 1.0")
    Assert(_G.MoonbarMoonSlot1.active:GetTexture():find("MoonActive64", 1, true) ~= nil, "Bar 1.0x uses MoonActive64")
    w.ns.Config:HandleSlash("scale 2.0")
    Assert(_G.MoonbarMoonSlot1.active:GetTexture():find("MoonActive$", 1, false) ~= nil, "Bar 2.0x uses MoonActive (128)")
end)

test("Config sliders control offsets/spacing/size and disable all 3 bar-only sliders in portrait mode", function()
    local w = createWorld({ class = "ROGUE", powerType = 3, comboPoints = 0 })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    local cf = w.ns.Config:BuildFrame()
    Assert(cf ~= nil, "Config frame built without XML templates")
    Assert(cf._sizeSlider:GetThumbTexture() ~= nil, "Size slider has visible thumb texture")
    Assert(cf._glowSlider:GetThumbTexture() ~= nil, "Glow slider has visible thumb texture")
    Assert(cf._offsetYSlider:GetThumbTexture() ~= nil, "Vertical offset slider has visible thumb texture")
    Assert(cf._offsetXSlider:GetThumbTexture() ~= nil, "Horizontal offset slider has visible thumb texture")
    Assert(cf._spacingSlider:GetThumbTexture() ~= nil, "Spacing slider has visible thumb texture")

    AssertEq(cf._offsetYSlider:IsControlEnabled(), true, "OffsetY enabled in Above Bar mode")
    AssertEq(cf._offsetXSlider:IsControlEnabled(), true, "OffsetX enabled in Above Bar mode")
    AssertEq(cf._spacingSlider:IsControlEnabled(), true, "Spacing enabled in Above Bar mode")

    cf._sizeSlider:SetValue(1.5)
    AssertNear(w.ns.DB:Get("moonScale"), 1.5, 0.01, "Size slider updates DB")
    AssertNear(_G.MoonbarMoonSlot1:GetWidth(), 48, 0.1, "Bar slot resized to 48px (32 * 1.5)")

    cf._offsetXSlider:SetValue(12)
    cf._offsetYSlider:SetValue(16)
    local _, _, _, ax, ay = w.ns.ComboMoons:GetArcFrame():GetPoint(1)
    AssertNear(ax, 12, 0.01, "Horizontal Offset slider updates arc X")
    AssertNear(ay, 16, 0.01, "Vertical Offset slider updates arc Y")

    cf._spacingSlider:SetValue(42)
    local _, _, _, s1x = _G.MoonbarMoonSlot1:GetPoint(1)
    local _, _, _, s2x = _G.MoonbarMoonSlot2:GetPoint(1)
    AssertNear(s2x - s1x, 42, 0.01, "Moon Spacing slider sets exact pixel step")

    -- Switching to Around Portrait disables ALL THREE bar-only sliders
    cf._portraitBtn._scripts.OnClick(cf._portraitBtn)
    AssertEq(w.ns.DB:Get("moonLayout"), "portrait", "Layout switched to portrait")
    AssertEq(cf._offsetYSlider:IsControlEnabled(), false, "OffsetY disabled in Around Portrait mode")
    AssertEq(cf._offsetXSlider:IsControlEnabled(), false, "OffsetX disabled in Around Portrait mode")
    AssertEq(cf._spacingSlider:IsControlEnabled(), false, "Spacing disabled in Around Portrait mode")
    AssertEq(cf._offsetYSlider._valLabel:GetText(), "(Above Bar only)", "Disabled offsetY label")
    AssertEq(cf._offsetXSlider._valLabel:GetText(), "(Above Bar only)", "Disabled offsetX label")
    AssertEq(cf._spacingSlider._valLabel:GetText(), "(Above Bar only)", "Disabled spacing label")

    -- Switching back re-enables all three bar-only sliders
    cf._barBtn._scripts.OnClick(cf._barBtn)
    AssertEq(cf._offsetYSlider:IsControlEnabled(), true, "OffsetY re-enabled in Above Bar mode")
    AssertEq(cf._offsetXSlider:IsControlEnabled(), true, "OffsetX re-enabled in Above Bar mode")
    AssertEq(cf._spacingSlider:IsControlEnabled(), true, "Spacing re-enabled in Above Bar mode")

    -- Checkboxes register LeftButtonUp, inner box disables mouse, and toggle updates live preview immediately
    local pv = cf._livePreview
    Assert(pv ~= nil, "Live preview box created inside config frame")
    AssertEq(cf._cbEnergyTex._box._mouse, false, "Checkbox inner box does not intercept clicks")
    AssertEq(cf._cbEnergyTex._clicks[1], "LeftButtonUp", "Checkbox registers LeftButtonUp")
    AssertEq(pv._barFill:GetTexture(), "Interface\\AddOns\\moonbar\\Media\\EnergyFill", "Preview shows EnergyFill")
    AssertEq(pv._barGlow:IsShown(), true, "Preview shows EnergyGlow")
    AssertEq(pv._barSpark:IsShown(), true, "Preview shows EnergySpark")

    cf._cbEnergyGlow._scripts.OnClick(cf._cbEnergyGlow)
    AssertEq(w.ns.DB:Get("energyGlow"), false, "energyGlow toggled off")
    AssertEq(pv._barGlow:IsShown(), false, "Preview hides EnergyGlow immediately")

    cf._cbEnergySpark._scripts.OnClick(cf._cbEnergySpark)
    AssertEq(w.ns.DB:Get("energySpark"), false, "energySpark toggled off")
    AssertEq(pv._barSpark:IsShown(), false, "Preview hides EnergySpark immediately")

    cf._cbEnergyTex._scripts.OnClick(cf._cbEnergyTex)
    AssertEq(w.ns.DB:Get("energyUseCustomTexture"), false, "energyUseCustomTexture toggled off")
    AssertEq(pv._barFill:GetTexture(), "Interface\\Buttons\\WHITE8x8", "Preview falls back to solid WHITE8x8")

    cf._cbEnergyTex._scripts.OnClick(cf._cbEnergyTex)
    cf._cbEnergyGlow._scripts.OnClick(cf._cbEnergyGlow)
    cf._cbEnergySpark._scripts.OnClick(cf._cbEnergySpark)
    AssertEq(pv._barFill:GetTexture(), "Interface\\AddOns\\moonbar\\Media\\EnergyFill", "Preview restores EnergyFill")
    AssertEq(pv._barGlow:IsShown(), true, "Preview restores EnergyGlow")
    AssertEq(pv._barSpark:IsShown(), true, "Preview restores EnergySpark")
end)

test("Moons ignite smoothly left-to-right and extinguish smoothly on spend", function()
    local w = createWorld({ class = "ROGUE", powerType = 3, comboPoints = 0 })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    w.comboPoints = 2
    w.fireEvent("UNIT_POWER_UPDATE", "player")
    AssertEq(_G.MoonbarMoonSlot1.igniteFade._playCount, 1, "Slot 1 ignited")
    AssertEq(_G.MoonbarMoonSlot2.igniteFade._playCount, 1, "Slot 2 ignited")
    AssertEq(_G.MoonbarMoonSlot3.igniteFade._playCount, 0, "Slot 3 not yet ignited")

    w.comboPoints = 0
    w.fireEvent("UNIT_POWER_UPDATE", "player")
    AssertEq(w.ns.ComboMoons:GetArcFrame():IsShown(), true, "Arc remains shown with dark moons")
    AssertEq(_G.MoonbarMoonSlot1.extinguishFade._playCount, 1, "Slot 1 extinguished smoothly")
    _G.MoonbarMoonSlot1.extinguishFade:Finish()
    AssertEq(_G.MoonbarMoonSlot1.lit:IsShown(), false, "Slot 1 lit hidden after fade")
end)

test("Secret values never throw and fallback reads native Highlight:IsShown()", function()
    local w = createWorld({
        class = "ROGUE",
        powerType = 3,
        secretCombo = true,
        secretEnergy = true,
        missingFrequentEvent = true,
    })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    for i = 1, 5 do
        local hl = w.comboFrame.ComboPoints[i].Highlight
        if i <= 3 then
            hl:Show()
            hl:SetAlpha(1)
        else
            hl:Hide()
            hl:SetAlpha(0)
        end
    end

    w.fireEvent("UNIT_POWER_UPDATE", "player")
    for i = 1, 5 do
        AssertEq(_G["MoonbarMoonSlot" .. i].lit:IsShown(), i <= 3, "Fallback highlight respected for moon " .. i)
    end
end)

test("Closing config menu or entering combat automatically stops preview", function()
    local w = createWorld({
        class = "ROGUE",
        powerType = 3,
        comboPoints = 0,
        targetExists = false,
        canAttack = false,
        targetShown = false,
    })
    w.fireEvent("ADDON_LOADED", "moonbar")
    w.fireEvent("PLAYER_LOGIN")

    local cf = w.ns.Config:BuildFrame()
    cf:Show()
    w.ns.Config:HandleSlash("preview")
    AssertEq(w.ns.ComboMoons:IsPreviewing(), true, "Preview ON while menu open")
    AssertEq(w.ns.ComboMoons:GetArcFrame():IsShown(), true, "Arc visible during preview")

    -- Closing menu auto-stops preview
    cf:Hide()
    AssertEq(w.ns.ComboMoons:IsPreviewing(), false, "Preview auto-stopped on menu Hide")
    AssertEq(w.ns.ComboMoons:GetArcFrame():IsShown(), false, "Arc hidden after closing menu with no target")
    AssertEq(cf._previewBtn.text:GetText(), "Preview (4/5 Moons)", "Preview button label reset")

    -- Entering combat auto-stops preview
    w.ns.ComboMoons:SetPreview(true)
    AssertEq(w.ns.ComboMoons:IsPreviewing(), true, "Preview ON before combat")
    w.fireEvent("PLAYER_REGEN_DISABLED")
    AssertEq(w.ns.ComboMoons:IsPreviewing(), false, "Preview auto-stopped on PLAYER_REGEN_DISABLED")
    AssertEq(w.ns.ComboMoons:GetArcFrame():IsShown(), false, "Arc hidden on entering combat with no target")
end)

realPrint(string.format("All %d Moonbar tests passed!", passed))
