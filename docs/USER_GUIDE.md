# Rise Rehydrated user guide

Everything the menu can do, explained in plain words. In game, hovering over a control shows a short version of the same thing. The [changelog](../CHANGELOG.md) lists what changed in each release, and the [README](../README.md) covers installation.

## The basics

Open **REFramework > Script Generated UI > Rise Rehydrated**.

Changes apply immediately and save on their own a moment later, even with the menu closed. If a save fails, the mod tells you and keeps trying. A game crash right after a change can still lose it.

Every section starts folded. A folded section tells you how many of its options are on, for example **Shadows (1 on)**. Red warnings mean something needs your attention and tell you what to turn on. Amber notes are reminders about things the mod can't check by itself.

**Enable mod** is the master switch. Turn it off and every override is suspended, with all your choices kept for later. Presets still work while it's off. If your game or REFramework version doesn't support a control, it's hidden or greyed out. Error details only show up when something actually goes wrong.

| Section | What's inside |
| --- | --- |
| Presets | Vanilla, Vanilla+, Realistic [WIP], Shadow presets, five custom preset slots and Share presets. |
| LUT Manager | Global replacement, Custom LUT library and LUT overrides for each game LUT. |
| Image | Sharpening, contrast, exposure, and gamma and brightness for SDR. |
| Bloom & Fog | Bloom, fog and distant fog, including colors and distances. |
| Shadows | Shadow resolution, filtering, prebaked shadow removal and Shadow tweaks. |
| Visibility & Glow | Proximity fade, status buff glow, gathering glow and character fill light. |
| Environment Profiles | Exposure and fog for each map, area and time of day. |
| Camera | Field of view and camera distance, globally or for specific situations. |
| Experimental | Tonemapping bypass. |

## Presets

The look presets replace your visual settings, so save your current look to a custom slot first if you want to keep it. No preset ever touches your camera settings.

- **Vanilla** is the game's original look. Every visual override goes off and only your camera settings stay. Useful for comparisons, or if you suddenly develop nostalgia for stock Rise.
- **Vanilla+** keeps Rise's art direction mostly intact and cleans up some of its nonsense: more balanced grading by area, less sharpening, subtle SDR tuning, cleaner shadow filtering, and scenery and hunters that stay visible near the camera. If you already like how Rise looks, start here.
- **Realistic [WIP]** is the full Rehydrated treatment: grading, exposure and fog tuned for each map and time of day, cleaner shadow filtering, and no buff glow, gathering glow or character fill light. Nights feel like nights, and caves with little real light get much darker than vanilla, so it may not suit everyone's gameplay. Its exposure and fog come from included Environment Profiles. It's still being tuned, so its look may keep changing.

| Setting | Vanilla+ | Realistic [WIP] |
| --- | --- | --- |
| Disable scenery fade | On | On |
| Include situational fades | On | On |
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
| LUT replacement | On: Replacement LUT Neutral, no slots ticked | Same as Vanilla+ |
| LUT overrides | Eleven game LUTs, listed below | Twelve game LUTs, listed below |
| Custom bloom threshold | Off | Off |
| Custom fog density | Off | Off globally, set by Environment Profiles |
| Custom distant fog | Off | Off globally, set by Environment Profiles |
| Custom shadow variance | 0.0007 | 0.0007 |
| Custom status buff glow | Off | On, every category at 0.00x |
| Custom gathering glow | Off | On, 0.00x |
| Custom character fill light | Off | On, 0.00x |
| Environment Profiles | Off, no rules | On, 19 rules, 15-second transitions |

Everything else is off. ColorCube 0-2 keep the game's LUTs unless one of these overrides applies. The Color boost grades need **Enable Loose File Loader** (see the README).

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

### Shadow presets

**SD Shadows** and **HD Shadows** give you sharper shadows in one click, on top of whatever look you're using. They only change shadow settings.

- **SD Shadows** turns on Shadow tweaks with its default values, removes prebaked scenery shadows, sets variance to 0.0006 and lets the game decide the shadow resolution. Your saved resolution number is kept for later.
- **HD Shadows** does the same with variance at 0.00035 and the shadow resolution at 3584, for the sharpest result at a higher GPU cost.

### Custom presets

Pick a slot under **Custom presets**, type a name and press **Save custom preset**. A slot that's already in use offers **Overwrite custom preset** instead. **Load** applies the look in that slot and **Clear** empties it.

A custom preset stores your whole look: the master switch, every LUT choice (including the paths of your custom LUTs), image, bloom, fog, shadows, Environment Profiles, fades and glow. Camera settings are never part of a preset. Your custom LUT files aren't stored inside the preset, so keep them where they are. The LUT catalog and the list of discovered areas are shared by all presets.

### Share presets

**Share presets**, folded below the custom slots, lets you pass one look to someone else without replacing their other presets. Preset files go in `reframework\data\RiseRehydrated\shared_presets\`, one preset per file.

- **Export preset** saves the slot you picked as `<preset name>.json` in that folder. Exporting another preset with the same name replaces its file. Camera settings never go into the file.
- To import, put the file in that folder, pick it under **Preset file** and press **Import to slot N**, where N is the slot you picked. If the slot already holds a look, the button says **Overwrite slot N** and replaces it without asking, just like saving over a slot. Only that slot changes. Importing doesn't apply the look: press **Load** when you want it.
- **Refresh preset files** picks up files you add or remove while the game is running. The folder is also read the first time you open Share presets and after every export.
- Files that aren't Rise Rehydrated presets, can't be read or come from a newer version of the mod show up under **Invalid preset files**, with the reason.

A preset file stores the paths of its custom LUTs, not the LUTs themselves, so share the `.tex.28` files along with it. To share a look as a mod, put the preset file in your ZIP under `reframework\data\RiseRehydrated\shared_presets\` and your LUTs under `natives\STM\rise_rehydrated\custom_lut\`, ideally in a subfolder with your name so they don't clash with anyone else's.

If the preset file you picked uses a custom LUT you don't have, a red warning below it lists the exact path it expects. You can import it anyway: Neutral takes that LUT's place. Add the file at that path and press **Refresh custom LUTs** in **Custom LUT library**, and the preset picks it up without importing it again. The warning appears once LUT replacement has read your custom LUT folder, which happens when you turn it on.

## Image

- **Custom sharpening** sets **Sharpness** from 0, no sharpening at all, to 1, the game's maximum.
- **Custom contrast** adjusts the contrast of the rendered scene.
- **Exposure mode**: **Automatic** keeps the game's eye adaptation, **Fixed** stops it.
- **Custom exposure (EV)** shifts the scene's exposure from -5 to +5. Scene lighting and automatic adaptation still affect the result.
- **Disable Custom exposure on title screen and cutscenes** is on by default. It pauses custom exposure there, including exposure set by Environment Profiles, and brings it back when gameplay resumes. Turn it off to use your exposure everywhere. If the mod can't detect cutscenes with your REFramework version, custom exposure stays paused until you turn this option off or update REFramework.

**SDR output** has **Custom SDR gamma** and **Custom SDR brightness** (minimum and maximum brightness). They only work in SDR, and they also change the game's interface. Their ranges leave out the extremes that break the image, and minimum brightness always stays below maximum. While the game outputs HDR, or before the display mode is known, they pause on their own. Turning one off gives the game its original value back.

**Experimental > Disable tonemapping** skips the game's whole tonemapping stage, including sharpening and the other effects inside it. Sharpening, contrast, exposure and LUT replacement pause while it's on. SDR gamma and brightness keep working.

## LUT Manager

LUTs are what give each area of Rise its color grading. The LUT Manager lets you replace them.

Turn on **LUT replacement** first. It works in SDR and HDR, as long as tonemapping is on. Turning it off locks the LUT controls but keeps all your choices.

**Neutral** uses a neutral LUT that already ships with the game, so it strips the game's color grading without adding a look of its own, and it works without Loose File Loader. The three **Color boost** grades (Subtle, Medium and Strong) come with the mod. They and your custom LUTs need **Enable Loose File Loader**. The menu shows that requirement in amber because it can't check whether it's on.

### Global replacement

Choose the **Replacement LUT**: Neutral, one of the Color boost grades or one of your **Custom - ...** files. It applies in every scene, to the slots you select. **All detected LUT slots** replaces every slot the scene uses; turn it off to tick ColorCube 0, 1 and 2 one by one. Unticked slots keep the game's LUT.

If a Color boost or custom file is missing, unreadable or incompatible, the mod uses Neutral in its place and keeps everything else working. A red warning appears and **Unavailable LUTs** explains what went wrong. Your choices stay saved. Once you've fixed the file, turn **LUT replacement** off and on again, or press **Refresh custom LUTs** for custom files.

### Custom LUTs

New to custom LUTs? The [step-by-step guide on Nexus](https://www.nexusmods.com/monsterhunterrise/articles/265) walks you through it with screenshots, from installing ReShade to sharing your look.

1. Create a compatible `.tex.28` LUT, for example by exporting **Monster Hunter Rise (.tex.28)** in [ReShade LUT Baker](https://github.com/ISpectre23/ReShade-LUT-Baker).
2. Copy the `.tex.28` file to `natives\STM\rise_rehydrated\custom_lut\` in your Rise folder. Subfolders work too, for example `custom_lut\Night\MyGrade.tex.28`.
3. Make sure **Enable Loose File Loader** is on in **REFramework > LooseFileLoader**.
4. Turn on **LUT replacement**. The folder is read when you turn it on; for files you add or remove while the game is running, open **Custom LUT library** and press **Refresh custom LUTs**.
5. Pick **Custom - MyGrade** (or **Custom - Night/MyGrade**) as the Replacement LUT or in an individual LUT override. Save a custom preset if you want to keep the selection with a look.

**Making a grading in ReShade:** create it over **Neutral**, not over the game's LUTs or another replacement. A custom LUT replaces the game's grading instead of adding to it, so a grading made over another LUT won't look the same in game. Only color adjustments carry over; effects like sharpening, bloom or vignette don't. Once your LUT is in use, turn off those color effects in ReShade so the grading isn't applied twice.

The mod only loads 32 x 32 x 32 `.tex.28` LUTs, the format LUT Baker exports. PNG, CUBE and other game textures aren't loaded directly.

Your choices are remembered by file path. Adding new files never redirects a saved choice to the wrong LUT. If a selected file disappears, it stays in the list as **[missing]** and Neutral takes its place until you put it back at the same path. Renaming or moving a file makes it a different choice.

**Restart the game after overwriting a LUT that was already loaded.** Refresh finds new and removed files, but the game keeps the old texture in memory. When you're iterating on a grading, saving it under a new filename and refreshing is faster.

### LUT overrides

Under **Advanced: LUT overrides**, turn on **Use LUT overrides** to choose what replaces each of the game's LUTs individually.

The catalog learns the game's LUTs as you visit scenes with LUT replacement on, and groups them by map. Day, Night and other labels come from their filenames. Every game LUT offers these choices, plus your custom LUTs:

| Choice | What it does |
| --- | --- |
| Follow global | No override. The LUT gets the Replacement LUT while its slot is ticked, and stays vanilla while it isn't. The label shows the result, for example **Follow global (Neutral)** or **Follow global (Vanilla, slot off)**. |
| Vanilla | Keeps this LUT as the game made it, even when its slot is ticked. |
| Neutral | Replaces this LUT with Neutral, whatever the slots say. |
| Color boost - Subtle / Medium / Strong | Replaces this LUT with that grade, whatever the slots or the Replacement LUT say. |
| Custom - ... | Replaces this LUT with your file. |

Overrides apply wherever that exact LUT is used and win over the global replacement. That's how one map can use Medium, another Neutral and another Vanilla, even when they share ColorCube 0. Turning off **Use LUT overrides** pauses them without deleting anything.

**Search LUTs** looks through file paths, filenames, map groups and variants. **Show** switches between all discovered LUTs, the current scene and the LUTs that have an override. **Slot filter** narrows the list by slot, and **Clear filters** resets the view. **[active]** marks the LUTs in use right now.

The mod keeps the game's own blending between LUTs. Color boost is a grade that replaces a LUT, not a strength slider for the game's grading.

## Bloom & Fog

- **Disable bloom** removes the glow around bright areas. **Custom bloom intensity** scales it, and 0.00x removes it. **Custom bloom threshold** limits bloom to the brightest highlights as you raise it. Scenes where the game already turns bloom off stay that way.
- **Disable fog** removes all fog, sky fog and distant fog included.
- **Custom fog density** and **Custom fog start distance** change how thick the fog is and where it begins. **Custom fog color** tints it. None of the three affect the sky.
- **Custom fog opacity** caps how opaque the fog can get, and this one also affects sky fog.
- **Custom distant fog** shapes the transition to distant fog: where it ends, how wide it is and its color. It also works in scenes where the game normally has it off.

Bloom and fog changes take effect once a scene has loaded. Distances are in game units, up to 10,000, and the transition can't be wider than its end distance.

## Shadows

For cleaner results, **turn on Dynamic Shadows in the game's graphics settings**. The section shows whether it's on, and a red warning stays visible, even with the section folded, if variance, Shadow tweaks or prebaked shadow removal is active while it's off.

**Disable shadow settings on title screen and cutscenes** is on by default. It uses the game's own shadows on the title screen and during cutscenes. Your shadow settings come back when gameplay resumes, and a custom shadow resolution returns two seconds later. Turn it off to keep your settings in cutscenes too, but high resolutions can lower the frame rate there. If the mod can't detect cutscenes with your REFramework version, your shadow settings stay paused until you turn this option off or update REFramework.

**Custom shadow resolution** offers the game's six sizes (384, 512, 768, 1024, 2048 and 4096) plus 3072 and 3584 in between. Bigger shadow maps look more detailed but use more GPU memory and can cost performance. If the game rewrites the resolution itself, the mod waits for it to settle before applying yours again.

**Custom shadow variance** controls shadow filtering, from 0.0001 to 0.0015. Lower values clean up the shadow pattern and sharpen edges, but can expose pixelation.

**Disable prebaked scenery shadows** removes the precalculated shadows on the main lights of each map. Those are what turn blocky when you lower the variance. It needs Dynamic Shadows and pauses while that's off. Some distant shadows can disappear or pop in as you move, because dynamic shadows don't reach every distance, so check far scenery after turning it on. Coverage and GPU cost vary by map. The look presets leave it off; SD Shadows and HD Shadows turn it on.

### Shadow tweaks

**Shadow tweaks** redistributes shadow detail between the four shadow cascades (bands of detail from near to far), so shadows near the camera get sharper. It doesn't add shadow pixels or cascades, and results depend on the scene. Open **Advanced** to turn each parameter on or off and edit it:

| Parameter | Default | Range | On by default |
| --- | --- | --- | --- |
| Shadow distances, Near / Mid / Far / End | 8 / 24 / 64 / 120 | 0 to 100000 when dragging, any number when typed | Yes |
| Culling scaler, X / Y / Z / W | 1.0 / 1.0 / 2.0 / 4.0 | 0 to 32 each | Yes |
| Shadow depth bias | 0.01 | -10 to 10 | Yes |
| Shadow bias | 0.0 | -10 to 10 | No |
| Shadow slope bias | 0.0 | -100 to 100 | No |

**Near / Mid / Far / End** are where each cascade ends, measured from the camera in game units. They're not exact shadow draw distances. They must go up from one to the next; if they don't, or a light can't use them, that light keeps the game's distances and a warning explains why. The mod never reorders or shortens your values for you.

**Culling** X / Y / Z / W match the four cascades from near to far. The 1 / 1 / 2 / 4 default keeps the game's small-shadow detail in the two nearest bands and thins out tiny shadows in the far ones, where you can barely see them. Some scenes use higher values in vanilla, like 1 / 1 / 8 / 16 in Elgado, so there the default actually keeps more distant detail. Culling decides which objects cast shadows; it doesn't change resolution or coverage.

Each parameter has its own checkbox. Unticking one gives the game its value back and remembers yours. Turning **Shadow tweaks** off restores everything it changed and keeps your choices. Ctrl-click a field to type a value. Some local and baked-only shadows may not respond to Shadow tweaks.

### Known issue

Raising the shadow resolution can cause a brief stutter or a lasting frame-rate drop. That includes changing **Custom shadow resolution**, applying HD Shadows and the mod restoring your resolution after a cutscene. If the drop doesn't go away, Alt+Tab to another window that fills the screen (a maximized browser, for example) and come back to Rise. Switching to a smaller window doesn't seem to fix it.

## Visibility & Glow

### Proximity fade

Rise fades things out when the camera gets close. These options stop that:

- **Disable scenery fade** keeps scenery visible when the camera or a monster gets close to it. It's on by default.
  - **Include situational fades** also keeps scenery visible during fights. In combat, the game fades large scenery near the camera, such as the Jungle's giant trees. Turn this off if you'd rather let it fade so it doesn't block your view.
- **Disable hunter fade** covers your hunter, other hunters and quest followers.
  - **Apply only to your hunter** keeps only your own hunter visible; the others fade as usual.
- **Disable buddy fade** covers Palicos and Palamutes.
- **Disable NPC fade** covers village characters.

The game can still hide characters during some actions and events, and village characters at a distance. These options also work in photo mode. Turning off fading doesn't stop the camera from going inside a model, so combine them with a short camera distance carefully. Vanilla+ and Realistic keep scenery and every hunter visible near the camera; Vanilla lets everything fade as usual.

### Status buff glow

**Custom status buff glow** adjusts the glow from attack and defense buffs separately for **Your hunter**, **Other hunters**, **Followers**, **Palico** and **Palamute**. Tick a category and set its intensity; 0.00x removes the glow and unticked categories keep the game's glow. Buff glow on weapons goes too, but weapon mechanics such as Demon Mode, hammer charges and Wyvern's Fire keep their effects. Colors update as the game runs.

### Gathering glow

**Custom gathering glow** dims the highlight on gathering points and on wildlife that uses the same effect. 0.00x removes it. Guide particles stay visible, and wildlife with other highlights isn't affected.

### Fill light

**Custom character fill light** adjusts the soft light the game adds to hunters, Buddies and village NPCs so they stand out from the scenery. Its strength changes with the area and time of day, and in some places, like the Jungle by day, the game already turns it off. **Fill light intensity** goes from 0.00x, which removes it, to 2.00x, which doubles it.

## Environment Profiles

Environment Profiles give each map, area and time of day its own exposure and fog. Your regular Image and Bloom & Fog settings stay as the fallback everywhere else. A rule only changes the controls you choose; LUTs, bloom, SDR output and everything else keep their usual settings. It starts off, and Realistic turns it on with its own set of rules.

1. In gameplay, open **Environment Profiles** and turn on **Enable Environment Profiles**. **Current location** shows your map, area and Day or Night, and lists what the rules change there and which rule each value comes from. **Discover map areas** checks for areas again if the list looks incomplete.
2. The **Rule editor** starts at your current location, and **Edit rule for here** brings it back later. You can also pick a **Map**, **Area** and **Time** yourself. **All areas** covers a whole map and **Any time** covers both day and night.
3. Set each control to **Inherit**, **Off** or **Custom**. **Inherit** uses a broader rule or your global settings, shown next to it with where it comes from. **Off** turns that override off here. **Custom** uses this rule's own value. Exposure mode offers **Inherit / Automatic / Fixed**, and fog visibility offers **Inherit / Use game fog / Disable fog**; **Use game fog** keeps fog on here even if you disabled it elsewhere.
4. Changes save on their own. **Copy global** fills the rule with your current global exposure and fog. **Clear rule** removes the rule you're editing. **Saved rules** lists every rule by map with a summary, highlighting the ones that apply where you are. Untick a rule to turn it off without deleting it, **Edit** opens it and **Delete** removes it.

When several rules could apply, each control uses the most specific one:

| Priority | Rule |
| --- | --- |
| 1 | This area, Day or Night |
| 2 | This area, Any time |
| 3 | This map, Day or Night |
| 4 | This map, Any time |
| 5 | Your global settings |

So you can set a map's fog at **All areas / Any time**, give its nights a different exposure, and change only EV in one area. That area still gets the fog from the broader rule.

**Transition duration**, from 0 to 30 seconds (15 by default), blends exposure and fog when you move to another area or the time of day changes. Turning things on or off, loading a map, applying a preset or editing a value applies instantly. 0 turns blending off.

A few things to know:

- Day is **06:00 to 17:59** and Night is **18:00 to 05:59**, using the game's clock. Until the time is known, only **Any time** rules apply. Villages are always daytime in Rise.
- Maps use the game's internal names, the same `m...` and `v...` codes as the LUT catalog. Villages and quests are separate maps, and the two villages are **Village v01** and **Village v02**.
- Areas follow your hunter, even with a free camera. One area can mix caves and open scenery, so a rule can't always isolate a single cave.
- The area list grows as you visit areas. In quests, areas that aren't loaded yet may only appear after you've been there. Rules for areas you haven't found yet are still kept.
- During map transfers and outside village or quest gameplay, rules pause and your global settings apply. Some special scenes use lighting that doesn't follow the clock.
- Save a custom preset to keep your rules with the rest of your look. Vanilla and Vanilla+ turn Environment Profiles off and clear the current rules; Realistic replaces them with its own.

## Camera

Open **Camera** and turn on **Custom field of view**, **Custom camera distance** or both. Each has an optional global value and its own choice for every supported situation. Everything starts off.

| Mode | What it does |
| --- | --- |
| Global | Uses the global value. If the global switch is off, the game decides. |
| Vanilla | Always lets the game decide here, even with the global switch on. |
| Custom | Uses this situation's own value, ignoring the global one. |

The situations are grouped under **Situation overrides**, folded by default. Field of view and distance are separate, so you can mix them however you like. **Current camera situation**, at the top of each open group, shows which situation the game is in right now.

| Group | Situations |
| --- | --- |
| On foot | Weapon sheathed, Weapon drawn, Aiming |
| Palamute | Palamute riding, sprint, drift, climbing |
| Other gameplay | Wyvern riding, traversal skills, special weapon moves, bowgun snipe mode, crouching, fishing, siege weapons |

**Weapon sheathed** and **Weapon drawn** follow your weapon, not whether you're in a fight. Anything the mod doesn't recognize keeps the game's camera.

**Field of view** sets the camera's base vertical angle, from 20 to 120 degrees. It's not horizontal FOV, and the game's own zoom effects still apply on top.

**Camera distance** multiplies the game's distance, from **0.25x to 3.00x**. **1.00x** is the game's distance, including your in-game Camera Distance option. Lower values bring the camera closer and higher values move it away. It's a multiplier, not the number from the game's distance slider. Camera height follows the game's own curve where it can, and walls and obstacles still push the camera in.

**Use Lower camera curve** brings the camera closer at the low end of the game's Camera Distance option, on foot, on a Palamute and while Wyvern Riding. On foot it also sits lower. While you aim a Wiredash, the camera's pivot moves to the side so your hunter blocks less of the reticle. Custom distance multipliers apply on top.

Field of view and distance only change the gameplay camera. The title screen, cutscenes, photo mode and character previews keep their framing. Camera settings save only in your current configuration and never in presets. Turning a feature off gives the camera back to the game on its next update. Extreme values can still cause clipping or odd framing in some moments; if a zoom effect produces an invalid angle, that situation goes back to the game's camera until you change its value, and the menu shows the error.

## Saved data and uninstalling

Everything the mod saves lives in `reframework/data/RiseRehydrated/`:

| File | What it holds |
| --- | --- |
| `settings.json` | Your current settings and Environment Profiles rules. |
| `presets.json` | Your custom presets. |
| `shared_presets/` | Preset files you export or want to import, one preset per file. |
| `lut_catalog.json` | The game LUTs the catalog has discovered (up to 512). |
| `areas.json` | The areas discovered for each map. |

Coming from 1.1.0, the mod imports your old files automatically the first time you launch the game, as long as the new file doesn't exist yet. The old files are left untouched:

| 1.1.0 file in `reframework/data/` | New file in `reframework/data/RiseRehydrated/` |
| --- | --- |
| `RiseRehydrated.json` | `settings.json` |
| `RiseRehydrated_Presets.json` | `presets.json` |
| `RiseRehydrated_LUTCatalog.json` | `lut_catalog.json` |

**Something looks wrong?** Turn off **Enable mod** to get the game's visuals and camera back for a moment, or choose **Vanilla** to reset the look while keeping your camera. When the mod restores a value, it respects newer values written by the game or other mods. If you use other mods that touch the same settings, test without them. If a red error appears, open **Error details** and check the REFramework log.

**To uninstall**, disable the mod in Fluffy Mod Manager, or close the game and remove:

- `reframework/autorun/RiseRehydrated.lua`
- `reframework/autorun/RiseRehydrated/`
- `reframework/fonts/RiseRehydrated/`
- `natives/STM/rise_rehydrated/` (your custom LUTs live here too, so keep a copy if you want them)

To also delete your settings, presets and catalog, remove `reframework/data/RiseRehydrated/`. If you came from 1.1.0, you can delete its old files in `reframework/data/` as well.

## Credits

Built with [REFramework](https://github.com/praydog/REFramework) and its official [Lua and ImGui documentation](https://refdocs.praydog.com/api/imgui.html). The title uses Reggae One, under its [SIL Open Font License](../reframework/fonts/RiseRehydrated/OFL.txt). The optional Lower camera curve uses the curve values from UberGrainy's [Closer Minimum Camera Distance](https://www.nexusmods.com/monsterhunterrise/mods/254) (Lower version).
