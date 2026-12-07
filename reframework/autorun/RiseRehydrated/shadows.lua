-- Bindings and light inventory ----------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type=managed.get_address,managed.get_type_definition
return function(cfg,status,fail,gameplay_allowed,clock)
    local settings=require("RiseRehydrated/settings")
    local api={resolution=false,variance=false}
    local info={lights=0}
    status.shadows=info
    local stopped=false
    clock=clock or os.clock -- The Windows CRT clock measures elapsed time.
    local resume_target,resume_at,resume_resolution,last_resume_clock
    local resume_after_cutscene=false
    -- Shadow tweaks and variance can share these lights; Lua keeps their wrappers alive.
    local records,errors={},{}
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function typed(object,t) return object and t and get_type(object):is_a(t) end
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<math.huge end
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
    local function current_scene()
        local scene=scene_get:call(nil)
        return scene,scene and get_address(scene)
    end
    if scene_get then api.current_scene=current_scene end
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
                local address=get_address(object)
                if not seen[address] then seen[address]=true;found[#found+1]=object end
            end
        end
        return found
    end

    -- Override ownership and restoration ------------------------------------
    local function refresh_error() local _,err=next(errors);info.error=err end
    local function guarded(key,fn,...)
        local ok,err=pcall(fn,...)
        if ok then errors[key]=nil
        else errors[key]=tostring(err);fail(key,err) end
        refresh_error()
        return ok,err
    end
    local function forget(key)
        records[key]=nil
        errors["Apply shadow "..key]=nil;errors["Restore shadow "..key]=nil
        refresh_error()
    end
    local function restore_value(entry)
        if entry.get:call(entry.object)==entry.last then
            entry.set:call(entry.object,entry.before)
            if entry.get:call(entry.object)~=entry.before then error("Shadow restoration mismatch") end
        end
    end
    local function restore(key,entry)
        if guarded("Restore shadow "..key,restore_value,entry) then forget(key) end
    end
    local function clear_recovery()
        resume_target=nil;resume_at=nil;resume_resolution=nil;last_resume_clock=nil
        resume_after_cutscene=false
    end
    local function defer_resolution(current,entry,target)
        if current==target then clear_recovery();return false end
        if resume_target~=target or (resume_after_cutscene and not cfg.preserve_cinematic_shadows) then
            clear_recovery()
        end
        if entry and target==entry.last and current~=entry.last then
            -- Let the game's graphics updates finish instead of rebuilding against them every frame.
            resume_target=target;resume_at=nil;resume_after_cutscene=false
        end
        if not resume_target then return false end
        local now=clock()
        if not finite(now) or now<0 then error("Shadow recovery clock is invalid") end
        if not resume_at or current~=resume_resolution or (last_resume_clock and now<last_resume_clock) then
            resume_at=now+2;resume_resolution=current
        end
        last_resume_clock=now
        if now<resume_at then return true end
        clear_recovery();return false
    end
    local function apply_value(key,object,get,set,target,property,work)
        local current=get:call(object)
        if not finite(current) or (property=="resolution" and not settings.valid_shadow_resolution(current)) then error("Invalid shadow input") end
        local entry=records[key]
        if property=="resolution" then
            work.deferred=true
            if defer_resolution(current,entry,target) then return end
            work.deferred=false
        end
        if not entry then
            if current==target then return end
            entry={object=object,get=get,set=set,before=current,last=current,property=property};records[key]=entry
        elseif current~=entry.last then entry.before=current end
        if current~=target then
            entry.last=target
            set:call(object,target)
            local actual=get:call(object)
            if actual~=target then error("Shadow assignment mismatch") end
        end
    end
    local function apply(key,object,get,set,target,property)
        local work=property=="resolution" and {deferred=false}
        local ok=guarded("Apply shadow "..key,apply_value,key,object,get,set,target,property,work)
        if work and work.deferred then info.resolution_suspended=true end
        return not (work and work.deferred) or not ok
    end

    -- Updates and cleanup ---------------------------------------------------
    local lights,scene_id,frame,next_config_scan={},nil,0,0
    local scans=require("RiseRehydrated/interval")(1,clock)
    local variance_input,variance_target
    local function clear_lights()
        if next(lights) then lights={} end
    end
    local function read_dynamic_option()
        local manager=sdk.get_managed_singleton("snow.StmOptionManager")
        if not typed(manager,option_manager) then return end
        local options=get_options:call(manager)
        if typed(options,option_data) then return get_dynamic:call(options) end
    end
    local function read_playback()
        if not gameplay_allowed then error("Game playback detection unavailable") end
        local value,err=gameplay_allowed()
        if err then error(err) end
        return value==true
    end
    local function discover_lights(scene)
        local found=inventory(find:call(scene,light_rt))
        clear_lights()
        for _,object in ipairs(found) do lights[#lights+1]=object end
    end
    local function read_scene(shared_scene)
        local scene,address
        if shared_scene then scene,address=shared_scene()
        else scene,address=current_scene() end
        if not scene then
            clear_lights();scene_id=nil;scans.reset();errors["Find shadow lights"]=nil
            return
        end
        if scans.due(address~=scene_id) then
            -- A failed scan still waits for the next retry to avoid scanning every frame.
            scene_id=address
            local scanned=guarded("Find shadow lights",discover_lights,scene)
            if not scanned then clear_lights() end
        end
    end
    function api.tick(shared_scene)
        frame=frame+1
        local wanted=not stopped and cfg.enabled
        info.playback_error=nil
        if not wanted and next(records)==nil and next(errors)==nil then
            info.lights=0;info.dynamic_shadows=nil;info.resolution_suspended=nil;next_config_scan=0
            clear_recovery();clear_lights();scene_id=nil;scans.reset()
            return
        end
        local keep={};info.lights=0
        local requested=wanted and (cfg.custom_shadow_resolution or cfg.custom_shadow_variance or cfg.disable_prebaked_shadows or settings.shadow_active(cfg))
        if requested then
            if frame>=next_config_scan then
                next_config_scan=frame+60;info.dynamic_shadows=nil
                if get_options and get_dynamic then
                    local ok,value=pcall(read_dynamic_option)
                    -- OFF=0/ON=1 is the user's graphics option; RenderConfig is a separate renderer flag.
                    if ok and (value==0 or value==1) then info.dynamic_shadows=value==1 end
                end
            end
        else info.dynamic_shadows=nil;next_config_scan=0 end
        local paused=false
        if requested and cfg.preserve_cinematic_shadows then
            local ok,value=pcall(read_playback)
            paused=not ok or not value
            if not ok then
                info.playback_error=tostring(value)
                fail("Read shadow playback state",value)
            end
        end
        info.resolution_suspended=nil
        if wanted and cfg.custom_shadow_resolution and api.resolution and settings.valid_shadow_resolution(cfg.shadow_resolution) then
            if paused then
                -- Rebuilding shadow resources waits until the camera handoff has settled.
                clear_recovery();resume_target=cfg.shadow_resolution;resume_after_cutscene=true
                info.resolution_suspended=true
            else
                keep.resolution=apply("resolution",nil,get_res,set_res,cfg.shadow_resolution,"resolution")
            end
        else clear_recovery() end
        local variance=wanted and not paused and cfg.custom_shadow_variance and api.variance and finite(cfg.shadow_variance)
            and cfg.shadow_variance>=0.0001 and cfg.shadow_variance<=0.0015
        if variance then
            local scene_ok=guarded("Read shadow scene",read_scene,shared_scene)
            if not scene_ok then clear_lights() end
            if variance_input~=cfg.shadow_variance then
                variance_target=string.unpack("f",string.pack("f",cfg.shadow_variance))+0.0
                variance_input=cfg.shadow_variance
            end
            local target=variance_target
            info.lights=#lights
            for _,object in ipairs(lights) do
                local id=tostring(get_address(object))
                local key="variance:"..id;keep[key]=true
                apply(key,object,get_var,set_var,target,"variance")
            end
        else
            clear_lights();scene_id=nil;scans.reset()
            errors["Read shadow scene"]=nil;errors["Find shadow lights"]=nil;refresh_error()
        end
        for key,entry in pairs(records) do if not keep[key] then restore(key,entry) end end
        for operation in pairs(errors) do
            local key=operation:match("^Apply shadow (.+)$")
            if key and not keep[key] and not records[key] then errors[operation]=nil end
        end
        refresh_error()
        return paused
    end
    function api.reset()
        stopped=true;clear_recovery()
        info.dynamic_shadows=nil;info.resolution_suspended=nil;info.playback_error=nil
        for key,entry in pairs(records) do restore(key,entry) end
        clear_lights();scene_id=nil;scans.reset()
        errors["Read shadow scene"]=nil;errors["Find shadow lights"]=nil;refresh_error()
    end
    return api
end
