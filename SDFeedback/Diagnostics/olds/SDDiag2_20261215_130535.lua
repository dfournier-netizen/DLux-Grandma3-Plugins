--[[
  SDDiag 0.2.1  (grandMA3 2.5.1)  -- second probe for SDFeedback
  ASCII only.

  BEFORE YOU RUN IT
    1. OSC as it is now (line 1 -> Companion 12321 works).
    2. Select ONE moving head, then in the programmer:
         Attribute "Pan" At Absolute Physical 30
         Attribute "Dim" At 50
       Leave Tilt alone. Note what the encoder bar shows for Pan, Tilt and Dim.
    3. Select a scratch sequence (used in the state test).

  RUN:  Plugin "SDDiag2" "N"     (N = feedback line number, default 1)

  Parts: A API list, B attribute values, C OSC rate/empty tests,
         F displays + views (read only), D change hooks (temp macro at
         max+1, deleted again), E state test.
  Copy the "SDD2:" lines from System Monitor back to Claude.
--]]

local pluginHandle = select(4, ...)

local TAG = "SDD2: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end
local function E(fmt, ...) ErrPrintf("%s", TAG .. string.format(fmt, ...)) end

local LINE = 1

-- ---------------------------------------------------------------- helpers
local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function desc(v)
    if v == nil then return "nil" end
    if type(v) ~= "userdata" then return type(v) .. ":" .. tostring(v) end
    local a = get(function() return v:Addr() end)
    local n = get(function() return v.name end)
    local c = get(function() return v:GetClass() end)
    return string.format("<%s '%s' %s>", tostring(a), tostring(n), tostring(c))
end

local function ser(v, d)
    d = d or 0
    if type(v) == "userdata" then return desc(v) end
    if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
    if d >= 2 then return "{..}" end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for i, k in ipairs(keys) do
        if i > 40 then parts[#parts + 1] = "...(" .. #keys .. " keys)"; break end
        parts[#parts + 1] = tostring(k) .. "=" .. ser(v[k], d + 1)
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function try(label, fn)
    local ok, v = pcall(fn)
    if ok then P("    %s -> %s", label, ser(v)) else P("    %s -> ERR %s", label, tostring(v)) end
    return ok and v or nil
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

local function diff(label, a, b)
    local keys, seen, n = {}, {}, 0
    for k in pairs(a) do if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    for k in pairs(b) do if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    table.sort(keys)
    for _, k in ipairs(keys) do
        if a[k] ~= b[k] then
            n = n + 1
            P("    %s: %s '%s' -> '%s'", label, k, tostring(a[k]), tostring(b[k]))
        end
    end
    if n == 0 then P("    %s: no property changed", label) end
end

local function children(h) return get(function() return h:Children() end) or {} end

local function now()
    local t = get(Time)
    if type(t) == "number" then return t end
    return os.clock()
end

local function osc(var, val)
    return Cmd(string.format('SendOSC %d "/custom-variable/%s/value,s,%s"', LINE, var, val))
end

local function ask(title, msg, yes)
    coroutine.yield(); coroutine.yield()
    local r = MessageBox({ title = title, message = msg,
        commands = { { value = 1, name = yes }, { value = 0, name = "Skip" } } })
    return r and r.result == 1
end

-- ------------------------------------------------------- A: API descriptor
local function partA()
    P("--- A: API descriptor (filtered) ---")
    local api = get(GetApiDescriptor)
    if type(api) ~= "table" then P("  GetApiDescriptor: %s", desc(api)); return end
    P("  entries: %d; first: %s", #api, ser(api[1]))
    local pat = { "prog", "phaser", "value", "channel", "encoder", "attribute", "selection",
                  "hook", "timer", "feature", "physical", "programmer", "fixture" }
    local shown = 0
    for _, e in ipairs(api) do
        local s = ser(e):lower()
        for _, p in ipairs(pat) do
            if s:find(p, 1, true) then
                shown = shown + 1
                if shown <= 80 then P("  %s", ser(e)) end
                break
            end
        end
    end
    P("  matched %d", shown)
end

-- ----------------------------------------------------- B: attribute values
local WANT = { PAN = true, TILT = true, DIM = true, DIMMER = true, ZOOM = true }

local function partB()
    P("--- B: attribute values of the first selected fixture ---")
    P("  SelectionCount: %s", tostring(get(SelectionCount)))
    local idx = get(SelectionFirst)
    if not idx then E("nothing selected, part B skipped"); return end
    local sf = get(function() return GetSubfixture(idx) end)
    P("  first: idx=%s %s", tostring(idx), desc(sf))
    try("GetSelectedAttribute()", function() return GetSelectedAttribute() end)
    try("SelectedFeature()", function() return SelectedFeature() end)
    local sel = get(Selection)
    P("  Selection(): %s children=%d", desc(sel), #children(sel))
    local prog = get(Programmer)
    P("  Programmer(): %s children=%d", desc(prog), #children(prog))
    for _, f in ipairs({ "GetProgPhaser", "GetProgPhaserValue", "GetUIChannel", "GetChannelFunction",
                         "GetChannelFunctionIndex", "GetUIChannelIndex", "GetDMXValue" }) do
        P("  exists %s: %s", f, tostring(type(_G[f]) == "function"))
    end
    local uis = get(function() return GetUIChannels(idx) end)
    P("  GetUIChannels(idx): %s", ser(uis))
    if type(uis) ~= "table" then return end
    local rts = get(function() return GetRTChannels(idx) end)
    P("  GetRTChannels(idx): %s", ser(rts))
    local shown = 0
    for i, ui in ipairs(uis) do
        local attr = get(function() return GetAttributeByUIChannel(ui) end)
        local an = attr and get(function() return attr.name end) or "?"
        if WANT[tostring(an):upper()] or i <= 3 then
            shown = shown + 1
            local ai = get(function() return GetAttributeIndex(an) end)
            P("  ui %s attr '%s' (index %s) %s", tostring(ui), tostring(an), tostring(ai), desc(attr))
            if _G.GetProgPhaser then try("GetProgPhaser(ui,false)", function() return GetProgPhaser(ui, false) end) end
            if _G.GetProgPhaserValue then try("GetProgPhaserValue(ui,1)", function() return GetProgPhaserValue(ui, 1) end) end
            if _G.GetUIChannel then try("GetUIChannel(ui)", function() return GetUIChannel(ui) end) end
            try("GetChannelFunctionIndex(ui,ai)", function() return GetChannelFunctionIndex(ui, ai) end)
            local cf = try("GetChannelFunction(ui,ai)", function() return GetChannelFunction(ui, ai) end)
            if type(cf) == "userdata" then
                local s = snap(cf)
                local keys = {}
                for k, v in pairs(s) do keys[#keys + 1] = k .. "=" .. v end
                table.sort(keys)
                P("      chfunc props: %s", table.concat(keys, "; "))
            end
        end
    end
    if type(rts) == "table" and rts[1] then
        try("GetRTChannel(rts[1])", function() return GetRTChannel(rts[1]) end)
    end
    if prog then
        P("  Programmer children:")
        for i, c in ipairs(children(prog)) do
            if i > 5 then break end
            P("    %s", desc(c))
        end
    end
end

-- ------------------------------------------------------ C: OSC rate / empty
local function sendSet(label, vars, batch, waitSec)
    local t0 = now()
    for i, v in ipairs(vars) do
        osc(v, string.format("%s-%02d", label, i))
        if i % batch == 0 and i < #vars then coroutine.yield(waitSec) end
    end
    P("  %s: %d msgs, batch %d, wait %.2f s -> %.3f s", label, #vars, batch, waitSec, now() - t0)
    coroutine.yield(1)
end

local function names(prefix, n)
    local t = {}
    for i = 1, n do t[#t + 1] = string.format("%s%02d", prefix, i) end
    return t
end

local function partC()
    P("--- C: OSC rate / empty (line %d) ---", LINE)
    -- empty string proof
    osc("ma3_cue_cur", "X-stays")
    osc("ma3_cue_next", "X-then-empty")
    coroutine.yield(1)
    osc("ma3_cue_next", "")
    coroutine.yield(1)
    -- rate tests: R1 21 at once, R2 batches of 10 / 50 ms, R3 batches of 5 / 20 ms,
    -- R4 batches of 15 / one frame, R5 56 executor vars in batches of 10 / 100 ms
    sendSet("R1", names("ma3_grp_s", 21), 21, 0)
    sendSet("R2", names("ma3_mac_s", 21), 10, 0.05)
    sendSet("R3", names("ma3_seq_s", 21), 5, 0.02)
    sendSet("R4", names("ma3_pre_s", 21), 15, 0)
    local ex = {}
    for row = 1, 4 do for col = 1, 14 do ex[#ex + 1] = string.format("ma3_ex_%d%02d", row, col) end end
    sendSet("R5", ex, 10, 0.1)
    -- CmdIndirect instead of Cmd (does it stay out of the command line history?)
    local ok, e = pcall(function()
        CmdIndirect(string.format('SendOSC %d "/custom-variable/ma3_selseq/value,s,via-CmdIndirect"', LINE))
    end)
    P("  CmdIndirect: %s", ok and "called" or ("ERR " .. tostring(e)))
    local t0 = now(); coroutine.yield(1)
    P("  Time() check: yield(1) took %.3f s (Time() %s)", now() - t0, type(get(Time)))
end

-- -------------------------------------------------------- D: change hooks
local function partD()
    P("--- D: HookObjectChange on the Macros pool ---")
    local pool = DataPool().Macros
    local maxNo = 0
    for _, m in ipairs(children(pool)) do
        local no = get(function() return m.no end) or 0
        if no > maxNo then maxNo = no end
    end
    local tmp = maxNo + 1
    if not ask("SDDiag 0.2.1 - hooks", string.format(
        "Creates temporary Macro %d 'SDD_TMP', renames it, then deletes it,\n" ..
        "to see if a change hook fires. Run it?", tmp), "Run hook test") then
        P("  hook test skipped"); return
    end
    local hits = {}
    local function cb(obj, change, ...)
        hits[#hits + 1] = desc(obj) .. " change=" .. ser(change) .. " extra=" .. ser({ ... })
    end
    local ok, hid = pcall(function() return HookObjectChange(cb, pool, pluginHandle) end)
    P("  HookObjectChange: %s", ok and ("id " .. tostring(hid)) or ("ERR " .. tostring(hid)))
    if not ok then return end
    local function step(c)
        local before = #hits
        P("  Cmd '%s' ret='%s'", c, tostring(Cmd(c)))
        coroutine.yield(0.5)
        P("    hook calls: %d", #hits - before)
        for i = before + 1, math.min(#hits, before + 3) do P("      %s", hits[i]) end
    end
    step(string.format('Store Macro %d "SDD_TMP" /nc', tmp))
    step(string.format('Label Macro %d "SDD_TMP2"', tmp))
    step(string.format('Delete Macro %d /nc', tmp))
    local okU, eU = pcall(function() Unhook(hid) end)
    P("  Unhook: %s", okU and "ok" or ("ERR " .. tostring(eU)))
    local still = get(function() return pool[tmp] end)
    if still and get(function() return still.no end) == tmp then
        E("Macro %d still exists -- delete it by hand", tmp)
    end
end

-- ------------------------------------------- F: displays and views (read only)
local SIZEKEY = { "W", "H", "X", "Y", "WIDTH", "HEIGHT", "COL", "ROW", "SIZE", "RES", "VISIBLE",
                  "SCREEN", "DISPLAY", "INDEX", "NO", "NAME" }

local function picked(t)
    local out = {}
    for k, v in pairs(t) do
        local u = k:upper()
        for _, p in ipairs(SIZEKEY) do
            if u == p or u:find(p, 1, true) then out[#out + 1] = k .. "=" .. v; break end
        end
    end
    table.sort(out)
    return table.concat(out, "; ")
end

local function printAll(label, h)
    local t, keys = snap(h), {}
    for k, v in pairs(t) do keys[#keys + 1] = k .. "=" .. v end
    table.sort(keys)
    P("  %s all props: %s", label, table.concat(keys, "; "))
end

local function partF()
    P("--- F: displays ---")
    local dc = get(GetDisplayCollect)
    P("  GetDisplayCollect(): %s children=%d", desc(dc), #children(dc))
    for i, d in ipairs(children(dc)) do
        P("  display child %d: %s | %s", i, desc(d), picked(snap(d)))
        if i == 1 then printAll("display child 1", d) end
    end
    for i = 1, 6 do
        local d = get(function() return GetDisplayByIndex(i) end)
        if d then P("  GetDisplayByIndex(%d): %s", i, desc(d)) end
    end
    local sc = get(CurrentScreenConfig)
    P("  CurrentScreenConfig(): %s children=%d", desc(sc), #children(sc))
    for i, c in ipairs(children(sc)) do
        local kids = children(c)
        P("  screencfg child %d: %s windows=%d | %s", i, desc(c), #kids, picked(snap(c)))
        local maxX, maxY = 0, 0
        for j, w in ipairs(kids) do
            local s = snap(w)
            local x, y = tonumber(s.X or s.x), tonumber(s.Y or s.y)
            local ww, hh = tonumber(s.W or s.w), tonumber(s.H or s.h)
            if x and ww and x + ww > maxX then maxX = x + ww end
            if y and hh and y + hh > maxY then maxY = y + hh end
            if j <= 6 then P("    window %d: %s | %s", j, desc(w), picked(s)) end
            if i == 1 and j == 1 then printAll("first window", w) end
        end
        if #kids > 0 then P("    extent of windows: X+W max %d, Y+H max %d", maxX, maxY) end
    end
    P("--- F: views ---")
    local cands = {
        { "DataPool().Views", function() return DataPool().Views end },
        { "CurrentProfile().Views", function() return CurrentProfile().Views end },
        { "CurrentProfile().ViewPool", function() return CurrentProfile().ViewPool end },
        { "CurrentUser().Views", function() return CurrentUser().Views end },
    }
    for _, c in ipairs(cands) do
        local h = get(c[2])
        local kids = children(h)
        P("  %s: %s children=%d", c[1], desc(h), #kids)
        for j = 1, math.min(3, #kids) do
            local v = kids[j]
            local ap = get(function() return v.appearance end)
            P("    no=%s name='%s' appearance=%s", tostring(get(function() return v.no end)),
                tostring(get(function() return v.name end)), desc(ap))
        end
    end
    local prof = get(CurrentProfile)
    P("  CurrentProfile(): %s", desc(prof))
    for i, c in ipairs(children(prof)) do
        if i > 40 then break end
        P("    profile child %d: %s n=%d", i, desc(c), #children(c))
    end
end

-- ------------------------------------------------------ E: state test
local function firstNo(kids)
    for _, o in ipairs(kids or {}) do
        local no = get(function() return o.no end)
        if no then return no, o end
    end
end

local function partE()
    P("--- E: group / sequence state ---")
    local gNo, grp = firstNo(children(DataPool().Groups))
    local seq = get(SelectedSequence)
    local sNo = seq and get(function() return seq.no end)
    if not (grp and seq) then E("need a group and a selected sequence; skipped"); return end
    local wasRunning = get(function() return seq:IsRunningPlayback() end) and true or false
    if not ask("SDDiag 0.2.1 - state test", string.format(
        "Changes output on this station: ClearAll, Group %s, Go+ Sequence %s,\n" ..
        "then ClearAll. Sequence %s is left as it was. Run it?", tostring(gNo), tostring(sNo),
        tostring(sNo)), "Run state test") then
        P("  state test skipped"); return
    end
    local function run(c) P("  Cmd '%s' ret='%s'", c, tostring(Cmd(c))) end
    P("  group %s props: %d, Children: %d", tostring(gNo), (function() local n = 0
        for _ in pairs(snap(grp)) do n = n + 1 end return n end)(), #children(grp))
    try("ObjectList('Group " .. gNo .. "') count/first", function()
        local l = ObjectList("Group " .. gNo)
        return { count = l and #l or -1, first = l and l[1] and desc(l[1]) or "nil",
                 second = l and l[2] and desc(l[2]) or "nil" }
    end)
    run("ClearAll"); run("Off Sequence " .. sNo)
    coroutine.yield(0.5)
    local s1 = { g = snap(grp), sel = snap(get(Selection)), s = snap(seq) }
    s1.s["@running"] = tostring(get(function() return seq:IsRunningPlayback() end))
    run("Group " .. gNo); run("Go+ Sequence " .. sNo)
    coroutine.yield(0.5)
    local s2 = { g = snap(grp), sel = snap(get(Selection)), s = snap(seq) }
    s2.s["@running"] = tostring(get(function() return seq:IsRunningPlayback() end))
    local cur = get(function() return seq:CurrentChild() end)
    P("  after Go+ and 0.5 s: running=%s CurrentChild=%s no=%s", s2.s["@running"], desc(cur),
        tostring(cur and get(function() return cur.no end)))
    diff("group", s1.g, s2.g)
    diff("Selection()", s1.sel, s2.sel)
    diff("seq", s1.s, s2.s)
    run("ClearAll")
    if not wasRunning then run("Off Sequence " .. sNo) end
end

-- ------------------------------------------------------------------- main
local function main(display, argument)
    LINE = tonumber(argument) or 1
    P("=== SDDiag 0.2.1, feedback line %d, %s ===", LINE, tostring(get(Version)))
    partA()
    partB()
    if ask("SDDiag 0.2.1 - OSC", string.format("Send the OSC rate / empty tests on line %d?\n" ..
        "Overwrites many ma3_* variables in Companion; takes about 10 s.", LINE), "Send tests") then
        partC()
    else
        P("OSC tests skipped")
    end
    partF()
    partD()
    partE()
    P("=== done. Copy the SDD2 lines back to Claude. ===")
end

return main
