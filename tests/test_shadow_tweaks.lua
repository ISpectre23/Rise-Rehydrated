-- Test host -----------------------------------------------------------------
local settings=require("RiseRehydrated/settings")
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/shadow_tweaks.lua"))()
local total=0
local function test(name,fn) fn();total=total+1;print("PASS native shadows: "..name) end
local function f(n) return string.unpack("f",string.pack("f",n))+0.0 end
local function vec(x,y,z,w) local v={x=f(x),y=f(y)};if z then v.z=f(z);v.w=f(w) end;return v end
local function clone(value)
    if type(value)~="table" then return value end
    local out={};for k,v in pairs(value) do out[k]=v end;return out
end
local controls={};for _,c in ipairs(settings.shadow_controls) do controls[c.id]=c end
local function boot(missing)
    missing=missing or {}
    local h={now=0,frames=0,clock_reads=0,cfg=settings.defaults(),status={},errors={},writes=0,reads=0,scene_reads=0,scans=0,items=0,lookups=0,property_reads={}}
    local kinds={ShadowMinimumAreaSize="number",MinimumFarPlane="number",MaximumNearPlane="number"};for _,c in ipairs(settings.shadow_controls) do kinds[c.property]=c.kind end
    local types={}
    for _,name in ipairs({"via.Camera","via.render.DirectionalLight","via.SceneManager","snow.stage.StageLightManager",
        "snow.stage.StageLightManager.MainDirectionalLight","System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>"}) do
        local t={name=name};types[name]=t
        function t:is_a(other) return self==other end
        function t:get_method(name)
            h.lookups=h.lookups+1;if missing[name] then return end
            return {is_static=function() return not missing.nonstatic end,call=function(_,object,value)
                if name=="get_CurrentScene()" then
                    assert(object==nil);h.scene_reads=h.scene_reads+1
                    if h.fail_scene then error("scene unavailable") end
                    return h.scene
                end
                if name=="get_Count()" then assert(object==h.list);return h.size or #h.list.values end
                if name=="get_Item(System.Int32)" then
                    assert(object==h.list and math.type(value)=="integer");h.items=h.items+1
                    if h.fail_item==value then error("item unavailable") end
                    return h.list.values[value+1]
                end
                if name=="get_NearClipPlane()" or name=="get_FarClipPlane()" then
                    assert(object==h.camera);h.camera_reads=(h.camera_reads or 0)+1
                    return name=="get_NearClipPlane()" and h.camera.near or h.camera.far
                end
                assert(object:get_type_definition()==types["via.render.DirectionalLight"])
                local property=assert(name:match("^[gs]et_([^%(]+)"));local kind=assert(kinds[property],property)
                if name:sub(1,4)=="get_" then
                    h.reads=h.reads+1;h.property_reads[property]=(h.property_reads[property] or 0)+1
                    if object.fail_read==property then error("property unavailable") end
                    if h.alias_getter then return object.values[property] end
                    return clone(object.values[property])
                end
                h.writes=h.writes+1
                if kind=="number" then assert(math.type(value)=="float");value=f(value)
                elseif kind=="boolean" then assert(type(value)=="boolean")
                else assert(type(value)=="table" and math.type(value.x)=="float");value=clone(value) end
                if object.reject==property then return end
                object.values[property]=value
                if object.fail_once==property then object.fail_once=nil;error("setter failed after write") end
            end}
        end
        function t:get_field(name)
            h.lookups=h.lookups+1;if missing[name] then return end
            return {get_data=function(_,object)
                if name=="_MainDirectionalLight" then assert(object==h.manager);return h.list end
                assert(name=="_Component");return object.component
            end}
        end
    end
    local function object(name) return {get_type_definition=function() return types[name] end,get_address=function(self) return self end} end
    function h.light(area,partition)
        local light=object("via.render.DirectionalLight");light.manual_refs=0;light.values={}
        for _,c in ipairs(settings.shadow_controls) do
            local axis=c.axis
            if axis then light.values[c.property]=light.values[c.property] or {};light.values[c.property][axis]=f(c.default)
            elseif c.kind=="boolean" then light.values[c.property]=c.default
            else light.values[c.property]=f(c.default) end
        end
        light.values.MinimumFarPlane=f(0);light.values.MaximumNearPlane=f(0x1.fffffep127);light.values.ShadowDepthBias=f(area or 1)
        light.values.ShadowMinimumAreaSize=f(area or 1);light.values.Partition=partition or vec(.05,.15,.5,1)
        function light:add_ref() self.manual_refs=self.manual_refs+1;error("Borrowed lights use automatic Lua references") end
        function light:release() self.manual_refs=self.manual_refs+1;error("Borrowed lights use automatic Lua references") end
        return light
    end
    function h.set_lights(values)
        h.list=object("System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>");h.list.values={}
        for _,light in ipairs(values) do
            local item=object("snow.stage.StageLightManager.MainDirectionalLight");item.component=light;h.list.values[#h.list.values+1]=item
        end
    end
    function h.enable(id,value)
        local c=assert(controls[id],id);h.cfg.shadow_tweaks=true;h.cfg[c.toggle]=true
        if value~=nil then h.cfg[c.key]=value end
    end
    function h.disable(id) h.cfg[controls[id].toggle]=false end
    h.a=h.light();h.b=h.light(.6,vec(.02,.1,.4,2));h.set_lights({h.a,h.b})
    h.manager=object("snow.stage.StageLightManager");h.scene=object("via.Scene")
    h.camera=object("via.Camera");h.camera.near=f(.1);h.camera.far=f(5000)
    sdk={get_primary_camera=function()return not h.no_camera and h.camera or nil end,find_type_definition=function(name) h.lookups=h.lookups+1;if not missing[name] then return types[name] end end,
        get_managed_singleton=function(name)
            assert(name=="snow.stage.StageLightManager");h.scans=h.scans+1
            if h.fail_scan then error("manager unavailable") end;return h.manager
        end}
    Vector2f=not missing.Vector2f and {new=vec} or nil;Vector4f=not missing.Vector4f and {new=vec} or nil
    h.api=factory(h.cfg,h.status,function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end,function() h.clock_reads=h.clock_reads+1;return h.now end)
    function h.tick(n) for _=1,n or 1 do h.frames=h.frames+1;h.now=h.frames/60;h.api.tick() end end
    return h
end

-- Application and ownership -------------------------------------------------
test("inactive tweaks perform no native discovery or property work",function()
    local h=boot();local lookups=h.lookups;h.cfg.custom_shadow_bias=true;h.tick(120)
    assert(h.reads==0 and h.writes==0 and h.scans==0 and h.scene_reads==0 and h.lookups==lookups)
end)
test("the master converts distances and leaves native projection inputs untouched",function()
    local h=boot();h.a.values.MinimumFarPlane=f(10000);h.a.values.ShadowDepthBias=f(.02)
    local original=h.a.values.Partition;h.cfg.shadow_tweaks=true;h.tick()
    assert(h.a.values.ShadowMinimumAreaSize==1 and h.a.values.MinimumFarPlane==10000)
    assert(h.a.values.MaximumNearPlane==f(0x1.fffffep127) and h.a.values.ShadowDepthBias==f(.01))
    assert(h.a.values.CullingScaler.x==1 and h.a.values.CullingScaler.w==4)
    assert(not h.property_reads.ShadowBias and not h.property_reads.ShadowSlopeBias)
    assert(h.property_reads.Partition and not h.property_reads.ShadowDistance)
    h.cfg.shadow_tweaks=false;h.tick()
    assert(h.a.values.ShadowMinimumAreaSize==1 and h.a.values.MinimumFarPlane==10000 and h.a.values.ShadowDepthBias==f(.02))
    assert(h.a.values.Partition.x==original.x and h.a.values.Partition.w==original.w)
end)

test("edits are direct engine values and unchanged targets avoid setters",function()
    local h=boot();h.enable("depth_bias",.7);h.tick();local writes,lookups=h.writes,h.lookups
    h.tick(120);assert(h.writes==writes and h.lookups==lookups and h.scans==3)
    assert(h.a.values.ShadowDepthBias==f(.7) and h.b.values.ShadowDepthBias==f(.7))
end)
test("allowed scalar endpoints reach native setters without remapping",function()
    for _,c in ipairs(settings.shadow_controls) do if c.kind=="number" then
        for _,v in ipairs({c.range[1],c.range[2],c.default,1e-8}) do
            local h=boot();local original=h.a.values[c.property];h.enable(c.id,v);h.tick()
            assert(h.a.values[c.property]==f(v),c.id);h.cfg.shadow_tweaks=false;h.tick()
            assert(h.a.values[c.property]==original and not h.status.shadow_detail.error,c.id)
        end
    end end
end)
test("invalid values skip only their property and preserve the other controls",function()
    for _,v in ipairs({-10.001,10.001,math.huge,-math.huge,0/0,1e39,"bad"}) do
        local h=boot();h.cfg.shadow_tweaks=true;h.cfg.shadow_depth_bias=v;h.tick()
        assert(h.a.values.ShadowDepthBias==1 and not h.property_reads.ShadowDepthBias)
    end
end)
test("culling uses one independent four-component value and restores originals",function()
    local h=boot();h.b.values.CullingScaler=vec(.2,.3,.4,.5)
    h.cfg.shadow_tweaks=true;h.cfg.shadow_culling_x=0;h.cfg.shadow_culling_z=32;h.tick()
    assert(h.a.values.CullingScaler.x==0 and h.a.values.CullingScaler.y==1 and h.a.values.CullingScaler.z==32)
    h.cfg.shadow_culling_y=8;h.tick();assert(h.a.values.CullingScaler.x==0 and h.a.values.CullingScaler.y==8)
    h.cfg.shadow_tweaks=false;h.tick()
    assert(h.a.values.CullingScaler.x==1 and h.b.values.CullingScaler.w==f(.5))
end)
test("native restoration preserves original values outside user input ranges",function()
    local h=boot();local originals={}
    for _,c in ipairs(settings.shadow_controls) do
        local value=f(c.range[2]+1)
        if c.kind=="number" then h.a.values[c.property]=value
        else h.a.values[c.property][c.axis]=value end
        originals[c.key]=value;h.enable(c.id,c.default)
    end
    h.tick();assert(not h.status.shadow_detail.error)
    h.cfg.shadow_tweaks=false;h.tick();assert(not h.status.shadow_detail.error)
    for _,c in ipairs(settings.shadow_controls) do
        local actual=h.a.values[c.property];if c.axis then actual=actual[c.axis] end
        assert(actual==originals[c.key],c.key)
    end
    local reads,scans=h.reads,h.scans;h.tick(120);assert(h.reads==reads and h.scans==scans)
end)

test("optional bias switches restore independently and stay dormant without the master",function()
    local h=boot();h.a.values.ShadowBias=f(.02);h.a.values.ShadowSlopeBias=f(.1)
    h.enable("bias",.03);h.enable("slope_bias",.2);h.tick()
    assert(h.a.values.ShadowBias==f(.03) and h.a.values.ShadowSlopeBias==f(.2))
    h.disable("bias");h.tick();assert(h.a.values.ShadowBias==f(.02) and h.a.values.ShadowSlopeBias==f(.2))
    h.cfg.shadow_tweaks=false;h.tick();assert(h.a.values.ShadowSlopeBias==f(.1))
    local reads,scans=h.reads,h.scans;h.tick(120);assert(h.reads==reads and h.scans==scans)
end)
test("external changes become the restoration baseline and unobserved changes survive",function()
    local h=boot();h.enable("depth_bias",.7);h.tick();h.a.values.ShadowDepthBias=f(.8);h.tick()
    h.b.values.ShadowDepthBias=f(.9);h.cfg.shadow_tweaks=false;h.tick()
    assert(h.a.values.ShadowDepthBias==f(.8) and h.b.values.ShadowDepthBias==f(.9))
end)
test("streamed lights restore before their cached wrappers are dropped",function()
    local h=boot();h.enable("depth_bias",.7);h.tick();local c=h.light(.8)
    h.set_lights({c});h.scene={get_address=function(self) return self end};h.tick()
    assert(h.a.values.ShadowDepthBias==1 and h.b.values.ShadowDepthBias==f(.6))
    assert(c.values.ShadowDepthBias==f(.7));h.api.reset();assert(c.values.ShadowDepthBias==f(.8))
    assert(h.a.manual_refs==0 and h.b.manual_refs==0 and c.manual_refs==0)
end)
test("same-scene inventory refresh is bounded and duplicates are harmless",function()
    local h=boot();h.set_lights({h.a,h.a});h.enable("depth_bias",.7);h.tick()
    assert(h.status.shadow_detail.lights==1 and h.scans==1)
    h.set_lights({h.b});h.tick(59);assert(h.scans==1);h.tick();assert(h.scans==2)
    assert(h.a.values.ShadowDepthBias==1 and h.b.values.ShadowDepthBias==f(.7))
end)
test("discovery errors restore stale state and retries remain throttled",function()
    local h=boot();h.enable("depth_bias",.7);h.tick();h.fail_scan=true;h.scene={get_address=function(self) return self end};h.tick()
    assert(h.status.shadow_detail.error and h.a.values.ShadowDepthBias==1 and h.scans==2)
    h.fail_scan=false;h.tick(59);assert(h.scans==2);h.tick();assert(h.scans==3 and not h.status.shadow_detail.error)
end)
test("missing scenes and invalid inventories never apply partial scans",function()
    for _,kind in ipairs({"manager","list","entry","component","count","partial"}) do
        local h=boot();h.cfg.shadow_tweaks=true
        if kind=="manager" then h.manager=h.a elseif kind=="list" then h.list=h.a
        elseif kind=="entry" then h.list.values[1]=h.a elseif kind=="component" then h.list.values[1].component=h.manager
        elseif kind=="count" then h.size=129 else h.fail_item=1 end
        h.tick();assert(h.status.shadow_detail.error and h.writes==0)
    end
    local h=boot();h.cfg.shadow_tweaks=true;h.tick();h.scene=nil;h.tick();assert(h.a.values.ShadowDepthBias==1)
end)
test("write failures retain restoration state and retry on a changed value",function()
    local h=boot();h.a.fail_once="ShadowDepthBias";h.enable("depth_bias",.7);h.tick()
    assert(h.status.shadow_detail.error);h.cfg.shadow_depth_bias=.8;h.tick()
    assert(h.a.values.ShadowDepthBias==f(.8) and not h.status.shadow_detail.error)
    h.cfg.shadow_tweaks=false;h.tick();assert(h.a.values.ShadowDepthBias==1)
end)
test("failed restoration retains ownership for a later successful retry",function()
    local h=boot();h.enable("depth_bias",.7);h.tick();h.a.reject="ShadowDepthBias"
    h.cfg.shadow_tweaks=false;h.tick();assert(h.status.shadow_detail.error and h.a.values.ShadowDepthBias==f(.7))
    h.a.reject=nil;h.tick();assert(h.a.values.ShadowDepthBias==1 and not h.status.shadow_detail.error)
end)
test("unsupported metadata disables only the affected properties",function()
    local h=boot({["set_ShadowBias(System.Single)"]=true,Vector4f=true});h.cfg.shadow_tweaks=true;h.cfg.custom_shadow_bias=true;h.tick()
    assert(not h.status.shadow_detail.controls.shadow_bias and not h.status.shadow_detail.controls.shadow_culling_x)
    assert(h.a.values.ShadowDepthBias==f(.01) and not h.property_reads.ShadowBias)
end)
test("shutdown restores and stops discovery without manual reference operations",function()
    local h=boot();h.enable("depth_bias",.7);h.tick();h.api.reset();local reads,scans=h.reads,h.scans
    h.tick(120);assert(h.reads==reads and h.scans==scans and h.a.manual_refs==0 and h.b.manual_refs==0)
end)
test("each unchecked parameter restores only its own values then stops being read",function()
    for _,option in ipairs(settings.shadow_options) do
        local h=boot();h.cfg.shadow_tweaks=true;h.cfg[option.toggle]=true
        local originals={}
        for _,c in ipairs(option.controls) do
            originals[c.key]=c.axis and h.a.values[c.property][c.axis] or h.a.values[c.property]
            h.cfg[c.key]=c.default+.1
        end
        h.tick();h.cfg[option.toggle]=false;h.tick()
        for _,c in ipairs(option.controls) do
            local value=c.axis and h.a.values[c.property][c.axis] or h.a.values[c.property]
            assert(value==originals[c.key],option.label)
        end
        local reads=h.property_reads[option.property];h.tick(120)
        assert(h.property_reads[option.property]==reads,option.label)
        assert(h.cfg.shadow_tweaks and not h.status.shadow_detail.error)
    end
end)
test("an enabled master with every parameter off restores then does no native work",function()
    local h=boot();h.enable("depth_bias",.7);h.tick()
    for _,option in ipairs(settings.shadow_options) do h.cfg[option.toggle]=false end
    h.tick();assert(h.a.values.ShadowDepthBias==1 and h.cfg.shadow_tweaks)
    local reads,scans,scene=h.reads,h.scans,h.scene_reads;h.tick(120)
    assert(h.reads==reads and h.scans==scans and h.scene_reads==scene)
end)
test("optional bias can run by itself while base parameters stay untouched",function()
    local h=boot();h.cfg.shadow_tweaks=true
    for _,option in ipairs(settings.shadow_options) do h.cfg[option.toggle]=false end
    h.cfg.custom_shadow_bias=true;h.cfg.shadow_bias=.15;h.tick()
    assert(h.a.values.ShadowBias==f(.15) and not h.property_reads.ShadowDepthBias)
    assert(not h.property_reads.MinimumFarPlane and not h.property_reads.CullingScaler)
    h.cfg.shadow_tweaks=false;h.tick();assert(h.a.values.ShadowBias==0)
end)

test("unchecking a parameter preserves a newer game write without suspending other tweaks",function()
    local h=boot();h.cfg.shadow_tweaks=true;h.tick()
    h.a.values.ShadowDepthBias=f(3);h.cfg.custom_shadow_depth_bias=false;h.tick()
    assert(h.a.values.ShadowDepthBias==3 and h.a.values.CullingScaler.x==1)
    local reads=h.property_reads.ShadowDepthBias;h.tick(120);assert(h.property_reads.ShadowDepthBias==reads)
end)


test("reused vector state preserves fresh game baselines and partial restoration failures",function()
    local h=boot();h.alias_getter=true;h.a.values.CullingScaler=vec(2,3,6,16)
    h.cfg.shadow_tweaks=true;h.tick()
    h.a.values.CullingScaler.z=9;h.cfg.shadow_culling_x=.5;h.tick()
    assert(h.a.values.CullingScaler.x==.5 and h.a.values.CullingScaler.z==2)
    h.a.fail_once="CullingScaler";h.cfg.custom_shadow_culling=false;h.tick()
    assert(h.a.values.CullingScaler.x==2 and h.a.values.CullingScaler.z==9 and h.status.shadow_detail.error)
    h.tick();assert(not h.status.shadow_detail.error and h.a.values.CullingScaler.w==16)
    h.cfg.custom_shadow_culling=true;h.tick()
    h.cfg.shadow_tweaks=false;h.tick()
    assert(h.a.values.CullingScaler.x==2 and h.a.values.CullingScaler.z==9 and h.a.values.CullingScaler.w==16)
end)


test("main-light discovery is bounded by seconds rather than frame rate",function()
    for _,fps in ipairs({30,60,144,240}) do
        local h=boot();h.enable("depth_bias",.7)
        for frame=0,fps*4-1 do h.now=frame/fps;h.api.tick() end
        assert(h.scans==4 and h.a.values.ShadowDepthBias==f(.7))
        local calls=h.clock_reads;h.cfg.shadow_tweaks=false;h.api.tick()
        for _=1,100 do h.api.tick() end
        assert(h.clock_reads==calls,"disabled controls must stop reading the discovery clock")
    end
end)
test("a new scene bypasses the main-light discovery deadline",function()
    local h=boot();h.enable("depth_bias",.7);h.api.tick()
    h.scene={get_address=function(self) return self end};h.now=.01;h.api.tick()
    assert(h.scans==2 and not h.status.shadow_detail.error)
end)
test("invalid main-light clocks keep retries bounded without dropping active tweaks",function()
    local h=boot();h.enable("depth_bias",.7);h.now=0/0
    for _=1,120 do h.api.tick() end
    assert(h.scans==2 and h.a.values.ShadowDepthBias==f(.7) and #h.errors==0)
end)


test("reenabling after an empty main-light inventory discovers lights immediately",function()
    local h=boot();h.set_lights({});h.enable("depth_bias",.7);h.api.tick();assert(h.scans==1)
    h.cfg.shadow_tweaks=false;h.api.tick()
    h.set_lights({h.a});h.cfg.shadow_tweaks=true;h.now=.01;h.api.tick()
    assert(h.scans==2 and h.a.values.ShadowDepthBias==f(.7))
end)


test("stable controls reuse Single conversions while native ownership checks remain per frame",function()
    local h=boot();h.cfg.shadow_tweaks=true;h.cfg.custom_shadow_bias=true;h.cfg.custom_shadow_slope_bias=true;h.tick()
    local pack,packed=string.pack,0
    string.pack=function(...) packed=packed+1;return pack(...) end
    local reads=h.reads;local ok,err=pcall(function() h.tick(120) end)
    string.pack=pack;assert(ok,err)
    assert(packed==0 and h.reads-reads==120*2*(#settings.shadow_options+3))
    h.cfg.shadow_depth_bias=.05;h.tick()
    assert(h.a.values.ShadowDepthBias==f(.05) and h.b.values.ShadowDepthBias==f(.05))
    h.cfg.shadow_tweaks=false;h.tick();h.cfg.shadow_depth_bias=-2;h.cfg.shadow_tweaks=true;h.tick()
    assert(h.a.values.ShadowDepthBias==f(-2))
    h.api.reset();assert(h.a.values.ShadowDepthBias==1 and #h.errors==0)
end)

test("extracted main-light discovery restores after failure and can resume",function()
    local h=boot();local before=h.a.values.ShadowDepthBias;h.enable("depth_bias",.7);h.tick()
    h.fail_scene=true;h.tick();assert(h.status.shadow_detail.error and h.a.values.ShadowDepthBias==before)
    h.fail_scene=false;h.frames=120;h.tick();assert(h.a.values.ShadowDepthBias==f(.7))
    h.a.reject="ShadowDepthBias";h.cfg.enabled=false;h.tick()
    assert(h.a.values.ShadowDepthBias==f(.7) and h.status.shadow_detail.error)
    h.a.reject=nil;h.api.reset();assert(h.a.values.ShadowDepthBias==before)
    local reads=h.reads;h.tick(120);assert(h.reads==reads)
end)

test("shared scene input preserves main-light discovery without a second native read",function()
    local h=boot();h.cfg.shadow_tweaks=true;local calls=0
    local function scene()calls=calls+1;return h.scene,h.scene end
    h.api.tick(scene);assert(calls==1 and h.scans==1 and h.scene_reads==0 and not h.status.shadow_detail.error)
    h.api.tick(scene);assert(calls==2 and h.scans==1 and h.scene_reads==0)
    h.cfg.shadow_tweaks=false;h.api.tick(function()error("disabled scene read")end)
    assert(h.a.values.ShadowDepthBias==1)
end)

test("a shared main-light scene failure restores and recovers independently",function()
    local h=boot();h.cfg.shadow_tweaks=true;h.api.tick()
    h.api.tick(function()error("shared scene failure")end)
    assert(h.status.shadow_detail.error and h.a.values.ShadowDepthBias==1)
    h.now=2;h.api.tick(function()return h.scene,h.scene end)
    assert(not h.status.shadow_detail.error and h.a.values.ShadowDepthBias==f(.01))
    local scene,id=h.api.current_scene();assert(scene==h.scene and id==h.scene)
end)

test("a nonstatic current-scene getter disables main-light discovery",function()
    local h=boot({nonstatic=true});h.cfg.shadow_tweaks=true;h.tick(120)
    assert(not h.api.current_scene and not h.api.available and not h.api.prebaked)
    assert(h.scans==0 and h.scene_reads==0 and h.reads==0 and h.writes==0)
end)


print(total.." shadow tweak tests passed (mock host; visual and GPU behavior need in-game validation).")
