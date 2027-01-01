--[[
  SDEnc  -- component of the SDFeedback plugin (grandMA3 2.5.1)
  ASCII only.

  Called by Companion's XL attributes page:
    Plugin "SDFeedback"."SDEnc" "page+" | "page-" | "fg,<n>" | "readout"

  page+ / page-  next / previous page of the bank shown in MA's encoder bar,
                 WRAPPING at the ends. Only pages MA offers for the selected
                 fixtures (its page selector's list; MA refuses the others).
  fg,<n>         bank n (1 Dimmer ... 8 Shapers), page 1.
  readout        MA's readout: Percent -> Natural -> Physical -> Percent
                 (Dom's choice; the DMX readouts are left out because
                 relative steps misbehave in them).

  How: "Select EncoderBank <bank>.<page>" (Dom, confirmed on the console,
  2026-12-16; 5.1 = Beam page 1). Bank page counts come from
  CurrentProfile().EncoderBarPool; the current bank / page from the on-screen
  EncoderBankSelector / PageSelector (0-based there).
--]]

local function P(fmt, ...) Printf("%s", "SDEnc: " .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function kids(h) return (h and get(function() return h:Children() end)) or {} end
local function prop(h, n) return h and get(function() return h:Get(n, Enums.Roles.Display) end) end

local function findNamed(root, name, depth)
    if not root or depth > 14 then return nil end
    for _, c in ipairs(kids(root)) do
        if tostring(get(function() return c.name end)) == name then return c end
        local r = findNamed(c, name, depth + 1)
        if r then return r end
    end
end

local function selectors()
    for _, d in ipairs(kids(get(GetDisplayCollect))) do
        local grid = findNamed(d, "EncoderBarGrid", 1)
        local bar = grid and findNamed(grid, "EncoderBar", 1)
        if bar then
            local bs = findNamed(grid, "EncoderBankSelector", 1)
            local ps = findNamed(bar, "PageSelector", 1)
            return tonumber(prop(bs, "SELECTEDITEMVALUEI64")), tonumber(prop(ps, "SELECTEDITEMVALUEI64")), ps
        end
    end
end

local function banks()
    local pool = get(function() return CurrentProfile().EncoderBarPool end)
    return kids(kids(pool)[1])
end

local READOUTS = { "Percent", "Natural", "Physical" }

return function(_, arg)
    local a = tostring(arg or ""):lower():gsub("%s", "")
    if a == "readout" then
        local pr = get(CurrentProfile)
        local cur = tostring(prop(pr, "VALUEREADOUT") or "")
        local nxt = READOUTS[1]
        for i, m in ipairs(READOUTS) do
            if m == cur then nxt = READOUTS[i % #READOUTS + 1] end
        end
        local ok, e = pcall(function() pr:Set("VALUEREADOUT", nxt) end)
        if not ok then P("readout %s failed: %s", nxt, tostring(e)) end
        return
    end
    if a == "page+" or a == "page-" then
        local b, p, ps = selectors()
        if not (b and p) then P("encoder bar not found"); return end
        local list, at = {}, nil                                  -- stored page numbers (0-based) MA offers
        for i = 1, tonumber(get(function() return ps:GetListItemsCount() end)) or 0 do
            local v = tonumber(get(function() return ps:GetListItemValueI64(i) end))
            if v then list[#list + 1] = v end
            if v == p then at = #list end
        end
        if not at then                                            -- list not readable: all stored pages
            list = {}
            for i = 1, #kids(banks()[b + 1]) do list[i] = i - 1 end
            at = p + 1
        end
        if #list == 0 then P("no pages in this bank"); return end
        local q = list[(at - 1 + ((a == "page+") and 1 or -1)) % #list + 1]   -- wraps
        Cmd(string.format("Select EncoderBank %d.%d", b + 1, q + 1))
        return
    end
    local n = tonumber(a:match("^fg,(%d+)$"))
    if n then
        Cmd(string.format("Select EncoderBank %d.1", n))
        return
    end
    -- anything else (a window call, start/stop words) is not for this component
end
