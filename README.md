# Item Fine Detail View

A UE4SS Lua mod for **Into the Radius 1** that adds exact numbers to the item detail view: raw stat values next to each bar (with upgrade changes), live durability, sell value, and value per weight. It replaces no game assets.

In-game mod folder name: **`ItemFineDetailView`**.

Nexus: [Item Fine Detail View](https://www.nexusmods.com/intotheradiusvr/mods/616). Design and research: [`docs/design.md`](docs/design.md).

## Quick start (developers)

```powershell
.\scripts\Setup-DevEnvironment.ps1   # once: link ..\_shared types and stubs
.\scripts\Test-Config.ps1            # unit tests (needs lua on PATH)
.\scripts\Deploy.ps1                 # push to the game
.\scripts\Package.ps1                # build dist\ItemFineDetailView-<ver>.zip
```

Full setup: [`docs/dev-setup.md`](docs/dev-setup.md). Agent instructions: [`CLAUDE.md`](CLAUDE.md).

## Requirements

- Into the Radius 1 (2.7)
- [UE4SS For ITR1](https://www.nexusmods.com/intotheradiusvr/mods/359)

## License

[MIT](LICENSE)
