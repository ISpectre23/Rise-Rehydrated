-- Test helpers --------------------------------------------------------------
local settings = assert(loadfile("reframework/autorun/RiseRehydrated/settings.lua"))()
local count = 0
local function check(v, m) assert(v, m) end
local function eq(a, b, m) check(a == b, (m or "mismatch") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local function test(name, fn) fn(); count = count + 1; print("PASS " .. name) end

-- Behavior checks -----------------------------------------------------------
test("defaults contain every documented field", function()
    local c = settings.defaults()
    eq(c.enabled, true); eq(c.disable_tonemapping, false);eq(c.neutral_luts,false)
    eq(c.custom_contrast, false); eq(c.contrast, 1)
    eq(c.custom_ev, false); eq(c.ev, 0); eq(c.fixed_exposure, false)
    eq(c.preserve_cinematic_exposure, true)
    eq(c.custom_gamma, false); eq(c.gamma, 1)
    eq(c.custom_brightness, false); eq(c.min_brightness, 0); eq(c.max_brightness, 1)
    eq(c.custom_sharpness, false); eq(c.sharpness, 0)
    eq(c.disable_scenery_fade, true);eq(c.scenery_fade_extra,true)
    eq(c.custom_buff_glow,false);eq(c.custom_gather_glow,false);eq(c.gather_glow_intensity,0)
    eq(c.custom_shadow_resolution,false);eq(c.shadow_resolution,2048)
    eq(c.custom_shadow_variance,false);eq(c.shadow_variance,.0003)
    for _,category in ipairs({"self","other","followers","palico","palamute"}) do
        eq(c["buff_glow_"..category],true);eq(c["buff_"..category.."_intensity"],0)
    end
    eq(c.disable_bloom,false);eq(c.custom_bloom_intensity,false);eq(c.bloom_intensity,1)
    eq(c.custom_bloom_threshold,false)
    eq(c.disable_fog,false);eq(c.custom_fog_density,false);eq(c.fog_density,1)
    eq(c.custom_fog_opacity,false);eq(c.custom_fog_distance,false);eq(c.custom_far_fog,false)
    eq(c.custom_fog_color,false);eq(c.custom_far_fog_color,false)
    eq(c.lut_path_rules,false);eq(c.lut_color_boost,0);check(next(c.lut_rules)==nil)
    eq(c.lut_all_slots,true);check(next(c.lut_slots)==nil)
end)

test("false values survive sanitization", function()
    local c = settings.sanitize({ enabled=false, disable_tonemapping=false,
        custom_contrast=false, custom_ev=false, fixed_exposure=false, preserve_cinematic_exposure=false,
        custom_gamma=false, custom_brightness=false, custom_sharpness=false,
        disable_scenery_fade=false })
    eq(c.enabled, false); eq(c.disable_tonemapping, false); eq(c.disable_scenery_fade, false)
    eq(c.fixed_exposure, false)
    eq(c.preserve_cinematic_exposure, false)
end)

test("numeric bounds and finite rejection are exact", function()
    local c = settings.sanitize({ contrast=-1, ev=99, gamma=9, min_brightness=-9,
        max_brightness=9, sharpness=9 })
    eq(c.contrast, 0); eq(c.ev, 5); eq(c.gamma, 4.999)
    eq(c.min_brightness, -.999); eq(c.max_brightness, 4.999); eq(c.sharpness, 1)
    local bad = settings.sanitize({ contrast=0/0, ev=math.huge, gamma=-math.huge,
        min_brightness=0/0, max_brightness=0/0 })
    eq(bad.contrast, 1); eq(bad.ev, 0); eq(bad.gamma, 1)
    eq(bad.min_brightness, 0); eq(bad.max_brightness, 1)
end)

test("invalid brightness ordering resets to a safe interval", function()
    local c = settings.sanitize({ min_brightness=.5, max_brightness=.4 })
    eq(c.min_brightness, 0); eq(c.max_brightness, 1)
    local d = settings.sanitize({ min_brightness=-.5, max_brightness=2 })
    eq(d.min_brightness, -.5); eq(d.max_brightness, 2)
end)

test("apply mutates the supplied table and replaces unknown fields", function()
    local c = { old=true, enabled=false }
    eq(settings.apply(c, { enabled=true, custom_ev=true, ev=-5 }), c)
    eq(c.enabled, true); eq(c.custom_ev, true); eq(c.ev, -5)
    check(c.old == nil, "stale field survived")
end)

test("builtins are complete and match their look specifications", function()
    local vanilla, plus, realistic = settings.builtin("Vanilla"), settings.builtin("Vanilla+"), settings.builtin("Realistic [WIP]")
    check(settings.builtin("unknown") == nil)
    local defaults=settings.defaults()
    -- Vanilla also turns off both scenery fade overrides.
    for key,value in pairs(defaults) do
        if type(value)~="table" and key~="disable_scenery_fade" and key~="scenery_fade_extra" then eq(vanilla[key],value) end
    end
    eq(vanilla.disable_scenery_fade,false);eq(vanilla.scenery_fade_extra,false);check(next(vanilla.lut_rules)==nil and next(vanilla.lut_slots)==nil)
    local overrides={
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
        ["stage/v01/a02/other/lut/v01a02_colorcubelinear.tex"]="neutral"}
    local realistic_overrides={}
    for path,rule in pairs(overrides) do realistic_overrides[path]=rule end
    realistic_overrides["stage/m31/other/lut/m31_night_colorcube_01.tex"]="boost_strong"
    local shared={enabled=true,disable_scenery_fade=true,disable_hunter_fade=true,hunter_fade_self_only=false,custom_sharpness=true,sharpness=0.1,custom_contrast=true,contrast=1,
        fixed_exposure=false,custom_shadow_variance=true,shadow_variance=0.0007,neutral_luts=true,lut_color_boost=0,
        lut_all_slots=false,lut_path_rules=true,disable_tonemapping=false,custom_brightness=false}
    local only={
        ["Vanilla+"]={custom_gamma=true,gamma=1.1},
        ["Realistic [WIP]"]={custom_ev=true,ev=1,environment_profiles=true,environment_transition=15,custom_buff_glow=true,custom_gather_glow=true,gather_glow_intensity=0,custom_character_fill=true,character_fill_intensity=0},
    }
    for name,c in pairs({["Vanilla+"]=plus,["Realistic [WIP]"]=realistic}) do
        local expected={}
        for key,value in pairs(shared) do expected[key]=value end
        for key,value in pairs(only[name]) do expected[key]=value end
        for key,value in pairs(defaults) do
            if type(value)~="table" then
                local want=expected[key];if want==nil then want=value end
                check(c[key]==want,name.." "..key.."="..tostring(c[key]).." expected "..tostring(want))
            end
        end
        eq(c.lut_slots.cube0,false);eq(c.lut_slots.cube1,false);eq(c.lut_slots.cube2,false)
        local rules=name=="Realistic [WIP]" and realistic_overrides or overrides
        local count,expected_count=0,0
        for path,rule in pairs(c.lut_rules) do count=count+1;eq(rules[path],rule) end
        for path,rule in pairs(rules) do expected_count=expected_count+1;eq(c.lut_rules[path],rule);eq(settings.lut_path(path),path) end
        eq(count,expected_count);eq(count,name=="Realistic [WIP]" and 12 or 11)
    end
    for _,key in ipairs({"self","other","followers","palico","palamute"}) do
        eq(realistic["buff_glow_"..key],true);eq(realistic["buff_"..key.."_intensity"],0)
    end
    local first="stage/m01/other/lut/m01_colorcubelinear.tex"
    plus.lut_rules[first]="vanilla";eq(settings.builtin("Vanilla+").lut_rules[first],"boost_subtle")
end)

test("slots require valid records, accept numeric or string indices, and cap at five", function()
    eq(settings.preset_slots, 5)
    local slots = settings.sanitize_slots({
        ["1"]={name="one", settings={sharpness=2}},
        [2]={name="two", settings={enabled=false}},
        [3]={name="missing settings"},
        [4]={name="bad settings", settings=false},
        ["5"]={name="five", settings={}},
        [6]={name="six", settings={}},
    })
    eq(slots[1].name, "one"); eq(slots[1].settings.sharpness, 1)
    eq(slots[2].settings.enabled, false); check(slots[3] == nil and slots[4] == nil)
    eq(slots[5].name, "five"); check(slots[6] == nil)
end)

test("slot names are UTF-8 safe, bounded, and cannot inject control IDs", function()
    local long = string.rep("é", 20) .. "##hidden"
    local slots = settings.sanitize_slots({ [1]={name=long, settings={}} })
    check(#slots[1].name <= 32, "name exceeds byte limit")
    check(slots[1].name:find("##", 1, true) == nil, "ImGui control suffix survived")
    check(utf8.len(slots[1].name)~=nil,"invalid UTF-8 name")
    eq(settings.clean_name("  A\n##B  "),"AB")
end)

test("slot settings are copied and malformed entries are ignored", function()
    local source = { enabled=false }
    local slots = settings.sanitize_slots({ [1]={name="a", settings=source}, [2]={name="bad"}, [3]="bad" })
    slots[1].settings.enabled=true
    eq(source.enabled, false); check(slots[2] == nil and slots[3] == nil)
end)

test("atmosphere bounds reject nonfinite input and keep transition width positive and ordered",function()
    local c=settings.sanitize({bloom_intensity=-5,bloom_threshold=99,
        fog_density=math.huge,fog_opacity=4,fog_distance=-50,far_fog_end=10,far_fog_range=300})
    eq(c.bloom_intensity,0);eq(c.bloom_threshold,5)
    eq(c.fog_density,1);eq(c.fog_opacity,1);eq(c.fog_distance,0)
    eq(c.far_fog_range,10)
    c=settings.sanitize({far_fog_end=0,far_fog_range=-1});eq(c.far_fog_end,.01);eq(c.far_fog_range,.01)
    c=settings.sanitize({fog_distance=7500,far_fog_end=10000,far_fog_range=6500})
    eq(c.fog_distance,7500);eq(c.far_fog_end,10000);eq(c.far_fog_range,6500)
    c=settings.sanitize({fog_distance=1e6,far_fog_end=1e6,far_fog_range=1e6})
    eq(c.fog_distance,10000);eq(c.far_fog_end,10000);eq(c.far_fog_range,10000)
    local slots=settings.sanitize_slots({[1]={name="Atmosphere",settings={custom_far_fog=true,far_fog_end=250,
        custom_bloom_intensity=true,bloom_intensity=.4,custom_fog_color=true,fog_red=.3}}})
    eq(slots[1].settings.custom_far_fog,true);eq(slots[1].settings.far_fog_end,250)
    eq(slots[1].settings.bloom_intensity,.4);eq(slots[1].settings.custom_fog_color,true);eq(slots[1].settings.fog_red,.3)
end)
test("fog colors and replacement choice are bounded and included in presets",function()
    local c=settings.sanitize({fog_red=-1,fog_green=5,fog_blue=0/0,far_fog_red=math.huge,lut_color_boost=99})
    eq(c.fog_red,0);eq(c.fog_green,1);eq(c.fog_blue,1);eq(c.far_fog_red,1);eq(c.lut_color_boost,3)
    eq(settings.sanitize({lut_color_boost=1.7}).lut_color_boost,1)
    eq(settings.sanitize({lut_color_boost=0/0}).lut_color_boost,0)
    local slot=settings.sanitize_slots({[1]={settings={lut_color_boost=1,custom_far_fog_color=true,far_fog_blue=.7}}})[1]
    eq(slot.settings.lut_color_boost,1);eq(slot.settings.custom_far_fog_color,true);eq(slot.settings.far_fog_blue,.7)
    local removed=settings.sanitize({custom_bloom_size=true,bloom_size=2,disable_volumetric_fog=true,far_fog_intensity=.4,
        custom_saturation=true,saturation=2,saturation_rgb=true,saturation_red=.5,saturation_green=.6,saturation_blue=.7})
    check(removed.custom_bloom_size==nil and removed.bloom_size==nil and removed.disable_volumetric_fog==nil)
    check(removed.far_fog_intensity==nil)
    for _,key in ipairs({"custom_saturation","saturation","saturation_rgb","saturation_red","saturation_green","saturation_blue"}) do
        check(removed[key]==nil)
    end
end)
test("LUT selection validates indices and copies nested preset data",function()
    local selection={cube0=false,cube2=true,element0=false,element511=false,element512=false,element01=false,cube3=false,bad=true}
    local c=settings.sanitize({lut_all_slots=false,lut_slots=selection})
    eq(c.lut_slots.cube0,false);eq(c.lut_slots.cube2,true)
    check(c.lut_slots.cube3==nil and c.lut_slots.element512==nil and c.lut_slots.element01==nil and c.lut_slots.bad==nil)
    local slots=settings.sanitize_slots({[1]={settings=c}})
    slots[1].settings.lut_slots.cube0=true;eq(c.lut_slots.cube0,false);eq(selection.cube0,false)
    settings.apply(c,c);check(c.lut_slots.element0==nil and c.lut_slots.element511==nil)
end)
test("texture rule paths normalize resource spelling and reject ambiguous inputs",function()
    eq(settings.lut_path("Natives\\STM\\Stage\\M31\\LUT\\m31_Day.tex.28"),"stage/m31/lut/m31_day.tex")
    eq(settings.lut_path("stage//m31/lut/day.tex"),"stage/m31/lut/day.tex")
    for _,value in ipairs({"Unknown","nil","/stage/day.tex","../day.tex","stage/../day.tex","stage/./day.tex",
        "C:/day.tex","stage/day.tex\n","stage/day.tex.abc","stage/day.lua",string.rep("a",513)..".tex"}) do
        check(settings.lut_path(value)==nil,"accepted invalid path: "..value)
    end
    check(settings.lut_path(false)==nil)
    local c=settings.sanitize({lut_path_rules=true,lut_rules={
        ["STAGE/M31/LUT/DAY.tex.28"]="vanilla",["stage/m31/lut/night.tex"]="neutral",
        ["stage/a.tex"]="invalid",["../bad.tex"]="neutral",[5]="vanilla"}})
    eq(c.lut_rules["stage/m31/lut/day.tex"],"vanilla");eq(c.lut_rules["stage/m31/lut/night.tex"],"neutral")
    check(c.lut_rules["stage/a.tex"]==nil and c.lut_rules[5]==nil)
end)
test("presets copy every per-texture keep and replace rule and the advanced flag",function()
    local rules={["stage/m31/lut/day.tex"]="vanilla",["stage/m31/lut/night.tex"]="neutral"}
    local c=settings.sanitize({neutral_luts=true,lut_path_rules=true,lut_rules=rules,lut_color_boost=2,
        lut_all_slots=false,lut_slots={cube0=false}})
    local slot=settings.sanitize_slots({[1]={settings=c}})[1]
    eq(slot.settings.lut_path_rules,true);eq(slot.settings.lut_rules["stage/m31/lut/day.tex"],"vanilla")
    eq(slot.settings.lut_rules["stage/m31/lut/night.tex"],"neutral");eq(slot.settings.lut_color_boost,2)
    c.lut_rules["stage/m31/lut/day.tex"]="neutral"
    eq(slot.settings.lut_rules["stage/m31/lut/day.tex"],"vanilla");eq(rules["stage/m31/lut/day.tex"],"vanilla")
    settings.apply(c,slot.settings)
    c.lut_rules["stage/m31/lut/night.tex"]=nil
    eq(slot.settings.lut_rules["stage/m31/lut/night.tex"],"neutral");eq(c.lut_path_rules,true)
end)
test("shadow resolution preserves all official sizes and the intermediate size",function()
    for _,value in ipairs({384,512,768,1024,2048,3072,3584,4096}) do eq(settings.sanitize({shadow_resolution=value}).shadow_resolution,value) end
    for _,value in ipairs({1536,0/0,math.huge,"4096"}) do eq(settings.sanitize({shadow_resolution=value}).shadow_resolution,2048) end
    local c=settings.sanitize({surface_test=3,disable_shadow_blend=true,disable_sst_dither=true})
    check(c.surface_test==nil and c.disable_shadow_blend==nil and c.disable_sst_dither==nil)
    eq(settings.sanitize({shadow_variance=-1}).shadow_variance,.0001)
    eq(settings.sanitize({shadow_variance=1}).shadow_variance,.0015)
end)

test("all catalog replacement choices are validated and copied into three independent presets",function()
    local choices={"vanilla","neutral","boost_subtle","boost_medium","boost_strong"}
    local rules={}
    for i,choice in ipairs(choices) do rules["stage/m31/choice"..i..".tex"]=choice end
    rules["stage/m31/invalid.tex"]="boost_unknown"
    rules["stage/m31/legacy.tex"]="Use replacement"
    rules["stage/m31/obsolete.tex"]="global"
    local c=settings.sanitize({neutral_luts=true,lut_path_rules=true,lut_color_boost=3,lut_rules=rules,
        lut_all_slots=false,lut_slots={cube0=false,element0=false}})
    check(c.lut_rules["stage/m31/invalid.tex"]==nil and c.lut_rules["stage/m31/legacy.tex"]==nil)
    check(c.lut_rules["stage/m31/obsolete.tex"]==nil,"removed forced-global rule must not be retained")
    local source={}
    for i=1,3 do c.lut_color_boost=i;source[tostring(i)]={name="Look "..i,settings=settings.sanitize(c)} end
    local slots=settings.sanitize_slots(source)
    for i=1,3 do
        eq(slots[i].settings.lut_color_boost,i)
        for n,choice in ipairs(choices) do eq(slots[i].settings.lut_rules["stage/m31/choice"..n..".tex"],choice) end
        eq(slots[i].settings.lut_slots.cube0,false);eq(slots[i].settings.lut_path_rules,true)
        check(slots[i].settings.lut_rules["stage/m31/inherited.tex"]==nil,"global inheritance is the default, not a forced rule")
    end
    c.lut_rules["stage/m31/choice1.tex"]="boost_strong"
    slots[1].settings.lut_rules["stage/m31/choice2.tex"]="boost_medium"
    eq(slots[2].settings.lut_rules["stage/m31/choice1.tex"],"vanilla")
    eq(slots[3].settings.lut_rules["stage/m31/choice2.tex"],"neutral")
    eq(source["1"].settings.lut_rules["stage/m31/choice2.tex"],"neutral")
    settings.apply(c,slots[3].settings);eq(c.lut_color_boost,3)
    c.lut_rules["stage/m31/choice3.tex"]=nil
    eq(slots[3].settings.lut_rules["stage/m31/choice3.tex"],"boost_subtle")
end)

test("boost definitions distinguish new subtle from the unchanged medium and strong textures",function()
    local choices=settings.lut_replacements
    eq(#choices,4);eq(settings.ranges.lut_color_boost[2],3)
    eq(choices[1].id,"neutral");eq(choices[1].path,"systems/rendering/ColorCubeLinear.tex")
    eq(choices[2].label,"Color boost - Subtle");eq(choices[2].path,"rise_rehydrated/lut/ColorBoost_010.tex")
    eq(choices[3].label,"Color boost - Medium");eq(choices[3].path,"rise_rehydrated/lut/ColorBoost_025.tex")
    eq(choices[4].label,"Color boost - Strong");eq(choices[4].path,"rise_rehydrated/lut/ColorBoost_050.tex")
    for _,choice in ipairs(choices) do eq(settings.lut_replacement(choice.id),choice) end
    check(settings.lut_replacement("global")==nil and settings.lut_replacement("vanilla")==nil)
end)
test("new rendering tests are independent preset values with no migration fields",function()
    local c=settings.sanitize({custom_buff_glow=true,custom_gather_glow=true,gather_glow_intensity=.5,
        custom_shadow_resolution=true,shadow_resolution=4096,custom_shadow_variance=true,shadow_variance=.0001})
    local slot=settings.sanitize_slots({[1]={settings=c}})[1]
    c.custom_buff_glow=false;c.gather_glow_intensity=1;c.shadow_resolution=1024
    check(slot.settings.custom_buff_glow and slot.settings.custom_gather_glow and slot.settings.custom_shadow_resolution)
    eq(slot.settings.shadow_resolution,4096);eq(slot.settings.gather_glow_intensity,.5)
    settings.apply(c,slot.settings);eq(c.shadow_resolution,4096);eq(c.shadow_variance,.0001);check(c.custom_buff_glow)
    local cleaned=settings.sanitize({custom_shadow_coverage=true,shadow_coverage_scale=.25})
    check(cleaned.custom_shadow_coverage==nil and cleaned.shadow_coverage_scale==nil)
end)
test("every buff category has bounded intensity and independent preset choices",function()
    for _,category in ipairs({"self","other","followers","palico","palamute"}) do
        local flag,key="buff_glow_"..category,"buff_"..category.."_intensity"
        local c=settings.sanitize({custom_buff_glow=true,[flag]=false,[key]=.35})
        local slot=settings.sanitize_slots({[1]={settings=c}})[1]
        c[flag]=true;c[key]=1
        eq(slot.settings[flag],false);eq(slot.settings[key],.35)
        settings.apply(c,slot.settings);eq(c[flag],false);eq(c[key],.35)
        eq(settings.sanitize({[key]=-1})[key],0);eq(settings.sanitize({[key]=2})[key],1)
        eq(settings.sanitize({[key]=0/0})[key],0);eq(settings.sanitize({[key]=math.huge})[key],0)
    end
    eq(settings.builtin("Vanilla").custom_buff_glow,false);eq(settings.builtin("Vanilla+").custom_buff_glow,false)
    eq(settings.builtin("Realistic [WIP]").custom_buff_glow,true)
end)
test("custom IDs normalize paths and reject paths outside the relative LUT namespace",function()
    eq(settings.custom_lut_id("custom:Night/Look.tex.28"),"custom:night/look.tex")
    for _,value in ipairs({false,42,"night.tex","custom:","custom:../night.tex","custom:night/../look.tex",
        "custom:/night.tex","custom:C:/night.tex","custom:night.cube","custom:my..look.tex",
        "custom:$natives/night.tex","custom:night?.tex","custom:look.tex\n","custom:bad\xff.tex"}) do
        check(settings.custom_lut_id(value)==nil,tostring(value))
    end
end)
test("custom global and path choices survive presets even without a discovered file",function()
    local input={neutral_luts=true,lut_custom="custom:Night/Look.tex.28",lut_color_boost=2,lut_path_rules=true,
        lut_rules={["stage/m31/day.tex"]="custom:Day/Warm.tex",["stage/m31/night.tex"]="vanilla"}}
    local cfg=settings.sanitize(input);eq(cfg.lut_custom,"custom:night/look.tex")
    eq(cfg.lut_rules["stage/m31/day.tex"],"custom:day/warm.tex")
    eq(settings.global_lut(cfg).path,"rise_rehydrated/custom_lut/night/look.tex")
    local presets=settings.sanitize_slots({[1]={name="Mixed looks",settings=cfg}})
    cfg.lut_rules["stage/m31/day.tex"]="neutral";cfg.lut_custom=""
    settings.apply(cfg,presets[1].settings)
    eq(cfg.lut_custom,"custom:night/look.tex");eq(cfg.lut_rules["stage/m31/day.tex"],"custom:day/warm.tex")
    cfg.lut_rules["stage/m31/day.tex"]="vanilla"
    eq(presets[1].settings.lut_rules["stage/m31/day.tex"],"custom:day/warm.tex")
end)
test("included presets clear custom global choices and retain the existing included grade indices",function()
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do eq(settings.builtin(name).lut_custom,"") end
    eq(settings.global_lut(settings.sanitize({lut_custom="invalid",lut_color_boost=2})).id,"boost_medium")
    eq(settings.defaults().lut_custom,"");eq(#settings.lut_replacements,4)
end)
test("Shadow tweaks exposes distances and the retained native properties",function()
    local cfg=settings.defaults();eq(#settings.shadow_controls,11);eq(#settings.shadow_options,5)
    local expected={Partition=true,
        CullingScaler=true,ShadowDepthBias=true,ShadowBias=true,ShadowSlopeBias=true}
    for _,option in ipairs(settings.shadow_options) do check(expected[option.property]);expected[option.property]=nil end
    check(next(expected)==nil and not cfg.shadow_tweaks and not cfg.custom_shadow_bias and not cfg.custom_shadow_slope_bias)
    eq(cfg.shadow_distance_near,8);eq(cfg.shadow_distance_mid,24);eq(cfg.shadow_distance_far,64);eq(cfg.shadow_distance_end,120);eq(cfg.shadow_depth_bias,.01)
    for axis,value in pairs({x=1,y=1,z=2,w=4}) do eq(cfg["shadow_culling_"..axis],value) end
    local old=settings.sanitize({custom_shadow_partition=true,shadow_partition_1=.2,custom_shadow_soft_enabled=true,
        shadow_view_x=.7,custom_shadow_minimum_area=true})
    check(old.custom_shadow_partition==nil and old.shadow_partition_1==nil and old.custom_shadow_soft_enabled==nil
        and old.shadow_view_x==nil and old.custom_shadow_minimum_area==nil)
end)
test("shadow bias defaults and presets use 0.01 without changing saved user values",function()
    eq(settings.defaults().shadow_depth_bias,.01)
    local saved=settings.sanitize({shadow_depth_bias=.025})
    eq(saved.shadow_depth_bias,.025)
    for _,name in ipairs({"SD Shadows","HD Shadows"})do
        eq(settings.shadow_preset(saved,name).shadow_depth_bias,.01)
        eq(saved.shadow_depth_bias,.025)
    end
end)
test("Shadow tweaks values and optional switches roundtrip in custom presets",function()
    local cfg=settings.defaults();cfg.shadow_tweaks=true;cfg.custom_shadow_bias=true;cfg.shadow_bias=.2
    cfg.shadow_distance_end=120;cfg.shadow_culling_z=16
    local saved=settings.sanitize_slots({{name="Shadows",settings=cfg}})[1]
    settings.apply(cfg,settings.builtin("Vanilla"));check(not settings.shadow_active(cfg))
    settings.apply(cfg,saved.settings)
    check(settings.shadow_active(cfg) and cfg.custom_shadow_bias and not cfg.custom_shadow_slope_bias)
    eq(cfg.shadow_bias,.2);eq(cfg.shadow_distance_end,120);eq(cfg.shadow_culling_z,16)
end)
test("shadow input ranges constrain settings and presets without changing valid values",function()
    local expected={distance_near={0,100000},distance_mid={0,100000},distance_far={0,100000},distance_end={0,100000},
        culling_x={0,32},culling_y={0,32},culling_z={0,32},culling_w={0,32},
        depth_bias={-10,10},bias={-10,10},slope_bias={-100,100}}
    for _,control in ipairs(settings.shadow_controls) do
        local lo,hi=table.unpack(assert(expected[control.id]));local key=control.key
        eq(control.range[1],lo);eq(control.range[2],hi)
        eq(settings.ranges[key][1],lo);eq(settings.ranges[key][2],hi)
        for _,value in ipairs({lo,hi,control.default,1e-8}) do
            eq(settings.sanitize({[key]=value})[key],value)
            local saved=settings.sanitize_slots({{name="Shadow bounds",settings={[key]=value}}})[1]
            eq(saved.settings[key],value)
        end
        for _,value in ipairs({lo-1,-1e39}) do eq(settings.sanitize({[key]=value})[key],control.kind=="distances" and value or lo) end
        for _,value in ipairs({hi+1,1e39}) do
            eq(settings.sanitize({[key]=value})[key],control.kind=="distances" and value or hi)
            local saved=settings.sanitize_slots({{name="Clamp",settings={[key]=value}}})[1]
            eq(saved.settings[key],control.kind=="distances" and value or hi)
        end
        for _,value in ipairs({math.huge,-math.huge,0/0,"invalid"}) do
            eq(settings.sanitize({[key]=value})[key],control.default)
        end
    end
    eq(settings.ranges.shadow_variance[1],.0001);eq(settings.ranges.shadow_resolution[2],4096)
end)
test("shadow presets overwrite only their listed shadow settings",function()
    local before=settings.sanitize({enabled=false,custom_ev=true,ev=-2,custom_fog_density=true,fog_density=1.7,
        custom_shadow_resolution=true,shadow_resolution=2048,custom_shadow_bias=true,shadow_bias=.4,
        custom_shadow_slope_bias=true,shadow_slope_bias=.3,shadow_distance_near=3,lut_rules={
        ["stage/m01/other/lut/test.tex"]="boost_medium"},environment_rules={
        ["m01:*:night"]={custom_ev=true,ev=3}}})
    for _,name in ipairs({"SD Shadows","HD Shadows"}) do
        local after=settings.shadow_preset(before,name)
        local changed={shadow_tweaks=true,custom_shadow_resolution=true,custom_shadow_variance=true,shadow_variance=true,disable_prebaked_shadows=true}
        for _,control in ipairs(settings.shadow_controls) do if not control.optional then
            changed[control.key]=true;changed[control.toggle]=true;eq(after[control.key],control.default);eq(after[control.toggle],true)
        end end
        if name=="HD Shadows" then changed.shadow_resolution=true;eq(after.shadow_resolution,3584)
        else eq(after.shadow_resolution,2048) end
        for k,v in pairs(before) do if not changed[k] then
            if type(v)=="table" then
                if k=="lut_rules" then eq(after[k]["stage/m01/other/lut/test.tex"],"boost_medium") end
                if k=="environment_rules" then eq(after[k]["m01:*:night"].ev,3) end
            else eq(after[k],v,k) end
        end end
        check(after.shadow_tweaks and after.custom_shadow_variance)
        eq(after.custom_shadow_resolution,name=="HD Shadows")
        eq(after.shadow_variance,name=="HD Shadows" and .00035 or .0006)
        eq(before.shadow_distance_near,3);eq(before.shadow_resolution,2048)
    end
    check(settings.shadow_preset(before,"Unknown")==nil)
end)
test("ordinary built-in looks retain their existing lower-cost shadows",function()
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do
        local cfg=settings.builtin(name)
        check(not cfg.shadow_tweaks and not cfg.custom_shadow_resolution and not cfg.custom_shadow_bias and not cfg.custom_shadow_slope_bias)
        if name~="Vanilla" then check(cfg.custom_shadow_variance);eq(cfg.shadow_variance,.0007) end
    end
end)
test("every shadow property has one independent switch and grouped culling shares its switch",function()
    local cfg=settings.defaults();local toggles={}
    for _,option in ipairs(settings.shadow_options) do
        check(not toggles[option.toggle]);toggles[option.toggle]=true
        eq(cfg[option.toggle],not option.optional)
        for _,control in ipairs(option.controls) do eq(control.toggle,option.toggle) end
        if option.property=="CullingScaler" then eq(#option.controls,4) end
    end
    check(not settings.shadow_active(cfg));cfg.shadow_tweaks=true;check(settings.shadow_active(cfg))
    for _,option in ipairs(settings.shadow_options) do cfg[option.toggle]=false end
    check(not settings.shadow_active(cfg));cfg.custom_shadow_slope_bias=true;check(settings.shadow_active(cfg))
    cfg.shadow_tweaks=false;check(not settings.shadow_active(cfg))
end)
test("individual shadow switches persist even when their parent is off",function()
    local cfg=settings.defaults();cfg.shadow_tweaks=false;cfg.custom_shadow_distances=false
    cfg.custom_shadow_culling=false;cfg.shadow_culling_x=.75;cfg.custom_shadow_bias=true;cfg.shadow_bias=.12
    local slot=settings.sanitize_slots({{name="Mixed shadow switches",settings=cfg}})[1]
    local restored=settings.defaults();settings.apply(restored,slot.settings)
    check(not restored.shadow_tweaks and not restored.custom_shadow_distances and not restored.custom_shadow_culling)
    check(restored.custom_shadow_depth_bias)
    check(restored.custom_shadow_bias and not restored.custom_shadow_slope_bias)
    eq(restored.shadow_culling_x,.75);eq(restored.shadow_bias,.12)
end)
test("shadow presets reenable their three base switches without changing optional biases",function()
    local cfg=settings.defaults()
    for _,option in ipairs(settings.shadow_options) do cfg[option.toggle]=false end
    cfg.custom_shadow_bias=true;cfg.shadow_bias=.2
    for _,name in ipairs({"SD Shadows","HD Shadows"}) do
        local after=settings.shadow_preset(cfg,name)
        for _,option in ipairs(settings.shadow_options) do if not option.optional then check(after[option.toggle]) end end
        check(after.custom_shadow_bias and not after.custom_shadow_slope_bias);eq(after.shadow_bias,.2)
    end
end)
test("the resolution selector and saved presets use the same validated choices",function()
    eq(#settings.shadow_resolutions,8);eq(#settings.shadow_resolution_labels,8)
    for i,value in ipairs(settings.shadow_resolutions) do
        check(settings.valid_shadow_resolution(value));eq(settings.sanitize({shadow_resolution=value}).shadow_resolution,value)
        check(settings.shadow_resolution_labels[i]:find(tostring(value),1,true))
        local slot=settings.sanitize_slots({{name="Resolution",settings={custom_shadow_resolution=true,shadow_resolution=value}}})[1]
        eq(slot.settings.shadow_resolution,value)
        if value==3072 then eq(settings.shadow_resolution_labels[i],"3072") end
    end
end)


test("prebaked removal defaults off and roundtrips in custom presets",function()
    eq(settings.defaults().disable_prebaked_shadows,false)
    eq(settings.sanitize({custom_ev=true}).disable_prebaked_shadows,false)
    local cfg=settings.defaults();cfg.disable_prebaked_shadows=true
    local saved=settings.preset_snapshot(cfg)
    eq(saved.disable_prebaked_shadows,true)
    local slots=settings.sanitize_slots({{name="SST",settings=saved}})
    eq(slots[1].settings.disable_prebaked_shadows,true)
    local out=settings.defaults();settings.apply_preset(out,slots[1].settings)
    eq(out.disable_prebaked_shadows,true)
end)
test("look presets leave removal off and both shadow presets enable it",function()
    local cfg=settings.defaults();cfg.disable_prebaked_shadows=true
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"})do
        eq(settings.builtin(name,cfg).disable_prebaked_shadows,false)
    end
    for _,name in ipairs({"SD Shadows","HD Shadows"})do
        for _,enabled in ipairs({false,true})do
            cfg.disable_prebaked_shadows=enabled;eq(settings.shadow_preset(cfg,name).disable_prebaked_shadows,true)
        end
    end
end)



local function same_value(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a)do if not same_value(v,b[k])then return false end end
    for k in pairs(b)do if a[k]==nil then return false end end
    return true
end
test("single-key changes match full sanitation for every scalar setting",function()
    local values={false,true,-1e12,0,.7,1e12,math.huge,0/0,"bad",{}}
    for key,value in pairs(settings.defaults())do
        if type(value)~="table" then
            for _,input in ipairs(values)do
                local cfg=settings.defaults();local expected=settings.defaults();expected[key]=input;expected=settings.sanitize(expected)
                settings.change(cfg,key,input);assert(same_value(cfg,expected),key)
            end
            local cfg=settings.defaults();local expected=settings.defaults();expected[key]=nil
            settings.change(cfg,key,nil);assert(same_value(cfg,settings.sanitize(expected)),key)
        end
    end
end)
test("scalar edits preserve unchanged rule and slot identities",function()
    local cfg=settings.sanitize({lut_slots={cube0=true},lut_rules={["stage/a.tex"]="neutral"},environment_rules={["m01:*:any"]={custom_ev=true,ev=2}}})
    local slots,luts,rules=cfg.lut_slots,cfg.lut_rules,cfg.environment_rules
    settings.change(cfg,"gamma",2);assert(cfg.lut_slots==slots and cfg.lut_rules==luts and cfg.environment_rules==rules)
    settings.apply(cfg,cfg);assert(cfg.lut_slots==slots and cfg.lut_rules==luts and cfg.environment_rules==rules)
end)
test("editing one rule retains other rule objects without aliasing new input",function()
    local cfg=settings.sanitize({environment_rules={["m01:*:any"]={custom_ev=true,ev=1},["m03:*:any"]={custom_ev=true,ev=2}}})
    local old=cfg.environment_rules;local keep=old["m03:*:any"]
    local input={["m01:*:any"]={custom_ev=true,ev=3},["m03:*:any"]={custom_ev=true,ev=2}}
    assert(settings.change(cfg,"environment_rules",input));assert(cfg.environment_rules~=old and cfg.environment_rules["m03:*:any"]==keep)
    input["m01:*:any"].ev=5;assert(cfg.environment_rules["m01:*:any"].ev==3 and old["m01:*:any"].ev==1)
end)
test("equivalent collections and unknown keys produce no change",function()
    local cfg=settings.defaults();local rules=cfg.environment_rules
    assert(not settings.change(cfg,"environment_rules",{}));assert(cfg.environment_rules==rules)
    assert(not settings.change(cfg,"unknown",true)and cfg.unknown==nil)
end)
test("single-key changes enforce coupled brightness and far-fog limits",function()
    local cfg=settings.defaults();settings.change(cfg,"max_brightness",.01);settings.change(cfg,"min_brightness",.9)
    assert(cfg.min_brightness==0 and cfg.max_brightness==1)
    settings.change(cfg,"far_fog_end",10);assert(cfg.far_fog_range==10)
end)



test("both shadow presets apply the tuned distances culling and quality values",function()
    local before=settings.sanitize({shadow_distance_near=2,shadow_distance_mid=4,shadow_distance_far=8,shadow_distance_end=16,
        shadow_culling_x=3,shadow_culling_y=6,shadow_culling_z=9,shadow_culling_w=12,shadow_resolution=2048,
        custom_shadow_resolution=true,custom_shadow_bias=true,shadow_bias=0,custom_shadow_slope_bias=true,shadow_slope_bias=0})
    for _,name in ipairs({"SD Shadows","HD Shadows"})do
        local after=settings.shadow_preset(before,name)
        eq(after.shadow_distance_near,8);eq(after.shadow_distance_mid,24);eq(after.shadow_distance_far,64);eq(after.shadow_distance_end,120)
        eq(after.shadow_culling_x,1);eq(after.shadow_culling_y,1);eq(after.shadow_culling_z,2);eq(after.shadow_culling_w,4)
        eq(after.shadow_variance,name=="SD Shadows"and .0006 or .00035);check(after.disable_prebaked_shadows)
        eq(after.custom_shadow_resolution,name=="HD Shadows");eq(after.shadow_resolution,name=="HD Shadows"and 3584 or 2048)
        check(after.custom_shadow_bias and after.custom_shadow_slope_bias);eq(after.shadow_bias,0);eq(after.shadow_slope_bias,0)
    end
    eq(before.shadow_distance_near,2);eq(before.shadow_culling_w,12);eq(before.shadow_resolution,2048)
end)

test("saved shadow values survive the new defaults without migration",function()
    local saved={shadow_distance_near=3.8830078125,shadow_distance_mid=13.6490234375,
        shadow_distance_far=28.298046875,shadow_distance_end=96.66015625,
        shadow_culling_x=1,shadow_culling_y=1,shadow_culling_z=1,shadow_culling_w=1,
        shadow_resolution=3072,shadow_variance=.0005,shadow_depth_bias=.025}
    local current=settings.sanitize(saved)
    local slot=settings.sanitize_slots({{name="Saved shadow settings",settings=saved}})[1]
    for key,value in pairs(saved)do eq(current[key],value,key);eq(slot.settings[key],value,key)end
end)


test("situational fades use the default for missing keys and preserve saved false",function()
    eq(settings.sanitize({disable_scenery_fade=true}).scenery_fade_extra,true)
    eq(settings.sanitize({scenery_fade_extra=false}).scenery_fade_extra,false)
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"})do
        eq(settings.builtin(name,{scenery_fade_extra=false}).scenery_fade_extra,name~="Vanilla")
    end
    for _,extra in ipairs({false,true})do
        local cfg=settings.defaults();cfg.scenery_fade_extra=extra
        local snapshot=settings.preset_snapshot(cfg)
        eq(snapshot.scenery_fade_extra,extra)
        local slots=settings.sanitize_slots({[5]={name="Situational",settings=snapshot}})
        eq(slots[5].settings.scenery_fade_extra,extra)
        local loaded=settings.apply(settings.defaults(),slots[5].settings)
        eq(loaded.scenery_fade_extra,extra)
        for _,name in ipairs({"SD Shadows","HD Shadows"})do
            eq(settings.shadow_preset(cfg,name).scenery_fade_extra,extra)
        end
    end
end)

test("character fill has a neutral default and only Realistic opts into zero",function()
    local cfg=settings.defaults()
    eq(cfg.custom_character_fill,false);eq(cfg.character_fill_intensity,1)
    for _,name in ipairs({"Vanilla","Vanilla+"}) do
        local preset=settings.builtin(name)
        eq(preset.custom_character_fill,false);eq(preset.character_fill_intensity,1)
    end
    local realistic=settings.builtin("Realistic [WIP]")
    eq(realistic.custom_character_fill,true);eq(realistic.character_fill_intensity,0)
    eq(settings.sanitize({character_fill_intensity=-1}).character_fill_intensity,0)
    eq(settings.sanitize({character_fill_intensity=3}).character_fill_intensity,2)
    eq(settings.sanitize({character_fill_intensity=math.huge}).character_fill_intensity,1)
    local custom=settings.sanitize({custom_character_fill=true,character_fill_intensity=0.7})
    local snapshot=settings.preset_snapshot(custom)
    local slot=settings.sanitize_slots({{name="Fill",settings=snapshot}})[1]
    settings.apply(cfg,slot.settings)
    eq(cfg.custom_character_fill,true);eq(cfg.character_fill_intensity,0.7)
end)


test("cinematic shadow protection defaults on and round-trips through custom presets",function()
    eq(settings.defaults().preserve_cinematic_shadows,true)
    eq(settings.sanitize({preserve_cinematic_shadows="false"}).preserve_cinematic_shadows,true)
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do
        eq(settings.builtin(name,{preserve_cinematic_shadows=false}).preserve_cinematic_shadows,true)
    end
    for _,value in ipairs({false,true}) do
        local cfg=settings.sanitize({preserve_cinematic_shadows=value})
        eq(cfg.preserve_cinematic_shadows,value)
        local slot=settings.sanitize_slots({{name="Shadows",settings=settings.preset_snapshot(cfg)}})[1]
        eq(settings.apply_preset(settings.defaults(),slot.settings).preserve_cinematic_shadows,value)
        for _,name in ipairs({"SD Shadows","HD Shadows"}) do
            eq(settings.shadow_preset(cfg,name).preserve_cinematic_shadows,value)
        end
    end
end)

print(tostring(count).." settings tests passed")
