-- Scale identified Blink_Intensity submissions, leaving the native cache intact.
-- Discovery is periodic; no per-object lateUpdate hook or duplicate material pass.
return function(cfg,status,fail)
    local api={available=false}
    local info={updates=0,overrides=0,refreshes=0,scans=0,tracked=0}
    status.gather_glow=info
    local stopped=false
    local records,groups,bypass={},{},{}
    local frame,next_scan,scene_id,last_factor=0,0,nil,nil
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function field(t,name) return t and t:get_field(name) end
    local function typed(object,t) return object and t and object:get_type_definition():is_a(t) end
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<math.huge end
    local function single(value) return string.unpack("f",string.pack("f",value))+0.0 end
    local function factor()
        local value=cfg.gather_glow_intensity
        if not stopped and cfg.enabled and cfg.custom_gather_glow and finite(value) and value>=0 and value<1 then return value end
    end
    local function problem(key,err) info.error=tostring(err);fail(key,err) end
    local ctrl=td("snow.stage.props.PopMaterialController")
    local setting=td("snow.stage.props.PopMaterialControlSettingData")
    local group_type=td("snow.stage.StageDef.MaterialParamGroup")
    local start=method(ctrl,"start()")
    local old,data,list,num=field(ctrl,"_OldIntensity"),field(ctrl,"_CtrlSettingData"),field(ctrl,"_ParamGroupList"),field(ctrl,"_GroupNum")
    local names=field(setting,"_ControlParameterNameList")
    local strings=td("System.Collections.Generic.List`1<System.String>")
    local name_count,name_item=method(strings,"get_Count()"),method(strings,"get_Item(System.Int32)")
    local list_type=td("System.Collections.Generic.List`1<snow.stage.StageDef.MaterialParamGroup>")
    local count,item=method(list_type,"get_Count()"),method(list_type,"get_Item(System.Int32)")
    local set=method(group_type,"setParam(System.Single)")
    local params=field(group_type,"<ParamNum>k__BackingField")
    local scene_get=method(td("via.SceneManager"),"get_CurrentScene()")
    local find=method(td("via.Scene"),"findComponents(System.Type)")
    local rt=ctrl and ctrl:get_runtime_type()
    local array_type=td("System.Array")
    local array_length=method(array_type,"get_Length()")
    local array_item=method(array_type,"GetValue(System.Int32)")
    local function inventory(array)
        local live={}
        if not array then return live end
        if not typed(array,array_type) then error("Gathering inventory is not a managed array") end
        -- Some Lua wrappers expose REManagedObject without SystemArray helpers.
        -- Keep the fast helpers when present; use the verified game API otherwise.
        local size
        if type(array.get_size)=="function" then size=array:get_size()
        elseif array_length then size=array_length:call(array)
        else error("Gathering array length API unavailable") end
        if not finite(size) or size<0 or size>8192 or size~=math.floor(size) then
            error("Gathering inventory length is invalid or exceeds 8192")
        end
        size=math.tointeger(size)
        if size==0 then return live end
        local elements
        if type(array.get_elements)=="function" then elements=array:get_elements() end
        local bulk=type(elements)=="table"
        if not bulk and not array_item then error("Gathering array element API unavailable") end
        for i=0,size-1 do
            local object
            if bulk then object=elements[i+1]
            else object=array_item:call(array,i) end
            if typed(object,ctrl) then live[object:get_address()]=object end
        end
        return live
    end
    local function release(key,entry)
        for _,group in ipairs(entry.groups) do
            groups[group.address]=nil;group.object:release()
        end
        entry.object:release();records[key]=nil;info.tracked=info.tracked-1
    end
    -- SDK calls re-enter the hook. Suppress only this thread's manual refreshes.
    local function write(group,value)
        local id=thread.get_id();bypass[id]=(bypass[id] or 0)+1
        local ok,err=pcall(function() set:call(group.object,value+0.0) end)
        bypass[id]=bypass[id]-1;if bypass[id]==0 then bypass[id]=nil end
        if not ok then error(err) end
        info.refreshes=info.refreshes+1
    end
    local function restore(key,entry)
        local ok,err=pcall(function()
            for _,group in ipairs(entry.groups) do
                if group.last~=nil then write(group,group.before);group.last=nil end
            end
        end)
        if ok then release(key,entry) else problem("Restore gathering glow",err) end
        return ok
    end
    local function selected(object)
        local config=data:get_data(object)
        if not typed(config,setting) then return end
        local controls=names:get_data(config)
        if not typed(controls,strings) or name_count:call(controls)~=1 or name_item:call(controls,0)~="Blink_Intensity" then return end
        local material_list=list:get_data(object)
        if not typed(material_list,list_type) then return end
        local n=count:call(material_list)
        if not finite(n) or n<1 or n>128 or n~=math.floor(n) or num:get_data(object)~=n then return end
        local found,unique={},{}
        for i=0,n-1 do
            local object=item:call(material_list,i)
            if not typed(object,group_type) then return end
            local size=params:get_data(object)
            if not finite(size) or size<0 or size>128 or size~=math.floor(size) then return end
            local address=object:get_address()
            if unique[address] then return end
            unique[address]=true;found[#found+1]=object
        end
        return found
    end
    local function same(entry,found)
        if not found or #entry.groups~=#found then return false end
        for i,object in ipairs(found) do if entry.groups[i].address~=object:get_address() then return false end end
        return true
    end
    local function refresh(entry,value)
        for _,group in ipairs(entry.groups) do
            local target=group.before and single(group.before*value)
            if target and target~=group.last and (group.last~=nil or target~=group.before) then
                -- Keep ownership if a setter writes and then raises.
                group.last=target;write(group,target)
            end
        end
        entry.factor=value
    end
    function api.tick()
        frame=frame+1
        if not api.available then return end
        local value=factor()
        if not value and next(records)==nil then last_factor=nil;return end
        local ok,err=pcall(function()
            local scene=scene_get:call(nil)
            local address=scene and scene:get_address()
            if address==scene_id and value==last_factor and frame<next_scan then return end
            -- Throttle failed inventories too; a changed option still retries immediately.
            info.scans=info.scans+1;scene_id=address;next_scan=frame+120;last_factor=value
            for key,entry in pairs(records) do if entry.scene~=address then release(key,entry) end end
            local live=inventory(scene and find:call(scene,rt))
            -- Prove liveness before touching retained rendering objects.
            for key,entry in pairs(records) do
                if not live[key] then release(key,entry)
                elseif not value then
                    if same(entry,selected(live[key])) then restore(key,entry)
                    else release(key,entry) end
                end
            end
            if not value then return end
            for key,object in pairs(live) do
                local found=selected(object)
                local entry=records[key]
                if entry and not same(entry,found) then
                    -- A different binding may now control another material parameter.
                    -- Do not write through that obsolete binding during cleanup.
                    release(key,entry);entry=nil
                end
                if found and not entry then
                    local before=old:get_data(object)
                    local available=finite(before) and before>=0 and before<=1 and info.tracked<512
                    for _,object in ipairs(found) do if groups[object:get_address()] then available=false end end
                    if available then
                        entry={object=object,groups={},scene=address}
                        object:add_ref();records[key]=entry;info.tracked=info.tracked+1
                        for _,object in ipairs(found) do
                            local group={object=object,address=object:get_address(),before=before}
                            object:add_ref();entry.groups[#entry.groups+1]=group;groups[group.address]=group
                        end
                    end
                end
                if entry and entry.factor~=value then
                    local changed,write_error=pcall(function() refresh(entry,value) end)
                    if not changed then restore(key,entry);problem("Refresh gathering glow",write_error) end
                end
            end
        end)
        if not ok then problem("Update gathering glow",err);next_scan=frame+120 end
    end
    function api.reset() stopped=true;next_scan=0;api.tick() end
    if not thread or not thread.get_id or not sdk.to_int64 or not sdk.to_float or not sdk.float_to_ptr
        or not start or not old or not data or not list or not num or not names or not name_count or not name_item
        or not count or not item or not set or not params or not scene_get or not scene_get:is_static()
        or not find or not rt or not array_type then return api end
    local armed=false
    local ok,err=pcall(function()
        sdk.hook(set,function(args)
            if not armed or next(records)==nil then return end
            -- An integer-address lookup identifies an already checked, retained group.
            -- No object conversion, reflection or material enumeration on this path.
            local group=groups[sdk.to_int64(args[2])]
            if not group or bypass[thread.get_id()] then return end
            local before=sdk.to_float(args[3])
            if not finite(before) or before<0 or before>1 then group.before=nil;group.last=nil;return end
            group.before=before;info.updates=info.updates+1
            local value=factor()
            if not value then group.last=nil;return end
            local target=single(before*value)
            args[3]=sdk.float_to_ptr(target)
            group.last=target;info.overrides=info.overrides+1
        end,function(retval) return retval end)
        sdk.hook(start,function() end,function(retval)
            if armed and factor() then next_scan=0 end
            return retval
        end)
    end)
    if ok then api.available=true;armed=true else problem("Install gathering glow",err) end
    return api
end
