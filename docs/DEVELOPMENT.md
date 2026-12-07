# Development

## Project layout

```text
reframework/     Lua script, modules and title font
natives/         Included LUTs and the custom LUT folder instructions
tests/           Lua behavior suites and generated TEX fixtures
tools/           Packager and optional API-contract checker
docs/            User guide and development/manual test documentation
modinfo.ini      Fluffy Mod Manager metadata
thumbnail.png    Image referenced by modinfo.ini
dist/            Generated packages, ignored by Git
archive/         Local research and historical files, ignored by Git
```

Keep the runtime folders in this layout. REFramework's module imports, font path and resource paths depend on it. User settings and presets are not source files; they are generated in the game's `reframework/data/RiseRehydrated/` folder.

## Module responsibilities

`RiseRehydrated.lua` loads settings and modules, coordinates update/reset order and handles menu actions. Effect implementation belongs to the modules below.

| Module | Responsibility |
| --- | --- |
| `settings.lua` | Defaults, limits, presets and validation. |
| `persistence.lua` | Saved-data loading, legacy imports and deferred settings writes. |
| `menu.lua` | UI layout, view state and actions. |
| `image.lua` | Scene contrast, exposure, exposure mode, tonemapping bypass and SDR output. |
| `scene_protection.lua` | Title/cutscene eligibility shared by custom exposure and shadow resolution. |
| `sharpening.lua` | Native sharpening and its algorithm selection. |
| `atmosphere.lua` | Bloom and fog controls and restoration. |
| `lut.lua` | LUT replacement, resource ownership and restoration. |
| `lut_catalog.lua` | Detected original LUT paths and grouping. |
| `custom_luts.lua` | Custom-file discovery and TEX validation. |
| `environment.lua` | Contextual rules, effective values and transitions. |
| `environment_areas.lua` | Observed areas, explicit discovery and persisted history. |
| `interval.lua` | Elapsed-time discovery deadlines and bounded retries when the clock is unavailable. |
| `shadows.lua` | Resolution, variance and resolution suspension/resumption. |
| `shadow_tweaks.lua` | Shared main-light inventory and per-light cascade distance, culling and bias overrides. |
| `prebaked.lua` | Precalculated shadow resource ownership, removal and conditional restoration. |
| `scenery_fade.lua` | Scenery proximity fade. |
| `hooks.lua` | First-use registration, the installation barrier and native-callback activation state. |
| `managed.lua` | Cached generic managed-object API functions; retains the original access path if a binding is unavailable. |
| `character_fade.lua` | Independent hunter, buddy and village NPC proximity fade; optional local-hunter filtering. |
| `buff_glow.lua` | Scoped status-buff glow filtering. |
| `gather_glow.lua` | Gathering-material glow and tracked controllers. |
| `camera.lua` | Global/contextual field of view and camera distance/height. |

LUT replacement targets ColorCube 0, 1 and 2. Any replacement verifies native resource identity on every application; restoration keeps its readback verification. Unchanged Vanilla selections skip renderer readback only after a successful check and while no replacement or restoration is pending. Selection, engine scene, source, corrector, holder and Resource* changes require another check. Engine scene identity is read only for Vanilla applications that can seed or reuse a verified snapshot. Snapshots store its numeric address rather than retaining the scene wrapper. Replacement applications and idle updates do not query it. If scene identity is unavailable, continuous verification is retained. Discovery and path rules still run. The status says "Vanilla LUTs retained." because it does not certify the renderer every frame in that state.

Source snapshots belong to each hook invocation, including nested calls. The holder-type cache uses weak keys and never caches resource pointers for borrowed holders. Replacement identities are retained only for resources owned by the manager. Full verification reads the original pointer after the native getter, so a holder repointed by that getter cannot hide a mismatch. LUT invocation snapshots store holders in positions 1–3 and their Resource* in positions 4–6 of one private table. Sparse slots retain their positions. Change and backup tables exist only when a replacement is assigned. The completed context becomes its restoration record; it drops the previous Vanilla record link after checking, so records cannot form a chain. No invocation pool is shared with nested calls.

Readback diagnostics retain numeric addresses and resource IDs. The textual `original`, `actual`, `expected_resource` and `actual_resource` fields are generated on access through a shared metatable; they are not stored or enumerated fields. Diagnostic readers should use those properties or the underlying numeric fields explicitly. Each full verification still starts a new snapshot, so a failed application can retain its rejected result through rollback and reset.

Proximity-fade families resolve their bindings at load and register their hooks on first use. Status buff glow registers its supported families as a group so nested unselected actors still block outer scopes. Gathering waits for the installation barrier before its first inventory and manual refresh. Hook requests are not completion signals: internal activation state distinguishes queued registration from observing the effect callback. The menu keeps supported options editable and shows installation errors without idle waiting notes. The barrier uses a frame callback for two passes and removes it when CallbackNextAction.STOP is available. Older APIs keep that callback dormant after the barrier; native confirmation is still reported separately. Once requested, its callbacks remain registered until script reset; turning an option off does not uninstall them. Script reset removes those callbacks, but the framework can retain the native detour until the game restarts. Partial registration failures leave incomplete handlers disarmed and retain healthy status-glow families.

The menu reuses immutable theme vectors and control closures. Title and body measurements have separate caches that reset when font metrics change. Each cache retains at most 2048 sizes and 512 wrapped layouts; window width is part of each layout's validation. Category bodies run only when expanded. These caches hold UI data, not game rendering resources.

Shadow, atmosphere, sharpening and gathering updates pass current values to reusable protected handlers. Shadow resolution keeps its deferred-result state local to each application. Idle exits require that no override or restoration remains pending; mutable native values are still read on each active update. Atmosphere reuses one cleared discovery workset; nested updates use a separate workset, and cleanup releases component references even when an update fails. Color targets are replaced when RGB changes so pending restorations keep their previous target. Native color reads still copy the returned numeric components.

The coordinator lazily shares the scene object/address only during one pair of shadow updates. Disabled consumers do not request it. Each module retains its own inventory source, interval and restoration records. Nested rendering callbacks use a separate snapshot and recover the outer result, including failures. Standalone module ticks can read their own scene when no shared reader is supplied. The snapshot is released after the pair; it is not cached across frames.

Shadow light discovery runs once per second; gathering discovery runs once every two seconds. Scene changes bypass these deadlines. Gathering option changes and controller starts also force discovery. The graphics-option status keeps its existing 60-frame polling; shadow properties are checked per-frame and setters run when a change is needed.

The coordinator calls image restoration retries before other updates, then updates display controls after the environment rules. On reset it stops image writes before resetting the remaining modules and restores SDR output afterward. Keep this ordering when changing the lifecycle.

REFramework automatically executes only Lua files directly inside `autorun`; helper subfolders are loaded through `require`. Renamed helpers left by an overwrite install are unused. The main entry filename stays `RiseRehydrated.lua`. See the [official loader](https://github.com/praydog/REFramework/blob/master/src/mods/ScriptRunner.cpp#L1354-L1381).

## Test dependencies

Use Python 3.10 or newer. The behavior suite uses Lupa's Lua 5.4 runtime and a simulated REFramework host. It does not launch Rise or need a game dump.

On Windows:

```powershell
python -m venv .venv
.venv/Scripts/python.exe -m pip install -r requirements-dev.txt
.venv/Scripts/python.exe tests/run_tests.py
```

The runner resolves the project directory from its own file, so it can be called from another working directory. Each suite gets a separate Lua runtime.

If Lupa is installed in a separate directory, select it explicitly:

```powershell
python tests/run_tests.py --deps path/to/python-dependencies
```

This option selects a development dependency folder; it is not needed by the mod.

## What the tests check

A static call-site check rejects per-object managed lookups outside reviewed metadata, ValueType and REResource exceptions. The LUT suite also rejects derived scene sources before managed field access.

The Lua suites cover settings, presets, native calls, restoration, partial failures, recursive hooks, menus, custom LUT validation, catalog choices, glows, shadows, global and contextual field of view/camera distance and environment profiles. The two TEX files in `tests/fixtures/` were generated by the Rise writer and are explained in that folder's README.

Scene overrides retain failed restorations and retry them in order with a bounded per-frame budget, including while disabled. Camera-distance tests also cover native normal/Palamute height calibration, reflection modes, return-buffer argument positions, nested calls, unbounded curve evaluation and independent Y/Z restoration. All presets preserve current camera settings. Custom snapshots omit camera keys when read or saved; current settings retain them.

Scenery-fade flags retain failed restorations and retry at most 64 fields per rendering callback, even while disabled. Shadow tweaks reuses per-light work buffers. Scalar shadow controls cache one Single conversion per setting and refresh it as soon as the value changes. Idle sharpening skips empty restorations; empty Environment Profiles views retain their tables. Pending restorations still retry. LUT metadata caches retain native identity verification on every application with replacements. Unchanged Vanilla inputs use the transition checks described above. Image observation runs only for active consumers or pending component restoration. HDR status is read for active SDR controls, pending display restoration and menu drawing.

These checks exercise a simulated host. They do not measure frame rate, certify the native renderer or replace the [manual checks](testing/README.md).

## Shadow distance conversion

Shadow tweaks stores four camera-depth targets, not normalized Partition values. For each light it reads the native ShadowMinimumAreaSize (A), MinimumFarPlane and MaximumNearPlane. With live camera planes, near′ = min(camera near, MaximumNearPlane), far′ = max(camera far, MinimumFarPlane), and each Partition component is (target − near′) / ((far′ − near′) × A² / 16). End is converted like the other three components and can produce W greater than one. Distances use game units; their relation to visible shadow coverage still depends on the renderer and scene.

The current primary camera is read once per active tick. A per-light conversion cache compares the camera planes, the three native inputs and all four targets. Unchanged inputs reuse the normalized values without float packing or new vectors. Native inputs are still read each tick so projection changes take effect immediately; a changed native Partition is handled by the existing ownership checks. Distances do not write A, MinimumFarPlane or MaximumNearPlane.

Targets must be finite and strictly increasing. Normalized float32 values must also remain positive and strictly increasing; End is not capped at one. An invalid camera or conversion restores only the affected Partition override through the existing restoration queue. Independent culling and bias controls continue. Camera and projection reads stop when distances are disabled; pending restorations keep their readback checks. Light discovery remains shared with prebaked shadow removal, at its existing cadence.

## Packaging

The packager reads the version from `RiseRehydrated.lua`. Production builds require the same version in `modinfo.ini` and a Lua 5.4 `luac` with 4-byte instructions, 64-bit integers and double-precision floats. REFramework's Rise build uses Lua 5.4.3. To select a compiler, pass `--luac`, set `LUAC`, install it under `.local/lua54/`, or put `luac` on PATH.

```powershell
python tools/package_mod.py
python tools/package_mod.py --nexus
```

The first command writes to `dist/`. The Nexus build goes to `dist/NexusMods/` and omits the root README, the changelog and `docs/`. Both packages retain the project and font licenses. Both compile the staged Lua files under their existing names, retaining relative source names and line information. Every compiled file passes a path leak scan and a load-only check before the ZIP is created. Other files are copied byte for byte.

For a version containing `-preview.`, use `python tools/package_mod.py --preview`. Previews contain Lua source and go to `dist/previews/<base version>/` with copied metadata that changes only Name and Version. The source `modinfo.ini` stays intact.

The packager checks the file list, CRC and each archived file against the staged bytes. Tests, tools, development dependencies, local custom LUTs and `archive/` are excluded.

## Optional dump verification

`tools/verify_dump.py` checks selected API contracts against a Rise `il2cpp_dump.json`. Supply your own dump and install `rg` (ripgrep) on PATH:

```powershell
python tools/verify_dump.py path/to/il2cpp_dump.json
```

Selected type metadata is written to `.local/api_contract.json`, which is ignored by Git. Use `--output path/to/file.json` for another destination. This checker covers the signatures declared in the tool; it is not a check of every game type or a native execution test. Original game dumps do not belong in the public repository.

## REFramework references

Consult the [performance and hook guidance](https://refdocs.praydog.com/api/general/best-practices.html), [resource ownership API](https://refdocs.praydog.com/api/types/REResource.html) and [thread-local hook storage](https://refdocs.praydog.com/api/thread.html) when changing native integration. Preserve the existing cached lookups, bounded work, inactive paths and restoration behavior unless evidence supports a change.

Main lights for precalculated-shadow removal are checked once per second through the shared Shadow tweaks inventory. Scene changes and toggles request an immediate check. Newly available lights can keep their original shadow until the next successful check; loading pauses and failed reads can extend that delay. Dynamic Shadows settings are read every 60 rendered frames.

## Settings updates and writes

Startup and preset loads validate the complete settings object. A menu edit validates its own key and the coupled brightness/fog bounds. Unchanged collections retain their identities, including unchanged entries inside an edited rule collection. Environment Profiles invalidate only for exposure/fog inputs, relevant global switches and profile settings. Switching a global control also recompiles rules, because an explicit off rule depends on that global switch.

Settings writes wait for 0.35 seconds without edits. The render callback checks pending work even while the menu is closed; a clean queue does not read the clock. Explicit configuration saves force a write and script reset flushes pending data. A failed write stays pending and retries after one second. An unavailable clock uses bounded frame counts. This groups writes; it does not make JSON writes atomic. Custom preset save/delete actions remain synchronous.

Gathering intensity changes still use a fresh inventory before writing. Component validity alone cannot prove current scene membership, so edits do not reuse an old inventory.

## Legacy saved data

`persistence.lua` imports the four older data filenames at script startup when their current destination is absent. Each caller uses its existing validator, and presets keep string slot keys when written. Existing files take priority, including empty histories stored as JSON null. The old files stay untouched.

The import does no work in render hooks or per-frame callbacks. A read-only `io.open` check confirms existing files; when the wrapper supplies no error code, `fs.glob` checks the exact destination with a case-insensitive pattern. A migrated nonempty file is reloaded to check its values, accepting empty collections that decode as JSON null. Failed imports keep their sanitized values for the session and report the failure through the existing error handling.

See REFramework's [JSON API](https://refdocs.praydog.com/api/json.html) and [file access rules](https://refdocs.praydog.com/api/fs.html). The behavior tests cover migration, precedence, retained originals, empty files, preset holes and failed writes.

Image scene updates, proximity inputs and Buddy output, scenery calculations, buff color submissions, LUT preparation/source restoration and camera calculations pass arguments to reusable protected functions. Their changes and observed parameters remain in invocation-local hook storage. Proximity post-hooks skip storage only when their open-entry count is zero; closed restorations remain in the independent retry queues. Scenery restoration records keep indices of flags originally set to true. Camera pre/post and restoration handlers keep heads, parent links, closed/done flags and blocked values local to their control and invocation. Context selection remains live for each hook; no frame cache or invocation pool is shared. REFramework converts the camera offset's via.vec3 field into an independent Vector3f, which serves as the source snapshot. Targets and axis-restoration vectors remain separate values. Image rollback items reference immutable control specifications and retain their own object, original value and applied value. Observation fields and the changes array may share one table within that invocation; nested updates and pending items remain independent.

Buff argument copies remain pinned in hook storage through the native call. REFramework removes that storage in its native post guard even when the Lua post is nil; an empty Lua post is not required for the pin.

## Managed-object API access

`managed.lua` resolves generic `REManagedObject` entry points once. Callers keep local references and pass the current receiver explicitly. It does not cache scene objects, field values or resource pointers. Hosts without a generic entry point retain the original receiver lookup for that operation.

Use these functions only for managed wrappers compatible with the binding base class. `ValueType` color copies and native `REResource` handles retain their own APIs. Exact scene-type filters compare the live definition against the retained definition; derived-type checks still use `is_a`. The installed binding caches live type-definition wrappers, and the exact comparisons were checked in Rise. Resource identity readback remains fresh on every replacement application.

Prebaked shadow removal consumes the complete main-light inventory from shadow_tweaks once per second. It adds no findComponents pass or second main-list query. Activation, suspension and disabling request a fresh inventory before any resource write. Ownership records track the scene address and retain the main-list entry, list and component; a missing or replaced identity is discarded without writing its resource to the new light. The borrowed component, entry and list use automatic Lua references. Only getter-created SST holders are pinned explicitly. Restoration writes only an empty Resource* binding, with readback, and preserves an externally assigned resource. Failed writes retain ownership for the next discovery retry. Reset attempts restoration from a fresh inventory; a failed reset cannot guarantee restoration before the old script state is unloaded, so errors require retrying before reset or restarting the game.
