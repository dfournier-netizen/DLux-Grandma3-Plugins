--[[
    SDFeedback.lua  v0.3.5
    grandMA3 plugin -- target 2.5.1 (onPC + console)

    PURPOSE:
        Feeds live show data to Bitfocus Companion so Stream Deck keys show
        names, colours and states. Sends OSC to Companion's
        /custom-variable/<name>/value (one string argument) through a grandMA3
        OSC line. Variable contract: MA3_StreamDeck_MA3AgentPrompt_2026-12-14_220316.md

    RUN:
        Plugin "SDFeedback"            start (running it again restarts it)
        Plugin "SDFeedback" "stop"     stop, sends ma3_live 0
        Plugin "SDFeedback" "resync"   resend every variable
        Plugin "SDFeedback"."SDWindow" "<disp>,<place>,<x>,<y>,<w>,<h>,<type>,<ppt>"
                                       window key (component SDWindow)
        Plugin "SDFeedback"."SDEnc" "page+|page-|fg,<n>|readout"
                                       XL attributes page (component SDEnc)

    OSC LINE (auto-detected): the first In & Out > OSC line with an empty
        Prefix and Send Command = Yes. Send can be No.

    HOW IT WORKS (confirmed with SDDiag 0.1-0.4.1 on onPC 2.5.1.1):
        - background loop, 5 ticks a second (coroutine.yield)
        - sends only what changed, at most 20 messages per tick
        - pool change hooks (HookObjectChange) mark a list for a rebuild on
          add / delete; the 21 visible slots are re-read every tick
        - dial values copy the encoder bar: last selected fixture, programmer
          value else value after master (0.3.3: else cue / default), active channel function, readout
          Physical (2 decimals) or Percent (whole number)

    HISTORY:
        0.3.5  Encoder pages: ma3_enc_page / ma3_enc_pages now count only the
               pages MA offers for the selected fixtures (its own page selector),
               e.g. Color 2/2 = stored page 4. MA refuses the other stored pages
               and falls back to the first one (SDDiag 0.10), which trapped the
               page keys. SDEnc page+ / page- step through the same list.
        0.3.4  Values at exactly 100% no longer go blank: MA stores 100% as
               16777216, one above the channel's top value FFFFFF (SDDiag 0.8,
               linked colours activated by changing one of them).
        0.3.3  Dial values no longer go blank for fixtures in a universe that is
               not granted (MA gives no value after master there, SDDiag 0.8/0.9).
               Then: the value stored in the cue part controlling the channel,
               or the channel's default when nothing controls it.
        0.3.2  Codex fix for blank display sizes: recursive UiScreen lookup
               in feedback and SDWindow. Log grid changes, including no grids.
        0.3.1  Display sizes: ma3_scrN_w/h = the display's UiScreen COLUMNS x ROWS
               (half-cells, the Store ScreenContent unit, both axes), not the
               ScreenContent's REQUESTEDW/H (which went stale: 50x12 for a 50x24
               display). ma3_disps lists every display that has a grid. SDWindow
               measures the same way. SDEnc pages with "Select EncoderBank b.p".
        0.3.0  New component SDEnc (XL attributes page): page+ / page- / fg,<n>
               / readout. Main loop sends ma3_enccap, ma3_enc_fgnum, _fg, _pname,
               _page, _pages, ma3_enc_a1-5 / l1-5 / v1-5, ma3_readout, read
               from MA's encoder bar. Natural readout: each attribute in its own
               NATURALREADOUT (Percent, else physical). SDWindow warns about
               window types MA doesn't have.
        0.2.1  SDWindow: eighth placements len1-8 (4 x 2) and wid1-8 (2 x 4);
               fallback sizes use Companion's rounding (w = floor(W*(fx+fw)) - x).
        0.2.0  New component SDWindow (Companion window keys): clears every
               window touching the target region, then stores the new one.
               Sends ma3_wincap = 1. A call whose argument contains a comma is
               ignored by this main component.
        0.1.5  Rate (2.6): "Stopped" -> "STOP", "1 : <inf>" (fader top) -> "MAX",
               "1:1" -> "100%", "NN%" as is. New ma3_m_2_6_fader = Rate fader
               position 0-100 (1:1 = 50) for Companion's dial ("Master 2.6 At"
               takes the fader position). ma3_disps / ma3_ppools use "+" between
               numbers ("1+2"): commas split OSC arguments, so only "1" arrived.
        0.1.4  Rate: MA shows "1:1" at normal speed and a percentage (e.g.
               "75%") everywhere else (Dom) -> percentages pass through
               unchanged and silently; only "1:1" is converted ("100%").
        0.1.3  Rate master (2.6) sent as a percentage of normal speed: MA's
               "1:1" -> "100%", "2:1" -> "200%", "1:2" -> "50%". Text that is
               not a:b is sent as MA shows it (logged once).
        0.1.2  Fixed the "GetVar Wrong parameter #2" error every tick (preset
               list with no SD_LIST_PRE_<pool> set). Speed masters send "BPM"
               (MA returns "25 B"). Added 3.16. New paged master window for the
               SD+: SDC_OFF_MST offset -> ma3_cnt_mst, ma3_mst_s1..s4 (+_name,
               _id); Grand group 2.x then speed 3.x, "Reserved" skipped.
        0.1.1  Masters: value = the fader's own text (GetFaderText, the unit MA
               shows, e.g. BPM) instead of the fader %; new ma3_m_<g>_<n>_name
               (e.g. ma3_m_3_1_name = Color Speed). Logs each master's text once
               at start.
        0.1.0  First build.
--]]

local componentHandle = select(4, ...)

local PLUGIN_VERSION = "0.3.5"

local CFG = {
    tick       = 0.2,   -- seconds per loop
    maxSend    = 20,    -- OSC messages per tick (SDDiag: 21 at once arrived, ~100 did not)
    heartbeat  = 5,     -- seconds between ma3_live 1
    trickle    = 2,     -- seconds between re-sends of one cached variable (catches a restarted Companion); 0 = off
    rebuildGap = 1,     -- seconds: a dirty list is rebuilt at most this often
    rebuildSec = 60,    -- full list rebuild at least this often
    slowSec    = 5,     -- displays, preset pool list
    nameLen    = 24,
}

local _Printf, _ErrPrintf = Printf, ErrPrintf
local function P(fmt, ...) _Printf("%s", "SDFeedback: " .. string.format(fmt, ...)) end
local function E(fmt, ...) _ErrPrintf("%s", "SDFeedback: " .. string.format(fmt, ...)) end

-- ------------------------------------------------------------- helpers
local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end

local function gvar(name)
    if type(name) ~= "string" then return nil end
    return (GetVar(GlobalVars(), name))      -- parentheses: MA returns no value when unset
end

local function prop(h, name)
    return get(function() return h:Get(name, Enums.Roles.Display) end)
end

local function kids(h)
    return (h and get(function() return h:Children() end)) or {}
end

local function valid(h)
    if not h then return false end
    local ok, v = pcall(IsObjectValid, h)
    if ok then return v and true or false end
    return true
end

local function now()
    local t = get(Time)
    if type(t) == "number" then return t end
    return os.clock()
end

local function clean(s)
    s = tostring(s or "")
    s = s:gsub('[~|",\r\n]', "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    if #s > CFG.nameLen then s = s:sub(1, CFG.nameLen) end
    return s
end

local function colorOf(obj)
    local ap = get(function() return obj.appearance end)
    if not ap then return "" end
    local r = tonumber(get(function() return ap.BACKR end))
    local g = tonumber(get(function() return ap.BACKG end))
    local b = tonumber(get(function() return ap.BACKB end))
    local a = tonumber(get(function() return ap.BACKALPHA end))
    if not (r and g and b) or (a and a <= 0) then return "" end
    return string.format("#%02x%02x%02x", math.floor(r), math.floor(g), math.floor(b))
end

-- "1 Thru 10 + 30 + 41 Thru 44" -> function(n) -> bool ; nil / "" -> nil (no filter)
local function parseList(s)
    if s == nil then return nil end
    s = tostring(s):lower()
    if s:match("^%s*$") then return nil end
    local ranges = {}
    for part in s:gmatch("[^+]+") do
        local a, b = part:match("^%s*(%d+)%s*thru%s*(%d+)%s*$")
        if a then
            ranges[#ranges + 1] = { tonumber(a), tonumber(b) }
        else
            local n = part:match("^%s*(%d+)%s*$")
            if n then ranges[#ranges + 1] = { tonumber(n), tonumber(n) } end
        end
    end
    return function(n)
        for _, r in ipairs(ranges) do
            local lo, hi = math.min(r[1], r[2]), math.max(r[1], r[2])
            if n >= lo and n <= hi then return true end
        end
        return false
    end
end

local function cueText(cue)
    if not cue then return "" end
    local no = tonumber(get(function() return cue.no end))
    if not no or no <= 0 then return "" end
    return string.format("%g", no / 1000) .. " " .. clean(get(function() return cue.name end))
end

-- ------------------------------------------------------- OSC line + send
local function findLine()
    local base = get(function() return ShowData().OSCBase end)
    for i, l in ipairs(kids(base)) do
        local prefix = tostring(prop(l, "PREFIX") or "")
        local sc = tostring(prop(l, "SENDCOMMAND") or "")
        if prefix == "" and sc == "Yes" then
            return tonumber(get(function() return l.no end)) or i,
                   tostring(prop(l, "DESTINATIONIP")), tostring(prop(l, "PORT"))
        end
    end
    return nil
end

-- ------------------------------------------------------------- the loop
local function loop(token, line, pluginHandle)
    local cache, queue, order = {}, {}, {}
    local hooks = {}    -- this loop's hook ids (each loop removes its own)
    local sentTick = 0

    local function out(var, val)
        val = tostring(val or "")
        if cache[var] == val then
            if queue[var] ~= nil then queue[var] = nil end
            return
        end
        if queue[var] == nil then order[#order + 1] = var end
        queue[var] = val
    end
    local function force(var, val)
        cache[var] = nil
        out(var, val)
    end
    local function flush()
        sentTick = 0
        local rest = {}
        for _, var in ipairs(order) do
            local val = queue[var]
            if val ~= nil then
                if sentTick < CFG.maxSend then
                    Cmd(string.format('SendOSC %d "/custom-variable/%s/value,s,%s"', line, var, val))
                    cache[var] = val
                    queue[var] = nil
                    sentTick = sentTick + 1
                else
                    rest[#rest + 1] = var
                end
            end
        end
        order = rest
    end

    -- ---- lists
    local LISTS = {
        grp  = { off = "SDC_OFF_GRP",  filter = "SD_LIST_GRP",  pool = function() return DataPool().Groups end },
        seq  = { off = "SDC_OFF_SEQ",  filter = "SD_LIST_SEQ",  pool = function() return DataPool().Sequences end },
        mac  = { off = "SDC_OFF_MAC",  filter = "SD_LIST_MAC",  pool = function() return DataPool().Macros end },
        view = { off = "SDC_OFF_VIEW", filter = "SD_LIST_VIEW", pool = function() return CurrentProfile().Views end },
        pre  = { off = "SDC_OFF_PRE",  filter = nil,            pool = nil },   -- pool from SDC_PPOOL
    }
    local KEYS = { "grp", "pre", "seq", "mac", "view" }
    for _, k in ipairs(KEYS) do
        local L = LISTS[k]
        L.items, L.dirty, L.built, L.filterStr, L.poolNo = {}, true, -1, nil, nil
    end

    local function presetPool(no)
        for _, p in ipairs(kids(get(function() return DataPool().PresetPools end))) do
            if tonumber(get(function() return p.no end)) == no then return p end
        end
        return nil
    end

    local function hook(target, key)
        if not (target and pluginHandle) then return end
        local ok, id = pcall(function()
            return HookObjectChange(function() if LISTS[key] then LISTS[key].dirty = true end end,
                target, pluginHandle)
        end)
        if ok and id then hooks[#hooks + 1] = id end
    end

    local function poolOf(k)
        local L = LISTS[k]
        if k == "pre" then
            local no = tonumber(gvar("SDC_PPOOL")) or 1
            return presetPool(no), no
        end
        return get(L.pool), nil
    end

    local function rebuild(k)
        local L = LISTS[k]
        local pool, ppno = poolOf(k)
        local fstr = gvar(k == "pre" and ("SD_LIST_PRE_" .. tostring(ppno)) or L.filter)
        local f = parseList(fstr)
        local items = {}
        for _, o in ipairs(kids(pool)) do
            local no = tonumber(get(function() return o.no end))
            if no and (not f or f(no)) then items[#items + 1] = { no = no, h = o } end
        end
        table.sort(items, function(a, b) return a.no < b.no end)
        L.items, L.dirty, L.built = items, false, now()
        L.filterStr, L.poolNo, L.poolH = tostring(fstr or ""), ppno, pool
    end

    local function groupSelectedNo()
        local sel = get(Selection)
        if not sel or (tonumber(get(SelectionCount)) or 0) == 0 then return nil end
        local s = tostring(prop(sel, "LASTSELECTEDGROUP") or "")
        return tonumber(s:match("Group%s+(%d+)"))
    end

    local function slotText(k, o, no, selGroup)
        local state = "0"
        if k == "seq" then
            state = get(function() return o:IsRunningPlayback() end) and "1" or "0"
        elseif k == "grp" then
            state = (selGroup == no) and "1" or "0"
        end
        return string.format("%d~%s~%s~%s", no, clean(get(function() return o.name end)), colorOf(o), state)
    end

    local function doLists(t)
        local selGroup = groupSelectedNo()
        for _, k in ipairs(KEYS) do
            local L = LISTS[k]
            local pool, ppno = poolOf(k)
            local fstr = gvar(k == "pre" and ("SD_LIST_PRE_" .. tostring(ppno)) or L.filter)
            if (L.dirty and t - L.built >= CFG.rebuildGap) or tostring(fstr or "") ~= L.filterStr
               or ppno ~= L.poolNo or pool ~= L.poolH or t - L.built > CFG.rebuildSec then
                rebuild(k)
            end
            out("ma3_cnt_" .. k, #L.items)
            local off = math.max(0, math.floor(tonumber(gvar(L.off)) or 0))
            for s = 1, 21 do
                local it = L.items[off + s]
                local txt = ""
                if it then
                    if valid(it.h) then
                        txt = slotText(k, it.h, it.no, selGroup)
                    else
                        L.dirty = true
                    end
                end
                out(string.format("ma3_%s_s%02d", k, s), txt)
            end
        end
    end

    -- ---- executors on the selected page
    local function doExecutors()
        local page = get(CurrentExecPage)
        out("ma3_page", page and get(function() return page.no end) or "")
        local byNo = {}
        for _, ex in ipairs(kids(page)) do
            local no = tonumber(get(function() return ex.no end))
            local obj = get(function() return ex.Object end)
            if no and obj then byNo[no] = obj end           -- proxies (covered slots) have no Object
        end
        for row = 1, 4 do
            for col = 1, 14 do
                local no = row * 100 + col
                local obj = byNo[no]
                local txt = ""
                if obj then
                    local run = get(function() return obj:IsRunningPlayback() end)
                    txt = string.format("%s~%s~%s", clean(get(function() return obj.name end)), colorOf(obj),
                        run and "1" or "0")
                end
                out("ma3_ex_" .. no, txt)
            end
        end
    end

    -- ---- selected sequence and cues
    local function doSequence()
        local seq = get(SelectedSequence)
        if not seq then
            out("ma3_selseq", ""); out("ma3_cue_cur", ""); out("ma3_cue_next", "")
            return
        end
        out("ma3_selseq", string.format("%s~%s", tostring(get(function() return seq.no end) or ""),
            clean(get(function() return seq.name end))))
        local cur = get(function() return seq:CurrentChild() end)
        local curNo = cur and tonumber(get(function() return cur.no end)) or nil
        out("ma3_cue_cur", cueText(cur))
        local nextCue
        for _, c in ipairs(kids(seq)) do
            local no = tonumber(get(function() return c.no end))
            if no and no > 0 and (not curNo or curNo <= 0 or no > curNo) then
                if not nextCue or no < (tonumber(get(function() return nextCue.no end)) or 0) then nextCue = c end
            end
        end
        out("ma3_cue_next", cueText(nextCue))
    end

    -- ---- masters
    local MASTERS = { { 2, 1 }, { 2, 6 } }
    for i = 1, 16 do MASTERS[#MASTERS + 1] = { 3, i } end
    local MST_SLOTS = 4                               -- SD+ dials per page
    local rateWarned = {}
    -- Rate text (SDDiag 0.5.1 sweep): fader 0 "Stopped", "NN%", fader 50 "1:1", fader 100 "1 : <inf>"
    local function rateToPct(txt)
        if txt:match("^%-?%d+%.?%d*%s*%%$") then return txt end   -- MA already shows % off 1:1
        if txt:match("^1%s*:%s*1$") then return "100%" end
        if txt:find(":", 1, true) then return "MAX" end            -- "1 : <inf>" at the top
        if txt:lower():find("stop", 1, true) then return "STOP" end
        if not rateWarned[txt] then rateWarned[txt] = true; P("rate master text '%s' unknown, sent as-is", txt) end
        return txt
    end
    local function masterValue(m, g, i)
        if not m then return "" end
        local txt = get(function() return m:GetFaderText({}) end)
        if txt ~= nil and tostring(txt):match("%S") then
            txt = clean((tostring(txt):gsub("^%s+", ""):gsub("%s+$", "")))
            if g == 3 then txt = txt:gsub(" B$", " BPM") end   -- MA returns "25 B"
            if g == 2 and i == 6 then txt = rateToPct(txt) end
            return txt
        end
        local v = tonumber(get(function() return m:GetFader({}) end))     -- fallback: fader %
        return v and string.format("%.0f", v) or ""
    end
    local function doMasters()
        local groups = kids(get(MasterPool))
        for _, gm in ipairs(MASTERS) do
            local m = kids(groups[gm[1]])[gm[2]]
            local key = string.format("ma3_m_%d_%d", gm[1], gm[2])
            out(key, masterValue(m, gm[1], gm[2]))
            if gm[1] == 2 and gm[2] == 6 then                    -- Rate: fader position for the dial
                local f = tonumber(m and get(function() return m:GetFader({}) end))
                out(key .. "_fader", f and string.format("%.1f", f) or "")
            end
            out(key .. "_name", m and clean(get(function() return m.name end)) or "")
        end
        -- paged window: Grand group 2.x then speed 3.x ("Reserved" skipped)
        local list = {}
        for _, g in ipairs({ 2, 3 }) do
            for i, m in ipairs(kids(groups[g])) do
                local nm = clean(get(function() return m.name end))
                if nm ~= "Reserved" then list[#list + 1] = { g = g, i = i, m = m, name = nm } end
            end
        end
        out("ma3_cnt_mst", #list)
        local off = math.max(0, math.floor(tonumber(gvar("SDC_OFF_MST")) or 0))
        for s = 1, MST_SLOTS do
            local e = list[off + s]
            out("ma3_mst_s" .. s, e and masterValue(e.m, e.g, e.i) or "")
            out("ma3_mst_s" .. s .. "_name", e and e.name or "")
            out("ma3_mst_s" .. s .. "_id", e and (e.g .. "." .. e.i) or "")
        end
    end
    local function logMasters()
        local groups = kids(get(MasterPool))
        for _, gm in ipairs(MASTERS) do
            local m = kids(groups[gm[1]])[gm[2]]
            if m then
                local okT, txt = pcall(function() return m:GetFaderText({}) end)
                P("master %d.%d '%s': GetFaderText=%s fader=%s", gm[1], gm[2], tostring(get(function() return m.name end)),
                    okT and ("'" .. tostring(txt) .. "'") or ("ERR " .. tostring(txt)),
                    tostring(get(function() return m:GetFader({}) end)))
            end
        end
    end

    -- ---- slow things: displays, preset pools
    -- window grid of display n = its UiScreen COLUMNS x ROWS: half-cells, the unit of
    -- Store ScreenContent x/y/w/h (SDDiag 0.7: 50x24 and 64x40, = window extents)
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

    local lastGrids
    local function doSlow()
        local disps = kids(get(GetDisplayCollect))
        local list, size, report = {}, {}, {}
        for i, d in ipairs(disps) do
            local w, h = displayGrid(d)
            if w and h then
                list[#list + 1] = tostring(i)
                size[i] = { w, h }
                report[#report + 1] = string.format("%d=%dx%d", i, w, h)
            end
        end
        local grids = table.concat(report, " ")
        if grids ~= lastGrids then
            P("display grids (half-cells): %s", grids ~= "" and grids or "none found")
            lastGrids = grids
        end
        out("ma3_disps", table.concat(list, "+"))      -- "+": commas split OSC args
        out("ma3_wincap", "1")                         -- SDWindow component is in this plugin
        for n = 1, 4 do
            out("ma3_scr" .. n .. "_w", size[n] and tostring(size[n][1]) or "")
            out("ma3_scr" .. n .. "_h", size[n] and tostring(size[n][2]) or "")
        end
        local pools, sel = {}, tonumber(gvar("SDC_PPOOL")) or 1
        local selName = ""
        for _, p in ipairs(kids(get(function() return DataPool().PresetPools end))) do
            local no = tonumber(get(function() return p.no end))
            if no and #kids(p) > 0 then pools[#pools + 1] = tostring(no) end
            if no == sel then selName = clean(get(function() return p.name end)) end
        end
        out("ma3_ppools", table.concat(pools, "+"))
        out("ma3_ppool_name", selName)
    end

    -- ---- dial values (copy of the encoder bar)
    local function hex(s) return tonumber((tostring(s or ""):gsub("%s", "")), 16) end

    local function lastSelected()
        local idx, last, n = get(SelectionFirst), nil, 0
        while idx and n < 20000 do
            last, n = idx, n + 1
            idx = get(function() return SelectionNext(idx) end)
        end
        return last
    end

    local NAT                                        -- attribute name -> NATURALREADOUT
    local function natural(name)
        if not NAT then
            NAT = {}
            local ad = get(function() return ShowData().LivePatch.AttributeDefinitions.Attributes end)
            for _, at in ipairs(kids(ad)) do
                local n = get(function() return at.name end)
                if n then NAT[n] = tostring(prop(at, "NATURALREADOUT") or "") end
            end
        end
        return NAT[name]
    end

    -- Universe not granted: rt.info has no value_after_master (SDDiag 0.9).
    -- Use the controlling cue part's stored value, else the channel default.
    -- (During a fade this is the cue's end value, not the moving output.)
    local CUE = { t = -1e9, parts = {} }             -- cue part data, re-read once a second
    local function storedValue(rt, ui)
        local part = rt.info and rt.info.cue_part
        if part == nil then return tonumber(rt.dmx_default) end
        local t = now()
        if t - CUE.t >= 1 then CUE = { t = t, parts = {} } end
        local key = get(function() return part:ToAddr() end) or tostring(part)
        local data = CUE.parts[key]
        if data == nil then
            data = get(function() return GetPresetData(part, false, false) end) or false
            CUE.parts[key] = data
        end
        local e = type(data) == "table" and data[ui]
        return type(e) == "table" and type(e[1]) == "table" and tonumber(e[1].absolute_value) or nil
    end

    local function readout(sfIdx, name, mode)
        if mode == "Natural" then mode = (natural(name) == "Percent") and "Percent" or "Physical" end
        local ai = get(function() return GetAttributeIndex(name) end)
        if not ai then return "" end
        local ui = get(function() return GetUIChannelIndex(sfIdx, ai) end)
        if not ui or ui < 0 then return "" end
        local v
        local pp = get(function() return GetProgPhaser(ui, false) end)
        if type(pp) == "table" and type(pp[1]) == "table" and pp[1].absolute_value then
            v = tonumber(pp[1].absolute_value)
        end
        local uic = get(function() return GetUIChannel(ui) end) or {}
        if not v then
            local rt = uic.rt_index and get(function() return GetRTChannel(uic.rt_index) end)
            v = rt and rt.info and tonumber(rt.info.value_after_master)
            if rt and not v then v = storedValue(rt, ui) end
        end
        if not v then return "" end
        if v == 0x1000000 then v = 0xFFFFFF end          -- 100% is stored one above FFFFFF
        for _, cf in ipairs(kids(uic.logical_channel)) do
            local df, dt = hex(prop(cf, "DMXFROM")), hex(prop(cf, "DMXTO"))
            if df and dt and v >= df and v <= dt then
                local f = (dt > df) and (v - df) / (dt - df) or 0
                local pf, pt = tonumber(prop(cf, "PHYSICALFROM")), tonumber(prop(cf, "PHYSICALTO"))
                if mode == "Percent" then
                    local p = f * 100
                    if pf and pt and pf > pt then p = 100 - p end
                    return string.format("%.0f", p)
                end
                if pf and pt then
                    local x = pf + (pt - pf) * f
                    if math.abs(x) < 0.005 then x = 0 end      -- no "-0.00"
                    return string.format("%.2f", x)
                end
                return string.format("%.0f", f * 100)
            end
        end
        return ""
    end

    local function doDials()
        local attrs = {}
        local s = gvar("SDC_ATTR")
        if s then for a in tostring(s):gmatch("[^,]+") do attrs[#attrs + 1] = a:gsub("^%s+", ""):gsub("%s+$", "") end end
        local sf = (#attrs > 0) and lastSelected() or nil
        local mode = tostring(prop(get(CurrentProfile), "VALUEREADOUT") or "Physical")
        for i = 1, 4 do
            out("ma3_av" .. i, (sf and attrs[i]) and readout(sf, attrs[i], mode) or "")
        end
    end

    -- ---- XL attributes page: copy of MA's encoder bar (SDEnc drives it)
    local function findNamed(root, name, depth)
        if not root or depth > 14 then return nil end
        for _, c in ipairs(kids(root)) do
            if tostring(get(function() return c.name end)) == name then return c end
            local r = findNamed(c, name, depth + 1)
            if r then return r end
        end
    end
    local EUI = { t = -1e9 }
    local function encUI(t)
        if t - EUI.t < 2 and EUI.bar and valid(EUI.bar) and valid(EUI.ps)
           and tostring(prop(EUI.bs, "SELECTEDITEMVALUEI64")) == EUI.bank then return EUI end
        EUI = { t = t }
        for _, d in ipairs(kids(get(GetDisplayCollect))) do
            local grid = findNamed(d, "EncoderBarGrid", 1)
            local bar = grid and findNamed(grid, "EncoderBar", 1)
            if bar then
                EUI.bar, EUI.bs, EUI.ps = bar, findNamed(grid, "EncoderBankSelector", 1), findNamed(bar, "PageSelector", 1)
                EUI.bank = tostring(prop(EUI.bs, "SELECTEDITEMVALUEI64"))   -- new bank: look the page selector up again
                EUI.places = {}
                for n = 1, 5 do EUI.places[n] = findNamed(bar, "EncoderPlace" .. n, 1) end
                break
            end
        end
        return EUI
    end
    -- position of stored page p (0-based) among the pages MA offers, and their count
    local function pagePos(ps, p)
        local n = tonumber(get(function() return ps:GetListItemsCount() end)) or 0
        for i = 1, n do
            if tonumber(get(function() return ps:GetListItemValueI64(i) end)) == p then return i, n end
        end
    end
    local function ring1(place)                    -- first ring: PresetEncoderControl + its label
        for _, g in ipairs(kids(place)) do
            local pec, bf
            for _, c in ipairs(kids(g)) do
                local cls = get(function() return c:GetClass() end)
                if cls == "PresetEncoderControl" and not pec then pec = c end
                if cls == "BandFader" and not bf then bf = c end
            end
            if pec then return pec, bf end
        end
    end
    local function doEnc(t)
        local u = encUI(t)
        out("ma3_enccap", u.bar and "1" or "0")
        local pr = get(CurrentProfile)
        local mode = tostring(prop(pr, "VALUEREADOUT") or "")
        out("ma3_readout", mode)
        if not u.bar then return end
        local b, p = tonumber(prop(u.bs, "SELECTEDITEMVALUEI64")), tonumber(prop(u.ps, "SELECTEDITEMVALUEI64"))
        local bank = b and kids(kids(get(function() return pr.EncoderBarPool end))[1])[b + 1]
        local page = p and kids(bank)[p + 1]
        out("ma3_enc_fgnum", b and tostring(b + 1) or "")
        out("ma3_enc_fg", bank and clean(get(function() return bank.name end)) or "")
        out("ma3_enc_pname", page and clean(get(function() return page.name end)) or "")
        local pos, cnt = pagePos(u.ps, p)
        if not pos then pos, cnt = p and p + 1, bank and #kids(bank) end     -- list not readable: stored numbers
        out("ma3_enc_page", pos and tostring(pos) or "")
        out("ma3_enc_pages", cnt and tostring(cnt) or "")
        local sf
        for n = 1, 5 do
            local pec, bf = ring1(u.places and u.places[n])
            local target = tostring(prop(pec, "TARGET") or "")
            local name = target:match("^Attribute%s+%d+%s+'(.-)'$")
            local label = (target ~= "" and target ~= "nil") and clean(prop(bf, "TEXT") or "") or ""
            local v = ""
            if name then
                sf = sf or lastSelected()
                v = sf and readout(sf, name, mode) or ""
            end
            out("ma3_enc_a" .. n, name or "")
            out("ma3_enc_l" .. n, label)
            out("ma3_enc_v" .. n, v)
        end
    end

    -- ---- hooks
    hook(get(function() return DataPool().Groups end), "grp")
    hook(get(function() return DataPool().Sequences end), "seq")
    hook(get(function() return DataPool().Macros end), "mac")
    hook(get(function() return CurrentProfile().Views end), "view")
    for _, p in ipairs(kids(get(function() return DataPool().PresetPools end))) do hook(p, "pre") end

    -- ---- run
    logMasters()
    local t0 = now()
    local lastBeat, lastSlow, lastTrickle, trickleIdx = -1e9, -1e9, t0, 0
    force("ma3_live", "1")
    while tostring(gvar("SDF_TOKEN")) == token do
        local t = now()
        if tostring(gvar("SDF_RESYNC") or "0") ~= "0" then
            SetVar(GlobalVars(), "SDF_RESYNC", "0")
            cache = {}
            P("resync: resending everything")
        end
        local ok, err = pcall(function()
            doLists(t)
            doExecutors()
            doSequence()
            doMasters()
            doDials()
            doEnc(t)
            if t - lastSlow >= CFG.slowSec then doSlow(); lastSlow = t end
        end)
        if not ok then E("tick error: %s", tostring(err)) end
        if t - lastBeat >= CFG.heartbeat then force("ma3_live", "1"); lastBeat = t end
        if CFG.trickle > 0 and t - lastTrickle >= CFG.trickle and #order == 0 then
            local names = {}
            for k in pairs(cache) do names[#names + 1] = k end
            table.sort(names)
            if #names > 0 then
                trickleIdx = trickleIdx % #names + 1
                force(names[trickleIdx], cache[names[trickleIdx]])
            end
            lastTrickle = t
        end
        flush()
        coroutine.yield(CFG.tick)
    end
    -- stopped or restarted
    for _, id in ipairs(hooks) do pcall(function() Unhook(id) end) end
    if tostring(gvar("SDF_TOKEN")) == "0" then
        Cmd(string.format('SendOSC %d "/custom-variable/ma3_live/value,s,0"', line))
        P("stopped")
    end
end

-- ------------------------------------------------------------------- main
local function main(display, argument)
    local arg = tostring(argument or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if arg:find(",", 1, true) then return end     -- a window / fg call is SDWindow's / SDEnc's job
    if arg == "page+" or arg == "page-" or arg == "readout" then return end   -- SDEnc's job
    local line, ip, port = findLine()
    if arg == "stop" then
        SetVar(GlobalVars(), "SDF_TOKEN", "0")
        if line then Cmd(string.format('SendOSC %d "/custom-variable/ma3_live/value,s,0"', line)) end
        P("stop requested")
        return
    end
    if arg == "resync" then
        SetVar(GlobalVars(), "SDF_RESYNC", "1")
        P("resync requested")
        return
    end
    if not line then
        E("no OSC line with an empty Prefix and Send Command = Yes. Set one up in In & Out > OSC.")
        return
    end
    local pluginHandle = get(function() return componentHandle:Parent() end)
    local token = string.format("t%d_%d", math.floor(now() * 1000) % 100000000, math.random(1000, 9999))
    SetVar(GlobalVars(), "SDF_TOKEN", token)
    SetVar(GlobalVars(), "SDF_RESYNC", "0")
    P("v%s started: OSC line %s -> %s:%s", PLUGIN_VERSION, tostring(line), ip, port)
    loop(token, line, pluginHandle)
end

return main
