# SDFeedback 0.1.2

Feeds live grandMA3 data to Bitfocus Companion so Stream Deck keys show names, colours, states, cues, masters and encoder values. grandMA3 2.5.1, onPC and console. **Not yet tested as a whole plugin.** Every MA call it uses was confirmed with SDDiag 0.1–0.4.1 on onPC 2.5.1.1 (Dom's show, 2026-12-14/15).

Spec: `AV Tools and plugins\MA3 StreamDeck\MA3_StreamDeck_MA3AgentPrompt_2026-12-14_220316.md` (Companion config `..._220316.companionconfig`).

## Contract changes (tell the Companion agent)

1. **Masters (0.1.1): `ma3_m_2_1`, `ma3_m_2_6` and `ma3_m_3_1`–`3_15` send the master's own display text** from `GetFaderText` (MA 2.5 Object API), so the value is in MA's unit (BPM for speed masters) instead of the fader %. The exact text format (unit suffix or not) is logged at start (`SDFeedback: master 3.1 'Color Speed': GetFaderText='...'`) and is UNVERIFIED until that log is checked. If it returns nothing, the fader % is sent.
1a. **(0.1.2) Speed masters send `BPM`:** MA returns `25 B` (= 25 BPM); the plugin sends `25 BPM`. Grand master and Rate are sent exactly as MA returns them (`100%`, `1:1`). Speed master 3.16 added (`ma3_m_3_16`, `ma3_m_3_16_name`).
1b. **(0.1.2) New paged master window for the SD+ dials.** The list holds the Grand group (2.1–2.15) then all speed masters (3.1–3.16); masters named `Reserved` are skipped. Companion sets global var `SDC_OFF_MST` (offset, step 4, like the list pages). The plugin sends:
    - `ma3_cnt_mst`: number of masters in the list
    - `ma3_mst_s1`..`ma3_mst_s4`: value as MA shows it (e.g. `25 BPM`, `100%`, `1:1`)
    - `ma3_mst_s1_name`..`s4_name`: master name
    - `ma3_mst_s1_id`..`s4_id`: master number, e.g. `3.1`, for Companion's commands to that master
    Empty slots past the end are sent as `""`.
2. **New: `ma3_m_<g>_<n>_name`** = the master's name, e.g. `ma3_m_3_1_name` = `Color Speed`, `ma3_m_2_6_name` = `Rate`. The Companion config needs these 17 variables (`ma3_m_2_1_name`, `ma3_m_2_6_name`, `ma3_m_3_1_name` ... `ma3_m_3_15_name`).
3. **Group state `1` = the group is MA's last selected group** (`Selection().LASTSELECTEDGROUP`) and something is selected. MA doesn't expose "every fixture of this group is selected", so if you add or remove fixtures afterwards the key stays lit.
4. **Presets, macros and views always send state `0`.** No cheap "active" flag exists in 2.5.1 (a preset showed no property change when called).
5. **Executors:** state `1` = the assigned object is a running sequence. Other objects send `0`. A slot covered by a wider executor is empty. The name is the object's name.
6. **New optional input `SDF_RESYNC`.** `SetGlobalVar "SDF_RESYNC" 1` resends everything. Suggestion: a Companion startup trigger that sends it, because a restarted Companion loses all values. Until then the plugin re-sends one cached variable every 2 s, which refills everything in about 7 minutes.
7. **`ma3_av1`–`ma3_av4` send only the number**, not the channel set name shown under it (Dom).

Everything else follows the contract as written, including empty strings for empty slots (confirmed to arrive) and `#rrggbb` colours (`#` and `~` arrive intact).

## Setup

### MA OSC lines (In & Out > OSC)
Turn on **Enable Output** and **Enable Input**.

| Line | Purpose | Destination | Port | Prefix | Send | Send Command | Receive | Receive Command |
|---|---|---|---|---|---|---|---|---|
| A | MA → Companion (this plugin) | Companion's IP (127.0.0.1 if same PC) | Companion OSC listener (12321) | **empty** | No | **Yes** | No | No |
| B | Companion → MA | – | the port Companion's `ma3` connection targets (8002 on Dom's PC) | `gma3` | No | No | Yes | **Yes** |

- SDFeedback **auto-picks the first line with an empty Prefix and Send Command = Yes** and logs it: `SDFeedback: v0.1.0 started: OSC line 1 -> 127.0.0.1:12321`.
- SendOSC fails ("Illegal property") unless Send Command = Yes. Send = Yes only adds MA's own playback messages.
- onPC binds OSC to the interface chosen in In & Out > OSC. On Dom's PC that's the Loopback Pseudo-Interface, so Companion's `ma3` connection targets **127.0.0.1**.

### Companion
- Settings > Protocols: **OSC Listener on, port 12321.** A full config import turns it off again, so check it after every import.
- `ma3` connection (Generic OSC): target = MA's IP, port = line B's port. **Listen for Feedback off** (otherwise it fights the OSC Listener for 12321).

### onPC and Companion on the same PC
MA opens line A's port (12321) on the PC even with Receive = No. Whoever opens it first keeps it, so **Companion must be running before MA opens line A.** If Companion's Log shows `Service/OscListener: Port 12321 already in use`:
1. In MA, turn off Enable Output and Enable Input.
2. In Companion, toggle the OSC Listener off and on (check the Log).
3. In MA, turn Enable Output and Enable Input back on. MA's sends still reach Companion.

### Console with Companion on a sidecar
Line A's destination is the sidecar's IP; Companion's `ma3` connection targets the console's IP. There's no port clash.

## Start / stop

Import `SDFeedback_Embedded_<newest>.xml` into the Plugins pool, and the macros from `Macros\` into free macro slots. Plugins live in the show, so import once per show.

| Macro | Command | |
|---|---|---|
| SD Start | `Plugin "SDFeedback"` | Run after loading the show. Running it again restarts it. |
| SD Stop | `Plugin "SDFeedback" "stop"` | Stops the loop and sends `ma3_live 0`. |
| SD Resync | `Plugin "SDFeedback" "resync"` | Resends every variable (e.g. after restarting Companion). |

Auto-start on show load wasn't built (Dom chose a macro).

### Filters (example macros)
`SD_LIST_GRP`, `SD_LIST_SEQ`, `SD_LIST_MAC`, `SD_LIST_VIEW`, `SD_LIST_PRE_<pool>` take an MA-style list (`1 Thru 10 + 30 + 41 Thru 44`). Set to `""` to list everything. Only existing objects are listed, in number order. Example macros:
- SD Groups 1-10 + 30 / SD Groups All
- SD Seq 1-50 / SD Seq All
- SD Macros 1-20 / SD Macros All
- SD Views 1-10 / SD Views All
- SD Color Presets 1-32 / SD Color Presets All

Copy them and change the numbers per show.

## How it works
- **Loop:** a background loop (`coroutine.yield(0.2)`), 5 ticks a second. It stops when the `SDF_TOKEN` global var changes (stop or restart).
- **Sending:** only changed values, at most **20 OSC messages per tick**. In SDDiag, 21 at once and 56 in batches of 10 all arrived, but about 100 at once lost everything after roughly 20. A full refresh (about 200 variables) takes about 2 s. Every SendOSC shows in the command line history and System Monitor, so the send count is kept low.
- **Lists:** `HookObjectChange` on the Groups, Sequences, Macros, each preset pool and the Views pool marks a list for rebuild on add or delete (renames don't fire the hook). Rebuilds happen at most once a second, plus a safety rebuild every 60 s. A full walk of 3,407 sequences takes about 47 ms. The 21 visible slots are re-read every tick, so renames and recolours show at once.
- **Dial values (`ma3_avN`)** copy the encoder bar, as checked by eye against the bar:
  1. Uses the **last** fixture in the selection.
  2. Takes the programmer value (`GetProgPhaser(ui,false)[1].absolute_value`), else the value after master (`GetRTChannel(...).info.value_after_master`).
  3. Finds the channel function whose DMX range holds the value.
  4. In **Physical** readout: `PHYSICALFROM + (PHYSICALTO − PHYSICALFROM) × f`, 2 decimals. In **Percent**: `f × 100`, reversed when PHYSICALFROM > PHYSICALTO, whole number. The readout comes from `CurrentProfile().VALUEREADOUT`.
- **Colours:** the appearance `BACKR/G/B`. Alpha 0 (image-style appearances) counts as no colour.
- **Displays:** `ma3_disps` = displays present. `ma3_scrN_w/h` = 2 × `REQUESTEDW/H` of ScreenContent *n* (ScreenContent n = display n, confirmed by Dom). These are window units (half grid cells, which Store ScreenContent uses). **Y counts from the top.**

## APIs used (all confirmed on onPC 2.5.1.1 by SDDiag unless marked)
| API | Used for | Confirmed in |
|---|---|---|
| `Cmd('SendOSC <line> "/addr,s,<value>"')` | sending | SDDiag 0.1/0.2 + Companion check |
| `ShowData().OSCBase:Children()`, props PREFIX / SENDCOMMAND / DESTINATIONIP / PORT | line auto-detect | SDDiag 0.1 |
| `GetVar(GlobalVars(), n)` / `SetVar` | inputs, token | SDDiag 0.1 (numbers come back as numbers) |
| `DataPool().Groups/Sequences/Macros/PresetPools`, `CurrentProfile().Views` | lists | SDDiag 0.1, 0.2.1 |
| `obj.no`, `obj.name`, `obj.appearance` + `BACKR/G/B/BACKALPHA` | slots | SDDiag 0.1 |
| `HookObjectChange(fn, pool, pluginHandle)`, `Unhook` | list rebuilds | SDDiag 0.3 (handle = component:Parent()) |
| `IsObjectValid(h)` | deleted objects | in the 2.5 API list, not exercised (UNVERIFIED) |
| `Selection()` prop LASTSELECTEDGROUP, `SelectionCount()` | group state | SDDiag 0.2.1 |
| `seq:IsRunningPlayback()`, `seq:CurrentChild()`, cue `.no` (thousandths) | states, cues | SDDiag 0.2.1 (read 0.5 s after Go+) |
| `CurrentExecPage()`, executor `.no` / `.Object` | executors | SDDiag 0.1, DLux Bridge bench |
| `MasterPool()` groups 2/3, `master.name`, `master:GetFader({})` | masters | SDDiag 0.1 |
| `master:GetFaderText({})` | master value in MA's unit | 2.5 Object API list (project PDF); output format UNVERIFIED |
| `GetDisplayCollect()`, `CurrentScreenConfig()` ScreenContent REQUESTEDW/H | displays | SDDiag 0.2.1/0.3 |
| `GetAttributeIndex`, `GetUIChannelIndex`, `GetProgPhaser`, `GetUIChannel`, `GetRTChannel`, ChannelFunction DMXFROM/DMXTO/PHYSICALFROM/PHYSICALTO | dial values | SDDiag 0.2.1–0.4.1 |
| `CurrentProfile()` prop VALUEREADOUT | dial format | SDDiag 0.3 |
| `Time()` | timing | SDDiag 0.2.1 |

## UNVERIFIED
- The plugin as a whole: loop, hooks over time, restart and stop. Only mock-tested.
- The text `GetFaderText` returns for masters (see contract change 1; check the start-up log).
- `IsObjectValid` behaviour on a deleted object.
- DMX readout mode for dial values (Physical and Percent are verified). In DMX mode it falls back to Physical.
- View appearance colours (Dom's views have none set).
- Hook behaviour when a sequence starts or stops (if the pool hook fires then, rebuilds are rate-limited to once a second).
- Whether the hooks fire for preset pools (each pool is hooked).

## Test checklist (onPC + Companion emulator)
1. **Start:** run SD Start. The System Monitor shows the line it picked, and `ma3_live` = 1 in Companion within 1 s, then every 5 s.
2. **Groups:** scroll the groups page. Names and colours match the pool, empty past the end, `ma3_cnt_grp` correct. Select a group and its key lights; ClearAll and it goes dark.
3. **Presets:** step through the preset pool keys. `ma3_ppools` lists only pools with presets, and the `ma3_ppool_name` title follows.
4. **Sequences:** Go+ one and its key turns on within about 0.5 s; Off turns it off. Select a sequence and `ma3_selseq`, `ma3_cue_cur` and `ma3_cue_next` follow Go+ / Go−.
5. **Macros and views:** names and colours, filters (SD Macros 1-20 / All, SD Views 1-10 / All).
6. **Executors:** change page. `ma3_page` and all `ma3_ex_*` follow, a running sequence shows 1, and a widened executor leaves its covered slots empty.
7. **Masters:** at start the System Monitor lists each master's text. Move the Grand master, Rate and a speed master; `ma3_m_*` show the same value and unit as MA, and `ma3_m_*_name` show the names.
8. **Dials:** select fixtures, then set the attribute pages on the Stream Deck +. The strip values match the encoder bar for Pan, Tilt, Dim and Zoom: mixed selection, empty programmer (grey values), Physical and Percent readout.
9. **Live edits:** rename, recolour, add and delete groups and sequences while it runs. Keys update (add/delete within about 1 s).
10. **300-object pool scroll:** page through 300+ sequences in steps of 21. Keys update within about 0.5 s. Check the System Monitor for "tick error" lines and that the console stays smooth.
11. **Restart Companion,** then run SD Resync. Everything refills.
12. **Stop:** run SD Stop and `ma3_live` = 0.
