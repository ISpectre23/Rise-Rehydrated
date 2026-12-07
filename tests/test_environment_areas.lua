-- Test helpers --------------------------------------------------------------
local settings=require("RiseRehydrated/settings")
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/environment_areas.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS environment areas: "..name) end
local function boot(options)
    options=options or {}
    local h={types={},reads=0,lookups=0,finds=0,parents=0,writes=0,errors={}}
    local function td(name)
        local t={fields={},methods={}}
        function t:get_field(key) h.lookups=h.lookups+1;return self.fields[key] end
        function t:get_method(key) h.lookups=h.lookups+1;return self.methods[key] end
        function t:get_parent_type() return self.parent end
        function t:get_runtime_type() return self end
        function t:is_a(other) return self==other end
        h.types[name]=t;return t
    end
    local serial=0
    local function object(t,values)
        serial=serial+1;values=values or {};values.address=serial;values.definition=t
        function values:get_type_definition() return self.definition end
        function values:get_address() return self.address end
        return values
    end
    local function method(t,name,fn,static)
        t.methods[name]={is_static=function() return static==true end,call=function(_,obj,...)
            h.reads=h.reads+1;return fn(obj,...)
        end}
    end
    local function field(t,name,key)
        t.fields[name]={get_data=function(_,obj) h.reads=h.reads+1;return obj[key or name] end}
    end
    local function singleton(t,obj)
        t.parent=td("Parent:"..tostring(obj.address))
        t.parent.fields._Instance={object=obj,is_static=function() return true end,get_data=function(self,value)
            assert(value==nil);h.reads=h.reads+1;return self.object
        end}
    end
    local folder,go,component,array=td("via.Folder"),td("via.GameObject"),td("via.Component"),td("System.Array")
    local zone=td("snow.AreaChangeZone");field(zone,"_areaNo","area")
    method(folder,"get_Parent()",function(o) h.parents=h.parents+1;return o.parent end)
    method(go,"get_Folder()",function(o) return o.folder end)
    method(component,"get_GameObject()",function(o) return o.object end)
    h.root=object(folder);h.other=object(folder);h.child=object(folder,{parent=h.root})
    local quest=td("snow.QuestMapManager");h.quest=object(quest,{map=1,switching=false,root=h.root});singleton(quest,h.quest)
    method(quest,"get_CurrentMapNo",function(o) return o.map end)
    method(quest,"get_IsMapSwitching",function(o) return o.switching end)
    method(quest,"getCurrentMapFolder",function(o) return o.root end)
    local map=td("snow.VillageMapManager");h.village_map=object(map,{switching=false});singleton(map,h.village_map)
    method(map,"get_IsMapSwitching",function(o) return o.switching end)
    local village=td("snow.VillageAreaManager");h.village=object(village,{village=1,changing=false});singleton(village,h.village)
    method(village,"get_CurrentVillageNo",function(o) return o.village end);field(village,"_IsChangingVillage","changing")
    method(village,"isIncludeArea",function(o,village_no,area)
        assert(o==nil and math.type(area)=="integer")
        if h.during_membership then h.during_membership() end
        return village_no==1 and area<=5 or village_no==2 and area>=5 and area<=7
    end,true)
    local qe,ve,ae=td("snow.QuestMapManager.MapNoType"),td("snow.VillageDefine.VillageNo"),td("snow.VillageAreaManager.VillageAreaType")
    local index=0
    local function constant(t,name,value) t.fields[name]={get_data=function(_,o) assert(o==nil);return value end} end
    for _,map in ipairs(settings.environment_maps) do
        if map.kind=="quest" then constant(qe,map.enum,index);index=index+1
        else constant(ve,map.enum,tonumber(map.id:sub(2))) end
    end
    for i,name in ipairs({"V01_A00","V01_A01","V01_A02","V01_A03","V01_A04","A05","V02_A06","V02_A07"}) do constant(ae,name,i-1) end
    local scene,scenes=td("via.Scene"),td("via.SceneManager");h.scene=object(scene)
    method(scenes,"get_CurrentScene()",function(o) assert(o==nil);return h.scene end,true)
    h.components={}
    function h.add(area,parent,wrong)
        local o=object(go,{folder=parent or h.child})
        local c=object(wrong and go or zone,{area=area,object=o});h.components[#h.components+1]=c;return c
    end
    h.add(0);h.add(3);h.add(12);h.add(12);h.add(15,h.other);h.add(-1);h.add(16);h.add(1,nil,true)
    method(scene,"findComponents(System.Type)",function(o,t)
        assert(o==h.scene and t==zone);h.finds=h.finds+1
        if h.fail_scan then error("injected inventory error") end
        local result=object(array,{items=h.components,size=h.size or #h.components})
        if not options.plain_array then
            function result:get_size() return self.size end
            function result:get_element(i) assert(math.type(i)=="integer");return self.items[i+1] end
        end
        return result
    end)
    method(array,"get_Length()",function(o) return o.size end)
    method(array,"GetValue(System.Int32)",function(o,i) assert(math.type(i)=="integer");return o.items[i+1] end)
    if options.missing then
        for name,key in pairs(options.missing) do
            if key==true then h.types[name]=nil else h.types[name].fields[key]=nil;h.types[name].methods[key]=nil end
        end
    end
    sdk={find_type_definition=function(name) h.lookups=h.lookups+1;return h.types[name] end,
        hook=function() error("area discovery must not install hooks") end}
    json={load_file=function(name)
        if name=="RiseRehydrated_Areas.json" then return options.legacy end
        assert(name=="RiseRehydrated/areas.json");if options.load_fail then error("injected load error") end;return h.saved or options.history
    end,
        dump_file=function(name,values)
            assert(name=="RiseRehydrated/areas.json");h.writes=h.writes+1
            if h.save_fail then return false end
            h.saved=values;return true
        end}
    h.api=factory(function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end);h.view=h.api.view
    function h.scan(map,area) h.api.scan({map=map or "m01",area=area or "3"}) end
    return h
end

-- Behavior checks -----------------------------------------------------------
test("empty history shows no invented areas and performs no native reads",function()
    local h=boot();assert(next(h.view.maps)==nil and h.reads==0)
    for _=1,300 do h.api.tick() end;assert(h.reads==0 and h.finds==0 and h.writes==0)
end)
test("history sanitation rejects unknown maps, malformed IDs, duplicates and false values",function()
    local h=boot({history={m01={["3"]=true,["03"]=true,["4.0"]=true,["16"]=true,["2"]=false,[true]=true},m99={["1"]=true},v02={["7"]=true}}})
    assert(#h.view.maps.m01.ids==2 and h.view.maps.m01.ids[2]=="3" and not h.view.maps.m99)
    assert(h.view.maps.v02.ids[2]=="7" and h.reads==0)
end)
test("existing context observations add verified IDs with no native calls or immediate writes",function()
    local h=boot();h.api.observe({map="m01",area="12"});h.api.observe({map="m01",area="3"})
    assert(h.view.maps.m01.ids[2]=="3" and h.view.maps.m01.ids[3]=="12" and h.reads==0 and h.writes==0)
    local entry=h.view.maps.m01;h.api.observe({map="m01",area="3"});assert(h.view.maps.m01==entry)
end)
test("an explicit quest scan scopes area sensors to the current map root",function()
    local h=boot();h.scan();local ids=h.view.maps.m01.ids
    assert(#ids==4 and ids[2]=="0" and ids[3]=="3" and ids[4]=="12")
    assert(h.finds==1 and h.saved.m01["12"] and not h.saved.m01["15"])
end)
test("managed arrays without SystemArray helpers use cached Length and GetValue methods",function()
    local h=boot({plain_array=true});h.scan()
    assert(h.finds==1 and #h.view.maps.m01.ids==4 and not h.view.error)
end)
test("folder membership is cached within a scan and metadata lookups never repeat",function()
    local h=boot();local lookups=h.lookups;h.scan()
    assert(h.parents==2 and h.lookups==lookups)
    h.scan();assert(h.lookups==lookups and h.finds==2)
end)
test("quest scans do not run for a mismatched or switching map",function()
    local h=boot();h.quest.map=3;h.scan();assert(h.finds==0 and #h.view.maps.m01.ids==2)
    h.quest.map=1;h.quest.switching=true;h.scan();assert(h.finds==0)
end)
test("a root change during discovery discards candidates and keeps only observed history",function()
    local h=boot();local getter=h.types["snow.AreaChangeZone"].fields._areaNo
    local old=getter.get_data;getter.get_data=function(self,o) h.quest.root=h.other;return old(self,o) end
    h.scan();assert(#h.view.maps.m01.ids==2 and h.view.maps.m01.ids[2]=="3")
end)
test("village membership gives separate regular areas and the shared training area",function()
    local h=boot();h.scan("v01","0");local first=h.view.maps.v01
    assert(#first.ids==7 and first.ids[2]=="0" and first.ids[7]=="5")
    h.village.village=2;h.scan("v02","6");local second=h.view.maps.v02
    assert(#second.ids==4 and second.ids[2]=="5" and second.ids[3]=="6" and second.ids[4]=="7")
    assert(h.finds==0 and h.view.maps.v01==first)
end)
test("village transitions cannot add another village's regular areas",function()
    local h=boot();h.village_map.switching=true;h.scan("v01","2")
    assert(#h.view.maps.v01.ids==2 and h.view.maps.v01.ids[2]=="2")
    h.village_map.switching=false;h.village.village=2;h.scan("v01","2");assert(#h.view.maps.v01.ids==2)
end)
test("failed discovery retains previous areas and can be retried",function()
    local h=boot({history={m01={["7"]=true}}});h.fail_scan=true;h.scan()
    assert(h.view.error and h.view.maps.m01.indices["7"] and h.view.maps.m01.indices["3"] and #h.errors==1)
    h.fail_scan=false;h.scan();assert(not h.view.error and h.saved.m01["7"] and h.saved.m01["12"])
end)
test("oversized or invalid inventories never enumerate candidates",function()
    for _,size in ipairs({4097,-1,2.5,0/0}) do
        local h=boot();h.size=size;h.scan();assert(h.view.error and #h.view.maps.m01.ids==2)
    end
end)
test("unavailable discovery APIs leave observed areas usable",function()
    local h=boot({missing={["snow.AreaChangeZone"]=true}});h.scan()
    assert(not h.view.error and h.view.discovery_note and #h.view.maps.m01.ids==2 and h.finds==0)
end)
test("new history saves after a bounded delay and stops saving when clean",function()
    local h=boot();h.api.observe({map="m01",area="3"})
    for _=1,119 do h.api.tick() end;assert(h.writes==0)
    h.api.tick();assert(h.writes==1 and h.saved.m01["3"])
    for _=1,300 do h.api.tick() end;assert(h.writes==1 and h.reads==0)
end)
test("save failures preserve pending history and retry without native discovery",function()
    local h=boot();h.api.observe({map="m01",area="3"});h.save_fail=true
    assert(not h.api.save() and h.view.error)
    h.save_fail=false;assert(h.api.save() and not h.view.error and h.saved.m01["3"] and h.reads==0)
end)
test("invalid context IDs never become selectable or trigger history writes",function()
    local h=boot()
    for _,value in ipairs({"03","3.0","16","-1",true,{},0/0}) do h.api.observe({map="m01",area=value}) end
    h.api.observe({map="m99",area="3"});h.api.save();assert(next(h.view.maps)==nil and h.writes==0)
end)
test("area history roundtrips independently of config and preset choices",function()
    local h=boot();h.scan();h.village.village=2;h.scan("v02","7")
    local saved=h.saved;local reloaded=boot({history=saved})
    assert(reloaded.view.maps.m01.indices["12"] and reloaded.view.maps.v02.indices["7"] and reloaded.finds==0 and reloaded.reads==0)
end)
test("old area lists import each map separately without running native discovery",function()
    local old={v01={["2"]=true},v02={["6"]=true},m31={["3"]=true,["16"]=true}}
    local h=boot({legacy=old})
    assert(h.view.maps.v01.ids[2]=="2" and h.view.maps.v02.ids[2]=="6" and h.view.maps.m31.ids[2]=="3")
    assert(h.writes==1 and h.finds==0 and h.saved.m31["16"]==nil and old.m31["16"]==true)
    for _=1,240 do h.api.tick() end;assert(h.writes==1 and h.finds==0)
end)
test("area discovery works after arrival while the village-change flag remains set",function()
    local h=boot();h.village.changing=true;h.village.village=2;h.scan("v02","6")
    assert(h.view.maps.v02.indices["5"] and h.view.maps.v02.indices["6"] and h.view.maps.v02.indices["7"])
    assert(not h.view.maps.v02.indices["0"] and not h.view.discovery_note and #h.errors==0)
    h.village.village=1;h.scan("v01","0")
    assert(h.view.maps.v01.indices["0"] and h.view.maps.v01.indices["5"] and not h.view.maps.v01.indices["6"])
end)
test("actual village map loading suspends membership discovery independently of the change flag",function()
    local h=boot();h.village.changing=false;h.village_map.switching=true;h.scan("v01","2")
    assert(#h.view.maps.v01.ids==2 and h.view.maps.v01.indices["2"] and h.view.discovery_note)
    h.village_map.switching=false;h.village.changing=true;h.scan("v01","2")
    assert(#h.view.maps.v01.ids==7 and not h.view.discovery_note)
end)
test("missing village loading metadata keeps observations without inventing membership",function()
    for _,missing in ipairs({{["snow.VillageMapManager"]=true},{["snow.VillageMapManager"]="get_IsMapSwitching"}}) do
        local h=boot({missing=missing});h.scan("v01","2")
        assert(#h.view.maps.v01.ids==2 and h.view.maps.v01.indices["2"] and h.view.discovery_note and #h.errors==0)
    end
end)

test("village discovery discards membership when loading, identity or instance changes during a scan",function()
    for _,mode in ipairs({"loading","identity","replacement"}) do
        local h=boot()
        h.during_membership=function()
            h.during_membership=nil
            if mode=="loading" then h.village_map.switching=true
            elseif mode=="identity" then h.village.village=2
            else h.types["snow.VillageAreaManager"].parent.fields._Instance.object={} end
        end
        h.scan("v01","2")
        assert(#h.view.maps.v01.ids==2 and h.view.maps.v01.indices["2"] and h.view.discovery_note,mode)
        assert(#h.errors==0,mode)
    end
end)

print(count.." environment area tests passed (mock host; scene discovery needs in-game validation).")
