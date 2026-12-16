--[[
  SDWindow  -- component of the SDFeedback plugin (grandMA3 2.5.1)
  ASCII only.

  Called by Companion's window keys:
    Plugin "SDFeedback"."SDWindow" "<disp>,<place>,<x>,<y>,<w>,<h>,<windowType>,<presetpooltype>"
  e.g. "1,right,36,0,36,36,WindowPresetPool,3"   or   "1,br,,,,,window3d,"

  1. x/y/w/h empty -> computed from <place> and the display's window area
     (UiScreen COLUMNS x ROWS, half-cell units).
  2. Deletes every window on that display that overlaps the region, even partly
     ("Delete ScreenContent d.i /NoConfirm", highest index first).
  3. Stores the new window:
     Store ScreenContent d "<type>" minW=2 minH=2 x= y= w= h= [presetpooltype=n]
  Problems go to the System Monitor as "SDWindow: ...".

  Tested on 2.5.1.1 (SDDiag 0.5.1): the delete form works without a pop-up,
  MA refuses to store over an existing window ("Cannot Create Object"),
  y = 0 is the top.
--]]

local function P(fmt, ...) Printf("%s", "SDWindow: " .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function kids(h)
    return (h and get(function() return h:Children() end)) or {}
end

local function num(v)
    return tonumber((tostring(v or ""):gsub("[<>%s]", "")))
end

local function prop(h, n)
    return get(function() return h:Get(n, Enums.Roles.Display) end)
end

-- Codex 0.3.2: UiScreen can be five levels below a display on 2.5.1.
-- Search by class as well as by name. Use the grid in half-cells directly.
local function displayGrid(display)
    if not display then return end
    local screen = get(function() return display:FindRecursive("UiScreen", "UiScreen") end)
        or get(function() return display:FindRecursive("", "UiScreen") end)
        or get(function() return display.ScreenContainer.ScrollIndicatorBox.ScreenScroll.ScrollBox.UiScreen end)
    if not screen then return end
    local function dimension(key)
        local raw = prop(screen, key)
        local n = tonumber((tostring(raw or ""):gsub("[<>%s]", "")))
        if n and n > 0 and n == math.floor(n) then return n end
    end
    return dimension("COLUMNS"), dimension("ROWS")
end

-- placement fractions: x, y, w, h
local PLACES = {
    full = { 0, 0, 1, 1 }, left = { 0, 0, .5, 1 }, right = { .5, 0, .5, 1 },
    top = { 0, 0, 1, .5 }, bottom = { 0, .5, 1, .5 },
    tl = { 0, 0, .5, .5 }, tr = { .5, 0, .5, .5 }, bl = { 0, .5, .5, .5 }, br = { .5, .5, .5, .5 },
}
-- eighths: len1-8 = 4 x 2 grid (1/4 wide, 1/2 tall), wid1-8 = 2 x 4 grid (1/2 wide, 1/4 tall), reading order
for i = 0, 7 do
    PLACES["len" .. (i + 1)] = { (i % 4) / 4, math.floor(i / 4) / 2, 1 / 4, 1 / 2 }
    PLACES["wid" .. (i + 1)] = { (i % 2) / 2, math.floor(i / 2) / 4, 1 / 2, 1 / 4 }
end

local function split(s)
    local t = {}
    for f in (s .. ","):gmatch("([^,]*),") do t[#t + 1] = (f:gsub("^%s+", ""):gsub("%s+$", "")) end
    return t
end

local function overlaps(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return function(_, arg)
    arg = tostring(arg or "")
    if not arg:find(",", 1, true) then return end          -- not a window call: nothing to do
    local f = split(arg)
    local d = tonumber(f[1])
    if not d then return end                                 -- e.g. "fg,4" is SDEnc's
    local place = (f[2] ~= "" and f[2] or "full"):lower()
    local typ, ppt = f[7], f[8]
    if not d or not typ or typ == "" then P("bad argument '%s'", arg); return end

    local sc = kids(kids(get(CurrentScreenConfig))[1])[d]
    if not sc then P("display %d has no screen content", d); return end
    local r = { x = tonumber(f[3]), y = tonumber(f[4]), w = tonumber(f[5]), h = tonumber(f[6]) }
    if not (r.x and r.y and r.w and r.h) then
        local p = PLACES[place]
        if not p then P("unknown place '%s'", place); return end
        -- Only measure if the caller left at least one coordinate empty.
        local disp = get(function() return GetDisplayByIndex(d) end) or kids(get(GetDisplayCollect))[d]
        local W, H = displayGrid(disp)
        if not W or not H then P("display %d size unknown", d); return end
        -- Companion's rounding: x = floor(W*fx), w = floor(W*(fx+fw)) - x, so the pieces tile with no gaps
        local x, y = math.floor(W * p[1] + 1e-9), math.floor(H * p[2] + 1e-9)
        r = { x = x, y = y, w = math.floor(W * (p[1] + p[3]) + 1e-9) - x, h = math.floor(H * (p[2] + p[4]) + 1e-9) - y }
    end
    if r.w < 1 or r.h < 1 then P("empty region in '%s'", arg); return end

    -- delete every window touching the region, highest index first
    local hits = {}
    for i, w in ipairs(kids(sc)) do
        local b = { x = num(prop(w, "X")), y = num(prop(w, "Y")), w = num(prop(w, "W")), h = num(prop(w, "H")) }
        if b.x and b.y and b.w and b.h and overlaps(r, b) then hits[#hits + 1] = i end
    end
    for k = #hits, 1, -1 do
        local c = string.format("Delete ScreenContent %d.%d /NoConfirm", d, hits[k])
        local ret = tostring(Cmd(c))
        if ret ~= "OK" then P("'%s' returned '%s'", c, ret) end
    end

    local c = string.format('Store ScreenContent %d "%s" minW=2 minH=2 x=%d y=%d w=%d h=%d', d, typ, r.x, r.y, r.w, r.h)
    if ppt and ppt ~= "" then c = c .. " presetpooltype=" .. ppt end
    local ret = tostring(Cmd(c))
    if ret ~= "OK" then P("'%s' returned '%s'", c, ret); return end
    -- a type MA doesn't know still stores, but gets the generic 'WindowSettings' child (SDDiag 0.6.1)
    for _, w in ipairs(kids(sc)) do
        if num(prop(w, "X")) == r.x and num(prop(w, "Y")) == r.y then
            local first = kids(w)[1]
            if get(function() return first:GetClass() end) == "WindowSettings" then
                P("MA has no window type '%s' (the window opened empty)", typ)
            end
        end
    end
end
