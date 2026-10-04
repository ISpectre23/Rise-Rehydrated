-- Independent shadow resolution and variance; scene projection stays game-owned.
-- Cascade weights, projection planes, bias, culling and light range stay game-owned.
return function(cfg,status,fail)
    local api={resolution=false,variance=false}
    local info={lights=0,values={}}
    status.shadows=info
    local stopped=false
    local records,errors={},{}
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function typed(object,t) return object and t and object:get_type_definition():is_a(t) end
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<math.huge end
    local resolutions={[384]=true,[512]=true,[768]=true,[1024]=true,[2048]=true,[4096]=true}
    local renderer=td("via.render.LightRenderer")
    local get_res,set_res=method(renderer,"get_ShadowResolution()"),method(renderer,"set_ShadowResolution(via.render.ShadowResolution)")
    api.resolution=get_res~=nil and set_res~=nil and get_res:is_static() and set_res:is_static()
    local light=td("via.render.DirectionalLight")
    local get_var,set_var=method(light,"get_ShadowVariance()"),method(light,"set_ShadowVariance(System.Single)")
    local option_manager=td("snow.StmOptionManager")
    local option_data=td("snow.StmOptionDataContainer")
    local get_options=method(option_manager,"get_StmOptionDataContainer()")
    local get_dynamic=method(option_data,"getDynamicShadowOption()")
    local scene_get=method(td("via.SceneManager"),"get_CurrentScene()")
    if scene_get and not scene_get:is_static() then scene_get=nil end
    local find=method(td("via.Scene"),"findComponents(System.Type)")
    local light_rt=light and light:get_runtime_type()
    api.variance=scene_get~=nil and find~=nil and light_rt~=nil and get_var~=nil and set_var~=nil
    local array_type=td("System.Array")
    local array_length=method(array_type,"get_Length()")
    local array_item=method(array_type,"GetValue(System.Int32)")
    local function inventory(array)
        local found,seen={},{}
        if not array then return found end
        if not typed(array,array_type) then error("Shadow inventory is not a managed array") end
        -- REManagedObject array wrappers may lack the SystemArray Lua helpers.
        local size
        if type(array.get_size)=="function" then size=array:get_size()
        elseif array_length then size=array_length:call(array)
        else error("Shadow array length API unavailable") end
        if not finite(size) or size<0 or size>8192 or size~=math.floor(size) then
            error("Shadow inventory length is invalid or exceeds 8192")
        end
        size=math.tointeger(size)
        if size==0 then return found end
        local elements
        if type(array.get_elements)=="function" then elements=array:get_elements() end
        local bulk=type(elements)=="table"
        if not bulk and not array_item then error("Shadow array element API unavailable") end
        for i=0,size-1 do
            if #found>=128 then break end
            local object
            if bulk then object=elements[i+1] else object=array_item:call(array,i) end
            if typed(object,light) then
                local address=object:get_address()
                if not seen[address] then seen[address]=true;found[#found+1]=object end
            end
        end
        return found
    end
    local function refresh_error() local _,err=next(errors);info.error=err end
    local function guarded(key,fn)
        local ok,err=pcall(fn)
        if ok then errors[key]=nil
        else errors[key]=tostring(err);fail(key,err) end
        refresh_error()
        return ok
    end
    local function release(key,entry)
        if entry.object then entry.object:release() end
        records[key]=nil
        errors["Apply shadow "..key]=nil;errors["Restore shadow "..key]=nil
        refresh_error()
    end
    local function restore(key,entry)
        if guarded("Restore shadow "..key,function()
            if entry.get:call(entry.object)==entry.last then
                entry.set:call(entry.object,entry.before)
                if entry.get:call(entry.object)~=entry.before then error("Shadow restoration mismatch") end
            end
        end) then release(key,entry) end
    end
    local function apply(key,object,get,set,target,property)
        guarded("Apply shadow "..key,function()
            local current=get:call(object)
            if not finite(current) or (property=="resolution" and not resolutions[current]) then error("Invalid shadow input") end
            local entry=records[key]
            if not entry then
                if current==target then return end
                if object then object:add_ref() end
                entry={object=object,get=get,set=set,before=current,last=current,property=property};records[key]=entry
            elseif current~=entry.last then entry.before=current end
            local actual=current
            if current~=target then
                entry.last=target
                set:call(object,target)
                actual=get:call(object)
                if actual~=target then error("Shadow assignment mismatch") end
            end
            info.values[key]={property=property,before=entry.before,actual=actual}
        end)
    end
    local lights,scene_id,next_scan,frame,next_config_scan={},nil,0,0,0
    local function clear_lights()
        for _,object in ipairs(lights) do object:release() end
        lights={}
    end
    function api.tick()
        frame=frame+1
        local wanted=not stopped and cfg.enabled
        local keep={};info.values={};info.lights=0
        if wanted and (cfg.custom_shadow_resolution or cfg.custom_shadow_variance) then
            if frame>=next_config_scan then
                next_config_scan=frame+60;info.dynamic_shadows=nil
                if get_options and get_dynamic then
                    local ok,value=pcall(function()
                        local manager=sdk.get_managed_singleton("snow.StmOptionManager")
                        if not typed(manager,option_manager) then return end
                        local options=get_options:call(manager)
                        if typed(options,option_data) then return get_dynamic:call(options) end
                    end)
                    -- OFF=0 / ON=1 in Rise's actual graphics option enum.
                    -- RenderConfig.DynamicShadowEnable is a separate renderer gate.
                    if ok and (value==0 or value==1) then info.dynamic_shadows=value==1 end
                end
            end
        else info.dynamic_shadows=nil;next_config_scan=0 end
        if wanted and cfg.custom_shadow_resolution and api.resolution and resolutions[cfg.shadow_resolution] then
            keep.resolution=true
            apply("resolution",nil,get_res,set_res,cfg.shadow_resolution,"resolution")
        end
        local variance=wanted and cfg.custom_shadow_variance and api.variance and finite(cfg.shadow_variance)
            and cfg.shadow_variance>=0.0001 and cfg.shadow_variance<=0.0015
        if variance then
            local scene_ok=guarded("Read shadow scene",function()
                local scene=scene_get:call(nil)
                local address=scene and scene:get_address()
                if not scene then
                    clear_lights();scene_id=nil;next_scan=0;errors["Find shadow lights"]=nil
                    return
                end
                if address~=scene_id or frame>=next_scan then
                    -- Keep the retry deadline even if discovery fails.
                    scene_id=address;next_scan=frame+60
                    local scanned=guarded("Find shadow lights",function()
                        local found=inventory(find:call(scene,light_rt))
                        clear_lights()
                        for _,object in ipairs(found) do object:add_ref();lights[#lights+1]=object end
                    end)
                    if not scanned then clear_lights() end
                end
            end)
            if not scene_ok then clear_lights() end
            local target=string.unpack("f",string.pack("f",cfg.shadow_variance))+0.0
            info.lights=#lights
            for _,object in ipairs(lights) do
                local id=tostring(object:get_address())
                local key="variance:"..id;keep[key]=true
                apply(key,object,get_var,set_var,target,"variance")
            end
        else
            clear_lights();scene_id=nil;next_scan=0
            errors["Read shadow scene"]=nil;errors["Find shadow lights"]=nil;refresh_error()
        end
        for key,entry in pairs(records) do if not keep[key] then restore(key,entry) end end
        for operation in pairs(errors) do
            local key=operation:match("^Apply shadow (.+)$")
            if key and not keep[key] and not records[key] then errors[operation]=nil end
        end
        refresh_error()
    end
    function api.reset()
        stopped=true
        info.dynamic_shadows=nil
        for key,entry in pairs(records) do restore(key,entry) end
        clear_lights();scene_id=nil;next_scan=0
        errors["Read shadow scene"]=nil;errors["Find shadow lights"]=nil;refresh_error()
    end
    return api
end
