-- Saved-data upgrades use only mocked file access and never touch game data.

-- Test helpers --------------------------------------------------------------
local persistence=require("RiseRehydrated/persistence")
local settings=require("RiseRehydrated/settings")
local current,legacy="RiseRehydrated/settings.json","RiseRehydrated.json"
local count=0
local function test(name,fn) fn();count=count+1;print("PASS persistence: "..name) end
local function copy(value)
    if type(value)~="table" then return value end
    local out={};for key,item in pairs(value) do out[key]=copy(item) end;return out
end
local function roundtrip(value)
    if type(value)~="table" then return value end
    if next(value)==nil then return nil end -- REFramework's empty-table JSON null.
    local out={};for key,item in pairs(value) do out[key]=roundtrip(item) end;return out
end
local function host(data,options)
    options=options or {}
    local h={files=copy(data or {}),reads={},opens=0,closes=0,scans=0,writes=0,errors={},logs={}}
    function h.load(key,clean,serialize)
        local saved_json,saved_io,saved_log,saved_fs=json,io,log,fs
        json={load_file=function(path)
            h.reads[path]=(h.reads[path] or 0)+1
            if options.load_error==path then error("injected read failure") end
            local value=h.files[path]
            if value=="null" or value=="invalid-json" then return nil end
            return copy(value)
        end,dump_file=function(path,value)
            assert(path~=legacy and not path:find("_Presets.json",1,true))
            h.writes=h.writes+1
            if options.write_error then error("injected write failure") end
            if options.write_false then return false end
            if not options.drop_write then h.files[path]=roundtrip(value) or "null" end
            return true
        end}
        io=options.no_io and {} or {open=function(path,mode)
            assert(mode=="rb");h.opens=h.opens+1
            if options.open_error then error("injected presence failure") end
            if options.unreadable then return nil,"Permission denied",13 end
            if h.files[path]~=nil then return {close=function() h.closes=h.closes+1 end} end
            if options.lost_errno then return nil end
            return nil,"No such file",2
        end}
        fs=options.glob_api and {glob=function(filter)
            h.scans=h.scans+1;h.filter=filter
            if options.glob_error then error("injected inventory failure") end
            return h.files[current]~=nil and {current} or {}
        end} or nil
        log={info=function(message) h.logs[#h.logs+1]=message end}
        local ok,value=pcall(persistence.load,key or "config",clean or settings.sanitize,
            function(label,err) h.errors[#h.errors+1]=label..": "..tostring(err) end,serialize)
        json,io,log,fs=saved_json,saved_io,saved_log,saved_fs
        assert(ok,value)
        return value
    end
    return h
end

-- Behavior checks -----------------------------------------------------------
test("current settings win without checking old files or writing",function()
    local h=host({[current]={enabled=false,ev=-2},[legacy]={enabled=true,ev=4}})
    local value=h.load()
    assert(not value.enabled and value.ev==-2 and h.reads[legacy]==nil and h.writes==0 and h.opens==0)
end)
test("an existing empty table does not revive old settings",function()
    local h=host({[current]={},[legacy]={custom_ev=true,ev=4}})
    local value=h.load();assert(not value.custom_ev and value.ev==0 and h.reads[legacy]==nil and h.writes==0)
end)
test("existing null or malformed JSON cannot be overwritten by legacy data",function()
    for _,data in ipairs({"null","invalid-json"}) do
        local h=host({[current]=data,[legacy]={custom_ev=true,ev=4}})
        assert(not h.load().custom_ev and h.files[current]==data and h.reads[legacy]==nil and h.writes==0 and h.closes==1)
    end
end)
test("legacy settings retain false values, safe numbers and complete nested choices",function()
    local old={enabled=false,disable_scenery_fade=false,custom_gamma=true,gamma=5,custom_ev=true,ev=99,
        neutral_luts=true,lut_color_boost=2,lut_path_rules=true,lut_slots={cube0=false,cube2=true},
        lut_rules={["stage/m31/night.tex"]="vanilla"},environment_profiles=true,
        environment_rules={["m31:3:night"]={custom_ev=true,ev=-3,enabled=false}}}
    local h=host({[legacy]=old});local value=h.load()
    assert(not value.enabled and not value.disable_scenery_fade and value.gamma==4.999 and value.ev==5)
    assert(value.lut_color_boost==2 and value.lut_slots.cube0==false and value.lut_rules["stage/m31/night.tex"]=="vanilla")
    assert(value.environment_rules["m31:3:night"].enabled==false and h.writes==1 and #h.logs==1)
    assert(h.files[legacy].gamma==5 and h.files[legacy].ev==99 and old.environment_rules["m31:3:night"].ev==-3)
    value.lut_rules["stage/m31/night.tex"]="neutral";assert(h.files[current].lut_rules["stage/m31/night.tex"]=="vanilla")
end)
test("the second startup loads new data and never reimports stale legacy settings",function()
    local h=host({[legacy]={custom_ev=true,ev=3}});h.load()
    h.files[current].ev=-1;h.reads={};h.opens=0
    assert(h.load().ev==-1 and h.reads[legacy]==nil and h.opens==0 and h.writes==1)
end)
test("nested empty collections reload without false import failures",function()
    local h=host({[legacy]={custom_ev=true,ev=2}})
    local value=h.load()
    assert(next(value.lut_slots)==nil and next(value.lut_rules)==nil and next(value.environment_rules)==nil)
    assert(h.files[current].lut_slots==nil and h.files[current].ev==2 and #h.errors==0 and #h.logs==1)
end)
test("missing or non-table old data uses defaults without creating a file",function()
    for _,old in ipairs({false,42,"invalid-json"}) do
        local h=host({[legacy]=old});assert(h.load().ev==0 and h.writes==0 and h.files[current]==nil)
    end
    local h=host();assert(h.load().ev==0 and h.writes==0 and #h.errors==0)
end)
test("new-file load exceptions never trigger fallback",function()
    local h=host({[legacy]={ev=3}},{load_error=current})
    assert(h.load().ev==0 and h.reads[legacy]==nil and h.writes==0 and #h.errors==1)
end)
test("old-file load exceptions leave the current path absent",function()
    local h=host({[legacy]={ev=3}},{load_error=legacy})
    assert(h.load().ev==0 and h.files[current]==nil and h.writes==0 and #h.errors==1)
end)
test("unknown file presence blocks importing instead of risking an overwrite",function()
    for _,options in ipairs({{no_io=true},{unreadable=true},{open_error=true}}) do
        local h=host({[legacy]={ev=3}},options)
        assert(h.load().ev==0 and h.reads[legacy]==nil and h.writes==0 and #h.errors==1)
    end
end)
test("nil-only io errors from REFramework still allow importing an absent target",function()
    local h=host({[legacy]={custom_ev=true,ev=3}},{lost_errno=true,glob_api=true})
    assert(h.load().ev==3 and h.files[current].ev==3 and h.scans==1 and h.writes==1 and #h.errors==0)
end)
test("the filesystem API can check absence when io.open is unavailable",function()
    local h=host({[legacy]={ev=2}},{no_io=true,glob_api=true})
    assert(h.load().ev==2 and h.scans==1 and h.writes==1 and #h.errors==0)
end)
test("filesystem inventory failures never risk replacing unknown current data",function()
    local h=host({[legacy]={ev=3}},{lost_errno=true,glob_api=true,glob_error=true})
    assert(h.load().ev==0 and h.reads[legacy]==nil and h.writes==0 and #h.errors==1)
end)
test("failed writes preserve the original and use imported values for the session",function()
    for _,options in ipairs({{write_false=true},{write_error=true},{drop_write=true}}) do
        local h=host({[legacy]={enabled=false,custom_ev=true,ev=3}},options)
        local value=h.load();assert(not value.enabled and value.ev==3 and h.files[legacy].ev==3)
        assert(h.files[current]==nil and #h.errors==1 and #h.logs==0)
    end
end)
test("a missing target can import successfully after a failed write",function()
    local options={write_false=true};local h=host({[legacy]={ev=3}},options)
    h.load();options.write_false=false;assert(h.load().ev==3 and h.files[current].ev==3 and h.writes==2)
end)
test("preset holes and names survive string-key JSON storage",function()
    local path="RiseRehydrated_Presets.json"
    local h=host({[path]={["1"]={name="Night",settings={enabled=false,ev=2}},["3"]={name="Fog",settings={custom_fog_density=true,fog_density=.5}}}})
    local function serialize(slots) local out={};for key,value in pairs(slots) do out[tostring(key)]=value end;return out end
    local value=h.load("presets",settings.sanitize_slots,serialize)
    assert(value[1].name=="Night" and not value[1].settings.enabled and value[2]==nil and value[3].settings.fog_density==.5)
    assert(h.files["RiseRehydrated/presets.json"]["3"].name=="Fog" and h.files[path]["3"].name=="Fog")
end)
test("catalog and area imports have independent targets",function()
    local h=host()
    h.files["RiseRehydrated_LUTCatalog.json"]={["stage/m31/night.tex"]={cube0=true}}
    h.files["RiseRehydrated_Areas.json"]={m31={["3"]=true}}
    local catalog=h.load("catalog",copy);local areas=h.load("areas",copy)
    assert(catalog["stage/m31/night.tex"].cube0 and areas.m31["3"] and h.writes==2)
    assert(h.files["RiseRehydrated/lut_catalog.json"]["stage/m31/night.tex"].cube0)
    assert(h.files["RiseRehydrated/areas.json"].m31["3"])
end)
test("cleared empty histories stored as JSON null do not revive the old history",function()
    local h=host({["RiseRehydrated_LUTCatalog.json"]={}})
    h.load("catalog",function(input) return input or {} end)
    assert(h.files["RiseRehydrated/lut_catalog.json"]=="null" and #h.errors==0)
    h.files["RiseRehydrated_LUTCatalog.json"]={["stage/m31/night.tex"]={cube0=true}}
    assert(next(h.load("catalog",function(input) return input or {} end))==nil and h.writes==1)
end)
test("legacy settings without prebaked removal import with it off",function()
    local h=host({[legacy]={custom_ev=true,ev=1,custom_shadow_variance=true,shadow_variance=.0003}})
    local value=h.load()
    assert(value.custom_ev and value.disable_prebaked_shadows==false and h.files[current].disable_prebaked_shadows==false)
end)



test("deferred writes wait for the last edit and are idle without pending data",function()
 local now,writes,reads=0,0,0
 local q=persistence.deferred(function()writes=writes+1;return true end,function()reads=reads+1;return now end)
 for _=1,100 do q.tick()end;assert(reads==0 and writes==0)
 q.mark();now=.3;q.tick();assert(writes==0)
 q.mark();now=.6;q.tick();assert(writes==0)
 now=.66;q.tick();assert(writes==1 and not q.pending());q.tick();assert(writes==1)
end)
test("explicit save and reset flush the last pending edit once",function()
 local n=0;local q=persistence.deferred(function()n=n+1;return true end,function()return 0 end)
 q.mark();assert(q.flush()and n==1 and not q.pending());q.flush();assert(n==1)
 q.flush(true);assert(n==2)
end)
test("failed deferred writes stay pending and throttle retries",function()
 local now,n,fail=0,0,true
 local q=persistence.deferred(function()n=n+1;return not fail end,function()return now end)
 q.mark();now=.4;q.tick();assert(n==1 and q.pending())
 for _=1,100 do q.tick()end;assert(n==1)
 now=1.41;fail=false;q.tick();assert(n==2 and not q.pending())
end)
test("throwing writers retain pending data and surface the exception",function()
 local q=persistence.deferred(function()error("write exploded")end,function()return 0 end)
 q.mark();local ok,err=q.flush();assert(not ok and tostring(err):find("write exploded",1,true)and q.pending())
end)
test("bad clocks and clock rollback never lose pending saves",function()
 local now,n=1,0;local q=persistence.deferred(function()n=n+1;return true end,function()return now end)
 q.mark();now=.5;q.tick();assert(n==0);now=.86;q.tick();assert(n==1)
 now=0/0;q.mark();for _=1,20 do q.tick()end;assert(n==1);q.tick();assert(n==2)
end)


test("clock recovery retains the failed-save retry interval",function()
    local now,writes=0,0
    local q=persistence.deferred(function() writes=writes+1;return false end,function() return now end)
    q.mark();now=0/0;q.flush();assert(writes==1 and q.pending())
    now=10;q.tick();now=10.4;q.tick();assert(writes==1)
    now=11.01;q.tick();assert(writes==2 and q.pending())
end)

print(count.." persistence tests passed")
