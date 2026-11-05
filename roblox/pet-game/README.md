# Pet Game v1

Two ways to open this in Roblox Studio.

## Easiest: open the place file

1. Double-click `build/PetGame.rbxlx`. It opens in Studio with everything already in place.
2. Game Settings > Security > turn on **Enable Studio Access to API Services**.
3. Press Play.

Then publish it: File > Publish to Roblox.

## Keep editing from files (Rojo)

If you want to keep editing the scripts as files and sync them into Studio:

1. Install Rojo: https://rojo.space/docs/v7/getting-started/installation/ (the Studio plugin and the command line tool).
2. In this folder run `rojo serve`.
3. In Studio, open the Rojo plugin and click Connect.

`default.project.json` describes the whole game tree, including the world parts and the placeholder pet models.

## Gamepass

Create a "2x Coins" gamepass on the Roblox site, then paste its id into `Config.DoubleCoinsPassId` in `src/shared/Config.lua`.
