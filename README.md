# Lua Roguelike Mini

Terminal-based dungeon crawler written in pure Lua (~300 lines).

## Features
- Procedural dungeon (rooms + corridors)
- Turn-based combat
- Items: potions, gold
- Enemies wander and attack
- Stairs to win

## Run
```bash
lua main.lua
# or LuaJIT
luajit main.lua
```

## Controls
- `w/a/s/d` — move
- `h` — heal (potion)
- `q` — quit

## Notes
Needs Lua 5.1+ or LuaJIT. Tested offline (no install available on this host at write time).
EOF