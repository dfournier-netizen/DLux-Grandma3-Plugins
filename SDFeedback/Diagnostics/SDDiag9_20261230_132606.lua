--[[
  SDDiag 0.9  (grandMA3 2.5.1)  -- where to read an output (grey) value from
  ASCII only. Changes nothing.

  SDDiag 0.8: GetRTChannel().info has no value_before/after_master here.
  This tests the other sources against the encoder bar, last selected fixture:
    A  rt.info.value_after_master        (what SDFeedback uses now)
    B  DMX output at the patch address   (GetDMXValue)
    C  the controlling cue part's data   (GetPresetData(info.cue_part))
    D  the channel default               (rt.dmx_default)
  and counts how many RT channels in the whole show do have a value.

  RUN:  select fixtures, nothing in the programmer, then  Plugin "SDDiag9"
--]]

local function P(fmt, ...) Printf("%s", "SDD9: " .. string.format(fmt, ...)) end
local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end
local function try(fn)
    local ok, v = pcall(fn)
    if ok then return v, tostring(v) end
    return nil, "ERROR " .. tostring(v):sub(1, 120)
end
local function prop(h, name) return get(function() return h:Get(name, Enums.Roles.Display) end) end
local function kids(h) return (h and get(function() return h:Children() end)) or {} end
local function hex(s) return tonumber((tostring(s or ""):gsub("%s", "")), 16) end
local function desc(v)
    if type(v) == "userdata" then
        return string.format("<%s '%s' %s>", tostring(get(function() return v:GetClass() end)),
            tostring(get(function() return v.name end)), tostring(get(function() return v:ToAddr() end)))
    end
    return tostring(v)
end
local function dump(label, t, depth)
    if type(t) ~= "table" then P("    %s = (%s) %s", label, type(t), desc(t)); return end
    local keys, parts = {}, {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do
        if type(t[k]) ~= "table" then parts[#parts + 1] = tostring(k) .. "=" .. desc(t[k]):sub(1, 70) end
    end
    for i = 1, #parts, 4 do P("    %s: %s", label, table.concat(parts, "; ", i, math.min(i + 3, #parts))) end
    if depth > 0 then
        for _, k in ipairs(keys) do
            if type(t[k]) == "table" then dump(label .. "." .. tostring(k), t[k], depth - 1) end
        end
    end
end

-- 24-bit value -> "Percent n / Physical n", same maths as SDFeedback
local function show(cfs, v)
    v = tonumber(v)
    if not v then return "no value" end
    for _, cf in ipairs(cfs) do
        local a, b = hex(prop(cf, "DMXFROM")), hex(prop(cf, "DMXTO"))
        if a and b and v >= a and v <= b then
            local f = (b > a) and (v - a) / (b - a) or 0
            local pf, pt = tonumber(prop(cf, "PHYSICALFROM")), tonumber(prop(cf, "PHYSICALTO"))
            local p = f * 100
            if pf and pt and pf > pt then p = 100 - p end
            return string.format("raw %s -> Percent %.0f / Physical %s", tostring(v), p,
                (pf and pt) and string.format("%.2f", pf + (pt - pf) * f) or "?")
        end
    end
    return string.format("raw %s -> outside all channel functions", tostring(v))
end

local function dmxOut(patch)
    if type(patch) ~= "table" then return nil, "no patch table" end
    local c = tonumber(patch.coarse)
    if not c or c <= 0 then return nil, "not patched (coarse " .. tostring(patch.coarse) .. ")" end
    local bytes, txt = {}, {}
    for _, k in ipairs({ "coarse", "fine", "ultra" }) do
        local a = tonumber(patch[k])
        if a and a > 0 then
            local u, ad = math.floor((a - 1) / 512) + 1, (a - 1) % 512 + 1
            local d, s = try(function() return GetDMXValue(ad, u, false) end)
            txt[#txt + 1] = string.format("%s %d.%03d=%s", k, u, ad, s)
            if k == "coarse" and get(function() return GetDMXUniverse(u) end) == nil then
                txt[#txt + 1] = "universe " .. u .. " NOT GRANTED"
            end
            if type(d) ~= "number" then return nil, table.concat(txt, " ") end
            bytes[#bytes + 1] = math.floor(d)
        end
    end
    local v = 0
    for _, b in ipairs(bytes) do v = v * 256 + b end
    local full = 256 ^ #bytes - 1
    return math.floor(v / full * 16777215 + 0.5), table.concat(txt, " ")
end

local function cueValue(src, ui)
    if type(src) ~= "userdata" then return nil, "no cue part (" .. type(src) .. " " .. tostring(src) .. ")" end
    local data, s = try(function() return GetPresetData(src, false, false) end)
    if type(data) ~= "table" then return nil, "GetPresetData -> " .. s end
    local e = data[ui]
    if type(e) ~= "table" then return nil, "data has no entry for ui " .. ui .. ", count " .. tostring(data.count) end
    dump("cue entry", e, 1)
    return type(e[1]) == "table" and e[1].absolute_value or nil, "entry found"
end

local function probe(sf, name)
    P("--- '%s'", name)
    local ai = get(function() return GetAttributeIndex(name) end)
    local ui = ai and get(function() return GetUIChannelIndex(sf, ai) end)
    if not ui or ui < 0 then P("  not on this fixture"); return end
    P("  in programmer: %s", tostring(get(function() return GetProgPhaser(ui, false) end) ~= nil))
    local uic = get(function() return GetUIChannel(ui) end) or {}
    local rt, s = try(function() return GetRTChannel(uic.rt_index) end)
    if type(rt) ~= "table" then P("  GetRTChannel -> %s", s); return end
    dump("rt", rt, 2)
    local cfs = kids(uic.logical_channel)
    local info = type(rt.info) == "table" and rt.info or {}
    P("  A after_master : %s", show(cfs, info.value_after_master))
    local v, why = dmxOut(rt.patch)
    P("  B dmx output   : %s  [%s]", show(cfs, v), why)
    v, why = cueValue(info.cue_part, ui)
    P("  C cue part     : %s  [%s]", show(cfs, v), why)
    P("  D dmx_default  : %s", show(cfs, rt.dmx_default))
end

local function census()
    local total = tonumber(get(GetRTChannelCount)) or 0
    local n, with, src, shown = math.min(total, 20000), 0, 0, 0
    for i = 0, n do
        local rt = get(function() return GetRTChannel(i) end)
        local info = type(rt) == "table" and type(rt.info) == "table" and rt.info or nil
        if info then
            if info.cue_part ~= nil then src = src + 1 end
            if info.value_after_master ~= nil then
                with = with + 1
                if shown < 3 then
                    shown = shown + 1
                    P("  has a value: rt %d %s after_master %s", i, desc(rt.fixture), tostring(info.value_after_master))
                end
            end
        end
    end
    P("RT channels: %d in show, %d checked, %d have value_after_master, %d have a cue_part", total, n, with, src)
end

local function main()
    P("=== SDDiag 0.9, MA %s, readout '%s' ===", tostring(get(Version)), tostring(prop(get(CurrentProfile), "VALUEREADOUT")))
    P("show '%s', selected %s", tostring(get(function() return Root().ManetSocket.Showfile end)), tostring(get(SelectionCount)))
    local idx, last, n = get(SelectionFirst), nil, 0
    while idx and n < 20000 do
        last, n = idx, n + 1
        idx = get(function() return SelectionNext(idx) end)
    end
    if not last then P("NOTHING SELECTED: select the fixtures and run again."); return end
    local h = get(function() return GetSubfixture(last) end)
    P("last fixture: %s fid %s patch '%s'", desc(h), tostring(get(function() return h.fid end)), tostring(prop(h, "PATCH")))
    for _, a in ipairs({ "Pan", "Tilt", "Dimmer", "Zoom" }) do probe(last, a) end
    census()
    P("=== done. Copy all SDD9 lines back. ===")
end

return main
