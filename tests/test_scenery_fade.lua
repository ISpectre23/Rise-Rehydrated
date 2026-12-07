-- Test helpers --------------------------------------------------------------
local factory = assert(loadfile("reframework/autorun/RiseRehydrated/scenery_fade.lua"))()
local total = 0
local function test(name, run) run(); total=total+1; print("PASS dithering: "..name) end

local stage_name = "snow.camera.CameraDissolveStage"
local function boot(missing)
    local h = {stack={}, errors={}, capability_errors={}, conversions=0,reads=0,cfg={enabled=true,
        disable_scenery_fade=true}, status={}}
    local names = {stage_name}
    local types, hooks = {}, {}
    for _, type_name in ipairs(names) do
        local td = {}
        td.calc = {}
        function td:get_full_name() return type_name end
        function td:get_method(name)
            if missing == type_name..":method" then return nil end
            if name == "CalcDissolve()" then return self.calc end
        end
        function td:get_field(name)
            if missing == type_name..":"..name then return nil end
            return {get_data=function(_,obj) h.reads=h.reads+1;return obj[name] end}
        end
        types[type_name] = td
    end
    sdk = {
        find_type_definition=function(name)
            if missing == name..":type" then return nil end
            return types[name]
        end,
        to_managed_object=function(obj) h.conversions=h.conversions+1;return obj end,
        hook=function(method,pre,post)
            if missing == "hook" then error("hook failure") end
            for type_name, td in pairs(types) do
                if method == td:get_method("CalcDissolve()") then
                    hooks[type_name] = {pre=pre,post=post}
                end
            end
        end,
    }
    thread={get_hook_storage=function() return h.stack[#h.stack] end}
    if missing == "thread" then thread=nil end
    h.api=factory(h.cfg,h.status,function(k,e)
        local errors=k=="Install scenery dissolve thresholds" and h.capability_errors or h.errors
        errors[#errors+1]=k..": "..tostring(e)
    end)
    h.hooks=hooks
    local serial=0
    function h.object(type_name,normal,riding)
        serial=serial+1;local address=serial
        local o={get_address=function() return address end,get_type_definition=function() return types[type_name] end,
            set_field=function(self,name,value)
                if self.fail==name and value==false then error("write failure") end
                self[name]=value
            end}
        o._IsUseDissolve=normal
        if type_name == stage_name then o._IsUseDissolve_Marionette=riding end
        return o
    end
    function h.run(type_name,obj,original)
        local hook=assert(hooks[type_name],"missing hook for "..type_name)
        h.stack[#h.stack+1]={}
        assert(hook.pre({[2]=obj})==nil,"must execute original")
        original(obj)
        assert(hook.post(42)==42,"preserve return")
        table.remove(h.stack)
    end
    return h
end

-- Behavior checks -----------------------------------------------------------
test("stage modes disabled during calculation and restored",function()
    local h=boot();local o=h.object(stage_name,true,true)
    h.run(stage_name,o,function(x)
        assert(not x._IsUseDissolve and not x._IsUseDissolve_Marionette)
    end)
    assert(o._IsUseDissolve and o._IsUseDissolve_Marionette)
    assert(h.status.scenery_fade_calls==1 and h.status.scenery_fade_overrides==1)
end)
test("options and master switch do not write",function()
    for _,key in ipairs({"enabled","disable_scenery_fade"}) do
        local h=boot();h.cfg[key]=false
        local type_name = stage_name
        local o=h.object(type_name,true,true)
        h.run(type_name,o,function(x) assert(x._IsUseDissolve) end)
        local overrides=h.status.scenery_fade_overrides
        assert(overrides==0 and h.conversions==0 and h.reads==0,"inactive hook does no object conversion or native reads")
    end
end)
test("stage original false state retained",function()
    local h=boot();local o=h.object(stage_name,false,true)
    h.run(stage_name,o,function() end)
    assert(o._IsUseDissolve==false and o._IsUseDissolve_Marionette==true)
end)
test("partial stage write failure rolls back before original",function()
    local h=boot();local o=h.object(stage_name,true,true)
    o.fail="_IsUseDissolve_Marionette"
    h.run(stage_name,o,function(x)
        assert(x._IsUseDissolve and x._IsUseDissolve_Marionette)
    end)
    assert(#h.errors==1 and h.status.scenery_fade_overrides==0)
end)
test("unrelated runtime type is untouched",function()
    local h=boot();local o=h.object(stage_name,true,true)
    o.get_type_definition=function()
        return {get_full_name=function() return "other" end}
    end
    h.run(stage_name,o,function(x) assert(x._IsUseDissolve) end)
    assert(h.status.scenery_fade_calls==0)
end)
test("absent stage API fails closed",function()
    local h=boot(stage_name..":type")
    assert(not h.api.available)
end)
test("reset stops overrides; active invocation still restores",function()
    local h=boot();local o=h.object(stage_name,true,true)
    h.run(stage_name,o,function() h.api.reset() end)
    assert(o._IsUseDissolve)
    h.run(stage_name,o,function(x) assert(x._IsUseDissolve) end)
    assert(h.status.scenery_fade_overrides==1)
end)

test("a failed restoration retries while disabled and stops reading after recovery",function()
    local h=boot();local o=h.object(stage_name,true,true)
    local set=o.set_field;local blocked=true
    o.set_field=function(self,key,value)
        if blocked and value==true then error("restoration unavailable") end
        set(self,key,value)
    end
    h.run(stage_name,o,function() end)
    assert(not o._IsUseDissolve and not o._IsUseDissolve_Marionette and #h.errors>0)
    h.cfg.disable_scenery_fade=false;h.cfg.enabled=false;blocked=false;h.api.tick()
    assert(o._IsUseDissolve and o._IsUseDissolve_Marionette)
    local reads=h.reads;for _=1,120 do h.api.tick() end;assert(h.reads==reads)
end)

test("partial restoration writes and newer restored flags do not trigger another setter",function()
    local h=boot();local o=h.object(stage_name,true,false)
    local set=o.set_field;local failed=false;local restores=0
    o.set_field=function(self,key,value)
        set(self,key,value)
        if key=="_IsUseDissolve" and value==true then
            restores=restores+1
            if not failed then failed=true;error("failure after restore") end
        end
    end
    h.run(stage_name,o,function() end);assert(o._IsUseDissolve)
    h.cfg.disable_scenery_fade=false;h.api.tick();assert(restores==1 and o._IsUseDissolve)
end)

test("nested failed restorations retain the outer baseline and recover on reset",function()
    local h=boot();local o=h.object(stage_name,true,true)
    local set=o.set_field;local blocked=false
    o.set_field=function(self,key,value)
        if blocked and value==true then error("restore blocked") end
        set(self,key,value)
    end
    h.run(stage_name,o,function()
        o._IsUseDissolve=true
        h.run(stage_name,o,function() blocked=true end)
    end)
    assert(not o._IsUseDissolve)
    blocked=false;h.api.reset()
    assert(o._IsUseDissolve and o._IsUseDissolve_Marionette)
    h.run(stage_name,o,function(x) assert(x._IsUseDissolve) end)
end)

test("restoration retries share a sixty-four-field budget across objects",function()
    local h=boot();local objects={};local blocked=true
    for i=1,100 do
        local o=h.object(stage_name,true,true);local set=o.set_field
        o.set_field=function(self,key,value)
            if blocked and value==true then error("restore blocked") end
            set(self,key,value)
        end
        objects[i]=o;h.run(stage_name,o,function() end)
    end
    local reads=h.reads;h.api.tick();assert(h.reads-reads==64)
    h.cfg.enabled=false;blocked=false
    for _=1,4 do h.api.tick() end
    for _,o in ipairs(objects) do assert(o._IsUseDissolve and o._IsUseDissolve_Marionette) end
end)


test("new Lua wrappers share the pending restoration of the same native controller",function()
    local h=boot();local o=h.object(stage_name,true,true);local set=o.set_field;local blocked=true
    o.set_field=function(self,key,value)
        if blocked and value==true then error("restore blocked") end
        set(self,key,value)
    end
    h.run(stage_name,o,function() end);assert(not o._IsUseDissolve)
    local wrapper=setmetatable({}, {__index=o,__newindex=o})
    blocked=false;h.run(stage_name,wrapper,function() end)
    assert(o._IsUseDissolve and o._IsUseDissolve_Marionette)
    h.cfg.enabled=false;local reads=h.reads;h.api.tick();assert(h.reads==reads)
end)

test("exact scenery type guard does not request its name",function()
    local h=boot();local o=h.object(stage_name,true,true)
    o:get_type_definition().get_full_name=function()error("type name queried")end
    h.run(stage_name,o,function(x)assert(not x._IsUseDissolve)end)
    assert(#h.errors==0 and o._IsUseDissolve)
end)

test("missing stage dissolve route preserves the camera route",function()
    local h=boot();assert(h.api.available and h.api.camera_available and not h.api.stage_available and #h.capability_errors==1)
    local o=h.object(stage_name,true,true)
    h.run(stage_name,o,function(x)assert(not x._IsUseDissolve)end)
    assert(o._IsUseDissolve and o._IsUseDissolve_Marionette)
end)

test("stage route availability is independent and tick and reset are forwarded",function()
    local previous=package.loaded["RiseRehydrated/stage_dissolve"]
    local ticks,resets=0,0
    package.loaded["RiseRehydrated/stage_dissolve"]=function()
        return{available=true,tick=function()ticks=ticks+1 end,reset=function()resets=resets+1 end}
    end
    local h=boot(stage_name..":type")
    package.loaded["RiseRehydrated/stage_dissolve"]=previous
    assert(h.api.available and h.api.stage_available and not h.api.camera_available)
    h.api.tick();assert(ticks==1 and resets==0)
    h.api.reset();assert(ticks==1 and resets==1)
end)

print("Dithering tests passed: "..total)
