# Rise Rehydrated — 1.0.0

A REFramework mod for Monster Hunter Rise with camera fade, sharpening, contrast, exposure and SDR display controls.

## Installation

1. Install [REFramework for Monster Hunter Rise](https://github.com/praydog/REFramework).
2. Extract `RiseRehydrated-v1.0.0.zip` beside the game executable.
3. Open **REFramework → Script Generated UI → Rise Rehydrated**.

Keep the main script `reframework/autorun/RiseRehydrated.lua` and all four modules in `reframework/autorun/RiseRehydrated/`: `native.lua`, `dithering.lua`, `settings.lua`, and `menu.lua`. No additional native plugin, Python or dump is required.

## Menu

The menu groups controls into **Presets**, **Camera fading**, **Image**, **SDR display**, and **Advanced**. Hover over a control for its explanation. **Enable mod** suspends or resumes all selected overrides.

| Control | Effect |
|---|---|
| Disable scenery camera fade | Keeps scenery visible near the camera. Enabled by default. |
| Custom sharpening | Sharpness from 0 to 1: off to the peak identified during game testing. |
| Custom contrast | ToneMapping contrast from 0 to 5. |
| Custom exposure (EV) | Exposure adjustment from −5 to 5. |
| Exposure mode | Automatic leaves the game's exposure mode unchanged; Fixed overrides it. |
| Custom SDR gamma | Gamma from 0.1 to 4.999. |
| Custom SDR brightness | Minimum from −0.999 to 0.999; maximum from 0.01 to 4.999. Minimum remains below maximum. |
| EXPERIMENTAL: disable tonemapping | Bypasses the whole ToneMapping block, including sharpening and other effects. Its selective controls are suspended. |

Gamma and brightness also affect the HUD. They apply only in SDR and are suspended in HDR or when the display mode cannot be determined. Endpoint padding also applies to settings loaded from disk. Both application and restoration explicitly pass floating-point numbers to REFramework, avoiding incorrect native arguments when a setting is a Lua integer.

Scenery camera fading targets the game's scenery dissolve system. It does not disable character fading, shadow dithering, clipping, streaming or general visibility culling. Scenery fade has been visually confirmed in game.

The normalized sharpening slider maps 0–1 to the engine's 0–0.5 interval. Testing found peak sharpening at raw 0.5 and a reversed response above it. The mapping follows that visual finding; the dump does not contain the shader implementation.

## Presets

**Vanilla** disables every override. **Vanilla+** and **Realistic** apply complete sets of settings and enable the mod.

**Realistic** focuses on more realistic exposure, with nights that feel like nights. It favors atmosphere and visual presentation; caves with little light can become much darker, which may not suit everyone’s gameplay preferences.

| Setting | Vanilla+ | Realistic |
|---|---|---|
| Scenery camera fade disabled | On | On |
| Custom sharpening | On · 0.0 | On · 0.0 |
| Custom contrast | On · 1.0 | On · 1.0 |
| Custom exposure | Off | On · 1.0 |
| Exposure mode | Automatic | Automatic |
| Experimental tonemapping bypass | Off | Off |
| Custom SDR gamma | Off | Off |
| Custom SDR brightness | On · minimum −0.02, maximum 1.0 | On · minimum −0.01, maximum 1.05 |

Under **Custom presets**, choose one of three slots, enter a name, then select **Save custom preset**. An occupied slot offers **Overwrite custom preset**. **Load** applies its saved settings; **Clear** removes it. Each slot stores an independent snapshot, including the master enable switch. A failed save displays an error and retains the previous slot in memory.

Settings are stored in `reframework/data/RiseRehydrated.json`; custom presets in `reframework/data/RiseRehydrated_Presets.json`. This release uses a fresh configuration and contains no migration code for test versions.

## Restore and uninstall

Choose **Vanilla** and let the game run briefly so normal camera and post-effect updates resume. Native and display values are restored only while they still match the last mod write, preserving newer changes from the game or other mods.

Close and restart the game when updating from a test build, especially if the screen has turned black. This gives the corrected code a fresh restoration baseline instead of inheriting values corrupted by the previous build.

To uninstall, close the game and remove `RiseRehydrated.lua` and the `RiseRehydrated` module folder from `reframework/autorun/`. The two preference files can be removed separately. Save-game files are not edited. When troubleshooting conflicts, disable other mods controlling the same settings.

## Development and references

`tests/run_tests.py` runs Lua behavior tests with Lupa. `tests/verify_dump.py` checks the API against the supplied Rise dump. `tests/package_mod.py` builds the ZIP and verifies every archived file against source. Tests simulate REFramework and do not execute native game rendering or visually validate the menu.

The main script coordinates scene and display settings; `native.lua` controls sharpening; `dithering.lua` controls camera fade; `settings.lua` defines safe settings and presets; `menu.lua` draws the interface. Historical analyses, reference mods, dumps and test dependencies are excluded from the release.

Official REFramework documentation: [SDK](https://refdocs.praydog.com/api/sdk.html), [ImGui](https://refdocs.praydog.com/api/imgui.html), [JSON](https://refdocs.praydog.com/api/json.html), and [hook storage](https://refdocs.praydog.com/api/thread.html).
