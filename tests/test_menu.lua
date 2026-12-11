-- Test helpers --------------------------------------------------------------
local settings=require("RiseRehydrated/settings")
local count=0
local function test(name,fn) fn();count=count+1;print("PASS menu: "..name) end
local RED,PETAL,GRAY=0xFF6666FF,0xFFC8ACF4,0xFF87828A
-- options.full_api adds the optional bindings found in current REFramework builds
-- (style colors, font size, draw list, cursor placement).
-- options.old_api removes ImGuiStyleVar, matching REFramework v1.5.9.1.
local function boot(options)
    options=options or {}
    local h={cfg=settings.defaults(),click={},values={},labels={},ranges={},events={},depth={},disabled={},
        colors={},formats={},defaults={},headers={},titles={},controls={},nodes={},path={},trace={},button_rows={},
        widths={},cursor_x=30,spacing=0,style_vars={},style_values={},style_colors={},fonts={},rules={},ids={}}
    local menu=assert(loadfile("reframework/autorun/RiseRehydrated/menu.lua"))()
    local function push(key) h.depth[key]=(h.depth[key] or 0)+1 end
    local function pop(key,n) h.depth[key]=(h.depth[key] or 0)-(n or 1);assert(h.depth[key]>=0,"unbalanced "..key) end
    local function disabled() for _,v in ipairs(h.disabled) do if v then return true end end;return false end
    local pending_open, pending_condition, next_width, next_x, same_row, current_header, current_group, last_item, tooltip_source
    -- "Visible###id" keeps the ImGui ID stable; tests address nodes by that ID.
    local function split(label)
        local visible,id=label:match("^(.-)###(.+)$")
        return visible or label,id or label
    end
    local function node(label, header)
        local visible,id=split(label)
        h.labels[visible]=true;h.labels[id]=true
        if header then h.headers[#h.headers+1]=id;h.titles[id]=visible;current_header=id;current_group=nil end
        if pending_open~=nil then h.defaults[id]=pending_open end
        local value=true
        if options.defaults and pending_condition==1 then h.nodes[id]=pending_open end
        if options.defaults and h.nodes[id]==nil then h.nodes[id]=pending_open~=false end
        if options.defaults then value=h.nodes[id] end
        pending_open=nil;pending_condition=nil
        if options.nodes and options.nodes[id]~=nil then value=options.nodes[id] end
        if (header and options.collapse) or (not header and options.closed) then value=false end
        assert(not disabled(),"navigation must remain usable with the mod disabled")
        return value
    end
    local function record(label,kind)
        local raw=label;label=label:gsub("^##",""):gsub("###.*$","")
        h.labels[label]=true
        local item={label=label,raw=raw,kind=kind,header=current_header,group=current_group,path=table.concat(h.path,"/"),
            disabled=disabled(),width=next_width,cursor_x=next_x or h.cursor_x,id_scope=table.concat(h.ids,"/"),face=h.face}
        local key=item.id_scope:find("environment_editor",1,true) and "Rule / "..label or label
        h.controls[key]=item;h.trace[#h.trace+1]=item;next_width=nil;next_x=nil;same_row=false
        last_item=key
        return key
    end
    imgui={
        ImGuiStyleVar={ItemSpacing=1,FramePadding=2,FrameRounding=3},
        tree_node=function(label) if not node(label,false) then return false end;push("tree");h.path[#h.path+1]=split(label);h.cursor_x=h.cursor_x+20;return true end,
        tree_pop=function() pop("tree");table.remove(h.path);h.cursor_x=h.cursor_x-20 end,
        collapsing_header=function(label) return node(label,true) end,
        text=function(label)
            assert(utf8.len(label),"valid UTF-8 required");h.labels[label]=true
            h.trace[#h.trace+1]={label=label,kind="text",tooltip=(h.depth.tooltip or 0)>0,tooltip_source=tooltip_source,cursor_x=h.cursor_x,header=current_header,group=current_group,face=h.face}
        end,
        text_colored=function(label,color)
            h.formats[#h.formats+1]=label;label=label:gsub("%%%%","%%");imgui.text(label);h.colors[label]=color;h.trace[#h.trace].color=color
            if (color==PETAL or color==GRAY) and label:upper()==label and label:find("%a") and current_header then current_group=label;h.trace[#h.trace].heading=true end
        end,
        same_line=function() same_row=true end,spacing=function() h.spacing=h.spacing+1 end,separator=function() h.separators=(h.separators or 0)+1 end,
        push_id=function(id) push("id");h.ids[#h.ids+1]=tostring(id) end,
        pop_id=function() pop("id");table.remove(h.ids) end,
        push_item_width=function() push("width") end,pop_item_width=function() pop("width") end,
        indent=function(value) push("indent");h.cursor_x=h.cursor_x+value end,
        unindent=function(value) pop("indent");h.cursor_x=h.cursor_x-value end,
        set_next_item_open=function(value,condition) assert(condition==2 or condition==1);pending_open=value;pending_condition=condition end,
        set_next_item_width=function(value) assert(value>0);next_width=value;h.widths[#h.widths+1]=value end,
        get_window_size=function() return {x=options.width or 1100,y=900} end,
        get_cursor_pos=function() return {x=h.cursor_x,y=0} end,
        calc_text_size=function(value) local scale=options.font_scale or 1;return {x=assert(utf8.len(value))*7*scale,y=14*scale} end,
        push_style_var=function(index,value)
            assert(type(index)=="number","style var index")
            local vector=index==1 or index==2 or index==4 or index==6
            assert(vector==(type(value)=="table" and value.x~=nil),"style var value type must match the variable")
            if (h.depth.tooltip or 0)>0 then h.tooltip_vars=(h.tooltip_vars or 0)+1 else h.style_vars[#h.style_vars+1]=index;h.style_values[index]=value end;push("style")
        end,
        pop_style_var=function(n) pop("style",n or 1) end,
        is_item_hovered=function() return not options.no_hover end,
        begin_tooltip=function() push("tooltip");tooltip_source=last_item end,end_tooltip=function() pop("tooltip");tooltip_source=nil end,
        begin_disabled=function(value) assert(type(value)=="boolean","nil defaults to disabled in REFramework");h.disabled[#h.disabled+1]=value end,
        end_disabled=function() assert(#h.disabled>0);table.remove(h.disabled) end,
        button=function(label,size) h.button_rows[label]={same_line=same_row,size=size};local key=record(label,"button");local value=h.click[key];h.click[key]=nil;return not disabled() and value==true end,
    }
    if options.full_api then
        imgui.ImGuiStyleVar={ItemSpacing=1,FramePadding=2,FrameRounding=3,ItemInnerSpacing=4,GrabRounding=5,WindowPadding=6,PopupRounding=7,ImageBorderSize=options.image_border or 22}
        imgui.push_style_color=function(index,color)
            assert(math.type(index)=="integer" and index>=0 and index<=29,"stable ImGuiCol index")
            for _,c in ipairs({color.x,color.y,color.z,color.w}) do assert(c>=0 and c<=1,"normalized RGBA") end
            h.style_colors[#h.style_colors+1]=index;push("color")
        end
        imgui.pop_style_color=function(n) pop("color",n or 1) end
        imgui.get_default_font_size=function() return 16 end
        imgui.push_font_size=function(size) assert(size>0);h.fonts[#h.fonts+1]=size;push("font") end
        imgui.pop_font_size=function() pop("font") end
        imgui.get_cursor_screen_pos=function() return {x=100+h.cursor_x,y=200} end
        imgui.get_window_draw_list=function()
            return {add_rect_filled_multi_color=function(_,a,b,c1,c2,c3,c4) h.rules[#h.rules+1]={a,b,c1,c2,c3,c4} end}
        end
        imgui.set_cursor_pos=function(pos) assert(pos.x>=h.cursor_x,"columns move right");next_x=pos.x end
        imgui.small_button=function(label) h.small_buttons=(h.small_buttons or 0)+1;return imgui.button(label) end
    end
    if options.font_api then
        h.font_loads={};h.font_pushes={}
        imgui.get_default_font_size=function() return options.base_size or 16 end
        imgui.load_font=function(path,size,ranges)
            h.font_loads[#h.font_loads+1]={path=path,size=size,ranges=ranges}
            if options.font_failure=="throw" then error("Font file unavailable") end
            if options.font_failure=="nil" then return nil end
            if options.font_failure=="negative" then return -1 end
            return 0 -- REFramework font handles start at zero.
        end
        imgui.push_font=function(handle,size)
            assert(handle==0 and not h.face,"valid handle and no inherited custom font")
            h.face="title";h.font_pushes[#h.font_pushes+1]=size;push("font")
        end
        imgui.pop_font=function() assert(h.face=="title");h.face=nil;pop("font") end
        if options.font_api=="incomplete" then imgui.pop_font=nil end
    end
    if options.old_api then imgui.ImGuiStyleVar=nil end
    local function control(label,value)
        label=record(label,"control")
        local new=h.values[label];h.values[label]=nil
        if new~=nil and not disabled() then return true,new end
        return false,value
    end
    imgui.checkbox=control;imgui.input_text=control
    imgui.combo=function(label,value,items)
        local changed,new=control(label,value)
        local key=label:gsub("^##","")
        if h.controls[key] then h.controls[key].items=items;h.controls[key].value=value end
        return changed,new
    end
    Vector3f={new=function(x,y,z) return {x=x,y=y,z=z} end}
    Vector2f={new=function(x,y) return {x=x,y=y} end}
    Vector4f={new=function(x,y,z,w) return {x=x,y=y,z=z,w=w} end}
    imgui.color_edit3=control
    imgui.drag_float=function() error("Native scalars must retain their slider controls") end
    imgui.slider_float=function(label,value,lo,hi,format)
        assert(lo<=hi,"invalid slider interval");h.ranges[label:gsub("^##","")]={lo,hi}
        assert(type(format)=="string" and select(2,format:gsub("%%[^%%]",""))==1,"one printf conversion per slider format")
        local key=record(label,"control");h.controls[key].format=format;h.controls[key].slider=true
        local new=h.values[key];h.values[key]=nil
        if new~=nil and not disabled() then return true,new end
        return false,value
    end
    for _,components in ipairs({2,4}) do
        imgui["drag_float"..components]=function(label,value,speed,lo,hi,format)
            assert(speed>0 and lo<hi and format=="%.6f")
            local key=label:gsub("^##","")
            h.ranges[key]={lo,hi}
            local changed,new=control(label,value)
            h.controls[key].components=components;h.controls[key].unbounded=true
            return changed,new
        end
    end
    h.view={version="1.0.0",hdr="SDR",slots={},caps={scenery=true,sharpness=true,
        contrast=true,exposure=true,exposure_mode=true,tonemapping=true,gamma=true,brightness=true,
        bloom=true,bloom_intensity=true,bloom_threshold=true,luts=true,lut_paths=true,
        fog=true,fog_density=true,fog_opacity=true,fog_distance=true,far_fog=true,fog_color=true,far_fog_color=true}}
    local actions={
        change=function(k,v) h.cfg[k]=v;settings.apply(h.cfg,h.cfg) end,
        apply_builtin=function(name) settings.apply(h.cfg,settings.builtin(name,h.cfg));h.events.preset=name end,
        save_slot=function(i,name) h.events.saved=i;h.view.slots[i]={name=settings.clean_name(name),settings=settings.preset_snapshot(h.cfg)} end,
        load_slot=function(i) h.events.loaded=i;settings.apply_preset(h.cfg,h.view.slots[i].settings) end,
        delete_slot=function(i) h.events.deleted=i;h.view.slots[i]=nil end,
        refresh_preset_files=function() h.events.share_refresh=(h.events.share_refresh or 0)+1 end,
        export_slot=function(i) h.events.export=i end,
        import_file=function(i,file) h.events.import={i,file} end,
        refresh_custom_luts=function() h.events.refresh=(h.events.refresh or 0)+1 end,
        refresh_environment=function() h.events.environment_refresh=(h.events.environment_refresh or 0)+1 end,
        apply_shadow_preset=function(name) settings.apply(h.cfg,settings.shadow_preset(h.cfg,name));h.events.shadow_preset=name end,
        environment_rule=function(key,rule)
            local rules={};for name,value in pairs(h.cfg.environment_rules) do rules[name]=value end
            rules[key]=settings.environment_rule(rule);h.cfg.environment_rules=rules;settings.apply(h.cfg,h.cfg)
        end,
    }
    h.draw=function()
        menu.draw(h.cfg,h.view,actions)
        for k,v in pairs(h.depth) do assert(v==0,"leaked "..k) end
        assert(#h.disabled==0,"leaked disabled state")
        assert(#h.ids==0,"leaked ID scope")
    end
    h.initialize_font=menu.init_title_font
    h.initialize_font()
    return h
end
local function red_labels(h)
    local out={}
    for _,item in ipairs(h.trace) do if item.color==RED then out[#out+1]=item.label end end
    return table.concat(out," ")
end


test("share controls wait for discovery and reflect the selected slot and file",function()
    local function tooltip(h,label)
        local lines={}
        for _,item in ipairs(h.trace) do
            if item.tooltip_source==label and item.label~=label then lines[#lines+1]=item.label end
        end
        return table.concat(lines," ")
    end
    local h=boot({nodes={["Share presets"]=false}})
    h.view.preset_files={available=true,ready=false,files={},invalid={},labels={}}
    h.draw()
    assert(not h.events.share_refresh and h.defaults["Share presets"]==false)
    h=boot()
    local share={available=true,ready=false,files={},invalid={},labels={}}
    h.view.preset_files=share
    h.draw()
    assert(h.events.share_refresh==1 and h.controls["Export preset"].disabled)
    assert(h.controls["Import to slot 1"].disabled and not h.labels["Preset file"])
    assert(not h.labels["No preset files found. Put them in the shared_presets folder and press Refresh preset files."])
    assert(h.labels["Export a slot to share it, or import a preset file someone shared with you. Preset files go in reframework\\data\\RiseRehydrated\\shared_presets."])
    assert(tooltip(h,"Export preset"):find("Save the look in this slot as a file in the shared_presets folder, ready to share. A file with the same name is replaced.",1,true))
    assert(tooltip(h,"Refresh preset files"):find("Discover added or removed preset files.",1,true))
    assert(tooltip(h,"Import to slot 1"):find("Copy the selected preset file into this slot. Other slots are unchanged.",1,true))
    share.ready=true;h.draw()
    assert(h.events.share_refresh==1 and h.labels["No preset files found. Put them in the shared_presets folder and press Refresh preset files."])
    share.files={{file="Look.json",settings={}}};share.labels={"Look (Look.json)"}
    h.click["Import to slot 1"]=true;h.draw()
    assert(h.events.import[1]==1 and h.events.import[2]=="Look.json")
    h.view.slots[1]={name="Old look"};h.draw()
    assert(not h.controls["Overwrite slot 1"].disabled and not h.controls["Export preset"].disabled)
    assert(tooltip(h,"Overwrite slot 1"):find("Replace the look in this slot with the selected preset file. Other slots are unchanged.",1,true))
    h=boot();h.view.preset_files={available=false}
    h.draw()
    assert(h.labels["Importing presets needs a newer REFramework build."])
    assert(not h.controls["Import to slot 1"] and not h.controls["Refresh preset files"])
end)


test("missing LUT advice waits for discovery and tracks library refresh",function()
    local h=boot()
    local library={available=true,scanned=false,entries={}}
    h.view.lut={custom=library}
    h.view.preset_files={available=true,ready=true,
        files={{file="Look.json",settings=settings.preset_snapshot({lut_custom="custom:author/grade.tex"})}},
        labels={"Look (Look.json)"},invalid={},
        missing_luts=require("RiseRehydrated/preset_files").missing_luts}
    local warning_text="This preset uses custom LUTs you don't have. Neutral is used until you add them to the custom_lut folder and press Refresh custom LUTs:"
    local path="custom_lut\\author\\grade.tex.28"
    local function draw()
        h.trace={};h.labels={};h.draw()
        local lines={}
        for _,item in ipairs(h.trace) do
            if item.color==RED and not item.tooltip then lines[#lines+1]=item.label end
        end
        return table.concat(lines," ")
    end
    assert(not draw():find("This preset uses",1,true) and not h.labels[path])
    library.scanned=true
    assert(draw():find(warning_text,1,true) and h.labels[path])
    library.entries={settings.lut_replacement("custom:author/grade.tex")}
    assert(not draw():find("This preset uses",1,true) and not h.labels[path])
end)

test("invalid presets start folded and list failures appear as warnings",function()
    local h=boot({nodes={["Invalid preset files"]=false}})
    local invalid={"Broken.json: could not be read","Foreign.json: not a Rise Rehydrated preset"}
    local message="Could not list preset files. Please check the REFramework log."
    h.view.preset_files={available=true,ready=true,files={},invalid=invalid,error=message}
    h.draw()
    assert(h.defaults["Invalid preset files"]==false)
    for _,line in ipairs(invalid) do assert(not h.labels[line],line) end
    assert(h.colors[message]==RED)
    h=boot()
    h.view.preset_files={available=true,ready=true,files={},invalid=invalid}
    h.draw()
    for _,line in ipairs(invalid) do assert(h.labels[line],line) end
end)

-- Behavior checks -----------------------------------------------------------
test("all sections balance scopes and contain no diagnostics",function()
    local h=boot();h.draw()
    for _,name in ipairs({"Presets","Visibility & Glow  (1 on)","Bloom & Fog","Image","SDR OUTPUT","Experimental"}) do assert(h.labels[name],name) end
    assert(not h.labels.Diagnostics and h.labels["Custom sharpening"])
    for _,mode in ipairs({{closed=true},{collapse=true},{full_api=true},{old_api=true},{full_api=true,width=220}}) do boot(mode).draw() end
end)
test("exposure protection stays editable when only Environment Profiles provide custom EV",function()
    local h=boot();local label="Disable Custom exposure on title screen and cutscenes"
    assert(not h.cfg.custom_ev and h.cfg.preserve_cinematic_exposure)
    h.cfg.environment_profiles=true;h.values[label]=false;h.draw()
    assert(h.labels[label] and not h.controls[label].disabled and not h.cfg.preserve_cinematic_exposure)
    h.cfg.enabled=false;h.values[label]=true;h.draw();assert(not h.cfg.preserve_cinematic_exposure)
    h.cfg.enabled=true;h.cfg.disable_tonemapping=true;h.values[label]=true;h.draw()
    assert(not h.cfg.preserve_cinematic_exposure)
end)

test("exposure protection failure is red and leaves its off switch available",function()
    local h=boot();local label="Disable Custom exposure on title screen and cutscenes"
    h.cfg.custom_ev=true;h.view.exposure_error="Playback API unavailable";h.draw()
    assert(red_labels(h):find("Cutscene detection unavailable",1,true))
    assert(not h.controls[label].disabled)
    h.values[label]=false;h.trace={};h.draw()
    assert(not red_labels(h):find("Cutscene detection unavailable",1,true))
end)

test("controls enforce padding and dynamic brightness gap",function()
    local h=boot();h.cfg.custom_gamma=true;h.cfg.custom_brightness=true;h.cfg.custom_ev=true
    h.values.Gamma=5;h.values["Min brightness"]=-1;h.values["Max brightness"]=5;h.values.Exposure=20
    h.draw();assert(h.cfg.gamma==4.999 and h.cfg.min_brightness==-.999 and h.cfg.max_brightness==4.999 and h.cfg.ev==5)
    h.values["Min brightness"]=1;h.draw();assert(h.cfg.min_brightness==.999)
    h.values["Max brightness"]=0;h.draw();assert(h.cfg.max_brightness>=h.cfg.min_brightness+.001)
end)
test("master and HDR suspend editing relevant controls",function()
    local h=boot();h.cfg.enabled=false;h.values["Custom sharpening"]=true;h.draw()
    assert(not h.cfg.custom_sharpness)
    h.click["Vanilla+"]=true;h.draw();assert(h.cfg.enabled and h.cfg.custom_sharpness)
    assert(h.cfg.custom_gamma and h.cfg.gamma==1.1,"Vanilla+ sets SDR gamma")
    h.view.hdr="HDR";h.values["Custom SDR gamma"]=false;h.draw();assert(h.cfg.custom_gamma,"HDR suspends SDR gamma edits")
end)
test("slot Save Load Overwrite Clear operate independently",function()
    local h=boot();h.values.Name="My look";h.click["Save custom preset"]=true;h.draw()
    assert(h.events.saved==1 and h.view.slots[1].name=="My look")
    h.cfg.contrast=2;h.click["Load"]=true;h.draw();assert(h.cfg.contrast==1)
    h.cfg.contrast=3;h.click["Overwrite custom preset"]=true;h.draw();assert(h.view.slots[1].settings.contrast==3)
    h.values.Slot=3;h.values.Name="Third";h.click["Save custom preset"]=true;h.draw();assert(h.events.saved==3)
    h.click.Clear=true;h.draw();assert(not h.view.slots[3] and h.view.slots[1])
end)
test("clearing a slot resets its name and empty slots cannot be loaded or cleared",function()
    local h=boot();h.values.Name="Night hunt";h.click["Save custom preset"]=true;h.draw()
    h.click.Clear=true;h.draw();assert(h.events.deleted==1 and not h.view.slots[1])
    h.labels={};h.draw();assert(h.labels["Save custom preset"] and h.controls.Load.disabled and h.controls.Clear.disabled)
    h.click["Save custom preset"]=true;h.draw();assert(h.view.slots[1].name=="Custom 1","cleared slot must not reuse the deleted name")
    h.events.loaded=nil;h.values.Slot=2;h.draw();h.click.Load=true;h.draw();assert(h.events.loaded==nil)
end)
test("LUT controls use public labels and preserve unavailable choices",function()
    local h=boot();h.view.lut={message="Off"};h.view.caps.luts=true
    h.values["LUT replacement"]=true;h.draw();assert(h.cfg.neutral_luts and h.labels["LUT Manager"])
    h.cfg.enabled=false;h.values["LUT replacement"]=false;h.draw();assert(h.cfg.neutral_luts)
    h.cfg.enabled=true;h.view.caps.luts=false;h.values["LUT replacement"]=false;h.draw()
    assert(h.cfg.neutral_luts,"unavailable API must disable the checkbox")
end)
test("atmosphere sliders bound typed values and keep distant transition ordered",function()
    local h=boot();h.cfg.custom_bloom_intensity=true
    h.cfg.custom_fog_density=true;h.cfg.custom_fog_opacity=true;h.cfg.custom_far_fog=true
    h.values["Bloom intensity"]=99;h.values["Fog density"]=-1;h.values["Fog opacity"]=4
    h.values["Far fog end distance"]=0;h.values["Far fog transition width"]=5000
    h.draw();assert(h.cfg.bloom_intensity==2)
    assert(h.cfg.fog_density==0 and h.cfg.fog_opacity==1 and h.cfg.far_fog_range<=h.cfg.far_fog_end)
    assert(not h.labels["Far fog intensity"])
    h.cfg.custom_fog_distance=true;h.values["Fog start distance"]=6500
    h.values["Far fog end distance"]=8000;h.values["Far fog transition width"]=5000;h.draw()
    assert(h.cfg.fog_distance==6500 and h.cfg.far_fog_end==8000 and h.cfg.far_fog_range==5000)
    h.values["Fog start distance"]=65000;h.values["Far fog end distance"]=80000
    h.values["Far fog transition width"]=50000;h.draw()
    assert(h.cfg.fog_distance==10000 and h.cfg.far_fog_end==10000 and h.cfg.far_fog_range==10000)
end)
test("removed controls stay absent and colors preserve finite RGB values",function()
    local h=boot();h.cfg.custom_fog_color=true;h.cfg.custom_far_fog_color=true
    h.values["Fog color"]={x=0,y=.2,z=2};h.values["Far fog color"]={x=.9,y=.8,z=.7};h.draw()
    assert(h.cfg.fog_red==0 and h.cfg.fog_green==.2 and h.cfg.fog_blue==1 and h.cfg.far_fog_red==.9)
    assert(not h.labels["Custom bloom size"] and not h.labels["Disable volumetric fog"])
    h.values["Fog color"]={x=0/0,y=1,z=1};h.draw();assert(h.cfg.fog_green==.2)
end)
test("replacement color requires the LUT option and tonemapping in every display mode",function()
    local h=boot();h.view.lut={message="Off"};h.values["Replacement LUT"]=3;h.draw()
    assert(h.cfg.lut_color_boost==0)
    h.cfg.neutral_luts=true;h.values["Replacement LUT"]=3;h.draw();assert(h.cfg.lut_color_boost==2)
    h.view.hdr="HDR";h.values["Replacement LUT"]=1;h.draw();assert(h.cfg.lut_color_boost==0)
    h.view.hdr="Unknown";h.values["Replacement LUT"]=4;h.draw();assert(h.cfg.lut_color_boost==3)
    h.cfg.disable_tonemapping=true;h.values["Replacement LUT"]=1;h.draw();assert(h.cfg.lut_color_boost==3)
    assert(not h.labels["Custom saturation"] and not h.labels["Separate RGB saturation"])
end)
test("Color boost states its Loose File Loader requirement in amber only when a boost can load",function()
    local AMBER=0xFF5CC4F2
    local function amber(h)
        local out={};for _,item in ipairs(h.trace) do if item.color==AMBER and not item.tooltip then out[#out+1]=item.label end end
        return table.concat(out," ")
    end
    local h=boot();h.view.lut={};h.cfg.neutral_luts=true;h.draw()
    local requirement="Enable Loose File Loader"
    assert(not amber(h):find(requirement,1,true),"Neutral uses a game LUT")
    h.trace={};h.cfg.lut_color_boost=2;h.draw()
    assert(amber(h):find(requirement,1,true) and amber(h):find("Nothing to do if both are already set up.",1,true))
    assert(not red_labels(h):find(requirement,1,true),"an undetectable requirement is not shown as an error")
    h.trace={};h.cfg.lut_color_boost=0;h.cfg.lut_path_rules=true;h.cfg.lut_rules["stage/m31/day.tex"]="boost_strong";h.draw()
    assert(amber(h):find(requirement,1,true),"an explicit boost override also needs the supplied files")
    h.trace={};h.cfg.lut_path_rules=false;h.draw();assert(not amber(h):find(requirement,1,true),"overrides that are off do not load")
    h.trace={};h.cfg.lut_color_boost=3;h.cfg.neutral_luts=false;h.draw();assert(not amber(h):find(requirement,1,true))
end)
test("texture catalog groups remembered paths and saves independent keep and replace rules",function()
    local h=boot();h.cfg.neutral_luts=true;local day,night="stage/m31/day.tex","stage/m31/night.tex"
    h.view.lut={message="Off",detected={{key="cube0",path=day}},catalog={
        {path=day,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}},
        {path=night,label="night.tex",group="Map m31",variant="Night",slots={cube0=true}}}}
    h.values["Use LUT overrides"]=true
    h.values["Day / day.tex [active]"]=2;h.values["Night / night.tex"]=3;h.draw()
    assert(h.cfg.lut_rules[day]=="vanilla" and h.cfg.lut_rules[night]=="neutral" and h.labels["Map m31"])
    assert(h.labels["Map m31  (current scene)"] and h.defaults["Map m31"]==false,"current scene groups also start folded")
    h.click["Save custom preset"]=true;h.draw()
    assert(h.view.slots[1].settings.lut_path_rules and h.view.slots[1].settings.lut_rules[day]=="vanilla")
    h.values["Day / day.tex [active]"]=1;h.draw();assert(h.cfg.lut_rules[day]==nil)
    assert(h.view.slots[1].settings.lut_rules[day]=="vanilla","preset snapshot must remain independent")
    h.click.Load=true;h.draw();assert(h.cfg.lut_rules[day]=="vanilla")
end)
test("catalog filter uses observed slots rather than guessing from the texture filename",function()
    local h=boot();h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true
    h.view.lut={message="Off",catalog={
        {path="stage/m31/cube00.tex",label="cube00.tex",group="Map m31",variant="Other",slots={cube1=true}},
        {path="stage/m31/extra.tex",label="extra.tex",group="Map m31",variant="Other",slots={cube0=true,cube2=true}}}}
    h.values["Slot filter"]=2;h.draw()
    assert(h.labels["Other / extra.tex"] and not h.labels["Other / cube00.tex"])
    h.labels={};h.values["Slot filter"]=3;h.draw()
    assert(not h.labels["Other / extra.tex"] and h.labels["Other / cube00.tex"])
    h.labels={};h.values["Slot filter"]=4;h.draw()
    assert(h.labels["Other / extra.tex"] and not h.labels["Other / cube00.tex"])
end)
test("manual LUT checkboxes edit only detected slots and preserve the selection",function()
    local h=boot();h.cfg.neutral_luts=true;h.view.lut={message="Off",detected={{key="cube1",label="ColorCube 1",path="a.tex"},
        {key="cube2",label="ColorCube 2",path="b.tex"}}};h.view.caps.luts=true
    h.values["All detected LUT slots"]=false;h.values["ColorCube 1##cube1"]=false;h.draw()
    assert(not h.cfg.lut_all_slots and h.cfg.lut_slots.cube1==false and h.cfg.lut_slots.cube2==nil)
    assert(not h.labels["ColorCube 0##cube0"] and h.labels["ColorCube 2##cube2"])
    h.values["All detected LUT slots"]=true;h.draw();assert(h.cfg.lut_slots.cube1==false)
end)
test("effect bypass disables its sliders but HDR leaves atmosphere editing available",function()
    local h=boot();h.cfg.disable_bloom=true;h.values["Custom bloom intensity"]=true
    h.cfg.disable_fog=true;h.values["Custom distant fog"]=true;h.draw()
    assert(not h.cfg.custom_bloom_intensity and not h.cfg.custom_far_fog)
    h.cfg.disable_bloom=false;h.cfg.disable_fog=false;h.view.hdr="HDR"
    h.values["Custom bloom intensity"]=true;h.values["Custom distant fog"]=true;h.draw()
    assert(h.cfg.custom_bloom_intensity and h.cfg.custom_far_fog)
end)
test("unavailable atmosphere API does not offer a nonfunctional control",function()
    local h=boot();h.view.caps.far_fog=false;h.values["Custom distant fog"]=true;h.draw()
    assert(not h.cfg.custom_far_fog and not h.labels["Custom distant fog"])
end)
test("shadow resolution maps UI items to supported sizes and variance stays positive",function()
    local h=boot();h.view.shadows={};h.view.caps.shadow_resolution=true;h.view.caps.shadow_variance=true
    h.values["Custom shadow resolution"]=true;h.values["Shadow resolution"]=8
    h.values["Custom shadow variance"]=true;h.values["Shadow variance"]=0;h.draw()
    assert(h.cfg.shadow_resolution==4096 and h.cfg.shadow_variance==.0001)
    assert(h.controls["Shadow variance"].format=="%.6f","variance needs enough precision")
    h.values["Shadow resolution"]=20;h.draw();assert(h.cfg.shadow_resolution==4096)
    h.values["Shadow variance"]=1;h.draw();assert(h.cfg.shadow_variance==.0015)
    assert(not h.labels["Skin pattern test"] and not h.labels["Disable shadow cascade blending"]
        and not h.labels["Disable additional shadow dithering"])
end)

test("catalog offers explicit grades and global inheritance and snapshots all choices",function()
    local h=boot();h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true
    local path="stage/m31/day.tex";local label="Day / day.tex [active]"
    h.view.lut={message="Off",detected={{key="cube0",path=path}},catalog={
        {path=path,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}}}
    local original_combo=imgui.combo
    imgui.combo=function(name,value,items)
        local visible=name:gsub("^##","")
        if visible==label then
            local expected={"Follow global (Color boost - Subtle)","Vanilla","Neutral","Color boost - Subtle","Color boost - Medium","Color boost - Strong"}
            if h.cfg.lut_color_boost==0 then expected[1]="Follow global (Neutral)" end
            if h.cfg.lut_color_boost==3 then expected[1]="Follow global (Color boost - Strong)" end
            assert(#items==#expected and items[value],"catalog combo must have a valid one-based choice")
            for i,text in ipairs(expected) do assert(items[i]==text) end
        elseif visible=="Replacement LUT" then
            assert(#items==4 and items[2]=="Color boost - Subtle" and items[3]=="Color boost - Medium" and items[4]=="Color boost - Strong")
        end
        return original_combo(name,value,items)
    end
    local choices={[2]="vanilla",[3]="neutral",[4]="boost_subtle",[5]="boost_medium",[6]="boost_strong"}
    for i=2,6 do h.values[label]=i;h.draw();assert(h.cfg.lut_rules[path]==choices[i]) end
    h.values["Replacement LUT"]=2;h.draw();assert(h.cfg.lut_color_boost==1 and h.cfg.lut_rules[path]=="boost_strong")
    h.values.Slot=1;h.click["Save custom preset"]=true;h.draw()
    h.values[label]=5;h.values["Replacement LUT"]=4;h.draw();assert(h.cfg.lut_rules[path]=="boost_medium")
    h.click.Load=true;h.draw();assert(h.cfg.lut_rules[path]=="boost_strong" and h.cfg.lut_color_boost==1)
    h.values[label]=1;h.draw();assert(h.cfg.lut_rules[path]==nil)
    assert(h.view.slots[1].settings.lut_rules[path]=="boost_strong","preset rules must not alias edited rules")
end)

test("Global replacement restores inherited slot choices through a complete preset snapshot",function()
    local h=boot();local path="stage/m31/day.tex";local label="Day / day.tex [active]"
    h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true;h.cfg.lut_all_slots=false
    h.cfg.lut_slots.cube0=false;h.cfg.lut_color_boost=1;h.cfg.lut_rules[path]="boost_medium"
    h.view.lut={message="Off",detected={{key="cube0",label="ColorCube 0",path=path}},catalog={
        {path=path,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}}}
    h.values[label]=1;h.draw()
    assert(h.cfg.lut_rules[path]==nil and h.cfg.lut_slots.cube0==false)
    h.values.Slot=1;h.click["Save custom preset"]=true;h.draw()
    h.cfg.lut_rules[path]="boost_strong";h.cfg.lut_slots.cube0=true;h.cfg.lut_color_boost=3
    h.click.Load=true;h.draw()
    assert(h.cfg.lut_rules[path]==nil and h.cfg.lut_slots.cube0==false and h.cfg.lut_color_boost==1)
    assert(h.view.slots[1].settings.lut_rules[path]==nil and not h.labels["Use slot setting"])
end)
test("shadow and glow overrides respect master and public UI has no exports",function()
    local h=boot();h.view.shadows={};h.view.buff_glow={};h.view.gather_glow={}
    h.view.caps.shadow_resolution=true;h.view.caps.gather_glow=true;h.view.caps.buff_glow=true
    h.cfg.enabled=false
    h.values["Custom shadow resolution"]=true;h.values["Custom gathering glow"]=true
    h.values["Custom status buff glow"]=true;h.click["Save graphics test report"]=true;h.draw()
    assert(not h.cfg.custom_shadow_resolution and not h.cfg.custom_gather_glow and not h.cfg.custom_buff_glow)
    assert(not h.events.graphics_report and not h.labels["Save graphics test report"])
    h.cfg.enabled=true;h.values["Custom status buff glow"]=true;h.values["Custom gathering glow"]=true;h.draw()
    h.click["Save custom preset"]=true;h.draw()
    h.click.Vanilla=true;h.draw();assert(not h.cfg.custom_buff_glow and not h.cfg.custom_gather_glow)
    h.click.Load=true;h.draw();assert(h.cfg.custom_buff_glow and h.cfg.custom_gather_glow)
end)
test("unavailable effect APIs hide controls without silently changing saved choices",function()
    local h=boot();h.view.shadows={};h.view.buff_glow={};h.view.gather_glow={}
    h.cfg.custom_buff_glow=true;h.cfg.custom_gather_glow=true;h.cfg.custom_shadow_resolution=true
    h.values["Custom shadow resolution"]=false;h.values["Custom status buff glow"]=false;h.draw()
    assert(not h.labels["Custom shadow resolution"] and not h.labels["Custom status buff glow"]
        and not h.labels["Custom gathering glow"])
    assert(h.cfg.custom_buff_glow and h.cfg.custom_shadow_resolution and h.cfg.custom_gather_glow)
    assert(h.labels["Status buff glow is unavailable."])
end)
test("buff categories edit independently and all choices survive saving a preset",function()
    for _,full in ipairs({false,true}) do
        local h=boot({full_api=full});h.view.buff_glow={};h.view.caps.buff_glow=true;h.view.caps.buff_hunter=true;h.view.caps.buff_buddy=true
        h.values["Custom status buff glow"]=true
        h.values["Your hunter intensity"]=.25;h.values["Other hunters"]=false;h.values["Followers intensity"]=.75
        h.values["Palico intensity"]=-5;h.values["Palamute intensity"]=2;h.draw()
        assert(h.cfg.buff_self_intensity==.25 and not h.cfg.buff_glow_other and h.cfg.buff_followers_intensity==.75)
        assert(h.cfg.buff_palico_intensity==0 and h.cfg.buff_palamute_intensity==1)
        h.click["Save custom preset"]=true;h.draw();h.click.Vanilla=true;h.draw();h.click.Load=true;h.draw()
        assert(h.cfg.custom_buff_glow and h.cfg.buff_self_intensity==.25 and not h.cfg.buff_glow_other)
        assert(h.cfg.buff_followers_intensity==.75 and h.cfg.buff_palamute_intensity==1)
        h.cfg.enabled=false;h.values["Your hunter intensity"]=1;h.values["Other hunters"]=true;h.draw()
        assert(h.cfg.buff_self_intensity==.25 and not h.cfg.buff_glow_other)
    end
end)
test("wide panels align buff intensities in one column and keep unticked rows read-only",function()
    local h=boot({full_api=true,width=700});h.view.buff_glow={};h.view.caps.buff_glow=true;h.view.caps.buff_hunter=true;h.view.caps.buff_buddy=true
    h.cfg.custom_buff_glow=true;h.cfg.buff_glow_other=false;h.cfg.buff_other_intensity=.4
    h.values["Other hunters intensity"]=1;h.draw()
    assert(h.cfg.buff_other_intensity==.4,"an unticked category keeps its saved intensity")
    local x
    for _,name in ipairs({"Your hunter","Other hunters","Followers","Palico","Palamute"}) do
        local slider=h.controls[name.." intensity"]
        assert(slider and slider.cursor_x>h.controls[name].cursor_x,"intensity sits beside its checkbox")
        assert(slider.format=="%.3fx",name)
        x=x or slider.cursor_x;assert(slider.cursor_x==x,"intensity sliders share one column")
        assert(slider.width>0 and slider.cursor_x+slider.width<=700-24)
    end
    assert(h.controls["Other hunters intensity"].disabled and not h.controls["Your hunter intensity"].disabled)
    local narrow=boot({full_api=true,width=260});narrow.view.buff_glow={};narrow.view.caps.buff_glow=true
    narrow.view.caps.buff_hunter=true;narrow.cfg.custom_buff_glow=true;narrow.cfg.buff_glow_other=false;narrow.draw()
    assert(narrow.controls["Your hunter intensity"].cursor_x>narrow.controls["Your hunter"].cursor_x-1)
    assert(not narrow.controls["Other hunters intensity"],"narrow panels stack and hide unticked intensities")
end)
test("missing buff family hides its categories while preserving their saved values",function()
    local h=boot();h.view.buff_glow={};h.view.caps.buff_glow=true;h.view.caps.buff_hunter=true
    h.cfg.custom_buff_glow=true;h.cfg.buff_palico_intensity=.3;h.values["Palico intensity"]=1;h.draw()
    assert(h.labels["Your hunter"] and not h.labels["Palico"] and h.cfg.buff_palico_intensity==.3)
    h.labels={};h.view.caps.buff_hunter=false;h.view.caps.buff_buddy=true;h.draw()
    assert(not h.labels["Your hunter"] and h.labels["Palamute"])
end)
test("gathering intensity is bounded and included with LUT rules in custom presets",function()
    local h=boot();h.view.gather_glow={};h.view.caps.gather_glow=true
    h.values["Custom gathering glow"]=true;h.values["Gathering glow intensity"]=2;h.draw()
    assert(h.cfg.gather_glow_intensity==1)
    h.values["Gathering glow intensity"]=-2;h.draw();assert(h.cfg.gather_glow_intensity==0)
    h.cfg.lut_path_rules=true;h.cfg.lut_rules["stage/m31/day.tex"]="vanilla"
    h.click["Save custom preset"]=true;h.draw();h.click.Vanilla=true;h.draw();h.click.Load=true;h.draw()
    assert(h.cfg.custom_gather_glow and h.cfg.gather_glow_intensity==0
        and h.cfg.lut_rules["stage/m31/day.tex"]=="vanilla")
end)
test("minimum variance is independent, saved in presets and hidden when unavailable",function()
    local h=boot();h.view.shadows={};h.view.caps.shadow_variance=true
    h.values["Custom shadow variance"]=true;h.values["Shadow variance"]=0;h.draw()
    assert(h.cfg.custom_shadow_variance and h.cfg.shadow_variance==.0001 and not h.cfg.custom_shadow_resolution)
    h.click["Save custom preset"]=true;h.draw();h.click.Vanilla=true;h.draw();h.click.Load=true;h.draw()
    assert(h.cfg.custom_shadow_variance and h.cfg.shadow_variance==.0001)
    h.values["Shadow variance"]=2;h.draw();assert(h.cfg.shadow_variance==.0015)
    h.labels={};h.view.caps.shadow_variance=false;h.draw();assert(not h.labels["Custom shadow variance"])
    assert(not h.labels["EXPERIMENTAL: custom shadow coverage"] and not h.labels["Minimum coverage scale"])
end)

test("dynamic-shadow warning follows game state without changing saved mod settings",function()
    local h=boot();h.view.caps.shadow_variance=true
    h.cfg.custom_shadow_variance=true;h.view.shadows={dynamic_shadows=false};h.draw()
    local warning="Enable Dynamic Shadows in the game's graphics settings."
    assert(h.labels[warning] and h.colors[warning]==RED)
    local saved=settings.sanitize(h.cfg)
    h.labels={};h.view.shadows.dynamic_shadows=true;h.draw()
    assert(h.labels["Dynamic Shadows: On"] and not h.labels[warning])
    h.labels={};h.view.shadows.dynamic_shadows=nil;h.draw()
    assert(not h.labels["Dynamic Shadows: On"] and not h.labels[warning])
    for key,value in pairs(saved) do if type(value)~="table" then assert(h.cfg[key]==value) end end
end)
test("release sections have a stable order and put each control in its own category",function()
    local h=boot();h.view.lut={};h.view.shadows={};h.view.buff_glow={};h.view.gather_glow={}
    h.view.environment={available=true}
    h.view.caps.buff_glow=true;h.view.caps.gather_glow=true;h.view.caps.fov=true;h.view.caps.camera_distance=true;h.draw()
    local expected={"presets","color","image","atmosphere","shadows","glow","environment","camera","advanced"}
    local titles={"Presets","LUT Manager","Image","Bloom & Fog","Shadows","Visibility & Glow","Environment Profiles","Camera","Experimental"}
    assert(#h.headers==#expected)
    for i,id in ipairs(expected) do assert(h.headers[i]==id and h.titles[id]:sub(1,#titles[i])==titles[i]) end
    local function at(label,header,group)
        local item=h.controls[label]
        assert(item and item.header==header and item.group==group,label)
    end
    at("Custom sharpening","image","DETAIL & CONTRAST");at("Exposure mode","image","EXPOSURE")
    at("Custom SDR gamma","image","SDR OUTPUT");at("Custom SDR brightness","image","SDR OUTPUT")
    at("Custom bloom intensity","atmosphere","BLOOM");at("Custom fog color","atmosphere","FOG")
    at("Custom distant fog color","atmosphere","DISTANT FOG")
    at("Disable scenery fade","glow","PROXIMITY FADE");at("Custom status buff glow","glow","STATUS BUFF GLOW")
    at("Custom gathering glow","glow","GATHERING GLOW");at("Disable tonemapping","advanced",nil)
    at("Custom field of view","camera","FIELD OF VIEW");at("Custom camera distance","camera","DISTANCE")
    at("Save custom preset","presets","CUSTOM PRESETS");at("LUT replacement","color",nil)
    at("Replacement LUT","color","GLOBAL REPLACEMENT");at("All detected LUT slots","color","GLOBAL REPLACEMENT")
    at("Use LUT overrides","color","ADVANCED: LUT OVERRIDES")
    assert(h.spacing>=25,"option groups need space")
end)

test("first-use layout keeps every section and LUT group folded and preserves user expansion",function()
    local options={defaults=true};local h=boot(options);h.view.lut={};h.view.shadows={};h.draw()
    for _,name in ipairs({"presets","image","color","atmosphere","shadows","glow","camera","advanced"}) do assert(h.defaults[name]==false,name) end
    assert(not h.labels["Custom sharpening"] and not h.labels["Custom SDR gamma"] and not h.labels["Save custom preset"])
    assert(not h.labels["Custom fog density"])
    h.nodes.presets=true;h.nodes.image=true;h.labels={};h.draw()
    assert(h.labels["Custom sharpening"] and h.labels["Custom SDR gamma"] and h.labels["Save custom preset"])
    h.nodes.presets=false;h.nodes.image=false;h.labels={};h.draw()
    assert(not h.labels["Custom sharpening"] and not h.labels["Save custom preset"])
    h.nodes.atmosphere=true;h.labels={};h.draw();assert(h.labels["Custom fog density"])
    h.nodes.atmosphere=false;h.labels={};h.draw();assert(not h.labels["Custom fog density"])
    h.nodes.color=true;h.labels={};h.draw()
    assert(h.labels["GLOBAL REPLACEMENT"] and h.labels["ADVANCED: LUT OVERRIDES"] and h.labels["All detected LUT slots"])
    assert(not h.labels["Search LUTs"],"the catalog stays hidden until LUT overrides are on")
    assert(h.defaults["Slot selection"]==nil and h.defaults["Texture rules & catalog"]==nil,"no buried LUT dropdowns")
    local day="stage/m31/day.tex"
    h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true
    h.view.lut={detected={{key="cube0",path=day}},catalog={
        {path=day,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}}}
    h.labels={};h.draw()
    assert(h.defaults["Map m31"]==false and not h.labels["Day / day.tex [active]"],"current map also starts folded")
    h.nodes["Map m31"]=true;h.labels={};h.draw();assert(h.labels["Day / day.tex [active]"])
    h.view.lut.detected={};h.labels={};h.draw();assert(h.labels["Day / day.tex"],"map expansion survives active marker changes")
    h.nodes["Map m31"]=false;h.labels={};h.draw();assert(not h.labels["Day / day.tex"])
end)

test("headers count active overrides and keep stable IDs while the count changes",function()
    local h=boot();h.view.lut={};h.view.shadows={};h.view.caps.shadow_variance=true;h.draw()
    assert(h.titles.image=="Image" and h.titles.glow=="Visibility & Glow  (1 on)","scenery fade is on by default")
    h.cfg.custom_sharpness=true;h.cfg.custom_brightness=true;h.cfg.custom_shadow_variance=true;h.draw()
    assert(h.titles.image=="Image  (2 on)" and h.titles.shadows=="Shadows  (1 on)")
    h.view.hdr="HDR";h.draw();assert(h.titles.image=="Image  (1 on)","SDR-only overrides are suspended in HDR")
    h.cfg.disable_tonemapping=true;h.draw()
    assert(h.titles.image=="Image" and h.titles.advanced=="Experimental  (1 on)","tonemapping bypass suspends image overrides")
    h.cfg.disable_tonemapping=false;h.view.hdr="SDR";h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true;h.draw()
    assert(h.titles.color=="LUT Manager  (2 on)")
    h.cfg.disable_fog=true;h.cfg.custom_fog_density=true;h.draw();assert(h.titles.atmosphere=="Bloom & Fog  (1 on)")
    h.cfg.enabled=false;h.draw()
    for _,id in ipairs(h.headers) do assert(not h.titles[id]:find("on)",1,true),"no counts while the mod is disabled") end
    local ids={};for _,id in ipairs(h.headers) do ids[id]=(ids[id] or 0)+1 end
    assert(ids.image==7,"one stable ID per header across draws")
end)

test("collapsed shadow section keeps the necessary warning visible and red",function()
    local h=boot({defaults=true});h.cfg.custom_shadow_variance=true;h.view.shadows={dynamic_shadows=false};h.draw()
    local label="Enable Dynamic Shadows in the game's graphics settings."
    assert(not h.labels["Custom shadow variance"] and h.colors[label]==RED)
    h.labels={};h.colors={};h.view.shadows.dynamic_shadows=true;h.draw();assert(not h.labels[label])
    h.view.shadows.dynamic_shadows=false;h.cfg.enabled=false;h.labels={};h.draw();assert(not h.labels[label])
end)

test("narrow panels stack presets and bound all fields without losing warning text",function()
    for _,full in ipairs({false,true}) do
        for _,width in ipairs({220,320,640}) do
            local h=boot({width=width,no_hover=true,full_api=full});h.cfg.custom_shadow_variance=true;h.view.shadows={dynamic_shadows=false}
            h.view.caps.shadow_variance=true;h.cfg.custom_brightness=true;h.cfg.custom_buff_glow=true
            h.view.buff_glow={};h.view.caps.buff_glow=true;h.view.caps.buff_hunter=true;h.view.caps.buff_buddy=true
            h.view.slots[1]={name="A deliberately long custom preset",settings=settings.defaults()}
            h.draw()
            for _,item in ipairs(h.trace) do
                if item.width then assert(item.width>0 and item.cursor_x+item.width<=width-24,"field exceeds panel: "..item.label) end
                if item.kind=="text" and not item.tooltip then
                    assert(utf8.len(item.label)*7<=width-item.cursor_x-24,"text exceeds panel width: "..item.label)
                end
            end
            assert(h.button_rows["Vanilla+"].same_line==(width==640))
            assert(h.button_rows["Realistic [WIP]"].same_line==(width==640))
            assert(h.button_rows.Clear.same_line,"Load and Clear always share a row")
            assert(h.button_rows.Load.same_line==(width==640),"slot actions sit beside the slot only when there is room")
            assert(red_labels(h):find("Enable Dynamic Shadows",1,true))
        end
    end
end)

test("catalog search is literal and filters compose without altering saved texture choices",function()
    local h=boot();h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true
    local day,night,extra="stage/m31/day[1].tex","stage/m31/night.tex","stage/m32/extra.tex"
    h.cfg.lut_rules[night]="boost_medium"
    h.view.lut={detected={{key="cube0",path=day}},catalog={
        {path=day,label="day[1].tex",group="Map m31",variant="Day",slots={cube0=true}},
        {path=night,label="night.tex",group="Map m31",variant="Night",slots={cube0=true}},
        {path=extra,label="extra.tex",group="Map m32",variant="Other",slots={cube2=true}}}}
    h.values["Search LUTs"]="[1]";h.draw()
    assert(h.labels["Day / day[1].tex [active]"] and not h.labels["Night / night.tex"])
    assert(h.colors["Day / day[1].tex [active]"]==PETAL,"textures in the current scene are highlighted")
    h.labels={};h.values["Search LUTs"]="MAP M31";h.values.Show=3;h.draw()
    assert(not h.labels["Day / day[1].tex [active]"] and h.labels["Night / night.tex"])
    h.labels={};h.values.Show=2;h.draw()
    assert(h.labels["Day / day[1].tex [active]"] and not h.labels["Night / night.tex"])
    h.labels={};h.values["Slot filter"]=4;h.draw();assert(h.labels["No LUTs match these filters."])
    h.labels={};h.click["Clear filters"]=true;h.draw();assert(h.labels["Other / extra.tex"] and h.labels["Night / night.tex"])
    assert(h.cfg.lut_rules[night]=="boost_medium" and h.cfg.lut_rules[day]==nil)
    h.click["Save custom preset"]=true;h.draw()
    local snapshot=h.view.slots[1].settings
    assert(snapshot.lut_rules[night]=="boost_medium" and snapshot.catalog_search==nil and snapshot.catalog_view==nil)
end)

test("catalog navigation remains usable with master off while rule edits are blocked",function()
    local h=boot();local path="stage/m31/day.tex"
    h.cfg.enabled=false;h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true;h.cfg.lut_rules[path]="vanilla"
    h.view.lut={catalog={{path=path,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}}}
    h.values["Search LUTs"]="m31";h.values["Day / day.tex"]=6;h.draw()
    assert(h.controls["Search LUTs"].disabled==false and h.controls["Day / day.tex"].disabled)
    assert(h.cfg.lut_rules[path]=="vanilla" and h.labels["1 shown / 1 discovered"])
end)

test("tonemapping dependencies are disabled while SDR display stays independently editable",function()
    local h=boot();h.cfg.disable_tonemapping=true;h.cfg.neutral_luts=true;h.view.lut={}
    h.values["Custom sharpening"]=true;h.values["Custom contrast"]=true;h.values["Custom exposure (EV)"]=true
    h.values["Exposure mode"]=2;h.values["Replacement LUT"]=3;h.values["Custom SDR gamma"]=true;h.draw()
    assert(not h.cfg.custom_sharpness and not h.cfg.custom_contrast and not h.cfg.custom_ev and not h.cfg.fixed_exposure)
    assert(h.cfg.lut_color_boost==0 and h.cfg.custom_gamma)
    assert(h.colors["Enable tonemapping in Experimental to use sharpening, contrast and exposure."]==RED)
    assert(h.colors["Sharpening, contrast, exposure and LUT replacement are suspended while tonemapping is disabled."]==RED)
end)

test("warnings and errors are red and contain actionable public instructions",function()
    local h=boot();h.view.hdr="HDR";h.cfg.neutral_luts=true
    h.view.lut={error="Resource load failed: 100% unavailable.",rollback_complete=false}
    h.view.notice="Could not save presets.";h.view.notice_error=true;h.draw()
    assert(not h.labels["LUT replacement requires SDR output."])
    for _,label in ipairs({"Could not save presets.",
        "LUT restoration is incomplete. Restart the game before updating or uninstalling the mod.",
        "SDR gamma and brightness are suspended while the game outputs HDR."}) do assert(h.colors[label]==RED,label) end
    assert(red_labels(h):find("LUT replacement error. Turn LUT replacement off and on to retry.",1,true))
    assert(h.labels["Resource load failed: 100% unavailable."])
    h.view.hdr="Unknown";h.draw()
    assert(h.colors["SDR gamma and brightness are suspended until the display mode is detected as SDR."]==RED)
    h.view.notice="Saved 100% look.";h.view.notice_error=false;h.draw()
    assert(h.colors["Saved 100% look."]~=RED)
    local escaped=false;for _,format in ipairs(h.formats) do if format=="Saved 100%% look." then escaped=true end end
    assert(escaped,"the binding's printf format must not receive an unescaped user percent sign")
end)

test("public menu omits redundant experimental prefixes and debug or comparison leftovers",function()
    local h=boot();h.view.lut={message="LUT replacement stopped",writes=123,rollback_complete=false,error="x",
        detected={{key="cube0",label="ColorCube 0",path="stage/m31/day.tex"}},
        catalog={{path="stage/m31/day.tex",label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}}}
    h.view.shadows={dynamic_shadows=false,error="x"};h.view.buff_glow={error="x"};h.view.gather_glow={error="x"}
    h.view.atmosphere={bloom_seen=false,fog_seen=false};h.view.catalog_error="x";h.view.notice="Saved."
    for key in pairs(settings.ranges) do h.view.caps[key]=true end
    for _,key in ipairs({"shadow_resolution","shadow_variance","buff_glow","buff_hunter","buff_buddy","gather_glow"}) do h.view.caps[key]=true end
    for key,value in pairs(h.cfg) do if value==false then h.cfg[key]=true end end
    h.cfg.lut_all_slots=false;h.cfg.disable_bloom=false;h.cfg.disable_fog=false;h.cfg.lut_color_boost=2;h.draw()
    assert(h.labels["Your hunter intensity"] and h.labels["Search LUTs"] and h.labels["Error details"],"every optional path is drawn")
    assert(h.labels["Disable tonemapping"])
    for label in pairs(h.labels) do
        local words=label:lower()
        assert(not words:find("%f[%a]tests?%f[%A]") and not words:find("readback",1,true) and not words:find("candidate",1,true),label)
        assert(not words:find("texture",1,true),"LUT wording only, players read texture as model textures: "..label)
        assert(not label:find("EXPERIMENTAL:",1,true),label)
    end
    assert(not h.labels.Diagnostics and not h.labels["Save LUT test report"] and not h.labels["Save graphics test report"])
end)

test("title restores the original tagline and shows the running version",function()
    local h=boot({width=900});h.view.version="1.1.0-ui.1";h.draw()
    assert(h.colors["RISE REHYDRATED"]==PETAL and h.labels["Make the view your own."] and h.labels["v1.1.0-ui.1 · by ISpectre23"])
    assert(h.separators and h.separators>=1,"plain separator when the draw list is not exposed")
    local full=boot({full_api=true});full.view.version="1.1.0-ui.1";full.draw()
    assert(#full.fonts==1 and full.fonts[1]==26,"only the mod title scales the font, to 1.625x REFramework's size")
    local rule=full.rules[1];assert(rule[2].y-rule[1].y==2 and not full.separators,"fading 2 px rule replaces the title separator")
end)

test("custom font applies only to the mod title and loads once outside drawing",function()
    local h=boot({full_api=true,font_api=true});assert(#h.font_loads==1)
    local loaded=h.font_loads[1]
    assert(loaded.path=="RiseRehydrated/RiseRehydratedTitle.ttf" and loaded.size==26)
    assert(loaded.ranges[1]==32 and loaded.ranges[2]==126 and loaded.ranges[3]==0)
    h.initialize_font();h.cfg.enabled=false;h.draw();h.draw()
    assert(#h.font_loads==1 and #h.font_pushes==2,"drawing and repeated initialization do not reload the font")
    local titles=0
    for _,item in ipairs(h.trace) do
        if item.label=="RISE REHYDRATED" then assert(item.face=="title");titles=titles+1
        else assert(not item.face,"font leaked into "..item.label) end
    end
    assert(titles==2 and #h.fonts==0)
end)

test("font failures fall back without retrying or unbalancing font scopes",function()
    for _,failure in ipairs({"throw","nil","negative"}) do
        local h=boot({full_api=true,font_api=true,font_failure=failure})
        h.initialize_font();h.draw();h.draw()
        assert(#h.font_loads==1 and #h.font_pushes==0 and h.labels["RISE REHYDRATED"])
        assert(#h.fonts==2 and h.fonts[1]==26)
    end
    local incomplete=boot({full_api=true,font_api="incomplete"});incomplete.draw()
    assert(#incomplete.font_loads==0 and incomplete.labels["RISE REHYDRATED"])
end)

test("custom title font scales with UI size and works without font-size bindings",function()
    local options={font_api=true,base_size=24}
    local h=boot(options);h.draw()
    assert(h.font_loads[1].size==39 and h.font_pushes[1]==39)
    options.base_size=32;h.draw()
    assert(#h.font_loads==1 and h.font_pushes[2]==52,"newer bindings receive the updated size without reloading")
end)

test("sakura theme is scoped, typed and optional",function()
    local full=boot({full_api=true});full.draw()
    assert(#full.style_colors==15 and #full.style_vars==7)
    local newer=boot({full_api=true,image_border=24});newer.draw()
    local indices={};for _,i in ipairs(newer.style_colors) do indices[#indices+1]=i end
    assert(table.concat(indices,",")=="4,5,7,8,9,18","ImGui 1.92.8 moved the accent colors; keep only stable indices")
    local old=boot({old_api=true});old.draw()
    assert(#old.style_vars==0,"no style vars when ImGuiStyleVar is not exposed")
    local legacy=boot({full_api=true,old_api=true});legacy.draw()
    assert(#legacy.style_colors==15 and #legacy.style_vars==0,"builds without the enum use the original color layout")
    local plain=boot();plain.draw()
    assert(#plain.style_colors==0 and #plain.style_vars==3,"only the style vars a build exposes are pushed")
end)

test("slider formats keep the original precision and show units",function()
    local h=boot();h.cfg.custom_sharpness=true;h.cfg.custom_ev=true;h.cfg.custom_brightness=true
    h.cfg.custom_bloom_intensity=true;h.cfg.custom_fog_density=true;h.cfg.custom_far_fog=true;h.cfg.custom_fog_distance=true
    h.view.gather_glow={};h.view.buff_glow={};h.view.character_fill={}
    h.view.caps.gather_glow=true;h.view.caps.buff_glow=true;h.view.caps.buff_hunter=true;h.view.caps.character_fill=true
    h.cfg.custom_gather_glow=true;h.cfg.custom_character_fill=true;h.cfg.custom_buff_glow=true;h.cfg.buff_glow_self=true
    h.draw()
    for _,label in ipairs({"Gathering glow intensity","Fill light intensity","Your hunter intensity"}) do
        assert(h.controls[label].format=="%.3fx",label)
    end
    assert(h.controls.Sharpness.format=="%.3f" and h.controls.Exposure.format=="%+.3f EV")
    assert(h.controls["Min brightness"].format=="Min  %.3f" and h.controls["Max brightness"].format=="Max  %.3f")
    assert(h.controls["Bloom intensity"].format=="%.3fx" and h.controls["Fog density"].format=="%.3fx")
    assert(h.controls["Far fog end distance"].format=="End  %.2f" and h.controls["Fog start distance"].format=="%.1f")
end)

local function headings(h) local n=0;for _,item in ipairs(h.trace) do if item.heading then n=n+1 end end;return n end
test("every subheading has its own separator line, drawn or plain",function()
    local function setup(h) h.view.lut={};h.view.shadows={};h.view.buff_glow={};h.view.gather_glow={}
        h.view.caps.buff_glow=true;h.view.caps.gather_glow=true end
    local plain=boot();setup(plain);plain.draw()
    local n=headings(plain);assert(n>=12,"all subsections are present")
    assert(plain.separators==n+1,"title plus one separator per subheading")
    local full=boot({full_api=true});setup(full);full.draw()
    assert(#full.rules==headings(full)+1 and not full.separators)
    for i=2,#full.rules do
        local r=full.rules[i];assert(r[2].y-r[1].y==1,"1 px subheading rule")
        assert(r[3]>>24==170 and r[4]>>24==30 and r[3]&0xFFFFFF==PETAL&0xFFFFFF,"main headings keep their pink fade")
    end
end)
test("tooltips are wide, titled and padded",function()
    local h=boot({full_api=true});h.draw()
    local pad=h.style_values[6];assert(pad and pad.x==16 and pad.y==12,"tooltip padding")
    local titled,count=false,0
    for i,item in ipairs(h.trace) do
        if item.tooltip then
            count=count+1;assert(utf8.len(item.label)*7<=500,"tooltip wraps at 500 px: "..item.label)
            if item.label=="Custom sharpening" and item.color==PETAL then titled=true end
        end
    end
    assert(count>20 and titled and h.tooltip_vars and h.tooltip_vars>0,"titled tooltips with relaxed line spacing")
    local plain=boot();plain.draw();assert(plain.tooltip_vars and plain.tooltip_vars>0,"builds with the enum also space tooltip lines")
    local old=boot({old_api=true});old.draw();assert(not old.tooltip_vars,"no tooltip style vars without the enum")
end)
test("five custom preset slots are offered and saved",function()
    local h=boot();local captured
    local original=imgui.combo
    imgui.combo=function(name,value,items) if name=="##Slot" then captured=items end;return original(name,value,items) end
    h.draw();assert(#captured==5 and captured[5]=="Slot 5: Empty" and settings.preset_slots==5)
    h.values.Slot=5;h.draw();h.values.Name="Fifth";h.click["Save custom preset"]=true;h.draw()
    assert(h.events.saved==5 and h.view.slots[5].name=="Fifth")
    h.draw();assert(captured[5]=="Slot 5: Fifth" and h.labels["5 slots. Each stores your visual settings. Camera settings are excluded."])
end)
test("Follow global shows what the texture actually gets from Global replacement",function()
    local h=boot();h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true;h.cfg.lut_color_boost=2
    h.view.lut={detected={{key="cube0",path="stage/m31/a.tex"},{key="cube0",path="stage/m31/d.tex"}},catalog={
        {path="stage/m31/a.tex",label="a.tex",group="Map m31",variant="Other",slots={cube0=true}},
        {path="stage/m31/b.tex",label="b.tex",group="Map m31",variant="Other",slots={cube1=true}},
        {path="stage/m31/c.tex",label="c.tex",group="Map m31",variant="Other",slots={cube0=true,cube1=true}},
        {path="stage/m31/d.tex",label="d.tex",group="Map m31",variant="Other",slots={cube1=true}}}}
    local first={};local original=imgui.combo
    imgui.combo=function(name,value,items) first[name:gsub("###.*$","")]=items[1];return original(name,value,items) end
    h.draw()
    for _,name in ipairs({"##Other / a.tex [active]","##Other / b.tex","##Other / c.tex","##Other / d.tex [active]"}) do
        assert(first[name]=="Follow global (Color boost - Medium)",name)
    end
    h.cfg.lut_all_slots=false;h.cfg.lut_slots.cube1=false;h.draw()
    assert(first["##Other / a.tex [active]"]=="Follow global (Color boost - Medium)")
    assert(first["##Other / b.tex"]=="Follow global (Vanilla, slot off)")
    assert(first["##Other / c.tex"]=="Follow global (depends on slot)")
    assert(first["##Other / d.tex [active]"]=="Follow global (Color boost - Medium)","the slot it occupies now wins over history")
    h.values["##Other / b.tex"]=nil;h.values["Other / b.tex"]=2;h.draw();assert(h.cfg.lut_rules["stage/m31/b.tex"]=="vanilla")
    h.values["Other / b.tex"]=1;h.draw();assert(h.cfg.lut_rules["stage/m31/b.tex"]==nil,"Follow global stores no override")
end)

test("preset action buttons stay within very narrow panels",function()
    for _,width in ipairs({150,180,200,220,320,900}) do
        local h=boot({width=width,no_hover=true});h.draw()
        local load,clear=h.button_rows.Load,h.button_rows.Clear
        local available=width-h.controls.Load.cursor_x-24
        assert(load.size[1]<=available and clear.size[1]<=available,"preset action exceeds panel width")
        if clear.same_line then
            assert(load.size[1]+clear.size[1]+10<=available,"preset action row exceeds panel width")
        else assert(load.size[1]==clear.size[1],"stacked actions share the available width") end
    end
end)
test("LUT selector keeps its ID when a path enters or leaves the current scene",function()
    local h=boot({no_hover=true});h.cfg.lut_path_rules=true
    local path="stage/m31/day.tex"
    h.view.lut={catalog={{path=path,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}},
        detected={{key="cube0",path=path}}}
    local function id(item) return item.id_scope..":"..(item.raw:match("###(.+)$") or item.raw) end
    h.draw();local active=h.controls["Day / day.tex [active]"]
    h.view.lut.detected={};h.draw();local inactive=h.controls["Day / day.tex"]
    assert(id(active)==id(inactive),"active marker must not close or reset a LUT selector")
end)
test("LUT selectors for identical displayed names have distinct path IDs",function()
    local h=boot({no_hover=true});h.cfg.lut_path_rules=true
    h.view.lut={detected={},catalog={
        {path="stage/m31/a/day.tex",label="day.tex",group="Map m31",variant="Day",slots={cube0=true}},
        {path="stage/m31/b/day.tex",label="day.tex",group="Map m31",variant="Day",slots={cube0=true}},
    }}
    h.draw();local ids,total={},0
    for _,item in ipairs(h.trace) do
        if item.kind=="control" and item.label=="Day / day.tex" then
            local id=item.id_scope..":"..(item.raw:match("###(.+)$") or item.raw)
            assert(not ids[id],"different LUT paths cannot share a selector ID")
            ids[id]=true;total=total+1
        end
    end
    assert(total==2,"both LUT selectors stay available")
end)
test("preset LUT requirements are amber inside their own tooltips",function()
    local h=boot({full_api=true,width=320});h.draw()
    local amber=0xFF5CC4F2
    for _,name in ipairs({"Vanilla+","Realistic [WIP]"}) do
        local requirement,description={},{}
        for _,item in ipairs(h.trace) do
            if item.tooltip and item.tooltip_source==name then
                if item.color==amber then requirement[#requirement+1]=item.label
                elseif not item.color then description[#description+1]=item.label end
            end
        end
        local line=table.concat(requirement," ")
        assert(line:find("natives folder",1,true) and line:find("Enable Loose File Loader",1,true),"amber requirement belongs to "..name)
        assert(#description>0,"description stays in the ordinary tooltip color")
        if name=="Realistic [WIP]" then assert(table.concat(description," "):find("unlit caves",1,true),"cave warning stays readable") end
    end
    for _,item in ipairs(h.trace) do
        if item.tooltip_source=="Vanilla" then assert(item.color~=amber,"Vanilla needs no supplied LUT") end
    end
end)

test("the renamed WIP preset remains applicable and its buttons fit narrow panels",function()
    for _,width in ipairs({180,220,320,450,640,900}) do
        local h=boot({width=width,no_hover=true});h.click["Realistic [WIP]"]=true;h.draw()
        assert(h.events.preset=="Realistic [WIP]" and h.cfg.custom_ev and h.cfg.ev==1)
        for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]"}) do
            local button=h.button_rows[name]
            assert(button.size[1]>0 and button.size[1]<=width-64,"preset width fits "..width)
            if button.same_line then assert(button.size[1]>=utf8.len(name)*7+16,"label fits the button") end
        end
    end
end)

test("fallback warnings are red and leave the selected global and per-LUT Color boost grades unchanged",function()
    local h=boot();h.cfg.neutral_luts=true;h.cfg.lut_color_boost=2;h.cfg.lut_path_rules=true
    h.cfg.lut_rules["stage/m03/day.tex"]="boost_strong";h.view.lut={fallbacks={boost_medium="Missing file"}}
    h.draw()
    local found=false
    for _,item in ipairs(h.trace) do
        if not item.tooltip and item.color==RED and item.label:find("Neutral is used",1,true) then found=true end
    end
    assert(found and h.cfg.lut_color_boost==2 and h.cfg.lut_rules["stage/m03/day.tex"]=="boost_strong")
    h.click["Save custom preset"]=true;h.draw()
    local saved=h.view.slots[1].settings
    assert(saved.lut_color_boost==2 and saved.lut_rules["stage/m03/day.tex"]=="boost_strong" and saved.fallbacks==nil)
end)
test("HDR LUT choices and presets remain editable while SDR output controls stay suspended",function()
    local h=boot();local path="stage/m31/day.tex";local label="Day / day.tex [active]"
    h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true;h.cfg.custom_gamma=true;h.cfg.custom_brightness=true
    h.view.hdr="HDR";h.view.lut={detected={{key="cube0",path=path}},catalog={
        {path=path,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}}}
    h.values["Replacement LUT"]=2;h.values[label]=5
    h.values["Custom SDR gamma"]=false;h.values["Custom SDR brightness"]=false;h.draw()
    assert(h.cfg.lut_color_boost==1 and h.cfg.lut_rules[path]=="boost_medium")
    assert(h.cfg.custom_gamma and h.cfg.custom_brightness and h.controls["Gamma"].disabled)
    assert(h.controls["Min brightness"].disabled and h.controls["Max brightness"].disabled)
    assert(h.titles.color=="LUT Manager  (2 on)" and h.titles.image=="Image")
    h.click["Save custom preset"]=true;h.draw()
    h.values["Replacement LUT"]=1;h.values[label]=2;h.draw()
    h.click.Load=true;h.draw()
    assert(h.cfg.lut_color_boost==1 and h.cfg.lut_rules[path]=="boost_medium")
    h.view.hdr="Unknown";h.draw();assert(h.titles.color=="LUT Manager  (2 on)")
end)

test("HDR Color boost fallback warning is red while its requirement stays amber",function()
    local h=boot();h.view.hdr="HDR";h.cfg.neutral_luts=true;h.cfg.lut_color_boost=1
    h.view.lut={fallbacks={boost_subtle="Missing file"}};h.draw()
    local warning="Some replacement LUTs could not be loaded. Neutral is used for those grades; your selections are kept."
    assert(h.colors[warning]==RED and not h.labels["LUT replacement requires SDR output."])
    local amber=false
    for _,item in ipairs(h.trace) do
        if item.label:find("Requirement: Color boost",1,true) then assert(item.color==0xFF5CC4F2);amber=true end
    end
    assert(amber)
end)
test("turning LUT replacement off locks every dependent control and preserves choices in SDR and HDR",function()
    for _,output in ipairs({"SDR","HDR"}) do
        local h=boot();local path="stage/m31/day.tex";local label="Day / day.tex [active]"
        h.view.hdr=output;h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true;h.cfg.lut_color_boost=2
        h.cfg.lut_all_slots=false;h.cfg.lut_slots.cube0=true;h.cfg.lut_rules[path]="boost_medium"
        h.view.lut={detected={{key="cube0",label="ColorCube 0",path=path}},catalog={
            {path=path,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}}}}
        h.values["Search LUTs"]="m31";h.values.Show=2;h.values["Slot filter"]=2;h.draw()
        h.values["LUT replacement"]=false;h.values["Replacement LUT"]=4
        h.values["All detected LUT slots"]=true;h.values["ColorCube 0##cube0"]=false
        h.values["Use LUT overrides"]=false;h.values[label]=2
        h.values["Search LUTs"]="no match";h.values.Show=3;h.values["Slot filter"]=3
        h.click["Clear filters"]=true;h.labels={};h.draw()
        local controls={"Replacement LUT","All detected LUT slots","ColorCube 0##cube0",
            "Use LUT overrides","Search LUTs","Show","Slot filter","Clear filters",label}
        assert(not h.cfg.neutral_luts and not h.controls["LUT replacement"].disabled)
        for _,name in ipairs(controls) do assert(h.controls[name].disabled,name) end
        assert(h.cfg.lut_color_boost==2 and not h.cfg.lut_all_slots and h.cfg.lut_slots.cube0)
        assert(h.cfg.lut_path_rules and h.cfg.lut_rules[path]=="boost_medium" and h.labels["1 shown / 1 discovered"])
        h.click["Save custom preset"]=true;h.draw();local saved=h.view.slots[1].settings
        assert(not saved.neutral_luts and saved.lut_color_boost==2 and saved.lut_slots.cube0)
        assert(saved.lut_path_rules and saved.lut_rules[path]=="boost_medium")
        h.values["LUT replacement"]=true;h.draw()
        for _,name in ipairs(controls) do assert(not h.controls[name].disabled,name) end
        h.values["Replacement LUT"]=4;h.values["ColorCube 0##cube0"]=false;h.values[label]=6;h.draw()
        assert(h.cfg.lut_color_boost==3 and not h.cfg.lut_slots.cube0 and h.cfg.lut_rules[path]=="boost_strong")
        assert(saved.lut_color_boost==2 and saved.lut_slots.cube0 and saved.lut_rules[path]=="boost_medium")
    end
end)
local function custom_view()
    return {available=true,scanned=true,revision=1,entries={
        {id="custom:warm.tex",label="Custom - Warm",path="rise_rehydrated/custom_lut/warm.tex",custom=true},
        {id="custom:night/blue.tex",label="Custom - Night/Blue",path="rise_rehydrated/custom_lut/night/blue.tex",custom=true}}}
end
test("custom grades are visibly distinct in global and per-path choices and save in presets",function()
    local h=boot();h.cfg.neutral_luts=true;h.cfg.lut_path_rules=true
    local day,night="stage/m31/day.tex","stage/m31/night.tex"
    local day_label,night_label="Day / day.tex [active]","Night / night.tex"
    h.view.lut={custom=custom_view(),detected={{key="cube0",path=day}},catalog={
        {path=day,label="day.tex",group="Map m31",variant="Day",slots={cube0=true}},
        {path=night,label="night.tex",group="Map m31",variant="Night",slots={cube0=true}}}}
    local original=imgui.combo
    imgui.combo=function(label,value,items)
        local visible=label:gsub("^##",""):gsub("###.*$","")
        if visible=="Replacement LUT" then
            assert(#items==6 and items[1]=="Neutral" and items[4]=="Color boost - Strong")
            assert(items[5]=="Custom - Night/Blue" and items[6]=="Custom - Warm")
        elseif visible==day_label or visible==night_label then
            assert(#items==8 and items[2]=="Vanilla" and items[7]=="Custom - Night/Blue" and items[8]=="Custom - Warm")
        end
        return original(label,value,items)
    end
    h.values["Replacement LUT"]=6;h.values[day_label]=7;h.values[night_label]=2;h.draw()
    assert(h.cfg.lut_custom=="custom:warm.tex" and h.cfg.lut_rules[day]=="custom:night/blue.tex" and h.cfg.lut_rules[night]=="vanilla")
    h.click["Save custom preset"]=true;h.draw()
    h.values["Replacement LUT"]=3;h.values[day_label]=3;h.draw()
    assert(h.cfg.lut_custom=="" and h.cfg.lut_color_boost==2 and h.cfg.lut_rules[day]=="neutral")
    h.click.Load=true;h.draw()
    assert(h.cfg.lut_custom=="custom:warm.tex" and h.cfg.lut_rules[day]=="custom:night/blue.tex" and h.cfg.lut_rules[night]=="vanilla")
    assert(h.labels["Custom LUT library"] and h.labels["2 custom LUTs discovered"])
end)
test("missing custom selections remain visible and editable after preset loading",function()
    local h=boot();h.cfg.neutral_luts=true;h.cfg.lut_custom="custom:absent.tex"
    h.view.lut={custom={available=true,scanned=true,entries={},revision=1},fallbacks={["custom:absent.tex"]="File missing"}}
    local original=imgui.combo
    imgui.combo=function(label,value,items)
        if label:gsub("^##","")=="Replacement LUT" then assert(value==5 and items[value]=="Custom - absent [missing]") end
        return original(label,value,items)
    end
    h.draw();assert(h.cfg.lut_custom=="custom:absent.tex")
    assert(red_labels(h):find("Some replacement LUTs could not be loaded.",1,true))
    h.click["Save custom preset"]=true;h.draw();assert(h.view.slots[1].settings.lut_custom=="custom:absent.tex")
end)
test("custom library refresh is queued only when the LUT controls are enabled",function()
    local h=boot();h.view.lut={custom=custom_view()}
    for _,mode in ipairs({"option","master","tone","unavailable"}) do
        h.cfg.neutral_luts=true;h.cfg.enabled=true;h.cfg.disable_tonemapping=false;h.view.lut.custom.available=true
        if mode=="option" then h.cfg.neutral_luts=false elseif mode=="master" then h.cfg.enabled=false
        elseif mode=="tone" then h.cfg.disable_tonemapping=true else h.view.lut.custom.available=false end
        h.click["Refresh custom LUTs"]=true;h.draw();assert(not h.events.refresh)
        assert(h.controls["Refresh custom LUTs"].disabled)
    end
    h.view.lut.custom.available=true;h.click["Refresh custom LUTs"]=true;h.draw();assert(h.events.refresh==1)
end)
test("custom library shows one compatibility warning when fs.glob is missing",function()
    local h=boot({width=1400,no_hover=true});h.cfg.neutral_luts=true
    local factory=assert(loadfile("reframework/autorun/RiseRehydrated/custom_luts.lua"))()
    local previous_fs=fs;fs={}
    local ok,library=pcall(factory);fs=previous_fs;assert(ok,library)
    assert(not library.info.available and not library.tick())
    local message="Custom LUTs need a newer REFramework build. Update REFramework to use them."
    assert(library.info.error==message)
    h.view.lut={custom=library.info};h.draw()
    local warnings=0
    for _,item in ipairs(h.trace) do
        if not item.tooltip and item.color==RED and item.label==message then warnings=warnings+1 end
    end
    assert(warnings==1,"expected one compatibility warning, got "..warnings)
    assert(h.controls["Refresh custom LUTs"].disabled)
    h.trace={};h.view.lut.custom={available=true,scanned=false,entries={},error="Could not scan the custom LUT folder."}
    h.draw();local red=red_labels(h)
    assert(red:find("Could not scan the custom LUT folder.",1,true),"available library errors must stay visible")
    assert(not red:find(message,1,true))
end)

test("custom library and unavailable LUT details start folded",function()
    local h=boot({defaults=true,nodes={color=true}});h.cfg.neutral_luts=true;h.view.lut={custom=custom_view(),fallbacks={boost_medium="Unavailable"}}
    h.draw();assert(h.defaults["Custom LUT library"]==false and h.defaults["Unavailable LUTs"]==false)
    assert(not h.controls["Refresh custom LUTs"],"folded library must not draw its contents")
end)
test("custom selection labels are cached while only the UI is redrawn",function()
    local h=boot();h.cfg.neutral_luts=true;h.view.lut={custom=custom_view()}
    local original=imgui.combo;local first
    imgui.combo=function(label,value,items)
        if label:gsub("^##","")=="Replacement LUT" then
            if first then assert(items==first,"unchanged choices should reuse their cached table") else first=items end
        end
        return original(label,value,items)
    end
    for _=1,30 do h.draw() end
end)
local function environment_view(h)
    h.view.environment={available=true,map="m01",area="3",period="night",time="21:30",sources={},active={}}
    local entry={ids={"*","0","1","2","3","4","15"},labels={"All areas","Area 0","Area 1","Area 2","Area 3","Area 4","Area 15"},indices={["*"]=1,["0"]=2,["1"]=3,["2"]=4,["3"]=5,["4"]=6,["15"]=7}}
    h.view.environment.areas={maps={m01=entry}}
    h.cfg.environment_profiles=true
end
local function colored(h,color)
    local out={}
    for _,item in ipairs(h.trace) do if item.color==color and not item.tooltip then out[#out+1]=item.label end end
    return table.concat(out,"\n").."\n"
end
test("environment section starts folded and shows its blocks as headings, not nested nodes",function()
    local h=boot({defaults=true});environment_view(h);h.draw()
    assert(h.defaults.environment==false and not h.controls.Map)
    h.nodes.environment=true;h.draw()
    for _,name in ipairs({"Active rules","Rule editor","Saved rules"}) do assert(h.defaults[name]==nil,name) end
    for _,name in ipairs({"CURRENT LOCATION","SAVED RULES","RULE EDITOR"}) do assert(h.labels[name],name) end
    assert(h.controls.Map and h.controls["Rule / Custom exposure (EV)"])
end)
test("environment menu balances every scope on older builds and narrow layouts",function()
    for _,options in ipairs({{old_api=true},{full_api=true},{full_api=true,width=220},{width=220}}) do
        local h=boot(options);environment_view(h)
        h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:3:night"]={custom_ev=true,ev=2,custom_far_fog=true,custom_fog_color=true},
            ["m01:*:any"]={custom_fog_density=true,fog_density=.6,enabled=false}}}).environment_rules
        h.draw()
        assert(h.controls["Enable Environment Profiles"] and h.controls.Map and h.controls["Rule / Custom exposure (EV)"])
        assert(h.controls["Rule / Far fog end distance"] and h.controls["Rule / Fog color RGB"] and h.controls.Delete)
    end
end)
test("the editor first targets the detected location, then keeps the user's choice",function()
    local h=boot();environment_view(h);h.draw()
    assert(h.controls.Map.value==2 and h.controls.Area.value==5 and h.controls.Time.value==3)
    h.values.Time=1;h.draw();h.view.environment.area="4";h.view.environment.period="day";h.draw()
    assert(h.controls.Area.value==5 and h.controls.Time.value==1,"location changes must not move an open editor")
    h.click["Edit rule for here"]=true;h.draw()
    assert(h.controls.Area.value==6 and h.controls.Time.value==2)
end)
test("rule editor stores tri-state controls, area+night targets and bounded values",function()
    local h=boot();environment_view(h)
    h.values.Map=2;h.values.Area=5;h.values.Time=3
    h.values["Rule / Custom exposure (EV)"]=3;h.values["Rule / Exposure"]=99
    h.values["Rule / Exposure mode"]=2;h.values["Rule / Fog density"]=3;h.values["Rule / Fog density value"]=-1
    h.draw();local rule=h.cfg.environment_rules["m01:3:night"]
    assert(rule.custom_ev and rule.ev==5 and rule.fixed_exposure==false and rule.custom_fog_density and rule.fog_density==0)
    assert(h.cfg.ev==0 and not h.cfg.custom_ev,"editing a profile must not change global settings")
    h.values["Rule / Custom exposure (EV)"]=2;h.draw();rule=h.cfg.environment_rules["m01:3:night"];assert(rule.custom_ev==false)
    h.values["Rule / Custom exposure (EV)"]=1;h.draw();rule=h.cfg.environment_rules["m01:3:night"]
    assert(rule.custom_ev==nil and rule.ev==nil and rule.custom_fog_density)
end)
test("rule colors and fog distances use the same safe limits as global controls",function()
    local h=boot();environment_view(h);h.click["Edit rule for here"]=true
    h.values["Rule / Fog color"]=3;h.values["Rule / Fog color RGB"]={x=-1,y=5,z=.2}
    h.values["Rule / Fog start distance"]=3;h.values["Rule / Fog start distance value"]=20000
    h.values["Rule / Distant fog"]=3;h.values["Rule / Far fog end distance"]=20000;h.values["Rule / Far fog transition width"]=20000
    h.draw();local rule=h.cfg.environment_rules["m01:3:night"]
    assert(rule.fog_red==0 and rule.fog_green==1 and rule.fog_blue==.2 and rule.fog_distance==10000)
    assert(rule.far_fog_end==10000 and rule.far_fog_range==10000)
    h.values["Rule / Far fog end distance"]=1;h.draw();assert(h.cfg.environment_rules["m01:3:night"].far_fog_end==10000)
end)
test("the rule editor offers both village identities and targets the detected village",function()
    local h=boot();environment_view(h);h.view.environment.map="v02";h.view.environment.area="2"
    h.click["Edit rule for here"]=true;h.values["Rule / Custom exposure (EV)"]=3;h.values["Rule / Exposure"]=2
    h.draw()
    local villages={}
    for _,map in ipairs(settings.environment_maps) do
        if map.kind=="village" then villages[#villages+1]=map.id end
    end
    assert(#villages==2 and villages[1]=="v01" and villages[2]=="v02")
    assert(h.cfg.environment_rules["v02:2:night"].ev==2 and not h.cfg.environment_rules["v01:2:night"])
    h.view.environment.map="v01";h.click["Edit rule for here"]=true;h.values["Rule / Custom exposure (EV)"]=3;h.values["Rule / Exposure"]=-2;h.draw()
    assert(h.cfg.environment_rules["v01:2:night"].ev==-2 and h.cfg.environment_rules["v02:2:night"].ev==2)
end)
test("copy global, disable rule, clear and custom preset load keep their data independent",function()
    local h=boot();environment_view(h);h.cfg.custom_ev=true;h.cfg.ev=1.5
    h.click["Edit rule for here"]=true;h.click["Rule / Copy global"]=true;h.draw()
    local rule=h.cfg.environment_rules["m01:3:night"]
    assert(rule.custom_ev and rule.ev==1.5 and rule.disable_fog==false and rule.custom_fog_opacity==false)
    h.values["Rule / Rule enabled"]=false;h.values.Name="Area look";h.click["Save custom preset"]=true;h.draw()
    -- Presets render before the editor; save once more to capture this edit.
    h.click["Overwrite custom preset"]=true;h.draw();assert(h.view.slots[1].settings.environment_rules["m01:3:night"].enabled==false)
    h.click["Rule / Clear rule"]=true;h.draw();assert(not h.cfg.environment_rules["m01:3:night"])
    h.click.Load=true;h.draw();assert(h.cfg.environment_profiles and h.cfg.environment_rules["m01:3:night"].ev==1.5)
end)
test("profile editing starts from the less-specific inherited values",function()
    local h=boot();environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:*:night"]={custom_ev=true,ev=2.5}}}).environment_rules
    h.click["Edit rule for here"]=true;h.values["Rule / Custom exposure (EV)"]=3;h.draw()
    assert(h.cfg.environment_rules["m01:3:night"].ev==2.5)
end)
test("Inherit rows show the inherited value and its source; overridden rows are petal",function()
    for _,scale in ipairs({1,1.5,2}) do
        local h=boot({full_api=true,no_hover=true,font_scale=scale});environment_view(h);h.cfg.custom_ev=true;h.cfg.ev=1
        h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:*:any"]={custom_fog_density=true,fog_density=.6},
            ["m01:3:night"]={custom_far_fog=false}}}).environment_rules
        local expected={"0.60x · All areas","+1.00 EV · Global","Automatic · Global","Game fog · Global","Vanilla"}
        local wanted,beside={},{}
        for _,value in ipairs(expected) do wanted[value]=true end
        local same=false
        local original_line,original_text=imgui.same_line,imgui.text
        imgui.same_line=function() same=true;original_line() end
        imgui.text=function(value)
            if wanted[value] then beside[value]=same end
            original_text(value);same=false
        end
        h.draw()
        for _,value in ipairs(expected) do assert(beside[value],value.." must sit beside its selector at font scale "..scale) end
        assert(colored(h,PETAL):find("Distant fog",1,true) and not colored(h,PETAL):find("Fog density\n",1,true))
        for _,item in ipairs(h.trace) do
            if item.label=="Transition duration" and item.kind=="text" and not item.tooltip then
                assert(h.controls["Environment transition"].cursor_x==item.cursor_x,"Transition's slider starts beneath its caption")
            end
        end
    end
end)
test("Current location lists each applied control with its live value and source rule",function()
    local h=boot({full_api=true});environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:3:night"]={custom_ev=true,ev=1.5}}}).environment_rules
    h.view.environment.sources={custom_ev="m01:3:night"};h.view.environment.active={"m01:3:night"}
    h.view.environment.effective=setmetatable({custom_ev=true,ev=1.5},{__index=h.cfg})
    h.draw()
    assert(h.labels["Quest map m01 · Area 3 · Night 21:30"] and h.labels["+1.50 EV"] and h.labels["Area 3 · Night"])
    assert(h.labels["Other controls use your global settings."])
    assert(colored(h,PETAL):find("Area 3 · Night",1,true),"a rule applying here is highlighted in the list")
end)
test("main switch, master switch and unavailable APIs lock every environment control",function()
    for _,mode in ipairs({"profiles","master","unavailable"}) do
        local h=boot({full_api=true});environment_view(h)
        h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:3:night"]={custom_ev=true,ev=2}}}).environment_rules
        if mode=="profiles" then h.cfg.environment_profiles=false elseif mode=="master" then h.cfg.enabled=false else h.view.environment.available=false end
        h.values.Map=2;h.values["Rule / Custom exposure (EV)"]=3;h.values["Area 3 · Night"]=false;h.values["##Environment transition"]=3
        h.click["Discover map areas"]=true;h.click["Rule / Copy global"]=true;h.click.Delete=true;h.click.Edit=true;h.draw()
        local rule=h.cfg.environment_rules["m01:3:night"]
        assert(rule and rule.enabled and rule.ev==2 and not h.events.environment_refresh and h.cfg.environment_transition==15,mode)
        assert(not h.controls.Map and not h.controls["Discover map areas"],"the editor and location block are hidden while off")
        for _,name in ipairs({"Area 3 · Night","Edit","Delete","Environment transition"}) do assert(h.controls[name].disabled,mode.." "..name) end
    end
end)
test("location refresh only queues detection and does not create a rule",function()
    local h=boot();environment_view(h);h.click["Discover map areas"]=true;h.draw()
    assert(h.events.environment_refresh==1 and next(h.cfg.environment_rules)==nil)
end)
test("saved-rule Edit retargets the editor and marks the rule being edited",function()
    local h=boot({defaults=true,nodes={environment=true}});environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={["m31:15:night"]={custom_ev=true,ev=3}}}).environment_rules
    h.click.Edit=true;h.draw();assert(h.controls.Map and not h.labels.Editing)
    h.draw();assert(h.labels.Editing,"the next frame marks the edited rule")
    h.values["Rule / Custom exposure (EV)"]=2;h.draw()
    assert(h.cfg.environment_rules["m31:15:night"].custom_ev==false)
end)
test("the list checkbox turns a rule off without deleting it and the summary describes it",function()
    local h=boot();environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:*:any"]={custom_fog_density=true,fog_density=.6,custom_ev=false}}}).environment_rules
    h.values["All areas · Any time"]=false;h.draw()
    local rule=h.cfg.environment_rules["m01:*:any"]
    assert(rule and rule.enabled==false and rule.fog_density==.6)
    assert(h.labels["Exposure off · Density 0.60x"])
    assert(not colored(h,PETAL):find("All areas · Any time",1,true),"a rule that is off is never highlighted")
end)
test("location failures appear in red and do not disable the global image controls",function()
    local h=boot();environment_view(h);h.view.environment.error="Injected location read failure";h.draw()
    assert(red_labels(h):find("Location detection error",1,true))
    assert(not h.controls["Custom exposure (EV)"].disabled)
end)
test("area choices use detected IDs rather than positions or a fixed 16-area list",function()
    local h=boot();environment_view(h)
    h.view.environment.areas.maps.m01={ids={"*","0","3","12"},labels={"All areas","Area 0","Area 3","Area 12"},indices={["*"]=1,["0"]=2,["3"]=3,["12"]=4}}
    h.values.Map=2;h.values.Area=3;h.values.Time=2;h.values["Rule / Custom exposure (EV)"]=3;h.draw()
    assert(#h.controls.Area.items==4 and h.cfg.environment_rules["m01:3:day"])
    h.values.Area=4;h.values["Rule / Custom exposure (EV)"]=3;h.draw()
    assert(h.cfg.environment_rules["m01:12:day"] and not h.cfg.environment_rules["m01:2:day"])
end)
test("an unknown map offers All areas and selecting it clears the previous area",function()
    local h=boot();environment_view(h);h.click["Edit rule for here"]=true;h.draw()
    h.values.Map=4;h.draw()
    assert(#h.controls.Area.items==1 and h.controls.Area.items[1]=="All areas")
    h.values["Rule / Custom exposure (EV)"]=3;h.draw();assert(h.cfg.environment_rules["m03:*:night"])
end)
test("newly discovered choices cannot shift a previously selected area's rule",function()
    local h=boot();environment_view(h);h.click["Edit rule for here"]=true;h.values["Rule / Custom exposure (EV)"]=3;h.draw()
    h.view.environment.areas.maps.m01={ids={"*","3"},labels={"All areas","Area 3"},indices={["*"]=1,["3"]=2}}
    h.values["Rule / Exposure"]=2;h.draw()
    assert(h.cfg.environment_rules["m01:3:night"].ev==2 and not h.cfg.environment_rules["m01:0:night"])
end)
test("an undetected saved area remains editable but cannot create rules for another time",function()
    local h=boot();environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={["m31:15:night"]={custom_ev=true,ev=3}}}).environment_rules
    h.click.Edit=true;h.draw();h.values["Rule / Exposure"]=1;h.draw()
    assert(h.controls.Area.items[2]=="Area 15 (not detected)" and h.cfg.environment_rules["m31:15:night"].ev==1)
    h.values.Time=2;h.values["Rule / Custom exposure (EV)"]=3;h.click["Rule / Copy global"]=true;h.draw()
    assert(not h.cfg.environment_rules["m31:15:day"] and h.controls["Rule / Custom exposure (EV)"].disabled)
end)
test("Delete removes only that rule, preserves preset copies and is locked while profiles are off",function()
    local h=boot();environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={
        ["m01:3:night"]={custom_ev=true,ev=2},["m03:*:day"]={custom_fog_density=true,fog_density=.5}}}).environment_rules
    h.click["Save custom preset"]=true;h.draw()
    h.cfg.environment_profiles=false;h.click.Delete=true;h.draw()
    assert(h.cfg.environment_rules["m01:3:night"] and h.cfg.environment_rules["m03:*:day"],"locked while off")
    h.cfg.environment_profiles=true;h.click.Delete=true;h.draw()
    assert(not h.cfg.environment_rules["m01:3:night"] and h.cfg.environment_rules["m03:*:day"])
    assert(h.view.slots[1].settings.environment_rules["m01:3:night"].ev==2)
    h.click.Load=true;h.draw();assert(h.cfg.environment_rules["m01:3:night"].ev==2)
end)
test("saved rule buttons sit on the rule's row when space permits and remain usable when narrow",function()
    for _,width in ipairs({1100,220}) do
        local h=boot({full_api=true,width=width});environment_view(h)
        h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:*:day"]={custom_ev=true,ev=2}}}).environment_rules
        h.draw();assert(h.controls.Edit and h.controls.Delete and h.button_rows.Delete.same_line)
        assert(h.small_buttons and h.small_buttons>=2,"REFramework small buttons are used when available")
        h.click.Delete=true;h.draw();assert(not h.cfg.environment_rules["m01:*:day"])
    end
end)
test("the edited rule starts an action row when its checkbox leaves too little space",function()
    local h=boot({full_api=true,width=220,no_hover=true});environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={
        ["m01:3:night"]={custom_ev=true,ev=1}}}).environment_rules
    h.draw()
    local same,seen=false,false
    local original_line,original_text=imgui.same_line,imgui.text
    imgui.same_line=function() same=true;original_line() end
    imgui.text=function(value)
        if value=="Editing" then
            seen=true;assert(not same,"the checkbox, Editing and Delete cannot fit on this row")
        end
        original_text(value);same=false
    end
    h.draw();assert(seen and h.controls.Delete)
end)
test("long inherited values remain visible and do not overflow the editor's columns",function()
    local h=boot({full_api=true,width=540,no_hover=true});environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={
        ["m01:*:night"]={custom_far_fog=true,far_fog_end=10000,far_fog_range=10000}}}).environment_rules
    local same,seen=false,false
    local original_line,original_text=imgui.same_line,imgui.text
    imgui.same_line=function() same=true;original_line() end
    imgui.text=function(value)
        if value=="10000 / 10000 · All areas · Night" then
            seen=true
            local field=h.controls["Rule / Distant fog"]
            local right=field.cursor_x+field.width+10+imgui.calc_text_size(value).x
            assert(not same or right<=540-24,"the inherited value exceeds the panel")
        end
        original_text(value);same=false
    end
    h.draw();assert(seen,"the inherited value and its source must remain visible")
end)
test("fog suspension is explained when the selected rule itself disables fog",function()
    local h=boot({full_api=true,no_hover=true});environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={
        ["m01:3:night"]={disable_fog=true,custom_fog_density=true,fog_density=.5}}}).environment_rules
    h.draw()
    assert(h.labels["Fog is disabled here by Area 3 · Night. Fog values below are suspended."])
end)
test("custom values in wide panels end at the window's right edge",function()
    local h=boot({full_api=true,width=1400,no_hover=true});environment_view(h)
    h.cfg.environment_rules=settings.sanitize({environment_rules={["m01:3:night"]={custom_ev=true,ev=1,custom_far_fog=true,custom_fog_color=true}}}).environment_rules
    h.draw()
    local right=1400-24
    for _,name in ipairs({"Rule / Exposure","Rule / Far fog end distance","Rule / Far fog transition width","Rule / Fog color RGB"}) do
        local item=h.controls[name]
        assert(item.cursor_x>h.controls.Map.cursor_x and item.cursor_x+item.width<=right,name.." exceeds the editor width")
    end
end)
test("version and author share the tagline row when wide and wrap below it when narrow",function()
    local function row(width)
        local h=boot({width=width,no_hover=true});h.view.version="1.2.0";local same,beside=false,nil
        local original_line,original_text=imgui.same_line,imgui.text_colored
        imgui.same_line=function() same=true;original_line() end
        imgui.text_colored=function(value,color)
            if value=="v1.2.0 · by ISpectre23" then beside=same end
            original_text(value,color);same=false
        end
        h.draw();assert(h.labels["v1.2.0 · by ISpectre23"]);return beside
    end
    assert(row(900)==true and row(300)==false)
end)
local function native_view(h)
    h.view.shadows={dynamic_shadows=true};h.view.shadow_detail={lights=2,controls={}};h.view.caps.shadow_detail=true
    for _,c in ipairs(settings.shadow_controls) do h.view.shadow_detail.controls[c.key]=true end
end
test("Shadow tweaks has distances and the retained parameters with optional biases off",function()
    local h=boot();native_view(h);h.values["Shadow tweaks"]=true;h.draw()
    for _,label in ipairs({"Shadow distances","Culling scaler","Shadow depth bias",
        "Custom shadow bias","Custom shadow slope bias"}) do assert(h.labels[label],label) end
    for _,label in ipairs({"Minimum projection size","Minimum far plane","Maximum near plane","Native shadow controls","Minimum projection FOV","Shadow partitions","Shadow distance",
        "Cascade shadow range","Soft shadows","Soft shadow kernel","Read current lights"}) do assert(not h.labels[label],label) end
    assert(not h.cfg.custom_shadow_bias and not h.cfg.custom_shadow_slope_bias)
    h.values["Custom shadow bias"]=true;h.values["Shadow bias"]=.06;h.draw();assert(h.cfg.shadow_bias==.06)
    h.draw();assert(h.titles.shadows=="Shadows  (1 on)")
end)
test("culling remains a compact vector and rejects invalid components atomically",function()
    local h=boot();native_view(h);h.cfg.shadow_tweaks=true
    h.values["Culling scaler"]={x=0,y=2,z=3,w=32};h.draw()
    assert(h.cfg.shadow_culling_x==0 and h.cfg.shadow_culling_w==32 and h.controls["Culling scaler"].components==4)
    assert(h.ranges["Culling scaler"][1]==0 and h.ranges["Culling scaler"][2]==32)
    for _,v in ipairs({-1,32.01,0/0,math.huge,1e39}) do
        h.values["Culling scaler"]={x=1,y=v,z=2,w=3};h.draw()
        assert(h.cfg.shadow_culling_x==0 and h.cfg.shadow_culling_y==2 and h.cfg.shadow_culling_w==32)
    end
end)
test("shadow sliders retain native values and constrain manual entries to their ranges",function()
    local h=boot();native_view(h);h.cfg.shadow_tweaks=true;h.cfg.custom_shadow_bias=true;h.cfg.custom_shadow_slope_bias=true
    h.draw()
    for _,c in ipairs(settings.shadow_controls) do if c.kind=="number" then
        assert(h.controls[c.label].slider and h.controls[c.label].format=="%.6f",c.label)
        assert(h.ranges[c.label][1]==c.range[1] and h.ranges[c.label][2]==c.range[2],c.label)
        for _,value in ipairs({c.range[1],c.range[2],c.default}) do
            h.values[c.label]=value;h.draw();assert(h.cfg[c.key]==value,c.label)
        end
        h.values[c.label]=c.range[1]-1;h.draw();assert(h.cfg[c.key]==c.range[1],c.label)
        h.values[c.label]=c.range[2]+1;h.draw();assert(h.cfg[c.key]==c.range[2],c.label)
        for _,value in ipairs({0/0,math.huge,-math.huge}) do
            h.values[c.label]=value;h.draw();assert(h.cfg[c.key]==c.range[2],c.label)
        end
    end end
    h.cfg.enabled=false;h.values["Shadow depth bias"]=-2e12;h.draw()
    assert(h.cfg.shadow_depth_bias==10 and h.controls["Shadow depth bias"].disabled)
end)
test("redraws never round saved distances or enable optional bias",function()
    local h=boot();native_view(h);h.cfg.shadow_tweaks=true
    local before=h.cfg.shadow_distance_near;local drag=imgui.drag_float4
    local function single(n)return string.unpack("f",string.pack("f",n))end
    imgui.drag_float4=function(...)
        local changed,v=drag(...)
        return changed,{x=single(v.x),y=single(v.y),z=single(v.z),w=single(v.w)}
    end
    for _=1,5 do h.draw()end
    assert(h.cfg.shadow_distance_near==before and not h.cfg.custom_shadow_bias)
end)

test("distance edits preserve invalid order for native diagnostics instead of clamping",function()
    local h=boot();native_view(h);h.cfg.shadow_tweaks=true
    h.values["Shadow distances"]={x=-2,y=-3,z=30,w=1000000};h.draw()
    assert(h.cfg.shadow_distance_near==-2 and h.cfg.shadow_distance_mid==-3 and h.cfg.shadow_distance_end==1000000)
end)

test("tweak advanced options start folded and red Dynamic Shadows warnings stay visible",function()
    local h=boot({defaults=true});native_view(h);h.cfg.shadow_tweaks=true;h.view.shadows.dynamic_shadows=false;h.draw()
    local warning="Enable Dynamic Shadows in the game's graphics settings."
    assert(h.colors[warning]==RED and not h.labels["Shadow distances"])
    h.nodes.shadows=true;h.draw();assert(h.defaults.shadow_advanced==false and not h.labels["Shadow distances"])
    h.nodes.shadow_advanced=true;h.draw();h.draw();assert(h.labels["Shadow distances"] and h.nodes.shadow_advanced)
    h.nodes.shadows=false;h.cfg.enabled=false;h.labels={};h.draw();assert(not h.labels[warning])
end)
test("shadow preset buttons sit between look presets and custom slots and overlay settings",function()
    for _,width in ipairs({220,1100}) do
        local h=boot({width=width});native_view(h);h.cfg.custom_ev=true;h.cfg.ev=-2;h.cfg.custom_shadow_resolution=true
        h.click["SD Shadows"]=true;h.draw()
        assert(h.events.shadow_preset=="SD Shadows" and not h.cfg.custom_shadow_resolution and h.cfg.custom_ev and h.cfg.ev==-2)
        assert(h.cfg.shadow_tweaks and h.cfg.shadow_variance==.0006 and h.cfg.disable_prebaked_shadows)
        h.click["HD Shadows"]=true;h.draw()
        assert(h.cfg.custom_shadow_resolution and h.cfg.shadow_resolution==3584 and h.cfg.shadow_variance==.00035 and h.cfg.disable_prebaked_shadows)
        local order={};for i,item in ipairs(h.trace) do if not order[item.label] then order[item.label]=i end end
        assert(order["Vanilla"]<order["SHADOW PRESETS"] and order["SHADOW PRESETS"]<order["CUSTOM PRESETS"])
    end
end)

test("exposure protection is locked exactly when both exposure sources are off",function()
    local label="Disable Custom exposure on title screen and cutscenes"
    for _,custom in ipairs({false,true}) do
        for _,profiles in ipairs({false,true}) do
            for _,stored in ipairs({false,true}) do
                local h=boot();h.cfg.custom_ev=custom;h.cfg.environment_profiles=profiles
                h.cfg.preserve_cinematic_exposure=stored;h.values[label]=not stored;h.draw()
                assert(h.controls[label].disabled==(not custom and not profiles))
                if custom or profiles then assert(h.cfg.preserve_cinematic_exposure==not stored)
                else assert(h.cfg.preserve_cinematic_exposure==stored) end
            end
        end
    end
end)
test("irrelevant exposure protection errors are hidden while its editor is locked",function()
    local h=boot();h.view.exposure_error="Playback API unavailable";h.draw()
    assert(not red_labels(h):find("Cutscene detection unavailable",1,true))
end)
test("Experimental renames only the tonemapping section and every warning points to it",function()
    local h=boot();native_view(h);h.cfg.shadow_tweaks=true;h.cfg.neutral_luts=true;h.view.lut={}
    h.draw();assert(h.titles.advanced=="Experimental" and h.labels.Advanced)
    assert(h.labels["ADVANCED: LUT OVERRIDES"] and h.labels["Disable tonemapping"])
    h.cfg.disable_tonemapping=true;h.draw()
    assert(h.colors["Enable tonemapping in Experimental to use LUT replacement."]==RED)
    assert(h.colors["Enable tonemapping in Experimental to use sharpening, contrast and exposure."]==RED)
    assert(not h.labels["Enable tonemapping in Advanced to use LUT replacement."])
end)

test("each advanced shadow parameter can be disabled without editing its number",function()
    local h=boot();native_view(h);h.cfg.shadow_tweaks=true;h.cfg.shadow_distance_near=4
    h.draw();assert(h.controls["Custom shadow distances"] and h.controls["Custom culling scaler"])
    h.values["Custom shadow distances"]=false;h.controls={};h.draw()
    assert(not h.cfg.custom_shadow_distances and h.cfg.shadow_distance_near==4)
    assert(not h.controls["Shadow distances"] and h.controls["Shadow depth bias"])
    h.values["Custom culling scaler"]=false;h.controls={};h.draw()
    assert(not h.cfg.custom_shadow_culling and not h.controls["Culling scaler"])
    h.values["Custom shadow distances"]=true;h.draw()
    assert(h.cfg.custom_shadow_distances and h.cfg.shadow_distance_near==4)
    h.cfg.enabled=false;h.values["Custom shadow depth bias"]=false;h.draw()
    assert(h.cfg.custom_shadow_depth_bias and h.controls["Custom shadow depth bias"].disabled)
end)
test("cinematic shadow protection has its own tooltip and only enables with active controls",function()
    local h=boot();native_view(h)
    h.view.caps.shadow_resolution=true;h.view.caps.shadow_variance=true;h.view.caps.prebaked=true
    local label="Disable shadow settings on title screen and cutscenes"
    local tooltip="Use the game's own shadows on the title screen and during cutscenes. Your shadow settings come back when gameplay resumes; a custom shadow resolution returns two seconds later. Turn this off to keep them in cutscenes too; high resolutions can lower the frame rate there."
    local resolution_tooltip="Shadow-map size. Higher values give more detailed shadows but use more GPU memory and can reduce performance."
    h.draw();assert(h.controls[label].disabled and h.cfg.preserve_cinematic_shadows)
    local index={}
    for i,item in ipairs(h.trace) do index[item.label]=i end
    assert(index["Dynamic Shadows: On"]<index[label] and index[label]<index["Custom shadow resolution"])
    for name,expected in pairs({[label]=tooltip,["Custom shadow resolution"]=resolution_tooltip}) do
        local lines={}
        for _,item in ipairs(h.trace) do
            if item.tooltip_source==name and item.label~=name then lines[#lines+1]=item.label end
        end
        assert(table.concat(lines," ")==expected)
    end
    for _,key in ipairs({"custom_shadow_resolution","custom_shadow_variance","disable_prebaked_shadows","shadow_tweaks"}) do
        h.cfg[key]=true;h.values[label]=false;h.draw()
        assert(not h.controls[label].disabled and not h.cfg.preserve_cinematic_shadows)
        assert(h.titles.shadows=="Shadows  (1 on)")
        h.cfg[key]=false;h.cfg.preserve_cinematic_shadows=true
    end
    h.cfg.custom_shadow_variance=true;h.cfg.enabled=false;h.draw();assert(h.controls[label].disabled)
end)
test("shadow playback error tells the user how to resume their settings",function()
    local h=boot();native_view(h)
    h.view.caps.shadow_variance=true;h.cfg.custom_shadow_variance=true
    h.view.shadows.playback_error="Playback unavailable";h.draw()
    local warning="Cutscene detection unavailable. Shadow settings stay paused. Turn off Disable shadow settings on title screen and cutscenes, or update REFramework. See Error details for more information."
    local function warning_text()
        local lines={}
        for _,item in ipairs(h.trace) do
            if item.header=="shadows" and item.color==RED then lines[#lines+1]=item.label end
        end
        return table.concat(lines," ")
    end
    assert(warning_text()==warning)
    h.cfg.preserve_cinematic_shadows=false;h.trace={};h.draw();assert(warning_text()=="")
end)
test("resolution choices include both intermediate sizes in ascending order",function()
    local h=boot();native_view(h);h.view.caps.shadow_resolution=true;h.cfg.custom_shadow_resolution=true;h.draw()
    local expected={384,512,768,1024,2048,3072,3584,4096}
    for i,value in ipairs(expected) do
        h.values["Shadow resolution"]=i;h.draw();assert(h.cfg.shadow_resolution==value)
    end
    assert(h.controls["Shadow resolution"].items[6]=="3072")
    assert(h.controls["Shadow resolution"].items[7]=="3584" and h.controls["Shadow resolution"].items[8]=="4096")
end)


-- Camera controls ---------------------------------------------------------
local function fov_view(h)
    h.view.caps.fov=true;h.view.caps.camera_distance=true;h.view.caps.fov_contexts={}
    for _,context in ipairs(settings.fov_contexts) do h.view.caps.fov_contexts[context.id]=true end
    h.view.fov={context="sheathed"};h.view.camera_distance={context="sheathed"}
end
test("camera features and all global and custom overrides start off",function()
    local h=boot();fov_view(h);h.draw()
    assert(h.controls["Custom field of view"] and h.controls["Custom camera distance"])
    assert(not h.controls["Global field of view"] and not h.controls["Global camera distance"])
    assert(not h.cfg.custom_fov and not settings.fov_active(h.cfg) and not settings.distance_active(h.cfg))
    for label in pairs(h.labels) do assert(not label:find("EXPERIMENTAL:",1,true),label) end
end)
test("FOV modes expose sliders only for Custom and retain independent values",function()
    local h=boot();fov_view(h);h.cfg.custom_fov=true
    h.values["Weapon sheathed field of view mode"]=3;h.values["Weapon sheathed field of view"]=85;h.draw()
    assert(h.cfg.fov_sheathed_mode==2 and h.cfg.fov_sheathed==85 and h.cfg.fov_drawn_mode==0)
    assert(h.ranges["Weapon sheathed field of view"][1]==20 and h.ranges["Weapon sheathed field of view"][2]==120)
    assert(h.controls["Weapon sheathed field of view"].format=="%.1f deg")
    assert(not h.controls["Weapon drawn field of view"])
    for _,context in ipairs(settings.fov_contexts) do assert(h.controls[context.label.." field of view mode"]) end
end)
test("master bypass disables camera editing while preserving modes and values",function()
    local h=boot();fov_view(h);h.cfg.custom_fov=true;h.cfg.fov_sheathed_mode=2;h.cfg.fov_sheathed=85;h.cfg.enabled=false
    h.values["Weapon sheathed field of view mode"]=2;h.values["Weapon sheathed field of view"]=100;h.draw()
    assert(h.cfg.fov_sheathed_mode==2 and h.cfg.fov_sheathed==85 and h.controls["Weapon sheathed field of view mode"].disabled)
end)
test("camera controls live in their own section, independent of tonemapping, and count as separate features",function()
    local h=boot();fov_view(h);h.view.caps.tonemapping=false;h.cfg.custom_fov=true;h.cfg.fov_sheathed_mode=2
    h.cfg.custom_camera_distance=true;h.cfg.camera_distance_global_enabled=true;h.draw()
    assert(h.controls["Custom field of view"].header=="camera" and h.controls["Custom camera distance"].header=="camera")
    assert(h.titles.camera=="Camera  (2 on)" and h.titles.advanced=="Experimental")
    assert(h.labels["Camera settings save automatically and are independent of all presets."])
    assert(h.labels["No experimental options are available with the current game version."])
end)
test("camera section explains missing support and names the current situation once",function()
    local h=boot();h.view.caps.fov=false;h.view.caps.camera_distance=false;h.draw()
    assert(h.labels["Camera options are unavailable with the current game version."] and not h.controls["Custom field of view"])
    h=boot();fov_view(h);h.view.fov={context="drawn"};h.cfg.custom_fov=true;h.nodes.fov_situations=true;h.draw()
    assert(h.labels["Current camera situation: Weapon drawn"] and not h.labels["Current camera situation"])
    h.view.caps.fov_contexts.drawn=false;h.labels={};h.draw()
    assert(not h.labels["Current camera situation: Weapon drawn"])
end)
test("unavailable situations are hidden and shadow presets preserve camera choices",function()
    local h=boot();fov_view(h);h.view.caps.fov_contexts.scope=false;h.cfg.custom_fov=true
    h.cfg.fov_sheathed_mode=2;h.cfg.fov_sheathed=87;h.click["HD Shadows"]=true;h.draw()
    assert(not h.controls["Bowgun snipe mode field of view mode"] and h.cfg.custom_fov and h.cfg.fov_sheathed==87)
    h.click["SD Shadows"]=true;h.draw();assert(h.cfg.custom_fov and h.cfg.fov_sheathed_mode==2)
end)
test("global camera controls and distance modes retain independent settings",function()
    local h=boot();fov_view(h);h.cfg.custom_fov=true;h.cfg.custom_camera_distance=true
    h.values["Global field of view"]=true;h.values["Global field of view value"]=90
    h.values["Global camera distance"]=true;h.values["Global camera distance value"]=1.5
    h.values["Palamute riding camera distance mode"]=3;h.values["Palamute riding camera distance"]=1.25;h.draw()
    assert(h.cfg.camera_distance_dog_ride_mode==2 and h.cfg.camera_distance_dog_ride==1.25)
    assert(h.controls["Palamute riding camera distance"].format=="%.2fx")
    assert(h.ranges["Palamute riding camera distance"][1]==.25 and h.ranges["Palamute riding camera distance"][2]==3)
    assert(h.cfg.fov_dog_ride_mode==0)
    assert(h.cfg.fov_global_enabled and h.cfg.fov_global==90)
    assert(h.cfg.camera_distance_global_enabled and h.cfg.camera_distance_global==1.5)
end)
test("Vanilla camera mode hides its slider and Global retains saved custom numbers",function()
    local h=boot();fov_view(h);h.cfg.custom_fov=true;h.cfg.fov_sheathed_mode=2;h.cfg.fov_sheathed=85
    h.values["Weapon sheathed field of view mode"]=2;h.draw()
    assert(h.cfg.fov_sheathed_mode==1 and h.cfg.fov_sheathed==85 and not h.controls["Weapon sheathed field of view"])
end)

test("camera mode rows keep inherited values beside selectors at each font scale",function()
    for _,scale in ipairs({1,1.5,2}) do
        local h=boot({full_api=true,no_hover=true,font_scale=scale});fov_view(h)
        h.cfg.custom_fov=true;h.cfg.fov_global_enabled=true;h.cfg.fov_global=90
        h.cfg.custom_camera_distance=true;h.cfg.camera_distance_global_enabled=true;h.cfg.camera_distance_global=1.5
        local beside={};local same=false
        local original_line,original_text=imgui.same_line,imgui.text
        imgui.same_line=function() same=true;original_line() end
        imgui.text=function(value)
            if value=="90.0 deg · Global" or value=="1.50x · Global" then beside[value]=same end
            original_text(value);same=false
        end
        h.draw()
        assert(beside["90.0 deg · Global"] and beside["1.50x · Global"],scale)
        assert(h.controls["Weapon sheathed field of view mode"].width==h.controls["Palamute riding field of view mode"].width)
        assert(h.labels["Weapon sheathed"])
        for _,item in ipairs(h.trace) do
            if item.kind=="text" and not item.tooltip then assert(item.label~="Weapon sheathed field of view mode") end
        end
    end
end)
test("wide camera rows use default labels for Global and pink for overrides, like environment rules",function()
    local h=boot({full_api=true,no_hover=true});fov_view(h);h.cfg.custom_fov=true;h.cfg.fov_sheathed_mode=2;h.cfg.fov_aiming_mode=1;h.draw()
    assert(h.labels["Weapon drawn"] and h.colors["Weapon drawn"]==nil)
    assert(h.colors["Weapon sheathed"]==PETAL and h.colors["Aiming"]==PETAL)
end)
test("custom camera sliders align under their mode column; FOV shows Vanilla and distance shows Game value",function()
    local h=boot({full_api=true,no_hover=true});fov_view(h);h.cfg.custom_fov=true;h.cfg.custom_camera_distance=true
    h.cfg.fov_sheathed_mode=2;h.cfg.fov_drawn_mode=1;h.cfg.camera_distance_sheathed_mode=2
    h.draw()
    for _,id in ipairs({"Weapon sheathed field of view","Weapon sheathed camera distance"}) do
        assert(h.controls[id].cursor_x==h.controls[id.." mode"].cursor_x)
    end
    assert(h.labels["Vanilla"] and h.labels["Game value"] and not h.controls["Weapon drawn field of view"])
    assert(colored(h,PETAL):find("Weapon sheathed",1,true))
end)
test("camera rows adapt to narrow windows or missing cursor APIs without changing settings",function()
    for _,options in ipairs({{full_api=true,width=420,font_scale=2},{width=420}}) do
        local h=boot(options);fov_view(h);h.cfg.custom_fov=true;h.cfg.custom_camera_distance=true
        h.cfg.fov_global_enabled=true;h.cfg.fov_sheathed_mode=2;h.cfg.fov_sheathed=85
        h.cfg.camera_distance_drawn_mode=1;h.draw()
        assert(h.controls["Weapon sheathed field of view"].cursor_x>h.controls["Weapon sheathed field of view mode"].cursor_x)
        assert(h.cfg.fov_sheathed==85 and h.cfg.camera_distance_drawn_mode==1)
    end
end)

test("proximity controls share their group, save independently and count available categories",function()
    for _,options in ipairs({{}, {full_api=true,width=420,font_scale=2}, {old_api=true}}) do
        local h=boot(options)
        h.view.caps.proximity_hunter=true;h.view.caps.proximity_buddy=true;h.view.caps.proximity_npc=true;h.view.caps.proximity_hunter_self=true
        for _,control in ipairs(settings.proximity_controls) do h.values[control.label]=true end
        h.draw();h.draw()
        for _,control in ipairs(settings.proximity_controls) do
            local item=assert(h.controls[control.label]);assert(item.header=="glow" and item.group=="PROXIMITY FADE")
            assert(h.cfg[control.key] and not item.disabled)
        end
        assert(h.titles.glow=="Visibility & Glow  (4 on)")
        h.cfg.enabled=false;h.draw()
        for _,control in ipairs(settings.proximity_controls) do assert(h.controls[control.label].disabled) end
    end
end)

test("missing proximity bindings retain saved choices and show family errors",function()
    local h=boot();h.view.caps.proximity_hunter=true;h.view.caps.proximity_hunter_self=true
    h.view.proximity_fade={buddy_error="Companion binding failed",npc_error="NPC binding failed"}
    for _,control in ipairs(settings.proximity_controls) do h.cfg[control.key]=true end
    local scopes={};local push_id=imgui.push_id
    imgui.push_id=function(id)
        if type(id)=="string" and id:find("fade error",1,true) then
            assert(not scopes[id],"fade error details must have independent ImGui IDs");scopes[id]=true
        end
        push_id(id)
    end
    h.draw();imgui.push_id=push_id
    assert(scopes["Buddy fade error"] and scopes["Village NPC fade error"])
    assert(h.titles.glow=="Visibility & Glow  (2 on)")
    for _,control in ipairs(settings.proximity_controls) do
        assert(h.cfg[control.key])
        assert((h.controls[control.label]~=nil)==(control.key=="disable_hunter_fade"))
    end
    assert(h.labels["Buddy fade controls are unavailable."]
        and h.labels["Village NPC fade controls are unavailable."])
    assert(h.labels["Companion binding failed"] and h.labels["NPC binding failed"]
        and red_labels(h):find("Buddy fade error",1,true))
end)

test("transition accepts thirty seconds and starts at fifteen without changing saved values",function()
    local h=boot();assert(h.cfg.environment_transition==15);environment_view(h)
    h.values["Environment transition"]=30;h.draw()
    assert(h.ranges["Environment transition"][1]==0 and h.ranges["Environment transition"][2]==30)
    assert(h.cfg.environment_transition==30)
    local h=boot();h.cfg.environment_transition=2;h.draw();assert(h.cfg.environment_transition==2)
end)

test("Hunter self-only checkbox is nested, retained, disabled with the mod and not counted separately",function()
    local h=boot();h.view.caps.proximity_hunter=true;h.view.caps.proximity_hunter_self=true
    h.draw();assert(not h.controls["Apply only to your hunter"])
    h.values["Disable hunter fade"]=true;h.draw()
    local child=assert(h.controls["Apply only to your hunter"]);assert(child.cursor_x>h.controls["Disable hunter fade"].cursor_x)
    h.values["Apply only to your hunter"]=true;h.draw();assert(h.cfg.hunter_fade_self_only)
    h.draw();assert(h.titles.glow=="Visibility & Glow  (2 on)")
    h.cfg.enabled=false;h.draw();assert(h.controls["Apply only to your hunter"].disabled)
    h.cfg.enabled=true;h.values["Disable hunter fade"]=false;h.draw()
    h.controls={};h.draw();assert(not h.controls["Apply only to your hunter"] and h.cfg.hunter_fade_self_only)
    h.values["Disable hunter fade"]=true;h.draw();assert(h.cfg.hunter_fade_self_only)
end)

test("missing self-filter support cannot silently broaden an enabled hunter restriction",function()
    local h=boot();h.view.caps.proximity_hunter=true;h.view.caps.proximity_hunter_self=false
    h.cfg.disable_hunter_fade=true;h.cfg.hunter_fade_self_only=true;h.draw()
    assert(not h.controls["Apply only to your hunter"].disabled and h.cfg.hunter_fade_self_only)
    assert(red_labels(h):find("Filtering to your hunter is unavailable.",1,true))
    h.values["Apply only to your hunter"]=false;h.draw();h.draw()
    assert(not h.cfg.hunter_fade_self_only and h.controls["Apply only to your hunter"].disabled)
end)


test("menu measurements and layouts are reused across unchanged draws",function()
    local h=boot({full_api=true,no_hover=true});environment_view(h)
    local original=imgui.calc_text_size
    local calls={}
    imgui.calc_text_size=function(value)
        local key=(h.face or "body")..":"..value
        calls[key]=(calls[key] or 0)+1
        return original(value)
    end
    h.draw()
    assert(calls["body:A"]==1,"row heights share the same measurement")
    assert(calls["body:Use game fog"]==1,"the combo and row caption share their width")
    local before=calls["body:A"]
    h.draw()
    assert(calls["body:A"]==before,"unchanged draws reuse their current font metrics")
end)

test("menu measurement cache follows live font scale and window changes",function()
    local options={full_api=true,width=1400,no_hover=true,font_scale=1}
    local h=boot(options);environment_view(h)
    local original=imgui.calc_text_size
    local measured={}
    imgui.calc_text_size=function(value)
        local size=original(value);measured[value]=size.x;return size
    end
    h.draw()
    local width=h.controls["Rule / Exposure mode"].width
    local fog=measured["Use game fog"]
    options.font_scale=2
    h.draw()
    assert(measured["Use game fog"]==2*fog,"font metrics must be refreshed between draws")
    assert(h.controls["Rule / Exposure mode"].width>width,"the editor follows the new font size")
    local scaled_width=h.controls["Rule / Exposure mode"].width
    options.width=220
    h.draw()
    assert(h.controls["Rule / Exposure mode"].width<scaled_width,"narrow layout must use the current window width")
end)

test("title font metrics never populate the body measurement cache",function()
    local h=boot({full_api=true,font_api=true,no_hover=true})
    local original=imgui.calc_text_size
    local calls={title=0,body=0}
    imgui.calc_text_size=function(value)
        local size=original(value)
        if value=="RISE" then
            local face=h.face=="title" and "title" or "body"
            calls[face]=calls[face]+1
            if face=="title" then return {x=size.x*2,y=size.y*2} end
        end
        return size
    end
    h.view.notice="RISE"
    h.draw()
    assert(calls.title>0 and calls.body==1,"the same word needs separate title and body metrics")
end)

test("closed mod menu does no text measurement work",function()
    local h=boot({closed=true})
    imgui.calc_text_size=function() error("closed menu measured text") end
    h.draw()
end)

test("warm folded and expanded menus reuse native measurements and theme vectors",function()
    for _,folded in ipairs({true,false}) do
        local h=boot({full_api=true,font_api=true,no_hover=true,collapse=folded})
        h.draw()
        local measured,vectors=0,0
        local calc,new=imgui.calc_text_size,Vector4f.new
        imgui.calc_text_size=function(...) measured=measured+1;return calc(...) end
        Vector4f.new=function(...) vectors=vectors+1;return new(...) end
        for _=1,20 do h.draw() end
        assert(measured==40,"only the body and title scale probes need native measurements")
        assert(vectors==0,"the theme must reuse its immutable native colors")
    end
end)

test("cached controls follow edits and a replacement configuration table",function()
    local h=boot({no_hover=true})
    h.values["Custom contrast"]=true;h.draw()
    h.values.Contrast=1.25;h.draw();assert(h.cfg.custom_contrast and h.cfg.contrast==1.25)
    h.cfg=settings.defaults()
    h.values["Custom contrast"]=true;h.draw()
    h.values.Contrast=1.75;h.draw();assert(h.cfg.custom_contrast and h.cfg.contrast==1.75)
end)

test("unavailable environment and camera controls do not skip later categories or leak styles",function()
    local h=boot({full_api=true,no_hover=true})
    h.view.environment={available=false,reason="Unavailable"}
    h.view.caps.fov=false;h.view.caps.camera_distance=false
    h.draw()
    assert(h.headers[#h.headers]=="advanced" and h.controls["Disable tonemapping"])
end)

test("old text layouts are evicted and UTF-8 percent labels remain valid when rebuilt",function()
    local h=boot({no_hover=true,collapse=true,width=1800})
    local value="Progress 100% "..utf8.char(0xB7).." saved"
    h.view.notice=value;h.draw();assert(h.labels[value])
    for i=1,1100 do
        h.view.notice="Notice "..i
        h.trace={};h.draw()
    end
    local measured=0
    local original=imgui.calc_text_size
    imgui.calc_text_size=function(text) if text==value then measured=measured+1 end;return original(text) end
    h.view.notice=value;h.draw()
    assert(measured>0,"a bounded cache must eventually discard old layouts")
    assert(h.labels[value] and h.colors[value]==PETAL)
end)


test("pending proximity activation keeps controls available without persistent status notes",function()
    local h=boot({no_hover=true})
    h.view.caps.proximity_buddy=true;h.view.caps.proximity_npc=true
    h.cfg.disable_buddy_fade=true;h.cfg.disable_npc_fade=true
    h.view.proximity_fade={installation={buddy={state="queued"},npc={state="waiting"}}}
    h.draw()
    assert(not h.labels["Enabling buddy fade removal..."] and not h.labels["Waiting for an NPC update."])
    assert(not h.controls["Disable buddy fade"].disabled and not h.controls["Disable NPC fade"].disabled)
    h.labels={};h.view.proximity_fade.installation.buddy.state="active";h.view.proximity_fade.installation.npc.state="active";h.draw()
    assert(not h.labels["Enabling buddy fade removal..."] and not h.labels["Waiting for an NPC update."])
end)

test("idle village glow states do not add waiting notes",function()
    local h=boot({no_hover=true})
    h.cfg.custom_buff_glow=true;h.cfg.custom_gather_glow=true;h.cfg.gather_glow_intensity=0
    h.view.caps.buff_glow=true;h.view.caps.gather_glow=true
    h.view.buff_glow={installation={state="queued"}};h.view.gather_glow={installation={state="waiting"}}
    h.draw();assert(not h.labels["Enabling status buff glow controls..."] and not h.labels["Waiting for a gathering material update."])
    h.cfg.enabled=false;h.labels={};h.draw()
    assert(not h.labels["Enabling status buff glow controls..."] and not h.labels["Waiting for a gathering material update."])
end)

test("first checkbox activation does not expose internal installation state",function()
    local h=boot({no_hover=true});h.view.caps.proximity_buddy=true
    h.view.proximity_fade={installation={buddy={state="idle"}}}
    h.values["Disable buddy fade"]=true;h.draw();assert(h.cfg.disable_buddy_fade)
    assert(not h.labels["Enabling buddy fade removal..."])
    h.labels={};h.view.proximity_fade.installation.buddy.state="queued";h.draw()
    assert(not h.labels["Enabling buddy fade removal..."] and not h.controls["Disable buddy fade"].disabled)
end)

test("prebaked removal is independent of tweaks and saved through custom slots",function()
    local h=boot();h.view.shadows={dynamic_shadows=true};h.view.caps.prebaked=true
    h.values["Disable prebaked scenery shadows"]=true;h.draw()
    assert(h.cfg.disable_prebaked_shadows and not h.cfg.shadow_tweaks and not h.controls["Disable prebaked scenery shadows"].disabled)
    h.values.Name="Prebaked off";h.click["Save custom preset"]=true;h.draw()
    assert(h.view.slots[1].settings.disable_prebaked_shadows)
    h.cfg.disable_prebaked_shadows=false;h.click.Load=true;h.draw();assert(h.cfg.disable_prebaked_shadows)
end)
test("prebaked suspension warning is red when expanded or folded",function()
    for _,folded in ipairs({false,true})do
        for _,dynamic in ipairs({false,"unknown"})do
            local h=boot({defaults=folded});h.view.shadows={};h.view.caps.prebaked=true
            if dynamic~="unknown"then h.view.shadows.dynamic_shadows=dynamic end
            h.cfg.disable_prebaked_shadows=true;h.draw()
            local red=red_labels(h)
            assert(red:find("Enable Dynamic Shadows",1,true)and red:find("Prebaked shadow removal is suspended",1,true))
        end
    end
end)
test("prebaked errors are visible independently of tweak errors",function()
    local h=boot();h.view.shadows={dynamic_shadows=true};h.view.caps.prebaked=true
    h.view.prebaked={error="Restore rejected"};h.draw()
    assert(red_labels(h):find("Prebaked shadow removal error",1,true))
end)



test("Shadows counts standalone prebaked removal when numeric controls are off",function()
 local h=boot();h.view.caps.prebaked=true;h.view.shadows={dynamic_shadows=true}
 h.cfg.disable_prebaked_shadows=true;h.cfg.shadow_tweaks=false;h.cfg.custom_shadow_variance=false;h.cfg.custom_shadow_resolution=false
 h.draw();assert(h.titles.shadows=="Shadows  (1 on)")
end)



test("a wide Camera row preserves both cursor coordinates for its label mode and slider",function()
    local h=boot({full_api=true,no_hover=true});fov_view(h)
    h.view.caps.fov_contexts={sheathed=true};h.cfg.custom_fov=true;h.cfg.fov_sheathed_mode=2
    local positions={};local original=imgui.set_cursor_pos
    imgui.get_cursor_pos=function()return {x=123,y=37}end
    imgui.set_cursor_pos=function(pos)positions[#positions+1]={x=pos.x,y=pos.y};original(pos)end
    h.draw()
    local expected={{123,42},{248,37},{248,37}}
    assert(#positions==#expected)
    for i,value in ipairs(expected)do assert(positions[i].x==value[1]and positions[i].y==value[2],"Camera cursor "..i)end
end)

test("environment editor mode choices stay Inherit Off Custom in that order",function()
    local h=boot({full_api=true,no_hover=true});environment_view(h)
    local choices;local original=imgui.combo
    imgui.combo=function(label,value,items)
        if label=="##Custom exposure (EV)"then choices=items end
        return original(label,value,items)
    end
    h.click["Edit rule for here"]=true;h.draw()
    assert(choices and #choices==3 and choices[1]=="Inherit"and choices[2]=="Off"and choices[3]=="Custom")
end)


test("shadow preset tooltip numbers match the preset values they apply",function()
    local h=boot();native_view(h);h.draw()
    for _,name in ipairs({"SD Shadows","HD Shadows"})do
        local preset=settings.shadow_preset(settings.defaults(),name)
        local variance=string.format("%.6g",preset.shadow_variance).." shadow variance"
        local lines={}
        for _,item in ipairs(h.trace)do
            if item.tooltip and item.tooltip_source==name then lines[#lines+1]=item.label end
        end
        local tooltip=table.concat(lines," ")
        assert(tooltip:find(variance,1,true),name.." tooltip does not match shadow_preset")
        assert(tooltip:lower():find("disables prebaked scenery shadows",1,true))
        if preset.custom_shadow_resolution then
            assert(tooltip:find(tostring(preset.shadow_resolution).." shadow resolution",1,true))
        end
    end
end)

test("scenery fade tooltip describes camera and monster proximity",function()
    local h=boot();h.view.caps.scenery=true;h.draw();local lines={}
    for _,item in ipairs(h.trace)do
        if item.tooltip and item.tooltip_source=="Disable scenery fade" and item.label~="Disable scenery fade"then lines[#lines+1]=item.label end
    end
    assert(table.concat(lines," ")=="Keep scenery fully visible when the camera or a monster gets close to it.")
end)

test("situational fade is nested and edits its own saved setting",function()
    local h=boot();h.view.caps.scenery=true;h.view.caps.scenery_extra=true
    h.values["Include situational fades"]=false;h.draw()
    local parent,child=h.controls["Disable scenery fade"],h.controls["Include situational fades"]
    assert(parent and child and child.cursor_x>parent.cursor_x and not child.disabled)
    assert(h.cfg.disable_scenery_fade and not h.cfg.scenery_fade_extra)
    local lines={}
    for _,item in ipairs(h.trace)do
        if item.tooltip and item.tooltip_source=="Include situational fades"and item.label~="Include situational fades"then lines[#lines+1]=item.label end
    end
    assert(table.concat(lines," ")=="Also keep scenery visible during fights. In combat, the game fades large scenery near the camera, such as the Jungle's giant trees. Turn this off to let it fade so it doesn't block your view.")
end)
test("situational fade is hidden without its route or its parent and disabled by the master",function()
    for _,which in ipairs({"route","parent","master"})do
        local h=boot();h.view.caps.scenery=true;h.view.caps.scenery_extra=which~="route"
        if which=="parent"then h.cfg.disable_scenery_fade=false end
        if which=="master"then h.cfg.enabled=false end
        h.draw();local child=h.controls["Include situational fades"]
        if which=="master"then assert(child and child.disabled)else assert(not child)end
        assert(h.controls["Disable scenery fade"])
    end
end)

test("fill light has its own heading, slider range and section count",function()
    local h=boot();h.view.character_fill={};h.view.caps.character_fill=true
    h.cfg.disable_scenery_fade=false;h.draw()
    assert(h.controls["Custom character fill light"].group=="FILL LIGHT")
    assert(not h.controls["Fill light intensity"] and h.titles.glow=="Visibility & Glow")
    h.values["Custom character fill light"]=true
    h.values["Fill light intensity"]=0.5;h.draw();h.draw()
    assert(h.cfg.custom_character_fill and h.cfg.character_fill_intensity==0.5)
    assert(h.ranges["Fill light intensity"][1]==0 and h.ranges["Fill light intensity"][2]==2)
    assert(h.titles.glow=="Visibility & Glow  (1 on)")
end)
test("unavailable fill light shows the note and installation error without a toggle",function()
    local h=boot();h.view.character_fill={error="Install failed"};h.draw()
    assert(h.labels["Character fill light is unavailable."])
    assert(red_labels(h):find("Character fill light error",1,true))
    assert(not h.controls["Custom character fill light"])
end)


print(count.." menu tests passed")
