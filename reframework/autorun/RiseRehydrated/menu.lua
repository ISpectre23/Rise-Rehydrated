-- Font and session state ----------------------------------------------------
local settings = require("RiseRehydrated/settings")
local M = {}
local TITLE_TEXT = "RISE REHYDRATED"
local title_font, title_font_attempted

-- REFramework owns and caches the title font.
function M.init_title_font()
    if title_font_attempted then return end
    title_font_attempted = true
    if not (imgui and imgui.load_font and imgui.push_font and imgui.pop_font) then return end
    local base = imgui.get_default_font_size and imgui.get_default_font_size()
    local size = type(base) == "number" and base > 0 and math.floor(base * 1.625 + 0.5) or 26
    local ok, handle = pcall(imgui.load_font, "RiseRehydrated/RiseRehydratedTitle.ttf", size, {0x20, 0x7E, 0})
    if ok and type(handle) == "number" and handle >= 0 then title_font = handle end
end

-- Keep view state separate from saved settings and preset snapshots.
local selected_slot, preset_name = 1, nil
local lut_filter, catalog_view, catalog_search = 1, 1, ""
local environment_map,environment_area,environment_period=1,"*",1
local environment_map_labels,environment_map_indices={},{}
for i,map in ipairs(settings.environment_maps) do environment_map_labels[i]=map.label;environment_map_indices[map.id]=i end
local empty_areas={ids={"*"},labels={"All areas"},indices={["*"]=1}}
local environment_area_cache
local function area_choices(env,map)
    local entry=env.areas and env.areas.maps[map] or empty_areas
    entry=entry or empty_areas
    if entry.indices[environment_area] then return entry end
    if environment_area_cache and environment_area_cache.entry==entry and environment_area_cache.area==environment_area then return environment_area_cache end
    local choices={entry=entry,area=environment_area,ids={},labels={},indices={}}
    for i,id in ipairs(entry.ids) do choices.ids[i]=id;choices.labels[i]=entry.labels[i];choices.indices[id]=i end
    local index=#choices.ids+1
    choices.ids[index]=environment_area;choices.labels[index]="Area "..environment_area.." (not detected)";choices.indices[environment_area]=index
    environment_area_cache=choices;return choices
end
local environment_mode_choices={"Inherit","Off","Custom"}
local environment_period_labels={"Any time","Day","Night"}
local environment_period_ids={"any","day","night"}
local environment_rules_ref,environment_rule_keys
local function saved_environment_rules(cfg)
    if environment_rules_ref~=cfg.environment_rules then
        environment_rule_keys={}
        for key in pairs(cfg.environment_rules) do environment_rule_keys[#environment_rule_keys+1]=key end
        table.sort(environment_rule_keys);environment_rules_ref=cfg.environment_rules
    end
    return environment_rule_keys
end

-- LUT choices ---------------------------------------------------------------
local FOLLOW = "Follow global"
local choice_cache
local function lut_choices(cfg, library)
    local entries=library and library.entries
    local scanned=library and library.scanned
    if choice_cache and choice_cache.entries==entries and choice_cache.scanned==scanned
        and choice_cache.rules_ref==cfg.lut_rules and choice_cache.custom==cfg.lut_custom then return choice_cache end
    local choices={labels={},ids={},indices={},rules={FOLLOW,"Vanilla"},rule_ids={[2]="vanilla"},rule_indices={vanilla=2},
        entries=entries,scanned=scanned,rules_ref=cfg.lut_rules,custom=cfg.lut_custom}
    local function add(replacement)
        local index=#choices.labels+1
        choices.labels[index]=replacement.label;choices.ids[index]=replacement.id;choices.indices[replacement.id]=index
        choices.rules[index+2]=replacement.label;choices.rule_ids[index+2]=replacement.id;choices.rule_indices[replacement.id]=index+2
    end
    for _,replacement in ipairs(settings.lut_replacements) do add(replacement) end
    local custom={}
    for _,entry in ipairs(entries or {}) do custom[entry.id]=entry end
    local function retain(id)
        if custom[id] then return end
        local entry=settings.lut_replacement(id)
        if entry and entry.custom then
            if scanned then entry.label=entry.label.." [missing]" end
            custom[id]=entry
        end
    end
    retain(cfg.lut_custom)
    for _,id in pairs(cfg.lut_rules or {}) do retain(id) end
    local order={};for id in pairs(custom) do order[#order+1]=id end;table.sort(order)
    for _,id in ipairs(order) do add(custom[id]) end
    choice_cache=choices
    return choices
end

-- Theme and layout helpers --------------------------------------------------
-- ImGui colors store red in the low byte.
local function abgr(r, g, b, a) return ((a or 255) << 24) | (b << 16) | (g << 8) | r end
local petal, muted, faint, red = abgr(244, 172, 200), abgr(184, 176, 181), abgr(138, 130, 135), 0xFF6666FF
-- Requirements use amber because their status cannot be checked.
local amber = abgr(242, 196, 92)
local LUT_REQUIREMENT = "Requires the mod's natives folder and Enable Loose File Loader in REFramework."
-- ImGuiCol indices after 18 shifted in 1.92.8; REFramework exposes no enum.
local base_theme = {
    {4, 30, 24, 28}, {5, 112, 72, 90},                        -- PopupBg, Border
    {7, 58, 42, 52}, {8, 82, 56, 72}, {9, 104, 66, 88},       -- FrameBg, FrameBgHovered, FrameBgActive
    {18, 242, 152, 188},                                      -- CheckMark
}
local accent_theme = { -- Dear ImGui <=1.92.7.
    {19, 214, 112, 154}, {20, 244, 172, 200},                 -- SliderGrab, SliderGrabActive
    {21, 112, 50, 80}, {22, 146, 64, 104}, {23, 180, 82, 128}, -- Button, ButtonHovered, ButtonActive
    {24, 64, 34, 49}, {25, 94, 46, 70}, {26, 124, 60, 90},    -- Header, HeaderHovered, HeaderActive
    {27, 112, 72, 90},                                        -- Separator
}
local PAD_X, PAD_Y, GAP, INDENT, TIP_WIDTH = 8, 5, 10, 14, 500

-- The older color layout uses ImageBorderSize <=23, or has no such field.
-- Keep default accent colors when the layout is unknown.
local function known_color_layout(style)
    if type(style) ~= "table" then return true end
    local image_border = style.ImageBorderSize
    return image_border == nil or (type(image_border) == "number" and image_border <= 23)
end
local function style_vars_available()
    local style = imgui.ImGuiStyleVar
    return type(style) == "table" and imgui.push_style_var ~= nil and imgui.pop_style_var ~= nil and Vector2f ~= nil
end

-- Theme values are immutable; reuse their Lua and native vector objects.
local theme_vars,theme_colors
local function prepare_theme()
    if not theme_vars and Vector2f then
        theme_vars={
            {"FramePadding",Vector2f.new(PAD_X,PAD_Y)},{"ItemSpacing",Vector2f.new(GAP,7)},
            {"ItemInnerSpacing",Vector2f.new(6,4)},{"FrameRounding",4.0},{"GrabRounding",4.0},
            {"WindowPadding",Vector2f.new(16,12)},{"PopupRounding",4.0},
        }
    end
    if not theme_colors and Vector4f then
        theme_colors={base={},accent={}}
        for name,list in pairs({base=base_theme,accent=accent_theme}) do
            for i,c in ipairs(list) do
                theme_colors[name][i]={c[1],Vector4f.new(c[2]/255,c[3]/255,c[4]/255,1.0)}
            end
        end
    end
end
-- Restore pushed styles before leaving the mod's tree so other menus keep their appearance.
local function push_colors(list)
    for _,c in ipairs(list) do imgui.push_style_color(c[1],c[2]) end
    return #list
end
local function push_theme()
    prepare_theme()
    local vars,colors=0,0
    local style=imgui.ImGuiStyleVar
    if style_vars_available() then
        for _,entry in ipairs(theme_vars) do
            if style[entry[1]]~=nil then imgui.push_style_var(style[entry[1]],entry[2]);vars=vars+1 end
        end
    end
    if imgui.push_style_color and imgui.pop_style_color and theme_colors then
        colors=push_colors(theme_colors.base)
        if known_color_layout(style) then colors=colors+push_colors(theme_colors.accent) end
    end
    return vars,colors
end

local function available_width()
    return math.max(1, imgui.get_window_size().x - imgui.get_cursor_pos().x - 24)
end
local function field_width() return available_width() end
-- Separate title and body metrics, and discard old layouts when font scale changes.
local body_text={sizes={},layouts={},size_count=0,layout_count=0}
local title_text={sizes={},layouts={},size_count=0,layout_count=0}
local text_cache=body_text
local function refresh_text_cache(cache)
    local size=imgui.calc_text_size("MmWw")
    local base=imgui.get_default_font_size and imgui.get_default_font_size()
    if cache.width~=size.x or cache.height~=size.y or cache.base~=base then
        cache.sizes={};cache.layouts={};cache.size_count=0;cache.layout_count=0
        cache.width,cache.height,cache.base=size.x,size.y,base
    end
end
local function text_size(value)
    local size=text_cache.sizes[value]
    if not size then
        local measured=imgui.calc_text_size(value)
        size={x=measured.x,y=measured.y}
        if text_cache.size_count>=2048 then text_cache.sizes={};text_cache.size_count=0 end
        text_cache.sizes[value]=size;text_cache.size_count=text_cache.size_count+1
    end
    return size
end
local function text_width(value) return text_size(value).x end

-- Cache wrapping as well as widths; unchanged labels need no parsing on later draws.
local function text(value,color,width)
    width=width or available_width()
    local layout=text_cache.layouts[value]
    if not layout or layout.width~=width then
        layout={width=width,lines={}}
        local function emit(line)
            line=line:gsub(" +$","")
            layout.lines[#layout.lines+1]={plain=line,format=line:gsub("%%","%%%%")}
        end
        for paragraph in (value.."\n"):gmatch("([^\n]*)\n") do
            local line=""
            for word in paragraph:gmatch("%S+") do
                if line~="" and text_width(line..word)>width then emit(line);line="" end
                if text_width(word)<=width then line=line..word
                else
                    for _,codepoint in utf8.codes(word) do
                        local char=utf8.char(codepoint)
                        if text_width(line..char)>width and line~="" then emit(line);line="" end
                        line=line..char
                    end
                end
                line=line.." "
            end
            emit(line)
        end
        if not text_cache.layouts[value] then
            if text_cache.layout_count>=512 then text_cache.layouts={};text_cache.layout_count=0 end
            text_cache.layout_count=text_cache.layout_count+1
        end
        text_cache.layouts[value]=layout
    end
    for _,line in ipairs(layout.lines) do
        -- text_colored treats its argument as a printf format.
        if color then imgui.text_colored(line.format,color) else imgui.text(line.plain) end
    end
end

local function note(value) text(value, muted) end
local function warning(value) text(value, red); imgui.spacing() end
local function caution(value) text(value, amber); imgui.spacing() end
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
local function horizontal_rule(offset, thickness, from, to, color)
    if not (imgui.get_window_draw_list and imgui.get_cursor_screen_pos and Vector2f) then return false end
    local width = field_width()
    return pcall(function()
        local list, p = imgui.get_window_draw_list(), imgui.get_cursor_screen_pos()
        local rgb = (color or petal) & 0xFFFFFF
        local left, right = (from << 24) | rgb, (to << 24) | rgb
        list:add_rect_filled_multi_color(Vector2f.new(p.x, p.y + offset), Vector2f.new(p.x + width, p.y + offset + thickness),
            left, right, right, left)
    end)
end
local category_start_y
-- The first heading shares the category padding; later groups need separation.
local function heading(name)
    if not category_start_y or imgui.get_cursor_pos().y ~= category_start_y then
        imgui.spacing(); imgui.spacing(); imgui.spacing()
    end
    text(name:upper(), petal)
    if horizontal_rule(-4, 1, 170, 30, petal) then imgui.spacing() else imgui.separator() end
end
-- Keep nested groups visually below the main headings.
local function subheading(name)
    imgui.spacing(); imgui.spacing(); imgui.spacing()
    text(name, faint)
    if horizontal_rule(-4, 1, 170, 30, faint) then imgui.spacing() else imgui.separator() end
end
-- Keep the ### ID stable when the visible override count changes.
local function section(id,title,count,open)
    local label=(count and count>0) and (title.."  ("..count.." on)") or title
    imgui.set_next_item_open(open,2) -- ImGuiCond.Once.
    if imgui.collapsing_header(label.."###"..id) then
        imgui.indent(10);imgui.spacing()
        category_start_y=imgui.get_cursor_pos().y
        return true
    end
    imgui.spacing();imgui.spacing()
    return false
end
local function end_section()
    category_start_y=nil
    imgui.spacing();imgui.spacing();imgui.spacing();imgui.unindent(10)
    imgui.spacing();imgui.spacing()
end

local function subsection(label, open, body, force)
    imgui.set_next_item_open(open, force and 1 or 2)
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
local function caption(label)
    text(label, muted)
    imgui.set_next_item_width(field_width())
    return "##" .. label
end
local function combo(label, value, choices) return imgui.combo(caption(label), value, choices) end

local AUTHOR = "ISpectre23"
local function title(version)
    local base = imgui.get_default_font_size and imgui.get_default_font_size()
    local sized = type(base) == "number" and base > 0
    -- Title metrics belong to a different font from the controls.
    text_cache=title_text
    if title_font ~= nil then
        local size = sized and math.floor(base * 1.625 + 0.5) or 26
        imgui.push_font(title_font, size + 0.0)
        refresh_text_cache(title_text)
        text(TITLE_TEXT, petal)
        imgui.pop_font()
    elseif sized and imgui.push_font_size and imgui.pop_font_size then
        imgui.push_font_size(math.floor(base * 1.625 + 0.5) + 0.0)
        refresh_text_cache(title_text)
        text(TITLE_TEXT, petal)
        imgui.pop_font_size()
    else
        refresh_text_cache(title_text)
        text(TITLE_TEXT, petal)
    end
    text_cache=body_text
    local tagline, tag = "Make the view your own.", "v" .. version .. " · by " .. AUTHOR
    text(tagline, muted)
    if available_width() >= text_width(tagline) + GAP + text_width(tag) then imgui.same_line() end
    text(tag, faint)
    if horizontal_rule(3, 2, 230, 0) then imgui.spacing(); imgui.spacing() else imgui.separator(); imgui.spacing() end
end

-- Control summaries ---------------------------------------------------------
-- Count only enabled overrides that can currently apply.
local function count(...)
    local total=0
    for i=1,select("#",...) do if select(i,...) then total=total+1 end end
    return total
end
local function active_counts(cfg, view)
    if not cfg.enabled then return {} end
    local caps, sdr, tone_off = view.caps, view.hdr == "SDR", cfg.disable_tonemapping
    local environment=view.environment
    local effective=environment and environment.effective or cfg
    local no_bloom, no_fog = cfg.disable_bloom, effective.disable_fog
    local shadow_count=count(caps.shadow_resolution and cfg.custom_shadow_resolution,
        caps.shadow_variance and cfg.custom_shadow_variance,
        caps.prebaked and cfg.disable_prebaked_shadows)
    if caps.shadow_detail and settings.shadow_active(cfg) then shadow_count=shadow_count+1 end
    local luts = caps.luts and cfg.neutral_luts and not tone_off
    local proximity_count=0
    for _,control in ipairs(settings.proximity_controls) do
        if caps[control.cap] and cfg[control.key] then proximity_count=proximity_count+1 end
    end
    return {
        image = count(caps.sharpness and cfg.custom_sharpness and not tone_off,
            caps.contrast and cfg.custom_contrast and not tone_off,
            caps.exposure_mode and effective.fixed_exposure and not tone_off,
            caps.exposure and effective.custom_ev and not tone_off,
            caps.gamma and cfg.custom_gamma and sdr, caps.brightness and cfg.custom_brightness and sdr),
        color = count(luts, luts and caps.lut_paths and cfg.lut_path_rules),
        atmosphere = count(caps.bloom and no_bloom,
            not no_bloom and caps.bloom_intensity and cfg.custom_bloom_intensity,
            not no_bloom and caps.bloom_threshold and cfg.custom_bloom_threshold,
            caps.fog and no_fog,
            not no_fog and caps.fog_density and effective.custom_fog_density,
            not no_fog and caps.fog_opacity and effective.custom_fog_opacity,
            not no_fog and caps.fog_distance and effective.custom_fog_distance,
            not no_fog and caps.fog_color and effective.custom_fog_color,
            not no_fog and caps.far_fog and effective.custom_far_fog,
            not no_fog and caps.far_fog_color and effective.custom_far_fog_color),
        environment=cfg.environment_profiles and environment and environment.overrides or 0,
        shadows = shadow_count,
        glow = count(caps.scenery and cfg.disable_scenery_fade, caps.buff_glow and cfg.custom_buff_glow,
            caps.gather_glow and cfg.custom_gather_glow, caps.character_fill and cfg.custom_character_fill) + proximity_count,
        camera = count(caps.fov and settings.fov_active(cfg),caps.camera_distance and settings.distance_active(cfg),
            caps.lower_camera_curve and cfg.camera_distance_lower_curve),
        advanced = count(caps.tonemapping and tone_off),
    }
end

local function uses_supplied_luts(cfg)
    if not cfg.neutral_luts then return false end
    local global = settings.global_lut(cfg)
    if global and global.id ~= "neutral" then return true end
    if cfg.lut_path_rules then
        for _, rule in pairs(cfg.lut_rules) do
            if rule ~= "vanilla" and rule ~= "neutral" then return true end
        end
    end
    return false
end

local function follow_label(cfg, slots, choices)
    local grade = settings.global_lut(cfg)
    local result = choices.labels[choices.indices[grade.id]] or grade.label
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

-- Environment rule helpers --------------------------------------------------
-- Rule labels leave out the map because the parent group already shows it.
local period_names = {any = "Any time", day = "Day", night = "Night"}
local function target_label(area, period)
    return (area == "*" and "All areas" or "Area " .. area) .. " · " .. period_names[period]
end
local function source_label(key)
    if not key then return "Global" end
    local _, area, period = settings.environment_key(key)
    if not area then return "Unknown rule" end
    local label = area == "*" and "All areas" or "Area " .. area
    return period == "any" and label or label .. " · " .. period_names[period]
end
local function control_value(control, values)
    local key, on = control.key, values[control.key]
    if key == "fixed_exposure" then return on and "Fixed" or "Automatic" end
    if key == "disable_fog" then return on and "Disabled" or "Game fog" end
    if not on then return "Vanilla" end
    if key == "custom_ev" then return string.format("%+.2f EV", values.ev) end
    if key == "custom_fog_density" then return string.format("%.2fx", values.fog_density) end
    if key == "custom_fog_opacity" then return string.format("%.2f", values.fog_opacity) end
    if key == "custom_fog_distance" then return string.format("%.1f", values.fog_distance) end
    if key == "custom_far_fog" then return string.format("%.0f / %.0f", values.far_fog_end, values.far_fog_range) end
    return "Custom color"
end
local rule_terms = {
    fixed_exposure = {"Fixed exposure", "Automatic exposure"}, disable_fog = {"Fog disabled", "Game fog"},
    custom_ev = "Exposure", custom_fog_density = "Density", custom_fog_opacity = "Opacity", custom_fog_distance = "Fog start",
    custom_fog_color = "Fog color", custom_far_fog = "Distant fog", custom_far_fog_color = "Distant fog color",
}
-- Editing a rule replaces its table, so cached summaries cannot go stale.
local summaries = setmetatable({}, {__mode = "k"})
local function rule_summary(rule)
    if summaries[rule] then return summaries[rule] end
    local parts = {}
    for _, control in ipairs(settings.environment_controls) do
        local on, term = rule[control.key], rule_terms[control.key]
        if on ~= nil then
            if type(term) == "table" then parts[#parts + 1] = on and term[1] or term[2]
            elseif not on then parts[#parts + 1] = term .. " off"
            elseif control.color then parts[#parts + 1] = term
            else parts[#parts + 1] = term .. " " .. control_value(control, rule) end
        end
    end
    summaries[rule] = #parts > 0 and table.concat(parts, " · ") or "No overrides"
    return summaries[rule]
end
-- Start at the detected location; later updates should keep the user's selection.
local environment_target_chosen = false
local function target_location(env)
    environment_map = environment_map_indices[env.map] or environment_map
    environment_area = env.area or "*"
    environment_period = env.period == "day" and 2 or env.period == "night" and 3 or 1
end

-- Controls retain the live configuration table, which changes in place.
local control_cache
local function controls_for(cfg,actions)
    if control_cache and control_cache.cfg==cfg and control_cache.actions==actions then return control_cache end
    local function checkbox(label, key)
        local changed, value = imgui.checkbox(label, cfg[key])
        if changed then actions.change(key, value) end
    end
    local function slider(id, key, format)
        local range = settings.ranges[key]
        local lo, hi = range[1], range[2]
        if key == "min_brightness" then hi = math.min(hi, cfg.max_brightness - 0.001) end
        if key == "max_brightness" then lo = math.max(lo, cfg.min_brightness + 0.001) end
        if key == "far_fog_end" then lo = math.max(lo, cfg.far_fog_range) end
        if key == "far_fog_range" then hi = math.min(hi, cfg.far_fog_end) end
        imgui.set_next_item_width(field_width())
        local changed, value = imgui.slider_float("##" .. id, cfg[key], lo, hi, format or "%.3f")
        if changed and settings.finite(value) then
            actions.change(key, math.max(lo, math.min(hi, value)))
        end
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

    local function shadow_fields(option)
        local controls=option.controls
        if #controls==1 then
            local control=controls[1]
            slider(control.label,control.key,"%.6f")
            return
        end
        note(option.components)
        imgui.set_next_item_width(field_width())
        local range=controls[1].range
        local changed,value
        changed,value=imgui.drag_float4("##"..option.label,Vector4f.new(cfg[controls[1].key],cfg[controls[2].key],cfg[controls[3].key],cfg[controls[4].key]),
            option.speed,range[1],range[2],"%.6f")
        if not changed or not value then return end
        for _,control in ipairs(controls) do
            local number,bounds=value[control.axis],control.range
            if not settings.finite(number) or option.kind~="distances" and (number<bounds[1] or number>bounds[2]) then return end
        end
        for _,control in ipairs(controls) do
            local bounds=control.range
            local number=option.kind=="distances" and value[control.axis] or math.max(bounds[1],math.min(bounds[2],value[control.axis]))
            if number~=cfg[control.key] then actions.change(control.key,number) end
        end
    end

    control_cache={cfg=cfg,actions=actions,checkbox=checkbox,slider=slider,color=color,toggle=toggle,shadow_fields=shadow_fields}
    return control_cache
end

-- Menu rendering ------------------------------------------------------------
-- Presets ---------------------------------------------------------------
local share_opened, selected_preset_file=false,nil
local missing_preset,missing_library,missing_preset_luts
local function draw_preset_files(view,actions,slot)
    local files=view.preset_files
    subsection("Share presets",false,function()
        if not share_opened then
            share_opened=true
            actions.refresh_preset_files()
        end
        note([[Export a slot to share it, or import a preset file someone shared with you. Preset files go in reframework\data\RiseRehydrated\shared_presets.]])
        imgui.begin_disabled(slot==nil)
        if imgui.button("Export preset",{field_width(),0}) then actions.export_slot(selected_slot) end
        hint("Save the look in this slot as a file in the shared_presets folder, ready to share. A file with the same name is replaced.","Export preset")
        imgui.end_disabled()
        if not files.available then
            note("Importing presets needs a newer REFramework build.")
            return
        end
        local selected
        if files.ready then
            if #files.files>0 then
                local index=1
                for i,entry in ipairs(files.files) do
                    if entry.file==selected_preset_file then index=i end
                end
                imgui.set_next_item_width(field_width())
                local changed,value=combo("Preset file",index,files.labels)
                selected=files.files[changed and value or index]
                if selected then selected_preset_file=selected.file end
            else note("No preset files found. Put them in the shared_presets folder and press Refresh preset files.") end
        end
        if imgui.button("Refresh preset files",{field_width(),0}) then actions.refresh_preset_files() end
        hint("Discover added or removed preset files.","Refresh preset files")
        local label=(slot and "Overwrite slot " or "Import to slot ")..selected_slot
        imgui.begin_disabled(selected==nil)
        if imgui.button(label,{field_width(),0}) and selected then
            actions.import_file(selected_slot,selected.file)
            preset_name=nil
        end
        hint(slot and "Replace the look in this slot with the selected preset file. Other slots are unchanged."
            or "Copy the selected preset file into this slot. Other slots are unchanged.",label)
        imgui.end_disabled()
        local library=view.lut and view.lut.custom
        if selected and library and library.scanned then
            local entries=library.entries
            if selected~=missing_preset or entries~=missing_library then
                missing_preset,missing_library=selected,entries
                missing_preset_luts=files.missing_luts(selected.settings,entries)
            end
            local missing=missing_preset_luts
            if #missing>0 then
                warning("This preset uses custom LUTs you don't have. Neutral is used until you add them to the custom_lut folder and press Refresh custom LUTs:")
                for _,path in ipairs(missing) do note(path) end
            end
        end
        if #files.invalid>0 then
            subsection("Invalid preset files",false,function()
                for _,message in ipairs(files.invalid) do note(message) end
            end)
        end
        if files.error then warning(files.error) end
    end)
end

local function draw_presets(view, actions, slot_count)
    if section("presets", "Presets", nil, false) then
        local builtins = {
            {"Vanilla", "The game's original look. Turns visual overrides off."},
            {"Vanilla+", "Rise's own look, refined. A more natural image with balanced color grading that stays true to the original art direction. Scenery and hunters stay visible near the camera.", LUT_REQUIREMENT},
            {"Realistic [WIP]", "Grounded and immersive, tuned for each map and time of day. More natural light, deeper atmosphere and a cleaner screen without glowing buffs or gathering points.\nNights feel like nights: unlit caves can be much darker and less comfortable for gameplay.", LUT_REQUIREMENT},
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
        note("These presets replace your visual settings. Save your current look to a custom slot first.")

        heading("Shadow presets")
        local shadow_row=width>=2*(text_width("HD Shadows")+3*PAD_X)+GAP
        local shadow_width=shadow_row and (width-GAP)/2 or width
        for i,name in ipairs({"SD Shadows","HD Shadows"}) do
            if i>1 and shadow_row then imgui.same_line() end
            if imgui.button(name,{shadow_width,0}) then actions.apply_shadow_preset(name) end
            hint(name=="SD Shadows"
                and "Sharper shadows at the game's own shadow resolution. Applies Shadow tweaks and 0.0006 shadow variance, and disables prebaked scenery shadows."
                or "The sharpest shadows. Applies Shadow tweaks, 3584 shadow resolution and 0.00035 shadow variance, and disables prebaked scenery shadows. Higher GPU and memory cost.",name)
        end
        note("These presets change only shadow settings and work over any look. For best results, enable Dynamic Shadows in the game's graphics settings.")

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
        hint(slot and "Replace this slot's look with your current settings." or "Save your current look to this slot.")
        note(slot_count .. " slots. Each stores your visual settings. Camera settings are excluded.")
        if view.preset_files then draw_preset_files(view,actions,not cleared and slot or nil) end
        end_section()
    end
end

-- LUT Manager -----------------------------------------------------------
local function draw_color(cfg, view, actions, caps, counts, tone_off, toggle)
    if view.lut and section("color", "LUT Manager", counts.color, false) then
        note("Replace the scene's color lookup tables (LUTs) with Neutral, Color boost or your own grading.")
        toggle("LUT replacement", "neutral_luts", "Master switch for Global replacement and LUT overrides. Does not work while Disable tonemapping is on.", nil, not caps.luts)
        if not caps.luts then warning("LUT replacement is unavailable with the current REFramework or game version.") end
        if cfg.neutral_luts and tone_off then warning("Enable tonemapping in Experimental to use LUT replacement.") end

        local lut_suspended = not caps.luts or not cfg.neutral_luts or tone_off
        local choices=lut_choices(cfg,view.lut.custom)
        heading("Global replacement")
        imgui.begin_disabled(not cfg.enabled or lut_suspended)
        local global=settings.global_lut(cfg)
        local changed, selected = combo("Replacement LUT", choices.indices[global.id] or 1, choices.labels)
        hint("The LUT used in every selected slot, in every scene.\nLUT overrides take priority over it.", "Replacement LUT")
        if changed and choices.ids[selected] then
            if settings.custom_lut_id(choices.ids[selected]) then actions.change("lut_custom",choices.ids[selected])
            else
                if cfg.lut_custom~="" then actions.change("lut_custom","") end
                actions.change("lut_color_boost",selected-1)
            end
        end
        imgui.end_disabled()
        if uses_supplied_luts(cfg) then
            caution("Requirement: Color boost and custom LUTs use the natives folder and REFramework's Enable Loose File Loader (LooseFileLoader section). Nothing to do if both are already set up.")
        end
        if cfg.enabled and cfg.neutral_luts and not tone_off and next(view.lut.fallbacks or {}) then
            warning("Some replacement LUTs could not be loaded. Neutral is used for those grades; your selections are kept.")
            subsection("Unavailable LUTs",false,function()
                local ids={};for id in pairs(view.lut.fallbacks) do ids[#ids+1]=id end;table.sort(ids)
                for _,id in ipairs(ids) do
                    local replacement=settings.lut_replacement(id)
                    warning((replacement and replacement.label or id)..": "..view.lut.fallbacks[id])
                end
            end)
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
            if not view.lut.detected or #view.lut.detected == 0 then note("No LUT slots are in use in the current scene.") end
            imgui.unindent(INDENT)
        end

        if view.lut.custom then subsection("Custom LUT library",false,function()
            note("Neutral and Color boost are included grades. Entries beginning with Custom are your own LUT files.")
            note("Folder: natives/STM/rise_rehydrated/custom_lut")
            note("Export as Monster Hunter Rise in ReShade LUT Baker, then copy the .tex.28 file here. Subfolders are supported.")
            imgui.begin_disabled(not cfg.enabled or lut_suspended or not view.lut.custom.available)
            if imgui.button("Refresh custom LUTs") and actions.refresh_custom_luts then actions.refresh_custom_luts() end
            hint("Discover added or removed files. Restart Rise after replacing a LUT that has already been loaded.")
            imgui.end_disabled()
            if view.lut.custom.available and view.lut.custom.error then warning(view.lut.custom.error) end
            if not view.lut.custom.available then
                warning("Custom LUTs need a newer REFramework build. Update REFramework to use them.")
            elseif not view.lut.custom.scanned then note("Enable LUT replacement to discover custom LUTs.")
            else
                note(#view.lut.custom.entries.." custom LUTs discovered")
                for _,entry in ipairs(view.lut.custom.entries) do text(entry.label);hint(entry.path..".28") end
            end
        end) end

        heading("Advanced: LUT overrides")
        note("Pick what replaces each of the game's LUTs individually, grouped by map. Overrides apply in every slot and take priority over Global replacement.")
        toggle("Use LUT overrides", "lut_path_rules", "Remember a choice for each of the game's LUTs, across zones and slots. Your choices are kept while this is off.", nil, lut_suspended or not caps.lut_paths)
        if not caps.lut_paths then warning("LUT file paths are unavailable with the current game version.") end
        if cfg.lut_path_rules then
            imgui.begin_disabled(lut_suspended or not caps.lut_paths)
            local edited, value = imgui.input_text(caption("Search LUTs"), catalog_search)
            hint("Search by file path, map group, filename or variant.", "Search LUTs")
            if edited then catalog_search = value end
            edited, value = combo("Show", catalog_view, {"All discovered LUTs", "Current scene", "With overrides"})
            if edited then catalog_view = value end
            edited, value = combo("Slot filter", lut_filter, {"All slots", "ColorCube 0", "ColorCube 1", "ColorCube 2"})
            if edited then lut_filter = value end
            if catalog_search ~= "" or catalog_view ~= 1 or lut_filter ~= 1 then
                if imgui.button("Clear filters") then catalog_search = ""; catalog_view = 1; lut_filter = 1 end
            end
            imgui.end_disabled()
            -- Use current scene slots where available; otherwise use history.
            local active, groups, order = {}, {}, {}
            for _, entry in ipairs(view.lut.detected or {}) do
                local path = settings.lut_path(entry.path)
                if path then active[path] = active[path] or {}; active[path][entry.key] = true end
            end
            local search, shown = catalog_search:lower(), 0
            for _, entry in ipairs(view.lut.catalog or {}) do
                local matches = lut_filter == 1 or entry.slots["cube" .. (lut_filter - 2)]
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
                        local rule_choices = {follow_label(cfg, active[entry.path] or entry.slots,choices)}
                        for i = 2, #choices.rules do rule_choices[i] = choices.rules[i] end
                        imgui.set_next_item_width(field_width())
                        local choice, index = imgui.combo("##" .. label .. "###lut_override", choices.rule_indices[cfg.lut_rules[entry.path]] or 1, rule_choices)
                        hint(entry.path .. "\nFollow global uses the Replacement LUT while this LUT's slot is selected, and keeps it vanilla while it is not. Any other choice applies to this LUT in every slot.", entry.label)
                        if choice then
                            local rules = {}
                            for path, rule in pairs(cfg.lut_rules) do rules[path] = rule end
                            rules[entry.path] = choices.rule_ids[index]; actions.change("lut_rules", rules)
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
        end_section()
    end
end

-- Image -----------------------------------------------------------------
local function draw_image(cfg, view, actions, caps, counts, tone_off, slider, toggle)
    if section("image", "Image", counts.image, false) then
        if cfg.enabled and tone_off then warning("Enable tonemapping in Experimental to use sharpening, contrast and exposure.") end
        if caps.sharpness or caps.contrast then heading("Detail & contrast") end
        if caps.sharpness then
            toggle("Custom sharpening", "custom_sharpness", "Set the strength of the game's sharpening filter. 0 removes sharpening; 1 is the game's maximum.",
                function() slider("Sharpness", "sharpness") end, tone_off)
        end
        if caps.contrast then
            toggle("Custom contrast", "custom_contrast", "Adjust the contrast of the rendered scene.",
                function() slider("Contrast", "contrast") end, tone_off)
        end
        if caps.exposure_mode or caps.exposure then heading("Exposure") end
        if cfg.environment_profiles then note("These are global exposure settings. Environment Profiles can override them for the current location and time.") end
        if caps.exposure_mode then
            imgui.begin_disabled(not cfg.enabled or tone_off)
            local changed, value = combo("Exposure mode", cfg.fixed_exposure and 2 or 1, {"Automatic", "Fixed"})
            hint("Automatic lets exposure adapt to the scene, as in the base game. Fixed stops automatic adaptation.", "Exposure mode")
            if changed then actions.change("fixed_exposure", value == 2) end
            imgui.end_disabled()
        end
        if caps.exposure then
            toggle("Custom exposure (EV)", "custom_ev", "Shift scene exposure in EV, from -5 to 5. Scene lighting and automatic adaptation still affect the result.",
                function() slider("Exposure", "ev", "%+.3f EV") end, tone_off)
            toggle("Disable Custom exposure on title screen and cutscenes", "preserve_cinematic_exposure",
                "Suspend Custom exposure on the title screen and during cutscenes. Your chosen exposure resumes during gameplay. This also applies to Custom exposure from Environment Profiles. Exposure mode is unchanged.", nil, tone_off or (not cfg.custom_ev and not cfg.environment_profiles))
            if cfg.enabled and cfg.preserve_cinematic_exposure and not tone_off and (cfg.custom_ev or cfg.environment_profiles) then
                error_message("Cutscene detection unavailable", view.exposure_error,
                    "Custom exposure stays suspended. Turn off Disable Custom exposure on title screen and cutscenes, or update REFramework.")
            end
        end
        local sdr = view.hdr == "SDR"
        if caps.gamma or caps.brightness then
            heading("SDR output")
            if sdr then note("Gamma and brightness also change the game's interface.")
            elseif view.hdr == "HDR" then warning("SDR gamma and brightness are suspended while the game outputs HDR.")
            else warning("SDR gamma and brightness are suspended until the display mode is detected as SDR.") end
        end
        if caps.gamma then
            toggle("Custom SDR gamma", "custom_gamma", "Adjust SDR display gamma.",
                function() slider("Gamma", "gamma") end, not sdr)
        end
        if caps.brightness then
            toggle("Custom SDR brightness", "custom_brightness", "Adjust the darkest and brightest levels of the SDR image.", function()
                slider("Min brightness", "min_brightness", "Min  %.3f"); hint("Darkest output level. Always stays below Max brightness.")
                slider("Max brightness", "max_brightness", "Max  %.3f"); hint("Brightest output level. Always stays above Min brightness.")
            end, not sdr)
        end
        end_section()
    end
end

-- Bloom and fog ---------------------------------------------------------
local function draw_atmosphere(cfg, view, caps, counts, slider, color, toggle)
    if section("atmosphere", "Bloom & Fog", counts.atmosphere, false) then
        if caps.bloom or caps.bloom_intensity or caps.bloom_threshold then heading("Bloom") end
        if caps.bloom then toggle("Disable bloom", "disable_bloom", "Remove bloom, the glow around bright areas. The custom bloom options are suspended while this is on.") end
        if caps.bloom_intensity then
            toggle("Custom bloom intensity", "custom_bloom_intensity", "Multiply the scene's bloom. 0 removes it.",
                function() slider("Bloom intensity", "bloom_intensity", "%.3fx") end, cfg.disable_bloom)
        end
        if caps.bloom_threshold then
            toggle("Custom bloom threshold", "custom_bloom_threshold", "Higher thresholds restrict bloom to the brightest highlights.",
                function() slider("Bloom threshold", "bloom_threshold") end, cfg.disable_bloom)
        end
        if view.atmosphere and view.atmosphere.bloom_seen == false then note("Bloom options take effect once a scene has loaded.") end

        if caps.fog or caps.fog_density or caps.fog_opacity or caps.fog_distance or caps.fog_color then heading("Fog") end
        if cfg.environment_profiles then note("These are global fog settings. Environment Profiles can override them for the current location and time.") end
        if caps.fog then toggle("Disable fog", "disable_fog", "Remove all fog, including sky fog and distant fog. The custom fog options are suspended while this is on.") end
        if caps.fog_density then
            toggle("Custom fog density", "custom_fog_density", "Multiply fog density. Sky fog is not affected.",
                function() slider("Fog density", "fog_density", "%.3fx") end, cfg.disable_fog)
        end
        if caps.fog_opacity then
            toggle("Custom fog opacity", "custom_fog_opacity", "Limit how opaque the fog can get, including sky fog. 0 is transparent; 1 allows full opacity.",
                function() slider("Fog opacity", "fog_opacity") end, cfg.disable_fog)
        end
        if caps.fog_distance then
            toggle("Custom fog start distance", "custom_fog_distance", "Set how far from the camera fog begins, in game units. Sky fog is not affected.",
                function() slider("Fog start distance", "fog_distance", "%.1f") end, cfg.disable_fog)
        end
        if caps.fog_color then
            toggle("Custom fog color", "custom_fog_color", "Tint the fog. The sky keeps its original color.",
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
        if view.atmosphere and view.atmosphere.fog_seen == false then note("Fog options take effect once a scene has loaded.") end
        end_section()
    end
end

-- Shadows ---------------------------------------------------------------
local function draw_shadows(cfg, view, actions, caps, counts, slider, toggle, shadow_fields)
    if view.shadows then
        local dynamic_warning = "Enable Dynamic Shadows in the game's graphics settings.\nLow shadow variance can otherwise cause heavily pixelated shadows."
        if settings.shadow_active(cfg) then
            dynamic_warning = "Enable Dynamic Shadows in the game's graphics settings.\nShadow tweaks results can differ when this is off."
        end
        local baked_requested=cfg.enabled and caps.prebaked and cfg.disable_prebaked_shadows
        if baked_requested then
            dynamic_warning="Enable Dynamic Shadows in the game's graphics settings.\nPrebaked shadow removal is suspended while this is off or unavailable."
        end
        local open = section("shadows", "Shadows", counts.shadows, false)
        if open then
            if baked_requested and view.shadows.dynamic_shadows==nil then warning(dynamic_warning)
            elseif view.shadows.dynamic_shadows ~= nil then
                if view.shadows.dynamic_shadows then note("Dynamic Shadows: On")
                else warning(dynamic_warning) end
            end
            toggle("Disable shadow settings on title screen and cutscenes", "preserve_cinematic_shadows",
                "Use the game's own shadows on the title screen and during cutscenes. Your shadow settings come back when gameplay resumes; a custom shadow resolution returns two seconds later. Turn this off to keep them in cutscenes too; high resolutions can lower the frame rate there.",
                nil, (counts.shadows or 0)==0)
            if cfg.enabled and cfg.preserve_cinematic_shadows then
                error_message("Cutscene detection unavailable", view.shadows.playback_error,
                    "Shadow settings stay paused. Turn off Disable shadow settings on title screen and cutscenes, or update REFramework.")
            end
            if caps.shadow_resolution then
                toggle("Custom shadow resolution", "custom_shadow_resolution", "Shadow-map size. Higher values give more detailed shadows but use more GPU memory and can reduce performance.", function()
                    local values, index = settings.shadow_resolutions, 1
                    for i, value in ipairs(values) do if cfg.shadow_resolution == value then index = i end end
                    imgui.set_next_item_width(field_width())
                    local changed, value = imgui.combo("##Shadow resolution", index, settings.shadow_resolution_labels)
                    if changed and values[value] then actions.change("shadow_resolution", values[value]) end
                end)
            end
            if caps.shadow_variance then
                toggle("Custom shadow variance", "custom_shadow_variance", "Shadow edge softness. Lower values give sharper edges and a less visible shadow pattern, but very low values can look pixelated.",
                    function() slider("Shadow variance", "shadow_variance", "%.6f") end)
            end
            if caps.prebaked then
                toggle("Disable prebaked scenery shadows","disable_prebaked_shadows","Remove the game's precalculated scenery shadows, which can look blocky with low variance. Requires Dynamic Shadows in the game's graphics settings.\nSome distant shadows can disappear or pop in as you move. Performance can vary by map.")
            end
            if caps.shadow_detail then
                toggle("Shadow tweaks","shadow_tweaks","Rebalance shadow detail by distance for sharper shadows near the camera. Can increase GPU cost. Fine-tune distances, culling and bias under Advanced.")
                if cfg.shadow_tweaks then
                    imgui.indent(INDENT)
                    imgui.set_next_item_open(false,2)
                    if imgui.tree_node("Advanced###shadow_advanced") then
                        note("Untick a parameter to keep its vanilla value. Your edited values are kept. Ctrl-click a slider to enter a value directly.")
                        imgui.begin_disabled(not cfg.enabled)
                        local detail=view.shadow_detail or {}
                        for _,option in ipairs(settings.shadow_options) do
                            if detail.controls and detail.controls[option.controls[1].key] then
                                toggle("Custom "..option.label:lower(),option.toggle,option.description,
                                    function() shadow_fields(option) end)
                            else note(option.label.." is unavailable with this game version.") end
                        end
                        imgui.end_disabled()
                        imgui.tree_pop()
                    end
                    imgui.unindent(INDENT)
                    imgui.spacing()
                end
            end
            error_message("Shadow adjustment error", view.shadows.error)
            error_message("Shadow tweaks error", view.shadow_detail and view.shadow_detail.error)
            error_message("Prebaked shadow removal error",view.prebaked and view.prebaked.error)
            end_section()
        end
        if not open and cfg.enabled and ((cfg.custom_shadow_variance or settings.shadow_active(cfg)) and view.shadows.dynamic_shadows==false
            or baked_requested and view.shadows.dynamic_shadows~=true) then warning(dynamic_warning) end
    end
end

-- Visibility and glow ---------------------------------------------------
local function draw_glow(cfg, view, actions, caps, counts, checkbox, slider, toggle)
    if section("glow", "Visibility & Glow", counts.glow, false) then
        heading("Proximity fade")
        if caps.scenery then
            local nested
            if caps.scenery_extra then
                nested=function()
                    checkbox("Include situational fades","scenery_fade_extra")
                    hint("Also keep scenery visible during fights. In combat, the game fades large scenery near the camera, such as the Jungle's giant trees. Turn this off to let it fade so it doesn't block your view.","Include situational fades")
                end
            end
            toggle("Disable scenery fade", "disable_scenery_fade", "Keep scenery fully visible when the camera or a monster gets close to it.",nested)
        else note("Scenery fade is unavailable with the current game version.") end
        for _,control in ipairs(settings.proximity_controls) do
            if caps[control.cap] then
                local nested
                if control.key=="disable_hunter_fade" then
                    nested=function()
                        imgui.begin_disabled(not caps.proximity_hunter_self and not cfg.hunter_fade_self_only)
                        checkbox("Apply only to your hunter","hunter_fade_self_only")
                        hint("Keep only your own hunter visible. Other hunters and quest followers fade normally near the camera.","Apply only to your hunter")
                        imgui.end_disabled()
                        if cfg.hunter_fade_self_only and not caps.proximity_hunter_self then
                            warning("Filtering to your hunter is unavailable. Turn off Apply only to your hunter to affect all hunters.")
                        end
                    end
                end
                toggle(control.label,control.key,control.description,nested)
            end
        end
        if view.proximity_fade then
            for _,family in ipairs({{"hunter","Hunter"},{"buddy","Buddy"},{"npc","Village NPC"}}) do
                if not caps["proximity_"..family[1]] then note(family[2].." fade controls are unavailable.") end
                error_message(family[2].." fade error",view.proximity_fade[family[1].."_error"])
            end
        end
        if view.buff_glow then
            heading("Status buff glow")
            if caps.buff_glow then
                toggle("Custom status buff glow", "custom_buff_glow", "Adjust the glow from attack and defense buffs, including on weapons.\nWeapon mechanics such as Demon Mode, hammer charges and Wyvern's Fire keep their effects.")
                if cfg.custom_buff_glow then
                    imgui.indent(INDENT)
                    note("0 removes the glow. Unticked characters keep vanilla glow.")
                    local categories, label_width = {}, 0
                    for _, entry in ipairs({{"self", "Your hunter"}, {"other", "Other hunters"}, {"followers", "Followers"},
                        {"palico", "Palico"}, {"palamute", "Palamute"}}) do
                        local buddy = entry[1] == "palico" or entry[1] == "palamute"
                        if (buddy and caps.buff_buddy) or (not buddy and caps.buff_hunter) then
                            categories[#categories + 1] = entry
                            label_width = math.max(label_width, text_width(entry[2]))
                        end
                    end
                    local start_x = imgui.get_cursor_pos().x
                    local column = text_size("A").y + 2 * PAD_Y + 6 + label_width + 2 * GAP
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
                            local changed, value = imgui.slider_float("##" .. label .. " intensity", cfg[intensity], range[1], range[2], "%.3fx")
                            if changed and settings.finite(value) then actions.change(intensity, math.max(range[1], math.min(range[2], value))) end
                            imgui.end_disabled()
                        elseif cfg["buff_glow_" .. key] then
                            imgui.indent(INDENT); slider(label .. " intensity", intensity, "%.3fx"); imgui.unindent(INDENT)
                        end
                        imgui.end_disabled()
                    end
                    imgui.unindent(INDENT)
                    imgui.spacing()
                end
            else note("Status buff glow is unavailable.") end
            error_message("Status buff glow error", view.buff_glow.error)
        end
        if view.gather_glow then
            heading("Gathering glow")
            if caps.gather_glow then
                toggle("Custom gathering glow", "custom_gather_glow", "Dim the highlight on gathering points and on wildlife that uses the same effect. 0 removes it.\nGuide particles stay visible; other wildlife highlights are unchanged.",
                    function() slider("Gathering glow intensity", "gather_glow_intensity", "%.3fx") end)
            else note("Gathering glow is unavailable.") end
            error_message("Gathering glow error", view.gather_glow.error)
        end
        if view.character_fill then
            heading("Fill light")
            if caps.character_fill then
                toggle("Custom character fill light", "custom_character_fill", "Adjust the soft light the game adds to hunters, Buddies and village NPCs so they stand out from the scenery. Its strength changes with the area and time of day; in some places, such as the Jungle by day, the game already turns it off. 0 removes it.",
                    function() slider("Fill light intensity", "character_fill_intensity", "%.3fx") end)
            else note("Character fill light is unavailable.") end
            error_message("Character fill light error", view.character_fill.error)
        end
        end_section()
    end
end

-- ImGui copies cursor coordinates, so both editor grids can share this vector.
local editor_position
local function editor_at(x,y)
    if not editor_position then editor_position=Vector2f.new(x,y) end
    editor_position.x,editor_position.y=x,y
    imgui.set_cursor_pos(editor_position)
end

-- Environment Profiles --------------------------------------------------
local function draw_environment(cfg, view, actions, caps, counts, tone_off, checkbox, slider)
    if view.environment and section("environment","Environment Profiles",counts.environment,false) then
        local env=view.environment
        local live=cfg.enabled and cfg.environment_profiles and env.available
        -- Use captions when columns do not fit or cursor placement is unavailable.
        local grid=imgui.set_cursor_pos~=nil and imgui.get_cursor_pos~=nil and Vector2f~=nil
        local at=editor_at
        local label_w=0
        for _,control in ipairs(settings.environment_controls) do label_w=math.max(label_w,text_width(control.label)) end
        label_w=label_w+2*GAP
        local combo_w=text_width("Use game fog")+2*PAD_X+text_size("A").y+2*PAD_Y+4
        local function row_label(label,color)
            local p=imgui.get_cursor_pos()
            at(p.x,p.y+PAD_Y);text(label,color)
            at(p.x+label_w,p.y)
            return p.x
        end

        imgui.begin_disabled(not cfg.enabled or not env.available)
        checkbox("Enable Environment Profiles","environment_profiles")
        hint("Use different exposure and fog for each map, area and time of day.","Environment Profiles")
        imgui.end_disabled()
        if env.error then error_message("Location detection error",env.error,"Global settings remain available.") end
        if not env.available then note("Your location can't be detected with this game or REFramework version. Global settings apply.") end
        local transition_hint="Fade exposure and fog smoothly when you change area or time of day within a map. Switches, map loads, preset changes and your own edits apply instantly. 0 turns blending off."
        imgui.begin_disabled(not live)
        caption("Transition duration")
        slider("Environment transition","environment_transition","%.2f s")
        hint(transition_hint,"Transition duration")
        imgui.end_disabled()
        if not live and env.reason then note(env.reason) end

        if live then
            heading("Current location")
            if env.map then
                local time=env.period=="unknown" and "Time unknown" or (env.period=="night" and "Night" or "Day")..(env.time and " "..env.time or "")
                text(settings.environment_map(env.map).label.." · "..(env.area and "Area "..env.area or "Area unknown").." · "..time,petal)
                if env.period=="unknown" then note("Only Any time rules apply until the time of day is known.") end
            else text("Location not detected",muted) end
            if env.reason then note(env.reason) end
            local full=field_width()
            local half=(full-GAP)/2
            local pair=half>=math.max(text_width("Discover map areas"),text_width("Edit rule for here"))+3*PAD_X
            if imgui.button("Discover map areas",{pair and half or full,0}) then actions.refresh_environment() end
            hint("Find the areas of the current map and update your location. The list is remembered between sessions.\nYour area is where your hunter is, even with a free camera. One area can include both caves and outdoor scenery.","Discover map areas")
            if pair then imgui.same_line() end
            imgui.begin_disabled(env.map==nil)
            if imgui.button("Edit rule for here",{pair and half or full,0}) then target_location(env);environment_target_chosen=true end
            hint("Point the rule editor at this map, area and time. Widen Area or Time in the editor to cover more of the map.","Edit rule for here")
            imgui.end_disabled()
            if env.areas then
                error_message("Area discovery error",env.areas.error)
                if env.areas.discovery_note then note(env.areas.discovery_note) end
            end
            imgui.spacing()
            local values,applied=env.effective or cfg,0
            local value_w=0
            for _,control in ipairs(settings.environment_controls) do
                if env.sources and env.sources[control.key] and caps[control.cap] then
                    value_w=math.max(value_w,text_width(control_value(control,values)))
                end
            end
            for _,control in ipairs(settings.environment_controls) do
                local source=env.sources and env.sources[control.key]
                if source and caps[control.cap] then
                    applied=applied+1
                    local value=control_value(control,values)
                    local where=source_label(source)
                    local p=grid and imgui.get_cursor_pos()
                    if grid and full>=label_w+value_w+2*GAP+text_width(where) then
                        at(p.x,p.y);text(control.label)
                        at(p.x+label_w,p.y);text(value,petal)
                        at(p.x+label_w+value_w+2*GAP,p.y);text(where,muted)
                    else text(control.label..": "..value.." ("..where..")") end
                end
            end
            note(applied==0 and "Global settings apply to every control." or "Other controls use your global settings.")
            if env.transition then note("Transition in progress.") end
        end

        local keys=saved_environment_rules(cfg)
        heading(#keys>0 and "Saved rules  ("..#keys..")" or "Saved rules")
        if #keys==0 then note("No saved rules yet. Changing a control in the rule editor creates one.") end
        local applying={}
        for _,key in ipairs(env.active or {}) do applying[key]=true end
        local editing=live and settings.environment_maps[environment_map].id..":"..environment_area..":"..environment_period_ids[environment_period]
        local small_button=imgui.small_button or imgui.button
        local previous_map
        local box=text_size("A").y+2*PAD_Y+6
        local row_w=field_width()
        local edit_w,delete_w=text_width("Edit")+2*PAD_X,text_width("Delete")+2*PAD_X
        imgui.begin_disabled(not live)
        for _,key in ipairs(keys) do
            local map,area,period=settings.environment_key(key)
            local rule=cfg.environment_rules[key]
            if map~=previous_map then
                if previous_map then imgui.spacing() end
                text(settings.environment_map(map).label..(map==env.map and live and "  (current map)" or ""),muted)
                previous_map=map
            end
            imgui.push_id(key)
            local on=rule.enabled~=false
            local label=target_label(area,period)
            -- Highlight rules for the current location and dim disabled ones.
            local tint=on and applying[key] and live and petal or not on and faint or nil
            local tinted=tint and imgui.push_style_color~=nil and imgui.pop_style_color~=nil and Vector4f~=nil
            local p=grid and imgui.get_cursor_pos()
            if tinted then imgui.push_style_color(0,Vector4f.new((tint&255)/255,((tint>>8)&255)/255,((tint>>16)&255)/255,1)) end
            local changed,value=imgui.checkbox(label,on)
            if tinted then imgui.pop_style_color(1) end
            if changed then
                local copy={};for name,stored in pairs(rule) do copy[name]=stored end
                copy.enabled=value;actions.environment_rule(key,copy)
            end
            hint(applying[key] and live and "This rule applies to your current location. Untick to turn it off without deleting it."
                or "Untick to turn this rule off without deleting it.")
            local action_w=key==editing and text_width("Editing") or edit_w
            local right=grid and row_w>=text_width(label)+box+action_w+delete_w+3*GAP
            if right then imgui.same_line();at(p.x+row_w-action_w-delete_w-GAP,p.y) end
            if key==editing then
                text("Editing",petal)
                imgui.same_line()
                if right then at(p.x+row_w-delete_w,p.y) end
            else
                if small_button("Edit") then
                    environment_map=environment_map_indices[map];environment_area=area
                    environment_period=period=="day" and 2 or period=="night" and 3 or 1
                    environment_target_chosen=true
                end
                hint("Open this rule in the rule editor.")
                imgui.same_line()
            end
            if small_button("Delete") then actions.environment_rule(key,nil) end
            hint("Delete this rule from your current settings. Custom presets keep their saved copies.")
            imgui.indent(box);text(rule_summary(rule),on and muted or faint);imgui.unindent(box)
            imgui.pop_id()
        end
        imgui.end_disabled()

        if live then

            -- Rule editor -------------------------------------------------------
            heading("Rule editor")
            if not environment_target_chosen and env.map then target_location(env);environment_target_chosen=true end
            local full=field_width()
            local p=grid and imgui.get_cursor_pos()
            local options
            local map_w=math.floor((full-2*GAP)*0.40)
            local area_w=math.floor((full-2*GAP)*0.32)
            local time_w=full-2*GAP-map_w-area_w
            local area_hint="Only detected areas are listed. Discover map areas refreshes the area list and your location. Areas not loaded by the game may appear after you visit them."
            if grid and full>=330 then
                local x1,x2=p.x+map_w+GAP,p.x+map_w+area_w+2*GAP
                at(p.x,p.y);text("Map",muted);at(x1,p.y);text("Area",muted);at(x2,p.y);text("Time",muted)
                local y=imgui.get_cursor_pos().y
                at(p.x,y);imgui.set_next_item_width(map_w)
                local changed,value=imgui.combo("##Map",environment_map,environment_map_labels)
                if changed then environment_map=value;environment_area="*";environment_target_chosen=true end
                options=area_choices(env,settings.environment_maps[environment_map].id)
                at(x1,y);imgui.set_next_item_width(area_w)
                changed,value=imgui.combo("##Area",options.indices[environment_area],options.labels)
                if changed then environment_area=options.ids[value] or "*";environment_target_chosen=true end
                hint(area_hint,"Area")
                at(x2,y);imgui.set_next_item_width(time_w)
                changed,value=imgui.combo("##Time",environment_period,environment_period_labels)
                if changed then environment_period=value;environment_target_chosen=true end
            else
                local changed,value=combo("Map",environment_map,environment_map_labels)
                if changed then environment_map=value;environment_area="*";environment_target_chosen=true end
                options=area_choices(env,settings.environment_maps[environment_map].id)
                changed,value=combo("Area",options.indices[environment_area],options.labels)
                if changed then environment_area=options.ids[value] or "*";environment_target_chosen=true end
                hint(area_hint,"Area")
                changed,value=combo("Time",environment_period,environment_period_labels)
                if changed then environment_period=value;environment_target_chosen=true end
            end
            local map=settings.environment_maps[environment_map].id
            local area=environment_area
            local period=environment_period_ids[environment_period]
            local key=map..":"..area..":"..period
            local rule=cfg.environment_rules[key] or {}
            local listed=env.areas and env.areas.maps[map]
            local verified=area=="*" or (listed and listed.indices[area]~=nil) or (env.map==map and env.area==area)
            local unverified=not verified and not next(rule)
            local here=env.map==map and (area=="*" or area==env.area) and (period=="any" or period==env.period)
            local inherited,inherited_sources=settings.environment_resolve(cfg,{map=map,area=area~="*" and area or nil,period=period})
            local function change_rule(changes,remove)
                local copy={}
                for name,stored in pairs(cfg.environment_rules[key] or {}) do copy[name]=stored end
                for _,name in ipairs(remove or {}) do copy[name]=nil end
                for name,stored in pairs(changes) do copy[name]=stored end
                actions.environment_rule(key,copy)
                rule=cfg.environment_rules[key] or {}
                unverified=not verified and not next(rule)
            end
            imgui.spacing()
            if unverified then note("This area has not been detected. Visit it before creating a new rule. Existing saved rules can still be edited or deleted.")
            elseif rule.enabled==false then note("Rule turned off."..(here and " It covers your current location." or ""))
            elseif here then note("Covers your current location.")
            elseif env.map then note("Not your current location. Changes show once you are there.") end
            imgui.push_id("environment_editor")
            imgui.push_id(key)
            imgui.begin_disabled(unverified)
            full=field_width()
            local copy_w,clear_w=text_width("Copy global")+3*PAD_X,text_width("Clear rule")+3*PAD_X
            local q=grid and imgui.get_cursor_pos()
            local inline=grid and full>=text_width("Rule enabled")+box+copy_w+clear_w+3*GAP
            if next(rule) then
                local changed,value=imgui.checkbox("Rule enabled",rule.enabled~=false)
                if changed then change_rule({enabled=value}) end
                hint("Turn this rule off without deleting it.")
                if inline then imgui.same_line() end
            elseif inline then at(q.x,q.y+PAD_Y);text("Not saved yet",faint);hint("Changing any control below saves this rule.") end
            if inline then at(q.x+full-copy_w-clear_w-GAP,q.y) end
            if imgui.button("Copy global",{inline and copy_w or full,0}) then
                actions.environment_rule(key,settings.environment_snapshot(cfg));rule=cfg.environment_rules[key] or {}
            end
            hint("Copy all global exposure and fog controls into this rule, including overrides that are off. Future global edits will not change this rule.","Copy global")
            if inline then imgui.same_line() end
            imgui.begin_disabled(not next(rule))
            if imgui.button("Clear rule",{inline and clear_w or full,0}) then actions.environment_rule(key,nil);rule={};unverified=not verified end
            hint("Delete this rule. Every control returns to Inherit.")
            imgui.end_disabled()
            imgui.end_disabled()
            imgui.spacing()
            note("Inherit uses the value on the right, from a broader rule or your global settings.")
            hint("For each control, the most specific rule wins:\n1. Area + Day or Night\n2. Area + Any time\n3. All areas + Day or Night\n4. All areas + Any time\n5. Global settings","Priority")

            local editor_width=available_width()
            local columns=grid and editor_width>=label_w+combo_w+140
            local function rule_slider(id,name,format,x)
                local range=settings.ranges[name]
                local low,high=range[1],range[2]
                if name=="far_fog_end" then low=math.max(low,rule.far_fog_range or inherited.far_fog_range) end
                if name=="far_fog_range" then high=math.min(high,rule.far_fog_end or inherited.far_fog_end) end
                if x then at(x,imgui.get_cursor_pos().y) end
                imgui.set_next_item_width(x and full-label_w or field_width())
                local edited,new=imgui.slider_float("##"..id,rule[name] or inherited[name],low,high,format or "%.3f")
                if edited and settings.finite(new) then change_rule({[name]=math.max(low,math.min(high,new))}) end
            end
            local previous_section
            for _,control in ipairs(settings.environment_controls) do
                if caps[control.cap] then
                    if previous_section~=control.section then
                        subheading(control.section=="exposure" and "Exposure" or "Fog")
                        if control.section=="exposure" and tone_off then warning("Enable tonemapping in Experimental to apply exposure rules.") end
                        if control.section=="fog" and inherited.disable_fog then note("Fog is disabled here by "..source_label(inherited_sources.disable_fog)..". Fog values below are suspended.") end
                        previous_section=control.section
                    end
                    imgui.begin_disabled(unverified or (control.section=="exposure" and tone_off))
                    local mode=rule[control.key]==nil and 1 or rule[control.key]==false and 2 or 3
                    local set=mode~=1
                    local aside=mode==1 and control_value(control,inherited).." · "..source_label(inherited_sources[control.key])
                        or mode==2 and #control.values>0 and "Vanilla" or nil
                    local aside_color=mode==1 and inherited_sources[control.key] and muted or faint
                    local x,changed,value
                    if columns then
                        x=row_label(control.label,set and petal or nil)
                        imgui.set_next_item_width(combo_w)
                        changed,value=imgui.combo("##"..control.label,mode,control.choices or environment_mode_choices)
                    else
                        local fw,q=field_width(),grid and imgui.get_cursor_pos()
                        text(control.label,set and petal or muted)
                        if aside and grid and fw>=text_width(control.label)+GAP+text_width(aside) then
                            imgui.same_line();at(q.x+fw-text_width(aside),q.y);text(aside,aside_color);aside=nil
                        end
                        imgui.set_next_item_width(fw)
                        changed,value=imgui.combo("##"..control.label,mode,control.choices or environment_mode_choices)
                    end
                    if changed then
                        if value==1 then
                            local remove={control.key};for _,name in ipairs(control.values) do remove[#remove+1]=name end
                            change_rule({},remove)
                        else
                            local changes={[control.key]=value==3}
                            for _,name in ipairs(control.values) do changes[name]=rule[name] or inherited[name] end
                            change_rule(changes)
                        end
                    end
                    hint(control.key=="disable_fog" and "Use game fog keeps fog on for this rule, even when Disable fog is on elsewhere. Density, distance and color follow their own settings."
                        or control.key=="fixed_exposure" and "Automatic leaves the game's exposure mode intact. Fixed stops automatic adaptation. Inherit uses a broader rule or your global settings."
                        or "Inherit uses a broader rule or your global settings. Off suspends this control's override here. Custom applies the values below.",control.label)
                    if aside then
                        if columns and editor_width-label_w-combo_w-GAP>=text_width(aside) then imgui.same_line();text(aside,aside_color)
                        else
                            if columns then at(x+label_w,imgui.get_cursor_pos().y) end
                            text(aside,aside_color)
                        end
                    end
                    if rule[control.key]==true and #control.values>0 then
                        local column=columns and x+label_w or nil
                        if not columns then imgui.indent(INDENT) end
                        if control.color then
                            if column then at(column,imgui.get_cursor_pos().y) end
                            imgui.set_next_item_width(column and full-label_w or field_width())
                            local edited,new=imgui.color_edit3("##"..control.label.." RGB",
                                Vector3f.new(rule[control.values[1]],rule[control.values[2]],rule[control.values[3]]),0)
                            if edited and new and settings.finite(new.x) and settings.finite(new.y) and settings.finite(new.z) then
                                change_rule({[control.values[1]]=new.x,[control.values[2]]=new.y,[control.values[3]]=new.z})
                            end
                        elseif control.key=="custom_far_fog" then
                            rule_slider("Far fog end distance","far_fog_end","End  %.2f",column)
                            hint("Distance where the transition to distant fog finishes, in game units.")
                            rule_slider("Far fog transition width","far_fog_range","Width  %.2f",column)
                            hint("Length of the transition, in game units. It cannot exceed the end distance.")
                        else
                            rule_slider(control.key=="custom_ev" and "Exposure" or control.label.." value",control.values[1],control.key=="custom_ev" and "%+.3f EV" or control.format,column)
                        end
                        if not columns then imgui.unindent(INDENT) end
                        imgui.spacing()
                    end
                    imgui.end_disabled()
                end
            end
            imgui.pop_id();imgui.pop_id()
        end
        end_section()
    end
end

-- Camera controls -------------------------------------------------------
local function draw_camera(cfg, view, actions, caps, counts, slider, toggle)
    if section("camera", "Camera", counts.camera, false) then
        if not caps.fov and not caps.camera_distance and not caps.lower_camera_curve then note("Camera options are unavailable with the current game version.")
        else
            note("Camera settings save automatically and are independent of all presets.")
            local function camera_controls(key,label,global_label,description,format,info)
                toggle(label,"custom_"..key,description)
                if not cfg["custom_"..key] then return end
                imgui.indent(INDENT)
                toggle(global_label,key.."_global_enabled",
                    "Use this value in every recognized gameplay situation set to Global. Custom and Vanilla choices take priority.",function()
                    slider(global_label.." value",key.."_global",format)
                end)
                subsection("Situation overrides###"..key.."_situations",false,function()
                    note("Global follows the value above, or vanilla when it is off. Vanilla keeps the game's value. Custom uses this situation's slider.")
                    for _,context in ipairs(settings.fov_contexts) do
                        if info and info.context==context.id and caps.fov_contexts and caps.fov_contexts[context.id] then
                            imgui.spacing();note("Current camera situation: "..context.label)
                        end
                    end
                    imgui.begin_disabled(not cfg.enabled)
                    local grid=imgui.set_cursor_pos~=nil and imgui.get_cursor_pos~=nil and Vector2f~=nil
                    local at=editor_at
                    local label_w=0
                    for _,context in ipairs(settings.fov_contexts) do
                        if caps.fov_contexts and caps.fov_contexts[context.id] then label_w=math.max(label_w,text_width(context.label)) end
                    end
                    label_w=label_w+2*GAP
                    local combo_w=text_width("Vanilla")+2*PAD_X+text_size("A").y+2*PAD_Y+4
                    local full=field_width()
                    local columns=grid and full>=label_w+combo_w+140
                    local previous
                    for _,context in ipairs(settings.fov_contexts) do
                        if caps.fov_contexts and caps.fov_contexts[context.id] then
                            if previous~=context.section then subheading(context.section);previous=context.section end
                            local prefix=key.."_"..context.id
                            local id=context.label..(key=="fov" and " field of view" or " camera distance")
                            local mode=cfg[prefix.."_mode"]
                            local p=grid and imgui.get_cursor_pos()
                            if columns then
                                at(p.x,p.y+PAD_Y);text(context.label,mode~=0 and petal or nil)
                                at(p.x+label_w,p.y);imgui.set_next_item_width(combo_w)
                            else
                                text(context.label,mode~=0 and petal or muted)
                                imgui.set_next_item_width(field_width())
                            end
                            local changed,value=imgui.combo("##"..id.." mode",mode+1,settings.camera_modes)
                            if changed then actions.change(prefix.."_mode",value-1);mode=cfg[prefix.."_mode"] end
                            local aside=mode==0 and cfg[key.."_global_enabled"] and string.format(format,cfg[key.."_global"]).." · Global"
                                or mode~=2 and (key=="fov" and "Vanilla" or "Game value") or nil
                            if aside then
                                if columns and full-label_w-combo_w-GAP>=text_width(aside) then imgui.same_line()
                                elseif columns then at(p.x+label_w,imgui.get_cursor_pos().y) end
                                text(aside,mode==0 and cfg[key.."_global_enabled"] and muted or faint)
                            end
                            if mode==2 then
                                if columns then at(p.x+label_w,imgui.get_cursor_pos().y) else imgui.indent(INDENT) end
                                slider(id,prefix,format)
                                if not columns then imgui.unindent(INDENT) end
                                imgui.spacing()
                            end
                        end
                    end
                    imgui.end_disabled()
                end)
                error_message(label.." adjustment error",info and info.error)
                imgui.unindent(INDENT)
                imgui.spacing()
            end
            if caps.fov then
                heading("Field of view")
                camera_controls("fov","Custom field of view","Global field of view",
                    "Adjust the gameplay camera's base vertical field of view (FOV), in degrees. The game's own zoom effects still apply. Title screens, cutscenes and other camera types keep their framing.","%.1f deg",view.fov)
            end
            if caps.camera_distance or caps.lower_camera_curve then heading("Distance") end
            if caps.lower_camera_curve then
                toggle("Use Lower camera curve","camera_distance_lower_curve",
                    "Bring the camera closer at the low end of the game's Camera Distance option, on foot, on a Palamute and while Wyvern Riding. On foot, it also sits lower. While you aim a Wiredash, the camera's pivot moves to the side so your hunter blocks less of the reticle. Custom distance multipliers apply on top.")
                error_message("Camera curve error",view.camera_curve and view.camera_curve.error)
            end
            if caps.camera_distance then
                camera_controls("camera_distance","Custom camera distance","Global camera distance",
                    "Move the gameplay camera closer or farther. 1.00x keeps the game's distance, including your in-game camera setting. Camera height follows the game's own curve where supported, and walls still push the camera in.","%.2fx",view.camera_distance)
            end
        end
        end_section()
    end
end

-- Experimental controls -------------------------------------------------
local function draw_advanced(cfg, caps, counts, tone_off, toggle)
    if section("advanced", "Experimental", counts.advanced, false) then
        if caps.tonemapping then
            toggle("Disable tonemapping", "disable_tonemapping", "Bypass the whole tonemapping stage and the effects inside it.")
            if cfg.enabled and tone_off then warning("Sharpening, contrast, exposure and LUT replacement are suspended while tonemapping is disabled.")
            else note("Bypasses the entire tonemapping stage. Sharpening, contrast, exposure and LUT replacement stop working while it is on.") end
        else note("No experimental options are available with the current game version.") end
        end_section()
    end
end

function M.draw(cfg, view, actions)
    if not imgui.tree_node("Rise Rehydrated") then return end
    text_cache=body_text
    refresh_text_cache(body_text)
    imgui.push_id("RiseRehydrated")
    local style_vars, style_colors = push_theme()
    local caps, counts, tone_off = view.caps, active_counts(cfg, view), cfg.disable_tonemapping
    local slot_count = settings.preset_slots

    local controls=controls_for(cfg,actions)
    local checkbox,slider,color,toggle,shadow_fields=controls.checkbox,controls.slider,controls.color,controls.toggle,controls.shadow_fields

    title(view.version)
    checkbox("Enable mod", "enabled")
    hint("Turn off to suspend every override and see the game's own visuals. Your settings and presets are kept.", "Enable mod")
    note(cfg.enabled and "Changes save automatically. Hover an option for details."
        or "Mod disabled. Every override is suspended and your settings are kept.")
    if view.notice then text(view.notice, view.notice_error and red or petal) end
    imgui.spacing()

    draw_presets(view, actions, slot_count)
    draw_color(cfg, view, actions, caps, counts, tone_off, toggle)
    draw_image(cfg, view, actions, caps, counts, tone_off, slider, toggle)
    draw_atmosphere(cfg, view, caps, counts, slider, color, toggle)
    draw_shadows(cfg, view, actions, caps, counts, slider, toggle, shadow_fields)
    draw_glow(cfg, view, actions, caps, counts, checkbox, slider, toggle)
    draw_environment(cfg, view, actions, caps, counts, tone_off, checkbox, slider)
    draw_camera(cfg, view, actions, caps, counts, slider, toggle)
    draw_advanced(cfg, caps, counts, tone_off, toggle)

    if style_colors > 0 then imgui.pop_style_color(style_colors) end
    if style_vars > 0 then imgui.pop_style_var(style_vars) end
    imgui.pop_id(); imgui.tree_pop()
end
return M
