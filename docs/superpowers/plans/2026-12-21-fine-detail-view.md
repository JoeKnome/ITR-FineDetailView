# Item Fine Detail View — implementation plan (v1)

Spec: `docs/superpowers/specs/2026-12-21-fine-detail-view.md`. Branch: `feature/fine-detail-view` (holds the probe work too; squash to one commit before main).

Each game-facing task ends with deploy and an in-game check by Joey (`in-game-check` skill). One new risky call per check.

1. **Pure formatting module** `format.lua` with unit tests (`scripts/Test-Config.ps1`): durability text, stat text (`52`, `600 → 800`, `85%`), better/worse per stat, money, value per kg (nil on zero weight), recoil from a min/max pair. No UE4SS.
2. **Probe base values** (dev, `probe = true`): call `UInfosConfig:GetTypeSellPrice(ItemId)` and `GetTypeBuyPrice`, then `UFLItems:ConstructDefaultItem` and read the clone's `GetWeaponInfo()` and `GetSellPrice`. Each as its own step with `probe.log` markers. Check: open the upgraded AKM, the REX and the vest.
3. **Probe runtime text**: create one `UTextBlock` in `Info_Simple`'s box under Weight with a fixed string and `T_Weight`'s font. Log what the box holds. Check: open the vest and a can of food, screenshot.
4. **Stat rows** (`stat_rows.lua`): write `T_Stat_*` text and color on `ShowInfo`. Check: upgraded AKM, plain REX, screenshot.
5. **Durability** (`durability.lua`): `T_Condition` on simple items, new line under `PB_Durability` on guns; refresh on `UpdateDurability`. Check: clean a gun with the view open.
6. **Value rows** (`value_rows.lua`): three rows on simple items, one line on guns. Check every panel layout: upgraded AKM with attachments, REX, magazine, vest, food, an artifact, a long description item; screenshots.
7. **Wrap-up**: probe off in the shipped default, version bump to 1.0.0 candidate, `CHANGELOG.md`, player README. Then the release skill when Joey asks (GitHub repo and Nexus need his OK).
