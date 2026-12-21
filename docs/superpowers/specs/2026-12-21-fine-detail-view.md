# Item Fine Detail View — spec (v1)

Agreed with Joey on 2026-12-21. Research and probe data: `docs/design.md`.

## What the player sees

### Gun panel (`Info_Weapon`)

1. **Stat rows** (damage, accuracy, recoil, fire rate, reliability). The number goes in `T_Stat_*`, the text at the right end of each stat label, which today holds the game's "+20%". The game's percent is replaced.
   - No upgrade effect: the value alone, in the label's normal color. Example: `52`.
   - Upgraded: `base → upgraded`, green when the change is better, red when worse. Example: `600 → 800`.
   - Values shown:

     | Row | Value | Source | Format |
     | --- | --- | --- | --- |
     | Damage | `WeaponParameters.AmmoDamage` | `GetWeaponInfo()` | whole number |
     | Accuracy | `AccuracyParameters.AccuracyMax` | `GetWeaponInfo()` | whole number |
     | Fire Rate | `WeaponParameters.FireRate` | `GetWeaponInfo()` | whole number (rpm) |
     | Reliability | `WeaponParameters.Reliability` x 100 | `GetWeaponInfo()` | percent, e.g. `85%` |
     | Recoil | max of `abs(VerticalRecoil.Min)`, `abs(VerticalRecoil.Max)` | `GetWeaponInfo()` | up to one decimal |

   - "Better" per stat: higher is better for damage, accuracy, fire rate and reliability; lower is better for recoil.
2. **Durability**: one new text line under `PB_Durability`. Format below.
3. **Value**: one new line on the `T_Ammo` row, right side: `Value Base: 1125  Value Current: 1665  Value/kg: 305`. If it doesn't fit without overlap, it gets its own line between the ammo line and the stats area. Checked in game.
4. Magazine ammo and capacity text: unchanged.

### Simple panel (`Info_Simple`)

1. **Durability**: the `T_Condition` title becomes `Condition 42.2%` (format below).
2. **Value**: three new rows in the same vertical box, under Weight:
   - `Value Base: 400`
   - `Value Current: 168`
   - `Value/kg: 84`
3. Existing armor numbers ("17/40") unchanged.

### Formats

- **Durability**: when the item's max durability is 100 (every item seen so far), a percent with up to one decimal: `42.2%`, `100%`. Otherwise `current / max`, e.g. `42.2 / 150`. Updates whenever the game updates the bar.
- **Value Base**: what this item sells for in new condition, without upgrades or attachments (the item's own price from the game's tables).
- **Value Current**: what the trader pays now: `GetSellPrice(false, false)`, so condition, attachments, magazine and ammo count.
- **Value/kg**: Value Current divided by the current weight `GetItemWeight(false)` (the number on the Weight line). Whole number; hidden when weight is 0.
- Whole numbers for money. No currency sign (the game shows none on the detail view).

## Changes after the first in-game check (v0.2.0, 2026-12-21)

- Guns: durability and value moved to the stat column (`VB_Stats`): a blank spacer row (the Reliability row draws below its slot), then `Condition 42.2%`, `Value Base`, `Value Current`, `Value/kg`, in the smaller magazine-name font.
- Simple items: Value/kg goes at the end of the Weight line (`Weight: 2.000 kg.  Value/kg: 84`). Value Base and Value Current get one or two rows under the other rows, as many as fit above Controls Help (armor items have room for one: `Value Base: 399  Value Current: 168`).
- The game rewrites the gun stat texts on every `UpdateDurability`, which runs constantly while the view is open, so the mod writes its texts again in a post-hook on the panels' `UpdateDurability`.

## Changes after later checks (v0.2.2 and v0.2.3, 2026-12-21)

- An upgraded stat shows a white `600 →` (`IFDV_Base_*`, placed in the stat row's canvas just left of `T_Stat_*`) and the new value in `T_Stat_*`, green or red.
- Guns: the condition percent sits right of `PB_Durability` (`IFDV_BarCondition`, same canvas), not under the stats. Simple items keep it in the Condition title (their bar spans the full width).
- Gun value rows: Value Base, Value Current, Value/kg, indented 12 and with 14 extra space above, to line up with the stat icons.
- Everything runs inside the panels' Fill and UpdateDurability post-hooks. No `ExecuteWithDelay`: on UE4SS 3.0.1 its callbacks sometimes waited until the player's next grab, so the rows showed the previous item.

## Behavior

- Hook `BP_ItemInfo_C:ShowInfo` and `:UpdateDurability` (both confirmed to register). After `ShowInfo`, apply on the next game-thread tick so the game's `Fill` has run.
- Each `ShowInfo` rewrites everything for the new item; rows the mod added are reused, not added again, and hidden on the panel that isn't shown.
- New text copies font, color and shadow from a neighbour (`T_Weight` on both panels).
- No config settings in v1.

## Constraints learned in probing

- Never call `UFLItems:GetStat*` (crashed the game). Never walk `Slots` TArrays. Only call a UFunction on an object whose class is known to have it; on UE4SS 3.0.1 a failed call ends the whole callback even inside `pcall`.
- Read widgets by property name.
- Added text must not overlap anything in either panel for any item type (CLAUDE.md hard rule).

## Open items (resolved by the first implementation tasks)

1. **Base values.** `GetWeaponInfo()` returns upgraded stats. Candidates for the unupgraded stats and the base price, in order: `UFLItems:ConstructDefaultItem(ItemId, ...)` (a fresh item: its `GetWeaponInfo()` and `GetSellPrice` give base stats and base value), `UInfosConfig:GetTypeSellPrice(ItemId)`, `FPRItemInfo.Prices.SellPriceOverride`. Fallbacks for stats: white bar `Percent` x `UInfosConfig` max (works for damage, accuracy, fire rate). If no safe source gives base reliability or recoil, those rows show the current value only.
2. **Runtime text.** Creating a `UTextBlock` (`StaticConstructObject` with the panel's `WidgetTree` as outer), adding it to a vertical box (`AddChildToVerticalBox`, appends at the end) or canvas (`AddChildToCanvas` plus slot offsets), and copying the font. Placement right under Weight may need the following siblings re-appended; check what the box holds first.
3. **Live durability.** Confirm `UpdateDurability` fires while condition changes (e.g. cleaning a gun with the detail view open).
