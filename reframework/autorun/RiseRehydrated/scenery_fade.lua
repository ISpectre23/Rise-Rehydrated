-- Camera fade override ------------------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type,set_field=managed.get_address,managed.get_type_definition,managed.set_field
-- Run camera updates with dissolve disabled so render state still refreshes.
return function(cfg,status,fail)
    local api={available=false}
    local stopped=false
    local retry=function() end
    local stage={available=false,tick=function() end,reset=function() end}
    local ok,result=pcall(function() return require("RiseRehydrated/stage_dissolve")(cfg,status,fail) end)
    if ok then stage=result else fail("Install scenery dissolve thresholds",result) end
    api.stage_available=stage.available
    api.available=stage.available
    function api.tick() retry();stage.tick() end
    function api.reset() stopped=true;retry();stage.reset() end
    if not thread or not thread.get_hook_storage then return api end

    local function install(type_name,option,fields,prefix)
        local td=sdk.find_type_definition(type_name)
        if not td then return false end
        local calc=td:get_method("CalcDissolve()")
        if not calc then return false end
        local descriptors={}
        for i,name in ipairs(fields) do
            descriptors[i]=td:get_field(name)
            if not descriptors[i] then return false end
        end
        local key="rise_rehydrated_"..prefix
        local tops,pending={},{}
        status[prefix.."_calls"],status[prefix.."_overrides"]=0,0
        -- A failed inner restoration must finish before its outer call is released.
        local function restore_flag(frame,index)
            if descriptors[index]:get_data(frame.object)==false then
                set_field(frame.object,fields[index],true)
            end
        end
        local function drain(address,budget)
            local frame=tops[address]
            while frame and frame.closed and budget>0 do
                for i=#frame.saved,1,-1 do
                    if budget==0 then break end
                    budget=budget-1
                    local index=frame.saved[i]
                    local ok,err=pcall(restore_flag,frame,index)
                    if ok then table.remove(frame.saved,i)
                    else fail("Restore "..prefix,err) end
                end
                if #frame.saved>0 then break end
                tops[address]=frame.previous
                frame.object,frame.previous=nil,nil
                frame=tops[address]
            end
            pending[address]=frame and frame.closed or nil
            return budget
        end
        retry=function()
            local budget=64
            for address in pairs(pending) do
                budget=drain(address,budget)
                if budget==0 then break end
            end
        end
        local function prepare_source(args,storage)
            local object=sdk.to_managed_object(args[2])
            if not object or get_type(object)~=td then return end
            local address=get_address(object)
            if pending[address] then
                drain(address,64)
                if pending[address] then return end
            end
            status[prefix.."_calls"]=status[prefix.."_calls"]+1
            local frame={object=object,address=address,saved={},previous=tops[address]}
            tops[address]=frame;storage[key]=frame
            for i,descriptor in ipairs(descriptors) do
                local value=descriptor:get_data(object)
                if type(value)~="boolean" then error("Dissolve flag is not boolean") end
                if value then
                    frame.saved[#frame.saved+1]=i
                    set_field(object,fields[i],false)
                end
            end
            status[prefix.."_overrides"]=status[prefix.."_overrides"]+1
        end
        sdk.hook(calc,function(args)
            local storage=thread.get_hook_storage()
            storage[key]=nil
            if stopped or not cfg.enabled or not cfg[option] then return end
            local ok,err=pcall(prepare_source,args,storage)
            if not ok then
                local frame=storage[key]
                if frame then frame.closed=true;drain(frame.address,64);storage[key]=nil end
                fail(prefix,err)
            end
        end,function(retval)
            local storage=thread.get_hook_storage()
            local frame=storage[key];storage[key]=nil
            if frame then frame.closed=true;drain(frame.address,64) end
            return retval
        end)
        return true
    end
    local function capability(...)
        local ok,value=pcall(install,...)
        if not ok then fail("Install camera fade hook",value);return false end
        return value
    end
    api.camera_available=capability("snow.camera.CameraDissolveStage","disable_scenery_fade",
        {"_IsUseDissolve","_IsUseDissolve_Marionette"},"scenery_fade")
    api.available=api.camera_available or api.stage_available
    return api
end
