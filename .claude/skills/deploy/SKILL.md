---
name: deploy
description: Deploy the current src/ to the game's LuaMods folder for testing. Use when the user says deploy, push to game, or wants to try a change in game.
---

# Deploy to the game

1. Run the unit tests first: `powershell -ExecutionPolicy Bypass -File scripts\Test-Config.ps1`. Stop and report if they fail.
2. Deploy: `powershell -ExecutionPolicy Bypass -File scripts\Deploy.ps1`. It copies `dev/config.ini` (dev logs on). Add `-FreshConfig` to delete the game's `config.ini` instead and test the first-run default file (dev logs off then).
   - If it says the LuaMods path is not set, help the user create `local.paths.psd1` from `local.paths.psd1.example`.
3. Tell the user how to load it. If the game is running: UE4SS **Restart All Mods**, or **Ctrl+R** with hot reload enabled. Otherwise: launch the game.
4. Tell them what to look for: the console line `[ItemFineDetailView] Item Fine Detail View v<version> loaded`. Any `could not hook` line or Lua error near `[ItemFineDetailView]` lines means something broke; check `UE4SS.log`.
