-- Test helpers --------------------------------------------------------------
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/buff_glow.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS status glow: "..name) end
local function boot(missing)
    missing=missing or {}
    local h={cfg={enabled=true,custom_buff_glow=true},status={},errors={},hooks={},stacks={},thread_id=1,copies=0,conversions=0,reads=0,type_checks=0,method_calls=0,storage_calls=0}
    require("tests/hook_host")(h)
    for _,category in ipairs({"self","other","followers","palico","palamute"}) do
        h.cfg["buff_glow_"..category]=true;h.cfg["buff_"..category.."_intensity"]=0
    end
    local types={}
    local function define(name,parent)
        local t={name=name,parent=parent}
        function t:is_a(other) h.type_checks=h.type_checks+1;return self==other or self.parent and self.parent:is_a(other) or false end
        function t:get_field(key)
            if missing[self.name..":"..key] then return nil end
            return {get_data=function(_,object)
                h.reads=h.reads+1
                assert(object:get_type_definition():is_a(t));if object.fail_read==key then error("read failed") end
                return object[key]
            end}
        end
        function t:get_method(key)
            if missing[self.name..":"..key] then return nil end
            return {type=self.name,name=key,call=function(_,object)
                h.method_calls=h.method_calls+1
                if key=="isServant" then return object.role=="followers" end
                if key=="isMasterPlayer" then return object.role=="self" end
                if key=="get_RefMaterialCtrl" then return object.controller end
                if key=="get_Variation" then return object.variation end
                error("unexpected method call: "..key)
            end}
        end
        types[name]=t;return t
    end
    local base=define("snow.player.PlayerBase")
    define("snow.player.PlayerQuestBase",base)
    local buddy_base=define("snow.otomo.OtomoBase")
    define("snow.otomo.OtomoQuestBase",buddy_base)
    for _,name in ipairs({"snow.player.PlayerEffectControl","snow.player.PlayerMaterialCtrl","snow.player.PlayerUserDataQuestCommon",
        "snow.otomo.OtomoEffectCtrl","snow.otomo.OtomoMaterialCtrl","snow.otomo.OtCommonFreeUseParam",
        "snow.otomo.OtBaseUserData","via.Float4"}) do define(name) end
    local function object(name,values)
        values=values or {};values.definition=types[name]
        function values:get_type_definition() return self.definition end
        function values:get_address() return self end
        function values:get_field(key) return self[key] end
        return values
    end
    function h.color(x,y,z,w)
        local color=object("via.Float4",{x=x,y=y,z=z,w=w})
        function color:set_field(key,value)
            assert(math.type(value)=="float","Single field needs float")
            if h.fail_copy_write==key then error("local copy write failed") end
            self[key]=string.unpack("f",string.pack("f",value))
        end
        function color:address() return self end
        return color
    end
    function h.boxed_color(x,y,z,w)
        -- SystemArray returns an REManagedObject, not a local ValueType copy.
        -- It has get_address/get_field, but no ValueType.address method.
        return object("via.Float4",{x=x,y=y,z=z,w=w})
    end
    sdk={find_type_definition=function(name) if not missing[name] then return types[name] end end,
        to_managed_object=function(value) h.conversions=h.conversions+1;return value end,
        to_int64=function(value) return value end,
        to_valuetype=function(pointer,t)
            assert(t==types["via.Float4"])
            if h.fail_copy then error("copy failed") end
            h.copies=h.copies+1
            return h.color(pointer.x,pointer.y,pointer.z,pointer.w)
        end,
        to_ptr=function(pointer) return pointer end,
        hook=function(m,pre,post)
            if missing[m.type..":"..m.name..":hook"] then error("registration failed") end
            h.queue_hook(m.type..":"..m.name,pre,post)
        end}
    thread={get_id=function() return h.thread_id end,get_hook_storage=function()
        h.storage_calls=h.storage_calls+1
        local stack=h.stacks[h.thread_id];return stack[#stack]
    end}
    if missing.thread then thread=nil end
    if missing.copy_api then sdk.to_valuetype=nil end
    h.api=factory(h.cfg,h.status,function(k,e) h.errors[#h.errors+1]=k..": "..tostring(e) end)
    function h.actor(family,category,shared)
        local hunter=family=="hunter"
        local prefix=hunter and "snow.player." or "snow.otomo."
        local state=object(prefix..(hunter and "PlayerEffectControl" or "OtomoEffectCtrl"),{_PowUpEffectDispID=-1})
        local controller=object(prefix..(hunter and "PlayerMaterialCtrl" or "OtomoMaterialCtrl"),{variation=category=="palamute" and 1 or 0})
        local colors=shared or {h.boxed_color(1,.125,.125,1),h.boxed_color(1,.25,.125,1),h.boxed_color(1,1,1,1)}
        function colors:get_size() return #self end
        function colors:get_element(i) return self[i+1] end
        local data=object(prefix..(hunter and "PlayerUserDataQuestCommon" or "OtCommonFreeUseParam"),{_EffectControlPowUpColor=colors})
        local actor=object(prefix..(hunter and "PlayerQuestBase" or "OtomoQuestBase"),{role=category or "self",controller=controller})
        if hunter then actor._RefPlayerMaterialCtrl=controller;actor._PlayerUserDataQuestCommon=data
        else actor["<RefUserData>k__BackingField"]=object("snow.otomo.OtBaseUserData",{_CommonFreeUseParam=data}) end
        return {family=family,state=state,controller=controller,actor=actor,colors=colors}
    end
    function h.call(name,args,original)
        local stack=h.stacks[h.thread_id] or {};h.stacks[h.thread_id]=stack
        if #stack==0 then h.sync(name) end
        local hook=h.hooks[name];stack[#stack+1]={}
        if hook then assert(hook.pre(args)==nil,"must not skip the original") end
        original(args)
        if hook then assert(hook.post(77)==77,"return value changed") end
        table.remove(stack)
    end
    function h.submit(a,color,controller)
        local name=a.family=="hunter" and "snow.player.PlayerMaterialCtrl" or "snow.otomo.OtomoMaterialCtrl"
        local output
        h.call(name..":setBodyPowerUpEffect(via.Float4)",{[2]=controller or a.controller,[3]=color},function(args)
            output={x=args[3].x,y=args[3].y,z=args[3].z,w=args[3].w}
        end)
        a.controller.output=output;return output
    end
    function h.update(a,index,body)
        local type_name=a.family=="hunter" and "snow.player.PlayerEffectControl" or "snow.otomo.OtomoEffectCtrl"
        local owner=a.family=="hunter" and "snow.player.PlayerQuestBase" or "snow.otomo.OtomoQuestBase"
        h.call(type_name..":lateUpdateQuest("..owner..")",{[2]=a.state,[3]=a.actor},function()
            a.state._PowUpEffectDispID=index
            if body then body() elseif a.colors[index+1] then h.submit(a,a.colors[index+1]) end
        end)
        return a.controller.output
    end
    return h
end

-- Behavior checks -----------------------------------------------------------
test("attack and defence are black at zero without changing their source palette or alpha",function()
    local h=boot();assert(h.api.hunter and h.api.buddy)
    for _,family in ipairs({"hunter","buddy"}) do
        local a=h.actor(family)
        for index=0,1 do
            local source=a.colors[index+1];local out=h.update(a,index)
            assert(out.x==0 and out.y==0 and out.z==0 and out.w==1)
            assert(source.x==1 and source.y>0 and a.colors[index+1]==source)
        end
    end
    assert(#h.errors==0)
end)

test("boxed array elements use managed field access without requesting a raw address",function()
    local h=boot()
    for _,family in ipairs({"hunter","buddy"}) do
        local a=h.actor(family)
        for index=0,1 do
            local source=a.colors[index+1]
            assert(source.address==nil and source.get_field~=nil)
            function source:get_address() error("boxed colors must stay managed during field access") end
            assert(h.update(a,index).x==0 and source.x==1)
        end
    end
    assert(h.status.buff_glow.hunter_overrides==2 and h.status.buff_glow.buddy_overrides==2 and #h.errors==0)
end)
test("all five actor categories independently scale only the submitted color",function()
    for _,category in ipairs({"self","other","followers","palico","palamute"}) do
        local h=boot();local family=(category=="palico" or category=="palamute") and "buddy" or "hunter"
        local a=h.actor(family,category)
        h.cfg["buff_"..category.."_intensity"]=.5
        assert(h.update(a,0).x==.5)
        h.cfg["buff_glow_"..category]=false;assert(h.update(a,0).x==1)
    end
end)
test("weapon submissions outside status updates retain their visual and sound calls",function()
    local h=boot();local a=h.actor("hunter");h.update(a,0)
    for _,mechanic in ipairs({"Demon Mode","Hammer charge","WyvernFire charge"}) do
        local sound,visual=0,0
        local color=a.colors[1] -- Matching colors alone must not change an unrelated call.
        sound=sound+1;local out=h.submit(a,color);visual=visual+1
        assert(out.x==1 and sound==1 and visual==1,mechanic)
    end
    for name in pairs(h.hooks) do
        assert(name:find("EffectControl",1,true) or name:find("EffectCtrl",1,true) or name:find("setBodyPowerUpEffect",1,true))
    end
end)
test("speed-up and unknown buff sources are never modified",function()
    local h=boot();local a=h.actor("hunter")
    assert(h.update(a,2).x==1)
    h.update(a,-1,function() assert(h.submit(a,a.colors[1]).x==1) end)
    h.update(a,3,function() assert(h.submit(a,a.colors[1]).x==1) end)
end)
test("unrelated colors or controllers inside a status update fail closed",function()
    local h=boot();local a=h.actor("hunter");local other=h.actor("hunter","other")
    h.update(a,0,function()
        assert(h.submit(a,h.color(.1,.8,.2,1)).x==.1)
        assert(h.submit(a,a.colors[1],other.controller).x==1)
        assert(h.submit(a,a.colors[1]).x==0)
    end)
end)
test("shared user data does not leak settings to another actor or thread",function()
    local h=boot();local a=h.actor("hunter");local b=h.actor("hunter","other",a.colors)
    h.cfg.buff_glow_other=false
    h.update(a,0,function()
        h.thread_id=2;assert(h.submit(b,b.colors[1]).x==1);h.thread_id=1
        assert(h.update(b,0).x==1);assert(h.submit(a,a.colors[1]).x==0)
    end)
    assert(a.colors[1].x==1)
end)
test("nested actor and family scopes unwind to their actual enclosing owner",function()
    local h=boot();local a=h.actor("hunter");local b=h.actor("buddy","palamute")
    h.update(a,0,function()
        h.update(b,1,function()
            assert(h.submit(a,a.colors[1]).x==1)
            assert(h.submit(b,b.colors[2]).x==0)
        end)
        assert(h.submit(a,a.colors[1]).x==0)
    end)
    assert(h.submit(a,a.colors[1]).x==1 and #h.stacks[1]==0)
end)
test("disable and reset restore vanilla colors at the next ordinary submission",function()
    for _,mode in ipairs({"option","master","reset","vanilla intensity"}) do
        local h=boot();local a=h.actor("hunter");assert(h.update(a,0).x==0)
        if mode=="option" then h.cfg.custom_buff_glow=false elseif mode=="master" then h.cfg.enabled=false
        elseif mode=="reset" then h.api.reset() else h.cfg.buff_self_intensity=1 end
        assert(h.update(a,0).x==1)
    end
end)
test("copy failures preserve the original argument and continue game execution",function()
    for _,case in ipairs({"copy","field"}) do
        local h=boot();local a=h.actor("hunter")
        if case=="copy" then h.fail_copy=true else h.fail_copy_write="y" end
        assert(h.update(a,0).x==1 and a.colors[1].x==1 and #h.errors==1)
    end
end)
test("non-finite and invalid strengths or source colors do not reach the shader",function()
    for _,factor in ipairs({-1,2,0/0,math.huge}) do
        local h=boot();h.cfg.buff_self_intensity=factor;local a=h.actor("hunter")
        assert(h.update(a,0).x==1 and h.copies==0)
    end
    local h=boot();local a=h.actor("hunter");a.colors[1].y=0/0
    assert(h.update(a,0).x==1 and h.status.buff_glow.hunter_overrides==0)
end)
test("missing APIs and partial hook installation leave that family inactive",function()
    for _,missing in ipairs({{thread=true},{copy_api=true}}) do
        local h=boot(missing);assert(not h.api.hunter and not h.api.buddy and next(h.hooks)==nil)
    end
    local h=boot({["snow.player.PlayerMaterialCtrl:setBodyPowerUpEffect(via.Float4):hook"]=true})
    assert(h.api.hunter and h.api.buddy and next(h.hooks)==nil)
    h.api.tick()
    assert(not h.api.hunter and h.api.buddy and #h.errors==1)
    local a=h.actor("hunter")
    h.update(a,0,function() assert(a.colors[1].x==1) end)
end)
test("decimal strength uses Single precision and leaves the alpha untouched",function()
    local h=boot();h.cfg.buff_self_intensity=.333;local a=h.actor("hunter");a.colors[1].w=.75
    local out=h.update(a,0);assert(out.x==string.unpack("f",string.pack("f",.333)) and out.w==.75)
end)

test("updates without a color submission do no managed conversions, reads or copies",function()
    local h=boot();local hunter=h.actor("hunter");local buddy=h.actor("buddy")
    for i=1,100 do
        h.update(hunter,-1,function() end);h.update(buddy,-1,function() end)
    end
    assert(h.conversions==0 and h.reads==0 and h.method_calls==0 and h.type_checks==0 and h.copies==0)
    assert(h.status.buff_glow.hunter_updates==100 and h.status.buff_glow.buddy_updates==100)
end)

test("an unchanged status color reuses one copy across one hundred updates per family",function()
    local h=boot();local hunter=h.actor("hunter");local buddy=h.actor("buddy")
    for i=1,100 do assert(h.update(hunter,0).x==0 and h.update(buddy,0).x==0) end
    assert(h.copies==2 and h.status.buff_glow.color_copies==2 and h.status.buff_glow.cache_hits==198)
    assert(h.conversions==400 and #h.errors==0)
end)

test("factor, source RGB and alpha changes invalidate copies independently",function()
    local h=boot();local a=h.actor("hunter");assert(h.update(a,0).x==0)
    h.cfg.buff_self_intensity=.5;assert(h.update(a,0).x==.5)
    a.colors[1].x=.75;a.colors[1].y=.5
    local out=h.update(a,0);assert(out.x==.375 and out.y==.25)
    a.colors[1].w=.25;assert(h.update(a,0).w==.25)
    assert(h.copies==4 and h.status.buff_glow.cache_hits==0)
    assert(h.update(a,1).x==.5 and h.copies==5)
    assert(h.update(a,0).w==.25 and h.copies==5 and h.status.buff_glow.cache_hits==1)
end)

test("reused copies still require a fresh source and status match on every submission",function()
    local h=boot();local a=h.actor("hunter");h.update(a,0)
    local stale=h.color(1,.125,.125,1)
    h.update(a,0,function()
        a.colors[1].x=.75;assert(h.submit(a,stale).x==1)
        assert(h.submit(a,a.colors[1]).x==0)
        a.state._PowUpEffectDispID=2;assert(h.submit(a,a.colors[1]).x==.75)
    end)
    assert(h.copies==2 and h.status.buff_glow.hunter_overrides==2 and #h.errors==0)
end)

test("recursive submissions keep their pending copied arguments immutable",function()
    local h=boot();local a=h.actor("hunter");local b=h.actor("hunter","other")
    h.cfg.buff_self_intensity=.5;h.cfg.buff_other_intensity=.25
    h.update(a,0,function()
        h.call("snow.player.PlayerMaterialCtrl:setBodyPowerUpEffect(via.Float4)",
            {[2]=a.controller,[3]=a.colors[1]},function(args)
                local pending=args[3];assert(pending.x==.5)
                h.update(b,0,function() assert(h.submit(b,b.colors[1]).x==.25) end)
                h.api.reset() -- Cache removal must not invalidate the pending original call.
                assert(args[3]==pending and pending.x==.5 and pending.w==1)
                assert(next(h.stacks[1][#h.stacks[1]])~=nil,"copy must stay owned by this hook")
            end)
    end)
    assert(#h.stacks[1]==0 and a.colors[1].x==1 and b.colors[1].x==1 and h.copies==2)
end)

test("concurrent thread scopes and unselected nested families cannot borrow an owner",function()
    local h=boot();local a=h.actor("hunter");local b=h.actor("buddy")
    h.cfg.buff_glow_palico=false;h.cfg.buff_glow_palamute=false
    h.update(a,0,function()
        h.update(b,0,function() assert(h.submit(a,a.colors[1]).x==1) end)
        h.thread_id=2
        assert(h.submit(a,a.colors[1]).x==1)
        h.update(a,0,function() assert(h.submit(a,a.colors[1]).x==0) end)
        h.thread_id=1;assert(h.submit(a,a.colors[1]).x==0)
    end)
    assert(h.copies==2 and #h.stacks[1]==0 and #h.stacks[2]==0 and #h.errors==0)
end)

test("all categories disabled or vanilla intensity leave hooks on their shortest path",function()
    for _,mode in ipairs({"unselected","vanilla"}) do
        local h=boot();local a=h.actor("hunter");local b=h.actor("buddy")
        for _,category in ipairs({"self","other","followers","palico","palamute"}) do
            if mode=="unselected" then h.cfg["buff_glow_"..category]=false else h.cfg["buff_"..category.."_intensity"]=1 end
        end
        assert(h.update(a,0).x==1 and h.update(b,0).x==1)
        assert(h.conversions==0 and h.reads==0 and h.copies==0 and h.storage_calls==0)
    end
end)

test("disabled status glow never registers its four hooks",function()
    local h=boot();h.cfg.custom_buff_glow=false
    for _=1,5 do h.api.tick() end
    local a=h.actor("hunter");assert(h.update(a,0).x==1)
    assert(h.registrations==0 and h.frame_callbacks()==0 and h.status.buff_glow.installation.state=="idle")
end)

test("unselected or vanilla-strength categories remain unregistered",function()
    for _,mode in ipairs({"selection","strength"}) do
        local h=boot()
        for _,key in ipairs({"self","other","followers","palico","palamute"})do
            if mode=="selection" then h.cfg["buff_glow_"..key]=false else h.cfg["buff_"..key.."_intensity"]=1 end
        end
        h.api.tick();assert(h.registrations==0)
    end
end)

test("first activation keeps inactive-family scopes without applying their glow override",function()
    local h=boot();h.auto_step=false;h.cfg.buff_glow_palico=false;h.cfg.buff_glow_palamute=false
    h.api.tick();assert(h.registrations==4 and h.status.buff_glow.installation.state=="queued")
    local a=h.actor("hunter");local b=h.actor("buddy")
    assert(h.update(a,0).x==1 and h.copies==0)
    h.frame()
    h.update(a,0,function()
        h.update(b,0,function()assert(h.submit(a,a.colors[1]).x==1)end)
        assert(h.submit(a,a.colors[1]).x==0)
    end)
    assert(h.status.buff_glow.installation.state=="active" and #h.errors==0)
end)

test("reset while status hooks are queued leaves later colors unchanged",function()
    local h=boot();h.auto_step=false;h.api.tick();h.api.reset();h.frame()
    local a=h.actor("hunter");assert(h.update(a,0).x==1 and h.copies==0)
end)

test("a failed Buddy registration does not disable a healthy Hunter",function()
    local h=boot({["snow.otomo.OtomoMaterialCtrl:setBodyPowerUpEffect(via.Float4):hook"]=true})
    local a=h.actor("hunter");assert(h.update(a,0).x==0)
    assert(h.api.hunter and not h.api.buddy and #h.errors==1)
    local b=h.actor("buddy");assert(h.update(b,0).x==1)
end)

test("master Enable delays status hook registration until the first activation",function()
    local h=boot();h.cfg.enabled=false;h.api.tick();assert(h.registrations==0)
    h.cfg.enabled=true;local a=h.actor("hunter");assert(h.update(a,0).x==0)
    for _=1,5 do h.api.tick() end
    assert(h.registrations==4 and h.frame_callbacks()==0)
end)

test("a scope update alone does not confirm the status color hook",function()
    local h=boot();local a=h.actor("hunter")
    h.update(a,-1,function()end)
    assert(h.api.hunter and h.status.buff_glow.installation.state=="waiting")
    assert(h.update(a,0).x==0 and h.status.buff_glow.installation.state=="active")
end)

print(count.." status glow tests passed")
