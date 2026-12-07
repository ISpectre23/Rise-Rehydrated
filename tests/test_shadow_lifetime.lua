-- Test host -----------------------------------------------------------------
local settings=require("RiseRehydrated/settings")
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/shadow_tweaks.lua"))()
local variance_factory=assert(loadfile("reframework/autorun/RiseRehydrated/shadows.lua"))()
local total=0
local function test(name,fn) fn();total=total+1;print("PASS shadow lifetime: "..name) end
local function f(n) return string.unpack("f",string.pack("f",n))+0.0 end
local function vec(x,y,z,w) local v={x=f(x),y=f(y)};if z then v.z=f(z);v.w=f(w) end;return v end
local function clone(value)
    if type(value)~="table" then return value end
    local out={};for k,v in pairs(value) do out[k]=v end;return out
end
local controls={};for _,c in ipairs(settings.shadow_controls) do controls[c.id]=c end
local function boot(missing)
    missing=missing or {}
    local h={now=0,frames=0,cfg=settings.defaults(),status={},errors={},writes=0,reads=0,scene_reads=0,scans=0,items=0,lookups=0,property_reads={},unsafe=0,warnings=0,retired={}}
    local kinds={ShadowMinimumAreaSize="number",MinimumFarPlane="number",MaximumNearPlane="number"};for _,c in ipairs(settings.shadow_controls) do kinds[c.property]=c.kind end
    kinds.ShadowVariance="number"
    local types={}
    for _,name in ipairs({"via.Camera","via.render.DirectionalLight","via.SceneManager","via.Scene","System.Array","snow.stage.StageLightManager",
        "snow.stage.StageLightManager.MainDirectionalLight","System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>"}) do
        local t={name=name};types[name]=t
        function t:is_a(other) return self==other end
        function t:get_runtime_type() return self end
        function t:get_method(name)
            h.lookups=h.lookups+1;if missing[name] then return end
            return {is_static=function() return true end,call=function(_,object,value)
                if name=="get_CurrentScene()" then
                    assert(object==nil);h.scene_reads=h.scene_reads+1
                    if h.fail_scene then error("scene unavailable") end
                    return h.scene
                end
                if name=="findComponents(System.Type)" then return h.array end
                if name=="get_Length()" then return #h.array.values end
                if name=="GetValue(System.Int32)" then return h.array.values[value+1] end
                if name=="get_Count()" then assert(object==h.list);return h.size or #h.list.values end
                if name=="get_Item(System.Int32)" then
                    assert(object==h.list and math.type(value)=="integer");h.items=h.items+1
                    if h.fail_item==value then error("item unavailable") end
                    return h.list.values[value+1]
                end
                if name=="get_NearClipPlane()" or name=="get_FarClipPlane()" then
                    assert(object==h.camera)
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
        local light=object("via.render.DirectionalLight")
        local core={parent=true,managed=true,dead=false,values={}}
        light.values=core.values;light.core=core
        local function check()
            if core.dead then h.unsafe=h.unsafe+1;error("Native access after the light was destroyed") end
        end
        function light:get_type_definition() check();return types["via.render.DirectionalLight"] end
        function light:get_address() check();return self end
        -- One cached Lua wrapper owns one automatic reference, shared by both modules.
        -- REFramework add_ref is idempotent while that reference is already managed.
        function light:add_ref()
            check();core.managed=true;return self
        end
        function light:release()
            if core.managed then core.managed=false;if not core.parent then core.dead=true end
            else h.warnings=h.warnings+1 end
        end
        setmetatable(light,{__gc=function()
            if core.managed then core.managed=false;if not core.parent then core.dead=true end
            else h.warnings=h.warnings+1 end
        end})
        light.values.ShadowVariance=f(.0015)
        for _,c in ipairs(settings.shadow_controls) do
            local axis=c.axis
            if axis then light.values[c.property]=light.values[c.property] or {};light.values[c.property][axis]=f(c.default)
            elseif c.kind=="boolean" then light.values[c.property]=c.default
            else light.values[c.property]=f(c.default) end
        end
        light.values.MinimumFarPlane=f(0);light.values.MaximumNearPlane=f(0x1.fffffep127);light.values.ShadowDepthBias=f(area or 1)
        light.values.ShadowMinimumAreaSize=f(area or 1);light.values.Partition=partition or vec(.05,.15,.5,1)
        return light
    end
    function h.set_lights(values)
        h.array=object("System.Array");h.array.values=values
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
    sdk={get_primary_camera=function()return h.camera end,find_type_definition=function(name) h.lookups=h.lookups+1;if not missing[name] then return types[name] end end,
        get_managed_singleton=function(name)
            if name~="snow.stage.StageLightManager" then return nil end
            h.scans=h.scans+1
            if h.fail_scan then error("manager unavailable") end;return h.manager
        end}
    Vector2f=not missing.Vector2f and {new=vec} or nil;Vector4f=not missing.Vector4f and {new=vec} or nil
    h.api=factory(h.cfg,h.status,function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end,function() return h.now end)
    h.variance=variance_factory(h.cfg,h.status,function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end,function() return true end,function() return h.now end)
    h.cfg.custom_shadow_variance=true;h.cfg.shadow_variance=.0007
    function h.tick(n) for _=1,n or 1 do h.frames=h.frames+1;h.now=h.frames/60;h.variance.tick();h.api.tick() end end
    function h.retire(light)
        local core=light.core;core.parent=false
        if not core.managed then core.dead=true end
        h.retired[#h.retired+1]=core
        return core
    end
    function h.replace_scene()
        local core=h.retire(h.a)
        local replacement=h.light(.8)
        h.a=replacement;h.b=nil;h.set_lights({replacement})
        h.scene=object("via.Scene")
        return core
    end
    return h
end


-- Existing wrappers must remain alive until every module stops using them.
test("scene changes restore shared retired lights before Lua collects them",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.enable("depth_bias",.7);h.tick()
    local core=h.replace_scene();h.tick();collectgarbage("collect")
    assert(h.unsafe==0,"A module used a light after another module released its Lua reference")
    assert(h.warnings==0 and #h.errors==0)
    assert(core.dead and core.values.ShadowDepthBias==1 and core.values.ShadowVariance==f(.0015))
end)
test("variance-only streaming does not release the cache before restoration",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.tick()
    local core=h.replace_scene();h.tick();collectgarbage("collect")
    assert(h.unsafe==0 and h.warnings==0 and core.dead and core.values.ShadowVariance==f(.0015))
end)
test("resetting variance cannot remove the native module's shared reference",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.enable("depth_bias",.7);h.tick()
    h.variance.reset();local core=h.replace_scene();h.tick();collectgarbage("collect")
    assert(h.unsafe==0 and h.warnings==0 and core.dead and core.values.ShadowDepthBias==1)
end)
test("resetting native controls cannot remove the variance module's shared reference",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.enable("depth_bias",.7);h.tick()
    h.api.reset();local core=h.replace_scene();h.tick();collectgarbage("collect")
    assert(h.unsafe==0 and h.warnings==0 and core.dead and core.values.ShadowVariance==f(.0015))
end)
test("a persistent scene root can retain safe wrappers until the next bounded scan",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.enable("depth_bias",.7);h.tick()
    local core=h.retire(h.a);h.a=h.light(.8);h.set_lights({h.a})
    h.tick(60);collectgarbage("collect")
    assert(h.unsafe==0 and h.warnings==0 and core.dead and core.values.ShadowDepthBias==1)
end)
test("repeated loading cycles do not accumulate warnings or retired Lua wrappers",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.enable("depth_bias",.7);h.tick()
    for _=1,25 do
        local core=h.replace_scene();h.tick();collectgarbage("collect")
        assert(core.dead and h.unsafe==0 and h.warnings==0 and #h.errors==0)
    end
end)
test("failed restoration keeps the wrapper alive for a later retry",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.enable("depth_bias",.7);h.tick()
    local old=h.a;old.reject="ShadowDepthBias"
    local core=h.replace_scene();h.tick();collectgarbage("collect")
    assert(not core.dead and core.managed and h.unsafe==0)
    old.reject=nil;old=nil;h.tick();collectgarbage("collect")
    assert(core.dead and core.values.ShadowDepthBias==1 and h.unsafe==0 and h.warnings==0)
end)
test("turning both controls off restores values and stops native calls",function()
    local h=boot();h.b=nil;h.set_lights({h.a});h.enable("depth_bias",.7);h.tick()
    h.cfg.enabled=false;h.tick();local reads=h.reads;local writes=h.writes
    h.tick(120);assert(h.reads==reads and h.writes==writes and h.unsafe==0 and h.warnings==0)
end)
print(total.." shared shadow lifetime tests passed (REFramework reference model; not in-game validation).")
