-- title:   Diode Dungeon
-- author:  Grant Williams
-- desc:    A Hamiltonian Path puzzle game, inspired by Pyramids of Ra
-- site:    grant-williams.info/Games
-- license: AGPL-3.0-or-later
-- version: 0.1
-- script:  lua

--- system constants

DEV = true
CheatsEnabled = DEV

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

--- basic tile types. (stored in tile flags)
--- @enum TileType
TileType = {
    Empty = 0,
    Wall = 1,
    Start = 2,
    Exit = 3,
    DiodeOn = 4,
    Diode1 = 5,
    Diode2 = 6,
    Diode3 = 7,
    Diode4 = 8,
    Diode5 = 9,
    Floor = 16,
    FloorRam = 17,
}


---@enum TilePass
TilePass = {
    Block = 0,  -- movement is impossible
    Walk = 1,   -- normal movement
    Light = 2,  -- normal movement but adds light level
    Die = 3,    -- movement causes death
}

---@class TileInfo
---@field pass TilePass
---@field becomes nil|TileType
TileInfo = {}

---@param pass TilePass
---@param becomes nil|TileType
---@return TileInfo
function TileInfo.new(pass, becomes)
    local self = setmetatable({}, {__index = TileInfo})
    self.pass = pass
    self.becomes = becomes
    return self
end

function TileInfo:enterable()
    return self.pass ~= TilePass.Block
end

---@alias TileMeta table<integer, TileInfo>
TileMeta = {
    [TileType.Empty]   = TileInfo.new(TilePass.Block),
    [TileType.Wall]    = TileInfo.new(TilePass.Block),
    [TileType.Start]   = TileInfo.new(TilePass.Walk),
    [TileType.Exit]    = TileInfo.new(TilePass.Walk),
    [TileType.DiodeOn] = TileInfo.new(TilePass.Die),
    [TileType.Diode1]  = TileInfo.new(TilePass.Light, TileType.DiodeOn),
    [TileType.Diode2]  = TileInfo.new(TilePass.Light, TileType.Diode1),
    [TileType.Diode3]  = TileInfo.new(TilePass.Light, TileType.Diode2),
    [TileType.Diode4]  = TileInfo.new(TilePass.Light, TileType.Diode3),
    [TileType.Diode5]  = TileInfo.new(TilePass.Light, TileType.Diode4),
    [TileType.Floor]   = TileInfo.new(TilePass.Walk),
    [TileType.FloorRam]= TileInfo.new(TilePass.Walk),
}

---@param ttype TileType
---@return boolean
function Lightable(ttype)
    local meta = TileMeta[ttype]
    return meta.pass == TilePass.Light and ttype ~= TileType.DiodeOn
end

---@alias SpriteId integer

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

---ToString function mainly for tables
---@param value any
---@return string
function ToS(value)
    if type(value) == "table" then
        local keys = {}
        local values = {}
        for k, v in pairs(value) do
            table.insert(keys, ToS(k))
            table.insert(values, ToS(v))
        end

        -- array table?
        if #keys == #value then
            return "[" .. table.concat(values, ",") .. "]"
        end

        local result = {}
        for i=1,#keys do
            table.insert(result, keys[i] .. "=" .. values[i])
        end
        return "{" .. table.concat(result, ",") .. "}"
    else
        return tostring(value)
    end
end

---performs a deep copy of the given value
---@param val any
---@return any
function Clone(val)
    if type(val) ~= 'table' then return val end
    local clone = {}
    for k, v in pairs(val) do
        clone[k] = Clone(v)
    end
    return clone
end

---Select a screen from the greater map area
---@param screenCol integer
---@param screenRow integer
function ScreenCoords(screenCol, screenRow)
    Inv(screenCol >= 0 and screenRow >= 0, "ScreenCoords: indices are non-negative")
    return screenCol * SCRN_W_tl, screenRow * SCRN_H_tl
end

--- Mouse state
MouseLeft = false
MouseRight = false
MouseLeftJustPressed = false
MouseRightJustPressed = false
MouseLeftJustReleased = false
MouseRightJustReleased = false
MouseX = 0
MouseY = 0

---@return nil
function TickMouse()
    local x, y, left, _, right = mouse()
    MouseLeftJustPressed = not MouseLeft and left
    MouseRightJustPressed = not MouseRight and right
    MouseLeftJustReleased = MouseLeft and not left
    MouseRightJustReleased = MouseRight and not right

    MouseLeft = left
    MouseRight = right
    MouseX, MouseY = x, y
end

MOUSE_X_ADR = 0xFF84
MOUSE_Y_ADR = 0xFF85


PAL_MAP_ADDR = 0x3FF0

---@param index integer
---@param mappedTo integer
---@return nil
function PalMapPoke(index, mappedTo)
    poke4((PAL_MAP_ADDR << 1) + index, mappedTo)
end

---@param index integer
---@return integer
function PalMapPeek(index)
    return peek4((PAL_MAP_ADDR << 1) + index)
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


---@param nTicks integer
---@return string
function FormatTimeDuration(nTicks)
    local ticks = nTicks % 60
    local secs = (nTicks // 60) % 60
    local mins = nTicks // 3600
    return string.format("%02d:%02d %02dt", mins, secs, ticks)
end


PageIds = {
    Tiles = 0,
    Sprites = 1,
    Map = 2,
    Sfx = 3,
    Music = 4,
    Palette = 5,
    Flags = 6
}

PageMasks = {
    Tiles = 1 << PageIds.Tiles,
    Sprites = 1 << PageIds.Sprites,
    Map = 1 << PageIds.Map,
    Sfx = 1 << PageIds.Sfx,
    Music = 1 << PageIds.Music,
    Palette = 1 << PageIds.Palette,
    Flags = 1 << PageIds.Flags,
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
    local needChange = nextSync.tocart -- always sync if it's to the cart

    for i=0, 6 do
        if mask & (1 << i) ~= 0 then
            needChange = needChange or Pager.pageStates[i + 1] ~= page
            Pager.pageStates[i + 1] = page
        end
    end
    Pager.lastSync = Tic

    if needChange then
        sync(mask, page, nextSync.tocart)
    end

    return needChange
end

---@return boolean
function Pager.busy()
    return #Pager.queue > 0
end

---@class Room
---@field name string
---@field w integer
---@field h integer
---@field tlx integer   # top left col of the room in the map
---@field tly integer   # top left row of the room in the map
---@field cells TileType[][]
---@field touchesLeft integer
---@field nDiodes integer
---@field maxTouches integer # the largest number of diode touches that could be made on the room
---@field startCol integer
---@field startRow integer
---@field exitCol integer
---@field exitRow integer
---@field treasurePos [integer, integer]|nil
Room = {}

ROOM_MAX_WIDTH = SCRN_W_tl
ROOM_MAX_HEIGHT = SCRN_H_tl - 1

--- Eventually we will select from a group of wall tiles based on their
--- neighbors for consistency. However, for now, a simple direct mapping.
--- @type table<TileType, SpriteId>
TileGraphics = {
    [TileType.Empty]    = 0,
    [TileType.Wall]     = 169,   -- base tile: wall resolver will choose a variant
    [TileType.Floor]    = 161,
    [TileType.FloorRam] = 162,
    [TileType.Start]    = 160,
    [TileType.Exit]     = 128,   -- base, non-flashed state
    [TileType.Diode1]   = 82,
    [TileType.Diode2]   = 83,
    [TileType.Diode3]   = 84,
    [TileType.Diode4]   = 85,
    [TileType.Diode5]   = 86,
    [TileType.DiodeOn]  = 81,
}

TileGraphicsExtra = {
    ExitFlash = 129,
}

NeighBits = {
    North   = 1 << 0,
    East    = 1 << 1,
    South   = 1 << 2,
    West    = 1 << 3,
}

WallGraphics = {
    [0]              = 142,
    [NeighBits.North] = 172,
    [NeighBits.East]  = 155,
    [NeighBits.South] = 140,
    [NeighBits.West]  = 157,
    [NeighBits.North | NeighBits.East | NeighBits.South | NeighBits.West] = 156,
    [NeighBits.North | NeighBits.East]    = 219,
    [NeighBits.North | NeighBits.South]   = 203,
    [NeighBits.North | NeighBits.West]    = 221,
    [NeighBits.East | NeighBits.South]    = 187,
    [NeighBits.East | NeighBits.West]     = 188,
    [NeighBits.South | NeighBits.West]    = 189,
    [NeighBits.North | NeighBits.East | NeighBits.South]   = 159,
    [NeighBits.North | NeighBits.East | NeighBits.West]    = 191,
    [NeighBits.North | NeighBits.South | NeighBits.West]   = 175,
    [NeighBits.East | NeighBits.South | NeighBits.West]    = 143,
}

---create an empty room with the given width and height
---@param name string
---@param w integer
---@param h integer
---@return Room
function Room.new(name, w, h)
    Inv(w <= ROOM_MAX_WIDTH, "room: width exceeds maximum")
    Inv(h <= ROOM_MAX_HEIGHT, "room: height exceeds maximum")
    Inv(w > 0, "room: width must be positive")
    Inv(h > 0, "room: height must be positive")

    local self = setmetatable({}, {__index = Room})
    self.w = w
    self.h = h
    self.tlx = 0
    self.tly = 0
    self.startCol = 0
    self.startRow = 0
    self.exitCol = -1
    self.exitRow = -1
    self.name = name
    self.cells = {}
    self.touchesLeft = 0
    self.maxTouches = 0
    self.nDiodes = 0
    for row=1,h do
        self.cells[row] = {}
        for col=1,w do
            self.cells[row][col] = 0
        end
    end
    return self
end

---load a room from the map from the given coordinates and dimensions.
---Uses tile flags to determine the identity of tiles
---@param name string
---@param x integer # zero based
---@param y integer # zero based
---@param w integer
---@param h integer
function Room.fromMap(name, x, y, w, h)
    local room = Room.new(name, w, h)
    for row=1,h do
        for col=1,w do
            local sprId = mget(x + col - 1, y + row - 1)
            local tileType = 0
            tileType = tileType | (fget(sprId, 0) and 1 or 0)
            tileType = tileType | ((fget(sprId, 1) and 1 or 0) << 1)
            tileType = tileType | ((fget(sprId, 2) and 1 or 0) << 2)
            tileType = tileType | ((fget(sprId, 3) and 1 or 0) << 3)
            tileType = tileType | ((fget(sprId, 4) and 1 or 0) << 4)
            Inv(TileMeta[tileType] ~= nil, 'room: unknown tile type')
            Inv(tileType ~= 0 or sprId == 0,
                'room: only spr #0 is allowed to be empty. Got: ' .. ToS(sprId))
            room.cells[row][col] = tileType
            if tileType == TileType.Start then
                room.startCol = col
                room.startRow = row
            end
            if tileType == TileType.Exit then
                room.exitCol = col
                room.exitRow = row
            end
            if tileType == TileType.FloorRam then
                room.treasurePos = {col, row}
            end
            room.touchesLeft = room.touchesLeft + TileNTouches(tileType)
            room.nDiodes = room.nDiodes + (TileIsDiode(tileType) and 1 or 0)
            room.maxTouches = math.max(room.maxTouches, room.touchesLeft)
        end
    end

    Inv(room.startCol > 0 and room.startRow > 0, 'room: no starting tile')
    Inv(name == MapRooms[TreasureRoomIndex].name or
        (room.exitCol > 0 and room.exitRow > 0),
        'room: no exit tile')

    return room
end


function Room:render(tlx, tly)
    self.tlx = tlx
    self.tly = tly
    for row=1,self.h do
        for col=1,self.w do
            local tileType = self.cells[row][col]
            self:setCell(col, row, tileType)
        end
    end
end

function Room:makeTilesSafe()
    for row=1,self.h do
        for col=1,self.w do
            local tileType = self.cells[row][col]
            if tileType == TileType.DiodeOn then
                self:setCell(col, row, TileType.Floor)
            end
        end
    end

    self:render(self.tlx, self.tly)
end

---@return TileType
function Room:tileType(col, row)
    if row < 1 or row > self.h then return TileType.Empty end
    if col < 1 or col > self.w then return TileType.Empty end
    return self.cells[row][col]
end

---@param col integer
---@param row integer
---@return TileInfo
function Room:tileInfo(col, row)
    return TileMeta[self:tileType(col, row)]
end

NeighborOffsets = {
    {col = 0, row = -1, bits = NeighBits.North, oppBits = NeighBits.South},
    {col = 0, row = 1, bits = NeighBits.South, oppBits = NeighBits.North},
    {col = 1, row = 0, bits = NeighBits.East, oppBits = NeighBits.West},
    {col = -1, row = 0, bits = NeighBits.West, oppBits = NeighBits.East},
}

---@param col integer
---@param row integer
---@param ofType TileType
---@return integer
function Room:neighbors(col, row, ofType)
    local bits = 0
    for _, neigh in ipairs(NeighborOffsets) do
        if self:tileType(col + neigh.col, row + neigh.row) == ofType then
            bits = bits | neigh.bits
        end
    end

    return bits
end

function Room:roomCoordsToWorld(col, row)
    return col - 1 + self.tlx, row - 1 + self.tly
end

---@param tileType TileType
---@return integer
function TileNTouches(tileType)
    return tileType == TileType.Diode5 and 5 or
           tileType == TileType.Diode4 and 4 or
           tileType == TileType.Diode3 and 3 or
           tileType == TileType.Diode2 and 2 or
           tileType == TileType.Diode1 and 1 or 0
end

---@param tileType TileType
---@return boolean
function TileIsDiode(tileType)
    return tileType == TileType.Diode1 or
        tileType == TileType.Diode2 or
        tileType == TileType.Diode3
end

function Room:setCell(col, row, tileType)
    Inv(col >= 1 and col <= self.w, "room: column out of bounds")
    Inv(row >= 1 and row <= self.h, "room: row out of bounds")
    Inv(TileMeta[tileType] ~= nil, "room: unknown tile type")
    local formerType = self:tileType(col, row)
    local formerNTouches = TileNTouches(formerType)
    local formerIsDiode = TileIsDiode(formerType) and 1 or 0

    self.cells[row][col] = tileType
    local nowNTouches = TileNTouches(tileType)
    local nowIsDiode = TileIsDiode(tileType) and 1 or 0

    local dTouches = nowNTouches - formerNTouches
    local dDiode = nowIsDiode - formerIsDiode

    self.touchesLeft = self.touchesLeft + dTouches
    self.maxTouches = math.max(self.maxTouches, self.touchesLeft)
    self.nDiodes = self.nDiodes + dDiode

    Inv(self.touchesLeft >= 0, "cannot have fewer than 0 touches")

    ---@type integer|nil
    local spr = nil

    local worldX, worldY = self:roomCoordsToWorld(col, row)

    if tileType == TileType.Wall then
        local neigh = self:neighbors(col, row, TileType.Wall)
        for _, off in ipairs(NeighborOffsets) do
            local neighType = self:tileType(col + off.col, row + off.row)
            if neighType ~= TileType.Wall then goto continue end
            if (neigh & off.bits) ~= 0 then
                local neighborsBits = self:neighbors(col + off.col, row + off.row, TileType.Wall)
                neighborsBits = neighborsBits | off.oppBits
                local neighSpr = WallGraphics[neighborsBits]
                mset(worldX + off.col, worldY + off.row, neighSpr)
            end
            ::continue::
        end
        spr = WallGraphics[neigh]
    elseif formerType == TileType.Wall then
        local neigh = self:neighbors(col, row, TileType.Wall)
        for _, off in ipairs(NeighborOffsets) do
            local neighType = self:tileType(col + off.col, row + off.row)
            if neighType ~= TileType.Wall then goto continue end
            if (neigh & off.bits) ~= 0 then
                local neighborsBits = self:neighbors(col + off.col, row + off.row, TileType.Wall)
                -- neighborsBits = neighborsBits ~ off.oppBits
                -- commented out: the bits are already right from self:neighbors
                local neighSpr = WallGraphics[neighborsBits]
                local neighWorldX, neighWorldY = self:roomCoordsToWorld(col + off.col, row + off.row)
                mset(neighWorldX, neighWorldY, neighSpr)
            end
            ::continue::
        end
        spr = TileGraphics[tileType]
    else
        spr = TileGraphics[tileType]
    end

    Inv(spr ~= nil, 'room: unknown tile type')
    spr = spr --[[@as integer]]
    mset(worldX, worldY, spr)
end

function Room:touch(col, row)
    Inv(col >= 1 and col <= self.w, "room: column out of bounds")
    Inv(row >= 1 and row <= self.h, "room: row out of bounds")
    local ttype = self:tileType(col, row)
    local tileInfo = self:tileInfo(col, row)
    Inv(tileInfo.pass ~= TilePass.Block, "room: touched tile not passable")
    Inv(tileInfo.pass ~= TilePass.Die, "room: death should have happened first.")

    if Lightable(ttype) then
        Inv(tileInfo.becomes ~= nil, "room: unknown diode type")
        self:setCell(col, row, tileInfo.becomes)
    end
end

---@class Song
---@field page integer
---@field track integer

---@type table<string, Song>
Songs = {
    Intro1 = {page=0, track=0},
    Intro2 = {page=0, track=1},
    Intro3 = {page=0, track=2},
    Intro4 = {page=0, track=3},
    Title = {page=0, track=4},
    Bgm1 = {page=1, track=0},
    Bgm2 = {page=1, track=1},
    Fanfare = {page=2, track=0},
    Bgm3 = {page=2, track=1},
    Bgm4 = {page=2, track=2},
    Ending1 = {page=3, track=0},
    Ending2 = {page=3, track=1},
    Ending3 = {page=3, track=2},
    Treasure = {page=3, track=3},
    HowToPlay = {page=0, track=5}
}

---@type Song|nil
SongPlaying = nil

---@type Song|nil
SongQueued = nil

---@param song Song|nil
---@return nil
function QueueSong(song)
    -- play the given song
    SongQueued = song

    if not song then return end
    Pager.sync(PageMasks.Music, song.page, false)
    -- doesn't actually call 'music', because the page might not be right
end

---@return nil
function TickSong()
    if not SongQueued then return end
    local musicPage = Pager.pageStates[PageIds.Music + 1]
    if musicPage == SongQueued.page then
        SongPlaying = SongQueued
        SongQueued = nil
        music(SongPlaying.track, 0, 0, true)
    end
end

---@return nil
function StopSong()
    music()
    SongPlaying = nil
    SongQueued = nil
end

--- I expect this to be pretty expensive because there's no way to memcpy a 
--- waveform except with 128 pokes every frame.
--- Maybe we'll let it be toggleable?
PCM_ENABLED = true

PCM_ADR = 0x14e24
PCM_BUF_LEN = 128 -- bytes
PCM_FREQ = 7680 -- samples/sec
PCM_MID = 128
PCM_MAX = 256


SFX_FOOTFALL_BUF = {}
SFX_FOOTFALL_N_SAMPLES = 900
SFX_FOOTFALL_ENV_SAMPLES = 512
SFX_FOOTFALL_ENV_SLOPE = -1/SFX_FOOTFALL_N_SAMPLES
SFX_FOOTFALL_AMP = 42
SFX_FOOTFALL_FREQ_START = 220
SFX_FOOTFALL_FREQ_END = 440

-- future: we could store the data in unused tile mem and memcpy it. maybe?
-- it's a lot of space, though

--- No way to get the seed, so no way to really make this deterministic without
--- also affecting downstream randomness.
for i = 1, SFX_FOOTFALL_N_SAMPLES do
    local volMod = math.max(0, 1 + i * SFX_FOOTFALL_ENV_SLOPE)
    -- local samp = math.random(-SFX_FOOTFALL_AMP, SFX_FOOTFALL_AMP)
    local freq = SFX_FOOTFALL_FREQ_END
    if i < SFX_FOOTFALL_ENV_SAMPLES then
        freq = (i / SFX_FOOTFALL_ENV_SAMPLES) *
            (SFX_FOOTFALL_FREQ_END - SFX_FOOTFALL_FREQ_START) + SFX_FOOTFALL_FREQ_START
    end
    local period = PCM_FREQ / freq
    local samp
    if i % period < period/2 then
        samp = SFX_FOOTFALL_AMP
    else
        samp = -SFX_FOOTFALL_AMP
    end
    SFX_FOOTFALL_BUF[i] = PCM_MID + samp * volMod
end

---@class PcmSfxState
---@field samples integer[]
---@field pos integer
PcmSfxState = {}

function PcmSfxState.new(samples)
    local self = setmetatable(samples, {__index = PcmSfxState})
    self.samples = samples
    self.pos = 1
    return self
end

function PcmSfxState:samplesToPlayInOneFrame()
    return math.min(PCM_BUF_LEN, #self.samples - self.pos + 1)
end

function PcmSfxState:playOneFrame()
    if not self then return end
    local samplesLeft = self:samplesToPlayInOneFrame()
    for i = 1, samplesLeft do
        poke(PCM_ADR + i - 1, self.samples[self.pos + i - 1])
    end
    self:advancePos()
end

function PcmSfxState:advancePos()
    local samplesLeft = math.min(PCM_BUF_LEN, #self.samples - self.pos + 1)
    self.pos = self.pos + samplesLeft
end


CurPcm = nil

---If there is a PCM set and PCM playback is enabled, tick it for one frame.
---If that tick causes the PCM to finish, clear the active pcm.
---If there is a PCM set and PCM playback is not enabled, tick the PCM, but don't play.
---and don't play anything.
---If there is no PCM set, do nothing.
function TickPcm()
    if not CurPcm then return end
    if PCM_ENABLED then CurPcm:playOneFrame() end
    if CurPcm.pos > #CurPcm.samples then
        CurPcm = nil
    else
        CurPcm:advancePos()
    end
end

---@param pcmState PcmSfxState
function SetCurrentPcm(pcmState)
    CurPcm = pcmState
end

function PcmDiode()
    SetCurrentPcm(PcmSfxState.new(SFX_FOOTFALL_BUF))
end

---@alias DialogBoxPhase 'waiting'|'blooping'|'opening'|'closing'|'done'

--- There can be one active dialog box.
---@class DialogBox
---@field bloopSound integer|nil
---@field bloopLo number
---@field bloopHi number
---@field charsPerBloop number
---@field ticksPerChar number
---@field charsSinceLastBloop number
---@field lines string[]
---@field program string[][]
---@field programPos integer
---@field curLine integer
---@field curChar integer
---@field proceedPrompt string
---@field tiles NineSquare
---@field clientRect Rect
---@field phase DialogBoxPhase
---@field phaseTime number
DialogBox = {}

-- Pixels per tick
DIALOG_CLOSE_SPEED = 4
DIALOG_OPEN_TIME = 15 -- ticks to fully open
DIALOG_CLOSE_TIME = DIALOG_OPEN_TIME
DIALOG_OPEN_SPEED = 1/DIALOG_OPEN_TIME -- amount to open per tick
DIALOG_LINE_HEIGHT = TILE_H
DIALOG_DEFAULT_COLOR = Pal.White
DIALOG_BLOOP_DUR = 15
DIALOG_PROMPT_ON_TIME = 30
DIALOG_PROMPT_OFF_TIME = 30
DIALOG_PROMPT_PHASE = DIALOG_PROMPT_ON_TIME + DIALOG_PROMPT_OFF_TIME

FRIEND_BLOOP_SFX = 7
FRIEND_BLOOP_LOW = 45 -- in note value (not frequency)
FRIEND_BLOOP_HIGH = 50
FRIEND_CHARS_PER_BLOOP = 1

TEST_BLOOP_PROGRAM = {
    {"Hello"},
    {
        "This is a test of",
        "multi-line",
        "blooping..."
    },
    {"What do you think?"}
}

---@param bloopSound integer|nil
---@param bloopLo number
---@param bloopHi number
---@param charsPerBloop number
---@param ticksPerChar number
---@param tiles NineSquare
---@param rect Rect
---@param program string[][]
---@return DialogBox
function DialogBox.new(
    bloopSound, bloopLo, bloopHi, charsPerBloop,
    ticksPerChar, tiles, rect, program
)
    local self = setmetatable({}, {__index = DialogBox})
    self.bloopSound = bloopSound
    self.bloopLo = bloopLo
    self.bloopHi = bloopHi
    self.charsPerBloop = charsPerBloop
    self.ticksPerChar = ticksPerChar
    self.charsSinceLastBloop = 0
    self.curLine = 1
    self.curChar = 0
    self.tiles = tiles
    self.clientRect = rect
    self.program = program
    self.programPos = 1
    self.phase = 'opening'
    self.phaseTime = 0
    self.lines = {}
    return self
end

---@type integer
DialogBoxEdgeChroma = -1

function DialogBox:draw()
    local openAmountX = 1
    local openAmountY = 1
    if self.phase == 'opening' then
        openAmountX = DIALOG_OPEN_SPEED * self.phaseTime
        openAmountY = DIALOG_OPEN_SPEED * self.phaseTime
    elseif self.phase == 'closing' then
        openAmountX = 1 - DIALOG_CLOSE_SPEED * self.phaseTime
        openAmountY = 1 - DIALOG_CLOSE_SPEED * self.phaseTime
    end

    local openW = self.clientRect.w * openAmountX
    local openH = self.clientRect.h * openAmountY
    ---@type Rect
    local clientRect = {
        w = openW,
        h = openH,
        x = self.clientRect.x + (self.clientRect.w - openW) / 2,
        y = self.clientRect.y + (self.clientRect.h - openH) / 2
    }

    -- middle
    for x=0, clientRect.w-1, TILE_W do
        for y=0, clientRect.h-1, TILE_H do
            spr(self.tiles.center, clientRect.x + x, clientRect.y + y)
        end
    end

    -- top and bottom
    for x=0, clientRect.w-1, TILE_W do
        spr(self.tiles.n, clientRect.x + x, clientRect.y - TILE_H, DialogBoxEdgeChroma)
        spr(self.tiles.s, clientRect.x + x, clientRect.y + clientRect.h, DialogBoxEdgeChroma)
    end

    -- sides
    for y=0, clientRect.h-1, TILE_H do
        spr(self.tiles.w, clientRect.x - TILE_W, clientRect.y + y, DialogBoxEdgeChroma)
        spr(self.tiles.e, clientRect.x + clientRect.w, clientRect.y + y, DialogBoxEdgeChroma)
    end

    spr(self.tiles.nw, clientRect.x - TILE_W, clientRect.y - TILE_H, DialogBoxEdgeChroma)
    spr(self.tiles.ne, clientRect.x + clientRect.w, clientRect.y - TILE_H, DialogBoxEdgeChroma)
    spr(self.tiles.sw, clientRect.x - TILE_W, clientRect.y + clientRect.h, DialogBoxEdgeChroma)
    spr(self.tiles.se, clientRect.x + clientRect.w, clientRect.y + clientRect.h, DialogBoxEdgeChroma)

    if self.phase ~= 'blooping' and self.phase ~= 'waiting' then return end

    for i=1, #self.lines do
        print(self.lines[i], clientRect.x, clientRect.y + (i-1)*TILE_H, DIALOG_DEFAULT_COLOR)
    end

    -- print the prompt at the bottom right corner if the box is waiting
    if self.phase == 'waiting' then
        local y = clientRect.y + clientRect.h - TILE_H
        local x = clientRect.x + clientRect.w - TILE_W
        local prompt = self.programPos == #self.program and 'X' or 'V'
        if self.phaseTime % DIALOG_PROMPT_PHASE < DIALOG_PROMPT_ON_TIME then
            print(prompt, x, y, DIALOG_DEFAULT_COLOR)
        end
    end
end

---@param phase DialogBoxPhase
function DialogBox:changePhase(phase)
    self.phase = phase
    self.phaseTime = 0
    self.curChar = 1
    self.curLine = 1
end

---@param skipOrNext boolean|nil
function DialogBox:tick(skipOrNext)
    skipOrNext = skipOrNext or false
    self.phaseTime = self.phaseTime + 1

    if self.phase == 'opening' then
        if self.phaseTime >= DIALOG_OPEN_TIME then
            self:changePhase('blooping')
        end
        return
    end

    if self.phase == 'closing' then
        if self.phaseTime >= DIALOG_CLOSE_TIME then
            self.phase = 'done'
        end
        return
    end

    if self.phase == 'blooping' then
        if skipOrNext then self.phaseTime = math.huge end
        if self.programPos > #self.program then
            self:changePhase('waiting')
            return
        end
        local curInst = self.program[self.programPos]

        if not curInst[self.curLine] then
            self:changePhase('waiting')
            return
        end

        if not self.lines[self.curLine] then
            self.lines[self.curLine] = ''
        end

        while self.phaseTime > self.ticksPerChar do
            if not self.lines[self.curLine] then self.lines[self.curLine] = '' end
            self.lines[self.curLine] = self.lines[self.curLine] .. curInst[self.curLine]:sub(self.curChar,self.curChar)
            self.phaseTime = self.phaseTime - self.ticksPerChar
            self.curChar = self.curChar + 1
            -- todo: bloop sfx or count chars but only if phaseTime is finite
            if self.bloopSound and self.charsSinceLastBloop >= self.charsPerBloop then
                self.charsSinceLastBloop = self.charsSinceLastBloop - self.charsPerBloop
                sfx(self.bloopSound, math.random(self.bloopLo, self.bloopHi), DIALOG_BLOOP_DUR)
            else
                self.charsSinceLastBloop = self.charsSinceLastBloop + 1
            end
            if self.curChar > #curInst[self.curLine] then
                self.curChar = 1
                self.curLine = self.curLine + 1
            end
            if self.curLine > #curInst then
                self:changePhase('waiting')
                break
            end
        end
        return
    end

    if self.phase == 'waiting' and skipOrNext then
        self.phaseTime = self.phaseTime % DIALOG_PROMPT_PHASE
        if self.programPos < #self.program then
            self.programPos = self.programPos + 1
            self.lines = {}
            self:changePhase('blooping')
        else
            self:changePhase('closing')
        end
        return
    end
end


MainMenuNineSquare = {
    nw = 196,
    n = 197,
    ne = 198,
    w = 212,
    center = 213,
    e = 214,
    sw = 228,
    s = 229,
    se = 230
}

TheDialogBox = nil
--[[TheDialogBox = DialogBox.new(
    FRIEND_BLOOP_SFX, FRIEND_BLOOP_LOW, FRIEND_BLOOP_HIGH,
    FRIEND_CHARS_PER_BLOOP, 2,
    ">", MainMenuNineSquare, {x=25,y=25,w=100,h=100},
    TEST_BLOOP_PROGRAM
)]]

function DrawTheDialogBox()
    if TheDialogBox then TheDialogBox:draw() end
end

---@param skipOrNext boolean|nil
function TickTheDialogBox(skipOrNext)
    if TheDialogBox then
        TheDialogBox:tick(skipOrNext)

        if TheDialogBox.phase == 'done' then
            TheDialogBox = nil
        end
    end
end

---Information needed to retrieve a room from the map
---@class RoomInfo
---@field pageNo integer
---@field x integer
---@field y integer
---@field w integer
---@field h integer
---@field name string

--- A level is a collection of rooms played in series
---@class Level
---@field specialCategory 'random'|'how-to-play'|nil
---@field seed integer|string|nil
---@field name string
---@field rooms integer[]
---@field bgm Song

RANDOM_ROOM_TILE_X = 210
RANDOM_ROOM_TILE_Y = 119

---@type RoomInfo[]
MapRooms = {
    {name='Entryway', pageNo=0, x=31, y=1, w=13, h=7},
    {name='Lemniscate', pageNo=0, x=45, y=1, w=13, h=12},
    {name='Beta', pageNo=0, x=80, y=1, w=8, h=13},
    {name='Roundabout', pageNo=0, x=60, y=1, w=19, h=11},
    {name='Backstep', pageNo=0, x=31, y=9, w=13, h=8},
    {name="Asclepios' Rod", pageNo=0, x=60, y=13, w=19, h=7},
    {name='Confusing Web', pageNo=0, x=80, y=15, w=14, h=11},
    {name='Coda', pageNo=0, x=45, y=14, w=13, h=12},

    {name='Spiraling Duck', pageNo=0, x=31, y=18, w=13, h=13},


    {name='Basic Movement', pageNo=0, x=210, y=0, w=15, h=13},
    {name='Extra Dots', pageNo=0, x=225, y=2, w=11, h=3},

    {name='Treasure Room', pageNo=0, x=225, y=5, w=11, h=12},

    -- the random room is stored in the bottom right corner of the map
    {
        name = 'Random Room', --to be overwritten
        pageNo = 0, -- fixed
        x = RANDOM_ROOM_TILE_X, -- bottom corner (fixed)
        y = RANDOM_ROOM_TILE_Y, -- bottom corner (fixed)
        w = ROOM_MAX_WIDTH,     -- overwrite when randomly generating
        h = ROOM_MAX_HEIGHT,    -- overwrite when randomly generating
    }
}

---@type integer
RandomMapIndex = #MapRooms

---@type integer
TreasureRoomIndex = RandomMapIndex - 1

---@type Level[]
Levels = {
    {
        name='Novitiate Halls',
        bgm=Songs.Bgm3,
        rooms = {1, 2, 3, 4, 5, 6, 7, 8}
    },

    {
        name='Circuitor Quarters',
        bgm=Songs.Bgm2,
        rooms = {9}
    },

    {
        name='How to Play',
        bgm=Songs.HowToPlay,
        rooms = {#MapRooms - 3, #MapRooms - 2},
        specialCategory='how-to-play'
    },

    {
        name='Random Room(s)',
        rooms = {RandomMapIndex},
        bgm=Songs.Bgm1,
        specialCategory='random',
        seed=42
    }
}

HowToPlayLevelIndex = #Levels - 1
RandomLevelIndex = #Levels

LevelBgms = {
    Songs.Bgm1,
    Songs.Bgm2,
    Songs.Bgm3,
    Songs.Bgm4
}

-- transition distribution for new random room tiles.
RandomTx = {
    forward = 100,
    left = 40,
    right = 40,
    back = 1,
}

-- RNG penalty factor for hugging an existing path
PATH_HUG_PEN = 0.75
-- RNG penalty factor for making floor tiles from diode3s
MAKE_FLOOR_PEN = 0.1

---@alias RangeInc {lo: integer, hi: integer} 

-- Difficulty is the length of the puzzle
---@type table<string, RangeInc>
RandomDiff = {
    Easy = {lo=30, hi=49},
    Medium = {lo=50, hi=99},
    Hard = {lo=100, hi=149},
    Dire = {lo=150, hi=250}
}

---@alias Dir [integer, integer]
---@type table<string, Dir>
Dirs = {
    N = {0, -1},
    E = {1, 0},
    S = {0, 1},
    W = {-1, 0}
}

DirsArr = {
    {0, -1},
    {1, 0},
    {0, 1},
    {-1, 0}
}

---@param dir Dir
---@return Dir
function RotLeft(dir)
    return {dir[2], -dir[1]}
end

---@param dir Dir
---@return Dir
function RotRight(dir)
    return {-dir[2], dir[1]}
end

---@param seed integer|string
---@return nil
function GenerateRandomRoom(seed, lenRange)
    local roomInfo = MapRooms[RandomMapIndex]
    if type(seed) == 'number' then
        roomInfo.name = string.format('Random %x', seed)
        math.randomseed(seed)
    elseif type(seed) == 'string' then
        error('for now, seed must be number. later hash it.')
    end
    local pathLen = math.random(lenRange.lo, lenRange.hi)

    local tlx = RANDOM_ROOM_TILE_X
    local tly = RANDOM_ROOM_TILE_Y

    -- touch count array. Will be used to generate map tiles later.
    local diodes = {}
    for r=1,ROOM_MAX_HEIGHT do
        diodes[r] = {}
        for c=1,ROOM_MAX_WIDTH do
            diodes[r][c] = 0
        end
    end

    local startCol = math.random(2, ROOM_MAX_WIDTH - 1)
    local startRow = math.random(2, ROOM_MAX_HEIGHT - 1)

    local minRow = startRow
    local minCol = startCol
    local maxRow = startRow
    local maxCol = startCol

    local curCol = startCol
    local curRow = startRow
    ---@type Dir
    local curDir = DirsArr[math.random(1,4)]

    for _=1,pathLen do
        diodes[curRow][curCol] = math.min(diodes[curRow][curCol] + 1, 4)

        local forwardDir = curDir
        local leftDir = RotLeft(curDir)
        local rightDir = RotRight(curDir)
        local backDir = RotLeft(leftDir)

        local forwardPos = {curCol + forwardDir[1], curRow + forwardDir[2]}
        local leftPos = {curCol + leftDir[1], curRow + leftDir[2]}
        local rightPos = {curCol + rightDir[1], curRow + rightDir[2]}
        local backPos = {curCol + backDir[1], curRow + backDir[2]}

        local forwardInBounds =
            forwardPos[1] >= 2 and forwardPos[1] <= ROOM_MAX_WIDTH - 1 and
            forwardPos[2] >= 2 and forwardPos[2] <= ROOM_MAX_HEIGHT - 1 and
            not (forwardPos[1] == startCol and forwardPos[2] == startRow)
        local leftInBounds =
            leftPos[1] >= 2 and leftPos[1] <= ROOM_MAX_WIDTH - 1 and
            leftPos[2] >= 2 and leftPos[2] <= ROOM_MAX_HEIGHT - 1 and
            not (leftPos[1] == startCol and leftPos[2] == startRow)
        local rightInBounds =
            rightPos[1] >= 2 and rightPos[1] <= ROOM_MAX_WIDTH - 1 and
            rightPos[2] >= 2 and rightPos[2] <= ROOM_MAX_HEIGHT - 1 and
            not (rightPos[1] == startCol and rightPos[2] == startRow)
        local backInBounds =
            backPos[1] >= 2 and backPos[1] <= ROOM_MAX_WIDTH - 1 and
            backPos[2] >= 2 and backPos[2] <= ROOM_MAX_HEIGHT - 1 and
            not (backPos[1] == startCol and backPos[2] == startRow)

        local leftNeigh = diodes[leftPos[2]][leftPos[1]] > 0
        local rightNeigh = diodes[rightPos[2]][rightPos[1]] > 0
        local backNeigh = diodes[backPos[2]][backPos[1]] > 0

        local forwardWeight = (forwardInBounds and 1 or 0) * RandomTx.forward
        local leftWeight = (leftInBounds and 1 or 0) * RandomTx.left
        local rightWeight = (rightInBounds and 1 or 0) * RandomTx.right
        local backWeight = (backInBounds and 1 or 0) * RandomTx.back

        if diodes[forwardPos[2]][forwardPos[1]] >= 5 then
            forwardWeight = forwardWeight * MAKE_FLOOR_PEN
        end
        if diodes[leftPos[2]][leftPos[1]] >= 5 then
            leftWeight = leftWeight * MAKE_FLOOR_PEN
        end
        if diodes[rightPos[2]][rightPos[1]] >= 5 then
            rightWeight = rightWeight * MAKE_FLOOR_PEN
        end
        if diodes[backPos[2]][backPos[1]] >= 5 then
            backWeight = backWeight * MAKE_FLOOR_PEN
        end

        if leftNeigh then
            leftWeight = leftWeight * PATH_HUG_PEN
        end
        if rightNeigh then
            rightWeight = rightWeight * PATH_HUG_PEN
        end
        if backNeigh then
            backWeight = backWeight * PATH_HUG_PEN
        end

        local total = forwardWeight + leftWeight + rightWeight + backWeight

        -- the only way this could happen is if the current tile is blocked on
        -- all sides. but even in a corner with the teleporter next to it there
        -- is still a way back.
        Inv(total > 0, "no move possible")

        local randomStep = math.random() * total
        if randomStep < forwardWeight then
            curCol = forwardPos[1]
            curRow = forwardPos[2]
        elseif randomStep < forwardWeight + leftWeight then
            curCol = leftPos[1]
            curRow = leftPos[2]
            curDir = RotLeft(curDir)
        elseif randomStep < forwardWeight + leftWeight + rightWeight then
            curCol = rightPos[1]
            curRow = rightPos[2]
            curDir = RotRight(curDir)
        else
            curCol = backPos[1]
            curRow = backPos[2]
            curDir = RotLeft(curDir)
            curDir = RotLeft(curDir)
        end

        minRow = math.min(minRow, curRow)
        minCol = math.min(minCol, curCol)
        maxRow = math.max(maxRow, curRow)
        maxCol = math.max(maxCol, curCol)
    end

    -- record room information
    roomInfo.x = tlx + minCol - 1 -- min col is 1 indexed, so subtract 1
    roomInfo.y = tly + minRow - 1 -- ditto
    roomInfo.w = maxCol - minCol + 1
    roomInfo.h = maxRow - minRow + 1

    -- construct a room
    local room = Room.new(roomInfo.name, roomInfo.w, roomInfo.h)
    for r=1, roomInfo.h do
        for c=1, roomInfo.w do
            -- subtract the bounding box from the original diode grid
            -- to map to tiles in the room structure
            local count = diodes[minRow + r - 1][minCol + c - 1]
            local tile =
                (count == 0) and TileType.Empty or
                (count == 1) and TileType.Diode1 or
                (count == 2) and TileType.Diode2 or
                (count == 3) and TileType.Diode3 or
                (count == 4) and TileType.Diode4 or
                (count == 5) and TileType.Diode5 or
                TileType.Floor
            room:setCell(c, r, tile)
        end
    end

    -- set the start and finish
    room:setCell(startCol - minCol + 1, startRow - minRow + 1, TileType.Start)
    room:setCell(curCol - minCol + 1, curRow - minRow + 1, TileType.Exit)

    -- future: snazz the room up?

    room:render(roomInfo.x, roomInfo.y)
end


function GenerateRandomLevel(seed)
    Inv(type(seed) == 'number', "seed must be number for now")
    math.randomseed(seed)

    local randLevel = Levels[RandomLevelIndex]
    randLevel.rooms = {
        RandomMapIndex,
        RandomMapIndex,
        RandomMapIndex,
        RandomMapIndex
    }
    randLevel.bgm = LevelBgms[math.random(1, #LevelBgms)]
    randLevel.seed = seed
end


---@param n integer
---@return Room
function LoadMapRoom(n)
    local info = MapRooms[n]
    Inv(info ~= nil, "room not found")
    Inv(Pager.pageStates[PageIds.Map + 1] == info.pageNo, 'wrong page loaded for room')
    return Room.fromMap(info.name, info.x, info.y, info.w, info.h)
end

SFX_MAX_VOL = 15
SfxChannel = 3

Sfx = {
    DiodeOn = 51,
    Step = 51,
    Zap = 50,
    TeleporterActive = 52,
    Spawn = 53,
    Leave = 54,
    Brandish = 54,
    Crouch = 55,
}

---@type table<TileType, integer>
FootFall = {
    [TileType.Floor] = 49,
    [TileType.Diode1] = 48,
    [TileType.Diode2] = 48,
    [TileType.Diode3] = 48,
}


---@class AnimBase
---@field sprId integer
---@field offx number # relative to center
---@field offy number # relative to bottom-most tile center
---@field chroma number|nil
---@field flipX boolean|nil

---@class AnimDelta
---@field sprId integer|nil
---@field offx number|nil
---@field offy number|nil
---@field chroma number|nil
---@field flipX boolean|nil

---@class AnimFrameDelta # changes to apply in current frame. Cannot remove fields.
---@field dur integer|nil # in ticks
---@field set table<string, AnimDelta>|nil # change base frame 

---@class AnimFrame
---@field dur integer
---@field bases table<string, AnimBase>

---@class Anim
---@field name string
---@field bases table<string, AnimBase>
---@field frames AnimFrame[]
---@field haltAtEnd boolean
---@field drawOrder string[]
Anim = {}


---@param name string
---@param bases table<string, AnimBase>
---@param deltas AnimFrameDelta[]
---@param defaultDur integer # the default frame duration
---@param haltAtEnd boolean|nil
---@param drawOrder string[]|nil
---@return Anim
function Anim.new(name, bases, deltas, defaultDur, haltAtEnd, drawOrder)
    local self = setmetatable({}, {__index = Anim})
    self.bases = bases
    self.name = name

    ---@type AnimFrame[]
    local frames = {}
    -- loop through frames and expand the delta encoding
    local curDur = defaultDur
    local curFrame = Clone(bases)
    for i=1, #deltas do
        Inv(curDur > 0, "anim: duration must exceed 0")
        local delta = deltas[i]
        if delta.dur ~= nil then
            curDur = delta.dur
        end
        if delta.set ~= nil then
            for partName, changes in pairs(delta.set) do
                local part = curFrame[partName]
                Inv(part ~= nil, 'anim: unknown part name in delta: ' .. partName)
                for key, val in pairs(changes) do
                    part[key] = val
                end
            end
        end
        table.insert(frames, {dur = curDur, bases = Clone(curFrame)})
    end

    self.frames = frames
    self.haltAtEnd = haltAtEnd or false

    if not drawOrder then
        self.drawOrder = {}
        for name, _ in pairs(bases) do
            table.insert(self.drawOrder, name)
        end
    else
        self.drawOrder = drawOrder
    end

    return self
end

---@type table<string, Anim>
Anims = {
    idleS = Anim.new(
        "idleS",
        {
            head = {
                sprId = 384,
                offx = 0,
                offy = 16,
                chroma = 0
            },
            body = {
                sprId = 400,
                offx = 0,
                offy = 8,
                chroma = 0,
            },
            ears = {
                sprId = 369,
                offx = 0,
                offy = 23,
                chroma = 0,
            }
        },
        {
            {},
            {
                set = {
                    body = {sprId = 433},
                    head = {offy = 15},
                    ears = {offy = 22}
                }
            }
        },
        30
    ),
    crouchS = Anim.new(
        "crouchS",
        {
            head = {
                sprId = 384,
                offx = 0,
                offy = 16,
                chroma = 0
            },
            body = {
                sprId = 400,
                offx = 0,
                offy = 8,
                chroma = 0,
            },
            ears = {
                sprId = 369,
                offx = 0,
                offy = 23,
                chroma = 0,
            }
        },
        {
            {},
            {
                set = {
                    head = {offy = 15},
                    ears = {offy = 22},
                    body = {sprId = 438},
                }
            },
            {
                set = {
                    head = {offy = 14},
                    ears = {offy = 21}
                }
            },
            {
                set = {
                    head = {offy = 13},
                    ears = {offy = 20}
                }
            },
            {
                set = {
                    head = {offy = 12},
                    ears = {offy = 19}
                }
            },
            {
                set = {
                    head = {offy = 11},
                    ears = {offy = 18},
                    body = {sprId = 439},
                }
            },
            {
                set = {
                    head = {offy = 10},
                    ears = {offy = 17},
                }
            },
            {
                set = {
                    head = {offy = 9},
                    ears = {offy = 16}
                }
            },
            {
                set = {
                    head = {offy = 8},
                    ears = {offy = 15}
                }
            }
        },
        2,
        true,
        {"body","head","ears"}
    )
    ,
    walkS = Anim.new(
        "walkS",
        {
            head = {
                sprId = 384,
                offx = 0,
                offy = 16,
                chroma = 0
            },
            body = {
                sprId = 400,
                offx = 0,
                offy = 8,
                chroma = 0
            },
            ears = {
                sprId = 368,
                offx = 0,
                offy = 23,
                chroma = 0
            }
        },
        {
            {},
            {
                set = {
                    head = {sprId = 385},
                    body = {sprId = 401, offy = 9},
                    ears = {sprId = 369},
                }
            },
            {
                set = {
                    head = {sprId = 384},
                    body = {sprId = 400, offy = 8},
                    ears = {sprId = 368},
                }
            },
            {
                set = {
                    head = {sprId = 385},
                    body = {sprId = 401, offy = 9, flipX = true},
                    ears = {sprId = 369},
                }
            }
        },
        10
    ),
    walkE = Anim.new(
        "walkE",
        {
            head = {
                sprId = 386,
                offx = 0,
                offy = 16,
                chroma = 0
            },
            body = {
                sprId = 402,
                offx = 0,
                offy = 8,
                chroma = 0
            },
            ears = {
                sprId = 370,
                offx = 0,
                offy = 23,
                chroma = 0
            }
        },
        {
            {},
            {
                set = {
                    head = {sprId = 387},
                    body = {sprId = 403, offy = 9},
                    ears = {sprId = 371},
                }
            },
            {
                set = {
                    head = {sprId = 386},
                    body = {sprId = 402, offy = 8},
                    ears = {sprId = 370},
                }
            },
            {
                set = {
                    head = {sprId = 387},
                    body = {sprId = 404, offy = 9},
                    ears = {sprId = 371},
                }
            }
        },
        10
    ),
    walkW = Anim.new(
        "walkW",
        {
            head = {
                sprId = 386,
                offx = 0,
                offy = 16,
                chroma = 0,
                flipX = true
            },
            body = {
                sprId = 402,
                offx = 0,
                offy = 8,
                chroma = 0,
                flipX = true
            },
            ears = {
                sprId = 370,
                offx = 0,
                offy = 23,
                chroma = 0,
                flipX = true
            }
        },
        {
            {},
            {
                set = {
                    head = {sprId = 387},
                    body = {sprId = 403, offy = 9},
                    ears = {sprId = 371},
                }
            },
            {
                set = {
                    head = {sprId = 386},
                    body = {sprId = 402, offy = 8},
                    ears = {sprId = 370},
                }
            },
            {
                set = {
                    head = {sprId = 387},
                    body = {sprId = 404, offy = 9},
                    ears = {sprId = 371},
                }
            }
        },
        10
    ),
    walkN = Anim.new(
        "walkN",
        {
            head = {
                sprId = 389,
                offx = 0,
                offy = 16,
                chroma = 0,
            },
            body = {
                sprId = 405,
                offx = 0,
                offy = 8,
                chroma = 0,
            },
            ears = {
                sprId = 373,
                offx = 0,
                offy = 23,
                chroma = 0,
            }
        },
        {
            {},
            {
                set = {
                    head = {sprId = 390},
                    body = {sprId = 406, offy = 9},
                    ears = {sprId = 374, offy = 24}
                }
            },
            {
                set = {
                    head = {sprId = 389},
                    body = {sprId = 405, offy = 8},
                    ears = {sprId = 373, offy = 23},
                }
            },
            {
                set = {
                    head = {sprId = 390},
                    body = {sprId = 406, offy = 9, flipX = true},
                    ears = {sprId = 374, offy = 24}
                }
            }
        },
        10
    ),
    die = Anim.new(
        "die",
        {
            head = {
                sprId = 416,
                offx = 0,
                offy = 16,
                chroma = 0
            },
            body = {
                sprId = 400,
                offx = 0,
                offy = 8,
                chroma = 0,
            },
            ears = {
                sprId = 368,
                offx = 0,
                offy = 23,
                chroma = 0,
            }
        },
        {
            {},
        },
        5
    ),
    leaveWarp = Anim.new(
        'leaveWarp',
        {
            hi = {
                sprId = 448,
                offx = 0,
                offy = 16,
                chroma = 0,
            },
            lo = {
                sprId = 464,
                offx = 0,
                offy = 8,
                chroma = 0
            }
        },
        {
            {},
            {
                set = {
                    hi = {sprId = 449},
                    lo = {sprId = 465}
                }
            },
            {
                set = {
                    hi = {sprId = 450},
                    lo = {sprId = 466}
                }
            },
            {
                set = {
                    hi = {sprId = 451},
                    lo = {sprId = 467}
                }
            }
        },
        5
    ),
    brandish = Anim.new(
        'brandish',
        {
            head = {
                sprId = 453,
                offx = 0,
                offy = 16,
                chroma = 0
            },
            body = {
                sprId = 469,
                offx = 0,
                offy = 8,
                chroma = 0,
            },
            ears = {
                sprId = 368,
                offx = 0,
                offy = 23,
                chroma = 0,
            },
        },
        {{}},
        5
    )
}

---@class AnimState
---@field anim Anim
---@field curFrame integer
---@field t integer
AnimState = {}

function AnimState.new(anim)
    local self = setmetatable({}, {__index = AnimState})
    self.anim = anim
    self.curFrame = 1
    self.t = 0
    return self
end

---@return nil
function AnimState:tick()
    local frame = self.anim.frames[self.curFrame]

    self.t = self.t + 1
    if self.t >= frame.dur then
        self.curFrame = self.curFrame + 1
        if self.curFrame > #self.anim.frames and not self.anim.haltAtEnd then
            self.curFrame = 1
        elseif self.curFrame > #self.anim.frames then
            self.curFrame = #self.anim.frames
        end
        self.t = 0
    end
end

---@return AnimFrame
function AnimState:currentFrameData()
    return self.anim.frames[self.curFrame]
end

---@class Slide
---@field sourceCol integer
---@field sourceRow integer
---@field destCol integer
---@field destRow integer
---@field t integer
---@field dur integer
Slide = {}

---@param sourceCol integer
---@param sourceRow integer
---@param destCol integer
---@param destRow integer
---@param dur integer
---@return Slide
function Slide.new(sourceCol, sourceRow, destCol, destRow, dur)
    local self = setmetatable({}, {__index = Slide})
    self.sourceCol = sourceCol
    self.sourceRow = sourceRow
    self.destCol = destCol
    self.destRow = destRow
    self.t = 0
    self.dur = dur
    self.retreat = false
    return self
end

---@return boolean
function Slide:finished()
    return self.t >= self.dur
end

---@return nil
function Slide:tick()
    if not self:finished() then
        self.t = self.t + 1
    end
end

---@return nil
function Slide:flip()
    self.sourceCol, self.destCol = self.destCol, self.sourceCol
    self.sourceRow, self.destRow = self.destRow, self.sourceRow
    self.t = self.dur - self.t
    self.retreat = not self.retreat
end

---@return number, number
function Slide:pos()
    Inv(self.dur > 0, "slide: zero duration is not allowed")
    Inv(self.t >= 0 and self.t <= self.dur, "slide: t out of bounds")
    local t = self.t / self.dur
    local col = self.sourceCol + (self.destCol - self.sourceCol) * t
    local row = self.sourceRow + (self.destRow - self.sourceRow) * t
    return col, row
end

---col offset, row offset (dest minus source)
---@return integer, integer
function Slide:dir()
    return self.destCol - self.sourceCol, self.destRow - self.sourceRow
end

---@class Entity
---@field col integer
---@field row integer
---@field w number # in tiles
---@field anim AnimState|nil
---@field slide Slide|nil
Entity = {}

---@param col integer
---@param row integer
---@param width number
---@return Entity
function Entity.new(col, row, width)
    local self = setmetatable({}, {__index = Entity})
    self.col = col
    self.row = row
    self.anim = nil
    self.w = width
    return self
end

function Entity:playAnim(anim)
    self.anim = AnimState.new(anim)
end

function Entity:tick()
    if self.anim then self.anim:tick() end
end

---@param destCol integer
---@param destRow integer
---@param dur integer
---@return nil
function Entity:startSlide(destCol, destRow, dur)
    self.slide = Slide.new(self.col, self.row, destCol, destRow, dur)
end

---@return number, number
function Entity:rowCol()
    local col, row
    if self.slide then
        col, row = self.slide:pos()
    else
        col, row = self.col, self.row
    end

    return col, row
end

---@param sx number # screenX
---@param sy number # screenY
---@return number, number
function Entity:baseTopLeftScreenCoords(sx, sy)
    local col, row = self:rowCol()
    local x = sx + (1 - self.w) * TILE_W / 2 + (col - 1) * TILE_W
    local y = sy - self.w * TILE_H / 2 + row * TILE_H
    return x, y
end

---@param sx number
---@param sy number
function Entity:draw(sx, sy)
    if not self.anim then return end
    local frameData = self.anim:currentFrameData()

    local entX, entY = self:baseTopLeftScreenCoords(sx, sy)

    for _, base in ipairs(self.anim.anim.drawOrder) do
        local base = frameData.bases[base]
        spr(
            base.sprId,
            entX + base.offx,
            entY - base.offy,
            base.chroma,
            1, base.flipX and 1 or 0
        )
    end
end

---@class AppState
AppState = {}

---@return nil
function AppState:enter()
end

--- called after enter, so enter can queue up state changes
---@return nil
function AppState:ready()

end

---@return nil
function AppState:leave()
end

---@return AppState|nil
function AppState:tick()
end

function AppState:draw()
end




---@class Rect
---@field x number
---@field y number
---@field w number
---@field h number
Rect = {}

---@param px number
---@param py number
---@param rect Rect
---@return boolean
function PointInRect(px, py, rect)
    return px >= rect.x and px <= rect.x + rect.w and py >= rect.y and py <= rect.y + rect.h
end

function DrawTextButton(brect, text, textColor, backColor, borderColor)
    rectb(brect.x, brect.y, brect.w, brect.h, borderColor)
    rect(brect.x, brect.y, brect.w, brect.h, backColor)
    print(text, brect.x + 1, brect.y + 1, textColor)
end

---@alias TextButton {text: string, rect: Rect}

INTRO_TEXT_PROGRAMS = {
    {
        {
            "Long ago, there was a powerful",
            "computer wizard, who created",
            "chips for the highest bidder."
        },
        {
            "He did not care if his creations",
            "were used for good or ill.",
            "He made many enemies in the land."
        },
    },
    {
        {
            "Worshipped and reviled, the Wizard left",
            "a fortune of RAM in a mausoleum with his",
            "remains, in case he could return..."
        },
        {
            "But he was forgotten, and time moved on.",
            "Only the devious traps he left behind",
            "survived."
        }
    },
    {
        {
            "One day, a clever archeologist learned",
            "of the wizard, his history, the",
            "mausoleum in the desert..."
        },
        {
            "...and the dynastic fortune of RAM",
            "modules, locked away behind traps."
        }
    },
    {
        {
            "One day, he sets out alone, seeking",
            "fortune in the buried tomb..."
        }
    }
}


---@class State_Intro : AppState
---@field phase integer
State_Intro = setmetatable({}, {__index = AppState})




---@alias MainMenuPhase 'title'|'campaign'

---@class State_MainMenu : AppState
---@field phase MainMenuPhase
---@field friendAnimT integer
---@field curSelected integer|nil
State_MainMenu = setmetatable({}, {__index = AppState})

TITLE_FRIEND_SPR = 10
TITLE_FRIEND_TW = 4
TITLE_FRIEND_TH = 7
TITLE_FRIEND_PX = 160
TITLE_FRIEND_PY = 50

TITLE_DIODE_SPR = 0
TITLE_DIODE_W = 5
TITLE_DIODE_H = 2
TITLE_DIODE_X = 16
TITLE_DIODE_Y = 16

TITLE_DUNGEON_SPR = 32
TITLE_DUNGEON_W = 9
TITLE_DUNGEON_H = 3
TITLE_DUNGEON_X = TITLE_DIODE_X + (TITLE_DIODE_W + 1) * TILE_W
TITLE_DUNGEON_Y = TITLE_DIODE_Y

TITLE_TM_SPR = 23
TITLE_TM_X = TITLE_DUNGEON_X + TITLE_DUNGEON_W * TILE_W
TITLE_TM_Y = TITLE_DUNGEON_Y - 2

---@type integer[]
TITLE_FRIEND_FRAMES = {
    256,
    260,
    264,
    --268,
    368,
    372,
}

TITLE_FRIEND_HAT_YOFFS = {
    -1,
    0,
    -1,
    --
    0,
    -1,
}

TITLE_FRIEND_FPS = 5
TITLE_FRIEND_SPF = 1 / TITLE_FRIEND_FPS
TITLE_FRIEND_TICKS_PER_FRAME = TITLE_FRIEND_SPF * 60
TITLE_FRIEND_ANIM_PHASE = (#TITLE_FRIEND_FRAMES - 1) * TITLE_FRIEND_TICKS_PER_FRAME

TITLE_FRIEND_HAT_SPR = 133
TITLE_FRIEND_HAT_TW = 4
TITLE_FRIEND_HAT_TH = 4
TITLE_FRIEND_HAT_OFFX = -8
TITLE_FRIEND_HAT_OFFY = -8

TITLE_TILE_PAGE = 1

TITLE_WALL_SPR = 192
TITLE_WALL_TW = 4
TITLE_WALL_TH = 4
TITLE_WALL_PW = TITLE_WALL_TW * 8
TITLE_WALL_PH = TITLE_WALL_TH * 8
TITLE_WALL_V_T = 96
TITLE_WALL_U_L = 0
TITLE_WALL_V_B = 128
TITLE_WALL_U_R = 32

TITLE_WALL_TL_X, TITLE_WALL_TL_Y = 146, 72
TITLE_FAR_PLANE = 20
TITLE_WALL_BACK_DIST = 16
TITLE_WALL_FRONT_HEIGHT = 100
TITLE_WALL_BACK_HEIGHT = TITLE_WALL_FRONT_HEIGHT / TITLE_WALL_BACK_DIST
TITLE_WALL_FRONT_DIST = 1
TITLE_NEAR_PLANE = 0
TITLE_WALL_DEPTH = TITLE_FAR_PLANE - TITLE_NEAR_PLANE
TITLE_WALL_BL_X, TITLE_WALL_BL_Y =
    TITLE_WALL_TL_X,
    TITLE_WALL_TL_Y + TITLE_WALL_BACK_HEIGHT
TITLE_WALL_TR_X, TITLE_WALL_TR_Y = 240, 0
TITLE_WALL_BR_X, TITLE_WALL_BR_Y = TITLE_WALL_TR_X,
    TITLE_WALL_TR_Y + TITLE_WALL_FRONT_HEIGHT

TITLE_WALL_N_TEXTURE_SLICES = 16
TITLE_WALL_SLICE_DEPTH = (TITLE_WALL_BACK_DIST - TITLE_WALL_FRONT_DIST) / TITLE_WALL_N_TEXTURE_SLICES
TITLE_WALL_D_PER_TICK = TITLE_WALL_SLICE_DEPTH / TITLE_FRIEND_ANIM_PHASE

TITLE_FLOOR_SLICE_DEPTH = TITLE_WALL_SLICE_DEPTH / 2
TITLE_FLOOR_BACK_WIDTH = TITLE_WALL_BACK_HEIGHT / 2
TITLE_FLOOR_FRONT_WIDTH = TITLE_WALL_FRONT_HEIGHT / 2

-- confusing name warning: BL and BR refer to bottom left and right for walls
-- but for floors they refer to back left and right. Because I was thinking about
-- the problem differently when I named them.
TITLE_FLOOR_X_OFF = -10
TITLE_FLOOR_BR_X = TITLE_WALL_BL_X - TITLE_FLOOR_BACK_WIDTH / 2 + TITLE_FLOOR_X_OFF
TITLE_FLOOR_BL_X = TITLE_WALL_BL_X - TITLE_FLOOR_BACK_WIDTH + TITLE_FLOOR_X_OFF
TITLE_FLOOR_FR_X = TITLE_WALL_BR_X - TITLE_FLOOR_FRONT_WIDTH / 2 + TITLE_FLOOR_X_OFF
TITLE_FLOOR_FL_X = TITLE_WALL_BL_X - TITLE_FLOOR_FRONT_WIDTH + TITLE_FLOOR_X_OFF
TITLE_FLOOR_BACK_DIST = TITLE_WALL_BACK_DIST
TITLE_FLOOR_FRONT_DIST = TITLE_WALL_FRONT_DIST
TITLE_FLOOR_DEPTH = TITLE_FLOOR_BACK_DIST - TITLE_FLOOR_FRONT_DIST
TITLE_N_FLOOR_TILES = 30 -- only half of these are drawn, the rest are gaps
TITLE_N_FLOOR_TILE_DEPTH = TITLE_FLOOR_DEPTH / TITLE_N_FLOOR_TILES
TITLE_FLOOR_ON_DEPTH = 2.7 -- turn on at this depth

TITLE_TEXT_X = 24
TITLE_TEXT_Y = 20

TITLE_BUTTONS_X = 20
TITLE_BUTTONS_Y = 60

TITLE_BUTTON_W = 80
TITLE_BUTTON_H = 8

TITLE_HOW_TO_PLAY_BUTTON = 1
TITLE_CAMPAIGN_BUTTON = 2
TITLE_RANDOM_LEVEL_BUTTON = 3
TITLE_ENDLESS_BUTTON = 4
TITLE_CONTROL_MODE_BUTTON = 5

TITLE_HOW_TO_PLAY_TEXT = 'How to Play'
TITLE_CAMPAIGN_TEXT = 'Campaign'
TITLE_RANDOM_LEVEL_TEXT = 'Random Level'
TITLE_ENDLESS_TEXT = 'Endless'
TITLE_CONTROL_MODE_BASE_TEXT = 'Control Mode: '


---@type TextButton[]
TITLE_BUTTONS = {
    {text = TITLE_HOW_TO_PLAY_TEXT, rect ={x = TITLE_BUTTONS_X, y = TITLE_BUTTONS_Y, w = TITLE_BUTTON_W, h = TITLE_BUTTON_H}},
    {text = TITLE_CAMPAIGN_TEXT, rect = {x = TITLE_BUTTONS_X, y = TITLE_BUTTONS_Y + 12, w = TITLE_BUTTON_W, h = TITLE_BUTTON_H}},
    {text = TITLE_RANDOM_LEVEL_TEXT, rect = {x = TITLE_BUTTONS_X, y = TITLE_BUTTONS_Y + 24, w = TITLE_BUTTON_W, h = TITLE_BUTTON_H}},
    {text = TITLE_ENDLESS_TEXT, rect = {x = TITLE_BUTTONS_X, y = TITLE_BUTTONS_Y + 36, w = TITLE_BUTTON_W, h = TITLE_BUTTON_H}},
    {text = TITLE_CONTROL_MODE_BASE_TEXT, rect = {x = TITLE_BUTTONS_X, y = TITLE_BUTTONS_Y + 48, w = TITLE_BUTTON_W + 64, h = TITLE_BUTTON_H}},
}

assert(TITLE_BUTTONS[TITLE_HOW_TO_PLAY_BUTTON].text == TITLE_HOW_TO_PLAY_TEXT)
assert(TITLE_BUTTONS[TITLE_CAMPAIGN_BUTTON].text == TITLE_CAMPAIGN_TEXT)
assert(TITLE_BUTTONS[TITLE_RANDOM_LEVEL_BUTTON].text == TITLE_RANDOM_LEVEL_TEXT)
assert(TITLE_BUTTONS[TITLE_ENDLESS_BUTTON].text == TITLE_ENDLESS_TEXT)
assert(TITLE_BUTTONS[TITLE_CONTROL_MODE_BUTTON].text == TITLE_CONTROL_MODE_BASE_TEXT)

function NextDisplayMode()
    if KeyDisplayMode == KeyDisplayCode.keyboard then KeyDisplayMode = KeyDisplayCode.gamepad
    elseif KeyDisplayMode == KeyDisplayCode.gamepad then KeyDisplayMode = KeyDisplayCode.touch
    else KeyDisplayMode = KeyDisplayCode.keyboard end
end

PMEM_ADDR = 0x14004
function SaveKeyDisplayMode()
    poke(PMEM_ADDR, KeyDisplayMode)
end

function LoadKeyDisplayMode()
    KeyDisplayMode = peek(PMEM_ADDR)
end

function State_MainMenu.new()
    local self = setmetatable({}, {__index = State_MainMenu})

    self.friendAnimT = 0
    self.curSelected = 1
    self.phase = 'title'

    return self
end

function State_MainMenu:enter()
    self.phase = 'title'
    GenerateRandomLevel(math.random(0xFFFF))

    Pager.sync(PageMasks.Tiles | PageMasks.Sprites, TITLE_TILE_PAGE, false)
    QueueSong(Songs.Title)

    LoadKeyDisplayMode()
end

function State_MainMenu:leave()
end

---@return integer|nil
function TitleWhichButtonHovered()
    for i,b in ipairs(TITLE_BUTTONS) do
        if PointInRect(MouseX, MouseY, b.rect) then return i end
    end
end

---@return State_InGame|nil
function State_MainMenu:tickTitle()
    if not self.curSelected and btnp() then
       self.curSelected = 1
    end
    if btnp(Buttons.Up) then self.curSelected = self.curSelected - 1 end
    if btnp(Buttons.Down) then self.curSelected = self.curSelected + 1 end
    if self.curSelected < 1 then self.curSelected = #TITLE_BUTTONS end
    if self.curSelected > #TITLE_BUTTONS then self.curSelected = 1 end
    self.curSelected = TitleWhichButtonHovered() or self.curSelected

    if MouseLeftJustReleased or btnp(Buttons.A) or btnp(Buttons.X) then
        if self.curSelected == TITLE_HOW_TO_PLAY_BUTTON then
            return State_InGame.new(Levels[HowToPlayLevelIndex])
        end
        if self.curSelected == TITLE_RANDOM_LEVEL_BUTTON then
            return State_InGame.new(Levels[RandomLevelIndex])
        end
        if self.curSelected == TITLE_CAMPAIGN_BUTTON then
            assert(false, 'not implemented yet')
        end
        if self.curSelected == TITLE_ENDLESS_BUTTON then
            assert(false, 'not implemented yet')
        end
        if self.curSelected == TITLE_CONTROL_MODE_BUTTON then
            NextDisplayMode()
        end
    end
end

---@return State_InGame|nil
function State_MainMenu:tickCampaign()
end

---@return State_InGame|nil
function State_MainMenu:tick()
    self.friendAnimT = (self.friendAnimT + 1) % TITLE_FRIEND_ANIM_PHASE

    if self.phase == 'title' then return self:tickTitle()
    elseif self.phase == 'campaign' then return self:tickCampaign() end
end

TITLE_WALL_WIDTH = TITLE_WALL_TR_X - TITLE_WALL_TL_X
TITLE_WALL_TOP_HEIGHT = -TITLE_WALL_TR_Y + TITLE_WALL_TL_Y
TITLE_WALL_BOT_HEIGHT = TITLE_WALL_BR_Y - TITLE_WALL_BL_Y
TITLE_WALL_FAR_INV = 1 / TITLE_WALL_BACK_DIST
TITLE_WALL_NEAR_INV = 1 / TITLE_WALL_FRONT_DIST
TITLE_WALL_INV_DIST = TITLE_WALL_NEAR_INV - TITLE_WALL_FAR_INV

---Draw a wall slice with the given near and far depth and proportion of uv
---coordinates
---@param farDepth number
---@param nearDepth number
---@param us number|nil # proportion of UV coordinates (default 100%)
function DrawWallSlice(farDepth, nearDepth, us)
    us = us or 1.0
    local qFar = 1 / farDepth
    local qNear = 1 / nearDepth
    local alphaFar = (qFar - TITLE_WALL_FAR_INV) / TITLE_WALL_INV_DIST
    local alphaNear = (qNear - TITLE_WALL_FAR_INV) / TITLE_WALL_INV_DIST

    local left = TITLE_WALL_TL_X + TITLE_WALL_WIDTH * alphaFar
    local right = TITLE_WALL_TL_X + TITLE_WALL_WIDTH * alphaNear
    local tly = TITLE_WALL_TL_Y - TITLE_WALL_TOP_HEIGHT * alphaFar
    local bly = TITLE_WALL_BL_Y + TITLE_WALL_BOT_HEIGHT * alphaFar
    local try = TITLE_WALL_TL_Y - TITLE_WALL_TOP_HEIGHT * alphaNear
    local bry = TITLE_WALL_BL_Y + TITLE_WALL_BOT_HEIGHT * alphaNear

    local dFar = 1 / alphaFar
    local dNear = 1 / alphaNear

    local leftU = 0
    local rightU = us * TITLE_WALL_PW

    ttri(
        left, tly,
        left, bly,
        right, try,
        leftU, TITLE_WALL_V_T,
        leftU, TITLE_WALL_V_B,
        rightU, TITLE_WALL_V_T,
        0, 16,
        dFar, dFar, dNear
    )

    ttri(
        left, bly,
        right, bry,
        right, try,
        leftU, TITLE_WALL_V_B,
        rightU, TITLE_WALL_V_B,
        rightU, TITLE_WALL_V_T,
        0, 16,
        dFar, dNear, dNear
    )
end


TITLE_FLOOR_INV_BACK = 1 / TITLE_FLOOR_BACK_DIST
TITLE_FLOOR_INV_FRONT = 1 / TITLE_FLOOR_FRONT_DIST
TITLE_FLOOR_INV_DIST = TITLE_FLOOR_INV_FRONT - TITLE_FLOOR_INV_BACK
TITLE_FLOOR_TOP = TITLE_WALL_BL_Y
TITLE_FLOOR_BOT = TITLE_WALL_BR_Y

---@param farDepth number
---@param nearDepth number
---@param color integer
function DrawFloorTile(farDepth, nearDepth, color)
    local qNear = 1 / nearDepth
    local qFar = 1 / farDepth
    local alphaNear = (qNear - TITLE_FLOOR_INV_BACK) / TITLE_FLOOR_INV_DIST
    local alphaFar = (qFar - TITLE_FLOOR_INV_BACK) / TITLE_FLOOR_INV_DIST
    -- y vals
    local top = TITLE_FLOOR_TOP + alphaFar * TITLE_WALL_BL_Y
    local bot = TITLE_FLOOR_TOP + alphaNear * TITLE_WALL_BL_Y
    -- back x values (blx = back-left x, brx = back-right x)
    local blx = TITLE_FLOOR_BL_X + alphaFar * TITLE_FLOOR_FL_X
    local brx = TITLE_FLOOR_BR_X + alphaFar * TITLE_FLOOR_FR_X
    -- front x values
    local flx = TITLE_FLOOR_BL_X + alphaNear * TITLE_FLOOR_FL_X
    local frx = TITLE_FLOOR_BR_X + alphaNear * TITLE_FLOOR_FR_X

    tri(blx, top, brx, top, flx, bot, color)
    tri(flx, bot, brx, top, frx, bot, color)
end


function State_MainMenu:draw()
    -- split wall into slices for texture repetition
    local dOff = TITLE_WALL_D_PER_TICK * self.friendAnimT + 0.01

    -- draw partial wall slice
    local partialFar = TITLE_WALL_FRONT_DIST + dOff
    local partialNear = TITLE_WALL_FRONT_DIST + 0.01
    local partialWidthProp = (partialFar - partialNear) / TITLE_WALL_SLICE_DEPTH

    DrawWallSlice(partialFar, partialNear, partialWidthProp)

    for slice=1,TITLE_WALL_N_TEXTURE_SLICES do
        local dSliceFar = TITLE_WALL_SLICE_DEPTH * (TITLE_WALL_N_TEXTURE_SLICES - slice + 1) + TITLE_WALL_FRONT_DIST + dOff
        DrawWallSlice(dSliceFar, dSliceFar - TITLE_WALL_SLICE_DEPTH)
    end

    for tile=1, TITLE_N_FLOOR_TILES do
        if tile % 2 == 0 then
            local color = Pal.DrkGray

            local farDepth = tile * TITLE_N_FLOOR_TILE_DEPTH + dOff
            local nearDepth = farDepth - TITLE_N_FLOOR_TILE_DEPTH

            if farDepth > TITLE_FLOOR_ON_DEPTH then color = Pal.White end

            DrawFloorTile(farDepth, nearDepth, color)
        end
    end

    local friendFrame = math.min(#TITLE_FRIEND_FRAMES - 1, self.friendAnimT // TITLE_FRIEND_TICKS_PER_FRAME) + 1
    local friendFrameSpr = TITLE_FRIEND_FRAMES[friendFrame]

    spr(friendFrameSpr, TITLE_FRIEND_PX, TITLE_FRIEND_PY,
        Pal.Black, 1, 0, 0, TITLE_FRIEND_TW, TITLE_FRIEND_TH)
    spr(TITLE_FRIEND_HAT_SPR,
        TITLE_FRIEND_PX + TITLE_FRIEND_HAT_OFFX,
        TITLE_FRIEND_PY + TITLE_FRIEND_HAT_OFFY + TITLE_FRIEND_HAT_YOFFS[friendFrame],
        Pal.Black, 1, 0, 0, TITLE_FRIEND_HAT_TW, TITLE_FRIEND_HAT_TH)


    spr(TITLE_DIODE_SPR, TITLE_DIODE_X, TITLE_DIODE_Y,
        Pal.Black, 1, 0, 0, TITLE_DIODE_W, TITLE_DIODE_H)
    spr(TITLE_DUNGEON_SPR, TITLE_DUNGEON_X, TITLE_DUNGEON_Y,
        Pal.Black, 1, 0, 0, TITLE_DUNGEON_W, TITLE_DUNGEON_H)
    spr(TITLE_TM_SPR, TITLE_TM_X, TITLE_TM_Y,
        Pal.Black, 1, 0, 0, 1, 1)


    for i,b in ipairs(TITLE_BUTTONS) do
        local backColor = Pal.Black
        local textColor = Pal.White
        if self.curSelected == i then
            backColor = Pal.Gray
            textColor = Pal.Yellow
        end
        local text = b.text
        if i == TITLE_CONTROL_MODE_BUTTON then
            if KeyDisplayMode == KeyDisplayCode.keyboard then
                text = text .. 'Keyboard'
            elseif KeyDisplayMode == KeyDisplayCode.gamepad then
                text = text .. 'Gamepad'
            else
                text = text .. 'Touch/Mouse'
            end

            SaveKeyDisplayMode()
        end
        DrawTextButton(b.rect, text, textColor, backColor, Pal.White)
    end
end

---@class Message
---@field text Text
---@field timeLeft integer
---@field color integer

---@type table<string, Message>
Messages = {
    Ouch = {text=Text.new("Ouch!"), timeLeft=60, color=Pal.Yellow},
    NotActive = {
        text=Text.new('Activate all diodes!'),
        timeLeft=60, color=Pal.Yellow
    }
}
---@alias Phase 'playing'|'dying'|'spawning'|'leaving'|'debrief'|'brandishing'


DIALOG_HOW_TO_PLAY = {
    {
        "Welcome to Diode Dungeon!",
        "Tap the screen, or press any key/button",
        "To advance through these text boxes."
    },
    {
        "Move with the arrow keys, directional",
        "buttons, or tap/click the screen edge ",
        "at the direction you want to move."
    }
}

DIALOG_HOW_TO_PLAY_2 = {
    {
        "You just turned on a diode!",
        "The goal is to turn them all on.",
        "There are three in this room."
    },
    {
        "Once a diode is all-the-way on,",
        "don't step on it again: you'll regret it!",
        "(or do it and see what happens)"
    }
}

DIALOG_HOW_TO_PLAY_3 = {
    {
        "Once you activate all the diodes,",
        "the teleporter turns on!",
        "Go into it to finish the room."
    }
}

DIALOG_HOW_TO_PLAY_OUCH = {
    {
        "Ouch! You just stepped on a",
        "bright diode! Now the level",
        "Has reset and my antennae are twitching!"
    },
    {
        "Try to avoid doing that from now on!",
        "Of course, sometimes you might have",
        "no choice but to restart..."
    }
}

-- room 2
DIALOG_HOW_TO_PLAY_4 = {
    {
        "Some diodes require more than one",
        "touch to be fully activated."
    },
    {
        "The number of dots on the diode is",
        "the number of extra touches it needs."
    },
    {
        "Don't worry! It's safe to step on a",
        "diode, as long as it's not fully",
        "bright!"
    },
    {
        "As before, light up all the diodes",
        "to their maximum brightness to finish",
        "the room!"
    }
}

-- treasure room
DIALOG_HOW_TO_PLAY_TREASURE = {
    {
        "This is the treasure room!",
        "It has a precious RAM module.",
        "Take it as your just reward!"
    }
}

---@class HowToPlayState
---@field step 'entering'|'entered'|'first-touch'|'first-clear'|'level-2'|'done'|'finished2'
---@field ouch boolean

---@class State_InGame : AppState
---@field room Room
---@field sx number
---@field sy number
---@field level Level
---@field levelNameText Text
---@field roomNo integer
---@field friend Entity
---@field phase Phase
---@field phaseTime integer
---@field attemptTime integer
---@field roomTime integer
---@field levelTime integer
---@field teleporterActiveTime integer|nil
---@field teleporterWarp Entity
---@field message Message|nil
---@field levelRestarts integer
---@field roomRestarts integer
---@field touchCount integer
---@field howToPlay HowToPlayState|nil
State_InGame = setmetatable({}, {__index = AppState})

STATUS_H = TILE_H

INGAME_TILE_PAGE = 0

PAL_MAP_IDENTITY = {
    [0] = 0,    [1] = 1,    [2] = 2,    [3] = 3,
    [4] = 4,    [5] = 5,    [6] = 6,    [7] = 7,
    [8] = 8,    [9] = 9,    [10] = 10,  [11] = 11,
    [12] = 12,  [13] = 13,  [14] = 14,  [15] = 15,
}

PAL_MAP_SHOCKING = {}
for i=0, 15 do
    PAL_MAP_SHOCKING[i] = Pal.White
end
PAL_MAP_SHOCKING[Pal.White] = Pal.Black

INGAME_SPR_RAM = 240

---@param level Level
---@return State_InGame
function State_InGame.new(level)
    local self = setmetatable({}, {__index = State_InGame})
    self.level = level
    self.levelTime = 0
    self.levelNameText = Text.new(level.name)
    self.roomNo = 0
    self.levelRestarts = 0
    self.roomRestarts = 0
    self.touchCount = 0
    self.howToPlay = nil
    self.phase = 'playing'

    if self.level.specialCategory == 'how-to-play' then
        self.howToPlay = {step = 'entering', ouch = false}
    end

    self:nextRoomOrFinishLevel()
    self:startSpawning()
    self:nowEntering()

    return self
end

function State_InGame:resetRoom()
    self.room = LoadMapRoom(self:curRoomNo())
    local tlx, tly = ScreenCoords(0, 0)
    self.room:render(tlx, tly)
    self.friend = Entity.new(self.room.startCol, self.room.startRow, 1)
    self.phaseTime = 0
    self.teleporterActiveTime = nil
    if self.room.treasurePos then
        local treasureCol, treasureRow = table.unpack(self.room.treasurePos)
        self.teleporterWarp = Entity.new(treasureCol, treasureRow, 1)
    else
        self.teleporterWarp = Entity.new(self.room.exitCol, self.room.exitRow, 1)
    end

    local roomPixW = self.room.w * TILE_W
    local roomPixH = self.room.h * TILE_H
    self.sx = (SCRN_W_px - roomPixW) / 2
    self.sy = (SCRN_H_px - roomPixH - STATUS_H) / 2
end

local DiffOrder = {
    RandomDiff.Easy,
    RandomDiff.Medium,
    RandomDiff.Hard,
    RandomDiff.Dire
}

local DiffNames = {
    'Easy',
    'Med.',
    'Hard',
    'Dire'
}

TUTORIAL_DIALOGRECT = {x = TILE_W, y = 92, w = SCRN_W_px - 2 * TILE_W, h = 32}

function State_InGame:curRoomNo()
    local absoluteRoomNo
    if self.roomNo > #self.level.rooms then
        absoluteRoomNo = TreasureRoomIndex
    else
        absoluteRoomNo = self.level.rooms[self.roomNo]
    end
    return absoluteRoomNo
end

---@return AppState|nil
function State_InGame:nextRoomOrFinishLevel()
    self.touchCount = self.touchCount +
        (self.room and (self.room.maxTouches - self.room.touchesLeft) or 0)
        self.roomTime = 0

        if self:curRoomNo() == TreasureRoomIndex then
            return State_LevelComplete.new(
                self.level.name,
                self.levelTime,
                self.touchCount,
                self.levelRestarts
            )
        end
        self.roomNo = self.roomNo + 1

    local levelCatagory = self.level.specialCategory
    if levelCatagory and levelCatagory == 'random' then
        Inv(type(self.level.seed) == 'number', "seed must be number for now")
        GenerateRandomRoom(self.level.seed, DiffOrder[self.roomNo])
        local levelRoomNo = self.level.rooms[self.roomNo]
        local room = MapRooms[levelRoomNo]
        room.name = self.level.seed .. ": " .. DiffNames[self.roomNo]
    end

    if self:curRoomNo() == TreasureRoomIndex then
        QueueSong(Songs.Treasure)
    end

    self:resetRoom()
    self:startSpawning()
    self:nowEntering()
    self.roomRestarts = 0
end

---@return nil
function State_InGame:nowEntering()
    local curRoom = self:curRoomNo()
    self.message = {
        text=Text.new('Now entering ' .. MapRooms[curRoom].name),
        timeLeft=120, color=Pal.White
    }
end

function State_InGame:enter()
    math.randomseed(time())
    Pager.sync(PageMasks.Tiles | PageMasks.Sprites, INGAME_TILE_PAGE, false)
    if self.level.specialCategory == 'random' then
        QueueSong(LevelBgms[math.random(1, #LevelBgms)])
    else
        QueueSong(self.level.bgm)
    end
end

function State_InGame:tickHowToPlay()
    if self.phase == 'spawning' then return end
    if not self.howToPlay or self.howToPlay.step == 'finished' then return end
    if self.howToPlay.step == 'entering' then
        TheDialogBox = DialogBox.new(
            FRIEND_BLOOP_SFX,
            FRIEND_BLOOP_LOW,
            FRIEND_BLOOP_HIGH,
            FRIEND_CHARS_PER_BLOOP,
            1, MenuNineSquare,
            TUTORIAL_DIALOGRECT,
            DIALOG_HOW_TO_PLAY
        )
        self.howToPlay.step = 'entered'
        return
    end

    if self.phase == 'dying' and self.phaseTime == DIE_TIME and not self.howToPlay.ouch then
        self.howToPlay.ouch = true
        TheDialogBox = DialogBox.new(
            FRIEND_BLOOP_SFX,
            FRIEND_BLOOP_LOW,
            FRIEND_BLOOP_HIGH,
            FRIEND_CHARS_PER_BLOOP,
            1, MenuNineSquare,
            TUTORIAL_DIALOGRECT,
            DIALOG_HOW_TO_PLAY_OUCH
        )
        return
    end

    local c, r = self.friend.col, self.friend.row
    local tile = self.room:tileType(c, r)
    if tile == TileType.DiodeOn and self.howToPlay.step == 'entered' then
        self.howToPlay.step = 'first-touch'
        TheDialogBox = DialogBox.new(
            FRIEND_BLOOP_SFX,
            FRIEND_BLOOP_LOW,
            FRIEND_BLOOP_HIGH,
            FRIEND_CHARS_PER_BLOOP,
            1, MenuNineSquare,
            TUTORIAL_DIALOGRECT,
            DIALOG_HOW_TO_PLAY_2
        )
    end

    if self.howToPlay.step == 'first-touch' and self.room.touchesLeft == 0 then
        TheDialogBox = DialogBox.new(
            FRIEND_BLOOP_SFX,
            FRIEND_BLOOP_LOW,
            FRIEND_BLOOP_HIGH,
            FRIEND_CHARS_PER_BLOOP,
            1, MenuNineSquare,
            TUTORIAL_DIALOGRECT,
            DIALOG_HOW_TO_PLAY_3
        )
        self.howToPlay.step = 'first-clear'
        return
    end

    -- allow the room 2 dialog to show again if needed,
    -- also allows cheating past the first room for debugging
    if self.roomNo == 2 and tile ~= TileType.Start and self.phase == 'playing' then
        self.howToPlay.step = 'first-clear'
    end

    if self.howToPlay.step ~= 'finished2' and self.roomNo == 2 and
        tile == TileType.Start
    then
        TheDialogBox = DialogBox.new(
            FRIEND_BLOOP_SFX,
            FRIEND_BLOOP_LOW,
            FRIEND_BLOOP_HIGH,
            FRIEND_CHARS_PER_BLOOP,
            1, MenuNineSquare,
            TUTORIAL_DIALOGRECT,
            DIALOG_HOW_TO_PLAY_4
        )
        self.howToPlay.step = 'finished2'
        return
    end

    if self:curRoomNo() == TreasureRoomIndex and
        tile == TileType.Start and
        self.howToPlay.step ~= 'done'
    then
        TheDialogBox = DialogBox.new(
            FRIEND_BLOOP_SFX,
            FRIEND_BLOOP_LOW,
            FRIEND_BLOOP_HIGH,
            FRIEND_CHARS_PER_BLOOP,
            1, MenuNineSquare,
            TUTORIAL_DIALOGRECT,
            DIALOG_HOW_TO_PLAY_TREASURE
        )
        self.howToPlay.step = 'done'
        return
    end
end

function State_InGame:ready()
end

function State_InGame:leave()
end

---@type table<string, integer>
Buttons = {
    Up = 0,
    Down = 1,
    Left = 2,
    Right = 3,
    A = 4,
    B = 5,
    X = 6,
    Y = 7,
}

ADDR_BUTTON_MAP = 0x14E04

---Return which keyboard button maps to the given button code (player 1 only)
---@param code integer
function GetKeyboardMap(code)
    return peek(ADDR_BUTTON_MAP + code)
end

CrouchButton = Buttons.X
ConfirmButton = Buttons.A


---@type table<integer, [integer, integer]>
ButtonDirs = {
    [Buttons.Up] = {0, -1},
    [Buttons.Down] = {0, 1},
    [Buttons.Left] = {-1, 0},
    [Buttons.Right] = {1, 0},
    [Buttons.A] = {0, 0},
    [Buttons.B] = {0, 0},
    [Buttons.X] = {0, 0},
    [Buttons.Y] = {0, 0},
}

-- map col -> row -> animation
---@type table<integer, table<integer, Anim>>
DirAnims = {
    [0] = {
        [1] = Anims.walkS,
        [-1] = Anims.walkN,
    },
    [1] = {
        [0] = Anims.walkE,
    },
    [-1] = {
        [0] = Anims.walkW,
    }
}

DIE_TIME = 60

function State_InGame:startDying()
    self.phase = 'dying'
    self.phaseTime = 0
    self.friend:playAnim(Anims.die)
    self.message = Clone(Messages.Ouch)
    self.roomRestarts = self.roomRestarts + 1
end

function State_InGame:startSpawning()
    self.phase = 'spawning'
    self.phaseTime = 0
    self.friend:playAnim(Anims.idleS)
    self.friend.col = self.room.startCol
    self.friend.row = self.room.startRow
    sfx(Sfx.Spawn, 'C-6', 60, SfxChannel, SFX_MAX_VOL)
end

function State_InGame:startLeaving()
    self.phase = 'leaving'
    self.phaseTime = 0
    self.friend:playAnim(Anims.idleS)
    self.teleporterWarp:playAnim(Anims.leaveWarp)
    self.levelRestarts = self.levelRestarts + self.roomRestarts
end

---@class NineSquare
---@field nw integer
---@field n integer
---@field ne integer
---@field e integer
---@field se integer
---@field s integer
---@field sw integer
---@field w integer
---@field center integer

---@type NineSquare
MenuNineSquare = {
    nw = 134,
    n = 135,
    ne = 136,
    e = 152,
    se = 168,
    s = 167,
    sw = 166,
    w = 150,
    center = 151
}

---@param tx number
---@param ty number
---@param clientCols number
---@param clientRows number
---@param ninesquare NineSquare
---@return nil
function RenderNinequareRect(tx, ty, clientCols, clientRows, ninesquare)
    mset(tx, ty, ninesquare.nw)
    mset(tx + clientCols + 1, ty, ninesquare.ne)
    mset(tx, ty + clientRows + 1, ninesquare.sw)
    mset(tx + clientCols + 1, ty + clientRows + 1, ninesquare.se)

    for col=tx + 1, tx + clientCols do
        mset(col, ty, ninesquare.n)
        mset(col, ty + clientRows + 1, ninesquare.s)
    end
    for row=ty + 1, ty + clientRows do
        mset(tx, row, ninesquare.w)
        mset(tx + clientCols + 1, row, ninesquare.e)
    end

    for row = ty + 1, ty + clientRows do
        for col = tx + 1, tx + clientCols do
            mset(col, row, ninesquare.center)
        end
    end
end

-- Draw directly over top left screen. Remember: use this screen for 
-- menus and status, etc.
DEBRIEF_CLIENT_W = 20
DEBRIEF_CLIENT_H = 7
DEBRIEF_W = DEBRIEF_CLIENT_W + 2
DEBRIEF_H = DEBRIEF_CLIENT_H + 2
DEBRIEF_TX, DEBRIEF_TY = ScreenCoords(7, 7) -- use bottom right screen for it
DEBRIEF_SX = (SCRN_W_px - DEBRIEF_W * TILE_W) / 2
DEBRIEF_SY = (SCRN_H_px - DEBRIEF_H * TILE_H) / 2

function State_InGame:startDebrief()
    RenderNinequareRect(
        DEBRIEF_TX, DEBRIEF_TY,
        DEBRIEF_CLIENT_W, DEBRIEF_CLIENT_H,
        MenuNineSquare
    )

    self.phase = 'debrief'
    self.levelTime = self.levelTime + self.roomTime
end

MOVE_SLIDE_DUR = 13
MOUSE_DEAD_ZONE = TILE_W / 4

---@return number, number # col, row
function State_InGame:getInputDir()
    local colDir, rowDir = 0, 0
    for _, id in pairs(Buttons) do
        local move = btn(id)
        if not move then goto continue end
        local dir = ButtonDirs[id]
        if not dir then goto continue end

        colDir = colDir + dir[1]
        rowDir = rowDir + dir[2]

        ::continue::
    end

    -- now check touch
    if colDir == 0 and rowDir == 0 and MouseLeft then
        -- calculate dot product for mouse vector relative
        -- to friend versus cardinal directions to get a move direction
        local dx = MouseX - self.sx - (self.friend.col - 1) * TILE_W
        local dy = MouseY - self.sy - (self.friend.row - 1) * TILE_H
        local adx = math.abs(dx)
        local ady = math.abs(dy)

        if adx > MOUSE_DEAD_ZONE or ady > MOUSE_DEAD_ZONE then
            if adx > ady then
                colDir = dx > 0 and 1 or -1
            elseif ady > adx then
                rowDir = dy > 0 and 1 or -1
            end
        end
    end

    if colDir ~= 0 and rowDir ~= 0 then
        colDir, rowDir = 0, 0
    end


    return colDir, rowDir
end

function MouseInRegion(x, y, w, h)
    return
        MouseX >= x and MouseX <= x + w and
        MouseY >= y and MouseY <= y + h
end

function State_InGame:tickPlaying()
    local colDir, rowDir = self:getInputDir()

    local crouch =
        btn(CrouchButton) or
        MouseInRegion(
            CROUCH_BUTTON_X, CROUCH_BUTTON_Y,
            CROUCH_BUTTON_W, CROUCH_BUTTON_H) and MouseLeft

    if crouch then
        colDir = 0
        rowDir = 0
    end

    local destCol = colDir + self.friend.col
    local destRow = rowDir + self.friend.row

    -- keep showing "not active yet" message until we step off teleporter
    if  self.message and self.message.text == Messages.NotActive.text and
    self.room:tileType(self.friend.col, self.friend.row) == TileType.Exit
    then
        self.message.timeLeft = Messages.NotActive.timeLeft
    end

    local maybeDest = self.room:tileInfo(destCol, destRow)

    if (colDir ~= 0 or rowDir ~= 0) and
        maybeDest:enterable() and
        not self.friend.slide and
        not crouch
    then
        self.friend:startSlide(destCol, destRow, MOVE_SLIDE_DUR)
    end
    local s = self.friend.slide

    local animColDir = (s and (s.destCol - self.friend.col)) or colDir
    local animRowDir = (s and (s.destRow - self.friend.row)) or rowDir
    local anim = (DirAnims[animColDir] or {})[animRowDir] or
        (crouch and Anims.crouchS or Anims.idleS)
    if not self.friend.anim or anim ~= self.friend.anim.anim then
        self.friend:playAnim(anim)
        if anim == Anims.crouchS then
            sfx(Sfx.Crouch, 'C-4', 60, SfxChannel)
        end
    end
    --if s and (destCol ~= s.destCol or destRow ~= s.destRow) then
    --    self.friend.slide = nil
    --    s = nil
    --end

    local slideCanComplete = not not s

    self.friend:tick()

    if s then
        s:tick()
        if s:finished() then
            self.friend.row = s.destRow
            self.friend.col = s.destCol
            self.friend.slide = nil
        end
    end

    local slideCompleted = slideCanComplete and self.friend.slide == nil

    if slideCompleted then
        local newTile = self.room:tileType(self.friend.col, self.friend.row)
        local newInfo = TileMeta[newTile]
        local deadly = newInfo.pass == TilePass.Die

        if Lightable(newTile) and not deadly then
            self.room:touch(self.friend.col, self.friend.row)
            PcmDiode()
            -- sfx(Sfx.DiodeOn, 'C-3', 60, SfxChannel, 4)
        end
        local noTouches = self.room.maxTouches <= 0
        local teleporterEligible = self.room.touchesLeft <= 0 and not noTouches

        if deadly then
            self:startDying()
            sfx(Sfx.Zap, 'C-3', 60, SfxChannel, SFX_MAX_VOL)
        elseif newTile == TileType.Exit and not teleporterEligible then
            sfx(Sfx.Zap, 'C-3', 20, SfxChannel, SFX_MAX_VOL)
            -- don't clone because we test for identity of 'text'
            self.message = {
                text = Messages.NotActive.text,
                timeLeft = Messages.NotActive.timeLeft,
                color = Messages.NotActive.color
            }
        else
            -- sfx(Sfx.Step, 'C-4', 60, SfxChannel, SFX_MAX_VOL)
        end

        if not self.teleporterActiveTime and teleporterEligible then
            sfx(Sfx.TeleporterActive, 'C-5', 120, SfxChannel, SFX_MAX_VOL)
            self.teleporterActiveTime = 0
            self.room:makeTilesSafe()
        elseif self.teleporterActiveTime and newTile == TileType.Exit then
            sfx(Sfx.Leave, 'C-5', 120, SfxChannel, SFX_MAX_VOL)
            self:startLeaving()
        end
    end

    if self.room:tileType(self.friend.col, self.friend.row) == TileType.FloorRam and
        self.phase ~= 'brandishing'
    then
        self:startBrandishing()
    end

    if self.teleporterActiveTime then 
        self.teleporterActiveTime = (self.teleporterActiveTime + 1) % TELEPORTER_ACTIVE_PHASE
        local exitWorldCol, exitWorldRow = self.room:roomCoordsToWorld(self.room.exitCol, self.room.exitRow)

        if self.teleporterActiveTime == TELEPORTER_ACTIVE_LO_TIME then
            mset(exitWorldCol, exitWorldRow, TileGraphicsExtra.ExitFlash)
        elseif self.teleporterActiveTime == 0 then
            mset(exitWorldCol, exitWorldRow, TileGraphics[TileType.Exit])
        end
    end

    self.roomTime = self.roomTime + 1

    if self.message then
        self.message.timeLeft = self.message.timeLeft - 1
        if self.message.timeLeft <= 0 then self.message = nil end
    end
end

DYING_PAL_SWAP_PHASE = 5

function State_InGame:tickDying()
    self.friend:tick()

    if self.phaseTime >= DIE_TIME then
        self:startSpawning()
    end
end

SPAWN_TIME = 30
LEAVE_TIME = 60
BRANDISH_TIME = 120

function State_InGame:startPlaying()
    self:resetRoom()
    self.phase = 'playing'
    self.phaseTime = 0
end


SPAWNING_PAL_SWAP_PHASE = 5


function State_InGame:tickSpawning()
    if self.phaseTime >= SPAWN_TIME then
        self:startPlaying()
    end
end

---@return AppState|nil
function State_InGame:tickLeaving()
    self.teleporterWarp:tick()

    if self.phaseTime >= LEAVE_TIME then
        if self:curRoomNo() ~= TreasureRoomIndex then
            self:startDebrief()
        else
            return self:nextRoomOrFinishLevel()
        end
    end
end

function State_InGame:tickBrandishing()
    if self.phaseTime >= BRANDISH_TIME then
        sfx(Sfx.Leave, 'C-6', 120, SfxChannel, SFX_MAX_VOL)
        self:startLeaving()
    end
end

function State_InGame:startBrandishing()
    self.phase = 'brandishing'
    self.phaseTime = 0
    self.friend:playAnim(Anims.brandish)
    sfx(Sfx.Brandish, 'C-5', BRANDISH_TIME, SfxChannel)

    if not self.room.treasurePos then return end

    local ramCol, ramRow = table.unpack(self.room.treasurePos)
    self.room:setCell(ramCol, ramRow, TileType.Floor)
end

---@return AppState|nil
function State_InGame:tickDebrief()
    if MouseLeftJustReleased or btnp() > 0 or keyp() then
        return self:nextRoomOrFinishLevel()
    end
end

---@type table<string, integer>
Keys = {
    A = 1, B = 2, C = 3, D = 4, E = 5, F = 6, G = 7, H = 8,
    I = 9, J = 10, K = 11, L = 12, M = 13, N = 14, O = 15, P = 16,
    Q = 17, R = 18, S = 19, T = 20, U = 21, V = 22, W = 23, X = 24,
    Y = 25, Z = 26,
    D0 = 27, D1 = 28, D2 = 29, D3 = 30, D4 = 31,
    D5 = 32, D6 = 33, D7 = 34, D8 = 35, D9 = 36,
    Minus = 37, Equals = 38, LBracket = 39, RBracket = 40,
    Backslash = 41, Semicolon = 42, Apostrophe = 43, Grave = 44,
    Comma = 45, Period = 46, Slash = 47, Spc = 48, Tab = 49,
    Enter = 50, Backspace = 51, Delete = 52, Insert = 53, PageUp = 54, PageDn = 55,
    Home = 56, End = 57, Up = 58, Down = 59, Left = 60, Right = 61,
    Capslock = 62, Ctrl = 63, Shift = 64, Alt = 65, Esc= 66,
    F1 = 67, F2 = 68, F3 = 69, F4 = 70, F5 = 71, F6 = 72,
    F7 = 73, F8 = 74, F9 = 75, F10 = 76, F11 = 77, F12 = 78,
    Numpad0 = 79, Numpad1 = 80, Numpad2 = 81, Numpad3 = 82, Numpad4 = 83,
    Numpad5 = 84, Numpad6 = 85, Numpad7 = 86, Numpad8 = 87, Numpad9 = 88,
    NumpadPlus = 89, NumpadMinus = 90, NumpadMultiply = 91, NumpadDivide = 92,
    NumpadEnter = 93, NumpadPeriod = 94
}

---@type table<integer, string>
KeyNames = {
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9',
    '-', '=', '[', ']', '\\', ';', '\'', '`', ',', '.', '/', '_',
    'Ent', 'Bksp', 'Del', 'Ins', 'PgUp', 'PgDn', 'Home', 'End',
    'Up', 'Down', 'Left', 'Right',
    'Caps', 'Ctrl', 'Shift', 'Alt', 'Esc',
    'F1', 'F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'F10', 'F11', 'F12',
    'Num0', 'Num1', 'Num2', 'Num3', 'Num4', 'Num5', 'Num6', 'Num7', 'Num8', 'Num9',
    'Num+', 'Num-', 'Num*', 'Num/', 'NumEnt', 'Num .'
}


ButtonNames = {
    'Up', 'Down', 'Left', 'Right', 'A', 'B', 'X', 'Y'
}

KeyDisplayCode = {
    keyboard = 1,
    gamepad = 2,
    touch = 3
}

---@type 1|2|3
KeyDisplayMode = KeyDisplayCode.keyboard



---@alias InGameCheat 'skip_level'
---@return InGameCheat|nil
function State_InGame:checkCheat()
    if not CheatsEnabled then return end

    if key(Keys.Shift) and keyp(Keys.L) then
        return 'skip_level'
    end
end


function State_InGame:tick()
    if TheDialogBox then
        TickTheDialogBox((btnp() ~= 0) or MouseLeftJustPressed)
        return
    end

    if self.howToPlay then
        self:tickHowToPlay()
    end

    local returnState = nil

    local cheat = self:checkCheat()
    if cheat == 'skip_level' then
        return self:nextRoomOrFinishLevel()
    end

    if self.phase == 'playing' then
        self:tickPlaying()
    elseif self.phase == 'brandishing' then
        self:tickBrandishing()
    elseif self.phase == 'dying' then
        self:tickDying()
    elseif self.phase == 'spawning' then
        self:tickSpawning()
    elseif self.phase == 'leaving' then
        returnState = self:tickLeaving()
    elseif self.phase == 'debrief' then
        returnState = self:tickDebrief()
    else
        error('Unknown phase: ' .. tostring(self.phase))
    end

    self.phaseTime = self.phaseTime + 1
    return returnState
end


function CrouchBinding()
    if KeyDisplayMode == KeyDisplayCode.touch then return '' end
    if KeyDisplayMode == KeyDisplayCode.gamepad then
        return ButtonNames[CrouchButton]
    end
    local key = GetKeyboardMap(CrouchButton)
    return KeyNames[key]
end

CROUCH_BUTTON_W = TILE_W * 9
CROUCH_BUTTON_H = TILE_H + 2
CROUCH_BUTTON_X = 0
CROUCH_BUTTON_Y = SCRN_H_px - CROUCH_BUTTON_H

-- TELEPORT_POWER_BAR_WIDTH_PROP = 0.7
TELEPORT_POWER_BAR_HEIGHT = TILE_H - 2
TELEPORT_POWER_BAR_Y = SCRN_H_px - TILE_H + (TILE_H - TELEPORT_POWER_BAR_HEIGHT) / 2
TELEPORT_POWER_BAR_X = CROUCH_BUTTON_W + CROUCH_BUTTON_X + TILE_W
TELEPORT_POWER_BAR_WIDTH = (SCRN_W_px - TELEPORT_POWER_BAR_X) * 1--TELEPORT_POWER_BAR_WIDTH_PROP

TELEPORTER_ACTIVE_PHASE = 30
TELEPORTER_ACTIVE_LO_COLOR = Pal.Lime
TELEPORTER_ACTIVE_HI_COLOR = Pal.LtGray
TELEPORTER_ACTIVE_LO_TIME = TELEPORTER_ACTIVE_PHASE >> 1
TELEPORTER_ACTIVE_TEXT = 'TELEPORTER ACTIVE!'
TELEPORTER_ACTIVE_TEXT_W = print(TELEPORTER_ACTIVE_TEXT, SCRN_W_px, SCRN_H_px)
TELEPORTER_ACTIVE_POS_Y = TELEPORT_POWER_BAR_Y
TELEPORTER_ACTIVE_POS_X = TELEPORT_POWER_BAR_X +
    (TELEPORT_POWER_BAR_WIDTH - TELEPORTER_ACTIVE_TEXT_W) / 2

---@param percentFull number
function State_InGame:drawStatusBar(percentFull)    
    if self.teleporterActiveTime then
        local loCycle = self.teleporterActiveTime < TELEPORTER_ACTIVE_LO_TIME
        local teleporterActiveTextColor = loCycle and TELEPORTER_ACTIVE_LO_COLOR or TELEPORTER_ACTIVE_HI_COLOR
        print(TELEPORTER_ACTIVE_TEXT, TELEPORTER_ACTIVE_POS_X, TELEPORTER_ACTIVE_POS_Y, teleporterActiveTextColor)
    elseif self.message then
        local msgX = TELEPORT_POWER_BAR_X + (TELEPORT_POWER_BAR_WIDTH - self.message.text.w)/2
        print(self.message.text.text,
            msgX, TELEPORT_POWER_BAR_Y, self.message.color)
    elseif self:curRoomNo() == TreasureRoomIndex then
        -- don't show anything
    else
        rect(
            TELEPORT_POWER_BAR_X,
            TELEPORT_POWER_BAR_Y,
            TELEPORT_POWER_BAR_WIDTH,
            TELEPORT_POWER_BAR_HEIGHT,
            Pal.Gray
        )
        rect(
            TELEPORT_POWER_BAR_X + 1,
            TELEPORT_POWER_BAR_Y + 1,
            (TELEPORT_POWER_BAR_WIDTH - 1) * percentFull,
            TELEPORT_POWER_BAR_HEIGHT - 2,
            Pal.Green
        )
    end

    -- draw crouch command button
    rect(
        CROUCH_BUTTON_X,
        CROUCH_BUTTON_Y,
        CROUCH_BUTTON_W,
        CROUCH_BUTTON_H,
        Pal.DrkGray
    )
    local crouchBind = CrouchBinding()
    local crouchText = crouchBind == '' and 'Crouch' or ('Crouch: '..crouchBind)
    print(crouchText, CROUCH_BUTTON_X + 3, CROUCH_BUTTON_Y + 2, Pal.White)
end

function State_InGame:drawDebrief()
    map(DEBRIEF_TX, DEBRIEF_TY, DEBRIEF_W, DEBRIEF_H, DEBRIEF_SX, DEBRIEF_SY)
    local levelCompleteT = string.format('%s complete!', self.room.name)
    local x = DEBRIEF_SX + TILE_W
    local y = DEBRIEF_SY + TILE_H
    print(levelCompleteT, x, y, Pal.White)
    y = y + TILE_H
    print('Room time: '..FormatTimeDuration(self.roomTime), x, y, Pal.White)
    y = y + TILE_H
    print('Level time: '..FormatTimeDuration(self.levelTime), x, y, Pal.White)
    y = y + TILE_H
    print('Diodes touched: '..
        ToS(self.room.maxTouches - self.room.touchesLeft), x, y, Pal.White)
    y = y + TILE_H
    print('Room restarts: '..ToS(self.roomRestarts), x, y, Pal.White)
    y = y + 2 * TILE_H
    print('Press any key or click/tap anywhere...', x, y, Pal.White, false, 1, true)
end

FRIEND_TREASURE_HOLD_OFFSET = -16

function State_InGame:drawTreasure()
    if not self.room.treasurePos then return end
    if self.phase == 'leaving' then return end

    if self.friend.anim and self.friend.anim.anim.name == 'brandish' then
        local offx = self.sx + (self.friend.col - 1) * TILE_W
        local offy = self.sy + (self.friend.row - 1) * TILE_H + FRIEND_TREASURE_HOLD_OFFSET
        spr(INGAME_SPR_RAM, offx, offy, Pal.Black)
        return
    end

    local col, row = table.unpack(self.room.treasurePos)
    local offx = self.sx + (col - 1) * TILE_W
    local offy = self.sy + (row - 1) * TILE_H

    spr(INGAME_SPR_RAM, offx, offy, Pal.Black)
end

function State_InGame:draw()
    local tlx, tly = self.room.tlx, self.room.tly
    local sx, sy = self.sx, self.sy
    map(tlx, tly, self.room.w, self.room.h, sx, sy)

    if self.phase == 'debrief' then
        self:drawDebrief()
        return
    end

    if  self.phase == 'dying' and self.phaseTime % DYING_PAL_SWAP_PHASE == 0 or
    self.phase == 'spawning' and self.phaseTime % SPAWNING_PAL_SWAP_PHASE == 0
    then
        for i=0, 15 do
            PalMapPoke(i, PAL_MAP_SHOCKING[i])
        end
    end

    if self.phase == 'leaving' then
        self.teleporterWarp:draw(sx, sy)
    end

    if self.phase == 'spawning' or self.phase == 'leaving' then
        local spawnOffY = 0
        for _, frame in pairs(self.friend.anim.anim.bases) do
            spawnOffY = math.max(spawnOffY, frame.offy)
        end
        local entBaseX, entBaseY = self.friend:baseTopLeftScreenCoords(sx, sy)
        local time = self.phase == 'spawning' and SPAWN_TIME or LEAVE_TIME
        local spawnAmount = self.phaseTime / time
        spawnAmount = self.phase == 'spawning' and spawnAmount or (1 - spawnAmount)
        local spawnH = spawnOffY * spawnAmount
        local spawnY = self.phase == 'spawning' and (entBaseY - spawnOffY) or (entBaseY - spawnOffY)

        clip(entBaseX, spawnY, self.friend.w * TILE_W, spawnH)
    end

    self.friend:draw(sx, sy)


    if self.phase == 'spawning' or self.phase == 'leaving' then
        clip()
    end

    for i=0, 15 do
        PalMapPoke(i, PAL_MAP_IDENTITY[i])
    end

    self:drawTreasure()

    local touchProp = 1
    if self.room.maxTouches > 0 then
        touchProp = (self.room.maxTouches - self.room.touchesLeft) /
        self.room.maxTouches
    end
    self:drawStatusBar(touchProp)

    if self:curRoomNo() == TreasureRoomIndex then
        self:drawTreasure()
    end


    DrawTheDialogBox()
end

---@class State_LevelComplete : AppState
---@field levelComplete Text
---@field levelName Text
---@field timeTaken Text
---@field timeTakenAmount Text
---@field diodesTouched Text
---@field diodesTouchedAmount Text
---@field nRestarts Text
---@field nRestartsAmount Text
---@field pressAnything Text
---@field stateTime integer
State_LevelComplete = setmetatable({}, {__index = AppState})

---@param levelName string
---@param timeTaken integer
---@param diodesTouched integer
---@param nRestarts integer
---@return State_LevelComplete
function State_LevelComplete.new(levelName, timeTaken, diodesTouched, nRestarts)
    local self = setmetatable({}, {__index = State_LevelComplete})
    self.levelComplete = Text.new("Level Complete: ")
    self.levelName = Text.new(levelName)
    self.timeTaken = Text.new("Time Taken: ")
    self.timeTakenAmount = Text.new(FormatTimeDuration(timeTaken))
    self.diodesTouched = Text.new("Diode Touches: ")
    self.diodesTouchedAmount = Text.new(ToS(diodesTouched))
    self.nRestarts = Text.new("Restarts: ")
    self.nRestartsAmount = Text.new(ToS(nRestarts))
    self.pressAnything = Text.new("Click or press any button")
    self.stateTime = 0
    return self
end

function State_LevelComplete:enter()
    QueueSong(Songs.Fanfare)
end

function State_LevelComplete:leave()
end

LEVEL_COMPLETE_PRESS_ANYTHING_PHASE = 60
function State_LevelComplete:tick()
    self.stateTime = (self.stateTime + 1) % (LEVEL_COMPLETE_PRESS_ANYTHING_PHASE * 2)
    if self.stateTime > LEVEL_COMPLETE_PRESS_ANYTHING_PHASE and
        (MouseLeftJustReleased or keyp() or btnp() > 0)
    then
        return State_MainMenu.new()
    end
end

LEVEL_COMPLETE_TITLE_OFFY = 24

function State_LevelComplete:draw()
    print(self.levelComplete.text,
        (SCRN_W_px - self.levelComplete.w) / 2,
        LEVEL_COMPLETE_TITLE_OFFY, Pal.White)
    local offY = LEVEL_COMPLETE_TITLE_OFFY + TILE_H
    print(self.levelName.text, (SCRN_W_px - self.levelName.w) / 2, offY, Pal.White)
    offY = offY + TILE_H * 2
    local timeTakenX = (SCRN_W_px - self.timeTaken.w - self.timeTakenAmount.w) / 2
    print(self.timeTaken.text, timeTakenX, offY, Pal.White)
    print(self.timeTakenAmount.text, timeTakenX + self.timeTaken.w, offY, Pal.Yellow)
    offY = offY + TILE_H
    print(self.diodesTouched.text, timeTakenX, offY, Pal.White)
    print(self.diodesTouchedAmount.text, timeTakenX + self.diodesTouched.w, offY, Pal.Green)
    offY = offY + TILE_H
    print(self.nRestarts.text, timeTakenX, offY, Pal.White)
    print(self.nRestartsAmount.text, timeTakenX + self.nRestarts.w, offY, Pal.Orange)

    offY = offY + 6*TILE_H
    if self.stateTime % LEVEL_COMPLETE_PRESS_ANYTHING_PHASE
        < LEVEL_COMPLETE_PRESS_ANYTHING_PHASE / 2
    then
        print(
            self.pressAnything.text,
            (SCRN_W_px - self.pressAnything.w) / 2,
            offY, Pal.White)
    end
end


---@type AppState
CurrentState = State_MainMenu.new()
--CurrentState = State_LevelComplete.new(0,0,0)

---@type AppState|nil
PendingState = CurrentState

---@param newState AppState
---@return nil
function AppStateEnter(newState)
    CurrentState:leave()
    PendingState = newState
    PendingState:enter()
end

---@return nil
function AppStateReady()
    PendingState:ready()
    CurrentState = PendingState
    PendingState = nil
end

function BOOT()
    CurrentState:enter()
end

function TIC()
    Tic = Tic + 1
    TickMouse()
    Pager.tick()
    TickSong()
    TickPcm()
    -- starvation impossible because we tick first
    -- the state runs on any frame the pager is drained
    -- if state enqueus, it doesn't run until the pages are switched


    if not Pager.busy() then
        if PendingState then
            AppStateReady()
            goto continue
        else
            local newState = CurrentState:tick()
            if newState then
                AppStateEnter(newState)
                goto continue
            end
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

-- <TILES>
-- 018:0000000000000000000440000044440000444400000440000000000000000000
-- 032:000000000fffffff0fffffff0fffffff0fffffff0fffffff0fffffff0fffffff
-- 033:00000000fffffff0fffffff0fffffff0fffffff0fffffff0fffffff0fffffff0
-- 034:000000000eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee
-- 035:00000000eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee0
-- 036:000000000ddddddd0ddddddd0ddddddd0ddddddd0ddddddd0ddddddd0ddddddd
-- 037:00000000ddddddd0ddddddd0ddddddd0ddddddd0ddddddd0ddddddd0ddddddd0
-- 038:000000000ccccccc0ccccccc0ccccccc0ccccccc0ccccccc0ccccccc0ccccccc
-- 039:00000000ccccccc0ccccccc0ccccccc0ccccccc0ccccccc0ccccccc0ccccccc0
-- 040:00000ddd0eefdddd0ddefdde0ddefdef0dddefef0fdddede0efffedd0ddedddd
-- 041:d000dd00eefdddd0edefdddddddefdddddddfde0fdeeeee0eeefddd0dfdefdd0
-- 042:9889998999899889998899899998988899989899888888998899889989999889
-- 043:9998999999988999988888998889988898999988989999989889999899888988
-- 048:0fffffff0fffffff0fffffff0fffffff0fffffff088888880888888800000000
-- 049:fffffff0fffffff0fffffff0fffffff0fffffff0888888808888888000000000
-- 050:0eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee0fffffff0fffffff00000000
-- 051:eeeeeee0eeeeeee0eeeeeee0eeeeeee0eeeeeee0fffffff0fffffff000000000
-- 052:0ddddddd0ddddddd0ddddddd0ddddddd0ddddddd0fffffff0fffffff00000000
-- 053:ddddddd0ddddddd0ddddddd0ddddddd0ddddddd0fffffff0fffffff000000000
-- 054:0ccccccc0ccccccc0ccccccc0ccccccc0ccccccc0fffffff0fffffff00000000
-- 055:ccccccc0ccccccc0ccccccc0ccccccc0ccccccc0fffffff0fffffff000000000
-- 056:0ddeffdd0dddefdd0fdeeeff0eeedfdd0ddddfdd0fffffff0fffffff00000000
-- 057:efddefd0efdddfd0efdddee0dffffed0ddeeddd0fffffff0fffffff000000000
-- 058:8999998888888888999899889988998998899989988999889988999899988999
-- 059:9998888988889899999998999999889999888899888989998999888889999988
-- 080:00000000000000000cccccc00cccccc00cccccc00cccccc00cccccc000000000
-- 081:000000000cccccc00cccccc00cccccc00cccccc00cccccc00888888000000000
-- 082:000000000dddddd00dddddd00dddddd00dddddd00dddddd00888888000000000
-- 083:000000000eeeeee00eeeeee00ee44ee00ee44ee00eeeeee00888888000000000
-- 084:000000000ffffff00ffffff0044ff440044ff4400ffffff00888888000000000
-- 085:000000000ff44ff00ff44ff0044ff440044ff4400ffffff00888888000000000
-- 086:000000000ff44ff00ff44ff0044ff440044ff4400ff44ff00883388000000000
-- 088:0000000000999999099998880989998809889999098899990999989909999889
-- 089:0000000099999999888889998888999999999999999999999998888899999888
-- 090:0000000099999900988898809889888099988880998889809888998088899980
-- 092:8888888888888888888888888888888888888888888888888888888888888880
-- 093:8888888888888888888888888888888888888888888888888888888808888888
-- 094:9999999999999999999999999999999999999999999999999999999999999990
-- 095:9999999899999988999998889999888899988888998888889888888808888888
-- 096:0000000002222220022222200222222002222220022222200111111000000000
-- 097:0000000003333330033333300333333003333330033333300111111000000000
-- 098:00000000000000000ffffff00ffffff00ffffff00ffffff00ffffff000000000
-- 099:00000000000000000eeeeee00ee44ee00ee44ee00eeeeee00eeeeee000000000
-- 100:00000000000000000ee44ee00ee44ee0044ee440044ee4400ee44ee000000000
-- 104:0999988909999889099998890989998909889999098899990988999909889999
-- 105:9999999899889988988998889899888899988898998889989888998888888888
-- 106:8888888088888880888898808889988088999880888888908888899088888990
-- 108:8888888088888888888888888888888888888888888888888888888888888888
-- 109:0888888888888888888888888888888888888888888888888888888888888888
-- 110:9999999099999988999998889999888899988888998888889888888888888888
-- 111:0888888888888888888888888888888888888888888888888888888888888888
-- 112:0000000000000000022222200222222002222220022222200222222000000000
-- 113:0000000000000000033333300333333003333330033333300333333000000000
-- 115:000000000eeeeee00ee44ee00ee44ee00eeeeee00eeeeee00888888000000000
-- 116:000000000dd44dd00dd44dd004444440044444400dd44dd00883388000000000
-- 120:0988999809899988099998880999888809988899098889990088888800000000
-- 121:8888888888888898888989988899888889998888888888888888888800000000
-- 122:8889888088998880888988808898888088998880889998808888880000000000
-- 128:0000000006666660066666600666666006666660066666600777777000000000
-- 129:0000000005555550055555500555555005555550055555500777777000000000
-- 131:00000000000000000cccccc00cc44cc00cc44cc00cccccc00cccccc000000000
-- 132:00000000000000000dd44dd00dd44dd004444440044444400dd44dd000000000
-- 134:0000000000dddddd0ddddddd0dd000000dd00eee0dd0e0000dd0e0000dd0e000
-- 135:00000000dddddddddddddddd00000000eeeeeeee000000000000000000000000
-- 136:00000000dddddd00ddddddd000000dd0eee00dd0000e0dd0000e0dd0000e0dd0
-- 140:0888888088888888888998888899998888999988889999888999999899999999
-- 142:0888888089888898889999888899998888999988889999888988889808888880
-- 143:8888888888888888999999999999999999999999999999999999999999999999
-- 144:0000000000000000066666600666666006666660066666600666666000000000
-- 145:0000000000000000055555500555555005555550055555500555555000000000
-- 147:000000000cccccc00cc44cc00cc44cc00cccccc00cccccc00888888000000000
-- 148:000000000cc44cc00cc44cc004444440044444400cc44cc00883388000000000
-- 150:0dd0e0000dd0e0000dd0e0000dd0e0000dd0e0000dd0e0000dd0e0000dd0e000
-- 151:f0000000000f0000000000f00f0000000000f0000000000f00f0000000000f00
-- 152:000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0
-- 155:0888888988888899888999998899999988999999888999998888889908888889
-- 156:9999999999999999999999999999999999999999999999999999999999999999
-- 157:9888888099888888999998889999998899999988999998889988888898888880
-- 158:8888888888888888999999999999999999999999999999998888888888888888
-- 159:8899999988999999889999998899999988999999889999998899999988999999
-- 160:0000000007d7d7d00d7d7d7007d7d7d00d7d7d7007d7d7d00ffffff000000000
-- 161:0000000009988990088998800998899008899880099889900ffffff000000000
-- 162:0000000009988990088ee8800eeeeee0088ee880099889900ffffff000000000
-- 164:00000000000000000cc44cc00cc44cc004444440044444400cc44cc000000000
-- 166:0dd0e0000dd0e0000dd0e0000dd00eee0dd000000ddddddd00dddddd00000000
-- 167:000000000000000000000000eeeeeeee00000000dddddddddddddddd00000000
-- 168:000e0dd0000e0dd0000e0dd0eee00dd000000dd0ddddddd0dddddd0000000000
-- 169:9988998899889988889988998899889999889988998899888899889988998899
-- 172:8999999889999998889999888899998888999988888998888888888808888880
-- 174:8899998888999988889999888899998888999988889999888899998888999988
-- 175:9999998899999988999999889999998899999988999999889999998899999988
-- 176:0000033300033000003000000300000003000000300000003000000030000000
-- 177:3330000000033000000003000000003000000030000000030000000300000003
-- 178:0000000000000000000003330000300000030000003000000030000000300000
-- 179:0000000000000000333000000003000000003000000003000000030000000300
-- 182:0000000000888888088888880888888908888989088899990888899908889999
-- 183:0000000088888888888888889989989999899899999999999999999999999999
-- 184:0000000088888800888888809888888098988880999988809998888099998880
-- 187:0000888800088888008889990888999988899999889999998899999988999999
-- 188:8888888888888888999999999999999999999999999999998888888888888888
-- 189:8888000088888000999888009999888099999888999999889999998899999988
-- 191:9999999999999999999999999999999999999999999999998888888888888888
-- 192:3000000030000000300000000300000003000000003000000003300000000333
-- 193:0000000300000003000000030000003000000030000003000003300033300000
-- 194:0030000000300000000300000000300000000333000000000000000000000000
-- 195:0000030000000300000030000003000033300000000000000000000000000000
-- 198:0888999908889999088889990888999908889999088889990888999908889999
-- 200:9999888099998880999888809999888099998880999888809999888099998880
-- 203:8899998888999988889999888899998888999988889999888899998888999988
-- 205:8899998888999988889999888899998888999988889999888899998888999988
-- 208:0000000000000000000000000000077700007000000700000007000000070077
-- 209:0000000000000000000000007770000000070000007070000700700070007000
-- 210:0000000000000000000000000000066600006060000606060006606000060606
-- 211:0000000000000000000000006660000060660000060660006060600006066000
-- 212:0000000000000002000000220000022200002222000222220022222200222222
-- 213:0000000020000000220000002220000022220000222220002222220022222200
-- 214:0888999908888999088899990888898908888889088888880088888800000000
-- 215:9999999999999999999999999989989999899899888888888888888800000000
-- 216:9999888099988880999988809898888098888880888888808888880000000000
-- 219:8899999988999999889999998889999908889999008889990008888800008888
-- 220:8888888888888888999999999999999999999999999999998888888888888888
-- 221:9999998899999988999999889999988899998880999888008888800088880000
-- 224:0007070000007000000007770000000000000000000000000000000000000000
-- 225:0000700000070000777000000000000000000000000000000000000000000000
-- 226:0006606000006606000006660000000000000000000000000000000000000000
-- 227:6060600006060000666000000000000000000000000000000000000000000000
-- 228:0000002200000022000000220000002200000022000000220000002200000022
-- 229:2200000022000000220000002200000022000000220000002200000022000000
-- 240:0000c7c0000c767000c764670c764670c76d640076464000c764000000700000
-- </TILES>

-- <TILES1>
-- 000:9999999999999999988888889800000098000000980000009800999998009999
-- 001:9000899099008990999089908999899008998990008999909999999099999990
-- 002:0999990099999990998889909900099099000990990009909900099099000990
-- 003:9999900099999900998899909900899999000899990000899900099999000999
-- 004:8999999989999999899888998990009989900088999000009999900099999000
-- 010:000000000000000000000000000000000000000000000000000000000000000f
-- 011:0000000000000000000000000000000000000000000000000fffffffffffffff
-- 012:000000000000000000000ffe0000f00f000ff00f000f000f0000000fff00dddf
-- 013:000000000000000000000000e0000000e0000000e0000000e0000000f0000000
-- 016:9800888898000000980000009800000099999999999999998888888800000000
-- 017:8889999000999990099989909998899099808990980089908000888000000000
-- 018:9900099099000990990009909900099099999990899999800888880000000000
-- 019:9900088999000099990009999900999899999980999998000888800000000000
-- 020:9998800099900000899000998990009989999999899999998888888800000000
-- 022:0000099000009990000999000009900000000000099000000990000000000000
-- 023:0000000009000000999099990909090909090009000000000000000000000000
-- 026:000000ff0000eeee0000eeee0000eeee0000eedd0000eede0000eede0000eede
-- 027:ffeeeeeeeeeeeeeeeeeeeeeeeeeeddddddddeeeefeeeeeeeeeeecccceccccccc
-- 028:eeeeeeefeeeeeeefeeeeeddddddddeeeeeeeeeeeeeeeeccccccccccccccccccc
-- 029:fd000000fed00000dddd0000eefd0000efed0000ceed0000ceed0000ceed0000
-- 032:9999999999999999988888889800000098000000980000009800999998009999
-- 033:9000899099008990999089908999899008998990008999909999999099999990
-- 034:0009909900099099000990990009909900099099000990990009909900099099
-- 035:9900099099900990899909900899099000990990009909900099099000990990
-- 036:0999999999999999998888999900009999000088990000009900999999009999
-- 037:0999999909999999099888990990009909900088099000000999900009999000
-- 038:0099999009999999099989990998089909900099099000990990009909900099
-- 039:0999900009999900099899900990899009900990099009900990099009900990
-- 040:9900990099099990990999909909999099099990990999909909999099099990
-- 042:0000eede0000eede0000eede0000eede0000eede0000eede0000eede0000eede
-- 043:ecccccccecccffccecccccfcecccc99cecccc99cecccc99cecccc99ceccccccc
-- 044:cccffcccccfccccccc99cccccc99cccccc99cccccc99cccccccccccccccccccc
-- 045:ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000
-- 048:9800888898000000980000009800000099999999999999998888888800000000
-- 049:8889999000999990099989909998899099808999980089998000888800000000
-- 050:0009909900099099000990990009909999998099999900998888008800000000
-- 051:0099099000990990009999900089999000089990000099900000888000000000
-- 052:9900889999000099990000999900009999999999899999988888888800000000
-- 053:0998800009900000099000990990009909999999099999990888888800000000
-- 054:0990009909900099099000990999099909999999089999980088888000000000
-- 055:0990099009900990099009990990089909900089099000090880000800000000
-- 056:9908998099008800990099009909999099099990990899808800880000000000
-- 058:0000eede0000eede0000eede0000eede00000ede000000df0000000d00000000
-- 059:eccccccceccccccceccccccceccceeeefeeeeeeeeeeeeddddddddfff000eeeff
-- 060:cffcccccccccccccccccceeeeeeeeeeeeeeeeddddddddd00f0000000e0000000
-- 061:ceed0000ceed0000efed0000eefd0000ddd00000000000000000000000000000
-- 074:000000000000000000e0000e0eefffeeeeefffe0eeefff00eeee0000e00e0000
-- 075:00eeaaaaeeeeaaaaeee9aaaa0ed9aaaa0ed9aaaa0e9eeaaa00e9aeee00eeeaaa
-- 076:a0000000ae000000add00000adde0000addee00dee0eddddad00ddddae0000dd
-- 077:00000000000000000cc00000dcccc000ccccc000ccdccc00dceec0000e00e000
-- 090:0000000000000000000000000000000000000000000000000000000800000089
-- 091:00d0e0000ddd0eed00d000000880000008800000888000008990000099900000
-- 092:d0000000dd000000dee00000edd000000dd000000dd000008990000089900000
-- 093:dddddd00d0000d00d0440d00d0440d00d0000d00d0000d000dddd00000000000
-- 106:0000009900000088000000880000008800000088000000000000000000000000
-- 107:8880000088880000899900009999000099990000000000000000000000000000
-- 108:88988888888888888888ffff888ffff008ffff000ffff0000000000000000000
-- 109:0000000080000000000000000000000000000000000000000000000000000000
-- 129:0000000000000000000000000000000000000000000000000000000000000ddd
-- 130:0000000000000000000000000000000000000000000ddd00ddd00d0000000d00
-- 134:0000000000000000000000000000000000000000000000000000000000011130
-- 135:0000000000000000000000000000000000000000000000220000222200222222
-- 136:0000000000000000000000000000000000000000222200002222200022222000
-- 138:000000000000000000000000000000000000000f00000fff0000ffffeeeeeeee
-- 139:00000000000000000000000000000000fffffffffffffffffeeeeeeeeeeeeeee
-- 140:000000ff00000fff0000ff000000f00000000000fff00dddeeeeeeeeeeeeeeee
-- 141:e0000000fe000000fe000000fe000000fe000000ffd00000ffed0000ffeed000
-- 145:00ddd00000d00eed00d0ddd000d0d00000d0d00000d0d00000d0d00d00d0ddde
-- 146:eedd0d00dd0d0d00000d0d00000d0d00000d0d0000dd0d00dde00d00000ddd00
-- 150:0011112301111122111112221111122211122222112222220122222201222222
-- 151:3222222223222222223222222223222223231222221112222122122212112222
-- 152:2222200022222000222220002222200022223000222300002223000022300000
-- 154:eeeeeeeeeeeeeeeeeeeeeeeeeeeeddddeeeedfeeeeeedefeeeeedeefeeeedeee
-- 155:eeeeeeeeeeeeeeeeeeeeddddddddeeeeeeeeeeeeeeeeeeeeeeeedddddddddddd
-- 156:eeeeeeeeeeeeeeddddddddeeeeeeeeeeeeeeeeeeeeeeeedddddddddddddddded
-- 157:eeeeed00dddddd00eeeefd00eeefed00eefeed00ddeeed00ddeeed00ddeeed00
-- 161:00d0000000d00ddd00ddd0000000000000000000000000000000000000000000
-- 162:ddd0000000000000000000000000000000000000000000000000000000000000
-- 165:0000000000000002000000220000002200000222000002220000222200002222
-- 166:2112222122122212221122212211211122211122222222222222222222222222
-- 167:2112222211222222122222232222223022222300222230002223000022300000
-- 168:2300000030000000000000000000000000000000000000000000000000000000
-- 170:eeeedeeeeeeedeeeeeeedeeeeeeedeeeeeeedeeeeeeedeeeeeeedeeeeeeedeee
-- 171:dddeddddddddeddddddddeddddddddddddddd99dddddd99dddddd99dddddd99d
-- 172:dddddeddddddedddddddddddddd99dddddd99dddddd99dddddd99dddddd99ddd
-- 173:ddeeed00ddeeed00ddeeed00ddeeed00ddeeed00ddeeed00ddeeed00ddeeed00
-- 181:0000222200002222000002220000002200000000000000000000000000000000
-- 182:2222222222222220222220002222000000000000000000000000000000000000
-- 183:2300000000000000000000000000000000000000000000000000000000000000
-- 186:eeeedeeeeeeedeeeeeeedeeeeeeedeeeeeeedeeeeeeedeeeeeeedeef0eeedefe
-- 187:ddddd99dddddddddddddddddddddddddddddddddddddeeeeeeeeeeeeeeeeeeee
-- 188:dddddddddddddedddddeedddddddddddddddddeeeeeeeeeeeeeeeeeeeeeeeedd
-- 189:ddeeed00ddeeed00ddeeed00ddeeed00eefeed00eeefed00eeeefd00ddddd000
-- 192:eeeeeee8999999e0888888ee888888ef888888ef888888ef088888efe00000e0
-- 193:8888e8880000e888eeeee880ffffe00effffeeeeffffffe9ffffffe800ffffe8
-- 194:8e8888888e8888880e000000eeeeeeee99999999888888888888888e8888888e
-- 195:eeeeeeeeeffffffeeffffffeeefffffe9efffffe8e00000eeeeeeeee99999999
-- 196:0000000000dddddd0ddddddd0dd000000dd00eee0dd0e0000dd0e0000dd0e000
-- 197:00000000dddddddddddddddd00000000eeeeeeee000000000000000000000000
-- 198:00000000dddddd00ddddddd000000dd0eee00dd0000e0dd0000e0dd0000e0dd0
-- 202:00eedfee000edddd0000000d0000000d000000ee000ddeee00dddeee0dddddd0
-- 203:eeeeddddddddeeeeeeeeaaaaedeaaaaaedaaaaaaeaeeaaaa0eaaeeee0eeeaaaa
-- 204:dddddd00eeeee000aaadd000aaaade00aaaadeedaaee0eddeeea00ddaaae000d
-- 205:0000000000000000000000000ccc0000dccccc00cccccc00cccccc00dcccc000
-- 208:eeeeeeeeefffffffefffffffefffffffefffffffefffffffe0000000eeeeeeee
-- 209:eeffffe8fe0000e0feeeeeeefe999999fe888888fe888888fe8888880e000888
-- 210:8888888e00088888eee8888899e000008eeeeeee8effffff8effffff8effffff
-- 211:88888888e8888888e8888888e8888888eee88888ffe88888f0e00000feeeeeee
-- 212:0dd0e0000dd0e0000dd0e0000dd0e0000dd0e0000dd0e0000dd0e0000dd0e000
-- 213:f0000000000f0000000000f00f0000000000f0000000000f00f0000000000f00
-- 214:000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0000e0dd0
-- 218:0dddddd00ddddd000ddddd000888800088888800888008088808808888088888
-- 219:00eeeeee000e00000d0e0000ddd0eeeeddd000000d0000008000000000000000
-- 220:eee000000e0000000ed00000eddd00000ddd000000dee00800eeee80000ee800
-- 221:000000000000000000888800088888808888888008800880880ff088880ff088
-- 224:999e999e888e8889888e8888888e8888888e8880888e888e888e888e000e000e
-- 225:eeeee8889999e8888888e8808888e88e0000e00eeeeeeeeefffffffefffffffe
-- 226:8effffff8effffff0e000000eeeeeeee9999999e8888888e8888888e8888888e
-- 227:fe999999fe888888fee88888ffe88888ffe88888ffe8888800e00088eeeeee88
-- 228:0dd0e0000dd0e0000dd0e0000dd00eee0dd000000ddddddd00dddddd00000000
-- 229:000000000000000000000000eeeeeeee00000000dddddddddddddddd00000000
-- 230:000e0dd0000e0dd0000e0dd0eee00dd000000dd0ddddddd0dddddd0000000000
-- 234:8808888088008800888008008888800008880000000000000000000000000000
-- 236:0000880000008800000088080000080800000888000000880000000800000000
-- 237:8880088888888888888888888800088880fff08880fff08880fff08088888800
-- 240:eeeeeeee9999999e8888888e8888888e8888888e8888888e8888888e0000000e
-- 241:fffffffefffffffeffffff0e000000eeeeeeeee9999999e8888888e8888888e8
-- 242:8888888e0000000eeeeeeeee99999eff88888eff88888eff88888e0088888eee
-- 243:fffffe00fffffeeefffffe99fffffe88fffffe88fffffe8800000e88eeeeee00
-- </TILES1>

-- <TILES2>
-- 002:00000000000000000000000000000800000008000000a9800000a9800000a488
-- 018:000a4448000a9488000a998800a9998800a9999800a9999900a949990a944499
-- 019:0000000080000000800000004800000044000000848000008880000088880000
-- 033:000000000000000000000000000000000000000000000000000000000000000a
-- 034:0a9949990a9999990a999999a9999999a9999999a9949999a944499999949999
-- 035:8888000048888000448880009488880099888800999848809994448099994888
-- 049:0000000a0000000a0000000a0000000a00000fff0000efff000eefff00deefff
-- 050:99999949999999449999ffffffffffffffffffffffffffffffffddddffddcccc
-- 051:999988889fffffffffffffffffffffffffffffffdddddddfcccccccdcccccccc
-- 052:0000000000000000fffff000fffffff0ffffffffffffffffdddfffffcccdffff
-- 064:0000000000000000000000000000000000000000000000000000000d000000de
-- 065:0deeefffdeeeefffdeeeefffdeeeefffdeeeefffdeeeefffeeeeefffeeeeefff
-- 066:fdccccccfdccccccfdcc0cccfdccc00cfdcccc20fdcccc2cfdcccc2cfdcccc2c
-- 067:ccccccccccccccccccccccccccccccccccccccc0cccccccccccccccccccccccc
-- 068:cccdffffcccdffffc0cdffff0ccdffff2ccdffff2ccdffff2ccdffffcccdffff
-- 080:00000dee00000dee00000dee00000dee00000dee00000dee000000de0000000d
-- 081:eeeeefffeeeeefffdeeeefffdeeeefffdeeeefffdeeeefffdeeeefffdeeeefff
-- 082:fdccccccfdccccccfdccccccfdccccccfdccccccfdccccccfdccccccfdcccccc
-- 083:ccccccccccccccccccccccccccccccccccccc0cccccc0c0ccccccccccccccccc
-- 084:cccdffffcccdffffcccdffffcccdffffcccdffffcccdffffcccdff0fcddff00f
-- 097:deeeefffdeeeefff0deeefff00deefff000eefff00000fff0000000f00000000
-- 098:fdccccccfddcccccfffdddddffffffffffffffffffffffffffffffff00011111
-- 099:ccccccddddddddfffffffffffffffffffffffffffffffff1f111111118888888
-- 100:dffff00ffffffff0ffffff00ffff0000ff000000111110008888810088888810
-- 113:0000011100001888000011880000121800001221000012220000122200001222
-- 114:1111888888888888888888888888888888811111111111111111111111111111
-- 115:8888888888888888888888111111111111111111111101111111011111100011
-- 116:8888888188111111111111111111111111111111111111111111111111111111
-- 117:0000000010000000100000001100000011000000110000001110000011100000
-- 129:0000122200012222000122220001222200122222001222220122222201222222
-- 130:1111111111111111111111111111111111111111111111111111111111111111
-- 131:1110001111100001111000011100000011000000110000001000000010000000
-- 132:1111111111111111111111111111111111111111011111110111111100111111
-- 133:1110000011110000111100001111000011111000111110001111100011111100
-- 144:0000000000000000000000010000000100000012000001220001122201122222
-- 145:1222222212222221222222212222222122222221222222212222222122222211
-- 146:1111111111111111111111111111111111111110111111101111111811111100
-- 147:1000000000000000000000000000000800008880088800008000000000000000
-- 148:0011111100011111000111118800111100881111000001110000011100000011
-- 149:1111110011111100111111101111111011111111111111111111111111111111
-- 150:0000000000000000000000000000000000000000100000001100000011000000
-- 160:1222222212222222012222220122222200122222000122220000112200000011
-- 161:2222221122222211222222112222221122222211222222112222222111111110
-- 162:1111110011111000111110001111000011100000110000001000000000000000
-- 164:0000001100000001000000000000000000000000000000000000000000000000
-- 165:1111111111111111111111110111111000011000000000000000000000000000
-- 166:1100000011000000100000000000000000000000000000000000000000000000
-- </TILES2>

-- <SPRITES>
-- 112:00000000000000000000000000000000000000000e0000e00e0000e00e0000e0
-- 113:0000000000000000000000000000000000000000000000000e0000e00e0000e0
-- 114:000000000000000000000000000000000000000f0000000e0000000e0000000e
-- 115:00000000000000000000000000000000000000f0000000ef0000000e0000000e
-- 117:00000000000000000000000000000000000000000e0000e00e0000e00e0000e0
-- 118:0000000000000000000000000000000000000000000000000f0000f00e0000e0
-- 128:00000000ddddddddeeeeeeeeecccccceec9cc9ceec9cc9ceecccccceeeeeeeee
-- 129:ddddddddeeeeeeeeecccccceec9cc9ceec9cc9ceecccccceeeeeeeee00000000
-- 130:000000000000dddd0ddddeeeeeeeeeeeeeeeeeeeeeeeeeee0eeeeeee000ddeee
-- 131:0000dddd0ddddeeeeeeeeeeeeeeeeeeeeeeeeeee0eeeeeee000ddeee00000000
-- 133:00000000ddddddddeeeeeeeeeeeeeeeeeeddddeeeeeeeeeeffeeeeff00ffff00
-- 134:ddddddddeeeeeeeeeeeeeeeeeeddddeeeeeeeeeeffeeeeff00ffff0000000000
-- 144:0deaaed0edeaaedeefeddefefde00edf0ee00ee00ee00ee00ff00ff00ff00ff0
-- 145:0eeaaed00feaaede0feddf0e0eeeefe00fe00ee00ff00ff000000ff000000000
-- 146:00edde0000effe0000efff00000ff000000ee000000eef00000fff0000000000
-- 147:00deedef0feddeffffedde0f0ff0d00000efee0f0fe00eef0f0000ff00000000
-- 148:00eeddf000eed0ffffedd0ffff0ef0000eee0ee00fe000ff00ff000000000000
-- 149:0ed88de0e0d88d0eefeddefeff0ee0ff0eeeeee00fe00ef00ff00ff000000000
-- 150:0ed88de00fe88d0e0fedde0e00eee0fe0ee00ef00fe000000ff0000000000000
-- 160:00000000ddddddddeeeeeeeeecccccceefccccfeecfccfceefccccfeeeeeeeee
-- 161:00000000ddddddddeeeeeeedccccccedc9cc9cedc9cc9cedccccccedeeeeeeed
-- 162:000000000ddddddddeeeeeddeccccedde9c9cedde9c9ceddeccccedd0eeeeedd
-- 163:0000000000000ddd0dddddddeedddddeeeeeeeeeeeeeeeee0eeeeeee0000eee0
-- 164:0000000000000ddd0dddddddeedddddceeeeddcceeeedd9c0eeeee9c0000eec0
-- 177:000000000edaade0e0eaae0eefeddefefde00edf0ee00ee00ff00ff00ff00ff0
-- 181:000000000ed88de0e0e88e0eefeddefeff0ee0ff0fe00ef00ff00ff000000000
-- 182:00000000000000000deaaed0edeaaedeefeddefefde00edf0ee00ee00ff00ff0
-- 183:000000000000000000000000000000000deaaed0edeaaedeefeddefefde00edf
-- 192:0000006000600000006000000000000000006000000060000600000006000060
-- 193:0060000000000000000060000000600006000000060000600000006000060000
-- 194:0000600000006000060000000600006000000060000600000006000000000000
-- 195:0600000006000060000000600006000000060000000000000000600006006000
-- 197:00000000ddddddddeeeeeeeeff9cc9ffff9cc9ffffccccffffcc99ffefeeeefe
-- 208:0000006000060000000600000000000000006000060060000600000000000060
-- 209:0006000000000000000060000600600006000000000000600000006000600000
-- 210:0000600006006000060000000000006000000060006000000060000000000000
-- 211:0600000000000060000000600060000000600000000000000000600000006000
-- 213:0feaaef000eaae0000edde0000e00e000ee00ee00ee00ee00ff00ff00ff00ff0
-- </SPRITES>

-- <SPRITES1>
-- 000:000000000000000000000000000000000000000000000000000000000000000f
-- 001:0000000000000000000000000000000000000000000000000fffffffffffffff
-- 002:000000000000000000000ffe0000f00f000ff00f000f000f0000000fff00dddf
-- 003:000000000000000000000000e0000000e0000000e0000000e0000000f0000000
-- 005:000000000000000000000000000000000000000000000000000000000fffffff
-- 006:00000000000000000000000000000ffe0000f00f000ff00f000f000f0000000f
-- 007:00000000000000000000000000000000e0000000e0000000e0000000e0000000
-- 008:000000000000000000000000000000000000000000000000000000000000000f
-- 009:0000000000000000000000000000000000000000000000000fffffffffffffff
-- 010:000000000000000000000ffe0000f00f000ff00f000f000f0000000fff00dddf
-- 011:000000000000000000000000e0000000e0000000e0000000e0000000f0000000
-- 016:000000ff0000eeee0000eeee0000eeee0000eedd0000eede0000eede0000eede
-- 017:ffeeeeeeeeeeeeeeeeeeeeeeeeeeddddddddeeeefeeeeeeeeeeecccceccccccc
-- 018:eeeeeeefeeeeeeefeeeeeddddddddeeeeeeeeeeeeeeeeccccccccccccccccccc
-- 019:fd000000fed00000dddd0000eefd0000efed0000ceed0000ceed0000ceed0000
-- 020:0000000f000000ff0000eeee0000eeee0000eeee0000eedd0000eede0000eede
-- 021:ffffffffffeeeeeeeeeeeeeeeeeeeeeeeeeeddddddddeeeefeeeeeeeeeeecccc
-- 022:ff00dddfeeeeeeefeeeeeeefeeeeeddddddddeeeeeeeeeeeeeeeeccccccccccc
-- 023:f0000000fd000000fed00000dddd0000eefd0000efed0000ceed0000ceed0000
-- 024:000000ff0000eeee0000eeee0000eeee0000eedd0000eede0000eede0000eede
-- 025:ffeeeeeeeeeeeeeeeeeeeeeeeeeeddddddddeeeefeeeeeeeeeeecccceccccccc
-- 026:eeeeeeefeeeeeeefeeeeeddddddddeeeeeeeeeeeeeeeeccccccccccccccccccc
-- 027:fd000000fed00000dddd0000eefd0000efed0000ceed0000ceed0000ceed0000
-- 032:0000eede0000eede0000eede0000eede0000eede0000eede0000eede0000eede
-- 033:ecccccccecccffccecccccfcecccc99cecccc99cecccc99cecccc99ceccccccc
-- 034:cccffcccccfccccccc99cccccc99cccccc99cccccc99cccccccccccccccccccc
-- 035:ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000
-- 036:0000eede0000eede0000eede0000eede0000eede0000eede0000eede0000eede
-- 037:ecccccccecccccccecccffccecccccfcecccc99cecccc99cecccc99cecccc99c
-- 038:cccccccccccffcccccfccccccc99cccccc99cccccc99cccccc99cccccccccccc
-- 039:ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000
-- 040:0000eede0000eede0000eede0000eede0000eede0000eede0000eede0000eede
-- 041:ecccccccecccffccecccccfcecccc99cecccc99cecccc99cecccc99ceccccccc
-- 042:cccffcccccfccccccc99cccccc99cccccc99cccccc99cccccccccccccccccccc
-- 043:ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000
-- 048:0000eede0000eede0000eede0000eede00000ede000000df0000000d00000000
-- 049:eccccccceccccccceccccccceccceeeefeeeeeeeeeeeeddddddddfff000eeeff
-- 050:cffcccccccccccccccccceeeeeeeeeeeeeeeeddddddddd00f0000000e0000000
-- 051:ceed0000ceed0000efed0000eefd0000ddd00000000000000000000000000000
-- 052:0000eede0000eede0000eede0000eede0000eede00000ede000000df0000000d
-- 053:eccccccceccccccceccccccceccccccceccceeeefeeeeeeeeeeeeddddddddfff
-- 054:cccccccccffcccccccccccccccccceeeeeeeeeeeeeeeeddddddddd00f0000000
-- 055:ceed0000ceed0000ceed0000efed0000eefd0000ddd000000000000000000000
-- 056:0000eede0000eede0000eede0000eede00000ede000000df0000000d00000000
-- 057:eccccccceccccccceccccccceccceeeefeeeeeeeeeeeeddddddddfff000eeeff
-- 058:cffcccccccccccccccccceeeeeeeeeeeeeeeeddddddddd00f0000000e0000000
-- 059:ceed0000ceed0000efed0000eefd0000ddd00000000000000000000000000000
-- 064:000000000000000000e0000e0eefffeeeeefffe0eeefff00eeee0000e00e0000
-- 065:00eeaaaaeeeeaaaaeee9aaaa0ed9aaaa0ed9aaaa0e9eeaaa00e9aeee00eeeaaa
-- 066:a0000000ae000000adde0000addee00daddeddddee00ddddad0000ddae000000
-- 067:000000000cc00000dcccc000ccccc000ccdccc00dceec0000e00e000dddddd00
-- 068:00000000000000000000000e000000ee00000eee0000fee00000fff0000efff0
-- 069:000eeeffeeeeaaaaeeeeaaaaeee9aaaa0ed9aaaa0ed9aaaa009eeaaa00e9aeee
-- 070:e0000000a0000000ae000000adde0000addee00daddeddddee00ddddad0000dd
-- 071:00000000000000000cc00000dcccc000ccccc000ccdccc00dceec0000e00e000
-- 072:0000000000000000000000000000000e0000000e0000000e0000000f0000000f
-- 073:00eeaaaaeeeeaaaaeee9aaaaeed9aaaae0d9aaaae09eeaaafce9aeeeccccccaa
-- 074:a0000000ae000000add00000adde0000addee00dee0eddddad00ddddae0000dd
-- 075:00000000000000000cc00000dcccc000ccccc000ccdccc00dceec0000e00e000
-- 080:0000000000000000000000000000000000000000000000000000000800000089
-- 081:00d0e0000ddd0eed00d000000880000008800000888000008990000099900000
-- 082:d0000000dd000000dee00000edd0000009900000099000008990000089900000
-- 083:d0000d00d0440d00d0440d00d0000d00d0000d000dddd0000000000000000000
-- 084:000eeee0000ee000000ee0000000000000000000000000000000000800000089
-- 085:00eeeaaa0ed0e0000ed00eed0880000008800000888000008990000099900000
-- 086:ae000000d0000000dd000000edd000000dd00000099000000990000009900000
-- 087:dddddd00d0000d00d0440d00d0440d00d0000d00d0000d000dddd00000000000
-- 088:0000000000000000000000000000000000000000000000000000000000000008
-- 089:ccccc000ccccceee0cce000e0008000e0888000088888008888fff0888ffff98
-- 090:d000000000000000e0000000e00000009e000000990000008800000088000000
-- 091:dddddd00d0000d00d0440d00d0440d00d0000d00d0000d000dddd00000000000
-- 096:0000009900000088000000880000008800000088000000000000000000000000
-- 097:8880000088880000899900009999000099990000000000000000000000000000
-- 098:88988888888888888888ffff888ffff008ffff000ffff0000000000000000000
-- 099:0000000080000000000000000000000000000000000000000000000000000000
-- 100:0000009900000088000000880000000800000000000000000000000000000000
-- 101:8880000088880000888800008880000000000000000000000000000000000000
-- 102:0999000009999990088999990888998808889888088888880008888800000000
-- 103:0000000000000000900000008900000088000000880000008800000000000000
-- 104:00000008000000080000000f0000000000000000000000000000000000000000
-- 105:8fffff99fffff088ffff00880000008800000088000000080000000000000000
-- 106:9900000099900000899000008888000088880000888800000000000000000000
-- 113:000000000000000000000000000000000000000000000000000000000fffffff
-- 114:00000000000000000000000000000ffe0000f00f000ff00f000f000f0000000f
-- 115:00000000000000000000000000000000e0000000e0000000e0000000e0000000
-- 116:000000000000000000000000000000000000000000000000000000000000000f
-- 117:0000000000000000000000000000000000000000000000000fffffffffffffff
-- 118:000000000000000000000ffe0000f00f000ff00f000f000f0000000fff00dddf
-- 119:000000000000000000000000e0000000e0000000e0000000e0000000f0000000
-- 128:0000000f000000ff0000eeee0000eeee0000eeee0000eedd0000eede0000eede
-- 129:ffffffffffeeeeeeeeeeeeeeeeeeeeeeeeeeddddddddeeeefeeeeeeeeeeecccc
-- 130:ff00dddfeeeeeeefeeeeeeefeeeeeddddddddeeeeeeeeeeeeeeeeccccccccccc
-- 131:f0000000fd000000fed00000dddd0000eefd0000efed0000ceed0000ceed0000
-- 132:000000ff0000eeee0000eeee0000eeee0000eedd0000eede0000eede0000eede
-- 133:ffeeeeeeeeeeeeeeeeeeeeeeeeeeddddddddeeeefeeeeeeeeeeecccceccccccc
-- 134:eeeeeeefeeeeeeefeeeeeddddddddeeeeeeeeeeeeeeeeccccccccccccccccccc
-- 135:fd000000fed00000dddd0000eefd0000efed0000ceed0000ceed0000ceed0000
-- 144:0000eede0000eede0000eede0000eede0000eede0000eede0000eede0000eede
-- 145:ecccccccecccccccecccffccecccccfcecccc99cecccc99cecccc99cecccc99c
-- 146:cccccccccccffcccccfccccccc99cccccc99cccccc99cccccc99cccccccccccc
-- 147:ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000
-- 148:0000eede0000eede0000eede0000eede0000eede0000eede0000eede0000eede
-- 149:ecccccccecccffccecccccfcecccc99cecccc99cecccc99cecccc99ceccccccc
-- 150:cccffcccccfccccccc99cccccc99cccccc99cccccc99cccccccccccccccccccc
-- 151:ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000ceed0000
-- 160:0000eede0000eede0000eede0000eede0000eede00000ede000000df0000000d
-- 161:eccccccceccccccceccccccceccccccceccceeeefeeeeeeeeeeeeddddddddfff
-- 162:cccccccccffcccccccccccccccccceeeeeeeeeeeeeeeeddddddddd00f0000000
-- 163:ceed0000ceed0000ceed0000efed0000eefd0000ddd000000000000000000000
-- 164:0000eede0000eede0000eede0000eede00000ede000000df0000000d00000000
-- 165:eccccccceccccccceccccccceccceeeefeeeeeeeeeeeeddddddddfff000eeeff
-- 166:cffcccccccccccccccccceeeeeeeeeeeeeeeeddddddddd00f0000000e0000000
-- 167:ceed0000ceed0000efed0000eefd0000ddd00000000000000000000000000000
-- 176:000000000000000000000000000000000000000e0000000e0000000e0000000e
-- 177:00eeaaaaeeeeaaaaeee9aaaaee09aaaaee08aaaaee08eaaae000aeeee00d000d
-- 178:a0000000ae000000add00000adde0000addee00dee0eddddad00ddddae0000dd
-- 179:00000000000000000cc00000dcccc000ccccc000ccdccc00dceec0000e00e000
-- 180:0000000000000000000000000000000e000000ee0000fee0000efe0000eeff00
-- 181:00eeaaaaeeeeaaaaeee9aaaae009aaaa0008aaaa0008eaaa0000aeee000d000d
-- 182:a0000000ae000000add00000adde0000addee00dee0eddddad00ddddae0000dd
-- 183:00000000000000000cc00000dcccc000ccccc000ccdccc00dceec0000e00e000
-- 192:000000de00000ddd00000ddd00000ddd00000ddd000000dd0000000000000000
-- 193:e0ddd0ddc00de00ecc0ee00ec00ee00ec00ee0eec00880080008800800099998
-- 194:d000000000000000e0000000e000000000000000000000000000000000000000
-- 195:dddddd00d0000d00d0440d00d0440d00d0000d00d0000d000dddd00000000000
-- 196:00eeee0000eeee0000ee0e000000000000000000000000000000000000000000
-- 197:00ddd0dd000de00e000ee00e000ee00e00ee000e00ee00090899000988990008
-- 198:d000000000000000e0000000e000000090000000900000009000000080000000
-- 199:dddddd00d0000d00d0440d00d0440d00d0000d00d0000d000dddd00000000000
-- 209:0008999900889999008888890088888800888888000888880000000000000000
-- 210:0000000080000000800000008800000088000000000000000000000000000000
-- 212:0000000000000008000000080000000800000000000000000000000000000000
-- 213:8899000988899009888990888888908888888888888888880000008800000000
-- 214:9900000099900000999000008999000088990000889900008888000000000000
-- </SPRITES1>

-- <MAP>
-- 000:000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9000000000000000000000000000000
-- 001:00000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c900c9c9c9c9c9c9c9c9c9c9c9c9c90000c59797979797979797979797979797979797d500c9c9c9c9c9c9c9c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900000000000000000000000000c9000000000000000000000000000000
-- 002:00000000000000000000000000000000000000000000000000000000000000c90000000000000000000008c900c9c9c90000000000000000c9c90000a69a000000c99ac90000000000000000009a8600c9000000000a1ac90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9000a1a251a1a1a1a251a1a1a00c90a1a251a351a451a551a6500000000
-- 003:00000000000000000000000000000000000000000000000000000000000000c9000025251a1a1a1a1a1a1ac900c9c9000000000a0000000000c90000a600000000000000000000000000000000008600c9002525250025c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900000000000000000000001a00c9000000000000000000001a00000000
-- 004:00000000000000000000000000000000000000000000000000000000000000c90a25250000000000000000c900c900000000001a0825250000c90000a600000045454545450000000000000000008600c9002500250025c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9001a1a1a1a1a1a1a1a1a1a1a00c9081a1a1a1a1a1a1a1a1a1a00000000
-- 005:00000000000000000000000000000000000000000000000000000000000000c90000000000000000000000c900c90000000000250000250000c90000a6000000458595a5450000000000000000008600c9002525352525c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900250000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c900000000
-- 006:00000000000000000000000000000000000000000000000000000000000000c90000000000000000000000c900c90000000000250000250000c90000a60a2525458696a6451a251a1a1a1a1a1a188600c9002525352525c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9001a1a1a1a1a08000000000000c9c9000000000a00000000c900000000
-- 007:00000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c900c90000252525352525250000c90000a6000000358797a7350000000000000000008600c9002500250025c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900000000000000000000000000c9c9000000001a00000000c900000000
-- 008:000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c90000250000250000000000c90000a600000035353535350000000000000000008600c9002525250025c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9000000001a00000000c900000000
-- 009:00000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c900c90000250000250000000000c90000a600000000000000000000000000000000008600c900000000001ac90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9000000001a00000000c900000000
-- 010:00000000000000000000000000000000000000000000000000000000000000c90000000000000000000008c900c900002525252500000000c9c90000a69a000000c99ac90000000000000000009a8600c900000000001ac90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900001a1a1a1a1a0000c900000000
-- 011:00000000000000000000000000000000000000000000000000000000000000c90000000000451a35251a1ac900c9c90000000000000000c9c9c90000c69595959595959595959597979797979795d600c9081a1a1a1a1ac90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900001a1a1a1a1a0000c900000000
-- 012:00000000000000000000000000000000000000000000000000000000000000c90000000000450000000000c900c9c9c9c9c9c9c9c9c9c9c9c9c900000000000000000000000000000000000000000000c9000000000000c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900001a1a2a1a1a0000c900000000
-- 013:00000000000000000000000000000000000000000000000000000000000000c90000000000450000000000c900000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c900c9c9c9c9c9c9c9c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900001a1a1a1a1a0000c900000000
-- 014:00000000000000000000000000000000000000000000000000000000000000c91a1a3535351a0000000000c900c9c9c9c9c9c9c9c9c9c9c9c9c90000c90025252500252525002525250000000000c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c900001a1a1a1a1a0000c900000000
-- 015:00000000000000000000000000000000000000000000000000000000000000c90a00000000000000000000c900c9c9000000000000000000c9c90000c90025002500250025002500250000000000c900c9c9c9c9c9c9c9c9c9c9c9c9c9c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9000000000000000000c900000000
-- 016:00000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c900c900000000000a0000000000c90000c90a252535253525352535253525351a1a08c900c9000000000000000000000000c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c900000000
-- 017:000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c90000252525352525250000c90000c90000002500250025002500250025000000c900c9000025252525252525000800c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 018:00000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c900c90000250000250000250000c90000c90000002525250025252500252525000000c900c9000025252525000025001a00c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 019:00000000000000000000000000000000000000000000000000000000000000c90a2525252500000000c9c9c900c90000250000250000250000c90000c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c9c900c9000000000025252525001a00c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 020:00000000000000000000000000000000000000000000000000000000000000c900000000250000000000c9c900c90000353535453535350000c900000000000000000000000000000000000000000000c90a1a25252535353525001a00c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 021:00000000000000000000000000000000000000000000000000000000000000c92525252535252525000000c900c90000250000250000250000c900000000000000000000000000000000000000000000c9000000000025252525251a00c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 022:00000000000000000000000000000000000000000000000000000000000000c92500000025000025000000c900c90000250000250000250000c900000000000000000000000000000000000000000000c9000000000025250000000000c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 023:00000000000000000000000000000000000000000000000000000000000000c92525252535252535252500c900c90000252525352525250000c900000000000000000000000000000000000000000000c9000000000025250000000000c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 024:00000000000000000000000000000000000000000000000000000000000000c90000000025000025002500c900c90000000000080000000000c900000000000000000000000000000000000000000000c9000000000000000000000000c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 025:00000000000000000000000000000000000000000000000000000000000000c900c9000025252535253525c900c9c9c9c9c9c9c9c9c9c9c9c9c900000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c9c90000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 026:00000000000000000000000000000000000000000000000000000000000000c900c9c90000000025002525c900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 027:00000000000000000000000000000000000000000000000000000000000000c900c9c9c900000025252525c900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 028:00000000000000000000000000000000000000000000000000000000000000c90000c9c9c9000000000025c900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 029:00000000000000000000000000000000000000000000000000000000000000c90000000000000000000008c900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 030:00000000000000000000000000000000000000000000000000000000000000c9c9c9c9c9c9c9c9c9c9c9c9c900000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- </MAP>

-- <WAVES>
-- 000:00000000ffffffff00000000ffffffff
-- 001:0123456789abcdeffedcba9876543210
-- 002:0123456789abcdef0123456789abcdef
-- 004:00000000000fffff00000000000fffff
-- </WAVES>

-- <SFX>
-- 000:00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000020a000000000
-- 001:0000000000000000000000000000100010001000100020002000300040004000500060007000700080009000a000b000c000d000e000e000f000f000300000000000
-- 002:000000000000000000000000000000001000100020003000400050006000700090009000a000b000c000d000d000d000d000d000e000e000f000f000310000000000
-- 003:000000000000000000000000000000001000100020003000400050006000700090009000a000b000c000d000d000d000d000d000e000e000f000f000320400000000
-- 004:000010001000100020002000300030004000500060006000700070008000800080009000900090009000a000a000a000a000a000a000a000a000a000400000000000
-- 007:01000100010001000100010001001100210031005100610071008100810091009100a100a100a100a10091009100910091009100a100c100d100f100431000000000
-- 008:040004000400040004000400040004000400040004000400040004000400040004000400040004000400040004000400040004000400040004000400400000000000
-- 009:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400d400d400d400e400e400f400f400400000000000
-- 010:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400d400d400d400e400e400f400f400412000000000
-- 011:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400d400d400d400e400e400f400f400420400000000
-- 012:04000400040004000400040004001400140024002400340044005400640074009400a400a400b400b400c400c400c400d400d400d400d400d400d400400000000000
-- 016:010001000100010001000100010001000100010001000100010001000100010001000100010001000100010001000100010001000100010001000100400000000000
-- 017:0100010001001100110011002100210031004100510061006100810091009100a100a100b100c100d100d100e100f100f100f100f100f100f100f100300000000000
-- 018:0100010001001100110011002100210031004100510061006100810091009100a100a100b100c100d100d100e100f100f100f100f100f100f100f100410000000000
-- 019:0100010011001100110011001100210021002100310031004100410051005100510051006100610071008100810091009100a100a100b100b100b100300400000000
-- 020:020002000200020002000200020002000200020002000200020002000200020002000200020002000200020002000200020002000200020002000200400000000000
-- 021:020012001200120022002200220032003200320042004200420052005200620072007200820082009200a200b200c200d200e200e200f200f200f200400000000000
-- 022:0200020002000200120012000200120012001200220022003200420042005200520062007200720082009200a200b200c200c200d200d200e200f200410000000000
-- 023:0200020012001200120022002200320042004200520062006200720072008200820092009200a200a200b200b200b200a200a2009200920092009200410000000000
-- 024:00001000100010002010201020102020302030102020303030404040504050506050706080709080a080a080b090b0a0c0b0d0b0e0c0f0d0f0e0f0e0295000000000
-- 025:00001000100010002010201020102020302030102020303030404040504050506050706080709080a080a080b090b0a0c0b0d0b0e0c0f0d0f0e0f0e02a5000000000
-- 026:00001000100010002010201020102020302030102020303030404040504050506050706080709080a080a080b090b0a0c0b0d0b0e0c0f0d0f0e0f0e02b5000000000
-- 028:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300400000000000
-- 029:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300410000000000
-- 030:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300420000000000
-- 031:0300030013001300130013001300230013002300230023003300430053004300730083009300a300a300b300c300c300e300e300f300f300f300f300430000000000
-- 034:23f033d043c063908370a360c350d340e330f3309320b300c300d300e300f300b300c300d300e300f300d300e300f300f300f300f300f300f300f300470000000000
-- 035:9f508f407f408f408f50af70af70bf80bf90bf90af90afa09fa09f909f803f403f404f506f809f909fa09fa09fa06fa04fa03fa03fa03fa03fa05fa06600000f0f00
-- 048:10003010403050306040705080608050a040b050c050e050f050f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000300000000000
-- 049:030023003330434053507370739093a0b3d0d3f0e300f300f300f300f300f300f300f300f300f300f300f300f300f300f300f300f300f300f300f300310000000000
-- 050:2200220042007200920092008200320012002200820082007200320032007200420032001200120032006200820082007200520032003200820082002100000f0000
-- 051:30f070c09090c060e030f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000200000000000
-- 052:f020f020e020e000e000e000d040d040c040c000b000b000b040a04090408000800070006040604050404000300030002040104010400000000000005000005fcd00
-- 053:1020102020202000200030003040404040404060506060606040704070408020802090209020a020a040b000b000b000c040c040d040d000e000e000580000e06d00
-- 054:1020102020202000200030003040404040404020502060206040704070408060806090609020a020a040b000b000b000c040c040d040d000e000e000500000e06d00
-- 055:3010502060308040a060c070e070f060f020f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000380000000000
-- </SFX>

-- <PATTERNS>
-- 000:e472570a4100e47057000000000000000000e47057000000c00057000000c00057000000000000000000c00057000000500059000000500059000000000000000000400059000000e00057000000e00057000000900057000000000000000000e00057000000e00057000000000000000000e00057000000c00057000000c00057000000000000000000c00057000000a00057000000a00057000000c00057000000c00057000000e00057000000e00057000000000000000000900057000000
-- 001:e3364604a100000000000000000000000000400048000000c00046000000000000000000000000000000c00046000000500048000000000000000000000000000000700048000000500048000000e00046000000900046000000c00046000000e00046000000000000000000000000000000400048000000c00046000000000000000000000000000000c00046000000a00046000000000000000000c00046000000000000000000e00046000000000000000000000000000000000000000000
-- 002:e00035000000000000000000400037000000000000000000500037000000000000000000400037000000000000000000500037000000000000000000700037000000000000000000900037000000700037000000500037000000400037000000e00035000000000000000000400037000000000000000000500037000000000000000000400037000000000000000000700037000000000000000000500037000000000000000000e00035000000000000000000900037000000000000000000
-- 003:4881eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb0000004000eb0000004000eb0000004000d30000004000eb000000
-- 004:9a41a60000007000a60000006000a6000000e000a40000009000a60000007000a60000006000a6000000e000a40000007000a60000005000a60000004000a6000000c000a40000007000a60000005000a60000004000a6000000c000a40000005000a60000004000a6000000e000a4000000a000a40000005000a60000004000a6000000e000a4000000a000a4000000c000a40000009000a4000000c000a40000009000a4000000d000a40000009000a4000000d000a40000004000a6000000
-- 005:ecc1c40000000000000000000000000000000000000000009000c4000000000000000000000000000000000000000000e000c4000000000000000000000000000000000000000000000000000000000000000000c000c40000000000000000005000c6000000000000000000000000000000000000000000c000c40000000000000000000000000000000000000000005000c60000000000000000000000000000000000000000000000000000000000000000005000c6000000000000000000
-- 006:e00015000000000000000000900015000000000000000000e00015000000000000000000900015000000000000000000e00015000000000000000000900015000000000000000000e00015000000000000000000c00015000000000000000000500017000000000000000000c00015000000000000000000500017000000000000000000c00015000000000000000000500017000000000000000000c00015000000000000000000500017000000000000000000c00015000000000000000000
-- 007:7000c6000000000000000000000000000000000000000000e000c4000000000000000000000000000000000000000000b000c60000000000000000007000c60000000000000000000000000000000000000000004000c60000000000000000009000c60000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000991000000000881000000000771000000000661000000000551000000000441000000000221000000001000000ff100
-- 008:700015000000000000000000b00015000000000000000000700015000000000000000000b00015000000000000000000700015000000000000000000b00015000000000000000000b00017000000000000000000700017000000000000000000500017000000000000000000900015000000000000000000400017000000000000000000900015000000000000000000500017000000000000000000900015000000000000000000400017000000000000000000900015000000000000000000
-- 009:acc146000000000000000000000000000000000000000000c00046000000000000000000000000000000000000000000a00046000000000000000000000000000000000000000000000000000000000000000000700046000000000000000000900026000000000000000000000000000000000000000000e00046000000000000000000000000000000000000000000500048000000000000000000000000000000000000000000000000000000000000000000e00046000000000000000000
-- 010:e00015000000000000000000a00015000000000000000000e00015000000000000000000a00015000000000000000000e00015000000000000000000a00015000000000000000000500017000000000000000000400017000000000000000000e00015000000000000000000900015000000000000000000e00015000000000000000000900015000000000000000000e00015000000000000000000900015000000000000000000500017000000000000000000400017000000000000000000
-- 011:4aa148000000000000000000000000000000000000000000500048000000000000000000000000000000000000000000400048000000000000000000000000000000000000000000000000000000000000000000b000260000000000000000004000480000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000881000000000771000070000661000000000551000000009441c6000000d331c60000004221c80000009111c8000000
-- 012:d00017000000000000000000900017000000000000000000e00017000000000000000000900017000000000000000000400019000000000000000000900017000000000000000000500019000000000000000000900017000000000000000000400019000000000000000000900017000000000000000000e00017000000000000000000900017000000000000000000d00017000000000000000000900017000000000000000000400017000000000000000000900017000000000000000000
-- 013:700077000000000000000000000000000000000000000000000000000000000000000000400077000000000000000000900077000000000000000000700077000000000000000000400077000000000000000000e00075000000000000000000400077000000000000000000000000000000000000000000d00075000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000400077000000000000000000
-- 014:988126000000d00026000000400028000000900028000000900026000000d00026000000400028000000900028000000900026000000d00026000000400028000000700028000000900026000000d00026000000400028000000700028000000900026000000d00026000000400028000000500028000000900026000000d00026000000400028000000500028000000900026000000d00026000000f00026000000400028000000900026000000d00026000000f00026000000400028000000
-- 015:4881fb0000000000000000004000fb0000000000004000fb4000fb0000000000000000004000eb0000000000000000004881fb0000000000000000004000fb0000000000004000fb4000fb0000004000fb0000004000eb0000000000000000004881fb0000000000000000004000fb0000000000004000fb4000fb0000000000000000004000eb0000000000000000004881fb0000000000000000004000fb0000000000004000fb4000fb0000004000fb0000004000eb000000000000000000
-- 016:500077000000000000000000500077000000000000000000000000000000000000000000e00075000000000000000000500077000000000000000000b00077000000000000000000900077000000000000000000700077000000000000000000900077000000000000000000900077000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 018:e00046000000000000000000000000000000000000000000000000000000000000000000e00046000000000000000000c00046000000000000000000a00046000000000000000000900046000000000000000000700046000000000000000000900046000000000000000000000000000000700046000000600046000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00046000000000000000000000000000000000000000000
-- 019:c00046000000000000000000000000000000000000000000000000000000000000000000900046000000000000000000d000460000000000000000000000000000000000000000000000000000000000000000009000460000000000000000004000480000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000aa100000000088100000000066100000000044100000000022100000000000000000000011100000000000000000000
-- 020:400027000000700027000000a00027000000500029000000400027000000700027000000a00027000000500029000000400027000000700027000000900027000000e00027000000400027000000700027000000a00027000000e00027000000e00025000000900027000000c00027000000e00027000000e00025000000900027000000c00027000000e00027000000e00025000000900027000000c00027000000600029000000e00025000000900027000000c00027000000600029000000
-- 021:400027000000600027000000c00027000000400029000000400027000000600027000000c00027000000400029000000400027000000900027000000b00027000000d00027000000400027000000900027000000b00027000000d00027000000d00025000000400027000000900027000000d00027000000900027000000d00027000000400029000000900029000000900027000000d00027000000400029000000900029000000900027000000d00027000000400029000000b00029000000
-- 022:9a41a60000007000a60000006000a6000000e000a40000009000a60000007000a60000006000a6000000e000a40000007000a6000000b000a6000000e000a60000007000a8000000b000a80000007000a8000000e000a6000000b000a60000009000a60000006000a60000009000a6000000b000a6000000c000a6000000b000a6000000c000a6000000e000a60000004000a8000000e000a60000004000a80000006000a80000009000a8000000b000a8000000c000a8000000e000a8000000
-- 023:4881d90000000000000000004000e90000004000f90000004000d90000000000000000004000d90000000000000000004000e90000004000f90000004000d90000000000000000004000d90000000000000000004000e90000004000f90000004000d90000000000000000004000d90000000000000000004000e90000004000f90000004000d90000000000000000004000d90000000000000000004000e90000004000f90000004000d90000000000000000004000d9000000000000000000
-- 024:e3364604a100000000000000000000000000000000000000000000000000000000000000000000000000000000000000400048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000500048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000700048000000000000000000000000000000000000000000900048000000000000000000000000000000000000000000
-- 025:4881f90000004880f90000004000e90000004000f90000004000d90000000000000000004000d90000000000000000004880f90000004880f90000004000e90000004000f90000004000d90000000000000000004000d90000000000000000004881f90000004881f90000004000e90000004000f90000004000d90000004880f90000004880f90000004000e90000004000f90000004000f90000004000f90000004000f90000004000f90000004000f90000004000f94000f94000f94000f9
-- 026:93364804a100002400000000000000000000000000000000000000000000000000000000000000000000000000000000b00048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c00048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000d0004800000000000000000000000000000000000000000040004a000000000000000000000000000000000000000000
-- 027:700026000000000000000000e00024000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000700026000000e00024000000700026000000900026000000b00026000000c00026000000900026000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00046000000000000000000000000000000000000000000
-- 028:4000a50000000000000000000000000000004000ff4000ff4000ff0000004000ff0000004000ff0000000000000000004000a50000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004000a50000000000000000000000000000004000ff4000ff4000ff0000004000ff0000004000ff0000000000000000004000a5000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 029:700015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000500015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 030:900026000000000000000000500026000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900026000000700026000000500026000000e00024000000500026000000900026000000700026000000000000000000e00026000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c00046000000000000000000000000000000000000000000
-- 031:4000a50000000000000000000000000000004000ff4000ff4000ff0000004000ff0000004000ff0000000000000000004000a50000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004000a50000000000000000000000000000004000ff4000ff4000ff0000004000ff0000004000ff0000000000000000004000a50000000000000000004000ff4000ff4000ff4000ff4000cf000000000000000000000000000000000000000000
-- 032:000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e000c4000000000000000000000000000000000000000000
-- 033:500015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000400015000000000000000000000000000000000000000000000000000000000000000000000000000000000000500015700015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00015000000000000000000000000000000000000000000
-- 034:b00026000000000000000000700026000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000b00026000000900026000000700026000000900026000000b00026000000c00026000000e00026000000000000000000900026000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00036400038e00046000000000000000000000000000000000000000000
-- 035:7000b6000000000000000000e000b40000000000000000000000000000000000000000000000000000000000000000000000000000000000000000007000b6000000c000b6000000b000b60000007000b60000005000b60000007000b60000009000b60000000000000000005000b60000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000005000b67000c65000c6000000000000000000000000000000000000000000
-- 036:e00036000000000000000000900036000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900036000000700036000000500036000000e00034000000500036000000900036000000747036000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000747246000000000000000000000000000000000000000000
-- 037:5000b6000000000000000000c000b6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c000b6000000a000b60000009000b60000005000b60000009000b6000000c000b6000000b000b6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e372c6030000000000000000000000000000000000000000
-- 038:ff4146000000000000000000000000000000000000000000000000000000000000000000c00046000000000000000000500048000000000000000000f00046000000000000000000000000000000000000000000000000000000f00046500048700048000000000000000000eff1460000000dd1000000000bb1000000000aa100000000099100000000088100000000077100000000066100000000055100000000044100000000033100000000022100000000011100000000100000000000
-- 039:c372c604f100000000000000000000000000000000000000000000000000000000000000000000000000000000000000e372c6050000000000000000000000000000000000000000000000000000000000000000e3a2c6000000000000000000e392c6000000000000000000b382c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 040:f00046000000000000000000000000000000000000000000000000000000000000000000c00046000000000000000000500048000000000000000000f00046000000000000000000000000000000000000000000000000000000c00046f00046e000460000000000000000007000480000000dd1000000000bb1000000000aa100000000099100000000088100000000077100000000066100000000055100000000044100000000033100000000022100000000011100000000100000000000
-- 041:4661ff0000004000ff0000004000ff0000004000ff0000004000cf0000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000cf0000004000ff4000ff4000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000cf0000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004000cf0000004000ff4000ff4000ff0000004000ff000000
-- 042:c00015000000f00015000000700017000000c00017000000e00017000000c00017000000700017000000c00015000000e00015000000500017000000900017000000500019000000000000000000f00017000000e00017000000000000000000700015000000b00015000000e00015000000b00017000000000000000000900017000000700017000000b00015000000700015000000b00015000000e00015000000b00017000000000000000000900017000000700017000000000000000000
-- 043:900046000000000000000000000000000000000000000000900046000000700046000000600046000000700046000000900046000000000000000000000000000000000000000000f00046000000000000000000000000000000000000000000e00046000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000c00046000000000000000000000000000000000000000000900046000000000000000000000000000000000000000000
-- 044:c00015000000f00015000000700017000000c00017000000e00017000000c00017000000700017000000c00015000000e00015000000500017000000900017000000500019000000000000000000f00017000000e00017000000000000000000700015000000b00015000000e00015000000b00017000000000000000000900017000000700017000000b00015000000700015000000b00015000000e00015000000c00017000000000000000000900017000000700017000000000000000000
-- 045:9592c6000000000000000000000000000000000000000000000000000000000000000000a000c60000000000000000009000c60000000000000000000000000000000000000000007582c60000000000000000000000000000000000000000006382c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e472c4000000000000000000000000000000000000000000e7a2c4000000000000000000000000000000000000000000
-- 046:e00015000000c00015000000900015000000e00015000000000000000000c00015000000900015000000c00015000000e00015000000000000002400500017000000000000000400e00015000000c00015000000900015000000c00015000000e00015000000c00015000000900015000000e00015000000000000000000c00015000000900015000000c00015000000e00015000000000000002400600017000000000000000400e00015000000000000000000c00015000000000000000000
-- 047:c00015000000f00015000000700017000000c00017000000e00017000000c00017000000700017000000c00015000000e00015000000500017000000900017000000500019000000000000000000000000000000000000000000000000000000700017000000700017000000000000000000000000000000000000000000000000000000700017000000700017000000000000000000c00017000000b00017000000700017000000500017000000700017000000700017000000000000000000
-- </PATTERNS>

-- <PATTERNS1>
-- 000:4e4146000000800046000000b00046000000f00046000000000000000000000000000000000000000000000000000000faa136000000f66136000000f33136000000f11136000000f66136000000f33136000000f11136000000f111360000004e4146000000800046000000b00046000000600048000000000000000000000000000000000000000000000000000000888136000000b77136000000f66136000000655138000000877136000000b55136000000f33136000000611138000000
-- 001:4ff1a30000000000000000000aa1000000000000000000004aa0c10000000000000000000000000000000000000000004991f90000004771f90000004551f90000004331d90000004221f90000004221f90000004111f90000004111f90000004ff1a30000000000000000000aa1000000000000000000004aa0c10000000000000000000000000000000000000000004991f90000004771f90000004551f90000004331d90000004221f90000004221f90000004111f90000004111f9000000
-- 002:04a100002400000000000000000000000000000000000000f42677000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000600079000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 003:800015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000600015000000800015000000600015000000800015000000b00015000000a00015000000600015000000800015000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000600015000000800015000000600015000000800015000000b00015000000d00015000000f00015000000600017000000
-- 004:fe4146000000600048000000a00048000000d00048000000000000000000000000000000000000000000000000000000daa138000000d66138000000d33138000000d11138000000d88138000000d66138000000d44138000000d22138000000cf4148000000d00048000000800048000000600048000000000000000000000000000000000000000000000000000000caa138000000c66138000000c33138000000c11138000000c88138000000c66138000000c44138000000c22138000000
-- 005:04e10000000000000000000000000000000000000000000082727900000000000000000008a10000000000000000000004810000000000000000000002410000000000000000000001210000000000000000000001110000000000000000000010000000000000000000000004e10000000000000000000062927900000000000000000008a100000000000000000000048100000000000000000000024100000000000000000000012100000000000000000000011100000000000000000000
-- 006:d00015000000000000000000000000000000000000000000100000000000000000000000000000000000700015000000d00015000000d00015000000000000000000000000000000f00035000000000000000000d00015000000000000000000c00015000000d00015000000500017000000f00035000000000000000000000000000000000000000000000000000000f00015000000d00015000000c00015000000d00015000000c00015000000800015000000a00015000000600015000000
-- 007:0000000000000000000000000000000000000000000000004991c30000000000000000000000000000000000000000004991f90000004771f90000004551f90000004331d90000004771f90000004551f90000004441f90000004221d90000000000000000000000000000000000000000000000000000004991c30000000000000000000000000000000000000000004991f90000004771f90000004551f90000004331d90000004771f90000004551f90000004441f94020f94220f94220f9
-- 008:ae4148000000000000000000d00048000000000000000000a00048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000f00046000000000000000000000000000000600048000000800048000000f00048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 009:f3727704a100000000000000000000000000000000000000000000000000000000000000000000000000000000000000629279000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000847279000000000000000000800079000000000000000000a37279000000000000000000847279000000000000000000000000000000000000000000600079000000000000000000000000000000000000000000
-- 010:ff41a60000006000a6000000a000a6000000d000a6000000f000a60000006000a6000000a000a6000000d000a6000000f000a60000006000a6000000a000a6000000d000a60000005000a80000006000a80000005000a8000000d000a6000000f000a60000006000a6000000a000a6000000d000a6000000f000a60000006000a6000000a000a6000000d000a6000000f000a60000006000a6000000a000a6000000d000a60000005000a80000006000a80000005000a8000000d000a6000000
-- 011:f4f175041600000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000500077000000000000000000000000000000000000000000600077000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000800077000000000000000000000000000000000000000000
-- 012:a4e177041600000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000d00077000000000000000000000000000000000000000000c00077000000000000000000000000000000000000000000000000000000000000000000d00077000000000000000000f00077000000000000000000000000000000d00077000000c00077000000000000000000000000000000000000000000
-- 013:faa192000000000000000000f00090000000000000000000f00090000000000000000000f00090000000000000000000f00090000000000000000000f00090000000000000000000f00090000000600092000000a00092000000d00092000000f00092000000000000000000f00090000000000000000000f00090000000000000000000f00090000000000000000000f00092000000d00092000000a00092000000d00092000000c00092000000800092000000a00092000000600092000000
-- 014:f3a275000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00075000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 015:f000a60000006000a6000000a000a6000000d000a6000000f000a60000006000a6000000a000a6000000d000a6000000f000a60000006000a6000000a000a6000000d000a6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 016:f38275000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e38275000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e46275000000000000000000000000000000000000000000e38275000000000000000000000000000000000000000000
-- 017:f3827504f100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e38275000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 018:ff41a60000006000a6000000a000a6000000d000a6000000fd41a60000006000a6000000a000a6000000d000a6000000fb41a60000006000a6000000a000a6000000d000a6000000f931a60000006000a6000000a000a6000000d000a6000000f731a60000006000a6000000a000a6000000d000a6000000f531a60000006000a6000000a000a6000000d000a6000000f321a60000006000a6000000a000a6000000d000a6000000f111a60000006000a6000000a000a6000000d000a6000000
-- 019:af41c60024000000000000000000000000000000000000000000000000000000000000008000c60000000000000000006000c60000000000000000000000000000000000000000008000c6000000000000000000000000000000000000000000a000c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000a000c4000000d000c4000000f000c40000004000c6f000c4d000c4000000f000c4000000d000c4000000
-- 020:0ff100000000a02415000000a00017000000800017600017800017600017f00015000000600017000000800017000000000000000000800017000000000000000000800017000000000000000000800017000000600017000000800017000000500017000000000000000000000000000000000000000000000000000000000000000000f00015000000e00015000000000000000000a00035000000000000000000a00037000000000000000000000000000000000000000000000000000000
-- 021:4881950000000000000000004000950000000000000000004000930000000000000000004000950000000000000000004aa1950000000000000000004000950000000000000000004000930000000000000000004000950000000000000000004aa1950000000000000000004000950000000000000000004000930000000000000000004000950000000000000000004aa1950000000000000000004000950000000000000000004000930000000000000000004000f94000f94000f94000f9
-- 022:ff41c6000000000000000000000000000000d000c6000000000000000000000000000000c000c60000000000000000000000000000008000c6000000000000000000000000000000a000c6000000000000000000d000c6000000000000000000a000c60000000000000000000000000000008000c60000000000000000000000000000006000c6000000000000000000000000000000f000c40000000000000000000000000000006000c60000000000000000008000c6000000000000000000
-- 023:af41c60024000000000000000000000000000000000000000000000000000000000000008000c60000000000000000006000c60000000000000000000000000000000000000000008000c6000000000000000000000000000000000000000000a000c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 024:a4f146000000000000000000000000000000800046000000000000000000000000000000600046000000000000000000000000000000f00044000000000000000000000000000000f00044000000000000000000f00044000000000000000000f00044000000000000000000000000000000d00044000000000000000000000000000000c00044000000000000000000000000000000800044000000000000000000000000000000a00044000000000000000000a00044000000000000000000
-- 025:000000000000600035f00035000000000000800035000000000000800037000000000000a00035000000000000a00037000000000000a00037000000000000a00035000000000000a00037800037600037500037800037600037500037f00035f00035000000c00035800035000000000000a00035000000000000500037000000000000600037000000000000f00035000000000000600037000000000000f00035000000000000600037500037f00035d00035b00035f00035600037a00037
-- 026:488195000000f000ff000000400095000000f000ff000000400093000000f000ff000000400095000000f000ff0000004aa195000000f000ff000000400095000000f000ff000000400093000000f000ff000000400095000000f000ff0000004aa195000000f000ff000000400095000000f000ff000000400093000000f000ff000000400095000000f000ff0000004aa195000000f000ff000000400095000000f000ff000000400093000000f000ff0000004000f94000f94000f94000f9
-- 027:400093000000f000ff0000004000f9000000f000ff000000400093000000f000ff0000004000f9000000f000ff000000400093000000f000ff0000004000f9000000f000ff000000400093000000f000ff0000004000f9000000f000ff000000400093000000f000ff0000004000f9000000f000ff000000400093000000f000ff0000004000f9000000f000ff000000400093000000f000ff0000004000f9000000f000ff000000400093000000f000ff0000004000f9000000f000ff000000
-- 028:af41c6f000c65000c8e000c6000000000000000000000000000000000000000000000000000000000000000000000000d000c40000000000000000000000000000000000000000008000c4000000000000000000000000000000000000000000000300000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 029:a00035e00035500037800037000000000000000000000000000000000000000000000000000000000000000000000000a00035000000000000000000000000000000000000000000b00035000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 030:400093000000f000ff0000004000f9000000400093400093000000000000f000ff0000004000f90000000000000000000000000000000000000000004000f9000000000000000000400093000000000000000000f000fff000fff000fff000ff000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 031:4f4146000000800046000000b00046000000f00046000000462146000000800046000000b00046000000f000460000004f4146000000800046000000b00046000000f00046000000462146000000800046000000b00046000000f000460000004f4146000000800046000000a00046000000d00046000000462146000000800046000000a00046000000d000460000004f4146000000800046000000a00046000000d00046000000862146000000a00046000000d00046000000600048000000
-- 032:400035000000000000000000000000000000000000000000100000000000000000000000000000000000b00033000000400035000000000000000000400035000000000000000000000000000000000000000000100000000000000000000000a00035000000000000000000000000000000000000000000100000000000000000000000000000000000b00035000000a00035000000000000000000a00035000000000000000000000000000000000000000000800035000000000000000000
-- 033:b881ed0000000000000000004000df0000004000df000000b000c30000000000000000009000a3000000b000df000000baa0e50000000000000000004000df0000004000df000000b000c3000000000000000000b000df000000b000df000000baa0e50000000000000000004000df0000004000df000000b000e3000000000000000000b000df000000b000df000000baa0e50000000000000000004000df0000004000df000000b000c3000000000000000000b000a3000000b000df000000
-- 034:64f196000000000000000000800096000000000000000000b00094000000400096000000600096000000d00096000000b00096000000000000000000a00096000000f00096000000a00096000000000000000000800096000000000000000000a00096000000000000000000800096000000000000000000a00096000000800096000000a00096000000b00096000000400096000000000000000000d00094000000400096000000a00096000000800096000000600096000000800096000000
-- 035:44b246000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000d00044000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00044000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900046000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 036:a000a20000008000a20000000000000000008000a20000000000000000008000a20000000000000000008000a2000000a000a2000000d000a2000000000000000000d000a2000000000000000000d000a2000000000000000000d000a2000000d000a20000006000a20000000000000000006000a20000000000000000006000a20000000000000000006000a20000006000a20000008000a20000000000000000008000a2000000d000a20000000000000000005000a4000000000000000000
-- 037:4881ff0000004000ff0000004000ff0000004000ff4000ff4000ff0000004000ff0000004000ff0000004000ff4000ff4000ff0000004000ff0000004000ff0000004000ff4000ff4000ff0000004000ff0000004000ff0000004000ff4000ff4000ff0000004000ff0000004000ff0000004000ff4000ff4000ff0000004000ff0000004000ff0000004000ff4000ff4000ff0000004000ff0000004000ff0000004000ff4000ff4000ff0000004000ff0000004000ff4000ff4000ff4000ff
-- 038:a4a196000000b00096000000800098000000d00096000000a00096000000b00096000000800098000000d00096000000d00096000000f00096000000a00096000000800096000000d00096000000f00096000000a00096000000800096000000800096000000a00096000000500096000000f00094000000600096000000800096000000500096000000f00094000000f00094000000600096000000d00096000000b00096000000a00096000000b00096000000800098000000f00096000000
-- 039:bf41c6000000d044c6000000b000c6000000d000c60000008140c6000000000000000000f000c6000000000000000000000000000000000000000000d000c6000000b000c6000000d000c6000000b000c60000008000c60000000000000000000000000000000000000000006000c60000008000c60000009000c6000000d000c60000004000c8000000000000000000000000000000000000000000f000c60000004000c80000006000c80000004000c8000000f000c60000006000c8000000
-- 040:447246000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000d00044000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00044000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900046000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 041:b410c4000000000000000000000000000000000000000000000000000000000000000000000000000000d000a40000008000a4000000000000000000f000c4000000000000000000000000000000000000000000000000000000000000000000a000c4000000000000000000000000000000000000000000000000000000000000000000000000000000d000c40000006440c4000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 042:483146000000800046000000b00046000000f00046000000431146000000800046000000b00046000000f00046000000483146000000800046000000b00046000000f00046000000431146000000800046000000b00046000000f00046000000483146000000800046000000a00046000000d00046000000431146000000800046000000a00046000000d00046000000483146000000800046000000a00046000000d00046000000831146000000a00046000000d00046000000600048000000
-- 043:a38196000000b00096000000800098000000d00096000000a00096000000b00096000000800098000000d00096000000d00096000000f00096000000a00096000000800096000000d00096000000f00096000000a00096000000800096000000800096000000a00096000000500096000000f00094000000600096000000800096000000500096000000f00094000000f00094000000600096000000d00096000000b00096000000a00096000000b00096000000800098000000f00096000000
-- 044:b410c4000000000000000000000000000000000000000000000000000000000000000000000000000000d000a40000008000a4000000000000000000f000c40000000000000000000000000000000000000000000000000000000000000000006000c6000000000000000000000000000000000000000000000000000000000000000000000000000000f000c4000000a440c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 045:447246000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000d00044000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000f37244000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000a3a244000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- </PATTERNS1>

-- <PATTERNS2>
-- 000:7aa146000000b00046000000e00046000000c00046000000900046000000b00046000000b00046000000e00046000000400048000000500048000000400048000000500048000000700048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 001:7472c60881000000000000000000000000009372c6000000000000000000000000000000b362c6000000000000000000000000000000f262c6000000000000000000000000000000b382c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 002:0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004000ff0000004000ff0000004000eb0000004000eb0000004000eb000000010300000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 003:fbb116000000000000000000f00026000000f00026000000000000000000f00026000000c00016000000000000000000c00026000000c00026000000000000000000c00026000000b00016000000000000000000700026000000700026000000000000000000700026000000700026000000b00026000000e00026000000900028000000e00026000000b00026000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 004:f472c404f0000000000000000000000000000000000000000000000000000000000000005000c60000000000000000000000000000000000000000000000000000000000000000007000c60000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000005000c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 005:4881a50000004881ff0000004000ff0000004000ff0000000000004000ff4000ff0000004880a50000004000ff0000004000ff0000004000ff0000000000004000ff4000ff0000004881a50000004000ff0000004000ff0000004000ff0000004000ff0000004000ff0000004881a50000004000ff0000004000ff0000004881a54000ff4000ff0000004000ff000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 006:f00016000000000000000000f00026000000f00026000000000000f00026f00026000000c00016000000000000000000c00026000000c00026000000000000000000c00026000000b00016000000000000000000700026000000000000000000700026000000000000000000500028000000e00026000000500028000000c00028000000b00028000000700028000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 007:f000460000000000000000000cc1000000000000000000000aa100000000000000000000599048000000000000000000000000000000000000000000000000000000000000000000700048000000000000000000000000000000000000000000000000000000000000000000000000000000b00028000000700028000000c00028000000b00028000000700028000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 008:f426c60000000000000000000000000000000000000000000000000000000000000000005000c80000000000000000000000000000000000000000000000000000000000000000007000c8000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010300000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 009:738246000000000000000000000000000000000000000000000000000000000000000000900046000000000000000000000000000000000000000000000000000000000000000000b00046000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 010:9f41c60000007000c60000006000c6000000e000c40000004000c8000000000000000000000000000000e000a6000000000000000000c000a6c000a6c000a6000000b000c60000009000c6000000c000c6000000b000c60000007000c60000006000c60000007000c60000009000c6000000c000c4000000e000c4000000000000000000c000c40000007000c60000000000000000000000000000000000000000000000000000000000000000006000c6000000000000000000000000000000
-- 011:900037000000000000000000000000000000000000000000700037000000000000000000000000000000600017000000000000000000e00015e00015e00015000000e00015000000600017000000700017000000900017000000c00017000000900037000000000000000000000000000000000000000000700035000000000000000000000000000000900035000000000000000000000000000000000000000000000000000000000000000000c00035000000000000000000000000000000
-- 013:e472770aa100000000000000000000000000000000000000438279000000000000000000000000000000c47277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000a47277000000000000000000000000000000000000000000000000000000000000000000000000000000c00077000000000000000000000000000000000000000000000000000000000000000000438279000000000000000000000000000000
-- 014:4771ff0000004000ff0000004000ff0000004000ff0000004000df0000004000ff4000ff4000ff0000004aa0ff0000004aa0ff0000004000ff0000004000ff0000004000ff0000004000df0000004000ff4000ff4000ff0000004aa0ff0000004aa0ff0000004000ff0000004000ff0000004000ff0000004000df0000004000ff4000ff4000ff0000004aa0ff0000004aa0ff0000004000ff0000004000ff0000004000ff0000004000df0000004000ff4000ff4000ff0000004aa0ff000000
-- 015:ef4144000000600046000000900046000000e00046000000400048000000e00046000000900046000000600046000000ef4144000000600046000000900046000000e00046000000400048000000e00046000000900046000000600046000000c00044000000400046000000700046000000c00046000000e00046000000c00046000000700046000000400046000000c00044000000400046000000700046000000c00046000000e00046000000c00046000000700046000000400046000000
-- 016:e4f115000000c00015000000e00015000000000000000000000000000000e00015000000000000000000e00015000000e00015000000c00015000000e00015000000000000000000000000000000e00015000000000000000000e00015000000700017000000c00017000000400017000000000000000000000000000000400017000000000000000000400017000000700017000000c00017000000400017000000000000000000000000000000400017000000000000000000700017000000
-- 017:4f4146000000700046000000c00046000000400048000000700048000000400048000000c00046000000700046000000400046000000700046000000c00046000000400048000000700048000000400048000000c00046000000700046000000b00044000000e00044000000700046000000b00046000000900048000000b00046000000700046000000e00044000000b00044000000e00044000000700046000000b00046000000900038000000b00036000000900038900038900038900038
-- 018:c00017000000700017000000400019000000000000000000000000000000400019000000000000000000700017000000c00017000000700017000000400019000000000000000000000000000000500019000000000000000000400019000000e00017000000700019000000b00017000000000000000000000000000000c00017000000000000000000b00017000000e00017000000700019000000b00017000000000000000000000000000000b00017000000000000000000b00017000000
-- 019:af4144000000e00044000000500046000000900046000000900048000000000000000000000000000000700048500048400048000000000000000000000000000000400048500048400048000000e00046000000400048000000c00046000000e00046000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 020:af4146000000e00046000000500048000000900048000000c00048000000000000000000000000000000c00048a00048900048000000000000000000000000000000900048700048900048000000700048000000500048000000700048000000900048a00048900048000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 021:e372770aa100000000000000000000000000c47277000000e37277000000000000000000000000000000436279000000e37277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e37277000000000000000000000000000000c47277000000e37277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 022:e24192000000400094000000500094000000700094000000e00092000000000000000000e00092000000000000000000e00092000000000000000000e00092000000000000000000e00092000000500094000000c00094000000900094000000e00092000000000000000000e00092000000000000000000e00092000000000000000000e00092000000000000000000e00092000000000000000000e00092000000000000000000e00092000000c00092a00092900092000000700094000000
-- 023:e372770aa100000000000000000000000000c47277000000e37277000000000000000000000000000000e2a277000000e37277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e37277000000000000000000000000000000c47277000000e37277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 024:9f4146000000700046000000600046000000700046000000900046000000000000000000e00046000000000000000000c00046000000000000000000c00046000000e00046000000400048000000000000000000500048000000000000400048e000460000000000000000000000000000000000000000000c31000000000000000000000a2100000000000000000000082100000000000000000000061100000000000000000000041100000000000000000000021100000000000000000000
-- 025:eff133000000600035000000900035000000400037000000000000000000e00035000000900035000000000000000000700035000000400035000000700035000000e00035000000000000000000900035000000700035000000000000000000500035000000000000000000000000000000000000000000039100000000000000000000038100000000000000000000027100000000000000000000016100000000000000000000014100000000000000000000012100000000000000000000
-- 026:4881ff4000ff4000db0000004000db0000004000c70000000000000000004441ff0000004440ff0000004000ff0000004881df0000004000db0000004000ff4000ff4000df0000004000db0000004000df0000000000000000004000ff0000004221f50000004000f50000004661f50000004000f50000004aa1f50000004000f50000004000f50000004000f50000004cc1f50000004000f50000004000f50000004000f50000004ff1f50000004000f50000004000f74000f74000f74000f7
-- 027:ef4144600046900046c00046400048000000000000000000000000000000000000000000000000000000000000000000000000000000c00046000000a00046000000700046000000900046000000000000000000500048000000000000000000ef4044600046900046c00046400048000000000000000000000000000000000000000000000000000000000000000000000000000000900046000000700046000000600046700046600046000000e00044000000f00044000000000000000000
-- 028:e2e2770ee1000cc1000aa1000881000661000441000221000ff100000000000000000000000000000000000000000000e00077000000000000000000000000000000000000000000f00077000000000000000000000000000000000000000000e000770ee1000cc1000aa1000881000661000441000221000ff100000000000000000000000000000000000000000000e00077000000000000000000000000000000000000000000f00077000000000000000000000000000000000000000000
-- 029:64f137000000000000000000e00035000000900037000000000000000000000000000000000000000000000000000000000000000000c00037000000000000000000000000000000d00037000000000000000000000000000000000000000000600037000000000000000000e00035000000900037000000000000000000000000000000000000000000000000000000000000000000c00037000000000000000000000000000000d00037000000000000000000000000000000000000000000
-- 030:43a27704f10000000000000000000000000000000000000000000000000000000000000000000000000000000000000063a277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000700077000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 031:ef4144600046900046c00046400048000000000000000000000000000000000000000000000000000000000000000000000000000000c00046000000a000460000007000460000009000460000000000000000005000480000000000000000005f4048400048e00046c00046900046000000000000000000000000000000000000000000000000000000000000000000900046000000700046000000900046000000c00046000000d00046000000900046000000d00046000000400048000000
-- 032:4aa1ff0000004000ff0000004000d50000004000c30000004000ff0000004000ff0000004000df0000004000df0000004000ff0000004000ff0000004000df0000004000df0000004000ff0000004000ff0000004000ff4000ff4000ff4000ff4aa0ff0000004000ff0000004000d50000004000c30000004000ff0000004000ff0000004000df0000004000df0000004000ff0000004000ff0000004000df0000004000df0000004000ff0000004000ff0000004000df0000004000df000000
-- 033:4f4136000000bd41340000007b3136000000ba3136000000482136000000b72134000000762136000000b52136000000441136000000b41034000000731136000000b00036000000421136000000b00034000000700036000000b000360000004f4136000000bd41340000007b3136000000ba3136000000482136000000b72134000000762136000000b52136000000441136000000b41034000000731136000000b00036000000421136000000b00034000000700036000000b00036000000
-- 034:84f1b600000064d1b600000093b1b600000083a1b60000008281b60000006271b60000009261b60000008251b60000008141b600000064d0b60000009131b600000083a0b60000008121b60000006270b60000009260b60000008250b600000084f1b600000064d1b6000000b3b1b600000083a1b60000008281b60000006271b6000000b261b60000008251b60000008141b600000064d0b6000000b131b600000083a0b60000008121b60000006270b6000000b260b60000008250b6000000
-- 035:400037000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000e00035400037e00035c00035b00035000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 036:4881830000004000ff0000004000ff0000004000ff0000004aa0930000004000ff0000004000ff00000000000000000040a0830000004000ff0000004000ff0000004000ff0000004aa0830000004000ff0000004000ff00000000000000000040a0830000004000ff0000004000ff0000004000ff0000004aa0830000004000ff0000004000ff0000000000000000004000850000004000ff0000004000850000004000ff0000004000830000004000ff0000004000ff0000004000ff000000
-- 037:900035000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000800035000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 038:44727704f100000000000000000000000000000000000000000000000000000000000000500077000000000000000000400077000000000000000000000000000000000000000000000000000000000000000000400077500077400077f00075e00075000000000000000000000000000000000000000000000000000000000000000000c00075000000000000000000e00075000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 039:c472750f4100000000000000000000000000000000000000000000000000000000000000e00075000000000000000000c00075000000000000000000000000000000000000000000000000000000000000000000b00075c00075b00075800075b000750000000000000000000d41000000000c41000000000b41000000000a4100000000093100000000083100000000073100000000063100000000053100000000042100000000032100000000021100000000011100000000000000000000
-- 040:4000c4000000000000000000000000000000000000000000000000000000000000000000b000c4000000c000c4000000b000c4000000000000000000000000000000000000000000000000000000000000000000b000c4000000000000000000e000c4000000000000000000000000000000000000000000000000000000000000000000c000c4000000b000c40000009000c4000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 041:7000c40000000000000000000000000000000000000000000000000000000000000000004000c40000007000c40000009000c40000000000000000000000000000000000000000000000000000000000000000007000c40000009000c4000000b000c40000000000000000000000000000000000000000000000000000000000000000009000c40000007000c40000006000c4000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 042:8000c4000000000000000000000000000000000000000000000000000000000000000000b000c4000000c000c4000000b000c4000000000000000000000000000000000000000000000000000000000000000000b000c4000000000000000000e000c4000000000000000000000000000000000000000000000000000000000000000000c000c4000000b000c4000000c000c4000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 043:4000c6000000000000000000000000000000000000000000000000000000000000000000c000c40000004000c60000007000c60000000000000000000000000000006000c60000000000000000000000000000004000c6000000000000000000f000c4000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000b000c6000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 044:4f4136000000cd41340000007b3136000000ca3136000000482136000000c72134000000762136000000c52136000000441136000000c41034000000731136000000c00036000000421136000000c00034000000700036000000b00036000000ff4134000000bd41340000006b3136000000ba3136000000f82134000000b72134000000662136000000b52136000000441136000000b41034000000f31134000000b00036000000f21134000000b00034000000600036000000b00036000000
-- 045:458277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000f38275000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 046:43827704f100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000b47277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000f38277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 047:458277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000600077000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000937277007000000000000000000000000000000000000000000000000000000000000000000000000000000000000000b47277000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 048:900035000000000000000000000000000000000000000000000000000000000000000000900035000000c00035000000400037000000000000000000000000000000e00035000000000000000000000000000000c00035000000000000000000c00035000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000b00035000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- </PATTERNS2>

-- <PATTERNS3>
-- 000:bf4136000000900036000000700036000000e00036000000b14136000000900036000000700036000000e00036000000df4136000000b00036000000900036000000400038000000d14136000000b00036000000900036000000400038000000ef4146000000c00046000000a00046000000500048000000e14146000000c00046000000a000460000005000480000004f4148000000e00046000000c000460000007f4048000000400048000000e00046000000c00046000000e00046000000
-- 001:700035000000000000000000000000000000e00035000000700035000000000000000000000000000000000000000000900035000000000000000000000000000000400037000000900035000000000000000000000000000000000000000000a00035000000000000000000000000000000500037000000a00035000000000000000000000000000000000000000000c00035000000000000c00035400037000000e00035000000700037000000c00037000000000000000000700037000000
-- 002:eff1460000000000000000000000000000000dd1000000000cc1000000000bb1000000000aa100000000099100000000088100000000077100000000066100000000055100000000044100000000033100000000022100000000011100000000eff1480000000000000000000000000000000dd1000000000cc1000000000bb1000000000aa100000000099100000000088100000000077100000000066100000000055100000000044100000000033100000000022100000000011100000000
-- 003:900037000000700037000000600037000000e000350000009cc137000000700037000000600037000000e000350000009aa137000000700037000000600037000000e00035000000988137000000700037000000600037000000e0003500000094a1c40000007000c40000006000c4000000e000c20000009381c40000007000c40000006000c4000000e000c20000009261c40000007000c40000006000c4000000e000c20000009141c40000007000c40000006000c4000000e000c2000000
-- 004:e00046000000000000000000000000000000400048000000c00046000000000000000000000000000000c00046000000500048000000000000000000000000000000400048000000e00046000000000000000000900046000000000000000000e00046000000000000000000000000000000400048000000c00046000000000000000000000000000000c00046000000a00046000000000000000000c00046000000000000000000e00046000000000000000000000000000000000000000000
-- 005:e000b40000006000b60000009000b60000006000b6000000c000b40000004000b60000007000b60000004000b60000005000b40000009000b4000000c000b40000009000b4000000e000b40000006000b60000009000b4000000c000b4000000e000b40000006000b60000009000b60000006000b6000000c000b40000004000b60000007000b60000004000b6000000a000b40000007000b4000000c000b40000009000b4000000e000b40000009000b40000006000b40000009000b4000000
-- 006:e472c4000000000000000000000000000000000000000000c000c4000000000000000000000000000000000000000000a000c40000000000000000000000000000000000000000008692c40000000000000000000000000000000000000000009472c40000000000000000000000000000000000000000000000000000000000000000000000000000000000000000009472a4000000000000000000000000000000000000000000400093000000000000000000000000000000000000000000
-- 007:ef8136000000600038000000900038000000c00038000000e42136000000600038000000900038000000c00038000000ef8136000000600038000000900038000000c00038000000e4213600000060003800000090003800000040003a000000ef8136000000600038000000900038000000c00038000000e42136000000600038000000900038000000c00038000000ef813600000060003800000090003800000040003a000000e4213600000060003800000090003800000070003a000000
-- 008:e8a144000000000000000000c1f44400000000000000000007910000000000000000000006810000000000000000000005610000000000000000000004510000000000000000000002310000000000000000000000110000000000000010040068a14600000000000000000041f446000000000000000000079100000000000000000000068100000000000000000000056100000000000000000000045100000000000000000000023100000000000000000000001100000000000000100000
-- 009:4881850000000000000000004000a50000004000a50000004000df0000000000000000000000000000000000000000000000000000000000000000004000a50000004000a50000000000000000000000000000000000000000000000000000004881850000000000000000004000a50000004000a50000004000df0000000000000000000000000000000000000000000000000000000000000000004000a50000004000a5000000000000000000000000000000000000000000000000000000
-- </PATTERNS3>

-- <TRACKS>
-- 000:6c10008420000000000000000000000000000000000000000000000000000000000000000000000000000000000000002e0000
-- 001:ac2000c430000000000000000000000000000000000000000000000000000000000000000000000000000000000000000f0000
-- 002:ec30001d3094000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- 003:3550004950000000000000000000000000000000000000000000000000000000000000000000000000000000000000000f0000
-- 004:1803011803015460067d60860000000000000000000000000000000000000000000000000000000000000000000000002f0000
-- 005:c57e10f18268329e575a922872abaa92adaa72a0bacabfaa000000000000000000000000000000000000000000000000af0000
-- </TRACKS>

-- <TRACKS1>
-- 000:1c04805817021c0480982702b03e80b43e02bc3e80354e808945104945104945954945d6756a17d10e100000000000005f0000
-- 001:0680000682200682e80682e84690c94696e99a88209a8820b2b0000e9000b2ba20e20d20b2b220b202200000000000006e0000
-- </TRACKS1>

-- <TRACKS2>
-- 000:1803004416007416004416008416009826000000000000000000000000000000000000000000000000000000000000000001ff
-- 001:b03000b03e00054f002d4f00495fc5516fc5996f00996bd7c57e10067e580000000000000000000000000000000000006e0000
-- 002:2200002e80002295203a95202295e93a95202295e93a952a26a5e93aa52a2ea5e9d2b5eb08b52042c5206ab52013c5209e00ef
-- </TRACKS2>

-- <TRACKS3>
-- 000:180000301000000000000000000000000000000000000000000000000000000000000000000000000000000000000000fe0000
-- 001:581000581000000000000000000000000000000000000000000000000000000000000000000000000000000000000000ee0000
-- 002:700000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000ae0000
-- 003:842a00842a00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
-- </TRACKS3>

-- <FLAGS>
-- 000:00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000004040506070809000101010001010101080805060600000001010100010101010808000506000000010101000000000003030004050000000001000001000001030300040400000000000001010101010200111004000000000100000100010100000000000001010100010101010001000000000000010001000101000100000000000000000101010001010101000000000000000000000000000000000000000000000000000000000000000000000
-- </FLAGS>

-- <PALETTE>
-- 000:1a1c2c5d275db13e53ef7d57ffcd75a7f07038b76425717929366f3b5dc941a6f673eff7f4f4f494b0c2566c86333c57
-- </PALETTE>

-- <PALETTE1>
-- 000:1a1c2c5d275db13e53ef7d57ffcd75a7f07038b76425717929366f3b5dc941a6f673eff7f4f4f494b0c2566c86333c57
-- 001:1a1c2c5d275db13e53ef7d57ffcd75a7f07038b76425717929366f3b5dc941a6f673eff7f4f4f494b0c2566c86333c57
-- </PALETTE1>

-- <PALETTE2>
-- 000:1a1c2c5d275db13e53ef7d57ffcd75a7f07038b76425717929366f3b5dc941a6f673eff7f4f4f494b0c2566c86333c57
-- </PALETTE2>

