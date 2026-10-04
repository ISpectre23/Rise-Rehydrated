-- Rise Rehydrated menu. Presentation only: effects, validation and saving live in the other modules.
-- Built on REFramework's documented Lua ImGui bindings (refdocs.praydog.com/api/imgui.html).
-- Optional bindings (style colors and vars, font size, draw list, cursor placement) are
-- feature-checked, so builds that lack them still get a complete, balanced menu.
local settings = require("RiseRehydrated/settings")
local M = {}

-- Session-only view state. Not a setting and never stored in presets.
local selected_slot, preset_name = 1, nil
local lut_filter, catalog_view, catalog_search = 1, 1, ""

-- LUT override choices. The first one follows Global replacement; its label shows the live result.
local FOLLOW = "Follow global"
local replacement_labels = {}
local rule_labels = {FOLLOW, "Vanilla"}
local rule_ids, rule_indices = {[2] = "vanilla"}, {vanilla = 2}
for _, replacement in ipairs(settings.lut_replacements) do
    replacement_labels[#replacement_labels + 1] = replacement.label
    local index = #rule_labels + 1
    rule_labels[index] = replacement.label
    rule_ids[index], rule_indices[replacement.id] = replacement.id, index
end

-- Sakura palette. text_colored and ImU32 colors keep red in the low byte, as the binding
-- unpacks them: 0xFF6666FF is RGB(255, 102, 102).
local function abgr(r, g, b, a) return ((a or 255) << 24) | (b << 16) | (g << 8) | r end
local petal, muted, faint, red = abgr(244, 172, 200), abgr(184, 176, 181), abgr(138, 130, 135), 0xFF6666FF
-- Red marks a detected problem; amber marks a requirement the mod cannot detect, so it may already be met.
local amber = abgr(242, 196, 92)
local LUT_REQUIREMENT = "Requires the mod's natives folder and Enable Loose File Loader in REFramework."
-- REFramework exposes no ImGuiCol enum. Indices 0-18 have never moved; Dear ImGui 1.92.8
-- inserted CheckboxSelectedBg at 19 and shifted everything after it.
local base_theme = {
    {4, 30, 24, 28}, {5, 112, 72, 90},                        -- PopupBg, Border (tooltips and lists)
    {7, 58, 42, 52}, {8, 82, 56, 72}, {9, 104, 66, 88},       -- FrameBg, FrameBgHovered, FrameBgActive
    {18, 242, 152, 188},                                      -- CheckMark
}
local accent_theme = { -- Layout used up to Dear ImGui 1.92.7.
    {19, 214, 112, 154}, {20, 244, 172, 200},                 -- SliderGrab, SliderGrabActive
    {21, 112, 50, 80}, {22, 146, 64, 104}, {23, 180, 82, 128}, -- Button, ButtonHovered, ButtonActive
    {24, 64, 34, 49}, {25, 94, 46, 70}, {26, 124, 60, 90},    -- Header, HeaderHovered, HeaderActive
    {27, 112, 72, 90},                                        -- Separator
}
local PAD_X, PAD_Y, GAP, INDENT, MAX_WIDTH, TIP_WIDTH = 8, 5, 10, 14, 560, 500

-- ImGuiStyleVar values come from the compiled Dear ImGui. ImageBorderSize is 22-23 up to
-- 1.92.5 and absent before 1.91.9; builds without the enum are older still. Those layouts
-- are known, so the accent colors are only used there and later builds keep their defaults.
local function known_color_layout(style)
    if type(style) ~= "table" then return true end
    local image_border = style.ImageBorderSize
    return image_border == nil or (type(image_border) == "number" and image_border <= 23)
end
local function style_vars_available()
    local style = imgui.ImGuiStyleVar -- Not exposed by older REFramework builds.
    return type(style) == "table" and imgui.push_style_var ~= nil and imgui.pop_style_var ~= nil and Vector2f ~= nil
end

-- Styles are pushed after the mod's tree node and popped before it closes: nothing leaks
-- into REFramework or other scripts.
local function push_theme()
    local vars, colors = 0, 0
    local style = imgui.ImGuiStyleVar
    if style_vars_available() then
        -- Window padding and popup rounding only reach the tooltips and combo lists opened here.
        for _, entry in ipairs({{"FramePadding", Vector2f.new(PAD_X, PAD_Y)}, {"ItemSpacing", Vector2f.new(GAP, 7)},
            {"ItemInnerSpacing", Vector2f.new(6, 4)}, {"FrameRounding", 4.0}, {"GrabRounding", 4.0},
            {"WindowPadding", Vector2f.new(16, 12)}, {"PopupRounding", 4.0}}) do
            if style[entry[1]] ~= nil then imgui.push_style_var(style[entry[1]], entry[2]); vars = vars + 1 end
        end
    end
    if imgui.push_style_color and imgui.pop_style_color and Vector4f then
        local function push(list)
            for _, c in ipairs(list) do
                imgui.push_style_color(c[1], Vector4f.new(c[2] / 255, c[3] / 255, c[4] / 255, 1.0)); colors = colors + 1
            end
        end
        push(base_theme)
        if known_color_layout(style) then push(accent_theme) end
    end
    return vars, colors
end

local function available_width()
    return math.max(1, imgui.get_window_size().x - imgui.get_cursor_pos().x - 24)
end
local function field_width() return math.min(MAX_WIDTH, available_width()) end
local function text_width(value) return imgui.calc_text_size(value).x end

-- Word-wrapped text that keeps UTF-8 intact and also fits long paths and preset names.
local function text(value, color, width)
    width = width or available_width()
    local function emit(line)
        -- text_colored passes a printf format; escape literal percent signs.
        if color then imgui.text_colored(line:gsub("%%", "%%%%"), color)
        else imgui.text(line) end
    end
    for paragraph in (value .. "\n"):gmatch("([^\n]*)\n") do
        local line = ""
        for word in paragraph:gmatch("%S+") do
            if line ~= "" and text_width(line .. word) > width then emit(line:gsub(" +$", "")); line = "" end
            if text_width(word) <= width then line = line .. word
            else
                for _, codepoint in utf8.codes(word) do
                    local char = utf8.char(codepoint)
                    if text_width(line .. char) > width and line ~= "" then emit(line:gsub(" +$", "")); line = "" end
                    line = line .. char
                end
            end
            line = line .. " "
        end
        emit(line:gsub(" +$", ""))
    end
end
local function note(value) text(value, muted) end
local function warning(value) text(value, red); imgui.spacing() end
local function caution(value) text(value, amber); imgui.spacing() end
-- Tooltip: optional petal title, then the description in paragraphs with relaxed line spacing.
local function hint(value, title, requirement)
    if not imgui.is_item_hovered() then return end
    imgui.begin_tooltip()
    local spaced = style_vars_available() and imgui.ImGuiStyleVar.ItemSpacing ~= nil
    if spaced then imgui.push_style_var(imgui.ImGuiStyleVar.ItemSpacing, Vector2f.new(GAP, 4)) end
    if title then text(title, petal, TIP_WIDTH); imgui.spacing() end
    local first = true
    for paragraph in (value .. "\n"):gmatch("([^\n]*)\n") do
        if not first then imgui.spacing() end
        text(paragraph, nil, TIP_WIDTH); first = false
    end
    if requirement then imgui.spacing(); text(requirement, amber, TIP_WIDTH) end
    if spaced then imgui.pop_style_var(1) end
    imgui.end_tooltip()
end
-- Fading petal rule drawn under the cursor's previous line; false when the draw list is missing.
local function petal_rule(offset, thickness, from, to)
    if not (imgui.get_window_draw_list and imgui.get_cursor_screen_pos and Vector2f) then return false end
    local width = field_width()
    return pcall(function()
        local list, p = imgui.get_window_draw_list(), imgui.get_cursor_screen_pos()
        local left, right = abgr(244, 172, 200, from), abgr(244, 172, 200, to)
        list:add_rect_filled_multi_color(Vector2f.new(p.x, p.y + offset), Vector2f.new(p.x + width, p.y + offset + thickness),
            left, right, right, left)
    end)
end
-- Subsection title with its separator line.
local function heading(name)
    imgui.spacing()
    text(name:upper(), petal)
    if petal_rule(-4, 1, 170, 30) then imgui.spacing() else imgui.separator() end
end
-- Top-level category. "###" keeps the ID, and REFramework's remembered open state, stable
-- while the visible count changes.
local function section(id, title, count, open, body)
    local label = (count and count > 0) and (title .. "  (" .. count .. " on)") or title
    imgui.set_next_item_open(open, 2) -- ImGuiCond.Once: the user's choice wins after the first frame.
    local expanded = imgui.collapsing_header(label .. "###" .. id)
    if expanded then
        imgui.indent(10); imgui.spacing()
        body()
        imgui.spacing(); imgui.unindent(10)
    end
    imgui.spacing()
    return expanded
end
local function subsection(label, open, body)
    imgui.set_next_item_open(open, 2)
    if imgui.tree_node(label) then
        imgui.spacing(); body(); imgui.spacing()
        imgui.tree_pop()
    end
end
local function error_message(name, detail, advice)
    if not detail then return end
    warning(name .. ". " .. (advice and advice .. " " or "") .. "See Error details for more information.")
    imgui.push_id(name)
    subsection("Error details", false, function() text(tostring(detail)) end)
    imgui.pop_id()
end
-- Muted caption above a field that has no room for an inline label.
local function caption(label)
    text(label, muted)
    imgui.set_next_item_width(field_width())
    return "##" .. label
end
local function combo(label, value, choices) return imgui.combo(caption(label), value, choices) end

local function title(version)
    local base = imgui.push_font_size and imgui.pop_font_size and imgui.get_default_font_size
        and imgui.get_default_font_size()
    if type(base) == "number" and base > 0 then
        imgui.push_font_size(math.floor(base * 1.625 + 0.5) + 0.0)
        text("RISE REHYDRATED", petal)
        imgui.pop_font_size()
    else
        text("RISE REHYDRATED", petal)
    end
    local tagline, tag = "Make the view your own.", "v" .. version
    text(tagline, muted)
    if available_width() >= text_width(tagline) + GAP + text_width(tag) then imgui.same_line() end
    text(tag, faint)
    if petal_rule(3, 2, 230, 0) then imgui.spacing(); imgui.spacing() else imgui.separator(); imgui.spacing() end
end

-- Overrides that are on and not suspended by the master switch, display mode or another option.
local function active_counts(cfg, view)
    if not cfg.enabled then return {} end
    local caps, sdr, tone_off = view.caps, view.hdr == "SDR", cfg.disable_tonemapping
    local no_bloom, no_fog = cfg.disable_bloom, cfg.disable_fog
    local function count(list)
        local total = 0
        for i = 1, 10 do if list[i] then total = total + 1 end end
        return total
    end
    local luts = caps.luts and cfg.neutral_luts and not tone_off
    return {
        image = count({caps.sharpness and cfg.custom_sharpness and not tone_off,
            caps.contrast and cfg.custom_contrast and not tone_off,
            caps.exposure_mode and cfg.fixed_exposure and not tone_off,
            caps.exposure and cfg.custom_ev and not tone_off,
            caps.gamma and cfg.custom_gamma and sdr, caps.brightness and cfg.custom_brightness and sdr}),
        color = count({luts, luts and caps.lut_paths and cfg.lut_path_rules}),
        atmosphere = count({caps.bloom and no_bloom,
            not no_bloom and caps.bloom_intensity and cfg.custom_bloom_intensity,
            not no_bloom and caps.bloom_threshold and cfg.custom_bloom_threshold,
            caps.fog and no_fog,
            not no_fog and caps.fog_density and cfg.custom_fog_density,
            not no_fog and caps.fog_opacity and cfg.custom_fog_opacity,
            not no_fog and caps.fog_distance and cfg.custom_fog_distance,
            not no_fog and caps.fog_color and cfg.custom_fog_color,
            not no_fog and caps.far_fog and cfg.custom_far_fog,
            not no_fog and caps.far_fog_color and cfg.custom_far_fog_color}),
        shadows = count({caps.shadow_resolution and cfg.custom_shadow_resolution,
            caps.shadow_variance and cfg.custom_shadow_variance}),
        glow = count({caps.scenery and cfg.disable_scenery_fade, caps.buff_glow and cfg.custom_buff_glow,
            caps.gather_glow and cfg.custom_gather_glow}),
        advanced = count({caps.tonemapping and tone_off}),
    }
end

-- True when LUT replacement can load one of the supplied Color boost textures.
local function uses_supplied_luts(cfg)
    if not cfg.neutral_luts then return false end
    local global = settings.lut_replacements[cfg.lut_color_boost + 1]
    if global and global.id ~= "neutral" then return true end
    if cfg.lut_path_rules then
        for _, rule in pairs(cfg.lut_rules) do
            if rule ~= "vanilla" and rule ~= "neutral" then return true end
        end
    end
    return false
end

-- What "Follow global" resolves to for a game LUT, mirroring lut.lua: the Replacement LUT when
-- its slot is selected, the vanilla LUT when that slot is unticked.
local function follow_label(cfg, slots)
    local grade = settings.lut_replacements[cfg.lut_color_boost + 1]
    local result = grade and grade.label or settings.lut_replacements[1].label
    if not cfg.lut_all_slots then
        local on, off = 0, 0
        for key in pairs(slots or {}) do
            if cfg.lut_slots[key] == false then off = off + 1 else on = on + 1 end
        end
        if off > 0 and on == 0 then result = "Vanilla, slot off"
        elseif off > 0 then result = "depends on slot" end
    end
    return FOLLOW .. " (" .. result .. ")"
end

function M.draw(cfg, view, actions)
    if not imgui.tree_node("Rise Rehydrated") then return end
    imgui.push_id("RiseRehydrated")
    local style_vars, style_colors = push_theme()
    local caps, counts, tone_off = view.caps, active_counts(cfg, view), cfg.disable_tonemapping
    local slot_count = settings.preset_slots

    local function checkbox(label, key)
        local changed, value = imgui.checkbox(label, cfg[key])
        if changed then actions.change(key, value) end
    end
    -- Sliders sit under the checkbox that names them, so their label is hidden ("##").
    local function slider(id, key, format)
        local range = settings.ranges[key]
        local lo, hi = range[1], range[2]
        if key == "min_brightness" then hi = math.min(hi, cfg.max_brightness - 0.001) end
        if key == "max_brightness" then lo = math.max(lo, cfg.min_brightness + 0.001) end
        if key == "far_fog_end" then lo = math.max(lo, cfg.far_fog_range) end
        if key == "far_fog_range" then hi = math.min(hi, cfg.far_fog_end) end
        imgui.set_next_item_width(field_width())
        local changed, value = imgui.slider_float("##" .. id, cfg[key], lo, hi, format or "%.3f")
        if changed and settings.finite(value) then actions.change(key, math.max(lo, math.min(hi, value))) end
    end
    local function color(id, key)
        imgui.set_next_item_width(field_width())
        local changed, value = imgui.color_edit3("##" .. id,
            Vector3f.new(cfg[key .. "_red"], cfg[key .. "_green"], cfg[key .. "_blue"]), 0)
        if changed and value and settings.finite(value.x) and settings.finite(value.y) and settings.finite(value.z) then
            actions.change(key .. "_red", math.max(0, math.min(1, value.x)))
            actions.change(key .. "_green", math.max(0, math.min(1, value.y)))
            actions.change(key .. "_blue", math.max(0, math.min(1, value.z)))
        end
    end
    -- A checkbox whose own controls appear underneath while it is ticked.
    local function toggle(label, key, description, controls, suspended)
        imgui.begin_disabled(not cfg.enabled or suspended == true)
        checkbox(label, key)
        if description then hint(description, label) end
        if cfg[key] and controls then
            imgui.indent(INDENT); controls(); imgui.unindent(INDENT)
            imgui.spacing()
        end
        imgui.end_disabled()
    end

    title(view.version)
    checkbox("Enable mod", "enabled")
    hint("Turn off to suspend every override and see the game's own visuals. Your settings and presets are kept.", "Enable mod")
    note(cfg.enabled and "Changes save automatically. Hover an option for details."
        or "Mod disabled. Every override is suspended and your settings are kept.")
    if view.notice then text(view.notice, view.notice_error and red or petal) end
    imgui.spacing()

    section("presets", "Presets", nil, false, function()
        local builtins = {
            {"Vanilla", "The game's original look. Turns every override off."},
            {"Vanilla+", "Rise's own look, refined. A more natural image, scenery that stays put near the camera and a more balanced color grade, while staying true to the original art direction.", LUT_REQUIREMENT},
            {"Realistic [WIP]", "Grounded and immersive. More natural light, deeper atmosphere and a cleaner screen without glowing buffs or gathering points.\nNights feel like nights: unlit caves can be much darker and less comfortable for gameplay.", LUT_REQUIREMENT},
        }
        local width = field_width()
        local minimum = text_width("Realistic [WIP]") + 3 * PAD_X
        local row = width >= minimum * 3 + 2 * GAP
        local button_width = row and (width - 2 * GAP) / 3 or width
        for i, preset in ipairs(builtins) do
            if i > 1 and row then imgui.same_line() end
            if imgui.button(preset[1], {button_width, 0}) then actions.apply_builtin(preset[1]) end
            hint(preset[2], preset[1], preset[3])
        end
        note("Presets replace all current settings. Save your own look to a custom slot first.")

        heading("Custom presets")
        local labels = {}
        for i = 1, slot_count do labels[i] = "Slot " .. i .. ": " .. (view.slots[i] and view.slots[i].name or "Empty") end
        if selected_slot > slot_count then selected_slot, preset_name = 1, nil end
        local slot_button = math.max(text_width("Load"), text_width("Clear")) + 3 * PAD_X
        local beside = field_width() - 2 * (slot_button + GAP)
        local pair_row = field_width() >= 2 * slot_button + GAP
        local pair_width = pair_row and slot_button or field_width()
        text("Slot", muted)
        imgui.set_next_item_width(beside >= 120 and beside or field_width())
        local changed, index = imgui.combo("##Slot", selected_slot, labels)
        if changed then selected_slot = index; preset_name = nil end
        local slot, cleared = view.slots[selected_slot], false
        imgui.begin_disabled(not slot)
        if beside >= 120 then imgui.same_line() end
        if imgui.button("Load", {pair_width, 0}) then actions.load_slot(selected_slot) end
        hint("Apply the look saved in this slot.")
        if pair_row then imgui.same_line() end
        if imgui.button("Clear", {pair_width, 0}) then actions.delete_slot(selected_slot); preset_name, cleared = nil, true end
        hint("Delete the look saved in this slot.")
        imgui.end_disabled()
        if preset_name == nil then preset_name = slot and not cleared and slot.name or "Custom " .. selected_slot end
        local edited, name = imgui.input_text(caption("Name"), preset_name)
        if edited then preset_name = name end
        if imgui.button(slot and "Overwrite custom preset" or "Save custom preset", {field_width(), 0}) then
            actions.save_slot(selected_slot, preset_name)
            preset_name = settings.clean_name(preset_name)
        end
        hint(slot and "Replace this slot's look with your current settings." or "Save all current settings to this slot.")
        note(slot_count .. " slots. Each keeps a complete, independent snapshot of every setting.")
    end)

    section("image", "Image", counts.image, false, function()
        if cfg.enabled and tone_off then warning("Enable tonemapping in Advanced to use sharpening, contrast and exposure.") end
        if caps.sharpness or caps.contrast then heading("Detail & contrast") end
        if caps.sharpness then
            toggle("Custom sharpening", "custom_sharpness", "Set the strength of the game's sharpening filter. 0 removes sharpening; 1 is the game's maximum.",
                function() slider("Sharpness", "sharpness") end, tone_off)
        end
        if caps.contrast then
            toggle("Custom contrast", "custom_contrast", "Adjust the contrast of the rendered scene. 1 is neutral.",
                function() slider("Contrast", "contrast") end, tone_off)
        end
        if caps.exposure_mode or caps.exposure then heading("Exposure") end
        if caps.exposure_mode then
            imgui.begin_disabled(not cfg.enabled or tone_off)
            local changed, value = combo("Exposure mode", cfg.fixed_exposure and 2 or 1, {"Automatic", "Fixed"})
            hint("Automatic lets exposure adapt to the scene, as in the base game. Fixed stops automatic adaptation.", "Exposure mode")
            if changed then actions.change("fixed_exposure", value == 2) end
            imgui.end_disabled()
        end
        if caps.exposure then
            toggle("Custom exposure (EV)", "custom_ev", "Shift scene exposure in EV, from -5 to 5. Automatically suspended on the title screen; your chosen EV resumes in-game. Scene lighting and automatic adaptation still affect the result.",
                function() slider("Exposure", "ev", "%+.3f EV") end, tone_off)
        end
        local sdr = view.hdr == "SDR"
        if caps.gamma or caps.brightness then
            heading("SDR output")
            if sdr then note("Gamma and brightness also change the game's interface.")
            elseif view.hdr == "HDR" then warning("SDR gamma and brightness are suspended while the game outputs HDR.")
            else warning("SDR gamma and brightness are suspended until the display mode is detected as SDR.") end
        end
        if caps.gamma then
            toggle("Custom SDR gamma", "custom_gamma", "Adjust SDR display gamma. The previous value is restored when this is off.",
                function() slider("Gamma", "gamma") end, not sdr)
        end
        if caps.brightness then
            toggle("Custom SDR brightness", "custom_brightness", "Adjust the SDR output limits. The previous values are restored when this is off.", function()
                slider("Min brightness", "min_brightness", "Min  %.3f"); hint("Lower output limit. It always stays below the upper limit.")
                slider("Max brightness", "max_brightness", "Max  %.3f"); hint("Upper output limit. It always stays above the lower limit.")
            end, not sdr)
        end
    end)

    if view.lut then section("color", "LUT Manager", counts.color, false, function()
        note("Replace the scene's color lookup tables (LUTs) with a neutral grade or a Color boost.")
        toggle("LUT replacement", "neutral_luts", "Turn LUT replacement on for both Global replacement and LUT overrides. Requires tonemapping enabled.", nil, not caps.luts)
        if not caps.luts then warning("LUT replacement is unavailable with the current REFramework or game version.") end
        if cfg.neutral_luts and tone_off then warning("Enable tonemapping in Advanced to use LUT replacement.") end

        local lut_suspended = not caps.luts or not cfg.neutral_luts or tone_off
        heading("Global replacement")
        imgui.begin_disabled(not cfg.enabled or lut_suspended)
        local changed, boost = combo("Replacement LUT", cfg.lut_color_boost + 1, replacement_labels)
        hint("The LUT used in every selected slot, in every scene.\nLUT overrides take priority over it.", "Replacement LUT")
        if changed then actions.change("lut_color_boost", boost - 1) end
        imgui.end_disabled()
        if uses_supplied_luts(cfg) then
            caution("Requirement: Color boost uses the mod's natives folder and REFramework's Enable Loose File Loader (LooseFileLoader section). Nothing to do if both are already set up.")
        end
        if cfg.enabled and cfg.neutral_luts and not tone_off and next(view.lut.fallbacks or {}) then
            warning("Some Color boost LUTs could not be loaded. Neutral is used for those grades; your selections are kept.")
        end
        toggle("All detected LUT slots", "lut_all_slots", "Replace every LUT slot the current scene uses.\nTurn off to choose slots: unticked slots keep their vanilla LUT unless a LUT override says otherwise.", nil, lut_suspended)
        if not cfg.lut_all_slots then
            imgui.indent(INDENT)
            imgui.begin_disabled(not cfg.enabled or lut_suspended)
            for _, slot in ipairs(view.lut.detected or {}) do
                local edited, value = imgui.checkbox((slot.label or slot.key) .. "##" .. slot.key, cfg.lut_slots[slot.key] ~= false)
                hint(slot.path or "LUT file path unavailable.", slot.label or slot.key)
                if edited then
                    local selection = {}
                    for key, selected in pairs(cfg.lut_slots) do selection[key] = selected end
                    selection[slot.key] = value; actions.change("lut_slots", selection)
                end
            end
            imgui.end_disabled()
            if not view.lut.detected or #view.lut.detected == 0 then note("No populated LUT slots detected in the current scene.") end
            imgui.unindent(INDENT)
        end

        heading("Advanced: LUT overrides")
        note("Pick what replaces each of the game's LUTs individually, grouped by map. Overrides apply in every slot and take priority over Global replacement.")
        toggle("Use LUT overrides", "lut_path_rules", "Remember a choice for each of the game's LUTs, across zones and slots. Overrides are saved in presets; turning this off keeps them.", nil, lut_suspended or not caps.lut_paths)
        if not caps.lut_paths then warning("LUT file paths are unavailable with the current game version.") end
        if cfg.lut_path_rules then
            imgui.begin_disabled(lut_suspended or not caps.lut_paths)
            local edited, value = imgui.input_text(caption("Search LUTs"), catalog_search)
            hint("Search by file path, map group, filename or variant.", "Search LUTs")
            if edited then catalog_search = value end
            edited, value = combo("Show", catalog_view, {"All discovered LUTs", "Current scene", "With overrides"})
            if edited then catalog_view = value end
            edited, value = combo("Slot filter", lut_filter, {"All slots", "ColorCube 0", "ColorCube 1", "ColorCube 2", "Additional LUTs"})
            if edited then lut_filter = value end
            if catalog_search ~= "" or catalog_view ~= 1 or lut_filter ~= 1 then
                if imgui.button("Clear filters") then catalog_search = ""; catalog_view = 1; lut_filter = 1 end
            end
            imgui.end_disabled()
            -- Slots each LUT occupies in the current scene; history covers the rest.
            local active, groups, order = {}, {}, {}
            for _, entry in ipairs(view.lut.detected or {}) do
                local path = settings.lut_path(entry.path)
                if path then active[path] = active[path] or {}; active[path][entry.key] = true end
            end
            local search, shown = catalog_search:lower(), 0
            for _, entry in ipairs(view.lut.catalog or {}) do
                local matches = lut_filter == 1 or entry.slots["cube" .. (lut_filter - 2)]
                if lut_filter == 5 then
                    matches = false
                    for slot in pairs(entry.slots) do if slot:match("^element") then matches = true; break end end
                end
                if matches and catalog_view == 2 then matches = active[entry.path] ~= nil end
                if matches and catalog_view == 3 then matches = cfg.lut_rules[entry.path] ~= nil end
                if matches and search ~= "" then
                    matches = (entry.path .. " " .. entry.group .. " " .. entry.variant .. " " .. entry.label):lower():find(search, 1, true) ~= nil
                end
                if matches then
                    if not groups[entry.group] then groups[entry.group] = {}; order[#order + 1] = entry.group end
                    groups[entry.group][#groups[entry.group] + 1] = entry
                    shown = shown + 1
                end
            end
            note(shown .. " shown / " .. #(view.lut.catalog or {}) .. " discovered")
            for _, group in ipairs(order) do
                local current = false
                for _, entry in ipairs(groups[group]) do if active[entry.path] then current = true; break end end
                subsection(group .. (current and "  (current scene)" or "") .. "###" .. group, false, function()
                    for _, entry in ipairs(groups[group]) do
                        imgui.push_id(entry.path)
                        imgui.begin_disabled(not cfg.enabled or lut_suspended or not caps.lut_paths)
                        local label = entry.variant .. " / " .. entry.label .. (active[entry.path] and " [active]" or "")
                        text(label, active[entry.path] and petal or nil)
                        local choices = {follow_label(cfg, active[entry.path] or entry.slots)}
                        for i = 2, #rule_labels do choices[i] = rule_labels[i] end
                        imgui.set_next_item_width(field_width())
                        local choice, index = imgui.combo("##" .. label .. "###lut_override", rule_indices[cfg.lut_rules[entry.path]] or 1, choices)
                        hint(entry.path .. "\nFollow global uses the Replacement LUT while this LUT's slot is selected, and keeps it vanilla while it is not. Any other choice applies to this LUT in every slot.", entry.label)
                        if choice then
                            local rules = {}
                            for path, rule in pairs(cfg.lut_rules) do rules[path] = rule end
                            rules[entry.path] = rule_ids[index]; actions.change("lut_rules", rules)
                        end
                        imgui.end_disabled(); imgui.pop_id(); imgui.spacing()
                    end
                end)
            end
            if shown == 0 then note(#(view.lut.catalog or {}) == 0 and "Visit scenes to discover their LUTs." or "No LUTs match these filters.") end
        end
        if view.lut.rollback_complete == false then warning("LUT restoration is incomplete. Restart the game before updating or uninstalling the mod.") end
        error_message("LUT replacement error", view.lut.error, "Turn LUT replacement off and on to retry.")
        error_message("LUT catalog error", view.catalog_error)
    end) end

    section("atmosphere", "Bloom & Fog", counts.atmosphere, false, function()
        if caps.bloom or caps.bloom_intensity or caps.bloom_threshold then heading("Bloom") end
        if caps.bloom then toggle("Disable bloom", "disable_bloom", "Remove bloom from the camera and renderer. Suspends the custom bloom options.") end
        if caps.bloom_intensity then
            toggle("Custom bloom intensity", "custom_bloom_intensity", "Multiply the scene's bloom. 0 removes it; 1 keeps the original intensity.",
                function() slider("Bloom intensity", "bloom_intensity", "%.3fx") end, cfg.disable_bloom)
        end
        if caps.bloom_threshold then
            toggle("Custom bloom threshold", "custom_bloom_threshold", "Higher thresholds restrict bloom to the brightest highlights.",
                function() slider("Bloom threshold", "bloom_threshold") end, cfg.disable_bloom)
        end
        if view.atmosphere and view.atmosphere.bloom_seen == false then note("Bloom options take effect once a camera scene is active.") end

        if caps.fog or caps.fog_density or caps.fog_opacity or caps.fog_distance or caps.fog_color then heading("Fog") end
        if caps.fog then toggle("Disable fog", "disable_fog", "Remove atmospheric fog, including its mask, sky fog and distance blend. Suspends the custom fog options.") end
        if caps.fog_density then
            toggle("Custom fog density", "custom_fog_density", "Multiply base and masked fog density. 1 keeps the scene's density.",
                function() slider("Fog density", "fog_density", "%.3fx") end, cfg.disable_fog)
        end
        if caps.fog_opacity then
            toggle("Custom fog opacity", "custom_fog_opacity", "Cap the opacity of base, masked and sky fog. 0 is transparent; 1 allows full opacity.",
                function() slider("Fog opacity", "fog_opacity") end, cfg.disable_fog)
        end
        if caps.fog_distance then
            toggle("Custom fog start distance", "custom_fog_distance", "Set where base and masked fog begin, in game units.",
                function() slider("Fog start distance", "fog_distance", "%.1f") end, cfg.disable_fog)
        end
        if caps.fog_color then
            toggle("Custom fog color", "custom_fog_color", "Tint base and masked fog. Sky scattering keeps its original color.",
                function() color("Fog color", "fog") end, cfg.disable_fog)
        end

        if caps.far_fog or caps.far_fog_color then heading("Distant fog") end
        if caps.far_fog then
            toggle("Custom distant fog", "custom_far_fog", "Enable and shape the distant fog transition, including scenes where it is normally off.", function()
                slider("Far fog end distance", "far_fog_end", "End  %.2f")
                hint("Distance where the transition to distant fog finishes, in game units.")
                slider("Far fog transition width", "far_fog_range", "Width  %.2f")
                hint("Length of the transition, in game units. It cannot exceed the end distance.")
            end, cfg.disable_fog)
        end
        if caps.far_fog_color then
            toggle("Custom distant fog color", "custom_far_fog_color", "Tint the distant fog blend. Turn on Custom distant fog if the scene does not use this blend.",
                function() color("Far fog color", "far_fog") end, cfg.disable_fog)
        end
        if view.atmosphere and view.atmosphere.fog_seen == false then note("Fog options take effect once a camera scene is active.") end
    end)

    if view.shadows then
        local dynamic_warning = "Enable Dynamic Shadows in the game's graphics settings.\nLow shadow variance can otherwise cause heavily pixelated shadows."
        local open = section("shadows", "Shadows", counts.shadows, false, function()
            if view.shadows.dynamic_shadows ~= nil then
                if view.shadows.dynamic_shadows then note("Dynamic Shadows: On")
                else warning(dynamic_warning) end
            end
            if caps.shadow_resolution then
                toggle("Custom shadow resolution", "custom_shadow_resolution", "Shadow-map size. Higher values give more detailed shadows but use more GPU memory and can reduce performance.", function()
                    local values, index = {384, 512, 768, 1024, 2048, 4096}, 1
                    for i, value in ipairs(values) do if cfg.shadow_resolution == value then index = i end end
                    imgui.set_next_item_width(field_width())
                    local changed, value = imgui.combo("##Shadow resolution", index, {"384", "512", "768", "1024", "2048", "4096"})
                    if changed and values[value] then actions.change("shadow_resolution", values[value]) end
                end)
            end
            if caps.shadow_variance then
                toggle("Custom shadow variance", "custom_shadow_variance", "Shadow filtering. Lower values reduce the shadow pattern and sharpen edges, but very low values can expose pixelation.\nWorks best with Dynamic Shadows enabled in the game's graphics settings. The scene's value is restored when this is off.",
                    function() slider("Shadow variance", "shadow_variance", "%.6f") end)
            end
            error_message("Shadow adjustment error", view.shadows.error)
        end)
        if not open and cfg.enabled and cfg.custom_shadow_variance and view.shadows.dynamic_shadows == false then warning(dynamic_warning) end
    end

    section("glow", "Visibility & Glow", counts.glow, false, function()
        heading("Camera")
        if caps.scenery then toggle("Disable scenery camera fade", "disable_scenery_fade", "Keep scenery fully visible when the camera gets close to it. Character camera fading is unchanged.")
        else note("Scenery camera fade is unavailable with the current game version.") end
        if view.buff_glow then
            heading("Status buff glow")
            if caps.buff_glow then
                toggle("Custom status buff glow", "custom_buff_glow", "Adjust the glow from attack and defence buffs, including on weapons.\nWeapon mechanics such as Demon Mode, hammer charges and WyvernFire keep their effects.")
                if cfg.custom_buff_glow then
                    imgui.indent(INDENT)
                    note("0 removes the glow; 1 keeps vanilla. Unticked characters keep vanilla glow.")
                    local categories, label_width = {}, 0
                    for _, entry in ipairs({{"self", "Your hunter"}, {"other", "Other hunters"}, {"followers", "Followers"},
                        {"palico", "Felyne / Palico"}, {"palamute", "Canine / Palamute"}}) do
                        local buddy = entry[1] == "palico" or entry[1] == "palamute"
                        if (buddy and caps.buff_buddy) or (not buddy and caps.buff_hunter) then
                            categories[#categories + 1] = entry
                            label_width = math.max(label_width, text_width(entry[2]))
                        end
                    end
                    -- Checkbox and intensity share a row when there is room; otherwise they stack.
                    local start_x = imgui.get_cursor_pos().x
                    local column = imgui.calc_text_size("A").y + 2 * PAD_Y + 6 + label_width + 2 * GAP
                    local slider_width = field_width() - column
                    local inline = imgui.set_cursor_pos ~= nil and Vector2f ~= nil and slider_width >= 110
                    for _, entry in ipairs(categories) do
                        local key, label = entry[1], entry[2]
                        local intensity = "buff_" .. key .. "_intensity"
                        imgui.begin_disabled(not cfg.enabled)
                        checkbox(label, "buff_glow_" .. key)
                        if inline then
                            imgui.same_line()
                            imgui.set_cursor_pos(Vector2f.new(start_x + column, imgui.get_cursor_pos().y))
                            imgui.begin_disabled(not cfg["buff_glow_" .. key])
                            local range = settings.ranges[intensity]
                            imgui.set_next_item_width(slider_width)
                            local changed, value = imgui.slider_float("##" .. label .. " intensity", cfg[intensity], range[1], range[2], "%.3f")
                            if changed and settings.finite(value) then actions.change(intensity, math.max(range[1], math.min(range[2], value))) end
                            imgui.end_disabled()
                        elseif cfg["buff_glow_" .. key] then
                            imgui.indent(INDENT); slider(label .. " intensity", intensity); imgui.unindent(INDENT)
                        end
                        imgui.end_disabled()
                    end
                    note("Glow colors refresh while the game is running.")
                    imgui.unindent(INDENT)
                    imgui.spacing()
                end
            else note("Status buff glow is unavailable with the current game version.") end
            error_message("Status buff glow error", view.buff_glow.error)
        end
        if view.gather_glow then
            heading("Gathering glow")
            if caps.gather_glow then
                toggle("Custom gathering glow", "custom_gather_glow", "Dim the highlight on gathering points and on wildlife that uses the same effect. 0 removes it; 1 keeps vanilla.\nGuide particles stay visible; other wildlife highlights are unchanged.",
                    function() slider("Gathering glow intensity", "gather_glow_intensity") end)
            else note("Gathering glow is unavailable with the current game version.") end
            error_message("Gathering glow error", view.gather_glow.error)
        end
    end)

    section("advanced", "Advanced", counts.advanced, false, function()
        if caps.tonemapping then
            toggle("EXPERIMENTAL: disable tonemapping", "disable_tonemapping", "Bypass the whole tonemapping stage and the effects inside it.")
            if cfg.enabled and tone_off then warning("Sharpening, contrast, exposure and LUT replacement are suspended while tonemapping is disabled.")
            else note("Bypasses the entire tonemapping stage. Sharpening, contrast, exposure and LUT replacement stop working while it is on.") end
        else note("No advanced options are available with the current game version.") end
    end)

    if style_colors > 0 then imgui.pop_style_color(style_colors) end
    if style_vars > 0 then imgui.pop_style_var(style_vars) end
    imgui.pop_id(); imgui.tree_pop()
end
return M
