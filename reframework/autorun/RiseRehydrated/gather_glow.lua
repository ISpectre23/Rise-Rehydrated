-- Bindings and tracked objects ----------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type=managed.get_address,managed.get_type_definition
return function(cfg,status,fail,clock)
    local api={available=false}
    local info={updates=0,overrides=0,refreshes=0,scans=0,tracked=0,pending=0}
    status.gather_glow=info
    local stopped=false
    local job,installed
    -- Strong Lua references keep borrowed controllers and groups alive.
    local records,groups,bypass={},{},{}
    local scene_id,last_factor,scan_requested
    local scans=require("RiseRehydrated/interval")(2,clock)
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function field(t,name) return t and t:get_field(name) end
    local function typed(object,t) return object and t and get_type(object):is_a(t) end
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
    local valid=method(td("via.Component"),"get_Valid()")
    local array_type=td("System.Array")
    local array_length=method(array_type,"get_Length()")
    local array_item=method(array_type,"GetValue(System.Int32)")
    local function inventory(array)
        local live={}
        if not array then return live end
        if not typed(array,array_type) then error("Gathering inventory is not a managed array") end
        -- Array wrappers may lack SystemArray helpers; fall back to the game API.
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
            if typed(object,ctrl) then live[get_address(object)]=object end
        end
        return live
    end

    -- Material selection and restoration ------------------------------------
    local function forget(key,entry)
        for _,group in ipairs(entry.groups) do
            groups[group.address]=nil
        end
        records[key]=nil;info.tracked=info.tracked-1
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
        if ok then forget(key,entry) else problem("Restore gathering glow",err) end
        return ok
    end
    -- Only track groups whose sole material control is Blink_Intensity.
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
            local address=get_address(object)
            if unique[address] then return end
            unique[address]=true;found[#found+1]=object
        end
        return found
    end
    local function same(entry,found)
        if not found or #entry.groups~=#found then return false end
        for i,object in ipairs(found) do if entry.groups[i].address~=get_address(object) then return false end end
        return true
    end
    local function refresh(entry,value)
        for _,group in ipairs(entry.groups) do
            local target=group.before and single(group.before*value)
            if target and target~=group.last and (group.last~=nil or target~=group.before) then
                -- Record the target first in case the setter changes the value before throwing.
                group.last=target;write(group,target)
            end
        end
        entry.factor=value
    end

    -- Discovery and refresh -------------------------------------------------
    local queue,head,tail={},1,0
    local RECHECKS_PER_TICK=16
    local function clear_queue()
        for i=head,tail do queue[i]=nil end
        head,tail=1,0;info.pending=0
    end
    local function process(key,object,value,address)
        local found=selected(object)
        local entry=records[key]
        if entry and not same(entry,found) then
            -- A rebound group no longer belongs to the original scalar control.
            forget(key,entry);entry=nil
        end
        if not value then
            if entry then restore(key,entry) end
            return
        end
        if found and not entry then
            local before=old:get_data(object)
            local available=finite(before) and before>=0 and before<=1 and info.tracked<512
            for _,object in ipairs(found) do if groups[get_address(object)] then available=false end end
            if available then
                entry={key=key,object=object,groups={},scene=address}
                records[key]=entry;info.tracked=info.tracked+1
                for _,object in ipairs(found) do
                    local group={object=object,address=get_address(object),before=before}
                    entry.groups[#entry.groups+1]=group;groups[group.address]=group
                end
            end
        end
        if entry and entry.factor~=value then
            local changed,write_error=pcall(refresh,entry,value)
            if not changed then restore(key,entry);problem("Refresh gathering glow",write_error) end
        end
    end
    local function recheck(address)
        local remaining=RECHECKS_PER_TICK
        while head<=tail and remaining>0 do
            local entry=queue[head];queue[head]=nil;head=head+1;remaining=remaining-1
            info.pending=tail-head+1
            if records[entry.key]==entry and entry.scene==address then
                -- Scene snapshots age while queued; ask the component before reading its bindings.
                local alive=valid:call(entry.object)
                if type(alive)~="boolean" then error("Gathering component validity is not a boolean") end
                if not alive then forget(entry.key,entry)
                elseif not same(entry,selected(entry.object)) then
                    forget(entry.key,entry)
                    -- Rebind through a fresh inventory, never write render data from queued work.
                    scan_requested=true
                end
            end
        end
        if head>tail then clear_queue() end
    end
    local function update(value)
        local scene=scene_get:call(nil)
        local address=scene and get_address(scene)
        local immediate=scan_requested or address~=scene_id or value~=last_factor
        if scans.due(immediate) then
            clear_queue();scan_requested=false
            -- Advance the deadline before discovery so a failure cannot scan every frame.
            info.scans=info.scans+1;scene_id=address;last_factor=value
            for key,entry in pairs(records) do if entry.scene~=address then forget(key,entry) end end
            local live=inventory(scene and find:call(scene,rt))
            for key,entry in pairs(records) do if not live[key] then forget(key,entry) end end
            for key,object in pairs(live) do
                local entry=records[key]
                if not value then
                    if entry then process(key,object,nil,address) end
                elseif valid and not immediate and entry then
                    tail=tail+1;queue[tail]=entry
                else
                    -- New controllers and explicit changes keep their immediate refresh.
                    -- Without a validity getter, use only the current inventory.
                    process(key,object,value,address)
                end
            end
            info.pending=tail-head+1
        end
        if value and head<=tail then recheck(address) end
    end
    function api.tick()
        if not api.available then return end
        local value=factor()
        if not installed then
            if value==nil then return end
            job.request(true);installed=job.ready()
            if not installed then return end
        end
        if not value and next(records)==nil then
            clear_queue();last_factor=nil;scans.reset();return
        end
        local ok,err=pcall(update,value)
        if not ok then problem("Update gathering glow",err) end
    end
    function api.reset() stopped=true;scan_requested=true;api.tick() end
    if not thread or not thread.get_id or not sdk.to_int64 or not sdk.to_float or not sdk.float_to_ptr
        or not start or not old or not data or not list or not num or not names or not name_count or not name_item
        or not count or not item or not set or not params or not scene_get or not scene_get:is_static()
        or not find or not rt or not array_type then return api end

    -- Submission hooks ------------------------------------------------------
    local armed,confirmed,started=false,false,false
    api.available=true
    job=require("RiseRehydrated/hooks")(function(registration)
        sdk.hook(set,function(args)
            if not confirmed then confirmed=registration.observe();if not confirmed then return end end
            if not armed or next(records)==nil then return end
            -- Reuse the validated group by address to avoid reflection in this hook.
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
            if not started then started=registration.observe(false) end
            if started and armed and factor() then scan_requested=true end
            return retval
        end)
        armed=true
    end,function(err) api.available=false;problem("Install gathering glow",err) end)
    info.installation=job.info
    return api
end
