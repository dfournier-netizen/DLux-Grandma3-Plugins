--[[
  SDDiag 0.6  (grandMA3 2.5.1)  -- encoder bar + window names for SDEnc / SDWindow
  ASCII only. Prints "SDD6: ..." lines to the System Monitor.

    E  Encoder bar, read only: API names, selected feature/attribute, feature
       groups -> features -> attributes, profile READOUT props, UI objects
       whose class/name contains "Encoder".
    M  Readout modes: tries VALUEREADOUT values, keeps the ones MA accepts,
       puts yours back.
    K  Keywords: FeatureGroup / Feature / EncoderPage candidates, logs what
       the encoder bar selects after each (puts FeatureGroup 1 back).
    A  "At + step" test (asks first): Group 1, Pan and Dimmer, in every
       readout mode: At + 1, At + 5, At + 0.1. CLEARS THE PROGRAMMER at the end.
    W  Windows: lists every window on displays 1 and 2 (the ones you added
       by hand show their exact names). Then (asks first), ONLY in an empty
       area of display 1: stores each of those names again, case variants,
       WindowMeshPool, and the two eighth sizes; deletes every test window.

  BEFORE:
   - Display 2: add by hand Recipe Editor, Shapes pool, Masters (More >
     Playback > Masters), Mesh pool, Color Picker, the programmer parts window
     and a fixture image pool if 2.5.1 still has one. Make room as needed.
   - Display 1: leave an empty quarter of the screen (e.g. bottom right).
   - Group 1 must exist (part A selects it).

  RUN:  Plugin "SDDiag6"
--]]

local TAG = "SDD6: "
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
    local r = MessageBox({ title = "SDDiag 0.6", message = msg,
        commands = { { value = 1, name = yes }, { value = 0, name = "Skip" } } })
    return r and r.result == 1
end

local function encState()
    local f = get(SelectedFeature)
    local fg = f and get(function() return f:Parent() end)
    local a = get(GetSelectedAttribute)
    return string.format("feature=%s group=%s attribute=%s", desc(f), desc(fg), desc(a))
end

-- ----------------------------------------------------------- E: encoder bar
local function attrDefs()
    for _, root in ipairs({ function() return ShowData().LivePatch.AttributeDefinitions end,
                            function() return Patch().AttributeDefinitions end }) do
        local ad = get(root)
        if ad then return ad end
    end
end

local function partE()
    P("--- E: encoder bar (read only) ---")
    local api = get(GetApiDescriptor) or {}
    local names = {}
    for _, e in ipairs(api) do
        local n = tostring(type(e) == "table" and e[1] or e)
        if n:find("Encoder") or n:find("Feature") or n:find("Readout") or n:find("Attribute") then
            names[#names + 1] = n .. "(" .. tostring(type(e) == "table" and e[2] or "") .. ")"
        end
    end
    P("  API: %s", table.concat(names, " "))
    P("  now: %s", encState())
    local f = get(SelectedFeature)
    if f then P("  feature props: %s", propsLine(snap(f), nil, 40)) end
    local a = get(GetSelectedAttribute)
    if a then P("  attribute props: %s", propsLine(snap(a), nil, 40)) end

    local ad = attrDefs()
    P("  AttributeDefinitions: %s, children: %s", desc(ad), (function()
        local t = {} for _, c in ipairs(kids(ad)) do t[#t + 1] = desc(c) end return table.concat(t, " ") end)())
    local fgs = get(function() return ad.FeatureGroups end)
    local attrsByFeature = {}
    local attrs = get(function() return ad.Attributes end)
    for i, at in ipairs(kids(attrs)) do
        local s = snap(at)
        local fname = tostring(s.FEATURE or s.Feature or "?")
        attrsByFeature[fname] = attrsByFeature[fname] or {}
        table.insert(attrsByFeature[fname], tostring(get(function() return at.name end)))
        if i == 1 then P("  first attribute props: %s", propsLine(s, nil, 40)) end
    end
    for gi, fg in ipairs(kids(fgs)) do
        P("  FG %d %s: %s", gi, desc(fg), propsLine(snap(fg), nil, 12))
        for fi, ft in ipairs(kids(fg)) do
            local s = snap(ft)
            local key
            for k, list in pairs(attrsByFeature) do
                if k:find(tostring(get(function() return ft.name end)), 1, true) then key = k end
            end
            P("    feature %d %s attrs[%s]=%s | %s", fi, desc(ft), tostring(key),
                key and table.concat(attrsByFeature[key], " ") or "", propsLine(s, nil, 10))
            if gi == 1 and fi == 1 then
                for ci, c in ipairs(kids(ft)) do
                    if ci > 6 then break end
                    P("      child %d %s: %s", ci, desc(c), propsLine(snap(c), nil, 12))
                end
            end
        end
    end
    local feats = {}
    for k in pairs(attrsByFeature) do feats[#feats + 1] = k end
    table.sort(feats)
    P("  attribute FEATURE values: %s", table.concat(feats, " | "))

    for _, src in ipairs({ { "CurrentProfile", get(CurrentProfile) }, { "CurrentUser", get(CurrentUser) },
                           { "CurrentEnvironment", get(function() return CurrentEnvironment() end) } }) do
        if src[2] then
            P("  %s: %s", src[1], propsLine(snap(src[2]), "READOUT", 20))
            P("  %s enc/feature/page props: %s", src[1],
                (function() local t = snap(src[2]); local o = {}
                    for k, v in pairs(t) do local u = k:upper()
                        if u:find("ENCODER") or u:find("FEATURE") or u:find("ATTRIB") or u:find("PAGE") then o[#o + 1] = k .. "=" .. v end
                    end table.sort(o) return table.concat(o, "; ") end)())
            local c = {}
            for _, k in ipairs(kids(src[2])) do c[#c + 1] = desc(k) end
            P("  %s children: %s", src[1], table.concat(c, " "))
        end
    end

    -- UI objects with "encoder" in class or name
    local found, visited = 0, 0
    local function walk(h, path, depth)
        if found >= 40 or visited > 30000 or depth > 9 then return end
        for i, c in ipairs(kids(h)) do
            visited = visited + 1
            local cls = tostring(get(function() return c:GetClass() end))
            local nm = tostring(get(function() return c.name end))
            local p = path .. "/" .. i
            if (cls .. " " .. nm):lower():find("encoder") then
                found = found + 1
                P("  UI %s %s '%s': %s", p, cls, nm, propsLine(snap(c), nil, 25))
                local sub = {}
                for j, cc in ipairs(kids(c)) do
                    if j > 12 then break end
                    sub[#sub + 1] = desc(cc)
                end
                if #sub > 0 then P("     children: %s", table.concat(sub, " ")) end
            end
            walk(c, p, depth + 1)
        end
    end
    for di, d in ipairs(kids(get(GetDisplayCollect))) do walk(d, "D" .. di, 1) end
    P("  UI search: %d found, %d objects visited", found, visited)
end

-- --------------------------------------------------------- M: readout modes
local MODES = { "Percent", "Physical", "Natural", "DMX", "Dec8", "Dec16", "Hex8", "Hex16", "Decimal8", "Decimal16", "Default" }
local function partM()
    P("--- M: readout modes ---")
    local pr = get(CurrentProfile)
    local orig = tostring(prop(pr, "VALUEREADOUT"))
    P("  VALUEREADOUT now '%s'", orig)
    local ok = {}
    for _, m in ipairs(MODES) do
        local s, e = pcall(function() pr:Set("VALUEREADOUT", m) end)
        local back = tostring(prop(pr, "VALUEREADOUT"))
        P("  Set '%s' -> ok=%s err=%s read back '%s'", m, tostring(s), tostring(e), back)
        if s and back:lower() == m:lower() then ok[#ok + 1] = back end
    end
    pcall(function() pr:Set("VALUEREADOUT", orig) end)
    P("  accepted: %s; restored '%s'", table.concat(ok, " "), tostring(prop(pr, "VALUEREADOUT")))
    return ok, orig
end

-- ------------------------------------------------------------- K: keywords
local function partK()
    P("--- K: encoder keywords ---")
    P("  start: %s", encState())
    for _, c in ipairs({ "FeatureGroup 2", "Feature +", "Feature -", "EncoderPage +", "EncoderPage -",
                         "Feature 2", "FeatureGroup 4", "Feature +", "FeatureGroup 1" }) do
        run(c)
        coroutine.yield(0.2)
        P("    -> %s", encState())
    end
end

-- -------------------------------------------------------- A: At + step test
local function lastSel()
    local idx, last, n = get(SelectionFirst), nil, 0
    while idx and n < 20000 do last, n = idx, n + 1; idx = get(function() return SelectionNext(idx) end) end
    return last
end

local function hex(s) return tonumber((tostring(s or ""):gsub("%s", "")), 16) end

local function readVal(sf, name)
    local ai = get(function() return GetAttributeIndex(name) end)
    local ui = ai and get(function() return GetUIChannelIndex(sf, ai) end)
    if not ui or ui < 0 then return "n/a" end
    local pp = get(function() return GetProgPhaser(ui, false) end)
    if not (type(pp) == "table" and type(pp[1]) == "table") then return "not in programmer" end
    local v, pct = tonumber(pp[1].absolute_value), tonumber(pp[1].absolute)
    local uic = get(function() return GetUIChannel(ui) end) or {}
    for _, cf in ipairs(kids(uic.logical_channel)) do
        local df, dt = hex(prop(cf, "DMXFROM")), hex(prop(cf, "DMXTO"))
        if v and df and dt and v >= df and v <= dt then
            local f = (dt > df) and (v - df) / (dt - df) or 0
            local pf, pt = tonumber(prop(cf, "PHYSICALFROM")), tonumber(prop(cf, "PHYSICALTO"))
            return string.format("prog%%=%.4f phys=%s dmx24=%d", pct or -1,
                (pf and pt) and string.format("%.4f", pf + (pt - pf) * f) or "?", v)
        end
    end
    return string.format("prog%%=%s raw=%s", tostring(pct), tostring(v))
end

local function partA(modes, orig)
    P("--- A: At + step ---")
    if not ask("Part A selects Group 1 and changes Pan and Dimmer in the programmer\n" ..
        "in each readout mode, then CLEARS THE PROGRAMMER. Run?", "Run") then
        P("  skipped by user"); return
    end
    local pr = get(CurrentProfile)
    for _, m in ipairs(modes) do
        pcall(function() pr:Set("VALUEREADOUT", m) end)
        P("  mode '%s'", tostring(prop(pr, "VALUEREADOUT")))
        run("ClearAll"); run("Group 1")
        run('Attribute "Pan" At Absolute Physical 10')
        run('Attribute "Dimmer" At Absolute Physical 0.5')
        coroutine.yield(0.3)
        local sf = lastSel()
        for _, step in ipairs({ "0", "+ 1", "+ 5", "+ 0.1", "- 1" }) do
            if step ~= "0" then
                run('Attribute "Pan" At ' .. step)
                run('Attribute "Dimmer" At ' .. step)
                coroutine.yield(0.3)
            end
            P("    after %-5s Pan %s | Dimmer %s", step == "0" and "start" or step, readVal(sf, "Pan"), readVal(sf, "Dimmer"))
        end
    end
    pcall(function() pr:Set("VALUEREADOUT", orig) end)
    run("ClearAll")
    P("  readout restored '%s', programmer cleared", tostring(prop(pr, "VALUEREADOUT")))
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
        local got
        for _, e in ipairs(windows(sc)) do
            if e.x == fa.x and e.y == fa.y and e.name:lower() == typ:lower() then got = e end
        end
        P("    -> %s", got and string.format("stored as '%s' %sx%s", got.name, tostring(got.w), tostring(got.h)) or "NOT stored")
        cleanup()
    end
    local tw, th = math.min(fa.w, 12), math.min(fa.h, 8)
    for n in pairs(others) do try("hand-added name " .. n, n, tw, th) end
    for _, n in ipairs({ "WindowMeshPool", "windowMeshPool", "WindowWorldPool", "windowworldpool", "WINDOWWORLDPOOL" }) do
        try("name " .. n, n, tw, th)
    end
    try("eighth len 18x18", "windowGroupPool", 18, 18)
    try("eighth wid 36x9", "windowGroupPool", 36, 9)
    try("eighth wid display-2 size 32x7", "windowGroupPool", 32, 7)
    P("  done; leftovers cleaned")
end

return function()
    P("=== SDDiag 0.6, %s ===", tostring(get(Version)))
    local ok, e = pcall(partE); if not ok then P("partE error %s", tostring(e)) end
    local modes, orig = partM()
    partK()
    partA(modes, orig)
    partW()
    P("=== done. Copy the SDD6 lines back. ===")
end
