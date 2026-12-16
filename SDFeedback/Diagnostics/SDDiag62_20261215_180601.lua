--[[
  SDDiag 0.6.2  (grandMA3 2.5.1)  -- encoder pages + live encoder slots
  ASCII only. Prints "SDD62: ..." lines (kept short: MA cuts long lines).

    P  Stored encoder pages: CurrentProfile().EncoderBarPool > EncoderBar 1 >
       banks > pages > encoders, with their properties (read only).
    S  Live state: bank selector, page selector, and the 5 encoders on screen
       (both rings: attribute, label, value props); full props of encoder 1
       once, to find where MA keeps the value text.
    C  Commands (selection must exist; selects Group 1 if empty, no values):
       FeatureGroup 4 / 4.2 / 4.3 / 4.4, Attribute "ColorRGB_G",
       FeatureGroup 5 / 5.1, Attribute "Iris", FeatureGroup 2,
       Attribute "Tilt", FeatureGroup 1; live state after each.
    W  Lists windows on displays 1 and 2 (for names you add by hand).

  RUN:  Plugin "SDDiag62"
--]]

local TAG = "SDD62: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function kids(h) return (h and get(function() return h:Children() end)) or {} end
local function prop(h, n) return h and get(function() return h:Get(n, Enums.Roles.Display) end) end
local function num(v) return tonumber((tostring(v or ""):gsub("[<>%s]", ""))) end

local function desc(v)
    if v == nil then return "nil" end
    if type(v) ~= "userdata" then return type(v) .. ":" .. tostring(v) end
    return string.format("<'%s' %s>", tostring(get(function() return v.name end)),
        tostring(get(function() return v:GetClass() end)))
end

local function snap(h)
    local t = {}
    if not h then return t end
    local n = get(function() return h:PropertyCount() end) or 0
    for i = 0, n - 1 do
        local name = get(function() return h:PropertyName(i) end)
        if name then
            local ok, v = pcall(function() return h:Get(name, Enums.Roles.Display) end)
            t[name] = ok and tostring(v) or "ERR"
        end
    end
    return t
end

local function propsLine(t, pat, max)
    local out = {}
    for k, v in pairs(t) do
        if not pat or k:upper():find(pat) then out[#out + 1] = k .. "=" .. v end
    end
    table.sort(out)
    if max and #out > max then
        local cut = {}
        for i = 1, max do cut[i] = out[i] end
        cut[#cut + 1] = "...(" .. (#out - max) .. " more)"
        out = cut
    end
    return table.concat(out, "; ")
end

local function run(c)
    local r = Cmd(c)
    P("  Cmd '%s' ret='%s'", c, tostring(r))
    return r
end

local function ask(msg, yes)
    coroutine.yield(); coroutine.yield()
    local r = MessageBox({ title = "SDDiag 0.6.2", message = msg,
        commands = { { value = 1, name = yes }, { value = 0, name = "Skip" } } })
    return r and r.result == 1
end

local function encState()
    local f = get(SelectedFeature)
    local fg = f and get(function() return f:Parent() end)
    local a = get(GetSelectedAttribute)
    return string.format("feature=%s group=%s attribute=%s", desc(f), desc(fg), desc(a))
end


local function findNamed(root, name, depth)
    if not root or depth > 14 then return nil end
    for _, c in ipairs(kids(root)) do
        if tostring(get(function() return c.name end)) == name then return c end
        local r = findNamed(c, name, depth + 1)
        if r then return r end
    end
end

local BAR
local function bar()
    if BAR then return BAR end
    for _, d in ipairs(kids(get(GetDisplayCollect))) do
        local g = findNamed(d, "EncoderBarGrid", 1)
        local b = g and findNamed(g, "EncoderBar", 1)
        if b then BAR = b; return b end
    end
end

local function short(h, keys)
    local t = snap(h)
    local o = {}
    for _, k in ipairs(keys) do if t[k] and t[k] ~= "" then o[#o + 1] = k .. "=" .. t[k] end end
    return table.concat(o, "; ")
end

-- ------------------------------------------------------------- P
local function partP()
    P("--- P: stored encoder pages ---")
    local pool = get(function() return CurrentProfile().EncoderBarPool end)
    local eb = kids(pool)[1]
    P("  %s", desc(eb))
    for bi, bank in ipairs(kids(eb)) do
        P("  bank %d %s: %s", bi, desc(bank), propsLine(snap(bank), nil, 30))
        for pi, page in ipairs(kids(bank)) do
            P("    page %d %s: %s", pi, desc(page), propsLine(snap(page), nil, 25))
            for ei, enc in ipairs(kids(page)) do
                if ei > 12 then break end
                P("      enc %d %s: %s", ei, desc(enc), propsLine(snap(enc), nil, 25))
                for ci, c in ipairs(kids(enc)) do
                    if ci > 4 then break end
                    P("        sub %d %s: %s", ci, desc(c), propsLine(snap(c), nil, 20))
                end
            end
        end
    end
end

-- ------------------------------------------------------------- S
local function state(full)
    local b = bar()
    if not b then P("  encoder bar not found on screen"); return end
    local bs = findNamed(get(GetDisplayCollect), "EncoderBankSelector", 1)
    local ps = findNamed(b, "PageSelector", 1)
    P("  enc: %s", encState())
    P("  bank selector: %s", short(bs, { "SELECTEDITEMVALUEI64", "SELECTEDITEMVALUESTR", "TEXT", "VALUE" }))
    P("  page selector: %s", short(ps, { "SELECTEDITEMVALUEI64", "SELECTEDITEMVALUESTR", "TEXT", "VALUE", "TARGET" }))
    if full and ps then P("  page selector all: %s", propsLine(snap(ps), nil, 80)) end
    for n = 1, 5 do
        local place = findNamed(b, "EncoderPlace" .. n, 1)
        local rings = {}
        for _, g in ipairs(kids(place)) do
            local cls = tostring(get(function() return g:GetClass() end))
            if cls == "UILayoutGrid" then
                local pec, bf
                for _, c in ipairs(kids(g)) do
                    local cc = tostring(get(function() return c:GetClass() end))
                    if cc == "PresetEncoderControl" then pec = c end
                    if cc == "BandFader" and not bf then bf = c end
                end
                if pec and full and n == 1 and #rings == 0 then
                    P("  enc1 PresetEncoderControl all: %s", propsLine(snap(pec), nil, 90))
                    if bf then P("  enc1 BandFader all: %s", propsLine(snap(bf), nil, 90)) end
                    for ci, c in ipairs(kids(pec)) do P("  enc1 pec child %d %s: %s", ci, desc(c), propsLine(snap(c), "TEXT|VALUE", 20)) end
                end
                rings[#rings + 1] = string.format("[%s | %s | %s]", tostring(prop(pec, "TARGET") or "-"),
                    tostring(prop(bf, "TEXT") or "-"), tostring(prop(bf, "VALUE") or "-"))
            end
        end
        P("  encoder %d: %s", n, table.concat(rings, " "))
    end
end

-- ------------------------------------------------------------- C
local function partC()
    P("--- C: commands vs encoder bar ---")
    if (tonumber(get(SelectionCount)) or 0) == 0 then run("Group 1") end
    P("  start")
    state(true)
    for _, c in ipairs({ "FeatureGroup 4", "FeatureGroup 4.2", "FeatureGroup 4.3", "FeatureGroup 4.4",
                         'Attribute "ColorRGB_G"', "FeatureGroup 5", "FeatureGroup 5.1", 'Attribute "Iris"',
                         "FeatureGroup 2", 'Attribute "Tilt"', "FeatureGroup 1" }) do
        run(c)
        coroutine.yield(0.4)
        state(false)
    end
end

-- ------------------------------------------------------------- W
local function partW()
    P("--- W: windows (list only) ---")
    for d = 1, 2 do
        local sc = kids(kids(get(CurrentScreenConfig))[1])[d]
        for i, w in ipairs(kids(sc)) do
            local first = kids(w)[1]
            P("  d%d #%d '%s' settings=%s", d, i, tostring(get(function() return w.name end)),
                tostring(get(function() return first:GetClass() end)))
        end
    end
end

return function()
    P("=== SDDiag 0.6.2, %s ===", tostring(get(Version)))
    partP()
    partC()
    partW()
    P("=== done. Copy the whole log back. ===")
end
