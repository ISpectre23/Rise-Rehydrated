# LUT Manager checks

## Included grades and restoration

Keep tonemapping enabled. Compare replacement off, Neutral and each included Color boost at a stable camera position. Enable Loose File Loader and keep the supplied `natives` folder for boosts. Check interiors, outdoors, day/night and camera/map changes.

Test individual selected slots and All detected LUT slots. Turning replacement off must lock its controls and restore the scene's original textures without losing saved choices. SDR and HDR should retain LUT selection; only SDR gamma and brightness are restricted to SDR.

## Per-path choices

Visit different scenes while replacement is active so their original LUT paths enter the catalog. Test Follow global with the slot selected and deselected, then explicit Vanilla, Neutral, included boosts and a custom file.

An explicit path choice should take priority over global slot selection. Two original paths using the same slot must be able to keep different choices. Disabling Use LUT overrides should suspend those choices without deleting them. Search and display filters must not change the rendering selection.

## Custom files and fallback

Export a Rise `.tex.28` with ReShade LUT Baker and copy it into the game's custom LUT folder. Test a subfolder, then refresh the library. Custom files must be distinguished from included grades in both global and per-path lists.

Compare the exported grading with the original ReShade techniques disabled when applying it natively. Check a generated identity and a grading with asymmetric channel changes to detect an axis/order mistake.

Use a new filename for another grading during the session. Restart Rise after overwriting a file that the engine already loaded; refresh does not flush its texture cache.

Remove a selected custom file and verify the missing marker, red warning and Neutral fallback. Restore it at the same path and retry. A malformed container should be rejected before native resource creation. Unused files should not be loaded.

## Presets and persistence

Save a custom preset with different choices for several paths, a custom global replacement and selected/deselected slots. Change the live configuration and reload the preset. Every choice should return independently.

Restart Rise and verify settings, presets and catalog history in `reframework/data/RiseRehydrated/`. Custom file paths should remain stable when files are added or discovery order changes. The preset stores selections, not the texture files themselves.

## Repeated updates and restoration

Test repeated updates and mixed selected/unselected ColorCube 0-2 slots, including different per-path grades. Disabling replacement or resetting scripts must restore the original resources. Check loads, cutscenes and photo mode for stale grading. Any replacement keeps native resource verification on every application.

Keep replacement enabled with no selected slots and no per-path replacement. The status should say **Vanilla LUTs retained.** The catalog must still discover changed scenes and resources. Re-enable a slot or per-path replacement and confirm it applies immediately, including after a paused scene. Repeat with a mixed selection, reset and replacement off.

The mock suite checks each Vanilla verification trigger separately: selection, engine scene, source, corrector, holder and resource identity. It also covers mid-call pointer changes, copied holders, nested calls, pending restoration and a later rejection after returning to replacements. These checks do not prove renderer behavior on their own.

The suite also covers sparse slot snapshots, numeric readback diagnostics, completed context lifetimes and failure snapshots preserved through restoration. The host allocation benchmark counts constructors separately from heap sampling and checks that mock boundary operations are unchanged. Native timing still requires comparable in-game captures.
