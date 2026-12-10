# Graphics and restoration checks

## Image and display

Compare sharpening at 0, 0.5 and 1 with the same scene. Check contrast and Automatic/Fixed exposure.

Enable Custom exposure at a clearly visible value, then test **Disable Custom exposure on title screen and cutscenes**. It starts on. Compare the title screen, dango preparation and eating, story and gallery cutscenes, and return to gameplay. With protection on, those scenes should use the game's exposure value. Gameplay should resume the selected value. Test skipping, consecutive scenes and camera cuts. Your EV, preset and other visual controls should remain unchanged.

Turn protection off and repeat the same scenes: Custom exposure should apply in both the title screen and cutscenes. Check saving/reloading this choice in settings and custom presets. Repeat with Custom exposure supplied only by an Environment profile while its global switch is off. Opening an ordinary in-game menu should not suspend exposure.

In SDR (standard dynamic range), adjust gamma and brightness, then disable each control, disable the mod and load Vanilla. Each path should restore the previous display values. If HDR (high dynamic range) is available, switch modes and verify that SDR controls suspend while LUT replacement keeps its own selection.

Test repeated changes, camera/map transitions and reload of a custom preset. Do not compensate with another mod during comparisons.

## Bloom and fog

Compare bloom disabled, normal intensity and reduced intensity. Test fog density, opacity, start distance and color independently, then distant fog distance, width and color. Disabled bloom/fog should suspend its custom controls. Restoration must not accumulate an adjustment every frame.

Check outdoor scenery, interiors, day/night and maps with different fog layers. Fog distances stay at or below 10,000, and transition width stays at or below its end distance.

## Shadows

Enable Dynamic Shadows in the game's graphics settings before comparing low variance. Keep the resolution fixed while changing variance, then keep variance fixed while changing resolution. Check nearby and distant shadows, skin, terrain and foliage while stationary and moving.

Verify that the menu's Dynamic Shadows indicator follows the game option and that the red warning is visible when low-variance adjustment is active with the option off. Check pixelation, borders, flicker and performance. Disabling resolution and variance should restore their own previous values.

Enable **Shadow tweaks** in a stable scene with Dynamic Shadows on. Its Advanced dropdown should start folded and contain Shadow distances, Culling scaler, Shadow depth bias and the two optional bias controls. Distances, culling and depth bias start checked; bias and slope bias start unchecked. Each parameter has one Custom checkbox, including one shared switch for all four distances and one for all four culling components. Untick each: only its property should restore and its saved values should remain. With all five unchecked, discovery and parameter reads must stop after restoration.

Compare Near / Mid / Far / End against their saved defaults. Test direct input, settings and custom presets without rounding unchanged values. Finite distance entries must not silently clamp or sort. An invalid order, a nonpositive converted boundary, or invalid live camera planes must restore the affected Partition and show a reason; other properties must keep working. Correcting the input must resume the override. Change the live camera near/far planes and verify all four components recalculate for each light, including End above one. Reconstruct each target as near′ + Partition × (far′ − near′) × A² / 16, using the native light values and current camera. Check the Jungla light and both Elgado main lights separately.

Compare the closest cascade against the former projection/near-plane configuration in both maps. At Elgado's far shadow boundary, compare with prebaked shadow removal both on and off. Compare depth bias 0.01 and 0.025 at the lowest and highest effective resolutions of the shadow presets; record the game's SD resolution rather than assuming a value. Check detail, acne, seams and missing shadows. Test scene changes, restoration failures, script reset, and newer external values. Native A, MinimumFarPlane and MaximumNearPlane must remain unchanged. Scalar and culling limits still follow the user guide; captured originals restore without clamping.

Apply SD Shadows over a configured look with Custom shadow resolution on: it must switch that override off, retain its saved resolution number, set variance to 0.0006 and apply distances 8 / 24 / 64 / 120, culling 1 / 1 / 2 / 4 and depth bias 0.01. HD Shadows must set 3584 and variance to 0.00035. Both presets must enable Disable prebaked scenery shadows; the ordinary look presets must leave it off. Exposure, LUTs, fog, glow and optional shadow bias choices must stay unchanged. Save and reload a custom preset to verify the complete combination.

With Custom shadow resolution, Custom shadow variance, Shadow tweaks and Disable prebaked scenery shadows on, and Disable shadow settings on title screen and cutscenes on (the default), enter the title screen and play or skip cutscenes, including the dango meal. All of them must return to the game's values there. Back in gameplay, variance, Shadow tweaks and prebaked removal must return at once, and resolution after two seconds of stable gameplay and game resolution, at any value. Repeat with that checkbox off: everything must stay active in cutscenes, and turning it off during the two-second wait after a cutscene must apply resolution at once. The pause doesn't depend on Custom exposure or its protection checkbox. Compare the first dango meal with a second consecutive meal, including the two-second recovery period and the moment 3584 returns. Check for a delayed spike as well as an improvement: waiting does not eliminate the allocation cost itself. Compare frame times before attributing any remaining cutscene slowdown to a particular setting.

Compare **3584** against 3072 and 4096 in the same scene, with fixed time and camera. Check near and distant coverage, missing or corrupt shadows, filtering, memory use, repeated dango and area transitions, and FPS drops that do not recover. A getter returning 3584 alone does not prove that the shadow textures or sampling are correct. Save and reload the selection in a custom preset. If it fails visually, return to an official preset and record the behavior.

## Visibility and glow

Under **Proximity fade**, test **Disable scenery fade**, **Disable hunter fade**, **Disable buddy fade** and **Disable NPC fade** independently. Scenery starts on; character controls and **Apply only to your hunter** start off. Hunter without self-only should affect your hunter, other hunters and quest followers. Self-only should affect just yours. Buddy should affect Palicos and Palamutes; NPC should affect village characters. Start with each actor hidden and compare the same camera position.

The self-only checkbox must appear nested under Hunter, keep its value while Hunter is off, and do no owner reads or classification calls unless both switches are on. Save/reload all choices in current settings and custom presets. Vanilla+ and Realistic [WIP] must enable Hunter with self-only off and leave Buddy/NPC off. Vanilla must disable all fade controls; shadow presets must preserve them.

Check Palamute riding, dismounting, sprinting and climbing with Hunter and Buddy independently. Check action/event hiding, dialogue, distant NPC culling, photo mode, deliberate photo hiding, area loads and script reset. Native rendering needs in-game validation. Compare frame times before claiming a performance improvement.

Test status buff glow by category, with an attack/defense buff active: intensity 0 removes its contribution, 0.5 reduces it and 1 preserves it. Unselected categories should retain their original appearance. Verify Demon Mode, hammer charging and Gunlance Wyvern's Fire charging, including both sound and visual effects.

For gathering glow, compare nearby gathering points and wildlife at 0 and 1. Guide particles should remain. Coverage of wildlife using other highlight systems is not guaranteed.

Compare the same scene with each glow override off/on for performance. Also check slider edits, Vanilla, master disable and zone changes. Let the scene run briefly to refresh material colors.

## Camera controls

Start with both camera features and global switches off. Enable Custom field of view, set only Weapon sheathed to Custom and compare a clearly different value in an idle village and quest. Weapon drawn remains Global and must use vanilla while the global switch is off. Test independent Custom angles for drawn, sheathed and aiming, including reticles, bowgun scopes and world markers. Sliders specify vertical degrees; keep aspect ratio and camera distance fixed for FOV comparisons.

Check the camera rows at normal and larger font sizes: labels and selectors should align, inherited values should sit beside their selectors when they fit, and Custom sliders should start below the selector column. Narrow windows should stack the fields without overlap. Opening the controls must not change saved numbers or modes. The **Camera** section sits between Environment Profiles and Experimental; its header count should match the active camera features, and Experimental should count only the tonemapping bypass.

Enable Global field of view. Every Global situation should inherit it immediately, Custom values should keep their own numbers and Vanilla situations should ignore it. Change the global number several times, then switch a situation back to Custom: its saved number must remain. Custom must retain priority even when its number initially equals the global number. Repeat with Global camera distance. FOV and distance modes must resolve independently.

Test the game's camera-distance option at 0, 30, 70 and 100, then compare custom multipliers at the same option value. Where the normal height curve applies, the mod should change height along that curve without scaling the action's entire height. At the game's option 0, compare custom 2.00x against vanilla with the game's option at 30: both should have matching depth and height in an idle on-foot camera. At 0.25x, height may extend beyond the closest vanilla framing rather than stopping at its endpoint. The current Palamute table has zero added height, so changing its depth should not invent a height adjustment. Check first activation, slider edits, action changes and entering/leaving a ride; the calibration guard may leave depth only until the matching native conversion runs.

At distance 1.00x, compare against the feature off: the result should match, including with different camera distance values in the game's options. Compare smaller and larger multipliers at a fixed FOV. Check the same standing and moving character, shoulder and height offsets, slopes, walls and narrow interiors. Collisions should still pull the camera forward. Repeated updates must not multiply the distance again each frame. Test fractional multipliers and restoration, not just round values.

Test Palamute riding, sprint, drift and climbing independently, including entering and leaving a ride in both villages and quests. Check Wyvern riding, traversal, special weapon moves, crouching, fishing and siege cameras as available. Unrecognized actions must remain vanilla, even with a global control enabled. Animation offsets and zooms should remain active without accumulating adjustments. Watch for abrupt transitions or incorrect classifications; record the Current camera situation label when possible.

Compare screen-space HUD scale, menus, character/equipment previews, photo mode, NPC interactions, the title screen and cutscenes, including dango, skipping and return to gameplay. Separate cameras must keep their framing. Check marker placement, aiming accuracy, culling and clipping at moderate and extreme settings. Offline tests cannot establish visual compatibility with every camera.

Verify camera globals, modes and custom numbers survive restart through current settings. Preset files must not contain camera values. Vanilla, Vanilla+, Realistic [WIP] and SD/HD Shadows must preserve both camera masters, global switches/numbers, every situation mode and every inactive custom number. Edit camera settings after saving a custom preset, then load it: all camera settings must keep their current values, including when the preset was saved by an older version. Switching a situation to Vanilla, disabling its feature or disabling Enable mod must return to the original behavior on the next normal camera calculation. Repeat across Kamura/Elgado travel, quests and script reset. With a feature off, or all its situations at Vanilla, no related SDK reads or argument conversion should run after pending restoration. Missing metadata must leave the affected feature unavailable without disabling an independent supported camera control.

## Discovery cadence

Compare 30/60 FPS and a higher unlocked frame rate with shadow controls and gathering glow enabled. Light inventories refresh every second and gathering inventories every two seconds. Loading a different scene must refresh immediately. Changing gathering intensity, turning it off/on and newly spawned gathering points must respond without waiting for the periodic refresh. Repeat travel, cutscenes and script reset to check restoration. Per-frame shadow application and material submission hooks remain active between discovery scans.

## Knockback camera continuity

With custom field of view and camera distance active, receive a knockback with the weapon sheathed and drawn. Confirm the appropriate on-foot settings remain active through the hit and recovery. Repeat using Global, Vanilla and Custom modes. Native animation and collision can still change the final framing; the custom values set the base inputs.

Check a Great Wirebug launch too: native movement and zoom remain active on top of the chosen base inputs. Check title, cutscenes and other camera types still keep their original framing, and disabling either custom control restores its own input.


## Prebaked scenery shadows

Enable Dynamic Shadows in the game's graphics settings. Test Disable prebaked scenery shadows by itself, then together with Shadow tweaks and low variance. Confirm disabling removal, disabling the mod and Reset scripts restore the captured shadow resource. Check a map transition and lights loaded later in the same scene. Removal should apply on discovery; later lights can take up to the next one-second check in normal conditions.

Turn Dynamic Shadows off and wait for its indicator to refresh. Removal must suspend, restore its owned resources and show the red warning. Turn Dynamic Shadows back on and confirm removal resumes. Check distant scenery beyond the dynamic shadow range in m22 and an open map. With the frame limiter and V-Sync off, compare GPU utilization (%) with removal on and off from the same viewpoint. Do not infer zero GPU cost from an unchanged capped frame rate.
