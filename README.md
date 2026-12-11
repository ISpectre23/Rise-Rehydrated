<p align="center">
  <img alt="Rise Rehydrated" src="docs/images/logos/monhun/rise-rehydrated-monhun-full.svg" width="890">
</p>

<p align="center"><i>Make the view your own.</i></p>

Rise Rehydrated is a native visual customization mod for Monster Hunter Rise. It gives you direct control over the game's own visuals, from color grading and fog to shadows and camera, and comes with ready-made **Vanilla+** and **Realistic** looks if you'd rather not touch a single slider.

Everything runs through [REFramework](https://github.com/praydog/REFramework) and the game's own rendering. No ReShade, no external shaders.

Just Rise, with fewer bad decisions.

## Download

Get the latest version from [Releases](https://github.com/ISpectre23/Rise-Rehydrated/releases) or from [Nexus Mods](https://www.nexusmods.com/monsterhunterrise/mods/3993). It's the same package in both places.

The `main` branch always matches the latest release. `dev` is where the next version is being worked on, so expect it to be unfinished.

## What you can change

- **Color grading:** replace the game's LUTs with Neutral, three Color boost grades or your own, everywhere or one game LUT at a time.
- **Image:** sharpening, contrast and exposure, plus gamma and brightness in SDR.
- **Bloom and fog:** turn them off, or tune intensity, density, distances and colors.
- **Environment Profiles:** different exposure and fog for each map, area and time of day, with smooth transitions.
- **Shadows:** resolution and filtering, Shadow tweaks for sharper shadows near the camera, and removal of the game's blocky prebaked scenery shadows.
- **Visibility and glow:** keep scenery, hunters, Buddies and village NPCs from fading when the camera gets close, and adjust or remove buff glow, gathering glow and the fill light on characters.
- **Camera:** field of view and camera distance, globally or for specific situations.
- **Presets:** Vanilla, Vanilla+, Realistic [WIP], SD and HD Shadows, plus five slots for your own looks that you can export and share one by one.

Every control is explained in the [user guide](docs/USER_GUIDE.md), and hovering over it in game shows a short description.

## Installation

You need [REFramework](https://github.com/praydog/REFramework-nightly/releases) for Monster Hunter Rise. [Fluffy Mod Manager](https://www.nexusmods.com/site/mods/818) is optional, but it makes installing and removing the mod painless.

**With Fluffy Mod Manager:** drag the ZIP into Fluffy Mod Manager, enable Rise Rehydrated under **Manage Mods** and launch the game.

**Manually:** extract only the `reframework` and `natives` folders into your Monster Hunter Rise folder, next to the game's executable (`...\steamapps\common\MonsterHunterRise`). Overwrite files if asked, then launch the game.

Then, in game:

1. To use the Color boost grades or your own LUTs, open **REFramework > LooseFileLoader** and turn on **Enable Loose File Loader**.
2. Open **REFramework > Script Generated UI > Rise Rehydrated**.

That's it. To update, close the game and install the new version over the old one; your settings stay where they are. To uninstall, disable the mod in Fluffy Mod Manager, or remove the files listed in the [user guide](docs/USER_GUIDE.md#saved-data-and-uninstalling).

## Custom LUTs

Create a compatible `.tex.28` LUT, for example by exporting **Monster Hunter Rise (.tex.28)** in [ReShade LUT Baker](https://github.com/ISpectre23/ReShade-LUT-Baker), drop it into `natives\STM\rise_rehydrated\custom_lut\` and pick it in the LUT Manager. The [user guide](docs/USER_GUIDE.md#custom-luts) has the details, and the [step-by-step guide on Nexus](https://www.nexusmods.com/monsterhunterrise/articles/265) walks you through it with screenshots, from installing ReShade to sharing your look.

## Compatibility

- **Don't combine it with mods that replace Rise's original LUT files**, such as [Disable LUT](https://www.nexusmods.com/monsterhunterrise/mods/2464) or [Disable Colorgrading LUT](https://www.nexusmods.com/monsterhunterrise/mods/31). The presets and the LUT Manager expect the game's own LUTs to be there.
- Other REFramework mods that change the same values, like a field of view or camera mod, will fight over them. If something behaves strangely, test without other graphics, post-processing or camera mods.
- HDR works with the LUT Manager and most settings. SDR gamma and brightness pause on their own while the game outputs HDR.
- When you turn something off, the mod hands the value back to the game instead of forcing it forever. Your save data is never touched.

## Documentation

- [User guide](docs/USER_GUIDE.md): every control, the presets, saved data and uninstalling.
- [Development](docs/DEVELOPMENT.md): project layout, dependencies, tests and packaging.
- [Manual checks](docs/testing/README.md): comparisons to run in game.

## Development

The source folders follow the installation layout. `reframework/` holds the Lua script, its modules and the title font; `natives/` holds the included LUTs. `tests/` contains the behavior suite and its fixtures, and `tools/` the packaging and API-contract checks.

Create a Python environment, install `requirements-dev.txt` and run:

```powershell
python tests/run_tests.py
python tools/package_mod.py
```

The packager compiles the Lua files with a Lua 5.4 `luac`; [DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how to set it up and how to build previews. Builds go to `dist/`. Local research, original dumps and reference downloads live in `archive/`. Both folders stay out of Git.

## How it's made

Rise Rehydrated is developed with the assistance of AI coding tools (Claude and Codex) under my direct supervision.

I direct research into the game's rendering systems, design the features, and guide how they're implemented. I personally review the code, test changes in-game, and decide what makes it into each release. The presets are hand-tuned by me, scene by scene. AI assists with research and coding, but the creative vision, technical direction, quality standards, and final decisions remain mine.

A considerable amount of work has gone into understanding how the game works under the hood, troubleshooting issues, and refining the implementation through extensive in-game testing.

## Credits

Built with [REFramework](https://github.com/praydog/REFramework) and its [official documentation](https://refdocs.praydog.com/). The title uses Reggae One, distributed with its [SIL Open Font License](reframework/fonts/RiseRehydrated/OFL.txt). The optional Lower camera curve uses the curve values from UberGrainy's [Closer Minimum Camera Distance](https://www.nexusmods.com/monsterhunterrise/mods/254) (Lower version).

## License

Rise Rehydrated is source-available under the [MIT License with the Commons Clause](LICENSE). You can use, modify and share it for free, but you can't sell it, or a product or service whose value comes substantially from it. The title font keeps its own license. The Rise Rehydrated name and logos aren't covered: you can use them to talk about the mod or link to it, and that's it.
