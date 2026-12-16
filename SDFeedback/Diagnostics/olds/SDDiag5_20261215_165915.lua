--[[
  SDDiag 0.5  (grandMA3 2.5.1)  -- Rate scale, preset pools, colours, windows
  ASCII only. Prints "SDD5: ..." lines to the System Monitor.

    R  Rate master 2.6: reads MA's text after "Master 2.6 At 100 / 200 / 50 /
       150 / 400", then puts Rate back to what it was.
    P  Preset pools: number, name, preset count, first 3 preset names (read only).
    C  Colours: appearance of Groups 103/104 and Sequences 755/444 (read only).
    W  Windows on display <d> (read only list), then, ONLY in an empty area of
       that display and only after you press Run:
         - stores a test window, tries 3 ways to delete it
         - stores two test windows that overlap each other (not yours)
         - stores and deletes each window type Companion uses (45 + 3)
       Your own windows are never touched. Any test window left over is
       deleted at the end.

  BEFORE: make an empty gap on the display, about a quarter of the screen
  (close a window or two). Without a gap, part W only lists the windows.

  RUN:  Plugin "SDDiag5" "1"      (the number is the display, default 1)
--]]

local TAG = "SDD5: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function kids(h)
    return (h and get(function() return h:Children() end)) or {}
end

local function prop(h, n)
    return get(function() return h:Get(n, Enums.Roles.Display) end)
end

local function num(v)
    return tonumber((tostring(v or ""):gsub("[<>]", "")))
end

local function run(c)
    local r = Cmd(c)
    P("  Cmd '%s' ret='%s'", c, tostring(r))
    return r
end

-- ------------------------------------------------------------- R: rate
local function partR()
    P("--- R: Rate master 2.6 ---")
    local m = kids(kids(get(MasterPool))[2])[6]
    if not m then P("  no master 2.6"); return end
    local function rd() return tostring(get(function() return m:GetFaderText({}) end)),
                               tostring(get(function() return m:GetFader({}) end)) end
    local t0, f0 = rd()
    P("  name '%s' start text='%s' fader=%s", tostring(get(function() return m.name end)), t0, f0)
    for _, v in ipairs({ 100, 200, 50, 150, 400, 0 }) do
        run("Master 2.6 At " .. v)
        coroutine.yield(0.3)
        local t, f = rd()
        P("  At %d -> text='%s' fader=%s", v, t, f)
    end
    -- put it back
    if t0 == "1:1" then run("Master 2.6 At 100") end
    coroutine.yield(0.3)
    local t1, f1 = rd()
    if t1 ~= t0 then
        local ok, e = pcall(function() m:SetFader({ value = tonumber(f0) }) end)
        P("  SetFader(%s) ok=%s %s", f0, tostring(ok), tostring(e))
        coroutine.yield(0.3)
        t1, f1 = rd()
    end
    P("  restored text='%s' fader=%s (start was '%s')", t1, f1, t0)
end

-- ------------------------------------------------------------ P: pools
local function partP()
    P("--- P: preset pools ---")
    local pools = kids(get(function() return DataPool().PresetPools end))
    for i, pp in ipairs(pools) do
        local presets = kids(pp)
        local names = {}
        for j = 1, math.min(3, #presets) do
            names[#names + 1] = string.format("%s:'%s'", tostring(get(function() return presets[j].no end)),
                tostring(get(function() return presets[j].name end)))
        end
        P("  child %d no=%s name='%s' presets=%d first: %s", i, tostring(get(function() return pp.no end)),
            tostring(get(function() return pp.name end)), #presets, table.concat(names, " "))
    end
end

-- ---------------------------------------------------------- C: colours
local function appLine(o)
    if not o then return "object missing" end
    local a = get(function() return o.appearance end)
    local s = string.format("'%s' appearance=%s", tostring(get(function() return o.name end)),
        a and ("'" .. tostring(get(function() return a.name end)) .. "'") or "nil")
    if a then
        s = s .. string.format(" BACK %s/%s/%s a=%s IMAGE=%s", tostring(prop(a, "BACKR")), tostring(prop(a, "BACKG")),
            tostring(prop(a, "BACKB")), tostring(prop(a, "BACKALPHA")), tostring(prop(a, "IMAGE")))
    end
    s = s .. " APPEARANCE prop=" .. tostring(prop(o, "APPEARANCE"))
    return s
end

local function partC()
    P("--- C: colours ---")
    local function byNo(pool, no)
        for _, o in ipairs(kids(pool)) do
            if tonumber(get(function() return o.no end)) == no then return o end
        end
    end
    local g = get(function() return DataPool().Groups end)
    local s = get(function() return DataPool().Sequences end)
    for _, n in ipairs({ 103, 104 }) do P("  Group %d: %s", n, appLine(byNo(g, n))) end
    for _, n in ipairs({ 755, 444 }) do P("  Sequence %d: %s", n, appLine(byNo(s, n))) end
end

-- ----------------------------------------------------------- W: windows
local TYPES = { "windowGroupPool", "windowSequencePool", "windowMacroPool", "windowViewPool", "windowWorldPool",
    "windowUserPool", "windowUniversePool", "windowTrackPad", "windowTimecodeSlotPool", "windowTimecodePool",
    "windowSoundPool", "windowSmartView", "windowSequenceSheet", "windowSelectionView", "windowScribblePool",
    "windowRunningPlaybacks", "windowProgrammerParts", "windowPluginPool", "windowPlaybacks", "windowPhaserEditor",
    "windowPagePool", "windowMesh3dsPool", "windowMAtricksPool", "windowMAtricks", "windowLayoutView",
    "windowLayoutPool", "windowImagePool", "windowHelpViewer", "windowGoboPool", "windowGelPool",
    "windowFixtureSheet", "windowFixtureImagePool", "windowFilterPool", "windowDataPool",
    "windowCustomMasterSection", "windowConfigurationPool", "windowCommandLine", "windowColorPicker",
    "windowCameraPool", "windowAppearancePool", "windowAlignBar", "windowATFilter", "window3d",
    "WindowPresetPool|0", "WindowPresetPool|3", "WindowPresetPool|20", "WindowPresetPool|4294967295" }

local function content(d)
    local scs = kids(get(CurrentScreenConfig))[1]
    return kids(scs)[d]
end

local function windows(sc)
    local list = {}
    for i, w in ipairs(kids(sc)) do
        list[#list + 1] = { i = i, h = w, x = num(prop(w, "X")), y = num(prop(w, "Y")), w = num(prop(w, "W")),
            hh = num(prop(w, "H")), cls = tostring(get(function() return w:GetClass() end)),
            name = tostring(get(function() return w.name end)) }
    end
    return list
end

local function wline(e)
    return string.format("#%d %s '%s' x=%s y=%s w=%s h=%s", e.i, e.cls, e.name, tostring(e.x), tostring(e.y),
        tostring(e.w), tostring(e.hh))
end

local function key(e) return string.format("%s|%s|%s|%s|%s", e.cls, tostring(e.x), tostring(e.y), tostring(e.w), tostring(e.hh)) end

-- largest empty rectangle (simple search), half-cell units
local function freeArea(list, W, H)
    local occ = {}
    for y = 0, H - 1 do occ[y] = {} end
    for _, e in ipairs(list) do
        if e.x and e.y and e.w and e.hh then
            for y = e.y, math.min(H - 1, e.y + e.hh - 1) do
                for x = e.x, math.min(W - 1, e.x + e.w - 1) do occ[y][x] = true end
            end
        end
    end
    local best
    for y0 = 0, H - 1 do
        for x0 = 0, W - 1 do
            if not occ[y0][x0] then
                local maxW = W - x0
                for y = y0, H - 1 do
                    local run = 0
                    while run < maxW and not occ[y][x0 + run] do run = run + 1 end
                    maxW = math.min(maxW, run)
                    if maxW == 0 then break end
                    local area = maxW * (y - y0 + 1)
                    if not best or area > best.a then best = { x = x0, y = y0, w = maxW, h = y - y0 + 1, a = area } end
                end
            end
        end
    end
    return best
end

local function store(d, t, x, y, w, h)
    local typ, ppt = t:match("^(.-)|(%d+)$")
    typ = typ or t
    local c = string.format('Store ScreenContent %d "%s" minW=2 minH=2 x=%d y=%d w=%d h=%d', d, typ, x, y, w, h)
    if ppt then c = c .. " presetpooltype=" .. ppt end
    return run(c)
end

-- windows in `now` that were not in the original list
local function added(orig, now)
    local seen, out = {}, {}
    for _, e in ipairs(orig) do seen[key(e)] = (seen[key(e)] or 0) + 1 end
    for _, e in ipairs(now) do
        local k = key(e)
        if (seen[k] or 0) > 0 then seen[k] = seen[k] - 1 else out[#out + 1] = e end
    end
    return out
end

local FA                                          -- the empty area under test
local function inFA(e)                            -- only ever delete windows inside it
    return FA and e.x and e.y and e.w and e.hh and e.x >= FA.x and e.y >= FA.y
        and e.x + e.w <= FA.x + FA.w and e.y + e.hh <= FA.y + FA.h
end

local DELETES = {
    { "Delete /NoConfirm", function(d, i) return run(string.format("Delete ScreenContent %d.%d /NoConfirm", d, i)) end },
    { "Delete",            function(d, i) return run(string.format("Delete ScreenContent %d.%d", d, i)) end },
    { "Lua Delete",        function(d, i, sc) local ok, e = pcall(function() sc:Delete(i) end)
                               P("  sc:Delete(%d) ok=%s %s", i, tostring(ok), tostring(e)); return ok end },
}

local function partW(d)
    P("--- W: windows on display %d ---", d)
    local sc = content(d)
    if not sc then P("  no ScreenContent %d", d); return end
    local W, H = (num(prop(sc, "REQUESTEDW")) or 0) * 2, (num(prop(sc, "REQUESTEDH")) or 0) * 2
    local orig = windows(sc)
    P("  area %dx%d half-cells, %d windows", W, H, #orig)
    for _, e in ipairs(orig) do P("    %s", wline(e)) end
    local fa = freeArea(orig, W, H)
    P("  largest empty area: %s", fa and string.format("x=%d y=%d w=%d h=%d", fa.x, fa.y, fa.w, fa.h) or "none")
    FA = fa
    if not fa or fa.w < 6 or fa.h < 6 then
        P("  empty area too small (need 6x6): store tests skipped. Make a gap and run again.")
        return
    end
    coroutine.yield(); coroutine.yield()
    local r = MessageBox({ title = "SDDiag 0.5", message = string.format(
        "Test windows go ONLY in the empty area x=%d y=%d w=%d h=%d of display %d.\n" ..
        "Your windows are not touched. About 50 test windows are stored and deleted.\nRun?",
        fa.x, fa.y, fa.w, fa.h, d),
        commands = { { value = 1, name = "Run" }, { value = 0, name = "Skip" } } })
    if not (r and r.result == 1) then P("  window tests skipped by user"); return end

    local tw, th = math.min(fa.w, 12), math.min(fa.h, 8)
    -- 1. which delete works
    local delFn
    for _, dm in ipairs(DELETES) do
        store(d, "windowGroupPool", fa.x, fa.y, tw, th)
        coroutine.yield(0.2)
        local new = added(orig, windows(sc))
        if #new ~= 1 then
            P("  test window: expected 1 new window, got %d", #new)
            for _, e in ipairs(new) do P("    new %s", wline(e)) end
            if #new == 0 then break end
        end
        local e = new[#new]
        P("  stored: %s", wline(e))
        if not inFA(e) then P("  new window is outside the empty area: stopping, nothing deleted"); return end
        dm[2](d, e.i, sc)
        coroutine.yield(0.2)
        local left = added(orig, windows(sc))
        P("  %s -> %s", dm[1], #left == 0 and "DELETED" or ("still there (" .. #left .. " new)"))
        if #left == 0 then delFn = dm[2]; P("  delete method: %s", dm[1]); break end
    end
    local function cleanup()
        local left = added(orig, windows(sc))
        table.sort(left, function(a, b) return a.i > b.i end)
        for _, e in ipairs(left) do
            if not inFA(e) then P("  NOT deleting (outside the empty area): %s", wline(e))
            elseif delFn then delFn(d, e.i, sc) end
        end
        coroutine.yield(0.2)
        return #added(orig, windows(sc))
    end
    if not delFn then
        P("  NO delete method worked; stopping. Delete the test window(s) by hand.")
        return
    end

    -- 2. y origin: a window at y=0 of the free area vs its bottom
    -- (already known: y counts from the top; listed windows confirm it)

    -- 3. overlap between two test windows
    if fa.w >= 8 and fa.h >= 6 then
        local aw, ah = fa.w - 2, fa.h - 2
        store(d, "windowGroupPool", fa.x, fa.y, aw, ah)
        coroutine.yield(0.2)
        store(d, "windowMacroPool", fa.x + 2, fa.y + 2, aw, ah)
        coroutine.yield(0.2)
        P("  overlap test: A=GroupPool x=%d y=%d, B=MacroPool x=%d y=%d, both %dx%d. Result:", fa.x, fa.y,
            fa.x + 2, fa.y + 2, aw, ah)
        for _, e in ipairs(added(orig, windows(sc))) do P("    %s", wline(e)) end
        P("  left after cleanup: %d", cleanup())
    end

    -- 4. every window type
    local okN, bad = 0, {}
    for _, t in ipairs(TYPES) do
        local ret = store(d, t, fa.x, fa.y, tw, th)
        coroutine.yield(0.15)
        local new = added(orig, windows(sc))
        if #new == 1 then
            okN = okN + 1
            P("  TYPE %-34s OK  -> %s '%s' %dx%d", t, new[1].cls, new[1].name, new[1].w or -1, new[1].hh or -1)
        else
            bad[#bad + 1] = t
            P("  TYPE %-34s FAIL ret='%s' new=%d", t, tostring(ret), #new)
        end
        cleanup()
    end
    P("  types OK %d / %d; failed: %s", okN, #TYPES, table.concat(bad, " "))
    P("  test windows left: %d", cleanup())
end

return function(_, arg)
    local d = tonumber(arg) or 1
    P("=== SDDiag 0.5, %s, display %d ===", tostring(get(Version)), d)
    partR()
    partP()
    partC()
    partW(d)
    P("=== done. Copy the SDD5 lines back. ===")
end
