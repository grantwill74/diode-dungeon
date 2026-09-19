-- title:   Diode Dungeon
-- author:  Grant Williams
-- desc:    A Hamiltonian Path puzzle game, inspired by Pyramids of Ra
-- site:    grant-williams.info/Games
-- license: AGPL-3.0-or-later
-- version: 0.1
-- script:  lua

--- system constants

DEV = true

SCRN_W_px = 240
SCRN_H_px = 136

TILE_W = 8
TILE_H = 8
SCRN_W_tl = SCRN_W_px // TILE_W
SCRN_H_tl = SCRN_H_px // TILE_H

--- default palatte
Pal = {
    Black = 0,
    Maroon = 1,
    Red = 2,
    Orange = 3,
    Yellow = 4,
    Lime = 5,
    Green = 6,
    Teal = 7,
    Navy = 8,
    Blue = 9,
    LtBlue = 10,
    Cyan = 11,
    White = 12,
    LtGray = 13,
    Gray = 14,
    DrkGray = 15
}

--- Static Data
Tic = 0 -- global tick counter (local counters stored in states that need them)

--- Basic functions

---@param text string
---@return number
function PrintW(text)
    return print(text, SCRN_W_px, 0) --[[@as integer]]
end

---@param w number
---@param off number|nil
---@return number
function CenterOff(w, off)
    return w // 2 + (off or 0)
end

--- assert an invariant
---@param cond boolean
---@param msg string
function Inv(cond, msg)
    if DEV and not cond then
        error('Invariant failed: ' .. msg, 2)
    end
end
--- Maybe: if there are any expensive invariants, make a version
--- of Inv that takes a function and only executes it in DEV mode.

--- Mouse state
MouseLeft = false
MouseRight = false
MouseLeftJustPressed = false
MouseRightJustPressed = false
MouseLeftJustReleased = false
MouseRightJustReleased = false

---@return nil
function TickMouse()
    local _, _, left, _, right = mouse()
    MouseLeftJustPressed = not MouseLeft and left
    MouseRightJustPressed = not MouseRight and right
    MouseLeftJustReleased = MouseLeft and not left
    MouseRightJustReleased = MouseRight and not right

    MouseLeft = left
    MouseRight = right
end

---@class Text
---@field text string
---@field w integer
Text = {}

---@param text string
---@return Text
function Text.new(text)
    local self = setmetatable({}, {__index = Text})
    self.text = text
    self.w = PrintW(text)
    return self
end

PageMasks = {
    Tiles = 1 << 0,
    Sprites = 1 << 1,
    Map = 1 << 2,
    Sfx = 1 << 3,
    Music = 1 << 4,
    Palette = 1 << 5,
    Flags = 1 << 6,
}

--- Manages the page-state for the machine. 
--- don't call sync anymore. instead, let Pager manage it.
--- Tic-80 only permits sync to be called once per frame. calls beyond the first
--- are ignored. This led to some brutal audio bugs in the past.
--- 
--- Pump contract: while the queue is non-empty, the current state is not ticked.
--- Therefore: states may enqueue in enter() and trust that memory is correct
--- when ticked.
--- 
--- This class will queue the sync and execute it the next time it is ticked.
--- @class Pager
--- @field pageStates [integer, integer, integer, integer, integer, integer, integer]
--- @field lastSync integer
Pager = {
    pageStates = {0, 0, 0, 0, 0, 0, 0},
    lastSync = -1,
    queue = {}
}

MAX_PAGER_QUEUE_SIZE = 16

--- enqueue a page change to be executed when sync is available
---@param mask integer
---@param page integer
---@param tocart boolean
function Pager.sync(mask, page, tocart)
    Inv(#Pager.queue <= MAX_PAGER_QUEUE_SIZE, "pager: queue size exceeded")

    table.insert(Pager.queue, {mask = mask, page = page, tocart = tocart})
end


--- @return boolean # whether a page change was processed
function Pager.tick()
    if #Pager.queue == 0 then return false end
    if Pager.lastSync >= Tic then return false end

    local nextSync = table.remove(Pager.queue, 1)
    local mask = nextSync.mask
    local page = nextSync.page

    for i=0, 6 do
        if mask & (1 << i) ~= 0 then
            Pager.pageStates[i + 1] = page
        end
    end
    Pager.lastSync = Tic
    sync(mask, page, nextSync.tocart)

    return true
end

---@return boolean
function Pager.busy()
    return #Pager.queue > 0
end


---@class AppState
AppState = {}

---@return nil
function AppState:enter()
end

---@return nil
function AppState:leave()
end

---@return AppState|nil
function AppState:tick()
end

function AppState:draw()
end

---@class State_MainMenu : AppState
---@field titleText Text
State_MainMenu = setmetatable({}, {__index = AppState})

function State_MainMenu.new()
    local self = setmetatable({}, {__index = State_MainMenu})

    self.titleText = Text.new('Diode Dungeon!')

    return self
end

function State_MainMenu:enter()
end

function State_MainMenu:leave()
end

function State_MainMenu:tick()
    if MouseLeftJustReleased then
        return State_InGame.new()
    end
end

function State_MainMenu:draw()
    local x = CenterOff(SCRN_W_px - self.titleText.w)
    local y = SCRN_H_px * 0.25
    print(self.titleText.text, x, y, Pal.White)
end

---@class State_InGame : AppState
State_InGame = setmetatable({}, {__index = AppState})

function State_InGame.new()
    local self = setmetatable({}, {__index = State_InGame})

    return self
end

function State_InGame:enter()
end

function State_InGame:leave()
end

function State_InGame:tick()
    if MouseLeftJustReleased then
        return State_GameOver.new()
    end
end

function State_InGame:draw()
    local text = Text.new("im in the game lol")
    print(text.text, CenterOff(SCRN_W_px - text.w), CenterOff(SCRN_H_px), Pal.White)
end

---@class State_GameOver : AppState
State_GameOver = setmetatable({}, {__index = AppState})

function State_GameOver.new()
    local self = setmetatable({}, {__index = State_GameOver})

    return self
end

function State_GameOver:enter()
end

function State_GameOver:leave()
end

function State_GameOver:tick()
    if MouseLeftJustReleased then
        return State_MainMenu.new()
    end
end

function State_GameOver:draw()
    local text = Text.new("Game Over")
    print(text.text, CenterOff(SCRN_W_px - text.w), CenterOff(SCRN_H_px), Pal.White)
end

CurrentState = State_MainMenu.new()

function AppTransition(newState)
    CurrentState:leave()
    CurrentState = newState
    CurrentState:enter()
end

function TIC()
    Tic = Tic + 1
    TickMouse()
    Pager.tick()
    -- starvation impossible because we tick first
    -- the state runs on any frame the pager is drained
    -- if state enqueus, it doesn't run until the pages are switched


    if not Pager.busy() then
        local newState = CurrentState:tick()
        if newState then
            AppTransition(newState)
        end
    else
        -- Pager is busy, skip ticking the current state
        -- (this avoids a black flicker from cls)
        goto continue
    end
    
    cls(Pal.Black)
    CurrentState:draw()
    
    ::continue::
end


-- UNIT TESTS


-- <TILES>
-- 001:eccccccccc888888caaaaaaaca888888cacccccccacc0ccccacc0ccccacc0ccc
-- 002:ccccceee8888cceeaaaa0cee888a0ceeccca0ccc0cca0c0c0cca0c0c0cca0c0c
-- 003:eccccccccc888888caaaaaaaca888888cacccccccacccccccacc0ccccacc0ccc
-- 004:ccccceee8888cceeaaaa0cee888a0ceeccca0cccccca0c0c0cca0c0c0cca0c0c
-- 017:cacccccccaaaaaaacaaacaaacaaaaccccaaaaaaac8888888cc000cccecccccec
-- 018:ccca00ccaaaa0ccecaaa0ceeaaaa0ceeaaaa0cee8888ccee000cceeecccceeee
-- 019:cacccccccaaaaaaacaaacaaacaaaaccccaaaaaaac8888888cc000cccecccccec
-- 020:ccca00ccaaaa0ccecaaa0ceeaaaa0ceeaaaa0cee8888ccee000cceeecccceeee
-- </TILES>

-- <WAVES>
-- 000:00000000ffffffff00000000ffffffff
-- 001:0123456789abcdeffedcba9876543210
-- 002:0123456789abcdef0123456789abcdef
-- 004:00000000000fffff00000000000fffff
-- </WAVES>

-- <SFX>
-- 000:000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000300000000000
-- 001:0000000000000000000000000000100010001000100020002000300040004000500060007000700080009000a000b000c000d000e000e000f000f000300000000000
-- 002:000000000000000000000000000000001000100020003000400050006000700090009000a000b000c000d000d000d000d000d000e000e000f000f000310000000000
-- 003:000000000000000000000000000000001000100020003000400050006000700090009000a000b000c000d000d000d000d000d000e000e000f000f000320000000000
-- 004:000010001000100020002000300030004000500060006000700070008000800080009000900090009000a000a000a000a000a000a000a000a000a000400000000000
-- 008:040004000400040004000400040004000400040004000400040004000400040004000400040004000400040004000400040004000400040004000400400000000000
-- 009:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400d400d400d400e400e400f400f400400000000000
-- 010:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400d400d400d400e400e400f400f400410000000000
-- 011:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400d400d400d400e400e400f400f400420000000000
-- 012:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400c400d400d400d400d400d400d400402000000000
-- 016:010001000100010001000100010001000100010001000100010001000100010001000100010001000100010001000100010001000100010001000100400000000000
-- 017:0100010001001100110011002100210031004100510061006100810091009100a100a100b100c100d100d100e100f100f100f100f100f100f100f100200000000000
-- 018:0100010001001100110011002100210031004100510061006100810091009100a100a100b100c100d100d100e100f100f100f100f100f100f100f100410000000000
-- 019:0100010011001100110011001100210021002100310031004100410051005100510051006100610071008100810091009100a100a100b100b100b100300000000000
-- 020:020002000200020002000200020002000200020002000200020002000200020002000200020002000200020002000200020002000200020002000200400000000000
-- 021:020012001200120022002200220032003200320042004200420052005200620072007200820082009200a200b200c200d200e200e200f200f200f200400000000000
-- 022:0200020002000200120012000200120012001200220022003200420042005200520062007200720082009200a200b200c200c200d200d200e200f200410000000000
-- 023:020002001200120012002200220032004200420052006200620072007200820082008200720072006200620062006200620062006200620062006200410000000000
-- 024:00001000100010002010201020102020302030102020303030404040504050506050706080709080a080a080b090b0a0c0b0d0b0e0c0f0d0f0e0f0e0290000000000
-- 025:00001000100010002010201020102020302030102020303030404040504050506050706080709080a080a080b090b0a0c0b0d0b0e0c0f0d0f0e0f0e02a0000000000
-- 026:00001000100010002010201020102020302030102020303030404040504050506050706080709080a080a080b090b0a0c0b0d0b0e0c0f0d0f0e0f0e02b0000000000
-- 028:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300400000000000
-- 029:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300410000000000
-- 030:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300420000000000
-- 031:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300430000000000
-- </SFX>

-- <PATTERNS>
-- 000:e472570aa100e47057000000000000000000e47057000000c00057000000c00057000000000000000000c00057000000500059000000500059000000000000000000400059000000e00057000000e00057000000900057000000000000000000e00057000000e00057000000000000000000e00057000000c00057000000c00057000000000000000000c00057000000a00057000000a00057000000c00057000000c00057000000e00057000000e00057000000000000000000900057000000
-- 001:e336460aa100000000000000000000000000400048000000c00046000000000000000000000000000000c00046000000500048000000000000000000000000000000700048000000500048000000e00046000000900046000000c00046000000e00046000000000000000000000000000000400048000000c00046000000000000000000000000000000c00046000000a00046000000000000000000c00046000000000000000000e00046000000000000000000000000000000000000000000
-- 002:e00035000000000000000000400037000000000000000000500037000000000000000000400037000000000000000000500037000000000000000000700037000000000000000000900037000000700037000000500037000000400037000000e00035000000000000000000400037000000000000000000500037000000000000000000400037000000000000000000700037000000000000000000500037000000000000000000e00035000000000000000000900037000000000000000000
-- 003:4881eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb000000
-- 004:9000a60000007000a60000006000a6000000e000a40000009000a60000007000a60000006000a6000000e000a40000007000a60000005000a60000004000a6000000c000a40000007000a60000005000a60000004000a6000000c000a40000004000a6000000f000a4000000d000a40000009000a4000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 005:e000c40000000000000000000000000000000000000000009000c4000000000000000000000000000000000000000000e000c4000000000000000000000000000000000000000000000000000000000000000000c000c40000000000000000005000c6000000000000000000000000000000000000000000c000c40000000000000000000000000000000000000000005000c60000000000000000000000000000000000000000000000000000000000000000005000c6000000000000000000
-- </PATTERNS>

-- <TRACKS>
-- 000:6c10008000001800001803015000000000000000000000000000000000000000000000000000000000000000000000006e0000
-- </TRACKS>

-- <PALETTE>
-- 000:1a1c2c5d275db13e53ef7d57ffcd75a7f07038b76425717929366f3b5dc941a6f673eff7f4f4f494b0c2566c86333c57
-- </PALETTE>

