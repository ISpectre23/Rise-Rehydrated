local settings=require("RiseRehydrated/settings")
-- Mock engine behavior; native rendering is outside this suite.

-- Test helpers --------------------------------------------------------------
local script = "reframework/autorun/RiseRehydrated.lua"
local count = 0
local function snapshot(value)
    if type(value)~="table" then return value end
    local out={};for k,v in pairs(value) do out[k]=snapshot(v) end;return out
end
local function check(condition, message)
    assert(condition, message)
end
local function boot(config, missing)
    missing = missing or {}
    local host = { callbacks = {}, stack = {}, logs = {}, ui = {}, shown = {}, writes = 0, display_reads = {}, source_reads = {}, source_refs = {},
        display = { Gamma=1.2, OutputLowerLimit=0.05, OutputUpperLimit=0.95, HDRMode=false }, data_files={}, data_writes=0, data_reads={} }
    host.now=0;os.clock=function() return host.now end
    log = { info=function() end, error=function(s) table.insert(host.logs,s) end }
    json = {
        load_file=function(path)
            host.data_reads[path]=(host.data_reads[path] or 0)+1
            if host.data_files[path]~=nil then return host.data_files[path] end
            if path=="RiseRehydrated.json" then return missing.legacy_config end
            if path=="RiseRehydrated_Presets.json" then return missing.legacy_slots end
            if path=="RiseRehydrated_LUTCatalog.json" then return missing.legacy_catalog end
            if path=="RiseRehydrated_Areas.json" then return missing.legacy_areas end
            if path=="RiseRehydrated/settings.json" then return config end
            if path=="RiseRehydrated/presets.json" then return missing.slots end
            if path=="RiseRehydrated/lut_catalog.json" then return missing.catalog end
            if path=="RiseRehydrated/areas.json" then return missing.areas end
        end,
        dump_file=function(path,data)
            host.save_attempts=(host.save_attempts or 0)+1
            if missing.save_fail then return false end
            data=snapshot(data)
            if path=="RiseRehydrated/settings.json" then
                host.saved={};for k,v in pairs(data) do host.saved[k]=v end
            elseif path=="RiseRehydrated/presets.json" then host.saved_slots=data
            elseif path=="RiseRehydrated/lut_catalog.json" then host.saved_catalog=data
            elseif path=="RiseRehydrated/areas.json" then host.saved_areas=data
            elseif not path:match("^RiseRehydrated/shared_presets/[^/]+%.json$") then error("Unexpected public data export: "..path) end
            host.data_files[path]=data;host.data_writes=host.data_writes+1
            return true
        end,
    }
    local previous_fs=fs
    fs=missing.preset_glob and {glob=missing.preset_glob} or nil
    host.restore_fs=function() fs=previous_fs end
    re = {}
    for _, name in ipairs({"on_draw_ui","on_config_save","on_script_reset"}) do
        re[name] = function(fn) host.callbacks[name]=fn end
    end
    re.on_pre_application_entry=function(name,fn) host.callbacks[name]=fn end
    Vector2f={new=function(x,y) return {x=x,y=y} end}
    Vector4f={new=function(x,y,z,w) return {x=x,y=y,z=z,w=w} end}
    imgui = { ImGuiStyleVar={ItemSpacing=1,FramePadding=2,FrameRounding=3},
        tree_node=function() return true end, tree_pop=function() end,
        text=function(s) host.last_text=s end, separator=function() end,
        text_colored=function() end,spacing=function() end,same_line=function() end,
        push_id=function() end,pop_id=function() end,
        push_item_width=function() end,pop_item_width=function() end,
        set_next_item_width=function() end,
        get_window_size=function() return {x=900,y=900} end,
        get_cursor_pos=function() return {x=40,y=0} end,
        calc_text_size=function(s) return {x=assert(utf8.len(s))*7,y=14} end,
        push_style_var=function() end,pop_style_var=function() end,
        indent=function() end,unindent=function() end,
        set_next_item_open=function() end,collapsing_header=function(label) host.shown[label]=true;return true end,
        begin_disabled=function() end,end_disabled=function() end,
        is_item_hovered=function() return false end,
        button=function(label) local v=host.ui[label]; host.ui[label]=nil; return v==true end }
    local function control(label,value)
        label=label:gsub("^##",""):gsub("###.*$","")
        host.shown[label]=true
        local v=host.ui[label]; host.ui[label]=nil
        if v~=nil then return true,v end
        return false,value
    end
    imgui.checkbox=control; imgui.slider_float=control; imgui.drag_float=control; imgui.drag_float2=control; imgui.drag_float4=control; imgui.input_text=control
    imgui.combo=function(label,value,items)
        check(items[value]~=nil,"combo must use an existing one-based key")
        if label:gsub("^##","")=="Exposure mode" then
            check((#items==2 and items[1]=="Automatic" and items[2]=="Fixed")
                or (#items==3 and items[1]=="Inherit" and items[2]=="Automatic" and items[3]=="Fixed"),"only Automatic/Fixed, plus rule inheritance")
        end
        return control(label,value)
    end
    local types={}
    local declarations={
        ["snow.SnowPostEffectParam"]={"_SnowLDRPostProcess","_SnowToneMapping","_SnowSoftBloom","_SnowFog"},
        ["snow.SnowPostEffectParam.SnowLDRPostProcess"]={"_ColorCorrectEnable"},
        ["snow.SnowPostEffectParam.SnowToneMapping"]={"_Enable","_Contrast","_Ev","_AutoExposure"},
        ["via.render.DisplaySettings"]={},
    }
    for name,fields in pairs(declarations) do
        local td={}
        td.get_full_name=function() return name end
        td.get_field=function(_,key)
            if missing[key] then return nil end
            for _,f in ipairs(fields) do if f==key then
                return {get_data=function(_,obj)
                    if name=="snow.SnowPostEffectParam" then host.source_refs[key]=(host.source_refs[key] or 0)+1 end
                    if name=="snow.SnowPostEffectParam.SnowToneMapping" then
                        host.source_reads[key]=(host.source_reads[key] or 0)+1
                    end
                    return obj[key]
                end}
            end end
        end
        td.get_method=function(_,key)
            if missing[key] then return nil end
            if key=="lateUpdate()" then return {} end
            local action, prop=key:match("^(%a+)_(.+)$")
            if name=="via.render.DisplaySettings" and host.display[prop]~=nil then
                return {is_static=function() return not missing.static end,
                    call=function(_,obj,value)
                        check(obj==nil,"DisplaySettings must be called statically")
                        if action=="get" then
                            host.display_reads[prop]=(host.display_reads[prop] or 0)+1
                            return host.display[prop]
                        end
                        if host.fail_display==prop then error("injected display setter failure") end
                        if missing.native_numbers then
                            -- REFramework build_args passes integer bits unchanged;
                            -- Single invocation expects the bits of a Lua double.
                            if math.type(value)=="integer" then
                                value=string.unpack("d",string.pack("j",value))
                            end
                            value=string.unpack("f",string.pack("f",value))
                        end
                        host.display[prop]=value; host.writes=host.writes+1
                        if host.partial_display==prop then error("injected partial display setter failure") end
                        if missing.verify_interval then
                            check(host.display.OutputLowerLimit<host.display.OutputUpperLimit,"transient inverted brightness")
                        end
                    end}
            end
        end
        types[name]=td
    end
    host.manager={status=missing.title_status or 1}
    host.state_reads,host.instance_reads,host.state_lookups=0,0,0
    local status_field={get_data=function(_,o)
        host.state_reads=host.state_reads+1
        if host.state_error then error("injected state read failure") end
        return o.status
    end}
    local instance_field={is_static=function() return not missing.nonstatic_instance end,get_data=function(_,o)
        check(o==nil,"singleton field must be read statically")
        host.instance_reads=host.instance_reads+1
        if host.instance_error then error("injected instance read failure") end
        if not host.manager_missing then return host.manager end
    end}
    local parent={get_field=function(_,name)
        check(name=="_Instance");host.state_lookups=host.state_lookups+1
        if not missing.instance_api then return instance_field end
    end}
    if not missing.game_manager_api then
        types["snow.SnowGameManager"]={get_parent_type=function() return parent end,get_field=function(_,name)
            check(name=="_CurrentStatus");host.state_lookups=host.state_lookups+1
            if not missing.status_api then return status_field end
        end}
    end
    local statuses={Title=0,Village=1,Quest=2,Result=3,NetworkError=4,GalleryEvent=5}
    types["snow.SnowGameManager.StatusType"]={get_field=function(_,name)
        host.state_lookups=host.state_lookups+1
        if missing.title_enum and name=="Title" then return nil end
        return {get_data=function(_,o) check(o==nil);return statuses[name] end}
    end}
    host.cutscene_playing,host.cutscene_reads=false,0
    if not missing.event_manager_api then
        types["snow.eventcut.EventManager"]={get_method=function(_,name)
            check(name=="get_Playing()");host.state_lookups=host.state_lookups+1
            if missing.playing_api then return nil end
            return {is_static=function() return not missing.nonstatic_playing end,call=function(_,o)
                check(o==nil,"cutscene playback must be read statically")
                host.cutscene_reads=host.cutscene_reads+1
                if host.cutscene_error then error("injected cutscene read failure") end
                return host.cutscene_playing
            end}
        end}
    end
    sdk={ find_type_definition=function(n) if not missing[n] then return types[n] end end,
        to_managed_object=function(obj) host.conversions=(host.conversions or 0)+1;return obj end,
        hook=function(_,pre,post) host.pre,host.post=pre,post end }
    thread={ get_hook_storage=function() return host.stack[#host.stack] end }
    if missing.thread then thread=nil end
    local function object(data,typename)
        data.set_field=function(self,key,value)
            if self.fail_write==key then error("injected write failure") end
            self[key]=value
        end
        data.get_type_definition=function() return types[typename or "snow.SnowPostEffectParam"] end
        return data
    end
    host.make_root=function()
        return object({ _SnowLDRPostProcess=object({_ColorCorrectEnable=true}),
            _SnowSoftBloom=object({_Enable=true}),_SnowFog=object({_Enable=true}),
            _SnowToneMapping=object({_Enable=true,_Contrast=0.8,_Ev=2.5,_AutoExposure=0}) })
    end
    host.run=function(root,original)
        table.insert(host.stack,{})
        host.pre({[2]=root})
        if original then original(root) end
        check(host.post(12345)==12345,"post hook must preserve return value")
        table.remove(host.stack)
    end
    host.render=function() host.callbacks.BeginRendering() end
    host.draw=function() host.callbacks.on_draw_ui() end
    host.flush=function() host.callbacks.on_config_save() end
    local previous_native=package.loaded["RiseRehydrated/sharpening"]
    local previous_lut=package.loaded["RiseRehydrated/lut"]
    local previous_atmosphere=package.loaded["RiseRehydrated/atmosphere"]
    local previous_shadows=package.loaded["RiseRehydrated/shadows"]
    local previous_detail=package.loaded["RiseRehydrated/shadow_tweaks"]
    local previous_gather=package.loaded["RiseRehydrated/gather_glow"]
    local previous_buff=package.loaded["RiseRehydrated/buff_glow"]
    local previous_fill=package.loaded["RiseRehydrated/character_fill"]
    local previous_environment=package.loaded["RiseRehydrated/environment"]
    if missing.real_environment then
        package.loaded["RiseRehydrated/environment"]=function(cfg,fail)
            local previous_sdk,previous_json=sdk,json
            local ok,value=pcall(require("tests/environment_host"),{
                live_cfg=cfg,mock_areas=true,clock=function() return host.now end,fail=fail})
            sdk,json=previous_sdk,previous_json
            assert(ok,value)
            host.environment_host=value;host.environment_cfg=value.e
            return value.api
        end
    end
    if missing.mock_environment then
        package.loaded["RiseRehydrated/environment"]=function(cfg)
            local settings=require("RiseRehydrated/settings")
            local effective=setmetatable({}, {__index=cfg})
            host.environment_cfg=effective;host.environment_context={map="m01",area="3",period="day"}
            local view={available=true,effective=effective,sources={},active={},overrides=0}
            local function clear() for key in pairs(effective) do effective[key]=nil end end
            return {effective=effective,view=view,
                changed=function() if not cfg.enabled or not cfg.environment_profiles then clear() end end,
                refresh=function() host.environment_refresh=(host.environment_refresh or 0)+1 end,
                tick=function()
                    host.environment_ticks=(host.environment_ticks or 0)+1;clear()
                    if cfg.enabled and cfg.environment_profiles then
                        local resolved,sources=settings.environment_resolve(cfg,host.environment_context)
                        for key,value in pairs(resolved) do effective[key]=value end
                        view.sources=sources
                    end
                end,
                reset=function() clear();host.environment_reset=true end}
        end
    end
    if missing.mock_shadows then
        local real_shadows=missing.real_shadow_gate and require("RiseRehydrated/shadows")
        package.loaded["RiseRehydrated/shadows"]=function(cfg,status,fail,gameplay_allowed)
            if missing.shadow_load_fail then error("shadow module failed to load") end
            if real_shadows then return real_shadows(cfg,status,fail,gameplay_allowed) end
            status.shadows={values={resolution={actual=4096}}}
            return {resolution=true,variance=true,
                tick=function()
                    host.shadow_ticks=(host.shadow_ticks or 0)+1
                    if missing.shadow_tick_fail then error("shadow tick failed") end
                    host.shadow_active=cfg.enabled and cfg.custom_shadow_resolution
                end,
                reset=function() host.shadow_reset=true end}
        end
    end
    if missing.mock_shadows then
        package.loaded["RiseRehydrated/shadow_tweaks"]=function(cfg,status)
            local info={lights=2,controls={},samples={}};status.shadow_detail=info;host.shadow_detail_info=info;host.shadow_detail_cfg=cfg
            for _,control in ipairs(settings.shadow_controls) do info.controls[control.key]=true end
            return {available=true,
                request_read=function() info.read_requested=true;host.shadow_reads=(host.shadow_reads or 0)+1 end,
                tick=function(_,paused)
                    host.detail_paused=paused
                    host.detail_active=cfg.enabled and not paused and settings.shadow_active(cfg)
                    if info.read_requested then
                        info.read_requested=nil
                    end
                end,
                reset=function() host.detail_reset=true end}
        end
    end
    if missing.mock_gather then
        package.loaded["RiseRehydrated/gather_glow"]=function(cfg,status)
            status.gather_glow={updates=11,overrides=3};host.gather_cfg=cfg
            return {available=true,tick=function() host.gather_ticks=(host.gather_ticks or 0)+1 end,
                reset=function() host.gather_reset=true end}
        end
    end
    if missing.mock_buff then
        package.loaded["RiseRehydrated/buff_glow"]=function(cfg,status)
            host.buff_cfg=cfg;status.buff_glow={hunter_updates=7,buddy_updates=9}
            return {hunter=true,buddy=true,tick=function() host.buff_ticks=(host.buff_ticks or 0)+1 end,reset=function() host.buff_reset=true end}
        end
    end
    if missing.mock_fill then
        package.loaded["RiseRehydrated/character_fill"]=function(cfg,status)
            host.fill_status={installation={state="idle"}}
            status.character_fill=host.fill_status
            return {available=true,
                tick=function() host.fill_ticks=(host.fill_ticks or 0)+1 end,
                reset=function() host.fill_reset=true end}
        end
    end
    if missing.mock_atmosphere then
        package.loaded["RiseRehydrated/atmosphere"]=function(cfg)
            host.atmosphere_cfg=cfg
            return {bloom=true,fog=true,far_fog=true,
                fog_density=missing.real_environment==true,fog_opacity=missing.real_environment==true,
                observation_needed=function()
                    return cfg.disable_bloom or cfg.custom_bloom_threshold or cfg.custom_bloom_intensity,
                        cfg.disable_fog or cfg.custom_fog_density or cfg.custom_fog_opacity or cfg.custom_fog_distance
                end,
                observe=function(bloom,fog) host.atmosphere_observed={bloom=bloom,fog=fog} end,
                tick=function() host.atmosphere_active=cfg.enabled and cfg.disable_bloom end,
                reset=function() host.atmosphere_reset=true end}
        end
    end
    if missing.mock_lut then
        package.loaded["RiseRehydrated/lut"]=function(cfg,status,_,catalog)
            status.lut={message="Mock LUT status",writes=5,catalog=catalog.entries(),
                detected={{key="cube0",path="stage/m31/day.tex",label="ColorCube 0"}},custom=missing.custom_luts}
            return {available=true,paths=true,tick=function() host.lut_active=cfg.enabled and cfg.neutral_luts end,
                refresh_custom=function() host.custom_refresh_requests=(host.custom_refresh_requests or 0)+1 end,
                reset=function() host.lut_reset=true end}
        end
    end
    if missing.mock_native then
        package.loaded["RiseRehydrated/sharpening"]=function(cfg)
            return {sharpness=true,tick=function() end,reset=function() end,observe=function() end,
                needs_observation=function() return cfg.enabled and cfg.custom_sharpness and not cfg.disable_tonemapping end}
        end
    end
    local previous_proximity=package.loaded["RiseRehydrated/character_fade"]
    if missing.mock_proximity then
        package.loaded["RiseRehydrated/character_fade"]=function(cfg,status)
            host.proximity_cfg=cfg;status.proximity_fade={}
            return {hunter=true,hunter_self=true,buddy=true,npc=true,
                tick=function() host.proximity_ticks=(host.proximity_ticks or 0)+1 end,
                reset=function() host.proximity_reset=true end}
        end
    end
    local previous_fov=package.loaded["RiseRehydrated/camera"]
    if missing.mock_fov then
        package.loaded["RiseRehydrated/camera"]=function(cfg,status)
            local contexts={};for _,context in ipairs(settings.fov_contexts) do contexts[context.id]=true end
            status.fov={context="sheathed"};status.camera_distance={context="sheathed"};host.fov_cfg=cfg
            return {available=true,distance=true,lower_curve=true,contexts=contexts,
                tick=function() host.fov_active=cfg.enabled and settings.fov_active(cfg);host.distance_active=cfg.enabled and settings.distance_active(cfg) end,
                reset=function() host.fov_reset=true end}
        end
    end
    if missing.shadow_scene_modules then
        for _,name in ipairs({"shadows","shadow_tweaks"}) do
            local create=missing.shadow_scene_modules[name]
            package.loaded["RiseRehydrated/"..name]=function(cfg,status,fail)
                return create(cfg,status,fail,host)
            end
        end
    end
    local previous_menu=package.loaded["RiseRehydrated/menu"]
    local actual_menu=assert(loadfile("reframework/autorun/RiseRehydrated/menu.lua"))()
    package.loaded["RiseRehydrated/menu"]={init_title_font=actual_menu.init_title_font,draw=function(cfg,view,actions)
        host.view=view;host.actions=actions
        actual_menu.draw(cfg,view,actions)
        host.config=require("RiseRehydrated/settings").sanitize(cfg)
    end}
    local previous_stage=package.loaded["RiseRehydrated/stage_dissolve"]
    package.loaded["RiseRehydrated/stage_dissolve"]=function()
        return {available=false,tick=function() end,reset=function() end}
    end
    assert(loadfile(script))()
    package.loaded["RiseRehydrated/stage_dissolve"]=previous_stage
    package.loaded["RiseRehydrated/menu"]=previous_menu
    if missing.mock_proximity then package.loaded["RiseRehydrated/character_fade"]=previous_proximity end
    if missing.mock_fov then package.loaded["RiseRehydrated/camera"]=previous_fov end
    if missing.mock_native then package.loaded["RiseRehydrated/sharpening"]=previous_native end
    if missing.mock_lut then package.loaded["RiseRehydrated/lut"]=previous_lut end
    if missing.mock_atmosphere then package.loaded["RiseRehydrated/atmosphere"]=previous_atmosphere end
    if missing.mock_shadows or missing.shadow_scene_modules then package.loaded["RiseRehydrated/shadows"]=previous_shadows;package.loaded["RiseRehydrated/shadow_tweaks"]=previous_detail end
    if missing.mock_gather then package.loaded["RiseRehydrated/gather_glow"]=previous_gather end
    if missing.mock_buff then package.loaded["RiseRehydrated/buff_glow"]=previous_buff end
    if missing.mock_fill then package.loaded["RiseRehydrated/character_fill"]=previous_fill end
    if missing.mock_environment or missing.real_environment then package.loaded["RiseRehydrated/environment"]=previous_environment end
    return host
end
local function test(name,fn) fn(); count=count+1; print("PASS "..name) end

test("sharing reports success and failures with operation-specific log keys",function()
    local name="A##B.json"
    local path="RiseRehydrated/shared_presets/"..name
    local fixture={slots={[1]={name="Look",settings={}}}}
    local scan_fails=false
    fixture.preset_glob=function()
        if scan_fails then error("scan failure") end
        return {path}
    end
    local host=boot(settings.defaults(),fixture)
    host.data_files[path]={format="RiseRehydrated.preset",format_version=1,name="Incoming",settings={}}
    host.draw()
    host.actions.export_slot(1);host.render();host.draw()
    assert(host.view.notice=="Exported Look to shared_presets\\Look.json." and host.view.notice_error==false)
    host.actions.import_file(5,name);host.render();host.draw()
    assert(host.view.notice=="Imported Incoming into slot 5." and host.view.notice_error==false)
    assert(host.saved_slots["5"].name=="Incoming" and host.data_reads[path]==2)

    fixture.save_fail=true
    host.actions.export_slot(1);host.render();host.draw()
    assert(host.view.notice=="Could not export the preset. Please check the REFramework log." and host.view.notice_error==true)
    host.actions.import_file(5,name);host.render();host.draw()
    assert(host.view.notice=="Could not import the preset. Please check the REFramework log." and host.view.notice_error==true)
    scan_fails=true
    host.actions.refresh_preset_files();host.render();host.draw()
    assert(host.view.preset_files.error=="Could not list preset files. Please check the REFramework log.")
    local logs=table.concat(host.logs,"\n")
    for _,operation in ipairs({"Export preset","Import preset","List preset files"}) do
        assert(logs:find("[Rise Rehydrated] "..operation..":",1,true),operation)
    end
    scan_fails=false
    host.actions.refresh_preset_files();host.render();host.draw()
    assert(host.view.preset_files.error==nil)
    host.restore_fs()

    local rejected=boot(settings.defaults(),{preset_glob=function() return {} end})
    rejected.data_files[path]={format="RiseRehydrated.preset",format_version=2,settings={}}
    rejected.draw();rejected.actions.import_file(5,name);rejected.render();rejected.draw()
    assert(table.concat(rejected.logs,"\n"):find("[Rise Rehydrated] Import preset: Made with a newer version of Rise Rehydrated.",1,true))
    assert(rejected.view.notice=="Could not import the preset. Please check the REFramework log." and rejected.view.notice_error==true)
    rejected.restore_fs()
end)

test("invalid slot numbers never queue a shared preset import",function()
    local host=boot(settings.defaults(),{preset_glob=function() return {} end})
    local file="Look.json"
    local path="RiseRehydrated/shared_presets/"..file
    host.data_files[path]={format="RiseRehydrated.preset",format_version=1,name="Incoming",settings={}}
    host.draw();host.render()
    for _,index in ipairs({0,6,1.5,"1",false}) do
        host.actions.import_file(index,file);host.render()
        assert(host.data_reads[path]==nil and not host.saved_slots,tostring(index))
    end
    host.restore_fs()
end)


test("share file operations run in the next frame and replace only the requested slot",function()
    local prefix="RiseRehydrated/shared_presets/"
    local slots={}
    for i=1,5 do slots[tostring(i)]={name="Look "..i,settings=settings.preset_snapshot({ev=i-3})} end
    local glob_calls,paths=0,{}
    local host=boot(settings.defaults(),{slots=slots,preset_glob=function()
        glob_calls=glob_calls+1;return paths
    end})
    host.render();host.render()
    assert(glob_calls==0 and host.data_writes==0)
    host.draw()
    assert(glob_calls==0 and host.data_writes==0)
    host.render()
    assert(glob_calls==1)
    host.ui["Export preset"]=true;host.draw()
    assert(host.data_writes==0)
    paths={prefix.."Look 1.json"}
    host.render()
    local exported=host.data_files[paths[1]]
    assert(exported and exported.name=="Look 1" and exported.settings.ev==-2 and glob_calls==2)
    host.ui.Slot=5;host.ui["Overwrite slot 5"]=true;host.draw()
    assert(host.saved_slots==nil and host.data_reads[paths[1]]==1)
    host.render()
    assert(host.saved_slots["5"].name=="Look 1" and host.saved_slots["5"].settings.ev==-2)
    local function equal(a,b)
        if type(a)~=type(b) then return false end
        if type(a)~="table" then return a==b end
        for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
        for k in pairs(b) do if a[k]==nil then return false end end
        return true
    end
    for i=1,4 do
        local key=tostring(i)
        assert(equal(host.saved_slots[key],slots[key]))
    end
    assert(host.data_reads[paths[1]]==2 and glob_calls==2)
    for _,bad in ipairs({{format="foreign",format_version=1,settings={}},{format=exported.format,format_version=2,settings={}},
        {format=exported.format,format_version=1,settings=false},"",false}) do
        host.data_files[paths[1]]=bad
        host.ui["Overwrite slot 5"]=true;host.draw();host.render()
        assert(host.data_writes==2 and host.saved_slots["5"].name=="Look 1")
    end
    host.data_files[paths[1]]=nil
    host.ui["Overwrite slot 5"]=true;host.draw();host.render()
    assert(host.data_writes==2)
    local reads=host.data_reads[paths[1]]
    host.draw();host.render();host.render()
    assert(host.data_writes==2 and host.data_reads[paths[1]]==reads and glob_calls==2)
    host.restore_fs()
end)


-- Behavior checks -----------------------------------------------------------
test("color bypass no longer writes ineffective scene input",function()
    local h=boot(); local r=h.make_root()
    h.run(r,function(x)
        check(x._SnowLDRPostProcess._ColorCorrectEnable==true,"native module owns grading now")
        check(x._SnowToneMapping._Enable==true,"tone untouched")
    end)
    check(r._SnowLDRPostProcess._ColorCorrectEnable==true,"original restored")
    h.render(); check(h.writes==0,"default must not alter display")
end)
test("per-texture LUT decisions and color replacement survive presets and JSON reload",function()
    local day,night="stage/m31/day.tex","stage/m31/night.tex"
    local history={[day]={cube0=true},[night]={cube0=true}}
    local h=boot(nil,{mock_lut=true,catalog=history});h.render();h.flush()
    h.ui["LUT replacement"]=true;h.ui["Use LUT overrides"]=true
    h.ui["Day / day.tex [active]"]=2;h.ui["Night / night.tex"]=3;h.ui["Replacement LUT"]=3;h.draw();h.flush()
    check(h.saved.lut_path_rules and h.saved.lut_rules[day]=="vanilla" and h.saved.lut_rules[night]=="neutral","path choices persisted")
    h.ui.Name="Night only";h.ui["Save custom preset"]=true;h.draw();h.flush()
    local saved=h.saved_slots
    check(saved["1"].settings.lut_color_boost==2 and saved["1"].settings.lut_path_rules,"replacement and advanced flag saved")
    h.ui["Day / day.tex [active]"]=3;h.draw();h.flush()
    check(saved["1"].settings.lut_rules[day]=="vanilla","snapshot does not alias live route rules")
    h.ui.Vanilla=true;h.draw();h.flush();check(not h.saved.lut_path_rules and next(h.saved.lut_rules)==nil,"Vanilla clears all overrides")
    h.ui.Load=true;h.draw();h.flush();h.render();h.flush()
    check(h.lut_active and h.saved.lut_rules[day]=="vanilla" and h.saved.lut_rules[night]=="neutral","rules restored")
    local reloaded=boot(nil,{mock_lut=true,slots=saved,catalog=history})
    reloaded.ui.Load=true;reloaded.draw();reloaded.flush();reloaded.render();reloaded.flush()
    check(reloaded.saved.lut_path_rules and reloaded.saved.lut_color_boost==2,"JSON preset reload")
    check(reloaded.saved.lut_rules[day]=="vanilla" and reloaded.saved.lut_rules[night]=="neutral","JSON path rules reload")
    h.callbacks.on_script_reset();check(h.lut_reset)
end)
test("false config preserved",function()
    local h=boot({enabled=false}); local r=h.make_root()
    h.run(r,function(x) check(x._SnowLDRPostProcess._ColorCorrectEnable==true,"disabled") end)
end)
test("numeric zero applies while automatic leaves scene exposure untouched",function()
    local h=boot({custom_ev=true,ev=0,custom_contrast=true,contrast=0,fixed_exposure=false})
    local r=h.make_root(); r._SnowToneMapping._AutoExposure=2
    h.run(r,function(x)
        check(x._SnowToneMapping._Ev==0 and x._SnowToneMapping._Contrast==0,"zero applies")
        check(x._SnowToneMapping._AutoExposure==2,"automatic does not force a scene mode")
    end)
    check(r._SnowToneMapping._AutoExposure==2 and r._SnowToneMapping._Ev==2.5,"restored")
end)
test("fixed exposure applies and restores the scene value",function()
    local h=boot({fixed_exposure=true});local r=h.make_root()
    h.run(r,function(x) check(x._SnowToneMapping._AutoExposure==1,"fixed enum") end)
    check(r._SnowToneMapping._AutoExposure==0,"original restored")
end)
test("nested hook restoration",function()
    local h=boot({custom_ev=true,ev=0}); local a,b=h.make_root(),h.make_root()
    h.run(a,function()
        h.run(b)
        check(a._SnowToneMapping._Ev==0,"outer remains overridden")
        check(b._SnowToneMapping._Ev==2.5,"inner restored")
    end)
    check(a._SnowToneMapping._Ev==2.5,"outer restored")
end)
test("game writes during original preserved",function()
    local h=boot({custom_ev=true,ev=0}); local r=h.make_root()
    h.run(r,function(x) x._SnowToneMapping._Ev=7 end)
    check(r._SnowToneMapping._Ev==7,"must preserve new game value")
end)
test("partial failure unwinds earlier changes",function()
    local h=boot({custom_ev=true,custom_contrast=true,contrast=0}); local r=h.make_root()
    r._SnowToneMapping.fail_write="_Ev"
    h.run(r,function(x) check(x._SnowToneMapping._Contrast==0.8,"unwound") end)
    check(#h.logs>0,"error visible")
end)
test("null scene and missing fields",function()
    local h=boot(nil,{_ColorCorrectEnable=true}); h.run(nil)
    local root=h.make_root();root._SnowLDRPostProcess=nil;root._SnowToneMapping=nil;h.run(root)
    h.draw()
end)
test("wrong this type ignored",function()
    local h=boot(); local r=h.make_root()
    r.get_type_definition=function() return {get_full_name=function() return "other.Type" end} end
    h.run(r,function(x) check(x._SnowLDRPostProcess._ColorCorrectEnable,"wrong type untouched") end)
end)
test("SDR baseline restoration and zero brightness",function()
    local h=boot({custom_gamma=true,gamma=2,custom_brightness=true,min_brightness=0,max_brightness=1})
    h.render(); check(h.display.Gamma==2 and h.display.OutputLowerLimit==0,"apply")
    h.ui["Enable mod"]=false; h.draw(); h.render()
    check(h.display.Gamma==1.2 and h.display.OutputLowerLimit==0.05,"restore")
end)
test("HDR suspends and restores SDR overrides",function()
    local h=boot({custom_gamma=true,gamma=2}); h.render()
    h.display.HDRMode=true; h.render(); check(h.display.Gamma==1.2,"HDR restore")
    h.display.HDRMode=false; h.render(); check(h.display.Gamma==2,"SDR resume")
end)
test("external display changes become restoration baseline",function()
    local h=boot({custom_gamma=true,gamma=2}); h.render()
    h.display.Gamma=1.4; h.render()
    h.callbacks.on_script_reset(); check(h.display.Gamma==1.4,"latest game value restored")
end)
test("reset preserves external write not yet observed",function()
    local h=boot({custom_gamma=true,gamma=2}); h.render(); h.display.Gamma=1.6
    h.callbacks.on_script_reset(); check(h.display.Gamma==1.6,"external write preserved")
end)
test("missing HDR or static methods fails closed",function()
    for _,missing in ipairs({{get_HDRMode=true},{static=true}}) do
        local h=boot({custom_gamma=true},missing); h.render(); h.draw()
        check(h.writes==0,"no unverified static write")
    end
end)
test("display works without scene hook",function()
    local h=boot({custom_gamma=true,gamma=2},{thread=true}); h.render(); h.draw()
    check(h.display.Gamma==2,"independent capability")
end)
test("other games cannot change display",function()
    local h=boot({custom_gamma=true},{["snow.SnowPostEffectParam"]=true})
    check(not h.callbacks.BeginRendering and not h.pre,"inactive")
end)
test("invalid config and slider bounds sanitized",function()
    local h=boot({ev=0/0,gamma="bad",enabled="true",min_brightness=1,max_brightness=0.2})
    h.callbacks.on_config_save()
    check(h.saved.ev==0 and h.saved.gamma==1 and h.saved.enabled==true,"sanitized")
    check(h.saved.min_brightness==0 and h.saved.max_brightness==1,"ordered range")
end)
test("automatic is the default and selector has only two choices",function()
    local h=boot(); h.draw();h.flush(); h.callbacks.on_config_save()
    check(h.saved.fixed_exposure==false,"automatic default")
end)
test("basic exposure selector maps Fixed to engine UI mode 2",function()
    local h=boot(); h.ui["Exposure mode"]=2; h.draw();h.flush()
    check(h.saved.fixed_exposure==true,"basic Fixed mapping")
end)
test("explicit tonemapping bypass is retained",function()
    local h=boot({disable_tonemapping=true})
    h.run(h.make_root(),function(r) check(r._SnowToneMapping._Enable==false,"explicit bypass retained") end)
end)
test("restore all disables overrides and persists",function()
    local h=boot({custom_gamma=true,gamma=2}); h.render();h.flush()
    h.ui["Vanilla"]=true; h.draw();h.flush(); h.render();h.flush()
    check(h.saved.enabled==true and h.saved.custom_sharpness==false,"save restore")
    check(h.display.Gamma==1.2,"display restored")
    h.run(h.make_root(),function(r) check(r._SnowLDRPostProcess._ColorCorrectEnable,"scene default") end)
end)
test("unknown settings discarded and sharpening clamped",function()
    local h=boot({disable_color_grading=true,custom_saturation=true,saturation=1.4,sharpness=1.7,fixed_exposure=false})
    h.callbacks.on_config_save()
    check(h.saved.disable_color_grading==nil and h.saved.custom_saturation==nil and h.saved.saturation==nil,"removed keys discarded")
    check(h.saved.sharpness==1 and h.saved.fixed_exposure==false,"clamp and automatic default")
end)
test("negative sharpening is clamped to zero",function()
    local h=boot({sharpness=-0.1});h.callbacks.on_config_save();check(h.saved.sharpness==0,"lower limit")
end)
test("scenery option defaults on, persists false and Restore all clears it",function()
    local h=boot({disable_tonemapping=true})
    h.callbacks.on_config_save()
    check(h.saved.disable_scenery_fade==true and h.saved.disable_tonemapping==true,"settings preserved")
    h=boot({disable_scenery_fade=false})
    h.callbacks.on_config_save();check(h.saved.disable_scenery_fade==false,"persists false")
    h.ui["Vanilla"]=true;h.draw();h.flush()
    check(h.saved.disable_scenery_fade==false,"clears terrain option")
end)
test("saved sharpness is loaded without conversion",function()
    local h=boot({sharpness=.25});h.callbacks.on_config_save()
    check(h.saved.sharpness==.25,"normalized input unchanged")
    h=boot(h.saved);h.callbacks.on_config_save()
    check(h.saved.sharpness==.25,"reload unchanged")
end)
test("whole tonemapping bypass suspends scene selective controls",function()
    local h=boot({disable_tonemapping=true,custom_ev=true,ev=-1,custom_contrast=true,contrast=2,fixed_exposure=true})
    h.run(h.make_root(),function(r)
        local t=r._SnowToneMapping
        check(t._Enable==false and t._Ev==2.5 and t._Contrast==.8 and t._AutoExposure==0,"only bypass written")
    end)
end)
test("sharpening slider stores each returned value directly and clamps typed input",function()
    for _,value in ipairs({0,.25,.5,1,2,-1}) do
        local h=boot({custom_sharpness=true},{mock_native=true})
        h.ui["Sharpness"]=value;h.draw();h.flush()
        check(h.saved.sharpness==math.max(0,math.min(1,value)),"slider direct result")
        check(not h.shown["Disable vignette"] and not h.shown["Disable temporal jitter (advanced)"]
            and not h.shown["EXPERIMENTAL: use separate UI color source"],"removed UI")
    end
end)
test("unsafe saved display extremes are clamped before any engine write",function()
    local h=boot({custom_gamma=true,gamma=5,custom_brightness=true,min_brightness=-1,max_brightness=5,custom_ev=true,ev=20})
    h.render()
    check(h.display.Gamma==4.999 and h.display.OutputLowerLimit==-.999 and h.display.OutputUpperLimit==4.999,"safe engine values")
    h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==5,"exposure bound") end)
end)
test("brightness changes and restoration never invert the interval",function()
    local h=boot({custom_brightness=true,min_brightness=.8,max_brightness=.9},{verify_interval=true})
    h.display.OutputUpperLimit=.1
    h.render();check(h.display.OutputLowerLimit==.8 and h.display.OutputUpperLimit==.9,"expanded before rising minimum")
    h.ui.Vanilla=true;h.draw();h.render()
    check(h.display.OutputLowerLimit==.05 and h.display.OutputUpperLimit==.1,"baseline restored in safe order")
end)
test("builtin preset updates captured hook configuration and native display values",function()
    local h=boot();local lower,upper,gamma=h.display.OutputLowerLimit,h.display.OutputUpperLimit,h.display.Gamma
    h.ui["Realistic [WIP]"]=true;h.draw();h.flush();h.render();h.flush()
    check(h.saved.custom_ev and h.saved.ev==1 and h.saved.neutral_luts and h.saved.lut_path_rules,"preset settings saved")
    h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==1 and r._SnowToneMapping._Contrast==1,"closures see new preset") end)
    check(h.display.OutputLowerLimit==lower and h.display.OutputUpperLimit==upper and h.display.Gamma==gamma,"Realistic leaves SDR output alone")
    h.ui["Vanilla+"]=true;h.draw();h.flush();h.render();h.flush()
    check(not h.saved.custom_ev and not h.saved.custom_brightness and h.saved.custom_gamma,"preset switches off exposure")
    check(math.abs(h.display.Gamma-1.1)<1e-6 and h.display.OutputUpperLimit==upper,"Vanilla+ applies SDR gamma only")
end)
test("failed settings save is marked as an error and clears after a successful retry",function()
    local options={save_fail=true};local h=boot(nil,options)
    h.ui["Custom contrast"]=true;h.draw();h.flush();h.draw();h.flush()
    check(h.view.notice_error and h.view.notice:find("Settings could not be saved",1,true),"save failure reaches UI")
    options.save_fail=false;h.draw();h.flush();h.draw();h.flush()
    check(h.saved.custom_contrast and h.view.notice==nil and not h.view.notice_error,"successful retry clears stale warning")
end)
test("preset notifications distinguish failure from success without changing stored slots",function()
    local options={save_fail=true,slots={["1"]={name="Original",settings={ev=2,custom_ev=true}}}}
    local h=boot(nil,options);h.ui["Overwrite custom preset"]=true;h.draw();h.draw()
    check(h.view.notice_error and h.view.slots[1].name=="Original" and h.view.slots[1].settings.ev==2,"failed overwrite retained original")
    options.save_fail=false;h.ui.Name="New look";h.ui["Overwrite custom preset"]=true;h.draw();h.draw()
    check(not h.view.notice_error and h.view.notice=="Saved New look." and h.view.slots[1].name=="New look","success notification replaces failure")
end)
test("custom presets survive JSON key reload and do not alias live settings",function()
    local h=boot();h.ui.Slot=1;h.ui["Realistic [WIP]"]=true;h.draw()
    h.ui.Name="My realistic";h.ui["Save custom preset"]=true;h.draw()
    local saved=h.saved_slots
    check(saved["1"].settings.ev==1 and saved["1"].name=="My realistic","slot persisted")
    h.ui.Vanilla=true;h.draw();check(saved["1"].settings.custom_ev,"snapshot unchanged")
    local loaded=boot(nil,{slots=saved});loaded.ui.Slot=1;loaded.ui.Load=true;loaded.draw();loaded.flush();loaded.render();loaded.flush()
    check(loaded.saved.ev==1 and loaded.saved.custom_ev,"snapshot restored after reload")
    loaded.ui.Clear=true;loaded.draw();loaded.flush();check(loaded.saved_slots["1"]==nil,"cleared slot persisted")
end)
test("failed preset write leaves existing saved slot available",function()
    local h=boot(nil,{save_fail=true,slots={["1"]={name="Original",settings={ev=2,custom_ev=true}}}})
    h.ui.Slot=1;h.ui.Name="Replacement";h.ui["Overwrite custom preset"]=true;h.draw()
    h.ui.Load=true;h.draw()
    h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2,"original slot retained") end)
    check(#h.logs>0 and h.saved_slots==nil,"failure reported")
end)
test("integer preset brightness cannot poison the restoration baseline",function()
    local h=boot(nil,{native_numbers=true})
    h.ui["Custom SDR brightness"]=true;h.draw();h.render();h.render()
    check(h.display.OutputUpperLimit==1,"integer default must reach engine as 1.0")
    h.ui["Max brightness"]=1.5;h.draw();h.render();h.render()
    h.ui["Custom SDR brightness"]=false;h.draw();h.render()
    check(math.abs(h.display.OutputLowerLimit-.05)<1e-6 and math.abs(h.display.OutputUpperLimit-.95)<1e-6,"original brightness restored")
end)
test("gamma and brightness restore after repeated edits and toggles with native numeric conversion",function()
    for _,exit in ipairs({"checkbox","master","Vanilla","reset"}) do
        local h=boot({custom_gamma=true,gamma=2,custom_brightness=true,min_brightness=0,max_brightness=2},{native_numbers=true})
        h.display.Gamma=1;h.display.OutputLowerLimit=0;h.display.OutputUpperLimit=1
        h.render();h.render()
        check(h.display.Gamma==2 and h.display.OutputUpperLimit==2,"integer inputs converted")
        h.ui.Gamma=1.5;h.ui["Min brightness"]=-.02;h.ui["Max brightness"]=1.25;h.draw();h.render();h.render()
        if exit=="checkbox" then h.ui["Custom SDR gamma"]=false;h.ui["Custom SDR brightness"]=false;h.draw()
        elseif exit=="master" then h.ui["Enable mod"]=false;h.draw()
        elseif exit=="Vanilla" then h.ui.Vanilla=true;h.draw()
        else h.callbacks.on_script_reset() end
        h.render()
        check(h.display.Gamma==1 and h.display.OutputLowerLimit==0 and h.display.OutputUpperLimit==1,"restored integer baseline through "..exit)
    end
end)
test("LUT option participates in presets and reset without modifying scene grading flags",function()
    local h=boot(nil,{mock_lut=true})
    h.ui["LUT replacement"]=true;h.draw();h.flush();h.render();h.flush()
    check(h.saved.neutral_luts and h.lut_active,"LUT option persisted and applied")
    h.draw();h.flush()
    check(h.config.neutral_luts and h.view.lut.writes==5,"runtime status forwarded to public menu")
    check(h.actions.save_lut_report==nil and h.actions.save_graphics_report==nil,"test exports removed")
    h.ui.Slot=1;h.ui.Name="LUT test";h.ui["Save custom preset"]=true;h.draw();h.flush()
    check(h.saved_slots["1"].settings.neutral_luts,"custom preset includes LUT toggle")
    h.ui.Vanilla=true;h.draw();h.flush();h.render();h.flush();check(not h.saved.neutral_luts and not h.lut_active,"Vanilla clears LUT override")
    h.ui.Load=true;h.draw();h.flush();h.render();h.flush();check(h.lut_active,"custom preset restores LUT override")
    h.callbacks.on_script_reset();check(h.lut_reset,"LUT reset invoked")
end)
test("atmosphere wiring observes scene effects, persists controls, restores presets and resets",function()
    local h=boot({custom_bloom_threshold=true,custom_fog_density=true},{mock_atmosphere=true});local r=h.make_root();h.run(r)
    check(h.atmosphere_observed.bloom==r._SnowSoftBloom and h.atmosphere_observed.fog==r._SnowFog,"scene inputs forwarded")
    h.ui["Disable bloom"]=true;h.draw();h.flush();h.render();h.flush();check(h.saved.disable_bloom and h.atmosphere_active,"UI persisted and tick applied")
    h.ui.Slot=1;h.ui.Name="Fog and bloom";h.ui["Save custom preset"]=true;h.draw();h.flush()
    check(h.saved_slots["1"].settings.disable_bloom,"custom preset includes atmosphere")
    h.ui.Vanilla=true;h.draw();h.flush();h.render();h.flush();check(not h.saved.disable_bloom and not h.atmosphere_active,"Vanilla clears atmosphere")
    h.ui.Load=true;h.draw();h.flush();h.render();h.flush();check(h.atmosphere_active,"preset restores atmosphere")
    h.callbacks.on_script_reset();check(h.atmosphere_reset,"reset forwarded")
end)
test("shadow and glow choices survive preset JSON reload and reach the menu",function()
    local mocks={mock_shadows=true,mock_buff=true,mock_gather=true}
    local h=boot(nil,mocks)
    h.ui["Custom status buff glow"]=true;h.ui["Custom shadow resolution"]=true;h.ui["Shadow resolution"]=8
    h.ui["Custom gathering glow"]=true;h.ui["Gathering glow intensity"]=.5;h.draw();h.render()
    h.ui["Custom shadow variance"]=true;h.ui["Shadow variance"]=.0001;h.draw()
    h.ui["Shadow tweaks"]=true;h.ui["Shadow distances"]={x=4,y=14,z=30,w=100};h.ui["Culling scaler"]={x=1,y=2,z=3,w=4};h.draw();h.render()
    check(h.detail_active and h.shadow_detail_cfg.shadow_distance_near==4,"native values reach the rendering module")
    h.ui["Your hunter intensity"]=.35;h.ui["Other hunters"]=false;h.ui["Palico intensity"]=.5;h.draw()
    check(h.shadow_active and h.buff_cfg.custom_buff_glow and h.gather_cfg.gather_glow_intensity==.5,"active settings forwarded")
    h.ui.Name="Shadow look";h.ui["Save custom preset"]=true;h.draw();local saved=h.saved_slots
    check(saved["1"].settings.custom_buff_glow and saved["1"].settings.shadow_resolution==4096,"snapshot saved")
    check(saved["1"].settings.custom_shadow_variance and saved["1"].settings.shadow_variance==.0001,"variance saved")
    check(saved["1"].settings.shadow_tweaks and saved["1"].settings.shadow_distance_near==4
        and saved["1"].settings.shadow_culling_y==2,"native values saved")
    h.ui.Vanilla=true;h.draw();h.render();check(not h.shadow_active and not h.buff_cfg.custom_buff_glow,"builtin clears new overrides")
    h.ui.Load=true;h.draw();h.render();check(h.shadow_active and h.buff_cfg.custom_buff_glow,"preset reapplies new options")
    local reloaded=boot(nil,{mock_shadows=true,mock_buff=true,mock_gather=true,slots=saved})
    reloaded.ui.Load=true;reloaded.draw();reloaded.render();check(reloaded.shadow_active and reloaded.buff_cfg.custom_buff_glow,"JSON reload")
    check(reloaded.buff_cfg.buff_self_intensity==.35 and not reloaded.buff_cfg.buff_glow_other
        and reloaded.buff_cfg.buff_palico_intensity==.5,"modular buff choices survive JSON reload")
    reloaded.draw()
    check(reloaded.view.version=="1.3.0-preview.14" and reloaded.config.shadow_resolution==4096
        and reloaded.view.buff_glow.buddy_updates==9 and reloaded.view.gather_glow.updates==11,"complete menu state")
    check(reloaded.config.shadow_variance==.0001 and reloaded.view.caps.shadow_variance,"variance available")
    check(reloaded.detail_active and reloaded.config.shadow_distance_near==4
        and reloaded.config.shadow_culling_y==2 and reloaded.view.caps.shadow_detail,"native settings roundtrip")
    check(reloaded.config.shadow_coverage_scale==nil and reloaded.view.caps.shadow_coverage==nil,"removed control absent")
    reloaded.callbacks.on_script_reset();check(reloaded.shadow_reset and reloaded.buff_reset and reloaded.gather_reset and reloaded.detail_reset,"reset new modules")
    local ticks=reloaded.shadow_ticks;reloaded.render();check(reloaded.shadow_ticks==ticks,"no ticking after reset")
end)

test("large End distances survive preset JSON reload",function()
    local h=boot(nil,{mock_shadows=true})
    h.ui["Shadow tweaks"]=true;h.ui["Shadow distances"]={x=4,y=14,z=30,w=100000};h.draw();h.render()
    check(h.detail_active and h.config.shadow_distance_end==100000)
    h.ui.Name="Long End distance";h.ui["Save custom preset"]=true;h.draw()
    local reloaded=boot(nil,{mock_shadows=true,slots=h.saved_slots})
    reloaded.ui.Load=true;reloaded.draw();reloaded.render()
    check(reloaded.detail_active and reloaded.config.shadow_tweaks and reloaded.config.shadow_distance_end==100000)
end)

test("advanced tweaks retain precise scalar and culling values through preset JSON",function()
    local h=boot(nil,{mock_shadows=true})
    h.ui["Shadow tweaks"]=true;h.ui["Shadow distances"]={x=1e-8,y=14,z=30,w=90000}
    h.ui["Shadow depth bias"]=-10;h.ui["Custom shadow bias"]=true;h.ui["Shadow bias"]=.05
    h.ui["Culling scaler"]={x=0,y=1,z=16,w=32};h.draw()
    h.ui.Name="Wide shadows";h.ui["Save custom preset"]=true;h.draw()
    local reloaded=boot(nil,{mock_shadows=true,slots=h.saved_slots})
    reloaded.ui.Load=true;reloaded.draw();reloaded.render()
    check(reloaded.detail_active and reloaded.config.shadow_distance_near==1e-8 and reloaded.config.shadow_distance_end==90000)
    check(reloaded.config.shadow_depth_bias==-10 and reloaded.config.shadow_culling_x==0 and reloaded.config.shadow_culling_z==16
        and reloaded.config.shadow_culling_w==32)
    check(reloaded.config.custom_shadow_bias and reloaded.config.shadow_bias==.05 and not reloaded.config.custom_shadow_slope_bias)
end)


test("shadow preset buttons overlay a look and persist in full custom presets",function()
    local h=boot({custom_ev=true,ev=-2,custom_fog_density=true,fog_density=1.7,custom_shadow_resolution=true,
        shadow_resolution=2048,custom_shadow_bias=true,shadow_bias=.12},{mock_shadows=true})
    h.ui["HD Shadows"]=true;h.draw();h.render()
    check(h.config.shadow_tweaks and h.config.custom_shadow_resolution and h.config.shadow_resolution==3584 and h.config.shadow_variance==.00035)
    check(h.config.ev==-2 and h.config.custom_fog_density and h.config.fog_density==1.7 and h.config.shadow_bias==.12)
    h.ui["SD Shadows"]=true;h.draw();h.render()
    check(not h.config.custom_shadow_resolution and h.config.shadow_resolution==3584 and h.config.shadow_variance==.0006)
    h.ui.Name="SD overlay";h.ui["Save custom preset"]=true;h.draw()
    local reloaded=boot(nil,{mock_shadows=true,slots=h.saved_slots});reloaded.ui.Load=true;reloaded.draw();reloaded.render()
    check(reloaded.config.shadow_tweaks and reloaded.config.custom_ev and reloaded.config.ev==-2)
    check(reloaded.config.custom_shadow_bias and reloaded.config.shadow_bias==.12 and not reloaded.config.custom_shadow_resolution)
end)


test("all catalog grades persist in three custom presets and restore after a script reload",function()
    local paths={"stage/m31/day.tex","stage/m31/night.tex","stage/m31/global.tex",
        "stage/m31/subtle.tex","stage/m31/medium.tex","stage/m31/strong.tex"}
    local labels={"Day / day.tex [active]","Night / night.tex","Other / global.tex",
        "Other / subtle.tex","Other / medium.tex","Other / strong.tex"}
    local choices={[1]="vanilla",[2]="neutral",[4]="boost_subtle",[5]="boost_medium",[6]="boost_strong"}
    local indices={2,3,1,4,5,6};local history={}
    for _,path in ipairs(paths) do history[path]={cube0=true} end
    local h=boot(nil,{mock_lut=true,catalog=history});h.render()
    h.ui["LUT replacement"]=true;h.ui["Use LUT overrides"]=true
    for i,label in ipairs(labels) do h.ui[label]=indices[i] end
    h.draw()
    for i=1,3 do
        h.ui["Replacement LUT"]=i+1;h.draw()
        h.ui["All detected LUT slots"]=false;h.ui["ColorCube 0##cube0"]=i==2;h.draw()
        h.ui.Slot=i;h.ui.Name="Mixed look "..i
        h.ui["Save custom preset"]=true;h.draw()
    end
    local snapshots=h.saved_slots
    for i=1,3 do
        local saved=snapshots[tostring(i)].settings
        check(saved.lut_color_boost==i and saved.lut_path_rules,"each preset captures its global grade")
        check(not saved.lut_all_slots and saved.lut_slots.cube0==(i==2),"each preset captures inherited slot selection")
        for n,path in ipairs(paths) do check(saved.lut_rules[path]==choices[n],"preset lost a catalog grade") end
    end
    for _,label in ipairs(labels) do h.ui[label]=2 end
    h.ui["Replacement LUT"]=1;h.draw()
    check(snapshots["1"].settings.lut_rules[paths[4]]=="boost_subtle","editing routes must not mutate snapshots")
    local reloaded=boot(nil,{mock_lut=true,slots=snapshots,catalog=history})
    for i=1,3 do
        reloaded.ui.Slot=i;reloaded.ui.Load=true;reloaded.draw();reloaded.flush();reloaded.render();reloaded.flush()
        check(reloaded.lut_active and reloaded.saved.lut_color_boost==i,"preset reload lost replacement or master")
        check(not reloaded.saved.lut_all_slots and reloaded.saved.lut_slots.cube0==(i==2),"preset reload lost inherited slot selection")
        for n,path in ipairs(paths) do check(reloaded.saved.lut_rules[path]==choices[n],"preset reload lost texture rule") end
    end
    reloaded.ui.Vanilla=true;reloaded.draw();reloaded.flush();check(next(reloaded.saved.lut_rules)==nil,"Vanilla clears per-path choices")
    reloaded.ui.Load=true;reloaded.draw();reloaded.flush()
    check(reloaded.saved.lut_rules[paths[5]]=="boost_medium","catalog history and saved rules remain available")
end)
test("failed shadow updates do not prevent display restoration or script reset",function()
    local h=boot({custom_gamma=true,gamma=2},{mock_shadows=true,mock_buff=true,shadow_tick_fail=true})
    h.render();check(h.display.Gamma==2 and #h.logs==1,"failure reported while display works")
    h.render();check(#h.logs==1,"repeated error is not spammed")
    h.callbacks.on_script_reset();check(h.display.Gamma==1.2 and h.shadow_reset and h.buff_reset,"reset continues")
end)
test("inactive SDR controls skip native reads and the menu refreshes HDR before drawing",function()
    for _,enabled in ipairs({true,false}) do
        local h=boot({enabled=enabled})
        for _=1,100 do h.render() end
        check(not h.display_reads.HDRMode and not h.display_reads.Gamma and not h.display_reads.OutputLowerLimit and not h.display_reads.OutputUpperLimit)
        h.draw();check(h.display_reads.HDRMode==1 and h.view.hdr=="SDR" and h.writes==0)
        h.display.HDRMode=true;h.render();h.draw()
        check(h.display_reads.HDRMode==2 and h.view.hdr=="HDR" and h.writes==0)
    end
end)

test("SDR activation after idle restores the latest baseline and then stops reading",function()
    local h=boot();h.render();h.display.Gamma=1.4;h.display.OutputLowerLimit=.12;h.display.OutputUpperLimit=1.1
    h.ui["Custom SDR gamma"]=true;h.ui.Gamma=2
    h.ui["Custom SDR brightness"]=true;h.ui["Min brightness"]=0;h.ui["Max brightness"]=1;h.draw();h.render()
    check(h.display.Gamma==2 and h.display.OutputLowerLimit==0 and h.display.OutputUpperLimit==1)
    h.ui["Custom SDR gamma"]=false;h.ui["Custom SDR brightness"]=false;h.draw();h.render()
    check(h.display.Gamma==1.4 and h.display.OutputLowerLimit==.12 and h.display.OutputUpperLimit==1.1)
    local gamma,lower,upper=h.display_reads.Gamma,h.display_reads.OutputLowerLimit,h.display_reads.OutputUpperLimit
    for _=1,100 do h.render() end
    check(h.display_reads.Gamma==gamma and h.display_reads.OutputLowerLimit==lower and h.display_reads.OutputUpperLimit==upper)
end)

test("disabled brightness retries a partial restoration without dropping the other endpoint",function()
    local h=boot({custom_brightness=true,min_brightness=0,max_brightness=1},{verify_interval=true})
    h.render();h.fail_display="OutputUpperLimit";h.ui["Custom SDR brightness"]=false;h.draw();h.render()
    check(h.display.OutputLowerLimit==.05 and h.display.OutputUpperLimit==1 and #h.logs>0)
    h.fail_display=nil;h.render();check(h.display.OutputLowerLimit==.05 and h.display.OutputUpperLimit==.95)
    local upper=h.display_reads.OutputUpperLimit;h.render();check(h.display_reads.OutputUpperLimit==upper)
end)

test("HDR suspension retries gamma restoration and resumes from a fresh SDR baseline",function()
    local h=boot({custom_gamma=true,gamma=2});h.render()
    h.fail_display="Gamma";h.display.HDRMode=true;h.render();check(h.display.Gamma==2 and #h.logs>0)
    h.fail_display=nil;h.render();check(h.display.Gamma==1.2)
    local gamma=h.display_reads.Gamma;h.render();check(h.display_reads.Gamma==gamma)
    h.display.Gamma=1.5;h.display.HDRMode=false;h.render();check(h.display.Gamma==2)
    h.callbacks.on_script_reset();check(h.display.Gamma==1.5)
end)

test("partial SDR setter failures restore without reusing a stale output",function()
    local h=boot({custom_gamma=true,gamma=2,custom_brightness=true,min_brightness=0,max_brightness=1})
    h.render();h.partial_display="OutputUpperLimit"
    h.ui["Custom SDR brightness"]=false;h.draw();h.render()
    check(h.display.OutputLowerLimit==.05 and h.display.OutputUpperLimit==.95 and #h.logs>0)
    h.partial_display=nil;h.render()
    local upper=h.display_reads.OutputUpperLimit;h.render();check(h.display_reads.OutputUpperLimit==upper)
    h.partial_display="Gamma";h.display.HDRMode=true;h.render();check(h.display.Gamma==1.2)
    h.partial_display=nil;h.render();local gamma=h.display_reads.Gamma
    h.render();check(h.display_reads.Gamma==gamma)
end)

test("five custom preset slots persist through JSON and reject out-of-range indices",function()
    local h=boot();h.ui.Slot=5;h.ui["Realistic [WIP]"]=true;h.draw()
    h.ui.Name="Fifth";h.ui["Save custom preset"]=true;h.draw()
    check(h.saved_slots["5"] and h.saved_slots["5"].name=="Fifth" and h.saved_slots["5"].settings.custom_ev,"slot 5 persisted")
    local before=h.saved_slots;h.actions.save_slot(6,"Sixth");h.actions.save_slot(0,"Zero")
    check(h.saved_slots==before and h.saved_slots["6"]==nil,"indices outside 1-5 are ignored")
    local loaded=boot(nil,{slots=h.saved_slots});loaded.ui.Slot=5;loaded.ui.Load=true;loaded.draw();loaded.flush();loaded.render();loaded.flush()
    check(loaded.saved.custom_ev and loaded.saved.ev==1 and loaded.view.slots[5].name=="Fifth","slot 5 restored after reload")
    loaded.ui.Clear=true;loaded.draw();loaded.flush();check(loaded.saved_slots["5"]==nil,"slot 5 cleared")
end)

test("Vanilla+ and Realistic enable their neutral LUT overrides through the live mod",function()
    local h=boot(nil,{mock_lut=true});h.render();h.flush()
    for _,name in ipairs({"Vanilla+","Realistic [WIP]"}) do
        h.ui[name]=true;h.draw();h.flush();h.render();h.flush()
        check(h.lut_active and h.saved.lut_path_rules and not h.saved.lut_all_slots,name.." turns LUT overrides on")
        check(h.saved.lut_rules["stage/m32/other/lut/m32_day_colorcube_00.tex"]=="boost_strong" and h.saved.lut_rules["stage/v01/a02/other/lut/v01a02_colorcubelinear.tex"]=="neutral" and h.saved.lut_slots.cube0==false,name.." rules saved")
        h.ui.Vanilla=true;h.draw();h.flush();h.render();h.flush();check(not h.lut_active and next(h.saved.lut_rules)==nil,"Vanilla clears them")
    end
end)

test("Realistic applies its environment look and saves inactive Vanilla values",function()
    local h=boot({custom_bloom_threshold=true,bloom_threshold=4,custom_fog_density=true,fog_density=2,
        custom_far_fog=true,far_fog_end=500,far_fog_range=400},{mock_environment=true,mock_atmosphere=true,mock_lut=true})
    h.draw();h.actions.apply_builtin("Realistic [WIP]");h.render();h.flush()
    check(h.saved.environment_profiles and h.saved.environment_transition==15)
    check(not h.saved.custom_bloom_threshold and h.saved.bloom_threshold==1)
    check(not h.saved.custom_fog_density and h.saved.fog_density==1)
    check(not h.saved.custom_far_fog and h.saved.far_fog_end==100 and h.saved.far_fog_range==50)
    check(h.environment_cfg.custom_ev and h.environment_cfg.ev==0.5,"map rule reaches image controls")
    check(h.lut_active and h.saved.lut_rules["stage/m01/other/lut/m01_colorcubelinear.tex"]=="boost_subtle")
    h.environment_context={map="v02",area="5",period="day"};h.render()
    check(not h.environment_cfg.custom_ev and h.environment_cfg.ev==0,"area rule disables custom EV")
    check(h.atmosphere_cfg.custom_fog_density and h.atmosphere_cfg.fog_density==1.2
        and h.atmosphere_cfg.custom_far_fog and h.atmosphere_cfg.far_fog_end==1000,"local fog still applies")
    check(not h.saved.shadow_tweaks and not h.saved.custom_shadow_resolution and h.saved.shadow_variance==0.0007)
    h.actions.apply_builtin("Vanilla+");h.render();h.flush()
    check(not h.saved.environment_profiles and next(h.saved.environment_rules)==nil)
    check(h.saved.lut_rules["stage/m01/other/lut/m01_colorcubelinear.tex"]=="boost_subtle")
end)

test("Title retains vanilla EV at both slider extremes while other overrides still apply",function()
    for _,value in ipairs({-5,0,5}) do
        local h=boot({custom_ev=true,ev=value,custom_contrast=true,contrast=1.4,fixed_exposure=true},{title_status=0})
        local root=h.make_root()
        h.run(root,function(r)
            check(r._SnowToneMapping._Ev==2.5,"Title uses the game's EV, not zero or the override")
            check(r._SnowToneMapping._Contrast==1.4 and r._SnowToneMapping._AutoExposure==1,"other options stay active")
        end)
        check(root._SnowToneMapping._Ev==2.5 and root._SnowToneMapping._Contrast==.8,"source restoration")
        check(h.source_reads._Ev==nil,"Title does not need to read or write EV")
        h.callbacks.on_config_save();check(h.saved.custom_ev and h.saved.ev==value,"selection stays saved")
    end
end)
test("Title to gameplay and back updates at the next source application",function()
    local h=boot({custom_ev=true,ev=-3})
    for _,state in ipairs({0,1,2,3,4,5,0}) do
        h.manager.status=state
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==(state==0 and 2.5 or -3)) end)
    end
    check(h.instance_reads==7 and h.state_reads==7,"two cached reads per active source call")
end)
test("gameplay states keep EV active independently of the in-game UI",function()
    for _,state in ipairs({1,2}) do
        local h=boot({custom_ev=true,ev=4},{title_status=state})
        h.in_game_menu=true
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==4) end)
    end
end)
test("unknown state or temporary read failures suspend only Custom exposure",function()
    local h=boot({custom_ev=true,ev=4,custom_contrast=true,contrast=1.6})
    for _,state in ipairs({-1,6,123,0.5,"Title",0/0,false}) do
        h.manager.status=state
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5 and r._SnowToneMapping._Contrast==1.6) end)
    end
    for _,name in ipairs({"state_error","instance_error","manager_missing"}) do
        h.manager.status=1;h[name]=true
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
        h[name]=false
    end
    h.manager.status=1;h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==4,"read recovery") end)
end)
test("unavailable title APIs leave EV intact and do not stop contrast",function()
    for _,missing in ipairs({{game_manager_api=true},{instance_api=true},{status_api=true},{title_enum=true},{nonstatic_instance=true}}) do
        local h=boot({custom_ev=true,ev=4,custom_contrast=true,contrast=1.6},missing)
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5 and r._SnowToneMapping._Contrast==1.6) end)
        check(h.instance_reads==0 and h.state_reads==0)
        h.draw();check(h.view.caps.exposure and h.view.caps.contrast and h.view.exposure_error,
            "exposure controls remain available so protection can be turned off")
    end
end)
test("inactive Custom exposure performs no state reads or new lookups",function()
    for _,config in ipairs({{custom_ev=false},{custom_ev=true,enabled=false},{custom_ev=true,disable_tonemapping=true}}) do
        local h=boot(config);local lookups=h.state_lookups
        for _=1,30 do h.run(h.make_root()) end
        check(h.instance_reads==0 and h.state_reads==0 and h.cutscene_reads==0 and h.state_lookups==lookups)
        check(h.source_reads._Ev==nil,"inactive EV performs no native EV read")
    end
end)
test("exposure field definitions stay cached and singleton replacement is observed",function()
    local h=boot({custom_ev=true,ev=1});local lookups=h.state_lookups
    for _=1,30 do h.run(h.make_root()) end
    check(h.state_lookups==lookups and h.instance_reads==30 and h.state_reads==30 and h.cutscene_reads==30)
    h.manager={status=0};h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
    h.manager={status=2};h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==1) end)
end)
test("nested source calls crossing Title preserve their own restoration",function()
    local h=boot({custom_ev=true,ev=1});local outer,inner=h.make_root(),h.make_root()
    h.run(outer,function(r)
        check(r._SnowToneMapping._Ev==1)
        h.manager.status=0
        h.run(inner,function(s) check(s._SnowToneMapping._Ev==2.5) end)
        check(r._SnowToneMapping._Ev==1,"inner classification cannot change outer ownership")
    end)
    check(outer._SnowToneMapping._Ev==2.5 and inner._SnowToneMapping._Ev==2.5)
end)
test("inactive scene controls perform no parameter reads",function()
    for _,config in ipairs({{}, {enabled=false,custom_ev=true,custom_contrast=true,fixed_exposure=true}}) do
        local h=boot(config)
        for _=1,30 do h.run(h.make_root()) end
        check(next(h.source_reads)==nil,"off overrides do not read tone parameters")
        check(h.instance_reads==0 and h.state_reads==0)
    end
    local h=boot({disable_tonemapping=true,custom_ev=true,custom_contrast=true,fixed_exposure=true})
    h.run(h.make_root())
    check(h.source_reads._Enable and not h.source_reads._Ev and not h.source_reads._Contrast and not h.source_reads._AutoExposure)
end)
test("changing or loading EV in Title persists and only applies after entering gameplay",function()
    local h=boot({custom_ev=true,ev=1},{title_status=0})
    h.ui.Exposure=-4;h.draw();h.flush()
    check(h.saved.custom_ev and h.saved.ev==-4)
    h.ui.Name="Title EV";h.ui["Save custom preset"]=true;h.draw();h.flush()
    h.ui["Realistic [WIP]"]=true;h.draw();h.flush()
    h.ui.Load=true;h.draw();h.flush()
    check(h.saved.custom_ev and h.saved.ev==-4,"preset selection is not reset by suspension")
    local root=h.make_root();root._SnowToneMapping._Ev=.35
    h.run(root,function(r) check(r._SnowToneMapping._Ev==.35) end)
    h.manager.status=2
    h.run(root,function(r) check(r._SnowToneMapping._Ev==-4) end)
    check(root._SnowToneMapping._Ev==.35,"gameplay restoration uses the original scene EV")
end)
test("cutscenes preserve their EV at both extremes without suspending other scene adjustments",function()
    for _,value in ipairs({-5,0,5}) do
        local h=boot({custom_ev=true,ev=value,custom_contrast=true,contrast=1.4,fixed_exposure=true})
        h.cutscene_playing=true
        local root=h.make_root();root._SnowToneMapping._Ev=-.35
        h.run(root,function(r)
            check(r._SnowToneMapping._Ev==-.35,"cutscene uses its own EV")
            check(r._SnowToneMapping._Contrast==1.4 and r._SnowToneMapping._AutoExposure==1,"other overrides stay active")
        end)
        check(h.source_reads._Ev==nil and h.cutscene_reads==1)
        h.callbacks.on_config_save();check(h.saved.ev==value and h.saved.custom_ev and h.saved.preserve_cinematic_exposure)
    end
end)

test("cutscene start skip and consecutive events take effect at the next parameter application",function()
    local h=boot({custom_ev=true,ev=-3})
    local root=h.make_root();root._SnowToneMapping._Ev=.35
    for _,playing in ipairs({false,true,true,false,true,false}) do
        h.cutscene_playing=playing
        h.run(root,function(r) check(r._SnowToneMapping._Ev==(playing and .35 or -3)) end)
        check(root._SnowToneMapping._Ev==.35,"source always restores the current scene EV")
    end
    check(h.cutscene_reads==6)
end)

test("event playback suspends EV in every supported non-title game state",function()
    local h=boot({custom_ev=true,ev=4})
    h.cutscene_playing=true
    for _,state in ipairs({1,2,3,4,5}) do
        h.manager.status=state
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
    end
    check(h.cutscene_reads==5)
end)

test("one protection checkbox controls both title and cutscenes without state queries when off",function()
    local h=boot({custom_ev=true,ev=3,preserve_cinematic_exposure=false})
    local lookups=h.state_lookups
    h.cutscene_playing=true
    for _,state in ipairs({0,1,2,5,-1}) do
        h.manager.status=state
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==3) end)
    end
    check(h.instance_reads==0 and h.state_reads==0 and h.cutscene_reads==0 and h.state_lookups==lookups)
    h.draw()
    h.actions.change("preserve_cinematic_exposure",true)
    h.manager.status=0;h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
    h.manager.status=1;h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
    h.cutscene_playing=false;h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==3) end)
end)

test("title flow does not query cinematic playback",function()
    local h=boot({custom_ev=true,ev=2},{title_status=0})
    for _=1,30 do h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end) end
    check(h.state_reads==30 and h.cutscene_reads==0)
end)

test("missing cinematic APIs preserve EV until the user disables protection",function()
    for _,missing in ipairs({{event_manager_api=true},{playing_api=true},{nonstatic_playing=true},{game_manager_api=true}}) do
        local h=boot({custom_ev=true,ev=4,custom_contrast=true,contrast=1.6},missing)
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5 and r._SnowToneMapping._Contrast==1.6) end)
        h.draw();check(h.view.exposure_error and h.view.caps.exposure)
        check(h.state_reads==0 and h.cutscene_reads==0)
        h.actions.change("preserve_cinematic_exposure",false)
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==4) end)
        check(h.state_reads==0 and h.cutscene_reads==0)
    end
end)

test("invalid or failed cinematic reads preserve EV and recover on the next successful read",function()
    local h=boot({custom_ev=true,ev=2,custom_contrast=true,contrast=1.6})
    for _,value in ipairs({0,1,"false"}) do
        h.cutscene_playing=value
        h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5 and r._SnowToneMapping._Contrast==1.6) end)
        h.draw();check(h.view.exposure_error)
    end
    h.cutscene_playing=nil;h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
    h.cutscene_error=true;h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
    h.cutscene_error=false;h.cutscene_playing=false
    h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2) end)
    h.draw();check(h.view.exposure_error==nil)
end)

test("nested cutscene calls keep their own EV restoration",function()
    local h=boot({custom_ev=true,ev=1});local outer,inner=h.make_root(),h.make_root()
    h.run(outer,function(r)
        check(r._SnowToneMapping._Ev==1)
        h.cutscene_playing=true
        h.run(inner,function(s) check(s._SnowToneMapping._Ev==2.5) end)
        check(r._SnowToneMapping._Ev==1,"inner event does not change the outer call")
    end)
    check(outer._SnowToneMapping._Ev==2.5 and inner._SnowToneMapping._Ev==2.5)
end)

test("protection checkbox survives UI edits config reload and custom preset loading",function()
    local h=boot({custom_ev=true,ev=3})
    h.ui["Disable Custom exposure on title screen and cutscenes"]=false;h.draw();h.flush()
    check(not h.saved.preserve_cinematic_exposure and h.saved.ev==3)
    h.ui.Name="Scene exposure";h.ui["Save custom preset"]=true;h.draw();h.flush()
    check(not h.saved_slots["1"].settings.preserve_cinematic_exposure)
    h.actions.change("preserve_cinematic_exposure",true)
    h.ui.Load=true;h.draw();h.flush();check(not h.saved.preserve_cinematic_exposure)
    local reloaded=boot(h.saved,{title_status=0})
    reloaded.run(reloaded.make_root(),function(r) check(r._SnowToneMapping._Ev==3) end)
    check(reloaded.state_reads==0 and reloaded.cutscene_reads==0)
end)

test("contextual EV follows cinematic protection while the global custom exposure switch is off",function()
    local h=boot({environment_profiles=true,environment_rules={["m01:*:any"]={custom_ev=true,ev=3}}},
        {mock_environment=true})
    h.render();h.cutscene_playing=true
    h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==2.5) end)
    h.draw()
    h.actions.change("preserve_cinematic_exposure",false);h.render()
    h.run(h.make_root(),function(r) check(r._SnowToneMapping._Ev==3) end)
    h.draw();check(not h.config.custom_ev and h.config.ev==0 and not h.config.preserve_cinematic_exposure)
end)

test("custom LUT global and per-path choices persist through public config and preset JSON reload",function()
    local config={neutral_luts=true,lut_custom="custom:Warm.tex",lut_path_rules=true,
        lut_rules={["stage/m31/day.tex"]="custom:Day/Look.tex",["stage/m31/night.tex"]="vanilla"}}
    local h=boot(config,{mock_lut=true});h.draw();h.flush();h.actions.save_slot(1,"Custom grade");h.callbacks.on_config_save()
    check(h.saved.lut_custom=="custom:warm.tex" and h.saved_slots["1"].settings.lut_custom=="custom:warm.tex")
    local saved=h.saved_slots["1"].settings
    h.actions.change("lut_custom","");h.actions.change("lut_rules",{});h.actions.load_slot(1);h.draw();h.flush()
    check(h.config.lut_custom=="custom:warm.tex" and h.config.lut_rules["stage/m31/day.tex"]=="custom:day/look.tex")
    local reloaded=boot(h.saved,{mock_lut=true,slots=h.saved_slots});reloaded.draw();reloaded.actions.load_slot(1);reloaded.draw()
    check(reloaded.config.lut_custom=="custom:warm.tex" and reloaded.config.lut_rules["stage/m31/night.tex"]=="vanilla")
    reloaded.actions.change("lut_rules",{});check(saved.lut_rules["stage/m31/day.tex"]=="custom:day/look.tex")
end)
test("refresh action queues the library and does not change config or saved presets",function()
    local h=boot({neutral_luts=true,lut_custom="custom:warm.tex"},{mock_lut=true});h.draw()
    h.actions.refresh_custom_luts();check(h.custom_refresh_requests==1)
    h.draw();check(h.config.lut_custom=="custom:warm.tex" and not h.saved_slots)
end)
test("contextual EV and mode override globals while preserving the source and saved values",function()
    local h=boot({environment_profiles=true,custom_ev=false,ev=-1,fixed_exposure=true,environment_rules={
        ["m01:3:day"]={custom_ev=true,ev=2,fixed_exposure=false}}},{mock_environment=true,mock_atmosphere=true})
    h.render();h.draw();local root=h.make_root()
    h.run(root,function(r) check(r._SnowToneMapping._Ev==2 and r._SnowToneMapping._AutoExposure==0) end)
    check(root._SnowToneMapping._Ev==2.5 and root._SnowToneMapping._AutoExposure==0,"scene source restored")
    check(h.config.ev==-1 and not h.config.custom_ev and h.config.fixed_exposure,"saved globals retained")
end)
test("contextual EV retains the title-screen guard even when global Custom exposure is off",function()
    local h=boot({environment_profiles=true,environment_rules={["m01:*:any"]={custom_ev=true,ev=3}}},{mock_environment=true,title_status=0})
    h.render();local root=h.make_root();h.run(root,function(r) check(r._SnowToneMapping._Ev==2.5) end)
    h.manager.status=2;h.run(root,function(r) check(r._SnowToneMapping._Ev==3) end)
    h.draw();check(not h.config.custom_ev and h.config.ev==0)
end)
test("contextual fog shares the existing atmosphere module without affecting bloom settings",function()
    local h=boot({environment_profiles=true,custom_fog_density=true,fog_density=1.2,disable_bloom=true,environment_rules={
        ["m01:*:any"]={custom_fog_density=true,fog_density=.6,disable_fog=true}}},{mock_environment=true,mock_atmosphere=true})
    h.render();check(h.atmosphere_cfg.fog_density==.6 and h.atmosphere_cfg.disable_fog and h.atmosphere_cfg.disable_bloom)
    h.draw();h.actions.change("environment_profiles",false);h.render()
    check(h.atmosphere_cfg.fog_density==1.2 and not h.atmosphere_cfg.disable_fog and h.atmosphere_cfg.disable_bloom)
end)
test("rule actions persist independent choices through JSON config and preset reload",function()
    local h=boot(nil,{mock_environment=true});h.draw();h.flush()
    h.actions.change("environment_profiles",true);h.actions.change("environment_transition",2)
    check(h.environment_refresh==1,"activation requests one initial location probe")
    h.actions.environment_rule("m31:3:night",{custom_ev=true,ev=3,custom_fog_color=true,fog_red=.2,fixed_exposure=false})
    h.actions.save_slot(1,"Night map");h.callbacks.on_config_save();local saved=h.saved_slots
    check(h.saved.environment_rules["m31:3:night"].ev==3 and saved["1"].settings.environment_transition==2)
    h.actions.environment_rule("m31:3:night",nil);h.draw();h.flush();check(not h.config.environment_rules["m31:3:night"])
    h.actions.load_slot(1);h.draw();h.flush();check(h.config.environment_rules["m31:3:night"].fog_red==.2)
    local reloaded=boot(h.saved,{mock_environment=true,slots=saved});reloaded.draw();reloaded.actions.load_slot(1);reloaded.draw()
    check(reloaded.config.environment_profiles and reloaded.config.environment_rules["m31:3:night"].fixed_exposure==false)
    reloaded.actions.environment_rule("invalid",{custom_ev=true});check(reloaded.config.environment_rules.invalid==nil)
end)
test("Vanilla and script reset clear contextual overrides without deleting saved custom presets",function()
    local h=boot({environment_profiles=true,environment_rules={["m01:*:any"]={custom_ev=true,ev=3}}},{mock_environment=true})
    h.render();h.draw();h.actions.save_slot(1,"Map");h.actions.apply_builtin("Vanilla")
    check(not h.environment_cfg.custom_ev and h.saved_slots["1"].settings.environment_profiles)
    h.actions.load_slot(1);h.render();check(h.environment_cfg.custom_ev)
    h.callbacks.on_script_reset();check(h.environment_reset and not h.environment_cfg.custom_ev)
    local ticks=h.environment_ticks;h.render();check(h.environment_ticks==ticks,"stopped environment module must not run")
end)
test("both villages keep separate exposure and fog rules through config and preset reload",function()
    local h=boot(nil,{mock_environment=true});h.draw();h.flush();h.actions.change("environment_profiles",true)
    h.actions.environment_rule("v01:2:day",{custom_ev=true,ev=1,custom_fog_density=true,fog_density=.3})
    h.actions.environment_rule("v02:2:day",{custom_ev=true,ev=-2,custom_fog_density=true,fog_density=.8})
    h.actions.save_slot(1,"Villages");h.callbacks.on_config_save()
    h.actions.environment_rule("v01:2:day",nil);h.actions.environment_rule("v02:2:day",nil)
    h.actions.load_slot(1);h.draw();h.flush()
    check(h.config.environment_rules["v01:2:day"].ev==1 and h.config.environment_rules["v02:2:day"].ev==-2)
    local restored=boot(h.saved,{mock_environment=true,slots=h.saved_slots});restored.draw();restored.actions.load_slot(1)
    local rules=restored.config.environment_rules
    check(rules["v01:2:day"].fog_density==.3 and rules["v02:2:day"].fog_density==.8)
    restored.environment_context={map="v02",area="2",period="day"};restored.render()
    check(restored.environment_cfg.ev==-2 and restored.environment_cfg.fog_density==.8)
end)
test("legacy config and complete presets import on startup without changing their source",function()
    local old={enabled=false,custom_ev=true,ev=2,neutral_luts=true,lut_path_rules=true,
        lut_rules={["stage/m31/night.tex"]="vanilla"},lut_slots={cube0=false}}
    local slots={["3"]={name="Night",settings={custom_ev=true,ev=-2,lut_color_boost=2,
        lut_path_rules=true,lut_rules={["stage/m31/day.tex"]="boost_medium"}}}}
    local h=boot(nil,{legacy_config=old,legacy_slots=slots,mock_lut=true})
    h.draw();check(not h.config.enabled and h.config.ev==2 and h.config.lut_slots.cube0==false)
    check(h.config.lut_rules["stage/m31/night.tex"]=="vanilla" and h.saved_slots["3"].name=="Night")
    check(h.data_writes==2 and old.ev==2 and slots["3"].settings.ev==-2)
    local writes=h.data_writes;local reads=h.data_reads["RiseRehydrated.json"]
    for _=1,5 do h.render();h.draw() end
    check(h.data_writes==writes and h.data_reads["RiseRehydrated.json"]==reads,"no migration work per frame")
    h.actions.load_slot(3);h.draw()
    check(h.config.enabled and h.config.ev==-2 and h.config.lut_rules["stage/m31/day.tex"]=="boost_medium")
end)
test("current settings and presets ignore stale legacy files",function()
    local h=boot({enabled=false,ev=-1},{legacy_config={enabled=true,ev=4},slots={},
        legacy_slots={["1"]={name="Old",settings={custom_ev=true,ev=4}}}})
    h.draw();check(not h.config.enabled and h.config.ev==-1 and h.data_writes==0)
    check(h.data_reads["RiseRehydrated.json"]==nil and h.data_reads["RiseRehydrated_Presets.json"]==nil)
    check(h.view.slots[1]==nil,"an empty current preset file must stay empty")
end)
test("legacy import save failures keep the loaded choices and surface the error",function()
    local h=boot(nil,{legacy_config={enabled=false,custom_ev=true,ev=-2},save_fail=true})
    h.draw();check(not h.config.enabled and h.config.ev==-2 and #h.logs>0)
    local reported=false;for _,message in ipairs(h.logs) do if message:find("Import config",1,true) then reported=true end end
    check(reported and h.data_files["RiseRehydrated/settings.json"]==nil)
end)
test("the shadow module shares one title and cutscene decision with detail in the same frame",function()
    local h=boot({custom_shadow_resolution=true,custom_shadow_variance=true,disable_prebaked_shadows=true,shadow_tweaks=true,
        preserve_cinematic_exposure=false},{mock_shadows=true,real_shadow_gate=true})
    for _,state in ipairs({0,1,2,-1}) do
        local reads=h.state_reads
        h.manager.status=state;h.cutscene_playing=false;h.render()
        check(h.detail_paused==(state==0 or state==-1) and h.detail_active==(state==1 or state==2))
        check(h.state_reads==reads+1)
    end
    h.manager.status=1;h.cutscene_playing=true;h.render();check(h.detail_paused and not h.detail_active)
    h.draw();h.actions.change("preserve_cinematic_shadows",false)
    local reads=h.state_reads;h.render();check(h.detail_paused==false and h.detail_active and h.state_reads==reads)
    h.actions.change("preserve_cinematic_shadows",true)
    h.render();check(h.detail_paused and not h.detail_active)
    h.cutscene_playing=false;h.render();check(h.detail_paused==false and h.detail_active)
end)

test("standalone prebaked and standalone tweaks use the same scene protection",function()
    for _,key in ipairs({"disable_prebaked_shadows","shadow_tweaks"}) do
        local h=boot({[key]=true},{mock_shadows=true,real_shadow_gate=true})
        h.manager.status=0;h.render();check(h.detail_paused and h.state_reads==1)
        h.manager.status=1;h.render();check(h.detail_paused==false and h.state_reads==2)
    end
end)

test("shadow detection failures reach the view and pause detail until protection is turned off",function()
    for _,missing in ipairs({{event_manager_api=true},{playing_api=true},{nonstatic_playing=true},{game_manager_api=true}}) do
        missing.mock_shadows=true;missing.real_shadow_gate=true
        local h=boot({shadow_tweaks=true,preserve_cinematic_exposure=false},missing)
        h.render();h.draw()
        check(h.detail_paused and not h.detail_active and h.view.shadows.playback_error)
        check(h.state_reads==0 and h.cutscene_reads==0)
        h.actions.change("preserve_cinematic_shadows",false);h.render();h.draw()
        check(h.detail_active and not h.view.shadows.playback_error)
    end
end)

test("failure to load shadows pauses tweaks only with protection enabled",function()
    local h=boot({shadow_tweaks=true},{mock_shadows=true,shadow_load_fail=true})
    check(#h.logs==1 and h.logs[1]:find("shadow module failed to load",1,true))
    h.render();check(h.detail_paused and not h.detail_active,"shadow load fallback must pause tweaks")
    h.draw();h.actions.change("preserve_cinematic_shadows",false);h.render()
    check(h.detail_paused==false and h.detail_active,"shadow load fallback must honor opt-out")
end)

test("a shadow tick failure pauses tweaks only with protection enabled",function()
    local h=boot({shadow_tweaks=true},{mock_shadows=true,shadow_tick_fail=true})
    h.render();check(h.shadow_ticks==1 and h.logs[1]:find("shadow tick failed",1,true))
    check(h.detail_paused and not h.detail_active,"shadow tick fallback must pause tweaks")
    h.draw();h.actions.change("preserve_cinematic_shadows",false);h.render()
    check(h.shadow_ticks==2 and h.detail_paused==false and h.detail_active,"shadow tick fallback must honor opt-out")
end)

test("gameplay protection allocates zero bytes in gameplay and cutscenes",function()
    local h=boot(nil)
    local api=require("RiseRehydrated/scene_protection")({},function(_,err) error(err) end)
    local allowed=api.gameplay_allowed
    for _,playing in ipairs({false,true}) do
        h.cutscene_playing=playing
        local expected=not playing
        local running=collectgarbage("isrunning")
        collectgarbage("collect");collectgarbage("stop")
        -- Prime Lua's call stack after collection, which can shrink it.
        for _=1,20 do allowed() end
        local reads=h.cutscene_reads
        local before=collectgarbage("count")
        local matched=true
        for _=1,1000 do if allowed()~=expected then matched=false end end
        local bytes=(collectgarbage("count")-before)*1024
        if running then collectgarbage("restart") end
        check(matched and h.cutscene_reads==reads+1000,"measure actual playback reads")
        check(bytes==0,("gameplay_allowed allocated %d bytes in %s"):format(bytes,playing and "cutscene" or "gameplay"))
    end
end)

test("the main lifecycle ticks and resets character fill and exposes both view fields",function()
    local h=boot(nil,{mock_fill=true})
    h.render();h.render();h.draw()
    check(h.fill_ticks==2,"character fill tick")
    check(h.view.caps.character_fill==true,"character fill capability")
    check(h.view.character_fill==h.fill_status,"character fill status")
    h.callbacks.on_script_reset()
    check(h.fill_reset,"character fill reset")
    h.render();check(h.fill_ticks==2)
end)

test("individual shadow switches and intermediate resolution survive config and preset JSON",function()
    local h=boot({shadow_tweaks=true,custom_shadow_resolution=true,shadow_resolution=3072},{mock_shadows=true})
    h.ui["Custom shadow distances"]=false;h.ui["Custom culling scaler"]=false;h.draw();h.render()
    check(h.detail_active and not h.config.custom_shadow_distances and not h.config.custom_shadow_culling)
    check(h.config.custom_shadow_depth_bias)
    h.ui.Name="Mixed parameters";h.ui["Save custom preset"]=true;h.draw()
    local reloaded=boot(nil,{mock_shadows=true,slots=h.saved_slots});reloaded.ui.Load=true;reloaded.draw();reloaded.render()
    check(reloaded.config.shadow_resolution==3072 and reloaded.config.shadow_tweaks)
    check(not reloaded.config.custom_shadow_distances and not reloaded.config.custom_shadow_culling)
    reloaded.ui["SD Shadows"]=true;reloaded.draw()
    check(reloaded.config.custom_shadow_distances and reloaded.config.custom_shadow_culling and not reloaded.config.custom_shadow_resolution)
end)


test("master bypass skips scene argument conversion and component discovery",function()
    local h=boot({enabled=false,custom_ev=true,custom_sharpness=true,custom_contrast=true})
    for _=1,100 do h.run(h.make_root()) end
    check((h.conversions or 0)==0,"disabled mod converts native scene arguments")
    check(next(h.source_reads)==nil and h.state_reads==0 and h.cutscene_reads==0)
end)

test("FOV wiring persists current settings while presets preserve them and master/reset still work",function()
    local h=boot(nil,{mock_fov=true});h.draw();h.flush()
    assert(h.view.caps.fov and h.view.caps.fov_contexts.sheathed and h.view.fov.context=="sheathed")
    h.ui["Custom field of view"]=true;h.ui["Weapon sheathed field of view mode"]=3
    h.ui["Weapon sheathed field of view"]=95;h.draw();h.flush();h.render();h.flush()
    assert(h.saved.custom_fov and h.saved.fov_sheathed_mode==2 and h.saved.fov_sheathed==95 and h.fov_active)
    h.ui.Name="Camera";h.ui["Save custom preset"]=true;h.draw();h.flush()
    h.ui.Vanilla=true;h.draw();h.flush();h.render();h.flush();assert(h.fov_active and h.fov_cfg.fov_sheathed==95)
    h.ui["Weapon sheathed field of view"]=105;h.draw();h.flush();h.render();h.flush();assert(h.fov_cfg.fov_sheathed==105)
    h.ui.Load=true;h.draw();h.flush();h.render();h.flush();assert(h.fov_active and h.fov_cfg.fov_sheathed==105)
    assert(h.saved_slots["1"].settings.custom_fov==nil and h.saved_slots["1"].settings.fov_sheathed==nil)
    h.ui["Enable mod"]=false;h.draw();h.flush();h.render();h.flush();assert(not h.fov_active and h.fov_cfg.custom_fov)
    h.callbacks.on_script_reset();assert(h.fov_reset)
end)

test("global camera values and exceptions save only in current settings through the actual menu",function()
    local h=boot(nil,{mock_fov=true});h.draw();h.flush()
    assert(h.view.caps.camera_distance and h.view.caps.lower_camera_curve and h.view.camera_distance.context=="sheathed")
    assert(h.shown["Use Lower camera curve"] and not h.config.camera_distance_lower_curve)
    h.ui["Use Lower camera curve"]=true
    h.ui["Custom field of view"]=true;h.ui["Global field of view"]=true;h.ui["Global field of view value"]=90
    h.ui["Custom camera distance"]=true;h.ui["Global camera distance"]=true;h.ui["Global camera distance value"]=1.5
    h.ui["Weapon drawn camera distance mode"]=3;h.ui["Weapon drawn camera distance"]=1.25
    h.draw();h.flush();h.render();h.flush()
    assert(h.saved.fov_global==90 and h.saved.fov_global_enabled and h.saved.camera_distance_global==1.5)
    assert(h.saved.camera_distance_lower_curve)
    assert(h.saved.camera_distance_drawn_mode==2 and h.saved.camera_distance_drawn==1.25 and h.distance_active and h.fov_active)
    h.ui.Name="Camera globals";h.ui["Save custom preset"]=true;h.draw();h.flush()
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do
        h.ui[name]=true;h.draw();h.flush();h.render();h.flush()
        assert(h.distance_active and h.fov_active and h.saved.camera_distance_drawn==1.25 and h.saved.fov_global==90)
    end
    h.ui["Global field of view value"]=100;h.ui["Weapon drawn camera distance"]=2;h.draw();h.flush();h.render();h.flush()
    assert(h.fov_cfg.fov_global==100 and h.fov_cfg.camera_distance_drawn==2)
    h.ui.Load=true;h.draw();h.flush();h.render();h.flush()
    assert(h.distance_active and h.fov_active and h.fov_cfg.camera_distance_drawn==2 and h.fov_cfg.fov_global==100)
    assert(h.saved_slots["1"].settings.fov_global==nil and h.saved_slots["1"].settings.camera_distance_drawn==nil)
    local reloaded=boot(h.saved,{mock_fov=true,slots=h.saved_slots});reloaded.draw();reloaded.actions.load_slot(1);reloaded.render()
    assert(reloaded.fov_cfg.fov_global==100 and reloaded.fov_cfg.camera_distance_drawn==2)
    assert(reloaded.fov_cfg.camera_distance_lower_curve and h.saved_slots["1"].settings.camera_distance_lower_curve==nil)
    reloaded.ui["Enable mod"]=false;reloaded.draw();reloaded.render();assert(not reloaded.distance_active and not reloaded.fov_active)
end)


test("failed scene restoration survives disabling each scene control",function()
    for _,c in ipairs({{toggle="custom_ev",field="_Ev",value=1},{toggle="custom_contrast",field="_Contrast",value=1.4},
        {toggle="fixed_exposure",field="_AutoExposure",value=1},{toggle="disable_tonemapping",field="_Enable",value=false}}) do
        local cfg={[c.toggle]=true,ev=1,contrast=1.4};local h=boot(cfg);h.draw()
        local root=h.make_root();local tone=root._SnowToneMapping;local before=tone[c.field]
        h.run(root,function() tone.fail_write=c.field end)
        assert(tone[c.field]==c.value,c.field)
        h.actions.change(c.toggle,false);h.render();assert(tone[c.field]==c.value)
        tone.fail_write=nil;h.render();h.run(root);assert(tone[c.field]==before,c.field)
    end
end)
test("pending scene restoration completes with the whole mod disabled then stops reading",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function() tone.fail_write="_Ev" end);h.actions.change("enabled",false)
    h.render();assert(tone._Ev==1);tone.fail_write=nil;h.render();assert(tone._Ev==2.5)
    local reads=h.source_reads._Ev;local conversions=h.conversions
    for _=1,100 do h.render();h.run(root) end
    assert(h.source_reads._Ev==reads and h.conversions==conversions)
end)
test("a pending scene field cannot turn its previous override into a new baseline",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function() tone.fail_write="_Ev" end)
    for _=1,5 do h.render();h.run(root) end
    tone.fail_write=nil;h.render();assert(tone._Ev==2.5)
    h.run(root);assert(tone._Ev==2.5)
end)
test("pending scene restoration keeps a newer game write",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function() tone.fail_write="_Ev" end);tone.fail_write=nil;tone._Ev=7
    h.actions.change("custom_ev",false);h.render();h.run(root);assert(tone._Ev==7)
end)
test("nested failed scene restores unwind their inner and outer baselines in order",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function()
        h.actions.change("ev",3)
        h.run(root,function() tone.fail_write="_Ev" end)
    end)
    assert(tone._Ev==3);h.actions.change("custom_ev",false);tone.fail_write=nil;h.render()
    assert(tone._Ev==2.5)
end)
test("several nested failed scene restores retain every baseline",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function()
        h.actions.change("ev",2);h.run(root,function()
            h.actions.change("ev",3);h.run(root,function() tone.fail_write="_Ev" end)
        end)
    end)
    h.actions.change("custom_ev",false);tone.fail_write=nil;h.render();assert(tone._Ev==2.5)
end)
test("a restoration setter that throws after writing does not repeat its write",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local root=h.make_root();local tone=root._SnowToneMapping
    local original=tone.set_field;local restored=0
    tone.set_field=function(self,key,value)
        original(self,key,value)
        if key=="_Ev" and value==2.5 then restored=restored+1;error("restoration threw after writing") end
    end
    h.run(root);assert(tone._Ev==2.5 and restored==1)
    h.actions.change("custom_ev",false);h.render();h.render();assert(tone._Ev==2.5 and restored==1)
end)
test("independent scene fields restore while exposure remains pending",function()
    local h=boot({custom_ev=true,ev=1,custom_contrast=true,contrast=1.4});h.draw()
    local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function() tone.fail_write="_Ev" end)
    assert(tone._Contrast==.8 and tone._Ev==1)
    h.run(root,function(o) assert(o._SnowToneMapping._Contrast==1.4) end)
    assert(tone._Contrast==.8 and tone._Ev==1)
    h.actions.change("custom_ev",false);tone.fail_write=nil;h.render();assert(tone._Ev==2.5)
end)
test("script reset retries pending scene restoration",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function() tone.fail_write="_Ev" end);tone.fail_write=nil
    h.callbacks.on_script_reset();assert(tone._Ev==2.5)
    h.run(root);assert(tone._Ev==2.5)
end)
test("scene recovery has a bounded retry budget and stops accepting writes while full",function()
    local h=boot({custom_ev=true,ev=1});h.draw();local roots={}
    for i=1,70 do
        local root=h.make_root();roots[i]=root
        h.run(root,function(o) o._SnowToneMapping.fail_write="_Ev" end)
        assert(root._SnowToneMapping._Ev==(i<=64 and 1 or 2.5))
    end
    local reads=h.source_reads._Ev;h.render();assert(h.source_reads._Ev-reads==64)
    h.actions.change("enabled",false)
    for _,root in ipairs(roots) do root._SnowToneMapping.fail_write=nil end
    h.render();for _,root in ipairs(roots) do assert(root._SnowToneMapping._Ev==2.5) end
    reads=h.source_reads._Ev;h.render();assert(h.source_reads._Ev==reads)
end)

test("proximity categories persist through UI, config reload and custom presets",function()
    local h=boot(nil,{mock_proximity=true});h.draw();h.flush()
    for _,control in ipairs(settings.proximity_controls) do
        assert(h.view.caps[control.cap] and not h.proximity_cfg[control.key])
        h.ui[control.label]=true
    end
    h.draw();h.flush();h.ui["Apply only to your hunter"]=true;h.draw();h.flush();h.callbacks.on_config_save();h.actions.save_slot(1,"Characters")
    for _,control in ipairs(settings.proximity_controls) do
        assert(h.saved[control.key] and h.saved_slots["1"].settings[control.key])
    end
    assert(h.saved.hunter_fade_self_only and h.saved_slots["1"].settings.hunter_fade_self_only)
    local reloaded=boot(h.saved,{mock_proximity=true,slots=h.saved_slots});reloaded.draw()
    assert(reloaded.proximity_cfg.hunter_fade_self_only)
    for _,control in ipairs(settings.proximity_controls) do assert(reloaded.proximity_cfg[control.key]) end
    reloaded.actions.apply_shadow_preset("SD Shadows")
    for _,control in ipairs(settings.proximity_controls) do assert(reloaded.proximity_cfg[control.key]) end
    for _,name in ipairs({"Vanilla+","Realistic [WIP]"}) do
        reloaded.actions.apply_builtin(name)
        assert(reloaded.proximity_cfg.disable_hunter_fade and not reloaded.proximity_cfg.hunter_fade_self_only
            and not reloaded.proximity_cfg.disable_buddy_fade and not reloaded.proximity_cfg.disable_npc_fade)
    end
    reloaded.actions.apply_builtin("Vanilla")
    for _,control in ipairs(settings.proximity_controls) do assert(not reloaded.proximity_cfg[control.key]) end
    reloaded.actions.load_slot(1)
    assert(reloaded.proximity_cfg.hunter_fade_self_only)
    for _,control in ipairs(settings.proximity_controls) do assert(reloaded.proximity_cfg[control.key]) end
    reloaded.actions.change("enabled",false);reloaded.render();assert(reloaded.proximity_ticks==1)
    reloaded.callbacks.on_script_reset();assert(reloaded.proximity_reset)
end)

test("image module initialization failure leaves unrelated modules usable",function()
    local previous=package.loaded["RiseRehydrated/image"]
    package.loaded["RiseRehydrated/image"]=function() error("injected image initialization failure") end
    local h=boot(nil,{mock_shadows=true,mock_proximity=true,mock_fov=true})
    package.loaded["RiseRehydrated/image"]=previous
    h.draw();h.render()
    assert(not h.view.caps.contrast and not h.view.caps.gamma and not h.view.caps.exposure)
    assert(h.view.caps.shadow_resolution and h.view.caps.proximity_hunter and h.view.caps.fov)
    h.callbacks.on_script_reset();assert(h.shadow_reset and h.proximity_reset and h.fov_reset)
end)

test("obsolete helper module names are never required",function()
    local old={"native","dithering","proximity_fade","fov","exposure","shadow_detail"}
    local loaded,preloads={},{};local calls=0
    for _,name in ipairs(old) do
        local key="RiseRehydrated/"..name
        loaded[key]=package.loaded[key];preloads[key]=package.preload[key];package.loaded[key]=nil
        package.preload[key]=function() calls=calls+1;error("obsolete helper loaded") end
    end
    local h=boot({custom_contrast=true,contrast=1.2});h.draw();h.render()
    local root=h.make_root();h.run(root,function(r) assert(r._SnowToneMapping._Contrast==1.2) end)
    assert(root._SnowToneMapping._Contrast==.8 and calls==0)
    h.callbacks.on_script_reset()
    for _,name in ipairs(old) do
        local key="RiseRehydrated/"..name;package.loaded[key]=loaded[key];package.preload[key]=preloads[key]
    end
end)


test("inactive scene consumers skip conversion while contextual EV still activates the hook",function()
    local h=boot(nil,{mock_environment=true});local root=h.make_root()
    for _=1,120 do h.run(root);h.render() end
    check((h.conversions or 0)==0 and next(h.source_reads)==nil and not h.display_reads.HDRMode)
    h.draw();h.actions.change("environment_rules",{["m01:3:day"]={enabled=true,custom_ev=true,ev=2}})
    h.actions.change("environment_profiles",true);h.render()
    h.run(root,function(r) check(r._SnowToneMapping._Ev==2) end)
    check(h.conversions==1 and root._SnowToneMapping._Ev==2.5)
    h.actions.change("environment_profiles",false);h.render()
    local conversions=h.conversions
    for _=1,120 do h.run(root);h.render() end
    check(h.conversions==conversions)
end)

test("scene observation reads only the groups needed by active consumers",function()
    local h=boot({custom_fog_density=true},{mock_atmosphere=true})
    local root=h.make_root();h.run(root)
    check(h.source_refs._SnowFog==1 and not h.source_refs._SnowSoftBloom and not h.source_refs._SnowToneMapping)
    check(h.atmosphere_observed.fog==root._SnowFog and not h.atmosphere_observed.bloom)
    local sharp=boot({custom_sharpness=true},{mock_native=true})
    sharp.run(sharp.make_root())
    check(sharp.source_refs._SnowToneMapping==1 and not sharp.source_refs._SnowSoftBloom and not sharp.source_refs._SnowFog)
end)


test("status glow receives activation ticks and stops after reset",function()
    local h=boot({custom_buff_glow=true},{mock_buff=true})
    h.render();check(h.buff_ticks==1,"first runtime tick should reach deferred status-glow registration")
    h.callbacks.on_script_reset();h.render()
    check(h.buff_ticks==1 and h.buff_reset,"stopped modules must not request new registrations")
end)

test("exact image type guard does not request its name",function()
    local h=boot({custom_contrast=true,contrast=1.25});local object=h.make_root()
    object:get_type_definition().get_full_name=function()error("type name queried")end
    h.run(object,function(x)check(x._SnowToneMapping._Contrast==1.25,"image override applied")end)
    check(#h.logs==0,"exact guard must not query the type name")
end)

test("nested image observations and rollback entries stay with their own source",function()
    local h=boot({custom_ev=true,ev=1,custom_contrast=true,contrast=1.4,custom_fog_density=true},{mock_atmosphere=true})
    local outer,inner=h.make_root(),h.make_root()
    h.run(outer,function()
        check(outer._SnowToneMapping._Ev==1 and outer._SnowToneMapping._Contrast==1.4)
        h.atmosphere_cfg.ev=3
        h.run(inner,function(x) check(x._SnowToneMapping._Ev==3) end)
        check(h.atmosphere_observed.fog==inner._SnowFog)
        check(inner._SnowToneMapping._Ev==2.5 and outer._SnowToneMapping._Ev==1)
    end)
    check(h.atmosphere_observed.fog==outer._SnowFog)
    check(outer._SnowToneMapping._Ev==2.5 and outer._SnowToneMapping._Contrast==.8 and #h.logs==0)
end)

test("image pre failure preserves that invocation's observation after rolling back earlier fields",function()
    local h=boot({custom_ev=true,ev=1,custom_contrast=true,contrast=1.4,custom_fog_density=true},{mock_atmosphere=true})
    local root=h.make_root();root._SnowToneMapping.fail_write="_Ev"
    h.run(root,function(x)check(x._SnowToneMapping._Contrast==.8 and x._SnowToneMapping._Ev==2.5)end)
    check(h.atmosphere_observed.fog==root._SnowFog and #h.logs>0)
    root._SnowToneMapping.fail_write=nil;h.run(root)
    check(root._SnowToneMapping._Ev==2.5 and root._SnowToneMapping._Contrast==.8)
end)

test("shared image observation storage preserves nested pending baselines after disable",function()
    local h=boot({custom_ev=true,ev=1,custom_fog_density=true},{mock_atmosphere=true});h.draw()
    local root=h.make_root();local tone=root._SnowToneMapping
    h.run(root,function()
        h.actions.change("ev",3)
        h.run(root,function()tone.fail_write="_Ev"end)
    end)
    check(tone._Ev==3 and h.atmosphere_observed.fog==root._SnowFog)
    h.actions.change("custom_ev",false);tone.fail_write=nil;h.render()
    check(tone._Ev==2.5)
    h.callbacks.on_script_reset();check(tone._Ev==2.5)
end)

-- Shared shadow scene lifecycle --------------------------------------------
local function shadow_scene_host(reader,on_variance,on_detail,only_detail)
    local modules={}
    modules.shadows=function(cfg,status,fail,host)
        status.shadows={};host.shadow_scene_cfg=cfg
        return {resolution=true,variance=true,current_scene=not only_detail and reader or nil,
            tick=function(shared)if on_variance then return on_variance(shared,host,fail)end end,reset=function()end}
    end
    modules.shadow_tweaks=function(cfg,status,fail,host)
        status.shadow_detail={controls={}}
        return {available=true,current_scene=reader,
            tick=function(shared)if on_detail then return on_detail(shared,host,fail)end end,reset=function()end}
    end
    return boot({}, {shadow_scene_modules=modules})
end

test("shadow updates share one lazy scene read and refresh it next frame",function()
    local reads=0;local current={};local address=101;local seen={}
    local h=shadow_scene_host(function()reads=reads+1;return current,address end,
        function(shared)local scene,id=shared();seen[#seen+1]={scene,id};current={};address=address+1 end,
        function(shared)local scene,id=shared();local previous=seen[#seen];check(scene==previous[1] and id==previous[2])end)
    h.render();h.render();check(reads==2 and seen[1][1]~=seen[2][1] and seen[2][2]==102)
end)

test("unused shadow scene readers do no work including resolution-only updates",function()
    local h=shadow_scene_host(function()error("unrequested scene read")end)
    h.shadow_scene_cfg.custom_shadow_resolution=true;h.render();h.shadow_scene_cfg.enabled=false;h.render()
end)

test("the detail consumer can read a scene with variance inactive or unavailable",function()
    for _,fallback in ipairs({false,true})do
        local reads,observed=0,0;local scene={}
        local h=shadow_scene_host(function()reads=reads+1;return scene,303 end,nil,
            function(shared)local object,id=shared();check(object==scene and id==303);observed=observed+1 end,fallback)
        h.render();h.render();check(reads==2 and observed==2)
    end
end)

test("shared scene failures retain their value and retry in the next update",function()
    local reads,failed=0,true;local sentinel={};local seen={}
    local function consume(shared)
        local ok,value=pcall(shared);seen[#seen+1]={ok,value}
    end
    local h=shadow_scene_host(function()reads=reads+1;if failed then error(sentinel,0)end;return 17,19 end,consume,consume)
    h.render();check(reads==1 and not seen[1][1] and seen[1][2]==sentinel and seen[2][2]==sentinel)
    failed=false;h.render();check(reads==2 and seen[3][1] and seen[3][2]==17 and seen[4][2]==17)
end)

test("nested rendering snapshots restore the outer shadow scene",function()
    local reads,level=0,0;local scenes={{},{}};local seen={}
    local h
    h=shadow_scene_host(function()reads=reads+1;return scenes[level+1],level+1 end,
        function(shared)
            local scene,id=shared();check(scene==scenes[level+1] and id==level+1)
            if level==0 then level=1;h.render();level=0 end
            local again,number=shared();check(again==scene and number==id)
        end,
        function(shared)local scene,id=shared();check(scene==scenes[level+1] and id==level+1);seen[#seen+1]=id end)
    h.render();check(reads==2 and seen[1]==2 and seen[2]==1)
end)

test("reentry during the native scene read cannot consume a half-filled result",function()
    local reads,entered=0,false;local scene={};local nested={};local seen={};local h
    local function consume(shared)
        local object,id=shared();check((object==scene and id==71)or(object==nested and id==72));seen[#seen+1]=id
    end
    h=shadow_scene_host(function()
        reads=reads+1
        if not entered then entered=true;h.render();return scene,71 end
        return nested,72
    end,consume,consume)
    h.render();check(reads==2 and #seen==4 and seen[1]==72 and seen[2]==72 and seen[3]==71 and seen[4]==71)
end)

test("one shadow tick failure does not discard the scene for the other module",function()
    local reads,observed=0,0
    local h=shadow_scene_host(function()reads=reads+1;return 11,12 end,
        function(shared)check(shared()==11);error("variance failure")end,
        function(shared)local scene,id=shared();check(scene==11 and id==12);observed=observed+1 end)
    h.render();h.render();check(reads==2 and observed==2)
end)

test("the shared snapshot releases scene wrappers at the end of each update pair",function()
    local weak=setmetatable({}, {__mode="k"})
    local function consume(shared)check(shared()~=nil)end
    local h=shadow_scene_host(function()local scene={};weak[scene]=true;return scene,11 end,consume,consume)
    h.render();collectgarbage("collect");check(next(weak)==nil)
end)


test("menu effects apply immediately while saving waits for input to settle",function()
 local h=boot();h.draw();h.actions.change("custom_ev",true);h.actions.change("ev",1)
 local root=h.make_root();h.run(root,function(r)assert(r._SnowToneMapping._Ev==1)end)
 h.now=.2;h.render();assert(not h.saved)
 h.actions.change("ev",2);h.now=.5;h.render();assert(not h.saved)
 h.now=.56;h.render();assert(h.saved.ev==2)
end)
test("closing the menu does not strand deferred settings",function()
 local h=boot();h.draw();h.actions.change("ev",3);h.now=1;h.render();assert(h.saved.ev==3)
end)
test("reset flushes pending settings without a menu draw",function()
 local h=boot();h.draw();h.actions.change("ev",-2);h.callbacks.on_script_reset();assert(h.saved.ev==-2)
end)
test("failed delayed save reports an error and retries without frame-by-frame writes",function()
 local fail={save_fail=true};local h=boot(nil,fail);h.draw();h.actions.change("ev",4);h.now=.4;h.render()
 local attempts=h.save_attempts;assert(attempts==1);for _=1,50 do h.render()end;assert(h.save_attempts==attempts)
 fail.save_fail=false;h.now=1.5;h.render();assert(h.saved.ev==4)
end)


test("coordinator unrelated edits retain compiled rules and an active transition",function()
    local h=boot({environment_profiles=true,environment_transition=15,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=1},["m01:4:any"]={custom_ev=true,ev=3}}},
        {real_environment=true,mock_atmosphere=true})
    h.draw();local e=h.environment_host;check(e.api.view.available)
    local compiled=0
    setmetatable(e.cfg.environment_rules,{__pairs=function(t) compiled=compiled+1;return next,t,nil end})
    h.render();e.player.area=4;h.now=.21;h.render();h.now=1.21;h.render()
    local before,reads=e.e.ev,compiled
    check(e.view.transition and before>1 and before<3)
    h.actions.change("gamma",1.7);h.now=1.22;h.render()
    check(e.view.transition and e.e.ev>before and e.e.ev<3,"unrelated edit ended the transition")
    check(compiled==reads,"unrelated edit recompiled environment rules")
end)

test("every preset action saves after settling or immediately on reset",function()
    local cases={
        {apply=function(a) a.apply_builtin("Vanilla") end,key="custom_ev",value=false},
        {apply=function(a) a.apply_shadow_preset("HD Shadows") end,key="shadow_resolution",value=3584},
        {apply=function(a) a.load_slot(1) end,key="ev",value=-3},
    }
    for _,case in ipairs(cases) do
        for _,reset in ipairs({false,true}) do
            local h=boot({custom_ev=true,ev=4},{slots={
                ["1"]={name="Saved look",settings={custom_ev=true,ev=-3}}}})
            h.draw();case.apply(h.actions);check(not h.saved,"preset saved before settling")
            h.now=.2;h.render();check(not h.saved,"preset saved before its deadline")
            if reset then h.callbacks.on_script_reset() else h.now=.36;h.render() end
            check(h.saved and h.saved[case.key]==case.value,"preset action lost its pending write")
        end
    end
end)

test("coordinator global exposure fog and tonemapping edits resolve active profiles",function()
    local h=boot({environment_profiles=true,custom_ev=true,ev=1,custom_fog_opacity=true,fog_opacity=.2,
        environment_rules={["m01:*:any"]={custom_fog_density=true,fog_density=.4}}},
        {real_environment=true,mock_atmosphere=true})
    h.draw();local e=h.environment_host;local resolve=settings.environment_resolve;local resolves=0
    settings.environment_resolve=function(...) resolves=resolves+1;return resolve(...) end
    local ok,err=pcall(function()
        h.render();check(e.view.map=="m01" and e.e.ev==1 and e.e.fog_opacity==.2,e.view.reason)
        for _,change in ipairs({{"ev",2},{"fog_opacity",.6},{"disable_tonemapping",true},{"disable_tonemapping",false}}) do
            local before=resolves;h.actions.change(change[1],change[2]);h.now=h.now+.01;h.render()
            check(resolves>before,"relevant global edit did not resolve profiles: "..change[1])
            check(e.e[change[1]]==change[2],"effective value did not follow the global edit")
        end
        check(e.e.ev==2 and e.e.fog_opacity==.6 and e.e.fog_density==.4)
    end)
    settings.environment_resolve=resolve;check(ok,err)
end)


test("3584 survives active-settings and custom-preset JSON",function()
    local h=boot({custom_shadow_resolution=true,shadow_resolution=3584},{mock_shadows=true})
    h.callbacks.on_config_save();check(h.saved.shadow_resolution==3584)
    h.ui.Name="Intermediate shadows";h.ui["Save custom preset"]=true;h.draw()
    check(h.saved_slots["1"].settings.shadow_resolution==3584)
    local reloaded=boot(h.saved,{mock_shadows=true,slots=h.saved_slots});reloaded.draw()
    check(reloaded.config.shadow_resolution==3584)
    reloaded.config.shadow_resolution=2048;reloaded.ui.Load=true;reloaded.draw()
    check(reloaded.config.shadow_resolution==3584 and reloaded.config.custom_shadow_resolution)
    reloaded.ui["HD Shadows"]=true;reloaded.draw();check(reloaded.config.shadow_resolution==3584)
end)

for _,stage_available in ipairs({true,false}) do
    test("situational fade capability follows the stage route: "..tostring(stage_available),function()
        local previous=package.loaded["RiseRehydrated/scenery_fade"]
        package.loaded["RiseRehydrated/scenery_fade"]=function()
            return {available=true,camera_available=true,stage_available=stage_available,
                tick=function() end,reset=function() end}
        end
        local h=boot()
        package.loaded["RiseRehydrated/scenery_fade"]=previous
        h.draw()
        check(h.view.caps.scenery==true,"camera scenery route must remain available in both cases")
        check(h.view.caps.scenery_extra==stage_available,
            "situational fade capability must follow the stage route, not the combined scenery route")
    end)
end

print(tostring(count).." behavioral tests passed (mock host, not in-game validation).")
