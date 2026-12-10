# AGENTS.md

Instructions for AI coding agents working in this repository. People are welcome to read it too.

Rise Rehydrated is a REFramework Lua mod for Monster Hunter Rise. It adjusts the game's own visuals at runtime (color grading, image, fog, shadows, fades, glow and camera) and comes with built-in and custom presets. The maintainer directs the work and reviews every change from the files themselves, so report exactly what you did.

Your task brief comes first. Earlier results are in `archive/analysis/`; read the ones your brief points to. Then read:

- `README.md`: what the mod does.
- `docs/USER_GUIDE.md`: every option, with its exact menu label.
- `docs/DEVELOPMENT.md`: how the script runs and the rules for changing game values. Those rules are binding. Read it before you touch runtime code.
- [REFramework's documentation](https://refdocs.praydog.com/): the API the mod is built on. See the section below.

## Ground rules

- Don't commit, push, create branches or tags, or rewrite Git history. The maintainer commits by hand. Leave your changes in the working tree and list them in your report.
- Change only what the task asks for, one feature or fix at a time. If you spot something else worth fixing, report it instead of fixing it.
- Don't delete or move files the task doesn't cover.
- Don't change these unless you're asked to: the values of the built-in presets (they're tuned by hand, scene by scene), `LICENSE`, the Credits, License and "How it's made" sections of `README.md`, the menu tagline, the mod's name and logos, and the description in `modinfo.ini`.
- Keep each file's line endings. `modinfo.ini` is stored byte for byte (`-text` in `.gitattributes`).
- The repository is public. Tracked files never contain absolute local paths, usernames, machine-specific values, game dumps or files from other mods.
- `archive/`, `dist/` and `.local/` are local and ignored by Git. Reports, measurements, captures, probes and scratch scripts go in `archive/analysis/<topic>_<yyyymmdd>/`.

## Facts and research

- Only measured facts count as verified. Measure before you assume. What the maintainer sees in the game is a reliable observation, but its cause still has to be verified.
- Treat an observed behavior as evidence, not as proof of its cause. You can observe a behavior correctly and still be wrong about what produces it, which happens often in reverse engineering. Keep four things apart, in your notes and in your report:
  - observations: what you saw, and under which conditions;
  - verified facts: what a measurement, a test or a read-only probe confirmed;
  - hypotheses: explanations that fit the observations but haven't been verified;
  - conclusions: what you decided, and which verified facts it rests on.
- Check types, methods and fields in the game's dump or REFramework's Object Explorer. `tools/verify_dump.py` checks the signatures the mod relies on.
- Before you write to something new, watch it with read-only probes in game: who writes it, how often and when.
- Never write to the game's memory from outside or work around its protections. Everything goes through REFramework's API, as the mod does.
- Other mods in `archive/reference_mods/` are for research only. Study how they reach the engine, but don't copy their code or files, and check their license before borrowing a distinctive idea. If a feature uses another mod's values or data, say so in your report so it can be credited.

## REFramework documentation

Always check REFramework's documentation (https://refdocs.praydog.com) before you write or change code that touches the game, and follow it. It's the reference for both how to implement a feature and how to keep it fast.

- Read the pages for every API you use. Start with [best practices](https://refdocs.praydog.com/api/general/best-practices.html), which covers performance and hooks. The mod also relies on [sdk](https://refdocs.praydog.com/api/sdk.html), [re](https://refdocs.praydog.com/api/re.html), [thread](https://refdocs.praydog.com/api/thread.html) for hook state, [REManagedObject](https://refdocs.praydog.com/api/types/REManagedObject.html), [RETypeDefinition](https://refdocs.praydog.com/api/types/RETypeDefinition.html), [REMethodDefinition](https://refdocs.praydog.com/api/types/REMethodDefinition.html), [REField](https://refdocs.praydog.com/api/types/REField.html), [ValueType](https://refdocs.praydog.com/api/types/ValueType.html), [REResource](https://refdocs.praydog.com/api/types/REResource.html) for resource ownership, [json](https://refdocs.praydog.com/api/json.html), [fs](https://refdocs.praydog.com/api/fs.html), [log](https://refdocs.praydog.com/api/log.html) and [imgui](https://refdocs.praydog.com/api/imgui.html).
- Prefer the approach the documentation recommends over one that only seems to work.
- If existing code doesn't follow the documentation, report it instead of changing it, unless your task covers that code.
- If the documentation doesn't cover a case, check REFramework's source (https://github.com/praydog/REFramework) and say in your report what you based your choice on.

## Runtime code

- The mod runs on REFramework's Lua 5.4. Only `reframework/autorun/RiseRehydrated.lua` sits directly in `autorun`. The modules live in `autorun/RiseRehydrated/` and load with `require`.
- Load a new feature module inside `pcall`, with an inactive stand-in: from `RiseRehydrated.lua`, or from the feature that owns it, as `scenery_fade.lua` loads `stage_dissolve.lua`. Shared helpers such as `managed.lua`, `hooks.lua` and `interval.lua` load with a plain `require`. Add every new runtime file to the list in `tools/package_mod.py` (the build fails if a Lua module is missing from it), and add new files other than Lua modules, such as a LUT or a font, to the expected set in `tests/test_package_mod.py`.
- Keep these names: `reframework/autorun/RiseRehydrated.lua`, `reframework/autorun/RiseRehydrated/custom_luts.lua` and the custom LUT folder `natives/STM/rise_rehydrated/custom_lut`. [ReShade LUT Baker](https://github.com/ISpectre23/ReShade-LUT-Baker) finds the mod by them, and its guides send users there. If a task needs to rename one, stop and say so.
- Rules for changing game values (details in `docs/DEVELOPMENT.md`):
  - own only what you change, and let newer values from the game win;
  - read the value back after writing wherever the game can reject or overwrite it, and restore only while the game still holds the mod's value;
  - never drop a failed restoration: keep what you need to retry it, and retry it while the script runs, from a queue, on the next scan or when the option changes;
  - when a feature is off and nothing is pending, do no work;
  - read game values fresh on every update, and check that a game object kept between frames is still the same one before using it.
- Turning an option off, turning off **Enable mod** and resetting scripts all give the game back its own values. A restoration that fails during a script reset can't be retried, because the script's state is gone. Log the failure; if the value stays modified, restarting the game restores it.
- If a type, method or field is missing, only the features that need it become unavailable, and the menu hides them or says so. The rest keeps working.
- If the game state can't be read, fail closed: settings that pause on the title screen and in cutscenes stay paused.
- A new feature that can stay off registers its hooks through `hooks.lua` the first time it's needed, and a hook only counts as active once its effect has run. When a pre-hook passes state to its post-hook, keep it in REFramework's thread hook storage, so nested calls get their own. `docs/DEVELOPMENT.md` lists the hooks that register at load and the one exception to hook storage.
- Read files and load resources on demand during an update, never while the menu draws.
- Report errors through the module's `fail` callback. It updates the error status every time, but only logs the first failure for each operation key, so give each operation its own key. Put the message in the module's status so the menu shows it.
- Match the surrounding code style.

## Performance

The mod runs inside every frame the game renders and shares REFramework's Lua state with the player's other scripts, so performance is part of correctness. The goal is the lowest possible cost without changing what the player sees. Follow REFramework's best practices and these rules:

- **Per-frame garbage is the main cost.** With its default settings, REFramework runs garbage collection after every rendered frame, so tables, closures and strings created in per-frame paths and hooks add collection work every frame, while a large heap that stays alive costs little. Reuse tables and handlers, pass current values as arguments, and build menu and status text only when it changes.
- **Every hooked call has a cost,** even when the callback returns at once. Hook only what a feature needs, register the hook the first time the feature is used, leave out a pre- or post-callback you don't need and return early when there's nothing to do. Prefer a method that runs once per frame over one that runs for every object. A hook stays in place until scripts are reset, so a feature that's off must leave its hook idle.
- **Look things up once.** Resolve types, methods and fields when the module loads and keep them. Never look them up by name in a per-frame path. Call managed-object functions through `managed.lua`, because looking them up on each object allocates; `tests/test_managed_calls.py` enforces this.
- **Calls into the game cost more than Lua.** Read each value once per update and write only when it differs from the target.
- **Limit scene searches.** Never search the scene every frame. Periodic discovery runs on a timer (`interval.lua`). A one-off search runs only when a setting change, a scene change or a script reset needs a fresh inventory, as in `stage_dissolve.lua`.
- **Bound the work per frame,** such as retries of failed restorations, and write settings after a short delay, not on every edit.
- **Collapsed menu sections do no drawing work.** This rule only covers the menu: a section's controls, text and tooltips are drawn only while it's expanded. The header, and a warning that must stay visible while the section is folded, like the Dynamic Shadows one, are the only exceptions. The features in that section keep running at runtime whether the section is open or not.
- **Measure.** A change made for performance needs a measurement before and after, in game, in the same scene, camera position and settings, with several repeats: Lua time per frame and memory allocated per frame, with their spread. Put the numbers in your report. Less garbage per frame counts as a gain even when the time doesn't move. If the gain is within the noise, revert the change, and without a measured gain keep the existing cached lookups, bounded work and idle paths. Allocation counts on the simulated host help catch regressions, but they don't replace measuring in game.
- **Don't trade safety for speed.** Readback checks, restorations and error handling stay, and behavior and visuals don't change, unless the task says otherwise.

## Settings and presets

- Defaults, limits and validation live in `settings.lua`. Every new setting gets a default, validation and a test.
- New settings start with the game's own behavior unless the task says otherwise. Whether a built-in preset uses them is the maintainer's call.
- Camera settings never go in a preset, built-in or custom.
- Don't write migration code for settings that only existed in preview builds. If a change affects settings from a public release, say so in your report.

## Comments and text

Code comments:

- Write them in plain English and explain why, not what.
- A developer who never followed the project must understand them. No preview or version numbers, task names, agent names, tickets, TODOs, archive paths, measurements or team decisions.

Menu and documentation text:

- Use American English.
- Write for players: what an option does and what it costs, without engine internals.
- Menu section names are in Title Case (LUT Manager, Bloom & Fog, Environment Profiles). Everything inside a section is in sentence case, apart from names like LUT Manager or Environment Profiles.
- "Vanilla" means the game's stock value. Use "Game value" where the game's own options change the value, such as camera distance or gamma.
- Palicos and Palamutes together are "Buddies".
- Before you add or rename an option, check whether the sibling mod, Wilds Rehydrated, has the same one. If it does, use its exact label, such as LUT Manager, LUT replacement, Replacement LUT, Neutral or Refresh custom LUTs. ReShade LUT Baker's guides use these labels too.
- Don't end tooltips with "1 keeps vanilla" or "1 is neutral". Keep endings that tell the player something, like "0 removes it".
- Don't say an option is saved in presets. Everything is, except Camera, which has its own notice.
- When a label or behavior changes, update `docs/USER_GUIDE.md` with the exact label. When a rule or the lifecycle changes, update `docs/DEVELOPMENT.md` in the same plain style.
- `CHANGELOG.md` only lists public releases.

## Menu design

`menu.lua` draws the menu. Keep its look, and build new options from the helpers it already has.

- **Sections.** The top-level sections are Presets, LUT Manager, Image, Bloom & Fog, Shadows, Visibility & Glow, Environment Profiles, Camera and Experimental, in that order, and they all start collapsed. Put a new option in the section it belongs to. Don't add, reorder or nest sections unless you're asked to. Camera only holds options that presets never change.
- **Headings.** Group options under `heading`. Use `subheading` only where a group needs nesting, as in Environment Profiles. Shadows has no subheadings, and the built-in preset buttons have no heading above them.
- **Order inside a section.** What concerns the whole section comes first: its intro note, its master switch and its warnings. Then come the option groups under their headings, each with its own status lines right below the heading, as in SDR output. An option that pauses others sits right below the option it affects, or at the top of the section when it covers all of it, like the shadow settings one.
- **Labels.** Follow the existing patterns, in sentence case: "Custom <setting>" for a value the mod overrides, "Disable <effect>" to remove a game effect, "Use <mode>" for an alternative behavior, and "Enable <name>" only for master switches (Enable mod, Enable Environment Profiles). Add a unit in parentheses where it helps, as in "Custom exposure (EV)". Buttons start with a verb, such as "Refresh custom LUTs" or "Clear rule".
- **Counts.** A section header shows "(N on)" when its count is above zero, counted in `active_counts`. An override counts when it's on, available and not blocked by another setting or the display mode, such as the image controls while tonemapping is off or the SDR controls in HDR. Suspensions that depend on the game's state, like prebaked removal with Dynamic Shadows off or the cutscene pause, still count. Related controls can count as one, as Shadow tweaks does for all its advanced settings. Count a new override the same way as the others in its section.
- **Options.** Build each option with `toggle`: a checkbox with its tooltip, and its controls indented below it only while it's on. Toggles grey out while **Enable mod** is off.
- **Blocked options.** Grey out an option with `toggle`'s suspended argument while another setting or the display mode blocks it. When the block is another option in the same section, such as its master switch, the blocking option's tooltip says so, as LUT replacement's and Disable bloom's do, unless a label already makes it clear: Enable Environment Profiles is a master switch, and Disable Custom exposure on title screen and cutscenes names the option it depends on. Otherwise say why in a warning at the top of the section or group, as Image does when tonemapping is off or the game outputs HDR. An option that the game's state suspends stays editable, so players can set it up before it resumes: Disable prebaked scenery shadows stays editable while Dynamic Shadows is off, and the Shadows warning explains why. The title-screen and cutscene pauses don't grey anything out.
- **Sliders and fields.** Sliders fill the width and have no label of their own: the checkbox above names them, or `caption` puts a label over the field. Ranges come from `settings.lua`. Show the unit in the format, such as EV, deg or s. A value that multiplies the game's own value ends in "x" (1.00x keeps the game's value); a value the mod sets directly shows just the number.
- **Tooltips.** Every option has one. Use `hint`, with the option's label as its title. Start with a verb, such as Adjust, Set, Use or Suspend, and say what the option does and what it costs, one paragraph per idea. Give the range when it isn't obvious ("from -5 to 5") and what the ends do ("0 removes sharpening; 1 is the game's maximum"). Name other options by their exact label. A control with two values, like Min and Max brightness, gets a tooltip on each. A requirement the mod can't check goes in the requirement line. A tooltip can say that the option needs a game setting, as Disable prebaked scenery shadows does with Dynamic Shadows, but warnings about the game's current settings go in the section's status lines.
- **Status lines.** `note` for neutral status, `warning` for something the player has to fix, `caution` for a requirement the mod can't check, and `error_message` for errors, with the details folded under Error details. A warning that matters while its section is folded, like the Dynamic Shadows one, also shows under the folded header.
- **Drawing text.** Draw all text through `text`, `note`, `warning` or `caution`: they wrap to the window and cache their layout. Don't call `imgui.text` directly or draw separators of your own; headings draw their rule. Keep spacing like the surrounding code.
- **Folded blocks.** Long or secondary content goes in a `subsection`, folded by default, like Error details, the custom LUT library, the LUT override groups by map and the camera's situation overrides.
- **Text colors.** Use the colors in `menu.lua` for what they mean, never as decoration:
  - default: option labels, values and tooltip text;
  - accent (`petal`): the title, headings, tooltip titles, confirmation notices, and whatever applies right now, such as the active LUT, the current location or a value a rule sets;
  - gray (`muted`): notes, captions and column labels, the tagline, and secondary details that apply;
  - dim gray (`faint`): subheadings, the version line, and details that don't apply right now, such as a rule that's off or not saved yet;
  - red: warnings and failure notices;
  - amber: requirements the mod can't check;
  - disabled controls: greyed out by ImGui, never colored by hand.
- **Narrow windows.** The layout has to work in a narrow window too: rows of buttons fall back to one per line and columns to a caption above each field, as the presets and the Environment Profiles rule editor do.
- **Unavailable features.** Hide their controls and show a note, such as "Gathering glow is unavailable." A switch that other options depend on stays visible instead, greyed out, with a warning that says why, as LUT replacement and Use LUT overrides do. An unavailable option that's on and keeps something else from working stays editable, so players can turn it off, with a warning that says so, as Apply only to your hunter does. Don't show "waiting" notes while hooks install.
- **Colors and fonts.** Use the colors and spacing already defined in `menu.lua`, and pop every style you push before leaving the menu, so other scripts keep their look. Don't add colors, fonts or images unless you're asked to, and don't change the title, the tagline or the version line.
- **Existing layout and text.** The current labels, tooltips and notes were reviewed with the maintainer. Moving, renaming or regrouping options, and rewording existing text, is the maintainer's call: propose it in your report instead.

## Scope

- Don't add what the game's options or REFramework already do, such as vignette, depth of field or hiding the HUD.
- Keep Environment Profiles lean. Don't add parameters to them unless you're asked to.
- REFramework logs an `[error] [JSON]` line for each data file that doesn't exist yet. That's expected; don't try to silence it.

## In-game work

- Record the game version, the REFramework build and the graphics settings with every measurement.
- Compare in the same scene, camera position and settings. Measure the game's own frame-to-frame noise first and report your results against it.
- Install builds from the ZIP and check that the installed files match it. Back up the player's saved data in `reframework/data/RiseRehydrated/` first and put it back afterwards.
- Remove anything else you installed for testing, such as probes or harnesses, when you finish, and list every installed file with its SHA-256 in your report.

## Tests and builds

- Use Python 3.10 or newer: `pip install -r requirements-dev.txt`, then `python tests/run_tests.py`. The suite must pass before you hand work back.
- Add or update tests for every behavior change, and check that each new test fails when you break the behavior it covers. Register new suites in `tests/run_tests.py`.
- The suite runs against a simulated REFramework, so it can't prove what the game does. List what still needs an in-game check, and never report in-game results you didn't see.
- Previews: give the build the next preview number in `VERSION` in `RiseRehydrated.lua` (`x.y.z-preview.N`), leave `modinfo.ini` at the last release, and run `python tools/package_mod.py --preview`.
- Releases: `VERSION` and `modinfo.ini` match, and `python tools/package_mod.py` compiles with a Lua 5.4 `luac` (see Packaging in `docs/DEVELOPMENT.md`). A build overwrites a ZIP with the same name, so never rebuild a version that's published or approved.
- Release builds are plain Lua bytecode that keeps line numbers. Don't add obfuscation, minification or stripping.

## Report

When you finish, write a short report in `archive/analysis/<topic>_<yyyymmdd>/REPORT.md` with:

- what changed, file by file;
- your findings, with observations, verified facts, hypotheses and conclusions kept apart;
- the tests you ran and their result;
- the REFramework documentation pages you followed;
- before-and-after measurements, if the change can affect performance;
- the package path and its SHA-256, if you built one;
- the files you installed in the game and their SHA-256, if any;
- what you verified in game and what you couldn't, including what still needs an in-game check;
- anything you noticed but didn't change.

If the brief splits the work into steps, stop at the report of the current step.
