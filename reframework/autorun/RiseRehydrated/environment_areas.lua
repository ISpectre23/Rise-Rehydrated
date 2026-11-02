-- Area history --------------------------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type=managed.get_address,managed.get_type_definition
return function(fail)
    local settings=require("RiseRehydrated/settings")
    local FILE="RiseRehydrated/areas.json"
    local api={view={maps={}}}
    local view=api.view
    local known,dirty,frames={},false,0
    local function valid_area(value)
        if type(value)~="number" and type(value)~="string" then return nil end
        local number=tonumber(value)
        if not settings.finite(number) or number%1~=0 or number<0 or number>15 then return nil end
        local id=tostring(math.tointeger(number))
        return (type(value)=="number" or id==value) and id or nil
    end
    local function clean(input)
        local out={}
        if type(input)~="table" then return out end
        for map,areas in pairs(input) do
            if settings.environment_map(map) and type(areas)=="table" then
                local values={}
                for value,present in pairs(areas) do
                    local id=valid_area(value)
                    if id and present==true then values[id]=true end
                end
                if next(values) then out[map]=values end
            end
        end
        return out
    end
    local function publish(map)
        local values={}
        for id in pairs(known[map] or {}) do values[#values+1]=id end
        table.sort(values,function(a,b) return tonumber(a)<tonumber(b) end)
        local entry={ids={"*"},labels={"All areas"},indices={["*"]=1}}
        for _,id in ipairs(values) do
            entry.ids[#entry.ids+1]=id;entry.labels[#entry.labels+1]="Area "..id;entry.indices[id]=#entry.ids
        end
        view.maps[map]=entry
    end
    known=require("RiseRehydrated/persistence").load("areas",clean,function(key,err)
        view.error="The area history could not be loaded or saved. Your rules still work. Check the REFramework log."
        fail(key,err)
    end)
    for map in pairs(known) do publish(map) end
    local function remember(map,values)
        if not settings.environment_map(map) then return end
        local areas=known[map] or {};local changed=false
        for value,present in pairs(values) do
            local id=valid_area(value)
            if id and present==true and not areas[id] then areas[id]=true;changed=true end
        end
        if changed then known[map]=areas;publish(map);dirty=true end
    end
    function api.observe(context)
        local id=context and valid_area(context.area)
        if id then remember(context.map,{[id]=true}) end
    end
    function api.save()
        if not dirty then return true end
        local success,result=pcall(json.dump_file,FILE,clean(known))
        if not success or result==false then
            view.error="The area history could not be saved. Your rules still work. Check the REFramework log and press Discover map areas to retry."
            fail("Save area history",result);return false
        end
        dirty=false;frames=0;view.error=nil;return true
    end
    function api.tick()
        if dirty then frames=frames+1;if frames>=120 then frames=0;api.save() end end
    end

    -- Discovery bindings ----------------------------------------------------
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function field(t,name) return t and t:get_field(name) end
    local function singleton(t)
        local parent=t and t:get_parent_type();local value=field(parent,"_Instance")
        return value and value:is_static() and value or nil
    end
    local function typed(object,definition)
        return object and definition and get_type(object):is_a(definition)
    end
    local quest,village,scene,zone,array,folder={},{},{},{},{},{}
    local initialized,problem=pcall(function()
        local map=td("snow.QuestMapManager")
        quest={instance=singleton(map),current=method(map,"get_CurrentMapNo"),switching=method(map,"get_IsMapSwitching"),
            root=method(map,"getCurrentMapFolder"),values={}}
        local manager=td("snow.VillageAreaManager")
        local village_map=td("snow.VillageMapManager")
        village={instance=singleton(manager),current=method(manager,"get_CurrentVillageNo"),
            map_instance=singleton(village_map),switching=method(village_map,"get_IsMapSwitching"),
            include=method(manager,"isIncludeArea"),values={},areas={}}
        local map_enum,village_enum=td("snow.QuestMapManager.MapNoType"),td("snow.VillageDefine.VillageNo")
        for _,entry in ipairs(settings.environment_maps) do
            local enum=entry.kind=="quest" and map_enum or village_enum
            local value=field(enum,entry.enum);value=value and value:get_data(nil)
            if settings.finite(value) then (entry.kind=="quest" and quest or village).values[entry.id]=value end
        end
        local area_enum=td("snow.VillageAreaManager.VillageAreaType")
        for _,name in ipairs({"V01_A00","V01_A01","V01_A02","V01_A03","V01_A04","A05","V02_A06","V02_A07"}) do
            local value=field(area_enum,name);value=value and value:get_data(nil)
            if valid_area(value) then village.areas[#village.areas+1]=math.tointeger(value) end
        end
        local zone_type=td("snow.AreaChangeZone")
        zone={definition=zone_type,number=field(zone_type,"_areaNo"),
            runtime=zone_type and type(zone_type.get_runtime_type)=="function" and zone_type:get_runtime_type(),object=method(td("via.Component"),"get_GameObject()")}
        scene={current=method(td("via.SceneManager"),"get_CurrentScene()"),find=method(td("via.Scene"),"findComponents(System.Type)")}
        local array_type=td("System.Array")
        array={definition=array_type,length=method(array_type,"get_Length()"),item=method(array_type,"GetValue(System.Int32)")}
        local folder_type=td("via.Folder")
        folder={definition=folder_type,parent=method(folder_type,"get_Parent()"),of=method(td("via.GameObject"),"get_Folder()")}
    end)
    if not initialized then view.discovery_note="Area discovery is unavailable. Visit areas to add them to the list.";fail("Area discovery metadata",problem) end

    -- Map area discovery ----------------------------------------------------
    local function village_ready(object,map)
        local manager=village.map_instance:get_data(nil)
        return object and manager and village.instance:get_data(nil)==object
            and village.switching:call(manager)==false and village.current:call(object)==village.values[map]
    end
    local function quest_ready(object,map)
        return object and quest.switching:call(object)==false and quest.current:call(object)==quest.values[map]
    end
    local function scan_village(context)
        if not village.instance or not village.current or not village.map_instance or not village.switching
            or not village.include or not village.values[context.map] then return end
        local object=village.instance:get_data(nil)
        if not village_ready(object,context.map) then return end
        local found={}
        -- Village membership includes unloaded areas; use only regular area constants.
        for _,value in ipairs(village.areas) do
            if village.include:call(nil,village.values[context.map],value)==true then found[tostring(value)]=true end
        end
        if village_ready(object,context.map) then return found end
    end
    local function scan_quest(context)
        if not quest.instance or not quest.current or not quest.switching or not quest.root or not quest.values[context.map]
            or not scene.current or not scene.current:is_static() or not scene.find or not zone.definition or not zone.number or not zone.runtime
            or not zone.object or not array.definition or not folder.definition or not folder.parent or not folder.of then return end
        local manager=quest.instance:get_data(nil)
        if not quest_ready(manager,context.map) then return end
        local root=quest.root:call(manager)
        if not typed(root,folder.definition) then return end
        local current=scene.current:call(nil)
        if not current then return end
        local components=scene.find:call(current,zone.runtime)
        if not typed(components,array.definition) then return end
        local count
        if type(components.get_size)=="function" then count=components:get_size()
        elseif array.length then count=array.length:call(components) end
        if not settings.finite(count) or count%1~=0 or count<0 or count>4096 then error("Area inventory length is invalid or exceeds 4096") end
        if type(components.get_element)~="function" and not array.item then return end
        local scope,root_id={},get_address(root)
        local function belongs(object)
            local parent=folder.of:call(object);local trail,inside={},false
            -- Reuse folder checks during this scan; stop after 64 parents to avoid endless chains.
            for _=1,64 do
                if not typed(parent,folder.definition) then break end
                local address=get_address(parent)
                if address==root_id then inside=true;break end
                if scope[address]~=nil then inside=scope[address];break end
                trail[#trail+1]=address;parent=folder.parent:call(parent)
            end
            for _,address in ipairs(trail) do scope[address]=inside end
            return inside
        end
        local found={}
        for i=0,math.tointeger(count)-1 do
            local component
            if type(components.get_element)=="function" then component=components:get_element(i)
            else component=array.item:call(components,i) end
            if typed(component,zone.definition) then
                local object=zone.object:call(component)
                if object and belongs(object) then
                    local id=valid_area(zone.number:get_data(component))
                    if id then found[id]=true end
                end
            end
        end
        -- Discard results if travel changed the map, root folder or scene during the scan.
        if quest_ready(manager,context.map) then
            local next_root,next_scene=quest.root:call(manager),scene.current:call(nil)
            if typed(next_root,folder.definition) and get_address(next_root)==root_id
                and next_scene and get_address(next_scene)==get_address(current) then return found end
        end
    end
    function api.scan(context)
        api.observe(context)
        if not initialized or not context or not settings.environment_map(context.map) then return end
        local success,result=pcall(function()
            if settings.environment_map(context.map).kind=="village" then return scan_village(context) end
            return scan_quest(context)
        end)
        if not success then
            view.error="Area discovery failed. Previously detected areas remain available. Press Discover map areas to retry."
            fail("Discover map areas",result);return
        end
        view.error=nil
        if result then
            remember(context.map,result)
            view.discovery_note=not next(result) and "No additional areas were found in the loaded scene. Visit areas to add them to the list." or nil
        else view.discovery_note="No area inventory is available for this scene. Visit areas to add them to the list." end
        api.save()
    end
    return api
end
