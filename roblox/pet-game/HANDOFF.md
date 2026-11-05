# Handoff prompt for a local Claude Code session

Paste everything below the line as the first message.

---

I'm building a simple Roblox pet simulator and you're taking over from a previous Claude session. Read this whole message before doing anything.

CONTEXT
- I kept over-complicating my Roblox games and never shipping. The rule for this one: ship a tiny v1, nothing beyond what's listed below. If you think of a feature, add it to the v2 list in the checklist, do not build it.
- The game: one coin field, one egg, eight pets, pets follow you and auto-collect coins, one shop (2nd pet slot, speed x3 levels, one "2x Coins" gamepass), one leaderboard wall, one daily free egg. No inventory UI (strongest pets auto-equip), no trading, no merging, no second area.

WHERE THE CODE IS
- Branch `pet-game` on github.com/steinbros1012/voice-of-mark-aston, folder `roblox/pet-game`. Run `git fetch origin pet-game && git checkout pet-game` first.
- `roblox/pet-game/CHECKLIST.md` is the full design doc: data shape, rarity table, build order, v2 cut list, known gotchas. Read it.
- `roblox/pet-game/src/` holds the seven scripts in Rojo layout:
  shared/Config.lua (rarities, egg table, shop prices, tuning values)
  server/DataService.lua, CoinService.lua, PetService.lua, Main.server.lua, Leaderboard.server.lua
  client/HUD.client.lua (builds all UI in code: hatch popup, toast, shop buttons)
- `roblox/pet-game/default.project.json` is the Rojo tree, including the world parts (CoinField, EggStand, LeaderboardPart, SpawnLocation, Baseplate) and eight placeholder pet models that are just colored spheres named Dog, Cat, Bunny, Fox, Panda, Dragon, Unicorn, Phoenix.
- `roblox/pet-game/build_rbxlx.py` generates `build/PetGame.rbxlx` from the project json plus the scripts, with no Rojo needed. Run `python3 build_rbxlx.py` after any change to regenerate the place file I open in Studio.
- The previous session could not open Roblox Studio, so nothing has been tested in Studio yet. Assume there may be small bugs.

HOW WE WORK
1. First, check whether Rojo is installed (`rojo --version`). If it is, set up `rojo serve` so my Studio edits sync live. If not, we'll use the rbxlx file and I'll open it manually. Do not install anything without asking.
2. I'll test in Studio and paste errors from the Output window. Fix the script, regenerate the place file, tell me to reopen.
3. I'm going to get visual direction from ChatGPT (colors, pet designs, UI style, map layout). When I paste that, apply it to the placeholder world and UI: pet model shapes and colors in default.project.json, UI colors and fonts in HUD.client.lua, part colors and positions in the project json. Keep it to styling and layout. Do not add new mechanics because the visual direction mentions them. If it does, put them in the v2 list and tell me.
4. Keep Config.lua the single place for all numbers. Never hardcode a price or chance in another script.
5. Commit to the pet-game branch after each working change with a short message.

When you've read the checklist and the scripts, give me a 5-line summary of what you understand and ask for the visual direction.
