# Rise Rehydrated changelog

## 1.2.0 — 2026-11-02

Changes since the public 1.1.0 release.

- Added Custom LUT support.
- Added Environment Profiles: exposure and fog for each map, area and time of day, with smooth transitions.
- Added Camera controls: field of view and camera distance, with per-situation overrides.
- Added Hunter, Buddy and NPC proximity fade controls.
- Added Shadow tweaks for sharper shadows near the camera.
- Added SD Shadows and HD Shadows presets.
- Added Disable prebaked scenery shadows.
- Added 3072 and 3584 shadow resolutions.
- Custom exposure and shadow resolution now pause during the title screen and cutscenes.
- Retuned Vanilla+ and Realistic presets. Realistic now adapts to each map and time of day.
- Settings moved to reframework/data/RiseRehydrated/ and are imported automatically from 1.1.0.
- Clearer UI descriptions and a new title font.
- Removed the Additional LUT slot.
- A shit ton of performance and reliability improvements, and far less garbage every frame.

### Updating from 1.1.0

Close the game and extract the full 1.2.0 ZIP into the Monster Hunter Rise folder, replacing the mod files. Your settings, custom presets and LUT catalog are imported automatically the first time you launch the game. The old files are kept. Select Vanilla+ or Realistic [WIP] again to get the retuned looks.

Older helper Lua files inside `reframework/autorun/RiseRehydrated/` are no longer loaded and do not need to be deleted. Keep only one `RiseRehydrated.lua` entry script directly in `autorun`; do not leave renamed backup copies there.

## 1.1.0 — 2026-10-03

Changes since the public 1.0.0 release.

### Added

- **LUT Manager for SDR and HDR output.** Replace the game's color grading with Neutral or the supplied Color boost grades: Subtle, Medium and Strong. Choose which LUT slots follow the global replacement. LUT replacement and individual overrides stay active when switching display mode; gamma and brightness remain SDR-only.
- **Individual LUT overrides.** Keep a particular game LUT Vanilla, follow the global slot setting, or assign Neutral or any Color boost grade to its exact file path. Different areas can use different looks even when they share the same slot. Overrides are included in custom presets.
- **Persistent LUT catalog.** Discovered LUTs are remembered and grouped by map/folder, with Day, Night and other variants identified from their filenames. Search, scene filters and slot filters help find a specific LUT. Discovery runs while LUT replacement is active and preserves its history when replacement is off.
- **Bloom controls.** Disable bloom or adjust its intensity multiplier and threshold.
- **Fog controls.** Disable fog or adjust its density, maximum opacity, start distance and color. Distant fog has separate end-distance, transition-width and color controls, with distances up to 10,000 game units.
- **Shadow controls.** Adjust shadow-map resolution and filtering variance. A status indicator reads the game's Dynamic Shadows setting, with a red warning when variance is active and that option needs enabling.
- **Status buff glow controls.** Adjust attack/defence buff glow intensity independently for your hunter, other hunters, followers, Felyne/Palico and Canine/Palamute. Weapon mechanics such as Demon Mode, hammer charges and WyvernFire retain their effects.
- **Gathering glow control.** Adjust or remove the green highlight on gathering points and wildlife using the same highlight system, while keeping guide particles visible.

### Changed

- **UI redesign.** Reorganized the interface into Presets, Image, LUT Manager, Bloom & Fog, Shadows, Visibility & Glow, and Advanced, with a clearer hierarchy, improved spacing and readable tooltips. Categories and LUT catalog groups start folded and remember their open/closed state during the session. Section headers show how many overrides are enabled.
- Installation requirements appear in amber; detected problems and action-required warnings appear in red.
- LUT Manager controls are disabled while LUT replacement is off, keeping slot selection, individual overrides and filters intact for re-enabling.
- Increased custom preset capacity from **three to five slots**. Presets store all new controls, fog colors, LUT slot selection and individual LUT overrides.
- Retuned **Vanilla+** with area-specific LUT choices, SDR gamma and shadow filtering. **Realistic** is now **Realistic [WIP]**, with area-specific grading, exposure, fog, bloom and glow settings. Its look is still being tuned; nights and unlit caves can be much darker.
- **Custom exposure (EV)** automatically pauses during the title-screen flow and resumes when entering gameplay. Its saved value and preset selections are retained.

### Reliability and performance

- Unavailable Color boost grades fall back to the game's Neutral LUT without changing the selected grade in the UI or saved presets. Turn LUT replacement off and on after correcting the installation to retry.
- Improved recovery from failed or partial SDR gamma/brightness writes, keeping the restoration baseline available for retry.
- Inactive scene overrides skip their parameter reads. Custom exposure reads neither game state nor EV when its checkbox or the mod is off, or when the tonemapping bypass is enabled. Camera fade skips object conversion and field reads when off.
- Inactive sharpening, bloom, fog and SDR display overrides avoid effect discovery and native value queries once pending restoration is complete.
- Buff glow uses cached metadata and reusable color values; gathering glow uses cached material bindings and throttled discovery instead of frequent full scans.
- New controls preserve pending restoration and retry failures when possible. LUT replacement retains the game's existing blend weights and restores its original resources when disabled.

### Updating from 1.0.0

Close the game and extract the complete 1.1.0 ZIP into the Monster Hunter Rise directory, replacing the mod files. This release includes additional Lua modules and a **natives** folder for the Color boost LUTs. Enable **LooseFileLoader > Enable Loose File Loader** in REFramework to use those grades. Neutral uses a LUT already supplied by the game.

Saved settings and existing custom presets can remain in place; new controls use their defaults when absent. To use the retuned built-in looks, select Vanilla+ or Realistic [WIP] again. Previously saved custom presets retain their own settings.

## 1.0.0

Initial public release with scenery camera-fade removal, sharpening, contrast, Custom exposure (EV), Automatic/Fixed exposure modes, SDR gamma and brightness, and an experimental tonemapping bypass. Included Vanilla, Vanilla+ and Realistic presets, plus three custom preset slots.
