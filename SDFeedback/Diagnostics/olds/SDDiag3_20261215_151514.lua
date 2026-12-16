--[[
  SDDiag 0.3  (grandMA3 2.5.1)  -- third probe for SDFeedback
  ASCII only.

  Parts:
    H  change hooks with the real plugin handle (Macros pool, Selection,
       Programmer) -- uses a temporary Macro at max+1, deleted again
    R  readout: sets up a known programmer state on Group 1 and LEAVES IT
       (so Claude can read the encoder bar afterwards):
         Group 1, Pan At Absolute Physical 10, first fixture Pan 30 (mixed),
         Tilt At Absolute Physical 20, Dimmer At 50; Zoom untouched (output)
       then computes what the encoder bar should show.
       Also searches for the user's Readout setting.
    W  window grid: ScreenContent windows X/Y/W/H vs display size (read only)
    V  views: full props of the first view (read only)

  RUN:  Plugin "SDDiag3"
  Copy the "SDD3:" lines back to Claude. Leave the programmer as it is
  until Claude has looked at the encoder bar; then ClearAll.
--]]

local componentHandle = select(4, ...)

local TAG = "SDD3: "
local function P(fmt, ...) Printf("%s", TAG .. string.format(fmt, ...)) end
local function E(fmt, ...) ErrPrintf("%s", TAG .. string.format(fmt, ...)) end

local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function desc(v)
    if v == nil then return "nil" end
    if type(v) ~= "userdata" then return type(v) .. ":" .. tostring(v) end
    local a = get(function() return v:Addr() end)
    local n = get(function() return v.name end)
    local c = get(function() return v:GetClass() end)
    return string.format("<%s '%s' %s>", tostring(a), tostring(n), tostring(c))
end

local function ser(v, d)
    d = d or 0
    if type(v) == "userdata" then return desc(v) end
    if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
    if d >= 2 then return "{..}" end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for i, k in ipairs(keys) do
        if i > 30 then parts[#parts + 1] = "..."; break end
        parts[#parts + 1] = tostring(k) .. "=" .. ser(v[k], d + 1)
    end
    return "{" .. table.concat(parts, ", ") .. "}"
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

local function propsLine(t, pat)
    local out = {}
    for k, v in pairs(t) do
        if not pat or k:upper():find(pat) then out[#out + 1] = k .. "=" .. v end
    end
    table.sort(out)
    return table.concat(out, "; ")
end

local function children(h) return get(function() return h:Children() end) or {} end
local function run(c) P("  Cmd '%s' ret='%s'", c, tostring(Cmd(c))) end

local function ask(title, msg, yes)
    coroutine.yield(); coroutine.yield()
    local r = MessageBox({ title = title, message = msg,
        commands = { { value = 1, name = yes }, { value = 0, name = "Skip" } } })
    return r and r.result == 1
end

-- ------------------------------------------------------------- H: hooks
local function partH()
    P("--- H: change hooks ---")
    local plugin = get(function() return componentHandle:Parent() end)
    P("  component %s parent %s", desc(componentHandle), desc(plugin))
    local pool = DataPool().Macros
    local maxNo = 0
    for _, m in ipairs(children(pool)) do
        local no = get(function() return m.no end) or 0
        if no > maxNo then maxNo = no end
    end
    local tmp = maxNo + 1
    if not ask("SDDiag 0.3 - hooks", string.format(
        "Hooks the Macros pool, Selection and Programmer, then:\n" ..
        "stores temporary Macro %d, renames it, deletes it,\n" ..
        "selects Group 1 and clears the selection. Run it?", tmp), "Run hook test") then
        P("  skipped"); return
    end
    local hits = { pool = {}, sel = {}, prog = {} }
    local ids = {}
    local function hook(key, target)
        local ok, id = pcall(function()
            return HookObjectChange(function(obj, ...)
                hits[key][#hits[key] + 1] = desc(obj) .. " " .. ser({ ... })
            end, target, plugin)
        end)
        P("  hook %s on %s: %s", key, desc(target), ok and ("id " .. tostring(id)) or ("ERR " .. tostring(id)))
        if ok then ids[#ids + 1] = id end
    end
    hook("pool", pool)
    hook("sel", get(Selection))
    hook("prog", get(Programmer))
    local function step(c)
        local b = { pool = #hits.pool, sel = #hits.sel, prog = #hits.prog }
        run(c)
        coroutine.yield(0.5)
        P("    calls: pool %d, selection %d, programmer %d", #hits.pool - b.pool, #hits.sel - b.sel,
            #hits.prog - b.prog)
        for _, k in ipairs({ "pool", "sel", "prog" }) do
            if #hits[k] > b[k] then P("      %s first: %s", k, hits[k][b[k] + 1]) end
        end
    end
    step(string.format('Store Macro %d "SDD_TMP" /nc', tmp))
    step(string.format('Label Macro %d "SDD_TMP2"', tmp))
    step(string.format('Delete Macro %d /nc', tmp))
    step("Group 1")
    step('Attribute "Dimmer" At 40')
    step("ClearAll")
    for _, id in ipairs(ids) do pcall(function() Unhook(id) end) end
    P("  unhooked %d", #ids)
end

-- ---------------------------------------------------------- R: readout
local ATTRS = { "Pan", "Tilt", "Dimmer", "Zoom" }

local function physOf(ui, attrIdx, pct)
    local cf = get(function() return GetChannelFunction(ui, attrIdx) end)
    if not cf then return nil end
    local s = snap(cf)
    local from, to = tonumber(s.PHYSICALFROM), tonumber(s.PHYSICALTO)
    if not (from and to and pct) then return nil end
    return from + (to - from) * pct / 100, from, to
end

local function readAttr(sfIdx, name)
    local ai = get(function() return GetAttributeIndex(name) end)
    if not ai then return "no attribute index" end
    local ui = get(function() return GetUIChannelIndex(sfIdx, ai) end)
    if not ui or ui < 0 then return "not on this fixture" end
    local pp = get(function() return GetProgPhaser(ui, false) end)
    local src, pct
    if type(pp) == "table" and type(pp[1]) == "table" and pp[1].absolute then
        src, pct = "prog", pp[1].absolute
    else
        local desc1 = get(function() return GetUIChannel(ui) end)
        local rt = desc1 and get(function() return GetRTChannel(desc1.rt_index) end)
        local v = rt and rt.info and rt.info.value_before_master
        if v then src, pct = "out", v / 16777215 * 100 end
    end
    if not pct then return "no value" end
    local phys, from, to = physOf(ui, ai, pct)
    return string.format("%s pct=%.3f phys=%s (range %s..%s)%s", src, pct,
        phys and string.format("%.2f", phys) or "?", tostring(from), tostring(to),
        (type(pp) == "table" and pp.abs_preset) and (" preset=" .. desc(pp.abs_preset)) or "")
end

local function findReadout()
    P("  searching READOUT props...")
    local roots = {
        { "CurrentUser()", get(CurrentUser) }, { "CurrentProfile()", get(CurrentProfile) },
        { "CurrentEnvironment()", get(CurrentEnvironment) }, { "ShowSettings()", get(ShowSettings) },
    }
    local found = 0
    local function scan(label, h, depth)
        if not h or depth > 2 or found > 20 then return end
        local line = propsLine(snap(h), "READOUT")
        if line ~= "" then found = found + 1; P("    %s %s: %s", label, desc(h), line) end
        for i, c in ipairs(children(h)) do
            if i > 60 then break end
            scan(label .. "." .. i, c, depth + 1)
        end
    end
    for _, r in ipairs(roots) do scan(r[1], r[2], 0) end
    P("  READOUT props found: %d", found)
end

local function partR()
    P("--- R: readout ---")
    findReadout()
    if not ask("SDDiag 0.3 - readout", "Sets up the programmer on Group 1 and LEAVES it:\n" ..
        "Pan 10 (first fixture 30), Tilt 20, Dimmer 50; Zoom untouched.\n" ..
        "Changes output on this station. Run it?", "Run readout test") then
        P("  skipped"); return
    end
    run("ClearAll")
    run("Group 1")
    run('Attribute "Pan" At Absolute Physical 10')
    run('Attribute "Tilt" At Absolute Physical 20')
    run('Attribute "Dimmer" At 50')
    local first = get(SelectionFirst)
    local sf = first and get(function() return GetSubfixture(first) end)
    local fid = sf and get(function() return sf.fid end)
    if fid then
        run("Fixture " .. fid)
        run('Attribute "Pan" At Absolute Physical 30')
        run("Group 1")
    end
    coroutine.yield(0.5)
    P("  selection %s, first fixture %s, selected attribute %s", tostring(get(SelectionCount)),
        tostring(fid), desc(get(GetSelectedAttribute)))
    local idx, n = get(SelectionFirst), 0
    while idx and n < 4 do
        n = n + 1
        for _, a in ipairs(ATTRS) do
            P("  fixture #%d (sf %s) %-7s %s", n, tostring(idx), a, readAttr(idx, a))
        end
        idx = get(function() return SelectionNext(idx) end)
    end
    P("  programmer left as is: look at the encoder bar now (Position page and Dimmer page)")
end

-- ----------------------------------------------------- W: window grid
local function partW()
    P("--- W: window grid (read only) ---")
    for i, d in ipairs(children(get(GetDisplayCollect))) do
        P("  display %d %s: %s", i, desc(d), propsLine(snap(d), "^[WHXY]$"))
        P("    grid-ish: %s", propsLine(snap(d), "GRID"))
        P("    rects: %s", propsLine(snap(d), "RECT"))
    end
    local sc = children(get(CurrentScreenConfig))[1]
    for i, content in ipairs(children(sc)) do
        if i > 2 then break end
        P("  %s mask %s req %sx%s", desc(content), tostring(snap(content).SCREENCONTENTMASK),
            tostring(snap(content).REQUESTEDW), tostring(snap(content).REQUESTEDH))
        for j, w in ipairs(children(content)) do
            if j > 12 then break end
            P("    win %d %s: %s", j, desc(w), propsLine(snap(w), "^[WHXY]$"))
            if i == 1 and j == 1 then P("    first window all: %s", propsLine(snap(w))) end
        end
    end
end

-- ------------------------------------------------------------ V: views
local function partV()
    P("--- V: views (read only) ---")
    local views = get(function() return CurrentProfile().Views end)
    local kids = children(views)
    P("  views: %d", #kids)
    if kids[1] then P("  first view all: %s", propsLine(snap(kids[1]))) end
    for j = 1, math.min(5, #kids) do
        local v = kids[j]
        P("  no=%s name='%s' APPEARANCE='%s' appearance=%s", tostring(get(function() return v.no end)),
            tostring(get(function() return v.name end)), tostring(snap(v).APPEARANCE),
            desc(get(function() return v.appearance end)))
    end
end

local function main()
    P("=== SDDiag 0.3, %s ===", tostring(get(Version)))
    partW()
    partV()
    partH()
    partR()
    P("=== done. Copy the SDD3 lines back; leave the programmer for Claude to look at. ===")
end

return main
