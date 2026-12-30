--[[
    DLuxPosSeqs.lua  v0.2.1
    grandMA3 plugin -- target 2.5.1 (onPC + console). Companion to DLux Positions.

    PURPOSE:
        One sequence per DLux Positions preset (10 Cal + 97 looks, pool order).
        Cue 1 = ONE recipe line: Selection = the template group, Values = the
        DP preset (cooked /Overwrite), so SeqTools Copy & Regroup can swap the
        group later. Prefer Cue Appearance = Yes.
        Two appearances per sequence from the state icons in
        media/images/DLuxPositions_Color (v0.2.1, transparent back):
            <icon>_Off.png  black circle  -> Sequence      (inactive)
            <icon>_On.png   white circle  -> Cue 1         (active)
        If a state PNG is missing: copy of the preset's icon appearance with a
        black / mid-grey background (v0.1 behaviour).
        Sequence n uses appearances app + 2(n-1) (Off) and app + 2(n-1) + 1 (On).
        Sequence names: "<preset name> <group name>" (e.g. "Left High TEST LX").

    COMMAND LINE (main's 2nd argument; "?" asks with an input box):
        Plugin "DLux PosSeqs" "group=TEST LX; seq=2501; app=2601"
        Plugin "DLux PosSeqs" "group=?; seq=?; app=?"
        Plugin "DLux PosSeqs" "icons"   re-point every existing DP_* appearance
                                        (preset icons + sequence _Off / _On) to the
                                        PNG of the same name in DLuxPositions_Color
    The programmer is cleared. Refuses if any needed sequence / appearance slot
    is already used.

    CONSOLE FACTS USED:
        DLux Cookbook (2.5.1.0): Store Sequence N Cue 1 /nc, part:Append
        ('StandardRecipe'), rec.selection / rec.values = handle, Assign
        Group/Preset At Sequence S Cue c Part p.l, Cook Sequence N Cue 1 /Overwrite.
        DLux Positions icons run (2026-12-15): Store Appearance, MediaFileName
        "CUSTOM/DLuxPositions/<file>", BackAlpha / Image* properties, Assign Appearance.
        SeqTools: Set Sequence N Property "PREFERCUEAPPEARANCE" "Yes".
    NOT YET CONFIRMED (watch the System Monitor):
        Copy Appearance A At B /nc, BackR/G/B, Assign Appearance At Sequence S Cue 1,
        cooking a recipe line whose values are a recipe preset with MAtricks.
--]]

local pluginName    = select(1, ...)
local componentName = select(2, ...)
local signalTable   = select(3, ...)
local myHandle      = select(4, ...)

local VERSION     = "0.2.1"
local POOL        = 2
local ICON_FOLDER = "DLuxPositions_Color"   -- v0.2.1: colour-coded set (new path forces a fresh import)
local APP_MAX     = 9999
local BACK_OFF    = { 0, 0, 0 }         -- sequence appearance (inactive)
local BACK_ON     = { 128, 128, 128 }   -- cue 1 appearance (active)

local function P(fmt, ...) Printf("%s", "DLuxPosSeqs: " .. (select("#", ...) > 0 and string.format(fmt, ...) or fmt)) end
local function E(fmt, ...) ErrPrintf("%s", "DLuxPosSeqs: " .. (select("#", ...) > 0 and string.format(fmt, ...) or fmt)) end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
local function trim(s) return s and tostring(s):match("^%s*(.-)%s*$") or "" end
local function get(h, k) local ok, v = pcall(function() return h[k] end); if ok then return v end; return nil end
local function kids(h) local ok, k = pcall(function() return h:Children() end); if ok and type(k) == "table" then return k end; return {} end
local function noOf(h) return h and tonumber(get(h, "no")) or nil end
local function byNo(pool, no) for _, k in ipairs(kids(pool)) do if noOf(k) == no then return k end end return nil end
local function q(s) return (tostring(s or ""):gsub('"', "'")) end
local function cmd(fmt, ...)
    local c = select("#", ...) > 0 and string.format(fmt, ...) or fmt
    local ok, r = pcall(Cmd, c)
    local s = ok and tostring(r) or ("LUAERR " .. tostring(r))
    if not s:lower():find("ok", 1, true) then P("  cmd> %s => %s", c:sub(1, 160), s) end
    return s
end
local function okCmd(s) return s:lower():find("ok", 1, true) ~= nil end

local function posPool()
    for _, k in ipairs(kids(get(DataPool(), "PresetPools"))) do if noOf(k) == POOL then return k end end
    return nil
end
local function seqPool() return get(DataPool(), "Sequences") end
local function groupPool() return get(DataPool(), "Groups") end
local function appPool() return get(ShowData(), "Appearances") end

-------------------------------------------------------------------------------
-- DLux Positions names + icons (same lists as DLuxPositions.lua v0.2.2)
-------------------------------------------------------------------------------
local CAL = {
    { "DP Cal Pan Far L", "DP_Cal_PanFarL" }, { "DP Cal Pan L", "DP_Cal_PanL" },
    { "DP Cal Pan Ctr", "DP_Cal_PanCtr" },    { "DP Cal Pan R", "DP_Cal_PanR" },
    { "DP Cal Pan Far R", "DP_Cal_PanFarR" }, { "DP Cal Tilt Low", "DP_Cal_TiltLow" },
    { "DP Cal Tilt Low-Mid", "DP_Cal_TiltLowMid" }, { "DP Cal Tilt Mid", "DP_Cal_TiltMid" },
    { "DP Cal Tilt Mid-High", "DP_Cal_TiltMidHigh" }, { "DP Cal Tilt High", "DP_Cal_TiltHigh" },
}
local LOOKS = {   -- key (icon), label, has widths
    { "Left", "Left" }, { "Right", "Right" }, { "Ctr", "Ctr" }, { "FarL", "Far Left" }, { "FarR", "Far Right" },
    { "Split", "Split" }, { "OddEvenSplit", "Odd/Even Split" }, { "FanOut", "Fan Out", true },
    { "FanIn", "Fan In" }, { "InvertFan", "Invert Fan" }, { "MirrorFan", "Mirror Fan", true },
    { "Scissor", "Scissor", true }, { "Cross", "Cross" }, { "Xs", "X's" }, { "InvXs", "Inverted X's" },
    { "RampLR", "Ramp L-R", true }, { "RampRL", "Ramp R-L", true }, { "V", "V", true }, { "A", "A", true },
    { "Zipper", "Zipper", true }, { "Sunburst", "Sunburst", true }, { "Chevron", "Chevron", true },
}
local function itemList()
    local out = {}
    for _, c in ipairs(CAL) do out[#out + 1] = { name = c[1], icon = c[2] } end
    for _, d in ipairs(LOOKS) do
        for _, lv in ipairs({ "High", "Mid", "Low" }) do
            if d[3] then
                for _, w in ipairs({ "Narrow", "Wide" }) do
                    out[#out + 1] = { name = d[2] .. " " .. lv .. " " .. w, icon = "DP_" .. d[1] .. "_" .. lv .. "_" .. w }
                end
            else
                out[#out + 1] = { name = d[2] .. " " .. lv, icon = "DP_" .. d[1] .. "_" .. lv }
            end
        end
    end
    out[#out + 1] = { name = "Home", icon = "DP_Home", home = true }
    return out
end

-- find each preset by name; DP block anchored on "DP Cal Pan Far L"
local function resolvePresets(items)
    local pool = posPool()
    if not pool then return nil, "Position pool not found" end
    local byName = {}
    for _, p in ipairs(kids(pool)) do
        local nm, no = get(p, "name"), noOf(p)
        if nm and no then byName[nm] = byName[nm] or {}; table.insert(byName[nm], p) end
    end
    local anchor = 0
    local a = byName["DP Cal Pan Far L"]
    if a then anchor = noOf(a[#a]) end    -- the last DP set if several
    local chevron
    for _, it in ipairs(items) do
        local cands = byName[it.name] or {}
        if it.home then
            -- only the DLux "Home": right after "Chevron Low Wide"
            for _, p in ipairs(cands) do if chevron and noOf(p) == chevron + 1 then it.preset = p end end
        else
            local best
            for _, p in ipairs(cands) do
                local no = noOf(p)
                if no >= anchor and (not best or no < noOf(best)) then best = p end
            end
            it.preset = best
            if #cands > 1 and best then P("  %d presets named '%s' -- using 2.%d", #cands, it.name, noOf(best)) end
            if it.name == "Chevron Low Wide" and best then chevron = noOf(best) end
        end
    end
    return pool
end

local function findGroup(spec)
    local gp = groupPool()
    local n = tonumber(spec)
    if n then return byNo(gp, n) end
    for _, g in ipairs(kids(gp)) do if get(g, "name") == spec then return g end end
    return nil
end

-------------------------------------------------------------------------------
-- UI bits
-------------------------------------------------------------------------------
local function confirm(title, msg, yes)
    coroutine.yield(); coroutine.yield()
    local ok, res = pcall(MessageBox, { title = title, message = msg,
        commands = { { value = 1, name = yes or "OK" }, { value = 0, name = "Cancel" } } })
    return ok and type(res) == "table" and res.result == 1
end
local function info(title, msg)
    coroutine.yield(); coroutine.yield()
    pcall(MessageBox, { title = title, message = msg, commands = { { value = 1, name = "OK" } } })
end

-------------------------------------------------------------------------------
-- One sequence
-------------------------------------------------------------------------------
local function iconFile(stem)
    local ok, p = pcall(GetPath, Enums.PathType.Library)
    if not ok or not p then return nil end
    local path = tostring(p):gsub("\\", "/") .. "/media/images/" .. ICON_FOLDER .. "/" .. stem .. ".png"
    local okO, f = pcall(io.open, path, "rb")
    if okO and f then f:close(); return true end
    return false
end

-- point an appearance at a state PNG, transparent back, untinted image
local function pointAt(slot, file)
    cmd('Set Appearance %d Property "MediaFileName" "CUSTOM/%s/%s.png"', slot, ICON_FOLDER, file)
    for _, kv in ipairs({ { "BackAlpha", 0 }, { "ImageR", 255 }, { "ImageG", 255 },
                          { "ImageB", 255 }, { "ImageAlpha", 255 } }) do
        cmd('Set Appearance %d Property "%s" %d', slot, kv[1], kv[2])
    end
end

-- appearance at slot: the state PNG (v0.2); else copy of the preset's appearance with a back colour
local function makeAppearance(slot, srcNo, stem, suffix, rgb)
    local name = stem .. "_" .. suffix
    if iconFile(name) then
        if not okCmd(cmd('Store Appearance %d "%s" /nc', slot, name)) or not byNo(appPool(), slot) then
            return false, "could not create appearance " .. slot
        end
        pointAt(slot, name)
        return true, "png"
    end
    P("  %s.png not found -- falling back to the preset icon + back colour", name)
    local made = false
    if srcNo then
        made = okCmd(cmd("Copy Appearance %d At %d /nc", srcNo, slot)) and byNo(appPool(), slot) ~= nil
    end
    if not made then
        if not okCmd(cmd('Store Appearance %d "%s" /nc', slot, name)) or not byNo(appPool(), slot) then
            return false, "could not create appearance " .. slot
        end
        if iconFile(stem) then
            cmd('Set Appearance %d Property "MediaFileName" "CUSTOM/%s/%s.png"', slot, ICON_FOLDER, stem)
            for _, kv in ipairs({ { "ImageR", 255 }, { "ImageG", 255 }, { "ImageB", 255 }, { "ImageAlpha", 255 } }) do
                cmd('Set Appearance %d Property "%s" %d', slot, kv[1], kv[2])
            end
        else
            P("  %s.png not found -- appearance %d is colour only", stem, slot)
        end
    end
    cmd('Label Appearance %d "%s"', slot, name)
    for _, kv in ipairs({ { "BackR", rgb[1] }, { "BackG", rgb[2] }, { "BackB", rgb[3] }, { "BackAlpha", 255 } }) do
        cmd('Set Appearance %d Property "%s" %d', slot, kv[1], kv[2])
    end
    return true, made and "copy" or "new"
end

local function cuePart0(sh)
    for _, c in ipairs(kids(sh)) do
        if noOf(c) == 1000 then
            for _, p in ipairs(kids(c)) do if (tonumber(get(p, "index")) or 0) == 0 then return c, p end end
            return c, nil
        end
    end
    return nil, nil
end

local function makeSequence(it, S, aOff, gh, gno, gname, st)
    local pno = noOf(it.preset)
    local seqName = it.name .. " " .. gname
    -- 1. cue 1 from the programmer (replaced by the cooked recipe below)
    cmd("ClearAll")
    cmd("Group %d", gno)
    cmd("At Preset %d.%d", POOL, pno)
    cmd("Store Sequence %d Cue 1 /nc", S)
    local sh = byNo(seqPool(), S)
    if not sh then
        -- programmer stayed empty: give it a value, the cook overwrites it
        cmd('Attribute "Pan" At Absolute Physical 0')
        cmd("Store Sequence %d Cue 1 /nc", S)
        sh = byNo(seqPool(), S)
    end
    cmd("ClearAll")
    if not sh then return false, "Store Sequence " .. S .. " Cue 1 failed" end
    cmd('Label Sequence %d "%s"', S, q(seqName))

    -- 2. recipe line: group + DP preset, cook /Overwrite
    local cue, part = cuePart0(sh)
    if not part then return false, "cue 1 part 0 not found" end
    local okA, rec = pcall(function() return part:Append("StandardRecipe") end)
    if not okA or not rec then return false, "could not add a recipe line (" .. tostring(rec) .. ")" end
    local addr = string.format("Sequence %d Cue 1 Part 0.%d", S, #kids(part))
    pcall(function() rec.selection = gh end)
    pcall(function() rec.values = it.preset end)
    if noOf(get(rec, "selection")) ~= gno then cmd("Assign Group %d At %s", gno, addr) end
    if noOf(get(rec, "values")) ~= pno then cmd("Assign Preset %d.%d At %s", POOL, pno, addr) end
    if noOf(get(rec, "selection")) ~= gno or noOf(get(rec, "values")) ~= pno then
        st.warn[#st.warn + 1] = string.format("Seq %d: recipe line reads back group %s / preset %s",
            S, tostring(noOf(get(rec, "selection"))), tostring(noOf(get(rec, "values"))))
    end
    local r = cmd("Cook Sequence %d Cue 1 /Overwrite", S)
    if not okCmd(r) then st.warn[#st.warn + 1] = string.format("Seq %d: cook -> %s", S, r) end

    -- 3. Prefer Cue Appearance
    cmd('Set Sequence %d Property "PREFERCUEAPPEARANCE" "Yes"', S)

    -- 4. appearances: Off -> sequence, On -> cue 1
    local src = get(it.preset, "appearance")
    local srcNo = src and noOf(src) or nil
    if not srcNo then st.noSrc = st.noSrc + 1 end
    local ok1, how1 = makeAppearance(aOff, srcNo, it.icon, "Off", BACK_OFF)
    local ok2, how2 = makeAppearance(aOff + 1, srcNo, it.icon, "On", BACK_ON)
    if ok1 then
        cmd("Assign Appearance %d At Sequence %d", aOff, S)
        if noOf(get(sh, "appearance")) ~= aOff then st.warn[#st.warn + 1] = string.format("Seq %d: sequence appearance not set", S) end
    else st.warn[#st.warn + 1] = string.format("Seq %d: %s", S, how1) end
    if ok2 then
        cmd("Assign Appearance %d At Sequence %d Cue 1", aOff + 1, S)
        cue, part = cuePart0(byNo(seqPool(), S))
        local got = noOf(get(cue, "appearance")) or noOf(get(part, "appearance"))
        if got ~= aOff + 1 then
            cmd("Assign Appearance %d At Sequence %d Cue 1 Part 0", aOff + 1, S)
            got = noOf(get(cue, "appearance")) or noOf(get(part, "appearance"))
            if got ~= aOff + 1 then st.warn[#st.warn + 1] = string.format("Seq %d: cue 1 appearance not set", S) end
        end
    else st.warn[#st.warn + 1] = string.format("Seq %d: %s", S, how2) end
    if how1 == "png" then st.png = st.png + 1 elseif how1 == "copy" then st.copied = st.copied + 1 end
    return true
end

-------------------------------------------------------------------------------
-- Entry point
-------------------------------------------------------------------------------
local function argVal(arg, key)
    local v = arg:match(key .. "%s*=%s*([^;|]+)")
    return v and trim(v) or nil
end
local function ask(title, default)
    coroutine.yield()
    local ok, v = pcall(TextInput, title, default or "")
    if not ok or v == nil then return nil end
    return trim(v)
end

-- icons mode: re-point every existing DP_* appearance (preset icons + _Off / _On) to its PNG
local function iconsOnly()
    local todo = {}
    for _, a in ipairs(kids(appPool())) do
        local nm, no = get(a, "name"), noOf(a)
        nm = nm and tostring(nm)
        if nm and no and nm:match("^DP_[%w_]+$") then
            todo[#todo + 1] = { no = no, name = tostring(nm) }
        end
    end
    if #todo == 0 then info("DLux PosSeqs", "No DP_* appearances found."); return end
    if not confirm("DLux PosSeqs", string.format(
        "Point %d DP_* appearance(s) at the icons in media/images/%s?\nBack colour becomes transparent. Old images stay in the Images pool.",
        #todo, ICON_FOLDER), "Update") then P("cancelled."); return end
    local done, missing = 0, 0
    for _, t in ipairs(todo) do
        if iconFile(t.name) then pointAt(t.no, t.name); done = done + 1
        else missing = missing + 1; E("  %s.png not found -- appearance %d left as it is", t.name, t.no) end
        coroutine.yield()
    end
    P("=== icons: %d appearance(s) updated, %d PNG(s) not found ===", done, missing)
    info("DLux PosSeqs", string.format("Icons: %d appearance(s) updated, %d PNG(s) not found.", done, missing))
end

local function main(displayHandle, argument)
    local arg = trim(type(argument) == "string" and argument or "")
    P("v%s started, argument '%s'", VERSION, arg)
    if arg:lower() == "icons" then return iconsOnly() end
    local gspec = argVal(arg, "group") or "?"
    local sspec = argVal(arg, "seq") or "?"
    local aspec = argVal(arg, "app") or "?"
    if gspec == "?" then gspec = ask("DLux PosSeqs: template group (name or number)", "") end
    if not gspec or gspec == "" then P("cancelled."); return end
    if sspec == "?" then sspec = ask("DLux PosSeqs: first sequence number", "") end
    if not sspec then P("cancelled."); return end
    if aspec == "?" then aspec = ask("DLux PosSeqs: first appearance number", "") end
    if not aspec then P("cancelled."); return end
    local seqStart, appStart = tonumber(sspec), tonumber(aspec)
    if not seqStart or seqStart < 1 or seqStart ~= math.floor(seqStart) then info("DLux PosSeqs", "First sequence must be a whole number (got '" .. sspec .. "')."); return end
    if not appStart or appStart < 1 or appStart ~= math.floor(appStart) then info("DLux PosSeqs", "First appearance must be a whole number (got '" .. aspec .. "')."); return end

    local gh = findGroup(gspec)
    if not gh then info("DLux PosSeqs", "Group '" .. gspec .. "' not found."); return end
    local gno, gname = noOf(gh), tostring(get(gh, "name") or gspec)

    local all = itemList()
    if not resolvePresets(all) then info("DLux PosSeqs", "Position pool not found."); return end
    local items, missing = {}, {}
    for _, it in ipairs(all) do if it.preset then items[#items + 1] = it else missing[#missing + 1] = it.name end end
    if #items == 0 then info("DLux PosSeqs", "No DLux Positions presets found in the Position pool."); return end
    for _, m in ipairs(missing) do E("  preset '%s' not found -- skipped", m) end

    local n = #items
    local seqEnd, appEnd = seqStart + n - 1, appStart + 2 * n - 1
    if appEnd > APP_MAX then info("DLux PosSeqs", string.format("Appearances %d - %d go past %d. Pick a lower first appearance.", appStart, appEnd, APP_MAX)); return end
    local clashS, clashA = {}, {}
    local usedS, usedA = {}, {}
    for _, h in ipairs(kids(seqPool())) do local no = noOf(h); if no then usedS[no] = true end end
    for _, h in ipairs(kids(appPool())) do local no = noOf(h); if no then usedA[no] = true end end
    for s = seqStart, seqEnd do if usedS[s] then clashS[#clashS + 1] = s end end
    for a = appStart, appEnd do if usedA[a] then clashA[#clashA + 1] = a end end
    if #clashS > 0 or #clashA > 0 then
        info("DLux PosSeqs", string.format(
            "Needed: Sequences %d - %d and Appearances %d - %d.\n%d sequence slot(s) in use%s, %d appearance slot(s) in use%s.\nNothing was created.",
            seqStart, seqEnd, appStart, appEnd,
            #clashS, #clashS > 0 and (" (first " .. clashS[1] .. ")") or "",
            #clashA, #clashA > 0 and (" (first " .. clashA[1] .. ")") or ""))
        return
    end
    if not confirm("DLux PosSeqs", string.format(
        "Create %d sequences (%d - %d), one per DLux Positions preset?\n\n" ..
        "Cue 1: recipe line Group %d '%s' + the preset (cooked).\nPrefer Cue Appearance on.\n" ..
        "Appearances %d - %d: _Off icon = sequence (inactive), _On icon = cue 1 (active).\n%s" ..
        "The programmer is cleared.",
        n, seqStart, seqEnd, gno, gname, appStart, appEnd,
        #missing > 0 and string.format("%d preset(s) not found (skipped, see System Monitor).\n", #missing) or ""), "Create") then
        P("cancelled -- nothing created."); return
    end

    local prog = StartProgress("DLux PosSeqs")
    pcall(SetProgressRange, prog, 0, n)
    local st = { warn = {}, made = 0, failed = 0, png = 0, copied = 0, noSrc = 0 }
    for i, it in ipairs(items) do
        local S, aOff = seqStart + i - 1, appStart + 2 * (i - 1)
        local ok, res, why = pcall(makeSequence, it, S, aOff, gh, gno, gname, st)
        if ok and res then st.made = st.made + 1
        else
            st.failed = st.failed + 1
            E("  Seq %d '%s': %s", S, it.name, tostring(ok and why or res))
            cmd("ClearAll")
        end
        pcall(SetProgress, prog, i)
        pcall(SetProgressText, prog, it.name)
        coroutine.yield()
    end
    pcall(StopProgress, prog)
    cmd("ClearAll")
    for _, w in ipairs(st.warn) do E("  %s", w) end
    P("=== done: %d sequence(s) %d - %d, %d failed, %d warning(s); state PNGs: %d, fallback copies: %d, presets without an icon: %d ===",
        st.made, seqStart, seqEnd, st.failed, #st.warn, st.png, st.copied, st.noSrc)
    info("DLux PosSeqs", string.format(
        "Done: %d sequence(s) in %d - %d%s.\nAppearances %d - %d.%s\n\nCheck a few looks on the executors (Split, Mirror Fan, Fan In, X's) against calling the preset on the group by hand.",
        st.made, seqStart, seqEnd, st.failed > 0 and string.format(", %d failed", st.failed) or "",
        appStart, appEnd,
        #st.warn > 0 and string.format("\n%d warning(s) -- see System Monitor.", #st.warn) or ""))
end

return main
