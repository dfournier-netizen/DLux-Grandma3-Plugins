--[[
    DLuxPositions.lua  v0.2.3
    grandMA3 plugin -- target 2.5.1 (onPC + console)

    PURPOSE:
        Builds venue-agnostic, UNIVERSAL Position presets ("looks") once, from
        10 calibration (Cal) presets. A look holds no group: select any group
        (CreateFixtureGroups groups run SR -> SL) and call the look. Every look
        references the Cal presets (directly or through Cal-linked MAgic
        spreads), so re-storing a Cal preset updates every look.

        Pool layout from the start slot (Position pool 2):
            10 Cal presets     Pan Far L / L / Ctr / R / Far R,
                               Tilt Low / Low-Mid / Mid / Mid-High / High
                               (entered in PHYSICAL degrees)
            26 MAgic spreads   Pan Fan Narrow / Wide; Tilt Up / Down / V / A per
                               level and width (building blocks, Cal-linked)
            97 looks           recipe presets: one Pan line + one Tilt line,
                               NO selection, MAtricks on the line

    HOW THE LOOKS ARE MADE (PosDiag 0.3 - 0.6.1, 2.5.1.1, Dom by eye):
        Fan Out        spread, no MAtricks
        Fan In / Invert Fan               spread + INVERTX
        Ramp R-L       Tilt Down spread (INVERTX only flips pan: InvertStyle,
                       Dom hand test 2026-12-15)
        Split / Cross  one Cal point + XWINGS 2 + PHASERTRANSFORM Mirror
        X's / Odd-Even Split / Zipper     spread + XGROUP 2
        Mirror Fan     spread + XWINGS 2 + PHASERTRANSFORM Mirror
        Scissor        spread + XWINGS 2 + XINVW
        Inverted X's   spread + XGROUP 2 + INVERTX   (not yet seen by eye)
        Spreads follow the called group's grid order (CFG: SR -> SL).

    LEFT / RIGHT = HOUSE left / right.

    SEED FIXTURES:
        Select at least 3 moving heads before running. They are only used to
        store the presets (universal data); the looks work on any selection.

    COMMAND LINE (main's 2nd argument):
        Plugin "DLux Positions" "start=?"     ask for the start slot, then open
        Plugin "DLux Positions" "start=201"   open with 201 filled in
        Plugin "DLux Positions" "icons"       (re)assign icons by preset name
--]]

local pluginName    = select(1, ...)
local componentName = select(2, ...)
local signalTable   = select(3, ...)
local myHandle      = select(4, ...)

local PLUGIN_VERSION = "0.2.3"
local POOL           = 2
local DEFAULT_START  = 101
local ICON_FOLDER    = "DLuxPositions_Color"   -- under gma3_library/media/images (v0.2.3: colour-coded set)

local _MAPrintf, _MAErrPrintf = Printf, ErrPrintf
local function P(fmt, ...) _MAPrintf("%s", "DLuxPositions: " .. (select("#", ...) > 0 and string.format(fmt, ...) or fmt)) end
local function E(fmt, ...) _MAErrPrintf("%s", "DLuxPositions: " .. (select("#", ...) > 0 and string.format(fmt, ...) or fmt)) end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
local function trim(s) return s and tostring(s):match("^%s*(.-)%s*$") or "" end
local function get(h, k) local ok, v = pcall(function() return h[k] end); if ok then return v end; return nil end
local function kids(h) local ok, k = pcall(function() return h:Children() end); if ok and type(k) == "table" then return k end; return {} end
local function maxNo(pool) local m = 0; for _, k in ipairs(kids(pool)) do local no = get(k, "no"); if type(no) == "number" and no > m then m = no end end; return m end
local function byNo(pool)
    local t = {}
    for _, k in ipairs(kids(pool)) do local no = get(k, "no"); if type(no) == "number" then t[no] = k end end
    return t
end
local function findByNo(pool, no) for _, k in ipairs(kids(pool)) do if get(k, "no") == no then return k end end return nil end
local function findByName(pool, nm) for _, k in ipairs(kids(pool)) do if get(k, "name") == nm then return k end end return nil end

local CMDLOG = false
local function cmd(fmt, ...)
    local c = select("#", ...) > 0 and string.format(fmt, ...) or fmt
    local ok, r = pcall(Cmd, c)
    local s = ok and tostring(r) or ("LUAERR " .. tostring(r))
    if CMDLOG or not s:lower():find("ok", 1, true) then P("  cmd> %s => %s", c:sub(1, 160), s) end
    return s
end
local function okCmd(s) return s:lower():find("ok", 1, true) ~= nil end

local function posPool()
    local pp = get(DataPool(), "PresetPools")
    for _, k in ipairs(kids(pp)) do if get(k, "no") == POOL then return k end end
    return nil
end
local function appearancePool() return get(ShowData(), "Appearances") end

-- fids of a selection in selection order
local function selectionFids()
    local out = {}
    local okF, idx = pcall(SelectionFirst)
    if not okF then return out end
    while idx and #out < 5000 do
        local okS, sf = pcall(GetSubfixture, idx)
        local fid = okS and sf and get(sf, "fid") or nil
        if fid then out[#out + 1] = fid end
        local okN, nx = pcall(SelectionNext, idx)
        if not okN then break end
        idx = nx
    end
    return out
end
-- select fids in chunks (command length limit ~2000 chars)
local function selectFids(fids)
    cmd("ClearAll")
    local chunk = {}
    local len = 0
    local function flushChunk()
        if #chunk > 0 then cmd("Fixture " .. table.concat(chunk, "+")); chunk = {}; len = 0 end
    end
    for _, f in ipairs(fids) do
        local s = tostring(f)
        if len + #s > 1100 then flushChunk() end
        chunk[#chunk + 1] = s; len = len + #s + 1
    end
    flushChunk()
end

-------------------------------------------------------------------------------
-- Colours (same Color Group technique as CreateFixtureGroups)
-------------------------------------------------------------------------------
local UI_BG_IDX = 30.12
local C = {}
local function colorDef(name, rgba)
    local groups = get(get(Root(), "ColorTheme"), "ColorGroups")
    if not groups then return nil end
    local grp = groups["DP"]
    if not grp then
        local gIdx = 1
        while groups[gIdx] ~= nil do gIdx = gIdx + 1 end
        Cmd("cd root / nu"); Cmd('cd "ColorTheme" / nu'); Cmd('cd "ColorGroups" / nu')
        Cmd("store " .. gIdx .. " /nu"); Cmd("label " .. gIdx .. ' "DP" /nu'); Cmd("cd root / nu")
        grp = groups["DP"]
        if not grp then return nil end
    end
    local entry = grp[name]
    local idx
    if entry then idx = entry.index else
        idx = 1
        while grp[idx] ~= nil do idx = idx + 1 end
        Cmd("cd root / nu"); Cmd('cd "ColorTheme" / nu'); Cmd('cd "ColorGroups" / nu'); Cmd('cd "DP" / nu')
        Cmd("store " .. idx .. " /nu"); Cmd("label " .. idx .. ' "' .. name .. '" /nu'); Cmd("cd root / nu")
    end
    Cmd("cd root / nu"); Cmd('cd "ColorTheme" / nu'); Cmd('cd "ColorGroups" / nu'); Cmd('cd "DP" / nu')
    Cmd(string.format('set %d RGBA="%s" /nu', idx, rgba)); Cmd("cd root / nu")
    return "DP." .. name
end
local function initColors()
    C.title = colorDef("DP_TITLE", "00D8A6FF")
    C.go    = colorDef("DP_GO",    "00B050FF")
    C.abort = colorDef("DP_ABORT", "CC2200FF")
    C.on    = colorDef("DP_ON",    "2F6FD6FF")
    C.off   = colorDef("DP_OFF",   "3A3A3AFF")
    C.swap  = colorDef("DP_SWAP",  "FF6600FF")
    C.btn   = colorDef("DP_BTN",   "6B6B6BFF")
end


-------------------------------------------------------------------------------
-- Calibration points, spreads and looks (data)
-------------------------------------------------------------------------------
-- key, preset name, attribute, seed value (PHYSICAL degrees), icon file
local CAL = {
    { k = "PFL", name = "DP Cal Pan Far L",     attr = "Pan",  v = -75, icon = "DP_Cal_PanFarL.png" },
    { k = "PL",  name = "DP Cal Pan L",         attr = "Pan",  v = -60, icon = "DP_Cal_PanL.png" },
    { k = "PC",  name = "DP Cal Pan Ctr",       attr = "Pan",  v = 0,   icon = "DP_Cal_PanCtr.png" },
    { k = "PR",  name = "DP Cal Pan R",         attr = "Pan",  v = 60,  icon = "DP_Cal_PanR.png" },
    { k = "PFR", name = "DP Cal Pan Far R",     attr = "Pan",  v = 75,  icon = "DP_Cal_PanFarR.png" },
    { k = "TL",  name = "DP Cal Tilt Low",      attr = "Tilt", v = 55,  icon = "DP_Cal_TiltLow.png" },
    { k = "TLM", name = "DP Cal Tilt Low-Mid",  attr = "Tilt", v = 65,  icon = "DP_Cal_TiltLowMid.png" },
    { k = "TM",  name = "DP Cal Tilt Mid",      attr = "Tilt", v = 75,  icon = "DP_Cal_TiltMid.png" },
    { k = "TMH", name = "DP Cal Tilt Mid-High", attr = "Tilt", v = 85,  icon = "DP_Cal_TiltMidHigh.png" },
    { k = "TH",  name = "DP Cal Tilt High",     attr = "Tilt", v = 95,  icon = "DP_Cal_TiltHigh.png" },
}
local LEVELS = { "High", "Mid", "Low" }
local WIDTHS = { "Narrow", "Wide" }
local LEVEL_PT = { High = "TH", Mid = "TM", Low = "TL" }
-- tilt range ends per level / width (Dom 10:25)
local TRANGE = {
    High = { Narrow = { "TMH", "TH" }, Wide = { "TM", "TH" } },
    Mid  = { Narrow = { "TLM", "TMH" }, Wide = { "TL", "TH" } },
    Low  = { Narrow = { "TL", "TLM" }, Wide = { "TL", "TM" } },
}

-- MAgic spreads (Cal-linked building blocks): key -> steps (Cal keys), name
local SPREADS = {}
local function addSpread(k, steps, name) SPREADS[#SPREADS + 1] = { k = k, steps = steps, name = name } end
addSpread("FAN_N", { "PL", "PR" },   "DP Spread Pan Fan Narrow")
addSpread("FAN_W", { "PFL", "PFR" }, "DP Spread Pan Fan Wide")
for _, lv in ipairs(LEVELS) do
    for _, w in ipairs(WIDTHS) do
        local lo, hi = TRANGE[lv][w][1], TRANGE[lv][w][2]
        local tag = lv .. "_" .. w
        addSpread("UP_" .. tag, { lo, hi },     "DP Spread Tilt Up " .. lv .. " " .. w)
        addSpread("DN_" .. tag, { hi, lo },     "DP Spread Tilt Down " .. lv .. " " .. w)
        addSpread("V_" .. tag,  { hi, lo, hi }, "DP Spread Tilt V " .. lv .. " " .. w)
        addSpread("A_" .. tag,  { lo, hi, lo }, "DP Spread Tilt A " .. lv .. " " .. w)
    end
end

-- MAtricks on a recipe line (property name -> value)
local MIRROR  = { XWINGS = "2", PHASERTRANSFORM = "Mirror" }   -- Split / Cross / Mirror Fan
local SCISSOR = { XWINGS = "2", XINVW = "Yes" }
local GROUP2  = { XGROUP = "2" }                               -- X's / Odd-Even / Zipper
local INVX    = { INVERTX = "Yes" }                            -- reversed spread
local GROUP2INV = { XGROUP = "2", INVERTX = "Yes" }

-- a recipe line: attribute ("pan" | "tilt"), Cal / spread key, MAtricks
local function Ln(axis, ref, mt) return { axis = axis, ref = ref, mt = mt } end
local function fw(w) return w == "Wide" and "W" or "N" end
local function tiltAt(lv) return Ln("tilt", LEVEL_PT[lv]) end
local function point(panRef, mt) return function(lv) return { Ln("pan", panRef, mt), tiltAt(lv) } end end
local function fan(mt) return function(lv, w) return { Ln("pan", "FAN_" .. fw(w), mt), tiltAt(lv) } end end
local function tiltSpread(kind, mt) return function(lv, w)
    return { Ln("pan", "PC"), Ln("tilt", kind .. "_" .. lv .. "_" .. w, mt) } end end

-- label, key (icon), widths?, builder(level, width)
local LOOKS = {
    { key = "Left",  label = "Left",      fn = point("PL") },
    { key = "Right", label = "Right",     fn = point("PR") },
    { key = "Ctr",   label = "Ctr",       fn = point("PC") },
    { key = "FarL",  label = "Far Left",  fn = point("PFL") },
    { key = "FarR",  label = "Far Right", fn = point("PFR") },
    { key = "Split", label = "Split",     fn = point("PL", MIRROR) },
    { key = "OddEvenSplit", label = "Odd/Even Split", fn = function(lv) return { Ln("pan", "FAN_W", GROUP2), tiltAt(lv) } end },
    { key = "FanOut",    label = "Fan Out",    widths = true, fn = fan() },
    { key = "FanIn",     label = "Fan In",     fn = function(lv) return { Ln("pan", "FAN_N", INVX), tiltAt(lv) } end },
    { key = "InvertFan", label = "Invert Fan", fn = function(lv) return { Ln("pan", "FAN_W", INVX), tiltAt(lv) } end },
    { key = "MirrorFan", label = "Mirror Fan", widths = true, fn = fan(MIRROR) },
    { key = "Scissor",   label = "Scissor",    widths = true, fn = fan(SCISSOR) },
    { key = "Cross", label = "Cross",        fn = point("PR", MIRROR) },
    { key = "Xs",    label = "X's",          fn = function(lv) return { Ln("pan", "FAN_N", GROUP2), tiltAt(lv) } end },
    { key = "InvXs", label = "Inverted X's", fn = function(lv) return { Ln("pan", "FAN_N", GROUP2INV), tiltAt(lv) } end },
    { key = "RampLR", label = "Ramp L-R", widths = true, fn = tiltSpread("UP") },
    { key = "RampRL", label = "Ramp R-L", widths = true, fn = tiltSpread("DN") },
    { key = "V",      label = "V",        widths = true, fn = tiltSpread("V") },
    { key = "A",      label = "A",        widths = true, fn = tiltSpread("A") },
    { key = "Zipper", label = "Zipper",   widths = true, fn = tiltSpread("UP", GROUP2) },
    { key = "Sunburst", label = "Sunburst", widths = true, fn = function(lv, w) return {
        Ln("pan", "FAN_" .. fw(w)), Ln("tilt", "V_" .. lv .. "_" .. w) } end },
    { key = "Chevron",  label = "Chevron",  widths = true, fn = function(lv, w) return {
        Ln("pan", "FAN_" .. fw(w)), Ln("tilt", "UP_" .. lv .. "_" .. w) } end },
}

-- expand to the 96 level looks + Home, in pool order
local function lookList()
    local out = {}
    for _, d in ipairs(LOOKS) do
        for _, lv in ipairs(LEVELS) do
            if d.widths then
                for _, w in ipairs(WIDTHS) do
                    out[#out + 1] = { name = d.label .. " " .. lv .. " " .. w, lines = d.fn(lv, w),
                        icon = string.format("DP_%s_%s_%s.png", d.key, lv, w) }
                end
            else
                out[#out + 1] = { name = d.label .. " " .. lv, lines = d.fn(lv),
                    icon = string.format("DP_%s_%s.png", d.key, lv) }
            end
        end
    end
    out[#out + 1] = { name = "Home", home = true, icon = "DP_Home.png" }
    return out
end

-- preset name -> icon file (for the icons-only mode)
local function iconMap()
    local m = {}
    for _, c in ipairs(CAL) do m[c.name] = c.icon end
    for _, l in ipairs(lookList()) do m[l.name] = l.icon end
    return m
end

-------------------------------------------------------------------------------
-- Presets
-------------------------------------------------------------------------------
local function storeCal(no, c, seedFids)
    local other = (c.attr == "Pan") and "Tilt" or "Pan"
    selectFids(seedFids)
    cmd('Attribute "%s" At Absolute Physical %s', c.attr, tostring(c.v))
    cmd('Off Attribute "%s"', other)
    cmd('Store Preset %d.%d "%s" /Universal /nc', POOL, no, c.name)
    cmd("ClearAll")
    return findByNo(posPool(), no)
end

local function storeSpread(no, s, calSlot, stepFids)
    local blk = {}
    for i = 1, #s.steps do blk[i] = tostring(stepFids[i]) end
    cmd("ClearAll")
    cmd("Fixture " .. table.concat(blk, "+"))
    for _, ck in ipairs(s.steps) do
        cmd("Next")
        cmd("At Preset %d.%d", POOL, calSlot[ck])
    end
    cmd("Set")
    cmd('Store Preset %d.%d "%s" /Embed /Selective /nc', POOL, no, s.name)
    cmd("Set Preset %d.%d Property 'MAgic' 'Yes'", POOL, no)
    cmd('Set Preset %d.%d Property "PresetMode" "Universal"', POOL, no)
    cmd("ClearAll")
    return findByNo(posPool(), no)
end

-- Home: fixture default Pan/Tilt, stored /Universal. Tries "At Default" first,
-- then falls back to physical 0 / 0 (logged).
local function storeHome(no, seedFids)
    selectFids(seedFids)
    local r1 = cmd('Attribute "Pan" At Default')
    local r2 = cmd('Attribute "Tilt" At Default')
    local how = "default values"
    if not (okCmd(r1) and okCmd(r2)) then
        cmd('Attribute "Pan" At Absolute Physical 0'); cmd('Attribute "Tilt" At Absolute Physical 0')
        how = "Pan 0 / Tilt 0 deg (At Default not accepted)"
    end
    cmd('Store Preset %d.%d "Home" /Universal /nc', POOL, no)
    cmd("ClearAll")
    P("  Home stored with %s", how)
    return findByNo(posPool(), no)
end

-- one look: recipe lines with NO selection in the programmer part, then Store
local MT_ORDER = { "XWINGS", "XGROUP", "XINVW", "INVERTX", "PHASERTRANSFORM" }
local function storeLook(no, look, presetOf)
    cmd("ClearAll")
    local okPP, pp = pcall(ProgrammerPart)
    if not (okPP and pp) then E("ProgrammerPart() not available"); return nil, 0 end
    local lines, problems = 0, {}
    for _, ln in ipairs(look.lines) do
        local preset = presetOf(ln.ref)
        if preset then
            local okA, rec = pcall(function() return pp:Append("StandardRecipe") end)
            if okA and rec then
                pcall(function() rec.values = preset end)
                if ln.mt then
                    for _, prop in ipairs(MT_ORDER) do
                        local v = ln.mt[prop]
                        if v then
                            pcall(function() rec:Set(prop, v) end)
                            local okR, got = pcall(function() return rec:Get(prop, Enums.Roles.Display) end)
                            if not okR or tostring(got) ~= v then
                                problems[#problems + 1] = string.format("%s=%s read '%s'", prop, v, tostring(got))
                            end
                        end
                    end
                end
                lines = lines + 1
            end
        else
            problems[#problems + 1] = "no preset for " .. tostring(ln.ref)
        end
    end
    if lines == 0 then cmd("ClearAll"); return nil, 0, problems end
    cmd('Store Preset %d.%d "%s" /nc', POOL, no, look.name)
    cmd('Set Preset %d.%d Property "PresetMode" "Universal"', POOL, no)
    cmd("ClearAll")
    return findByNo(posPool(), no), lines, problems
end

-------------------------------------------------------------------------------
-- Icons
-------------------------------------------------------------------------------
local function iconDir()
    local ok, p = pcall(GetPath, Enums.PathType.Library)
    if not ok or not p then return nil end
    return tostring(p):gsub("\\", "/") .. "/media/images/" .. ICON_FOLDER
end
local function fileExists(path)
    local ok, f = pcall(io.open, path, "rb")
    if ok and f then f:close(); return true end
    return false
end
-- items = { { preset = handle, no = n, icon = file } }; returns count assigned
local function assignIcons(items, appStart)
    local dir = iconDir()
    if not dir then E("icons: library path not found"); return 0, 0 end
    local ap = appearancePool()
    local used = ap and byNo(ap) or {}
    -- existing appearances by name are reused (a re-run does not duplicate them)
    local byName = {}
    if ap then
        for _, a in ipairs(kids(ap)) do
            local nm, no = get(a, "name"), get(a, "no")
            if nm and type(no) == "number" and not byName[nm] then byName[nm] = no end
        end
    end
    local APP_MAX = 9999
    local slot = appStart or ((ap and maxNo(ap) or 0) + 1)
    local wrapped = false
    -- next free appearance slot; when the end of the pool is reached, fill gaps from 1
    local function nextFree()
        while true do
            if slot > APP_MAX then
                if wrapped then return nil end
                wrapped = true
                slot = 1
            end
            if not used[slot] then return slot end
            slot = slot + 1
        end
    end
    local made, missing, failed, reused, cache = 0, 0, 0, 0, {}
    for _, it in ipairs(items) do
        if it.preset and it.icon then
            local appNo = cache[it.icon]
            if not appNo then
                local nm = it.icon:gsub("%.png$", "")
                if byName[nm] then
                    appNo = byName[nm]
                    cache[it.icon] = appNo
                    reused = reused + 1
                elseif fileExists(dir .. "/" .. it.icon) then
                    slot = nextFree()
                    if not slot then
                        E("icons: appearance pool is full -- %s skipped", it.icon)
                        cache[it.icon] = false
                        failed = failed + 1
                        goto continue
                    end
                    if not okCmd(cmd('Store Appearance %d "%s" /nc', slot, nm)) then
                        E("icons: could not create appearance %d for %s", slot, it.icon)
                        used[slot] = true
                        cache[it.icon] = false
                        failed = failed + 1
                        goto continue
                    end
                    cmd('Set Appearance %d Property "MediaFileName" "CUSTOM/%s/%s"', slot, ICON_FOLDER, it.icon)
                    for _, kv in ipairs({ { "BackAlpha", 0 }, { "ImageR", 255 }, { "ImageG", 255 },
                                          { "ImageB", 255 }, { "ImageAlpha", 255 } }) do
                        cmd('Set Appearance %d Property "%s" %d', slot, kv[1], kv[2])
                    end
                    used[slot] = true
                    appNo = slot
                    cache[it.icon] = slot
                else
                    missing = missing + 1
                    cache[it.icon] = false
                end
            end
            if appNo then
                if okCmd(cmd("Assign Appearance %d At Preset %d.%d", appNo, POOL, it.no)) then
                    made = made + 1
                else
                    failed = failed + 1
                end
            end
        end
        ::continue::
        coroutine.yield()
    end
    P("Icons: %d preset(s) got an appearance (%d existing appearance(s) reused), %d icon file(s) not found in %s, %d failed",
        made, reused, missing, dir, failed)
    return made, missing, failed
end


-------------------------------------------------------------------------------
-- Dialog: start slot + appearance start
-------------------------------------------------------------------------------
-- st = { start, appStart, nSel }
local function showDialog(overlay, st)
    local result, done = nil, false
    local base = overlay:Append("BaseInput")
    base.W = 1100; base.H = 520
    base.Columns = 1; base.Rows = 3
    base[1][1].SizePolicy = "Fixed"; base[1][1].Size = 55
    base[1][2].SizePolicy = "Stretch"
    base[1][3].SizePolicy = "Fixed"; base[1][3].Size = 70
    base.AutoClose = "No"; base.CloseOnEscape = "Yes"; base.BackColor = UI_BG_IDX

    local tb = base:Append("TitleBar")
    tb.Columns = 2; tb.Rows = 1; tb.Anchors = "0,0"
    tb[2][2].SizePolicy = "Fixed"; tb[2][2].Size = 44
    local tt = tb:Append("TitleButton")
    tt.Text = "DLux Positions v" .. PLUGIN_VERSION; tt.Font = "Regular28"; tt.Anchors = "0,0"
    local close = tb:Append("CloseButton"); close.Anchors = "1,0"; close.plugincomponent = myHandle
    close.clicked = "dpClose"
    tb.BackColor = C.title

    local sb = base:Append("ScrollBox"); sb.Name = "dpScroll"; sb.Anchors = "0,1"
    local y = 10
    local function label(text, x, w, h, font)
        local o = sb:Append("UIObject")
        o.Text = text; o.Font = font or "Regular24"; o.TextalignmentH = "Left"
        o.X = x; o.Y = y; o.W = w; o.H = h or 60
        return o
    end
    local function edit(val, x, w, cb)
        local e = sb:Append("LineEdit")
        e.Text = val; e.Font = "Regular24"; e.TextalignmentH = "Centre"
        e.X = x; e.Y = y; e.W = w; e.H = 60
        e.plugincomponent = myHandle; e.textchanged = cb
        return e
    end
    local cur = { start = st.start, appStart = st.appStart }
    label("Start slot (Position pool)", 20, 420); edit(cur.start, 460, 200, "dpStart")
    y = y + 75
    label("Appearance start (blank = after last)", 20, 420); edit(cur.appStart, 460, 200, "dpApp")
    y = y + 85
    label(string.format("Seed fixtures: %d selected%s", st.nSel,
        st.nSel < 3 and "  -- select at least 3 moving heads first" or ""), 20, 1040, 50)
    y = y + 55
    label("They are only used to store the presets. The looks hold no group: select any group and call a look.",
        20, 1040, 50, "Regular20")
    y = y + 50
    label(string.format("Creates %d Cal + %d spreads + %d looks (%d presets).", #CAL, #SPREADS, #lookList(),
        #CAL + #SPREADS + #lookList()), 20, 1040, 50, "Regular20")

    local grid = base:Append("UILayoutGrid")
    grid.Columns = 2; grid.Rows = 1; grid.H = 70; grid.Anchors = "0,2"
    local goB = grid:Append("Button"); goB.Anchors = "0,0"; goB.Text = "Create >"; goB.TextalignmentH = "Centre"
    goB.HasHover = "Yes"; goB.plugincomponent = myHandle; goB.clicked = "dpGo"; goB.BackColor = C.go
    local abB = grid:Append("Button"); abB.Anchors = "1,0"; abB.Text = "Abort"; abB.TextalignmentH = "Centre"
    abB.HasHover = "Yes"; abB.plugincomponent = myHandle; abB.clicked = "dpClose"; abB.BackColor = C.abort

    local function content(c) local v = get(c, "content"); if v == nil then v = get(c, "Content") end; return v end
    signalTable.dpStart = function(c) cur.start = content(c) end
    signalTable.dpApp = function(c) cur.appStart = content(c) end
    local function finish(action)
        st.start = trim(cur.start or ""); st.appStart = trim(cur.appStart or "")
        result = action
        overlay:ClearUIChildren()
        done = true
    end
    signalTable.dpGo = function() finish("go") end
    signalTable.dpClose = function() finish(nil) end
    repeat coroutine.yield() until done
    return result
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function confirm(title, msg, yes)
    coroutine.yield(); coroutine.yield()
    local ok, res = pcall(MessageBox, { title = title, message = msg,
        commands = { { value = 1, name = yes or "OK" }, { value = 0, name = "Cancel" } } })
    return ok and type(res) == "table" and res.result == 1
end
local function info(title, msg)
    coroutine.yield(); coroutine.yield()
    pcall(MessageBox, { title = title, message = msg, commands = { { value = 1, name = "OK" } } })
end

local function build(st, seedFids)
    local start = tonumber(st.start)
    if not start or start < 1 or start ~= math.floor(start) then
        info("DLux Positions", "Start slot must be a whole number (got '" .. tostring(st.start) .. "')."); return false
    end
    local appStart = nil
    if st.appStart ~= "" then
        appStart = tonumber(st.appStart)
        if not appStart or appStart < 1 then info("DLux Positions", "Appearance start must be a number or blank."); return false end
    end
    if #seedFids < 3 then
        info("DLux Positions", "Select at least 3 moving heads before running (seed fixtures for storing the presets).")
        return false
    end

    local looks = lookList()
    local total = #CAL + #SPREADS + #looks
    local pool = posPool()
    if not pool then E("Position pool not found"); return false end
    local used = byNo(pool)
    local clash = {}
    for n = start, start + total - 1 do if used[n] then clash[#clash + 1] = n end end
    if #clash > 0 then
        info("DLux Positions", string.format(
            "Position presets %d - %d are needed, but %d of them are in use (first: %d).\n" ..
            "Pick another start slot (or run the start-slot macro).", start, start + total - 1, #clash, clash[1]))
        return false
    end
    if not confirm("DLux Positions", string.format(
        "Create %d presets in Position %d - %d?\n\n%d Cal + %d MAgic spreads + %d universal looks\n" ..
        "Seed fixtures: %d (only used to store the presets).\nThe programmer is cleared.",
        total, start, start + total - 1, #CAL, #SPREADS, #looks, #seedFids), "Create") then
        P("cancelled -- nothing stored.")
        return false
    end

    local prog = StartProgress("DLux Positions")
    pcall(SetProgressRange, prog, 0, total + 1)
    local done = 0
    local function tick(text)
        done = done + 1
        pcall(SetProgress, prog, done)
        if text then pcall(SetProgressText, prog, text) end
        coroutine.yield()
    end

    -- 1. Cal presets
    local slot = start
    local calSlot = {}
    for _, c in ipairs(CAL) do
        storeCal(slot, c, seedFids); calSlot[c.k] = slot; slot = slot + 1
        tick("Cal: " .. c.name)
    end
    -- 2. MAgic spreads
    local spreadSlot = {}
    for _, s in ipairs(SPREADS) do
        storeSpread(slot, s, calSlot, seedFids); spreadSlot[s.k] = slot; slot = slot + 1
        tick("Spread: " .. s.name)
    end
    -- 3. looks
    pool = posPool()
    local handles = {}
    local function presetOf(ref)
        local no = calSlot[ref] or spreadSlot[ref]
        if not no then return nil end
        if handles[no] == nil then handles[no] = findByNo(pool, no) or false end
        return handles[no] or nil
    end
    local iconItems = {}
    for i = 1, #CAL do iconItems[#iconItems + 1] = { no = start + i - 1, icon = CAL[i].icon } end
    local bad, warn = 0, 0
    for _, look in ipairs(looks) do
        local h, n, problems
        if look.home then
            h = storeHome(slot, seedFids)
        else
            h, n, problems = storeLook(slot, look, presetOf)
            if problems and #problems > 0 then
                warn = warn + 1
                E("  look '%s': %s", look.name, table.concat(problems, "; "))
            end
        end
        if not h then bad = bad + 1; E("  look '%s' not stored", look.name) end
        iconItems[#iconItems + 1] = { no = slot, icon = look.icon }
        slot = slot + 1
        tick("Look: " .. look.name)
    end

    -- 4. icons
    pool = posPool()
    for _, it in ipairs(iconItems) do it.preset = findByNo(pool, it.no) end
    local made, missing = assignIcons(iconItems, appStart)
    tick("Icons")
    pcall(StopProgress, prog)

    P("=== DLux Positions v%s done: Position %d - %d (%d Cal, %d spreads, %d looks, %d failed, %d with MAtricks warnings) ===",
        PLUGIN_VERSION, start, slot - 1, #CAL, #SPREADS, #looks, bad, warn)
    info("DLux Positions", string.format(
        "Done: Position %d - %d.\n%d Cal presets, %d MAgic spreads, %d looks%s.\nIcons: %d assigned, %d file(s) not found.\n\n" ..
        "Select any group and call a look.\nCalibrate by storing into the 'DP Cal' presets (Store /Merge); every look follows.",
        start, slot - 1, #CAL, #SPREADS, #looks,
        (bad + warn) > 0 and string.format(" (%d failed, %d warnings -- see System Monitor)", bad, warn) or "",
        made, missing))
    return true
end

-- icons-only mode: match existing presets by name
local function iconsOnly()
    local pool = posPool()
    if not pool then E("Position pool not found"); return end
    local m = iconMap()
    local items = {}
    -- "Home" is a common name: only the DLux one (right after "Chevron Low Wide")
    local lastLook = findByName(pool, "Chevron Low Wide")
    local homeNo = lastLook and (get(lastLook, "no") + 1) or nil
    for _, p in ipairs(kids(pool)) do
        local nm, no = get(p, "name"), get(p, "no")
        if nm and m[nm] and (nm ~= "Home" or no == homeNo) then
            items[#items + 1] = { preset = p, no = no, icon = m[nm] }
        end
    end
    if #items == 0 then info("DLux Positions", "No DLux Positions presets found in the Position pool."); return end
    if not confirm("DLux Positions", string.format("Assign icons to %d DLux Positions preset(s)?\nIcon folder: media/images/%s", #items, ICON_FOLDER), "Assign") then return end
    local made, missing, failed = assignIcons(items, nil)
    info("DLux Positions", string.format("Icons: %d assigned, %d file(s) not found, %d failed.", made, missing, failed))
end

-------------------------------------------------------------------------------
-- Entry point
-------------------------------------------------------------------------------
local function main(displayHandle, argument)
    local arg = trim(type(argument) == "string" and argument or "")
    initColors()
    if arg:lower() == "icons" then return iconsOnly() end
    local seedFids = selectionFids()
    local st = { start = tostring(DEFAULT_START), appStart = "", nSel = #seedFids }
    local s = arg:match("[Ss]tart%s*=%s*([^;|]+)")
    if s then
        s = trim(s)
        if s == "?" then
            coroutine.yield()
            local ok, v = pcall(TextInput, "DLux Positions: start slot (Position pool)", tostring(DEFAULT_START))
            if not ok or v == nil then P("cancelled."); return end
            st.start = trim(v)
        else
            st.start = s
        end
    end
    local overlay = GetFocusDisplay().ScreenOverlay
    P("v%s started -- %d seed fixture(s) selected.", PLUGIN_VERSION, #seedFids)
    while true do
        local action = showDialog(overlay, st)
        if action == nil then P("closed -- nothing stored."); return end
        if action == "go" and build(st, seedFids) then return end
    end
end

return main
