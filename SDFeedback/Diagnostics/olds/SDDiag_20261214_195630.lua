--[[
  SDDiag 0.1  (grandMA3 2.5.1)  -- probe for the SDFeedback Stream Deck plugin
  ASCII only.

  BEFORE YOU RUN IT
    1. In & Out > OSC: Enable Output on. Make a feedback line:
         Destination 127.0.0.1, Port 8002 (Companion's OSC listener), Mode UDP,
         NO prefix, Send = Yes, Send Command = Yes, Receive = No, Receive Command = No.
       Note its line number (N).
    2. Set the Grand Master to 73 % and Speed Master 3.1 to 120 BPM (so the dumps
       show which property holds the value).
    3. Select a scratch sequence (it is used in the state test).
    4. Companion: open Variables > Custom Variables and keep it in view.

  RUN:  Plugin "SDDiag" "N"     (N = feedback line number, default 1)

  Copy every System Monitor line starting with "SDD:" back to Claude, plus what
  Companion shows for the variables listed at the end of the run.
--]]

local TAG = "SDD: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end
local function E(fmt, ...) ErrPrintf("%s", TAG .. string.format(fmt, ...)) end

local LINE = 1

-- ---------------------------------------------------------------- helpers
local function desc(v)
    if v == nil then return "nil" end
    local t = type(v)
    if t ~= "userdata" then return t .. ":" .. tostring(v) end
    local okA, a = pcall(function() return v:Addr() end)
    local okN, n = pcall(function() return v.name end)
    local okC, c = pcall(function() return v:GetClass() end)
    return string.format("handle addr='%s' name='%s' class='%s'",
        okA and tostring(a) or "?", okN and tostring(n) or "?", okC and tostring(c) or "?")
end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

-- all properties as display strings (PropertyCount/PropertyName are 0-based)
local function snap(h)
    local t = {}
    if not h then return t end
    local n = get(function() return h:PropertyCount() end) or 0
    for i = 0, n - 1 do
        local name = get(function() return h:PropertyName(i) end)
        if name then
            local okV, v = pcall(function() return h:Get(name, Enums.Roles.Display) end)
            t[name] = okV and tostring(v) or "ERR"
        end
    end
    return t
end

local function printSnap(label, t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    P("%s (%d props)", label, #keys)
    for _, k in ipairs(keys) do P("    %s = '%s'", k, t[k]) end
end

local function diff(label, a, b)
    local keys, seen = {}, {}
    for k in pairs(a) do if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    for k in pairs(b) do if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    table.sort(keys)
    local n = 0
    for _, k in ipairs(keys) do
        if a[k] ~= b[k] then
            n = n + 1
            P("    %s: %s  '%s' -> '%s'", label, k, tostring(a[k]), tostring(b[k]))
        end
    end
    if n == 0 then P("    %s: no property changed", label) end
end

local function children(h)
    return get(function() return h:Children() end) or {}
end

local function hex(ap)
    if not ap then return "(no appearance)" end
    local r = get(function() return ap.BACKR end)
    local g = get(function() return ap.BACKG end)
    local b = get(function() return ap.BACKB end)
    local a = get(function() return ap.BACKALPHA end)
    return string.format("BACK r=%s g=%s b=%s a=%s (types %s/%s)", tostring(r), tostring(g),
        tostring(b), tostring(a), type(r), type(a))
end

-- ------------------------------------------------------------- OSC sending
local sendStats = { n = 0, ms = 0, maxMs = 0 }

local function osc(var, val)
    local c = string.format('SendOSC %d "/custom-variable/%s/value,s,%s"', LINE, var, val)
    local t0 = os.clock()
    local r = Cmd(c)
    local ms = (os.clock() - t0) * 1000
    sendStats.n = sendStats.n + 1
    sendStats.ms = sendStats.ms + ms
    if ms > sendStats.maxMs then sendStats.maxMs = ms end
    return r, ms, #c
end

local function pattern(n)          -- "........10........20..." cut to n chars
    local t, pos = {}, 0
    while pos < n do
        pos = pos + 10
        local s = tostring(pos)
        t[#t + 1] = string.rep(".", 10 - #s) .. s
    end
    return table.concat(t):sub(1, n)
end

-- ----------------------------------------------------------------- phases
local function findOscLines()
    local base = get(function() return ShowData().OSCBase end)
    if not base then base = get(function() return Root().ShowData.OSCBase end) end
    P("OSCBase: %s", desc(base))
    local lines = children(base)
    P("OSC lines: %d", #lines)
    local mine
    for i, l in ipairs(lines) do
        P("  [%d] %s  no=%s", i, desc(l), tostring(get(function() return l.no end)))
        if i == LINE or get(function() return l.no end) == LINE then mine = mine or l end
    end
    if mine then printSnap("Feedback line " .. LINE, snap(mine))
    else E("OSC line %d not found -- check the number", LINE) end
    return mine
end

local function globalVars()
    P("--- Global vars ---")
    local tests = {
        { 'SetGlobalVar "SDD_T1" 7', "SDD_T1" },
        { 'SetGlobalVariable "SDD_T2" 8', "SDD_T2" },
        { 'SetGlobalVar "SDD_T3" "1 Thru 10 + 30 + 41 Thru 44"', "SDD_T3" },
    }
    for _, t in ipairs(tests) do
        local r = Cmd(t[1])
        local v = (GetVar(GlobalVars(), t[2]))
        P("  %-55s ret='%s' -> GetVar=%s", t[1], tostring(r), desc(v))
    end
    for _, n in ipairs({ "SDC_OFF_GRP", "SDC_OFF_PRE", "SDC_OFF_SEQ", "SDC_OFF_MAC", "SDC_PPOOL" }) do
        P("  %s = %s", n, desc((GetVar(GlobalVars(), n))))
    end
    for _, n in ipairs({ "SDD_T1", "SDD_T2", "SDD_T3" }) do
        local ok, e = pcall(function() return DelVar(GlobalVars(), n) end)
        if not ok then P("  DelVar(%s) failed: %s", n, tostring(e)) end
    end
    P("  after DelVar: SDD_T1 = %s", desc((GetVar(GlobalVars(), "SDD_T1"))))
end

local function walkPool(label, pool)
    local t0 = os.clock()
    local kids = children(pool)
    local n, firsts = 0, {}
    for _, o in ipairs(kids) do
        local no = get(function() return o.no end)
        local nm = get(function() return o.name end)
        local ap = get(function() return o.appearance end)
        if ap then local _ = get(function() return ap.BACKR end) end
        n = n + 1
        if #firsts < 3 then firsts[#firsts + 1] = { no, nm, ap } end
    end
    local ms = (os.clock() - t0) * 1000
    P("  %-20s %4d objects, walk+read %.2f ms", label, n, ms)
    for _, f in ipairs(firsts) do
        P("      no=%s name='%s' %s", tostring(f[1]), tostring(f[2]), hex(f[3]))
    end
    return kids
end

local function pools()
    P("--- Pools (existing objects, read time) ---")
    local dp = DataPool()
    local out = {}
    out.groups = walkPool("Groups", get(function() return dp.Groups end))
    out.seqs = walkPool("Sequences", get(function() return dp.Sequences end))
    out.macros = walkPool("Macros", get(function() return dp.Macros end))
    local pp = get(function() return dp.PresetPools end)
    P("  PresetPools: %s", desc(pp))
    out.presets = {}
    for _, pool in ipairs(children(pp)) do
        local no = get(function() return pool.no end)
        local nm = get(function() return pool.name end)
        local k = walkPool(string.format("Pool %s '%s'", tostring(no), tostring(nm)), pool)
        out.presets[#out.presets + 1] = { no = no, kids = k }
    end
    return out
end

local function masters()
    P("--- Masters ---")
    local mp = get(MasterPool)
    P("MasterPool: %s", desc(mp))
    for gi, g in ipairs(children(mp)) do
        local kids = children(g)
        P("  group %d '%s': %d children", gi, tostring(get(function() return g.name end)), #kids)
        local show = (gi == 2) and #kids or math.min(#kids, 3)
        for j = 1, show do
            P("    %d.%d %s", gi, j, desc(kids[j]))
        end
    end
    local grp = children(mp)
    local picks = { { 2, 1 }, { 2, 6 }, { 3, 1 } }
    for _, pk in ipairs(picks) do
        local m = grp[pk[1]] and children(grp[pk[1]])[pk[2]]
        if m then
            printSnap(string.format("Master %d.%d", pk[1], pk[2]), snap(m))
            for _, tok in ipairs({ "FaderMaster", "FaderX", "FaderRate", "FaderSpeed" }) do
                local ok, v = pcall(function() return m:GetFader({ token = tok }) end)
                P("    GetFader{%s}: %s", tok, ok and desc(v) or ("ERR " .. tostring(v)))
            end
            local ok, v = pcall(function() return m:GetFader({}) end)
            P("    GetFader{}: %s", ok and desc(v) or ("ERR " .. tostring(v)))
        else
            E("Master %d.%d not found", pk[1], pk[2])
        end
    end
end

local function seqAndExec()
    P("--- Selected sequence / cues ---")
    local seq = get(SelectedSequence)
    P("SelectedSequence: %s no=%s", desc(seq), tostring(seq and get(function() return seq.no end)))
    if seq then
        P("  IsRunningPlayback: %s", desc(get(function() return seq:IsRunningPlayback() end)))
        local cur = get(function() return seq:CurrentChild() end)
        P("  CurrentChild: %s no=%s", desc(cur), tostring(cur and get(function() return cur.no end)))
        for i, c in ipairs(children(seq)) do
            if i > 6 then break end
            P("  child %d: %s no=%s", i, desc(c), tostring(get(function() return c.no end)))
        end
    end
    P("--- Executors ---")
    local page = get(CurrentExecPage)
    P("CurrentExecPage: %s no=%s", desc(page), tostring(page and get(function() return page.no end)))
    local shown = 0
    for _, ex in ipairs(children(page)) do
        local obj = get(function() return ex.Object end)
        if obj and shown < 3 then
            shown = shown + 1
            P("  exec %s -> %s running=%s %s", tostring(get(function() return ex.no end)), desc(obj),
                desc(get(function() return obj:IsRunningPlayback() end)),
                hex(get(function() return obj.appearance end)))
        end
    end
end

local function sendTests()
    P("--- OSC send tests (line %d) ---", LINE)
    local tests = {
        { "ma3_grp_s01", "12~Front Wash~#ff8800~1" },
        { "ma3_grp_s02", "12~Front Wash~ff8800~1" },
        { "ma3_grp_s03", "X-before-empty" },
        { "ma3_grp_s03", "" },
        { "ma3_grp_s04", "~~~" },
        { "ma3_grp_s05", "a'b(c)[d]{e}<f>" },
        { "ma3_grp_s06", "g&h%i$j@k!l?m=n+o*p 100% done" },
        { "ma3_grp_s07", "q/r\\s|t;u:v" },
        { "ma3_grp_s08", "#hash-first" },
        { "ma3_grp_s09", pattern(100) },
        { "ma3_grp_s10", pattern(250) },
        { "ma3_grp_s11", pattern(500) },
        { "ma3_grp_s12", pattern(1000) },
        { "ma3_grp_s13", "a,b" },
        { "ma3_grp_s14", "caf" .. string.char(195, 169) .. " accent" },
    }
    for _, t in ipairs(tests) do
        local r, ms, len = osc(t[1], t[2])
        P("  %s len=%d cmdlen=%d ret='%s' %.2f ms", t[1], #t[2], len, tostring(r), ms)
    end
    -- burst: 4 passes over 21 vars, last pass must be what Companion shows
    local t0 = os.clock()
    for pass = 1, 4 do
        for i = 1, 21 do osc(string.format("ma3_seq_s%02d", i), string.format("b%d-%02d", pass, i)) end
    end
    P("  burst 84 msgs: %.1f ms total", (os.clock() - t0) * 1000)
    P("  all sends: n=%d avg %.2f ms max %.2f ms", sendStats.n, sendStats.ms / math.max(1, sendStats.n),
        sendStats.maxMs)
end

local function setProp(h, name, val)
    local ok, e = pcall(function() h:Set(name, val) end)
    return ok and "ok" or tostring(e)
end

local function comboTest(line)
    P("--- Send / Send Command combos ---")
    if not line then E("no line handle, combo test skipped"); return end
    local s = snap(line)
    local pSend, pCmd
    for k in pairs(s) do
        local u = k:upper()
        if u == "SEND" then pSend = k elseif u == "SENDCOMMAND" then pCmd = k end
    end
    P("  props: send='%s' sendcommand='%s' (now '%s' / '%s')", tostring(pSend), tostring(pCmd),
        tostring(pSend and s[pSend]), tostring(pCmd and s[pCmd]))
    if not pSend or not pCmd then E("property names not found, combo test skipped"); return end
    local origS, origC = s[pSend], s[pCmd]
    osc("ma3_mac_s01", "base"); osc("ma3_mac_s02", "base")
    P("  A set: %s / %s", setProp(line, pSend, "No"), setProp(line, pCmd, "Yes"))
    local a = snap(line); P("  A now send='%s' sendcommand='%s'", a[pSend], a[pCmd])
    P("  A send ret='%s'", tostring((osc("ma3_mac_s01", "SendCommand-only-OK"))))
    P("  B set: %s / %s", setProp(line, pSend, "Yes"), setProp(line, pCmd, "No"))
    local b = snap(line); P("  B now send='%s' sendcommand='%s'", b[pSend], b[pCmd])
    P("  B send ret='%s'", tostring((osc("ma3_mac_s02", "Send-only-OK"))))
    P("  restore: %s / %s", setProp(line, pSend, origS), setProp(line, pCmd, origC))
    local r = snap(line); P("  restored send='%s' sendcommand='%s'", r[pSend], r[pCmd])
    if r[pSend] ~= origS or r[pCmd] ~= origC then E("line NOT restored -- set Send/Send Command by hand") end
end

local function firstNo(kids)
    for _, o in ipairs(kids or {}) do
        local no = get(function() return o.no end)
        if no then return no, o end
    end
end

local function stateTest(p)
    P("--- State test ---")
    local gNo, grp = firstNo(p.groups)
    local pre, preNo, poolNo
    for _, pool in ipairs(p.presets) do
        if pool.no == 4 and #pool.kids > 0 then poolNo = 4; preNo, pre = firstNo(pool.kids) end
    end
    if not pre then
        for _, pool in ipairs(p.presets) do
            if #pool.kids > 0 then poolNo = pool.no; preNo, pre = firstNo(pool.kids); break end
        end
    end
    local seq = get(SelectedSequence)
    local sNo = seq and get(function() return seq.no end)
    local mNo, mac = firstNo(p.macros)
    if not (grp and pre and seq) then E("need a group, a preset and a selected sequence; skipped"); return end
    local wasRunning = get(function() return seq:IsRunningPlayback() end) and true or false

    local function all()
        local t = { g = snap(grp), p = snap(pre), s = snap(seq), m = mac and snap(mac) or {} }
        t.s["@IsRunningPlayback"] = tostring(get(function() return seq:IsRunningPlayback() end))
        t.g["@SelectionCount"] = tostring(get(SelectionCount))
        return t
    end
    local function run(c) P("  Cmd '%s' ret='%s'", c, tostring(Cmd(c))) end

    coroutine.yield(); coroutine.yield()
    local res = MessageBox({
        title = "SDDiag 0.1 - state test",
        message = string.format("This changes output on this station:\n" ..
            "ClearAll, Off Sequence %s, then Group %s, At Preset %s.%s, Go+ Sequence %s,\n" ..
            "then removes one fixture from the selection, then ClearAll again.\n" ..
            "Sequence %s is left as it was. Run it?", tostring(sNo), tostring(gNo),
            tostring(poolNo), tostring(preNo), tostring(sNo), tostring(sNo)),
        commands = { { value = 1, name = "Run state test" }, { value = 0, name = "Skip" } },
    })
    if not (res and res.result == 1) then P("  state test skipped"); return end

    run("ClearAll"); run("Off Sequence " .. sNo)
    local s1 = all()
    run("Group " .. gNo); run(string.format("At Preset %s.%s", poolNo, preNo)); run("Go+ Sequence " .. sNo)
    local s2 = all()
    P("  stage 1 -> 2 (Group %s selected, preset %s.%s called, sequence %s on):", gNo, poolNo, preNo, sNo)
    diff("group", s1.g, s2.g); diff("preset", s1.p, s2.p); diff("seq", s1.s, s2.s)
    local idx = get(SelectionFirst)
    local sf = idx and get(function() return GetSubfixture(idx) end)
    local fid = sf and get(function() return sf.fid end)
    if fid then
        run("- Fixture " .. fid)
        local s3 = all()
        P("  stage 2 -> 3 (fixture %s removed from the selection):", tostring(fid))
        diff("group", s2.g, s3.g)
    else
        P("  no first fixture id, partial test skipped")
    end
    run("ClearAll")
    if not wasRunning then run("Off Sequence " .. sNo) end
    if mac then P("  (macro %s: no action run; its props are unchanged by design)", tostring(mNo)) end
end

-- ------------------------------------------------------------------- main
local function main(display, argument)
    LINE = tonumber(argument) or 1
    sendStats = { n = 0, ms = 0, maxMs = 0 }
    P("=== SDDiag 0.1, feedback line %d ===", LINE)
    P("Version: %s", tostring(get(Version)))

    local line = findOscLines()
    globalVars()
    local p = pools()
    masters()
    seqAndExec()

    coroutine.yield(); coroutine.yield()
    local res = MessageBox({
        title = "SDDiag 0.1 - OSC tests",
        message = string.format("Send test messages to Companion on OSC line %d now?\n" ..
            "They overwrite ma3_grp_s01-s14, ma3_seq_s01-s21 and ma3_mac_s01-s02.\n" ..
            "The second part briefly flips the line's Send / Send Command and restores them.", LINE),
        commands = { { value = 1, name = "Send tests" }, { value = 0, name = "Skip" } },
    })
    if res and res.result == 1 then
        sendTests()
        comboTest(line)
    else
        P("OSC tests skipped")
    end

    stateTest(p)

    P("=== done. Copy the SDD lines, and report what Companion shows for:")
    P("    ma3_grp_s01 .. s14, ma3_seq_s01 .. s21, ma3_mac_s01, ma3_mac_s02 ===")
end

return main
