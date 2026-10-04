-- LUT replacement: let Rise convert managed scene holders to native texture handles.
return function(cfg,status,fail,catalog)
    local settings=require("RiseRehydrated/settings")
    local PATH=settings.lut_replacements[1].path
    local SCENE="snow.SnowPostEffectParam.SnowLDRPostProcess"
    local ELEMENT="via.render.ColorCubeElement"
    local LIST="System.Collections.Generic.List`1<via.render.ColorCubeElement>"
    local api={available=false}
    local info={candidate=PATH,message="Off",resource_created=false,hook_available=false,fallbacks={},
        route="Managed scene parameters",writes=0,applications=0,slots=0,readback={},detected={},catalog={}}
    status.lut=info
    local prepared_stamp
    local resources={}
    local resolved,unavailable={},{}
    local open_file=io and io.open
    local records,pending,busy={},{},{}
    local frame,stopped,faulted,replaying=0,false,false,false
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function address(object) return object and tostring(object:get_address()) or "nil" end
    local function problem(key,err)
        info.error=key..": "..tostring(err)
        fail(key,err)
    end
    local scene_type=td(SCENE)
    local scene_apply=method(scene_type,"applyParameters()") or method(scene_type,"applyParameters")
    local component_get=method(td("snow.SnowPostEffectParam.PostEffectBase`1<via.render.LDRPostProcess>"),"getComponent")
    local color_get=method(td("via.render.LDRPostProcess"),"get_ColorCorrect")
    local cube_get,source_fields={},{}
    for i=0,2 do
        cube_get[i]=method(td("via.render.LDRColorCorrect"),"get_ColorCube"..i)
        source_fields[i]=scene_type and scene_type:get_field("_ColorCube"..i)
    end
    local source_list=scene_type and scene_type:get_field("_ColorCubeElement")
    local source_defs={_ColorCubeElement=source_list}
    for i=0,2 do source_defs["_ColorCube"..i]=source_fields[i] end
    local list_type=td(LIST)
    local list_count=method(list_type,"get_Count")
    local list_get=method(list_type,"get_Item(System.Int32)")
    local list_add=method(list_type,"Add(via.render.ColorCubeElement)")
    local element_count=method(td("via.render.LDRColorCorrect"),"getColorCubeElementCount")
    local element_get=method(td("via.render.LDRColorCorrect"),"getColorCubeElement")
    local handle_get=method(td(ELEMENT),"get_ColorCubeHandle")
    local handle_set=method(td(ELEMENT),"set_ColorCubeHandle")
    local holder_type=td("via.ResourceHolder")
    local texture_holder_type=td("via.render.TextureResourceHolder")
    local resource_path=method(holder_type,"get_ResourcePath")
    api.paths=resource_path~=nil
    -- Resource::create_holder stores one Resource* after the managed header.
    -- Check both Rise TDB sizes, derive the offset, and read only that member.
    -- Avoid ResourceHolder.op_Equality; compare the validated underlying resources.
    local layout_ok=holder_type and texture_holder_type
        and holder_type:get_size()==24 and texture_holder_type:get_size()==24
    local resource_offset=layout_ok and holder_type:get_size()-8
    api.available=layout_ok and scene_apply~=nil and component_get~=nil and color_get~=nil
        and source_list~=nil and list_count~=nil and list_get~=nil and list_add~=nil
        and element_count~=nil and element_get~=nil and handle_get~=nil and handle_set~=nil
        and sdk.create_resource~=nil and sdk.create_instance~=nil
        and thread~=nil and thread.get_hook_storage~=nil
    for i=0,2 do api.available=api.available and cube_get[i]~=nil and source_fields[i]~=nil end
    info.comparison="Validated ResourceHolder Resource* (read only)"
    local function resource_id(object)
        if not object then return 0 end
        if not layout_ok or not object:get_type_definition():is_a(holder_type) then
            error("Invalid resource holder type or layout")
        end
        local value=object:read_qword(resource_offset)
        if type(value)~="number" or value<0 or value%1~=0 then error("Invalid resource pointer") end
        return value
    end
    local function same_resource(a,b)
        local a_id,b_id=resource_id(a),resource_id(b)
        return a_id~=0 and a_id==b_id
    end
    local function path(object)
        if not object then return "nil" end
        if not resource_path then return "Unknown" end
        local ok,value=pcall(function() return resource_path:call(object) end)
        return ok and type(value)=="string" and value or "Unknown"
    end
    local function global_replacement()
        return settings.lut_replacements[(cfg.lut_color_boost or 0)+1] or settings.lut_replacements[1]
    end
    local function replacement_for(key,original)
        if cfg.lut_path_rules then
            local name=settings.lut_path(path(original))
            if not name then return nil end -- Never guess an advanced texture rule.
            local rule=(cfg.lut_rules or {})[name]
            if rule=="vanilla" then return nil end
            if rule then return settings.lut_replacement(rule) end
        end
        if cfg.lut_all_slots~=false or not cfg.lut_slots or cfg.lut_slots[key]~=false then return global_replacement() end
    end
    local function selection_stamp()
        local prefix=cfg.lut_all_slots~=false and "all" or "manual"
        local skipped={}
        if cfg.lut_all_slots==false then
            for key,value in pairs(cfg.lut_slots or {}) do if value==false then skipped[#skipped+1]=key end end
        end
        if cfg.lut_path_rules then
            prefix=prefix..":paths"
            for name,value in pairs(cfg.lut_rules or {}) do skipped[#skipped+1]=name.."="..value end
        end
        table.sort(skipped)
        return prefix..":"..table.concat(skipped,",")..":boost="..tostring(cfg.lut_color_boost or 0)
    end
    local function count(get,object)
        local value=object and get:call(object) or 0
        if type(value)~="number" or value<0 or value>512 or value%1~=0 then error("Invalid LUT list count") end
        return math.tointeger(value)
    end
    local function inventory(source)
        local found={}
        for i=0,2 do
            local original=source_fields[i]:get_data(source)
            if original and resource_id(original)~=0 then
                found[#found+1]={key="cube"..i,label="ColorCube "..i,path=path(original)}
            end
        end
        local list=source_list:get_data(source)
        for i=0,count(list_count,list)-1 do
            local element=list_get:call(list,i)
            local original=element and handle_get:call(element)
            if original and resource_id(original)~=0 then
                found[#found+1]={key="element"..i,label="Additional LUT "..i,path=path(original)}
            end
        end
        info.detected=found
        if catalog then
            for _,entry in ipairs(found) do catalog.observe(entry.key,entry.path) end
            info.catalog=catalog.entries()
        end
    end
    local function release_owned(owner)
        for i=#owner.owned,1,-1 do owner.owned[i]:release();owner.owned[i]=nil end
    end
    local function create(owner,name)
        local value=sdk.create_instance(name)
        if not value then error("Could not create "..name) end
        value:add_ref();owner.owned[#owner.owned+1]=value
        return value
    end
    local function restore_source(context)
        local complete=true
        for i=#context.saved,1,-1 do
            local entry=context.saved[i]
            local ok,err=pcall(function()
                local current=source_defs[entry.name]:get_data(context.source)
                if current==entry.assigned or (entry.restore_empty and current==nil) then
                    context.source:set_field(entry.name,entry.before)
                    if source_defs[entry.name]:get_data(context.source)~=entry.before then error("Source restoration readback mismatch") end
                end
            end)
            if ok then table.remove(context.saved,i)
            else complete=false;problem("Restore LUT source",err) end
        end
        if complete then pending[context]=nil end
        return complete
    end
    local function target(source)
        local component=component_get:call(source)
        return component and color_get:call(component)
    end
    local function source_handle(source,entry)
        if entry.kind=="cube" then return source_fields[entry.index]:get_data(source) end
        local list=source_list:get_data(source)
        if entry.index>=count(list_count,list) then return nil end
        local element=list_get:call(list,entry.index)
        return element and handle_get:call(element)
    end
    local function native_handle(color,entry)
        if entry.kind=="cube" then return cube_get[entry.index]:call(color) end
        if entry.index>=count(element_count,color) then return nil end
        local element=element_get:call(color,entry.index)
        return element and handle_get:call(element)
    end
    local function restore_record(record)
        if busy[record.source] then return false end
        for context in pairs(pending) do if context.source==record.source then return false end end
        local ok,err=pcall(function()
            if target(record.source)~=record.color then error("Scene no longer owns the recorded corrector") end
            -- Reapply the current vanilla scene inputs, even when a failed native
            -- conversion cleared a slot to nil. Our hook must not intercept replay.
            replaying=true
            local applied,apply_error=pcall(function() scene_apply:call(record.source) end)
            replaying=false
            if not applied then error(apply_error) end
            local readback={}
            info.restoration=readback
            for _,entry in ipairs(record.targets) do
                local expected=source_handle(record.source,entry)
                local actual=native_handle(record.color,entry)
                local expected_id,actual_id=resource_id(expected),resource_id(actual)
                local matched=expected_id==actual_id
                readback[entry.key]={expected_path=path(expected),actual_path=path(actual),
                    expected_resource=tostring(expected_id),actual_resource=tostring(actual_id),matched=matched}
                if not matched then error(entry.key.." restoration rejected the original resource") end
            end
        end)
        if not ok then problem("Restore LUT",err);return false end
        release_owned(record)
        return true
    end
    local function restore_all()
        for context in pairs(pending) do
            if not busy[context.source] and restore_source(context) then release_owned(context) end
        end
        for color,record in pairs(records) do
            if restore_record(record) then records[color]=nil end
        end
        return next(records)==nil and next(pending)==nil and next(busy)==nil
    end
    local function release_resources()
        if stopped and next(records)==nil and next(pending)==nil and next(busy)==nil then
            for name,pair in pairs(resources) do
                pair.holder:release();pair.resource:release();resources[name]=nil
            end
            prepared_stamp=nil;resolved={};unavailable={};info.fallbacks={}
        end
    end
    local function active()
        return api.available and not stopped and not faulted and cfg.enabled and cfg.neutral_luts
            and not cfg.disable_tonemapping
    end
    local function prepare_resource(wanted)
        local cached=resources[wanted]
        if cached then return cached end
        local new_resource,new_holder,pinned_resource,pinned_holder
        local ok,err=pcall(function()
            new_resource=sdk.create_resource("via.render.TextureResource",wanted)
            if not new_resource then error("Could not create the candidate texture resource") end
            new_resource:add_ref();pinned_resource=true
            new_holder=new_resource:create_holder("via.render.TextureResourceHolder")
            if not new_holder then error("Could not create the candidate texture holder") end
            new_holder:add_ref();pinned_holder=true
            if resource_id(new_holder)==0 or resource_id(new_holder)~=new_resource:get_address() then
                error("Candidate holder does not contain the created resource")
            end
        end)
        if not ok then
            if pinned_holder then pcall(function() new_holder:release() end) end
            if pinned_resource then pcall(function() new_resource:release() end) end
            return nil,err
        end
        cached={resource=new_resource,holder=new_holder}
        resources[wanted]=cached
        return cached
    end
    local function boost_file_available(wanted)
        -- REFramework's documented $natives token is relative to the game.
        -- Check just the supplied file's header, once per requested grade, outside
        -- the scene hook. A Resource* alone does not prove its file was loaded.
        if not open_file then return false end
        local ok,file=pcall(open_file,"$natives/STM/"..wanted..".28","rb")
        if not ok or not file then return false end
        local read,magic=pcall(function() return file:read(4) end)
        local closed=pcall(function() file:close() end)
        return read and closed and magic=="TEX\0"
    end
    local function prepare_replacement(replacement)
        if resolved[replacement.id] then return true end
        local pair,err
        if replacement.path==PATH or boost_file_available(replacement.path) then
            pair,err=prepare_resource(replacement.path)
        else err="Supplied texture file is missing or unreadable." end
        if pair then resolved[replacement.id]=replacement;return true end
        if replacement.path==PATH then
            faulted=true;problem("Load candidate LUT "..replacement.path,err)
            info.message="Candidate resource could not be validated. Toggle off/on to retry."
            return false
        end
        -- Keep requested settings intact. Resolve only this unavailable Color boost
        -- to the game's Neutral resource; do not alias entries in the owning cache.
        if not prepare_replacement(settings.lut_replacements[1]) then return false end
        resolved[replacement.id]=settings.lut_replacements[1]
        unavailable[replacement.id]=tostring(err)
        return true
    end
    local function prepare(stamp)
        if prepared_stamp==stamp then return true end
        local global=global_replacement()
        local wanted={[global.id]=true}
        if cfg.lut_path_rules then
            for _,rule in pairs(cfg.lut_rules or {}) do
                local replacement=settings.lut_replacement(rule)
                if replacement then wanted[replacement.id]=true end
            end
        end
        -- Load the bounded set of requested candidates outside the scene hook.
        -- Keep every resource until reset and verified restoration of all users.
        info.fallbacks={}
        for _,replacement in ipairs(settings.lut_replacements) do
            if wanted[replacement.id] then
                if not prepare_replacement(replacement) then return false end
                if unavailable[replacement.id] then info.fallbacks[replacement.id]=unavailable[replacement.id] end
            end
        end
        local effective=resolved[global.id]
        local pair=resources[effective.path]
        info.candidate=effective.path;info.resource_created=true
        info.candidate_holder=address(pair.holder);info.candidate_resource=address(pair.resource)
        info.candidate_holder_resource=tostring(resource_id(pair.holder));info.candidate_resource_path=path(pair.holder)
        prepared_stamp=stamp
        info.message="Waiting for populated scene LUT parameters."
        return true
    end
    local function assignment(key,original)
        local replacement=replacement_for(key,original)
        if not replacement then return nil end
        local effective=resolved[replacement.id]
        local pair=effective and resources[effective.path]
        if not pair then error("Unprepared LUT resource: "..replacement.path) end
        return pair.holder,effective.id,replacement.id
    end
    local function plan(context)
        for i=0,2 do
            local original=source_fields[i]:get_data(context.source)
            if original and resource_id(original)~=0 then
                local key="cube"..i
                local assigned,replacement,requested=assignment(key,original)
                context.targets[#context.targets+1]={kind="cube",index=i,key=key,before=original,assigned=assigned,replacement=replacement,requested=requested}
                if assigned then context.changes[#context.changes+1]={name="_ColorCube"..i,before=original,assigned=assigned} end
            end
        end
        local original_list=source_list:get_data(context.source)
        local size=count(list_count,original_list)
        if size==0 then return end
        local items,has_selected={},false
        for i=0,size-1 do
            local original=list_get:call(original_list,i)
            local original_handle=original and handle_get:call(original)
            local value=original
            if original_handle and resource_id(original_handle)~=0 then
                local key="element"..i
                local assigned,replacement,requested=assignment(key,original_handle)
                if assigned then
                    has_selected=true;value=create(context,ELEMENT)
                    handle_set:call(value,assigned)
                    local actual=handle_get:call(value)
                    info.element_initialization={expected_path=settings.lut_replacement(replacement).path,actual=address(actual),actual_path=path(actual),
                        actual_resource=tostring(resource_id(actual)),matched=same_resource(actual,assigned)}
                    if not info.element_initialization.matched then error("Isolated LUT element rejected the candidate resource") end
                end
                context.targets[#context.targets+1]={kind="element",index=i,key=key,before=original_handle,assigned=assigned,replacement=replacement,requested=requested}
            end
            items[i]=value
        end
        if not has_selected then return end
        local replacement=create(context,LIST)
        for i=0,size-1 do list_add:call(replacement,items[i]) end
        if count(list_count,replacement)~=size then error("Replacement LUT list has the wrong count") end
        context.changes[#context.changes+1]={name="_ColorCubeElement",before=original_list,assigned=replacement}
    end
    local function verify(context)
        local snapshot={}
        info.readback=snapshot;info.target=address(context.color)
        local replaced_count=0
        for _,entry in ipairs(context.targets) do
            local actual=native_handle(context.color,entry)
            local expected=entry.assigned or entry.before
            local actual_id,expected_id=resource_id(actual),resource_id(expected)
            local original_path=path(entry.before)
            if entry.assigned then replaced_count=replaced_count+1 end
            local slot={original=address(entry.before),original_path=original_path,
                expected_path=entry.assigned and settings.lut_replacement(entry.replacement).path or original_path,
                expected_resource=tostring(expected_id),replacement=entry.replacement or "vanilla",
                requested_replacement=entry.requested or "vanilla",
                actual=address(actual),actual_path=path(actual),actual_resource=tostring(actual_id),
                selected=entry.assigned~=nil,same_holder=entry.assigned~=nil and actual==entry.assigned,
                matched=expected_id~=0 and actual_id==expected_id}
            snapshot[entry.key]=slot
            if not slot.matched then error(entry.key.." did not retain its requested LUT through the game parameter route") end
        end
        info.slots=replaced_count
        info.applications=info.applications+1
        info.rollback_complete=nil;info.restoration=nil
        info.message=info.slots==0 and "No LUT slots selected. Vanilla LUTs retained; readback verified."
            or "Replacement LUTs assigned to "..info.slots.." of "..#context.targets.." LUT slots; readback verified."
    end
    local key="rise_rehydrated_lut_apply"
    if api.available then
        local ok,err=pcall(function()
            sdk.hook(scene_apply,function(args)
                local storage=thread.get_hook_storage()
                storage[key]=nil
                if replaying or not active() then return end
                local context={saved={},changes={},targets={},owned={}}
                local success,problem_text=pcall(function()
                    local source=sdk.to_managed_object(args[2])
                    if not source or source:get_type_definition():get_full_name()~=SCENE or busy[source] then return end
                    context.source=source;context.color=target(source)
                    if not context.color then return end
                    if source:get_field("_ApplyEnable")==false or source:get_field("_Enable")==false
                        or source:get_field("_ColorCorrectEnable")==false then return end
                    inventory(source)
                    context.selection_stamp=selection_stamp()
                    if prepared_stamp~=context.selection_stamp then return end
                    plan(context)
                    if #context.targets==0 then
                        info.slots=0;info.message="No populated LUT slots found in the current scene parameters."
                        release_owned(context);return
                    end
                    storage[key]=context;busy[source]=true;pending[context]=true
                    for _,entry in ipairs(context.changes) do
                        context.saved[#context.saved+1]=entry
                        -- A failing field write can partially clear the reference.
                        entry.restore_empty=true
                        source:set_field(entry.name,entry.assigned);info.writes=info.writes+1
                        local actual=source_defs[entry.name]:get_data(source)
                        entry.restore_empty=actual==nil
                        if actual~=entry.assigned then error(entry.name.." managed field assignment failed") end
                    end
                end)
                if not success then
                    faulted=true;problem("Prepare scene LUTs",problem_text);info.apply_error=info.error
                    if context.source then busy[context.source]=nil end
                    if restore_source(context) then release_owned(context) end
                    storage[key]=nil;info.rollback_complete=restore_all();info.slots=0
                    info.message="LUT replacement stopped before scene application. Toggle off/on to retry."
                end
            end,function(retval)
                local storage=thread.get_hook_storage()
                local context=storage[key];storage[key]=nil
                if not context then return retval end
                local previous=records[context.color]
                if previous then release_owned(previous) end
                records[context.color]={source=context.source,color=context.color,
                    targets=context.targets,owned=context.owned,seen=frame,selection_stamp=context.selection_stamp}
                context.owned={}
                local success,problem_text=pcall(function() verify(context) end)
                local restored=restore_source(context)
                busy[context.source]=nil
                if not success or not restored then
                    faulted=true
                    if not success then problem("Apply candidate LUT",problem_text) end
                    info.apply_error=info.error;info.rollback_complete=restore_all();info.slots=0
                    info.message="LUT replacement stopped after an error. Toggle off/on to retry."
                elseif not active() then
                    info.rollback_complete=restore_all();info.slots=0
                end
                release_resources()
                return retval
            end)
        end)
        info.hook_available=ok
        api.available=api.available and ok
        if not ok then problem("Install LUT parameter hook",err) end
    end
    if not api.available then info.message="Required scene LUT API or holder layout unavailable." end
    function api.tick()
        frame=frame+1
        if not cfg.neutral_luts then
            faulted=false;prepared_stamp=nil
            if next(resolved) then resolved={};unavailable={};info.fallbacks={} end
            info.apply_error=nil;info.element_initialization=nil
            if next(records)==nil and next(pending)==nil then info.error=nil end
        end
        if not active() then
            local restored=restore_all();info.slots=0
            if faulted or not restored then info.rollback_complete=restored end
            if not api.available then info.message="Required scene LUT API or holder layout unavailable."
            elseif faulted then info.message="LUT replacement stopped after an error. Toggle off/on to retry."
            elseif not restored then info.message="Restoration incomplete; retained references will be retried."
            elseif stopped or not cfg.enabled or not cfg.neutral_luts then info.message="Off"
            elseif cfg.disable_tonemapping then info.message="Suspended while tonemapping is disabled."
            else info.message="Off" end
            release_resources();return
        end
        local stamp=selection_stamp()
        if not prepare(stamp) then return end
        for color,record in pairs(records) do
            if record.selection_stamp~=stamp and not busy[record.source] then
                local ok,err=pcall(function()
                    if target(record.source)~=record.color then error("Scene no longer owns the recorded corrector") end
                    scene_apply:call(record.source)
                end)
                if not ok then problem("Update LUT selection",err) end
            elseif frame-record.seen>120 and restore_record(record) then records[color]=nil end
        end
    end
    function api.reset()
        stopped=true
        info.rollback_complete=restore_all();info.slots=0
        release_resources()
        info.message=info.rollback_complete and "Off" or "Restoration incomplete; restart the game before updating."
    end
    return api
end
