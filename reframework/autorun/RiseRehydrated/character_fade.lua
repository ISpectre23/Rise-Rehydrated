-- Bindings and categories ---------------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type,set_field=managed.get_address,managed.get_type_definition,managed.set_field
return function(cfg,status,fail)
    local api={hunter=false,hunter_self=false,buddy=false,npc=false}
    local info={hunter_overrides=0,buddy_overrides=0,npc_overrides=0}
    status.proximity_fade=info
    local stopped=false
    local sources,jobs={},{}
    info.installation={}
    local function td(name) return sdk.find_type_definition(name) end
    local function field(t,name) return t and t:get_field(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function typed(object,t)
        if not object or not t then return object and t end
        local actual=get_type(object)
        return actual==t or actual:is_a(t)
    end
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<math.huge end
    local function enum(name,key)
        local f=field(td(name),key)
        local value=f and f:get_data(nil)
        return finite(value) and value%1==0 and value or nil
    end
    local function singleton(t)
        local f=field(t and t:get_parent_type(),"_Instance")
        return f and f:is_static() and f or nil
    end
    local function problem(family,err)
        info[family.."_error"]=tostring(err)
        fail("Proximity fade "..family,err)
    end
    local function active(family)
        if stopped or not cfg.enabled then return false end
        if family=="hunter" then return cfg.disable_hunter_fade end
        if family=="buddy" then return cfg.disable_buddy_fade end
        return cfg.disable_npc_fade
    end
    function api.tick()
        for family,job in pairs(jobs) do if job.info.state=="idle" then job.request(active(family)) end end
        for _,retry in ipairs(sources) do retry() end
    end
    function api.reset() stopped=true;api.tick() end
    if not thread or not thread.get_hook_storage then return api end

    -- Calculation inputs ---------------------------------------------------
    -- Keep failed restorations until they succeed, even after the option is off.
    local function source_hook(job,family,t,update,descriptor,name,target,select)
        local tops,pending,free={},{},{}
        local open_entries=0
        local key="rise_rehydrated_proximity_"..family
        local function restore_entry(entry)
            if descriptor:get_data(entry.object)==target then set_field(entry.object,name,entry.before) end
        end
        local function drain(address,budget,failed_pre)
            local entry=tops[address]
            while entry and entry.closed and budget>0 do
                budget=budget-1
                local ok,err=pcall(restore_entry,entry)
                if not ok then pending[address]=true;problem(family,err);return end
                local previous=entry.previous
                tops[address]=previous
                entry.object,entry.previous=nil,nil
                -- Pending or nested entries must not be reused by another invocation.
                if not failed_pre and not pending[address] and not previous and #free<8 then free[#free+1]=entry end
                entry=tops[address]
            end
            pending[address]=entry and entry.closed or nil
        end
        sources[#sources+1]=function()
            local remaining=64
            for address in pairs(pending) do
                drain(address,1);remaining=remaining-1
                if remaining==0 then break end
            end
        end
        local function prepare_source(args,storage)
            local object=sdk.to_managed_object(args[2])
            if not typed(object,t) or not select(object) then return end
            local address=get_address(object)
            if pending[address] then drain(address,64);if pending[address] then return end end
            local before=descriptor:get_data(object)
            if not finite(before) then error("Invalid proximity fade value") end
            if before==target then return end
            local count=#free
            local entry=free[count]
            if entry then
                free[count]=nil
                entry.object,entry.before,entry.previous,entry.address=object,before,tops[address],address
                entry.closed=nil
            else entry={object=object,before=before,previous=tops[address],address=address} end
            tops[address]=entry;storage[key]=entry;open_entries=open_entries+1
            set_field(object,name,target)
            info[family.."_overrides"]=info[family.."_overrides"]+1
        end
        local confirmed=false
        sdk.hook(update,function(args)
            if not confirmed then confirmed=job.observe();if not confirmed then return end end
            if not active(family) then return end
            local storage=thread.get_hook_storage()
            local ok,err=pcall(prepare_source,args,storage)
            if not ok then
                local entry=storage[key]
                if entry then
                    open_entries=open_entries-1
                    -- Hook storage still owns this entry while the failed pre unwinds.
                    entry.closed=true;drain(entry.address,64,true);storage[key]=nil
                end
                problem(family,err)
            end
        end,function(retval)
            -- Closed restorations are retried separately and do not need hook storage.
            if open_entries==0 then return retval end
            local storage=thread.get_hook_storage()
            local entry=storage[key];storage[key]=nil
            if entry then
                open_entries=open_entries-1
                entry.closed=true;drain(entry.address,64)
            end
            return retval
        end)
    end

    local function prepare_hunter()
        local ctrl=td("snow.player.PlayerMaterialCtrl")
        local player=td("snow.player.PlayerBase")
        local update=method(ctrl,"update()")
        local value=field(ctrl,"_CameraDissolve")
        local mode=field(ctrl,"<DissolveControlType>k__BackingField")
        local owner=field(ctrl,"_RefPlayerBase")
        local master=method(player,"isMasterPlayer()")
        local camera_mode=enum("snow.player.DissolveControlType","PositionRelatedCamera")
        if not update or not value or not mode or camera_mode==nil then return false end
        api.hunter_self=owner~=nil and master~=nil
        return function(job)
            source_hook(job,"hunter",ctrl,update,value,"_CameraDissolve",1.0,function(object)
                if mode:get_data(object)~=camera_mode then return false end
                if not cfg.hunter_fade_self_only then return true end
                if not api.hunter_self then return false end
                local actor=owner:get_data(object)
                return typed(actor,player) and master:call(actor)==true
            end)
        end
    end

    -- Buddy camera output --------------------------------------------------
    local function prepare_buddy()
        local ctrl=td("snow.otomo.OtomoMaterialCtrl")
        local buddy=td("snow.otomo.OtomoBase")
        local quest_param=td("snow.otomo.OtomoQuestParam")
        local update=method(ctrl,"updateDissolve()")
        local mode=field(ctrl,"<DissolveNowMode>k__BackingField")
        local kind=field(ctrl,"<Variation>k__BackingField")
        local request=field(ctrl,"_DissolveType")
        local value=field(ctrl,"Dissolve")
        local owner=field(ctrl,"<OwnerOtomo>k__BackingField")
        local ride=field(buddy,"_RideState")
        local params=field(buddy,"<OtQuestParam>k__BackingField")
        local owner_id=field(quest_param,"<MasterPlayerID>k__BackingField")
        local players=td("snow.player.PlayerManager")
        local players_instance=singleton(players)
        local get_player=method(players,"getPlayer(snow.player.PlayerIndex)")
        local player=td("snow.player.PlayerBase")
        local material=field(player,"_RefPlayerMaterialCtrl")
        local hunter_ctrl=td("snow.player.PlayerMaterialCtrl")
        local hunter_mode=field(hunter_ctrl,"<DissolveControlType>k__BackingField")
        local camera_mode=enum("snow.otomo.OtomoMaterialCtrl.DissolveMode","Camera")
        local appear=enum("snow.otomo.OtomoMaterialCtrl.DissolveType","Appear")
        local airou,dog=enum("snow.otomo.OtomoDef.OtVariation","OtAirou"),enum("snow.otomo.OtomoDef.OtVariation","OtDog")
        local riding=enum("snow.otomo.OtomoDef.DogRideState","Ridding")
        local owner_camera_mode=enum("snow.player.DissolveControlType","PositionRelatedCamera")
        if not update or not mode or not kind or not request or not value or not owner or not ride or not params
            or not owner_id or not players_instance or not get_player or not material or not hunter_mode
            or camera_mode==nil or appear==nil or airou==nil or dog==nil or riding==nil or owner_camera_mode==nil then return false end
        return function(job)
            local key="rise_rehydrated_proximity_buddy"
            local open_entries=0
            local function apply_output(argument)
                local object=sdk.to_managed_object(argument)
                if not typed(object,ctrl) or mode:get_data(object)~=camera_mode then return end
                local variation=kind:get_data(object)
                if variation~=airou and variation~=dog then return end
                local actor=owner:get_data(object)
                if not typed(actor,buddy) then return end
                if variation==dog and ride:get_data(actor)==riding then
                    -- Mounted dogs copy their owner's visibility, including event fades.
                    local data=params:get_data(actor)
                    local manager=players_instance:get_data(nil)
                    if not typed(data,quest_param) or not manager then return end
                    local id=owner_id:get_data(data)
                    if not finite(id) or id%1~=0 or id<0 or id>=8 then return end
                    local hunter=get_player:call(manager,id)
                    local source=typed(hunter,player) and material:get_data(hunter)
                    if not typed(source,hunter_ctrl) or hunter_mode:get_data(source)~=owner_camera_mode then return end
                end
                local current=value:get_data(object)
                if not finite(current) or current<0 or current>1 then error("Invalid buddy fade value") end
                -- Camera requests are written inline, so changing the setter would miss them.
                if request:get_data(object)~=appear then set_field(object,"_DissolveType",appear) end
                if current~=1 then set_field(object,"Dissolve",1.0) end
                info.buddy_overrides=info.buddy_overrides+1
            end
            local confirmed=false
            sdk.hook(update,function(args)
                if not confirmed then confirmed=job.observe();if not confirmed then return end end
                if active("buddy") and args[2]~=nil then
                    thread.get_hook_storage()[key]=args[2];open_entries=open_entries+1
                end
            end,function(retval)
                if open_entries==0 then return retval end
                local storage=thread.get_hook_storage()
                local argument=storage[key];storage[key]=nil
                if argument~=nil then open_entries=open_entries-1 end
                if not argument or not active("buddy") then return retval end
                local ok,err=pcall(apply_output,argument)
                if not ok then problem("buddy",err) end
                return retval
            end)
        end
    end

    -- NPC proximity threshold ----------------------------------------------
    local function prepare_npc()
        local t=td("snow.npc.NpcDissolve")
        local update=method(t,"update()")
        local near=field(t,"_Near")
        local enabled=field(t,"<EnableUpdate>k__BackingField")
        local linked=field(t,"<Linked>k__BackingField")
        if not update or not near or not enabled or not linked then return false end
        -- Leave far culling and event requests to the original update.
        return function(job)
            source_hook(job,"npc",t,update,near,"_Near",0.0,function(object)
                return enabled:get_data(object)==true and linked:get_data(object)==false
            end)
        end
    end
    local deferred=require("RiseRehydrated/hooks")
    for _,family in ipairs({{"hunter",prepare_hunter},{"buddy",prepare_buddy},{"npc",prepare_npc}}) do
        local ok,result=pcall(family[2])
        local name=family[1]
        if ok and type(result)=="function" then
            api[name]=true
            jobs[name]=deferred(result,function(err) api[name]=false;problem(name,err) end)
            info.installation[name]=jobs[name].info
        elseif not ok then problem(name,result) end
    end
    return api
end
