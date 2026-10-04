-- Rise Rehydrated sharpening. The UI's 0..1 maps to the increasing 0..0.5
-- engine interval identified by in-game testing; higher values reverse the effect.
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
    local function guarded(key,fn)
        local ok,err=pcall(fn)
        if not ok then fail(key,err) end
        return ok
    end
    local tone_t=td("via.render.ToneMapping")
    local config_t=td("via.render.RenderConfig")
    local renderer_get=method(td("via.render.Renderer"),"get_RenderConfig")
    if renderer_get and not renderer_get:is_static() then renderer_get=nil end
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
    local function restore(c)
        if c.before==nil or not c.object then return end
        if same(c.get:call(c.object),c.last) then c.set:call(c.object,c.before) end
        c.before,c.last=nil,nil
    end
    local function bind(group,obj)
        if objects[group]==obj then return end
        for _,c in ipairs(controls) do
            if c.group==group then
                guarded("Restore "..c.key,function() restore(c) end)
                c.object,c.before,c.last=obj,nil,nil
            end
        end
        objects[group]=obj
    end
    local fallback_tone
    local tone_component=method(td("snow.SnowPostEffectParam.PostEffectBase`1<via.render.ToneMapping>"),"getComponent")
    local function wanted()
        return api.sharpness and cfg.enabled and cfg.custom_sharpness and not cfg.disable_tonemapping
    end
    function api.observe(tone)
        if not wanted() then fallback_tone=nil;return end
        if tone and tone_component then guarded("Observe tone",function() fallback_tone=tone_component:call(tone) end) end
    end
    local function component(go,runtime_type)
        if go and runtime_type then return go:call("getComponent(System.Type)",runtime_type) end
    end
    function api.tick()
        if not wanted() then
            fallback_tone=nil
            local pending=false
            for _,c in ipairs(controls) do
                -- Failed restorations retain the object and baseline for retry.
                guarded("Restore "..c.key,function() restore(c) end)
                if c.before~=nil then pending=true end
                status[c.key.."_input"],status[c.key.."_actual"]=nil,nil
                status[c.key.."_baseline"]=c.before
            end
            -- Keep both bindings consistent until every pending restore ends.
            if not pending then
                for _,c in ipairs(controls) do c.object=nil end
                objects={}
            end
            status.native_route,status.native_tone=nil,nil
            return
        end
        if not tone_rt then return end
        local tone,render_config
        guarded("Discover camera effects",function()
            local camera=sdk.get_primary_camera()
            if not camera then return end
            local go=camera:call("get_GameObject")
            tone=component(go,tone_rt)
        end)
        status.native_route="Primary camera"
        if not tone and fallback_tone then tone=fallback_tone;status.native_route="Scene parameter fallback" end
        fallback_tone=nil
        bind("tone",tone)
        status.native_tone=tone~=nil
        if renderer_get then guarded("Discover RenderConfig",function() render_config=renderer_get:call(nil) end) end
        bind("render",render_config)
        for _,c in ipairs(controls) do
            if c.object and c.get and c.set then guarded("Native "..c.key,function()
                local active,value=c.wanted()
                if not api.sharpness or not objects.tone or not objects.render
                    or not cfg.enabled or cfg.disable_tonemapping then active=false end
                local current=c.get:call(c.object)
                status[c.key.."_input"]=current
                if active then
                    if c.before==nil or not same(current,c.last) then c.before=current end
                    c.set:call(c.object,value);c.last=value
                else restore(c) end
                status[c.key.."_actual"]=c.get:call(c.object)
                status[c.key.."_baseline"]=c.before
            end) end
        end
    end
    function api.reset()
        for _,c in ipairs(controls) do
            guarded("Restore "..c.key,function() restore(c) end)
            c.object=nil
        end
        objects={};fallback_tone=nil
    end
    return api
end
