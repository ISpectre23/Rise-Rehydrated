# Manual checks in Rise

Run the offline suite first, then install a packaged build with the game closed. Keep the same scene, camera position and graphics settings when comparing an override off and on. Let normal game updates resume when testing restoration.

- [Graphics and restoration](graphics.md): image, shadows, glow, camera fading, field of view and camera distance.
- [LUT Manager](lut.md): included/custom grades, path overrides and presets.
- [Environment Profiles](environment.md): maps, areas, day/night and transitions.

Record the build version, map, relevant settings and expanded error text if a comparison fails. The old diagnostic-export buttons are not part of the current menu; use the REFramework log and screenshots when needed.

## Upgrade with older modules present

Extract 1.1.0 into a test installation, then overwrite it with the new package. Leave the older helper Lua files in `reframework/autorun/RiseRehydrated/`. Start the game and verify that the UI appears once and image, sharpening, fade and shadow controls work. Repeat with a clean copy of the new package and compare the same scene/settings. Do not keep duplicate entry scripts directly in `autorun`.

## Upgrade from older saved data

Back up saved data with Rise closed before testing. In a test installation, keep the four older filenames in `reframework/data/` and remove their corresponding current files from the test data folder. Start Rise and verify that settings, named preset slots, LUT history and area history carry over. Confirm that the new files exist and the older files are unchanged.

Change a setting, clear a preset and restart. The current files must keep those changes even while the older files remain. Test a partial upgrade too: an existing current settings file must win while missing presets or histories still import independently. Empty current files, including JSON null for an empty history, must not restore old data.

## Menu responsiveness

In the same mission and at the same camera position, compare the mod tree folded, open with all categories folded, and open with all categories expanded. Check hover tooltips, scrolling and window resizing. Font scaling, live values, control changes and preset actions must update immediately. Repeat after visiting several areas to catch stale text layouts. No settings or history files should be written repeatedly while the menu is idle.
