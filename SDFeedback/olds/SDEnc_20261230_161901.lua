--[[
  SDEnc  -- component of the SDFeedback plugin (grandMA3 2.5.1)
  ASCII only.

  Called by Companion's XL attributes page:
    Plugin "SDFeedback"."SDEnc" "page+" | "page-" | "fg,<n>" | "readout"

  page+ / page-  next / previous page of the bank shown in MA's encoder bar,
                 WRAPPING at the ends (all pages of the bank, as stored).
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
            return tonumber(prop(bs, "SELECTEDITEMVALUEI64")), tonumber(prop(ps, "SELECTEDITEMVALUEI64"))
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
        local b, p = selectors()
        local n = b and #kids(banks()[b + 1]) or 0
        if not (b and p and n > 0) then P("encoder bar not found"); return end
        local q = (p + ((a == "page+") and 1 or -1)) % n          -- wraps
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
