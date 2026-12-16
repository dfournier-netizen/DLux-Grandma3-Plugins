--[[
  SDDiag 0.4  (grandMA3 2.5.1)  -- encoder readout: mixed values + output source
  ASCII only.

  Uses Group 1. Each stage sets the programmer, logs what it computes, then
  PAUSES with a message box so Claude can read the encoder bar. Press "Next"
  when Claude says so. Ends with ClearAll.

    Z  output source: ClearAll (Zoom etc. come from playbacks), compare
       RT info values and GetDMXValue on the patch address with the bar
    S1 Pan 30 on all, LAST fixture 10
    S2 Pan 10 on all, LAST fixture 30
    S3 Pan 10 on all, FIRST fixture 30 (repeat of 0.3, for the record)

  RUN:  Plugin "SDDiag4"
--]]

local TAG = "SDD4: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function desc(v)
    if v == nil then return "nil" end
    if type(v) ~= "userdata" then return type(v) .. ":" .. tostring(v) end
    local n = get(function() return v.name end)
    local c = get(function() return v:GetClass() end)
    return string.format("<'%s' %s>", tostring(n), tostring(c))
end

local function ser(v, d)
    d = d or 0
    if type(v) == "userdata" then return desc(v) end
    if type(v) ~= "table" then return tostring(v) end
    if d >= 3 then return "{..}" end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. ser(v[k], d + 1) end
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function chfProps(ui, ai)
    local cf = get(function() return GetChannelFunction(ui, ai) end)
    if not cf then return nil end
    local f = get(function() return cf:Get("PHYSICALFROM", Enums.Roles.Display) end)
    local t = get(function() return cf:Get("PHYSICALTO", Enums.Roles.Display) end)
    return tonumber(f), tonumber(t)
end

local function run(c) P("  Cmd '%s' ret='%s'", c, tostring(Cmd(c))) end

local function pause(msg)
    coroutine.yield(); coroutine.yield()
    MessageBox({ title = "SDDiag 0.4", message = msg .. "\n\nPress Next when Claude has read the encoder bar.",
                 commands = { { value = 1, name = "Next" } } })
end

local function selection()
    local list, idx = {}, get(SelectionFirst)
    while idx and #list < 500 do
        local sf = get(function() return GetSubfixture(idx) end)
        list[#list + 1] = { idx = idx, fid = sf and get(function() return sf.fid end) }
        idx = get(function() return SelectionNext(idx) end)
    end
    return list
end

-- value of one attribute on one subfixture, every source we know
local function sources(sfIdx, name)
    local ai = get(function() return GetAttributeIndex(name) end)
    local ui = ai and get(function() return GetUIChannelIndex(sfIdx, ai) end)
    if not ui or ui < 0 then return name .. ": not on fixture" end
    local uic = get(function() return GetUIChannel(ui) end) or {}
    local inv = uic.flags and uic.flags.dmx_invert == 1
    local from, to = chfProps(ui, ai)
    local function phys(pct)
        if not (pct and from and to) then return "?" end
        local p = inv and (100 - pct) or pct
        return string.format("%.2f", from + (to - from) * p / 100)
    end
    local parts = { string.format("%s ui=%d inv=%s range %s..%s", name, ui, tostring(inv), tostring(from), tostring(to)) }
    local pp = get(function() return GetProgPhaser(ui, false) end)
    if type(pp) == "table" and type(pp[1]) == "table" and pp[1].absolute then
        parts[#parts + 1] = string.format("prog %.3f%% -> %s", pp[1].absolute, phys(pp[1].absolute))
    else
        parts[#parts + 1] = "prog none"
    end
    local rt = uic.rt_index and get(function() return GetRTChannel(uic.rt_index) end)
    if rt and rt.info then
        local b, a = rt.info.value_before_master, rt.info.value_after_master
        parts[#parts + 1] = string.format("rt before %s (%.3f%% -> %s) after %s (%.3f%% -> %s)",
            tostring(b), (b or 0) / 16777215 * 100, phys((b or 0) / 16777215 * 100),
            tostring(a), (a or 0) / 16777215 * 100, phys((a or 0) / 16777215 * 100))
    end
    if rt and rt.patch and rt.patch.coarse and rt.patch.coarse > 0 then
        local function uniAddr(abs) return math.floor((abs - 1) / 512) + 1, (abs - 1) % 512 + 1 end
        local u, ad = uniAddr(rt.patch.coarse)
        local c = get(function() return GetDMXValue(ad, u, false) end)
        local cp = get(function() return GetDMXValue(ad, u, true) end)
        local f
        if rt.patch.fine and rt.patch.fine > 0 then
            local u2, ad2 = uniAddr(rt.patch.fine)
            f = get(function() return GetDMXValue(ad2, u2, false) end)
        end
        local v16 = (c and f) and (c * 256 + f) or nil
        local pct = v16 and (v16 / 65535 * 100) or (c and c / 255 * 100)
        parts[#parts + 1] = string.format("dmx %d.%03d c=%s f=%s cpct=%s -> %.3f%% -> %s", u, ad,
            tostring(c), tostring(f), tostring(cp), pct or -1, phys(pct))
    end
    return table.concat(parts, " | ")
end

local ATTRS = { "Pan", "Tilt", "Dimmer", "Zoom", "Focus" }

local function report(label, maxFix)
    local list = selection()
    P("%s: %d selected", label, #list)
    for i = 1, math.min(maxFix, #list) do
        local e = list[i]
        for _, a in ipairs(ATTRS) do
            P("  #%d fid %s %s", i, tostring(e.fid), sources(e.idx, a))
        end
    end
    if #list > maxFix then
        local e = list[#list]
        P("  last #%d fid %s %s", #list, tostring(e.fid), sources(e.idx, "Pan"))
    end
    return list
end

local function main()
    P("=== SDDiag 0.4, %s, readout %s ===", tostring(get(Version)),
        tostring(get(function() return CurrentProfile():Get("VALUEREADOUT", Enums.Roles.Display) end)))
    coroutine.yield(); coroutine.yield()
    local r = MessageBox({ title = "SDDiag 0.4", message =
        "Changes the programmer on Group 1 in 4 stages and pauses after each\n" ..
        "so Claude can read the encoder bar. Ends with ClearAll. Run it?",
        commands = { { value = 1, name = "Run" }, { value = 0, name = "Cancel" } } })
    if not (r and r.result == 1) then P("cancelled"); return end

    -- Z: nothing in the programmer, values come from playbacks / defaults
    run("ClearAll"); run("Group 1")
    coroutine.yield(0.5)
    local list = report("Z (programmer empty)", 2)
    pause("Stage Z: programmer empty, Group 1 selected.\nClaude reads Position, Dimmer and Focus pages.")

    local firstFid, lastFid = list[1] and list[1].fid, list[#list] and list[#list].fid
    P("first fid %s, last fid %s", tostring(firstFid), tostring(lastFid))

    local function stage(label, allVal, oneFid, oneVal, msg)
        run("ClearAll"); run("Group 1")
        run(string.format('Attribute "Pan" At Absolute Physical %d', allVal))
        run("Fixture " .. tostring(oneFid))
        run(string.format('Attribute "Pan" At Absolute Physical %d', oneVal))
        run("Group 1")
        coroutine.yield(0.5)
        report(label, 1)
        pause(msg)
    end
    stage("S1", 30, lastFid, 10, "Stage S1: Pan 30 on all, LAST fixture 10.")
    stage("S2", 10, lastFid, 30, "Stage S2: Pan 10 on all, LAST fixture 30.")
    stage("S3", 10, firstFid, 30, "Stage S3: Pan 10 on all, FIRST fixture 30.")
    run("ClearAll")
    P("=== done ===")
end

return main
