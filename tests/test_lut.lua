-- Mock scene updates and resource conversion; these tests do not render textures.

-- Test helpers --------------------------------------------------------------
local module=assert(loadfile("reframework/autorun/RiseRehydrated/lut.lua"))()
local passed=0
local custom_fixtures={}
for _,fixture in ipairs({{"identity.tex","Identity32.tex.28"},{"warm.tex","Asymmetric32.tex.28"},
    {"night/blue.tex","Asymmetric32.tex.28"}}) do
    local file=assert(io.open("tests/fixtures/"..fixture[2],"rb"))
    custom_fixtures["rise_rehydrated/custom_lut/"..fixture[1]]=assert(file:read("*a"));file:close()
end
local SCENE="snow.SnowPostEffectParam.SnowLDRPostProcess"
local ELEMENT="via.render.ColorCubeElement"
local LIST="System.Collections.Generic.List`1<via.render.ColorCubeElement>"
local function check(value,message) assert(value,message) end
local function boot(options)
    options=options or {}
    local h={types={},stack={},failures={},loads=0,owned={},replays=0,source_writes=0,engine_writes=0,
        source_lookups=0,source_reads=0,resource_reads=0,path_reads=0,file_checks={},file_closes=0,scans=0,
        custom_files=options.custom_files or {"STM/rise_rehydrated/custom_lut/Identity.tex.28",
            "STM/rise_rehydrated/custom_lut/Warm.tex.28","STM/rise_rehydrated/custom_lut/Night/Blue.tex.28"}}
    h.holders=setmetatable({},{__mode="k"})
    local next_address=1000
    local function managed(object,type_name)
        next_address=next_address+16;object.address=next_address;object.refs=0
        function object:add_ref() self.refs=self.refs+1;return self end
        function object:release() h.holder_release_calls=(h.holder_release_calls or 0)+1;error("Managed holder must not be released explicitly") end
        function object:get_address() return self.address end
        function object:get_type_definition()
            if (self.type_name or type_name)=="via.render.TextureResourceHolder" then
                h.holder_type_reads=(h.holder_type_reads or 0)+1
            end
            return h.types[self.type_name or type_name]
        end
        function object:read_qword(offset)
            check(offset==16,"unexpected holder resource offset")
            h.resource_reads=h.resource_reads+1
            return self.resource_id
        end
        return object
    end
    local function meth(fn) return {call=function(_,...) return fn(...) end} end
    local function def(name,methods,fields)
        local t={}
        function t:get_method(key) if options.missing_method==key then return nil end;return (methods or {})[key] end
        function t:get_field(key)
            if key=="_ColorCubeElement" then error("unsupported field lookup") end
            if options.missing_field==key or not (fields or {})[key] then return nil end
            return {get_data=function(_,o)
                check(o:get_type_definition()==t,"REField must read its declaring managed type")
                h.source_reads=h.source_reads+1;return o.fields[key]
            end}
        end
        function t:get_size() return options.holder_size or 24 end
        function t:get_full_name() return name end
        function t:is_a(other)
            return self==other or (name=="via.render.TextureResourceHolder" and other==h.types["via.ResourceHolder"])
        end
        h.types[name]=t;return t
    end
    def("via.ResourceHolder",{get_ResourcePath=meth(function(o) h.path_reads=h.path_reads+1;return o.path end),
        op_Equality=meth(function() error("The unsafe native comparison must never be called") end)})
    def("via.render.TextureResourceHolder")
    def("via.Scene")
    function h.new_world(address)
        local world=managed({},"via.Scene")
        if address then world.address=address end
        return world
    end
    h.world=h.new_world()
    local current_scene=meth(function()
        h.scene_reads=(h.scene_reads or 0)+1
        if options.scene_error then error("injected scene identity failure") end
        return h.world
    end)
    function current_scene:is_static() return not options.instance_scene_getter end
    def("via.SceneManager",{["get_CurrentScene()"]=current_scene})
    h.holder=function(id,path)
        local holder=managed({resource_id=id,path=path},"via.render.TextureResourceHolder")
        h.holders[holder]=true;return holder
    end
    h.old={h.holder(201,"test/one.tex"),h.holder(202,"test/two.tex"),h.holder(203,"test/three.tex")}
    h.candidate=h.holder(options.candidate_id or 500,"systems/rendering/ColorCubeLinear.tex")
    local function copy(value)
        if not value or not options.copy_holder_getters then return value end
        return h.holder(value.resource_id,value.path)
    end
    -- Stand-ins let tests verify that unrelated engine lists remain untouched.
    h.element=function(handle) return {handle=handle} end
    h.list=function(items) return {items=items or {}} end
    local native_methods={}
    for i=0,2 do
        native_methods["get_ColorCube"..i]=meth(function(o) h.native_cube_reads=(h.native_cube_reads or 0)+1;return copy(o.cubes[i]) end)
        native_methods["set_ColorCube"..i]=meth(function() error("Native cube setters must never be called") end)
    end
    native_methods.getColorCubeElementCount=meth(function() error("Unsupported element getter") end)
    native_methods.getColorCubeElement=meth(function() error("Unsupported element getter") end)
    native_methods.setColorCubeElement=meth(function() error("Native element-list setters must never be called") end)
    def("via.render.LDRColorCorrect",native_methods)
    def("via.render.LDRPostProcess",{get_ColorCorrect=meth(function(o) return o.color end)})
    h.make_color=function()
        return managed({cubes={[0]=h.old[1],[1]=h.old[2],[2]=h.old[3]},
            elements={},enabled=true,blend=.4,linear_count=2},"via.render.LDRColorCorrect")
    end
    h.color=h.make_color()
    local scene_apply={call=function(_,scene) h.replays=h.replays+1;h.run(scene) end}
    def(SCENE,{["applyParameters()"]=scene_apply},
        {_ColorCube0=true,_ColorCube1=true,_ColorCube2=true,_ColorCubeElement=true})
    def("snow.SnowPostEffectParam.PostEffectBase`1<via.render.LDRPostProcess>",
        {getComponent=meth(function(o) return o.component end)})
    h.scene=function(color,elements)
        local o=managed({component={color=color or h.color},fields={_ApplyEnable=true,_Enable=true,
            _ColorCorrectEnable=true,_ColorCube0=h.old[1],_ColorCube1=h.old[2],_ColorCube2=h.old[3],
            _ColorCubeElement=elements and h.list(elements)}},SCENE)
        function o:get_field(key)
            if key:match("^_ColorCube") then h.source_lookups=h.source_lookups+1 end
            return self.fields[key]
        end
        function o:set_field(key,value)
            h.source_writes=h.source_writes+1
            if self.fail_restore==key and not h.is_candidate(value) then error("injected source restore failure") end
            if self.fail_write==key and h.is_candidate(value) then
                if options.clear_failed_write then self.fields[key]=nil end
                error("injected managed assignment failure")
            end
            self.fields[key]=value
        end
        return o
    end
    h.resources={};h.candidates={}
    h.is_candidate=function(value)
        if not value then return false end
        for _,candidate in pairs(h.candidates) do
            if value.resource_id==candidate.resource_id then return true end
        end
        return false
    end
    local function pair(path,id,holder)
        holder=holder or h.holder(id,path)
        local resource={refs=0,adds=0,releases=0}
        function resource:add_ref() self.refs=self.refs+1;self.adds=self.adds+1;return self end
        function resource:release() self.refs=self.refs-1;self.releases=self.releases+1;check(self.refs>=0) end
        function resource:get_address() return id end
        function resource:create_holder(name)
            check(name=="via.render.TextureResourceHolder")
            if options.no_holder or options.no_holder_path==path then return nil end
            if options.bad_holder_path==path then holder.resource_id=id+1 end
            if options.fresh_holders then
                local wrapper=h.holder(holder.resource_id,holder.path)
                h.created=h.created or setmetatable({},{__mode="v"})
                h.created[path]=wrapper
                return wrapper
            end
            return holder
        end
        h.resources[path]=resource;h.candidates[path]=holder
        return resource
    end
    h.resource=pair(h.candidate.path,500,h.candidate)
    sdk={find_type_definition=function(n)
        if n==ELEMENT or n==LIST then error("unsupported type lookup") end
        return h.types[n]
    end,
        create_resource=function(name,path)
            check(not h.in_hook,"resource creation must not run in the scene hook")
            check(name=="via.render.TextureResource")
            h.loads=h.loads+1
            if options.resource_error_path==path then error("injected resource load exception") end
            if options.no_resource or options.missing_resource_path==path then return nil end
            local ids={["rise_rehydrated/lut/ColorBoost_010.tex"]=550,
                ["rise_rehydrated/lut/ColorBoost_025.tex"]=600,["rise_rehydrated/lut/ColorBoost_050.tex"]=700,
                ["rise_rehydrated/custom_lut/identity.tex"]=750,["rise_rehydrated/custom_lut/warm.tex"]=800,
                ["rise_rehydrated/custom_lut/night/blue.tex"]=850}
            if not h.resources[path] then check(ids[path],"unexpected LUT resource");pair(path,ids[path]) end
            return h.resources[path]
        end,
        create_instance=function() error("LUT replacement must not create managed instances") end,
        get_primary_camera=function() error("Primary camera write route must never be used") end,
        to_managed_object=function(o) return o end,
        hook=function(_,pre,post)
            if options.no_hook then error("injected hook install failure") end
            h.pre,h.post=pre,post
        end}
    thread={get_hook_storage=function() return h.stack[#h.stack] end}
    if options.no_thread then thread=nil end
    h.cfg={enabled=true,neutral_luts=true,disable_tonemapping=false}
    h.status={hdr="SDR"}
    h.catalog={seen={},observe=function(key,path)
        h.catalog.seen[path]=h.catalog.seen[path] or {};h.catalog.seen[path][key]=true
    end,entries=function()
        local entries={};for path,slots in pairs(h.catalog.seen) do entries[#entries+1]={path=path,slots=slots} end
        return entries
    end}
    local original_io,original_fs=io,fs
    fs={glob=function(_,modifier)
        check(not h.in_hook and modifier=="$natives","file discovery must be outside the scene hook")
        h.scans=h.scans+1;return h.custom_files
    end}
    io={open=function(filename,mode)
        check(not h.in_hook,"file checks must not run in the scene hook")
        local is_custom=filename:find("$natives/STM/rise_rehydrated/custom_lut/",1,true)==1
        check(mode=="rb" and (is_custom or filename:match("^%$natives/STM/rise_rehydrated/lut/ColorBoost_%d+%.tex%.28$")),"unexpected file access")
        h.file_checks[filename]=(h.file_checks[filename] or 0)+1
        if options.open_error then error("injected file open exception") end
        local texture=filename:sub(#"$natives/STM/"+1,-4)
        if options.no_boost_files or options.missing_file_path==texture then return nil end
        if is_custom then
            local bytes=options.custom_bytes or assert(custom_fixtures[texture]);local cursor=0
            return {read=function(_,size)
                if options.read_error then error("injected file read exception") end
                local value=bytes:sub(cursor+1,cursor+size);cursor=cursor+#value
                return #value>0 and value or nil
            end,seek=function(_,whence,offset)
                if whence=="end" then cursor=#bytes+(offset or 0) else check(whence=="set");cursor=offset end
                return cursor
            end,close=function()
                h.file_closes=h.file_closes+1
                if options.close_error then error("injected file close exception") end
            end}
        end
        return {read=function(_,size)
            check(size==4,"preflight should read only the texture signature")
            if options.read_error then error("injected file read exception") end
            return options.bad_header and "bad!" or "TEX\0"
        end,close=function()
            h.file_closes=h.file_closes+1
            if options.close_error then error("injected file close exception") end
        end}
    end}
    if options.no_io then io=nil end
    h.api=module(h.cfg,h.status,function(k,e) h.failures[#h.failures+1]=k..": "..tostring(e) end,h.catalog)
    io,fs=original_io,original_fs
    h.original=function(scene)
        if scene.fields._ApplyEnable==false or scene.fields._Enable==false or scene.fields._ColorCorrectEnable==false then return end
        local color=scene.component and scene.component.color
        if not color then return end
        for i=0,2 do
            local value=scene.fields["_ColorCube"..i]
            if color.fail_restore==i and not h.is_candidate(value) then
                color.cubes[i]=nil
            elseif color.wrong_cube==i and h.is_candidate(value) then
                color.cubes[i]=h.candidate
            elseif color.reject_cube==i and h.is_candidate(value) then
                color.cubes[i]=nil
            elseif color.ignore_cube~=i or not h.is_candidate(value) then color.cubes[i]=value end
            h.engine_writes=h.engine_writes+1
        end
        color.elements={}
        local list=scene.fields._ColorCubeElement
        if list then for i,e in ipairs(list.items) do
            -- Simulate an engine which copies elements rather than returning Lua objects.
            color.elements[i]=h.element(e.handle)
        end end
    end
    h.run=function(scene,before,after)
        h.stack[#h.stack+1]={}
        if h.pre then h.in_hook=true;h.pre({[2]=scene});h.in_hook=false end
        if before then before() end
        h.original(scene)
        if after then after() end
        if h.post then h.in_hook=true;check(h.post(123)==123,"hook return value changed");h.in_hook=false end
        table.remove(h.stack)
    end
    h.on=function(scene) h.api.tick();h.run(scene) end
    h.owned_released=function() check(not h.holder_release_calls,"holder release attempted");for _,o in ipairs(h.owned) do check(o.refs==0,"owned object retained") end end
    return h
end
local function test(name,fn) fn();passed=passed+1;print("PASS LUT: "..name) end

-- Behavior checks -----------------------------------------------------------
test("reset drops fresh LUT holders and balances every native resource pin",function()
    local h=boot({fresh_holders=true})
    h.on(h.scene());check(h.created and h.created[h.candidate.path] and h.resource.adds==1)
    h.api.reset()
    collectgarbage("collect")
    check(h.status.lut.rollback_complete and h.created[h.candidate.path]==nil and h.resource.refs==0 and h.resource.adds==h.resource.releases)
    h.owned_released()
end)

test("a fresh holder from failed preparation stays collectable without explicit release",function()
    local path="rise_rehydrated/lut/ColorBoost_010.tex"
    local h=boot({fresh_holders=true,bad_holder_path=path})
    h.cfg.lut_color_boost=1;h.on(h.scene())
    local resource=h.resources[path]
    collectgarbage("collect")
    check(resource.adds==1 and resource.releases==1 and resource.refs==0 and h.created[path]==nil)
    h.api.reset();collectgarbage("collect")
    check(h.created[h.candidate.path]==nil)
    h.owned_released()
end)

test("off creates no resource and does not modify scene inputs",function()
    local h=boot();h.cfg.neutral_luts=false;h.api.tick();h.run(h.scene())
    check(h.loads==0 and h.source_writes==0 and h.status.lut.message=="Off")
end)
test("LUT discovery waits for replacement to become active",function()
    local h=boot();h.cfg.neutral_luts=false;local scene=h.scene()
    h.api.tick();h.run(scene)
    check(h.source_reads==0 and h.resource_reads==0 and h.path_reads==0 and next(h.catalog.seen)==nil)
    check(h.loads==0 and h.source_writes==0)
    h.cfg.neutral_luts=true;h.api.tick();h.run(scene)
    local found=h.status.lut.detected
    check(#found==3 and found[1].key=="cube0" and found[3].key=="cube2")
    check(found[3].path=="test/three.tex" and h.catalog.seen["test/three.tex"].cube2)
end)

test("inactive LUT replacement skips native discovery while keeping the catalog",function()
    for _,mode in ipairs({"option","master","tone"}) do
        local h=boot();local scene=h.scene();h.on(scene)
        if mode=="option" then h.cfg.neutral_luts=false elseif mode=="master" then h.cfg.enabled=false
        else h.cfg.disable_tonemapping=true end
        h.api.tick();check(h.color.cubes[0]==h.old[1],"pending restoration still runs")
        local reads,resources,paths=h.source_reads,h.resource_reads,h.path_reads
        local entries=#h.catalog.entries()
        for _=1,30 do h.run(scene);h.api.tick() end
        check(h.source_reads==reads and h.resource_reads==resources and h.path_reads==paths,"no queries after restoration")
        check(#h.catalog.entries()==entries and entries>0,"disabling discovery preserves saved history")
        h.cfg.enabled=true;h.cfg.neutral_luts=true;h.status.hdr="SDR";h.cfg.disable_tonemapping=false
        h.api.tick();h.run(scene);check(h.color.cubes[0]==h.candidate,"replacement resumes")
    end
end)
test("manual cube selection replaces only the requested populated slot",function()
    local h=boot();h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false,cube2=false}
    local scene=h.scene();h.on(scene)
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.candidate and h.color.cubes[2]==h.old[3])
    check(h.status.lut.slots==1 and h.status.lut.readback.cube0.selected==false and h.status.lut.readback.cube0.matched)
    h.api.reset();h.owned_released();check(h.color.cubes[1]==h.old[2])
end)

test("empty manual selection keeps vanilla without allocating replacement lists",function()
    local h=boot();h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false,cube1=false,cube2=false}
    local scene=h.scene(nil,{h.element(h.old[1])});local list=scene.fields._ColorCubeElement;h.on(scene)
    check(h.status.lut.slots==0 and h.source_writes==0 and #h.owned==0)
    check(scene.fields._ColorCubeElement==list and h.color.elements[1].handle==h.old[1])
    h.api.reset();h.owned_released()
end)
test("selection changes reapply current scene inputs even when scene updates are paused",function()
    local h=boot();local scene=h.scene();h.on(scene)
    h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false,cube1=false,cube2=true};h.api.tick()
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.old[2] and h.color.cubes[2]==h.candidate)
    check(h.status.lut.slots==1)
    h.cfg.lut_slots.cube2=false;h.api.tick();check(h.status.lut.slots==0 and h.color.cubes[2]==h.old[3])
    h.cfg.lut_all_slots=true;h.api.tick();check(h.status.lut.slots==3 and h.color.cubes[0]==h.candidate)
    h.api.reset();h.owned_released()
end)

test("per-index selection follows new zone resources and new populated slots",function()
    local h=boot();h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube1=false}
    local scene=h.scene();h.on(scene)
    local newer=h.holder(799,"new/zone.tex");scene.fields._ColorCube1=newer
    scene.fields._ColorCubeElement=h.list({h.element(newer)});h.run(scene)
    check(h.color.cubes[1]==newer and h.color.elements[1].handle==newer)
    check(h.status.lut.detected[2].path=="new/zone.tex")
    h.api.reset();h.owned_released();check(h.color.elements[1].handle==newer)
end)
test("same slot uses independent path rules as the zone or time resource changes",function()
    local h=boot();local scene=h.scene();local day,night="stage/m31/lut/day.tex","stage/m31/lut/night.tex"
    h.old[1].path=day;local other=h.holder(850,night)
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={[day]="vanilla",[night]="neutral"};h.on(scene)
    check(h.color.cubes[0]==h.old[1] and not h.status.lut.readback.cube0.selected)
    scene.fields._ColorCube0=other;h.run(scene)
    check(h.color.cubes[0]==h.candidate and h.status.lut.readback.cube0.selected)
    check(h.catalog.seen[day].cube0 and h.catalog.seen[night].cube0)
    h.api.reset();check(h.color.cubes[0]==other)
end)
test("path overrides take priority over slot choices and apply to every use of that texture",function()
    local h=boot();local scene=h.scene(nil,{h.element(h.old[1]),h.element(h.old[2])})
    h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false,cube1=true,cube2=false}
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="neutral",[h.old[2].path]="vanilla"};h.on(scene)
    check(h.color.cubes[0]==h.candidate and h.color.cubes[1]==h.old[2] and h.color.cubes[2]==h.old[3])
    check(h.color.elements[1].handle==h.old[1] and h.color.elements[2].handle==h.old[2])
    h.api.reset();h.owned_released()
end)
test("path rule changes and the advanced toggle reapply paused scenes",function()
    local h=boot();local scene=h.scene();h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="vanilla"};h.on(scene)
    check(h.color.cubes[0]==h.old[1])
    h.cfg.lut_rules[h.old[1].path]="neutral";h.api.tick();check(h.color.cubes[0]==h.candidate)
    h.cfg.lut_rules[h.old[1].path]="vanilla";h.api.tick();check(h.color.cubes[0]==h.old[1])
    h.cfg.lut_path_rules=false;h.api.tick();check(h.color.cubes[0]==h.candidate)
    h.cfg.lut_path_rules=true;h.api.tick();check(h.color.cubes[0]==h.old[1])
    h.api.reset()
end)
test("advanced selection normalizes actual resource paths and preserves unknown resources",function()
    local h=boot();local scene=h.scene();h.old[1].path="Natives\\STM\\STAGE\\M31\\LUT\\DAY.tex.28"
    h.old[2].path="Unknown";h.cfg.lut_path_rules=true
    h.cfg.lut_rules={["stage/m31/lut/day.tex"]="vanilla"};h.on(scene)
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.old[2] and h.color.cubes[2]==h.candidate)
    h.api.reset()
    local n=boot({missing_method="get_ResourcePath"});n.cfg.lut_path_rules=true;n.on(n.scene())
    check(n.api.paths==false and n.status.lut.slots==0 and n.source_writes==0)
end)
test("color boost reuses each resource and retains vanilla texture rules",function()
    local h=boot();local scene=h.scene(nil,{h.element(h.old[2])})
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="vanilla"};h.on(scene)
    local paths={"rise_rehydrated/lut/ColorBoost_010.tex","rise_rehydrated/lut/ColorBoost_025.tex","rise_rehydrated/lut/ColorBoost_050.tex"}
    for i,path in ipairs(paths) do
        h.cfg.lut_color_boost=i;h.api.tick()
        check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.candidates[path])
        check(h.color.elements[1].handle==h.old[2] and h.status.lut.readback.cube1.matched)
    end
    h.cfg.lut_color_boost=0;h.api.tick();check(h.color.cubes[1]==h.candidate and h.loads==4)
    h.cfg.neutral_luts=false;h.api.tick();check(h.color.cubes[1]==h.old[2]);h.owned_released()
    h.api.reset()
    for path,resource in pairs(h.resources) do check(resource.refs==0) end
end)
test("missing global boost resource uses Neutral and keeps the requested grade",function()
    local path="rise_rehydrated/lut/ColorBoost_010.tex"
    local h=boot({missing_resource_path=path});local scene=h.scene();h.on(scene)
    h.cfg.lut_color_boost=1;h.api.tick();h.api.tick()
    check(not h.status.lut.error and #h.failures==0 and h.color.cubes[0]==h.candidate and h.resource.refs==1)
    check(h.cfg.lut_color_boost==1 and h.status.lut.fallbacks.boost_subtle)
    check(h.status.lut.readback.cube0.requested_replacement=="boost_subtle" and h.status.lut.readback.cube0.replacement=="neutral")
    h.api.reset();check(h.resource.refs==0)
end)
test("selection before preparation cannot label the previous replacement as a new one",function()
    local h=boot();local scene=h.scene();h.on(scene)
    h.cfg.lut_color_boost=1;h.run(scene)
    check(h.color.cubes[0]==h.old[1],"unprepared replacement should leave vanilla this call")
    h.api.tick()
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_010.tex"])
    h.api.reset()
end)
test("pending contexts keep their own replacement when a nested call switches color",function()
    local h=boot();local outer=h.scene();local other=h.make_color();local inner=h.scene(other);h.api.tick()
    h.run(outer,function() h.cfg.lut_color_boost=1;h.api.tick();h.run(inner) end)
    check(h.color.cubes[0]==h.candidate and other.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_010.tex"])
    check(#h.failures==0 and outer.fields._ColorCube0==h.old[1])
    h.api.reset();check(h.resource.refs==0)
end)
test("candidate is validated without applying to a camera in tick",function()
    local h=boot();h.api.tick();h.api.tick()
    check(h.loads==1 and h.source_writes==0 and h.engine_writes==0 and h.status.lut.applications==0)
    check(h.status.lut.candidate_holder_resource==h.status.lut.candidate_resource)
end)
test("engine consumes temporary scene holders; originals and grading are intact",function()
    local h=boot();local scene=h.scene();h.on(scene)
    for i=0,2 do check(h.color.cubes[i]==h.candidate and scene.fields["_ColorCube"..i]==h.old[i+1]) end
    check(h.color.enabled and h.color.blend==.4 and h.color.linear_count==2)
    check(h.status.lut.slots==3 and h.status.lut.applications==1 and #h.failures==0)
end)
test("copied holder readback compares resource pointers without native equality",function()
    local h=boot({copy_holder_getters=true});local scene=h.scene();h.on(scene)
    check(h.status.lut.readback.cube0.matched and not h.status.lut.readback.cube0.same_holder)
    h.cfg.neutral_luts=false;h.api.tick()
    check(h.color.cubes[0]==h.old[1] and h.status.lut.restoration.cube0.matched and #h.failures==0)
end)

test("nil native readback triggers verified rollback instead of false success",function()
    local h=boot();local scene=h.scene();h.color.reject_cube=0;h.on(scene)
    local report=h.status.lut
    check(report.applications==0 and report.readback.cube0.actual=="nil" and not report.readback.cube0.matched)
    check(report.apply_error and report.rollback_complete and report.restoration.cube0.matched)
    check(h.color.cubes[0]==h.old[1] and scene.fields._ColorCube0==h.old[1])
    local writes=h.source_writes;h.api.tick();check(h.source_writes==writes)
    check(report.readback.cube0.actual=="nil","failure snapshot was erased")
end)
test("partial success followed by a nil slot rolls back every touched cube",function()
    local h=boot();h.color.reject_cube=1;h.on(h.scene())
    check(h.status.lut.readback.cube0.matched and not h.status.lut.readback.cube1.matched)
    for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
    check(h.status.lut.rollback_complete and h.status.lut.applications==0)
end)
test("identical paths do not conceal rejected resources",function()
    local h=boot();h.old[1].path=h.candidate.path;h.color.ignore_cube=0;h.on(h.scene())
    check(not h.status.lut.readback.cube0.matched and h.status.lut.rollback_complete)
    check(h.status.lut.readback.cube0.actual_resource=="201")
end)
test("no populated slots never increments successful applications",function()
    local h=boot();local scene=h.scene()
    for i=0,2 do scene.fields["_ColorCube"..i]=nil end
    h.on(scene);check(h.status.lut.applications==0 and h.status.lut.slots==0 and h.source_writes==0)
end)
test("empty managed holders are skipped until the game supplies a texture",function()
    local h=boot();local scene=h.scene()
    scene.fields._ColorCube0=h.holder(0,"test/pending.tex")
    scene.fields._ColorCube1=nil;scene.fields._ColorCube2=nil
    h.on(scene);check(h.status.lut.applications==0 and h.source_writes==0 and #h.failures==0)
    scene.fields._ColorCube0=h.old[1];h.run(scene)
    check(h.status.lut.slots==1 and h.status.lut.applications==1)
    scene.fields._ColorCube0=h.holder(0,"test/cleared.tex");h.cfg.neutral_luts=false;h.api.tick()
    check(h.status.lut.restoration.cube0.matched and #h.failures==0)
end)
test("master, option and tonemapping bypass restore and can resume",function()
    for _,mode in ipairs({"master","option","tone"}) do
        local h=boot();local scene=h.scene();h.on(scene)
        if mode=="master" then h.cfg.enabled=false elseif mode=="option" then h.cfg.neutral_luts=false
        else h.cfg.disable_tonemapping=true end
        h.api.tick();check(h.color.cubes[0]==h.old[1])
        h.cfg.enabled=true;h.cfg.neutral_luts=true;h.status.hdr="SDR";h.cfg.disable_tonemapping=false
        h.api.tick();h.run(scene);check(h.color.cubes[0]==h.candidate)
    end
end)
test("scene changes restore current inputs instead of stale baselines",function()
    local h=boot();local scene=h.scene();h.on(scene)
    local fresh=h.holder(800,"test/new-scene.tex");scene.fields._ColorCube0=fresh
    h.run(scene);h.cfg.neutral_luts=false;h.api.tick()
    check(h.color.cubes[0]==fresh and #h.failures==0)
end)
test("new source fields written during the original method are preserved",function()
    local h=boot();local scene=h.scene();h.api.tick()
    local fresh=h.holder(810,"test/external.tex")
    h.run(scene,nil,function() scene.fields._ColorCube0=fresh end)
    check(scene.fields._ColorCube0==fresh)
    h.cfg.neutral_luts=false;h.api.tick();check(h.color.cubes[0]==fresh)
end)
test("nested hooks for different scenes and the same source do not lose backups",function()
    local h=boot();local outer=h.scene();local other=h.make_color();local inner=h.scene(other)
    h.api.tick();h.run(outer,function() h.run(inner);h.run(outer) end)
    check(outer.fields._ColorCube0==h.old[1] and inner.fields._ColorCube0==h.old[1])
    check(other.cubes[0]==h.candidate and h.color.cubes[0]==h.candidate)
    h.api.reset();check(other.cubes[0]==h.old[1] and h.color.cubes[0]==h.old[1] and h.resource.refs==0)
end)
test("wrong objects and disabled scene application are not patched",function()
    local h=boot();h.api.tick();local scene=h.scene();scene.type_name="via.render.LDRColorCorrect"
    h.run(scene);scene.type_name=nil;scene.fields._ApplyEnable=false;h.run(scene)
    scene.fields._ApplyEnable=true;scene.fields._ColorCorrectEnable=false;h.run(scene)
    check(h.source_writes==0 and h.status.lut.applications==0)
end)


test("managed assignment exceptions restore partial writes including nil",function()
    for _,clear in ipairs({false,true}) do
        local h=boot({clear_failed_write=clear});local scene=h.scene();scene.fail_write="_ColorCube1";h.on(scene)
        for i=0,2 do check(scene.fields["_ColorCube"..i]==h.old[i+1] and h.color.cubes[i]==h.old[i+1]) end
        check(h.status.lut.applications==0 and h.status.lut.rollback_complete and #h.failures>0)
    end
end)
test("rollback failure reports incomplete and retains resource until verified retry",function()
    local h=boot();local scene=h.scene();h.color.reject_cube=0;h.color.fail_restore=0;h.on(scene)
    check(h.status.lut.rollback_complete==false and not h.status.lut.restoration.cube0.matched)
    h.api.reset();check(h.resource.refs==1 and h.candidate.refs==1 and h.color.cubes[0]==nil)
    h.color.fail_restore=nil;h.api.reset()
    check(h.status.lut.rollback_complete and h.resource.refs==0 and h.color.cubes[0]==h.old[1])
end)
test("source restore failures keep originals and retry before engine replay",function()
    local h=boot();local scene=h.scene();scene.fail_restore="_ColorCube0";h.on(scene)
    check(h.status.lut.rollback_complete==false and scene.fields._ColorCube0==h.candidate)
    h.api.reset();check(h.resource.refs==1)
    scene.fail_restore=nil;h.api.reset()
    check(scene.fields._ColorCube0==h.old[1] and h.color.cubes[0]==h.old[1] and h.resource.refs==0)
end)
test("unavailable APIs, wrong holder layout and invalid resource fail without scene writes",function()
    for _,options in ipairs({{missing_method="get_ColorCube1"},
        {missing_field="_ColorCube1"},{no_thread=true},{no_hook=true},{holder_size=32},{candidate_id=0},
        {candidate_id=501},{no_resource=true},{no_holder=true}}) do
        local h=boot(options);h.api.tick();h.api.tick();h.run(h.scene())
        check(h.source_writes==0 and h.color.cubes[0]==h.old[1])
        if options.no_holder or options.candidate_id then check(h.resource.refs==0) end
    end
end)
test("resource errors and native rejection can be retried by toggling explicitly",function()
    for _,mode in ipairs({"load","native"}) do
        local options={no_resource=mode=="load"};local h=boot(options);local scene=h.scene()
        if mode=="native" then h.color.reject_cube=0 end
        h.on(scene);options.no_resource=false;h.color.reject_cube=nil
        h.cfg.neutral_luts=false;h.api.tick();h.cfg.neutral_luts=true;h.api.tick();h.run(scene)
        check(h.color.cubes[0]==h.candidate and not h.status.lut.apply_error)
    end
end)
test("reset in the original call defers release until the post hook restores",function()
    local h=boot();local scene=h.scene();h.api.tick()
    h.run(scene,function() h.api.reset();check(h.resource.refs==1) end)
    check(scene.fields._ColorCube0==h.old[1] and h.color.cubes[0]==h.old[1] and h.resource.refs==0)
end)


test("stale correctors are restored before their replacement objects are freed",function()
    local h=boot();local scene=h.scene();h.on(scene)
    for _=1,121 do h.api.tick() end
    check(h.color.cubes[0]==h.old[1] and h.replays==1)
end)
test("selection changes do not replay a source onto a different corrector",function()
    local h=boot();local scene=h.scene();h.on(scene)
    local newer=h.make_color();scene.component.color=newer
    h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false};h.api.tick()
    check(h.replays==0 and h.status.lut.applications==1 and #h.failures>0)
    check(newer.cubes[0]==h.old[1])
    scene.component.color=h.color;h.api.tick()
    check(h.replays==1 and h.color.cubes[0]==h.old[1])
    h.api.reset();h.owned_released()
end)

test("changed scene ownership prevents a false successful restore",function()
    local h=boot();local scene=h.scene();h.on(scene);scene.component.color=h.make_color();h.api.reset()
    check(not h.status.lut.rollback_complete and h.resource.refs==1)
    scene.component.color=h.color;h.api.reset();check(h.resource.refs==0)
end)
test("cached field definitions read fresh managed sources and restore each texture",function()
    local h=boot();local scene=h.scene();h.on(scene)
    for _=1,100 do h.run(scene) end
    check(h.source_lookups==0 and h.source_reads>0,"field metadata should be resolved once, not scene values")
    local fresh=h.holder(901,"stage/m31/new_night.tex");scene.fields._ColorCube0=fresh
    h.run(scene);check(scene.fields._ColorCube0==fresh and h.color.cubes[0]==h.candidate)
    h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false};h.api.tick()
    check(h.color.cubes[0]==fresh and h.color.cubes[1]==h.candidate)
    h.api.reset();check(h.color.cubes[0]==fresh and h.color.cubes[1]==h.old[2])
    check(h.resource.refs==0 and #h.failures==0)
end)

test("one scene mixes neutral, vanilla and medium while retaining the global strong resource",function()
    local h=boot();local scene=h.scene()
    h.cfg.lut_color_boost=3;h.cfg.lut_path_rules=true;h.cfg.lut_all_slots=false
    h.cfg.lut_slots={cube0=false,cube1=false,cube2=false}
    h.cfg.lut_rules={[h.old[1].path]="boost_medium",[h.old[2].path]="neutral",[h.old[3].path]="vanilla"}
    h.on(scene)
    local medium=h.candidates["rise_rehydrated/lut/ColorBoost_025.tex"]
    check(h.color.cubes[0]==medium and h.color.cubes[1]==h.candidate and h.color.cubes[2]==h.old[3])
    check(h.loads==3 and h.status.lut.slots==2 and #h.failures==0)
    check(h.color.enabled and h.color.blend==.4 and h.color.linear_count==2)
    h.cfg.neutral_luts=false;h.api.tick();check(h.color.cubes[0]==h.old[1])
    h.api.reset();for path,r in pairs(h.resources) do check(r.refs==0) end
end)

test("all three boost grades and explicit neutral have independent verified resources",function()
    local h=boot({copy_holder_getters=true});local scene=h.scene()
    h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[h.old[1].path]="boost_subtle",[h.old[2].path]="boost_medium",[h.old[3].path]="boost_strong"}
    h.on(scene)
    for i,id in ipairs({"boost_subtle","boost_medium","boost_strong"}) do
        check(h.status.lut.readback["cube"..(i-1)].replacement==id)
        check(h.status.lut.readback["cube"..(i-1)].matched)
    end
    h.cfg.lut_rules[h.old[2].path]="neutral";h.api.tick()
    check(h.status.lut.readback.cube1.replacement=="neutral" and h.status.lut.readback.cube1.matched)
    check(h.loads==4 and h.status.lut.slots==3 and #h.failures==0)
    h.api.reset();for path,r in pairs(h.resources) do check(r.refs==0) end
end)

test("Global replacement inherits slot selection and color while explicit grades stay fixed",function()
    local h=boot();local scene=h.scene()
    h.cfg.lut_color_boost=1;h.cfg.lut_path_rules=true;h.cfg.lut_all_slots=false
    h.cfg.lut_slots={cube0=true,cube1=false,cube2=false}
    h.cfg.lut_rules={[h.old[2].path]="neutral",[h.old[3].path]="boost_medium"}
    h.on(scene)
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_010.tex"] and h.color.cubes[1]==h.candidate)
    local medium=h.color.cubes[2]
    h.cfg.lut_slots.cube0=false;h.api.tick();check(h.color.cubes[0]==h.old[1] and h.status.lut.slots==2)
    h.cfg.lut_color_boost=3;h.api.tick()
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.candidate and h.color.cubes[2]==medium)
    h.cfg.lut_slots.cube0=true;h.api.tick()
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_050.tex"])
    check(h.color.cubes[1]==h.candidate and h.color.cubes[2]==medium and h.status.lut.slots==3)
    h.cfg.lut_slots.cube0=false;h.cfg.lut_path_rules=false;h.api.tick()
    for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
    check(h.cfg.lut_rules[h.old[3].path]=="boost_medium","suspending rules must preserve their choices")
    h.cfg.lut_path_rules=true;h.api.tick();check(h.color.cubes[2]==medium and #h.failures==0)
    check(h.color.cubes[0]==h.old[1] and h.status.lut.slots==2)
    h.cfg.lut_all_slots=true;h.api.tick()
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_050.tex"] and h.color.cubes[2]==medium)
    h.api.reset()
end)

test("Global replacement respects different selections for the same path in different slots",function()
    local h=boot();local scene=h.scene();scene.fields._ColorCube1=h.old[1]
    h.cfg.lut_color_boost=1;h.cfg.lut_path_rules=true;h.cfg.lut_all_slots=false
    h.cfg.lut_slots={cube0=false,cube1=true,cube2=false};h.cfg.lut_rules={}
    h.on(scene);local subtle=h.candidates["rise_rehydrated/lut/ColorBoost_010.tex"]
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==subtle and h.status.lut.slots==1)
    h.cfg.lut_slots.cube0=true;h.cfg.lut_slots.cube1=false;h.api.tick()
    check(h.color.cubes[0]==subtle and h.color.cubes[1]==h.old[1] and h.status.lut.slots==1)
    check(h.status.lut.readback.cube0.matched and h.status.lut.readback.cube1.matched and #h.failures==0)
    h.api.reset();check(h.color.cubes[0]==h.old[1] and h.resource.refs==0)
end)

test("zone changes in ColorCube0 choose medium, neutral and vanilla by actual path",function()
    local h=boot();local day=h.old[1];day.path="stage/m31/day.tex"
    local night=h.holder(851,"stage/m31/night.tex");local event=h.holder(852,"stage/m31/event.tex")
    local scene=h.scene();h.cfg.lut_color_boost=3;h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[day.path]="boost_medium",[night.path]="neutral",[event.path]="vanilla"}
    h.on(scene);local medium=h.candidates["rise_rehydrated/lut/ColorBoost_025.tex"]
    check(h.color.cubes[0]==medium)
    scene.fields._ColorCube0=night;h.run(scene);check(h.color.cubes[0]==h.candidate)
    scene.fields._ColorCube0=event;h.run(scene);check(h.color.cubes[0]==event)
    scene.fields._ColorCube0=day;h.run(scene);check(h.color.cubes[0]==medium)
    check(h.catalog.seen[day.path].cube0 and h.catalog.seen[night.path].cube0 and h.catalog.seen[event.path].cube0)
    h.api.reset();check(h.color.cubes[0]==day and #h.failures==0)
end)

test("unprepared path changes leave vanilla before tick instead of using an old candidate",function()
    local h=boot();local scene=h.scene();h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[h.old[1].path]="boost_subtle"};h.on(scene)
    h.cfg.lut_rules[h.old[1].path]="boost_medium";h.run(scene)
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.old[2] and h.loads==2)
    h.api.tick();check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_025.tex"] and h.loads==3)
    check(h.status.lut.readback.cube0.replacement=="boost_medium" and #h.failures==0)
    h.api.reset()
end)

test("missing per-path candidates fall back individually without stopping other grades",function()
    local strong="rise_rehydrated/lut/ColorBoost_050.tex"
    local h=boot({missing_resource_path=strong});local scene=h.scene();h.on(scene)
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="boost_medium",[h.old[2].path]="boost_strong"}
    h.api.tick();h.api.tick()
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_025.tex"] and h.color.cubes[1]==h.candidate)
    check(h.color.cubes[2]==h.candidate and not h.status.lut.error and #h.failures==0)
    check(h.cfg.lut_rules[h.old[2].path]=="boost_strong" and h.status.lut.fallbacks.boost_strong)
    h.api.reset();for path,r in pairs(h.resources) do check(r.refs==0) end
end)

test("mixed candidate field failures restore every previous assignment including a cleared field",function()
    for _,clear in ipairs({false,true}) do
        local h=boot({clear_failed_write=clear});local scene=h.scene();scene.fail_write="_ColorCube1"
        h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="boost_subtle",[h.old[2].path]="boost_medium"}
        h.on(scene)
        for i=0,2 do check(scene.fields["_ColorCube"..i]==h.old[i+1] and h.color.cubes[i]==h.old[i+1]) end
        check(h.status.lut.applications==0 and h.status.lut.rollback_complete and #h.failures>0)
        h.api.reset();for path,r in pairs(h.resources) do check(r.refs==0) end
    end
end)

test("native verification rejects the global resource when a path requested a different grade",function()
    local h=boot();local scene=h.scene(nil,{h.element(h.old[1])});h.color.wrong_cube=1
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="boost_subtle",[h.old[2].path]="boost_medium"}
    h.on(scene)
    check(h.status.lut.readback.cube0.matched and not h.status.lut.readback.cube1.matched)
    check(h.status.lut.readback.cube1.expected_resource=="600" and h.status.lut.readback.cube1.actual_resource=="500")
    check(h.status.lut.rollback_complete and h.color.cubes[0]==h.old[1] and h.color.elements[1].handle==h.old[1])
    h.owned_released();h.api.reset()
end)

test("nested calls capture their per-target candidates before later rules change",function()
    local h=boot();local outer=h.scene(nil,{h.element(h.old[1])});local other=h.make_color();local inner=h.scene(other)
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="boost_subtle"};h.api.tick()
    h.run(outer,function()
        h.cfg.lut_rules[h.old[1].path]="boost_strong";h.api.tick();h.run(inner)
    end)
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_010.tex"])
    check(h.color.elements[1].handle==h.old[1])
    check(other.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_050.tex"] and #h.failures==0)
    h.api.tick();check(h.color.cubes[0]==other.cubes[0] and h.status.lut.readback.cube0.matched)
    h.api.reset();h.owned_released()
    for path,r in pairs(h.resources) do check(r.refs==0) end
end)

test("reset in a mixed application retains every texture until the post hook restores",function()
    local h=boot();local scene=h.scene(nil,{h.element(h.old[1])})
    h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[h.old[1].path]="boost_subtle",[h.old[2].path]="boost_medium",[h.old[3].path]="boost_strong"}
    h.api.tick();check(h.loads==4)
    h.run(scene,function()
        h.api.reset();for path,r in pairs(h.resources) do check(r.refs==1 and h.candidates[path].refs==1) end
    end)
    for i=0,2 do check(scene.fields["_ColorCube"..i]==h.old[i+1] and h.color.cubes[i]==h.old[i+1]) end
    check(h.color.elements[1].handle==h.old[1] and h.status.lut.rollback_complete)
    h.owned_released();for path,r in pairs(h.resources) do check(r.refs==0) end
end)

test("incomplete mixed restoration retains all candidates until verified retry",function()
    local h=boot();local scene=h.scene(nil,{h.element(h.old[3])})
    h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[h.old[1].path]="boost_subtle",[h.old[2].path]="boost_medium",[h.old[3].path]="boost_strong"}
    h.on(scene);h.color.fail_restore=1;h.api.reset()
    check(not h.status.lut.rollback_complete)
    for path,r in pairs(h.resources) do check(r.refs==1 and h.candidates[path].refs==1) end
    h.color.fail_restore=nil;h.api.reset();check(h.status.lut.rollback_complete)
    h.owned_released();for path,r in pairs(h.resources) do check(r.refs==0) end
end)
test("missing natives files never reach the native loader and use one owned Neutral pair",function()
    local h=boot({no_boost_files=true});local scene=h.scene(nil,{h.element(h.old[1]),h.element(h.old[2])})
    h.cfg.lut_path_rules=true;h.cfg.lut_color_boost=3
    h.cfg.lut_rules={[h.old[1].path]="boost_subtle",[h.old[2].path]="boost_medium"}
    h.on(scene)
    for i=0,2 do check(h.color.cubes[i]==h.candidate) end
    for i,element in ipairs(h.color.elements) do check(element.handle==h.old[i]) end
    check(h.loads==1 and h.file_closes==0 and #h.failures==0 and not h.status.lut.error)
    check(h.cfg.lut_color_boost==3 and h.cfg.lut_rules[h.old[2].path]=="boost_medium")
    h.api.reset();h.owned_released();check(h.resource.refs==0)
    for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
end)

test("Follow global fallback still respects slot selection and Vanilla or Neutral overrides",function()
    for _,grade in ipairs({0,1,2,3}) do
        local h=boot({no_boost_files=true});local scene=h.scene(nil,{h.element(h.old[2])})
        h.cfg.lut_color_boost=grade;h.cfg.lut_path_rules=true;h.cfg.lut_all_slots=false
        h.cfg.lut_slots={cube2=false}
        h.cfg.lut_rules={[h.old[1].path]="vanilla"}
        h.on(scene)
        check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.candidate and h.color.cubes[2]==h.old[3])
        check(h.color.elements[1].handle==h.old[2] and h.loads==1 and #h.failures==0)
        local cube=h.status.lut.readback.cube1
        check(cube.replacement=="neutral" and cube.requested_replacement==({"neutral","boost_subtle","boost_medium","boost_strong"})[grade+1])
        if grade==0 then check(next(h.file_checks)==nil and next(h.status.lut.fallbacks)==nil) end
        h.cfg.lut_rules[h.old[2].path]="neutral";h.api.tick()
        check(h.color.elements[1].handle==h.old[2],"unsupported engine elements remain unchanged")
        h.api.reset();check(h.resource.refs==0)
    end
end)

test("fallback file checks are cached and explicit retry picks up a corrected installation",function()
    local options={no_boost_files=true};local h=boot(options);local scene=h.scene()
    h.cfg.lut_color_boost=2;h.on(scene)
    local filename="$natives/STM/rise_rehydrated/lut/ColorBoost_025.tex.28"
    for _=1,30 do h.api.tick();h.run(scene) end
    check(h.file_checks[filename]==1 and h.loads==1 and h.color.cubes[0]==h.candidate)
    options.no_boost_files=false
    h.cfg.neutral_luts=false;h.api.tick();check(h.color.cubes[0]==h.old[1])
    h.cfg.neutral_luts=true;h.on(scene)
    check(h.file_checks[filename]==2 and h.file_closes==1 and h.loads==2)
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_025.tex"] and next(h.status.lut.fallbacks)==nil)
    check(h.cfg.lut_color_boost==2 and #h.failures==0)
    h.api.reset();for path,r in pairs(h.resources) do check(r.refs==0) end
end)

test("unreadable or invalid supplied files use Neutral and always close opened files",function()
    for _,options in ipairs({{no_io=true},{open_error=true},{read_error=true},{close_error=true},{bad_header=true}}) do
        local h=boot(options);h.cfg.lut_color_boost=1;h.on(h.scene())
        check(h.color.cubes[0]==h.candidate and h.loads==1 and h.status.lut.fallbacks.boost_subtle and #h.failures==0)
        if options.read_error or options.close_error or options.bad_header then check(h.file_closes==1) end
        h.api.reset();check(h.resource.refs==0)
    end
end)

test("failed boost resource or holder validation cleans up before using Neutral",function()
    local path="rise_rehydrated/lut/ColorBoost_010.tex"
    for _,options in ipairs({{resource_error_path=path},{no_holder_path=path},{bad_holder_path=path}}) do
        local h=boot(options);h.cfg.lut_color_boost=1;h.on(h.scene())
        check(h.color.cubes[0]==h.candidate and #h.failures==0 and h.status.lut.fallbacks.boost_subtle)
        local failed=h.resources[path]
        if failed then check(failed.refs==0,"failed candidate leaked a reference") end
        h.api.reset();check(h.resource.refs==0)
    end
end)

test("an unavailable Neutral fallback fails safely before any scene write",function()
    local h=boot({no_boost_files=true,missing_resource_path="systems/rendering/ColorCubeLinear.tex"})
    h.cfg.lut_color_boost=3;h.on(h.scene());h.api.tick()
    check(h.source_writes==0 and h.color.cubes[0]==h.old[1] and #h.failures==1 and h.status.lut.error)
    check(h.cfg.lut_color_boost==3 and h.loads==1)
    h.api.reset();check(h.resource.refs==0)
end)

test("fallback references survive reset during an application until verified restoration",function()
    local h=boot({no_boost_files=true});local scene=h.scene(nil,{h.element(h.old[1])})
    h.cfg.lut_path_rules=true;h.cfg.lut_color_boost=1;h.cfg.lut_rules={[h.old[2].path]="boost_strong"}
    h.api.tick()
    h.run(scene,function() h.api.reset();check(h.resource.refs==1 and h.candidate.refs==1) end)
    for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
    check(h.resource.refs==0 and h.status.lut.rollback_complete)
    h.owned_released()
end)

test("fallback restoration failure retains Neutral until a successful retry",function()
    local h=boot({no_boost_files=true});local scene=h.scene();h.cfg.lut_color_boost=3;h.on(scene)
    h.color.fail_restore=1;h.api.reset()
    check(not h.status.lut.rollback_complete and h.resource.refs==1 and h.candidate.refs==1)
    h.color.fail_restore=nil;h.api.reset()
    check(h.status.lut.rollback_complete and h.resource.refs==0)
end)
test("Neutral and every Color boost apply and restore in HDR or unknown display mode",function()
    local paths={"systems/rendering/ColorCubeLinear.tex","rise_rehydrated/lut/ColorBoost_010.tex",
        "rise_rehydrated/lut/ColorBoost_025.tex","rise_rehydrated/lut/ColorBoost_050.tex"}
    for _,output in ipairs({"HDR","Unknown"}) do for grade=0,3 do
        local h=boot();local scene=h.scene(nil,{h.element(h.old[1])})
        h.status.hdr=output;h.cfg.lut_color_boost=grade;h.on(scene)
        local candidate=h.candidates[paths[grade+1]]
        check(candidate and h.status.lut.slots==3 and #h.failures==0)
        for i=0,2 do
            check(h.color.cubes[i]==candidate and scene.fields["_ColorCube"..i]==h.old[i+1])
        end
        check(h.color.elements[1].handle==h.old[1] and h.color.blend==.4 and h.color.linear_count==2)
        h.api.reset();h.owned_released()
        for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
        check(h.color.elements[1].handle==h.old[1] and h.status.lut.rollback_complete)
        for path,r in pairs(h.resources) do check(r.refs==0) end
    end end
end)

test("display transitions preserve applied LUTs without discovery or resource reload",function()
    local h=boot();local scene=h.scene();h.cfg.lut_color_boost=2;h.on(scene)
    local candidate=h.color.cubes[0];local loads,replays=h.loads,h.replays
    local source,resource,path=h.source_reads,h.resource_reads,h.path_reads
    for _,output in ipairs({"HDR","Unknown","SDR","HDR"}) do
        h.status.hdr=output
        for _=1,10 do h.api.tick() end
        check(h.color.cubes[0]==candidate and h.status.lut.slots==3)
        check(h.loads==loads and h.replays==replays,"a display change must not reload or reapply a grade")
        check(h.source_reads==source and h.resource_reads==resource and h.path_reads==path)
    end
    h.cfg.neutral_luts=false;h.api.tick();check(h.color.cubes[0]==h.old[1])
    h.api.reset();check(#h.failures==0)
end)

test("HDR path choices keep Vanilla and Neutral independent of the global grade",function()
    local h=boot();local scene=h.scene();h.status.hdr="HDR"
    h.cfg.lut_color_boost=3;h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[h.old[1].path]="vanilla",[h.old[2].path]="neutral"}
    h.on(scene)
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.candidate)
    check(h.color.cubes[2]==h.candidates["rise_rehydrated/lut/ColorBoost_050.tex"])
    local fresh=h.holder(801,"stage/m31/night.tex");scene.fields._ColorCube0=fresh
    h.cfg.lut_rules[fresh.path]="boost_medium";h.api.tick();h.run(scene)
    check(h.color.cubes[0]==h.candidates["rise_rehydrated/lut/ColorBoost_025.tex"])
    h.api.reset();check(h.color.cubes[0]==fresh and h.color.cubes[1]==h.old[2] and #h.failures==0)
end)

test("HDR unavailable Color boost falls back to Neutral while preserving requested choices",function()
    local h=boot({no_boost_files=true});local scene=h.scene();h.status.hdr="HDR"
    h.cfg.lut_color_boost=3;h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[h.old[1].path]="vanilla",[h.old[2].path]="boost_medium"}
    h.on(scene)
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.candidate and h.color.cubes[2]==h.candidate)
    check(h.cfg.lut_color_boost==3 and h.cfg.lut_rules[h.old[2].path]=="boost_medium")
    check(h.status.lut.fallbacks.boost_strong and h.status.lut.fallbacks.boost_medium and h.loads==1)
    for _=1,30 do h.run(scene);h.api.tick() end
    for _,calls in pairs(h.file_checks) do check(calls==1,"missing files must not be checked in each frame") end
    h.api.reset();check(h.resource.refs==0 and #h.failures==0)
end)

test("disabled HDR replacement restores once and skips subsequent native queries",function()
    for _,mode in ipairs({"master","option","tone"}) do
        local h=boot();local scene=h.scene();h.status.hdr="HDR";h.on(scene)
        if mode=="master" then h.cfg.enabled=false elseif mode=="option" then h.cfg.neutral_luts=false
        else h.cfg.disable_tonemapping=true end
        h.api.tick();check(h.color.cubes[0]==h.old[1])
        local source,resource,path=h.source_reads,h.resource_reads,h.path_reads
        for _=1,30 do h.run(scene);h.api.tick() end
        check(h.source_reads==source and h.resource_reads==resource and h.path_reads==path)
        h.api.reset();check(h.resource.refs==0 and #h.failures==0)
    end
end)
test("custom replacements apply, preserve vanilla scene inputs and restore in SDR and HDR",function()
    for _,output in ipairs({"SDR","HDR","Unknown"}) do
        for _,relative in ipairs({"identity.tex","warm.tex","night/blue.tex"}) do
            local h=boot();h.cfg.lut_custom="custom:"..relative;h.status.hdr=output
            local scene=h.scene(nil,{h.element(h.old[1])});h.on(scene)
            local path="rise_rehydrated/custom_lut/"..relative;local candidate=h.candidates[path]
            check(candidate and h.status.lut.candidate==path and h.status.lut.slots==3)
            for i=0,2 do check(h.color.cubes[i]==candidate and scene.fields["_ColorCube"..i]==h.old[i+1]) end
            check(h.color.elements[1].handle==h.old[1] and next(h.status.lut.fallbacks)==nil)
            for _=1,30 do h.api.tick();h.run(scene) end
            check(h.scans==1 and h.loads==1 and h.file_closes==1 and #h.failures==0)
            for _,n in pairs(h.file_checks) do check(n==1) end
            h.api.reset();h.owned_released()
            for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
            check(h.color.elements[1].handle==h.old[1] and h.status.lut.rollback_complete)
            for name,resource in pairs(h.resources) do check(resource.refs==0) end
        end
    end
end)

test("multiple custom grades prepare across ticks before any scene is overridden",function()
    local h=boot();h.cfg.lut_custom="custom:identity.tex";h.cfg.lut_path_rules=true
    h.cfg.lut_rules={[h.old[1].path]="vanilla",[h.old[2].path]="custom:warm.tex",[h.old[3].path]="custom:night/blue.tex"}
    local scene=h.scene()
    for step=1,3 do
        local loads=h.loads;h.api.tick();check(h.loads-loads<=1,"at most one custom load per tick");h.run(scene)
        if step<3 then check(h.source_writes==0 and h.color.cubes[1]==h.old[2]) end
    end
    check(h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.candidates["rise_rehydrated/custom_lut/warm.tex"])
    check(h.color.cubes[2]==h.candidates["rise_rehydrated/custom_lut/night/blue.tex"] and #h.failures==0)
    h.api.reset();h.owned_released();for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
end)

test("custom selection stays stable after discovery order changes and unrelated files are not read",function()
    local h=boot();h.cfg.lut_custom="custom:warm.tex";local scene=h.scene();h.on(scene)
    local candidate=h.color.cubes[0];local loads=h.loads
    h.custom_files={"STM/rise_rehydrated/custom_lut/Zulu.tex.28","STM/rise_rehydrated/custom_lut/Warm.tex.28",
        "STM/rise_rehydrated/custom_lut/AddedFirst.tex.28"}
    h.api.refresh_custom();check(h.scans==1,"refresh request must not scan synchronously")
    h.api.tick();check(h.scans==2 and h.color.cubes[0]==candidate and h.loads==loads)
    check(h.cfg.lut_custom=="custom:warm.tex" and #h.status.lut.custom.entries==3)
    for name,n in pairs(h.file_checks) do check(name:find("/warm.tex.28",1,true) and n==2) end
    h.api.reset();check(#h.failures==0)
end)

test("removed custom LUTs resolve to Neutral on refresh while preserving requested selections",function()
    local h=boot();h.cfg.lut_custom="custom:warm.tex";local scene=h.scene();h.on(scene)
    local candidate=h.color.cubes[0];local owned=h.resources["rise_rehydrated/custom_lut/warm.tex"]
    h.custom_files={};h.api.refresh_custom();h.api.tick()
    check(h.color.cubes[0]==h.candidate and h.cfg.lut_custom=="custom:warm.tex")
    check(h.status.lut.fallbacks["custom:warm.tex"] and candidate.refs==1 and owned.refs==1)
    h.custom_files={"STM/rise_rehydrated/custom_lut/Warm.tex.28"};h.api.refresh_custom();h.api.tick()
    check(h.color.cubes[0]==candidate and next(h.status.lut.fallbacks)==nil)
    h.api.reset();check(owned.refs==0 and #h.failures==0)
end)

test("missing or malformed custom files never reach native resource creation",function()
    local fixture=custom_fixtures["rise_rehydrated/custom_lut/warm.tex"]
    for _,options in ipairs({{custom_files={}},{missing_file_path="rise_rehydrated/custom_lut/warm.tex"},
        {custom_bytes="BAD!"..fixture:sub(5)},{custom_bytes=fixture:sub(1,-2)},
        {custom_bytes=fixture:sub(1,59).."\0"..fixture:sub(61)}}) do
        local h=boot(options);h.cfg.lut_custom="custom:warm.tex";h.on(h.scene())
        check(h.color.cubes[0]==h.candidate and h.loads==1 and h.cfg.lut_custom=="custom:warm.tex")
        check(h.status.lut.fallbacks["custom:warm.tex"] and not h.resources["rise_rehydrated/custom_lut/warm.tex"])
        h.api.reset();check(h.resource.refs==0 and #h.failures==0)
    end
end)

test("disabled custom replacement performs no scans, file reads or native scene queries",function()
    for _,mode in ipairs({"master","option","tone"}) do
        local h=boot();h.cfg.lut_custom="custom:warm.tex"
        if mode=="master" then h.cfg.enabled=false elseif mode=="option" then h.cfg.neutral_luts=false
        else h.cfg.disable_tonemapping=true end
        local scene=h.scene();h.api.refresh_custom()
        for _=1,30 do h.api.tick();h.run(scene) end
        check(h.scans==0 and next(h.file_checks)==nil and h.loads==0 and h.source_writes==0)
        check(h.source_reads==0 and h.resource_reads==0 and h.path_reads==0)
        h.api.reset()
    end
end)

test("custom replacement deactivation restores once and then stops disk and native queries",function()
    for _,mode in ipairs({"master","option","tone"}) do
        local h=boot();h.cfg.lut_custom="custom:warm.tex";local scene=h.scene();h.on(scene)
        if mode=="master" then h.cfg.enabled=false elseif mode=="option" then h.cfg.neutral_luts=false
        else h.cfg.disable_tonemapping=true end
        h.api.tick();check(h.color.cubes[0]==h.old[1])
        local reads,resources,paths=h.source_reads,h.resource_reads,h.path_reads
        local scans,closes=h.scans,h.file_closes
        for _=1,30 do h.api.tick();h.run(scene) end
        check(h.source_reads==reads and h.resource_reads==resources and h.path_reads==paths)
        check(h.scans==scans and h.file_closes==closes)
        h.cfg.enabled=true;h.cfg.neutral_luts=true;h.cfg.disable_tonemapping=false;h.api.tick()
        check(h.scans==2);h.run(scene);check(h.color.cubes[0]==h.candidates["rise_rehydrated/custom_lut/warm.tex"])
        h.api.reset();check(#h.failures==0)
    end
end)

test("custom native resource and holder failures retain Neutral and release partial ownership",function()
    local path="rise_rehydrated/custom_lut/warm.tex"
    for _,failure in ipairs({"missing_resource_path","no_holder_path","bad_holder_path","resource_error_path"}) do
        local h=boot({[failure]=path});h.cfg.lut_custom="custom:warm.tex";h.on(h.scene())
        check(h.color.cubes[0]==h.candidate and h.status.lut.fallbacks["custom:warm.tex"])
        if h.resources[path] then check(h.resources[path].refs==0) end
        h.api.reset();check(h.resource.refs==0 and #h.failures==0)
    end
end)

test("reset during custom scene application keeps references until verified restoration",function()
    local h=boot();h.cfg.lut_custom="custom:warm.tex";local scene=h.scene();h.on(scene)
    local candidate=h.color.cubes[0]
    h.run(scene,function() h.api.reset();check(candidate.refs==1) end)
    check(h.status.lut.rollback_complete and #h.failures==0)
    for i=0,2 do check(h.color.cubes[i]==h.old[i+1]) end
    h.owned_released()
end)

test("failed custom restoration retains ownership until a successful retry",function()
    local h=boot();h.cfg.lut_custom="custom:warm.tex";h.on(h.scene());local candidate=h.color.cubes[0]
    h.color.fail_restore=1;h.api.reset();check(not h.status.lut.rollback_complete and candidate.refs==1)
    h.color.fail_restore=nil;h.api.reset();check(h.status.lut.rollback_complete)
end)

test("stable LUT diagnostics reuse paths while native identity verification stays active",function()
    local h=boot();local scene=h.scene();h.on(scene)
    local paths,reads=h.path_reads,h.resource_reads;local detected=h.status.lut.detected[1]
    for _=1,120 do h.api.tick();h.run(scene) end
    check(h.path_reads==paths and h.resource_reads>reads)
    check(h.status.lut.applications==121 and h.status.lut.detected[1]==detected)
    check(h.status.lut.readback.cube0.matched and #h.failures==0)
    h.api.reset();h.owned_released()
end)

test("a reused holder with a new resource refreshes its path and replacement",function()
    local h=boot();h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false,cube1=false,cube2=false}
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={["test/one.tex"]="neutral",["zone/new.tex"]="boost_medium"}
    local scene=h.scene();h.on(scene);local reads=h.path_reads
    h.old[1].resource_id=807;h.old[1].path="zone/new.tex";h.run(scene)
    check(h.path_reads>reads and h.status.lut.detected[1].path=="zone/new.tex")
    check(h.status.lut.readback.cube0.replacement=="boost_medium" and #h.failures==0)
    h.api.reset();check(h.color.cubes[0].resource_id==807);h.owned_released()
end)

test("transient path read failures are retried rather than cached",function()
    local h=boot();h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false,cube1=false,cube2=false}
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={["test/one.tex"]="neutral"}
    local getter=h.types["via.ResourceHolder"]:get_method("get_ResourcePath")
    local get=getter.call;local blocked=true
    getter.call=function(self,object)
        if blocked and object==h.old[1] then error("path unavailable") end
        return get(self,object)
    end
    local scene=h.scene();h.on(scene)
    check(h.color.cubes[0]==h.old[1] and h.status.lut.detected[1].path=="Unknown")
    blocked=false;h.run(scene)
    check(h.color.cubes[0]==h.candidate and h.status.lut.detected[1].path=="test/one.tex")
    h.api.reset();h.owned_released()
end)

test("a warm diagnostic cache cannot conceal a later native rejection",function()
    local h=boot();local scene=h.scene();h.on(scene)
    h.color.reject_cube=1;h.run(scene)
    check(h.status.lut.applications==1 and not h.status.lut.readback.cube1.matched)
    check(h.status.lut.rollback_complete and h.color.cubes[0]==h.old[1] and h.color.cubes[1]==h.old[2])
    h.api.reset();h.owned_released()
end)

test("diagnostics remove slots that disappear after the cache is warm",function()
    local h=boot();local scene=h.scene(nil,{h.element(h.old[1])});h.on(scene)
    scene.fields._ColorCube1=nil;scene.fields._ColorCube2=nil;scene.fields._ColorCubeElement=nil
    h.run(scene)
    check(#h.status.lut.detected==1 and h.status.lut.detected[1].key=="cube0")
    check(h.status.lut.readback.cube0.matched and not h.status.lut.readback.cube1 and not h.status.lut.readback.element0)
    h.api.reset();h.owned_released()
end)


test("different Lua wrappers for the same native holder reuse its cached path",function()
    local h=boot();local scene=h.scene();h.on(scene);local paths=h.path_reads
    local wrapper=h.holder(h.old[1].resource_id,h.old[1].path)
    wrapper.address=h.old[1].address
    scene.fields._ColorCube0=wrapper;h.run(scene)
    check(h.path_reads==paths and h.status.lut.readback.cube0.matched and #h.failures==0)
    h.api.reset();h.owned_released()
end)



test("additional lists and element APIs are ignored without preventing normal replacements",function()
    local h=boot();local original={h.element(h.old[1]),h.element(h.old[2])}
    local scene=h.scene(nil,original);local list=scene.fields._ColorCubeElement
    h.on(scene)
    check(h.api.available and h.status.lut.slots==3 and #h.status.lut.detected==3)
    check(scene.fields._ColorCubeElement==list and original[1].handle==h.old[1])
    check(h.color.elements[1].handle==h.old[1] and h.color.elements[2].handle==h.old[2])
    check(#h.owned==0 and not h.status.lut.element_initialization and not h.status.lut.readback.element0)
    for _=1,120 do h.run(scene);h.api.tick() end
    check(h.status.lut.applications==121 and #h.owned==0 and #h.failures==0)
    h.api.reset();h.owned_released();check(h.resource.refs==0)
end)


test("every warm application reads all native cubes and immediately detects a late rejection",function()
    local h=boot();local scene=h.scene();h.on(scene)
    local reads=h.native_cube_reads
    for _=1,120 do h.run(scene) end
    check(h.native_cube_reads-reads==360 and h.status.lut.applications==121)
    h.color.reject_cube=1;h.run(scene)
    check(h.status.lut.applications==121 and not h.status.lut.readback.cube1.matched)
    check(h.status.lut.rollback_complete and h.color.cubes[0]==h.old[1] and h.color.cubes[2]==h.old[3])
    h.api.reset();h.owned_released()
end)
test("a resource changed during application refreshes diagnostics for replaced and Vanilla slots",function()
    for _,selected in ipairs({true,false}) do
        local h=boot();local scene=h.scene()
        h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=selected};h.on(scene)
        h.run(scene,function()
            h.old[1].resource_id=807;h.old[1].path="test/reassigned.tex"
        end)
        local slot=h.status.lut.readback.cube0
        check(slot.original_path=="test/reassigned.tex" and slot.matched and slot.selected==selected)
        check(slot.expected_resource==(selected and "500" or "807") and #h.failures==0)
        h.api.reset();check(h.color.cubes[0].resource_id==807);h.owned_released()
    end
end)

local function retain_vanilla(h)
    h.cfg.lut_all_slots=false;h.cfg.lut_slots={cube0=false,cube1=false,cube2=false}
end

test("stable Vanilla applications retain discovery without repeating native readback",function()
    for _,copies in ipairs({false,true}) do
        local h=boot({copy_holder_getters=copies});retain_vanilla(h)
        local scene=h.scene();h.on(scene);local reads=h.native_cube_reads;local sources=h.source_reads
        for _=1,30 do h.run(scene) end
        check(h.native_cube_reads==reads and h.source_reads-sources==90)
        check(h.status.lut.applications==31 and h.status.lut.message=="Vanilla LUTs retained.")
        check(h.status.lut.readback.cube0.matched and h.source_writes==0 and #h.failures==0)
        h.api.reset();h.owned_released()
    end
end)

test("selection changes verify Vanilla once even when its sources are unchanged",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local reads=h.native_cube_reads;h.cfg.lut_color_boost=1;h.api.tick()
    check(h.native_cube_reads-reads==3 and h.status.lut.slots==0)
    reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)

test("new scene parameters verify Vanilla despite sharing the same corrector",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local next_scene=h.scene();local reads=h.native_cube_reads;h.run(next_scene)
    check(h.native_cube_reads-reads==3)
    reads=h.native_cube_reads;h.run(next_scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)

test("a new corrector verifies Vanilla without replacing its textures",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    scene.component.color=h.make_color();local reads=h.native_cube_reads;h.run(scene)
    check(h.native_cube_reads-reads==3 and h.status.lut.target==tostring(scene.component.color.address))
    reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)

test("a different original holder verifies Vanilla even with the same resource",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    scene.fields._ColorCube0=h.holder(h.old[1].resource_id,h.old[1].path)
    local reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads-reads==3)
    reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)

test("a resource change inside the same holder verifies Vanilla and updates its catalog",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    h.old[1].resource_id=807;h.old[1].path="new/zone.tex"
    local reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads-reads==3)
    check(h.status.lut.readback.cube0.expected_resource=="807" and h.catalog.seen["new/zone.tex"])
    reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)

test("a holder repointed during a cached Vanilla application forces readback",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local reads=h.native_cube_reads
    h.run(scene,function() h.old[1].resource_id=808;h.old[1].path="new/midcall.tex" end)
    check(h.native_cube_reads-reads==3 and h.status.lut.readback.cube0.expected_resource=="808")
    check(h.status.lut.readback.cube0.original_path=="new/midcall.tex" and #h.failures==0)
    h.api.reset();h.owned_released()
end)

test("returning from Vanilla to replacement verifies every application and late failures",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    h.run(scene);h.cfg.lut_slots.cube0=true;h.api.tick()
    local reads=h.native_cube_reads
    for _=1,30 do h.run(scene) end
    check(h.native_cube_reads-reads==90 and h.status.lut.readback.cube0.selected)
    h.color.reject_cube=0;h.run(scene)
    check(h.status.lut.apply_error and not h.status.lut.readback.cube0.matched and h.status.lut.rollback_complete)
    h.api.reset();h.owned_released()
end)

test("unfinished source restoration prevents the Vanilla shortcut",function()
    local h=boot();local scene=h.scene();scene.fail_restore="_ColorCube0";h.on(scene)
    check(not h.status.lut.rollback_complete)
    h.cfg.neutral_luts=false;h.api.tick();retain_vanilla(h)
    h.cfg.neutral_luts=true;h.api.tick()
    local reads=h.native_cube_reads
    h.run(scene);h.run(scene)
    check(h.native_cube_reads-reads==6,"pending restoration must keep readback active")
    scene.fail_restore=nil;h.api.reset()
    check(h.status.lut.rollback_complete and h.color.cubes[0]==h.old[1] and h.resource.refs==0)
end)

test("a nested replacement invalidates a cached Vanilla diagnostic snapshot",function()
    local h=boot();retain_vanilla(h)
    local inner=h.scene(h.make_color());inner.fields._ColorCube0=h.holder(810,"inner/lut.tex")
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={["inner/lut.tex"]="neutral"}
    local outer=h.scene();h.on(outer);local reads=h.native_cube_reads
    h.run(outer,function() h.run(inner) end)
    check(h.native_cube_reads-reads==6)
    check(not h.status.lut.readback.cube0.selected and h.status.lut.readback.cube0.actual_resource=="201")
    check(inner.component.color.cubes[0]==h.candidate and #h.failures==0)
    h.api.reset();h.owned_released()
end)

test("pending nested work keeps Vanilla verification active",function()
    local h=boot();retain_vanilla(h);local outer=h.scene();h.on(outer)
    local inner=h.scene(h.make_color());local reads=h.native_cube_reads
    h.run(inner,function() h.run(outer) end)
    check(h.native_cube_reads-reads==6,"the outer pending application must block reuse")
    h.api.reset();h.owned_released()
end)

test("newly populated Vanilla slots invalidate the retained snapshot",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();scene.fields._ColorCube2=nil;h.on(scene)
    scene.fields._ColorCube2=h.old[3];local reads=h.native_cube_reads;h.run(scene)
    check(h.native_cube_reads-reads==3 and h.status.lut.readback.cube2.matched)
    h.api.reset();h.owned_released()
end)


test("mixed replacements read original source fields once per invocation",function()
    local h=boot();retain_vanilla(h);h.cfg.lut_slots.cube0=true
    local scene=h.scene();h.on(scene)
    local fields,resources,types=h.source_reads,h.resource_reads,h.holder_type_reads
    h.run(scene)
    check(h.source_reads-fields==6,"three originals, one assignment readback and two restoration reads")
    check(h.resource_reads-resources==9,"original resource pointers remain fresh before and after application")
    check(h.holder_type_reads==types,"live holder types must not be queried repeatedly")
    check(h.status.lut.readback.cube0.selected and h.status.lut.readback.cube1.matched)
    h.api.reset();h.owned_released()
end)

test("copied native holders retain resource checks while validating each new wrapper",function()
    local h=boot({copy_holder_getters=true});local scene=h.scene();h.on(scene)
    local reads,types=h.resource_reads,h.holder_type_reads
    h.run(scene)
    check(h.resource_reads-reads==9 and h.holder_type_reads-types==3)
    check(h.status.lut.readback.cube0.matched and not h.status.lut.readback.cube0.same_holder)
    h.api.reset();h.owned_released()
end)

test("the holder type cache does not keep copied readback wrappers alive",function()
    local h=boot({copy_holder_getters=true});local scene=h.scene();h.on(scene)
    for _=1,120 do h.run(scene) end
    collectgarbage("collect");collectgarbage("collect")
    local live=0;for _ in pairs(h.holders) do live=live+1 end
    check(live<=8,"copied native holders were retained by a strong type cache")
    check(h.status.lut.applications==121 and #h.failures==0)
    h.api.reset();h.owned_released()
end)

test("catalog reentry cannot overwrite another invocation's source snapshot",function()
    local h=boot();retain_vanilla(h)
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={[h.old[1].path]="neutral",["inner/middle.tex"]="boost_medium"}
    local outer=h.scene();local inner=h.scene(h.make_color())
    for i=0,2 do inner.fields["_ColorCube"..i]=h.holder(900+i,i==1 and "inner/middle.tex" or "inner/"..i..".tex") end
    local observe=h.catalog.observe;local nested=false
    h.catalog.observe=function(key,path)
        observe(key,path)
        if not nested then nested=true;h.run(inner) end
    end
    h.on(outer)
    check(h.color.cubes[0]==h.candidate and h.color.cubes[1]==h.old[2] and h.color.cubes[2]==h.old[3])
    check(inner.component.color.cubes[1]==h.candidates["rise_rehydrated/lut/ColorBoost_025.tex"])
    check(inner.fields._ColorCube1.resource_id==901 and #h.failures==0)
    h.api.reset();h.owned_released()
end)


test("a native getter repointing the original holder cannot bypass fresh identity checks",function()
    for _,selected in ipairs({false,true}) do
        local h=boot({copy_holder_getters=true});retain_vanilla(h)
        h.cfg.lut_slots.cube0=selected;h.cfg.lut_slots.cube1=true
        local scene=h.scene();h.on(scene)
        local getter=h.types["via.render.LDRColorCorrect"]:get_method("get_ColorCube0")
        local read=getter.call;local mutate=true
        getter.call=function(self,color)
            local actual=read(self,color)
            if mutate then
                mutate=false;h.old[1].resource_id=809;h.old[1].path="new/getter.tex"
            end
            return actual
        end
        h.run(scene)
        local slot=h.status.lut.readback.cube0
        check(slot.original_path=="new/getter.tex")
        if selected then check(slot.matched and slot.expected_resource=="500" and #h.failures==0)
        else check(not slot.matched and slot.expected_resource=="809" and h.status.lut.rollback_complete) end
        h.api.reset();h.owned_released()
    end
end)


test("all-empty scene inputs invalidate the previously verified Vanilla snapshot",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    for i=0,2 do scene.fields["_ColorCube"..i]=nil end
    h.run(scene);check(h.status.lut.message:find("No populated",1,true))
    for i=0,2 do scene.fields["_ColorCube"..i]=h.old[i+1] end
    local reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads-reads==3)
    h.api.reset();h.owned_released()
end)

test("suspended scene application or a missing corrector requires a fresh Vanilla check",function()
    for _,mode in ipairs({"apply","enable","color","component"}) do
        local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
        local field=mode=="apply" and "_ApplyEnable" or mode=="enable" and "_Enable" or "_ColorCorrectEnable"
        if mode=="component" then scene.component.color=nil else scene.fields[field]=false end
        h.run(scene)
        if mode=="component" then scene.component.color=h.color else scene.fields[field]=true end
        local reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads-reads==3)
        h.api.reset();h.owned_released()
    end
end)


test("engine scene changes verify Vanilla even if source and corrector survive",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local reads=h.native_cube_reads
    h.world=h.new_world();h.api.tick();h.run(scene)
    check(h.native_cube_reads-reads==3)
    reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)

test("missing engine scene identity keeps full readback without disabling replacements",function()
    for _,options in ipairs({{missing_method="get_CurrentScene()"},{instance_scene_getter=true}}) do
        for _,selected in ipairs({false,true}) do
            local h=boot(options);retain_vanilla(h);h.cfg.lut_slots.cube0=selected
            local scene=h.scene();h.on(scene);local reads=h.native_cube_reads
            for _=1,5 do h.api.tick();h.run(scene) end
            check(h.api.available and h.native_cube_reads-reads==15 and #h.failures==0 and not h.scene_reads)
            check(h.status.lut.readback.cube0.selected==selected)
            h.api.reset();h.owned_released()
        end
    end
end)

test("a failed scene identity getter falls back without repeated exceptions",function()
    local h=boot({scene_error=true});retain_vanilla(h);local scene=h.scene();h.on(scene)
    for _=1,5 do h.api.tick();h.run(scene) end
    check(h.scene_reads==1 and h.native_cube_reads==18 and #h.failures==0)
    check(h.api.available and h.status.lut.applications==6)
    h.api.reset();h.owned_released()
end)

test("inactive replacement never reads engine scene identity",function()
    local h=boot();h.cfg.neutral_luts=false
    for _=1,5 do h.api.tick();h.run(h.scene()) end
    check(not h.scene_reads and not h.native_cube_reads and h.source_reads==0)
end)

test("replacement applications and idle ticks never read the engine scene",function()
    local h=boot();local scene=h.scene();h.on(scene)
    for _=1,40 do h.api.tick();h.run(scene) end
    check(not h.scene_reads and #h.failures==0)
    h.api.reset();h.owned_released()
end)
test("Vanilla idle ticks do not query the engine scene",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local reads=h.scene_reads;check(reads==1)
    for _=1,40 do h.api.tick() end
    check(h.scene_reads==reads)
    h.run(scene);check(h.scene_reads==reads+1)
    h.api.reset();h.owned_released()
end)
test("scene changes before apply invalidate Vanilla without needing a tick",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local reads=h.native_cube_reads;h.world=h.new_world();h.run(scene)
    check(h.native_cube_reads-reads==3)
    reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)
test("scene wrapper identity does not invalidate the same native scene",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local address=h.world:get_address();h.world=h.new_world(address)
    local reads=h.native_cube_reads;h.run(scene);check(h.native_cube_reads==reads)
    h.api.reset();h.owned_released()
end)
test("Vanilla snapshots do not retain the engine scene wrapper",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local weak=setmetatable({h.world},{__mode="v"});h.world=h.new_world()
    collectgarbage("collect");collectgarbage("collect");check(weak[1]==nil)
    h.api.reset();h.owned_released()
end)
test("invalid scene address disables only the Vanilla shortcut",function()
    local h=boot();retain_vanilla(h);h.world={get_address=function() error("invalid scene wrapper") end}
    local scene=h.scene();h.on(scene);local reads=h.native_cube_reads
    for _=1,5 do h.run(scene) end
    check(h.scene_reads==1 and h.native_cube_reads-reads==15 and #h.failures==0)
    h.cfg.lut_slots.cube0=true;h.api.tick();h.run(scene)
    check(h.api.available and h.color.cubes[0]==h.candidate and h.scene_reads==1)
    h.api.reset();h.owned_released()
end)

test("exact scene type guard does not request its full name",function()
    local h=boot();h.types[SCENE].get_full_name=function()error("type name queried")end
    h.api.tick();h.run(h.scene())
    check(#h.failures==0 and h.status.lut.slots==3)
    h.api.reset();h.owned_released()
end)

test("derived scene source is rejected before any managed field access",function()
    local h=boot();local source=h.scene();local parent=h.types[SCENE]
    local derived={is_a=function(_,other) return other==parent end,
        get_full_name=function() return SCENE end}
    source.get_type_definition=function() return derived end
    source.get_field=function() error("derived source must not be read") end
    source.set_field=function() error("derived source must not be written") end
    h.api.tick();local reads,writes=h.source_reads,h.source_writes
    h.run(source)
    check(h.source_reads==reads and h.source_writes==writes and #h.failures==0)
    h.api.reset();h.owned_released()
end)

test("sparse slot snapshots preserve slot identity through retained Vanilla and replacement",function()
    for i=0,2 do
        local h=boot();retain_vanilla(h);local scene=h.scene()
        for j=0,2 do if i~=j then scene.fields["_ColorCube"..j]=nil end end
        h.on(scene);local reads=h.native_cube_reads;h.run(scene)
        check(h.native_cube_reads==reads and h.status.lut.applications==2)
        h.cfg.lut_slots["cube"..i]=true;h.api.tick()
        check(h.status.lut.slots==1 and h.status.lut.readback["cube"..i].matched)
        local other=(i+1)%3;scene.fields["_ColorCube"..other]=h.old[other+1];h.run(scene)
        check(h.status.lut.readback["cube"..other].matched and not h.status.lut.readback["cube"..other].selected)
        h.cfg.enabled=false;h.api.tick();check(scene.component.color.cubes[i]==h.old[i+1])
        h.api.reset();h.owned_released();check(#h.failures==0)
    end
end)

test("readback keeps changing holder addresses numeric until diagnostics are read",function()
    local h=boot({copy_holder_getters=true});local scene=h.scene();h.on(scene)
    local stringify=tostring;local conversions=0
    tostring=function(value)
        if type(value)=="number" then conversions=conversions+1 end
        return stringify(value)
    end
    for _=1,20 do h.run(scene) end
    check(conversions==0,"applications formatted numeric diagnostic identities")
    local slot=h.status.lut.readback.cube0
    check(type(rawget(slot,"original_address"))=="number" and type(rawget(slot,"actual_address"))=="number")
    check(slot.original==stringify(h.old[1].address) and slot.actual==stringify(rawget(slot,"actual_address")))
    check(slot.expected_resource=="500" and slot.actual_resource=="500" and conversions==4)
    tostring=stringify;h.api.reset();h.owned_released()
end)

test("completed Vanilla contexts cannot retain a chain of earlier invocations",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    local contexts=setmetatable({},{__mode="k"})
    for _=1,100 do
        h.run(scene,function()
            local context=h.stack[#h.stack].rise_rehydrated_lut_apply
            check(context~=nil);contexts[context]=true
        end)
    end
    collectgarbage("collect");collectgarbage("collect")
    local live=0;for _ in pairs(contexts) do live=live+1 end
    check(live==1,"completed contexts retained older invocations")
    check(h.status.lut.applications==101 and #h.failures==0);h.api.reset();h.owned_released()
end)

test("recursive applications own separate compact snapshots and release their parent link",function()
    local h=boot();retain_vanilla(h);local outer=h.scene();h.on(outer)
    local inner=h.scene(h.make_color());inner.fields._ColorCube0=h.holder(880,"inner/unique.tex")
    local parent,child
    h.run(outer,function()
        parent=h.stack[#h.stack].rise_rehydrated_lut_apply
        h.run(inner,function()
            child=h.stack[#h.stack].rise_rehydrated_lut_apply
            check(parent~=child and parent.targets~=child.targets)
        end)
    end)
    check(parent.retained_record==nil and child.retained_record==nil)
    check(outer.component.color.cubes[0]==h.old[1] and inner.component.color.cubes[0].resource_id==880)
    check(#h.failures==0 and not h.status.lut.readback.cube0.selected);h.api.reset();h.owned_released()
end)

test("a retained Vanilla failure leaves its rejected snapshot intact across retries and reset",function()
    local h=boot();retain_vanilla(h);local scene=h.scene();h.on(scene)
    scene.fields._ColorCube0=h.holder(881,"changed/vanilla.tex")
    h.run(scene,nil,function() h.color.cubes[0]=nil end)
    local failure=h.status.lut.readback
    check(not failure.cube0.matched and failure.cube0.actual=="nil")
    h.api.tick();h.api.tick();h.api.reset()
    check(h.status.lut.readback==failure and failure.cube0.actual=="nil" and h.status.lut.rollback_complete)
    h.owned_released()
end)

test("another corrector's un-restored replacement blocks repeated Vanilla retention",function()
    local h=boot();retain_vanilla(h);local outer=h.scene();local inner=h.scene(h.make_color())
    inner.fields._ColorCube0=h.holder(887,"nested/replacement.tex")
    h.cfg.lut_path_rules=true;h.cfg.lut_rules={["nested/replacement.tex"]="neutral"};h.on(outer)
    h.run(outer,function() h.run(inner) end)
    local reads=h.native_cube_reads;h.run(outer);h.run(outer)
    check(h.native_cube_reads-reads==6,"a modified corrector was treated as untouched Vanilla")
    h.cfg.enabled=false;h.api.tick();check(inner.component.color.cubes[0].resource_id==887)
    h.api.reset();h.owned_released();check(#h.failures==0)
end)

for slot=0,2 do
    test("sparse ColorCube "..slot.." restoration is accepted and releases its resource",function()
        local h=boot();retain_vanilla(h);h.cfg.lut_slots["cube"..slot]=true
        local scene=h.scene()
        for i=0,2 do if i~=slot then scene.fields["_ColorCube"..i]=nil end end
        h.on(scene);check(h.status.lut.slots==1 and h.color.cubes[slot]==h.candidate)
        h.api.reset()
        local restored=h.status.lut.restoration["cube"..slot]
        check(h.status.lut.rollback_complete==true and restored and restored.matched)
        check(h.color.cubes[slot]==h.old[slot+1] and scene.fields["_ColorCube"..slot]==h.old[slot+1])
        for i=0,2 do if i~=slot then check(h.status.lut.restoration["cube"..i]==nil) end end
        check(h.resource.refs==0 and #h.failures==0);h.owned_released()
    end)
    test("sparse ColorCube "..slot.." rejected restoration retains ownership until retry",function()
        local h=boot();retain_vanilla(h);h.cfg.lut_slots["cube"..slot]=true
        local scene=h.scene()
        for i=0,2 do if i~=slot then scene.fields["_ColorCube"..i]=nil end end
        h.on(scene);h.color.fail_restore=slot;h.api.reset()
        local restored=h.status.lut.restoration["cube"..slot]
        check(h.status.lut.rollback_complete==false and restored and restored.matched==false)
        check(h.color.cubes[slot]==nil and h.resource.refs==1 and h.candidate.refs==1)
        h.api.reset();check(h.status.lut.rollback_complete==false and h.resource.refs==1)
        h.color.fail_restore=nil;h.api.reset()
        check(h.status.lut.rollback_complete==true and h.status.lut.restoration["cube"..slot].matched)
        check(h.color.cubes[slot]==h.old[slot+1] and h.resource.refs==0)
        h.owned_released()
    end)
end

print(passed.." LUT tests passed (mock host, not visual validation).")
