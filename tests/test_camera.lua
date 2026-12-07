-- Test host ----------------------------------------------------------------
local settings=require("RiseRehydrated/settings")
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/camera.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS field of view: "..name) end
local function single(v) return string.unpack("f",string.pack("f",v))+0.0 end
local action_ids={Default=0,WallClimb=1,WallRun=2,Creeping=3,CreepingStart=4,CreepingEnd=5,DamageSmash=6,
    BallistaStart=7,Ballista=8,BallistaEnd=9,CannonStart=10,Cannon=11,BigMagnum=12,DragonSlayCannonStart=13,
    DragonSlayCannon=14,DragonSlayCannonEnd=15,GreatSword_WireJumpAttackHit=16,LongSword_HelmBreak=17,
    LongSword_HelmCrash=18,ShortSword_FallBash=19,ShortSword_FallStab=20,ShortSword_Shoryuken=21,
    ShortSword_MetsuShoryuken=22,SlashAxe_ElementStabStick=23,HeavyBowgunSnipeMode=24,Bow_DragonShot=25,
    Bow_DragonShot_Transition180=26,DualBlades_AirialChargeHit=27,DualBlades_AirRasenzan=28,BowCurveShot=29,
    WireSkill_HorizontalMove=30,WireSkill_HorizontalMove_Fire=31,WireSkill_VerticalMove=32,WireSkill_VerticalMove_Fire=33,
    Marionette_Normal=34,Marionette_FreeRun=35,Marionette_FinalAttack=36,Fisihing=37,Fisihing_Get=38,
    ResetTargetDirection=39,DogRide_Start=40,DogRide_Default=41,DogRide_Dash=42,DogRide_Drift=43,
    DogRide_DriftDash=44,DogRide_Tsuta=45,DogRide_End=46,DogRide=47,DogDash=48,DogVillageRide=49,
    DogVillageDash=50,Facility_Kitchen=51,OwlDressUp=52,CharaMake_Default=53,CharaMake_Face=55,Wait=63,
    Marionette=64,FSM_Default=65,FSM_CameraParamData=66,FSM_ResetFixed=67,FSM_ResetTargetDirection=68,
    FSM_MarionetteBase=69,FSM_MarionetteUserDataOfs=70,None=72}
local function boot(missing)
    missing=missing or {}
    local h={cfg=settings.defaults(),status={},errors={},types={},lookups=0,reads=0,writes={},conversions=0,
        stack={},hook=nil,serial=0,motion=0,fsm=0,playing=false,weapon=false,finds=0}
    h.cfg.custom_fov=true;h.cfg.fov_sheathed_mode=2;h.cfg.fov_sheathed=80
    local function td(name)
        local t={name=name,fields={},methods={}};h.types[name]=t
        function t:get_field(key) h.lookups=h.lookups+1;return self.fields[key] end
        function t:get_method(key) h.lookups=h.lookups+1;return self.methods[key] end
        function t:get_parent_type() h.lookups=h.lookups+1;return self.parent end
        function t:is_a(other) return self==other end
        return t
    end
    local function object(t,values)
        h.serial=h.serial+1;values=values or {};values.address=h.serial;values.type=t
        function values:get_type_definition() h.reads=h.reads+1;return self.type end
        function values:get_address() return self.address end
        function values:add_ref() error("borrowed wrappers must use automatic references") end
        function values:release() error("borrowed wrappers must use automatic references") end
        function values:set_field(key,value)
            local curve_field=self.type==h.types["snow.camera.CameraUserData_OptionMenuCameraOffset"]
                and self.type.fields[key] and key:match("^_Ofs")
            local offset=key=="_CameraOfs_PlayerAction" or key=="_TargetOfs_PlayerAction"
            assert(curve_field or key=="_Fov_PlayerAction" or key=="_Fov_Output" or offset,
                "only camera calibration, calculation inputs and FOV output may change")
            local scalar=offset and value.z or value
            assert(math.type(scalar)=="float","Single arguments must be floats")
            if h.fail_before==scalar then error("setter failed before writing") end
            if offset then
                local v={x=single(value.x),y=single(value.y),z=single(value.z)}
                if h.in_place_vectors then
                    self[key].x,self[key].y,self[key].z=v.x,v.y,v.z
                else self[key]=v end
            else self[key]=single(value) end
            h.writes[#h.writes+1]={object=self,key=key,value=value}
            if h.fail_after==scalar then error("setter failed after writing") end
        end
        return values
    end
    local function field(t,key)
        t.fields[key]={get_data=function(_,o)
            h.reads=h.reads+1
            if h.fail_read==key then error("field unavailable") end
            local value=o[key]
            if value and (key=="_CameraOfs_PlayerAction" or key=="_TargetOfs_PlayerAction") then
                return {x=value.x,y=value.y,z=value.z}
            end
            return value
        end}
    end
    local function singleton(t,obj)
        t.parent=td("parent:"..t.name)
        t.parent.fields._Instance={object=obj,is_static=function() return true end,get_data=function(self,o)
            assert(o==nil);h.reads=h.reads+1;return self.object
        end}
    end
    local function method(t,key,fn,static)
        t.methods[key]={is_static=function() return static==true end,call=function(_,o,...)
            h.reads=h.reads+1;return fn(o,...)
        end}
    end
    local function enum(t,values)
        for name,value in pairs(values) do
            t.fields[name]={get_data=function(_,o) assert(o==nil);return value end}
        end
    end
    local suggest=td("snow.camera.CameraSuggestion_PlayerCamera")
    field(suggest,"_Fov_PlayerAction");field(suggest,"_Fov_Output");field(suggest,"_CameraOfs_PlayerAction")
    field(suggest,"_TargetOfs_PlayerAction")
    h.source=object(suggest,{_Fov_PlayerAction=50.0,_Fov_Output=50.0,
        _CameraOfs_PlayerAction={x=12.0,y=130.0,z=-300.0},_CameraOfs_Output={x=12.0,y=130.0,z=-300.0},
        _TargetOfs_PlayerAction={x=12.0,y=130.0,z=-300.0}})
    method(suggest,"CalcSuggestion_FOV()",function(o) return h.run(o) end)
    method(suggest,"CalcSuggestion_CameraOfs()",function(o) return h.run_distance(o) end)
    method(suggest,"CalcSuggestion_TargetOfs()",function(o) return h.run_wire(o) end)
    local camera=td("snow.CameraManager");field(camera,"_NowCameraType");field(camera,"_RefPlayerCameraBehavior")
    local player=td("snow.camera.PlayerCamera")
    for _,key in ipairs({"_RefCameraSuggestion","_ActionCtrl","_RefAimModeCamera","_RefInput"}) do field(player,key) end
    local input=td("snow.camera.CameraInput");field(input,"_CameraMode")
    h.input=object(input,{_CameraMode=0})
    enum(td("snow.camera.CameraInput.CameraMode"),{Normal=0,Aim=1,GunnerAim=2})
    local ctrl=td("snow.camera.PlayerCameraActionCtrl");field(ctrl,"_CurrentAction");field(ctrl,"_CurrentDataType")
    local aim=td("snow.camera.AimModeCamera");field(aim,"_IsAimMode")
    h.action=object(ctrl,{_CurrentAction=0,_CurrentDataType=0});h.aim=object(aim,{_IsAimMode=false})
    h.camera=object(player,{_RefCameraSuggestion=h.source,_ActionCtrl=h.action,_RefAimModeCamera=h.aim,_RefInput=h.input})
    h.manager=object(camera,{_NowCameraType=1,_RefPlayerCameraBehavior=h.camera});singleton(camera,h.manager)
    enum(td("snow.CameraManager.CameraType"),{PlayerCamera=1})
    local vec=td("via.vec3");field(vec,"y");field(vec,"z")
    local parameters=td("snow.camera.CameraParam_UserData")
    for _,key in ipairs({"_RefUserData","_RefUserData_Dog","_CameraOfsZPercent_UserSetting"}) do field(parameters,key) end
    local calibration=td("snow.camera.CameraUserData_OptionMenuCameraOffset")
    for _,key in ipairs({"_OfsZPercent_Nearest","_OfsZPercent_Farest","_OfsY_Nearest","_OfsY_Nearest_StartPercent",
        "_OfsY_Farest","_OfsY_Farest_StartPercent"}) do field(calibration,key) end
    h.curve=object(calibration,{_OfsZPercent_Nearest=30.0,_OfsZPercent_Farest=130.0,
        _OfsY_Nearest=-.5,_OfsY_Nearest_StartPercent=100.0,_OfsY_Farest=-.5,_OfsY_Farest_StartPercent=200.0})
    h.dog_curve=object(calibration,{_OfsZPercent_Nearest=50.0,_OfsZPercent_Farest=109.8,
        _OfsY_Nearest=0.0,_OfsY_Nearest_StartPercent=100.0,_OfsY_Farest=0.0,_OfsY_Farest_StartPercent=200.0})
    h.parameters=object(parameters,{_RefUserData=h.curve,_RefUserData_Dog=h.dog_curve,_CameraOfsZPercent_UserSetting=30.0})
    field(camera,"_RefCameraParam_UserData");h.manager._RefCameraParam_UserData=h.parameters
    enum(td("snow.camera.CameraParam_UserData.ReflectCameraOffset"),{NoReflect=0,Reflect=1,ReflectAxisZ=2,Reflect_Dog=3,ReflectAxisZ_Dog=4})
    method(parameters,"CalcOptionParamCameraOffset(via.vec3, snow.camera.CameraParam_UserData.ReflectCameraOffset)",function() end)
    enum(td("snow.camera.PlayerCameraActionCtrl.ActionId"),action_ids)
    enum(td("snow.camera.FsmCameraParamData_Base.DataType"),{AllParameter=1,ReturnDefault=2,AngleLimit=3,AngleLimitGimmick=4,CharacterMake=5,AimMode=6})
    local game=td("snow.SnowGameManager");field(game,"_CurrentStatus")
    h.game=object(game,{_CurrentStatus=1});singleton(game,h.game)
    enum(td("snow.SnowGameManager.StatusType"),{Title=0,Village=1,Quest=2,Result=3,GalleryEvent=5})
    method(td("snow.eventcut.EventManager"),"get_Playing()",function(o) assert(o==nil);return h.playing end,true)
    local players=td("snow.player.PlayerManager");h.players=object(players);singleton(players,h.players)
    local base=td("snow.player.PlayerBase");h.master=object(base)
    method(players,"findMasterPlayer()",function(o) assert(o==h.players);h.finds=h.finds+1;return h.master end)
    method(base,"isWeaponOn()",function(o) assert(o==h.master);return h.weapon end)
    method(base,"isTargetingHunterWire()",function(o)
        assert(o==h.master);h.wire_reads=(h.wire_reads or 0)+1;return h.wire_aim==true
    end)
    for name,key in pairs(missing) do
        if key==true then h.types[name]=nil else h.types[name].fields[key]=nil;h.types[name].methods[key]=nil end
    end
    sdk={find_type_definition=function(name) h.lookups=h.lookups+1;return h.types[name] end,
        to_managed_object=function(o) h.conversions=h.conversions+1;return o end,
        to_int64=function(v) return type(v)=="table" and v.address or v end,
        to_ptr=function(v) return v end,
        set_native_field=function(v,t,key,value)
            assert(t==vec and key=="z" and type(v)=="table" and v.address==123456)
            v.z=single(value)
        end,
        hook=function(m,pre,post)
            if m==suggest.methods["CalcSuggestion_FOV()"] then
                assert(not h.hook);h.hook={pre=pre,post=post}
            elseif m==suggest.methods["CalcSuggestion_CameraOfs()"] then
                assert(not h.distance_hook);h.distance_hook={pre=pre,post=post}
            elseif m==suggest.methods["CalcSuggestion_TargetOfs()"] then
                assert(not h.wire_hook);h.wire_hook={pre=pre,post=post}
            elseif m==parameters.methods["CalcOptionParamCameraOffset(via.vec3, snow.camera.CameraParam_UserData.ReflectCameraOffset)"] then
                assert(not h.curve_hook);h.curve_hook={pre=pre,post=post}
            else error("no global camera setter may be hooked") end
        end}
    thread={get_hook_storage=function() return h.stack[#h.stack] end}
    Vector3f={new=function(x,y,z) return {x=x+0.0,y=y+0.0,z=z+0.0} end}
    h.api=factory(h.cfg,h.status,function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end)
    function h.original(o)
        if not h.fixed then o._Fov_Output=single(o._Fov_PlayerAction+h.motion+h.fsm) end
    end
    function h.run(o,body)
        o=o or h.source;h.stack[#h.stack+1]={}
        if h.hook then assert(h.hook.pre({[2]=o})==nil) end
        if body then body(o) else h.original(o) end
        if h.hook then assert(h.hook.post(123)==123) end
        h.stack[#h.stack]=nil
        return o._Fov_Output
    end
    function h.original_distance(o)
        local v=o._CameraOfs_PlayerAction
        o._CameraOfs_Output={x=single(v.x+(h.motion_x or 0)),y=single(v.y+(h.motion_y or 0)),z=single(v.z+(h.motion_z or 0))}
    end
    function h.run_distance(o,body)
        o=o or h.source;h.stack[#h.stack+1]={}
        if h.distance_hook then assert(h.distance_hook.pre({[2]=o})==nil) end
        if body then body(o) else h.original_distance(o) end
        if h.distance_hook then assert(h.distance_hook.post(123)==123) end
        h.stack[#h.stack]=nil
        return o._CameraOfs_Output
    end
    function h.original_wire(o)
        local v=o._TargetOfs_PlayerAction
        o._TargetOfs_Output={x=v.x,y=v.y,z=v.z}
    end
    function h.run_wire(o,body)
        o=o or h.source;h.stack[#h.stack+1]={}
        if h.wire_hook then assert(h.wire_hook.pre({[2]=o})==nil) end
        if body then body(o) else h.original_wire(o) end
        if h.wire_hook then assert(h.wire_hook.post(123)==123) end
        h.stack[#h.stack]=nil
        return o._TargetOfs_Output
    end
    function h.convert(kind,p,body,obj,returned)
        obj=obj or h.parameters;h.stack[#h.stack+1]={}
        local input={x=12.0,y=5.0,z=h.input_z or 4.9}
        local result={address=123456}
        local args={[1]=result,[2]="thread",[3]=obj,[4]=input,[5]=kind}
        if h.curve_hook then assert(h.curve_hook.pre(args)==nil) end
        assert(args[5]==(h.expected_curve_mode or kind),"Unexpected camera reflection mode")
        kind=args[5]
        local p=p or 30.0
        local c=(kind==3 or kind==4) and obj._RefUserData_Dog or obj._RefUserData
        local y=0
        if kind~=0 and kind~=2 then
            if p<=c._OfsY_Nearest_StartPercent and c._OfsZPercent_Nearest<c._OfsY_Nearest_StartPercent then
                y=y+c._OfsY_Nearest*(c._OfsY_Nearest_StartPercent-p)/(c._OfsY_Nearest_StartPercent-c._OfsZPercent_Nearest)
            end
            if p>=c._OfsY_Farest_StartPercent and c._OfsY_Farest_StartPercent<c._OfsZPercent_Farest then
                y=y+c._OfsY_Farest*(p-c._OfsY_Farest_StartPercent)/(c._OfsZPercent_Farest-c._OfsY_Farest_StartPercent)
            end
        end
        result.x=input.x;result.y=single(input.y+y);result.z=single(kind==0 and input.z or input.z*p/100)
        if kind~=0 then obj._CameraOfsZPercent_UserSetting=p end
        if body then body(args) end
        if h.curve_hook then assert(h.curve_hook.post(returned or result)==(returned or result)) end
        for k,v in pairs(args) do assert(v==({result,"thread",obj,input,kind})[k],"observer must not change native arguments") end
        h.stack[#h.stack]=nil
        return result
    end
    function h.select_distance(id,value)
        h.cfg.custom_camera_distance=true
        for _,context in ipairs(settings.fov_contexts) do h.cfg["camera_distance_"..context.id.."_mode"]=context.id==id and 2 or 0 end
        h.cfg["camera_distance_"..id]=value or 1.5
    end
    function h.select(id,value)
        for _,context in ipairs(settings.fov_contexts) do h.cfg["fov_"..context.id.."_mode"]=context.id==id and 2 or 0 end
        h.cfg["fov_"..id]=value or 80
    end
    return h
end

-- Behavior checks ----------------------------------------------------------
test("all FOV overrides default off and custom values have valid angle limits",function()
    local cfg=settings.defaults();assert(not cfg.custom_fov and not settings.fov_active(cfg))
    for _,context in ipairs(settings.fov_contexts) do
        assert(cfg["fov_"..context.id.."_mode"]==0)
        assert(cfg["fov_"..context.id]==context.default)
        assert(settings.ranges["fov_"..context.id][1]==20 and settings.ranges["fov_"..context.id][2]==120)
    end
end)
test("the player's FOV changes while source data is restored after each calculation",function()
    local h=boot();assert(h.api.available and h.api.contexts.sheathed)
    for _=1,100 do assert(h.run()==80 and h.source._Fov_PlayerAction==50) end
    assert(h.status.fov.overrides==100 and h.status.fov.actual==80 and h.status.fov.base==50)
end)
test("motion and FSM zoom offsets remain part of the native calculation",function()
    local h=boot();h.motion=7;h.fsm=-3;assert(h.run()==84 and h.source._Fov_PlayerAction==50)
end)
test("disabling the feature or master performs no native reads or argument conversions",function()
    for _,mode in ipairs({"feature","master","situations"}) do
        local h=boot()
        if mode=="feature" then h.cfg.custom_fov=false elseif mode=="master" then h.cfg.enabled=false
        else h.cfg.fov_sheathed_mode=0 end
        local reads,lookups=h.reads,h.lookups
        for _=1,100 do h.api.tick();h.run() end
        assert(h.reads==reads and h.lookups==lookups and h.conversions==0 and #h.writes==0,mode)
    end
end)
test("turning off returns to vanilla on the next normal camera calculation",function()
    local h=boot();assert(h.run()==80);h.cfg.custom_fov=false;assert(h.run()==50)
    h.cfg.custom_fov=true;assert(h.run()==80);h.cfg.enabled=false;assert(h.run()==50)
end)
test("sheathed, drawn and aiming controls are independent",function()
    local h=boot();h.select("drawn",90);assert(h.run()==50)
    h.weapon=true;assert(h.run()==90);h.aim._IsAimMode=true;assert(h.run()==50)
    h.select("aiming",70);assert(h.run()==70);h.aim._IsAimMode=false;assert(h.run()==50)
end)
test("Palamute situations use independent overrides and retain vanilla when unchecked",function()
    for _,entry in ipairs({{40,"dog_ride"},{41,"dog_ride"},{46,"dog_ride"},{49,"dog_ride"},
        {42,"dog_sprint"},{44,"dog_sprint"},{50,"dog_sprint"},{43,"dog_drift"},{45,"dog_climb"}}) do
        local h=boot();h.action._CurrentAction=entry[1];h.source._Fov_PlayerAction=62.0
        assert(h.run()==62);h.select(entry[2],85);assert(h.run()==85 and h.source._Fov_PlayerAction==62)
        assert(h.finds==0,"special camera actions do not need player searches")
    end
end)
test("Wyvern, traversal, special attacks, scope, crouching, fishing and siege are separate",function()
    for _,entry in ipairs({{34,"wyvern"},{69,"wyvern"},{70,"wyvern"},{1,"traversal"},{30,"traversal"},
        {18,"weapon_moves"},{25,"weapon_moves"},{24,"scope"},{3,"crouch"},{37,"fishing"},{8,"siege"}}) do
        local h=boot();h.action._CurrentAction=entry[1];assert(h.run()==50)
        h.select(entry[2],75);assert(h.run()==75 and h.source._Fov_PlayerAction==50)
    end
end)
test("knockbacks keep on-foot FOV and distance with native motion offsets",function()
    local h=boot();h.select_distance("sheathed",1.5)
    h.motion=7;h.fsm=-3;h.motion_y=-10;h.motion_z=-25
    for _,action in ipairs({0,6,0,6,0}) do
        h.action._CurrentAction=action
        assert(h.run()==84 and h.source._Fov_PlayerAction==50)
        local v=h.run_distance()
        assert(v.y==120 and v.z==-475)
        assert(h.source._CameraOfs_PlayerAction.y==130 and h.source._CameraOfs_PlayerAction.z==-300)
        assert(h.status.fov.context=="sheathed" and h.status.camera_distance.context=="sheathed")
    end
    h.weapon=true;h.select("drawn",92);h.select_distance("drawn",2)
    h.action._CurrentAction=6
    assert(h.run()==96 and h.run_distance().z==-625)
    assert(h.status.fov.context=="drawn" and h.status.camera_distance.context=="drawn")
end)

test("knockbacks respect Global, Vanilla and Custom independently",function()
    local h=boot();h.action._CurrentAction=6
    h.cfg.fov_global_enabled=true;h.cfg.fov_global=90;h.cfg.fov_sheathed_mode=0
    h.select_distance("sheathed",2)
    h.cfg.camera_distance_global_enabled=true;h.cfg.camera_distance_global=1.25
    h.cfg.camera_distance_sheathed_mode=0
    assert(h.run()==90 and h.run_distance().z==-375)
    h.cfg.fov_sheathed_mode=1;h.cfg.camera_distance_sheathed_mode=1
    assert(h.run()==50 and h.run_distance().z==-300)
    h.cfg.fov_sheathed_mode=2;h.cfg.camera_distance_sheathed_mode=2
    assert(h.run()==80 and h.run_distance().z==-600)
end)

test("knockback support does not override cutscenes, title or other cameras",function()
    local h=boot();h.action._CurrentAction=6;h.select_distance("sheathed",1.5)
    assert(h.run()==80 and h.run_distance().z==-450)
    h.playing=true;assert(h.run()==50 and h.run_distance().z==-300)
    h.playing=false;h.game._CurrentStatus=0
    assert(h.run()==50 and h.run_distance().z==-300)
    h.game._CurrentStatus=2;h.manager._NowCameraType=4
    assert(h.run()==50 and h.run_distance().z==-300)
    h.manager._NowCameraType=1;h.cfg.enabled=false
    local reads=h.reads
    h.run();h.run_distance();h.api.tick()
    assert(h.reads==reads)
end)

test("unknown, character creation, kitchen and other unrecognized actions stay vanilla",function()
    for _,id in ipairs({51,52,53,55,63,67,72,999}) do
        local h=boot();for _,context in ipairs(settings.fov_contexts) do h.cfg["fov_"..context.id.."_mode"]=2 end
        h.action._CurrentAction=id;assert(h.run()==50 and #h.writes==0,id)
    end
end)
test("FSM camera data is accepted only for supported gameplay subtypes",function()
    for _,id in ipairs({0,1,2,3,4,5,6,99}) do
        local h=boot();h.action._CurrentAction=66;h.action._CurrentDataType=id
        assert(h.run()==((id==2 or id==3 or id==4 or id==6) and 80 or 50),id)
    end
end)
test("title, results, gallery and cutscenes never receive a FOV override",function()
    for _,state in ipairs({0,3,4,5,999}) do local h=boot();h.game._CurrentStatus=state;assert(h.run()==50 and #h.writes==0) end
    local h=boot();h.playing=true;assert(h.run()==50 and #h.writes==0)
    h.playing=nil;assert(h.run()==50 and #h.writes==0)
    h.playing=false;h.game._CurrentStatus=2;assert(h.run()==80)
end)
test("photo, UI preview, NPC, free and other cameras keep their own framing",function()
    for kind=0,14 do
        local h=boot();h.manager._NowCameraType=kind
        assert(h.run()==(kind==1 and 80 or 50),kind)
    end
end)
test("a different suggestion instance and wrong hook types are not modified",function()
    local h=boot();local other={_Fov_PlayerAction=40.0,_Fov_Output=40.0,
        get_address=function() return 999 end,get_type_definition=function() return h.source.type end}
    assert(h.run(other)==40 and #h.writes==0)
    h.source.type=h.types["snow.camera.PlayerCamera"];assert(h.run()==50 and #h.writes==0)
end)
test("fixed scripted FOV does not accumulate a per-frame adjustment",function()
    local h=boot();h.fixed=true;h.source._Fov_Output=65.0
    for _=1,100 do assert(h.run()==65 and h.source._Fov_PlayerAction==50) end
end)
test("metadata stays cached across calculations and camera manager instances can change",function()
    local h=boot();local lookups=h.lookups;h.run()
    for _=1,100 do h.run() end;assert(h.lookups==lookups)
    local slot=h.types["snow.CameraManager"].parent.fields._Instance;slot.object=nil;assert(h.run()==50)
    slot.object=h.manager;assert(h.run()==80)
end)
test("missing aim or weapon metadata does not guess a normal gameplay situation",function()
    for _,missing in ipairs({{["snow.camera.AimModeCamera"]="_IsAimMode"},{["snow.player.PlayerBase"]="isWeaponOn()"}}) do
        local h=boot(missing);assert(h.api.available and not h.api.contexts.sheathed and h.run()==50)
        h.select("dog_ride",80);h.action._CurrentAction=41;assert(h.run()==80)
    end
end)
test("missing core fields or playback metadata leave the feature unavailable",function()
    for _,missing in ipairs({{["snow.camera.CameraSuggestion_PlayerCamera"]="_Fov_PlayerAction"},
        {["snow.camera.CameraSuggestion_PlayerCamera"]="CalcSuggestion_FOV()"},{["snow.CameraManager"]=true},
        {["snow.eventcut.EventManager"]="get_Playing()"}}) do
        local h=boot(missing);assert(not h.api.available and not h.hook);assert(h.run()==50 and #h.writes==0)
    end
end)
test("missing action constants disable only their own situation",function()
    local h=boot({["snow.camera.PlayerCameraActionCtrl.ActionId"]="DogRide_Dash"})
    assert(h.api.available and not h.api.contexts.dog_sprint and h.api.contexts.dog_ride)
    h.select("dog_sprint",90);h.action._CurrentAction=50;assert(h.run()==50)
end)
test("a newer input written by the game survives post-hook restoration",function()
    local h=boot();h.run(nil,function(o) o._Fov_PlayerAction=71.0;h.original(o) end)
    assert(h.source._Fov_PlayerAction==71);h.cfg.custom_fov=false;assert(h.run()==71)
end)
test("failures before and after a write restore the original camera input",function()
    for _,kind in ipairs({"fail_before","fail_after"}) do
        local h=boot();h[kind]=80;h.run();assert(h.source._Fov_PlayerAction==50 and #h.errors==1,kind)
    end
end)
test("failed restoration is retained and retried after the feature is off",function()
    local h=boot();h.fail_before=50;h.run();assert(h.source._Fov_PlayerAction==80 and #h.errors==1)
    h.cfg.custom_fov=false;h.fail_before=nil;h.api.tick();assert(h.source._Fov_PlayerAction==50)
end)
test("nested overrides restore in order even when their settings differ",function()
    local h=boot();h.run(nil,function(o)
        assert(o._Fov_PlayerAction==80);h.cfg.fov_sheathed=90;assert(h.run()==90)
        assert(o._Fov_PlayerAction==80);h.original(o)
    end)
    assert(h.source._Fov_PlayerAction==50 and h.source._Fov_Output==80)
end)
test("nested vanilla calls do not inherit an outer override",function()
    local h=boot();h.run(nil,function(o)
        h.cfg.fov_sheathed_mode=0;assert(h.run()==50)
        assert(o._Fov_PlayerAction==80);h.original(o)
    end)
    assert(h.source._Fov_PlayerAction==50 and h.source._Fov_Output==80)
end)
test("nested restoration failures retain both baselines until recovery",function()
    local h=boot();h.run(nil,function(o)
        h.cfg.fov_sheathed=90
        h.run(nil,function(inner) h.fail_before=80;h.original(inner) end)
        h.original(o)
    end)
    assert(h.source._Fov_PlayerAction==90)
    h.fail_before=nil;h.cfg.custom_fov=false;h.api.tick();assert(h.source._Fov_PlayerAction==50)
end)
test("several closed nested scopes unwind before the outer scope restores",function()
    local h=boot();h.run(nil,function(outer)
        h.cfg.fov_sheathed=90
        h.run(nil,function(middle)
            h.cfg.fov_sheathed=100
            h.run(nil,function(inner) h.fail_before=90;h.original(inner) end)
            h.original(middle)
        end)
        assert(h.source._Fov_PlayerAction==100)
        h.fail_before=nil;h.original(outer)
    end)
    assert(h.source._Fov_PlayerAction==50)
    h.cfg.custom_fov=false;h.api.tick();assert(h.run()==50)
end)

test("script reset unwinds nested scopes and prevents later overrides",function()
    local h=boot();h.run(nil,function(o)
        h.cfg.fov_sheathed=90;h.run(nil,function(inner) h.api.reset();h.original(inner) end)
        assert(o._Fov_PlayerAction==50);h.original(o)
    end)
    assert(h.source._Fov_PlayerAction==50 and h.run()==50)
end)
test("invalid configured angles do not reach the native input",function()
    for _,value in ipairs({0,19,121,179,0/0,math.huge}) do
        local h=boot();h.cfg.fov_sheathed=value;assert(h.run()==50 and #h.writes==0)
    end
end)
test("an invalid animated angle suspends that value and recovers after editing",function()
    local h=boot();h.cfg.fov_sheathed=120;h.motion=60;h.run()
    assert(h.source._Fov_Output==50 and h.source._Fov_PlayerAction==50 and #h.errors==1)
    assert(h.run()==110);h.cfg.fov_sheathed=90;h.api.tick();assert(h.run()==150)
end)
test("current settings retain each situation and unconfigured builtin looks start with FOV off",function()
    local cfg=settings.defaults();cfg.custom_fov=true
    for i,context in ipairs(settings.fov_contexts) do cfg["fov_"..context.id.."_mode"]=i%2==0 and 2 or 0;cfg["fov_"..context.id]=60+i end
    local restored=settings.sanitize(cfg);assert(restored.custom_fov)
    for _,context in ipairs(settings.fov_contexts) do
        assert(restored["fov_"..context.id.."_mode"]==cfg["fov_"..context.id.."_mode"])
        assert(restored["fov_"..context.id]==cfg["fov_"..context.id])
    end
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do assert(not settings.fov_active(settings.builtin(name))) end
end)
-- Global modes and distance ------------------------------------------------
test("global FOV reaches every supported situation without changing their stored values",function()
    local h=boot();h.cfg.fov_sheathed_mode=0;h.cfg.fov_global_enabled=true;h.cfg.fov_global=88
    for _,context in ipairs(settings.fov_contexts) do
        local action=context.actions and action_ids[context.actions[1]] or 0
        h.action._CurrentAction=action;h.aim._IsAimMode=context.id=="aiming";h.weapon=context.id=="drawn"
        assert(h.run()==88,context.id)
        assert(h.cfg["fov_"..context.id]==(context.id=="sheathed" and 80 or context.default))
    end
end)
test("Custom and Vanilla take priority over global FOV and explicit equal values stay Custom",function()
    local h=boot();h.cfg.fov_global_enabled=true;h.cfg.fov_global=88
    assert(h.run()==80);h.cfg.fov_sheathed_mode=1;assert(h.run()==50)
    h.cfg.fov_sheathed_mode=0;assert(h.run()==88)
    h.cfg.fov_sheathed_mode=2;h.cfg.fov_sheathed=88;h.cfg.fov_global=95;assert(h.run()==88)
    h.cfg.fov_sheathed_mode=0;h.cfg.fov_global_enabled=false;assert(h.run()==50)
end)
test("global FOV still excludes unknown actions, other cameras and cutscenes",function()
    local h=boot();h.cfg.fov_global_enabled=true;h.cfg.fov_global=88
    h.action._CurrentAction=999;assert(h.run()==50)
    h.action._CurrentAction=0;h.playing=true;assert(h.run()==50)
    h.playing=false;h.manager._NowCameraType=2;assert(h.run()==50)
end)
test("global FOV with all contexts set to Vanilla performs no SDK work",function()
    local h=boot();h.cfg.fov_global_enabled=true
    for _,context in ipairs(settings.fov_contexts) do h.cfg["fov_"..context.id.."_mode"]=1 end
    local reads=h.reads;h.api.tick();h.run();h.run_distance();assert(h.reads==reads and h.conversions==0)
end)
test("distance scales only base depth and preserves native motion offsets",function()
    local h=boot();h.select_distance("sheathed",1.5);h.motion_x=2;h.motion_y=-10;h.motion_z=-25
    for _=1,100 do
        local result=h.run_distance();assert(result.x==14 and result.y==120 and result.z==-475)
        assert(h.source._CameraOfs_PlayerAction.z==-300 and h.source._CameraOfs_PlayerAction.x==12 and h.source._CameraOfs_PlayerAction.y==130)
    end
    assert(h.status.camera_distance.overrides==100 and h.source._Fov_PlayerAction==50)
end)
test("fractional distance inputs restore after native float rounding without accumulating",function()
    local h=boot();h.select_distance("sheathed",1.1234)
    local initial=single(-1234.5678);h.source._CameraOfs_PlayerAction.z=initial
    for _=1,100 do
        assert(h.run_distance().z==single(initial*1.1234))
        assert(h.source._CameraOfs_PlayerAction.z==initial)
    end
end)
test("positive native village depth scales and restores without altering height",function()
    local h=boot();h.select_distance("sheathed",1.75)
    h.source._CameraOfs_PlayerAction={x=0.0,y=single(-.4071428478),z=single(2.1070001125)}
    local initial=h.source._CameraOfs_PlayerAction.z
    local result=h.run_distance()
    assert(result.z==single(initial*1.75) and result.y==single(-.4071428478))
    assert(h.source._CameraOfs_PlayerAction.z==initial)
end)
test("closed nested distance restorations retry in order across fractional values",function()
    local h=boot();h.select_distance("sheathed",1.25)
    h.run_distance(nil,function(outer)
        h.cfg.camera_distance_sheathed=1.5
        h.run_distance(nil,function(middle)
            h.cfg.camera_distance_sheathed=1.75
            h.run_distance(nil,function(inner) h.fail_before=-450;h.original_distance(inner) end)
            h.original_distance(middle)
        end)
        h.fail_before=nil;h.original_distance(outer)
    end)
    assert(h.source._CameraOfs_PlayerAction.z==-300)
end)
test("a blocked global FOV recovers when its source becomes an explicit custom choice",function()
    local h=boot();h.cfg.fov_sheathed_mode=0;h.cfg.fov_global_enabled=true;h.cfg.fov_global=120;h.motion=60
    assert(h.run()==50);h.motion=0;assert(h.run()==50)
    h.cfg.fov_sheathed_mode=2;h.cfg.fov_sheathed=120;h.api.tick();assert(h.run()==120)
end)
test("distance 1 keeps the original result without redundant source writes",function()
    local h=boot();h.select_distance("sheathed",1);h.motion_z=-25
    assert(h.run_distance().z==-325 and #h.writes==0)
end)
test("global distance follows the native base and specific modes override it",function()
    local h=boot();h.cfg.custom_camera_distance=true;h.cfg.camera_distance_global_enabled=true;h.cfg.camera_distance_global=1.5
    assert(h.run_distance().z==-450)
    h.cfg.camera_distance_sheathed_mode=2;h.cfg.camera_distance_sheathed=2;assert(h.run_distance().z==-600)
    h.cfg.camera_distance_sheathed_mode=1;assert(h.run_distance().z==-300)
    h.cfg.camera_distance_sheathed_mode=0;h.cfg.camera_distance_global_enabled=false;assert(h.run_distance().z==-300)
end)
test("all supported situations expose independent distance values",function()
    for _,context in ipairs(settings.fov_contexts) do
        local h=boot();h.select_distance(context.id,1.25)
        h.action._CurrentAction=context.actions and action_ids[context.actions[1]] or 0
        h.aim._IsAimMode=context.id=="aiming";h.weapon=context.id=="drawn"
        assert(h.run_distance().z==-375,context.id)
    end
end)
test("distance ignores other cameras, unknown actions, title and cutscenes",function()
    local h=boot();h.select_distance("sheathed",2)
    h.playing=true;assert(h.run_distance().z==-300)
    h.playing=false;h.game._CurrentStatus=0;assert(h.run_distance().z==-300)
    h.game._CurrentStatus=1;h.manager._NowCameraType=4;assert(h.run_distance().z==-300)
    h.manager._NowCameraType=1;h.action._CurrentAction=999;assert(h.run_distance().z==-300)
end)
test("inactive distance does no reads or argument conversion and resumes vanilla immediately",function()
    local h=boot();h.cfg.custom_fov=false
    local reads=h.reads
    for _=1,100 do h.run_distance();h.api.tick() end
    assert(h.reads==reads and h.conversions==0)
    h.select_distance("sheathed",2);assert(h.run_distance().z==-600)
    h.cfg.custom_camera_distance=false;assert(h.run_distance().z==-300)
    h.cfg.custom_camera_distance=true;h.cfg.enabled=false;reads=h.reads
    h.run_distance();h.api.tick();assert(h.reads==reads)
end)
test("FOV and distance inherit and override independently",function()
    local h=boot();h.cfg.fov_global_enabled=true;h.cfg.fov_global=90;h.cfg.fov_sheathed_mode=0
    h.select_distance("sheathed",1.25);assert(h.run()==90 and h.run_distance().z==-375)
    h.cfg.fov_sheathed_mode=1;assert(h.run()==50 and h.run_distance().z==-375)
    h.cfg.camera_distance_sheathed_mode=1;h.cfg.fov_sheathed_mode=2
    assert(h.run()==80 and h.run_distance().z==-300)
end)
test("distance preserves newer height and shoulder changes while restoring owned depth",function()
    local h=boot();h.select_distance("sheathed",2)
    h.run_distance(nil,function(o)
        assert(o._CameraOfs_PlayerAction.z==-600)
        o._CameraOfs_PlayerAction.x=44;o._CameraOfs_PlayerAction.y=99;h.original_distance(o)
    end)
    local v=h.source._CameraOfs_PlayerAction;assert(v.x==44 and v.y==99 and v.z==-300)
end)
test("distance preserves a newer game depth instead of restoring over it",function()
    local h=boot();h.select_distance("sheathed",2)
    h.run_distance(nil,function(o) o._CameraOfs_PlayerAction.z=-222;h.original_distance(o) end)
    assert(h.source._CameraOfs_PlayerAction.z==-222)
end)
test("distance partial write failures restore depth and retry failed restoration",function()
    for _,kind in ipairs({"fail_before","fail_after"}) do
        local h=boot();h.select_distance("sheathed",2);h[kind]=-600;h.run_distance()
        assert(h.source._CameraOfs_PlayerAction.z==-300 and #h.errors==1)
    end
    local h=boot();h.select_distance("sheathed",2);h.fail_before=-300;h.run_distance()
    assert(h.source._CameraOfs_PlayerAction.z==-600)
    h.cfg.custom_camera_distance=false;h.fail_before=nil;h.api.tick();assert(h.source._CameraOfs_PlayerAction.z==-300)
end)
test("nested distance overrides scale the clean base rather than multiplying each other",function()
    local h=boot();h.select_distance("sheathed",2)
    h.run_distance(nil,function(outer)
        h.cfg.camera_distance_sheathed=3;assert(h.run_distance().z==-900)
        assert(outer._CameraOfs_PlayerAction.z==-600);h.original_distance(outer)
    end)
    assert(h.source._CameraOfs_PlayerAction.z==-300)
end)
test("nested Vanilla distance strips the outer custom depth and preserves FOV scope",function()
    local h=boot();h.select_distance("sheathed",2)
    h.run(nil,function(fov)
        h.run_distance(nil,function(outer)
            h.cfg.camera_distance_sheathed_mode=1;assert(h.run_distance().z==-300)
            assert(outer._CameraOfs_PlayerAction.z==-600 and fov._Fov_PlayerAction==80)
            h.original_distance(outer)
        end)
        h.original(fov)
    end)
    assert(h.source._CameraOfs_PlayerAction.z==-300 and h.source._Fov_PlayerAction==50)
end)
test("reset restores simultaneous distance and FOV scopes",function()
    local h=boot();h.select_distance("sheathed",2)
    h.run(nil,function(fov)
        h.run_distance(nil,function(distance) h.api.reset();h.original_distance(distance) end)
        assert(fov._Fov_PlayerAction==50 and fov._CameraOfs_PlayerAction.z==-300);h.original(fov)
    end)
    assert(h.run()==50 and h.run_distance().z==-300)
end)
test("distance rejects invalid settings, vectors and float overflow",function()
    for _,value in ipairs({0,-1,0.24,3.01,0/0,math.huge}) do
        local h=boot();h.select_distance("sheathed",value);assert(h.run_distance().z==-300 and #h.writes==0)
    end
    local h=boot();h.select_distance("sheathed",3);h.source._CameraOfs_PlayerAction.z=-2e38
    h.run_distance();assert(#h.writes==0)
    local h=boot();h.select_distance("sheathed",2);h.source._CameraOfs_PlayerAction.x=0/0
    h.run_distance();assert(#h.writes==0 and #h.errors==1)
end)
test("missing distance metadata leaves FOV available and does not install its hook",function()
    for _,key in ipairs({"_CameraOfs_PlayerAction","CalcSuggestion_CameraOfs()"}) do
        local h=boot({["snow.camera.CameraSuggestion_PlayerCamera"]=key})
        assert(h.api.available and not h.api.distance and not h.distance_hook and h.run()==80)
    end
end)
test("missing FOV metadata does not disable the independent distance hook",function()
    local h=boot({["snow.camera.CameraSuggestion_PlayerCamera"]="_Fov_Output"})
    h.select_distance("sheathed",2);assert(not h.api.available and h.api.distance and h.run_distance().z==-600)
end)
test("global and specific camera values are retained in settings but excluded from custom presets",function()
    local cfg=settings.defaults();cfg.custom_fov=true;cfg.custom_camera_distance=true
    cfg.fov_global_enabled=true;cfg.fov_global=90;cfg.camera_distance_global_enabled=true;cfg.camera_distance_global=1.5
    for i,context in ipairs(settings.fov_contexts) do
        cfg["fov_"..context.id.."_mode"]=i%3;cfg["camera_distance_"..context.id.."_mode"]=(i+1)%3
        cfg["fov_"..context.id]=60+i;cfg["camera_distance_"..context.id]=1+i/10
    end
    local saved=settings.sanitize_slots({{name="Camera",settings=cfg}})[1].settings
    for key,value in pairs(cfg) do if key:find("fov",1,true) or key:find("camera_distance",1,true) then assert(saved[key]==nil,key);assert(settings.sanitize(cfg)[key]==value,key) end end
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do
        local c=settings.builtin(name);assert(not settings.fov_active(c) and not settings.distance_active(c))
    end
    for _,name in ipairs({"SD Shadows","HD Shadows"}) do
        local c=settings.shadow_preset(cfg,name);assert(c.fov_global==90 and c.camera_distance_global==1.5 and c.custom_camera_distance)
    end
end)
test("old FOV checkboxes become explicit modes during current settings loading",function()
    local cfg=settings.sanitize({custom_fov=true,fov_sheathed_enabled=true,fov_sheathed=85,fov_drawn_enabled=false})
    assert(cfg.fov_sheathed_mode==2 and cfg.fov_sheathed==85 and cfg.fov_drawn_mode==0 and cfg.fov_sheathed_enabled==nil)
    assert(settings.sanitize({fov_sheathed_enabled=true,fov_sheathed_mode=1}).fov_sheathed_mode==1)
    local cfg=settings.sanitize({fov_sheathed_mode=99,camera_distance_sheathed_mode=-5,camera_distance_global=math.huge})
    assert(cfg.fov_sheathed_mode==2 and cfg.camera_distance_sheathed_mode==0 and cfg.camera_distance_global==1)
end)


-- Native height curve and scoped restoration -------------------------------
local function close(a,b) assert(math.abs(a-b)<0.00002,tostring(a).." ~= "..tostring(b)) end
local function normal_height(p) return p<=100 and -.5*(100-p)/70 or 0 end
test("distance uses the native near-height curve without scaling action height",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.source._CameraOfs_PlayerAction={x=12.0,y=single(4-.5),z=single(4.9*.3)}
    local result=h.run_distance()
    close(result.y,4+normal_height(60));close(result.z,4.9*.6);assert(result.x==12)
    assert(h.source._CameraOfs_PlayerAction.y==3.5 and h.source._CameraOfs_PlayerAction.z==single(4.9*.3))
end)
test("native option positions and fractional multipliers evaluate the same curve",function()
    for _,p in ipairs({30,60,80,100,130}) do for _,r in ipairs({.25,.7,1,1.1234,2,3}) do
        local h=boot();h.select_distance("sheathed",r);h.convert(1,p)
        local initial=single(8+normal_height(p));h.source._CameraOfs_PlayerAction.y=initial
        close(h.run_distance().y,initial+normal_height(p*r)-normal_height(p))
        assert(h.source._CameraOfs_PlayerAction.y==initial)
    end end
end)
test("height extrapolates below the native near endpoint instead of clamping",function()
    local h=boot();h.select_distance("sheathed",.25);h.convert(1,30)
    h.source._CameraOfs_PlayerAction.y=-.5
    close(h.run_distance().y,normal_height(7.5));assert(h.run_distance().y<-.5)
end)
test("a disabled native far branch stays disabled beyond the vanilla range",function()
    local h=boot();h.select_distance("sheathed",3);h.convert(1,130)
    h.source._CameraOfs_PlayerAction.y=5;assert(h.run_distance().y==5)
end)
test("an enabled far-height branch extrapolates beyond its native endpoint",function()
    local h=boot();h.select_distance("sheathed",3)
    h.curve._OfsZPercent_Farest=150;h.curve._OfsY_Farest_StartPercent=100;h.curve._OfsY_Farest=2
    h.convert(1,130);h.source._CameraOfs_PlayerAction.y=single(7+1.2)
    close(h.run_distance().y,single(8.2)+(390-100)*2/50-1.2)
end)
test("the normal and Palamute tables are selected by native reflection mode",function()
    for _,kind in ipairs({3,4}) do
        local h=boot();h.action._CurrentAction=41;h.select_distance("dog_ride",2);h.convert(kind,50)
        assert(h.run_distance().y==130 and h.run_distance().z==-600)
        h.dog_curve._OfsY_Nearest=-2;h.convert(kind,50)
        close(h.run_distance().y,132)
    end
end)
test("NoReflect and Z-only calls discard a previous height calibration",function()
    for _,kind in ipairs({0,2}) do
        local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
        assert(h.run_distance().y~=130);h.convert(kind,130)
        assert(h.run_distance().y==130 and h.run_distance().z==-600)
    end
end)
test("unknown native reflection modes never reuse a previous height curve",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30);h.convert(99,130)
    assert(h.run_distance().y==130)
end)
test("1x is an exact height and depth no-op with no source writes",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.cfg.camera_distance_sheathed=1;h.writes={};local result=h.run_distance()
    assert(result.y==130 and result.z==-300 and #h.writes==0)
end)
test("turning off or choosing Vanilla immediately removes both temporary axes",function()
    for _,exit in ipairs({"feature","master","vanilla","global_off","reset"}) do
        local h=boot();h.select_distance("sheathed",2);h.convert(1,30);assert(h.run_distance().y~=130)
        if exit=="feature" then h.cfg.custom_camera_distance=false
        elseif exit=="master" then h.cfg.enabled=false
        elseif exit=="vanilla" then h.cfg.camera_distance_sheathed_mode=1
        elseif exit=="global_off" then h.cfg.camera_distance_sheathed_mode=0
        else h.api.reset() end
        local r=h.run_distance();assert(r.y==130 and r.z==-300,exit)
    end
end)
test("distance slider edits reuse native calibration without baking height into source data",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    for _,r in ipairs({2,.25,3,1.2345,1,2}) do
        h.cfg.camera_distance_sheathed=r
        close(h.run_distance().y,130+normal_height(30*r)-normal_height(30))
        assert(h.source._CameraOfs_PlayerAction.y==130 and h.source._CameraOfs_PlayerAction.z==-300)
    end
end)
test("height does not accumulate over repeated fractional native Single writes",function()
    local h=boot();h.select_distance("sheathed",1.2345);h.convert(1,30)
    h.source._CameraOfs_PlayerAction.y=single(-.5)
    for _=1,100 do
        close(h.run_distance().y,normal_height(30*1.2345))
        assert(h.source._CameraOfs_PlayerAction.y==-.5)
    end
end)
test("a new action cannot inherit calibration from the previous action",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30);assert(h.run_distance().y~=130)
    h.action._CurrentAction=3;h.select_distance("crouch",2);assert(h.run_distance().y==130)
    h.convert(1,60);close(h.run_distance().y,130-normal_height(60))
end)
test("FSM subtype changes cannot reuse a previous calibration",function()
    local h=boot();h.action._CurrentAction=66;h.action._CurrentDataType=2;h.select_distance("sheathed",2);h.convert(1,30)
    assert(h.run_distance().y~=130);h.action._CurrentDataType=3;assert(h.run_distance().y==130)
end)
test("camera and parameter replacements reject a previous scene's calibration",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    local old=h.manager._RefCameraParam_UserData;h.manager._RefCameraParam_UserData=nil
    assert(h.run_distance().y==130);h.manager._RefCameraParam_UserData=old
    local original=h.manager;local fresh={};for k,v in pairs(original) do fresh[k]=v end
    h.types["snow.CameraManager"].parent.fields._Instance.object=fresh
    assert(h.run_distance().y==130)
end)
test("a changed parameter reference during conversion discards the observation",function()
    local h=boot();h.select_distance("sheathed",2)
    h.convert(1,30,function() h.manager._RefCameraParam_UserData=nil end)
    h.manager._RefCameraParam_UserData=h.parameters;assert(h.run_distance().y==130)
end)
test("a different return buffer never publishes a calibration",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30,nil,nil,654321)
    assert(h.run_distance().y==130)
end)
test("native observer filters unrelated parameter instances and preserves valid current calibration",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    local other={};for k,v in pairs(h.parameters) do other[k]=v end;other.address=9999
    h.convert(1,130,nil,other)
    close(h.run_distance().y,130+normal_height(60)-normal_height(30))
end)
test("native calibration reads remain cached and do not write native return data",function()
    local h=boot();h.select_distance("sheathed",2);local lookups=h.lookups
    for _=1,100 do h.convert(1,30);h.run_distance() end
    assert(h.lookups==lookups and #h.errors==0)
end)
test("inactive native observer performs no SDK reads or argument conversions",function()
    for _,exit in ipairs({"feature","master","vanilla","reset"}) do
        local h=boot();h.cfg.custom_fov=false;h.select_distance("sheathed",2);h.convert(1,30)
        if exit=="feature" then h.cfg.custom_camera_distance=false
        elseif exit=="master" then h.cfg.enabled=false
        elseif exit=="vanilla" then h.cfg.camera_distance_sheathed_mode=1 else h.api.reset() end
        h.api.tick();local reads,conversions=h.reads,h.conversions
        for _=1,100 do h.convert(1,30);h.run_distance();h.api.tick() end
        assert(h.reads==reads and h.conversions==conversions,exit)
    end
end)
test("title cutscene and other camera conversions never establish a height override",function()
    for _,state in ipairs({"title","cutscene","other","unknown"}) do
        local h=boot();h.select_distance("sheathed",2)
        if state=="title" then h.game._CurrentStatus=0 elseif state=="cutscene" then h.playing=true
        elseif state=="other" then h.manager._NowCameraType=4 else h.action._CurrentAction=999 end
        h.convert(1,30);assert(h.run_distance().y==130 and #h.writes==0)
        h.game._CurrentStatus=1;h.playing=false;h.manager._NowCameraType=1;h.action._CurrentAction=0
        assert(h.run_distance().y==130)
    end
end)
test("invalid calibration values and native percentages keep depth usable without height",function()
    for _,v in ipairs({0/0,math.huge,-math.huge}) do
        local h=boot();h.select_distance("sheathed",2);h.curve._OfsY_Nearest=v;h.convert(1,30)
        assert(h.run_distance().y==130 and h.run_distance().z==-600)
        local h=boot();h.select_distance("sheathed",2);h.convert(1,v);assert(h.run_distance().y==130)
    end
end)
test("degenerate native branches avoid division by zero",function()
    local h=boot();h.select_distance("sheathed",2)
    h.curve._OfsZPercent_Nearest=100;h.curve._OfsZPercent_Farest=200;h.convert(1,100)
    assert(h.run_distance().y==130)
end)
test("overflow in an extrapolated height cannot write an invalid camera vector",function()
    local h=boot();h.select_distance("sheathed",3)
    h.curve._OfsY_Farest=3e38;h.curve._OfsY_Farest_StartPercent=100;h.convert(1,130)
    h.run_distance();assert(#h.writes==0 and h.source._CameraOfs_PlayerAction.y==130)
end)
test("partial setter failures restore height and depth together",function()
    for _,key in ipairs({"fail_before","fail_after"}) do
        local h=boot();h.select_distance("sheathed",2);h.convert(1,30);h[key]=-600;h.run_distance()
        assert(h.source._CameraOfs_PlayerAction.y==130 and h.source._CameraOfs_PlayerAction.z==-300)
    end
end)
test("failed restoration retries both axes after the feature is disabled",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30);h.fail_before=-300;h.run_distance()
    assert(h.source._CameraOfs_PlayerAction.y~=130);h.fail_before=nil;h.cfg.custom_camera_distance=false;h.api.tick()
    assert(h.source._CameraOfs_PlayerAction.y==130 and h.source._CameraOfs_PlayerAction.z==-300)
end)
test("new native height and shoulder writes survive owned depth restoration",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.run_distance(nil,function(o) o._CameraOfs_PlayerAction.y=77;o._CameraOfs_PlayerAction.x=88;h.original_distance(o) end)
    local v=h.source._CameraOfs_PlayerAction;assert(v.y==77 and v.x==88 and v.z==-300)
end)
test("new native depth survives owned height restoration",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.run_distance(nil,function(o) o._CameraOfs_PlayerAction.z=-222;h.original_distance(o) end)
    assert(h.source._CameraOfs_PlayerAction.y==130 and h.source._CameraOfs_PlayerAction.z==-222)
end)
test("nested custom and Vanilla scopes restore height in stack order",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.run_distance(nil,function(outer)
        local outer_y=outer._CameraOfs_PlayerAction.y
        h.cfg.camera_distance_sheathed=3;close(h.run_distance().y,130+normal_height(90)-normal_height(30))
        close(outer._CameraOfs_PlayerAction.y,outer_y)
        h.cfg.camera_distance_sheathed_mode=1;assert(h.run_distance().y==130)
        close(outer._CameraOfs_PlayerAction.y,outer_y);h.original_distance(outer)
    end)
    assert(h.source._CameraOfs_PlayerAction.y==130 and h.source._CameraOfs_PlayerAction.z==-300)
end)
test("reset during a height scope restores both source axes",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.run_distance(nil,function(o) h.api.reset();assert(o._CameraOfs_PlayerAction.y==130 and o._CameraOfs_PlayerAction.z==-300) end)
    assert(h.run_distance().y==130)
end)
test("missing calibration APIs preserve independent FOV and depth with a visible error",function()
    for _,missing in ipairs({{["snow.CameraManager"]="_RefCameraParam_UserData"},
        {["snow.camera.CameraParam_UserData"]="_RefUserData"},
        {["snow.camera.CameraUserData_OptionMenuCameraOffset"]="_OfsY_Nearest"},
        {["snow.camera.CameraParam_UserData"]=true}}) do
        local h=boot(missing);h.select_distance("sheathed",2)
        assert(h.api.available and h.api.distance and not h.curve_hook and h.status.camera_distance.error)
        assert(h.run()==80 and h.run_distance().z==-600 and h.run_distance().y==130)
    end
end)
test("native reflection enums determine behavior independently of their numeric values",function()
    local h=boot({["snow.camera.CameraParam_UserData.ReflectCameraOffset"]="NoReflect"})
    assert(not h.curve_hook and h.api.distance and h.status.camera_distance.error)
end)
test("built-in look presets preserve every camera switch mode and value",function()
    local cfg=settings.defaults();cfg.custom_fov=true;cfg.custom_camera_distance=false
    cfg.fov_global_enabled=true;cfg.fov_global=91;cfg.camera_distance_global_enabled=true;cfg.camera_distance_global=1.7
    for i,c in ipairs(settings.fov_contexts) do
        cfg["fov_"..c.id.."_mode"]=i%3;cfg["fov_"..c.id]=60+i
        cfg["camera_distance_"..c.id.."_mode"]=(i+1)%3;cfg["camera_distance_"..c.id]=.25+i/10
    end
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]","SD Shadows","HD Shadows"}) do
        local result=name:find("Shadows") and settings.shadow_preset(cfg,name) or settings.builtin(name,cfg)
        for k,v in pairs(cfg) do if k:find("fov",1,true) or k:find("camera_distance",1,true) then assert(result[k]==v,name..": "..k) end end
        result.fov_global=20;assert(cfg.fov_global==91)
    end
end)


test("nested conversions recover their own percent from the native return vector",function()
    local h=boot();h.select_distance("sheathed",2)
    h.convert(1,30,function() h.convert(1,130) end)
    close(h.run_distance().y,130+normal_height(60)-normal_height(30))
end)
test("a modified native return height cannot publish an incompatible calibration",function()
    local h=boot();h.select_distance("sheathed",2)
    h.convert(1,30,function(args) args[1].y=500 end)
    assert(h.run_distance().y==130)
end)
test("zero source depth cannot reuse the shared percent as an unverified observation",function()
    local h=boot();h.select_distance("sheathed",2);h.input_z=0;h.convert(1,30)
    assert(h.run_distance().y==130)
end)
test("a new suggestion on the same player cannot reuse the old calibration",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    local original=h.source;local new={};for k,v in pairs(original) do new[k]=v end;new.address=999
    h.source=new;h.camera._RefCameraSuggestion=new
    assert(h.run_distance().y==130 and h.run_distance().z==-600)
end)


test("small native depth still identifies the call's own percent after a nested conversion",function()
    local h=boot();h.select_distance("sheathed",.25);h.input_z=0.0000001
    h.convert(1,130,function() h.convert(1,200) end)
    close(h.run_distance().y,130+normal_height(130*.25)-normal_height(130))
end)
test("native result read failures leave no stale calibration and recover next call",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.convert(1,60,function() h.fail_read="y" end);h.fail_read=nil
    assert(h.run_distance().y==130 and #h.errors==1)
    h.convert(1,30);close(h.run_distance().y,130+normal_height(60)-normal_height(30))
end)

test("native vector snapshots survive in-place field writes and nested restoration",function()
    local h=boot();h.in_place_vectors=true;h.select_distance("sheathed",2)
    local field=h.types["snow.camera.CameraSuggestion_PlayerCamera"].fields._CameraOfs_PlayerAction
    local saved=field:get_data(h.source);local engine=h.source._CameraOfs_PlayerAction
    h.run_distance(nil,function(o)
        assert(o._CameraOfs_PlayerAction==engine and saved.z==-300)
        h.cfg.camera_distance_sheathed=3
        h.run_distance(nil,function(inner) assert(inner._CameraOfs_PlayerAction.z==-900);h.original_distance(inner) end)
        assert(o._CameraOfs_PlayerAction.z==-600);o._CameraOfs_PlayerAction.x=44;h.original_distance(o)
    end)
    assert(h.source._CameraOfs_PlayerAction==engine and engine.z==-300 and engine.y==130 and engine.x==44)
    assert(saved.x==12 and saved.z==-300 and #h.errors==0)
end)

test("input read errors leave FOV and distance untouched and recover on the next call",function()
    for _,kind in ipairs({"fov","distance"}) do
        local h=boot();h.select_distance("sheathed",2)
        h.fail_read=kind=="fov" and "_Fov_PlayerAction" or "_CameraOfs_PlayerAction"
        if kind=="fov" then h.run() else h.run_distance() end
        assert(h.source._Fov_PlayerAction==50 and h.source._CameraOfs_PlayerAction.z==-300 and #h.errors==1)
        h.fail_read=nil
        if kind=="fov" then assert(h.run()==80) else assert(h.run_distance().z==-600) end
        assert(h.source._Fov_PlayerAction==50 and h.source._CameraOfs_PlayerAction.z==-300)
    end
end)

test("FOV output read errors still restore the calculation input",function()
    local h=boot();h.fail_read="_Fov_Output";h.run()
    assert(h.source._Fov_PlayerAction==50 and #h.errors==1 and h.status.fov.overrides==0)
    h.fail_read=nil;assert(h.run()==80 and h.status.fov.overrides==1)
end)

test("calibration preparation errors clear the previous observation before distance resumes",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    h.fail_read="_OfsY_Nearest";h.convert(1,60);h.fail_read=nil
    assert(h.run_distance().y==130 and #h.errors==1)
    h.convert(1,30);close(h.run_distance().y,130+normal_height(60)-normal_height(30))
end)

test("camera situations are reread between hooks and after action changes",function()
    local h=boot();h.cfg.fov_drawn_mode=2;h.cfg.fov_drawn=90
    h.select_distance("sheathed",.8);h.cfg.camera_distance_drawn_mode=2;h.cfg.camera_distance_drawn=1.5
    assert(h.run()==80);h.weapon=true;assert(h.run_distance().z==-450)
    h.api.tick();assert(h.run()==90);h.aim._IsAimMode=true
    h.cfg.fov_aiming_mode=2;h.cfg.fov_aiming=65;assert(h.run()==65)
    h.action._CurrentAction=6;h.aim._IsAimMode=false;assert(h.run()==90)
    h.weapon=false;h.api.tick();assert(h.run()==80 and h.run_distance().z==-240)
end)

test("disabling during a calibration call cannot publish its observation",function()
    local h=boot();h.select_distance("sheathed",2)
    h.convert(1,30,function() h.cfg.enabled=false end);h.cfg.enabled=true
    assert(h.run_distance().y==130 and #h.errors==0)
    h.convert(1,30);close(h.run_distance().y,130+normal_height(60)-normal_height(30))
end)

test("a failed pre write stays closed until its baseline can be restored",function()
    local h=boot();h.fail_after=80;h.fail_before=50
    h.run(nil,function(o)
        h.cfg.fov_sheathed=90
        assert(h.run()==80,"nested override bypassed a failed closed restoration")
        h.original(o)
    end)
    h.fail_after=nil;h.fail_before=nil;h.cfg.custom_fov=false;h.api.tick()
    assert(h.source._Fov_PlayerAction==50)
end)

test("context errors in calibration cannot retain a previous valid observation",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    local method=h.types["snow.eventcut.EventManager"].methods["get_Playing()"]
    local call=method.call;method.call=function()error("injected playback query failure")end
    h.convert(1,60);method.call=call
    assert(h.run_distance().y==130 and #h.errors==1)
    h.convert(1,30);close(h.run_distance().y,130+normal_height(60)-normal_height(30))
end)

test("a closed parent recovered by the next active pre cannot reenter its heads chain",function()
    local h=boot();h.fail_before=50
    local previous,mask,interval=debug.gethook()
    local instructions=0
    debug.sethook(function()
        instructions=instructions+1000
        if instructions>1000000 then error("camera recovery exceeded its instruction budget") end
    end,"",1000)
    local ok,err=pcall(function()
        h.run();assert(h.source._Fov_PlayerAction==80 and #h.errors==1)
        h.fail_before=nil
        assert(h.run()==80 and h.source._Fov_PlayerAction==50)
        h.api.tick()
        assert(h.cfg.custom_fov and h.source._Fov_PlayerAction==50)
    end)
    debug.sethook(previous,mask,interval)
    assert(ok,err)
end)

test("a calibration call without camera context clears its previous height observation",function()
    local h=boot();h.select_distance("sheathed",2);h.convert(1,30)
    assert(h.run_distance().y~=130)
    h.playing=true;h.convert(1,30);h.playing=false
    local result=h.run_distance()
    assert(result.y==130 and result.z==-600 and #h.errors==0)
end)

local function vanilla_curves(h)
    h.curve._OfsY_Nearest=0.0;h.dog_curve._OfsZPercent_Farest=single(109.8)
    for _,curve in ipairs({h.curve,h.dog_curve}) do
        curve._OfsZPercent_Nearest=100.0;curve._OfsY_Farest=single(.3);curve._OfsY_Farest_StartPercent=100.0
    end
end

test("Lower swaps both native curves even with distance overrides off and restores on uncheck",function()
    local h=boot();vanilla_curves(h)
    local reads=h.reads
    h.api.tick();assert(h.api.lower_curve and h.reads==reads and #h.writes==0)
    h.cfg.camera_distance_lower_curve=true;h.api.tick()
    assert(h.curve._OfsZPercent_Nearest==30 and h.curve._OfsY_Nearest==-.5
        and h.curve._OfsY_Farest==-.5 and h.curve._OfsY_Farest_StartPercent==200)
    assert(h.dog_curve._OfsZPercent_Nearest==50 and h.dog_curve._OfsY_Farest==0
        and h.dog_curve._OfsY_Farest_StartPercent==200)
    assert(#h.writes==7)
    for _=1,120 do h.api.tick() end
    assert(#h.writes==7,"stable curves must not be rewritten")
    h.cfg.camera_distance_lower_curve=false;h.api.tick()
    assert(h.curve._OfsZPercent_Nearest==100 and h.curve._OfsY_Nearest==0
        and h.curve._OfsY_Farest==single(.3) and h.curve._OfsY_Farest_StartPercent==100)
    assert(h.dog_curve._OfsZPercent_Nearest==100 and h.dog_curve._OfsY_Farest==single(.3)
        and h.dog_curve._OfsY_Farest_StartPercent==100)
end)

test("the native modes and custom multipliers compose with the Lower calibration",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.select_distance("sheathed",2)
    local shifted=h.convert(1,35)
    close(shifted.y,5+normal_height(35));close(shifted.z,4.9*.35)
    close(h.run_distance().y,130+normal_height(70)-normal_height(35))
    local depth_only=h.convert(2,35);assert(depth_only.y==5);close(depth_only.z,4.9*.35)
    local untouched=h.convert(0,35);assert(untouched.y==5);close(untouched.z,4.9)
    local riding=h.convert(3,52.99);assert(riding.y==5);close(riding.z,4.9*.5299)
end)

test("Lower restores owned fields on master off and reset and preserves external writes",function()
    for _,reset in ipairs({false,true}) do
        local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
        h.curve._OfsY_Nearest=-.25
        if reset then h.api.reset() else h.cfg.enabled=false;h.api.tick() end
        assert(h.curve._OfsY_Nearest==-.25 and h.curve._OfsZPercent_Nearest==100
            and h.dog_curve._OfsZPercent_Nearest==100)
        local writes=#h.writes;h.api.tick();assert(#h.writes==writes)
    end
end)

test("Lower releases replaced calibrations and binds both new ones",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    local old=h.curve
    local new={};for k,v in pairs(old) do new[k]=v end
    new._OfsZPercent_Nearest=95.0
    h.parameters._RefUserData=new;h.api.tick()
    assert(old._OfsZPercent_Nearest==100 and new._OfsZPercent_Nearest==30 and h.dog_curve._OfsZPercent_Nearest==50)
    h.api.reset();assert(new._OfsZPercent_Nearest==95 and h.dog_curve._OfsZPercent_Nearest==100)
end)

test("a partial Lower write rolls back both tables and can be retried",function()
    local h=boot();vanilla_curves(h)
    h.cfg.camera_distance_lower_curve=true;h.fail_after=50;h.api.tick()
    assert(h.curve._OfsZPercent_Nearest==100 and h.dog_curve._OfsZPercent_Nearest==100
        and h.status.camera_curve.error and #h.errors==1)
    h.fail_after=nil;h.api.tick()
    assert(h.curve._OfsZPercent_Nearest==30 and h.dog_curve._OfsZPercent_Nearest==50 and not h.status.camera_curve.error)
end)

test("Wyvern Riding uses Lower with no distance override or with a neutral multiplier",function()
    for _,multiplier in ipairs({false,1}) do
        local h=boot();vanilla_curves(h);h.action._CurrentAction=34
        local original=h.convert(0)
        assert(original.y==5);close(original.z,4.9)
        h.source._CameraOfs_PlayerAction=original
        h.select_distance("wyvern",.6)
        local manual=h.run_distance()
        if multiplier then h.select_distance("wyvern",multiplier)
        else h.cfg.custom_camera_distance=false end
        h.cfg.camera_distance_lower_curve=true;h.api.tick()
        local near,far=h.dog_curve._OfsZPercent_Nearest,h.dog_curve._OfsZPercent_Farest
        h.expected_curve_mode=3
        for _,case in ipairs({{0,.573789472}, {5,.6}, {100,1.098000031}}) do
            local adjusted=h.convert(0,near+(far-near)*case[1]/100)
            assert(adjusted.y==5);close(adjusted.z,4.9*case[2])
            if case[1]==5 then assert(adjusted.y==manual.y);close(adjusted.z,manual.z) end
        end
        local foreign=h.convert(0,52.99,nil,nil,987654)
        close(foreign.z,4.9*.5299)
        assert(#h.errors==0)
    end
end)

test("Wyvern Riding preserves the finisher, native reflection modes and other cameras",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    for _,action in ipairs({0,36,41,34}) do
        h.action._CurrentAction=action
        for _,mode in ipairs({0,1,2,3,4}) do
            h.expected_curve_mode=(action==34 and mode==0) and 3 or mode
            local adjusted=h.convert(mode,52.99)
            local factor=action==34 and mode==0 and .6 or mode==0 and 1 or .5299
            close(adjusted.z,4.9*factor)
        end
    end
    h.expected_curve_mode=nil
    h.playing=true;h.convert(0,35);h.playing=false
    h.game._CurrentStatus=0;h.convert(0,35);h.game._CurrentStatus=1
    h.manager._NowCameraType=2;h.convert(0,35);h.manager._NowCameraType=1
    assert(#h.errors==0)
end)

test("Wyvern Riding only reflects against the active installed calibration",function()
    local h=boot();vanilla_curves(h);h.action._CurrentAction=34;h.cfg.camera_distance_lower_curve=true
    h.convert(0,35)
    h.api.tick()
    local other={};for k,v in pairs(h.parameters) do other[k]=v end;other.address=9999
    h.convert(0,35,nil,other)
    local saved=h.parameters._RefUserData_Dog
    h.parameters._RefUserData_Dog=h.curve
    h.convert(0,35)
    h.parameters._RefUserData_Dog=saved
    h.cfg.camera_distance_lower_curve=false;h.convert(0,35)
    h.cfg.camera_distance_lower_curve=true;h.cfg.enabled=false;h.convert(0,35)
    h.cfg.enabled=true;h.api.reset();h.convert(0,35)
    assert(#h.errors==0)
end)

test("a Wyvern Riding multiplier composes with the mounted depth at native height",function()
    local h=boot();vanilla_curves(h);h.action._CurrentAction=34;h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.select_distance("wyvern",.5)
    h.expected_curve_mode=3
    local native=h.convert(0,52.99)
    close(native.z,4.9*.6)
    h.source._CameraOfs_PlayerAction=native
    local result=h.run_distance()
    close(result.z,native.z*.5)
    assert(result.y==5 and #h.errors==0)
end)

test("Lower moves only the lateral camera pivot while aiming a Wiredash",function()
    local h=boot();vanilla_curves(h);h.wire_aim=true
    assert(h.run_wire().x==12 and not h.wire_reads)
    h.cfg.camera_distance_lower_curve=true;h.api.tick()
    local v=h.run_wire()
    close(v.x,12.9);assert(v.y==130 and v.z==-300)
    assert(h.source._TargetOfs_PlayerAction.x==12)
    h.wire_aim=false
    assert(h.run_wire().x==12)
    h.wire_aim=true;h.cfg.camera_distance_lower_curve=false
    local reads=h.wire_reads
    assert(h.run_wire().x==12 and h.wire_reads==reads)
    h.cfg.camera_distance_lower_curve=true;h.cfg.enabled=false
    assert(h.run_wire().x==12 and h.wire_reads==reads)
end)

test("Wiredash framing is scoped to the local gameplay camera and a sheathed weapon",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.aim._IsAimMode=true
    assert(h.run_wire().x==12)
    h.wire_aim=true
    close(h.run_wire().x,12.9)
    h.weapon=true
    assert(h.run_wire().x==12)
    h.weapon=false;h.playing=true
    assert(h.run_wire().x==12)
    h.playing=false;h.action._CurrentAction=34
    assert(h.run_wire().x==12)
    h.action._CurrentAction=0;h.game._CurrentStatus=0
    assert(h.run_wire().x==12)
    h.game._CurrentStatus=2;h.manager._NowCameraType=0
    assert(h.run_wire().x==12)
    assert(#h.errors==0)
end)

test("Wiredash framing composes with distance and restores inputs across nested calls",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.wire_aim=true;h.select_distance("sheathed",.5)
    local v=h.run_wire(nil,function(o)
        close(o._TargetOfs_PlayerAction.x,12.9)
        close(h.run_wire().x,12.9)
        h.wire_aim=false
        assert(h.run_wire().x==12)
        close(o._TargetOfs_PlayerAction.x,12.9)
        h.original_wire(o)
        o._TargetOfs_PlayerAction.x=44
    end)
    close(v.x,12.9);assert(v.z==-300)
    local distance=h.run_distance()
    assert(distance.x==12 and distance.z==-150)
    assert(h.source._TargetOfs_PlayerAction.x==44 and h.source._TargetOfs_PlayerAction.z==-300)
end)

test("reset restores the lateral input in flight and stops applying it",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.wire_aim=true
    h.run_wire(nil,function(o)
        close(o._TargetOfs_PlayerAction.x,12.9)
        h.api.reset()
        assert(o._TargetOfs_PlayerAction.x==12)
        h.original_wire(o)
    end)
    assert(h.run_wire().x==12 and #h.errors==0)
end)

test("Lower and distance still work without the Wiredash predicate",function()
    local h=boot({["snow.player.PlayerBase"]="isTargetingHunterWire()"})
    vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.wire_aim=true;h.select_distance("sheathed",.5)
    assert(h.api.lower_curve and h.curve._OfsZPercent_Nearest==30)
    local v=h.run_wire()
    assert(v.x==12 and v.z==-300 and h.run_distance().z==-150 and #h.errors==0)
end)

test("Lower moves the native height into the pivot while aiming a throwable",function()
    local h=boot();vanilla_curves(h)
    h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.input._CameraMode=1
    local native=h.convert(1,35)
    h.source._CameraOfs_PlayerAction=native
    local pivot=h.run_wire()
    local distance=h.run_distance()
    close(pivot.y,130+(native.y-5))
    assert(distance.y==5 and distance.z==native.z and pivot.x==12)
    assert(h.source._CameraOfs_PlayerAction.y==native.y and h.source._TargetOfs_PlayerAction.y==130)
    h.input._CameraMode=0
    assert(h.run_wire().y==130 and h.run_distance().y==native.y)
end)

test("Lower moves the scaled height into the Wiredash pivot and keeps the lateral shift",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.wire_aim=true;h.input._CameraMode=1;h.select_distance("sheathed",.8)
    local native=h.convert(1,35)
    h.source._CameraOfs_PlayerAction=native
    local pivot=h.run_wire()
    local distance=h.run_distance()
    close(pivot.x,12.9);close(pivot.y,130-.5*(100-28)/(100-30))
    close(distance.z,native.z*.8);close(distance.y,5)
    assert(distance.x==12 and #h.errors==0)
end)

test("Lower only transfers height from a matching foot camera calculation with a sheathed weapon",function()
    local h=boot();vanilla_curves(h);h.cfg.camera_distance_lower_curve=true;h.api.tick()
    h.input._CameraMode=1
    local native=h.convert(1,35)
    h.source._CameraOfs_PlayerAction={x=native.x,y=native.y,z=native.z+1}
    assert(h.run_wire().y==130 and h.run_distance().y==native.y)
    h.source._CameraOfs_PlayerAction=native
    h.weapon=true
    assert(h.run_wire().y==130 and h.run_distance().y==native.y)
    h.weapon=false;h.cfg.camera_distance_lower_curve=false
    assert(h.run_wire().y==130 and h.run_distance().y==native.y)
end)

test("NoReflect does not read the game when Lower and distance multipliers are off",function()
    local h=boot()
    h.cfg.custom_fov=false
    h.cfg.custom_camera_distance=false
    h.cfg.camera_distance_lower_curve=false
    assert(h.curve_hook)
    local reads,conversions=h.reads,h.conversions
    h.convert(0)
    assert(h.reads==reads and h.conversions==conversions and #h.writes==0 and #h.errors==0,
        "inactive NoReflect must return before resolving the camera")
end)

print(count.." field of view tests passed (simulated host; gameplay framing needs in-game validation).")
