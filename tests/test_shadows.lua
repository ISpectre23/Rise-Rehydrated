-- Test helpers --------------------------------------------------------------
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/shadows.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS shadows: "..name) end
local function boot(missing)
    missing=missing or {}
    local h={cfg={enabled=true,preserve_cinematic_shadows=true,custom_shadow_resolution=false,shadow_resolution=2048,
        custom_shadow_variance=false,shadow_variance=.0003},status={},errors={},resolution=1024,writes=0,scans=0,config_reads=0,dynamic=0,
        renderer_gate=true,renderer_reads=0,singleton_reads=0,option_writes=0,array_mode="wrapped",
        size_reads=0,element_reads=0,bulk_reads=0,first_index=nil,last_index=nil,type_lookups=0,method_lookups=0,
        resolution_reads=0,variance_reads=0,now=0,resolution_writes=0,clock_reads=0}
    for _,option in ipairs(require("RiseRehydrated/settings").shadow_options) do h.cfg[option.toggle]=not option.optional end
    local light_type={}
    function light_type:is_a(other) return self==other end
    function light_type:get_runtime_type() return self end
    function h.light(value)
        local obj={variance=string.unpack("f",string.pack("f",value or .0015))+0.0,manual_refs=0,
            partition={.05,.15,.5,1},bias=.01,blend=.2,range=1,area=1.0,sdsm=true}
        function obj:get_type_definition() return light_type end
        function obj:get_address() return self end
        function obj:add_ref() self.manual_refs=self.manual_refs+1;error("Borrowed lights use automatic Lua references") end
        function obj:release() self.manual_refs=self.manual_refs+1;error("Borrowed lights use automatic Lua references") end
        return obj
    end
    h.a=h.light();h.scene={lights={h.a},get_address=function(self) return self end}
    local renderer={get_method=function(_,name)
        if missing[name] then return nil end
        return {is_static=function() return true end,call=function(_,self,value)
            assert(self==nil,"static receiver must be nil")
            if name=="get_ShadowResolution()" then h.resolution_reads=h.resolution_reads+1;return h.resolution end
            assert(name=="set_ShadowResolution(via.render.ShadowResolution)")
            h.writes=h.writes+1;h.resolution_writes=h.resolution_writes+1;h.resolution=value
        end}
    end}
    function light_type:get_method(name)
        if missing[name] then return nil end
        return {call=function(_,self,value)
            assert(self:get_type_definition()==light_type)
            if name=="get_ShadowVariance()" then h.variance_reads=h.variance_reads+1;return self.variance end
            assert(name=="set_ShadowVariance(System.Single)" and math.type(value)=="float")
            h.writes=h.writes+1
            if self.fail_once then self.fail_once=false;self.variance=value;error("setter failed after write") end
            if not self.reject then self.variance=string.unpack("f",string.pack("f",value)) end
        end}
    end
    local option_manager,option_data,array_type={},{},{}
    for _,t in ipairs({option_manager,option_data,array_type}) do function t:is_a(other) return self==other end end
    h.manager={get_type_definition=function() return option_manager end}
    h.options={get_type_definition=function() return option_data end}
    function option_manager:get_method(name)
        assert(name=="get_StmOptionDataContainer()","game option setters must never be requested")
        if missing[name] then return end
        return {call=function(_,self)
            assert(self==h.manager)
            if h.fail_config then error("options unavailable") end
            return h.options
        end}
    end
    function option_data:get_method(name)
        assert(name=="getDynamicShadowOption()","game option setters must never be requested")
        if missing[name] then return end
        return {call=function(_,self)
            assert(self==h.options);h.config_reads=h.config_reads+1;return h.dynamic
        end}
    end
    function array_type:get_method(name)
        if missing[name] then return end
        return {call=function(_,self,index)
            assert(self:get_type_definition():is_a(array_type))
            if name=="get_Length()" then h.size_reads=h.size_reads+1;return h.array_size or #self.values end
            assert(name=="GetValue(System.Int32)" and math.type(index)=="integer" and index>=0 and index<#self.values)
            h.element_reads=h.element_reads+1
            h.first_index=h.first_index or index;h.last_index=index
            if h.fail_index==index then error("array element unavailable") end
            return self.values[index+1]
        end}
    end
    function h.array(values)
        local array={values=values,get_type_definition=function() return array_type end}
        if h.array_mode=="wrapped" or h.array_mode=="nil_bulk" then
            function array:get_size() h.size_reads=h.size_reads+1;return h.array_size or #self.values end
            function array:get_elements() h.bulk_reads=h.bulk_reads+1;if h.array_mode~="nil_bulk" then return self.values end end
        elseif h.array_mode=="method_properties" then
            -- REManagedObject __index can expose metadata instead of a Lua helper.
            array.get_size={};array.get_elements={}
        elseif h.array_mode=="invalid" then array.get_type_definition=function() return light_type end end
        return array
    end
    local types={
        ["via.render.DirectionalLight"]=light_type,["via.render.LightRenderer"]=renderer,
        ["snow.StmOptionManager"]=option_manager,["snow.StmOptionDataContainer"]=option_data,
        ["System.Array"]=not missing["System.Array"] and array_type or nil,
        ["via.render.Renderer"]={get_method=function(_,name)
            assert(name=="get_RenderConfig()")
            if missing[name] then return end
            return {is_static=function() return true end,call=function(_,self)
                assert(self==nil);return h.render_config
            end}
        end},
        ["via.render.RenderConfig"]={get_method=function(_,name)
            assert(name=="get_DynamicShadowEnable()","dynamic shadows must remain read-only")
            if missing[name] then return end
            return {call=function(_,self)
                assert(self==h.render_config);h.config_reads=h.config_reads+1
                if h.fail_config then error("config unavailable") end
                h.renderer_reads=h.renderer_reads+1;return h.renderer_gate
            end}
        end},
        ["via.SceneManager"]={get_method=function(_,name)
            assert(name=="get_CurrentScene()")
            return {is_static=function() return true end,call=function(_,self)
                assert(self==nil);h.scene_reads=(h.scene_reads or 0)+1;if h.fail_scene then error("scene unavailable") end;return h.scene
            end}
        end},
        ["via.Scene"]={get_method=function(_,name)
            assert(name=="findComponents(System.Type)")
            return {call=function(_,scene,rt)
                assert(rt==light_type);h.scans=h.scans+1
                if h.fail_scan then error("scene scan failed") end
                if h.nil_array then return end
                return h.array(scene.lights)
            end}
        end},
    }
    h.render_config={}
    for _,t in pairs(types) do
        local get=t.get_method
        if get then t.get_method=function(self,name) h.method_lookups=h.method_lookups+1;return get(self,name) end end
    end
    sdk={find_type_definition=function(name) h.type_lookups=h.type_lookups+1;return types[name] end,
        get_managed_singleton=function(name)
            assert(name=="snow.StmOptionManager");h.singleton_reads=h.singleton_reads+1
            if h.fail_singleton then error("singleton unavailable") end
            return h.manager
        end}
    h.gameplay=true;h.playback_reads=0
    h.api=factory(h.cfg,h.status,function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end,function()
        h.playback_reads=h.playback_reads+1
        if h.fail_playback then error("Playback unavailable") end
        return h.gameplay,h.playback_error
    end,function() h.clock_reads=h.clock_reads+1;return h.now end)
    return h
end

-- Behavior checks -----------------------------------------------------------
test("default and built-in behavior leave every shadow parameter untouched",function()
    local h=boot();assert(h.api.resolution and h.api.variance);h.api.tick();assert(h.writes==0 and h.scans==0 and h.config_reads==0)
end)

test("game dynamic-shadow status is read-only and sampled once per 60 frames",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=1024;h.api.tick()
    assert(h.status.shadows.dynamic_shadows==false and h.config_reads==1 and h.writes==0)
    h.dynamic=1;for i=1,59 do h.api.tick() end
    assert(h.status.shadows.dynamic_shadows==false and h.config_reads==1)
    h.api.tick();assert(h.status.shadows.dynamic_shadows==true and h.config_reads==2 and h.writes==0)
    h.cfg.enabled=false;h.api.tick();assert(h.status.shadows.dynamic_shadows==nil and h.config_reads==2 and h.dynamic==1)
    assert(h.renderer_reads==0 and h.option_writes==0 and h.singleton_reads==2)
end)

test("unavailable game-shadow status does not block independent shadow controls",function()
    local h=boot({["getDynamicShadowOption()"] = true});h.cfg.custom_shadow_resolution=true;h.api.tick()
    assert(h.resolution==2048 and h.status.shadows.dynamic_shadows==nil and #h.errors==0)
    local x=boot();x.fail_config=true;x.cfg.custom_shadow_variance=true;x.api.tick()
    assert(x.a.variance==string.unpack("f",string.pack("f",.0003)) and x.status.shadows.dynamic_shadows==nil and #x.errors==0)
end)
test("actual game option wins over an enabled renderer gate",function()
    local h=boot();h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.renderer_gate==true and h.dynamic==0 and h.status.shadows.dynamic_shadows==false)
    assert(h.renderer_reads==0 and h.option_writes==0)
    h.dynamic=1;h.renderer_gate=false;for _=1,60 do h.api.tick() end
    assert(h.status.shadows.dynamic_shadows==true and h.renderer_reads==0 and h.dynamic==1)
end)
test("missing option manager or container never claims Dynamic Shadows is on",function()
    for _,which in ipairs({"manager","options"}) do
        local h=boot();h[which]=nil;h.cfg.custom_shadow_variance=true;h.api.tick()
        assert(h.status.shadows.dynamic_shadows==nil and #h.errors==0 and h.renderer_reads==0)
        assert(h.a.manual_refs==0 and h.status.shadows.lights==1)
    end
    for _,name in ipairs({"get_StmOptionDataContainer()","getDynamicShadowOption()"}) do
        local h=boot({[name]=true});h.cfg.custom_shadow_variance=true;h.api.tick()
        assert(h.status.shadows.dynamic_shadows==nil and h.singleton_reads==0 and #h.errors==0)
    end
end)
test("invalid or unrelated option values do not become a truthy On status",function()
    for _,value in ipairs({false,true,-1,2,"1",0/0,math.huge}) do
        local h=boot();h.dynamic=value;h.cfg.custom_shadow_variance=true;h.api.tick()
        assert(h.status.shadows.dynamic_shadows==nil and #h.errors==0 and h.option_writes==0)
    end
    local h=boot();h.manager=h.a;h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.status.shadows.dynamic_shadows==nil and h.config_reads==0)
    local x=boot();x.options=x.a;x.cfg.custom_shadow_variance=true;x.api.tick()
    assert(x.status.shadows.dynamic_shadows==nil and x.config_reads==0)
end)
test("option lookup errors recover at the sampling deadline without cached singletons",function()
    local h=boot();h.fail_singleton=true;h.cfg.custom_shadow_resolution=true;h.api.tick()
    assert(h.status.shadows.dynamic_shadows==nil and h.resolution==2048 and #h.errors==0)
    h.fail_singleton=false;h.dynamic=1;h.manager={get_type_definition=function() return sdk.find_type_definition("snow.StmOptionManager") end}
    for _=1,59 do h.api.tick() end
    assert(h.status.shadows.dynamic_shadows==nil and h.singleton_reads==1)
    h.api.tick();assert(h.status.shadows.dynamic_shadows==true and h.singleton_reads==2)
    h.api.reset();assert(h.status.shadows.dynamic_shadows==nil and h.option_writes==0)
end)
test("resolution changes only when necessary and restores its actual starting value",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.api.tick();assert(h.resolution==2048 and h.writes==1)
    for i=1,60 do h.api.tick() end;assert(h.writes==1)
    h.cfg.shadow_resolution=4096;h.api.tick();assert(h.resolution==4096)
    h.cfg.custom_shadow_resolution=false;h.api.tick();assert(h.resolution==1024 and h.writes==3)
end)
test("variance is independent of cascade layout, bias, range and resolution",function()
    local h=boot();local original=h.a.variance;local partition=h.a.partition
    h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.a.variance==string.unpack("f",string.pack("f",.0003)) and h.a.partition==partition
        and h.a.bias==.01 and h.a.blend==.2 and h.a.range==1 and h.resolution==1024)
    assert(h.a.manual_refs==0)
    h.api.tick();assert(h.writes==1 and h.scans==1)
    h.cfg.enabled=false;h.api.tick();assert(h.a.variance==original and h.a.manual_refs==0)
end)
test("scene changes discard old cached lights and restore each light's own original",function()
    local h=boot();local original=h.a.variance;h.cfg.custom_shadow_variance=true;h.api.tick()
    local b=h.light(.001);local before=b.variance
    h.scene={lights={b},get_address=function(self) return self end};h.api.tick()
    assert(h.a.variance==original and h.a.manual_refs==0 and b.manual_refs==0)
    h.api.reset();assert(b.variance==before and b.manual_refs==0)
end)
test("new external values become the baseline without being lost on disable",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.custom_shadow_variance=true;h.api.tick()
    local external=string.unpack("f",string.pack("f",.001))+0.0
    h.resolution=768;h.a.variance=external;h.api.tick();h.cfg.enabled=false;h.api.tick()
    assert(h.resolution==768 and h.a.variance==external)
    h.cfg.enabled=true;h.api.tick();h.resolution=512;h.a.variance=.0008;h.api.reset()
    assert(h.resolution==512 and h.a.variance==.0008 and h.a.manual_refs==0)
end)
test("partial writes and failed readback retain a reversible baseline",function()
    local h=boot();local before=h.a.variance;h.a.fail_once=true;h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(#h.errors==1);h.api.reset();assert(h.a.variance==before and h.a.manual_refs==0)
    local r=boot();r.a.reject=true;r.cfg.custom_shadow_variance=true;r.api.tick();assert(#r.errors==1)
    r.api.reset();assert(r.a.manual_refs==0)
end)
test("unavailable APIs and invalid settings never write unsupported resolutions",function()
    local h=boot({["set_ShadowResolution(via.render.ShadowResolution)"]=true});assert(not h.api.resolution and h.api.variance)
    h.cfg.custom_shadow_resolution=true;h.api.tick();assert(h.writes==0)
    for _,value in ipairs({1536,0,-1,0/0}) do
        local x=boot();x.cfg.custom_shadow_resolution=true;x.cfg.shadow_resolution=value;x.api.tick();assert(x.writes==0)
    end
end)
test("failed discovery restores previous lights and stops using the stale scene cache",function()
    local h=boot();local before=h.a.variance;h.cfg.custom_shadow_variance=true;h.api.tick()
    h.fail_scan=true;h.scene={lights={h.a},get_address=function(self) return self end};h.api.tick()
    assert(h.a.variance==before and h.a.manual_refs==0 and #h.errors==1)
end)
test("reset discards equal-value cached lights and prevents future overrides",function()
    local h=boot();h.a.variance=string.unpack("f",string.pack("f",.0003));h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.a.manual_refs==0 and h.writes==0);h.api.reset();assert(h.a.manual_refs==0)
    h.api.tick();assert(h.writes==0 and h.a.manual_refs==0)
end)
test("lower variance endpoint writes Single precision and restores the scene baseline",function()
    local h=boot();local before=h.a.variance
    h.cfg.custom_shadow_variance=true;h.cfg.shadow_variance=.0001;h.api.tick()
    assert(h.a.variance==string.unpack("f",string.pack("f",.0001)) and h.a.area==1 and h.dynamic==0)
    h.cfg.custom_shadow_variance=false;h.api.tick()
    assert(h.a.variance==before and h.a.manual_refs==0)
end)

test("zero, negative and out-of-range variances leave the renderer untouched",function()
    for _,value in ipairs({0,-1,.0000999,.002,0/0,math.huge}) do
        local h=boot();local before=h.a.variance
        h.cfg.custom_shadow_variance=true;h.cfg.shadow_variance=value;h.api.tick()
        assert(h.a.variance==before and h.writes==0 and h.a.manual_refs==0)
    end
end)
test("shadow reads stay fresh without duplicate diagnostic getters",function()
    local h=boot();h.cfg.preserve_cinematic_shadows=false
    h.cfg.custom_shadow_resolution=true;h.cfg.custom_shadow_variance=true
    h.api.tick();assert(h.resolution_reads==2 and h.variance_reads==2,"assignment readback remains mandatory")
    for _=1,100 do h.api.tick() end
    assert(h.resolution_reads==102 and h.variance_reads==102,"one fresh getter per unchanged property per frame")
    local external=string.unpack("f",string.pack("f",.0008))+0.0
    h.resolution=768;h.a.variance=external;h.api.tick()
    assert(h.resolution==768 and h.status.shadows.resolution_suspended and h.a.variance~=external)
    h.cfg.enabled=false;h.api.tick();assert(h.resolution==768 and h.a.variance==external)
    assert(h.a.manual_refs==0 and #h.errors==0)
end)
test("managed arrays without Lua helpers include the first and last light",function()
    local h=boot();h.array_mode="managed";local b=h.light(.001);local a_before,b_before=h.a.variance,b.variance
    h.scene.lights={h.a,b};h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.status.shadows.lights==2 and h.first_index==0 and h.last_index==1 and h.element_reads==2)
    assert(h.a.manual_refs==0 and b.manual_refs==0 and #h.errors==0 and h.bulk_reads==0)
    h.cfg.custom_shadow_variance=false;h.api.tick()
    assert(h.a.variance==a_before and b.variance==b_before and h.a.manual_refs==0 and b.manual_refs==0)
end)
test("non-callable helper metadata and nil bulk results fall back to System.Array",function()
    for _,mode in ipairs({"method_properties","nil_bulk"}) do
        local h=boot();h.array_mode=mode;h.cfg.custom_shadow_variance=true;h.api.tick()
        assert(h.status.shadows.lights==1 and h.element_reads==1 and h.a.manual_refs==0 and #h.errors==0)
        h.api.reset();assert(h.a.manual_refs==0)
    end
end)
test("eligible SystemArray wrappers retain bulk reads and avoid per-item native calls",function()
    local h=boot({["get_Length()"] = true,["GetValue(System.Int32)"] = true})
    h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.status.shadows.lights==1 and h.bulk_reads==1 and h.element_reads==0 and #h.errors==0)
    local types,methods=h.type_lookups,h.method_lookups
    for i=1,120 do h.now=i/60;h.api.tick() end
    assert(h.scans==3 and h.bulk_reads==3 and h.size_reads==3 and h.singleton_reads==3)
    assert(h.type_lookups==types and h.method_lookups==methods,"metadata stays cached across ticks")
end)
test("invalid managed array lengths stop before element reads or shadow writes",function()
    for _,size in ipairs({-1,1.5,8193,0/0,math.huge,"2"}) do
        local h=boot();h.array_mode="managed";h.array_size=size;h.cfg.custom_shadow_variance=true;h.api.tick()
        assert(h.writes==0 and h.element_reads==0 and h.a.manual_refs==0 and #h.errors==1)
        assert(h.status.shadows.error and h.status.shadows.lights==0)
    end
end)
test("unavailable fallback APIs never block independent resolution or write bad lights",function()
    for _,name in ipairs({"get_Length()","GetValue(System.Int32)","System.Array"}) do
        local h=boot({[name]=true});h.array_mode="managed"
        h.cfg.custom_shadow_variance=true;h.cfg.custom_shadow_resolution=true;h.api.tick()
        assert(h.resolution==2048 and h.writes==1 and h.a.manual_refs==0 and #h.errors==1)
        h.cfg.enabled=false;h.api.tick();assert(h.resolution==1024 and h.status.shadows.error==nil)
    end
end)
test("nil and empty inventories do not retain scene lights or call missing item helpers",function()
    for _,mode in ipairs({"nil","empty"}) do
        local h=boot();local before=h.a.variance;h.cfg.custom_shadow_variance=true;h.api.tick()
        if mode=="nil" then h.nil_array=true else h.scene.lights={} end
        for i=1,60 do h.now=i/60;h.api.tick() end
        assert(h.a.variance==before and h.a.manual_refs==0 and h.status.shadows.lights==0 and #h.errors==0)
    end
    local h=boot({["GetValue(System.Int32)"] = true});h.array_mode="managed";h.scene.lights={}
    h.cfg.custom_shadow_variance=true;h.api.tick();assert(#h.errors==0 and h.element_reads==0)
end)
test("component filtering and duplicate entries preserve balanced light references",function()
    local h=boot();h.array_mode="managed"
    local unrelated={get_type_definition=function() return {is_a=function() return false end} end}
    h.scene.lights={unrelated,h.a,h.a};h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.status.shadows.lights==1 and h.a.manual_refs==0 and h.writes==1 and h.element_reads==3)
    h.api.reset();assert(h.a.manual_refs==0)
end)
test("large inventories cap tracked lights and native item calls",function()
    local h=boot();h.array_mode="managed";h.scene.lights={}
    for i=1,200 do h.scene.lights[i]=h.light() end
    h.cfg.custom_shadow_variance=true;h.api.tick()
    assert(h.status.shadows.lights==128 and h.element_reads==128 and h.writes==128)
    assert(h.scene.lights[129].manual_refs==0)
    h.api.reset();for _,object in ipairs(h.scene.lights) do assert(object.manual_refs==0) end
end)
test("failed discovery remains throttled and its warning clears only after recovery",function()
    local h=boot();h.array_mode="managed";local before=h.a.variance
    h.cfg.custom_shadow_variance=true;h.api.tick();h.fail_scan=true
    h.scene={lights={h.a},get_address=function(self) return self end};h.api.tick()
    assert(h.a.variance==before and h.a.manual_refs==0 and h.scans==2 and #h.errors==1 and h.status.shadows.error)
    h.fail_scan=false;for i=1,59 do h.now=i/60;h.api.tick() end
    assert(h.scans==2 and #h.errors==1 and h.status.shadows.error and h.a.manual_refs==0)
    h.now=1;h.api.tick();assert(h.scans==3 and h.a.manual_refs==0 and h.status.shadows.error==nil)
    h.api.reset();assert(h.a.variance==before and h.a.manual_refs==0)
end)
test("a new scene is scanned immediately during the previous scene's retry delay",function()
    local h=boot();h.cfg.custom_shadow_variance=true;h.fail_scan=true;h.api.tick()
    h.fail_scan=false;local b=h.light();h.scene={lights={b},get_address=function(self) return self end};h.api.tick()
    assert(h.scans==2 and b.manual_refs==0 and h.status.shadows.error==nil)
    h.scene=nil;h.api.tick();assert(b.manual_refs==0 and h.status.shadows.lights==0 and h.status.shadows.error==nil)
end)
test("failed element reads discard the old cache and retain no partial new inventory",function()
    local h=boot();h.array_mode="managed";local before=h.a.variance;local b=h.light()
    h.cfg.custom_shadow_variance=true;h.api.tick()
    h.scene={lights={h.a,b},get_address=function(self) return self end};h.fail_index=1;h.api.tick()
    assert(h.status.shadows.error and h.a.variance==before and h.a.manual_refs==0 and b.manual_refs==0 and h.status.shadows.lights==0)
    h.cfg.enabled=false;h.api.tick();assert(h.status.shadows.error==nil)
end)
test("one successful light cannot hide another light's assignment error",function()
    local h=boot();local b=h.light();h.a.reject=true;h.scene.lights={h.a,b}
    h.cfg.custom_shadow_variance=true;h.api.tick();assert(h.status.shadows.error and b.manual_refs==0)
    h.a.reject=false;h.api.tick();assert(h.status.shadows.error==nil)
    h.api.reset();assert(h.a.manual_refs==0 and b.manual_refs==0)
end)
test("failed restoration retains its warning and reference until a later retry succeeds",function()
    local h=boot();local before=h.a.variance;h.cfg.custom_shadow_variance=true;h.api.tick()
    h.a.reject=true;h.cfg.custom_shadow_variance=false;h.api.tick()
    assert(h.status.shadows.error and h.a.manual_refs==0 and h.a.variance~=before)
    h.api.tick();assert(h.status.shadows.error and h.a.manual_refs==0)
    h.a.reject=false;h.api.tick();assert(h.status.shadows.error==nil and h.a.manual_refs==0 and h.a.variance==before)
end)
test("a missing current scene or invalid array never retains stale overrides",function()
    for _,mode in ipairs({"scene_error","invalid_array"}) do
        local h=boot();local before=h.a.variance;h.cfg.custom_shadow_variance=true;h.api.tick()
        if mode=="scene_error" then h.fail_scene=true
        else h.array_mode="invalid";h.scene={lights={h.a},get_address=function(self) return self end} end
        h.api.tick();assert(h.status.shadows.error and h.a.variance==before and h.a.manual_refs==0)
        h.cfg.enabled=false;h.api.tick();assert(h.status.shadows.error==nil)
    end
end)
test("detail-only controls sample the game option without scanning variance lights",function()
    local h=boot();h.cfg.shadow_tweaks=true;h.api.tick()
    assert(h.status.shadows.dynamic_shadows==false and h.config_reads==1)
    assert(h.scans==0 and h.variance_reads==0 and h.resolution_reads==0 and h.writes==0)
    h.dynamic=1;for _=1,60 do h.api.tick() end
    assert(h.status.shadows.dynamic_shadows==true and h.config_reads==2)
    h.cfg.shadow_tweaks=false;h.api.tick()
    assert(h.status.shadows.dynamic_shadows==nil and h.config_reads==2 and h.scans==0)
end)
test("title and cutscenes restore resolution and 4096 resumes after stable gameplay",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096
    local original=h.a.variance
    local custom=string.unpack("f",string.pack("f",h.cfg.shadow_variance))
    h.cfg.custom_shadow_variance=true;h.api.tick();assert(h.resolution==4096 and h.a.variance==custom)
    for _=1,3 do
        h.gameplay=false;assert(h.api.tick());assert(h.resolution==1024 and h.a.variance==original and h.status.shadows.resolution_suspended)
        h.gameplay=true;assert(not h.api.tick());assert(h.resolution==1024 and h.a.variance==custom and h.status.shadows.resolution_suspended)
        h.now=h.now+1.99;h.api.tick();assert(h.resolution==1024)
        h.now=h.now+.01;h.api.tick();assert(h.resolution==4096 and not h.status.shadows.resolution_suspended)
        assert(h.status.shadows.lights==1)
    end
    h.gameplay=false;h.api.tick();h.resolution=2048;h.gameplay=true;h.api.tick()
    h.now=h.now+2;h.api.tick();assert(h.resolution==4096)
    h.gameplay=false;h.api.tick();assert(h.resolution==2048)
end)
test("playback failures restore resolution and recover without disabling the module",function()
    for _,mode in ipairs({"throw","reported"}) do
        local h=boot();h.cfg.custom_shadow_resolution=true;h.api.tick();assert(h.resolution==2048)
        if mode=="throw" then h.fail_playback=true else h.playback_error="Playback unavailable" end
        assert(h.api.tick());assert(h.resolution==1024 and h.status.shadows.playback_error)
        h.fail_playback=false;h.playback_error=nil;assert(not h.api.tick())
        assert(h.resolution==1024 and not h.status.shadows.playback_error)
        h.now=2;h.api.tick();assert(h.resolution==2048)
        h.cfg.custom_shadow_resolution=false;h.api.tick();local reads=h.playback_reads;h.api.tick()
        assert(h.playback_reads==reads and h.resolution==1024)
    end
end)
test("playback is sampled once for active protected shadows, and skipped when disabled",function()
    local h=boot();h.api.tick();assert(h.playback_reads==0)
    h.cfg.custom_shadow_variance=true;h.api.tick();assert(h.playback_reads==1)
    h.cfg.shadow_tweaks=true;h.cfg.custom_shadow_resolution=true;h.cfg.disable_prebaked_shadows=true
    h.api.tick();assert(h.playback_reads==2)
    h.cfg.preserve_cinematic_shadows=false;h.api.tick();assert(h.playback_reads==2)
    h.cfg.preserve_cinematic_shadows=true;h.cfg.enabled=false;h.api.tick();assert(h.playback_reads==2)
end)

test("toggling protection in a cutscene applies or restores immediately",function()
    local h=boot();local original=h.a.variance
    h.cfg.custom_shadow_resolution=true;h.cfg.custom_shadow_variance=true;h.cfg.shadow_resolution=768
    h.gameplay=false;h.api.tick();assert(h.resolution==1024 and h.a.variance==original)
    h.cfg.preserve_cinematic_shadows=false;h.fail_playback=true;h.api.tick()
    assert(h.resolution==768 and h.a.variance~=original and h.playback_reads==1)
    h.cfg.preserve_cinematic_shadows=true;h.fail_playback=false;h.api.tick()
    assert(h.resolution==1024 and h.a.variance==original)
    local writes=h.writes;h.api.reset();h.gameplay=true;h.now=10;h.api.tick()
    assert(h.resolution==1024 and h.a.variance==original and h.writes==writes)
end)

test("unstable playback cannot trigger repeated 4096 rebuilds between events",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    h.gameplay=false;h.api.tick();local writes=h.resolution_writes
    for i=1,30 do
        h.now=i*.05;h.gameplay=i%2==0;h.api.tick();assert(h.resolution==1024)
    end
    assert(h.resolution_writes==writes)
    h.gameplay=true;h.now=4;h.api.tick();assert(h.resolution==4096 and h.resolution_writes==writes+1)
end)
test("an external resolution reset is respected while 4096 waits to recover",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    h.resolution=1024;h.api.tick();local writes=h.resolution_writes
    for i=1,100 do h.now=i/100;h.api.tick() end
    assert(h.resolution==1024 and h.resolution_writes==writes)
    h.now=1.9;h.resolution=2048;h.api.tick()
    h.now=3;h.api.tick();assert(h.resolution==2048)
    h.now=4;h.api.tick();assert(h.resolution==4096 and h.resolution_writes==writes+1)
    h.cfg.custom_shadow_resolution=false;h.api.tick();assert(h.resolution==2048)
end)
test("120 game resolution changes wait for stability at 2048 and 4096 with either protection setting",function()
    for _,size in ipairs({2048,4096}) do
        for _,protect in ipairs({true,false}) do
            local h=boot()
            h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=size;h.cfg.preserve_cinematic_shadows=protect
            h.api.tick();assert(h.resolution==size and h.resolution_writes==1)
            for frame=1,120 do
                h.now=frame/60;h.resolution=frame%2==0 and 768 or 1024
                h.api.tick()
                assert(h.resolution_writes==1,"The renderer must not rebuild during game resolution changes")
            end
            h.now=3.99;h.api.tick();assert(h.resolution_writes==1 and h.resolution==768)
            h.now=4;h.api.tick();assert(h.resolution_writes==2 and h.resolution==size)
            h.cfg.custom_shadow_resolution=false;h.api.tick();assert(h.resolution==768)
        end
    end
end)

test("disabling protection skips only the wait after a cutscene",function()
    for _,cinematic in ipairs({true,false}) do
        local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096
        h.api.tick()
        if cinematic then h.gameplay=false;h.api.tick();h.gameplay=true
        else h.resolution=1024 end
        h.api.tick();assert(h.resolution==1024)
        h.now=1;h.cfg.preserve_cinematic_shadows=false;h.api.tick()
        assert(h.resolution==(cinematic and 4096 or 1024))
        h.now=2;h.api.tick();assert(h.resolution==4096)
    end
end)

test("a new cinematic restarts recovery and disabling cancels it without late writes",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    h.gameplay=false;h.api.tick();h.gameplay=true;h.api.tick()
    h.now=1.9;h.gameplay=false;h.api.tick();h.gameplay=true;h.api.tick()
    h.now=2.1;h.api.tick();assert(h.resolution==1024)
    h.cfg.custom_shadow_resolution=false;h.api.tick();local writes,reads,clock=h.writes,h.playback_reads,h.clock_reads
    h.now=20;for _=1,60 do h.api.tick() end
    assert(h.writes==writes and h.playback_reads==reads and h.clock_reads==clock)
    h.cfg.custom_shadow_resolution=true;h.api.tick();assert(h.resolution==4096)
end)
test("resolutions above and below the game's size wait two stable seconds",function()
    for _,value in ipairs({384,512,768,2048,3072,3584,4096}) do
        local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=value;h.api.tick()
        h.gameplay=false;h.api.tick();h.gameplay=true;h.api.tick();assert(h.resolution==1024)
        h.now=1.99;h.api.tick();assert(h.resolution==1024)
        h.now=2;h.api.tick();assert(h.resolution==value)
    end
end)
test("changing to 2048 during recovery applies the new selection immediately",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    h.gameplay=false;h.api.tick();h.gameplay=true;h.api.tick()
    h.cfg.shadow_resolution=2048;h.api.tick();assert(h.resolution==2048)
    h.cfg.custom_shadow_resolution=false;h.api.tick();assert(h.resolution==1024)
end)
test("script reset cancels pending recovery and leaves the game resolution intact",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    h.gameplay=false;h.api.tick();h.gameplay=true;h.api.tick();h.api.reset()
    local writes,clock=h.writes,h.clock_reads;h.now=20;h.api.tick()
    assert(h.resolution==1024 and h.writes==writes and h.clock_reads==clock)
end)
test("an already matching game resolution does not rebuild or wait unnecessarily",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.gameplay=false;h.api.tick()
    h.resolution=4096;h.gameplay=true;h.api.tick()
    assert(h.resolution_writes==0 and h.clock_reads==0)
    h.cfg.custom_shadow_resolution=false;h.api.tick();assert(h.resolution==4096)
end)
test("the recovery deadline uses elapsed time and survives a backwards clock jump",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.gameplay=false;h.api.tick()
    h.now=20;h.gameplay=true;h.api.tick();h.now=10;h.api.tick()
    h.now=11.9;h.api.tick();assert(h.resolution==1024)
    h.now=12;h.api.tick();assert(h.resolution==4096)
end)
test("steady 4096 gameplay performs no clock calls or unnecessary setters",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    for _=1,120 do h.api.tick() end
    assert(h.resolution_writes==1 and h.clock_reads==0)
end)
test("bad recovery timestamps preserve the game resolution and recover without a late write",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.gameplay=false;h.api.tick()
    h.gameplay=true;h.now=0/0;h.api.tick()
    assert(h.resolution==1024 and h.status.shadows.error and h.status.shadows.resolution_suspended)
    h.now=0;h.api.tick();assert(not h.status.shadows.error and h.resolution==1024)
    h.now=2;h.api.tick();assert(h.resolution==4096)
end)
test("disabling the whole mod cancels pending recovery and stops playback and clock reads",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    h.gameplay=false;h.api.tick();h.gameplay=true;h.api.tick();h.cfg.enabled=false;h.api.tick()
    local writes,reads,clock=h.writes,h.playback_reads,h.clock_reads
    h.now=20;for _=1,60 do h.api.tick() end
    assert(h.resolution==1024 and h.writes==writes and h.playback_reads==reads and h.clock_reads==clock)
end)

test("both intermediate sizes share application restoration and delayed recovery",function()
    for _,size in ipairs({3072,3584})do
        local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=size;h.api.tick()
        assert(h.resolution==size and h.resolution_writes==1)
        h.gameplay=false;h.api.tick();assert(h.resolution==1024)
        h.gameplay=true;h.api.tick();assert(h.resolution==1024)
        h.now=2;h.api.tick();assert(h.resolution==size and not h.status.shadows.resolution_suspended)
        h.cfg.custom_shadow_resolution=false;h.api.tick();assert(h.resolution==1024)
    end
end)

test("an external 3072 baseline is preserved after a higher override",function()
    local h=boot();h.resolution=3072;h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=4096;h.api.tick()
    assert(h.resolution==4096);h.cfg.custom_shadow_resolution=false;h.api.tick();assert(h.resolution==3072)
end)

test("unchecked shadow parameters do not poll graphics options or discover lights",function()
    local h=boot();h.cfg.shadow_tweaks=true
    for _,option in ipairs(require("RiseRehydrated/settings").shadow_options) do h.cfg[option.toggle]=false end
    for _=1,120 do h.api.tick() end
    assert(h.config_reads==0 and h.scans==0 and h.resolution_reads==0 and h.variance_reads==0 and h.clock_reads==0)
end)


test("variance discovery uses one second at both low and high frame rates",function()
    for _,fps in ipairs({30,60,144,240}) do
        local h=boot();h.cfg.custom_shadow_variance=true
        for frame=0,fps*4-1 do h.now=frame/fps;h.api.tick() end
        assert(h.scans==4 and h.variance_reads>=fps*4,"render reads stay per-frame; discovery stays time-based")
        h.api.reset()
    end
end)
test("reenabling variance rescans immediately with the same scene identity",function()
    local h=boot();h.cfg.custom_shadow_variance=true;h.api.tick()
    h.cfg.custom_shadow_variance=false;h.api.tick()
    h.scene.lights={h.light()};h.cfg.custom_shadow_variance=true;h.now=.01;h.api.tick()
    assert(h.scans==2 and h.status.shadows.lights==1)
end)
test("invalid discovery clocks keep scans bounded while variance still applies",function()
    local h=boot();h.cfg.custom_shadow_variance=true;h.now=0/0
    for _=1,120 do h.api.tick() end
    assert(h.scans==2 and h.status.shadows.lights==1 and #h.errors==0)
end)


test("stable variance reuses its Single conversion without skipping fresh light reads",function()
    local h=boot();h.cfg.custom_shadow_variance=true;h.api.tick()
    local pack,packed=string.pack,0
    string.pack=function(...) packed=packed+1;return pack(...) end
    local reads=h.variance_reads;local ok,err=pcall(function() for _=1,120 do h.api.tick() end end)
    string.pack=pack;assert(ok,err);assert(packed==0 and h.variance_reads-reads==120)
    h.cfg.shadow_variance=.0005;h.api.tick()
    assert(h.a.variance==string.unpack("f",string.pack("f",.0005)))
    h.cfg.custom_shadow_variance=false;h.api.tick()
    assert(h.a.variance==string.unpack("f",string.pack("f",.0015)) and #h.errors==0)
end)

test("disabled shadows retry failed restoration before becoming idle",function()
    local h=boot();h.cfg.custom_shadow_variance=true;h.api.tick();h.a.reject=true;h.cfg.enabled=false
    h.api.tick();assert(h.status.shadows.error and h.a.variance~=string.unpack("f",string.pack("f",.0015)))
    h.a.reject=false;h.api.tick();assert(not h.status.shadows.error)
    assert(h.a.variance==string.unpack("f",string.pack("f",.0015)))
    local reads,writes=h.variance_reads,h.writes
    for _=1,120 do h.api.tick() end
    assert(h.variance_reads==reads and h.writes==writes and h.status.shadows.lights==0)
    h.cfg.enabled=true;h.api.tick();assert(h.status.shadows.lights==1)
    h.api.reset();assert(h.a.variance==string.unpack("f",string.pack("f",.0015)))
end)

test("failed recovery clocks retain suspension and retry with fresh inputs",function()
    local h=boot();h.cfg.custom_shadow_resolution=true;h.cfg.shadow_resolution=3072;h.api.tick()
    h.gameplay=false;h.api.tick();h.gameplay=true;h.now=0/0;h.api.tick()
    assert(h.status.shadows.resolution_suspended and h.status.shadows.error and h.resolution==1024)
    h.now=1;h.api.tick();h.now=3;h.api.tick()
    assert(h.resolution==3072 and not h.status.shadows.error and not h.status.shadows.resolution_suspended)
    h.api.reset();assert(h.resolution==1024)
end)

test("shared scene input preserves variance discovery without a second native read",function()
    local h=boot();h.cfg.custom_shadow_variance=true;local calls=0
    local function scene()calls=calls+1;return h.scene,h.scene end
    h.api.tick(scene)
    assert(calls==1 and h.scans==1 and not h.scene_reads and not h.status.shadows.error)
    h.api.tick(scene);assert(calls==2 and h.scans==1 and not h.scene_reads)
    h.cfg.custom_shadow_variance=false;h.api.tick(function()error("disabled scene read")end)
    assert(h.a.variance==string.unpack("f",string.pack("f",.0015)))
end)

test("a shared variance scene failure restores and recovers independently",function()
    local h=boot();h.cfg.custom_shadow_variance=true;h.api.tick()
    h.api.tick(function()error("shared scene failure")end)
    assert(h.status.shadows.error and h.a.variance==string.unpack("f",string.pack("f",.0015)))
    h.now=2;h.api.tick(function()return h.scene,h.scene end)
    assert(not h.status.shadows.error and h.a.variance==string.unpack("f",string.pack("f",h.cfg.shadow_variance)))
    local scene,id=h.api.current_scene();assert(scene==h.scene and id==h.scene)
end)

test("standalone prebaked removal uses the existing Dynamic Shadows poll",function()
    local h=boot();h.cfg.disable_prebaked_shadows=true;h.dynamic=1;h.api.tick()
    assert(h.status.shadows.dynamic_shadows==true and h.config_reads==1 and h.scans==0 and h.writes==0)
    for _=1,59 do h.api.tick() end;assert(h.config_reads==1)
    h.dynamic=0;h.api.tick();assert(h.status.shadows.dynamic_shadows==false and h.config_reads==2)
    h.cfg.disable_prebaked_shadows=false;for _=1,120 do h.api.tick() end;assert(h.config_reads==2)
end)


print(count.." shadow tests passed")
