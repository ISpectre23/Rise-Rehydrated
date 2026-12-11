local settings=require("RiseRehydrated/settings")
return function(missing)
    missing=missing or {}
    local h={cfg=settings.defaults(),status={shadows={dynamic_shadows=true}},now=0,scans=0,
        counts=0,items=0,scene_reads=0,gets=0,sets=0,pins=0,holder_release_calls=0,pinned=setmetatable({},{__mode="v"}),numeric_reads=0,numeric_writes=0,errors={}}
    local types,sequence={},0
    local function object(name,id)
        sequence=sequence+1
        return {address=id or sequence,get_address=function(self)return self.address end,
            get_type_definition=function()return types[name]end}
    end
    local kinds={ShadowMinimumAreaSize="number",MinimumFarPlane="number",MaximumNearPlane="number"};for _,c in ipairs(settings.shadow_controls)do kinds[c.property]=c.kind end
    for _,name in ipairs({"via.Camera","via.render.DirectionalLight","via.ResourceHolder","via.render.SparseShadowTreeHolder",
        "via.SceneManager","snow.stage.StageLightManager","snow.stage.StageLightManager.MainDirectionalLight",
        "System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>"})do
        local t={};types[name]=t
        function t:is_a(other)return self==other end
        function t:get_size()return missing.layout and 32 or 24 end
        function t:get_field(key)
            if missing[key]then return end
            return {get_data=function(_,value)
                if key=="_MainDirectionalLight"then return h.list end
                assert(key=="_Component");return value.component
            end}
        end
        function t:get_method(key)
            if missing[key]then return end
            local property=key:match("^[gs]et_([^%(]+)")
            if not (key=="get_CurrentScene()"or key=="get_Count()"or key=="get_Item(System.Int32)"
                or property=="BakedShadowMap" or property=="NearClipPlane" or property=="FarClipPlane" or kinds[property])then return end
            return {is_static=function()return key=="get_CurrentScene()"and not missing.nonstatic end,
                call=function(_,value,arg)
                    if key=="get_CurrentScene()"then
                        h.scene_reads=h.scene_reads+1;if h.fail_scene then error("scene unavailable")end;return h.scene
                    elseif key=="get_Count()"then
                        h.counts=h.counts+1;if h.fail_count then error("incomplete inventory")end;return #value.values
                    elseif key=="get_Item(System.Int32)"then
                        h.items=h.items+1;if h.fail_item==arg then error("incomplete item")end;return value.values[arg+1]
                    elseif key=="get_NearClipPlane()"then return h.camera.near
                    elseif key=="get_FarClipPlane()"then return h.camera.far
                    elseif key=="get_BakedShadowMap()"then
                        h.gets=h.gets+1;if value.fail_get then error("SST unavailable")end
                        if value.sst==nil and not h.empty_holder then return end
                        return h.holder(value.sst or 0)
                    elseif key=="set_BakedShadowMap(via.render.SparseShadowTreeHolder)"then
                        h.sets=h.sets+1;h.last_receiver=value
                        if value.fail_before then error("SST failed before write")end
                        local id=arg and arg.resource or nil
                        if not(value.reject_clear and not arg or value.reject_restore and arg)then value.sst=id end
                        if value.fail_after then value.fail_after=nil;error("SST failed after write")end
                    elseif key:sub(1,4)=="get_"then h.numeric_reads=h.numeric_reads+1;return value.values[property]
                    else h.numeric_writes=h.numeric_writes+1;value.values[property]=arg end
                end}
        end
    end
    function h.holder(id)
        local v=object("via.render.SparseShadowTreeHolder");v.resource=id;v.refs=0
        function v:read_qword(offset)assert(offset==16);return self.resource end
        function v:add_ref()if h.fail_pin then error("pin unavailable")end;self.refs=self.refs+1;h.pins=h.pins+1;h.pinned[h.pins]=self end
        function v:release()
            h.holder_release_calls=h.holder_release_calls+1
            error("Managed holder must not be released explicitly")
        end
        return v
    end
    function h.light(id,resource)
        local v=object("via.render.DirectionalLight",id);v.sst=resource;v.values={}
        for _,c in ipairs(settings.shadow_controls)do
            if c.axis then v.values[c.property]=v.values[c.property]or{};v.values[c.property][c.axis]=1.0
            else v.values[c.property]=c.kind=="number"and 1.0 or true end
        end
        v.values.ShadowMinimumAreaSize=1.0;v.values.MinimumFarPlane=0.0;v.values.MaximumNearPlane=0x1.fffffep127
        v.values.Partition={x=.05,y=.15,z=.5,w=1}
        function v:add_ref()error("borrowed light pinned")end
        function v:release()error("borrowed light released")end
        return v
    end
    function h.set_lights(values)
        h.list=object("System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>");h.list.values={}
        for _,v in ipairs(values)do local a=object("snow.stage.StageLightManager.MainDirectionalLight");a.component=v;h.list.values[#h.list.values+1]=a end
    end
    function h.new_scene()h.scene=object("via.Scene")end
    h.a=h.light(100,1001);h.b=h.light(101,1002);h.set_lights({h.a,h.b});h.new_scene()
    h.manager=object("snow.stage.StageLightManager")
    h.camera=object("via.Camera");h.camera.near=.1;h.camera.far=5000
    sdk={get_primary_camera=function()return h.camera end,find_type_definition=function(name)if not missing[name]then return types[name]end end,
        get_managed_singleton=function(name)
            assert(name=="snow.stage.StageLightManager");h.scans=h.scans+1
            if h.fail_scan then error("manager unavailable")end;return h.manager
        end}
    Vector4f={new=function(x,y,z,w)return{x=x,y=y,z=z,w=w}end}
    h.api=assert(loadfile("reframework/autorun/RiseRehydrated/shadow_tweaks.lua"))()(h.cfg,h.status,
        function(key,err)h.errors[#h.errors+1]=key..tostring(err)end,function()return h.now end)
    function h.tick(n)for _=1,n or 1 do h.now=h.now+1/120;h.api.tick()end end
    function h.next_scan()h.now=h.now+1.01;h.tick()end
    function h.on()h.cfg.disable_prebaked_shadows=true;h.tick()end
    function h.off()h.cfg.disable_prebaked_shadows=false;h.tick()end
    return h
end
