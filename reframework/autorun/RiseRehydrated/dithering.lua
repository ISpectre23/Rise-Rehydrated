-- Keep the original camera calculations running with their dissolve flags off.
-- This lets the game update render state rather than freezing a previous fade.
return function(cfg,status,fail)
    local api={available=false}
    local stopped=false
    function api.reset() stopped=true end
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
        status[prefix.."_calls"],status[prefix.."_overrides"]=0,0
        local function restore(frame)
            if not frame then return end
            for i=#frame.saved,1,-1 do
                local entry=frame.saved[i]
                local ok,err=pcall(function()
                    if descriptors[entry.index]:get_data(frame.object)==false then
                        frame.object:set_field(fields[entry.index],entry.value)
                    end
                end)
                if not ok then fail("Restore "..prefix,err) end
            end
        end
        sdk.hook(calc,function(args)
            local storage=thread.get_hook_storage()
            storage[key]=nil
            if stopped then return end
            local ok,err=pcall(function()
                local object=sdk.to_managed_object(args[2])
                if not object or object:get_type_definition():get_full_name()~=type_name then return end
                status[prefix.."_calls"]=status[prefix.."_calls"]+1
                if not cfg.enabled or not cfg[option] then return end
                local frame={object=object,saved={}}
                storage[key]=frame
                for i,descriptor in ipairs(descriptors) do
                    local value=descriptor:get_data(object)
                    if type(value)~="boolean" then error("Dissolve flag is not boolean") end
                    if value then
                        frame.saved[#frame.saved+1]={index=i,value=value}
                        object:set_field(fields[i],false)
                    end
                end
                status[prefix.."_overrides"]=status[prefix.."_overrides"]+1
            end)
            if not ok then restore(storage[key]);storage[key]=nil;fail(prefix,err) end
        end,function(retval)
            local storage=thread.get_hook_storage()
            restore(storage[key]);storage[key]=nil
            return retval
        end)
        return true
    end
    local function capability(...)
        local ok,value=pcall(install,...)
        if not ok then fail("Install camera fade hook",value);return false end
        return value
    end
    api.available=capability("snow.camera.CameraDissolveStage","disable_scenery_fade",
        {"_IsUseDissolve","_IsUseDissolve_Marionette"},"scenery_fade")
    return api
end
