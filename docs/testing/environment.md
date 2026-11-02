# Environment Profiles checks

The source/API checks and offline behavior tests cover the profile logic. Use these in-game checks when validating a release or changing map detection and transitions. Install the complete package with the game closed, keeping existing settings and custom presets.

The mod stores saved data in `reframework/data/RiseRehydrated/`. When a destination file is absent, the script imports its older counterpart from `reframework/data/` at startup, as listed in the [user guide](../USER_GUIDE.md#settings-restoration-and-uninstall). Keep backups before testing. Verify that settings, custom presets, LUT history and area lists carry over and reload from the new folder after a restart. Existing current files must take priority; the import must leave the older files unchanged.

## First rule

1. Enter a normal quest. Open **Environment Profiles**, enable the mode and check **Current location**. It should show a quest map, the hunter's area and the stage clock's Day/Night. Press **Discover map areas** if needed.
2. The **Rule editor** should already target the detected location; otherwise press **Edit rule for here**. Change **Area** to **All areas** and **Time** to **Any time** to create the map's general rule.
3. Set **Custom exposure (EV)** to **Custom**, with EV +1. Set **Fog density** to **Custom**, with multiplier 0.5. The image should respond as it does with the existing global controls.
4. Check **Current location**: EV and fog density should list the map rule as their source. Image/Bloom & Fog global values should remain unchanged; only the selected map should use the new rule.

## Area and time precedence

1. Return to the detected numbered area and current Day/Night in the editor. Set only custom EV to +2 and leave fog density **Inherit**. The area should use +2 EV and retain the map's 0.5 fog density.
2. Move the hunter to another numbered area. Within about 0.2 seconds the detected area should update; EV should return to the map's +1 rule. With the default 15-second transition, the numeric change should blend. Test both the 15-second default and the 30-second maximum. Set **Transition** to 0 to compare immediate behavior.
3. Create a separate **All areas / Night** rule with another EV and fog density. Test day and night gameplay on that map and compare the detected clock and active sources. Rise's boundary is 06:00 for day and 18:00 for night. The mod does not change the clock.
4. Test **Off** for EV or fog density in a specific area. It should suspend that control's mod override there, rather than inheriting the map value. Return it to **Inherit** to recover the less specific rule.

## Travel, restoration and persistence

- Press **Discover map areas** and inspect **Area** in the rule editor. The list should contain detected IDs rather than all numbers from 0 to 15. Visit another area and check that its ID is remembered during normal profile detection. Restart the game and verify the list is retained. A map with no history should offer **All areas** until detected.
- For villages, check that **Village v01** and **Village v02** offer their own regular areas. Area 5 is shared by the game's village membership predicate. Extra event areas are only added if detected as the hunter's current area. For quests, compare the list with actual travel; unloaded areas may not appear until visited.
- Create two rules, save a custom preset, then use **Delete** on one of them in **Saved rules**. Only the clicked rule should disappear. With profiles off, the list stays visible but every rule control is locked. Load the preset to verify its copy was retained. Existing saved rules for undetected areas should remain editable and removable; switching to an unsaved time for such an area should block new rule creation.
- Travel between both villages. **Current location** should distinguish **Village v01** and **Village v02**, matching the LUT catalog. An identical area number must not make them share rules. Create a different **All areas / Any time** EV or fog rule for each and verify that each village uses its own rule after travel.
- Travel to a different quest map and return to the village. Their identities should be distinct; rules for the original map must not carry over. Test fast travel and camp entry/exit too.
- If a scene has no valid clock, the UI should show **Time unknown** and apply only **Any time** rules. Special arena/event lighting may not match its clock.
- Toggle the mode off. The original global exposure/fog should resume. Toggle the mod off with global overrides also off to compare vanilla; source and fog values should restore normally. EV must stay suspended on the title screen.
- Test repeated area changes, loading screens and a temporarily paused scene. Fog density should not darken or fade further each frame, and old cameras should not retain overrides after restoration.
- Save a custom preset, edit or clear a rule, then load the preset. Verify the mode switch, transition duration, disabled rules, explicit Off states, EV, colors and fog distances. Restart Rise to confirm config/preset persistence.
- Check performance with the mode off, then on with enabled rules. Empty/disabled-only rules do not poll continuously; **Discover map areas** is a one-shot request. Other features, custom LUT choices, buff/gathering glow and shadows should retain their behavior.

Areas follow the **local hunter**, not the free camera. The same area may include a cave and open terrain. Any map/area mismatch, stuck override or red error should be reported with the detected map, area, time and the expanded error text.
