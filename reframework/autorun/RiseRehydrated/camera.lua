-- Camera bindings and contexts ---------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type,set_field=managed.get_address,managed.get_type_definition,managed.set_field
return function(cfg,status,fail)
    local settings=require("RiseRehydrated/settings")
    local api={available=false,distance=false,contexts={}}
    local stopped=false
    local controls={}
    local function td(name) return sdk.find_type_definition(name) end
    local function field(t,name) return t and t:get_field(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function singleton(t)
        local parent=t and t:get_parent_type();local value=field(parent,"_Instance")
        return value and value:is_static() and value or nil
    end
    local function enum(t,name)
        local f=field(t,name);local value=f and f:get_data(nil)
        if settings.finite(value) and value%1==0 then return value end
    end
    local function typed(object,t) return object and t and get_type(object):is_a(t) end
    local function same(a,b)
        if not settings.finite(a) or not settings.finite(b) then return false end
        -- Native Single fields round large depth values more than small angles.
        return math.abs(a-b)<=math.max(0.00001,math.max(math.abs(a),math.abs(b))*0.00000006)
    end
    local suggestion=td("snow.camera.CameraSuggestion_PlayerCamera")
    local camera=td("snow.CameraManager")
    local camera_instance=singleton(camera)
    local camera_kind=field(camera,"_NowCameraType")
    local player_ref=field(camera,"_RefPlayerCameraBehavior")
    local player_kind=enum(td("snow.CameraManager.CameraType"),"PlayerCamera")
    local player_camera=td("snow.camera.PlayerCamera")
    local suggestion_ref=field(player_camera,"_RefCameraSuggestion")
    local action_ref=field(player_camera,"_ActionCtrl")
    local aim_ref=field(player_camera,"_RefAimModeCamera")
    local aiming=field(td("snow.camera.AimModeCamera"),"_IsAimMode")
    local controller=td("snow.camera.PlayerCameraActionCtrl")
    local action_field=field(controller,"_CurrentAction")
    local data_field=field(controller,"_CurrentDataType")
    local actions=td("snow.camera.PlayerCameraActionCtrl.ActionId")
    local fsm_action=enum(actions,"FSM_CameraParamData")
    local fsm_types=td("snow.camera.FsmCameraParamData_Base.DataType")
    local regular_data={}
    for _,name in ipairs({"ReturnDefault","AngleLimit","AngleLimitGimmick","AimMode"}) do
        local value=enum(fsm_types,name);if value then regular_data[value]=true end
    end
    local regular={}
    for _,name in ipairs({"Default","DamageSmash","ResetTargetDirection","FSM_Default","FSM_ResetTargetDirection"}) do
        local value=enum(actions,name);if value then regular[value]=true end
    end
    local action_context={}
    for _,context in ipairs(settings.fov_contexts) do
        if context.actions then
            local available=true
            for _,name in ipairs(context.actions) do
                local value=enum(actions,name)
                if value then action_context[value]=context.id else available=false end
            end
            api.contexts[context.id]=available
        end
    end
    local players=td("snow.player.PlayerManager")
    local player_instance=singleton(players)
    local find_player=method(players,"findMasterPlayer()")
    local player_type=td("snow.player.PlayerBase")
    local weapon_on=method(player_type,"isWeaponOn()")
    local regular_available=next(regular)~=nil and aim_ref~=nil and aiming~=nil
    api.contexts.aiming=regular_available
    api.contexts.sheathed=regular_available and player_instance~=nil and find_player~=nil and weapon_on~=nil
    api.contexts.drawn=api.contexts.sheathed
    local game=td("snow.SnowGameManager")
    local game_instance=singleton(game)
    local game_status=field(game,"_CurrentStatus")
    local states=td("snow.SnowGameManager.StatusType")
    local village,quest=enum(states,"Village"),enum(states,"Quest")
    local playing=method(td("snow.eventcut.EventManager"),"get_Playing()")

    -- Camera selection -----------------------------------------------------
    local function context_for(object,key)
        local manager=camera_instance:get_data(nil)
        if not manager or camera_kind:get_data(manager)~=player_kind then return end
        local player=player_ref:get_data(manager)
        if not typed(player,player_camera) then return end
        local source=suggestion_ref:get_data(player)
        if not source or (object and source~=object) then return end
        local current=game_instance:get_data(nil)
        local state=current and game_status:get_data(current)
        if state~=village and state~=quest then return end
        if playing:call(nil)~=false then return end
        local ctrl=action_ref:get_data(player)
        if not typed(ctrl,controller) then return end
        local action=action_field:get_data(ctrl)
        local data=action==fsm_action and data_field and data_field:get_data(ctrl) or nil
        local id=action_context[action]
        if id then return api.contexts[id] and id or nil,player,manager,action,data,source end
        if not regular[action] and not (action==fsm_action and data_field and regular_data[data]) then return end
        if not regular_available then return end
        local aim=aim_ref:get_data(player)
        if not aim then return end
        local is_aiming=aiming:get_data(aim)
        if is_aiming==true then return "aiming",player,manager,action,data,source end
        if is_aiming~=false or not api.contexts.sheathed then return end
        if settings.camera_value(cfg,key,"sheathed")==nil and settings.camera_value(cfg,key,"drawn")==nil then return end
        local player_manager=player_instance:get_data(nil)
        local master=player_manager and find_player:call(player_manager)
        if not typed(master,player_type) then return end
        local drawn=weapon_on:call(master)
        if drawn==true then return "drawn",player,manager,action,data,source
        elseif drawn==false then return "sheathed",player,manager,action,data,source end
    end

    -- Scoped calculation inputs --------------------------------------------
    local function install(control)
        local info={overrides=0};status[control.key]=info
        if not control.calc or not control.read or not control.write then return false end
        local heads,blocked={},{}
        local equal=control.equal or same
        local storage_key="rise_rehydrated_"..control.key
        local function problem(err) info.error=tostring(err);fail(control.label,err) end
        local function active() return not stopped and cfg.enabled and settings.camera_active(cfg,control.key) end
        local function restore_input(entry)
            local current,snapshot=control.read(entry.object)
            if control.restore then control.restore(entry,current)
            elseif equal(current,entry.target) and not equal(entry.before,entry.target) then
                control.write(entry.object,entry.before,snapshot)
            end
        end
        local function restore(entry)
            if entry.done then return true end
            local top=heads[entry.key]
            while top~=entry do
                if not top or not top.closed or not restore(top) then return false end
                top=heads[entry.key]
            end
            local ok,err=pcall(restore_input,entry)
            if not ok then problem(err);return false end
            heads[entry.key]=entry.parent;entry.done=true
            return true
        end
        function control.tick()
            for _,entry in pairs(heads) do
                while entry and entry.closed do
                    if not restore(entry) then break end
                    entry=heads[entry.key]
                end
            end
            for id,blocked_value in pairs(blocked) do
                local value,key=settings.camera_value(cfg,control.key,id)
                if not cfg.enabled or value~=blocked_value.value or key~=blocked_value.key then
                    blocked[id]=nil;info.error=nil
                end
            end
            if not active() then
                info.context,info.base,info.actual=nil,nil,nil
                if control.idle then control.idle() end
            end
        end
        function control.reset()
            for _,entry in pairs(heads) do
                while entry do
                    entry.closed=true
                    if not restore(entry) then break end
                    entry=heads[entry.key]
                end
            end
            info.context,info.base,info.actual=nil,nil,nil
            if control.idle then control.idle() end
        end
        local function prepare_input(args,storage)
            local object=sdk.to_managed_object(args[2])
            if not typed(object,suggestion) then return end
            local key=get_address(object)
            local parent=heads[key]
            if parent and parent.closed then
                if not restore(parent) then return end
                parent=heads[key]
            end
            local id,player,manager,action,data
            if active() then id,player,manager,action,data=context_for(object,control.key) end
            local value,value_key
            if id then value,value_key=settings.camera_value(cfg,control.key,id) end
            if value~=nil and blocked[id] and blocked[id].value==value and blocked[id].key==value_key then value=nil end
            local enabled=value~=nil
            if not parent and not enabled then info.context,info.base,info.actual=id,nil,nil;return end
            local before,snapshot=control.read(object)
            if not control.valid_input(before) then return end
            -- Nested vanilla calls must not inherit an outer custom input.
            local clean=control.clean and control.clean(before,parent)
                or (parent and equal(before,parent.target) and parent.clean or before)
            if enabled and (not settings.finite(value) or value<control.min or value>control.max) then return end
            local target=enabled and control.target(clean,value,id,player,manager,action,data,object) or clean
            if not control.valid_input(target) then return end
            local entry={object=object,key=key,parent=parent,before=before,clean=clean,target=target,
                context=id,custom=enabled,value=value,value_key=value_key}
            heads[key]=entry;storage[storage_key]=entry
            if not equal(before,target) then control.write(object,target,snapshot) end
        end
        local function read_output(entry)
            if entry.custom then
                local actual=control.output and control.output:get_data(entry.object) or entry.target
                if control.output and not control.valid_input(actual) then
                    -- Reject an invalid animated projection before the player camera uses it.
                    set_field(entry.object,"_Fov_Output",entry.clean+0.0)
                    blocked[entry.context]={value=entry.value,key=entry.value_key}
                    error("The resulting field of view was invalid. This situation uses vanilla until its value or mode changes, or its override is turned off.")
                end
                info.context=entry.context
                info.base=control.measure and control.measure(entry.clean) or entry.clean
                info.actual=control.measure and control.measure(actual) or actual
                info.overrides=info.overrides+1
            end
        end
        local ok,err=pcall(function()
            sdk.hook(control.calc,function(args)
                local storage=thread.get_hook_storage();storage[storage_key]=nil
                if not active() and next(heads)==nil then return end
                local success,err=pcall(prepare_input,args,storage)
                if not success then
                    local entry=storage[storage_key]
                    if entry then entry.closed=true;restore(entry) end
                    problem(err)
                end
            end,function(retval)
                local storage=thread.get_hook_storage();local entry=storage[storage_key];storage[storage_key]=nil
                if entry and not entry.done then
                    local success,err=pcall(read_output,entry)
                    entry.closed=true;restore(entry)
                    if not success then problem(err) end
                end
                return retval
            end)
        end)
        if ok then controls[#controls+1]=control else problem(err) end
        return ok
    end
    function api.tick() for _,control in ipairs(controls) do control.tick() end end
    function api.reset()
        stopped=true
        for _,control in ipairs(controls) do control.reset() end
    end
    if not thread or not thread.get_hook_storage or not suggestion
        or not camera_instance or not camera_kind or not player_ref or player_kind==nil
        or not suggestion_ref or not action_ref or not action_field or not game_instance or not game_status
        or village==nil or quest==nil or not playing or not playing:is_static() then return api end

    -- Independent FOV and depth inputs --------------------------------------
    local fov_base=field(suggestion,"_Fov_PlayerAction")
    local fov_output=field(suggestion,"_Fov_Output")
    api.available=install({key="fov",label="Field of view",calc=fov_output and method(suggestion,"CalcSuggestion_FOV()"),
        read=fov_base and function(object) return fov_base:get_data(object) end,
        write=fov_base and function(object,value) set_field(object,"_Fov_PlayerAction",value+0.0) end,
        output=fov_output,min=20,max=120,target=function(_,value) return value end,
        valid_input=function(value) return settings.finite(value) and value>0 and value<179 end,
    })
    -- Native distance calibration ------------------------------------------
    local observed
    local parameter_ref=field(camera,"_RefCameraParam_UserData")
    local parameters=td("snow.camera.CameraParam_UserData")
    local normal_table=field(parameters,"_RefUserData")
    local dog_table=field(parameters,"_RefUserData_Dog")
    local percent=field(parameters,"_CameraOfsZPercent_UserSetting")
    local reflect=td("snow.camera.CameraParam_UserData.ReflectCameraOffset")
    local no_reflect,z_only=enum(reflect,"NoReflect"),enum(reflect,"ReflectAxisZ")
    local normal,dog,dog_axis=enum(reflect,"Reflect"),enum(reflect,"Reflect_Dog"),enum(reflect,"ReflectAxisZ_Dog")
    local calibration=td("snow.camera.CameraUserData_OptionMenuCameraOffset")
    local vec_type=td("via.vec3")
    local vec_y,vec_z=field(vec_type,"y"),field(vec_type,"z")
    local curve_fields={}
    for _,name in ipairs({"_OfsZPercent_Nearest","_OfsZPercent_Farest","_OfsY_Nearest",
        "_OfsY_Nearest_StartPercent","_OfsY_Farest","_OfsY_Farest_StartPercent"}) do
        curve_fields[#curve_fields+1]=field(calibration,name) or false
    end
    local function height(curve,p)
        local near,far,near_y,near_start,far_y,far_start=table.unpack(curve)
        local y=0
        if p<=near_start and near<near_start then y=y+near_y*(near_start-p)/(near_start-near) end
        if p>=far_start and far_start<far then y=y+far_y*(p-far_start)/(far-far_start) end
        return y
    end
    local function compensation(value,id,player,manager,action,data,source)
        local o=observed
        if value==1 or not o or o.id~=id or o.player~=player or o.manager~=manager or o.action~=action or o.data~=data
            or o.source~=source or parameter_ref:get_data(manager)~=o.parameters then return 0 end
        -- Extend the native curve, including its branch conditions, beyond the option slider.
        return height(o.curve,o.percent*value)-height(o.curve,o.percent)
    end
    local function finite_single(value)
        return settings.finite(value) and math.abs(value)<=3.4028234663852886e38
    end
    local function valid_vector(v) return v and finite_single(v.x) and finite_single(v.y) and finite_single(v.z) end
    local function equal_vector(a,b) return same(a.x,b.x) and same(a.y,b.y) and same(a.z,b.z) end
    local offset=field(suggestion,"_CameraOfs_PlayerAction")
    local vector=Vector3f and Vector3f.new
    local function copy(v,y,z) return vector(v.x,y or v.y,z or v.z) end
    local function write_offset(object,value) set_field(object,"_CameraOfs_PlayerAction",value) end
    api.distance=install({key="camera_distance",label="Camera distance",calc=method(suggestion,"CalcSuggestion_CameraOfs()"),
        read=offset and vector and function(object)
            local value=offset:get_data(object)
            if not valid_vector(value) then error("The camera offset is unavailable or invalid.") end
            -- REField:get_data returns a separate Vector3f for via.vec3.
            return value
        end,
        write=offset and vector and write_offset,
        equal=equal_vector,measure=function(v) return v.z end,
        clean=function(value,parent)
            if not parent then return value end
            return copy(value,same(value.y,parent.target.y) and parent.clean.y or value.y,
                same(value.z,parent.target.z) and parent.clean.z or value.z)
        end,
        restore=function(entry,current)
            -- Restore each owned axis independently; newer engine writes take priority.
            local y=same(current.y,entry.target.y) and entry.before.y or current.y
            local z=same(current.z,entry.target.z) and entry.before.z or current.z
            local target=copy(current,y,z)
            if not equal_vector(current,target) then write_offset(entry.object,target) end
        end,
        min=0.25,max=3,target=function(clean,value,id,player,manager,action,data,source)
            return copy(clean,clean.y+compensation(value,id,player,manager,action,data,source),clean.z*value)
        end,
        idle=function() observed=nil end,valid_input=valid_vector,
    })
    if not api.distance then return api end
    local convert=method(parameters,"CalcOptionParamCameraOffset(via.vec3, snow.camera.CameraParam_UserData.ReflectCameraOffset)")
    local ready=parameter_ref and normal_table and dog_table and percent and convert
        and no_reflect~=nil and z_only~=nil and normal~=nil and dog~=nil and dog_axis~=nil and sdk.to_int64 and vec_y and vec_z
    for _,f in ipairs(curve_fields) do if not f then ready=false end end
    if not ready then
        status.camera_distance.error="Camera height can't follow distance with this version, so only distance changes. Update REFramework and check the game version."
        return api
    end
    local function prepare_curve(args,storage)
        local id,player,manager,action,data,source_camera=context_for(nil,"camera_distance")
        if not id then observed=nil;return end
        local value=settings.camera_value(cfg,"camera_distance",id)
        if not value or value==1 then observed=nil;return end
        -- via.vec3 returns in args[1]; thread, this, input and mode follow it.
        local object=sdk.to_managed_object(args[3])
        if not typed(object,parameters) or parameter_ref:get_data(manager)~=object then return end
        observed=nil
        local kind=sdk.to_int64(args[5])
        if kind==no_reflect or kind==z_only then return end
        if kind~=normal and kind~=dog and kind~=dog_axis then return end
        local table_ref=(kind==dog or kind==dog_axis) and dog_table or normal_table
        local source=table_ref:get_data(object)
        if not typed(source,calibration) then return end
        local curve={}
        for i,f in ipairs(curve_fields) do
            local v=f:get_data(source);if not finite_single(v) then return end
            curve[i]=v
        end
        local buffer=sdk.to_int64(args[1]);if buffer==0 then return end
        local y,z=vec_y:get_data(args[4]),vec_z:get_data(args[4])
        if not finite_single(y) or not finite_single(z) or z==0 then return end
        storage.rise_rehydrated_distance_curve={buffer=buffer,parameters=object,player=player,manager=manager,
            id=id,action=action,data=data,curve=curve,source=source_camera,input_y=y,input_z=z}
    end
    local function finish_curve(entry,retval)
        if stopped or not cfg.enabled or not settings.distance_active(cfg) or sdk.to_int64(retval)~=entry.buffer
            or camera_instance:get_data(nil)~=entry.manager or parameter_ref:get_data(entry.manager)~=entry.parameters then return end
        local y,z=vec_y:get_data(retval),vec_z:get_data(retval)
        if not finite_single(y) or not finite_single(z) then return end
        local p=percent:get_data(entry.parameters)
        -- Nested calls can overwrite the shared percent; the returned depth belongs to this call.
        local returned_percent=z/entry.input_z*100
        if not finite_single(p) or not same(p,returned_percent) then p=returned_percent end
        if not finite_single(p) or not same(y,entry.input_y+height(entry.curve,p)) then return end
        entry.percent=p;entry.buffer=nil;observed=entry
    end
    local ok,err=pcall(function()
        sdk.hook(convert,function(args)
            local storage=thread.get_hook_storage();storage.rise_rehydrated_distance_curve=nil
            if stopped or not cfg.enabled or not settings.distance_active(cfg) then observed=nil;return end
            local success,err=pcall(prepare_curve,args,storage)
            if not success then observed=nil;fail("Camera distance",err);status.camera_distance.error=tostring(err) end
        end,function(retval)
            local storage=thread.get_hook_storage();local entry=storage.rise_rehydrated_distance_curve
            storage.rise_rehydrated_distance_curve=nil
            if entry then
                local success,err=pcall(finish_curve,entry,retval)
                if not success then observed=nil;fail("Camera distance",err);status.camera_distance.error=tostring(err) end
            end
            return retval
        end)
    end)
    if not ok then status.camera_distance.error=tostring(err);fail("Camera distance",err) end
    return api
end
