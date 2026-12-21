# Item Fine Detail View — Design

Status: **1.0.0 built and checked in game (2026-12-21)**. What shipped and why: `docs/superpowers/specs/2026-12-21-fine-detail-view.md`.
Scope: Into the Radius 1 (2.7, UE 4.27), UE4SS 3.0.1 Lua mod, the item detail view shown beside a held item.

---

## 1. Goal

Add exact numbers to the item detail view so items can be compared:

- Every stat bar also shows its **raw** value (not the bar's 0-100 fill), so two guns whose bars look the same can still be told apart. Inherent stats show the base value and the value after upgrades (green or red change).
- Durability shows its raw value (current and max, so inherent durability can be compared) and updates as the bar changes.
- Magazine ammo and capacity stay as they are.
- New: **sell value**, base and current (after durability and other modifiers).
- New: **value per weight**, current sell value divided by current weight.

Agreed with Joey on 2026-12-21: Lua only, as long as the new text can be laid out without overlapping anything in any item view. Raw values, not bar percentages.

## 2. Approach

UE4SS Lua mod on the Longer Oil Spray template. No pak, no asset replacement.

1. Post-hook the panels' `Fill(Item)` and `UpdateDurability()` (Blueprint functions, so register after the class loads, as on LootMap).
2. Read the numbers from the item with native calls (section 4).
3. Write them into existing text blocks where there is room, and add new `UTextBlock` rows for anything that needs its own line (sell value, value per weight), copying font and color from an existing row so they match.
4. Keep number formatting and stat math in a pure module with unit tests.

Rejected: replacing `WBP_ItemInfo_*` in a pak (conflicts with any other UI mod, and the widget would have to be rebuilt by hand). Fallback considered: a small LogicMods pak with a custom row widget, spawned from Lua (BPModLoader is enabled on Joey's install). Only if runtime-built rows can't be made to look right.

## 3. Widgets

| Class | Role |
| --- | --- |
| `UBPC_ItemInfosController_C` | On the player. `infoLeft` / `infoRight` are the two `ABP_ItemInfo_C` actors (one per hand). |
| `ABP_ItemInfo_C` | World actor with a `UWidgetComponent`. `ShowInfo(InventoryItem)`, `ToggleInfo`, `HideInfo`, `UpdateInfoWidget`, `UpdateDurability`. `widgetInfo` is the `UWBP_ItemInfo_C`. |
| `UWBP_ItemInfo_C` | `SetupInfo(Item)`, `UpdateDurability`, `UpdateInfoWeapon(Show)` / `UpdateInfoSimple(Show)`. Children `Info_Weapon`, `Info_Simple` in `CP_Info`. |
| `UWBP_ItemInfo_Weapon_C` | Guns. `Fill(Item)`, `UpdateDurability`, `UpdateUpgrades`, `UpdateAttachmentSlots`. Bars `PB_Stat_{Accuracy,Damage,FireRate,Recoil,Reliability}` each with `_Green` and `_Red` overlays, labels `T_Stat_*`, `PB_Durability`, `PB_Durability_Magazine`, `PB_Durability_Silencer`, `T_Weight`, `T_Magazine_Ammo`, `T_AmmoCaliber`. Help page in `WS_Help`. |
| `UWBP_ItemInfo_Simple_C` | Everything else. `Fill(Item)`, `UpdateDurability`. `PB_Durability`, `T_Condition`, `PB_Stat_Piercing`, `T_PhysicalArmor`, `T_AnomalyArmor`, `T_DamageModifier`, `T_Weight`, `T_Ammo`, boxes `ArmorInfo`, `AmmoInfo`, `PhysicalBox`, `AnomalyBox`. `WidgetSwitcher_Main` switches layouts. |

Layout (positions, free space, which boxes show for which item type) is not in the dumps: the probe has to read it from live widgets.

## 4. Where the numbers come from

All native (`IntoTheRadius.lua`).

| Number | Source |
| --- | --- |
| Bar fills | `UFLItems:GetStat{Accuracy,Damage,FireRate,Recoil,Reliability}(Item, White, Red, Green, PercentChange, bGood)`, `GetStatRatios(Item, EWeaponInfoParameter, ...)` |
| Bar scale | `UInfosConfig`: `MaxWeaponDamage`, `MaxWeaponAccuracy`, `MaxWeaponFireRate`, `MaxWeaponRecoilForce`, `MaxWeaponShootingStability`, `MaxReliability`, `MaxDurability`. These look like one global scale per stat, so raw is probably ratio times max. To confirm in the probe. |
| Weapon raw stats | `UInventoryItem:GetWeaponInfo()` -> `FWeaponInfo`: `WeaponParameters.FireRate`, `.AmmoDamage`, `.Reliability`; `AccuracyParameters.AccuracyMax`, `.AccuracyMultiplier`; `RecoilParameters.OverallRecoilInfoPercent`, vertical/horizontal recoil ranges |
| Upgrade changes | `Item.Upgrades` -> `UInfosConfig:GetUpgradeInfo(id)` -> `FUpgradeInfo.InfoParametersChange` (percent shown on the bars) and `*ParametersChange` (actual parameter changes) |
| Ammo | `FAmmoInfo` (`DamageModifier`, `ArmorPiercing`, `Penetration`), via the `AmmoInfosTable` |
| Durability | `Item.Durability`, `GetMaxDurability()`, `GetDurabilityRatio()`, delegate `OnChangeDurability`; base max in `FPRItemInfo.ItemParameters.Durability` |
| Armor | `GetDamageCategoryArmor(EDamageCategory)`, `FPRItemInfo.ArmorParameters.ArmorCoefficients` |
| Weight | `GetItemWeight(bIgnoreAttachments)`; base `FPRItemInfo.ItemParameters.Weight`; `ChangeWeightFromDurability` flag |
| Sell value | Current: `GetSellPrice(bIgnoreIfAttached, bItemOnly)` (also `UFLItems:GetSellPrice(actor, ...)`). Base: `FPRItemInfo.Prices` (`BuyPrice`, `SellPriceOverride`), `UInfosConfig:GetTypeSellPrice`, difficulty `UGameDifficultyConfig:GetItemSellPriceMultiplier()` |

## 5. Open questions for the probe

1. Live widget tree of both panels: child positions and sizes, which elements are visible for guns, armor, ammo, magazines, consumables and artifacts, and where there is free space.
2. Is each raw stat ratio times the `UInfosConfig` max? Which raw field backs each bar (accuracy and recoil have several candidates)? Does damage include the loaded ammo?
3. Does `GetWeaponInfo()` already include upgrades, or does the mod have to apply `*ParametersChange` itself to get the upgraded value?
4. What does `GetSellPrice` include (durability, attachments, difficulty), and which "base" price matches what a trader pays for a new item?
5. Does building a `UTextBlock` at runtime (`StaticConstructObject` with the panel's widget tree as outer, `AddChildToCanvas`, slot position) work on UE4SS 3.0.1 and render in the world-space widget?
6. Does `UpdateDurability` fire every time the bar changes (cleaning, repair, damage), so the number can follow it?

## 6. Probe results

### Run 1 (v0.1.1, 2026-12-21)

Items: AKM with 4 upgrades and attachments, MP412 REX at 71%, AKM Long Magazine, Army Bulletproof Vest at 42%, Canned Beef. Screenshots of each view are in the project library.

- Hooks attach: `/Game/ITR/BPs/UI/ItemInfo/BP_ItemInfo.BP_ItemInfo_C:ShowInfo` and `:UpdateDurability`. One detail view actor (`BP_ItemInfo_C_...`) was reused for every item.
- `UInfosConfig` maxima: MaxWeaponDamage=180, MaxWeaponShootingStability=200, MaxWeaponRecoilForce=200, MaxWeaponAccuracy=100, MaxWeaponFireRate=1200, MaxDurability=100, MaxReliability=3. These are global, one scale per stat.
- Durability: `Durability` and `GetMaxDurability()` work (max 100 on every item seen).
- Weight: `GetItemWeight(false)` includes attachments, magazine and ammo, and matches the "Weight:" line (AKM 5.459 with GP-34, 4.716 without; MP412 0.996 then 0.916 after firing). `GetItemWeight(true)` is the bare item.
- Sell value: `GetSellPrice(false, false)` includes attachments (AKM 1665, bare 1126). Base is `SellPriceOverride` when set (AKM 1125, MP412 1625, magazine 80). Without an override it looks like 10% of `BuyPrice` (vest 4000 -> 168 at 42%; beef 200 -> 19 at 100%, so there is also rounding or a small multiplier). Current is roughly base times durability ratio (MP412 1625 x 0.71 = 1154 vs 1155). The magazine sold above base (96 vs 80), so contents (ammo) count.
- Errors, two kinds, both aborted the rest of that dump:
  1. `UFunction expected 6 parameters, received 2` on `GetStatAccuracy`: UE4SS 3.0.1 wants every parameter, out params included.
  2. `Tried calling a member function but the UObject instance is nullptr` on `GetChildrenCount` of the root `WBP_ItemInfo_C` (a user widget, not a panel).
  On UE4SS 3.0.1 a failed UFunction call ends the whole Lua callback even inside `pcall`. Rule for this mod: only call a function on an object known to have it, and read children through properties (`Slots[i].Content`, `WidgetTree.RootWidget`).
- Layout from the screenshots: the weapon panel has its stat labels on the left above each bar and the upgrade percent on the right of the same line, so the right end of each label line is the natural place for raw values. The simple panel has a lot of empty space between the last line (Weight, Ammo, Armor) and the Controls Help button.

### Run 2 (v0.1.2, 2026-12-21): hard crash

Opening the detail view on the upgraded AKM crashed the game. The log stops right after the `probe kind` line; the next sections (UInfosConfig, widget walk over `Slots` TArrays, `GetWeaponInfo`, `GetStat*` with a Lua table passed for each float/int/bool out param) ran as separate game-thread tasks and none of their lines reached UE4SS.log, so the culprit isn't certain. Prime suspect: `GetStat*` with tables for primitive out params. Second: iterating `Slots` on panels.

Changes for run 3 (v0.1.3): no `GetStat*` calls (bar fills are read from the `PB_Stat_*` widgets' `Percent` instead), no TArray walks (widgets read by their property names from the dumps), sections run in order with a `probe step <name>` marker, and every line also goes to `LuaMods\ItemFineDetailView\probe.log`, flushed per line, so a crash still shows the last step.

### Run 3 (v0.1.3, 2026-12-21): no crash, no errors

Vest, MP412 REX, upgraded AKM. Full output in `LuaMods\ItemFineDetailView\probe.log` on Joey's PC. So run 2's crash came from `GetStat*` (tables for primitive out params) or the `Slots` walk; both are banned in this mod.

**Raw stats vs bars.** White bar = base raw / `UInfosConfig` max, confirmed for three stats:

| Stat | AKM bar x max | AKM raw | REX bar x max | REX raw | Raw field |
| --- | --- | --- | --- | --- | --- |
| Damage | 0.2889 x 180 = 52 | 52 | 0.8333 x 180 = 150 | 150 | `WeaponParameters.AmmoDamage` |
| Accuracy | 0.65 x 100 = 65 | 65 | 0.5 x 100 = 50 | 50 | `AccuracyParameters.AccuracyMax` |
| Fire rate | 0.5 x 1200 = 600 | 800 | 0.0833 x 1200 = 100 | 100 | `WeaponParameters.FireRate` |
| Reliability | 0.9167 | 0.85 | 0.7667 | 0.5 | `WeaponParameters.Reliability`, mapping unknown |
| Recoil | 0.3 (green 0.5) | V -15..-20, H 10..14 | 0.4 | V -65..-75, H 15..20 | `RecoilParameters`, mapping unknown |

- `GetWeaponInfo()` returns the **upgraded** values: the AKM with FireRateUp_2 reports 800 rpm while its white bar is 600. So base = white bar x max (or the unmodified data table row) and upgraded = `GetWeaponInfo()`.
- The green/red overlays are white + the authored `InfoParametersChange` percent in bar units (AKM fire rate: white 0.5, green 0.7, label "+20%"), not the real change (600 -> 800 is +33%). Raw numbers will show the true effect.
- Reliability and recoil bars are not raw / max. To work out from more samples (or by reading the `UFLItems` code path another way).
- `OverallRecoilInfoPercent` is 0 on both guns.

**Layout.**
- Weapon panel (`Info_Weapon`, canvas): `T_Weight` at top 84 (left) and `T_AmmoCaliber` (right) share a line; `PB_Durability` at 127 with no text; `T_Ammo` at 174 (left), `T_MissionItem` (right, usually collapsed) on the same line; `WS_Info` (attachment list on the left, stats on the right) from 260. Each stat row has its label on the left and `T_Stat_*` right-aligned 16 px from the right edge on the same line above the bar; `T_Stat_*` holds the upgrade text ("+20%", "-20%") and is empty otherwise. That text block is where raw values can go without any new widget.
- Simple panel (`Info_Simple`): everything sits in vertical boxes (`T_ItemDescription`, `T_Condition`, `PB_Durability`, `T_Weight`, `AmmoInfo`, `ArmorInfo`, ...), so new rows added to the same vertical box are laid out by the game and can't overlap.
- `T_PhysicalArmor` already shows armor as "17/40".

**Not seen yet.** `UpdateDurability` never fired (no condition change happened during the run). Runtime `UTextBlock` creation is untested.

### Run 4 (v0.1.4, 2026-12-21): struct parameters

No crash. `UInfosConfig:GetTypeSellPrice(item.ItemId)` failed with `push_structproperty::lua_to_memory: StructData as userdata is not yet implemented`, which ended the callback, so the default-item and text-row steps never ran (no test line on the vest).

Rule: on UE4SS 3.0.1 a struct parameter (FGameplayTag, FSlateFontInfo, FSlateColor, ...) can't be passed as the userdata read from a property. Pass a Lua table instead (`{ TagName = FName("Item.Weapon.Primary.AK") }`), and for widget styling construct the new widget with an existing one as the template (`StaticConstructObject(class, outer, name, 0, 0, false, false, template)`) instead of copying font structs.

Run 5 (v0.1.5) retries all three that way, each in its own game-thread callback.

### Run 5 (v0.1.5, 2026-12-21): hard crash, nested ExecuteInGameThread

Opening the vest crashed the game. `probe.log` ends at `==== end of safe steps`; the next line would have been `probe step textRow`, logged first thing inside the new callback, so the crash came from scheduling: `ExecuteInGameThread` called inside an `ExecuteInGameThread` callback. Run 2 did the same (its `task()` helper) and crashed the same way, while runs 3 and 4 (no nesting) didn't, so `GetStat*` may not have been the culprit after all; it stays banned until tested on its own.

Rule: never call `ExecuteInGameThread` from inside an `ExecuteInGameThread` callback. To split work into separate callbacks, schedule each with `ExecuteWithDelay(ms, function() ExecuteInGameThread(...) end)`, the pattern the `ShowInfo` hook already uses.

Run 6 (v0.1.6) does that.

### Run 6 (v0.1.6, 2026-12-21): runtime text works, base values found

No crash, no errors. Vest, canned beef, upgraded AKM.

- **Runtime text row works.** A `UTextBlock` built with `StaticConstructObject(cls, panel.WidgetTree, FName(name), 0, 0, false, false, T_Weight)` and added with `VerticalBox_ItemInfo:AddChildToVerticalBox` renders in the world-space widget with the same font and color as the Weight line, below the existing rows (beef: right under Weight; vest: under the armor block, above Controls Help) with no overlap. The arrow character renders. Screenshots in the project library (Vest.jpg, Food2.jpg, AKM.jpg).
- The row showed up with a visible delay; that was the probe's own timers (400 ms after `ShowInfo`, then 100 ms). The real mod applies right after the game fills the panel.
- **Base sell value**: `UInfosConfig:GetTypeSellPrice({TagName=...})` gives the new-item sell price: vest 399 (buy 4000), beef 19 (200), AKM 1125 (4500).
- **Base stats**: `UFLItems:ConstructDefaultItem(tag, "", {}, "", 1.0)` gives a fresh item. Its `GetSellPrice` matches `GetTypeSellPrice` (vest 399, beef 19, AKM 1125), weight is bare (vest 2, AKM 3.1), durability 100/100, and its `GetWeaponInfo()` is the unupgraded gun: AKM FireRate 600 (upgraded 800), AmmoDamage 52, Reliability 0.85, AccuracyMax 65, vertical recoil -20..-25 (upgraded -15..-20). So base stats = default item, upgraded = the held item.

## 7. Lessons from building it (v0.2.x, 2026-12-21)

- The game rewrites the gun panel's `T_Stat_*` texts on every `UpdateDurability`, which runs constantly while the view is open. The mod writes its texts again in a post-hook on the panels' `UpdateDurability`.
- `ExecuteWithDelay` + `ExecuteInGameThread` callbacks sometimes ran about 20 s late (on the player's next grip release). Do UI work synchronously inside the game's own hooks.
- Struct parameters as Lua tables work for `SetColorAndOpacity` (FSlateColor), canvas slot `SetAnchors` / `SetAlignment` / `SetPosition` and `VerticalBoxSlot:SetPadding`.
- Runtime widgets stay in the widget tree across a mod reload; after layout changes, test with a full game restart.
- The simple panel's row box can grow to about 324 before it reaches Controls Help (measured on the vest: 298 without added rows).
