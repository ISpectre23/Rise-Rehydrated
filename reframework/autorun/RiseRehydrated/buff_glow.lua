-- Status filtering and bindings ---------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type=managed.get_address,managed.get_type_definition
return function(cfg,status,fail)
    local api={hunter=false,buddy=false}
    local info={hunter_updates=0,buddy_updates=0,hunter_overrides=0,buddy_overrides=0,color_copies=0,cache_hits=0}
    status.buff_glow=info
    local stopped=false
    local job
    function api.tick() end
    local scopes,scope_count={},0
    function api.reset()
        stopped=true
        for _,pool in pairs(scopes) do pool.colors={} end
    end
    if not thread or not thread.get_id or not thread.get_hook_storage or not sdk.to_valuetype or not sdk.to_int64 or not sdk.to_ptr then
        info.error="Requires REFramework thread storage and value-type/pointer conversions."
        return api
    end
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function field(t,name) return t and t:get_field(name) end
    local function typed(object,t) return object and t and get_type(object):is_a(t) end
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<math.huge end
    local function problem(key,err) info.error=tostring(err);fail(key,err) end
    local function selected(category)
        local value=cfg["buff_"..category.."_intensity"]
        return cfg["buff_glow_"..category] and finite(value) and value>=0 and value<1
    end
    local function enabled(family)
        if stopped or not cfg.enabled or not cfg.custom_buff_glow then return false end
        if family=="hunter" then return selected("self") or selected("other") or selected("followers") end
        return selected("palico") or selected("palamute")
    end
    local color_type=td("via.Float4")
    local fx,fy,fz,fw=field(color_type,"x"),field(color_type,"y"),field(color_type,"z"),field(color_type,"w")
    if not fx or not fy or not fz or not fw then return api end
    local function read_color(value)
        -- Use REField so field offsets stay correct for array elements and hook arguments.
        return fx:get_data(value),fy:get_data(value),fz:get_data(value),fw:get_data(value)
    end
    local base=td("snow.player.PlayerBase")
    local master,servant=method(base,"isMasterPlayer"),method(base,"isServant")

    -- Scoped effect hooks ---------------------------------------------------
    local function prepare(family,effect_name,owner_name,ctrl_name)
        local effect,owner,ctrl=td(effect_name),td(owner_name),td(ctrl_name)
        local update=method(effect,"lateUpdateQuest("..owner_name..")")
        local submit=method(ctrl,"setBodyPowerUpEffect(via.Float4)")
        local displayed=field(effect,"_PowUpEffectDispID")
        local buddy_base=family=="buddy" and td("snow.otomo.OtomoBase")
        local get_ctrl=family=="buddy" and method(buddy_base,"get_RefMaterialCtrl")
        local ctrl_field=family=="hunter" and field(base,"_RefPlayerMaterialCtrl")
        local variation=family=="buddy" and method(ctrl,"get_Variation")
        local palette_type=td(family=="hunter" and "snow.player.PlayerUserDataQuestCommon" or "snow.otomo.OtCommonFreeUseParam")
        local palette=field(palette_type,"_EffectControlPowUpColor")
        local data_field=family=="hunter" and field(owner,"_PlayerUserDataQuestCommon")
            or field(buddy_base,"<RefUserData>k__BackingField")
        local buddy_data=family=="buddy" and td("snow.otomo.OtBaseUserData")
        local common=family=="buddy" and field(buddy_data,"_CommonFreeUseParam")
        if not update or not submit or not displayed or not palette or not data_field
            or (family=="hunter" and (not ctrl_field or not master or not servant))
            or (family=="buddy" and (not get_ctrl or not variation or not common)) then return false end
        return function(registration)
            local armed,confirmed,submitted=false,false,false
            local key="rise_rehydrated_status_"..family
            local color_key=key.."_color"
            sdk.hook(update,function(args)
                if not confirmed then confirmed=registration.observe(false);if not confirmed then return end end
                local active=armed and enabled(family)
                if not active and scope_count==0 then return end
                local id=thread.get_id()
                local pool=scopes[id]
                if not pool then pool={depth=0,frames={},colors={}};scopes[id]=pool end
                pool.depth=pool.depth+1;scope_count=scope_count+1
                local context=pool.frames[pool.depth]
                if not context then context={};pool.frames[pool.depth]=context end
                -- Even when this category is off, nested calls must not use the outer actor's scope.
                context.pool,context.family,context.active=pool,family,active
                context.state_arg,context.actor_arg=args[2],args[3]
                thread.get_hook_storage()[key]=context
                if active then info[family.."_updates"]=info[family.."_updates"]+1 end
            end,function(retval)
                if scope_count==0 then return retval end
                local context=thread.get_hook_storage()[key]
                if context then
                    local pool=context.pool
                    pool.depth=pool.depth-1;scope_count=scope_count-1
                    context.state_arg,context.actor_arg,context.state,context.actor=nil,nil,nil,nil
                    context.controller,context.category,context.colors=nil,nil,nil
                    context.active=false
                end
                return retval
            end)
            local function apply_color(args,pool,context)
                if context.state==nil then
                    local state=sdk.to_managed_object(context.state_arg)
                    context.state=typed(state,effect) and state or false
                end
                if not context.state then return end
                local index=displayed:get_data(context.state)
                -- Attack=0, Defence=1; reject other effects before resolving the actor.
                if index~=0 and index~=1 then return end
                if context.actor==nil then
                    local actor=sdk.to_managed_object(context.actor_arg)
                    context.actor=typed(actor,owner) and actor or false
                    if not context.actor then return end
                    local controller
                    if family=="hunter" then controller=ctrl_field:get_data(actor) else controller=get_ctrl:call(actor) end
                    if not typed(controller,ctrl) then return end
                    context.controller=get_address(controller)
                    if family=="hunter" then
                        local follower,is_self=servant:call(actor),master:call(actor)
                        if type(follower)~="boolean" or type(is_self)~="boolean" then return end
                        context.category=follower and "followers" or is_self and "self" or "other"
                    else
                        local kind=variation:call(controller)
                        context.category=kind==0 and "palico" or kind==1 and "palamute" or nil
                    end
                end
                if not context.controller or sdk.to_int64(args[2])~=context.controller
                    or not context.category or not selected(context.category) then return end
                local factor=cfg["buff_"..context.category.."_intensity"]
                if not context.colors then
                    local data=data_field:get_data(context.actor)
                    if family=="buddy" then
                        if not typed(data,buddy_data) then return end
                        data=common:get_data(data)
                    end
                    if not typed(data,palette_type) then return end
                    local colors=palette:get_data(data)
                    if not colors or colors:get_size()<2 then return end
                    context.colors=colors
                end
                local source=context.colors:get_element(index)
                if not source then return end
                local x,y,z,w=read_color(args[3])
                if not finite(x) or not finite(y) or not finite(z) or not finite(w) then return end
                local sx,sy,sz,sw=read_color(source)
                if x~=sx or y~=sy or z~=sz or w~=sw then return end
                local cache=pool.colors[family]
                if not cache then cache={};pool.colors[family]=cache end
                -- Never mutate cached value types; a nested call may still use them.
                local copy=cache[index]
                if copy and copy.x==x and copy.y==y and copy.z==z and copy.w==w and copy.factor==factor then
                    info.cache_hits=info.cache_hits+1
                else
                    local color=sdk.to_valuetype(args[3],color_type)
                    if not color then return end
                    color:set_field("x",x*factor+0.0);color:set_field("y",y*factor+0.0);color:set_field("z",z*factor+0.0)
                    local pointer=sdk.to_ptr(color:address())
                    if not pointer then return end
                    copy={value=color,pointer=pointer,x=x,y=y,z=z,w=w,factor=factor}
                    cache[index]=copy;info.color_copies=info.color_copies+1
                end
                -- Keep the value type alive until the hooked call returns, even if the cache resets.
                thread.get_hook_storage()[color_key]=copy.value
                args[3]=copy.pointer
                info[family.."_overrides"]=info[family.."_overrides"]+1
            end
            sdk.hook(submit,function(args)
                if not submitted then submitted=registration.observe();if not submitted then return end end
                if not armed or not enabled(family) then return end
                local pool=scopes[thread.get_id()]
                local context=pool and pool.frames[pool.depth]
                if not context or not context.active or context.family~=family then return end
                local ok,err=pcall(apply_color,args,pool,context)
                if not ok then problem("Submit status buff "..family,err) end
            end,function(retval) return retval end)
            armed=true
        end
    end
    local prepared={}
    local function capability(...)
        local ok,result=pcall(prepare,...)
        if not ok then problem("Install status glow",result);return false end
        if type(result)=="function" then prepared[#prepared+1]={family=(...),register=result};return true end
        return false
    end
    api.hunter=capability("hunter","snow.player.PlayerEffectControl","snow.player.PlayerQuestBase","snow.player.PlayerMaterialCtrl")
    api.buddy=capability("buddy","snow.otomo.OtomoEffectCtrl","snow.otomo.OtomoQuestBase","snow.otomo.OtomoMaterialCtrl")
    if #prepared>0 then
        -- Both update scopes are needed to isolate nested calls from unselected families.
        job=require("RiseRehydrated/hooks")(function(registration)
            local complete=0
            for _,entry in ipairs(prepared) do
                local ok,err=pcall(entry.register,registration)
                if ok then complete=complete+1
                else api[entry.family]=false;problem("Install status glow "..entry.family,err) end
            end
            if complete==0 then error("No status buff hooks could be registered") end
        end,function(err)
            api.hunter,api.buddy=false,false;problem("Install status glow",err)
        end)
        info.installation=job.info
        function api.tick()
            if job.info.state=="idle" then
                job.request((api.hunter and enabled("hunter")) or (api.buddy and enabled("buddy")))
            end
        end
    end
    return api
end
