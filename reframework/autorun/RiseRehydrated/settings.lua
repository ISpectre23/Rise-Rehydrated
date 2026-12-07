-- LUT identities ------------------------------------------------------------
local M = {}
M.lut_replacements = {
    {id="neutral",label="Neutral",path="systems/rendering/ColorCubeLinear.tex"},
    {id="boost_subtle",label="Color boost - Subtle",path="rise_rehydrated/lut/ColorBoost_010.tex"},
    {id="boost_medium",label="Color boost - Medium",path="rise_rehydrated/lut/ColorBoost_025.tex"},
    {id="boost_strong",label="Color boost - Strong",path="rise_rehydrated/lut/ColorBoost_050.tex"},
}
local replacements_by_id={}
for _,replacement in ipairs(M.lut_replacements) do replacements_by_id[replacement.id]=replacement end
M.custom_lut_root="rise_rehydrated/custom_lut/"
function M.lut_replacement(id)
    local included=replacements_by_id[id]
    if included then return included end
    local custom=M.custom_lut_id(id)
    if custom then
        local relative=custom:sub(8)
        return {id=custom,path=M.custom_lut_root..relative,custom=true,
            label="Custom - "..relative:sub(1,-5):gsub("#","")}
    end
end
function M.global_lut(cfg)
    return M.lut_replacement(cfg.lut_custom)
        or M.lut_replacements[(cfg.lut_color_boost or 0)+1] or M.lut_replacements[1]
end

-- Shadow tweaks -------------------------------------------------------------
-- Editing ranges do not constrain the original values restored to each light.
M.shadow_controls={
    {id="distance_near",property="Partition",axis="x",kind="distances",default=8,range={0,100000}},
    {id="distance_mid",property="Partition",axis="y",kind="distances",default=24,range={0,100000}},
    {id="distance_far",property="Partition",axis="z",kind="distances",default=64,range={0,100000}},
    {id="distance_end",property="Partition",axis="w",kind="distances",default=120,range={0,100000}},
    {id="culling_x",property="CullingScaler",axis="x",kind="float4",default=1,range={0,32}},
    {id="culling_y",property="CullingScaler",axis="y",kind="float4",default=1,range={0,32}},
    {id="culling_z",property="CullingScaler",axis="z",kind="float4",default=2,range={0,32}},
    {id="culling_w",property="CullingScaler",axis="w",kind="float4",default=4,range={0,32}},
    {id="depth_bias",property="ShadowDepthBias",label="Shadow depth bias",kind="number",default=0.01,range={-10,10},
        description="Offset shadows slightly from surfaces. Too little causes striped patterns on surfaces; too much makes shadows detach from objects."},
    {id="bias",property="ShadowBias",label="Shadow bias",kind="number",default=0,range={-10,10},optional=true,
        description="Override shadow bias independently of depth and slope bias. Off leaves the game's value unchanged."},
    {id="slope_bias",property="ShadowSlopeBias",label="Shadow slope bias",kind="number",default=0,range={-100,100},optional=true,
        description="Extra offset for surfaces at steep angles to the light, where striping is most common. Off keeps the game's value."},
}
local distances={id="distances",label="Shadow distances",components="Near / Mid / Far / End",speed=0.1,
    description="Set where each shadow detail band ends, measured from the camera: Near, Mid, Far and End. Values must increase in that order. Shorter bands give sharper shadows; longer bands carry detail farther. The same distances apply on every map."}
local culling={id="culling",label="Culling scaler",components="X / Y / Z / W",speed=0.01,
    description="Choose how many small objects cast shadows in each detail band, from nearest (X) to farthest (W). Higher values skip more small shadows and run faster. Lower values keep more of them and cost performance."}
M.shadow_options={}
local by_property,shadow_distance_keys={},{}
for _,control in ipairs(M.shadow_controls) do
    control.key="shadow_"..control.id
    if control.kind=="distances" then shadow_distance_keys[control.key]=true end
    local option=by_property[control.property]
    if not option then
        local spec=control.property=="Partition" and distances or control.property=="CullingScaler" and culling or control
        option={toggle="custom_shadow_"..spec.id,
            label=spec.label,description=spec.description,property=control.property,kind=control.kind,
            optional=control.optional,components=spec.components,speed=spec.speed,controls={}}
        M.shadow_options[#M.shadow_options+1]=option;by_property[control.property]=option
    end
    control.toggle=option.toggle
    option.controls[#option.controls+1]=control
end
function M.shadow_active(cfg)
    if not cfg.shadow_tweaks then return false end
    for _,option in ipairs(M.shadow_options) do if cfg[option.toggle] then return true end end
    return false
end

-- 3072 and 3584 are outside the native enum; the other sizes are the game's presets.
M.shadow_resolutions={384,512,768,1024,2048,3072,3584,4096}
M.shadow_resolution_labels={}
local resolutions={}
for i,value in ipairs(M.shadow_resolutions) do
    resolutions[value]=true
    M.shadow_resolution_labels[i]=tostring(value)
end
function M.valid_shadow_resolution(value) return resolutions[value]==true end

-- Gameplay camera contexts ------------------------------------------------
M.fov_contexts={
    {id="sheathed",label="Weapon sheathed",section="On foot",default=50},
    {id="drawn",label="Weapon drawn",section="On foot",default=50},
    {id="aiming",label="Aiming",section="On foot",default=50},
    {id="dog_ride",label="Palamute riding",section="Palamute",default=50,actions={"DogRide_Start","DogRide_Default","DogRide_End","DogRide","DogVillageRide"}},
    {id="dog_sprint",label="Palamute sprint",section="Palamute",default=62,actions={"DogRide_Dash","DogRide_DriftDash","DogDash","DogVillageDash"}},
    {id="dog_drift",label="Palamute drift",section="Palamute",default=50,actions={"DogRide_Drift"}},
    {id="dog_climb",label="Palamute climbing",section="Palamute",default=50,actions={"DogRide_Tsuta"}},
    {id="wyvern",label="Wyvern riding",section="Other gameplay",default=50,actions={"Marionette","Marionette_Normal","Marionette_FreeRun","Marionette_FinalAttack","FSM_MarionetteBase","FSM_MarionetteUserDataOfs"}},
    {id="traversal",label="Traversal skills",section="Other gameplay",default=50,actions={"WallClimb","WallRun","WireSkill_HorizontalMove","WireSkill_HorizontalMove_Fire","WireSkill_VerticalMove","WireSkill_VerticalMove_Fire"}},
    {id="weapon_moves",label="Special weapon moves",section="Other gameplay",default=50,actions={"GreatSword_WireJumpAttackHit","LongSword_HelmBreak","LongSword_HelmCrash","ShortSword_FallBash","ShortSword_FallStab","ShortSword_Shoryuken","ShortSword_MetsuShoryuken","SlashAxe_ElementStabStick","Bow_DragonShot","Bow_DragonShot_Transition180","DualBlades_AirialChargeHit","DualBlades_AirRasenzan","BowCurveShot"}},
    {id="scope",label="Bowgun snipe mode",section="Other gameplay",default=50,actions={"HeavyBowgunSnipeMode"}},
    {id="crouch",label="Crouching",section="Other gameplay",default=50,actions={"Creeping","CreepingStart","CreepingEnd"}},
    {id="fishing",label="Fishing",section="Other gameplay",default=50,actions={"Fisihing","Fisihing_Get"}},
    {id="siege",label="Siege weapons",section="Other gameplay",default=50,actions={"BallistaStart","Ballista","BallistaEnd","CannonStart","Cannon","BigMagnum","DragonSlayCannonStart","DragonSlayCannon","DragonSlayCannonEnd"}},
}
M.camera_modes={"Global","Vanilla","Custom"}
function M.camera_value(cfg,key,id)
    if not cfg["custom_"..key] then return end
    local prefix=key.."_"..id
    local mode=cfg[prefix.."_mode"]
    if mode==2 then return cfg[prefix],prefix end
    if mode==0 and cfg[key.."_global_enabled"] then return cfg[key.."_global"],key.."_global" end
end
function M.camera_active(cfg,key)
    if not cfg["custom_"..key] then return false end
    for _,context in ipairs(M.fov_contexts) do if M.camera_value(cfg,key,context.id)~=nil then return true end end
    return false
end
function M.fov_active(cfg) return M.camera_active(cfg,"fov") end
function M.distance_active(cfg) return M.camera_active(cfg,"camera_distance") end

-- Proximity fade categories -------------------------------------------------
M.proximity_controls={
    {key="disable_hunter_fade",cap="proximity_hunter",label="Disable hunter fade",
        description="Keep hunters and quest followers visible when the camera gets close. The game can still hide them during actions and events."},
    {key="disable_buddy_fade",cap="proximity_buddy",label="Disable buddy fade",
        description="Keep Palicos and Palamutes visible when the camera gets close. The game can still hide them during actions and events."},
    {key="disable_npc_fade",cap="proximity_npc",label="Disable NPC fade",
        description="Keep village characters (NPCs) visible when the camera gets close. The game still hides them at a distance and during events."},
}

-- Control defaults and limits -----------------------------------------------
local defaults = {
    enabled=true, disable_tonemapping=false, custom_fov=false, fov_global_enabled=false, fov_global=50,
    custom_camera_distance=false, camera_distance_global_enabled=false, camera_distance_global=1,
    camera_distance_lower_curve=false,
    neutral_luts=false, lut_all_slots=true,
    lut_path_rules=false, lut_color_boost=0,
    custom_contrast=false, contrast=1, custom_ev=false, ev=0,
    preserve_cinematic_exposure=true,
    fixed_exposure=false, custom_gamma=false, gamma=1,
    custom_brightness=false, min_brightness=0, max_brightness=1,
    custom_sharpness=false, sharpness=0,
    disable_scenery_fade=true, scenery_fade_extra=true, hunter_fade_self_only=false,
    custom_buff_glow=false,
    buff_glow_self=true, buff_glow_other=true, buff_glow_followers=true, buff_glow_palico=true, buff_glow_palamute=true,
    buff_self_intensity=0, buff_other_intensity=0, buff_followers_intensity=0, buff_palico_intensity=0, buff_palamute_intensity=0,
    custom_gather_glow=false, gather_glow_intensity=0,
    custom_character_fill=false, character_fill_intensity=1,
    preserve_cinematic_shadows=true,
    disable_prebaked_shadows=false,
    shadow_tweaks=false, custom_shadow_resolution=false, shadow_resolution=2048,
    custom_shadow_variance=false, shadow_variance=0.0003,
    disable_bloom=false, custom_bloom_intensity=false, bloom_intensity=1,
    custom_bloom_threshold=false, bloom_threshold=1,
    disable_fog=false, custom_fog_density=false, fog_density=1,
    custom_fog_opacity=false, fog_opacity=1, custom_fog_distance=false, fog_distance=0,
    custom_far_fog=false, far_fog_end=100, far_fog_range=50,
    custom_fog_color=false, fog_red=1, fog_green=1, fog_blue=1,
    custom_far_fog_color=false, far_fog_red=1, far_fog_green=1, far_fog_blue=1,
    environment_profiles=false, environment_transition=15,
}
M.ranges = {
    contrast={0,5}, ev={-5,5}, gamma={0.1,4.999}, fov_global={20,120}, camera_distance_global={0.25,3},
    min_brightness={-0.999,0.999}, max_brightness={0.01,4.999},
    sharpness={0,1}, lut_color_boost={0,#M.lut_replacements-1},
    gather_glow_intensity={0,1}, character_fill_intensity={0,2}, shadow_resolution={384,4096}, shadow_variance={0.0001,0.0015},
    buff_self_intensity={0,1},buff_other_intensity={0,1},buff_followers_intensity={0,1},
    buff_palico_intensity={0,1},buff_palamute_intensity={0,1},
    bloom_intensity={0,2}, bloom_threshold={0,5},
    fog_density={0,2}, fog_opacity={0,1}, fog_distance={0,10000},
    far_fog_end={0.01,10000}, far_fog_range={0.01,10000},
    fog_red={0,1}, fog_green={0,1}, fog_blue={0,1},
    far_fog_red={0,1}, far_fog_green={0,1}, far_fog_blue={0,1},
    environment_transition={0,30},
}

for _,control in ipairs(M.proximity_controls) do defaults[control.key]=false end

local camera_keys={"custom_fov","fov_global_enabled","fov_global",
    "custom_camera_distance","camera_distance_global_enabled","camera_distance_global","camera_distance_lower_curve"}
for _,context in ipairs(M.fov_contexts) do
    for _,key in ipairs({"fov","camera_distance"}) do
        local prefix=key.."_"..context.id
        camera_keys[#camera_keys+1]=prefix.."_mode";camera_keys[#camera_keys+1]=prefix
        defaults[prefix.."_mode"]=0
        defaults[prefix]=key=="fov" and context.default or 1
        M.ranges[prefix.."_mode"]={0,2}
        M.ranges[prefix]=key=="fov" and {20,120} or {0.25,3}
    end
end

for _,control in ipairs(M.shadow_controls) do
    defaults[control.toggle]=not control.optional
    defaults[control.key]=control.default
    if control.range then M.ranges[control.key]=control.range end
end

-- Environment rules ---------------------------------------------------------
-- Use QuestMapManager.MapNoType and VillageDefine.VillageNo for stable IDs.
-- Internal village indices are shared; enum values are not map numbers (No31=12).
M.environment_maps={}
local environment_maps_by_id={}
for _,spec in ipairs({
    {kind="quest",prefix="m",names={"00","01","02","03","04","05","06","07","08","09","10","11","31","32","41","42","42_A"}},
    {kind="village",prefix="v",names={"01","02"}},
}) do
    for _,suffix in ipairs(spec.names) do
        local map={id=(spec.prefix..suffix):lower(),kind=spec.kind,enum=(spec.kind=="quest" and "No" or "Village")..suffix,
            label=(spec.kind=="quest" and "Quest map " or "Village ")..(spec.prefix..suffix):lower()}
        M.environment_maps[#M.environment_maps+1]=map;environment_maps_by_id[map.id]=map
    end
end
-- Resolve toggles with their values: nil inherits, false suspends, true applies.
M.environment_controls={
    {key="fixed_exposure",label="Exposure mode",section="exposure",cap="exposure_mode",values={},choices={"Inherit","Automatic","Fixed"}},
    {key="custom_ev",label="Custom exposure (EV)",section="exposure",cap="exposure",values={"ev"}},
    {key="disable_fog",label="Fog visibility",section="fog",cap="fog",values={},choices={"Inherit","Use game fog","Disable fog"}},
    {key="custom_fog_density",label="Fog density",section="fog",cap="fog_density",values={"fog_density"},format="%.3fx"},
    {key="custom_fog_opacity",label="Fog opacity",section="fog",cap="fog_opacity",values={"fog_opacity"}},
    {key="custom_fog_distance",label="Fog start distance",section="fog",cap="fog_distance",values={"fog_distance"},format="%.1f"},
    {key="custom_fog_color",label="Fog color",section="fog",cap="fog_color",values={"fog_red","fog_green","fog_blue"},color="fog"},
    {key="custom_far_fog",label="Distant fog",section="fog",cap="far_fog",values={"far_fog_end","far_fog_range"}},
    {key="custom_far_fog_color",label="Distant fog color",section="fog",cap="far_fog_color",values={"far_fog_red","far_fog_green","far_fog_blue"},color="far_fog"},
}
function M.environment_map(id) return environment_maps_by_id[id] end
function M.environment_key(key)
    if type(key)~="string" then return nil end
    local map,area,period=key:match("^([%w_]+):([^:]+):(%a+)$")
    if not environment_maps_by_id[map] or (period~="any" and period~="day" and period~="night") then return nil end
    if area~="*" then
        if not area:match("^%d+$") then return nil end
        local number=tonumber(area)
        if not number or number%1~=0 or number<0 or number>15 or tostring(number)~=area then return nil end
    end
    return map,area,period
end
function M.environment_rule(input)
    if type(input)~="table" then return nil end
    local out={}
    for _,control in ipairs(M.environment_controls) do
        if type(input[control.key])=="boolean" then
            out[control.key]=input[control.key]
            for _,key in ipairs(control.values) do
                local range,value=M.ranges[key],input[key]
                out[key]=M.finite(value) and math.max(range[1],math.min(range[2],value)) or defaults[key]
            end
        end
    end
    if next(out)==nil then return nil end
    if out.far_fog_range then out.far_fog_range=math.min(out.far_fog_range,out.far_fog_end) end
    out.enabled=input.enabled~=false
    return out
end
function M.environment_label(key)
    local map,area,period=M.environment_key(key)
    if not map then return "Unknown location" end
    return environment_maps_by_id[map].label.." / "..(area=="*" and "All areas" or "Area "..area)
        .." / "..({any="Any time",day="Day",night="Night"})[period]
end
function M.environment_snapshot(cfg)
    local snapshot=M.environment_rule(cfg)
    if snapshot then snapshot.enabled=true end
    return snapshot
end
function M.environment_resolve(cfg,context,rules)
    local out,sources={},{}
    for _,control in ipairs(M.environment_controls) do
        out[control.key]=cfg[control.key]
        for _,key in ipairs(control.values) do out[key]=cfg[key] end
    end
    if not context or not M.environment_map(context.map) then return out,sources end
    rules=rules or cfg.environment_rules or {}
    local keys={context.map..":*:any"}
    local timed=context.period=="day" or context.period=="night"
    if timed then keys[#keys+1]=context.map..":*:"..context.period end
    if context.area and M.environment_key(context.map..":"..context.area..":any") then
        keys[#keys+1]=context.map..":"..context.area..":any"
        if timed then keys[#keys+1]=context.map..":"..context.area..":"..context.period end
    end
    for _,key in ipairs(keys) do
        local rule=rules[key]
        if rule and rule.enabled~=false then
            for _,control in ipairs(M.environment_controls) do
                if rule[control.key]~=nil then
                    out[control.key]=rule[control.key];sources[control.key]=key
                    for _,value in ipairs(control.values) do out[value]=rule[value] end
                end
            end
        end
    end
    return out,sources
end

-- Input validation ----------------------------------------------------------
function M.finite(value)
    return type(value)=="number" and value==value and math.abs(value)<math.huge
end
function M.lut_slot_key(key)
    return type(key)=="string" and key:match("^cube[0-2]$")~=nil
end
function M.lut_path(value)
    if type(value)~="string" or #value==0 or #value>512 or value:find("[%c:]") then return nil end
    local path=value:gsub("\\","/"):gsub("/+","/"):lower():gsub("^natives/stm/",""):gsub("%.tex%.%d+$",".tex")
    if path:sub(1,1)=="/" or not path:match("%.tex$") then return nil end
    for part in path:gmatch("[^/]+") do if part=="." or part==".." then return nil end end
    return path
end
-- Keep path-based custom IDs for missing files so presets retain their selections.
function M.custom_lut_id(value)
    if type(value)~="string" or value:sub(1,7)~="custom:" then return nil end
    local relative=M.lut_path(value:sub(8))
    if not relative or relative:find("..",1,true) or relative:find("[$<>\"|?*]")
        or not utf8.len(relative) then return nil end
    return "custom:"..relative
end
local integer_keys={lut_color_boost=true}
for _,context in ipairs(M.fov_contexts) do
    integer_keys["fov_"..context.id.."_mode"]=true
    integer_keys["camera_distance_"..context.id.."_mode"]=true
end
local function clean_scalar(key,value)
    local default=defaults[key]
    if type(default)=="boolean" then
        if type(value)=="boolean" then return value end
        return default
    end
    -- Preserve distance order and values so invalid conversions can restore the light.
    if shadow_distance_keys[key] then return M.finite(value) and value or default end
    local range=M.ranges[key]
    value=M.finite(value) and math.max(range[1],math.min(range[2],value)) or default
    if integer_keys[key] then value=math.floor(value) end
    if key=="shadow_resolution" and not M.valid_shadow_resolution(value) then value=2048 end
    return value
end
local function clean_slots(input)
    local out={}
    if type(input)=="table" then
        for key,value in pairs(input) do
            if M.lut_slot_key(key) and type(value)=="boolean" then out[key]=value end
        end
    end
    return out
end
local function clean_lut_rules(input)
    local out={}
    if type(input)=="table" then
        for key,value in pairs(input) do
            local path=M.lut_path(key)
            local custom=M.custom_lut_id(value)
            if path and (value=="vanilla" or replacements_by_id[value] or custom) then out[path]=custom or value end
        end
    end
    return out
end
local function clean_environment_rules(input)
    local out={}
    if type(input)=="table" then
        for key,value in pairs(input) do
            if M.environment_key(key) then out[key]=M.environment_rule(value) end
        end
    end
    return out
end
local function constrain_pairs(out)
    if out.min_brightness>out.max_brightness-0.001 then out.min_brightness,out.max_brightness=0,1 end
    out.far_fog_range=math.min(out.far_fog_range,out.far_fog_end)
end
-- Keep unchanged collections private to the live configuration without replacing their identities.
local function reuse_equal(old,new)
    if type(old)~="table" or type(new)~="table" then return new end
    local same=true
    for key,value in pairs(new) do
        value=reuse_equal(old[key],value);new[key]=value
        if old[key]~=value then same=false end
    end
    if same then for key in pairs(old) do if new[key]==nil then same=false;break end end end
    if same then return old end
    return new
end
local collection_cleaners={lut_slots=clean_slots,lut_rules=clean_lut_rules,environment_rules=clean_environment_rules}
local environment_keys={enabled=true,environment_profiles=true,environment_transition=true,environment_rules=true,disable_tonemapping=true}
local environment_toggles={}
for _,control in ipairs(M.environment_controls) do
    environment_keys[control.key]=true;environment_toggles[control.key]=true
    for _,key in ipairs(control.values) do environment_keys[key]=true end
end
function M.affects_environment(key) return environment_keys[key]==true end
function M.recompiles_environment(key) return key=="environment_rules" or environment_toggles[key]==true end

function M.sanitize(input)
    input=type(input)=="table" and input or {}
    local out={}
    for key in pairs(defaults) do out[key]=clean_scalar(key,input[key]) end
    for _,context in ipairs(M.fov_contexts) do
        local fov="fov_"..context.id
        -- Keep explicit FOV choices from settings saved with the checkbox controls.
        if input[fov.."_mode"]==nil and input[fov.."_enabled"]==true then out[fov.."_mode"]=2 end
    end
    out.lut_slots=clean_slots(input.lut_slots)
    out.lut_custom=M.custom_lut_id(input.lut_custom) or ""
    out.lut_rules=clean_lut_rules(input.lut_rules)
    out.environment_rules=clean_environment_rules(input.environment_rules)
    constrain_pairs(out)
    return out
end
function M.defaults() return M.sanitize(nil) end
function M.apply(cfg,input)
    local clean=M.sanitize(input)
    for key,value in pairs(clean) do clean[key]=reuse_equal(cfg[key],value) end
    for key in pairs(cfg) do if clean[key]==nil then cfg[key]=nil end end
    for key,value in pairs(clean) do cfg[key]=value end
    return cfg
end
-- Menu changes start from sanitized settings; loading and presets still validate the whole object.
function M.change(cfg,key,value)
    local cleaner=collection_cleaners[key]
    if cleaner then value=reuse_equal(cfg[key],cleaner(value))
    elseif defaults[key]~=nil then value=clean_scalar(key,value)
    elseif key=="lut_custom" then value=M.custom_lut_id(value) or ""
    else return false end
    local previous=cfg[key]
    local low,high,range=cfg.min_brightness,cfg.max_brightness,cfg.far_fog_range
    cfg[key]=value;constrain_pairs(cfg)
    return previous~=cfg[key] or low~=cfg.min_brightness or high~=cfg.max_brightness or range~=cfg.far_fog_range
end

-- Presets -------------------------------------------------------------------
function M.preset_snapshot(input)
    local out=M.sanitize(input)
    for _,key in ipairs(camera_keys) do out[key]=nil end
    return out
end
function M.apply_preset(cfg,input)
    local camera={}
    for _,key in ipairs(camera_keys) do camera[key]=cfg[key] end
    M.apply(cfg,input)
    for _,key in ipairs(camera_keys) do cfg[key]=camera[key] end
    return cfg
end

local PRESET_LUT_RULES={
    ["stage/m01/other/lut/m01_colorcubelinear.tex"]="boost_subtle",
    ["stage/m01/other/lut/m01_colorcubelinear1.tex"]="boost_subtle",
    ["stage/m03/other/lut/m03_colorcubelinear1.tex"]="boost_medium",
    ["stage/m05/other/lut/m05_colorcubelinear.tex"]="boost_medium",
    ["stage/m05/other/lut/m05_colorcubelinear_night.tex"]="boost_medium",
    ["stage/m22/other/lut/m22_colorcubelinear.tex"]="boost_subtle",
    ["stage/m32/other/lut/m32_day_colorcube_00.tex"]="boost_strong",
    ["stage/m41/other/lut/m41_night_colorcube_01.tex"]="neutral",
    ["stage/m41/other/lut/m41_night_colorcube_02.tex"]="neutral",
    ["stage/v01/a00/other/lut/v01a00_colorcubelinear.tex"]="neutral",
    ["stage/v01/a02/other/lut/v01a02_colorcubelinear.tex"]="neutral",
}
local REALISTIC_LUT_RULES={
    ["stage/m01/other/lut/m01_colorcubelinear.tex"]="boost_subtle",
    ["stage/m01/other/lut/m01_colorcubelinear1.tex"]="boost_subtle",
    ["stage/m03/other/lut/m03_colorcubelinear1.tex"]="boost_medium",
    ["stage/m05/other/lut/m05_colorcubelinear.tex"]="boost_medium",
    ["stage/m05/other/lut/m05_colorcubelinear_night.tex"]="boost_medium",
    ["stage/m22/other/lut/m22_colorcubelinear.tex"]="boost_subtle",
    ["stage/m31/other/lut/m31_night_colorcube_01.tex"]="boost_strong",
    ["stage/m32/other/lut/m32_day_colorcube_00.tex"]="boost_strong",
    ["stage/m41/other/lut/m41_night_colorcube_01.tex"]="neutral",
    ["stage/m41/other/lut/m41_night_colorcube_02.tex"]="neutral",
    ["stage/v01/a00/other/lut/v01a00_colorcubelinear.tex"]="neutral",
    ["stage/v01/a02/other/lut/v01a02_colorcubelinear.tex"]="neutral",
}
local REALISTIC_ENVIRONMENT_RULES={
    ["m01:*:day"]={custom_ev=true,ev=0.5},
    ["m01:*:night"]={custom_ev=true,ev=1.4,custom_fog_density=true,fog_density=1.2},
    ["m02:*:night"]={custom_ev=true,ev=1.25},
    ["m03:*:day"]={custom_ev=true,ev=0.4},
    ["m03:*:night"]={custom_fog_density=true,fog_density=1.25},
    ["m04:*:day"]={custom_ev=true,ev=0.5,custom_fog_density=true,fog_density=1.25},
    ["m04:*:night"]={custom_ev=true,ev=0.6,custom_fog_density=true,fog_density=1.2},
    ["m05:*:day"]={custom_ev=true,ev=0,custom_fog_density=true,fog_density=1.25,custom_fog_distance=true,fog_distance=0},
    ["m05:*:night"]={custom_ev=true,ev=1.25,custom_fog_density=true,fog_density=1.25,custom_fog_distance=true,fog_distance=0},
    ["m09:*:day"]={custom_ev=false,ev=0},
    ["m11:*:day"]={custom_ev=true,ev=0.3,custom_fog_density=true,fog_density=1.1},
    ["m31:*:night"]={custom_ev=true,ev=1.7},
    ["m32:*:day"]={custom_ev=true,ev=0.3,custom_fog_density=true,fog_density=1.5,custom_far_fog=true,far_fog_end=1000,far_fog_range=1000},
    ["m32:*:night"]={custom_ev=true,ev=0.6,custom_fog_density=true,fog_density=1.5,custom_far_fog=true,far_fog_end=1000,far_fog_range=1000},
    ["m42:*:day"]={custom_ev=false,ev=0},
    ["v01:*:any"]={custom_fog_density=true,fog_density=0.7},
    ["v01:5:any"]={custom_ev=false,ev=0},
    ["v02:*:any"]={custom_fog_density=true,fog_density=1.2,custom_far_fog=true,far_fog_end=1000,far_fog_range=1000,
        custom_fog_color=true,fog_red=30/255,fog_green=55/255,fog_blue=80/255},
    ["v02:5:any"]={custom_ev=false,ev=0},
}
function M.builtin(name,current)
    if name~="Vanilla" and name~="Vanilla+" and name~="Realistic [WIP]" then return nil end
    local out=M.defaults()
    -- Presets leave the current camera framing independent of the look.
    if current then
        local clean=M.sanitize(current)
        for _,key in ipairs(camera_keys) do out[key]=clean[key] end
    end
    out.disable_scenery_fade=name~="Vanilla"
    out.scenery_fade_extra=name~="Vanilla"
    if name=="Vanilla" then return out end
    out.disable_hunter_fade=true
    out.custom_sharpness=true;out.sharpness=0.1
    out.custom_contrast=true;out.contrast=1
    out.fixed_exposure=false
    out.custom_shadow_variance=true;out.shadow_variance=0.0007
    out.neutral_luts=true;out.lut_color_boost=0
    out.lut_all_slots=false;out.lut_slots={cube0=false,cube1=false,cube2=false}
    out.lut_path_rules=true;out.lut_rules={}
    local lut_rules=name=="Realistic [WIP]" and REALISTIC_LUT_RULES or PRESET_LUT_RULES
    for path,rule in pairs(lut_rules) do out.lut_rules[path]=rule end
    if name=="Vanilla+" then
        out.custom_gamma=true;out.gamma=1.1
    else
        out.custom_ev=true;out.ev=1
        out.environment_profiles=true;out.environment_transition=15
        out.environment_rules=REALISTIC_ENVIRONMENT_RULES
        out.custom_buff_glow=true
        out.custom_gather_glow=true;out.gather_glow_intensity=0
        out.custom_character_fill=true;out.character_fill_intensity=0
    end
    return M.sanitize(out)
end
-- Shadow presets overlay only their listed settings, including on a disabled mod.
function M.shadow_preset(cfg,name)
    if name~="SD Shadows" and name~="HD Shadows" then return nil end
    local out=M.sanitize(cfg)
    out.shadow_tweaks=true
    for _,control in ipairs(M.shadow_controls) do
        if not control.optional then out[control.key]=control.default;out[control.toggle]=true end
    end
    out.disable_prebaked_shadows=true
    out.custom_shadow_variance=true
    out.shadow_variance=name=="SD Shadows" and 0.0006 or 0.00035
    if name=="HD Shadows" then out.custom_shadow_resolution=true;out.shadow_resolution=3584
    else out.custom_shadow_resolution=false end
    return out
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
            out[i]={name=M.clean_name(slot.name),settings=M.preset_snapshot(slot.settings)}
        end
    end
    return out
end
return M
