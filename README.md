# Rise Rehydrated — 1.1.0

Visual customization for Monster Hunter Rise through REFramework: scene color grading, sharpening, exposure, bloom, fog, shadows, camera fading and glow. Settings save automatically, and five custom presets can store complete looks.

See the [changelog](CHANGELOG.md) for changes since 1.0.0.

## Installation

1. Install [REFramework for Monster Hunter Rise](https://github.com/praydog/REFramework).
2. Close the game and extract the ZIP into the Monster Hunter Rise directory. Keep both the `reframework` and `natives` folder structures.
3. In REFramework, open **LooseFileLoader** and enable **Enable Loose File Loader** to use the supplied Color boost LUTs. Neutral uses a LUT already included in the game.
4. Open **Script Generated UI > Rise Rehydrated**.

Close the game before replacing the mod files with a newer build.

## Menu

| Section | Controls |
| --- | --- |
| Presets | Vanilla, Vanilla+, Realistic [WIP] and five custom preset slots. |
| Image | Detail & contrast (sharpening, contrast), Exposure (exposure mode, custom exposure) and SDR output (gamma, brightness). |
| LUT Manager | Global replacement (replacement LUT and slots) and Advanced: LUT overrides (a choice for each game LUT, with a catalog). |
| Bloom & Fog | Bloom, fog and distant fog, including colors and distances. |
| Shadows | Shadow-map resolution and filtering variance. |
| Visibility & Glow | Scenery camera fading, status buff glow by character category, and gathering/wildlife glow. |
| Advanced | Experimental tonemapping bypass. |

All sections and LUT catalog groups start folded. Your choice to open or close them is retained during the session. A folded section shows how many of its overrides are on, for example **Shadows (1 on)**; overrides suspended by the master switch, HDR output or the tonemapping bypass are not counted. Descriptions appear when hovering over controls. Important warnings are red and state what needs to be enabled.

**Enable mod** suspends all overrides when off and retains your saved choices. Presets remain available while the mod is disabled. Unsupported controls are hidden or disabled; error details appear only when an error occurs.

## Presets

- **Vanilla** turns all overrides off and restores the game's appearance.
- **Vanilla+** refines Rise's own look, with a more natural image, scenery that stays visible near the camera and a more balanced color grade that preserves the original art direction.
- **Realistic [WIP]** aims for natural light, deeper atmosphere and a cleaner screen without glowing buffs or gathering points. Nights feel like nights; unlit caves can be much darker and less comfortable for gameplay. Its look is still being tuned.

| Setting | Vanilla+ | Realistic [WIP] |
| --- | --- | --- |
| Disable scenery camera fade | On | On |
| Custom sharpening | 0.1 | 0.1 |
| Custom contrast | 1.0 | 1.0 |
| Exposure mode | Automatic | Automatic |
| Custom exposure (EV) | Off | +1.0 |
| Custom SDR gamma | 1.1 | Off |
| Custom SDR brightness | Off | Off |
| LUT replacement | On, Replacement LUT Neutral, ColorCube 0-2 deselected | Same as Vanilla+ |
| LUT overrides | Ten game LUTs, listed below | Same as Vanilla+ |
| Custom bloom threshold | Off | 1.5 |
| Custom fog density | Off | 1.2 |
| Custom distant fog | Off | End 1000.0, width 1000.0 |
| Custom shadow variance | 0.0007 | 0.0007 |
| Custom status buff glow | Off | On, every category at 0.0 |
| Custom gathering glow | Off | On, 0.0 |

Every other override is off. ColorCube 0-2 keep their vanilla LUTs unless a listed override applies. Additional LUT slots keep their normal selection behavior; if a scene uses one, it follows the Replacement LUT unless deselected or overridden. The Color boost grades require **Enable Loose File Loader** (see Installation).

| Game LUT | Override |
| --- | --- |
| `stage/m01/other/lut/m01_colorcubelinear.tex` | Neutral |
| `stage/m01/other/lut/m01_colorcubelinear1.tex` | Neutral |
| `stage/m03/other/lut/m03_colorcubelinear1.tex` | Color boost - Medium |
| `stage/m05/other/lut/m05_colorcubelinear_night.tex` | Color boost - Medium |
| `stage/m22/other/lut/m22_colorcubelinear.tex` | Color boost - Subtle |
| `stage/m32/other/lut/m32_day_colorcube_00.tex` | Color boost - Strong |
| `stage/m41/other/lut/m41_night_colorcube_01.tex` | Neutral |
| `stage/m41/other/lut/m41_night_colorcube_02.tex` | Neutral |
| `stage/v01/a00/other/lut/v01a00_colorcubelinear.tex` | Neutral |
| `stage/v01/a02/other/lut/v01a02_colorcubelinear.tex` | Neutral |

To create a preset, choose a slot under **Custom presets**, enter a name and select **Save custom preset**. Occupied slots offer **Overwrite custom preset**. **Load** applies the saved look; **Clear** removes that slot.

Each preset stores all mod settings, including the master switch, slot selection, every LUT override, the Replacement LUT, fog colors and distances, shadows, and all glow categories and intensities. Presets are independent snapshots. Catalog discovery history is shared across presets; search and display filters only change how the catalog is viewed.

## Image and display

**Sharpness** runs from 0, with sharpening removed, to 1, the game's maximum sharpening. **Exposure mode** offers **Automatic**, which retains scene behavior, and **Fixed**, which prevents automatic exposure adaptation. **Custom exposure (EV)** adjusts the scene exposure parameter from −5 to 5. It is automatically suspended during the title-screen flow and resumes when you enter the game. Your saved EV and presets retain their values. Until Rise's game state can be read, Custom exposure leaves the game's EV intact.

SDR gamma and brightness are available only in SDR and also affect the interface. Their ranges exclude problematic endpoints, and brightness limits retain a safe gap. The previous display values are restored when an override is disabled. In HDR or an unknown display mode these controls are suspended.

**EXPERIMENTAL: disable tonemapping** bypasses the entire stage, including sharpening and other image effects. Sharpening, contrast, exposure and LUT replacement are suspended while that bypass is active; SDR display settings remain independent.

## LUT Manager

Enable **LUT replacement** first. It works in SDR and HDR with tonemapping enabled, and it switches on both parts of the LUT Manager. Neutral, Color boost and individual LUT overrides remain active when switching display mode. Only Custom SDR gamma and brightness are restricted to SDR.

Turning **LUT replacement** off locks the replacement, slot, override and filter controls without clearing their values. Re-enabling it restores editing with your choices intact.

### Global replacement

Choose **Neutral**, **Color boost - Subtle**, **Color boost - Medium** or **Color boost - Strong** as the **Replacement LUT**. It applies in every scene to the selected slots. **All detected LUT slots** replaces every slot the scene uses; turn it off to tick individual ColorCube and additional slots. Unticked slots keep their vanilla LUT. Selection follows each slot index as scenes change.

Color boost uses the three supplied LUT files and requires REFramework's **Enable Loose File Loader** setting. The menu shows this requirement in amber because it cannot verify whether it is already met. Red warnings identify detected problems.

If a requested Color boost file is missing, unreadable or fails resource validation, the mod uses the game's **Neutral** LUT for that grade. Other available grades and Vanilla choices keep working. This also applies to **Follow global** when its selected slot uses a Color boost. The UI and saved presets retain your requested choices; the LUT Manager shows a red warning while fallback is active. After correcting the installation, turn **LUT replacement** off and on to retry, or restart the game.

### Advanced: LUT overrides

Enable **Use LUT overrides** to choose what replaces each of the game's LUTs individually. While **LUT replacement** is active, the catalog remembers the game's LUT file paths as scenes are visited and groups them by map/folder identifiers. Discovery pauses when replacement is off or suspended; previously discovered paths stay saved. Day, Night and other variant labels come from recognizable filenames. It does not change the game clock.

Every game LUT offers six choices:

| Choice | Behavior |
| --- | --- |
| Follow global | No override. The LUT is replaced with the Replacement LUT while its slot is selected and stays vanilla while the slot is unticked. The label shows the live result, for example **Follow global (Neutral)** or **Follow global (Vanilla, slot off)**. |
| Vanilla | Keep this original LUT, even when its slot is selected. |
| Neutral | Replace this LUT with Neutral, regardless of slot selection. |
| Color boost - Subtle / Medium / Strong | Replace this LUT with that grade, regardless of slot selection or the Replacement LUT. |

Overrides apply wherever that exact path is used and take priority over Global replacement. For example, one map can use Medium, another Neutral, and another Vanilla even when they share ColorCube 0. Turning off **Use LUT overrides** suspends these choices without deleting them.

**Search LUTs** matches file paths, filenames, map groups and variants. **Show** selects all discovered LUTs, the current scene, or LUTs with overrides. **Slot filter** narrows the list by observed slot. **Clear filters** resets the catalog view. An **[active]** marker identifies LUTs detected in the current scene.

The mod preserves the game's existing LUT blend weights. Color boost changes the replacement grade; it is not a strength slider for retained vanilla LUTs.

## Bloom and fog

Bloom can be disabled or adjusted through its intensity multiplier and threshold. Intensity 1 preserves the scene's intensity; 0 removes its contribution. Custom values respect scenes where bloom is already disabled.

**Fog** controls density, maximum opacity, start distance and color of base and masked fog. **Distant fog** controls a transition layer through its end distance, transition width and color. Enable **Custom distant fog** if the scene normally has this layer off. Distances use game units and are capped at 10,000. The transition width cannot exceed its end distance. Sky scattering retains its original color.

**Disable bloom** and **Disable fog** suspend the corresponding custom controls.

## Shadows

**Custom shadow resolution** selects 384, 512, 768, 1024, 2048 or 4096. Higher resolutions use more GPU memory and can reduce performance.

**Custom shadow variance** adjusts filtering from 0.0001 to 0.0015. Lower values reduce the shadow pattern and sharpen edges, but can expose pixelation. **Enable Dynamic Shadows in the game's graphics settings** for cleaner results. The indicator reads that game option, which remains under your control. If variance is active while Dynamic Shadows is off, its red warning remains visible even with the Shadows section folded.

Resolution and variance are independent. Disabling an override restores the scene's previous value.

## Visibility and glow

**Disable scenery camera fade** keeps scenery visible near the camera and is enabled by default. It does not change character camera fading.

**Custom status buff glow** controls attack/defence buff glow separately for your hunter, other hunters, followers, Felyne/Palico and Canine/Palamute. Select a category and adjust its intensity: 0 removes its buff glow; 1 retains vanilla intensity. Unchecked categories remain unchanged. Buff contributions on weapons can also be removed, while weapon mechanics such as Demon Mode, hammer charges and WyvernFire retain their effects. Let the game run to refresh colors.

**Custom gathering glow** adjusts gathering points and wildlife using the same highlight control. Intensity 0 removes the glow; 1 keeps its original intensity. Guide particles remain visible. Wildlife using other highlight systems is unaffected.

## Settings, restoration and uninstall

Settings are stored in `reframework/data/RiseRehydrated.json`, custom presets in `RiseRehydrated_Presets.json`, and discovered LUT history in `RiseRehydrated_LUTCatalog.json`. The history remembers up to 512 distinct LUT file paths.

To restore the game, choose **Vanilla** and let normal game updates resume briefly. The mod preserves newer values written by the game or other mods when restoring its overrides. Disable other mods that control the same settings when troubleshooting a conflict. If a red error appears, expand **Error details** and check the REFramework log.

To uninstall, close the game and remove `RiseRehydrated.lua` and the `RiseRehydrated` module folder from `reframework/autorun/`, plus `natives/STM/rise_rehydrated/`. Saved settings, presets and catalog files can be removed separately.

## Credits

Built with [REFramework](https://github.com/praydog/REFramework) and its official [Lua and ImGui documentation](https://refdocs.praydog.com/api/imgui.html).
