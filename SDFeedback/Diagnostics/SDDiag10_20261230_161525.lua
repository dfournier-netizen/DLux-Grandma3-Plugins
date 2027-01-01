--[[
  SDDiag 0.10  (grandMA3 2.5.1)  -- which encoder pages can be reached
  ASCII only.

  Steps MA's encoder bar through every stored bank and page with
  "Select EncoderBank b.p" (what the Stream Deck sends) and logs where the
  bar really ends up, plus which attributes of that page the last selected
  fixture has. Puts the bar back at the end. Only the encoder bar's page
  changes: no programmer values, no selection. Takes about 10 seconds.

  RUN:  select the fixtures, then  Plugin "SDDiag10"
--]]

local function P(fmt, ...) Printf("%s", "SDD10: " .. string.format(fmt, ...)) end
local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end
local function kids(h) return (h and get(function() return h:Children() end)) or {} end
local function prop(h, n) return h and get(function() return h:Get(n, Enums.Roles.Display) end) end
local function nameOf(h) return tostring(get(function() return h.name end)) end

local function findNamed(root, name, depth)
    if not root or depth > 14 then return nil end
    for _, c in ipairs(kids(root)) do
        if nameOf(c) == name then return c end
        local r = findNamed(c, name, depth + 1)
        if r then return r end
    end
end
local function selectors()                      -- looked up fresh every time, as SDEnc does
    for _, d in ipairs(kids(get(GetDisplayCollect))) do
        local grid = findNamed(d, "EncoderBarGrid", 1)
        local bar = grid and findNamed(grid, "EncoderBar", 1)
        if bar then return findNamed(grid, "EncoderBankSelector", 1), findNamed(bar, "PageSelector", 1) end
    end
end
local function where()                          -- 1-based bank, page shown by MA
    local bs, ps = selectors()
    local b, p = tonumber(prop(bs, "SELECTEDITEMVALUEI64")), tonumber(prop(ps, "SELECTEDITEMVALUEI64"))
    return b and b + 1, p and p + 1, ps
end
local function items(sel)                       -- the pages MA's own page selector offers
    local n = tonumber(get(function() return sel:GetListItemsCount() end))
    if not n then return "list not readable" end
    local t = {}
    for i = 1, math.min(n, 12) do
        t[#t + 1] = string.format("%s=%s", tostring(get(function() return sel:GetListItemValueI64(i) end)),
            tostring(get(function() return sel:GetListItemName(i) end)))
    end
    return n .. " items: " .. table.concat(t, ", ")
end

local function main()
    P("=== SDDiag 0.10, MA %s, selected %s ===", tostring(get(Version)), tostring(get(SelectionCount)))
    local idx, last, n = get(SelectionFirst), nil, 0
    while idx and n < 20000 do
        last, n = idx, n + 1
        idx = get(function() return SelectionNext(idx) end)
    end
    if not last then P("NOTHING SELECTED: select the fixtures and run again."); return end
    local h = get(function() return GetSubfixture(last) end)
    P("last fixture '%s' fid %s", nameOf(h), tostring(get(function() return h.fid end)))
    local b0, p0 = where()
    P("start: bank %s page %s", tostring(b0), tostring(p0))
    if not (b0 and p0) then P("encoder bar not found: open it and run again."); return end

    local banks = kids(kids(get(function() return CurrentProfile().EncoderBarPool end))[1])
    local bad = 0
    for b = 1, math.min(#banks, 8) do
        local pages = kids(banks[b])
        P("--- bank %d '%s', %d stored pages", b, nameOf(banks[b]), #pages)
        for p, page in ipairs(pages) do
            local has, lacks = {}, {}
            for _, e in ipairs(kids(page)) do
                local a = tostring(prop(e, "INNEROBJECT") or ""):match("^Attribute%s+%d+%s+'(.-)'$")
                if a then
                    local ui = get(function() return GetUIChannelIndex(last, GetAttributeIndex(a)) end)
                    if ui and ui >= 0 then has[#has + 1] = a else lacks[#lacks + 1] = a end
                end
            end
            local ret = get(function() return Cmd(string.format("Select EncoderBank %d.%d", b, p)) end)
            coroutine.yield(0.35)
            local gb, gp, ps = where()
            local ok = gb == b and gp == p
            if not ok then bad = bad + 1 end
            P("  %d.%d '%s' ret=%s -> bar at %s.%s %s", b, p, nameOf(page), tostring(ret), tostring(gb), tostring(gp),
                ok and "OK" or "<== NOT REACHED")
            P("      has [%s] lacks [%s]", table.concat(has, " "), table.concat(lacks, " "))
            if p == 1 then P("      MA page selector: %s", items(ps)) end
        end
    end
    get(function() return Cmd(string.format("Select EncoderBank %d.%d", b0, p0)) end)
    P("=== done, %d pages not reached. Copy all SDD10 lines back. ===", bad)
end

return main
