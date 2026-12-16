--[[
  SDDiag 0.7  (grandMA3 2.5.1)  -- display / window-area sizes (read only)
  ASCII only. Prints "SDD7: ..." lines (short lines: MA cuts long ones).

  For every display MA knows: the display object (pixels, rects), every
  ScreenContent (REQUESTEDW/H and all size-like props), the windows on it and
  their extent (max x+w, max y+h), and any 'UiScreen' / grid object with
  size-like props. Also lists the profile's screen configurations.
  Changes nothing.

  RUN:  Plugin "SDDiag7"
--]]

local function P(fmt, ...) Printf("%s", "SDD7: " .. string.format(fmt, ...)) end
local function get(fn) local ok, v = pcall(fn) if ok then return v end end
local function kids(h) return (h and get(function() return h:Children() end)) or {} end
local function desc(v)
    if v == nil then return "nil" end
    return string.format("<'%s' %s>", tostring(get(function() return v.name end)),
        tostring(get(function() return v:GetClass() end)))
end
local KEYS = { "W", "H", "X", "Y", "RECT", "GRID", "CELL", "COL", "ROW", "SCALE", "SIZE", "VIEW", "REQUESTED",
    "VISIBLE", "SCREEN", "DISPLAY", "PIXEL", "RESOLUTION" }
local function sizeProps(h)
    local out = {}
    local n = get(function() return h:PropertyCount() end) or 0
    for i = 0, n - 1 do
        local name = get(function() return h:PropertyName(i) end)
        if name then
            local u = name:upper()
            local hit = false
            for _, k in ipairs(KEYS) do
                if u == k or (#k > 1 and u:find(k, 1, true)) then hit = true; break end
            end
            if hit and not u:find("COLOR") and not u:find("TEXTURE") then
                local v = tostring(get(function() return h:Get(name, Enums.Roles.Display) end))
                if v ~= "" and not v:find("^out:") and not v:find("^in:") then out[#out + 1] = name .. "=" .. v end
            end
        end
    end
    table.sort(out)
    return table.concat(out, "; ")
end
local function findAll(root, pat, depth, acc)
    acc = acc or {}
    if depth > 6 or #acc > 10 then return acc end
    for _, c in ipairs(kids(root)) do
        local s = tostring(get(function() return c:GetClass() end)) .. " " .. tostring(get(function() return c.name end))
        if s:find(pat) then acc[#acc + 1] = c end
        findAll(c, pat, depth + 1, acc)
    end
    return acc
end

return function()
    P("=== SDDiag 0.7, %s ===", tostring(get(Version)))
    local dc = get(GetDisplayCollect)
    local disps = kids(dc)
    P("GetDisplayCollect %s: %d children", desc(dc), #disps)
    for i, d in ipairs(disps) do
        P("display child %d %s: %s", i, desc(d), sizeProps(d))
        for _, u in ipairs(findAll(d, "UiScreen", 1)) do P("  UiScreen %s: %s", desc(u), sizeProps(u)) end
    end
    for i = 1, 6 do
        local d = get(function() return GetDisplayByIndex(i) end)
        if d then P("GetDisplayByIndex(%d) = %s", i, desc(d)) end
    end
    local sc = get(CurrentScreenConfig)
    P("CurrentScreenConfig %s: %s", desc(sc), sizeProps(sc))
    for ci, c in ipairs(kids(sc)) do
        P("  child %d %s", ci, desc(c))
        for si, s in ipairs(kids(c)) do
            P("    ScreenContent %d %s: %s", si, desc(s), sizeProps(s))
            local mx, my, n = 0, 0, 0
            for _, w in ipairs(kids(s)) do
                local x = tonumber(tostring(get(function() return w:Get("X", Enums.Roles.Display) end)))
                local y = tonumber(tostring(get(function() return w:Get("Y", Enums.Roles.Display) end)))
                local ww = tonumber(tostring(get(function() return w:Get("W", Enums.Roles.Display) end)))
                local hh = tonumber(tostring(get(function() return w:Get("H", Enums.Roles.Display) end)))
                if x and y and ww and hh then
                    n = n + 1
                    mx, my = math.max(mx, x + ww), math.max(my, y + hh)
                    P("      window '%s' x=%d y=%d w=%d h=%d", tostring(get(function() return w.name end)), x, y, ww, hh)
                end
            end
            P("      %d windows, extent %dx%d", n, mx, my)
        end
    end
    local cfgs = get(function() return CurrentProfile().ScreenConfigurations end)
    for i, c in ipairs(kids(cfgs)) do
        P("profile ScreenConfiguration %d %s: %s", i, desc(c), sizeProps(c))
    end
    P("=== done. Copy the SDD7 lines back, and tell me how you read 25x12 / 32x20. ===")
end
