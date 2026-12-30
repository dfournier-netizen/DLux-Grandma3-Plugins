--[[
  SDDiag 0.8  (grandMA3 2.5.1)  -- why Stream Deck dial values go blank when
  the value is not in the programmer. ASCII only. Changes nothing.

  Repeats every step of SDFeedback 0.3.2's readout() for the last (and first)
  selected fixture and prints each result, including errors that SDFeedback
  hides. Also prints what the encoder bar's controls point at.

  RUN:  select one moving head, programmer otherwise empty, then
        Plugin "SDDiag8"
--]]

local function P(fmt, ...) Printf("%s", "SDD8: " .. string.format(fmt, ...)) end
local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end
-- like get(), but says why it failed
local function try(fn)
    local ok, v = pcall(fn)
    if ok then return v, tostring(v) end
    return nil, "ERROR " .. tostring(v):sub(1, 120)
end
local function prop(h, name) return get(function() return h:Get(name, Enums.Roles.Display) end) end
local function kids(h) return (h and get(function() return h:Children() end)) or {} end
local function hex(s) return tonumber((tostring(s or ""):gsub("%s", "")), 16) end

-- one short line per table level (MA cuts long lines)
local function dump(label, t, depth)
    if type(t) ~= "table" then P("    %s = (%s) %s", label, type(t), tostring(t)); return end
    local keys, parts = {}, {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
        if type(t[k]) ~= "table" then parts[#parts + 1] = tostring(k) .. "=" .. tostring(t[k]):sub(1, 40) end
    end
    if #parts == 0 then P("    %s: table, no plain fields (%d keys)", label, #keys) end
    for i = 1, #parts, 5 do P("    %s: %s", label, table.concat(parts, "; ", i, math.min(i + 4, #parts))) end
    if depth > 0 then
        for _, k in ipairs(keys) do
            if type(t[k]) == "table" then dump(label .. "." .. tostring(k), t[k], depth - 1) end
        end
    end
end

local function findIn(cfs, v)
    for i, cf in ipairs(cfs) do
        local a, b = hex(prop(cf, "DMXFROM")), hex(prop(cf, "DMXTO"))
        if a and b and v and v >= a and v <= b then return i end
    end
    return nil
end

local function probe(sf, label, name)
    P("--- %s fixture, attribute '%s'", label, name)
    local ai, s1 = try(function() return GetAttributeIndex(name) end)
    if not ai then P("  STOP 1: GetAttributeIndex -> %s", s1); return end
    local ui, s2 = try(function() return GetUIChannelIndex(sf, ai) end)
    if not ui or ui < 0 then P("  STOP 2: attr %s, GetUIChannelIndex -> %s (not on this subfixture)", s1, s2); return end

    local pp, s3 = try(function() return GetProgPhaser(ui, false) end)
    local prog
    if type(pp) == "table" then
        P("  programmer: table, [1] is %s", type(pp[1]))
        dump("prog", pp, 1)
        prog = type(pp[1]) == "table" and pp[1].absolute_value or nil
    else
        P("  programmer: %s", s3)
    end

    local uic, s4 = try(function() return GetUIChannel(ui) end)
    P("  attr %s, ui %s, GetUIChannel -> %s", s1, s2, type(uic) == "table" and "table" or s4)
    if type(uic) ~= "table" then uic = uic or {} end
    local rti = get(function() return uic.rt_index end)
    local rt, s5 = nil, "not called (rt_index is nil)"
    if rti then rt, s5 = try(function() return GetRTChannel(rti) end) end
    P("  rt_index %s, GetRTChannel -> %s", tostring(rti), type(rt) == "table" and "table" or s5)
    if type(rt) == "table" then
        if rt.info then dump("rt.info", rt.info, 1) else dump("rt (no info field)", rt, 1) end
    end
    local after = rt and get(function() return rt.info.value_after_master end)

    local cfs = kids(get(function() return uic.logical_channel end))
    P("  channel functions: %d", #cfs)
    for i, cf in ipairs(cfs) do
        if i > 12 then P("    ..."); break end
        P("    CF %d dmx '%s'..'%s' phys %s..%s", i, tostring(prop(cf, "DMXFROM")), tostring(prop(cf, "DMXTO")),
            tostring(prop(cf, "PHYSICALFROM")), tostring(prop(cf, "PHYSICALTO")))
    end
    local v = tonumber(prog) or tonumber(after)       -- same order as SDFeedback
    P("  prog=%s after_master=%s -> uses %s, in CF %s", tostring(prog), tostring(after), tostring(v),
        tostring(findIn(cfs, v)))
    if not v then P("  STOP 3: no value from programmer or output")
    elseif not findIn(cfs, v) then P("  STOP 4: value is outside every channel function")
    else P("  OK: SDFeedback should show a number here") end
end

local function findNamed(root, name, depth)
    if not root or depth > 14 then return nil end
    for _, c in ipairs(kids(root)) do
        if tostring(get(function() return c.name end)) == name then return c end
        local r = findNamed(c, name, depth + 1)
        if r then return r end
    end
end

local function encoderBar()
    local names = {}
    for di, d in ipairs(kids(get(GetDisplayCollect))) do
        local grid = findNamed(d, "EncoderBarGrid", 1)
        local bar = grid and findNamed(grid, "EncoderBar", 1)
        if bar then
            P("encoder bar on display %d", di)
            for n = 1, 5 do
                for ri, g in ipairs(kids(findNamed(bar, "EncoderPlace" .. n, 1))) do
                    for _, c in ipairs(kids(g)) do
                        local cls = tostring(get(function() return c:GetClass() end))
                        if cls == "PresetEncoderControl" then
                            local t = tostring(prop(c, "TARGET"))
                            P("  encoder %d group %d TARGET='%s'", n, ri, t)
                            local a = t:match("^Attribute%s+%d+%s+'(.-)'$")
                            if a then names[#names + 1] = a end
                        elseif cls == "BandFader" then
                            P("  encoder %d group %d label='%s'", n, ri, tostring(prop(c, "TEXT")))
                        end
                    end
                end
            end
            return names
        end
    end
    P("encoder bar NOT found")
    return names
end

local function main()
    P("=== SDDiag 0.8, MA %s ===", tostring(get(Version)))
    P("readout '%s', selected %s", tostring(prop(get(CurrentProfile), "VALUEREADOUT")), tostring(get(SelectionCount)))
    local sdc = (GetVar(GlobalVars(), "SDC_ATTR"))
    local tok = (GetVar(GlobalVars(), "SDF_TOKEN"))
    P("SDC_ATTR '%s'  SDF_TOKEN '%s'", tostring(sdc), tostring(tok))

    local first, last, n = get(SelectionFirst), nil, 0
    local idx = first
    while idx and n < 20000 do
        last, n = idx, n + 1
        idx = get(function() return SelectionNext(idx) end)
    end
    if not last then P("NOTHING SELECTED: select one moving head and run again."); return end
    local function who(i)
        local h = get(function() return GetSubfixture(i) end)
        return string.format("%d '%s' fid %s", i, tostring(get(function() return h.name end)),
            tostring(get(function() return h.fid end)))
    end
    P("steps %d, first %s", n, who(first))
    P("last %s", who(last))

    local list, seen = {}, {}
    local function add(a)
        a = tostring(a):gsub("^%s+", ""):gsub("%s+$", "")
        if a ~= "" and not seen[a] then seen[a] = true; list[#list + 1] = a end
    end
    for _, a in ipairs(encoderBar()) do add(a) end
    if sdc then for a in tostring(sdc):gmatch("[^,]+") do add(a) end end
    for _, a in ipairs({ "Pan", "Tilt", "Dimmer", "Zoom" }) do add(a) end
    for _, a in ipairs(list) do probe(last, "last", a) end
    if first ~= last then probe(first, "first", "Pan"); probe(first, "first", "Dimmer") end
    P("=== done. Copy all SDD8 lines back. ===")
end

return main
