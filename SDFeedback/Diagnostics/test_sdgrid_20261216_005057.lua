-- Codex offline regression. Run from SDFeedback with Lua 5.4, never on the console.
if not SDFeedback then
    Printf = print
    ErrPrintf = function(_, s) error(s) end
    SDFeedback = dofile("SDFeedback_20261216_005057.lua")
    SDWindow = dofile("SDWindow_20261216_005057.lua")
end
local function node(name, children)
    local t = {name=name, class=name, children=children or {}}
    for _, c in ipairs(t.children) do t[c.name] = c end
    function t:Get(key) return self[key] end
    function t:Children() return self.children end
    function t:FindRecursive(n, cls)
        for _, c in ipairs(self.children) do
            if c.class==cls and (n=="" or c.name==n) then return c end
            local found = c:FindRecursive(n,cls)
            if found then return found end
        end
    end
    return t
end
local function display(w,h)
    local u = node("UiScreen")
    u.COLUMNS, u.ROWS = w,h
    local parent = u
    for _, name in ipairs({"ScrollBox","ScreenScroll","ScrollIndicatorBox","ScreenContainer","Display"}) do
        parent = node(name,{parent})
    end
    return parent,u
end
local a,u = display("50","24")
local b,v = display("64","40")
local displays = node("Displays",{a,b})
local screen = node("SC",{node("Content",{node("One"),node("Two")})})
local line = node("OSC")
line.PREFIX, line.SENDCOMMAND = "", "Yes"
local show = {OSCBase=node("OSCBase",{line})}
local vars, sent, commands, time = {}, {}, {}, 0
Enums = {Roles={Display=1}}
function GlobalVars() return vars end
function GetVar(t,k) return t[k] end
function SetVar(t,k,x) t[k]=x end
function Time() return time end
function ShowData() return show end
function GetDisplayCollect() return displays end
function GetDisplayByIndex(i) return displays.children[i] end
function CurrentScreenConfig() return screen end
function Cmd(s)
    local k,x = s:match('^SendOSC 1 "/custom%-variable/([%w_]+)/value,s,(.*)"$')
    if k then sent[k] = x else commands[#commands+1] = s end
    return "OK"
end
local co = coroutine.create(SDFeedback)
local function ticks(n)
    for i=1,n do
        local ok,why = coroutine.resume(co)
        assert(ok, why)
        time=time+0.2
    end
end
ticks(22)
assert(sent.ma3_wincap=="1" and sent.ma3_live=="1")
SDWindow(nil,"2,bl,,,,,windowGroupPool,")
if version=="0.3.1" then
    assert(sent.ma3_disps=="" and sent.ma3_scr1_w=="" and sent.ma3_scr2_h=="" and #commands==0)
    print("Reproduced 0.3.1: empty display list, empty sizes, no window.")
    return
end
assert(sent.ma3_disps=="1+2" and sent.ma3_scr1_w=="50" and sent.ma3_scr1_h=="24")
assert(sent.ma3_scr2_w=="64" and sent.ma3_scr2_h=="40" and sent.ma3_scr3_w=="")
assert(commands[1]=='Store ScreenContent 2 "windowGroupPool" minW=2 minH=2 x=0 y=20 w=32 h=20')
SDWindow(nil,"1,len6,,,,,WindowPresetPool,3")
assert(commands[2]=='Store ScreenContent 1 "WindowPresetPool" minW=2 minH=2 x=12 y=12 w=13 h=12 presetpooltype=3')
v.name="DisplayGrid" -- class lookup
v.COLUMNS, v.ROWS = "<80>","42"
a.FindRecursive = nil -- exact path fallback
ticks(30)
assert(sent.ma3_scr2_w=="80" and sent.ma3_scr2_h=="42" and sent.ma3_disps=="1+2")
SDWindow(nil,"2,bl,,,,,windowGroupPool,")
assert(commands[3]:match("x=0 y=21 w=40 h=21$"))
u.ROWS = 0
ticks(30)
assert(sent.ma3_disps=="2" and sent.ma3_scr1_w=="" and sent.ma3_scr1_h=="")
SDWindow(nil,"1,full,,,,,windowGroupPool,")
assert(#commands==3)
SDWindow(nil,"1,full,0,0,50,24,windowGroupPool,")
assert(commands[4]:match("x=0 y=0 w=50 h=24$"))
u.ROWS = 24
ticks(30)
assert(sent.ma3_disps=="1+2" and sent.ma3_scr1_h=="24")
-- Dom's live Companion sample after the fix, 2026-12-16.
u.COLUMNS, v.COLUMNS, v.ROWS = 52, 64, 40
ticks(30)
assert(sent.ma3_scr1_w=="52" and sent.ma3_scr2_h=="40")
SDWindow(nil,"1,len8,39,12,13,12,windowFixtureSheet,")
SDWindow(nil,"1,len8,,,,,windowFixtureSheet,")
assert(commands[5]=='Store ScreenContent 1 "windowFixtureSheet" minW=2 minH=2 x=39 y=12 w=13 h=12')
assert(commands[6]==commands[5])
print("PASS: feedback, window fallback, resize, loss, recovery and explicit coordinates.")
