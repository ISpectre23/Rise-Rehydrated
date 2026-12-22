# Development

## Project layout

```text
reframework/     Lua script, modules and title font
natives/         Included LUTs and the custom LUT folder instructions
tests/           Lua behavior suites and generated TEX fixtures
tools/           Packager, optional API-contract checker and comparison viewer
docs/            User guide, development notes, menu design, manual checks and logos
modinfo.ini      Fluffy Mod Manager metadata
thumbnail.png    Image referenced by modinfo.ini
dist/            Generated packages, ignored by Git
archive/         Local research and historical files, ignored by Git
```

Keep the runtime folders in this layout: REFramework's `require` paths, the title font path and the resource paths depend on it. Settings and presets aren't source files. The mod creates them in the game's `reframework/data/RiseRehydrated/` folder.

## How the script runs

REFramework only runs Lua files placed directly in `autorun`. `RiseRehydrated.lua` is the only one there, and it loads the files in `autorun/RiseRehydrated/` with `require`, so keep that entry filename. A helper file that a newer version renamed stays on disk after an overwrite install, but nothing loads it. See REFramework's [script loader](https://github.com/praydog/REFramework/blob/master/src/mods/ScriptRunner.cpp#L1354-L1381).

`RiseRehydrated.lua` loads the settings, then each module inside `pcall`. If a module can't load, for example because a game type is missing, an inactive stand-in takes its place, the error goes to the REFramework log, the menu hides that feature's options or marks them unavailable, and everything else keeps working. Load new modules the same way. The effects live in the modules; the main script coordinates them and handles menu actions.

Every rendered frame (`BeginRendering`) runs in this order:

1. Write the settings if a delayed save is due and process pending shared preset file requests.
2. Retry pending image restorations, then run the scenery and proximity fade updates: they retry their own pending restorations, update situational fades and request fade hooks when needed.
3. Update Environment Profiles, then the SDR output (gamma and brightness). Contrast, exposure and the other image controls apply in the image hook, with the values the profiles produce.
4. Update status buff glow, camera, sharpening, bloom and fog, LUTs, shadows, Shadow tweaks, gathering glow, the character fill light and the LUT catalog.

An error in one update doesn't stop the others, and each kind of error is logged once. Once a script reset starts, only steps 1 and 2 and the SDR output update keep running, and that update only restores.

When scripts are reset, pending settings are written first, then image writes stop, every module restores what it changed, and the SDR output (gamma and brightness) is restored last. Keep this order when changing the lifecycle.

## Modules

| Module | What it does |
| --- | --- |
| `settings.lua` | Defaults, limits, presets and validation. |
| `preset_files.lua` | Shared preset filenames, validation, discovery and missing LUT checks. |
| `persistence.lua` | Loading saved data, importing older files and delayed settings writes. |
| `menu.lua` | Menu layout, view state and actions. |
| `image.lua` | Contrast, exposure, exposure mode, tonemapping bypass, and gamma and brightness in SDR. |
| `scene_protection.lua` | Detects the title screen and cutscenes for Custom exposure and the shadow settings. |
| `sharpening.lua` | Sharpening strength and algorithm. |
| `atmosphere.lua` | Bloom and fog. |
| `lut.lua` | LUT replacement, resource ownership and restoration. |
| `lut_catalog.lua` | The game's original LUT paths, grouped for the LUT Manager. |
| `custom_luts.lua` | Finding custom LUT files and validating them. |
| `environment.lua` | Environment Profiles: rules, the values they produce and transitions. |
| `environment_areas.lua` | Area detection and the saved list of discovered areas. |
| `interval.lua` | Time-based scan schedules, with a frame-count fallback when the clock is unavailable. |
| `shadows.lua` | Shadow resolution and variance, and their pause on the title screen and in cutscenes. |
| `shadow_tweaks.lua` | The shared main-light list and per-light cascade distances, culling and bias. |
| `prebaked.lua` | Removing and restoring prebaked scenery shadows. |
| `scenery_fade.lua` | Scenery fade near the camera. |
| `stage_dissolve.lua` | Situational scenery fades. |
| `character_fade.lua` | Hunter, Buddy and village NPC fade near the camera, optionally only for your hunter. |
| `character_fill.lua` | The character fill light. |
| `buff_glow.lua` | Status buff glow. |
| `gather_glow.lua` | Gathering point glow. |
| `camera.lua` | Field of view, camera distance and height, and the Lower camera curve. |
| `hooks.lua` | Registering hooks on first use and tracking whether they're active. |
| `managed.lua` | Cached managed-object functions. |

## Rules for changing game values

These rules apply to every module that writes to the game. The tests enforce most of them, and REFramework's [best practices](https://refdocs.praydog.com/api/general/best-practices.html) explain why they matter.

- **Own only what you change.** Record the original value before the first write and restore only values the mod wrote. If the game, or another mod, writes a newer value in the meantime, that value wins and stays. That includes a value equal to the mod's: when the mod sees the game apply it, it becomes the original to restore, even though nothing needs editing. Bloom and fog do this by comparing each component with the scene's own input. Otherwise turning off a Disable option would turn back on what the game itself had turned off. A readback alone can't tell an equal game value from the mod's, which is one more reason to catch the game's writes at the source.
- **Check by reading back where the game can reject a value.** LUTs, shadow settings, Shadow tweaks, prebaked shadows, bloom and fog, and the camera curves read the value back after every write and restoration, and it only counts once it returns what was written. The other modules restore only while the game value still equals what the mod wrote.
- **Retry failed restorations.** Restorations made in hooks stay queued and retry in order, with a limit per frame (64 fields per rendering callback for scenery fade), even while the feature is off. Other modules keep their records and retry on their next update; prebaked shadows retry on the next light scan, and situational fades on the next option change or script reset.
- **Off means idle.** A feature that's off, with nothing left to restore, does no work: no SDK reads and no argument conversion. While it's on, read the game's values on every update, because the game can change them at any time, and only write when a value differs from the target.
- **Keep game objects only where needed, and check them.** The shared scene read lasts one frame. Light lists, gathering controllers, the fill light controller and restoration records do keep game objects between frames: they read the current value before every write, lists are rescanned on their schedule, and prebaked records, gathering points, the fill light and LUT records check that the object is still the same one before using it. Other caches only hold type metadata, values derived from settings and resources the mod created itself, such as a replacement LUT.
- **Replace, don't edit.** Don't modify a value that a pending restoration still points to; create a new one. Fog colors are replaced when their RGB changes for this reason.
- **Avoid per-frame garbage.** Tables, closures and strings created every frame are the main performance cost in active paths. Reuse handlers and pass current values as arguments.
- **Scan on a schedule.** Shadow lights are scanned once per second (Shadow tweaks and prebaked shadow removal share that scan), gathering points every two seconds, and the game's Dynamic Shadows option every 60 frames. Situational fades search the scene only when their option changes and on script reset. Scene changes, option changes that need it and newly started gathering controllers force an immediate scan. A failed scan still waits for the next deadline. Gathering intensity changes always scan first, because a valid component isn't proof that it's still in the current scene.

### Managed objects

Pin holders and other owned REManagedObject values with `add_ref()`, and never call `release()` on them. Drop the Lua reference when finished. REFramework releases it through the wrapper finalizer in older builds and through its reference scan or state shutdown in newer builds. Match each `REResource:add_ref()` with `release()`, including on failure.

Calling `get_field`, `set_field` and similar functions as methods on each object makes REFramework look them up every time, which allocates. Use the versions cached in `managed.lua` and pass the object as the first argument. If a REFramework build doesn't expose one of them, `managed.lua` falls back to the per-object call for that function. They're for managed objects only: `ValueType` copies, like the buff glow colors, and native `REResource` handles keep their own APIs. `managed.lua` never caches scene objects, field values or resource pointers.

To match an exact scene type, compare the object's type definition with the stored one. Use `is_a` only where derived types are allowed.

`tests/test_managed_calls.py` fails if new code calls these functions directly on an object, apart from a reviewed list of exceptions: type metadata, buff glow colors and LUT resources.

## Hooks

- Types, methods and fields are resolved when a module loads. Proximity fades, status buff glow, gathering glow and the character fill light register their hooks through `hooks.lua` the first time they're needed. The image, LUT, camera and scenery fade hooks are registered at load.
- A registration request isn't proof that a hook works. `hooks.lua` marks a hook active only once its effect callback has actually run. Registration completes after two frames, through a frame callback that removes itself with `CallbackNextAction.STOP` when REFramework supports it and stays idle otherwise.
- Options stay editable while hooks install. The menu shows installation errors, but no "waiting" notes.
- Once registered, a hook stays registered until scripts are reset; turning its option off doesn't remove it. Resetting scripts removes the Lua callbacks, but REFramework can keep the native detour until the game restarts.
- If only part of a registration fails, the handlers that didn't finish installing stay disarmed, and the status glow families that did install keep working.
- Status buff glow registers all its families together, so an unselected actor nested inside a selected one still blocks the outer call.
- Gathering glow waits for registration to finish before its first scan and before a manual refresh.
- When a pre-hook passes state to its post-hook, that state lives in REFramework's [thread hook storage](https://refdocs.praydog.com/api/thread.html), never in frame caches or shared pools. Nested calls get their own state, and a post-hook only reads what its own pre-hook stored. The character fill light is the exception: it tracks nesting with a counter in the module. When nothing was changed, the post-hook returns right away; failed restorations stay in their retry queues.
- Values pinned in hook storage stay alive through the native call. REFramework clears that storage itself, even without a Lua post-hook, so don't add an empty post-hook just for that.
- REFramework returns a `via.vec3` field as a separate `Vector3f`, which serves as the camera's original value. The camera restores each axis it owns separately.

## Title screen and cutscenes

`scene_protection.lua` decides whether the game is in gameplay: a known game state other than the title screen, with no cutscene playing. It checks right before a value is applied, so cuts and skips need no polling. An unknown state or a failed read counts as "not gameplay", so protected settings stay paused instead of leaking into cutscenes.

- **Disable Custom exposure on title screen and cutscenes** (on by default) pauses Custom exposure there, including exposure from Environment Profiles. Exposure mode isn't affected.
- **Disable shadow settings on title screen and cutscenes** (on by default) pauses every shadow setting: resolution, variance, Shadow tweaks and prebaked shadow removal. Back in gameplay, variance, Shadow tweaks and prebaked removal return at once, since the cut hides the change. Custom resolution waits for 2 seconds of stable gameplay, because rebuilding shadow maps during the camera handoff costs frame rate. Turning the option off cancels that wait.
- If the game rewrites the shadow resolution during gameplay, the mod waits until the value has stayed the same for 2 seconds before applying its own again, whether the option is on or off.

## LUT replacement

- The mod replaces ColorCube 0, 1 and 2.
- Every application that includes a replacement reads the resources back and checks them, and so does every restoration. The check reads the original pointer after the game's getter has run, so a holder that the getter repoints can't hide a mismatch.
- Vanilla selections skip the readback after one successful check, as long as nothing is waiting to be replaced or restored and nothing has changed: selection, game scene, source, corrector, holder or resource pointer. Any change triggers a new check. If the scene's identity can't be read, every application is checked. Since Vanilla isn't confirmed every frame, its status says "Vanilla LUTs retained."
- Each hook call takes its own snapshot of the sources, nested calls included. It stores the scene's address as a number, not the scene object. A finished snapshot becomes the restoration record and drops its link to the previous one, so records never chain.
- Restoration records keep the game's scene parameters, corrector and original holders until they're restored, and check that the scene still owns the recorded corrector before using it. Outside those records, the mod keeps references only to resources it created, and the holder-type cache uses weak keys.
- Diagnostics store numeric addresses and resource IDs. The text fields `original`, `actual`, `expected_resource` and `actual_resource` are generated when read and don't appear when you iterate the table, so read them by name. A failed application keeps its rejected result through rollback and reset.
- Custom LUTs must be complete 32 x 32 x 32 `.tex.28` exports. `custom_luts.lua` checks each file before the engine loads it and also searches subfolders. Refresh reads the files during the next active LUT update, not while the menu is drawing.

## Shadows

### Scene reads

The two shadow updates share one read of the current scene per frame. It happens only when one of them needs it and is dropped after both have run, never kept for the next frame. A nested rendering callback gets its own read and hands the outer one back afterwards, errors included. Each module keeps its own light list, scan schedule and restoration records. A module running on its own, as in the tests, reads the scene itself.

### Shadow distances

Shadow tweaks stores four camera-depth targets, not the game's normalized Partition values. For each light, it reads the native `ShadowMinimumAreaSize` (A), `MinimumFarPlane` and `MaximumNearPlane`, and converts with the current camera's planes:

```text
near' = min(camera near, MaximumNearPlane)
far'  = max(camera far, MinimumFarPlane)
Partition component = (target - near') / ((far' - near') * A^2 / 16)
```

All four components use this formula, End included, so End can go above one. Distances are in game units; how much visible shadow they cover still depends on the renderer and the scene.

- The camera is read once per active update. Each light's conversion is reused while the camera planes, the three native inputs and the four targets stay the same. The native inputs are still read on every update, so projection changes apply at once.
- The mod never writes A, `MinimumFarPlane` or `MaximumNearPlane`.
- Targets must be finite and strictly increasing, and the converted float32 values must also be positive and strictly increasing. End isn't capped at one.
- An invalid camera or conversion restores only that light's Partition, through the normal restoration queue. Culling and bias keep working.
- When distances are off, camera and projection reads stop; pending restorations still check their readback.

### Prebaked scenery shadows

- Removal only runs while the game's Dynamic Shadows option is on. `shadows.lua` reads it every 60 frames; while it's off or can't be read, removal is suspended, owned resources are restored and the menu shows a warning.
- Removal uses the main-light list from Shadow tweaks, once per second, and never runs a scene search of its own. Turning the option on or off, and pausing for cutscenes, request a fresh list before any write. Only a fresh, complete list can authorize a write.
- Each record remembers the scene, the light, its list entry and the list. If any of them is missing or replaced, the record is dropped without writing its resource to the new light.
- Pin the getter's holder before detaching its resource. Drop it after restoration or retirement. A sync that drops any holder whose resource is no longer bound to its light runs one full collection at the end. Restoring the resource to the light leaves collection on its normal schedule.
- Restoration only puts the resource back while the light's slot is still empty, as the mod left it, and reads it back. If the game assigned another resource, that one stays. A failed write keeps ownership and retries on the next scan.
- On script reset, restoration runs from a fresh scan. If it fails, the old script state is gone before it can retry, so retry before resetting or restart the game.
- A light that appears between scans can keep its prebaked shadow until the next successful scan. Loading pauses and failed reads can stretch that.

## Settings

### Validation

- Startup and preset loads validate the whole settings object. A menu edit validates its own key, plus the brightness and fog limits that depend on each other.
- Collections that didn't change keep the same table, including unchanged entries inside an edited rule list, so code that compares them by identity sees no change.
- Environment Profiles recompile only when an exposure or fog input, a related global switch or a profile setting changes. Switching a global control also recompiles, because an explicit "off" rule depends on it.

### Camera and presets

Camera settings only save to the current settings. No preset, built-in or custom, changes them, and custom presets drop camera keys when they're read or saved, including presets from older versions.

### Writes

- Settings are written 0.35 seconds after the last edit. The check runs every frame, even with the menu closed, but doesn't read the clock when nothing is pending.
- Saving the configuration from REFramework forces a write, and resetting scripts writes anything pending.
- A failed write stays pending and retries after one second. If the clock is unavailable, a frame count stands in for it.
- This only groups writes; JSON writes still aren't atomic.
- Saving and deleting custom presets write immediately.

### Older saved data

`persistence.lua` imports four older files at startup when the current file doesn't exist yet:

| Older file | Current file |
| --- | --- |
| `RiseRehydrated.json` | `RiseRehydrated/settings.json` |
| `RiseRehydrated_Presets.json` | `RiseRehydrated/presets.json` |
| `RiseRehydrated_LUTCatalog.json` | `RiseRehydrated/lut_catalog.json` |
| `RiseRehydrated_Areas.json` | `RiseRehydrated/areas.json` |

- An existing current file always wins, even when it's empty or holds JSON null, which is how an empty history is saved. Missing, null and malformed files all load as nothing, so before importing, the mod confirms the current file is really absent: with a read-only `io.open`, or with a case-insensitive `fs.glob` when REFramework doesn't return an error code.
- Imported data goes through the same validation as current data, and presets keep their string slot keys.
- The new file is loaded again after writing and compared, counting empty collections that load as null as equal. If the write or the check fails, the imported values stay active for the session and the error is reported.
- The older files are never changed or deleted.
- The import only runs at startup, never in render hooks or frame callbacks.

See REFramework's [JSON API](https://refdocs.praydog.com/api/json.html) and [file access rules](https://refdocs.praydog.com/api/fs.html).

## Menu

The rules for its layout, labels, tooltips and colors are in [Menu design](MENU_DESIGN.md).

- A category's drawing code only runs while it's expanded. Its header, and a warning that must stay visible while it's folded, like the Dynamic Shadows one, are drawn either way. This is only about the menu: the features in that category keep running whether it's open or not.
- The menu reuses its theme colors and control functions instead of rebuilding them every frame.
- Text sizes and wrapped layouts are cached separately, cleared when the font changes and capped at 2048 sizes and 512 layouts. The window width is part of each layout's cache check. These caches only hold UI data.

## Tests

Use Python 3.10 or newer. The suite runs the Lua code in Lupa's Lua 5.4 runtime against a simulated REFramework, so it doesn't need the game or a game dump.

On Windows:

```powershell
python -m venv .venv
.venv/Scripts/python.exe -m pip install -r requirements-dev.txt
.venv/Scripts/python.exe tests/run_tests.py
```

The runner finds the project folder on its own, so it works from any working directory, and each suite gets its own Lua runtime. If Lupa is installed somewhere else, point to it (the mod itself doesn't need this):

```powershell
python tests/run_tests.py --deps path/to/python-dependencies
```

What the tests cover:

- The Lua suites cover settings, presets, saved data and imports, native calls, restoration and retries, partial failures, nested hooks, the menu, custom LUT validation, the LUT catalog, glows, the fill light, fades, shadows and shadow distances, the camera and Environment Profiles.
- `test_managed_calls.py` checks managed-object call sites, as described above. The LUT suite also rejects derived scene types before reading any field.
- `test_package_mod.py` checks the packager.
- `test_comparison_viewer.py` checks that the comparison viewer's builder embeds the catalog safely and rejects missing files and fields.
- The two TEX files in `tests/fixtures/` are explained in that folder's README.

The tests run against a simulated host. They don't measure frame rate, don't prove what the game's renderer does and don't replace the [manual checks](testing/README.md).

## Packaging

The packager builds one ZIP per release, and that same ZIP goes to Nexus Mods and GitHub Releases:

```powershell
python tools/package_mod.py
```

It reads the version from `RiseRehydrated.lua`, which must match the one in `modinfo.ini`, and writes `dist/RiseRehydrated-v<version>.zip`. The Lua files ship as source, exactly as they are in the repository.

To build a preview:

```powershell
python tools/package_mod.py --preview
```

The version must contain `-preview.`. The ZIP goes to `dist/previews/<base version>/`, and only the copy of `modinfo.ini` inside it gets the preview name and version. The one in the repository stays as it is.

Both builds contain exactly the same files: the Lua script and its modules, the included LUTs, the custom LUT folder's README, the title font and its license, `modinfo.ini`, `thumbnail.png` and the license, as `reframework/autorun/RiseRehydrated/LICENSE.txt`. Documentation (`README.md`, `CHANGELOG.md` and `docs/`), tests, tools, `archive/` and your own custom LUTs never go in.

Before anything reaches `dist/`, the packager checks that every Lua module is on its list and that every file in the ZIP matches the staged copy. If a check fails, nothing is written and existing ZIPs stay untouched. A successful build replaces a ZIP with the same name, so don't rebuild a version that's already published or approved.

## Optional dump verification

`tools/verify_dump.py` checks the game API the mod relies on against a Rise `il2cpp_dump.json`. Bring your own dump and have `rg` (ripgrep) on PATH:

```powershell
python tools/verify_dump.py path/to/il2cpp_dump.json
```

It writes the checked type data to `.local/api_contract.json`, which Git ignores; use `--output path/to/file.json` to write it somewhere else. It only covers the signatures listed in the tool. It doesn't check every game type or run anything in the game. Game dumps never go in the public repository.

## REFramework references

Before changing anything that touches the game, read REFramework's [performance and hook guidance](https://refdocs.praydog.com/api/general/best-practices.html), [resource ownership API](https://refdocs.praydog.com/api/types/REResource.html) and [thread hook storage](https://refdocs.praydog.com/api/thread.html). Keep the existing cached lookups, bounded work, idle paths and restoration behavior unless there's evidence for changing them.
