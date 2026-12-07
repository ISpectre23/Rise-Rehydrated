-- Stage dissolve threshold checks -------------------------------------------
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/stage_dissolve.lua"))()
local total=0
local function test(name,fn) fn();total=total+1;print("PASS stage dissolve: "..name) end
local CTRL="snow.stage.StageObjectDissolveController"
local DATA="snow.stage.StageObjectDissolveData"
local MANAGER="snow.stage.StageObjectDissolveManager"
local LIST="System.Collections.Generic.List`1<"..CTRL..">"
local targets={"_DitherDistanceSq","_EnemyCheckMaxDitherDistanceSq","_DitherEnemyDistanceSq"}
local function single(v)return string.unpack("f",string.pack("f",v))end
local function boot(options)
    options=options or{}
    local h={cfg={enabled=options.enabled~=false,disable_scenery_fade=options.active~=false,scenery_fade_extra=options.extra~=false},status={},errors={},stack={},types={},hooks={},reads=0,writes=0,scans=0}
    local fields={
        [CTRL]={_SettingData=true,_DitherDistanceSq=true,_EnemyCheckMaxDitherDistanceSq=true,_DitherEnemyDistanceSq=true},
        [DATA]={_DitherDistance=true,_EnemyCheckMaxDitherDistance=true,_DitherEnemyDistance=true},
        [MANAGER]={_DissolveControllerList=true},
    }
    local methods={
        [CTRL]={["start()"]=true},[LIST]={["get_Count()"]=true,["get_Item(System.Int32)"]=true},
        ["System.Array"]={["get_Length()"]=true,["GetValue(System.Int32)"]=true},
        ["via.SceneManager"]={["get_CurrentScene()"]=true},["via.Scene"]={["findComponents(System.Type)"]=true},
        ["via.Component"]={["get_Valid()"]=true},
    }
    for _,name in ipairs({CTRL,DATA,MANAGER,LIST,"System.Array","via.SceneManager","via.Scene","via.Component"})do
        local t={name=name}
        function t:get_runtime_type()return self end
        function t:is_a(other)return self==other end
        function t:get_field(key)
            if options.missing==name..":"..key or not(fields[name]and fields[name][key])then return end
            return{get_data=function(_,o)h.reads=h.reads+1;return o.fields[key]end}
        end
        function t:get_method(key)
            if options.missing==name..":"..key or not(methods[name]and methods[name][key])then return end
            local m={owner=name,name=key}
            function m:is_static()return key=="get_CurrentScene()"end
            function m:call(o,arg)
                h.reads=h.reads+1
                if key=="get_CurrentScene()"then return h.scene end
                if key=="findComponents(System.Type)"then assert(o==h.scene and arg==h.types[MANAGER]);h.scans=h.scans+1;return h.managers end
                if key=="get_Valid()"then return o.valid~=false end
                if key=="get_Count()"or key=="get_Length()"then return o.size end
                if key=="get_Item(System.Int32)"or key=="GetValue(System.Int32)"then return o.items[arg+1]end
                error("Unexpected method call "..key)
            end
            return m
        end
        h.types[name]=t
    end
    function h.object(name,values)
        local o={type=h.types[name],fields=values or{},valid=true}
        function o:get_type_definition()return self.type end
        function o:set_field(key,value)
            assert(self.type==h.types[CTRL],"Shared setting data must not be written")
            assert(key==targets[1]or key==targets[2]or key==targets[3],"Unexpected scenery property write")
            h.writes=h.writes+1
            if self.reject==key then error("setter rejected")end
            self.fields[key]=single(value)
            if self.fail_after==key then self.fail_after=nil;error("setter threw after write")end
        end
        return o
    end
    function h.array(name,items)return setmetatable(h.object(name),{__index={}})end
    function h.collection(name,items)
        local o=h.object(name);o.items=items;o.size=#items;return o
    end
    function h.controller(a,b,c)
        local data=h.object(DATA,{_DitherDistance=single(a or 10),_EnemyCheckMaxDitherDistance=single(b or 20),_DitherEnemyDistance=single(c or 5)})
        local o=h.object(CTRL,{_SettingData=data})
        for i,key in ipairs(targets)do local k=({"_DitherDistance","_EnemyCheckMaxDitherDistance","_DitherEnemyDistance"})[i];o.fields[key]=single(data.fields[k]^2)end
        return o
    end
    h.objects={h.controller(),h.controller(3.7,7.2,2.9)}
    h.list=h.collection(LIST,h.objects)
    h.owner=h.object(MANAGER,{_DissolveControllerList=h.list})
    h.managers=h.collection("System.Array",{h.owner});h.scene={}
    sdk={find_type_definition=function(name)if options.missing==name then return end;return h.types[name]end,
        to_managed_object=function(o)return o end,
        hook=function(m,pre,post)assert(m.owner==CTRL and m.name=="start()","Only start may be hooked");h.hooks[#h.hooks+1]={pre=pre,post=post}end}
    thread={get_hook_storage=function()return assert(h.stack[#h.stack])end}
    h.api=factory(h.cfg,h.status,function(k,e)h.errors[#h.errors+1]={key=k,error=tostring(e)}end)
    function h.run_start(o,inside)
        local hook=assert(h.hooks[1]);h.stack[#h.stack+1]={}
        assert(hook.pre({[2]=o})==nil)
        local d=o.fields._SettingData
        if d then for i,key in ipairs(targets)do o.fields[key]=single(d.fields[({"_DitherDistance","_EnemyCheckMaxDitherDistance","_DitherEnemyDistance"})[i]]^2)end end
        if inside then inside()end
        assert(hook.post(42)==42);assert(next(h.stack[#h.stack])==nil,"start storage must release this")
        table.remove(h.stack)
    end
    return h
end
local function values(o,a,b,c)
    assert(o.fields[targets[1]]==a,"camera threshold")
    assert(o.fields[targets[2]]==b,"combat camera threshold")
    assert(o.fields[targets[3]]==c,"enemy threshold")
end
local function vanilla(o)
    local d=o.fields._SettingData
    values(o,single(d.fields._DitherDistance^2),single(d.fields._EnemyCheckMaxDitherDistance^2),single(d.fields._DitherEnemyDistance^2))
end

test("applies all three thresholds on the initial enabled transition",function()
    local h=boot();assert(h.api.available);h.api.tick()
    for _,o in ipairs(h.objects)do values(o,0,0,0)end
    assert(h.status.stage_dissolve.applied==2 and h.status.stage_dissolve.sweeps==1 and #h.errors==0)
end)
test("steady ticks do not enumerate or call any native API",function()
    local h=boot();h.api.tick();local reads,writes,scans=h.reads,h.writes,h.scans
    for _=1,240 do h.api.tick()end
    assert(h.reads==reads and h.writes==writes and h.scans==scans and h.status.stage_dissolve.sweeps==1)
end)
test("turning the option off restores start values in all three fields",function()
    local h=boot();h.api.tick();h.cfg.disable_scenery_fade=false;h.api.tick()
    for _,o in ipairs(h.objects)do vanilla(o)end
    values(h.objects[1],100,400,25);assert(h.status.stage_dissolve.restored==2 and h.scans==2)
end)
test("restoration reads current shared settings rather than an instance snapshot",function()
    local h=boot();h.api.tick();local o=h.objects[1];local d=o.fields._SettingData
    d.fields._DitherDistance=single(10.3);d.fields._EnemyCheckMaxDitherDistance=single(20.7);d.fields._DitherEnemyDistance=single(5.9)
    h.cfg.disable_scenery_fade=false;h.api.tick();vanilla(o)
end)
test("re-enabling the option sweeps existing instances again",function()
    local h=boot();h.api.tick();h.cfg.disable_scenery_fade=false;h.api.tick();h.cfg.disable_scenery_fade=true;h.api.tick()
    for _,o in ipairs(h.objects)do values(o,0,0,0)end;assert(h.scans==3)
end)
test("Enabled off restores all thresholds and the disabled steady state stays idle",function()
    local h=boot();h.api.tick();h.cfg.enabled=false;h.api.tick();for _,o in ipairs(h.objects)do vanilla(o)end
    local reads,writes=h.reads,h.writes;h.api.tick();assert(h.reads==reads and h.writes==writes)
end)
test("initially disabled has no inventory or writes",function()
    for _,options in ipairs({{enabled=false},{active=false}})do local h=boot(options);h.api.tick();assert(h.scans==0 and h.writes==0);for _,o in ipairs(h.objects)do vanilla(o)end end
end)
test("reset restores every controller even while the option remains enabled",function()
    local h=boot();h.api.tick();h.api.reset();for _,o in ipairs(h.objects)do vanilla(o)end
    assert(h.cfg.enabled and h.cfg.disable_scenery_fade and h.status.stage_dissolve.sweeps==2)
    local reads,writes=h.reads,h.writes;h.api.tick();assert(h.reads==reads and h.writes==writes)
end)
test("new instances are applied after start without a scene scan",function()
    local h=boot();h.api.tick();local o=h.controller();local scans=h.scans
    h.run_start(o,function()vanilla(o)end);values(o,0,0,0);assert(h.scans==scans)
end)
test("nested starts use their own thread storage",function()
    local h=boot();local a,b=h.controller(),h.controller(2,4,3)
    h.run_start(a,function()h.run_start(b);values(b,0,0,0);vanilla(a)end)
    values(a,0,0,0);values(b,0,0,0)
end)
test("start while disabled or after reset keeps native thresholds",function()
    local h=boot({active=false});local o=h.controller();h.run_start(o);vanilla(o);assert(h.writes==0)
    h=boot();h.api.tick();h.api.reset();o=h.controller();local writes=h.writes;h.run_start(o);vanilla(o);assert(h.writes==writes)
end)
test("missing setting data is never zeroed and does not stop other controllers",function()
    local h=boot();local o=h.objects[1];o.fields._SettingData=nil
    h.api.tick();values(o,100,400,25);values(h.objects[2],0,0,0);assert(#h.errors==1 and h.status.stage_dissolve.applied==1)
    h.cfg.disable_scenery_fade=false;h.api.tick();values(o,100,400,25);vanilla(h.objects[2]);assert(#h.errors==2)
end)
test("missing types or fields disable only this route before registering a hook",function()
    for _,name in ipairs({CTRL,DATA,MANAGER,LIST,CTRL..":_DitherDistanceSq",CTRL..":_EnemyCheckMaxDitherDistanceSq",CTRL..":_DitherEnemyDistanceSq",CTRL..":_SettingData",DATA..":_DitherDistance",DATA..":_EnemyCheckMaxDitherDistance",DATA..":_DitherEnemyDistance",MANAGER..":_DissolveControllerList"})do
        local h=boot({missing=name});assert(not h.api.available and #h.hooks==0 and #h.errors==1);h.api.tick();h.api.reset();assert(h.writes==0 and h.scans==0)
    end
end)
test("partial apply failure reconstructs the native baseline before reporting",function()
    local h=boot();h.objects[1].fail_after=targets[2];h.api.tick();vanilla(h.objects[1]);values(h.objects[2],0,0,0);assert(#h.errors==1)
end)
test("invalid data does not make a partial threshold write",function()
    local h=boot();h.objects[1].fields._SettingData.fields._DitherEnemyDistance=0/0
    h.api.tick();values(h.objects[1],100,400,25);assert(#h.errors==1 and h.status.stage_dissolve.applied==1)
end)
test("shared UserData is not modified by apply, restore or reset",function()
    local h=boot();local data=h.objects[1].fields._SettingData
    h.api.tick();assert(data.fields._DitherDistance==10 and data.fields._EnemyCheckMaxDitherDistance==20 and data.fields._DitherEnemyDistance==5)
    h.cfg.enabled=false;h.api.tick();h.api.reset();assert(data.fields._DitherDistance==10 and data.fields._EnemyCheckMaxDitherDistance==20 and data.fields._DitherEnemyDistance==5)
end)
local function level(h,n)
    h.cfg.disable_scenery_fade=n>0;h.cfg.scenery_fade_extra=n==2
end
local function at_level(o,n)
    if n==0 then vanilla(o)else
        values(o,0,n==2 and 0 or single(o.fields._SettingData.fields._EnemyCheckMaxDitherDistance^2),0)
    end
end
for from=0,2 do for to=0,2 do
    test("level transition "..from.." to "..to.." updates each threshold",function()
        local h=boot();level(h,from);h.api.tick();for _,o in ipairs(h.objects)do at_level(o,from)end
        local scans=h.scans;level(h,to);h.api.tick()
        for _,o in ipairs(h.objects)do at_level(o,to)end
        assert(h.scans==scans+(from~=to and 1 or 0)and #h.errors==0)
    end)
end end
test("new starts apply the current level including a change during start",function()
    local h=boot({extra=false});local o=h.controller(10.3,20.7,5.9)
    h.run_start(o);at_level(o,1)
    h.run_start(o,function()h.cfg.scenery_fade_extra=true end);at_level(o,2)
    h.run_start(o,function()h.cfg.scenery_fade_extra=false end);at_level(o,1)
    h.run_start(o,function()h.cfg.enabled=false end);vanilla(o)
    assert(h.scans==0 and #h.errors==0)
end)
test("master off and reset restore the base level as well as the full level",function()
    for n=1,2 do for _,action in ipairs({"master","reset"})do
        local h=boot();level(h,n);h.api.tick()
        if action=="master"then h.cfg.enabled=false;h.api.tick()else h.api.reset()end
        for _,o in ipairs(h.objects)do vanilla(o)end
        local writes=h.writes;h.api.tick();assert(h.writes==writes and #h.errors==0)
    end end
end)
test("all managers are applied and restored",function()
    local h=boot();local extra=h.controller(11.1,21.2,6.3)
    local owner=h.object(MANAGER,{_DissolveControllerList=h.collection(LIST,{extra})})
    h.managers=h.collection("System.Array",{h.owner,owner})
    h.api.tick();values(extra,0,0,0);assert(h.status.stage_dissolve.last_sweep_controllers==3)
    h.cfg.disable_scenery_fade=false;h.api.tick();vanilla(extra)
    for _,o in ipairs(h.objects)do vanilla(o)end
    assert(h.status.stage_dissolve.applied==3 and h.status.stage_dissolve.restored==3 and #h.errors==0)
end)
test("invalid managers are skipped without writing their controllers",function()
    local h=boot();h.owner.valid=false;h.api.tick()
    assert(h.writes==0 and #h.errors==0);for _,o in ipairs(h.objects)do vanilla(o)end
    h.cfg.disable_scenery_fade=false;h.api.tick();assert(h.writes==0)
end)
test("invalid controllers are skipped in sweeps and start",function()
    local h=boot();h.objects[1].valid=false;h.api.tick()
    vanilla(h.objects[1]);values(h.objects[2],0,0,0);assert(h.writes==3 and #h.errors==0)
    h.run_start(h.objects[1]);assert(h.writes==3);vanilla(h.objects[1])
    h.cfg.disable_scenery_fade=false;h.api.tick();assert(h.writes==6);vanilla(h.objects[2])
end)

print("Stage dissolve tests passed: "..total)
