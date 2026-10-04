-- Settings and complete preset snapshots. No compatibility conversions.
local M = {}
M.lut_replacements = {
    {id="neutral",label="Neutral",path="systems/rendering/ColorCubeLinear.tex"},
    {id="boost_subtle",label="Color boost - Subtle",path="rise_rehydrated/lut/ColorBoost_010.tex"},
    {id="boost_medium",label="Color boost - Medium",path="rise_rehydrated/lut/ColorBoost_025.tex"},
    {id="boost_strong",label="Color boost - Strong",path="rise_rehydrated/lut/ColorBoost_050.tex"},
}
local replacements_by_id={}
for _,replacement in ipairs(M.lut_replacements) do replacements_by_id[replacement.id]=replacement end
function M.lut_replacement(id) return replacements_by_id[id] end
local defaults = {
    enabled=true, disable_tonemapping=false, neutral_luts=false, lut_all_slots=true,
    lut_path_rules=false, lut_color_boost=0,
    custom_contrast=false, contrast=1, custom_ev=false, ev=0,
    fixed_exposure=false, custom_gamma=false, gamma=1,
    custom_brightness=false, min_brightness=0, max_brightness=1,
    custom_sharpness=false, sharpness=0,
    disable_scenery_fade=true,
    custom_buff_glow=false,
    buff_glow_self=true, buff_glow_other=true, buff_glow_followers=true, buff_glow_palico=true, buff_glow_palamute=true,
    buff_self_intensity=0, buff_other_intensity=0, buff_followers_intensity=0, buff_palico_intensity=0, buff_palamute_intensity=0,
    custom_gather_glow=false, gather_glow_intensity=0,
    custom_shadow_resolution=false, shadow_resolution=2048,
    custom_shadow_variance=false, shadow_variance=0.0003,
    disable_bloom=false, custom_bloom_intensity=false, bloom_intensity=1,
    custom_bloom_threshold=false, bloom_threshold=1,
    disable_fog=false, custom_fog_density=false, fog_density=1,
    custom_fog_opacity=false, fog_opacity=1, custom_fog_distance=false, fog_distance=0,
    custom_far_fog=false, far_fog_end=100, far_fog_range=50,
    custom_fog_color=false, fog_red=1, fog_green=1, fog_blue=1,
    custom_far_fog_color=false, far_fog_red=1, far_fog_green=1, far_fog_blue=1,
}
M.ranges = {
    contrast={0,5}, ev={-5,5}, gamma={0.1,4.999},
    min_brightness={-0.999,0.999}, max_brightness={0.01,4.999},
    sharpness={0,1}, lut_color_boost={0,#M.lut_replacements-1},
    gather_glow_intensity={0,1}, shadow_resolution={384,4096}, shadow_variance={0.0001,0.0015},
    buff_self_intensity={0,1},buff_other_intensity={0,1},buff_followers_intensity={0,1},
    buff_palico_intensity={0,1},buff_palamute_intensity={0,1},
    bloom_intensity={0,2}, bloom_threshold={0,5},
    fog_density={0,2}, fog_opacity={0,1}, fog_distance={0,10000},
    far_fog_end={0.01,10000}, far_fog_range={0.01,10000},
    fog_red={0,1}, fog_green={0,1}, fog_blue={0,1},
    far_fog_red={0,1}, far_fog_green={0,1}, far_fog_blue={0,1},
}
function M.finite(value)
    return type(value)=="number" and value==value and math.abs(value)<math.huge
end
function M.lut_slot_key(key)
    if type(key)~="string" then return false end
    if key:match("^cube[0-2]$") then return true end
    local index=key:match("^element(%d+)$")
    return index~=nil and tonumber(index)<512 and tostring(tonumber(index))==index
end
function M.lut_path(value)
    if type(value)~="string" or #value==0 or #value>512 or value:find("[%c:]") then return nil end
    local path=value:gsub("\\","/"):gsub("/+","/"):lower():gsub("^natives/stm/",""):gsub("%.tex%.%d+$",".tex")
    if path:sub(1,1)=="/" or not path:match("%.tex$") then return nil end
    for part in path:gmatch("[^/]+") do if part=="." or part==".." then return nil end end
    return path
end
function M.sanitize(input)
    input=type(input)=="table" and input or {}
    local out={}
    for key, default in pairs(defaults) do
        local value=input[key]
        if type(default)=="boolean" then
            if type(value)=="boolean" then out[key]=value else out[key]=default end
        else
            local range=M.ranges[key]
            out[key]=M.finite(value) and math.max(range[1],math.min(range[2],value)) or default
        end
    end
    out.lut_slots={}
    if type(input.lut_slots)=="table" then
        for key,value in pairs(input.lut_slots) do
            if M.lut_slot_key(key) and type(value)=="boolean" then out.lut_slots[key]=value end
        end
    end
    out.lut_color_boost=math.floor(out.lut_color_boost)
    local resolutions={[384]=true,[512]=true,[768]=true,[1024]=true,[2048]=true,[4096]=true}
    if not resolutions[out.shadow_resolution] then out.shadow_resolution=2048 end
    out.lut_rules={}
    if type(input.lut_rules)=="table" then
        for key,value in pairs(input.lut_rules) do
            local path=M.lut_path(key)
            if path and (value=="vanilla" or replacements_by_id[value]) then out.lut_rules[path]=value end
        end
    end
    if out.min_brightness>out.max_brightness-0.001 then
        out.min_brightness,out.max_brightness=0,1
    end
    out.far_fog_range=math.min(out.far_fog_range,out.far_fog_end)
    return out
end
function M.defaults() return M.sanitize(nil) end
function M.apply(cfg,input)
    local clean=M.sanitize(input)
    for key in pairs(cfg) do cfg[key]=nil end
    for key,value in pairs(clean) do cfg[key]=value end
    return cfg
end
-- LUT overrides shared by Vanilla+ and Realistic, tuned per area in game. ColorCube 0-2
-- are deselected; additional slots retain the normal selection behavior.
local PRESET_LUT_RULES={
    ["stage/m01/other/lut/m01_colorcubelinear.tex"]="neutral",
    ["stage/m01/other/lut/m01_colorcubelinear1.tex"]="neutral",
    ["stage/m03/other/lut/m03_colorcubelinear1.tex"]="boost_medium",
    ["stage/m05/other/lut/m05_colorcubelinear_night.tex"]="boost_medium",
    ["stage/m22/other/lut/m22_colorcubelinear.tex"]="boost_subtle",
    ["stage/m32/other/lut/m32_day_colorcube_00.tex"]="boost_strong",
    ["stage/m41/other/lut/m41_night_colorcube_01.tex"]="neutral",
    ["stage/m41/other/lut/m41_night_colorcube_02.tex"]="neutral",
    ["stage/v01/a00/other/lut/v01a00_colorcubelinear.tex"]="neutral",
    ["stage/v01/a02/other/lut/v01a02_colorcubelinear.tex"]="neutral",
}
function M.builtin(name)
    if name~="Vanilla" and name~="Vanilla+" and name~="Realistic [WIP]" then return nil end
    local out=M.defaults()
    out.disable_scenery_fade=name~="Vanilla"
    if name=="Vanilla" then return out end
    out.custom_sharpness=true;out.sharpness=0.1
    out.custom_contrast=true;out.contrast=1
    out.fixed_exposure=false
    out.custom_shadow_variance=true;out.shadow_variance=0.0007
    out.neutral_luts=true;out.lut_color_boost=0
    out.lut_all_slots=false;out.lut_slots={cube0=false,cube1=false,cube2=false}
    out.lut_path_rules=true;out.lut_rules={}
    for path,rule in pairs(PRESET_LUT_RULES) do out.lut_rules[path]=rule end
    if name=="Vanilla+" then
        out.custom_gamma=true;out.gamma=1.1
    else
        out.custom_ev=true;out.ev=1
        out.custom_bloom_threshold=true;out.bloom_threshold=1.5
        out.custom_fog_density=true;out.fog_density=1.2
        out.custom_far_fog=true;out.far_fog_end=1000;out.far_fog_range=1000
        out.custom_buff_glow=true -- Every category stays ticked at intensity 0.
        out.custom_gather_glow=true;out.gather_glow_intensity=0
    end
    return M.sanitize(out)
end
function M.clean_name(name)
    if type(name)~="string" then return "Custom preset" end
    name=name:gsub("[%c#]",""):match("^%s*(.-)%s*$")
    if name=="" or not utf8.len(name) then return "Custom preset" end
    name=name:sub(1,32)
    while not utf8.len(name) do name=name:sub(1,-2) end
    return name
end
M.preset_slots=5
function M.sanitize_slots(input)
    local out={}
    if type(input)~="table" then return out end
    for i=1,M.preset_slots do
        local slot=input[i] or input[tostring(i)]
        if type(slot)=="table" and type(slot.settings)=="table" then
            out[i]={name=M.clean_name(slot.name),settings=M.sanitize(slot.settings)}
        end
    end
    return out
end
return M
