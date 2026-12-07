-- Mock engine bindings -----------------------------------------------------
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/character_fade.lua"))()
local settings=require("RiseRehydrated/settings")
local count=0
local function test(name,fn) fn();count=count+1;print("PASS proximity fade: "..name) end
local function boot(missing)
    local h={cfg=settings.defaults(),status={},errors={},types={},hooks={},stack={},reads=0,writes=0,lookups=0,conversions=0,serial=0,lookup_names={},master_calls=0,read_fields={}}
    require("tests/hook_host")(h)
    local function td(name,parent)
        local t={fields={},methods={},name=name,parent=parent};h.types[name]=t
        function t:get_field(key) h.lookups=h.lookups+1;return self.fields[key] end
        function t:get_method(key) h.lookups=h.lookups+1;return self.methods[key] end
        function t:get_parent_type() h.lookups=h.lookups+1;return self.parent end
        function t:is_a(other) return self==other or self.parent and self.parent:is_a(other) or false end
        return t
    end
    local function field(t,key,static,value)
        t.fields[key]={is_static=function() return static==true end,get_data=function(_,obj)
            h.reads=h.reads+1;h.read_fields[key]=(h.read_fields[key] or 0)+1
            if h.fail_read==key then error("field read failed") end
            if static then assert(obj==nil);return value end
            return obj[key]
        end}
    end
    local function obj(t,values)
        values=values or {};h.serial=h.serial+1;values.address=h.serial;values.type=t
        function values:get_type_definition() h.reads=h.reads+1;return self.type end
        function values:get_address() return self.address end
        function values:set_field(key,value)
            h.writes=h.writes+1
            if type(value)=="number" and (key=="_Near" or key=="_CameraDissolve" or key=="Dissolve") then assert(math.type(value)=="float") end
            local failing=h.fail_write and h.fail_write.key==key and h.fail_write.value==value and h.fail_write.remaining>0
            if failing then h.fail_write.remaining=h.fail_write.remaining-1;if not h.fail_write.after then error("write failed before mutation") end end
            self[key]=value
            if failing then error("write failed after mutation") end
        end
        return values
    end
    local function method(t,key,fn,static)
        local m={call=function(_,object,...) h.reads=h.reads+1;return fn(object,...) end,is_static=function() return static==true end}
        t.methods[key]=m;return m
    end
    local function enum(name,values)
        local t=td(name)
        for key,value in pairs(values) do field(t,key,true,value) end
    end
    local player=td("snow.player.PlayerBase")
    method(player,"isMasterPlayer()",function(o) h.master_calls=h.master_calls+1;return o.master end)
        field(player,"_RefPlayerMaterialCtrl")
    local ctrl=td("snow.player.PlayerMaterialCtrl")
    for _,key in ipairs({"_CameraDissolve","<DissolveControlType>k__BackingField","_RefPlayerBase"}) do field(ctrl,key) end
    h.hunter_method=method(ctrl,"update()",function() end)
    enum("snow.player.DissolveControlType",{PositionRelatedCamera=0,Event=1})
    function h.hunter(master,follower,derived)
        local actor=obj(derived and td("DerivedPlayer"..h.serial,player) or player,{master=master,follower=follower})
        local material=obj(ctrl,{_CameraDissolve=0.0,["<DissolveControlType>k__BackingField"]=0,_RefPlayerBase=actor})
        actor._RefPlayerMaterialCtrl=material
        return actor,material
    end
    h.actor,h.material=h.hunter(true,false)
    local players=td("snow.player.PlayerManager");players.parent=td("PlayerSingleton")
    field(players.parent,"_Instance",true,obj(players,{}))
    method(players,"getPlayer(snow.player.PlayerIndex)",function(_,id) assert(id==0);return h.actor end)
    local buddy=td("snow.otomo.OtomoBase")
    for _,key in ipairs({"_RideState","<OtQuestParam>k__BackingField"}) do field(buddy,key) end
    local data=td("snow.otomo.OtomoQuestParam");field(data,"<MasterPlayerID>k__BackingField")
    local buddy_ctrl=td("snow.otomo.OtomoMaterialCtrl")
    for _,key in ipairs({"<DissolveNowMode>k__BackingField","<Variation>k__BackingField","_DissolveType","Dissolve","<OwnerOtomo>k__BackingField"}) do field(buddy_ctrl,key) end
    h.buddy_method=method(buddy_ctrl,"updateDissolve()",function() end)
    enum("snow.otomo.OtomoMaterialCtrl.DissolveMode",{Camera=0,Action=1})
    enum("snow.otomo.OtomoMaterialCtrl.DissolveType",{Appear=0,Disappear=1})
    enum("snow.otomo.OtomoDef.OtVariation",{OtAirou=0,OtDog=1})
    enum("snow.otomo.OtomoDef.DogRideState",{Ridding=4})
    function h.buddy(variation)
        local actor=obj(td("DerivedBuddy"..h.serial,buddy),{_RideState=0,["<OtQuestParam>k__BackingField"]=obj(data,{["<MasterPlayerID>k__BackingField"]=0})})
        return obj(buddy_ctrl,{["<DissolveNowMode>k__BackingField"]=0,["<Variation>k__BackingField"]=variation,
            _DissolveType=1,Dissolve=0.0,["<OwnerOtomo>k__BackingField"]=actor})
    end
    local npc=td("snow.npc.NpcDissolve")
    for _,key in ipairs({"_Near","<EnableUpdate>k__BackingField","<Linked>k__BackingField"}) do field(npc,key) end
    h.npc_method=method(npc,"update()",function() end)
    function h.npc()
        return obj(npc,{_Near=1.25,_Far=30.0,["<EnableUpdate>k__BackingField"]=true,["<Linked>k__BackingField"]=false})
    end
    h.object=obj
    if missing and h.types[missing] then h.types[missing]=nil
    elseif missing then
        local name,field_name=missing:match("^(.-)|(.+)$")
        if name then h.types[name].fields[field_name]=nil;h.types[name].methods[field_name]=nil end
    end
    sdk={find_type_definition=function(name) h.lookups=h.lookups+1;h.lookup_names[name]=true;return h.types[name] end,
        to_managed_object=function(o) h.conversions=h.conversions+1;return o end,
        hook=function(m,pre,post) h.queue_hook(m,pre,post) end}
    thread={get_hook_storage=function() h.storage_reads=(h.storage_reads or 0)+1;return h.stack[#h.stack] end}
    if missing=="thread" then thread=nil end
    h.api=factory(h.cfg,h.status,function(key,err) h.errors[#h.errors+1]=key..": "..tostring(err) end)
    function h.run(m,o,original)
        if #h.stack==0 then h.sync(m) end
        local hook=h.hooks[m];h.stack[#h.stack+1]={}
        if hook then assert(hook.pre({[2]=o})==nil,"original update must run") end
        original(o)
        if hook then assert(hook.post(123)==123) end
        table.remove(h.stack)
    end
    function h.clear_work() h.reads,h.writes,h.lookups,h.conversions,h.master_calls=0,0,0,0,0;h.read_fields={} end
    return h
end

-- Visibility and state boundaries ------------------------------------------
test("character fade defaults and preset choices roundtrip independently",function()
    local c=settings.defaults();assert(not c.hunter_fade_self_only);c.hunter_fade_self_only=true
    for _,control in ipairs(settings.proximity_controls) do assert(c[control.key]==false);c[control.key]=true end
    local slots=settings.sanitize_slots({{name="Visibility",settings=c}})
    for _,control in ipairs(settings.proximity_controls) do assert(slots[1].settings[control.key]) end
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do
        local preset=settings.builtin(name,c)
        assert(not preset.hunter_fade_self_only)
        for _,control in ipairs(settings.proximity_controls) do
            assert(preset[control.key]==(name~="Vanilla" and control.key=="disable_hunter_fade"))
        end
    end
    assert(slots[1].settings.hunter_fade_self_only)
    for _,name in ipairs({"SD Shadows","HD Shadows"}) do
        local preset=settings.shadow_preset(c,name)
        for _,control in ipairs(settings.proximity_controls) do assert(preset[control.key]) end
    end
end)
test("inactive hooks and retry ticks do no SDK work",function()
    local h=boot();local buddy=h.buddy(0);local npc=h.npc();h.clear_work()
    h.run(h.hunter_method,h.material,function() end);h.run(h.buddy_method,buddy,function() end);h.run(h.npc_method,npc,function() end);h.api.tick()
    assert(h.reads==0 and h.writes==0 and h.lookups==0 and h.conversions==0)
end)
test("master off bypasses every enabled family",function()
    local h=boot();for _,c in ipairs(settings.proximity_controls) do h.cfg[c.key]=true end;h.cfg.enabled=false
    local buddy=h.buddy(1);local npc=h.npc();h.clear_work()
    h.run(h.hunter_method,h.material,function() end);h.run(h.buddy_method,buddy,function() end);h.run(h.npc_method,npc,function() end);h.api.tick()
    assert(h.reads==0 and h.writes==0 and h.conversions==0)
end)
test("Hunter applies to all players without owner classification unless self-only is checked",function()
    for _,limited in ipairs({false,true}) do
        local h=boot();assert(h.api.hunter and h.api.hunter_self)
        h.cfg.disable_hunter_fade=true;h.cfg.hunter_fade_self_only=limited;h.clear_work()
        for _,entry in ipairs({{true,false},{false,false},{false,true}}) do
            local _,ctrl=h.hunter(entry[1],entry[2],true)
            h.run(h.hunter_method,ctrl,function(o)
                assert(o._CameraDissolve==((not limited or entry[1]) and 1 or 0))
            end)
            assert(ctrl._CameraDissolve==0)
        end
        assert(h.master_calls==(limited and 3 or 0))
        assert((h.read_fields._RefPlayerBase or 0)==(limited and 3 or 0))
    end
end)

test("hunter input restores but the original material result remains visible",function()
    local h=boot();h.cfg.disable_hunter_fade=true
    h.run(h.hunter_method,h.material,function(o) o.rendered=o._CameraDissolve end)
    assert(h.material.rendered==1 and h.material._CameraDissolve==0)
    h.cfg.disable_hunter_fade=false
    h.run(h.hunter_method,h.material,function(o) o.rendered=o._CameraDissolve end)
    assert(h.material.rendered==0)
end)
test("event-controlled hunters and invalid classification are preserved",function()
    local h=boot();h.cfg.disable_hunter_fade=true;h.cfg.hunter_fade_self_only=true;h.material['<DissolveControlType>k__BackingField']=1
    h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==0) end)
    h.material['<DissolveControlType>k__BackingField']=0;h.actor.master=nil
    h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==0) end)
    assert(h.writes==0)
end)
test("proximity overrides need no camera-type or cutscene-playback queries",function()
    local h=boot();h.cfg.disable_hunter_fade=true;h.cfg.disable_buddy_fade=true;h.cfg.disable_npc_fade=true
    local buddy=h.buddy(0);local npc=h.npc()
    h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==1) end)
    h.run(h.buddy_method,buddy,function() end)
    h.run(h.npc_method,npc,function(o) assert(o._Near==0) end)
    assert(buddy.Dissolve==1 and h.material._CameraDissolve==0 and npc._Near==1.25)
    assert(not h.lookup_names['snow.CameraManager'] and not h.lookup_names['snow.eventcut.EventManager'])
end)

test("wrong incoming types and null objects never mutate",function()
    local h=boot();for _,c in ipairs(settings.proximity_controls) do h.cfg[c.key]=true end
    local other=h.object(h.types['snow.player.PlayerBase'],{})
    for _,m in ipairs({h.hunter_method,h.buddy_method,h.npc_method}) do
        h.run(m,other,function() end);h.run(m,nil,function() end)
    end
    assert(h.writes==0)
end)
test("Buddy controls Palico and Palamute without enabling hunters or NPCs",function()
    for _,enabled in ipairs({false,true}) do
        local h=boot();assert(h.api.buddy);h.cfg.disable_buddy_fade=enabled
        for _,kind in ipairs({0,1}) do
            local o=h.buddy(kind);h.run(h.buddy_method,o,function() end)
            assert(o.Dissolve==(enabled and 1 or 0))
            assert(o._DissolveType==(enabled and 0 or 1))
        end
        assert(not h.cfg.disable_hunter_fade)
    end
end)

test("buddy action hiding and unknown variations are preserved",function()
    local h=boot();h.cfg.disable_buddy_fade=true
    for _,entry in ipairs({{kind=0,mode=1},{kind=1,mode=1},{kind=99,mode=0}}) do
        local o=h.buddy(entry.kind);o['<DissolveNowMode>k__BackingField']=entry.mode
        h.run(h.buddy_method,o,function() end);assert(o.Dissolve==0 and o._DissolveType==1)
    end
end)
test("mounted dogs ignore only camera hiding from the owner",function()
    for _,owner_mode in ipairs({0,1}) do
        local h=boot();h.cfg.disable_buddy_fade=true
        local o=h.buddy(1);o['<OwnerOtomo>k__BackingField']._RideState=4
        h.material['<DissolveControlType>k__BackingField']=owner_mode
        h.material._Dissolve=0.0
        h.run(h.buddy_method,o,function(x) x.Dissolve=h.material._Dissolve end)
        assert(o.Dissolve==(owner_mode==0 and 1 or 0))
        assert(h.material._Dissolve==0 and not h.cfg.disable_hunter_fade)
    end
end)
test("missing mounted owner is left unchanged",function()
    local h=boot();h.cfg.disable_buddy_fade=true
    local o=h.buddy(1);o['<OwnerOtomo>k__BackingField']._RideState=4;h.actor=nil
    h.run(h.buddy_method,o,function() end);assert(o.Dissolve==0 and #h.errors==0)
end)
test("buddy output resumes native camera behavior when unchecked",function()
    local h=boot();h.cfg.disable_buddy_fade=true;local o=h.buddy(0)
    h.run(h.buddy_method,o,function(x) x._DissolveType=1;x.Dissolve=0.0 end);assert(o.Dissolve==1)
    h.cfg.disable_buddy_fade=false
    h.run(h.buddy_method,o,function(x) x._DissolveType=1;x.Dissolve=0.0 end);assert(o.Dissolve==0)
end)
test("disabling a buddy category during the original prevents post writes",function()
    local h=boot();h.cfg.disable_buddy_fade=true;local o=h.buddy(0)
    h.run(h.buddy_method,o,function() h.cfg.disable_buddy_fade=false end)
    assert(o.Dissolve==0)
end)
test("NPC near fading is removed while far culling and requests still run",function()
    local h=boot();assert(h.api.npc);h.cfg.disable_npc_fade=true
    for _,sample in ipairs({{distance=.25,expected=1},{distance=50,expected=0},{distance=.25,event=true,expected=0}}) do
        local o=h.npc()
        h.run(h.npc_method,o,function(x)
            assert(x._Near==0 and x._Far==30)
            x.alpha=(sample.event or sample.distance<x._Near or sample.distance>x._Far) and 0 or 1
        end)
        assert(o.alpha==sample.expected and o._Near==1.25 and o._Far==30)
    end
end)
test("linked or disabled NPC calculations are not overridden",function()
    for _,key in ipairs({'<EnableUpdate>k__BackingField','<Linked>k__BackingField'}) do
        local h=boot();h.cfg.disable_npc_fade=true;local o=h.npc();o[key]=key=='<Linked>k__BackingField'
        h.run(h.npc_method,o,function(x) assert(x._Near==1.25) end);assert(h.writes==0)
    end
end)
test("NPC authored threshold changes made by the original are kept",function()
    local h=boot();h.cfg.disable_npc_fade=true;local o=h.npc()
    h.run(h.npc_method,o,function(x) x._Near=2.0 end);assert(o._Near==2)
end)
test("nested source calls restore in order and retain newer game inputs",function()
    local h=boot();h.cfg.disable_hunter_fade=true
    h.run(h.hunter_method,h.material,function(o)
        o._CameraDissolve=.5
        h.run(h.hunter_method,o,function(x) assert(x._CameraDissolve==1) end)
        assert(o._CameraDissolve==.5)
    end)
    assert(h.material._CameraDissolve==.5)
end)
test("nested source calls with the same input do not lose the outer restoration",function()
    local h=boot();h.cfg.disable_hunter_fade=true
    h.run(h.hunter_method,h.material,function(o) h.run(h.hunter_method,o,function(x) assert(x._CameraDissolve==1) end) end)
    assert(h.material._CameraDissolve==0)
end)
test("failed input writes before or after mutation restore before original",function()
    for _,after in ipairs({false,true}) do
        local h=boot();h.cfg.disable_npc_fade=true;local o=h.npc()
        h.fail_write={key='_Near',value=0.0,remaining=1,after=after}
        h.run(h.npc_method,o,function(x) assert(x._Near==1.25) end)
        assert(o._Near==1.25 and #h.errors==1)
    end
end)
test("failed restorations retry with the whole mod disabled",function()
    for _,after in ipairs({false,true}) do
        local h=boot();h.cfg.disable_hunter_fade=true
        h.fail_write={key='_CameraDissolve',value=0.0,remaining=1,after=after}
        h.run(h.hunter_method,h.material,function() end)
        assert(#h.errors==1)
        h.cfg.enabled=false;h.api.tick();assert(h.material._CameraDissolve==0)
        h.clear_work();h.api.tick();assert(h.reads==0 and h.writes==0)
    end
end)
test("pending restoration blocks a new override of that input",function()
    local h=boot();h.cfg.disable_npc_fade=true;local o=h.npc()
    h.fail_write={key='_Near',value=1.25,remaining=100,after=false}
    h.run(h.npc_method,o,function() end);local writes=h.writes
    h.run(h.npc_method,o,function() end);assert(h.writes==writes+1)
    h.fail_write=nil;h.cfg.disable_npc_fade=false;h.api.tick();assert(o._Near==1.25)
end)
test("a newer game value wins over a pending restoration",function()
    local h=boot();h.cfg.disable_npc_fade=true;local o=h.npc()
    h.fail_write={key='_Near',value=1.25,remaining=1,after=false};h.run(h.npc_method,o,function() end)
    o._Near=4.0;h.api.tick();assert(o._Near==4)
end)
test("reset restores an active source invocation and stops further overrides",function()
    local h=boot();h.cfg.disable_hunter_fade=true
    h.run(h.hunter_method,h.material,function() h.api.reset() end)
    assert(h.material._CameraDissolve==0)
    h.clear_work();h.run(h.hunter_method,h.material,function() end);assert(h.reads==0 and h.writes==0)
end)
test("invalid numeric inputs report an error without writing",function()
    local h=boot();h.cfg.disable_npc_fade=true;local o=h.npc();o._Near=0/0
    h.run(h.npc_method,o,function() end);assert(h.writes==0 and #h.errors==1)
end)
test("metadata is cached and scene objects are resolved afresh",function()
    local h=boot();h.cfg.disable_hunter_fade=true;h.clear_work()
    h.run(h.hunter_method,h.material,function() end)
    local _,new=h.hunter(true,false);h.run(h.hunter_method,new,function(x) assert(x._CameraDissolve==1) end)
    assert(h.lookups==0 and new._CameraDissolve==0)
end)
test("missing APIs disable only their family",function()
    local h=boot('snow.npc.NpcDissolve');assert(h.api.hunter and h.api.buddy and not h.api.npc)
    h=boot('snow.player.PlayerMaterialCtrl|_CameraDissolve');assert(not h.api.hunter and h.api.buddy and h.api.npc)
    for _,name in ipairs({'thread'}) do
        h=boot(name);assert(not h.api.hunter and not h.api.buddy and not h.api.npc)
    end
end)
test("your hunter alone leaves companion and NPC hooks inactive",function()
    local h=boot();h.cfg.disable_hunter_fade=true;local b=h.buddy(0);local n=h.npc();h.clear_work()
    h.run(h.buddy_method,b,function() end);h.run(h.npc_method,n,function() end)
    assert(h.reads==0 and h.writes==0 and h.conversions==0)
end)
test("each family stays dormant while another family is enabled",function()
    for _,selected in ipairs({"hunter","buddy","npc"}) do
        local h=boot();h.cfg["disable_"..selected.."_fade"]=true;h.cfg.hunter_fade_self_only=true
        local buddy=h.buddy(0);local npc=h.npc()
        for _,entry in ipairs({{"hunter",h.hunter_method,h.material},{"buddy",h.buddy_method,buddy},{"npc",h.npc_method,npc}}) do
            if entry[1]~=selected then
                h.clear_work();h.run(entry[2],entry[3],function() end)
                assert(h.reads==0 and h.writes==0 and h.conversions==0 and h.master_calls==0)
            end
        end
    end
end)

test("self-only stays saved but does no work with Hunter off",function()
    local h=boot();h.cfg.hunter_fade_self_only=true;h.clear_work()
    local saved=settings.sanitize_slots({{name="Inactive limit",settings=h.cfg}})[1].settings
    assert(saved.hunter_fade_self_only and not saved.disable_hunter_fade)
    h.cfg.hunter_fade_self_only=false;settings.apply(h.cfg,saved)
    h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==0) end)
    assert(h.cfg.hunter_fade_self_only and h.master_calls==0 and h.reads==0 and h.conversions==0)
    h.cfg.disable_hunter_fade=true;h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==1) end)
    assert(h.master_calls==1)
end)

test("all-hunter mode does not read the owner and preserves event-controlled hiding",function()
    local h=boot();h.cfg.disable_hunter_fade=true;h.fail_read="_RefPlayerBase";h.material._RefPlayerBase=nil
    h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==1) end)
    assert(h.master_calls==0 and not h.read_fields._RefPlayerBase)
    h.material["<DissolveControlType>k__BackingField"]=1
    h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==0) end)
    assert(#h.errors==0)
end)

test("missing self-filter metadata leaves all-hunter mode available and limited mode fails closed",function()
    for _,missing in ipairs({"snow.player.PlayerBase|isMasterPlayer()","snow.player.PlayerMaterialCtrl|_RefPlayerBase"}) do
        local h=boot(missing);assert(h.api.hunter and not h.api.hunter_self)
        h.cfg.disable_hunter_fade=true;h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==1) end)
        h.cfg.hunter_fade_self_only=true
        h.run(h.hunter_method,h.material,function(o) assert(o._CameraDissolve==0) end)
    end
end)


test("fresh disabled families register no callbacks",function()
    local h=boot();h.auto_step=false;h.api.tick()
    assert(h.api.hunter and h.api.buddy and h.api.npc and h.registrations==0)
    assert(next(h.hooks)==nil and h.frame_callbacks()==0)
end)

test("Buddy first activation stays queued until an installed native callback runs",function()
    local h=boot();h.auto_step=false;local buddy=h.buddy(0)
    h.cfg.disable_buddy_fade=true;h.clear_work();h.api.tick()
    local state=h.status.proximity_fade.installation.buddy
    assert(state.state=="queued" and h.registrations==1 and h.lookups==0 and not h.hooks[h.buddy_method])
    h.run(h.buddy_method,buddy,function()end);assert(not h.status.proximity_fade.buddy_overrides or h.status.proximity_fade.buddy_overrides==0)
    h.frame();h.run(h.buddy_method,buddy,function()end)
    assert(state.state=="active" and h.status.proximity_fade.buddy_overrides==1)
    assert(not h.hooks[h.hunter_method] and not h.hooks[h.npc_method])
end)

test("NPC first activation preserves the near threshold after its native update",function()
    local h=boot();h.auto_step=false;local npc=h.npc();local before=npc._Near
    h.cfg.disable_npc_fade=true;h.api.tick();assert(h.status.proximity_fade.installation.npc.state=="queued")
    h.frame();h.run(h.npc_method,npc,function(o)assert(o._Near==0)end)
    assert(npc._Near==before and h.status.proximity_fade.installation.npc.state=="active")
end)

test("Hunter self-only does not activate its parent until Hunter is selected",function()
    local h=boot();h.auto_step=false;h.cfg.hunter_fade_self_only=true;h.api.tick()
    assert(h.registrations==0)
    h.cfg.disable_hunter_fade=true;h.api.tick();h.frame()
    h.run(h.hunter_method,h.material,function(o)assert(o._CameraDissolve==1)end)
    assert(h.master_calls==1 and h.registrations==1 and h.material._CameraDissolve==0)
end)

test("turning a queued option off prevents its first native override",function()
    local h=boot();h.auto_step=false;h.cfg.disable_npc_fade=true;h.api.tick()
    h.cfg.disable_npc_fade=false;h.frame();local npc=h.npc();local before=npc._Near;h.clear_work()
    h.run(h.npc_method,npc,function(o)assert(o._Near==before)end)
    assert(h.writes==0 and h.conversions==0 and h.status.proximity_fade.installation.npc.state=="active")
end)

test("repeated toggles do not register the same family again",function()
    local h=boot();h.cfg.disable_npc_fade=true;h.run(h.npc_method,h.npc(),function()end)
    for _=1,5 do h.cfg.disable_npc_fade=false;h.api.tick();h.cfg.disable_npc_fade=true;h.api.tick() end
    assert(h.registrations==1 and h.frame_callbacks()==0)
end)

test("installation failures do not patch fields or disable healthy families",function()
    for _,scheduling in ipairs({false,true}) do
        local h=boot();h.auto_step=false;h.cfg.disable_npc_fade=true
        if scheduling then h.fail_schedule=true else h.fail_hook=h.npc_method end
        h.api.tick();h.frame();local npc=h.npc();local before=npc._Near
        h.run(h.npc_method,npc,function(o)assert(o._Near==before)end)
        assert(not h.api.npc and h.api.hunter and h.api.buddy and #h.errors==1 and h.writes==0)
        assert(h.status.proximity_fade.installation.npc.state=="failed")
    end
end)

test("reset before a queued Hunter activation prevents late writes",function()
    local h=boot();h.auto_step=false;h.cfg.disable_hunter_fade=true;h.api.tick();h.api.reset();h.frame()
    h.run(h.hunter_method,h.material,function(o)assert(o._CameraDissolve==0)end)
    assert(h.writes==0 and h.conversions==0)
end)

test("installed inactive families skip both storage lookups",function()
    local h=boot();local buddy=h.buddy(0);local npc=h.npc()
    for _,v in ipairs({{"hunter",h.hunter_method,h.material},{"buddy",h.buddy_method,buddy},{"npc",h.npc_method,npc}}) do
        h.cfg["disable_"..v[1].."_fade"]=true;h.run(v[2],v[3],function() end)
        h.cfg["disable_"..v[1].."_fade"]=false
    end
    h.storage_reads=0
    h.run(h.hunter_method,h.material,function() end);h.run(h.buddy_method,buddy,function() end);h.run(h.npc_method,npc,function() end)
    assert(h.storage_reads==0)
end)
test("open source invocations still restore after disable or reset",function()
    for _,family in ipairs({"hunter","npc"}) do for _,reset in ipairs({false,true}) do
        local h=boot();h.cfg["disable_"..family.."_fade"]=true
        local m,o,key=family=="hunter" and h.hunter_method or h.npc_method,family=="hunter" and h.material or h.npc(),family=="hunter" and "_CameraDissolve" or "_Near"
        local before=o[key]
        h.run(m,o,function() if reset then h.api.reset() else h.cfg.enabled=false end end)
        assert(o[key]==before)
        h.storage_reads=0;h.run(m,o,function() end);assert(h.storage_reads==0)
    end end
end)
test("skipped nested invocations cannot consume their parent's open entry",function()
    local h=boot();h.cfg.disable_hunter_fade=true
    h.run(h.hunter_method,h.material,function(o)
        h.run(h.hunter_method,o,function(x) assert(x._CameraDissolve==1) end)
        assert(o._CameraDissolve==1)
    end)
    assert(h.material._CameraDissolve==0)
    h.cfg.disable_hunter_fade=false;h.storage_reads=0;h.run(h.hunter_method,h.material,function() end);assert(h.storage_reads==0)
end)
test("failed nested pre writes close only their own storage entry",function()
    local h=boot();h.cfg.disable_hunter_fade=true;local _,inner=h.hunter(false,false)
    h.run(h.hunter_method,h.material,function(o)
        h.fail_write={key="_CameraDissolve",value=1,remaining=1,after=true}
        h.run(h.hunter_method,inner,function(x) assert(x._CameraDissolve==0) end)
        assert(o._CameraDissolve==1)
    end)
    assert(#h.errors==1 and h.material._CameraDissolve==0 and inner._CameraDissolve==0)
    h.cfg.disable_hunter_fade=false;h.storage_reads=0;h.run(h.hunter_method,inner,function() end);assert(h.storage_reads==0)
end)
test("pending closed restoration does not require invocation storage",function()
    local h=boot();h.cfg.disable_npc_fade=true;local o=h.npc()
    h.fail_write={key="_Near",value=1.25,remaining=100}
    h.run(h.npc_method,o,function() end);assert(o._Near==0)
    h.cfg.disable_npc_fade=false;h.storage_reads=0;h.run(h.npc_method,o,function() end)
    assert(h.storage_reads==0 and o._Near==0)
    h.fail_write=nil;h.api.tick();assert(o._Near==1.25)
end)

test("invalid Buddy dissolve reports the error without writing",function()
    for _,value in ipairs({-0.1,1.1,math.huge,0/0}) do
        local h=boot();h.cfg.disable_buddy_fade=true;local o=h.buddy(0);o.Dissolve=value
        h.run(h.buddy_method,o,function() end)
        assert(h.writes==0 and o._DissolveType==1)
        assert(#h.errors==1 and h.status.proximity_fade.buddy_error:find("Invalid buddy fade value",1,true))
    end
end)


test("exact NPC controller types bypass the native inheritance query",function()
    local h=boot();h.cfg.disable_npc_fade=true
    h.types["snow.npc.NpcDissolve"].is_a=function()error("Exact controller should bypass is_a")end
    local npc=h.npc();h.run(h.npc_method,npc,function(o)assert(o._Near==0)end)
    assert(npc._Near==1.25 and #h.errors==0)
end)

test("the exact-type shortcut retains derived and incompatible controller checks",function()
    local h=boot();h.cfg.disable_npc_fade=true;local base=h.types["snow.npc.NpcDissolve"];local calls=0
    local npc=h.npc();npc.type={is_a=function(_,expected)calls=calls+1;return expected==base end}
    h.run(h.npc_method,npc,function(o)assert(o._Near==0)end);assert(npc._Near==1.25 and calls==1)
    npc.type={is_a=function()calls=calls+1;return false end}
    h.run(h.npc_method,npc,function(o)assert(o._Near==1.25)end);assert(calls==2 and #h.errors==0)
end)

-- Inspect ownership without adding runtime counters to the mod.
local function source_state(h,method)
    local found,seen={},{}
    local function walk(fn)
        if type(fn)~="function"or seen[fn]then return end;seen[fn]=true
        for i=1,100 do
            local name,value=debug.getupvalue(fn,i);if not name then break end
            if name=="free"or name=="tops"or name=="pending"then found[name]=value
            elseif type(value)=="function"then walk(value)end
        end
    end
    walk(h.hooks[method].pre);walk(h.hooks[method].post)
    assert(found.free and found.tops and found.pending)
    return found
end

test("completed root entries reuse a clean snapshot with the new original value",function()
    local h=boot();h.cfg.disable_npc_fade=true;local npc=h.npc();local first
    h.run(h.npc_method,npc,function()first=h.stack[#h.stack].rise_rehydrated_proximity_npc end)
    local state=source_state(h,h.npc_method);assert(#state.free==1 and state.free[1]==first and first.object==nil)
    npc._Near=2.5
    h.run(h.npc_method,npc,function()
        local entry=h.stack[#h.stack].rise_rehydrated_proximity_npc
        assert(entry==first and entry.closed==nil and entry.previous==nil and entry.before==2.5)
    end)
    assert(npc._Near==2.5 and #state.free==1)
end)

test("nested same-address invocations keep distinct entries and the parent open",function()
    local h=boot();h.cfg.disable_npc_fade=true;local npc=h.npc()
    h.run(h.npc_method,npc,function()end);local state=source_state(h,h.npc_method)
    h.run(h.npc_method,npc,function(o)
        local outer=h.stack[#h.stack].rise_rehydrated_proximity_npc;o._Near=.5
        h.run(h.npc_method,o,function()
            local inner=h.stack[#h.stack].rise_rehydrated_proximity_npc
            assert(inner~=outer and inner.previous==outer)
        end)
        assert(o._Near==.5 and not outer.closed and state.tops[o.address]==outer and #state.free==0)
        o._Near=0.0
    end)
    assert(npc._Near==1.25 and #state.free==1 and next(state.tops)==nil)
end)

test("failed pre writes never recycle their rollback entry",function()
    for _,after in ipairs({false,true})do
        local h=boot();h.cfg.disable_npc_fade=true;local npc=h.npc()
        h.run(h.npc_method,npc,function()end);local state=source_state(h,h.npc_method)
        h.fail_write={key="_Near",value=0.0,remaining=1,after=after}
        h.run(h.npc_method,npc,function(o)assert(o._Near==1.25)end)
        assert(#state.free==0 and next(state.tops)==nil and #h.errors==1)
    end
end)

test("failed post restorations remain pending and restore after disabling the option",function()
    for _,after in ipairs({false,true})do
        local h=boot();h.cfg.disable_npc_fade=true;local npc=h.npc()
        h.run(h.npc_method,npc,function()end);local state=source_state(h,h.npc_method)
        h.fail_write={key="_Near",value=1.25,remaining=1,after=after}
        h.run(h.npc_method,npc,function()end)
        assert(#state.free==0 and state.tops[npc.address]and state.pending[npc.address])
        h.cfg.disable_npc_fade=false;h.fail_write=nil;h.api.tick()
        assert(npc._Near==1.25 and #state.free==0 and next(state.tops)==nil and next(state.pending)==nil)
        h.clear_work();h.api.reset();h.api.tick();assert(h.reads==0 and h.writes==0)
    end
end)

test("free entries are always detached from the live restoration chain",function()
    local h=boot();h.cfg.disable_npc_fade=true;local npc=h.npc()
    h.run(h.npc_method,npc,function()end);local state=source_state(h,h.npc_method)
    local function invariant()
        for _,free in ipairs(state.free)do
            for _,head in pairs(state.tops)do
                local limit=32
                while head do assert(head~=free,"An entry is both free and linked");head=head.previous;limit=limit-1;assert(limit>0)end
            end
        end
    end
    debug.sethook(invariant,"l")
    local ok,err=pcall(h.run,h.npc_method,npc,function()end)
    debug.sethook();assert(ok,err);invariant()
end)

test("the free list retains at most eight completed entries without object references",function()
    local h=boot();h.cfg.disable_npc_fade=true;local npc=h.npc()
    h.run(h.npc_method,npc,function()end);local state=source_state(h,h.npc_method);local objects={}
    for i=1,9 do
        objects[i]=h.npc();h.stack[#h.stack+1]={};h.hooks[h.npc_method].pre({[2]=objects[i]})
    end
    for i=9,1,-1 do h.hooks[h.npc_method].post(123);table.remove(h.stack);assert(objects[i]._Near==1.25)end
    assert(#state.free==8 and next(state.tops)==nil and next(state.pending)==nil)
    for _,entry in ipairs(state.free)do assert(entry.object==nil and entry.previous==nil)end
end)
test("a reused nested entry links its current parent and refreshes its address",function()
    local h=boot();h.cfg.disable_npc_fade=true;local a,b=h.npc(),h.npc()
    h.run(h.npc_method,a,function()end)
    for _,object in ipairs({a,b})do h.stack[#h.stack+1]={};h.hooks[h.npc_method].pre({[2]=object})end
    for i=1,2 do h.hooks[h.npc_method].post(123);table.remove(h.stack)end
    local state=source_state(h,h.npc_method);assert(#state.free==2)
    h.run(h.npc_method,a,function(o)
        local outer=h.stack[#h.stack].rise_rehydrated_proximity_npc;o._Near=.5
        h.run(h.npc_method,o,function()
            local inner=h.stack[#h.stack].rise_rehydrated_proximity_npc
            assert(inner~=outer and inner.previous==outer and inner.before==.5 and inner.address==o.address)
        end)
        assert(state.tops[o.address]==outer and o._Near==.5 and #state.free==0)
        o._Near=0.0
    end)
    assert(a._Near==1.25 and #state.free==1)
end)

print(count.." proximity fade tests passed (mock host; visual behavior needs in-game validation).")
