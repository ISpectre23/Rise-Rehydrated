-- Mock location APIs shared by module and coordinator tests.
local settings=require("RiseRehydrated/settings")
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/environment.lua"))()
return function(options)
    options=options or {}
    local config={environment_profiles=true,environment_transition=0,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=2,custom_fog_density=true,fog_density=.5}}}
    for key,value in pairs(options.config or {}) do config[key]=value end
    local h={cfg=options.live_cfg or settings.sanitize(config),now=0,reads=0,read_counts={},lookups=0,clock_reads=0,errors={},types={},objects={}}
    local function read(key)
        h.reads=h.reads+1
        h.read_counts[key]=(h.read_counts[key] or 0)+1
        if h.fail==key then error("injected context read failure: "..key) end
    end
    local function td(name)
        local t={fields={},methods={}}
        function t:get_field(key) h.lookups=h.lookups+1;return self.fields[key] end
        function t:get_method(key) h.lookups=h.lookups+1;return self.methods[key] end
        function t:get_parent_type() h.lookups=h.lookups+1;return self.parent end
        h.types[name]=t;return t
    end
    local function value_field(value) return {get_data=function(_,object) assert(object==nil);return value end} end
    local function instance(name,object)
        local t=td(name);t.parent=td("parent:"..name);h.objects[name]=object
        t.parent.fields._Instance={is_static=function() return true end,get_data=function(_,object)
            assert(object==nil);read("instance:"..name);return h.objects[name]
        end}
        return t
    end
    local function getter(t,key,fn)
        t.methods[key]={call=function(_,object,...)
            assert(object~=nil,"no method may be called on an absent singleton")
            read(key);return fn(object,...)
        end}
    end
    local manager=instance("snow.SnowGameManager",{status=2})
    manager.fields._CurrentStatus={get_data=function(_,object) read("status");return object.status end}
    local statuses=td("snow.SnowGameManager.StatusType")
    for name,value in pairs({Title=0,Village=1,Quest=2}) do statuses.fields[name]=value_field(value) end
    local quest=instance("snow.QuestMapManager",{map=1,switching=false})
    local village=instance("snow.VillageMapManager",{map=1,switching=false})
    getter(quest,"get_CurrentMapNo",function(o) return o.map end)
    getter(village,"getCurrentMapNo",function(o) return o.map end)
    for _,t in ipairs({quest,village}) do getter(t,"get_IsMapSwitching",function(o) return o.switching end) end
    local quest_enum=td("snow.QuestMapManager.MapNoType")
    local village_enum,village_identity=td("snow.VillageMapManager.MapNoType"),td("snow.VillageDefine.VillageNo")
    -- These enums describe different identities; keep their values separate in the mock.
    for name,value in pairs({No00=0,No01=1,Max=2,None=4294967295}) do village_enum.fields[name]=value_field(value) end
    for name,value in pairs({VillageNone=0,Village01=1,Village02=2,Max=2}) do village_identity.fields[name]=value_field(value) end
    local index=0
    for _,map in ipairs(settings.environment_maps) do
        if map.kind=="quest" then quest_enum.fields[map.enum]=value_field(index);index=index+1
        end
    end
    local player=instance("snow.player.PlayerManager",{area=3})
    local area=instance("snow.VillageAreaManager",{area=2,village=1,changing=false})
    getter(player,"getMasterPlayerAreaNo",function(o) return o.area end)
    getter(area,"getCurrentAreaNo",function(o) return o.area end)
    getter(area,"get_CurrentVillageNo",function(o) return o.village end)
    area.fields._IsChangingVillage={get_data=function(_,object) read("_IsChangingVillage");return object.changing end}
    local stage=instance("snow.stage.StageManager",{clocks={{hour=12,minute=30,second=0}}})
    getter(stage,"getStageTimeChangeCount",function(o) return o.count or #o.clocks end)
    getter(stage,"getStageTimeChange",function(o,i) assert(math.type(i)=="integer" and i>=0);return o.clocks[i+1] end)
    local clock=td("snow.stage.StageTimeChange")
    for key,name in pairs({_CurrentTimeHour="hour",_CurrentTimeMinute="minute",_CurrentTimeSeconds="second"}) do
        clock.fields[key]={get_data=function(_,object) read(key);return object[name] end}
    end
    if options.missing then
        for name,key in pairs(options.missing) do
            if key==true then h.types[name]=nil else h.types[name].fields[key]=nil;h.types[name].methods[key]=nil end
        end
    end
    sdk={find_type_definition=function(name) h.lookups=h.lookups+1;return h.types[name] end,
        hook=function() error("context detection must not install hooks") end,
        get_primary_camera=function() error("context detection must not discover scene objects") end}
    json={load_file=function() return options.area_history end,dump_file=function(_,value) h.saved_areas=value;return true end}
    local previous_areas=package.loaded["RiseRehydrated/environment_areas"]
    if options.mock_areas then
        package.loaded["RiseRehydrated/environment_areas"]=function()
            return {view={maps={}},tick=function() end,
                observe=function(value) h.area_observations=(h.area_observations or 0)+1;h.area_context=value end,
                scan=function(value) h.area_scans=(h.area_scans or 0)+1;h.area_scan_context=value end,
                save=function() h.area_saves=(h.area_saves or 0)+1;return true end}
        end
    end
    h.api=factory(h.cfg,options.fail or function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end,function()
        h.clock_reads=h.clock_reads+1;return options.clock and options.clock() or h.now
    end)
    if options.mock_areas then package.loaded["RiseRehydrated/environment_areas"]=previous_areas end
    h.e=h.api.effective;h.view=h.api.view
    function h.tick(delta) h.now=h.now+(delta or 0);h.api.tick() end
    function h.change(key,value)
        if settings.change(h.cfg,key,value) then h.api.changed(key) end
    end
    function h.rules(value) h.change("environment_rules",value) end
    h.game=h.objects["snow.SnowGameManager"]
    h.quest=h.objects["snow.QuestMapManager"];h.village=h.objects["snow.VillageMapManager"]
    h.player=h.objects["snow.player.PlayerManager"];h.area=h.objects["snow.VillageAreaManager"]
    h.stage=h.objects["snow.stage.StageManager"]
    return h
end
