-- Public UI, using REFramework's documented ImGui bindings.
local settings = require("RiseRehydrated/settings")
local M = {}
local selected_slot, preset_name = 1, nil
local first_draw = true
local accent, muted = 0xFF72CEC3, 0xFFAAAAAA

local function hint(text)
    if imgui.is_item_hovered() then
        imgui.begin_tooltip();imgui.text(text);imgui.end_tooltip()
    end
end
local function section(name, open, body)
    if first_draw then imgui.set_next_item_open(open, 2) end -- ImGuiCond.Once
    if imgui.collapsing_header(name) then
        imgui.indent(10);imgui.spacing()
        body()
        imgui.spacing();imgui.unindent(10)
    end
    imgui.spacing()
end

function M.draw(cfg, view, actions)
    if not imgui.tree_node("Rise Rehydrated") then return end
    imgui.push_id("RiseRehydrated")
    imgui.text_colored("RISE REHYDRATED", accent)
    imgui.same_line();imgui.text_colored("1.0", muted)
    imgui.text_colored("Make the view your own.", muted)
    imgui.spacing()
    local function checkbox(label,key)
        local changed,value=imgui.checkbox(label,cfg[key])
        if changed then actions.change(key,value) end
    end
    local function slider(label,key)
        local range=settings.ranges[key]
        local lo,hi=range[1],range[2]
        if key=="min_brightness" then hi=math.min(hi,cfg.max_brightness-0.001) end
        if key=="max_brightness" then lo=math.max(lo,cfg.min_brightness+0.001) end
        local changed,value=imgui.slider_float(label,cfg[key],lo,hi,"%.3f")
        if changed and settings.finite(value) then actions.change(key,math.max(lo,math.min(hi,value))) end
    end
    checkbox("Enable mod","enabled")
    imgui.spacing();imgui.separator();imgui.spacing()
    imgui.push_item_width(230)

    section("Presets",true,function()
        if imgui.button("Vanilla",{100,0}) then actions.apply_builtin("Vanilla") end
        hint("Restore the game's settings. All overrides off.")
        imgui.same_line()
        if imgui.button("Vanilla+",{100,0}) then actions.apply_builtin("Vanilla+") end
        hint("No camera fading or sharpening, with a subtle brightness adjustment.")
        imgui.same_line()
        if imgui.button("Realistic",{100,0}) then actions.apply_builtin("Realistic") end
        hint("A more realistic exposure where nights feel like nights. Unlit caves can become much darker, which may not suit every gameplay style.")
        imgui.spacing()
        if imgui.tree_node("Custom presets") then
            local labels={}
            for i=1,3 do labels[i]="Slot "..i.." - "..(view.slots[i] and view.slots[i].name or "Empty") end
            local changed,index=imgui.combo("Slot",selected_slot,labels)
            if changed then selected_slot=index;preset_name=nil end
            local slot=view.slots[selected_slot]
            if preset_name==nil then preset_name=slot and slot.name or "Custom "..selected_slot end
            local edited,name=imgui.input_text("Name",preset_name)
            if edited then preset_name=name end
            if imgui.button(slot and "Overwrite custom preset" or "Save custom preset") then
                actions.save_slot(selected_slot,preset_name)
                preset_name=settings.clean_name(preset_name)
            end
            imgui.same_line();imgui.begin_disabled(not slot)
            if imgui.button("Load") then actions.load_slot(selected_slot) end
            imgui.same_line()
            if imgui.button("Clear") then actions.delete_slot(selected_slot);preset_name=nil end
            imgui.end_disabled()
            imgui.text_colored("Three slots. Saving captures all current settings.",muted)
            imgui.tree_pop()
        end
        if view.notice then imgui.text(view.notice) end
    end)

    imgui.begin_disabled(not cfg.enabled)
    section("Camera fading",true,function()
        if view.caps.scenery then
            checkbox("Disable scenery camera fade","disable_scenery_fade")
            hint("Keeps scenery visible near the camera.")
        else imgui.text_colored("Scenery camera fade is unavailable.",muted) end
    end)
    section("Image",true,function()
        if cfg.disable_tonemapping then imgui.text_colored("ToneMapping is off. Image controls are suspended.",muted) end
        imgui.begin_disabled(cfg.disable_tonemapping)
        if view.caps.sharpness then
            checkbox("Custom sharpening","custom_sharpness")
            if cfg.custom_sharpness then slider("Sharpness","sharpness") end
        end
        if view.caps.contrast then
            checkbox("Custom contrast","custom_contrast")
            if cfg.custom_contrast then slider("Contrast","contrast") end
        end
        if view.caps.exposure then
            checkbox("Custom exposure (EV)","custom_ev")
            if cfg.custom_ev then slider("Exposure","ev") end
        end
        if view.caps.exposure_mode then
            local changed,value=imgui.combo("Exposure mode",cfg.fixed_exposure and 2 or 1,{"Automatic","Fixed"})
            if changed then actions.change("fixed_exposure",value==2) end
        end
        imgui.end_disabled()
    end)
    section("SDR display",false,function()
        local sdr=view.hdr=="SDR"
        imgui.text_colored(sdr and "Adjustments also affect the interface." or "SDR controls are suspended in HDR or unknown display mode.",muted)
        imgui.begin_disabled(not sdr)
        if view.caps.gamma then
            checkbox("Custom SDR gamma","custom_gamma")
            if cfg.custom_gamma then slider("Gamma","gamma") end
        end
        if view.caps.brightness then
            checkbox("Custom SDR brightness","custom_brightness")
            if cfg.custom_brightness then
                slider("Min brightness","min_brightness")
                slider("Max brightness","max_brightness")
            end
        end
        imgui.end_disabled()
    end)
    section("Advanced",false,function()
        if view.caps.tonemapping then
            checkbox("EXPERIMENTAL: disable tonemapping","disable_tonemapping")
            hint("Disables the whole stage, including sharpening and other effects.")
        end
    end)
    imgui.end_disabled()
    imgui.pop_item_width();imgui.pop_id();imgui.tree_pop()
    first_draw=false
end
return M
