local TYPE="snow.CharacterLightControl"
local create=require("RiseRehydrated/character_fill")
local count=0
local function test(name,fn)
    fn()
    count=count+1
    print("PASS character fill: "..name)
end

local function boot(options)
    options=options or {}
    local h={cfg={enabled=true,custom_character_fill=true,character_fill_intensity=2},
        status={},errors={},requests=0,reads=0,writes=0,singletons=0,lookups=0}
    local apply={is_static=function() return options.static_method==true end}
    local field={
        is_static=function() return options.static_field==true end,
        get_type=function() return {get_full_name=function() return options.field_type or "System.Single" end} end,
        get_offset_from_base=function() return options.offset or 48 end,
    }
    local td={
        get_method=function(_,name)
            h.lookups=h.lookups+1
            if name=="applyData()" and not options.no_method then return apply end
        end,
        get_field=function(_,name)
            h.lookups=h.lookups+1
            if name=="<Intensity_PL>k__BackingField" and not options.no_field then return field end
        end,
        get_size=function() return 80 end,
    }
    function h.make(address,value)
        return {
            address=address,value=value,
            get_address=function(o) return o.address end,
            get_type_definition=function() return td end,
        }
    end
    h.current=h.make(100,1)
    REManagedObject.read_float=not options.no_raw and function(o,offset)
        assert(offset==48)
        h.reads=h.reads+1
        return o.value
    end or nil
    REManagedObject.write_float=function(o,offset,value)
        assert(offset==48)
        h.writes=h.writes+1
        o.value=value
    end
    sdk={
        find_type_definition=function(name) if name==TYPE and not options.no_type then return td end end,
        get_managed_singleton=function(name)
            assert(name==TYPE);h.singletons=h.singletons+1
            return h.current
        end,
        to_int64=function(value) return value end,
        hook=function(method,pre,post)
            assert(method==apply)
            h.requests=h.requests+1
            if options.reject_hook then error("injected hook failure") end
            h.pre,h.post=pre,post
        end,
    }
    re={on_frame=function(fn) h.flush=fn end}
    h.api=create(h.cfg,h.status,function(key,error)
        h.errors[#h.errors+1]={key=key,error=tostring(error)}
    end)
    function h.run(o,copy)
        o=o or h.current
        h.pre({[2]=o.address})
        if copy~=nil then o.value=copy end
        assert(h.post(42)==42)
        return o.value
    end
    return h
end

test("only requests the hook for an enabled non-neutral override",function()
    local h=boot()
    h.cfg.custom_character_fill=false;h.api.tick();assert(h.requests==0)
    h.cfg.custom_character_fill=true;h.cfg.character_fill_intensity=1;h.api.tick();assert(h.requests==0)
    h.cfg.enabled=false;h.cfg.character_fill_intensity=0;h.api.tick();assert(h.requests==0)
    h.cfg.enabled=true;h.api.tick();h.api.tick();assert(h.requests==1)
    assert(h.status.character_fill.installation.state=="queued")
    assert(h.run(nil,0.5)==0 and h.status.character_fill.installation.state=="active")
end)
test("scales the native copy by zero, one-half and two",function()
    local h=boot();h.api.tick()
    h.cfg.character_fill_intensity=0;assert(h.run(nil,0.5)==0)
    h.cfg.character_fill_intensity=2;assert(h.run(nil,1)==2)
    h.cfg.character_fill_intensity=0.5;assert(h.run(nil,0.6)==0.3)
end)
test("300 frames without a copy keep the same result for each non-neutral scale",function()
    for _,factor in ipairs({2,0.5}) do
        local h=boot();h.cfg.character_fill_intensity=factor;h.api.tick()
        assert(h.run(nil,0.6)==0.6*factor)
        local lookups=h.lookups
        for _=1,300 do assert(h.run()==0.6*factor,"PL accumulated without a native copy") end
        assert(h.singletons==1 and h.lookups==lookups,"steady calls must reuse the validated binding")
        h.api.reset();assert(h.current.value==0.6)
    end
end)
test("each new value in an area transition becomes the new baseline",function()
    local h=boot();h.api.tick()
    for _,value in ipairs({0,0.08,0.41,0.75,1,0.78,0.45,0.12,0}) do
        assert(h.run(nil,value)==value*2)
    end
end)
test("neutral, unchecked and master off restore on the next call with or without a copy",function()
    for _,key in ipairs({"character_fill_intensity","custom_character_fill","enabled"}) do
        for _,copy in ipairs({false,true}) do
            local h=boot();h.api.tick()
            assert(h.run(nil,0.6)==1.2)
            if key=="character_fill_intensity" then h.cfg[key]=1 else h.cfg[key]=false end
            assert(h.run(nil,copy and 0.7 or nil)==(copy and 0.7 or 0.6))
            local writes,reads=h.writes,h.reads
            h.run(nil,0.9);assert(h.current.value==0.9 and h.writes==writes and h.reads==reads)
        end
    end
end)
test("reset restores immediately and stops applying",function()
    local h=boot();h.api.tick();h.run(nil,0.7)
    h.api.reset();assert(h.current.value==0.7)
    local writes=h.writes;h.api.reset();h.run()
    assert(h.writes==writes and h.current.value==0.7)
end)
test("a replaced singleton discards the old record and reset restores only the new one",function()
    local h=boot();h.api.tick()
    local old=h.current;h.run(old,0.5)
    h.current=h.make(200,0.7)
    assert(h.run()==1.4 and old.value==1)
    h.api.reset();assert(h.current.value==0.7 and old.value==1)
end)
test("reset with a replaced singleton never writes the old object",function()
    local h=boot();h.api.tick()
    local old=h.current;h.run(old,0.5)
    h.current=h.make(200,0.7)
    local writes=h.writes;h.api.reset()
    assert(h.writes==writes and h.current.value==0.7 and old.value==1)
end)
test("unrelated applyData receivers leave both the object and the saved value alone",function()
    local h=boot();h.api.tick();h.run(nil,0.5)
    local other=h.make(300,0.7);local writes=h.writes
    assert(h.run(other)==0.7 and h.writes==writes and h.current.value==1)
    assert(h.run()==1)
end)
test("a nested call does not consume the outer application",function()
    local h=boot();h.api.tick();h.run(nil,0.5)
    h.pre({[2]=h.current.address})
    assert(h.current.value==0.5)
    local other=h.make(300,0.7)
    assert(h.run(other)==0.7)
    h.current.value=0.8
    h.post(42)
    assert(h.current.value==1.6)
end)
test("nonfinite values and float overflow are left to the game",function()
    local h=boot();h.api.tick()
    for _,value in ipairs({0/0,math.huge,-math.huge,3.4028234663852886e38}) do
        local writes=h.writes;local got=h.run(nil,value)
        assert((got==value or (got~=got and value~=value)) and h.writes==writes)
    end
    assert(h.run(nil,0.5)==1)
end)
test("unavailable bindings and registration failures stay disabled",function()
    for _,options in ipairs({{no_type=true},{no_method=true},{no_field=true},{no_raw=true},
        {static_method=true},{static_field=true},{offset=78},{field_type="System.Double"}}) do
        local h=boot(options);assert(not h.api.available);h.api.tick();h.api.reset()
        assert(h.requests==0 and h.writes==0)
    end
    local h=boot({reject_hook=true});h.api.tick();h.api.tick()
    assert(not h.api.available and h.requests==1 and #h.errors==1 and h.status.character_fill.error)
end)

print(count.." character fill tests passed")
