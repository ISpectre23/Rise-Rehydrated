-- Sharpening bindings -------------------------------------------------------
-- Map 0..1 sharpness to 0..0.5; higher engine values reverse the effect.
return function(cfg,status,fail)
    local function td(name)
        local ok,value=pcall(sdk.find_type_definition,name)
        if ok then return value end
    end
    local function method(t,name)
        if not t then return nil end
        local ok,value=pcall(function() return t:get_method(name) end)
        if ok then return value end
    end
    local function rt(t)
        if not t then return nil end
        local ok,value=pcall(function() return t:get_runtime_type() end)
        if ok then return value end
    end
    local function same(a,b)
        if type(a)=="number" and type(b)=="number" then
            return math.abs(a-b)<=0.000001*math.max(1,math.abs(a),math.abs(b))
        end
        return a==b
    end
    local function guarded(key,fn,...)
        local ok,value=pcall(fn,...)
        if not ok then fail(key,value);return false end
        return true,value
    end
    local tone_t=td("via.render.ToneMapping")
    local config_t=td("via.render.RenderConfig")
    local renderer_get=method(td("via.render.Renderer"),"get_RenderConfig")
    if renderer_get and not renderer_get:is_static() then renderer_get=nil end
    local camera_object=method(td("via.Component"),"get_GameObject()")
    local get_component=method(td("via.GameObject"),"getComponent(System.Type)")
    local tone_rt=rt(tone_t)
    local objects={}
    local controls={
        {key="sharpness",group="tone",get=method(tone_t,"get_Sharpness"),set=method(tone_t,"set_Sharpness"),
            wanted=function() return cfg.custom_sharpness,cfg.sharpness * 0.5 end},
        {key="sharpness_algorithm",group="render",get=method(config_t,"get_SharpnessSetting"),set=method(config_t,"set_SharpnessSetting"),
            wanted=function() return cfg.custom_sharpness and objects.tone~=nil and not cfg.disable_tonemapping,0 end},
    }
    local api={}
    api.sharpness=tone_rt~=nil and renderer_get~=nil
        and controls[1].get~=nil and controls[1].set~=nil
        and controls[2].get~=nil and controls[2].set~=nil

    -- Bindings and restoration ----------------------------------------------
    local function restore(c)
        if c.before==nil or not c.object then return end
        local current=c.get:call(c.object)
        if same(current,c.last) and not same(current,c.before) then c.set:call(c.object,c.before) end
        c.before,c.last=nil,nil
    end
    local function bind(group,obj)
        if objects[group]==obj then return true end
        for _,c in ipairs(controls) do
            if c.group==group then
                -- Keep the old binding until its pending restoration succeeds.
                if not guarded("Restore "..c.key,restore,c) then return false end
                c.object,c.before,c.last=obj,nil,nil
            end
        end
        objects[group]=obj
        return true
    end

    -- Camera discovery and updates ------------------------------------------
    local fallback_tone
    local tone_component=method(td("snow.SnowPostEffectParam.PostEffectBase`1<via.render.ToneMapping>"),"getComponent")
    local function wanted()
        return api.sharpness and cfg.enabled and cfg.custom_sharpness and not cfg.disable_tonemapping
    end
    api.needs_observation=wanted
    local function observe_tone(tone) fallback_tone=tone_component:call(tone) end
    function api.observe(tone)
        if not wanted() then fallback_tone=nil;return end
        if tone and tone_component then guarded("Observe tone",observe_tone,tone) end
    end
    local function component(go,runtime_type)
        if go and runtime_type then
            if get_component then return get_component:call(go,runtime_type) end
            return go:call("getComponent(System.Type)",runtime_type)
        end
    end
    local function read_value(c) return c.get:call(c.object) end
    local function set_value(c,value) c.set:call(c.object,value) end
    local function apply_control(c,tone_ready,render_ready)
        local active,value=c.wanted()
        if not api.sharpness or not tone_ready or not render_ready or not objects.tone or not objects.render
            or not cfg.enabled or cfg.disable_tonemapping then active=false end
        local current=c.get:call(c.object)
        status[c.key.."_input"]=current
        local actual=current
        if active then
            if c.before==nil or not same(current,c.last) then c.before=current end
            if not same(current,value) then
                local previous=c.last
                c.last=value
                local ok,err=pcall(set_value,c,value)
                if not ok then
                    -- A setter may throw before or after changing the value.
                    local read_ok,actual=pcall(read_value,c)
                    if read_ok and same(actual,current) then c.last=previous end
                    error(err)
                end
                actual=c.get:call(c.object)
            end
            c.last=value
        else restore(c);actual=c.get:call(c.object) end
        status[c.key.."_actual"]=actual
        status[c.key.."_baseline"]=c.before
    end
    local function discover_tone()
        local camera=sdk.get_primary_camera()
        if not camera then return end
        local go
        if camera_object then go=camera_object:call(camera) else go=camera:call("get_GameObject") end
        return component(go,tone_rt)
    end
    local function discover_render() return renderer_get:call(nil) end
    function api.tick()
        if not wanted() then
            fallback_tone=nil
            local pending=false
            for _,c in ipairs(controls) do
                -- Keep the object and its original value if restoration fails so it can be retried.
                if c.before~=nil then guarded("Restore "..c.key,restore,c) end
                if c.before~=nil then pending=true end
                status[c.key.."_input"],status[c.key.."_actual"]=nil,nil
                status[c.key.."_baseline"]=c.before
            end
            -- Do not clear the bindings while any restoration is still pending.
            if not pending then
                for _,c in ipairs(controls) do c.object=nil end
                objects.tone,objects.render=nil,nil
            end
            status.native_route,status.native_tone=nil,nil
            return
        end
        if not tone_rt then return end
        local _,tone=guarded("Discover camera effects",discover_tone)
        local render_config
        status.native_route="Primary camera"
        if not tone and fallback_tone then tone=fallback_tone;status.native_route="Scene parameter fallback" end
        fallback_tone=nil
        local tone_ready=bind("tone",tone)
        status.native_tone=tone~=nil and tone_ready
        if renderer_get then
            local _,value=guarded("Discover RenderConfig",discover_render);render_config=value
        end
        local render_ready=bind("render",render_config)
        for _,c in ipairs(controls) do
            local ready=c.group=="tone" and tone_ready or c.group=="render" and render_ready
            if ready and c.object and c.get and c.set then guarded("Native "..c.key,apply_control,c,tone_ready,render_ready) end
        end
    end
    function api.reset()
        for _,c in ipairs(controls) do
            guarded("Restore "..c.key,restore,c)
            c.object=nil
        end
        objects={};fallback_tone=nil
    end
    return api
end
