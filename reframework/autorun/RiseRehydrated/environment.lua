-- Context bindings ----------------------------------------------------------
return function(cfg,fail,clock)
    local settings=require("RiseRehydrated/settings")
    clock=clock or os.clock -- On Windows, os.clock measures wall time, not CPU time.
    -- Apply location rules without changing the saved global settings.
    local effective=setmetatable({}, {__index=cfg})
    local api={effective=effective,view={available=false,effective=effective,sources={},active={},overrides=0}}
    local view=api.view
    local areas=require("RiseRehydrated/environment_areas")(fail)
    view.areas=areas.view
    local function type_def(name) return sdk.find_type_definition(name) end
    local function method(td,name) return td and td:get_method(name) end
    local function field(td,name) return td and td:get_field(name) end
    local function singleton(td)
        local parent=td and td:get_parent_type()
        local instance=field(parent,"_Instance")
        return instance and instance:is_static() and instance or nil
    end
    local game,game_status,states,maps,area,stage={},nil,{}, {},{},{}
    local ready,problem=pcall(function()
        local td=type_def("snow.SnowGameManager")
        game=singleton(td);game_status=field(td,"_CurrentStatus")
        local enum=type_def("snow.SnowGameManager.StatusType")
        for _,name in ipairs({"Village","Quest","Title"}) do
            local definition=field(enum,name)
            local value=definition and definition:get_data(nil)
            if not settings.finite(value) or value%1~=0 then error("Game-state enum unavailable: "..name) end
            states[name]=value
        end
        if not game or not game_status then error("Game-state fields unavailable") end
        for _,kind in ipairs({"quest","village"}) do
            local name=kind=="quest" and "snow.QuestMapManager" or "snow.VillageMapManager"
            local definition=type_def(name)
            local location=type_def(kind=="quest" and "snow.player.PlayerManager" or "snow.VillageAreaManager")
            area[kind]={instance=singleton(location),current=method(location,kind=="quest" and "getMasterPlayerAreaNo" or "getCurrentAreaNo")}
            local identity=kind=="quest" and definition or location
            local map={instance=singleton(definition),current=method(identity,kind=="quest" and "get_CurrentMapNo" or "get_CurrentVillageNo"),
                switching=method(definition,"get_IsMapSwitching"),ids={}}
            local values=type_def(kind=="quest" and name..".MapNoType" or "snow.VillageDefine.VillageNo")
            for _,entry in ipairs(settings.environment_maps) do
                if entry.kind==kind then
                    local value=field(values,entry.enum)
                    value=value and value:get_data(nil)
                    if settings.finite(value) and value%1==0 then map.ids[value]=entry.id end
                end
            end
            if map.instance and map.current and map.switching and next(map.ids)
                and (kind=="quest" or area[kind].instance) then maps[kind]=map end
        end
        if not next(maps) then error("Rise map APIs unavailable") end
        local manager=type_def("snow.stage.StageManager")
        local time=type_def("snow.stage.StageTimeChange")
        stage={instance=singleton(manager),count=method(manager,"getStageTimeChangeCount"),current=method(manager,"getStageTimeChange"),
            hour=field(time,"_CurrentTimeHour"),minute=field(time,"_CurrentTimeMinute"),second=field(time,"_CurrentTimeSeconds")}
        view.clock_available=stage.instance~=nil and stage.count~=nil and stage.current~=nil
            and stage.hour~=nil and stage.minute~=nil and stage.second~=nil
        view.available=true
    end)
    if not ready then view.error=tostring(problem) end

    local rules_ref,compiled={},{}
    local capabilities
    local has_rules,has_work,has_fog_work=false,false,false
    local dirty,requested,next_poll,previous_time=true,false,0,nil
    local context,signature,transition
    local invalid_clock_frames=0

    -- Rule compilation and location -----------------------------------------
    local function clear()
        for key in pairs(effective) do effective[key]=nil end
        -- Preserve empty views during idle frames; replace populated snapshots when clearing.
        if next(view.sources) then view.sources={} end
        if next(view.active) then view.active={} end
        view.overrides=0
        view.transition=false;transition=nil
    end
    local function compile()
        compiled={};has_rules,has_work,has_fog_work=false,false,false
        for key,rule in pairs(cfg.environment_rules or {}) do
            if rule.enabled~=false then
                local supported={}
                for _,control in ipairs(settings.environment_controls) do
                    if (not capabilities or capabilities[control.cap]) and rule[control.key]~=nil then
                        supported[control.key]=rule[control.key]
                        for _,value in ipairs(control.values) do supported[value]=rule[value] end
                        if rule[control.key] or cfg[control.key] then
                            has_work=true
                            if control.section=="fog" then has_fog_work=true end
                        end
                    end
                end
                if next(supported) then compiled[key]=supported;has_rules=true end
            end
        end
        rules_ref=cfg.environment_rules
    end
    local function read_context()
        local object=game:get_data(nil)
        local state=object and game_status:get_data(object)
        local kind=state==states.Quest and "quest" or state==states.Village and "village" or nil
        if not kind then return nil,state==states.Title and "Title screen: using global settings." or "No active map: using global settings." end
        local map=maps[kind]
        object=map and map.instance:get_data(nil)
        if not object then return nil,"Map not ready: using global settings." end
        local switching=map.switching:call(object)
        if switching~=false then return nil,"Changing map: using global settings." end
        local location=area[kind]
        local location_object
        if kind=="village" then
            location_object=location.instance:get_data(nil)
            if not location_object then return nil,"Village not ready: using global settings." end
            -- _IsChangingVillage can stay set after arrival; map switching guards loading.
            -- CurrentVillageNo distinguishes villages that share an internal map index.
            object=location_object
        end
        local id=map.ids[map.current:call(object)]
        if not id then return nil,"Unknown map: using global settings." end
        local result={map=id,period="unknown"}
        if kind=="quest" then location_object=location and location.instance and location.instance:get_data(nil) end
        if location_object and location.current then
            local value=location.current:call(location_object)
            if settings.finite(value) and value%1==0 and value>=0 and value<=15 then result.area=tostring(value) end
        end
        if view.clock_available then
            object=stage.instance:get_data(nil)
            local count=object and stage.count:call(object)
            if settings.finite(count) and count%1==0 and count>0 and count<=32 then
                -- Require a stage clock; fallback noon/false values do not identify daytime.
                for index=0,count-1 do
                    local time=stage.current:call(object,index)
                    if time then
                        local hour,minute,second=stage.hour:get_data(time),stage.minute:get_data(time),stage.second:get_data(time)
                        if settings.finite(hour) and hour%1==0 and hour>=0 and hour<24
                            and settings.finite(minute) and minute%1==0 and minute>=0 and minute<60
                            and settings.finite(second) and second%1==0 and second>=0 and second<60 then
                            result.period=(hour>=6 and hour<18) and "day" or "night"
                            result.time=string.format("%02d:%02d",hour,minute)
                            break
                        end
                    end
                end
            end
        end
        return result
    end

    -- Resolution and transitions --------------------------------------------
    local function context_signature(value)
        return value and (value.map..":"..(value.area or "?")..":"..value.period) or ""
    end
    local function advance(now)
        if not transition then return end
        local progress=math.max(0,math.min(1,(now-transition.start)/transition.duration))
        local weight=progress*progress*(3-2*progress)
        for key,start in pairs(transition.values) do effective[key]=start+(transition.target[key]-start)*weight end
        if progress>=1 then transition=nil;view.transition=false end
    end
    local function resolve(now,blend)
        if not context then clear();return end
        local target,sources=settings.environment_resolve(cfg,context,compiled)
        local values={}
        -- Blend values only when the control stays active; switches change immediately.
        if blend and cfg.environment_transition>0 then
            for _,control in ipairs(settings.environment_controls) do
                local visible=control.section=="exposure" and not cfg.disable_tonemapping
                    or control.section=="fog" and not effective.disable_fog and not target.disable_fog
                if visible and effective[control.key]==true and target[control.key]==true then
                    for _,key in ipairs(control.values) do
                        if effective[key]~=target[key] then values[key]=effective[key] end
                    end
                end
            end
        end
        for key,value in pairs(target) do effective[key]=value end
        transition=nil;view.transition=false
        if next(values) then
            transition={values=values,target=target,start=now,duration=cfg.environment_transition}
            view.transition=true;advance(now)
        end
        local active,seen,count={},{},0
        for _,control in ipairs(settings.environment_controls) do
            local key=sources[control.key]
            if key then
                count=count+1
                if not seen[key] then seen[key]=true;active[#active+1]=key end
            end
        end
        table.sort(active)
        view.sources,view.active,view.overrides=sources,active,count
    end

    -- Update scheduling -----------------------------------------------------
    function api.changed(key)
        if key~=nil and not settings.affects_environment(key) then return end
        if key==nil or settings.recompiles_environment(key) then rules_ref=nil end
        dirty=true
        if not cfg.enabled or not cfg.environment_profiles then
            clear();context=nil;signature=nil;view.map,view.area,view.period,view.time=nil,nil,nil,nil
        end
    end
    function api.configure(caps)
        capabilities={}
        for _,control in ipairs(settings.environment_controls) do capabilities[control.cap]=caps[control.cap]==true end
        rules_ref=nil;dirty=true
    end
    function api.refresh()
        if cfg.enabled and cfg.environment_profiles then requested=true end
    end
    function api.tick()
        areas.tick() -- Save pending area history changes.
        if not cfg.enabled or not cfg.environment_profiles then
            if context or transition or next(effective) then clear() end
            context=nil;signature=nil;requested=false;next_poll=0
            view.map,view.area,view.period,view.time=nil,nil,nil,nil
            view.reason="Environment Profiles are off. Global settings apply."
            return
        end
        if not view.available then clear();return end
        if rules_ref~=cfg.environment_rules then compile();dirty=true end
        local needed=has_work and (has_fog_work or not cfg.disable_tonemapping)
        if not needed and not requested then
            clear();context=nil;signature=nil;next_poll=0
            view.reason=not has_rules and "No enabled rules. Use Edit rule for here to start, or choose a map in the rule editor."
                or not has_work and "These rules do not change an active control. Global settings apply."
                or "Exposure rules are suspended while tonemapping is disabled."
            return
        end
        local now=clock()
        local valid_time=settings.finite(now) and now>=0
        if not valid_time then now=0;invalid_clock_frames=invalid_clock_frames+1 end
        if previous_time and now<previous_time then next_poll=now;transition=nil;view.transition=false;dirty=true end
        previous_time=now
        advance(now)
        -- Reuse the cached location for menu edits to avoid extra game queries.
        if dirty and context then resolve(now,false);dirty=false end
        if requested or dirty or (valid_time and now>=next_poll) or (not valid_time and invalid_clock_frames%15==0) then
            local was=context
            local ok,value,reason=pcall(read_context)
            if not ok then
                view.error=tostring(value);fail("Environment Profiles",value)
                value=nil;reason="Location could not be read. Global settings apply."
            else view.error=nil end
            local next_signature=context_signature(value)
            local changed=next_signature~=signature
            context=value;signature=next_signature
            if value then
                areas.observe(value)
                if requested then areas.scan(value) end
            end
            view.map,view.area,view.period,view.time=value and value.map,value and value.area,value and value.period,value and value.time
            view.reason=reason
            if dirty or changed then
                resolve(now,valid_time and changed and not dirty and was~=nil and value~=nil and was.map==value.map)
            end
            next_poll=now+0.2;dirty=false;requested=false
        end
    end
    function api.save() return areas.save() end
    function api.reset() clear();context=nil;requested=false;signature=nil;areas.save() end
    return api
end
