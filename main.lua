-- Lua Roguelike Mini
-- Terminal-based dungeon crawler in pure Lua
-- Requires lua5.1+ or LuaJIT

local floor = math.floor
local random = math.random
local abs = math.abs

-- Colors (ANSI)
local C = {
  reset   = "\27[0m",
  bold    = "\27[1m",
  red     = "\27[31m",
  green   = "\27[32m",
  yellow  = "\27[33m",
  blue    = "\27[34m",
  magenta = "\27[35m",
  cyan    = "\27[36m",
  white   = "\27[37m",
}

local W, H = 40, 20
local MAP_W, MAP_H = 20, 15

-- Player
local player = {
  x = 1, y = 1,
  hp = 30, maxHp = 30,
  atk = 5, def = 2,
  gold = 0, exp = 0, lvl = 1,
  potions = 3,
  kills = 0,
}

-- Entities
local entities = {}
local tiles = {}
local messages = {}
local gameOver = false
local won = false
local turn = 0

function addMsg(text, color)
  color = color or C.white
  table.insert(messages, {text = text, color = color})
  if #messages > 5 then table.remove(messages, 1) end
end

function clamp(v, lo, hi)
  return math.max(lo, math.min(hi, v))
end

function dist(x1, y1, x2, y2)
  return abs(x1 - x2) + abs(y1 - y2)
end

-- Map generation (BSP-ish rooms)
local rooms = {}
function genMap()
  tiles = {}
  rooms = {}
  entities = {}
  for y = 1, MAP_H do
    tiles[y] = {}
    for x = 1, MAP_W do
      tiles[y][x] = '#' -- wall
    end
  end

  -- Carve rooms
  for i = 1, 8 do
    local w = random(4, 8)
    local h = random(3, 6)
    local x = random(2, MAP_W - w - 1)
    local y = random(2, MAP_H - h - 1)
    local ok = true
    for _, r in ipairs(rooms) do
      if not (x + w < r.x or x > r.x + r.w or y + h < r.y or y > r.y + r.h) then
        ok = false; break
      end
    end
    if ok then
      for yy = y, y + h - 1 do
        for xx = x, x + w - 1 do
          tiles[yy][xx] = '.'
        end
      end
      table.insert(rooms, {x = x, y = y, w = w, h = h})
    end
  end

  -- Connect rooms with corridors
  for i = 2, #rooms do
    local a = rooms[i - 1]
    local b = rooms[i]
    local x1, y1 = a.x + random(1, a.w), a.y + random(1, a.h)
    local x2, y2 = b.x + random(1, b.w), b.y + random(1, b.h)
    local cx, cy = x1, y1
    while cx ~= x2 do
      tiles[cy][cx] = '.'
      cx = cx + (x2 > cx and 1 or -1)
    end
    while cy ~= y2 do
      tiles[cy][cx] = '.'
      cy = cy + (y2 > cy and 1 or -1)
    end
    tiles[cy][cx] = '.'
  end

  -- Player start
  local start = rooms[1]
  player.x = start.x + floor(start.w / 2)
  player.y = start.y + floor(start.h / 2)
  tiles[player.y][player.x] = '.'

  -- Stairs
  local last = rooms[#rooms]
  local sx = last.x + floor(last.w / 2)
  local sy = last.y + floor(last.h / 2)
  tiles[sy][sx] = '>'

  -- Spawn enemies
  for i = 1, random(4, 7) do
    local r = rooms[random(2, #rooms)]
    local ex = r.x + random(1, r.w - 1)
    local ey = r.y + random(1, r.h - 1)
    if tiles[ey][ex] == '.' and not (ex == player.x and ey == player.y) then
      table.insert(entities, {
        x = ex, y = ey,
        hp = random(15, 35), maxHp = random(15, 35),
        atk = random(3, 7), def = random(0, 3),
        name = {"Goblin", "Orc", "Skeleton", "Imp"}[random(1, 4)],
        gold = random(5, 20),
        exp = random(10, 25),
        alive = true,
      })
    end
  end

  -- Items
  for i = 1, random(2, 4) do
    local r = rooms[random(1, #rooms)]
    local ix = r.x + random(1, r.w - 1)
    local iy = r.y + random(1, r.h - 1)
    if tiles[iy][ix] == '.' and not (ix == player.x and iy == player.y) then
      table.insert(entities, {
        x = ix, y = iy,
        item = true,
        kind = random(1, 100) <= 60 and "potion" or "gold",
        amount = random(1, 3),
        alive = true,
      })
    end
  end
end

function getEntityAt(x, y)
  for _, e in ipairs(entities) do
    if e.alive and e.x == x and e.y == y then return e end
  end
  return nil
end

function moveEntity(e, dx, dy)
  local nx, ny = e.x + dx, e.y + dy
  if tiles[ny][nx] == '#' then return false end
  local other = getEntityAt(nx, ny)
  if other and not other.item then return false end
  e.x, e.y = nx, ny
  return true
end

function playerAttack(target)
  local dmg = clamp(player.atk - target.def + random(-2, 2), 1, 99)
  target.hp = target.hp - dmg
  addMsg("You hit " .. target.name .. " for " .. dmg .. " dmg!", C.red)
  if target.hp <= 0 then
    target.alive = false
    player.gold = player.gold + target.gold
    player.exp = player.exp + target.exp
    player.kills = player.kills + 1
    addMsg(target.name .. " slain! +" .. target.gold .. "g +" .. target.exp .. "xp", C.green)
    checkLevelUp()
  end
end

function checkLevelUp()
  local need = player.lvl * 50
  if player.exp >= need then
    player.lvl = player.lvl + 1
    player.exp = player.exp - need
    player.maxHp = player.maxHp + 10
    player.hp = player.maxHp
    player.atk = player.atk + 2
    player.def = player.def + 1
    addMsg("LEVEL UP! Now level " .. player.lvl, C.yellow)
  end
end

function enemyTurn()
  for _, e in ipairs(entities) do
    if e.alive and not e.item and dist(e.x, e.y, player.x, player.y) <= 6 then
      local dx = (player.x > e.x) and 1 or (player.x < e.x) and -1 or 0
      local dy = (player.y > e.y) and 1 or (player.y < e.y) and -1 or 0
      if dist(e.x + dx, e.y + dy, player.x, player.y) == 1 then
        -- attack
        local dmg = clamp(e.atk - player.def + random(-1, 1), 1, 99)
        player.hp = player.hp - dmg
        addMsg(e.name .. " hits you for " .. dmg .. "!", C.red)
        if player.hp <= 0 then
          player.hp = 0
          gameOver = true
        end
      else
        moveEntity(e, dx, dy)
      end
    end
  end
end

function doTurn(dx, dy)
  if gameOver or won then return end
  turn = turn + 1

  local nx, ny = player.x + dx, player.y + dy
  if tiles[ny][nx] == '#' then return end

  local target = getEntityAt(nx, ny)
  if target then
    if target.item then
      if target.kind == "potion" then
        player.potions = player.potions + 1
        addMsg("Picked up potion!", C.green)
      else
        player.gold = player.gold + target.amount
        addMsg("Picked up " .. target.amount .. " gold!", C.yellow)
      end
      target.alive = false
    else
      playerAttack(target)
      if target.alive then enemyTurn() end
    end
    return
  end

  if tiles[ny][nx] == '>' then
    won = true
    return
  end

  player.x, player.y = nx, ny
  enemyTurn()

  if tiles[player.y][player.x] == '>' then
    won = true
  end
end

function usePotion()
  if player.potions <= 0 then
    addMsg("No potions left!", C.red)
    return
  end
  if player.hp >= player.maxHp then
    addMsg("Already at full health!", C.yellow)
    return
  end
  player.potions = player.potions - 1
  local heal = random(10, 20)
  player.hp = clamp(player.hp + heal, 0, player.maxHp)
  addMsg("Healed " .. heal .. " HP!", C.green)
  enemyTurn()
end

function render()
  io.write("\27[2J\27[H")
  print(C.bold .. C.cyan .. "=== LUA ROGUELIKE ===" .. C.reset)
  print("HP: " .. player.hp .. "/" .. player.maxHp .. "  ATK: " .. player.atk .. "  DEF: " .. player.def)
  print("Lvl: " .. player.lvl .. "  Exp: " .. player.exp .. "/" .. player.lvl * 50)
  print("Gold: " .. player.gold .. "  Potions: " .. player.potions .. "  Kills: " .. player.kills)
  print("Turn: " .. turn .. "  (w/a/s/d move, h potion, q quit)")
  print("")

  local ox, oy = 1, 1
  local viewW, viewH = 21, 11
  local left = clamp(player.x - floor(viewW / 2), 1, MAP_W - viewW + 1)
  local top = clamp(player.y - floor(viewH / 2), 1, MAP_H - viewH + 1)

  for y = top, top + viewH - 1 do
    local row = ""
    for x = left, left + viewW - 1 do
      local ch = tiles[y][x]
      local ent = getEntityAt(x, y)
      local col = C.white
      if x == player.x and y == player.y then
        ch = "@"; col = C.cyan .. C.bold
      elseif ent then
        if ent.item then
          ch = ent.kind == "potion" and "!" or "$"
          col = ent.kind == "potion" and C.green or C.yellow
        else
          ch = "E"; col = C.red .. C.bold
        end
      end
      row = row .. col .. ch .. C.reset
    end
    print(row)
  end

  print("")
  print(C.bold .. "Messages:" .. C.reset)
  for i = #messages, 1, -1 do
    print("  " .. messages[i].color .. messages[i].text .. C.reset)
  end

  if gameOver then
    print("")
    print(C.red .. C.bold .. "*** YOU DIED ***" .. C.reset)
  elseif won then
    print("")
    print(C.green .. C.bold .. "*** YOU ESCAPED! ***" .. C.reset)
  end
  io.flush()
end

function main()
  genMap()
  while not gameOver and not won do
    render()
    local key = io.read(1)
    if not key then break end
    key = key:lower()
    if key == "q" then break
    elseif key == "w" then doTurn(0, -1)
    elseif key == "s" then doTurn(0, 1)
    elseif key == "a" then doTurn(-1, 0)
    elseif key == "d" then doTurn(1, 0)
    elseif key == "h" then usePotion()
    end
  end
  render()
  print("")
  print("Final score: gold=" .. player.gold .. " kills=" .. player.kills .. " lvl=" .. player.lvl)
end

main()
EOF