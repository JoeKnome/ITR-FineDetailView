# Item Fine Detail View — Design

Status: **research done, approach agreed, probe next**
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

None yet.
