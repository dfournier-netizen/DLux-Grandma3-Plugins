--[[
    DLuxGobos.lua  v0.1.3
    grandMA3 plugin -- target 2.5.1 (onPC + console). Reference fixture: ERA 800 Performance.

    PURPOSE
        Finds the patched fixture types with gobo wheels and builds, from their own
        fixture-type data:
          Gobo pool (3)   Gobo 1 / Gobo 2 / animation wheel slot presets, shared by
                          every type ("G1 Slot 3" holds each type's own slot 3);
                          wheel spin + gobo rotate CW/CCW slow/med/fast (+ rotate stop)
          Beam pool (5)   Prism out + prism slots; prism rotate CW/CCW + stop
          Focus pool (6)  8 placeholders: Open / G1 / G2 / Shutter x Sharp / Soft
          Appearances     two per gobo / prism slot per type (Off / On), image = the
                          slot's own gobo picture (no files copied); Off = black back,
                          On = mid-grey back (DLux PosSeqs convention)
          State icons     presets without a fixture picture (Open / Out, Prism In, spin,
                          rotate, stop, focus) use media/images/DLuxGobos/DG_*_Off|_On.png:
                          preset + sequence = _Off, cue 1 = _On (v0.1.3)
          Groups          existing group per type, or a new one
          Sequences       one per type per preset: cue 1 = recipe line (type group +
                          preset), cooked; name "<preset> <group>"; Off appearance on
                          the sequence, On on cue 1, Prefer Cue Appearance = Yes (v0.1.1)
          Layout          per type: group button, then rows G1 / G2 (only if the type
                          has it) / Anim / Prism / Gobo rotate / Prism rotate / Focus;
                          an empty label tile left of each row (custom text + DG_Row_*
                          icon appearance when the PNG is in media/images/DLuxGobos) (v0.1.2)

    HOW VALUES ARE SET (GoboDiag 0.3-0.5, 2.5.1.1)
        Every value is written as raw DMX to the DMX channel's MAIN attribute:
            Attribute "<logical channel attribute>" At Absolute Decimal24 <dmx>
        Sub-attributes (Gobo1WheelSpin, Gobo1PosRotate ...) can't be addressed on
        the command line; MA lands in whichever channel function owns the DMX value.
        Slots: midpoint of the channel set's DMX range.
        Rates: DMX for physical = +/- pct x the attribute's largest |physical|;
               positive = clockwise (ERA, confirmed in 3D); per-type invert.
        Mode-master channel functions get their master set too (edge case, flagged).
        Images: Appearance.image = the wheel slot's GoboImage handle.

    PROGRAMMER: cleared (ClearAll) before, during and after the build.
--]]

local pluginName    = select(1, ...)
local componentName = select(2, ...)
local signalTable   = select(3, ...)
local myHandle      = select(4, ...)

local VERSION   = "0.1.3"
local BACK_OFF, BACK_ON = { 0, 0, 0 }, { 128, 128, 128 }   -- DLux PosSeqs convention
local TAG       = "DLuxGobos: "
local POOL_GOBO, POOL_BEAM, POOL_FOCUS = 3, 5, 6
local DEF_SPEEDS = { 5, 25, 60 }
local EL_W, EL_H, EL_GAP, SECTION_GAP = 100, 100, 10, 60

-------------------------------------------------------------------------------
-- Log + helpers
-------------------------------------------------------------------------------
local LOG = { path = nil, buf = {} }
local function flush()
    if not LOG.path or #LOG.buf == 0 then LOG.buf = {}; return end
    local ok, f = pcall(io.open, LOG.path, "a")
    if ok and f then f:write(table.concat(LOG.buf, "\n") .. "\n"); f:close() end
    LOG.buf = {}
end
local function fmt(f, ...) return select("#", ...) > 0 and string.format(f, ...) or f end
local function L(f, ...) local s = fmt(f, ...); if LOG.path then LOG.buf[#LOG.buf + 1] = s; if #LOG.buf > 200 then flush() end end end
local function P(f, ...) local s = fmt(f, ...); L("%s", s); Printf("%s", TAG .. s) end
local function E(f, ...) local s = fmt(f, ...); L("ERROR %s", s); ErrPrintf("%s", TAG .. s) end
local function logOpen()
    local ok, p = pcall(GetPath, Enums.PathType.Library)
    if not ok or not p then return end
    local ts = (os.date and os.date("%Y%m%d_%H%M%S")) or "run"
    local path = tostring(p):gsub("\\", "/") .. "/DLuxGobos_" .. ts .. ".txt"
    local okF, f = pcall(io.open, path, "w")
    if okF and f then f:write("DLuxGobos " .. VERSION .. "\n"); f:close(); LOG.path = path end
end

local function get(h, k) local ok, v = pcall(function() return h[k] end); if ok then return v end; return nil end
local function kids(h) local ok, k = pcall(function() return h:Children() end); if ok and type(k) == "table" then return k end; return {} end
local function cls(h) local ok, c = pcall(function() return h:GetClass() end); return ok and tostring(c) or "?" end
local function name(h) return tostring(get(h, "name")) end
local function disp(h, p) local ok, d = pcall(function() return h:Get(p, Enums.Roles.Display) end); return ok and tostring(d) or "ERR" end
local function hkey(h) local ok, i = pcall(HandleToInt, h); return ok and i or tostring(h) end
local function noOf(h) return h and tonumber(get(h, "no")) or nil end
local function findByNo(pool, no) for _, k in ipairs(kids(pool)) do if noOf(k) == no then return k end end return nil end
local function maxNo(pool) local m = 0; for _, k in ipairs(kids(pool)) do local n = noOf(k); if n and n > m then m = n end end; return m end
local function q(s) return (tostring(s or ""):gsub('"', "'")) end
local function trim(s) return tostring(s or ""):match("^%s*(.-)%s*$") end
local function hex24(s) return tonumber(tostring(s or ""):match("^%s*(%x+)%s*$") or "", 16) end
local function phys(s) return tonumber(tostring(s or ""):match("^%s*(-?[%d%.]+)")) end
local function child(h, nm)
    for _, c in ipairs(kids(h)) do if name(c):upper() == nm or cls(c):upper() == nm then return c end end
    return nil
end

local NCMD = 0
local function cmd(f, ...)
    local c = fmt(f, ...)
    local ok, r = pcall(Cmd, c)
    local s = ok and tostring(r) or ("LUAERR " .. tostring(r))
    L("  cmd> %s => %s", c:sub(1, 220), s)
    NCMD = NCMD + 1
    if NCMD % 4 == 0 then coroutine.yield() end
    return s
end
local function okCmd(s) return tostring(s):lower():find("ok", 1, true) ~= nil end

local function presetPool(no) return findByNo(get(DataPool(), "PresetPools"), no) end
local function seqPool() return get(DataPool(), "Sequences") end
local function groupPool() return get(DataPool(), "Groups") end
local function layoutPool() return get(DataPool(), "Layouts") end
local function appPool() return get(ShowData(), "Appearances") end

-- next free number >= start in a pool, remembering what this run took
local function allocator(pool, start)
    local used = {}
    for _, k in ipairs(kids(pool)) do local n = noOf(k); if n then used[n] = true end end
    local nextN = math.max(1, start)
    return function()
        while used[nextN] do nextN = nextN + 1 end
        used[nextN] = true
        nextN = nextN + 1
        return nextN - 1
    end
end

-------------------------------------------------------------------------------
-- Fixture-type data (from the fixture's DMX mode)
-------------------------------------------------------------------------------
local function ftData(mode)
    local d = { cfs = {}, lc = {}, chans = {} }
    local function walk(h, depth, chan)
        if depth > 6 then return end
        for _, k in ipairs(kids(h)) do
            local c = cls(k)
            if c == "ChannelFunction" then
                local cf = { attr = disp(k, "Attribute"), chan = chan, from = hex24(disp(k, "DMXFrom")), to = hex24(disp(k, "DMXTo")),
                    pfrom = phys(disp(k, "PhysicalFrom")), pto = phys(disp(k, "PhysicalTo")), wheel = disp(k, "Wheel"), sets = {},
                    mm = disp(k, "ModeMaster"), mfrom = hex24(disp(k, "ModeFrom")), mto = hex24(disp(k, "ModeTo")) }
                for _, cs in ipairs(kids(k)) do
                    cf.sets[#cf.sets + 1] = { name = name(cs), from = hex24(disp(cs, "DMXFrom")), to = hex24(disp(cs, "DMXTo")),
                        slot = tonumber(disp(cs, "WheelSlotIndex")) }
                end
                d.cfs[#d.cfs + 1] = cf
            else
                local c2 = chan
                if c == "DMXChannel" then c2 = name(k); d.chans[#d.chans + 1] = c2 end
                if c == "LogicalChannel" and chan ~= "" and not d.lc[chan] then d.lc[chan] = disp(k, "Attribute") end
                walk(k, depth + 1, c2)
            end
        end
    end
    walk(mode, 0, "")
    return d
end
local function cfsOf(d, attr) local r = {}; for _, cf in ipairs(d.cfs) do if cf.attr == attr then r[#r + 1] = cf end end; return r end
local function wheelCF(d, attr)
    for _, cf in ipairs(d.cfs) do
        if cf.attr == attr and cf.wheel ~= "" and cf.wheel ~= "ERR" and cf.wheel ~= "nil" and #cf.sets > 0 then return cf end
    end
    return nil
end
local function dmxForPhys(cf, target)
    if not (cf.from and cf.to and cf.pfrom and cf.pto) or cf.pto == cf.pfrom then return nil end
    local frac = (target - cf.pfrom) / (cf.pto - cf.pfrom)
    if frac < 0 or frac > 1 then return nil end
    return math.floor(cf.from + frac * (cf.to - cf.from) + 0.5)
end
local function maxAbsOf(d, attr)
    local m = 0
    for _, cf in ipairs(cfsOf(d, attr)) do m = math.max(m, math.abs(cf.pfrom or 0), math.abs(cf.pto or 0)) end
    return m
end
-- { cf, dmx } for a physical target, or nil
local function physTarget(d, attr, target)
    for _, cf in ipairs(cfsOf(d, attr)) do
        local v = dmxForPhys(cf, target)
        if v then return { cf = cf, dmx = v } end
    end
    return nil
end
local function masterChan(d, cf)
    local mm = cf.mm
    if not mm or mm == "" or mm == "ERR" or mm == "nil" then return nil, false end
    for _, c in ipairs(d.chans) do if mm:find(c, 1, true) then return c, true end end
    return nil, true
end

-------------------------------------------------------------------------------
-- Scan the patch
-------------------------------------------------------------------------------
local WHEELS = {   -- order = layout row order
    { attr = "Gobo1", short = "G1", pool = POOL_GOBO, row = "G1" },
    { attr = "Gobo2", short = "G2", pool = POOL_GOBO, row = "G2" },
    { attr = "AnimationWheel1", short = "Anim", pool = POOL_GOBO, row = "Anim" },
    { attr = "Prism1", short = "P1", pool = POOL_BEAM, row = "Prism", prism = true },
    { attr = "Prism2", short = "P2", pool = POOL_BEAM, row = "Prism", prism = true },
}
local RATES = {
    { attr = "Gobo1WheelSpin",  short = "G1 Spin", pool = POOL_GOBO },
    { attr = "Gobo2WheelSpin",  short = "G2 Spin", pool = POOL_GOBO },
    { attr = "Gobo1PosRotate",  short = "G1 Rot",  pool = POOL_GOBO, stopAttr = "Gobo1Pos",  row = "GRot" },
    { attr = "Gobo2PosRotate",  short = "G2 Rot",  pool = POOL_GOBO, stopAttr = "Gobo2Pos",  row = "GRot" },
    { attr = "Prism1PosRotate", short = "P1 Rot",  pool = POOL_BEAM, stopAttr = "Prism1Pos", row = "PRot" },
    { attr = "Prism2PosRotate", short = "P2 Rot",  pool = POOL_BEAM, stopAttr = "Prism2Pos", row = "PRot" },
}
local FOCUS = {
    { "Focus Open Sharp", true }, { "Focus Open Soft", false },
    { "Focus G1 Sharp", true },   { "Focus G1 Soft", false },
    { "Focus G2 Sharp", true },   { "Focus G2 Soft", false },
    { "Focus Shutter Sharp", true }, { "Focus Shutter Soft", false },
}

-- row label tiles: text + icon file in media/images/DLuxGobos (LayoutDiag 0.1, 2.5.1.1)
local ROW_LABEL = {
    G1 = { "Gobo 1", "DG_Row_Gobo1" }, G2 = { "Gobo 2", "DG_Row_Gobo2" }, Anim = { "Animation", "DG_Row_Anim" },
    Prism = { "Prism", "DG_Row_Prism" }, GRot = { "Gobo Rotate", "DG_Row_GoboRot" },
    PRot = { "Prism Rotate", "DG_Row_PrismRot" }, Focus = { "Focus", "DG_Row_Focus" },
}
local ICON_FOLDER = "DLuxGobos"

local function wheelObject(ft, cf)
    local wheels = child(ft, "WHEELS")
    if not wheels then return nil end
    local nm = cf.wheel:match("'(.-)'")
    local idx = tonumber(cf.wheel:match("^%s*%a+%s+(%d+)"))
    for _, w in ipairs(kids(wheels)) do if nm and name(w) == nm then return w end end
    if idx then return kids(wheels)[idx] end
    return nil
end

local function scan()
    local okP, patch = pcall(Patch)
    if not okP or not patch then patch = get(ShowData(), "LivePatch") end
    if not patch then return nil, "patch not found" end
    local stages, stageOrder, types, typeOrder = {}, {}, {}, {}
    for _, stage in ipairs(kids(get(patch, "Stages"))) do
        local sname = name(stage)
        local function walk(h, depth)
            if depth > 8 then return end
            for _, k in ipairs(kids(h)) do
                if cls(k) == "Fixture" then
                    local fid = tonumber(get(k, "fid"))
                    local ft = get(k, "fixturetype")
                    local mode = get(k, "modedirect")
                    if fid and ft and (type(mode) == "userdata" or type(mode) == "table") then
                        local key = hkey(mode)
                        local t = types[key]
                        if not t then
                            t = { key = key, ft = ft, mode = mode, fixtures = {}, stages = {} }
                            types[key] = t; typeOrder[#typeOrder + 1] = key
                        end
                        t.fixtures[#t.fixtures + 1] = { fid = fid, stage = sname }
                        t.stages[sname] = true
                        if not stages[sname] then stages[sname] = 0; stageOrder[#stageOrder + 1] = sname end
                        stages[sname] = stages[sname] + 1
                    end
                end
                walk(k, depth + 1)
            end
        end
        walk(stage, 0)
    end
    -- capabilities
    local list = {}
    local modesPerFt = {}
    for _, key in ipairs(typeOrder) do local t = types[key]; local fk = hkey(t.ft); modesPerFt[fk] = (modesPerFt[fk] or 0) + 1 end
    for _, key in ipairs(typeOrder) do
        local t = types[key]
        t.d = ftData(t.mode)
        t.wheels, t.rates, t.warn = {}, {}, {}
        for _, w in ipairs(WHEELS) do
            local cf = wheelCF(t.d, w.attr)
            if cf then
                local wobj = wheelObject(t.ft, cf)
                local wkids = wobj and kids(wobj) or {}
                local slots, seen = {}, {}
                for i, s in ipairs(cf.sets) do
                    local k = s.slot or i
                    if not seen[k] and s.from and s.to then
                        seen[k] = true
                        local so = wkids[k]
                        slots[#slots + 1] = { k = k, name = s.name, dmx = math.floor((s.from + s.to) / 2), cf = cf,
                            img = so and get(so, "appearance") or nil }
                    end
                end
                table.sort(slots, function(a, b) return a.k < b.k end)
                if #slots > 1 then t.wheels[w.attr] = { def = w, slots = slots, cf = cf } end
            end
        end
        for _, r in ipairs(RATES) do
            local m = maxAbsOf(t.d, r.attr)
            if m > 0 then
                local stop = r.stopAttr and physTarget(t.d, r.stopAttr, 0) or nil
                t.rates[r.attr] = { def = r, max = m, stop = stop }
            end
        end
        local fcf = cfsOf(t.d, "Focus1")[1]
        if fcf and fcf.from and fcf.to then t.focus = { cf = fcf, sharp = math.floor((fcf.from + fcf.to) / 2), soft = fcf.from } end
        t.label = name(t.ft) .. ((modesPerFt[hkey(t.ft)] or 1) > 1 and (" (" .. name(t.mode) .. ")") or "")
        t.label = t.label .. " FT" .. tostring(noOf(t.ft))
        if t.wheels.Gobo1 then list[#list + 1] = t end
    end
    return { types = list, stages = stages, stageOrder = stageOrder }
end

-------------------------------------------------------------------------------
-- Setting values on the selected fixtures
-------------------------------------------------------------------------------
local function fidSel(t)
    local f = {}
    for _, x in ipairs(t.fixtures) do f[#f + 1] = tostring(x.fid) end
    return table.concat(f, " + ")
end
local function setCF(t, cf, dmx)
    local mc, hasMM = masterChan(t.d, cf)
    if mc and cf.mfrom and cf.mto and t.d.lc[mc] then
        cmd('Attribute "%s" At Absolute Decimal24 %d', t.d.lc[mc], math.floor((cf.mfrom + cf.mto) / 2))
        t.warn.mode = true
    elseif hasMM then
        t.warn.modeUnresolved = true
    end
    local a = t.d.lc[cf.chan]
    if not a then t.warn.noMain = true; return false end
    return okCmd(cmd('Attribute "%s" At Absolute Decimal24 %d', a, dmx))
end

-- build one preset: items = { { t = type, fn = function(t) ... sets values ... end } }
local function storePreset(pool, no, label, items)
    cmd("ClearAll")
    local sel = {}
    for _, it in ipairs(items) do
        cmd("Fixture %s", fidSel(it.t))
        it.fn(it.t)
        sel[#sel + 1] = fidSel(it.t)
    end
    if #sel == 0 then return false end
    cmd("Fixture %s", table.concat(sel, " + "))
    local r = cmd('Store Preset %d.%d "%s" /Selective /nc', pool, no, q(label))
    cmd("ClearAll")
    return okCmd(r) and findByNo(presetPool(pool), no) ~= nil
end

-------------------------------------------------------------------------------
-- Dialogs (MessageBox with inputs / states)
-------------------------------------------------------------------------------
local function box(t)
    coroutine.yield(); coroutine.yield()
    local ok, res = pcall(MessageBox, t)
    if not ok then E("MessageBox failed: %s", tostring(res)); return nil end
    return res
end

local function dialog1(scanRes)
    local dp = DataPool()
    local states, inputs = {}, {}
    for _, s in ipairs(scanRes.stageOrder) do
        states[#states + 1] = { name = "Stage: " .. s .. " (" .. scanRes.stages[s] .. ")", state = true }
    end
    local defs = {
        { "Gobo preset start", maxNo(presetPool(POOL_GOBO)) + 1 },
        { "Beam preset start", maxNo(presetPool(POOL_BEAM)) + 1 },
        { "Focus preset start", maxNo(presetPool(POOL_FOCUS)) + 1 },
        { "Sequence start", maxNo(seqPool()) + 1 },
        { "Appearance start", maxNo(appPool()) + 1 },
        { "Group start", maxNo(groupPool()) + 1 },
        { "Layout", maxNo(layoutPool()) + 1 },
        { "Speed slow %", DEF_SPEEDS[1] }, { "Speed medium %", DEF_SPEEDS[2] }, { "Speed fast %", DEF_SPEEDS[3] },
    }
    for _, dv in ipairs(defs) do inputs[#inputs + 1] = { name = dv[1], value = tostring(dv[2]), whiteFilter = "0123456789." } end
    local res = box({ title = "DLux Gobos v" .. VERSION .. "  |  Step 1 of 2",
        message = "Stages to include, start numbers (next free from here), spin speeds.\nThe programmer will be cleared.",
        commands = { { value = 1, name = "Next" }, { value = 0, name = "Cancel" } },
        inputs = inputs, states = states })
    if not res or res.result ~= 1 then return nil end
    if type(res.inputs) ~= "table" or type(res.states) ~= "table" then
        E("this MA version returned no inputs/states from MessageBox -- tell Claude"); return nil
    end
    local out = { stages = {}, n = {} }
    for _, s in ipairs(scanRes.stageOrder) do
        if res.states["Stage: " .. s .. " (" .. scanRes.stages[s] .. ")"] then out.stages[s] = true end
    end
    for _, dv in ipairs(defs) do out.n[dv[1]] = tonumber(res.inputs[dv[1]]) or dv[2] end
    out.speeds = { out.n["Speed slow %"], out.n["Speed medium %"], out.n["Speed fast %"] }
    return out
end

local function findGroup(t)
    local ftn = name(t.ft):lower()
    local best
    for _, g in ipairs(kids(groupPool())) do
        local gn = name(g):lower()
        if gn == "all " .. ftn then return g end
        if not best and gn:find(ftn, 1, true) then best = g end
    end
    return best
end

local function dialog2(list)
    local states, inputs, taken = {}, {}, {}
    for _, t in ipairs(list) do
        t.groupDefault = findGroup(t)
        -- two types (e.g. two ERA profiles) must not default to the same group
        if t.groupDefault and taken[noOf(t.groupDefault)] then t.groupDefault = nil end
        if t.groupDefault then taken[noOf(t.groupDefault)] = true end
        states[#states + 1] = { name = "Include " .. t.label, state = true }
        states[#states + 1] = { name = "Invert spin " .. t.label, state = false }
        inputs[#inputs + 1] = { name = "Group " .. t.label,
            value = t.groupDefault and name(t.groupDefault) or ("Gobo " .. t.label) }
    end
    local res = box({ title = "DLux Gobos v" .. VERSION .. "  |  Step 2 of 2",
        message = "Fixture types with gobo wheels in the chosen stages.\nGroup: an existing group's name or number is used as is;\nany other name creates a new group with that name.",
        commands = { { value = 1, name = "Build" }, { value = 0, name = "Cancel" } },
        inputs = inputs, states = states })
    if not res or res.result ~= 1 or type(res.inputs) ~= "table" then return nil end
    local out = {}
    for _, t in ipairs(list) do
        if res.states["Include " .. t.label] then
            t.invert = res.states["Invert spin " .. t.label] and true or false
            local v = trim(res.inputs["Group " .. t.label])
            if v == "" then v = "Gobo " .. t.label end
            local g = tonumber(v) and findByNo(groupPool(), tonumber(v)) or nil
            if not g then for _, x in ipairs(kids(groupPool())) do if name(x) == v then g = x; break end end end
            t.group = g
            t.groupName = g and name(g) or v
            out[#out + 1] = t
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- Sequences + layout
-------------------------------------------------------------------------------
local function cuePart0(sh)
    for _, c in ipairs(kids(sh)) do
        if noOf(c) == 1000 then
            for _, p in ipairs(kids(c)) do if (tonumber(get(p, "index")) or 0) == 0 then return c, p end end
            return c, nil
        end
    end
    return nil, nil
end

local function makeSequence(S, t, pre, st)
    local pno, pool = pre.no, pre.pool
    local seqName = pre.name .. " " .. t.groupName
    cmd("ClearAll")
    cmd("Group %d", t.gno)
    cmd("At Preset %d.%d", pool, pno)
    cmd("Store Sequence %d Cue 1 /nc", S)
    local sh = findByNo(seqPool(), S)
    cmd("ClearAll")
    if not sh then st.warn[#st.warn + 1] = "Store Sequence " .. S .. " failed"; return false end
    cmd('Label Sequence %d "%s"', S, q(seqName))
    local _, part = cuePart0(sh)
    if part then
        local okA, rec = pcall(function() return part:Append("StandardRecipe") end)
        if okA and rec then
            local addr = string.format("Sequence %d Cue 1 Part 0.%d", S, #kids(part))
            pcall(function() rec.selection = t.group end)
            pcall(function() rec.values = pre.h end)
            if noOf(get(rec, "selection")) ~= t.gno then cmd("Assign Group %d At %s", t.gno, addr) end
            if noOf(get(rec, "values")) ~= pno then cmd("Assign Preset %d.%d At %s", pool, pno, addr) end
            if noOf(get(rec, "selection")) ~= t.gno or noOf(get(rec, "values")) ~= pno then
                st.warn[#st.warn + 1] = string.format("Seq %d: recipe line reads back group %s / preset %s",
                    S, tostring(noOf(get(rec, "selection"))), tostring(noOf(get(rec, "values"))))
            end
            local r = cmd("Cook Sequence %d Cue 1 /Overwrite", S)
            if not okCmd(r) then st.warn[#st.warn + 1] = string.format("Seq %d: cook -> %s", S, r) end
        else
            st.warn[#st.warn + 1] = "Seq " .. S .. ": no recipe line (" .. tostring(rec) .. ")"
        end
    else
        st.warn[#st.warn + 1] = "Seq " .. S .. ": cue 1 part 0 not found"
    end
    local app = (pre.apps and pre.apps[t.key]) or pre.icon
    if app then
        cmd('Set Sequence %d Property "PREFERCUEAPPEARANCE" "Yes"', S)
        cmd("Assign Appearance %d At Sequence %d", app.Off, S)
        if app.On then
            cmd("Assign Appearance %d At Sequence %d Cue 1", app.On, S)
            local cue, part = cuePart0(findByNo(seqPool(), S))
            local got = noOf(get(cue, "appearance")) or noOf(get(part, "appearance"))
            if got ~= app.On then
                cmd("Assign Appearance %d At Sequence %d Cue 1 Part 0", app.On, S)
                got = noOf(get(cue, "appearance")) or noOf(get(part, "appearance"))
                if got ~= app.On then st.warn[#st.warn + 1] = string.format("Seq %d: cue 1 appearance not set", S) end
            end
        end
    end
    return true
end

local function elemKey(el)
    local t, id = get(el, "assigntype"), get(el, "id")
    if t ~= nil and id ~= nil and tostring(t) ~= "" then return (tostring(t) .. " " .. tostring(id)):lower() end
    return nil
end

local function placeOnLayout(Lno, items, st)
    -- items = { { target = "Sequence 501", x = , y = } }
    for _, it in ipairs(items) do cmd("Assign %s At Layout %d /nc", it.target, Lno) end
    local lay = findByNo(layoutPool(), Lno)
    local byKey = {}
    for i, el in ipairs(kids(lay)) do
        local k = elemKey(el)
        if k then byKey[k] = byKey[k] or {}; table.insert(byKey[k], noOf(el) or i) end
    end
    local missing = 0
    for _, it in ipairs(items) do
        local l = byKey[it.target:lower()]
        local n = l and table.remove(l, 1)
        if n then
            local addr = string.format("Layout %d.%d", Lno, n)
            cmd('Set %s Property "posX" %d', addr, it.x)
            cmd('Set %s Property "posY" %d', addr, it.y)
            cmd('Set %s Property "Width" %d', addr, EL_W)
            cmd('Set %s Property "Height" %d', addr, EL_H)
        else
            missing = missing + 1
        end
    end
    if missing > 0 then st.warn[#st.warn + 1] = missing .. " layout element(s) not found to position" end
end

-- one appearance per icon file, reused by name; nil when the PNG isn't on disk
local function fileAppearance(icon, nApp, cache, st)
    if cache[icon] ~= nil then return cache[icon] or nil end
    for _, a in ipairs(kids(appPool())) do
        if name(a) == icon then cache[icon] = noOf(a); return cache[icon] end
    end
    local okL, lib = pcall(GetPath, Enums.PathType.Library)
    local file = okL and lib and (tostring(lib):gsub("\\", "/") .. "/media/images/" .. ICON_FOLDER .. "/" .. icon .. ".png")
    local f = file and io.open(file, "rb")
    if not f then cache[icon] = false; st.noIcon = (st.noIcon or 0) + 1; return nil end
    f:close()
    local a = nApp()
    cmd('Store Appearance %d "%s" /nc', a, icon)
    if not findByNo(appPool(), a) then cache[icon] = false; return nil end
    cmd('Set Appearance %d Property "MediaFileName" "CUSTOM/%s/%s.png"', a, ICON_FOLDER, icon)
    cmd('Set Appearance %d Property "BackAlpha" 0', a)
    cache[icon] = a; st.apps = st.apps + 1
    return a
end

-- DG state icon pair { Off = no, On = no } or nil
local function statePair(base, nApp, cache, st)
    if not base then return nil end
    local off = fileAppearance(base .. "_Off", nApp, cache, st)
    local on = fileAppearance(base .. "_On", nApp, cache, st)
    if off then return { Off = off, On = on } end
    return nil
end

-- icon base name for a preset label (see the icon brief); nil = none
local function iconFor(label)
    local dir, spd = label:match(" (C?CW) (%a+)$")
    if label:match("^Focus ") then return "DG_" .. label:gsub(" ", "_") end
    if label:match(" Spin ") and dir then return "DG_Spin_" .. dir .. "_" .. spd end
    if label:match("^G%d Rot ") then return dir and ("DG_GoboRot_" .. dir .. "_" .. spd) or (label:match(" Stop$") and "DG_GoboRot_Stop") end
    if label:match("^P%d Rot ") then return dir and ("DG_PrismRot_" .. dir .. "_" .. spd) or (label:match(" Stop$") and "DG_PrismRot_Stop") end
    if label:match(" Open$") or label:match("^P%d Out$") then return "DG_Open" end
    if label:match("^P%d ") then return "DG_PrismIn" end
    return nil
end

-- empty element (LayoutDiag 0.1: Append, Acquire and Store Layout L.n all work)
local function addLabelTile(Lno, lb, nApp, cache, st)
    local lay = findByNo(layoutPool(), Lno)
    local before = #kids(lay)
    pcall(function() return lay:Append("Element") end)
    if #kids(lay) <= before then cmd("Store Layout %d.%d /nc", Lno, before + 1) end
    local all = kids(lay)
    if #all <= before then st.warn[#st.warn + 1] = "row label '" .. lb.text .. "' not created"; return end
    local el = all[#all]
    local addr = string.format("Layout %d.%d", Lno, noOf(el) or #all)
    cmd('Set %s Property "posX" %d', addr, lb.x)
    cmd('Set %s Property "posY" %d', addr, lb.y)
    cmd('Set %s Property "Width" %d', addr, EL_W)
    cmd('Set %s Property "Height" %d', addr, EL_H)
    cmd('Set %s Property "CUSTOMTEXTTEXT" "%s"', addr, q(lb.text))
    local a = fileAppearance(lb.icon, nApp, cache, st)
    if a then
        cmd("Assign Appearance %d At %s", a, addr)
        cmd('Set %s Property "CUSTOMTEXTALIGNMENTV" "Bottom"', addr)
    end
    st.labels = (st.labels or 0) + 1
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function build(cfg, list)
    local st = { warn = {}, presets = 0, seqs = 0, apps = 0, groups = 0 }
    local nGobo = allocator(presetPool(POOL_GOBO), cfg.n["Gobo preset start"])
    local nBeam = allocator(presetPool(POOL_BEAM), cfg.n["Beam preset start"])
    local nFocus = allocator(presetPool(POOL_FOCUS), cfg.n["Focus preset start"])
    local nSeq = allocator(seqPool(), cfg.n["Sequence start"])
    local nApp = allocator(appPool(), cfg.n["Appearance start"])
    local nGrp = allocator(groupPool(), cfg.n["Group start"])
    local poolAlloc = { [POOL_GOBO] = nGobo, [POOL_BEAM] = nBeam, [POOL_FOCUS] = nFocus }
    local single = (#list == 1)
    local iconCache = {}

    -- 1. groups
    P("--- groups ---")
    for _, t in ipairs(list) do
        if not t.group then
            local g = nGrp()
            cmd("ClearAll"); cmd("Fixture %s", fidSel(t))
            cmd('Store Group %d "%s" /nc', g, q(t.groupName))
            cmd("ClearAll")
            t.group = findByNo(groupPool(), g)
            if t.group then st.groups = st.groups + 1 else st.warn[#st.warn + 1] = "could not create group " .. t.groupName end
        end
        t.gno = noOf(t.group)
        P("  %s -> Group %s '%s'", t.label, tostring(t.gno), t.groupName)
    end

    -- 2. appearances per type per slot (gobo picture)
    P("--- appearances ---")
    local appOf = {}   -- appOf[typeKey][wheelAttr][k] = appearance no
    for _, t in ipairs(list) do
        appOf[t.key] = {}
        for _, w in ipairs(WHEELS) do
            local wh = t.wheels[w.attr]
            if wh then
                appOf[t.key][w.attr] = {}
                for _, s in ipairs(wh.slots) do
                    if s.img then
                        local pair = {}
                        for _, state in ipairs({ { "Off", BACK_OFF }, { "On", BACK_ON } }) do
                            local a = nApp()
                            cmd('Store Appearance %d "%s" /nc', a, q(name(t.ft) .. " " .. w.short .. " " .. s.name .. " " .. state[1]))
                            local h = findByNo(appPool(), a)
                            if h then
                                local okI = pcall(function() h.image = s.img end)
                                for i, prop in ipairs({ "BackR", "BackG", "BackB" }) do
                                    cmd('Set Appearance %d Property "%s" %d', a, prop, state[2][i])
                                end
                                cmd('Set Appearance %d Property "BackAlpha" 255', a)
                                if okI then pair[state[1]] = a; st.apps = st.apps + 1
                                else st.warn[#st.warn + 1] = "appearance " .. a .. ": image not set" end
                            end
                        end
                        if pair.Off then appOf[t.key][w.attr][s.k] = pair end
                    end
                end
            end
        end
    end

    -- 3. presets
    local presets = {}   -- list of { no, pool, name, h, row, apps = { [typeKey] = app }, types = { [typeKey] = true } }
    local function addPreset(pool, label, row, items, apps)
        if #items == 0 then return end
        local no = poolAlloc[pool]()
        if storePreset(pool, no, label, items) then
            local pre = { no = no, pool = pool, name = label, h = findByNo(presetPool(pool), no), row = row, apps = apps, types = {} }
            for _, it in ipairs(items) do pre.types[it.t.key] = true end
            -- DG state icon unless every type has its own picture for this preset
            local allPics = apps ~= nil
            for _, it in ipairs(items) do if not (apps and apps[it.t.key]) then allPics = false end end
            if not allPics then pre.icon = statePair(iconFor(label), nApp, iconCache, st) end
            presets[#presets + 1] = pre
            st.presets = st.presets + 1
            if single and apps and apps[items[1].t.key] then
                cmd("Assign Appearance %d At Preset %d.%d", apps[items[1].t.key].Off, pool, no)
            elseif pre.icon then
                cmd("Assign Appearance %d At Preset %d.%d", pre.icon.Off, pool, no)
            end
        else
            st.warn[#st.warn + 1] = string.format("preset %d.%d '%s' not stored", pool, no, label)
        end
    end

    P("--- wheel presets ---")
    for _, w in ipairs(WHEELS) do
        local maxK = 0
        for _, t in ipairs(list) do local wh = t.wheels[w.attr]; if wh then maxK = math.max(maxK, wh.slots[#wh.slots].k) end end
        for k = 1, maxK do
            local items, apps, slotName = {}, {}, nil
            for _, t in ipairs(list) do
                local wh = t.wheels[w.attr]
                if wh then
                    for _, s in ipairs(wh.slots) do
                        if s.k == k then
                            items[#items + 1] = { t = t, fn = function(tt) setCF(tt, s.cf, s.dmx) end }
                            if k > 1 then apps[t.key] = appOf[t.key][w.attr] and appOf[t.key][w.attr][k] end
                            slotName = slotName or s.name
                        end
                    end
                end
            end
            -- a prism wheel with one prism on every type: "In" / "Out"
            local onePrism = w.prism
            for _, t in ipairs(list) do local wh = t.wheels[w.attr]; if wh and #wh.slots ~= 2 then onePrism = false end end
            local label
            if k == 1 then label = w.short .. (w.prism and " Out" or " Open")
            elseif onePrism then label = w.short .. " In"
            elseif single then label = w.short .. " " .. (slotName or ("Slot " .. k))
            else label = w.short .. " Slot " .. k end
            addPreset(w.pool, label, w.row, items, apps)
        end
    end

    P("--- spin / rotate presets ---")
    local speedNames = { "Slow", "Med", "Fast" }
    for _, r in ipairs(RATES) do
        local any = false
        for _, t in ipairs(list) do if t.rates[r.attr] then any = true end end
        if any then
            for _, dir in ipairs({ { "CW", 1 }, { "CCW", -1 } }) do
                for si, pct in ipairs(cfg.speeds) do
                    local items = {}
                    for _, t in ipairs(list) do
                        local rt = t.rates[r.attr]
                        if rt then
                            local sign = dir[2] * (t.invert and -1 or 1)
                            local hit = physTarget(t.d, r.attr, sign * pct / 100 * rt.max)
                            if hit then items[#items + 1] = { t = t, fn = function(tt) setCF(tt, hit.cf, hit.dmx) end }
                            else st.warn[#st.warn + 1] = string.format("%s: no %s value at %s %d%%", t.label, r.attr, dir[1], pct) end
                        end
                    end
                    addPreset(r.pool, r.short .. " " .. dir[1] .. " " .. speedNames[si], r.row, items)
                end
            end
            if r.stopAttr then
                local items = {}
                for _, t in ipairs(list) do
                    local rt = t.rates[r.attr]
                    if rt and rt.stop then items[#items + 1] = { t = t, fn = function(tt) setCF(tt, rt.stop.cf, rt.stop.dmx) end } end
                end
                addPreset(r.pool, r.short .. " Stop", r.row, items)
            end
        end
    end

    P("--- focus placeholders ---")
    for _, f in ipairs(FOCUS) do
        local items = {}
        for _, t in ipairs(list) do
            if t.focus then items[#items + 1] = { t = t, fn = function(tt) setCF(tt, tt.focus.cf, f[2] and tt.focus.sharp or tt.focus.soft) end } end
        end
        addPreset(POOL_FOCUS, f[1], "Focus", items)
    end

    -- 4. sequences per type, rows for the layout
    P("--- sequences ---")
    local ROW_ORDER = { "G1", "G2", "Anim", "Prism", "GRot", "PRot", "Focus" }
    local layoutItems, labels = {}, {}
    local y = 0
    for _, t in ipairs(list) do
        layoutItems[#layoutItems + 1] = { target = "Group " .. t.gno, x = 0, y = y }
        local rowY = y - (EL_H + EL_GAP)
        for _, row in ipairs(ROW_ORDER) do
            local x, n = EL_W + EL_GAP, 0
            for _, pre in ipairs(presets) do
                if pre.row == row and pre.types[t.key] then
                    local S = nSeq()
                    if makeSequence(S, t, pre, st) then
                        st.seqs = st.seqs + 1
                        layoutItems[#layoutItems + 1] = { target = "Sequence " .. S, x = x, y = rowY }
                        x = x + EL_W + EL_GAP; n = n + 1
                    end
                end
            end
            if n > 0 then
                labels[#labels + 1] = { text = ROW_LABEL[row][1], icon = ROW_LABEL[row][2], x = 0, y = rowY }
                rowY = rowY - (EL_H + EL_GAP)
            end
        end
        y = rowY - SECTION_GAP
        flush()
    end

    -- 5. layout
    P("--- layout ---")
    local Lno = cfg.n["Layout"]
    if not findByNo(layoutPool(), Lno) then cmd('Store Layout %d "DLux Gobos" /nc', Lno) end
    if findByNo(layoutPool(), Lno) then
        placeOnLayout(Lno, layoutItems, st)
        for _, lb in ipairs(labels) do addLabelTile(Lno, lb, nApp, iconCache, st) end
        if (st.noIcon or 0) > 0 then
            P("%d icon file(s) not found in media/images/%s -- those tiles have no icon", st.noIcon, ICON_FOLDER)
        end
    else st.warn[#st.warn + 1] = "layout " .. Lno .. " could not be created" end
    st.layout = Lno
    cmd("ClearAll")
    return st
end

-------------------------------------------------------------------------------
-- Entry point
-------------------------------------------------------------------------------
local function main()
    LOG.path, LOG.buf, NCMD = nil, {}, 0
    logOpen()
    P("=== DLux Gobos %s ===  log: %s", VERSION, LOG.path or "(System Monitor)")
    local sc, err = scan()
    if not sc then E("%s", err); flush(); return end
    if #sc.types == 0 then E("no patched fixture type with a Gobo 1 wheel"); flush(); return end
    for _, t in ipairs(sc.types) do
        local w = {}
        for _, wd in ipairs(WHEELS) do if t.wheels[wd.attr] then w[#w + 1] = wd.short .. "x" .. #t.wheels[wd.attr].slots end end
        local r = {}
        for _, rd in ipairs(RATES) do if t.rates[rd.attr] then r[#r + 1] = rd.short end end
        P("  %s: %d fixtures | %s | %s%s", t.label, #t.fixtures, table.concat(w, " "), table.concat(r, ", "), t.focus and " | focus" or "")
    end
    flush()

    local cfg = dialog1(sc)
    if not cfg then P("cancelled"); flush(); return end
    local inStage = {}
    for _, t in ipairs(sc.types) do
        local keep = {}
        for _, f in ipairs(t.fixtures) do if cfg.stages[f.stage] then keep[#keep + 1] = f end end
        if #keep > 0 then t.fixtures = keep; inStage[#inStage + 1] = t end
    end
    if #inStage == 0 then E("no gobo fixtures in the chosen stages"); flush(); return end

    local list = dialog2(inStage)
    if not list or #list == 0 then P("cancelled / nothing included"); flush(); return end

    local st = build(cfg, list)

    local modeT, unres = {}, {}
    for _, t in ipairs(list) do
        if t.warn.mode then modeT[#modeT + 1] = t.label end
        if t.warn.modeUnresolved or t.warn.noMain then unres[#unres + 1] = t.label end
    end
    P("=== done: %d presets, %d sequences, %d appearances, %d new groups, layout %d, %d row labels ===",
        st.presets, st.seqs, st.apps, st.groups, st.layout or 0, st.labels or 0)
    if #modeT > 0 then P("mode channels were set for: %s (check these)", table.concat(modeT, ", ")) end
    if #unres > 0 then E("could not fully resolve: %s", table.concat(unres, ", ")) end
    for _, w in ipairs(st.warn) do E("%s", w) end
    flush()
    box({ title = "DLux Gobos v" .. VERSION .. "  |  Done",
        message = string.format("%d presets, %d sequences, %d appearances, %d new groups.\nLayout %d.\n%d warning(s)%s\nLog: %s",
            st.presets, st.seqs, st.apps, st.groups, st.layout or 0, #st.warn,
            (#modeT + #unres) > 0 and "\nSome types need checking -- see the System Monitor." or "",
            LOG.path or "System Monitor"),
        commands = { { value = 1, name = "OK" } } })
end

return main
