-- Simulate the native boundary, including float and Vector3f conversion.

-- Test helpers --------------------------------------------------------------
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/atmosphere.lua"))()
local settings=require("RiseRehydrated/settings")
local count=0
local function check(value,message) assert(value,message) end
local function near(a,b) check(math.abs(a-b)<1e-9,tostring(a).." ~= "..tostring(b)) end
local function boot(options)
    options=options or {}
    local h={types={},failures={},writes={},cfg=settings.defaults(),status={},
        camera_reads=0,render_reads=0,component_reads={},observe_reads={}}
    local names={bloom="via.render.SoftBloom",fog="via.render.Fog",volume="via.render.VolumetricFogControl",render="via.render.RenderConfig"}
    Vector3f={new=function(x,y,z) return {x=x,y=y,z=z,vector=true} end}
    h.vector=function(x,y,z) return Vector3f.new(x,y,z) end
    h.bloom={Enabled=true,OutputRatio=.8,Threshold=1.3,SizeRate=1.5}
    h.fog={Enabled=true,Density=.00003,FMTDensity=.00004,MaxOpacity=.5,FMTMaxOpacity=.7,SkyMaxOpacity=.8,
        StartDistance=10,FMTStartDistance=20,BlendEnabled=false,BlendIntensity=.6,BlendEndDistance=120,BlendRange=50,
        InscatteringColor=h.vector(.2,.3,.4),FMTInscatteringColor=h.vector(.5,.6,.7),BlendInscatteringColor=h.vector(.8,.9,1.4)}
    h.types["via.Float3"]={}
    h.volume={Enabled=true};h.render={BloomEnable=true}
    local function method(fn,static)
        return {call=function(_,...) return fn(...) end,is_static=function() return static==true end}
    end
    for group,name in pairs(names) do
        local t={methods={}}
        function t:get_method(key)
            check(key~="get_BlendIntensity" and key~="set_BlendIntensity","removed intensity must not be resolved")
            if options.missing==name..":"..key then return nil end
            return self.methods[key]
        end
        function t:get_runtime_type() return self end
        h.types[name]=t
        for key in pairs(h[group]) do
            t.methods["get_"..key]=method(function(object) return object[key] end)
            t.methods["set_"..key]=method(function(object,value)
                if type(object[key])=="number" then check(math.type(value)=="float","native Single must receive a float") end
                if type(object[key])=="table" then check(value.vector and math.type(value.x)=="float","Float3 needs a Vector3f") end
                h.writes[#h.writes+1]={object=object,key=key,value=value}
                if object.fail==key then error("injected setter failure") end
                if object.ignore~=key then object[key]=value end
                if object.partial==key then error("injected partial setter failure") end
            end)
        end
    end
    local renderer={}
    function renderer:get_method(key)
        if key=="get_RenderConfig" then return method(function() h.render_reads=h.render_reads+1;return h.render end,true) end
    end
    h.types["via.render.Renderer"]=renderer
    for group,name in pairs({bloom="SoftBloom",fog="Fog"}) do
        h.types["snow.SnowPostEffectParam.PostEffectBase`1<via.render."..name..">"]={get_method=function(_,key)
            if key=="getComponent" then return method(function(params)
                h.observe_reads[group]=(h.observe_reads[group] or 0)+1;return params.object
            end) end
        end}
    end
    h.camera={bloom=h.bloom,fog=h.fog,volume=h.volume}
    h.new_camera=function(bloom,fog,volume) return {bloom=bloom,fog=fog,volume=volume} end
    sdk={find_type_definition=function(name)
            check(name~="via.render.VolumetricFogControl","removed feature must not be discovered")
            if options.no_float3 and name=="via.Float3" then return nil end
            return h.types[name]
        end,
        get_primary_camera=function()
            h.camera_reads=h.camera_reads+1
            local camera=h.camera
            if not camera then return nil end
            local go={components=camera,call=function(_,call,type)
                check(not options.cached_accessors,"uncached component accessor")
                check(call=="getComponent(System.Type)")
                for group,definition in pairs(names) do if h.types[definition]==type then
                    h.component_reads[group]=(h.component_reads[group] or 0)+1;return camera[group]
                end end
            end}
            return {game_object=go,call=function(_,name)
                check(not options.cached_accessors,"uncached camera accessor")
                check(name=="get_GameObject");return go
            end}
        end}
    if options.cached_accessors then
        h.types["via.Component"]={get_method=function(_,name)
            check(name=="get_GameObject()");h.cached_lookups=(h.cached_lookups or 0)+1
            return method(function(object)
                h.cached_objects=(h.cached_objects or 0)+1
                if not h.no_game_object then return object.game_object end
            end)
        end}
        h.types["via.GameObject"]={get_method=function(_,name)
            check(name=="getComponent(System.Type)");h.cached_lookups=(h.cached_lookups or 0)+1
            return method(function(object,runtime)
                h.cached_components=(h.cached_components or 0)+1
                if h.on_component then h.on_component() end
                for group,definition in pairs(names) do if h.types[definition]==runtime then return object.components[group] end end
            end)
        end}
    end
    h.params=function(object,apply,source)
        return {object=object,get_field=function(_,key)
            if key=="_ApplyEnable" then return apply~=false end
            local property=key:sub(2)
            if property=="Enable" then property="Enabled" end
            if property=="OuputRatio" then property="OutputRatio" end
            if property=="Threshould" then property="Threshold" end
            return (source or object)[property]
        end}
    end
    h.effective=options.profiles and setmetatable({}, {__index=h.cfg}) or h.cfg
    h.api=factory(h.effective,h.status,function(k,e) h.failures[#h.failures+1]=k..": "..tostring(e) end)
    return h
end
local function test(name,fn) fn();count=count+1;print("PASS atmosphere: "..name) end

-- Behavior checks -----------------------------------------------------------
test("default settings never write native properties",function()
    local h=boot();h.api.tick();h.api.reset()
    check(#h.writes==0 and h.status.bloom_seen==nil and h.status.fog_seen==nil)
end)
test("bloom disabling overrides both component and renderer and restores",function()
    local h=boot();h.cfg.disable_bloom=true;h.api.tick()
    check(not h.bloom.Enabled and not h.render.BloomEnable)
    h.cfg.disable_bloom=false;h.api.tick();check(h.bloom.Enabled and h.render.BloomEnable)
end)
test("disabled bloom originally stays disabled after reset",function()
    local h=boot();h.bloom.Enabled=false;h.render.BloomEnable=false;h.cfg.disable_bloom=true
    h.api.tick();h.api.reset();check(not h.bloom.Enabled and not h.render.BloomEnable)
end)
test("multipliers neither compound nor lose baseline when sliders change",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5
    h.api.tick();h.api.tick();near(h.bloom.OutputRatio,.4)
    h.cfg.bloom_intensity=2;h.api.tick();near(h.bloom.OutputRatio,1.6)
    h.cfg.custom_bloom_intensity=false;h.api.tick();near(h.bloom.OutputRatio,.8)
end)
test("threshold accepts exact endpoints and bloom size remains untouched",function()
    local h=boot();h.cfg.custom_bloom_threshold=true;h.cfg.bloom_threshold=0
    h.api.tick()
    near(h.bloom.Threshold,0);near(h.bloom.SizeRate,1.5);near(h.bloom.OutputRatio,.8)
    h.api.reset();near(h.bloom.Threshold,1.3);near(h.bloom.SizeRate,1.5)
end)
test("tiny fog densities can be zeroed and restored accurately",function()
    local h=boot();h.fog.Density=1e-8;h.cfg.custom_fog_density=true;h.cfg.fog_density=0;h.api.tick()
    check(h.fog.Density==0 and h.fog.FMTDensity==0)
    h.cfg.custom_fog_density=false;h.api.tick();near(h.fog.Density,1e-8);near(h.fog.FMTDensity,.00004)
end)
test("opacity and start distance cover mask and sky fields appropriately",function()
    local h=boot();h.cfg.custom_fog_opacity=true;h.cfg.fog_opacity=.25
    h.cfg.custom_fog_distance=true;h.cfg.fog_distance=0;h.api.tick()
    near(h.fog.MaxOpacity,.25);near(h.fog.FMTMaxOpacity,.25);near(h.fog.SkyMaxOpacity,.25)
    near(h.fog.StartDistance,0);near(h.fog.FMTStartDistance,0)
    h.api.reset();near(h.fog.MaxOpacity,.5);near(h.fog.StartDistance,10);near(h.fog.FMTStartDistance,20)
end)
test("distant blend can be enabled independently and restores its prior state",function()
    local h=boot();h.cfg.custom_far_fog=true
    h.cfg.far_fog_end=200;h.cfg.far_fog_range=100;h.api.tick()
    check(h.fog.BlendEnabled);near(h.fog.BlendIntensity,.6);near(h.fog.BlendEndDistance,200);near(h.fog.BlendRange,100)
    near(h.fog.Density,.00003);near(h.fog.StartDistance,10)
    h.cfg.custom_far_fog=false;h.api.tick()
    check(not h.fog.BlendEnabled);near(h.fog.BlendIntensity,.6);near(h.fog.BlendEndDistance,120)
end)
test("expanded fog distances reach native setters and restore the scene baseline",function()
    local h=boot();h.cfg.custom_fog_distance=true;h.cfg.fog_distance=7500
    h.cfg.custom_far_fog=true;h.cfg.far_fog_end=10000;h.cfg.far_fog_range=6500;h.api.tick()
    near(h.fog.StartDistance,7500);near(h.fog.FMTStartDistance,7500)
    near(h.fog.BlendEndDistance,10000);near(h.fog.BlendRange,6500)
    h.api.reset();near(h.fog.StartDistance,10);near(h.fog.FMTStartDistance,20)
    near(h.fog.BlendEndDistance,120);near(h.fog.BlendRange,50)
end)
test("fog bypass restores without touching volumetric fog",function()
    local h=boot();h.cfg.disable_fog=true;h.api.tick();check(not h.fog.Enabled and h.volume.Enabled)
    h.cfg.disable_fog=false;h.api.tick();check(h.fog.Enabled and h.volume.Enabled)
    h.cfg.enabled=false;h.api.tick();check(h.volume.Enabled)
end)
test("near and distant colors are independent and restore exact scene HDR values",function()
    local h=boot();h.cfg.custom_fog_color=true;h.cfg.fog_red=.1;h.cfg.fog_green=.4;h.cfg.fog_blue=.9
    h.api.tick();near(h.fog.InscatteringColor.x,.1);near(h.fog.FMTInscatteringColor.x,.1)
    near(h.fog.BlendInscatteringColor.z,1.4);check(not h.fog.BlendEnabled)
    h.cfg.custom_far_fog_color=true;h.cfg.far_fog_red=.3;h.api.tick()
    near(h.fog.BlendInscatteringColor.x,.3);check(not h.fog.BlendEnabled,"color must not enable distant fog")
    h.cfg.custom_fog_color=false;h.api.tick();near(h.fog.InscatteringColor.x,.2);near(h.fog.FMTInscatteringColor.x,.5)
    h.api.reset();near(h.fog.BlendInscatteringColor.z,1.4)
end)
test("vector snapshots do not alias mutable native getter values",function()
    local h=boot();h.cfg.custom_fog_color=true;h.api.tick()
    h.fog.InscatteringColor.x=.25;h.api.tick();near(h.fog.InscatteringColor.x,1)
    h.api.reset();near(h.fog.InscatteringColor.x,.25)
end)
test("scene color updates and later external colors survive toggles",function()
    local h=boot();h.cfg.custom_far_fog_color=true;h.api.tick()
    h.fog.BlendInscatteringColor=h.vector(.3,.4,.5)
    h.api.observe(nil,h.params(h.fog));h.api.tick();near(h.fog.BlendInscatteringColor.x,1)
    h.cfg.disable_fog=true;h.api.tick();near(h.fog.BlendInscatteringColor.x,.3)
    h.cfg.disable_fog=false;h.api.tick()
    h.fog.BlendInscatteringColor=h.vector(.6,.7,.8);h.api.reset();near(h.fog.BlendInscatteringColor.x,.6)
end)
test("missing color API prevents partial overrides",function()
    for _,options in ipairs({{no_float3=true},{missing="via.render.Fog:set_FMTInscatteringColor"}}) do
        local h=boot(options);h.cfg.custom_fog_color=true;h.api.tick();near(h.fog.InscatteringColor.x,.2)
        check(not h.api.fog_color)
    end
end)
test("failed color restoration retries with an independent saved vector",function()
    local h=boot();h.cfg.custom_fog_color=true;h.api.tick()
    h.fog.fail="InscatteringColor";h.api.reset();check(#h.failures>0)
    h.fog.fail=nil;h.api.reset();near(h.fog.InscatteringColor.z,.4)
end)
test("bypass restores dependent sliders without touching tonemapping",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=0
    h.cfg.custom_fog_density=true;h.cfg.fog_density=0;h.api.tick()
    h.cfg.disable_bloom=true;h.cfg.disable_fog=true;h.api.tick()
    near(h.bloom.OutputRatio,.8);near(h.fog.Density,.00003)
    h.cfg.disable_tonemapping=true;h.cfg.disable_bloom=false;h.cfg.disable_fog=false;h.api.tick()
    near(h.bloom.OutputRatio,0);near(h.fog.Density,0)
end)
test("external changes become the new multiplier baseline",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5;h.api.tick()
    h.bloom.OutputRatio=1.2;h.api.tick();near(h.bloom.OutputRatio,.6)
    h.api.reset();near(h.bloom.OutputRatio,1.2)
end)
test("new scene values equal to last output are still treated as fresh inputs",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5;h.api.tick()
    h.api.observe(h.params(h.bloom),nil);h.api.tick();near(h.bloom.OutputRatio,.2)
    h.api.reset();near(h.bloom.OutputRatio,.4)
end)
test("disabled scene application does not recapture the multiplied value",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5;h.api.tick()
    h.api.observe(h.params(h.bloom,false),nil);h.api.tick();near(h.bloom.OutputRatio,.4)
    h.api.reset();near(h.bloom.OutputRatio,.8)
end)
test("root updates without a matching component application do not compound",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5;h.api.tick()
    h.api.observe(h.params(h.bloom,true,{OutputRatio=.8}),nil);h.api.tick();near(h.bloom.OutputRatio,.4)
    h.api.reset();near(h.bloom.OutputRatio,.8)
end)
test("unobserved external writes are preserved on reset",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=0;h.api.tick()
    h.bloom.OutputRatio=.3;h.api.reset();near(h.bloom.OutputRatio,.3)
end)
test("camera switches restore former component and capture new baseline",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5;h.api.tick()
    local fresh={Enabled=true,OutputRatio=1.2,Threshold=2,SizeRate=.8}
    h.camera=h.new_camera(fresh,h.fog,h.volume);h.api.tick();near(h.bloom.OutputRatio,.8);near(fresh.OutputRatio,.6)
    h.camera=nil;h.api.tick();near(fresh.OutputRatio,1.2)
end)
test("missing getter/setter prevents partial multi-property overrides",function()
    for _,missing in ipairs({"via.render.RenderConfig:set_BloomEnable","via.render.Fog:set_FMTDensity","via.render.Fog:set_BlendRange"}) do
        local h=boot({missing=missing});h.cfg.disable_bloom=true;h.cfg.custom_fog_density=true;h.cfg.fog_density=0
        h.cfg.custom_far_fog=true;h.api.tick()
        if missing:find("BloomEnable") then check(h.bloom.Enabled and h.render.BloomEnable) end
        if missing:find("FMTDensity") then near(h.fog.Density,.00003) end
        if missing:find("BlendRange") then check(not h.fog.BlendEnabled) end
    end
end)
test("no camera component fails quietly and source fallback is available",function()
    local h=boot();h.camera={};h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5
    h.api.tick();check(#h.writes==0 and not h.status.bloom_seen and #h.failures==0)
    h.api.observe(h.params(h.bloom),nil);h.api.tick();near(h.bloom.OutputRatio,.4)
end)
test("failed restorations retain the baseline for a later retry",function()
    local h=boot();h.cfg.custom_bloom_threshold=true;h.cfg.bloom_threshold=0;h.api.tick()
    h.bloom.fail="Threshold";h.api.reset();check(#h.failures>0);near(h.bloom.Threshold,0)
    h.bloom.fail=nil;h.api.reset();near(h.bloom.Threshold,1.3)
end)
test("partial setter failure can still be restored",function()
    local h=boot();h.cfg.custom_bloom_threshold=true;h.cfg.bloom_threshold=0;h.bloom.partial="Threshold"
    h.api.tick();near(h.bloom.Threshold,0);check(#h.failures>0)
    h.bloom.partial=nil;h.cfg.enabled=false;h.api.tick();near(h.bloom.Threshold,1.3)
end)
test("native rejection reports a mismatch instead of success",function()
    local h=boot();h.cfg.custom_bloom_threshold=true;h.cfg.bloom_threshold=0;h.bloom.ignore="Threshold"
    h.api.tick();check(#h.failures>0);near(h.bloom.Threshold,1.3)
end)
test("idle bloom and fog avoid all camera, source and renderer queries",function()
    local h=boot()
    for _=1,100 do h.api.observe(h.params(h.bloom),h.params(h.fog));h.api.tick() end
    check(h.camera_reads==0 and h.render_reads==0 and next(h.component_reads)==nil and next(h.observe_reads)==nil)
    check(#h.writes==0)
end)

test("fog-only settings leave bloom and renderer discovery idle",function()
    local h=boot();h.cfg.custom_fog_density=true;h.cfg.fog_density=.5
    h.api.observe(h.params(h.bloom),h.params(h.fog));h.api.tick()
    check(h.component_reads.fog==1 and h.component_reads.bloom==nil and h.render_reads==0)
    check(h.observe_reads.fog==1 and h.observe_reads.bloom==nil)
    near(h.fog.Density,.000015)
end)

test("bloom-only settings leave fog discovery idle and capture fresh values",function()
    local h=boot();h.api.tick();h.bloom.OutputRatio=1.2
    h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5
    h.api.observe(h.params(h.bloom),h.params(h.fog));h.api.tick()
    check(h.component_reads.bloom==1 and h.component_reads.fog==nil and h.render_reads==0)
    check(h.observe_reads.bloom==1 and h.observe_reads.fog==nil)
    near(h.bloom.OutputRatio,.6)
    h.cfg.custom_bloom_intensity=false;h.api.tick();near(h.bloom.OutputRatio,1.2)
    local reads=h.camera_reads
    for _=1,100 do h.api.observe(h.params(h.bloom),h.params(h.fog));h.api.tick() end
    check(h.camera_reads==reads)
end)

test("disabled fog keeps pending restoration alive through failure and camera loss",function()
    local h=boot();h.cfg.custom_fog_color=true;h.api.tick()
    h.fog.fail="InscatteringColor";h.cfg.enabled=false;h.api.tick()
    check(#h.failures==1);near(h.fog.InscatteringColor.x,1);near(h.fog.FMTInscatteringColor.x,.5)
    h.camera=nil;h.fog.fail=nil
    h.api.observe(nil,h.params(h.fog,true,{InscatteringColor=h.vector(.2,.3,.4)}));h.api.tick()
    near(h.fog.InscatteringColor.x,.2)
    local reads=h.camera_reads;h.api.tick();check(h.camera_reads==reads)
end)

test("contextual fog multipliers do not accumulate and off restores global or vanilla",function()
    local h=boot({profiles=true});h.cfg.custom_fog_density=true;h.cfg.fog_density=1.2
    h.api.tick();near(h.fog.Density,.000036)
    h.effective.custom_fog_density=true
    for _,value in ipairs({.5,1,1.5,.7,.2}) do
        h.effective.fog_density=value;h.api.tick();h.api.tick();near(h.fog.Density,.00003*value)
        near(h.fog.FMTDensity,.00004*value)
    end
    for key in pairs(h.effective) do h.effective[key]=nil end
    h.api.tick();near(h.fog.Density,.000036)
    h.effective.custom_fog_density=false;h.api.tick();near(h.fog.Density,.00003)
end)
test("contextual colors, distances and fog visibility restore owned scene values",function()
    local h=boot({profiles=true});local e=h.effective
    e.custom_fog_color=true;e.fog_red=.1;e.fog_green=.2;e.fog_blue=.3
    e.custom_far_fog=true;e.far_fog_end=9000;e.far_fog_range=8500;e.custom_fog_distance=true;e.fog_distance=7000
    h.api.tick();near(h.fog.InscatteringColor.x,.1);near(h.fog.StartDistance,7000);near(h.fog.BlendEndDistance,9000)
    e.disable_fog=true;h.api.tick();assert(not h.fog.Enabled)
    near(h.fog.InscatteringColor.x,.2);near(h.fog.StartDistance,10);near(h.fog.BlendEndDistance,120)
    for key in pairs(e) do e[key]=nil end
    h.api.tick();assert(h.fog.Enabled);near(h.fog.InscatteringColor.x,.2)
end)
test("switching cameras with active profiles preserves both scene baselines",function()
    local h=boot({profiles=true});h.effective.custom_fog_density=true;h.effective.fog_density=.5
    h.api.tick();local old=h.fog
    local current={};for key,value in pairs(old) do current[key]=value end
    current.Density=.00008;current.FMTDensity=.0001
    h.camera=h.new_camera(h.bloom,current,h.volume);h.effective.fog_density=.25;h.api.tick()
    near(old.Density,.00003);near(current.Density,.00002);near(current.FMTDensity,.000025)
    h.api.reset();near(current.Density,.00008)
end)
test("after profile restoration disabled fog performs no more discovery",function()
    local h=boot({profiles=true});h.effective.custom_fog_density=true;h.effective.fog_density=.5;h.api.tick()
    for key in pairs(h.effective) do h.effective[key]=nil end
    h.api.tick();local reads=h.camera_reads
    for _=1,100 do h.api.tick();h.api.observe(nil,h.params(h.fog)) end
    check(h.camera_reads==reads);near(h.fog.Density,.00003)
end)

test("cached camera accessors preserve bloom and fog ownership across a camera change",function()
    local h=boot({cached_accessors=true});h.cfg.custom_fog_density=true;h.cfg.custom_bloom_intensity=true
    h.api.tick();local lookups=h.cached_lookups
    local next_fog={};for key,value in pairs(h.fog) do next_fog[key]=value end
    next_fog.Density=.00009;next_fog.FMTDensity=.00012
    h.camera=h.new_camera(h.bloom,next_fog,h.volume);h.api.tick()
    near(h.fog.Density,.00003);check(h.cached_lookups==lookups and h.cached_objects==2 and #h.failures==0)
    h.cfg.enabled=false;h.api.tick();near(next_fog.Density,.00009)
end)
test("cached nil camera owners do not fall back to another native lookup",function()
    local h=boot({cached_accessors=true});h.cfg.custom_fog_density=true;h.no_game_object=true
    h.api.tick();check(h.cached_objects==1 and not h.cached_components and #h.failures==0)
end)

test("disabled atmosphere keeps failed restorations live before its idle exit",function()
    local h=boot();h.cfg.custom_fog_density=true;h.cfg.fog_density=.5;h.api.tick()
    h.cfg.enabled=false;h.fog.fail="Density";h.api.tick();near(h.fog.Density,.000015)
    local reads=h.camera_reads;h.api.tick();check(h.camera_reads>reads)
    h.fog.fail=nil;h.api.tick();near(h.fog.Density,.00003)
    reads=h.camera_reads;for _=1,120 do h.api.tick() end
    check(h.camera_reads==reads and h.status.fog_seen==nil and #h.failures>0)
    h.cfg.enabled=true;h.api.tick();near(h.fog.Density,.000015)
    h.api.reset();near(h.fog.Density,.00003)
end)

test("bloom partial writes preserve per-control restoration through disable and reset",function()
    local h=boot();h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.25
    h.bloom.partial="OutputRatio";h.api.tick();near(h.bloom.OutputRatio,.2);check(#h.failures==1)
    h.bloom.partial=nil;h.cfg.enabled=false;h.api.tick();near(h.bloom.OutputRatio,.8)
    h.cfg.enabled=true;h.cfg.bloom_intensity=.5;h.api.tick();near(h.bloom.OutputRatio,.4)
    h.api.reset();near(h.bloom.OutputRatio,.8)
end)

test("a renderer-only restoration prevents the idle exit",function()
    local h=boot();h.cfg.disable_bloom=true;h.api.tick()
    h.cfg.disable_bloom=false;h.render.fail="BloomEnable";h.api.tick()
    check(h.bloom.Enabled and not h.render.BloomEnable and #h.failures==1)
    local reads=h.render_reads;h.render.fail=nil;h.api.tick()
    check(h.render.BloomEnable and h.render_reads==reads+1)
    reads=h.render_reads;h.api.tick();check(h.render_reads==reads)
end)

test("idle updates discard unconsumed scene fallbacks",function()
    local h=boot();h.cfg.custom_fog_density=true;h.cfg.fog_density=.5
    h.api.observe(nil,h.params(h.fog));h.cfg.custom_fog_density=false;h.api.tick()
    h.camera=nil;h.cfg.custom_fog_density=true;h.api.tick()
    check(h.status.fog_seen==false and #h.writes==0);near(h.fog.Density,.00003)
end)

test("cached color targets follow every RGB channel and restore on reset",function()
    local h=boot();h.cfg.custom_fog_color=true
    h.cfg.fog_red=.1;h.cfg.fog_green=.2;h.cfg.fog_blue=.3;h.api.tick()
    h.cfg.fog_blue=.8;h.api.tick();near(h.fog.InscatteringColor.z,.8)
    h.cfg.fog_red=.6;h.api.tick();near(h.fog.InscatteringColor.x,.6)
    h.cfg.fog_green=.7;h.api.tick();near(h.fog.InscatteringColor.y,.7)
    h.api.reset();near(h.fog.InscatteringColor.x,.2);near(h.fog.InscatteringColor.y,.3);near(h.fog.InscatteringColor.z,.4)
end)

test("new color targets cannot mutate a pending old-camera restoration",function()
    local h=boot();h.cfg.custom_fog_color=true
    h.cfg.fog_red=.1;h.cfg.fog_green=.2;h.cfg.fog_blue=.3;h.api.tick()
    local old=h.fog;local fresh={};for k,v in pairs(old) do fresh[k]=v end
    fresh.InscatteringColor=h.vector(.6,.5,.4);fresh.FMTInscatteringColor=h.vector(.9,.8,.7)
    old.fail="InscatteringColor";h.camera=h.new_camera(h.bloom,fresh,h.volume)
    h.cfg.fog_red=.4;h.cfg.fog_green=.3;h.cfg.fog_blue=.2;h.api.tick();check(#h.failures==1)
    old.fail=nil;h.cfg.enabled=false;h.api.tick()
    near(old.InscatteringColor.x,.2);near(old.InscatteringColor.y,.3);near(old.InscatteringColor.z,.4)
    near(fresh.InscatteringColor.x,.6);near(fresh.InscatteringColor.y,.5);near(fresh.InscatteringColor.z,.4)
end)

test("discovery scratch never supplies components from an earlier tick",function()
    local h=boot({cached_accessors=true});h.cfg.custom_fog_density=true;h.cfg.fog_density=.5;h.api.tick()
    h.camera=nil;h.api.tick();near(h.fog.Density,.00003);check(h.status.fog_seen==false)
    h.camera=h.new_camera(h.bloom,h.fog,h.volume);h.api.tick();near(h.fog.Density,.000015)
    h.api.reset();near(h.fog.Density,.00003)
end)

test("nested discovery cannot overwrite the outer update's scratch",function()
    for _,trigger in ipairs({1,2}) do
        local h=boot({cached_accessors=true});h.cfg.custom_fog_density=true;h.cfg.fog_density=.5
        h.cfg.custom_bloom_intensity=true;h.cfg.bloom_intensity=.5
        local other_fog={};for k,v in pairs(h.fog) do other_fog[k]=v end
        other_fog.Density=.00009;other_fog.FMTDensity=.00012
        local other_bloom={Enabled=true,OutputRatio=.6,Threshold=1.3}
        local outer=h.camera;local entered=false
        h.on_component=function()
            if not entered and h.cached_components==trigger then
                entered=true;h.camera=h.new_camera(other_bloom,other_fog,h.volume)
                h.api.tick();h.camera=outer
            end
        end
        h.api.tick();check(entered and #h.failures==0)
        near(h.bloom.OutputRatio,.4);near(h.fog.Density,.000015)
        near(other_bloom.OutputRatio,.6);near(other_fog.Density,.00009)
        h.api.reset();near(h.bloom.OutputRatio,.8);near(h.fog.Density,.00003)
    end
end)

test("active discovery consumes its observed fallback only once",function()
    for _,group in ipairs({"bloom","fog"}) do
        local h=boot();h.cfg[group=="bloom" and "custom_bloom_intensity" or "custom_fog_density"]=true
        h.cfg[group=="bloom" and "bloom_intensity" or "fog_density"]=.5
        h.camera=nil
        if group=="bloom" then h.api.observe(h.params(h.bloom),nil)
        else h.api.observe(nil,h.params(h.fog)) end
        h.api.tick();check(h.status[group.."_seen"]==true)
        if group=="bloom" then near(h.bloom.OutputRatio,.4) else near(h.fog.Density,.000015) end
        h.api.tick();check(h.status[group.."_seen"]==false,"consumed fallback survived into another update")
        if group=="bloom" then near(h.bloom.OutputRatio,.8) else near(h.fog.Density,.00003) end
        h.api.reset();check(#h.failures==0)
    end
end)

test("unexpected tick errors propagate unchanged after discovery scratch cleanup",function()
    local h=boot();local message="injected unguarded configuration failure"
    local mt={__index=function() error(message,0) end};h.cfg.enabled=nil;setmetatable(h.cfg,mt)
    local ok,err=pcall(h.api.tick);check(not ok and err==message,"tick swallowed or rewrote its error")
    setmetatable(h.cfg,nil);h.cfg.enabled=true;h.cfg.custom_fog_density=true;h.cfg.fog_density=.5
    h.api.tick();near(h.fog.Density,.000015);check(#h.failures==0)
    h.api.reset();near(h.fog.Density,.00003)
end)

print(count.." atmosphere tests passed (mock host, not visual validation).")
