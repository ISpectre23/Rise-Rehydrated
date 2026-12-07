local settings=require("RiseRehydrated/settings")
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/shadow_tweaks.lua"))()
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


return boot
