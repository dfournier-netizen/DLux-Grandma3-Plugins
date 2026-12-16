--[[
  SDDiag 0.4.1  (grandMA3 2.5.1)  -- why Zoom reads 31.50 in Physical
  ASCII only. Read only: no programmer changes. If nothing is selected it
  selects Group 1 (selection only).

  BEFORE: set Readout to Physical.
  RUN:    Plugin "SDDiag41"
  Afterwards Claude reads the encoder bar (Focus, Dimmer, Beam pages).
--]]

local TAG = "SDD41: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function prop(h, name)
    return get(function() return h:Get(name, Enums.Roles.Display) end)
end

local function children(h) return get(function() return h:Children() end) or {} end

local function snapLine(h, keys)
    local out = {}
    for _, k in ipairs(keys) do
        local v = prop(h, k)
        if v ~= nil and tostring(v) ~= "" then out[#out + 1] = k .. "=" .. tostring(v) end
    end
    return table.concat(out, "; ")
end

local function hex24(s)
    if not s then return nil end
    s = tostring(s):gsub("%s", "")
    return tonumber(s, 16)
end

local KEYS = { "NAME", "DMXFROM", "DMXTO", "PHYSICALFROM", "PHYSICALTO", "WHEELSLOTINDEX",
               "DEFAULT", "CUSTOMNAME", "FROM", "TO" }

local ATTRS = { "Zoom", "Dimmer", "Shutter1", "Iris", "Pan", "Tilt" }

local function probe(sfIdx, label, name)
    local ai = get(function() return GetAttributeIndex(name) end)
    local ui = ai and get(function() return GetUIChannelIndex(sfIdx, ai) end)
    if not ui or ui < 0 then P("%s %s: not on fixture", label, name); return end
    local uic = get(function() return GetUIChannel(ui) end) or {}
    local rt = uic.rt_index and get(function() return GetRTChannel(uic.rt_index) end)
    local val = rt and rt.info and rt.info.value_after_master
    local pp = get(function() return GetProgPhaser(ui, false) end)
    local progAbs = (type(pp) == "table" and type(pp[1]) == "table") and pp[1].absolute_value or nil
    P("%s %s: ui %d, rt after_master %s, prog absolute_value %s", label, name, ui, tostring(val), tostring(progAbs))
    local lc = uic.logical_channel
    for fi, cf in ipairs(children(lc)) do
        P("    CF %d %s", fi, snapLine(cf, KEYS))
        local dfrom, dto = hex24(prop(cf, "DMXFROM")), hex24(prop(cf, "DMXTO"))
        local v = progAbs or val
        for si, cs in ipairs(children(cf)) do
            if si > 20 then P("      ... %d sets", #children(cf)); break end
            local line = snapLine(cs, KEYS)
            local sf, st = hex24(prop(cs, "DMXFROM")), hex24(prop(cs, "DMXTO"))
            local pf, pt = tonumber(prop(cs, "PHYSICALFROM")), tonumber(prop(cs, "PHYSICALTO"))
            local hit = ""
            if v and sf and st and v >= sf and v <= st then
                hit = " <== value inside"
                if pf and pt and st > sf then
                    hit = hit .. string.format(", set-physical %.2f", pf + (pt - pf) * (v - sf) / (st - sf))
                end
            end
            P("      set %d %s%s", si, line, hit)
        end
        if v and dfrom and dto and dto > dfrom then
            local pf, pt = tonumber(prop(cf, "PHYSICALFROM")), tonumber(prop(cf, "PHYSICALTO"))
            if pf and pt then
                P("      function-physical %.2f (value %d in %d..%d)", pf + (pt - pf) * (v - dfrom) / (dto - dfrom),
                    v, dfrom, dto)
            end
        end
    end
end

local function main()
    P("=== SDDiag 0.4.1, %s, readout %s ===", tostring(get(Version)),
        tostring(get(function() return CurrentProfile():Get("VALUEREADOUT", Enums.Roles.Display) end)))
    if (get(SelectionCount) or 0) == 0 then Cmd("Group 1") end
    local idx, last, first = get(SelectionFirst), nil, nil
    first = idx
    while idx do last = idx; idx = get(function() return SelectionNext(idx) end) end
    for _, a in ipairs(ATTRS) do probe(last, "last", a) end
    if first ~= last then probe(first, "first", "Zoom") end
    P("=== done. Leave the selection; Claude reads the encoder bar now. ===")
end

return main
