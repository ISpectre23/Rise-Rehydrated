# Rise Rehydrated user guide

Visual customization for Monster Hunter Rise through REFramework: scene color grading, sharpening, exposure, bloom, fog, shadows, camera fading and glow. Settings save automatically, and five custom presets can store complete looks.

Changes take effect immediately. Settings save about 0.35 seconds after your last edit, even with the menu closed. Resetting scripts or requesting a REFramework configuration save also saves current settings. If a save fails, the mod shows an error and retries; a game crash can still lose unsaved changes.

See the [changelog](../CHANGELOG.md) for changes since 1.0.0.

## Installation

1. Install [REFramework for Monster Hunter Rise](https://github.com/praydog/REFramework).
2. Close the game and extract the ZIP into the Monster Hunter Rise directory. Keep both the `reframework` and `natives` folder structures.
3. In REFramework, open **LooseFileLoader** and enable **Enable Loose File Loader** to use the supplied Color boost LUTs or your own custom LUTs. Neutral uses a LUT already included in the game.
4. Open **Script Generated UI > Rise Rehydrated**.

Close the game before replacing the mod files with a newer build.

### Updating from 1.1.0 or an earlier preview

Extract the new package over the existing installation and replace the included files. You do not need to delete older helper Lua files inside `reframework/autorun/RiseRehydrated/`: the new entry script does not load them. Keep only one `RiseRehydrated.lua` entry script directly in `autorun`; backup copies with other `.lua` names there can also run.

Keep your saved settings and presets. Older data files are imported when the corresponding current file is absent; existing current files take priority.

## Menu

| Section | Controls |
| --- | --- |
| Presets | Vanilla, Vanilla+, Realistic [WIP] and five custom preset slots. |
| LUT Manager | Global replacement (replacement LUT and slots), Custom LUT library, and Advanced: LUT overrides (a choice for each game LUT, with a catalog). |
| Image | Detail & contrast (sharpening, contrast), Exposure (exposure mode, custom exposure) and SDR output (gamma, brightness). |
| Bloom & Fog | Bloom, fog and distant fog, including colors and distances. |
| Shadows | Shadow-map resolution, filtering variance and adjustable Shadow tweaks. |
| Visibility & Glow | Proximity fading for scenery, hunters, buddies and village characters, status buff glow by character category, and gathering/wildlife glow. |
| Environment Profiles | Exposure and fog rules by map, hunter area and Day/Night, with inheritance and optional transitions. |
| Camera | Field of view and camera distance, with global and per-situation choices. All presets preserve these settings. They save only in your current configuration. |
| Experimental | Tonemapping bypass. |

All sections and LUT catalog groups start folded. Your choice to open or close them is retained during the session. A folded section shows how many of its overrides are on, for example **Shadows (1 on)**; overrides suspended by the master switch, HDR output or the tonemapping bypass are not counted. Descriptions appear when hovering over controls. Important warnings are red and state what needs to be enabled.

The mod title uses a small subset of Reggae One, included in `reframework/fonts/RiseRehydrated/` with its credits and license. The rest of the menu uses REFramework's normal font. If the title font is unavailable, the menu uses the normal font too.

**Enable mod** suspends all overrides when off and retains your saved choices. Presets remain available while the mod is disabled. Unsupported controls are hidden or disabled; error details appear only when an error occurs.

## Presets

- **Vanilla** restores the game's visual effects while keeping your field of view and camera-distance settings.
- **Vanilla+** refines Rise's own look with a more natural image and balanced color grading that preserves the original art direction. Scenery and hunters stay visible near the camera.
- **Realistic [WIP]** is tuned for each map and time of day, with more natural light, deeper atmosphere and a cleaner screen without glowing buffs or gathering points. Nights feel like nights; unlit caves can be much darker and less comfortable for gameplay. Its exposure and fog adapt through included Environment Profiles. Its look is still being tuned.

| Setting | Vanilla+ | Realistic [WIP] |
| --- | --- | --- |
| Disable scenery fade | On | On |
| Disable hunter fade | On | On |
| Apply only to your hunter | Off | Off |
| Disable buddy fade | Off | Off |
| Disable NPC fade | Off | Off |
| Custom sharpening | 0.1 | 0.1 |
| Custom contrast | 1.0 | 1.0 |
| Exposure mode | Automatic | Automatic |
| Custom exposure (EV) | Off | +1.0 |
| Custom SDR gamma | 1.1 | Off |
| Custom SDR brightness | Off | Off |
| LUT replacement | On, Replacement LUT Neutral, ColorCube 0-2 deselected | Same as Vanilla+ |
| LUT overrides | Eleven game LUTs, listed below | Twelve game LUTs, listed below |
| Custom bloom threshold | Off | Off |
| Custom fog density | Off | Off globally; Environment Profiles |
| Custom distant fog | Off | Off globally; Environment Profiles |
| Custom shadow variance | 0.0007 | 0.0007 |
| Custom status buff glow | Off | On, every category at 0.0 |
| Custom gathering glow | Off | On, 0.0 |
| Environment Profiles | Off, no rules | On, 19 rules, 15-second transitions |

Every other global override is off. ColorCube 0-2 keep their vanilla LUTs unless a listed override applies. The Color boost grades require **Enable Loose File Loader** (see Installation).

| Game LUT | Vanilla+ | Realistic [WIP] |
| --- | --- | --- |
| `stage/m01/other/lut/m01_colorcubelinear.tex` | Color boost - Subtle | Color boost - Subtle |
| `stage/m01/other/lut/m01_colorcubelinear1.tex` | Color boost - Subtle | Color boost - Subtle |
| `stage/m03/other/lut/m03_colorcubelinear1.tex` | Color boost - Medium | Color boost - Medium |
| `stage/m05/other/lut/m05_colorcubelinear.tex` | Color boost - Medium | Color boost - Medium |
| `stage/m05/other/lut/m05_colorcubelinear_night.tex` | Color boost - Medium | Color boost - Medium |
| `stage/m22/other/lut/m22_colorcubelinear.tex` | Color boost - Subtle | Color boost - Subtle |
| `stage/m31/other/lut/m31_night_colorcube_01.tex` | No override | Color boost - Strong |
| `stage/m32/other/lut/m32_day_colorcube_00.tex` | Color boost - Strong | Color boost - Strong |
| `stage/m41/other/lut/m41_night_colorcube_01.tex` | Neutral | Neutral |
| `stage/m41/other/lut/m41_night_colorcube_02.tex` | Neutral | Neutral |
| `stage/v01/a00/other/lut/v01a00_colorcubelinear.tex` | Neutral | Neutral |
| `stage/v01/a02/other/lut/v01a02_colorcubelinear.tex` | Neutral | Neutral |

To create a preset, choose a slot under **Custom presets**, enter a name and select **Save custom preset**. Occupied slots offer **Overwrite custom preset**. **Load** applies the saved look; **Clear** removes that slot.

Custom presets store your visual settings, including the master switch, slot selection, every LUT override, the Replacement LUT (including custom LUT file paths), fog colors and distances, shadows, and all glow categories and intensities. Field of view and camera distance are excluded. Presets are independent snapshots. Catalog discovery history is shared across presets; search and display filters only change how the catalog is viewed. Custom LUT files themselves are not embedded in a preset: keep them installed at their saved paths.

## Image and display

**Sharpness** runs from 0, with sharpening removed, to 1, the game's maximum sharpening. **Exposure mode** offers **Automatic**, which retains scene behavior, and **Fixed**, which prevents automatic exposure adaptation. **Custom exposure (EV)** adjusts the scene exposure parameter from −5 to 5.

**Disable Custom exposure on title screen and cutscenes** is on by default. It suspends Custom exposure in those scenes and resumes your chosen value during gameplay. It also applies when Environment Profiles provide the exposure value. Your settings and presets retain their values. Turn it off to apply Custom exposure everywhere. This option leaves Exposure mode and other visual controls unchanged. If cutscene detection is unavailable while this option is on, Custom exposure stays suspended. Turn the option off or update REFramework.

SDR gamma and brightness are available only in SDR and also affect the interface. Their ranges exclude problematic endpoints, and brightness limits retain a safe gap. The previous display values are restored when an override is disabled. In HDR or an unknown display mode these controls are suspended.

**Disable tonemapping** bypasses the entire stage, including sharpening and other image effects. Sharpening, contrast, exposure and LUT replacement are suspended while that bypass is active; SDR display settings remain independent.

## LUT Manager

Enable **LUT replacement** first. It works in SDR and HDR with tonemapping enabled, and it switches on both parts of the LUT Manager. Neutral, Color boost and individual LUT overrides remain active when switching display mode. Only Custom SDR gamma and brightness are restricted to SDR.

Turning **LUT replacement** off locks the replacement, slot, override and filter controls without clearing their values. Re-enabling it restores editing with your choices intact.

### Global replacement

Choose **Neutral**, **Color boost - Subtle**, **Color boost - Medium**, **Color boost - Strong** or a discovered **Custom - ...** grade as the **Replacement LUT**. Included grades appear first; user files always carry the **Custom** prefix. The replacement applies in every scene to the selected slots. **All detected LUT slots** replaces every slot the scene uses; turn it off to tick individual ColorCube 0, 1 and 2 slots. Unticked slots keep their vanilla LUT. Selection follows each slot index as scenes change.

Color boost uses the three supplied LUT files and requires REFramework's **Enable Loose File Loader** setting. The menu shows this requirement in amber because it cannot verify whether it is already met. Red warnings identify detected problems.

If a requested Color boost or custom file is missing, unreadable, incompatible or fails resource validation, the mod uses the game's **Neutral** LUT for that grade. Other available grades and Vanilla choices keep working. This also applies to **Follow global** when its selected slot uses an unavailable replacement. The UI and saved presets retain your requested choices; the LUT Manager shows a red warning while fallback is active, with explanations under **Unavailable LUTs**. After correcting the installation, turn **LUT replacement** off and on to retry, or use **Refresh custom LUTs** for added or removed custom files.

### Custom LUT library

1. In [ReShade LUT Baker](https://github.com/ISpectre23/ReShade-LUT-Baker), choose **Monster Hunter Rise (.tex.28)** as the output format and export your grading.
2. Copy the resulting `.tex.28` file into `natives/STM/rise_rehydrated/custom_lut/` inside Rise's installation. Subfolders are supported, for example `custom_lut/Night/MyGrade.tex.28`.
3. Enable **LUT replacement**. The folder is discovered once on activation; to pick up files added or removed during the session, open **Custom LUT library** and press **Refresh custom LUTs**.
4. Select **Custom - MyGrade**, or **Custom - Night/MyGrade**, as the global replacement or in an individual game LUT's override. Save a custom preset to retain your selections.

Custom LUTs must use the Baker's compatible 32 x 32 x 32 TEX28 export. PNG, CUBE and unrelated game TEX formats are not loaded directly. Requested files are checked before native resource creation; unused files are not read or loaded. No sidecar JSON is required.

Selections use stable relative file paths rather than list positions. Adding another file or changing discovery order cannot redirect a preset to a different LUT. A removed custom LUT stays listed as **[missing]** while selected, with Neutral as fallback; restoring it at the same path makes the saved choice usable again. Renaming or moving a file creates a different choice.

**Restart Rise after overwriting a LUT that has already been loaded.** The refresh button discovers names and retries validation; it does not flush the engine's texture cache. When adding a new grading during a session, use a new filename and refresh the library. Disable the original ReShade color techniques when applying their baked grading natively, to avoid applying it twice.

Custom LUT replacement uses the same scene path as included grades and remains available in SDR and HDR. Discovery, validation and resource creation happen outside scene hooks. At most one new custom LUT is prepared per tick; the new selection starts applying once its requested LUTs are ready. Disabling LUT replacement, the mod, or tonemapping stops custom discovery and reads after any pending restoration.

### Advanced: LUT overrides

Enable **Use LUT overrides** to choose what replaces each of the game's LUTs individually. While **LUT replacement** is active, the catalog remembers the game's LUT file paths as scenes are visited and groups them by map/folder identifiers. Discovery pauses when replacement is off or suspended; previously discovered paths stay saved. Day, Night and other variant labels come from recognizable filenames. It does not change the game clock.

Every game LUT offers the included choices below plus your discovered custom LUTs:

| Choice | Behavior |
| --- | --- |
| Follow global | No override. The LUT is replaced with the Replacement LUT while its slot is selected and stays vanilla while the slot is unticked. The label shows the live result, for example **Follow global (Neutral)** or **Follow global (Vanilla, slot off)**. |
| Vanilla | Keep this original LUT, even when its slot is selected. |
| Neutral | Replace this LUT with Neutral, regardless of slot selection. |
| Color boost - Subtle / Medium / Strong | Replace this LUT with that grade, regardless of slot selection or the Replacement LUT. |
| Custom - ... | Replace this LUT with your chosen custom file, independently of other areas and the global replacement. |

Overrides apply wherever that exact path is used and take priority over Global replacement. For example, one map can use Medium, another Neutral, and another Vanilla even when they share ColorCube 0. Turning off **Use LUT overrides** suspends these choices without deleting them.

**Search LUTs** matches file paths, filenames, map groups and variants. **Show** selects all discovered LUTs, the current scene, or LUTs with overrides. **Slot filter** narrows the list by observed slot. **Clear filters** resets the catalog view. An **[active]** marker identifies LUTs detected in the current scene.

The mod preserves the game's existing LUT blend weights. Color boost changes the replacement grade; it is not a strength slider for retained vanilla LUTs.

## Bloom and fog

Bloom can be disabled or adjusted through its intensity multiplier and threshold. Intensity 0 removes its contribution. Custom values respect scenes where bloom is already disabled.

**Fog** controls density, maximum opacity, start distance and color. Density, start distance and color leave the sky unchanged. Custom fog opacity also affects sky fog. **Distant fog** controls a transition layer through its end distance, transition width and color. Enable **Custom distant fog** if the scene normally has this layer off. Distances use game units and are capped at 10,000. The transition width cannot exceed its end distance.

**Disable bloom** removes the glow around bright areas. **Disable fog** removes all fog, including sky fog and distant fog. Each switch suspends its corresponding custom controls.

## Environment Profiles

This release adds an optional mode for **exposure and fog by map, area and Day/Night**. It starts off in a fresh configuration; Realistic enables it with included rules. The existing Image and Bloom & Fog controls remain your global settings. Each rule can change only the controls you choose. Bloom, LUTs, SDR output and other effects keep their existing settings.

1. Enter gameplay, open **Environment Profiles** and turn on **Enable Environment Profiles**. It checks your location once. **Discover map areas** requests another check when needed. **Current location** shows the detected map, area and Day/Night, and lists each control a rule changes there, with its live value and source rule.
2. The **Rule editor** starts at your detected location; **Edit rule for here** returns it there later. You can also select the **Map**, **Area** and **Time** manually. Choose **All areas** for a whole map and **Any time** for both day and night. The area selector lists detected areas; it does not invent areas from the engine's maximum numbering range.
3. Choose **Inherit**, **Off** or **Custom** for each control. **Inherit** uses a broader rule or your global settings, shown beside it with its source; **Off** suspends that control's override here; **Custom** uses this rule's values. Exposure mode instead offers **Inherit / Automatic / Fixed**. Fog visibility offers **Inherit / Use game fog / Disable fog**. **Use game fog** keeps fog on for this rule, even when **Disable fog** is on elsewhere. Density, distance and color follow their own settings.
4. Changes save automatically. **Copy global** creates a complete snapshot of the global exposure and fog controls, including off overrides. **Clear rule** removes the rule being edited. **Saved rules** lists every rule by map with a summary of what it changes; rules that apply to your current location are highlighted. Untick a rule to turn it off without deleting it, **Edit** opens it in the editor and **Delete** removes it from current settings. Saved custom presets keep their own copies. While **Enable Environment Profiles** is off, every rule control is locked.
5. Save a custom preset to keep all rules, the mode switch and transition duration along with the rest of your look. Realistic enables this mode and replaces the active rules with its included set. Vanilla and Vanilla+ turn it off and clear the active rules. Your saved custom presets keep their own copies.

Priority resolves separately for each control:

| Priority | Rule |
| --- | --- |
| 1 | This area + Day or Night |
| 2 | This area + Any time |
| 3 | This map + Day or Night |
| 4 | This map + Any time |
| 5 | Global settings |

For example, set a map's fog density at **All areas / Any time**, give its night exposure a separate rule, and change only EV in one numbered area. That area will retain the fog and other settings from its less specific rules.

Map labels use Rise's engine identities, matching the `m...` / `v...` convention in the LUT catalog. Quest and village maps are separate; non-contiguous enum values and special map variants remain distinct. The two villages are **Village v01** and **Village v02**. Their rules stay separate even if they share an area number or internal map index. Areas follow the local hunter, including when using a free camera. An area can contain caves and outdoor scenery together, so this mode cannot isolate every cave or camera position automatically.

**Discover map areas** refreshes the current map's area list. Village discovery checks the game's regular area membership; quest discovery reads area sensors under that map's root folder. The list also remembers areas you visit while profiles are detecting your location, using those existing reads. No area searches run continuously. The history is saved in `reframework/data/RiseRehydrated/areas.json`, separately from your settings and presets. An unvisited map offers **All areas** until areas are detected. Areas not loaded in a quest's current scene may only appear after a visit; the list is not guaranteed to include every unloaded area. Older saved rules remain accessible even if their area has not yet been detected.

The LUT catalog records texture paths, not a complete list of gameplay areas. LUTs can be shared across areas or stored under a map's common directory. Environment Profiles therefore keeps its own verified area history and works with LUT replacement off.

Day is **06:00–17:59** and Night is **18:00–05:59**, using Rise's validated stage clock. When no valid clock exists, only **Any time** rules apply. During map or village transfers, or outside Village/Quest gameplay, contextual rules suspend and global settings apply. Custom EV retains its title-screen suspension. Special scenes may use lighting that does not follow their clock.

**Transition** (duration), from 0 to 30 seconds with a 15-second default, fades exposure and fog smoothly when changing area or time of day within a map. Switches, map loads, preset changes and your own edits apply instantly. 0 turns blending off. Fog distances remain capped at 10,000 and transition width stays at or below the end distance.

Location queries run at most five times per second during normal use, using cached metadata and no new hooks or scene scans. Editing rules reuses the cached location. With the mode or mod off, or no supported contextual control that could change an active effect, no periodic location or clock reads run. Explicit location requests run outside the UI and scene hooks. Global settings are never overwritten by contextual values, and fog retains the existing baseline and restoration logic.

See the [environment profile checks](testing/environment.md) for map and area detection, day/night rules and visual transition checks.

## Shadows

**Custom shadow resolution** includes all six game presets: 384, 512, 768, 1024, 2048 and 4096. The mod also supports 3072 and 3584 as intermediate sizes between 2048 and 4096. Higher resolutions use more GPU memory and can reduce performance. The override always pauses in the title screen and cutscenes, using the game's resolution there and resuming your selection during gameplay. Sizes above 2048 resume after two seconds of stable gameplay and game resolution. This avoids an immediate rebuild during the camera handoff. If the game changes resolution while a size above 2048 is active, the override also waits for that value to settle before reapplying. Other resolutions resume immediately. This works independently of Custom exposure and its protection checkbox. If playback detection fails, the override stays suspended until detection recovers.

**Custom shadow variance** adjusts filtering from 0.0001 to 0.0015. Lower values reduce the shadow pattern and sharpen edges, but can expose pixelation. **Enable Dynamic Shadows in the game's graphics settings** for cleaner results. The indicator reads that game option, which remains under your control. A red warning remains visible with the Shadows section folded if variance, Shadow tweaks or prebaked shadow removal is active while Dynamic Shadows is off.

**Disable prebaked scenery shadows** starts off and works independently of Shadow tweaks, variance and resolution. It removes precalculated shadow resources from detected main stage lights. These resources can expose blocky scenery shadows when variance is lowered. Enable **Dynamic Shadows** in the game's graphics settings; removal is suspended when that option is off or cannot be read. The mod restores its captured resource when removal is disabled, but preserves a newer resource supplied by the game.

This affects only precalculated resources on main stage lights. Some distant shadows can disappear or pop in as you move, because dynamic shadows do not cover every distance. Coverage and GPU cost can vary by map. Check distant scenery after enabling it. The ordinary look presets leave it off, SD Shadows and HD Shadows enable it, and Custom presets save it.

**Shadow tweaks** starts off. It applies only the checked parameters to detected main stage lights. Shadow distances, culling and depth bias start checked; shadow bias and slope bias start unchecked. It redistributes shadow detail between four cascades (detail bands), without adding shadow pixels or cascades. Coverage and performance depend on the scene. Open **Advanced** to enable, disable or edit each parameter independently.

| Parameter | Default value | Input range | Checked by default |
| --- | --- | --- | --- |
| Shadow distances, Near / Mid / Far / End | 8 / 24 / 64 / 120 | Drag: 0 to 100000; direct entry accepts finite values | Yes, one switch for all four distances |
| Culling scaler, X / Y / Z / W | 1.0 / 1.0 / 2.0 / 4.0 | 0 to 32 per component | Yes, one switch for all components |
| Shadow depth bias | 0.01 | -10 to 10 | Yes |
| Shadow bias | 0.0 | -10 to 10 | No |
| Shadow slope bias | 0.0 | -100 to 100 | No |

**Near / Mid / Far / End** set camera-depth boundaries from the closest cascade to the last. These are distances in the game's coordinate system, not guaranteed shadow draw distances. The mod converts them for each light using its native projection and the current camera planes. All four distances must be finite and strictly increasing. A boundary must also stay beyond that light's effective near plane. If conversion fails, that light's distance override is restored and a warning explains why. Values are never silently sorted or shortened. Other checked parameters keep working.

Each parameter has its own **Custom** checkbox. Unticking it restores only that property and retains the edited value. Distances and culling each use one switch and one compact four-component field. Every parameter requires the Shadow tweaks master to be on. Turning the master off restores its owned properties and keeps all individual choices. Restoration preserves newer changes from the game or other mods. When every parameter is unchecked, light discovery and parameter reads stop after restoration.

Ctrl-click to enter a value directly. Scalar sliders and culling use the limits above when edited or loaded. Finite distance entries are retained as entered, including an invalid order, so the warning can identify a bad conversion. These are editing limits, not a guarantee that every value produces useful shadows. Opening the menu does not round saved values. Restoration always uses the captured game value.

Culling's X / Y / Z / W fields correspond to four shadow cascades, from nearest to farthest. The 1 / 1 / 2 / 4 default keeps the game's usual small-shadow detail in the two nearest bands and thins out tiny shadows in the far bands, where they are hard to see. The game itself uses higher values in some scenes, such as 1 / 1 / 8 / 16 in Elgado, where the default keeps more distant detail than vanilla. This changes object culling, not shadow-map resolution or projection coverage.

**Shadow presets**, between the look presets and Custom presets, apply over your current look:

- **SD Shadows** enables Shadow tweaks and its three base checkboxes with the defaults above, enables prebaked shadow removal and variance at 0.0006, and disables Custom shadow resolution so the game controls resolution. The saved resolution number is kept for manual use later.
- **HD Shadows** enables the same three base checkboxes and Shadow tweaks defaults, enables prebaked shadow removal, variance at 0.00035 and Custom shadow resolution at 3584. It can use more GPU time and memory.

These buttons preserve all other settings, including optional shadow bias overrides. The ordinary Vanilla, Vanilla+ and Realistic presets retain their existing shadow settings and keep Shadow tweaks off. Custom presets save the complete shadow configuration with the rest of your look. Local and baked-only shadows may not respond to Shadow tweaks.

## Visibility and glow

**Proximity fade** has four controls, all limited to camera proximity:

- **Disable scenery fade** keeps scenery visible near the camera and starts on.
- **Disable hunter fade** covers your hunter, other hunters and quest followers.
  - **Apply only to your hunter** limits Hunter to your own character. It appears while Hunter is on. Turning Hunter off retains this choice without applying it or querying the character owner.
- **Disable buddy fade** covers Palicos and Palamutes.
- **Disable NPC fade** covers village non-player characters.

Hunter, Buddy, NPC and the self-only suboption start off. With Hunter enabled and self-only off, owner classification is skipped. With self-only on, the hook checks whether the hunter is yours. The controls also work in photo mode. The game can still hide characters during actions and events, and village characters at a distance.

All choices save in current settings and custom presets. Vanilla+ and Realistic [WIP] enable Hunter with self-only off, keeping all hunters and quest followers visible near the camera; Buddy and NPC stay off. Vanilla turns every fade override off. Shadow presets retain your choices. Availability and error messages use the internal route names **Hunter**, **Buddy** and **Village NPC**.

Removing fading does not prevent the camera from entering or clipping a model. Compare each character control on its own before combining it with a short camera distance. The character controls need in-game validation, especially followers, mounted Palamutes and event transitions.

**Custom status buff glow** controls attack/defense buff glow separately for your hunter, other hunters, followers, Palicos and Palamutes. Select a category and adjust its intensity: 0 removes its buff glow. Unchecked categories remain unchanged. Buff contributions on weapons can also be removed, while weapon mechanics such as Demon Mode, hammer charges and Wyvern's Fire retain their effects. Let the game run to refresh colors.

**Custom gathering glow** adjusts gathering points and wildlife using the same highlight control. Intensity 0 removes the glow. Guide particles remain visible. Wildlife using other highlight systems is unaffected.

## Camera controls

Open **Camera** and enable **Custom field of view**, **Custom camera distance**, or both. Each has an optional global control and an independent choice for every supported situation. Both features and both global switches start off; situation selectors start at **Global**, which uses vanilla while its global switch is off.

| Mode | Behavior |
| --- | --- |
| Global | Follow the global value for this control. With that global switch off, use the game's value. |
| Vanilla | Always use the game's value here, even with the global switch on. |
| Custom | Use this situation's own slider, taking priority over the global value. |

Each camera control keeps its global settings visible and groups its per-situation choices in **Situation overrides**, folded by default. Opening or closing that group does not change which overrides apply. Situation rows use the same layout as the Environment Profiles rule editor: the situation name, a mode selector and the inherited value beside it when space allows. Custom sliders sit below their selector. Narrow windows stack the fields.

The global value is inherited when the camera updates; it does not overwrite the stored custom values. A Custom selection remains independent even when its number happens to match the global value. FOV and distance resolve separately, so you can combine global FOV with vanilla distance or any other pair.

**Global field of view** and the custom FOV sliders set the **base vertical angle**, from 20 to 120 degrees. These are not horizontal FOV values. The game's own zoom effects still apply, so the final angle can differ from your selected base.

**Global camera distance** and custom distance sliders multiply the **base depth**, from **0.25x to 3.00x**. **1.00x** keeps the distance calculated by the game, including your normal camera setting. Lower values move closer and higher values move farther away. This is a multiplier, not the number used by the game's distance slider. Height follows the native distance curve for the current camera action and its normal or Palamute calibration. The mod adds only the difference in that curve; it does not scale the character/action height or shoulder offset. The curve can extend beyond the game's normal distance-option range. Actions that skip the native height adjustment continue to skip it. Motion offsets retain their normal inputs. The engine still handles camera smoothing and collision, so an obstruction can prevent the camera from reaching your requested distance.

| Group | Independent situations |
| --- | --- |
| On foot | Weapon sheathed, Weapon drawn, Aiming. |
| Palamute | Riding, sprint, drift, climbing. |
| Other gameplay | Wyvern riding, traversal skills, special weapon moves, bowgun snipe mode, crouching, fishing, siege weapons. |

**Weapon sheathed** and **Weapon drawn** follow the hunter's weapon state; they do not detect whether a monster is in combat. Special situations use the game's camera actions. Unrecognized actions retain the original FOV and distance, including when a global control is on. **Current camera situation**, at the top of each open **Situation overrides** group, names the recognized situation while that control's camera calculation runs.

Each adjustment runs during the current gameplay player camera's native calculation and restores its temporary input before returning. Title screens, cutscenes and other camera types, including photo and character previews, are excluded. Scripted fixed FOV remains unchanged. No shared camera resources, screen-space UI settings or saved game camera options are edited.

Only current settings save the camera controls, including both global controls, every situation mode and inactive custom values. Every preset preserves your current field of view and camera distance, including custom presets saved by an older version. Camera values are excluded when saving or reading custom presets. The earlier FOV checkbox choices load as Custom when checked, or Global when unchecked, with their numbers retained. Turning a feature or the mod off returns to the game's behavior on its next normal camera update. An inactive feature performs no runtime SDK reads after pending restoration, including when every situation is Vanilla. Native calibration is used only for the matching camera, scene and action. Until a matching conversion is observed, distance changes depth only. A reported calibration API error also leaves depth and the independent field of view control usable.

Extreme angles and distances still need in-game checking for clipping, reticles, world markers and camera transitions. If an animated zoom produces an invalid projection angle, that situation returns to vanilla until its value or source changes, or its override is turned off. The menu shows the error details.

## Settings, restoration and uninstall

All saved data is stored in `reframework/data/RiseRehydrated/`. REFramework creates the folder when the mod first saves a file. `settings.json` stores current settings and environment rules; `presets.json` stores custom presets; `lut_catalog.json` remembers up to 512 distinct LUT file paths; `areas.json` remembers detected areas by map.

At script startup, the mod automatically imports the older filenames below when the corresponding file in `reframework/data/RiseRehydrated/` is absent. It validates the imported values and saves them to the new path. The original files stay untouched. Each file imports independently; existing current files take priority and are never merged with old data by the import.

| Previous filename in `reframework/data/` | New filename in `reframework/data/RiseRehydrated/` |
| --- | --- |
| `RiseRehydrated.json` | `settings.json` |
| `RiseRehydrated_Presets.json` | `presets.json` |
| `RiseRehydrated_LUTCatalog.json` | `lut_catalog.json` |
| `RiseRehydrated_Areas.json` | `areas.json` |

If neither a current file nor usable older data is available, settings and presets start from defaults. LUT and area histories rebuild as they are detected. If an import cannot be saved, its values remain active for the session and the REFramework log explains the failure. The original file remains available for recovery.

To temporarily restore the game's visuals and camera behavior, turn off **Enable mod** and let normal game updates resume briefly. Choosing **Vanilla** resets the look while preserving your camera settings. The mod preserves newer values written by the game or other mods when restoring its overrides. Disable other mods that control the same settings when troubleshooting a conflict. If a red error appears, expand **Error details** and check the REFramework log.

To uninstall, close the game and remove `RiseRehydrated.lua` and the `RiseRehydrated` module folder from `reframework/autorun/`, plus `natives/STM/rise_rehydrated/` and `reframework/fonts/RiseRehydrated/`. The saved data folder, `reframework/data/RiseRehydrated/`, can be removed separately.

## Credits

Built with [REFramework](https://github.com/praydog/REFramework) and its official [Lua and ImGui documentation](https://refdocs.praydog.com/api/imgui.html). The optional Lower camera curve uses the curve values from UberGrainy's [Closer Minimum Camera Distance](https://www.nexusmods.com/monsterhunterrise/mods/254) (Lower version).
