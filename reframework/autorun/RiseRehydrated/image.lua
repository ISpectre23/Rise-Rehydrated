-- Engine bindings ----------------------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_type,set_field=managed.get_type_definition,managed.set_field
return function(cfg,status,fail,context)
    local finite=require("RiseRehydrated/settings").finite
    local root_type=context.root_type
    local effective=context.effective
    local scene_protection=context.protection
    local sharpening=context.sharpening
    local atmosphere=context.atmosphere
    local stopping=false
    local STORAGE="rise_rehydrated_post_effects"
    local PARAMS=STORAGE.."_params"
    local function resolve_type(name)
        local ok, result = pcall(sdk.find_type_definition, name)
        if ok then return result end
        fail("Type " .. name, result)
    end
    local function field(td, name)
        if not td then return nil end
        local ok, result = pcall(function() return td:get_field(name) end)
        if ok then return result end
    end
    local function method(td, name)
        if not td then return nil end
        local ok, result = pcall(function() return td:get_method(name) end)
        if ok then return result end
    end
    local tone_type = resolve_type("snow.SnowPostEffectParam.SnowToneMapping")
    local tone_ref = field(root_type, "_SnowToneMapping")
    local bloom_ref=field(root_type,"_SnowSoftBloom")
    local fog_ref=field(root_type,"_SnowFog")

    -- Scene overrides -----------------------------------------------------------
    local source_specs = {
        { key = "disable_tonemapping", group = "tone", field = field(tone_type, "_Enable"),
          name = "_Enable", wanted = function() return cfg.disable_tonemapping, false end },
        { key = "contrast", group = "tone", field = field(tone_type, "_Contrast"),
          name = "_Contrast", wanted = function() return cfg.custom_contrast, cfg.contrast end },
        { key = "ev", group = "tone", field = field(tone_type, "_Ev"),
          name = "_Ev", wanted = function() return scene_protection.allowed(), effective.ev end },
        { key = "fixed_exposure", group = "tone", field = field(tone_type, "_AutoExposure"),
          name = "_AutoExposure", wanted = function()
              return effective.fixed_exposure, 1 -- 1 is FixedEnable; Automatic leaves the scene's mode alone.
          end },
    }

    local function equal(a, b)
        if type(a) == "number" and type(b) == "number" then
            return math.abs(a - b) <= 0.000001 * math.max(1, math.abs(a), math.abs(b))
        end
        return a == b
    end
    local pending_source={}
    local function pending_field(object,name)
        for i,item in ipairs(pending_source) do
            if item.object==object and item.spec.name==name then return i end
        end
    end
    local function restore_value(item)
        -- Restore only our write so a newer game value survives.
        if equal(item.spec.field:get_data(item.object),item.applied) then
            set_field(item.object,item.spec.name,item.before)
        end
    end
    local function restore_item(item)
        local ok,err=pcall(restore_value,item)
        if not ok then fail("Restore "..item.spec.name,err) end
        return ok
    end
    local function restore_source(list)
        for i=#list,1,-1 do
            local item=list[i]
            -- Failed inner restorations must finish before their outer baseline can be restored.
            if pending_field(item.object,item.spec.name) or not restore_item(item) then
                pending_source[#pending_source+1]=item
            end
        end
    end
    local function retry_source()
        if #pending_source==0 then return end
        local i=1
        -- Limit retries per frame; unrelated fields can recover while another one still fails.
        for _=1,64 do
            local item=pending_source[i]
            if not item then break end
            if pending_field(item.object,item.spec.name)==i and restore_item(item) then table.remove(pending_source,i)
            else i=i+1 end
        end
    end
    local function apply_source(args,storage)
        local changes
        if stopping or not cfg.enabled then return end
        local observe_tone=sharpening.needs_observation and sharpening.needs_observation()
        local observe_bloom,observe_fog=false,false
        if atmosphere.observation_needed then observe_bloom,observe_fog=atmosphere.observation_needed() end
        local needs_tone=observe_tone or cfg.disable_tonemapping
            or cfg.custom_contrast or effective.custom_ev or effective.fixed_exposure
        if not needs_tone and not observe_bloom and not observe_fog then return end
        local obj = sdk.to_managed_object(args[2])
        if not obj then return end
        if get_type(obj) ~= root_type then return end
        status.calls = status.calls + 1
        local tone = needs_tone and tone_ref and tone_ref:get_data(obj)
        if observe_tone or observe_bloom or observe_fog then
            storage[PARAMS]={tone=observe_tone and tone,
                bloom=observe_bloom and bloom_ref and bloom_ref:get_data(obj),
                fog=observe_fog and fog_ref and fog_ref:get_data(obj),
                sharpening=observe_tone,atmosphere=observe_bloom or observe_fog}
        end
        if tone then status.tone_seen = true end
        for _, spec in ipairs(source_specs) do
            local target = tone
            if target and spec.field and not pending_field(target,spec.name) and #pending_source<64 then
                local active, value = spec.wanted()
                if cfg.enabled and active and (not cfg.disable_tonemapping or spec.key=="disable_tonemapping") then
                    local before = spec.field:get_data(target)
                    if not equal(before, value) then
                        if not changes then
                            -- Observation fields and rollback entries belong to the same invocation.
                            changes=storage[PARAMS] or {};storage[STORAGE]=changes
                        end
                        -- Record the target before writing so a partial write can be undone.
                        changes[#changes + 1] = { object = target, spec = spec, before = before, applied = value }
                        set_field(target,spec.name, value)
                    end
                end
            end
        end
    end
    local hook_ready = false
    local late_update = method(root_type, "lateUpdate()") or method(root_type, "lateUpdate")
    if late_update and thread and thread.get_hook_storage then
        local ok, err = pcall(function()
            sdk.hook(late_update, function(args)
                local storage = thread.get_hook_storage()
                storage[STORAGE] = nil
                storage[PARAMS]=nil
                local success, problem = pcall(apply_source,args,storage)
                if not success then
                    local changes=storage[STORAGE]
                    if changes then restore_source(changes) end
                    storage[STORAGE] = nil
                    fail("Scene hook", problem)
                end
            end, function(retval)
                local storage = thread.get_hook_storage()
                local params=storage[PARAMS]
                if params and not stopping then
                    if params.sharpening then
                        local ok,err=pcall(sharpening.observe,params.tone)
                        if not ok then fail("Observe native effects",err) end
                    end
                    if params.atmosphere then
                        local ok,err=pcall(atmosphere.observe,params.bloom,params.fog)
                        if not ok then fail("Observe bloom and fog",err) end
                    end
                end
                if storage[STORAGE] then restore_source(storage[STORAGE]) end
                storage[STORAGE] = nil
                storage[PARAMS]=nil
                return retval
            end)
        end)
        hook_ready = ok
        if not ok then fail("Install hook", err) end
    else
        fail("Scene controls unavailable", "lateUpdate or thread.get_hook_storage missing; update REFramework")
    end

    -- SDR display overrides -----------------------------------------------------
    -- DisplaySettings only has static accessors, so every call passes a nil instance.
    local display_type = resolve_type("via.render.DisplaySettings")
    local function static_method(name)
        local m = method(display_type, name)
        if not m then return nil end
        local ok, is_static = pcall(function() return m:is_static() end)
        if ok and is_static then return m end
    end
    local hdr_get = static_method("get_HDRMode")
    local display = {
        { get = static_method("get_Gamma"), set = static_method("set_Gamma") },
        { get = static_method("get_OutputLowerLimit"), set = static_method("set_OutputLowerLimit") },
        { get = static_method("get_OutputUpperLimit"), set = static_method("set_OutputUpperLimit") },
    }
    -- Plan both endpoints first so setters never receive an inverted interval.
    local function display_task(d,active,value)
        local current=d.get:call(nil)
        if not finite(current) then error("Display getter did not return a finite number") end
        if active then
            if d.before==nil or not equal(current,d.last) then d.before=current end
            return {d=d,current=current,target=value,restore=false}
        end
        local target=current
        if d.before~=nil and equal(current,d.last) then target=d.before end
        return {d=d,current=current,target=target,restore=true}
    end
    local function write_display(task)
        local d=task.d
        if not equal(task.current,task.target) then
            local previous=d.last
            d.last=task.target
            -- System.Single setters need Lua floats; integer arguments pass raw bits.
            local ok,err=pcall(function() d.set:call(nil,task.target + 0.0) end)
            if not ok then
                local read_ok,current=pcall(function() return d.get:call(nil) end)
                -- If the failed setter left the value unchanged, keep tracking our previous write.
                if read_ok and equal(current,task.current) then d.last=previous end
                error(err)
            end
        end
        if task.restore then d.before,d.last=nil,nil else d.last=task.target end
    end
    local function read_hdr()
        if hdr_get then
            local ok,value=pcall(function() return hdr_get:call(nil) end)
            if ok and type(value)=="boolean" then
                status.hdr=value and "HDR" or "SDR"
                return not value
            end
            if not ok then fail("Read HDR mode",value) end
        end
        status.hdr="Unknown"
        return false
    end
    local function update_display(force_restore)
        local gamma,lower,upper=display[1],display[2],display[3]
        local enabled=not force_restore and not stopping and cfg.enabled
        local wanted=enabled and ((cfg.custom_gamma and gamma.get and gamma.set)
            or (cfg.custom_brightness and lower.get and lower.set and upper.get and upper.set))
        if not wanted and gamma.before==nil and lower.before==nil and upper.before==nil then return end
        local sdr=read_hdr()
        local active=enabled and sdr
        if gamma.get and gamma.set and ((active and cfg.custom_gamma) or gamma.before~=nil) then
            local ok,err=pcall(function()
                write_display(display_task(gamma,active and cfg.custom_gamma,cfg.gamma))
            end)
            if not ok then fail("Display gamma",err) end
        end
        if lower.get and lower.set and upper.get and upper.set
            and ((active and cfg.custom_brightness) or lower.before~=nil or upper.before~=nil) then
            local ok,err=pcall(function()
                local low=display_task(lower,active and cfg.custom_brightness,cfg.min_brightness)
                local high=display_task(upper,active and cfg.custom_brightness,cfg.max_brightness)
                if low.target>=high.target then
                    -- Avoid restoring an inverted interval over a newer external value.
                    if low.restore and high.restore then
                        lower.before,lower.last,upper.before,upper.last=nil,nil,nil,nil
                        return
                    end
                    error("Brightness interval is not ordered")
                end
                if low.target>=high.current then
                    write_display(high);write_display(low)
                else
                    write_display(low);write_display(high)
                end
            end)
            if not ok then fail("Display brightness",err) end
        end
    end

    local caps={
        contrast=hook_ready and tone_ref~=nil and source_specs[2].field~=nil,
        exposure=hook_ready and tone_ref~=nil and source_specs[3].field~=nil and scene_protection.available,
        exposure_mode=hook_ready and tone_ref~=nil and source_specs[4].field~=nil,
        tonemapping=hook_ready and tone_ref~=nil and source_specs[1].field~=nil,
        gamma=hdr_get~=nil and display[1].get~=nil and display[1].set~=nil,
        brightness=hdr_get~=nil and display[2].get~=nil and display[2].set~=nil
            and display[3].get~=nil and display[3].set~=nil,
    }
    return {
        caps=caps,
        retry=retry_source,
        tick=update_display,
        refresh_status=read_hdr,
        stop=function() stopping=true end,
        reset=function() stopping=true;update_display(true) end,
    }
end
