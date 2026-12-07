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
    local input_ref=field(player_camera,"_RefInput")
    local input_mode=field(td("snow.camera.CameraInput"),"_CameraMode")
    local item_aim=enum(td("snow.camera.CameraInput.CameraMode"),"Aim")
    local item_aim_available=input_ref and input_mode and item_aim~=nil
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
    -- The Wirebug HUD uses this predicate for directed Wiredash aiming.
    local targeting_wire=method(player_type,"isTargetingHunterWire()")
    if targeting_wire and targeting_wire:is_static() then targeting_wire=nil end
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
    local function context_for(object,key,check_aim)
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
        id=is_aiming==true and "aiming" or nil
        if not check_aim and id then return id,player,manager,action,data,source end
        if is_aiming~=true and is_aiming~=false then return end
        local aim_action
        if api.contexts.sheathed and (check_aim or settings.camera_value(cfg,key,"sheathed")~=nil
            or settings.camera_value(cfg,key,"drawn")~=nil) then
            local player_manager=player_instance:get_data(nil)
            local master=player_manager and find_player:call(player_manager)
            if typed(master,player_type) then
                local drawn=weapon_on:call(master)
                if not id then
                    if drawn==true then id="drawn"
                    elseif drawn==false then id="sheathed" end
                end
                if check_aim and drawn==false then
                    if targeting_wire and targeting_wire:call(master)==true then
                        aim_action="wire"
                    elseif item_aim_available then
                        local input=input_ref:get_data(player)
                        if input and input_mode:get_data(input)==item_aim then aim_action="item" end
                    end
                end
            end
        end
        return id,player,manager,action,data,source,aim_action
    end

    -- Scoped calculation inputs --------------------------------------------
    local function install(control)
        local info={overrides=0};status[control.key]=info
        if not control.calc or not control.read or not control.write then return false end
        local heads,blocked={},{}
        local equal=control.equal or same
        local storage_key="rise_rehydrated_"..control.key
        local function problem(err) info.error=tostring(err);fail(control.label,err) end
        local function active()
            return not stopped and cfg.enabled and (settings.camera_active(cfg,control.key)
                or (control.check_aim and control.check_aim()))
        end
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
            local id,player,manager,action,data,_,aim_action
            if active() then
                local check_aim=control.check_aim and control.check_aim()
                id,player,manager,action,data,_,aim_action=context_for(object,control.key,check_aim)
            end
            local value,value_key
            if id then value,value_key=settings.camera_value(cfg,control.key,id) end
            if value~=nil and blocked[id] and blocked[id].value==value and blocked[id].key==value_key then value=nil end
            local enabled=value~=nil or aim_action~=nil
            if not parent and not enabled then info.context,info.base,info.actual=id,nil,nil;return end
            local before,snapshot=control.read(object)
            if not control.valid_input(before) then return end
            -- Nested vanilla calls must not inherit an outer custom input.
            local clean=control.clean and control.clean(before,parent)
                or (parent and equal(before,parent.target) and parent.clean or before)
            if value~=nil and (not settings.finite(value) or value<control.min or value>control.max) then return end
            local target=enabled and control.target(clean,value or 1,id,player,manager,action,data,object,aim_action) or clean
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
    local parameter_ref=field(camera,"_RefCameraParam_UserData")
    local parameters=td("snow.camera.CameraParam_UserData")
    local normal_table=field(parameters,"_RefUserData")
    local dog_table=field(parameters,"_RefUserData_Dog")
    local calibration=td("snow.camera.CameraUserData_OptionMenuCameraOffset")
    local curve_fields={}
    local curve_names={"_OfsZPercent_Nearest","_OfsZPercent_Farest","_OfsY_Nearest",
        "_OfsY_Nearest_StartPercent","_OfsY_Farest","_OfsY_Farest_StartPercent"}
    for i,name in ipairs(curve_names) do
        curve_fields[i]=field(calibration,name) or false
    end
    local curve_tick,curve_reset
    local active_normal,active_dog
    local mounted_near,mounted_far=50.0,109.80000305175781
    if camera_instance and parameter_ref and normal_table and dog_table and #curve_fields==#curve_names then
        local ready=true
        for _,f in ipairs(curve_fields) do if not f then ready=false end end
        if ready then
            -- Lower's two calibrations use the engine's own interpolation and reflection modes.
            local lower_normal={30.0,130.0,-0.5,100.0,-0.5,200.0}
            local lower_dog={mounted_near,mounted_far,0.0,100.0,0.0,200.0}
            local originals={}
            local field_api=rawget(_G,"REField")
            local read=type(field_api)=="table" and field_api.get_data
            if type(read)~="function" then read=function(f,o) return f:get_data(o) end end
            local info={};status.camera_curve=info
            local function restore_curves()
                active_normal,active_dog=nil,nil
                for object,entry in pairs(originals) do
                    for i,value in pairs(entry.before) do
                        if read(curve_fields[i],object)==entry.target[i] then
                            set_field(object,curve_names[i],value)
                            if read(curve_fields[i],object)~=value then error("Camera curve restoration was rejected.") end
                        end
                        entry.before[i]=nil
                    end
                    originals[object]=nil
                end
            end
            local function apply_curve(object,target)
                local before={}
                originals[object]={before=before,target=target}
                for i,f in ipairs(curve_fields) do
                    local value=read(f,object)
                    if not settings.finite(value) then error("Camera curve contains an invalid value.") end
                    if value~=target[i] then
                        before[i]=value
                        set_field(object,curve_names[i],target[i])
                        if read(f,object)~=target[i] then error("Camera curve assignment was rejected.") end
                    end
                end
            end
            local function sync_curves()
                local manager=read(camera_instance,nil)
                local params=manager and read(parameter_ref,manager)
                local foot=params and read(normal_table,params)
                local mounted=params and read(dog_table,params)
                if foot==active_normal and mounted==active_dog and (active_normal or next(originals)==nil) then return end
                restore_curves()
                if not foot or not mounted or foot==mounted or not typed(foot,calibration) or not typed(mounted,calibration) then return end
                apply_curve(foot,lower_normal)
                apply_curve(mounted,lower_dog)
                active_normal,active_dog=foot,mounted
            end
            local function update(wanted)
                local ok,err=pcall(wanted and sync_curves or restore_curves)
                if ok then info.error=nil
                else
                    if wanted then
                        local restored,restore_error=pcall(restore_curves)
                        if not restored then fail("Restore camera curve",restore_error) end
                    end
                    info.error=tostring(err);fail("Camera curve",err)
                end
            end
            curve_tick=function()
                local wanted=not stopped and cfg.enabled and cfg.camera_distance_lower_curve
                if wanted or active_normal or next(originals) then update(wanted) end
            end
            curve_reset=function() if next(originals) then update(false) end end
            api.lower_curve=true
        end
    end

    function api.tick()
        if curve_tick then curve_tick() end
        for _,control in ipairs(controls) do control.tick() end
    end
    function api.reset()
        stopped=true
        if curve_reset then curve_reset() end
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
    local percent=field(parameters,"_CameraOfsZPercent_UserSetting")
    local reflect=td("snow.camera.CameraParam_UserData.ReflectCameraOffset")
    local no_reflect,z_only=enum(reflect,"NoReflect"),enum(reflect,"ReflectAxisZ")
    local normal,dog,dog_axis=enum(reflect,"Reflect"),enum(reflect,"Reflect_Dog"),enum(reflect,"ReflectAxisZ_Dog")
    local vec_type=td("via.vec3")
    local vec_y,vec_z=field(vec_type,"y"),field(vec_type,"z")
    local function height(curve,p)
        local near,far,near_y,near_start,far_y,far_start=table.unpack(curve)
        local y=0
        if p<=near_start and near<near_start then y=y+near_y*(near_start-p)/(near_start-near) end
        if p>=far_start and far_start<far then y=y+far_y*(p-far_start)/(far-far_start) end
        return y
    end
    local function calibration_for(id,player,manager,action,data,source)
        local o=observed
        if o and o.id==id and o.player==player and o.manager==manager and o.action==action and o.data==data
            and o.source==source and parameter_ref:get_data(manager)==o.parameters then return o end
    end
    local function finite_single(value)
        return settings.finite(value) and math.abs(value)<=3.4028234663852886e38
    end
    local function valid_vector(v) return v and finite_single(v.x) and finite_single(v.y) and finite_single(v.z) end
    local function equal_vector(a,b) return same(a.x,b.x) and same(a.y,b.y) and same(a.z,b.z) end
    local vector=Vector3f and Vector3f.new
    local distance_field="_CameraOfs_PlayerAction"
    local distance_input=field(suggestion,distance_field)
    local aim_alignment=false
    local function check_aim()
        return active_normal~=nil and cfg.camera_distance_lower_curve
    end
    local function aim_height(o,value,base)
        if not o or not o.aim_curve or o.aim_curve~=active_normal or not settings.finite(value)
            or value<0.25 or value>3 or not base
            or not same(base.y,o.input_y+height(o.curve,o.percent))
            or not same(base.z,o.input_z*o.percent/100) then return 0 end
        -- Put the Lower height on the pivot to move the view and the game's aim together.
        return height(o.curve,o.percent*value)
    end
    local function install_offset(control,field_name)
        local offset=field(suggestion,field_name)
        if not offset or not vector then return false end
        local function write_offset(object,value) set_field(object,field_name,value) end
        control.read=function(object)
            local value=offset:get_data(object)
            if not valid_vector(value) then error("The camera offset is unavailable or invalid.") end
            -- REField:get_data returns a separate Vector3f for via.vec3.
            return value
        end
        control.write=write_offset
        control.equal=equal_vector
        control.valid_input=valid_vector
        control.clean=function(value,parent)
            if not parent then return value end
            return vector(same(value.x,parent.target.x) and parent.clean.x or value.x,
                same(value.y,parent.target.y) and parent.clean.y or value.y,
                same(value.z,parent.target.z) and parent.clean.z or value.z)
        end
        control.restore=function(entry,current)
            -- Restore each owned axis independently; newer engine writes take priority.
            local x=same(current.x,entry.target.x) and entry.before.x or current.x
            local y=same(current.y,entry.target.y) and entry.before.y or current.y
            local z=same(current.z,entry.target.z) and entry.before.z or current.z
            local target=vector(x,y,z)
            if not equal_vector(current,target) then write_offset(entry.object,target) end
        end
        return install(control)
    end
    api.distance=install_offset({key="camera_distance",label="Camera distance",calc=method(suggestion,"CalcSuggestion_CameraOfs()"),
        check_aim=function() return aim_alignment and check_aim() end,
        measure=function(v) return v.z end,
        min=0.25,max=3,target=function(clean,value,id,player,manager,action,data,source,aim_action)
            local o
            if value~=1 or aim_action then o=calibration_for(id,player,manager,action,data,source) end
            local y=clean.y
            if o and value~=1 then
                -- Extend the native curve beyond the option slider when the multiplier needs it.
                y=y+height(o.curve,o.percent*value)-height(o.curve,o.percent)
            end
            if aim_action then y=y-aim_height(o,value,clean) end
            return vector(clean.x,y,clean.z*value)
        end,
        idle=function() observed=nil end,
    },distance_field)
    if api.lower_curve and api.contexts.sheathed and (targeting_wire or item_aim_available) then
        local pivot=install_offset({key="camera_item_aim",label="Item aim camera",calc=method(suggestion,"CalcSuggestion_TargetOfs()"),
            check_aim=check_aim,
            measure=function(v) return v.x end,
            target=function(clean,_,id,player,manager,action,data,source,aim_action)
                local y=0
                if aim_alignment then
                    local o=calibration_for(id,player,manager,action,data,source)
                    if o and o.aim_curve then
                        local value=settings.camera_value(cfg,"camera_distance",id) or 1
                        y=aim_height(o,value,distance_input:get_data(source))
                    end
                end
                local x=aim_action=="wire" and clean.x+0.9 or clean.x
                return vector(x,clean.y+y,clean.z)
            end,
        },"_TargetOfs_PlayerAction")
        aim_alignment=api.distance and pivot
    end
    if not api.distance then return api end
    local convert=method(parameters,"CalcOptionParamCameraOffset(via.vec3, snow.camera.CameraParam_UserData.ReflectCameraOffset)")
    local ready=parameter_ref and normal_table and dog_table and percent and convert
        and no_reflect~=nil and z_only~=nil and normal~=nil and dog~=nil and dog_axis~=nil and sdk.to_int64 and vec_y and vec_z
    for _,f in ipairs(curve_fields) do if not f then ready=false end end
    if not ready then
        status.camera_distance.error="Camera height can't follow distance with this version, so only distance changes. Update REFramework and check the game version."
        return api
    end
    local wyvern_finish=enum(actions,"Marionette_FinalAttack")
    local set_native=sdk.set_native_field
    local wyvern_reflect_arg=api.lower_curve and wyvern_finish~=nil and type(sdk.to_ptr)=="function"
        and type(set_native)=="function" and sdk.to_ptr(dog)
    -- Keep the mounted far endpoint and use 60% depth at slider position 5.
    local wyvern_near=(60-mounted_far*.05)/.95
    local wyvern_blend=(wyvern_near-mounted_near)/(mounted_far-mounted_near)
    local function prepare_curve(args,storage,scaling,lower,align)
        -- via.vec3 returns in args[1]; thread, this, input and mode follow it.
        local kind=sdk.to_int64(args[5])
        align=align and kind==normal
        if not scaling and not align and kind~=no_reflect then observed=nil;return end
        local id,player,manager,action,data,source_camera,aim_action=context_for(nil,"camera_distance",align)
        if not id then observed=nil;return end
        local reflect=lower and kind==no_reflect and id=="wyvern" and action~=wyvern_finish
        local value=scaling and settings.camera_value(cfg,"camera_distance",id)
        local measure=value and value~=1
        if not reflect and not measure and not aim_action then observed=nil;return end
        local object=sdk.to_managed_object(args[3])
        if not typed(object,parameters) or parameter_ref:get_data(manager)~=object then return end
        observed=nil
        local wyvern=reflect and dog_table:get_data(object)==lower
        if wyvern then kind=dog end
        local aim_curve=aim_action and normal_table:get_data(object)==active_normal and active_normal
        measure=measure or aim_curve
        if not measure and not wyvern then return end
        if kind~=normal and kind~=dog and kind~=dog_axis then return end
        local curve
        if measure then
            local table_ref=(kind==dog or kind==dog_axis) and dog_table or normal_table
            local source=wyvern and lower or table_ref:get_data(object)
            if not typed(source,calibration) then return end
            curve={}
            for i,f in ipairs(curve_fields) do
                local v=f:get_data(source);if not finite_single(v) then return end
                curve[i]=v
            end
        end
        local buffer=sdk.to_int64(args[1]);if buffer==0 then return end
        local y,z=vec_y:get_data(args[4]),vec_z:get_data(args[4])
        if not finite_single(y) or not finite_single(z) or z==0 then return end
        storage.rise_rehydrated_distance_curve={buffer=buffer,parameters=object,player=player,manager=manager,
            id=id,action=action,data=data,curve=curve,source=source_camera,input_y=y,input_z=z,
            wyvern=wyvern and lower,aim_curve=aim_curve}
        if wyvern then args[5]=wyvern_reflect_arg end
    end
    local function finish_curve(entry,retval)
        if stopped or not cfg.enabled or sdk.to_int64(retval)~=entry.buffer
            or camera_instance:get_data(nil)~=entry.manager or parameter_ref:get_data(entry.manager)~=entry.parameters then return end
        local y,z=vec_y:get_data(retval),vec_z:get_data(retval)
        if not finite_single(y) or not finite_single(z) then return end
        local p=percent:get_data(entry.parameters)
        -- Nested calls can overwrite the shared percent; the returned depth belongs to this call.
        local returned_percent=z/entry.input_z*100
        if not finite_single(p) or not same(p,returned_percent) then p=returned_percent end
        if not finite_single(p) then return end
        if entry.wyvern then
            if not cfg.camera_distance_lower_curve or active_dog~=entry.wyvern
                or dog_table:get_data(entry.parameters)~=entry.wyvern then return end
            p=p+(mounted_far-p)*wyvern_blend
            local depth=entry.input_z*p/100
            if not finite_single(depth) then return end
            set_native(retval,vec_type,"z",depth)
        end
        local align=entry.aim_curve and entry.aim_curve==active_normal and check_aim()
        if not entry.curve or (not align and not settings.distance_active(cfg))
            or not same(y,entry.input_y+height(entry.curve,p)) then return end
        entry.percent=p;entry.buffer=nil;observed=entry
    end
    local ok,err=pcall(function()
        sdk.hook(convert,function(args)
            local storage=thread.get_hook_storage();storage.rise_rehydrated_distance_curve=nil
            if stopped or not cfg.enabled then observed=nil;return end
            local lower=wyvern_reflect_arg and cfg.camera_distance_lower_curve and active_dog
            local scaling=settings.distance_active(cfg)
            local align=aim_alignment and check_aim()
            if not lower and not scaling and not align then observed=nil;return end
            local success,err=pcall(prepare_curve,args,storage,scaling,lower,align)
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
