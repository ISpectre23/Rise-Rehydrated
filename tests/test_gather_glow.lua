-- Test helpers --------------------------------------------------------------
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/gather_glow.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS gathering: "..name) end
local function single(v) return string.unpack("f",string.pack("f",v))+0.0 end
local function pointer(v) return {bits=string.unpack("I4",string.pack("f",v))} end
local function number(p) return string.unpack("f",string.pack("I4",p.bits))+0.0 end
local function boot(missing)
    missing=missing or {}
    local h={now=0,clock_reads=0,cfg={enabled=true,custom_gather_glow=true,gather_glow_intensity=0},status={},errors={},hooks={},
        manual=0,native=0,particles=0,controllers={},scans=0,reflection=0,id=0,thread=1,
        array_lengths=0,array_items=0,array_bulk=0,selection_reads=0,valid_reads=0}
    require("tests/hook_host")(h)
    local types,addresses={},{}
    for _,name in ipairs({"snow.stage.props.PopMaterialController","snow.stage.props.PopMaterialControlSettingData",
        "snow.stage.StageDef.MaterialParamGroup","System.Collections.Generic.List`1<System.String>",
        "System.Collections.Generic.List`1<snow.stage.StageDef.MaterialParamGroup>","via.SceneManager","via.Scene","System.Array","via.Component"}) do
        local t={name=name};types[name]=t
        function t:is_a(other) return self==other end
        function t:get_runtime_type() return self end
        function t:get_field(key)
            if missing[self.name..":"..key] then return end
            return {get_data=function(_,object) assert(object:get_type_definition()==t);h.reflection=h.reflection+1;if key=="_CtrlSettingData" then
                if h.reject_destroyed_reads then assert(not object.destroyed,"destroyed component bindings must not be read") end
                h.selection_reads=h.selection_reads+1;object.selections=(object.selections or 0)+1
            end
            return object[key] end}
        end
        function t:get_method(key)
            if missing[self.name..":"..key] then return end
            return {is_static=function() return self.name=="via.SceneManager" end,name=key,call=function(_,object,value)
                if self.name=="System.Array" then
                    assert(object:get_type_definition():is_a(t),"native array method needs a managed array")
                    if key=="get_Length()" then h.array_lengths=h.array_lengths+1;return object.length end
                    assert(key=="GetValue(System.Int32)" and math.type(value)=="integer")
                    assert(value>=0 and value<object.length,"native array index out of bounds")
                    h.array_items=h.array_items+1
                    if h.fail_array_item then error("array item unavailable") end
                    return object.items[value+1]
                end
                if key=="get_CurrentScene()" then assert(object==nil);return h.scene end
                if key=="findComponents(System.Type)" then
                    h.scans=h.scans+1
                    if h.fail_scan then error("inventory failed") end
                    local found={}
                    for _,ctrl in ipairs(h.controllers) do if ctrl.scene==object and not ctrl.destroyed then found[#found+1]=ctrl end end
                    if h.inventory_hole then found={[2]=found[1]};h.inventory_length=2 end
                    local result={items=found,length=h.inventory_length or #found,
                        get_type_definition=function() return types[h.wrong_inventory_type and "via.Scene" or "System.Array"] end}
                    if not h.managed_array and not h.no_array_size then
                        result.get_size=function() return result.length end
                    end
                    if not h.managed_array and not h.no_array_elements then
                        result.get_elements=function() h.array_bulk=h.array_bulk+1;return result.items end
                    end
                    if h.nil_inventory then return nil end
                    return result
                end
                if self.name=="via.Component" and key=="get_Valid()" then
                    h.valid_reads=h.valid_reads+1
                    if object.fail_valid then error("component validity unavailable") end
                    return not object.destroyed and object.valid~=false
                end
                assert(object:get_type_definition()==t)
                if key=="get_Count()" then h.reflection=h.reflection+1;return #object.items end
                if key=="get_Item(System.Int32)" then h.reflection=h.reflection+1;return object.items[value+1] end
                if key=="setParam(System.Single)" then assert(math.type(value)=="float");return h.submit(object,value,"manual") end
                error("unexpected call "..key)
            end}
        end
    end
    local function object(name,values)
        h.id=h.id+1;values=values or {};values.pins=0;values.address=h.id;addresses[h.id]=values
        values.lua_owned,values.engine_owned=true,true
        function values:get_type_definition()
            assert(values.lua_owned or values.engine_owned,"borrowed wrapper was released while Lua still references it")
            return types[name]
        end
        function values:get_address() return self.address end
        function values:add_ref()
            if missing.idempotent_refs then self.lua_owned=true else self.pins=self.pins+1 end
        end
        function values:release()
            if missing.idempotent_refs then self.lua_owned=false else self.pins=self.pins-1;assert(self.pins>=0) end
        end
        function values:set_field() error("the native intensity cache must never be written") end
        return values
    end
    h.scene={get_address=function(self) return self end}
    sdk={find_type_definition=function(name) return types[name] end,
        to_managed_object=function() error("no per-submission object conversion") end,
        to_int64=function(value) assert(type(value)=="number");return value end,to_float=number,float_to_ptr=pointer,
        hook=function(m,pre,post) assert(m.name~="lateUpdate()");h.queue_hook(m.name,pre,post) end}
    thread={get_id=function() return h.thread end}
    function h.submit(group,value,origin)
        local args={[2]=group.address,[3]=pointer(value)}
        local hook=h.hooks["setParam(System.Single)"]
        if hook then assert(hook.pre(args)==nil) end
        value=number(args[3]);h[origin]=h[origin]+1
        if group.fail_once then
            group.fail_once=false;if group.partial then group.gpu=value end
            error("GPU scalar write failed")
        end
        if group.fail_restore and value==group.restore_value then error("restore failed") end
        group.gpu=value
        if hook then assert(hook.post(42)==42) end
    end
    h.api=factory(h.cfg,h.status,function(k,e) h.errors[#h.errors+1]=k..": "..tostring(e) end,function() h.clock_reads=h.clock_reads+1;return h.now end)
    h.wrap_tick()
    function h.controller(names)
        local g={object("snow.stage.StageDef.MaterialParamGroup",{["<ParamNum>k__BackingField"]=1,gpu=1}),
            object("snow.stage.StageDef.MaterialParamGroup",{["<ParamNum>k__BackingField"]=2,gpu=1})}
        local setting=object("snow.stage.props.PopMaterialControlSettingData",{
            _ControlParameterNameList=object("System.Collections.Generic.List`1<System.String>",{items=names or {"Blink_Intensity"}})})
        local ctrl=object("snow.stage.props.PopMaterialController",{_CtrlSettingData=setting,
            _ParamGroupList=object("System.Collections.Generic.List`1<snow.stage.StageDef.MaterialParamGroup>",{items=g}),
            _GroupNum=#g,_OldIntensity=1,_MasterIntensity=1,_BlinkIntensity=1,IsBlink=true,scene=h.scene})
        h.controllers[#h.controllers+1]=ctrl
        return ctrl,g,setting
    end
    function h.start()
        local hook=h.hooks["start()"]
        if hook then hook.pre();assert(hook.post(42)==42) end
    end
    function h.run(ctrl)
        -- The native caller keeps the vanilla value even when the setParam hook changes its argument.
        local value=single(ctrl._MasterIntensity*(ctrl.IsBlink and ctrl._BlinkIntensity or 1))
        if ctrl._OldIntensity~=value then
            for _,group in ipairs(ctrl._ParamGroupList.items) do h.submit(group,value,"native") end
            ctrl._OldIntensity=value
        end
        h.particles=h.particles+1
    end
    return h
end

-- Behavior checks -----------------------------------------------------------
test("zero removes the highlight without modifying native inputs or cache",function()
    local h=boot();local ctrl,g=h.controller();assert(h.api.available);h.api.tick();h.run(ctrl)
    assert(g[1].gpu==0 and g[2].gpu==0 and ctrl._OldIntensity==1 and h.particles==1)
    assert(ctrl._MasterIntensity==1 and ctrl._BlinkIntensity==1 and ctrl.IsBlink)
    h.cfg.custom_gather_glow=false;h.api.tick();assert(g[1].gpu==1 and ctrl.pins==0 and g[1].pins==0)
end)
test("steady frames do not force either native or manual material writes",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();local reflection=h.reflection
    for i=1,100 do h.run(ctrl);h.api.tick() end
    assert(h.manual==2 and h.native==0 and h.reflection==reflection and h.scans==1 and g[1].gpu==0)
    assert(ctrl._OldIntensity==1 and h.particles==100)
end)
test("blinking uses one native pass and no repeated reflection or duplicate pass",function()
    local h=boot();local ctrl,g=h.controller();h.cfg.gather_glow_intensity=.5;h.api.tick();local reflection=h.reflection
    for i=1,100 do ctrl._BlinkIntensity=i/101;h.run(ctrl) end
    assert(h.native==200 and h.manual==2 and h.reflection==reflection)
    assert(g[1].gpu==single(ctrl._OldIntensity*.5) and h.status.gather_glow.overrides==200)
end)
test("distance and slider changes do not compound and refresh while paused",function()
    local h=boot();local ctrl,g=h.controller();h.cfg.gather_glow_intensity=.5;h.api.tick()
    ctrl._MasterIntensity=.5;ctrl._BlinkIntensity=.5;h.run(ctrl);assert(g[1].gpu==.125 and ctrl._OldIntensity==.25)
    h.cfg.gather_glow_intensity=.25;h.api.tick();assert(g[1].gpu==.0625)
    local writes=h.manual;h.api.tick();assert(h.manual==writes)
    h.cfg.enabled=false;h.api.tick();assert(g[1].gpu==.25 and ctrl.pins==0)
end)
test("unscaled writes after disable supersede previous ownership",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();h.cfg.enabled=false
    h.submit(g[1],.75,"native");h.api.tick();assert(g[1].gpu==.75 and g[2].gpu==1 and ctrl.pins==0)
end)
test("unknown, mixed and unrelated scalar material controls remain untouched",function()
    for _,names in ipairs({{"Rim_Color"},{"Blink_Intensity","Color"},{},{"blink_intensity"}}) do
        local h=boot();local ctrl,g=h.controller(names);h.api.tick();ctrl._MasterIntensity=.5;h.run(ctrl)
        assert(g[1].gpu==.5 and h.manual==0 and ctrl.pins==0)
    end
    local h=boot();local ctrl,g=h.controller();h.api.tick()
    local other=h.controller({"Color"});other._MasterIntensity=.25;h.run(other)
    assert(other._ParamGroupList.items[1].gpu==.25 and g[1].gpu==0)
end)
test("partial manual writes restore every changed group without corrupting cache",function()
    for _,index in ipairs({1,2}) do
        local h=boot();local ctrl,g=h.controller();g[index].fail_once=true;g[index].partial=true;h.api.tick()
        assert(g[1].gpu==1 and g[2].gpu==1 and ctrl._OldIntensity==1 and #h.errors==1 and ctrl.pins==0)
    end
end)
test("failed restoration retains ownership until a bounded retry succeeds",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick()
    g[2].fail_restore=true;g[2].restore_value=1;h.cfg.custom_gather_glow=false;h.api.tick()
    assert(h.status.gather_glow.tracked==1 and #h.errors==1)
    g[2].fail_restore=false
    for i=1,120 do h.now=i/60;h.api.tick() end
    assert(g[2].gpu==1 and ctrl.pins==0 and h.status.gather_glow.tracked==0)
end)
test("zone changes release old rendering objects without writing to them",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();local writes=h.manual
    h.scene={get_address=function(self) return self end};h.api.tick()
    assert(ctrl.pins==0 and g[1].pins==0 and h.manual==writes)
end)
test("reset restores paused output and prevents later overrides",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();h.api.reset()
    assert(g[1].gpu==1 and ctrl._OldIntensity==1 and ctrl.pins==0)
    ctrl._MasterIntensity=.5;h.run(ctrl);h.api.tick();assert(g[1].gpu==.5 and h.manual==4)
end)
test("unit intensity and invalid strengths never register or modify groups",function()
    for _,factor in ipairs({1,-1,2,0/0,math.huge}) do
        local h=boot();h.cfg.gather_glow_intensity=factor;local ctrl=h.controller();h.api.tick();h.run(ctrl)
        assert(h.manual==0 and h.scans==0 and ctrl.pins==0)
    end
    local h=boot();local ctrl,g=h.controller();h.api.tick();h.cfg.gather_glow_intensity=1;h.api.tick()
    assert(g[1].gpu==1 and ctrl.pins==0)
end)
test("invalid group counts, cache values and absent APIs fail closed",function()
    for _,n in ipairs({0,129,1.5}) do
        local h=boot();local ctrl=h.controller();ctrl._GroupNum=n;h.api.tick();assert(h.manual==0)
    end
    local h=boot();local ctrl=h.controller();ctrl._OldIntensity=0/0;h.api.tick();assert(h.manual==0)
    local absent=boot({["snow.stage.StageDef.MaterialParamGroup:setParam(System.Single)"]=true})
    assert(not absent.api.available and next(absent.hooks)==nil)
end)
test("destroyed controllers release references without a detached material write",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();local writes=h.manual;ctrl.destroyed=true
    for i=1,120 do h.now=i/60;h.api.tick() end
    assert(h.manual==writes and ctrl.pins==0 and g[1].pins==0 and h.scans==2)
end)
test("paused live controllers retain output without periodic material rewrites",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick()
    for i=1,240 do h.now=i/60;h.api.tick() end
    assert(g[1].gpu==0 and h.status.gather_glow.tracked==1 and h.scans==3 and h.manual==2)
    h.cfg.custom_gather_glow=false;h.api.tick();assert(g[1].gpu==1 and ctrl.pins==0)
end)
test("failed liveness checks defer writes to unverified rendering objects",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();h.fail_scan=true;h.cfg.enabled=false;h.api.tick()
    assert(h.status.gather_glow.tracked==1 and g[1].gpu==0 and #h.errors==1)
    for i=1,119 do h.now=i/60;h.api.tick() end
    assert(h.scans==2 and #h.errors==1 and g[1].gpu==0,"failed discovery must not run every frame")
    h.fail_scan=false;h.now=2;h.api.tick();assert(ctrl.pins==0 and g[1].gpu==1)
end)
test("a newly started controller triggers discovery without waiting for the next periodic scan",function()
    local h=boot();h.api.tick();local ctrl,g=h.controller();h.start();h.api.tick()
    assert(g[1].gpu==0 and h.status.gather_glow.tracked==1 and h.scans==2)
end)
test("rebound material groups are dropped without restoring an obsolete control",function()
    local h=boot();local ctrl,g,setting=h.controller();h.api.tick();local writes=h.manual
    setting._ControlParameterNameList.items={"Color"};g[1].gpu=.75;h.start();h.api.tick()
    assert(g[1].gpu==.75 and ctrl.pins==0 and h.manual==writes)
    h.submit(g[1],.25,"native");assert(g[1].gpu==.25)
end)
test("out-of-range source values suspend scaling without restoring a stale value",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();h.submit(g[1],2.0,"native");assert(g[1].gpu==2)
    h.cfg.gather_glow_intensity=.5;h.api.tick();assert(g[1].gpu==2 and g[2].gpu==.5)
    h.submit(g[1],.25,"native");assert(g[1].gpu==.125)
    h.cfg.enabled=false;h.api.tick();assert(g[1].gpu==.25 and g[2].gpu==1 and ctrl.pins==0)
end)
test("managed scene arrays without SDK helpers discover, scale and restore",function()
    local h=boot();h.managed_array=true;local ctrl,g=h.controller();h.cfg.gather_glow_intensity=.5
    h.api.tick();assert(g[1].gpu==.5 and g[2].gpu==.5 and h.status.gather_glow.tracked==1 and #h.errors==0)
    assert(h.array_lengths==1 and h.array_items==1 and h.array_bulk==0)
    local reflection=h.reflection
    for _=1,100 do h.api.tick();ctrl._BlinkIntensity=.4;h.run(ctrl) end
    assert(h.scans==1 and h.array_lengths==1 and h.array_items==1 and h.reflection==reflection)
    assert(g[1].gpu==single(ctrl._OldIntensity*.5))
    h.cfg.custom_gather_glow=false;h.api.tick()
    assert(g[1].gpu==ctrl._OldIntensity and ctrl.pins==0 and g[1].pins==0 and #h.errors==0)
end)

test("helper availability may change between inventories without losing glow",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();assert(g[1].gpu==0)
    h.managed_array=true;local fresh,fg=h.controller();h.start();h.api.tick()
    assert(g[1].gpu==0 and fg[1].gpu==0 and h.status.gather_glow.tracked==2 and #h.errors==0)
    h.managed_array=false;ctrl.destroyed=true;h.start();h.api.tick()
    assert(ctrl.pins==0 and h.status.gather_glow.tracked==1 and h.status.gather_glow.tracked==1 and #h.errors==0)
    h.api.reset();assert(fg[1].gpu==1 and fresh.pins==0)
end)

test("each missing helper uses only the necessary native fallback",function()
    for _,mode in ipairs({"no_array_size","no_array_elements"}) do
        local h=boot();h[mode]=true;local ctrl,g=h.controller();h.api.tick()
        assert(g[1].gpu==0 and #h.errors==0)
        assert(h.array_lengths==(mode=="no_array_size" and 1 or 0))
        assert(h.array_items==(mode=="no_array_elements" and 1 or 0))
        h.cfg.enabled=false;h.api.tick();assert(g[1].gpu==1 and ctrl.pins==0)
    end
    local h=boot();local ctrl=h.controller();h.api.tick()
    assert(h.array_lengths==0 and h.array_items==0 and h.array_bulk==1,"fast SDK route must remain intact")
end)

test("invalid or oversized lengths fail before enumerating any elements",function()
    for _,managed in ipairs({false,true}) do
        for _,length in ipairs({-1,1.5,8193,math.huge,0/0}) do
            local h=boot();h.managed_array=managed;h.inventory_length=length;local ctrl=h.controller();h.api.tick()
            assert(#h.errors==1 and h.manual==0 and ctrl.pins==0 and h.array_items==0 and h.array_bulk==0)
            for i=1,119 do h.now=i/60;h.api.tick() end
            assert(h.scans==1 and #h.errors==1,"bad arrays must retain scan throttling")
        end
    end
end)

test("sparse managed inventories include objects beyond a null slot",function()
    for _,managed in ipairs({false,true}) do
        local h=boot();h.managed_array=managed;h.inventory_hole=true;local ctrl,g=h.controller();h.api.tick()
        assert(g[1].gpu==0 and h.status.gather_glow.tracked==1 and #h.errors==0)
        h.api.reset();assert(g[1].gpu==1 and ctrl.pins==0)
    end
end)

test("failed native fallback defers material writes until liveness is verified",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick()
    h.managed_array=true;h.fail_array_item=true;h.cfg.enabled=false;h.api.tick()
    assert(#h.errors==1 and g[1].gpu==0 and h.status.gather_glow.tracked==1)
    h.fail_array_item=false
    for i=1,120 do h.now=i/60;h.api.tick() end
    assert(g[1].gpu==1 and ctrl.pins==0 and #h.errors==1)
end)

test("wrong inventory type is rejected before any array operation",function()
    local h=boot();h.wrong_inventory_type=true;local ctrl=h.controller();h.api.tick()
    assert(#h.errors==1 and h.manual==0 and ctrl.pins==0 and h.array_lengths==0 and h.array_bulk==0 and h.array_items==0)
end)

test("empty and null inventories require no native element calls",function()
    for _,nil_array in ipairs({false,true}) do
        local h=boot();h.managed_array=true;h.nil_inventory=nil_array;h.api.tick()
        assert(#h.errors==0 and h.manual==0 and h.array_items==0 and h.status.gather_glow.tracked==0)
    end
end)

test("absent fallback methods preserve fast helpers and fail safely only when needed",function()
    local missing={["System.Array:get_Length()"]=true,["System.Array:GetValue(System.Int32)"]=true}
    local h=boot(missing);local ctrl,g=h.controller();h.api.tick()
    assert(g[1].gpu==0 and #h.errors==0 and h.api.available)
    h.managed_array=true;h.cfg.enabled=false;h.api.tick()
    assert(#h.errors==1 and g[1].gpu==0 and h.status.gather_glow.tracked==1,"unverified liveness must not cause writes")
    h.managed_array=false;h.start()
    for i=1,120 do h.now=i/60;h.api.tick() end
    assert(g[1].gpu==1 and ctrl.pins==0)
    local empty=boot({["System.Array:GetValue(System.Int32)"]=true})
    empty.managed_array=true;empty.api.tick()
    assert(#empty.errors==0 and empty.array_items==0,"a verified empty array needs no element method")
end)

test("borrowed gathering objects remain valid for other Lua users after cleanup",function()
    for _,mode in ipairs({"disable","scene","destroy","reset"}) do
        local h=boot({idempotent_refs=true});local ctrl,g=h.controller();h.api.tick()
        assert(g[1].gpu==0 and h.status.gather_glow.tracked==1)
        if mode=="disable" then h.cfg.custom_gather_glow=false;h.api.tick()
        elseif mode=="scene" then h.scene={get_address=function(self) return self end};h.api.tick()
        elseif mode=="destroy" then ctrl.destroyed=true;for i=1,120 do h.now=i/60;h.api.tick() end
        else h.api.reset() end
        assert(h.status.gather_glow.tracked==0)
        ctrl.engine_owned=false;g[1].engine_owned=false;g[2].engine_owned=false
        assert(ctrl:get_type_definition() and g[1]:get_type_definition() and g[2]:get_type_definition())
    end
end)


test("gathering inventory scans every two seconds independent of frame rate",function()
    for _,fps in ipairs({30,60,144,240}) do
        local h=boot();local ctrl,g=h.controller()
        for frame=0,fps*4-1 do h.now=frame/fps;h.api.tick() end
        assert(h.scans==2 and h.manual==2 and g[1].gpu==0 and #h.errors==0)
        h.cfg.custom_gather_glow=false;h.api.tick();local reads=h.clock_reads
        for _=1,100 do h.api.tick() end
        assert(h.clock_reads==reads and ctrl.pins==0,"off mode must stop reading the discovery clock")
    end
end)
test("controller starts and option changes bypass the gathering deadline",function()
    local h=boot();h.api.tick();local ctrl,g=h.controller()
    h.now=.01;h.start();h.api.tick();assert(h.scans==2 and g[1].gpu==0)
    h.cfg.gather_glow_intensity=.5;h.api.tick();assert(h.scans==3 and g[1].gpu==.5)
    h.cfg.custom_gather_glow=false;h.api.tick();assert(h.scans==4 and ctrl.pins==0)
    h.cfg.custom_gather_glow=true;h.api.tick();assert(h.scans==5 and g[1].gpu==.5)
end)
test("invalid gathering clocks bound discovery without undoing the current intensity",function()
    local h=boot();local ctrl,g=h.controller();h.now=0/0
    for _=1,240 do h.api.tick() end
    assert(h.scans==2 and g[1].gpu==0 and #h.errors==0)
    h.api.reset();assert(ctrl.pins==0)
end)


local function population(h,n)
    local objects={}
    for _=1,n do objects[#objects+1]={h.controller()} end
    h.api.tick()
    return objects
end
local function drain(h)
    local limit=100
    while h.status.gather_glow.pending>0 and limit>0 do
        h.now=h.now+0.001;h.api.tick();limit=limit-1
    end
    assert(limit>0,"queued discovery must finish within a bounded number of ticks")
end

test("periodic known-controller validation is bounded and keeps rendered values",function()
    local h=boot();local objects=population(h,80);local writes=h.manual;local reads=h.selection_reads
    h.now=2;h.api.tick()
    assert(h.scans==2 and h.selection_reads-reads==16 and h.status.gather_glow.pending==64)
    assert(h.valid_reads==16 and h.manual==writes)
    drain(h)
    assert(h.selection_reads-reads==80 and h.status.gather_glow.pending==0 and h.manual==writes)
    for _,o in ipairs(objects) do assert(o[2][1].gpu==0 and o[2][2].gpu==0) end
end)

test("new controllers refresh immediately during a periodic scan",function()
    local h=boot();population(h,80);local c,g=h.controller();local reads=h.selection_reads
    h.now=2;h.api.tick()
    assert(g[1].gpu==0 and g[2].gpu==0 and h.status.gather_glow.tracked==81)
    assert(h.selection_reads-reads==17 and h.status.gather_glow.pending==64)
    drain(h);assert(h.status.gather_glow.tracked==81)
end)

test("destroyed queued controllers are rejected before binding reads",function()
    local h=boot();h.reject_destroyed_reads=true;local objects=population(h,80)
    h.now=2;h.api.tick();local target
    for _,o in ipairs(objects) do if o[1].selections==1 then target=o[1];break end end
    assert(target);target.destroyed=true;local writes=h.manual
    drain(h)
    assert(target.selections==1 and h.status.gather_glow.tracked==79 and h.manual==writes and #h.errors==0)
end)

test("a scene change cancels queued objects without validating or writing them",function()
    local h=boot();local objects=population(h,80);h.now=2;h.api.tick()
    local reads,writes=h.valid_reads,h.manual
    for _,o in ipairs(objects) do o[1].fail_valid=true end
    h.scene={get_address=function(self) return self end};h.api.tick()
    assert(h.status.gather_glow.pending==0 and h.status.gather_glow.tracked==0)
    assert(h.valid_reads==reads and h.manual==writes and #h.errors==0)
end)

test("intensity and disable changes cancel the queue and refresh every live group",function()
    local h=boot();local objects=population(h,80);h.now=2;h.api.tick()
    h.cfg.gather_glow_intensity=.5;h.api.tick()
    assert(h.status.gather_glow.pending==0)
    for _,o in ipairs(objects) do assert(o[2][1].gpu==.5 and o[2][2].gpu==.5) end
    h.now=4;h.api.tick();assert(h.status.gather_glow.pending>0)
    h.cfg.enabled=false;h.api.tick()
    assert(h.status.gather_glow.pending==0 and h.status.gather_glow.tracked==0)
    for _,o in ipairs(objects) do assert(o[2][1].gpu==1 and o[2][2].gpu==1) end
    local clocks=h.clock_reads;h.api.tick();assert(h.clock_reads==clocks and #h.errors==0)
end)

test("controller start cancels queued work and discovers a new controller",function()
    local h=boot();population(h,80);h.now=2;h.api.tick()
    local c,g=h.controller();h.start();h.api.tick()
    assert(h.scans==3 and h.status.gather_glow.pending==0)
    assert(h.status.gather_glow.tracked==81 and g[1].gpu==0 and #h.errors==0)
end)

test("queued rebinding never writes through the old scalar control",function()
    local h=boot();local objects=population(h,80);h.now=2;h.api.tick();local target
    for _,o in ipairs(objects) do if o[1].selections==1 then target=o;break end end
    assert(target);target[3]._ControlParameterNameList.items={"Color"};target[2][1].gpu=.75
    local writes=h.manual;drain(h);h.api.tick()
    assert(target[2][1].gpu==.75 and h.manual==writes and h.status.gather_glow.tracked==79)
    assert(#h.errors==0)
end)

test("reset cancels queued work and restores all live groups",function()
    local h=boot();local objects=population(h,80);h.now=2;h.api.tick();h.api.reset()
    assert(h.status.gather_glow.pending==0 and h.status.gather_glow.tracked==0)
    for _,o in ipairs(objects) do assert(o[2][1].gpu==1 and o[2][2].gpu==1) end
    local clocks=h.clock_reads;h.api.tick();assert(h.clock_reads==clocks and #h.errors==0)
end)

test("missing component validity keeps synchronous discovery available",function()
    local h=boot({["via.Component:get_Valid()"]=true});population(h,80)
    local reads=h.selection_reads;h.now=2;h.api.tick()
    assert(h.api.available and h.selection_reads-reads==80 and h.status.gather_glow.pending==0)
    assert(h.valid_reads==0 and #h.errors==0)
end)

test("one failed queued validity check does not spin or block the remaining queue",function()
    local h=boot();local objects=population(h,80);h.now=2;h.api.tick();local target
    for _,o in ipairs(objects) do if o[1].selections==1 then target=o[1];break end end
    assert(target);target.fail_valid=true;local writes=h.manual
    drain(h)
    assert(#h.errors==1 and h.manual==writes and h.status.gather_glow.pending==0)
    target.fail_valid=false;h.now=4;h.api.tick();drain(h);assert(#h.errors==1)
end)


test("disabled gathering and vanilla strength do not install or discover",function()
    for _,mode in ipairs({"off","vanilla","master"}) do
        local h=boot();h.auto_step=false
        if mode=="off" then h.cfg.custom_gather_glow=false elseif mode=="vanilla" then h.cfg.gather_glow_intensity=1 else h.cfg.enabled=false end
        h.api.tick();assert(h.registrations==0 and h.scans==0 and h.clock_reads==0)
        assert(h.status.gather_glow.installation.state=="idle")
    end
end)

test("first gathering refresh waits for installation and confirms the material callback",function()
    local h=boot();h.auto_step=false;local ctrl,g=h.controller();h.api.tick()
    assert(h.registrations==2 and h.scans==0 and h.manual==0 and h.status.gather_glow.installation.state=="queued")
    h.frame();h.api.tick();assert(h.scans==0 and g[1].gpu==1)
    h.frame();h.api.tick()
    assert(h.scans==1 and h.manual==2 and g[1].gpu==0 and ctrl._OldIntensity==1)
    assert(h.status.gather_glow.installation.state=="active" and h.frame_callbacks()==0)
end)

test("queued gathering disabled before installation makes no material writes",function()
    local h=boot();h.auto_step=false;local ctrl,g=h.controller();h.api.tick()
    h.cfg.custom_gather_glow=false;h.frame();h.frame();h.api.tick()
    assert(h.scans==0 and h.manual==0 and g[1].gpu==1)
    h.cfg.custom_gather_glow=true;h.api.tick();assert(g[1].gpu==0 and h.registrations==2)
end)

test("reset before gathering installation prevents late discovery or writes",function()
    local h=boot();h.auto_step=false;local ctrl,g=h.controller();h.api.tick();h.api.reset();h.frame();h.frame();h.api.tick()
    assert(h.scans==0 and h.manual==0 and h.clock_reads==0 and g[1].gpu==1)
end)

test("partial gathering registration cannot scale later native submissions",function()
    for _,failure in ipairs({1,2}) do
        local h=boot();h.auto_step=false;h.fail_registration=failure;local ctrl,g=h.controller();h.api.tick();h.frame()
        assert(not h.api.available and h.status.gather_glow.installation.state=="failed" and h.scans==0)
        h.submit(g[1],.75,"native");assert(g[1].gpu==.75 and h.manual==0)
        local registrations=h.registrations;h.api.tick();assert(h.registrations==registrations and #h.errors==1)
    end
end)

test("scene changes while gathering is queued use only the new inventory",function()
    local h=boot();h.auto_step=false;local old,old_groups=h.controller();h.api.tick()
    h.scene={get_address=function(self)return self end};local fresh,new_groups=h.controller()
    h.frame();h.frame();h.api.tick()
    assert(old_groups[1].gpu==1 and new_groups[1].gpu==0 and h.status.gather_glow.tracked==1)
end)

test("gathering toggles reuse the installed hooks and still restore immediately",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick()
    for _=1,4 do
        h.cfg.custom_gather_glow=false;h.api.tick();assert(g[1].gpu==1)
        h.cfg.custom_gather_glow=true;h.api.tick();assert(g[1].gpu==0)
    end
    assert(h.registrations==2 and h.frame_callbacks()==0 and #h.errors==0)
end)

test("controller start waits for the gathering material hook's confirmation",function()
    local h=boot();h.auto_step=false;local ctrl,g=h.controller();h.api.tick();h.frame();h.start()
    assert(h.status.gather_glow.installation.state~="active" and h.scans==0)
    h.api.tick()
    assert(g[1].gpu==0 and h.status.gather_glow.installation.state=="active")
end)

test("extracted discovery retries failed disabled scans and reset restores both controllers",function()
    local h=boot();local a,ga=h.controller();local b,gb=h.controller();b._OldIntensity=.4
    h.cfg.gather_glow_intensity=.5;h.api.tick();assert(ga[1].gpu==.5 and gb[1].gpu==single(.2))
    h.cfg.enabled=false;h.fail_scan=true;h.api.tick();assert(h.status.gather_glow.tracked==2 and #h.errors>0)
    h.fail_scan=false;h.api.reset()
    assert(ga[1].gpu==1 and gb[1].gpu==single(.4) and h.status.gather_glow.tracked==0)
    local scans,writes=h.scans,h.manual;for _=1,120 do h.api.tick() end
    assert(h.scans==scans and h.manual==writes)
end)


test("intensity edits reject controllers that moved out of the current scene",function()
    local h=boot();local ctrl,g=h.controller();h.api.tick();local writes=h.manual
    ctrl.scene={};h.cfg.gather_glow_intensity=.5;h.now=.1;h.api.tick()
    assert(h.manual==writes and h.status.gather_glow.tracked==0 and #h.errors==0)
end)

test("intensity edits discover new controllers before applying the factor",function()
    local h=boot();h.controller();h.api.tick();local ctrl,g=h.controller()
    h.cfg.gather_glow_intensity=.5;h.now=.1;h.api.tick()
    assert(h.scans==2 and h.status.gather_glow.tracked==2 and g[1].gpu==.5 and #h.errors==0)
end)


print(count.." gathering tests passed")
