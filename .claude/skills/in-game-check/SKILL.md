---
name: in-game-check
description: Verify a change in Into the Radius by deploying, asking the user to do a specific in-game action, then reading UE4SS.log. Use before calling any game-facing change done, and for the item detail view probe.
---

# In-game check

Only the user can play (VR), so this is a hand-off loop.

1. Make sure the change is deployed (use the `deploy` skill).
2. Find the log: resolve LuaMods from `local.paths.psd1`, then the log is `<LuaMods>\..\UE4SS.log`. Note its current size or last line so you can read only new output afterwards.
3. Ask the user for **one concrete action** and what to report. Be specific about what to do in game. Example: "Load a save, open the detail view on an upgraded rifle, then on a helmet, then on a can of food, and tell me when you're done." Ask for a screenshot or photo of the detail view whenever the change affects layout, since overlap can't be read from the log.
4. Read the new part of the log and filter to `[ItemFineDetailView]` lines (also show any Lua errors near them).
5. Report what the log shows against what was expected, and say plainly whether the check passed. If it didn't, propose the next experiment rather than guessing a fix.

## Layout checks

Added text must not overlap anything, so a layout change is checked on both panels and several item types:

- a weapon with upgrades, a magazine and a silencer (`WBP_ItemInfo_Weapon`)
- armor or a helmet, ammo, a magazine on its own, food or a consumable, an artifact (`WBP_ItemInfo_Simple`)
- an item with a long name or description

Record findings under Probe results in `docs/design.md`.
