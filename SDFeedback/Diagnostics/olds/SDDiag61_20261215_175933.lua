--[[
  SDDiag 0.6.1  (grandMA3 2.5.1)  -- encoder bar text + window name guesses
  ASCII only. Prints "SDD61: ..." lines to the System Monitor.

    E  Encoder bar on screen: every object under 'EncoderBarGrid' /
       'EncoderBarOverlay' with its text-like properties; CurrentProfile
       EncoderBarPool. If nothing is selected it selects Group 1 (selection
       only, no values).
    F  Feature selection: "FeatureGroup g.f" and 'Attribute "x"' (no value),
       logs what the encoder bar selects and shows after each; ends on
       FeatureGroup 1.
    W  Windows: lists windows on displays 1 and 2, then (asks first) in an
       empty area of display 1 stores likely names for the missing windows,
       one by one, and deletes each. MA logs "UiScreen Window Plugin not
       found : <name>" for a wrong name: paste the whole log, not only the
       SDD61 lines.

  BEFORE: leave display 1 empty (or a quarter of it).
  RUN:  Plugin "SDDiag61"
--]]

local TAG = "SDD61: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function kids(h) return (h and get(function() return h:Children() end)) or {} end
local function prop(h, n) return h and get(function() return h:Get(n, Enums.Roles.Display) end) end
local function num(v) return tonumber((tostring(v or ""):gsub("[<>%s]", ""))) end

local function desc(v)
    if v == nil then return "nil" end
    if type(v) ~= "userdata" then return type(v) .. ":" .. tostring(v) end
    return string.format("<'%s' %s>", tostring(get(function() return v.name end)),
        tostring(get(function() return v:GetClass() end)))
end

local function snap(h)
    local t = {}
    if not h then return t end
    local n = get(function() return h:PropertyCount() end) or 0
    for i = 0, n - 1 do
        local name = get(function() return h:PropertyName(i) end)
        if name then
            local ok, v = pcall(function() return h:Get(name, Enums.Roles.Display) end)
            t[name] = ok and tostring(v) or "ERR"
        end
    end
    return t
end

local function propsLine(t, pat, max)
    local out = {}
    for k, v in pairs(t) do
        if not pat or k:upper():find(pat) then out[#out + 1] = k .. "=" .. v end
    end
    table.sort(out)
    if max and #out > max then
        local cut = {}
        for i = 1, max do cut[i] = out[i] end
        cut[#cut + 1] = "...(" .. (#out - max) .. " more)"
        out = cut
    end
    return table.concat(out, "; ")
end

local function run(c)
    local r = Cmd(c)
    P("  Cmd '%s' ret='%s'", c, tostring(r))
    return r
end

local function ask(msg, yes)
    coroutine.yield(); coroutine.yield()
    local r = MessageBox({ title = "SDDiag 0.6.1", message = msg,
        commands = { { value = 1, name = yes }, { value = 0, name = "Skip" } } })
    return r and r.result == 1
end

local function encState()
    local f = get(SelectedFeature)
    local fg = f and get(function() return f:Parent() end)
    local a = get(GetSelectedAttribute)
    return string.format("feature=%s group=%s attribute=%s", desc(f), desc(fg), desc(a))
end

-- ----------------------------------------------------------- E: encoder bar text
local TEXTKEYS = { "TEXT", "VALUE", "TITLE", "LABEL", "ATTRIB", "FEATURE", "CONTENT", "TARGET", "CAPTION", "READOUT", "PAGE" }
local function textProps(h)
    local out = {}
    for k, v in pairs(snap(h)) do
        local u = k:upper()
        if v ~= "" and not u:find("COLOR") and not u:find("FONT") and not u:find("ALIGN") and not u:find("CHANGED")
           and not u:find("MARGIN") and not u:find("DRIVEN") and not v:find("^out:") then
            for _, t in ipairs(TEXTKEYS) do
                if u:find(t) then out[#out + 1] = k .. "=" .. v; break end
            end
        end
    end
    table.sort(out)
    return table.concat(out, "; ")
end

local function findNamed(root, names, depth, acc)
    acc = acc or {}
    if depth > 10 then return acc end
    for _, c in ipairs(kids(root)) do
        local n = tostring(get(function() return c.name end))
        if names[n] then acc[#acc + 1] = c else findNamed(c, names, depth + 1, acc) end
    end
    return acc
end

local ROOTS
local function encRoots()
    if ROOTS then return ROOTS end
    ROOTS = {}
    for _, d in ipairs(kids(get(GetDisplayCollect))) do
        for _, r in ipairs(findNamed(d, { EncoderBarGrid = true, EncoderBarOverlay = true }, 1)) do ROOTS[#ROOTS + 1] = r end
    end
    return ROOTS
end

-- full dump (lines) or compact text list
local function dumpTree(h, path, depth, lines, compact)
    if depth > 14 or #lines > 220 then return end
    for i, c in ipairs(kids(h)) do
        local p = path .. "/" .. i
        local cls = tostring(get(function() return c:GetClass() end))
        local nm = tostring(get(function() return c.name end))
        local tp = textProps(c)
        if compact then
            local t = tostring(prop(c, "TEXT") or "")
            if t ~= "" then lines[#lines + 1] = nm .. "=" .. t end
        elseif tp ~= "" or depth <= 3 then
            lines[#lines + 1] = string.format("%s %s '%s' %s", p, cls, nm, tp)
        end
        dumpTree(c, p, depth + 1, lines, compact)
    end
end

local function encTexts()
    local lines = {}
    for _, r in ipairs(encRoots()) do dumpTree(r, "", 1, lines, true) end
    return table.concat(lines, " | ")
end

local function partE()
    P("--- E: encoder bar on screen ---")
    if (tonumber(get(SelectionCount)) or 0) == 0 then run("Group 1") end
    P("  selected: %s", tostring(get(SelectionCount)))
    P("  now: %s", encState())
    for ri, r in ipairs(encRoots()) do
        P("  root %d %s: %s", ri, desc(r), textProps(r))
        local lines = {}
        dumpTree(r, "R" .. ri, 1, lines, false)
        for _, l in ipairs(lines) do P("    %s", l) end
    end
    local pool = get(function() return CurrentProfile().EncoderBarPool end)
    P("  EncoderBarPool %s: %s", desc(pool), propsLine(snap(pool), nil, 15))
    for i, c in ipairs(kids(pool)) do
        if i > 10 then break end
        P("    %d %s: %s", i, desc(c), propsLine(snap(c), nil, 20))
        for j, cc in ipairs(kids(c)) do
            if j > 8 then break end
            P("      %d %s: %s", j, desc(cc), propsLine(snap(cc), nil, 15))
        end
    end
end

-- ----------------------------------------------------------- F: feature selection
local function partF()
    P("--- F: feature selection ---")
    P("  start: %s", encState())
    P("    texts: %s", encTexts())
    for _, c in ipairs({ "FeatureGroup 4", "FeatureGroup 4.2", "FeatureGroup 4.3", 'Attribute "HSB_Hue"',
                         "FeatureGroup 2", "FeatureGroup 2.1", 'Attribute "Tilt"', "FeatureGroup 1" }) do
        run(c)
        coroutine.yield(0.3)
        P("    -> %s", encState())
        P("    texts: %s", encTexts())
    end
end

-- ---------------------------------------------------------------- W: windows
local function content(d) return kids(kids(get(CurrentScreenConfig))[1])[d] end

local function windows(sc)
    local list = {}
    for i, w in ipairs(kids(sc)) do
        list[#list + 1] = { i = i, x = num(prop(w, "X")), y = num(prop(w, "Y")), w = num(prop(w, "W")),
            h = num(prop(w, "H")), name = tostring(get(function() return w.name end)) }
    end
    return list
end

local function freeArea(list, W, H)
    local occ = {}
    for y = 0, H - 1 do occ[y] = {} end
    for _, e in ipairs(list) do
        if e.x and e.y and e.w and e.h then
            for y = e.y, math.min(H - 1, e.y + e.h - 1) do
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
                    local r = 0
                    while r < maxW and not occ[y][x0 + r] do r = r + 1 end
                    maxW = math.min(maxW, r)
                    if maxW == 0 then break end
                    local a = maxW * (y - y0 + 1)
                    if not best or a > best.a then best = { x = x0, y = y0, w = maxW, h = y - y0 + 1, a = a } end
                end
            end
        end
    end
    return best
end

local STD = {}   -- names Companion already uses (lower case), to spot the hand-added ones
for n in ([[windowgrouppool windowsequencepool windowmacropool windowviewpool windowworldpool windowuserpool
windowuniversepool windowtrackpad windowtimecodeslotpool windowtimecodepool windowsoundpool windowsmartview
windowsequencesheet windowselectionview windowscribblepool windowrunningplaybacks windowprogrammerparts
windowpluginpool windowplaybacks windowphasereditor windowpagepool windowmesh3dspool windowmatrickspool
windowmatricks windowlayoutview windowlayoutpool windowimagepool windowhelpviewer windowgobopool windowgelpool
windowfixturesheet windowfixtureimagepool windowfilterpool windowdatapool windowcustommastersection
windowconfigurationpool windowcommandline windowcolorpicker windowcamerapool windowappearancepool
windowalignbar windowatfilter window3d windowpresetpool]]):gmatch("%S+") do STD[n] = true end

local function partW()
    P("--- W: windows ---")
    local others = {}
    for d = 1, 2 do
        local sc = content(d)
        if sc then
            local W, H = (num(prop(sc, "REQUESTEDW")) or 0) * 2, (num(prop(sc, "REQUESTEDH")) or 0) * 2
            P("  display %d (%dx%d):", d, W, H)
            for _, e in ipairs(windows(sc)) do
                local new = not STD[e.name:lower()]
                P("    #%d '%s' x=%s y=%s w=%s h=%s%s", e.i, e.name, tostring(e.x), tostring(e.y), tostring(e.w),
                    tostring(e.h), new and "   <-- not in Companion's list" or "")
                if new then others[e.name] = true end
            end
        end
    end
    local sc = content(1)
    if not sc then return end
    local W, H = (num(prop(sc, "REQUESTEDW")) or 0) * 2, (num(prop(sc, "REQUESTEDH")) or 0) * 2
    local orig = windows(sc)
    local fa = freeArea(orig, W, H)
    P("  display 1 empty area: %s", fa and string.format("x=%d y=%d w=%d h=%d", fa.x, fa.y, fa.w, fa.h) or "none")
    if not fa or fa.w < 6 or fa.h < 6 then P("  too small (need 6x6): store tests skipped"); return end
    if not ask(string.format("Store tests ONLY in the empty area x=%d y=%d w=%d h=%d of display 1.\n" ..
        "Your windows are not touched. Run?", fa.x, fa.y, fa.w, fa.h), "Run") then P("  skipped by user"); return end

    local function inFA(e)
        return e.x and e.y and e.w and e.h and e.x >= fa.x and e.y >= fa.y and e.x + e.w <= fa.x + fa.w and e.y + e.h <= fa.y + fa.h
    end
    local function cleanup()
        local seen = {}
        for _, e in ipairs(orig) do seen[string.format("%s|%s|%s", e.name, tostring(e.x), tostring(e.y))] = true end
        local now = windows(sc)
        for k = #now, 1, -1 do
            local e = now[k]
            if not seen[string.format("%s|%s|%s", e.name, tostring(e.x), tostring(e.y))] then
                if inFA(e) then Cmd(string.format("Delete ScreenContent 1.%d /NoConfirm", e.i))
                else P("  NOT deleting (outside the empty area): '%s'", e.name) end
            end
        end
        coroutine.yield(0.2)
    end
    local function try(label, typ, w, h)
        w, h = math.min(w, fa.w), math.min(h, fa.h)
        P("  TRY %s", label)
        run(string.format('Store ScreenContent 1 "%s" minW=2 minH=2 x=%d y=%d w=%d h=%d', typ, fa.x, fa.y, w, h))
        coroutine.yield(0.2)
        local got, gh
        for i, e in ipairs(windows(sc)) do
            if e.x == fa.x and e.y == fa.y and e.name:lower() == typ:lower() then got = e; gh = kids(sc)[i] end
        end
        local ch = {}
        for j, c in ipairs(kids(gh)) do if j <= 4 then ch[#ch + 1] = desc(c) end end
        P("    -> %s", got and string.format("stored as '%s' %sx%s, %d children: %s", got.name, tostring(got.w),
            tostring(got.h), #kids(gh), table.concat(ch, " ")) or "NOT stored")
        cleanup()
    end
    local tw, th = math.min(fa.w, 12), math.min(fa.h, 8)
    for n in pairs(others) do try("hand-added name " .. n, n, tw, th) end
    for _, n in ipairs({ "WindowClock", "windowclock", "WINDOWCLOCK",
        "WindowRecipeEditor", "WindowRecipe", "WindowRecipes",
        "WindowShapes", "WindowShapePool", "WindowShapesPool",
        "WindowMasters", "WindowMaster", "WindowMasterPool", "WindowMastersView", "WindowMasterSection",
        "WindowMeshPool", "WindowMeshesPool", "WindowMesh3DPool",
        "WindowColorPicker", "WindowColorPickerHSB", "WindowColor", "WindowColorWheel",
        "WindowProgrammerParts", "WindowProgrammer", "WindowProgrammerPart", "WindowProgrammerView",
        "WindowFixtureImagePool", "WindowFixtureImage", "WindowSymbolPool", "WindowVideoPool" }) do
        try("name " .. n, n, tw, th)
    end
    try("known good windowGroupPool (for the child count)", "windowGroupPool", tw, th)
    try("eighth len 18x18", "windowGroupPool", 18, 18)
    try("eighth wid 36x9", "windowGroupPool", 36, 9)
    try("eighth wid display-2 size 32x7", "windowGroupPool", 32, 7)
    P("  done; leftovers cleaned")
end

return function()
    P("=== SDDiag 0.6.1, %s ===", tostring(get(Version)))
    partE()
    partF()
    partW()
    P("=== done. Copy the whole log back (the window lines from MA matter). ===")
end
