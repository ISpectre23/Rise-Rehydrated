# Rise Rehydrated

Visual customization for Monster Hunter Rise through [REFramework](https://github.com/praydog/REFramework). Adjust the game's native color grading, image controls and visual effects. Settings save automatically, and five custom presets can store complete looks.

The latest release is **1.2.0**, available on [Nexus Mods](https://www.nexusmods.com/monsterhunterrise/mods/3993). This repository also contains the 1.3 work in progress. See the [changelog](CHANGELOG.md) for released changes and the [user guide](docs/USER_GUIDE.md) for every control.

## Features

- LUT (lookup table) color grading, with included grades, custom files and overrides for individual game LUTs.
- Sharpening, contrast and exposure, plus gamma and brightness for SDR (standard dynamic range).
- Bloom, fog colors and distances, shadow resolution, filtering and adjustable Shadow tweaks.
- Separate proximity fade controls for scenery, hunters, buddies and village characters, with an optional restriction to your hunter, plus status buff and gathering glow controls.
- Exposure and fog profiles by map, area and day/night.
- Field of view and camera distance controls, with global values and overrides by gameplay situation.
- Vanilla, Vanilla+, Realistic [WIP], SD Shadows, HD Shadows and five custom presets.

## Installation

1. Install REFramework for Monster Hunter Rise.
2. Close Rise and extract a packaged build into the game's directory, keeping the `reframework` and `natives` folders.
3. In REFramework, enable **LooseFileLoader > Enable Loose File Loader** for Color boost and custom LUT files. Neutral uses a LUT already in the game.
4. Open **Script Generated UI > Rise Rehydrated**.

When updating from 1.1.0 or an earlier preview, close the game and extract the new package over the existing installation, replacing its files. Older helper Lua files inside `reframework/autorun/RiseRehydrated/` are no longer loaded and do not need to be deleted. Keep only one `RiseRehydrated.lua` entry script directly in `autorun`; do not leave renamed backup copies there. Saved data stays in place.

LUT replacement works in SDR and HDR (high dynamic range). Custom SDR gamma and brightness are restricted to SDR. Environment Profiles are included in 1.2.0.

To make your own grading, export **Monster Hunter Rise (.tex.28)** from [ReShade LUT Baker](https://github.com/ISpectre23/ReShade-LUT-Baker). Put the file in `natives/STM/rise_rehydrated/custom_lut/` in the game and refresh the custom LUT library. The user guide explains selection, presets and texture-cache behavior.

## Documentation

- [User guide](docs/USER_GUIDE.md): menu, presets, LUTs, environment profiles, saved data and uninstall.
- [Development](docs/DEVELOPMENT.md): project structure, dependencies, tests and packaging.
- [Manual checks](docs/testing/README.md): comparisons to perform in Rise.

## Development

The source folders follow the installation layout. `reframework/` contains the Lua script, modules and title font; `natives/` contains the included LUTs. `tests/` contains the behavior suite and generated fixtures. `tools/` contains packaging and API-contract checks.

Create a Python environment, install `requirements-dev.txt` and run:

```powershell
python tests/run_tests.py
python tools/package_mod.py
```

Builds are written to `dist/`. Local research, original dumps and reference downloads are kept in `archive/`. Both folders are excluded from Git.

## Credits

Built with REFramework and its [official documentation](https://refdocs.praydog.com/). The title uses Reggae One, distributed with its [SIL Open Font License](reframework/fonts/RiseRehydrated/OFL.txt). The optional Lower camera curve uses the curve values from UberGrainy's [Closer Minimum Camera Distance](https://www.nexusmods.com/monsterhunterrise/mods/254) (Lower version).

## License

Rise Rehydrated is source-available under the [MIT License with the Commons Clause](LICENSE). You can use, modify and share it for free, but you can't sell it or a product or service whose value comes substantially from it. The title font keeps its own license.
