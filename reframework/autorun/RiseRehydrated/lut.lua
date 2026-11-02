-- Engine bindings and resource identity -------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type=managed.get_address,managed.get_type_definition
local get_field,read_qword,set_field=managed.get_field,managed.read_qword,managed.set_field
return function(cfg,status,fail,catalog)
    local settings=require("RiseRehydrated/settings")
    local library=require("RiseRehydrated/custom_luts")()
    local PATH=settings.lut_replacements[1].path
    local SCENE="snow.SnowPostEffectParam.SnowLDRPostProcess"
    local api={available=false}
    local info={candidate=PATH,message="Off",resource_created=false,hook_available=false,fallbacks={},
        route="Managed scene parameters",writes=0,applications=0,slots=0,readback={},detected={},catalog={}}
    status.lut=info
    info.custom=library.info
    local prepared_stamp,preparing
    local was_active=false
    local resources={}
    local resolved,unavailable={},{}
    local requested,requested_global={},nil
    local open_file=io and io.open
    local records,pending,busy={},{},{}
    local vanilla_record
    local frame,stopped,faulted,replaying=0,false,false,false
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function address(object) return object and tostring(get_address(object)) or "nil" end
    local function problem(key,err)
        info.error=key..": "..tostring(err)
        fail(key,err)
    end
    local scene_type=td(SCENE)
    local scene_apply=method(scene_type,"applyParameters()") or method(scene_type,"applyParameters")
    local scene_get=method(td("via.SceneManager"),"get_CurrentScene()")
    if scene_get and not scene_get:is_static() then scene_get=nil end
    local function read_scene_address()
        local current=scene_get:call(nil)
        return current and get_address(current)
    end
    local function scene_address()
        if not scene_get then return nil end
        local ok,value=pcall(read_scene_address)
        if not ok then scene_get=nil;return nil end
        return type(value)=="number" and value~=0 and value or nil
    end
    local component_get=method(td("snow.SnowPostEffectParam.PostEffectBase`1<via.render.LDRPostProcess>"),"getComponent")
    local color_get=method(td("via.render.LDRPostProcess"),"get_ColorCorrect")
    local cube_get,source_fields={},{}
    for i=0,2 do
        cube_get[i]=method(td("via.render.LDRColorCorrect"),"get_ColorCube"..i)
        source_fields[i]=scene_type and scene_type:get_field("_ColorCube"..i)
    end
    local source_defs={}
    local SLOT_KEYS,SLOT_LABELS,SLOT_FIELDS={},{},{}
    for i=0,2 do
        source_defs["_ColorCube"..i]=source_fields[i]
        SLOT_KEYS[i],SLOT_LABELS[i],SLOT_FIELDS[i]="cube"..i,"ColorCube "..i,"_ColorCube"..i
    end
    local holder_type=td("via.ResourceHolder")
    local texture_holder_type=td("via.render.TextureResourceHolder")
    local resource_path=method(holder_type,"get_ResourcePath")
    api.paths=resource_path~=nil
    -- Different holders can wrap the same resource; compare the underlying Resource*.
    -- Access the pointer only after validating the 24-byte holder layout.
    local layout_ok=holder_type and texture_holder_type
        and holder_type:get_size()==24 and texture_holder_type:get_size()==24
    local resource_offset=layout_ok and holder_type:get_size()-8
    api.available=layout_ok and scene_apply~=nil and component_get~=nil and color_get~=nil
        and sdk.create_resource~=nil
        and thread~=nil and thread.get_hook_storage~=nil
    for i=0,2 do api.available=api.available and cube_get[i]~=nil and source_fields[i]~=nil end
    info.comparison="Validated ResourceHolder Resource* (read only)"
    local validated=setmetatable({},{__mode="k"})
    local function resource_id(object)
        if not object then return 0 end
        -- A live wrapper keeps its type; resource pointers still need a fresh read.
        if not validated[object] then
            if not layout_ok or not get_type(object):is_a(holder_type) then
                error("Invalid resource holder type or layout")
            end
            validated[object]=true
        end
        local value=read_qword(object,resource_offset)
        if type(value)~="number" or value<0 or value%1~=0 then error("Invalid resource pointer") end
        return value
    end
    -- Key by native address because repeated reads can return different Lua wrappers.
    -- Retain the holder while its path is cached so its address cannot be reused.
    local path_cache,path_count={},0
    local function path(object,id,holder_address)
        if not object then return "nil" end
        if not resource_path then return "Unknown" end
        id=id or resource_id(object)
        local key=holder_address or get_address(object)
        local cached=path_cache[key]
        if cached and cached.id==id then cached.seen=frame;return cached.path,cached.normalized end
        local ok,value=pcall(function() return resource_path:call(object) end)
        if not ok or type(value)~="string" then return "Unknown" end
        local normalized=settings.lut_path(value)
        if not cached then
            if path_count>=1024 then path_cache={};path_count=0 end
            path_count=path_count+1
        end
        path_cache[key]={holder=object,id=id,path=value,normalized=normalized,seen=frame}
        return value,normalized
    end

    -- Scene state and restoration -------------------------------------------
    local function replacement_for(key,original,id)
        if cfg.lut_path_rules then
            local _,name=path(original,id)
            if not name then return nil end -- Path overrides require the original resource path.
            local rule=(cfg.lut_rules or {})[name]
            if rule=="vanilla" then return nil end
            if rule then return requested[rule] end
        end
        if cfg.lut_all_slots~=false or not cfg.lut_slots or cfg.lut_slots[key]~=false then return requested_global end
    end
    local selection_cache
    local function same_entries(saved,current)
        for key,value in pairs(saved) do if not current or current[key]~=value then return false end end
        for key,value in pairs(current or {}) do if saved[key]~=value then return false end end
        return true
    end
    local function copy_entries(current)
        local saved={}
        for key,value in pairs(current or {}) do saved[key]=value end
        return saved
    end
    local function selection_stamp()
        local cached=selection_cache
        if cached and cached.all==cfg.lut_all_slots and cached.paths==cfg.lut_path_rules
            and cached.boost==cfg.lut_color_boost and cached.custom==cfg.lut_custom
            and cached.revision==library.info.revision
            and same_entries(cached.slots,cfg.lut_slots) and same_entries(cached.rules,cfg.lut_rules) then
            return cached.stamp
        end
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
        local stamp=prefix..":"..table.concat(skipped,",")..":boost="..tostring(cfg.lut_color_boost or 0)
            ..":custom="..(cfg.lut_custom or "")..":library="..library.info.revision
        -- Compare contents too: callers may edit a slot or path rule in place.
        selection_cache={all=cfg.lut_all_slots,paths=cfg.lut_path_rules,boost=cfg.lut_color_boost,
            custom=cfg.lut_custom,revision=library.info.revision,
            slots=copy_entries(cfg.lut_slots),rules=copy_entries(cfg.lut_rules),stamp=stamp}
        return stamp
    end
    local function inventory(context)
        local found=info.detected
        local cursor,changed=0,false
        for i=0,2 do
            local original=source_fields[i]:get_data(context.source)
            local id=resource_id(original)
            if id~=0 then
                local key=SLOT_KEYS[i]
                cursor=cursor+1
                local value=path(original,id)
                -- Keep this snapshot on the invocation; nested hooks must not overwrite it.
                context.targets[i+1],context.targets[i+4]=original,id
                local entry=found[cursor]
                if not entry or entry.key~=key or entry.path~=value then
                    entry={key=key,label=SLOT_LABELS[i],path=value};found[cursor]=entry;changed=true
                    if catalog then catalog.observe(key,value) end
                end
            end
        end
        context.target_count=cursor
        for i=#found,cursor+1,-1 do found[i]=nil;changed=true end
        if changed and catalog then info.catalog=catalog.entries() end
    end
    -- Scene restoration -----------------------------------------------------
    local function restore_field(source,entry)
        local current=source_defs[entry.name]:get_data(source)
        if current==entry.assigned or (entry.restore_empty and current==nil) then
            set_field(source,entry.name,entry.before)
            if source_defs[entry.name]:get_data(source)~=entry.before then error("Source restoration readback mismatch") end
        end
    end
    local function restore_source(context)
        local complete=true
        local saved=context.saved
        for i=saved and #saved or 0,1,-1 do
            local entry=saved[i]
            local ok,err=pcall(restore_field,context.source,entry)
            if ok then table.remove(saved,i)
            else complete=false;problem("Restore LUT source",err) end
        end
        if complete then pending[context]=nil end
        return complete
    end
    local function target(source)
        local component=component_get:call(source)
        return component and color_get:call(component)
    end
    local function source_handle(source,index)
        return source_fields[index]:get_data(source)
    end
    local function native_handle(color,index)
        return cube_get[index]:call(color)
    end
    local function restore_record(record)
        if vanilla_record==record then vanilla_record=nil end
        if busy[record.source] then return false end
        for context in pairs(pending) do if context.source==record.source then return false end end
        local ok,err=pcall(function()
            if target(record.source)~=record.color then error("Scene no longer owns the recorded corrector") end
            -- Reapply the original inputs even if conversion cleared a slot.
            -- Skip our hook while restoring them.
            replaying=true
            local applied,apply_error=pcall(function() scene_apply:call(record.source) end)
            replaying=false
            if not applied then error(apply_error) end
            local readback={}
            info.restoration=readback
            for i=0,2 do
                if record.targets[i+1] then
                    local expected=source_handle(record.source,i)
                    local actual=native_handle(record.color,i)
                    local expected_id,actual_id=resource_id(expected),resource_id(actual)
                    local matched=expected_id==actual_id
                    readback[SLOT_KEYS[i]]={expected_path=path(expected),actual_path=path(actual),
                        expected_resource=tostring(expected_id),actual_resource=tostring(actual_id),matched=matched}
                    if not matched then error(SLOT_KEYS[i].." restoration rejected the original resource") end
                end
            end
        end)
        if not ok then problem("Restore LUT",err);return false end
        return true
    end
    local function restore_all()
        vanilla_record=nil
        for context in pairs(pending) do
            if not busy[context.source] then restore_source(context) end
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
            prepared_stamp=nil;preparing=nil;resolved={};unavailable={};requested={};requested_global=nil;info.fallbacks={}
        end
    end
    local function active()
        return api.available and not stopped and not faulted and cfg.enabled and cfg.neutral_luts
            and not cfg.disable_tonemapping
    end

    -- Resource preparation --------------------------------------------------
    local function prepare_resource(wanted)
        local cached=resources[wanted]
        if cached then return cached end
        local new_resource,new_holder,pinned_resource,pinned_holder
        local ok,err=pcall(function()
            new_resource=sdk.create_resource("via.render.TextureResource",wanted)
            if not new_resource then error("Could not load the replacement LUT texture") end
            new_resource:add_ref();pinned_resource=true
            new_holder=new_resource:create_holder("via.render.TextureResourceHolder")
            if not new_holder then error("Could not create the replacement LUT holder") end
            new_holder:add_ref();pinned_holder=true
            local id=resource_id(new_holder)
            if id==0 or id~=new_resource:get_address() then
                error("Replacement LUT holder does not contain the created resource")
            end
        end)
        if not ok then
            if pinned_holder then pcall(function() new_holder:release() end) end
            if pinned_resource then pcall(function() new_resource:release() end) end
            return nil,err
        end
        cached={resource=new_resource,holder=new_holder,id=resource_id(new_holder)}
        resources[wanted]=cached
        return cached
    end
    local function boost_file_available(wanted)
        -- A resource pointer does not prove the supplied LUT file loaded; check its header.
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
        local valid=replacement.path==PATH
        if replacement.custom then valid,err=library.validate(replacement)
        elseif not valid then valid=boost_file_available(replacement.path) end
        if valid then
            pair,err=prepare_resource(replacement.path)
        else err=err or "Supplied LUT file is missing or unreadable." end
        if pair then resolved[replacement.id]=replacement;return true end
        if replacement.path==PATH then
            faulted=true;problem("Load replacement LUT "..replacement.path,err)
            info.message="Replacement LUT resource could not be validated. Toggle off/on to retry."
            return false
        end
        -- Use Neutral without changing the user's choice or adding duplicate resource references.
        if not prepare_replacement(settings.lut_replacements[1]) then return false end
        resolved[replacement.id]=settings.lut_replacements[1]
        unavailable[replacement.id]=tostring(err)
        return true
    end
    local function prepare(stamp)
        if prepared_stamp==stamp then return true end
        if not preparing or preparing.stamp~=stamp then
            local global=settings.global_lut(cfg)
            local wanted={[global.id]=global}
            if cfg.lut_path_rules then
                for _,rule in pairs(cfg.lut_rules or {}) do
                    local replacement=wanted[rule] or settings.lut_replacement(rule)
                    if replacement then wanted[replacement.id]=replacement end
                end
            end
            local list,custom_ids={},{}
            for _,replacement in ipairs(settings.lut_replacements) do
                if wanted[replacement.id] then list[#list+1]=replacement end
            end
            for id,replacement in pairs(wanted) do if replacement.custom then custom_ids[#custom_ids+1]=id end end
            table.sort(custom_ids)
            for _,id in ipairs(custom_ids) do list[#list+1]=wanted[id] end
            requested=wanted;requested_global=global
            preparing={stamp=stamp,list=list,index=1};info.fallbacks={}
        end
        -- Check at most one new custom LUT per update, outside the scene hook.
        -- Hold resources until all affected scenes are restored.
        local custom_checks=0
        while preparing.index<=#preparing.list do
            local replacement=preparing.list[preparing.index]
            if replacement.custom and not resolved[replacement.id] then
                if custom_checks==1 then info.message="Preparing replacement LUTs.";return false end
                custom_checks=custom_checks+1
            end
            if not prepare_replacement(replacement) then return false end
            if unavailable[replacement.id] then info.fallbacks[replacement.id]=unavailable[replacement.id] end
            preparing.index=preparing.index+1
        end
        local effective=resolved[requested_global.id]
        local pair=resources[effective.path]
        info.candidate=effective.path;info.resource_created=true
        info.candidate_holder=address(pair.holder);info.candidate_resource=address(pair.resource)
        info.candidate_holder_resource=tostring(resource_id(pair.holder));info.candidate_resource_path=path(pair.holder)
        prepared_stamp=stamp;preparing=nil
        info.message="Waiting for populated scene LUT parameters."
        return true
    end

    -- Override planning and scene hook --------------------------------------
    local function assignment(key,original,id)
        local replacement=replacement_for(key,original,id)
        if not replacement then return nil end
        local effective=resolved[replacement.id]
        local pair=effective and resources[effective.path]
        if not pair then error("Unprepared LUT resource: "..replacement.path) end
        return pair.holder,effective.id,replacement.id,effective.path,pair.id
    end
    local function plan(context)
        for i=0,2 do
            local before=context.targets[i+1]
            if before then
                local assigned,replacement,requested,replacement_path,assigned_id=assignment(SLOT_KEYS[i],before,context.targets[i+4])
                if assigned then
                    if not context.changes then context.changes={} end
                    context.changes[i+1]={name=SLOT_FIELDS[i],before=before,assigned=assigned,
                        replacement=replacement,requested=requested,expected_path=replacement_path,assigned_id=assigned_id}
                end
            end
        end
    end
    local function same_originals(saved,current)
        for i=1,6 do if saved[i]~=current[i] then return false end end
        return true
    end
    -- Reuse only the latest verified Vanilla context; nested calls can replace its snapshot.
    local function can_retain(context)
        local previous=vanilla_record
        if not context.scene or context.changes or next(pending)~=nil or not previous
            or previous.scene~=context.scene or previous.source~=context.source or previous.color~=context.color
            or previous.selection_stamp~=context.selection_stamp
            or not same_originals(previous.targets,context.targets) then return false end
        for _,record in pairs(records) do if record.modified then return false end end
        return true
    end
    local function read_originals(context)
        for i=1,3 do
            -- The game can repoint the original holder during application.
            if context.targets[i] then context.targets[i+3]=resource_id(context.targets[i]) end
        end
    end
    local diagnostic_fields={original="original_address",actual="actual_address",
        expected_resource="expected_id",actual_resource="actual_id"}
    local diagnostic_meta={__index=function(slot,key)
        local field=diagnostic_fields[key]
        if field then return tostring(rawget(slot,field)) end
    end}
    local readback_slots={}
    local target_address,verified_count,verified_total,verified_message
    local function verify(context)
        local snapshot={}
        info.readback=snapshot
        local current_target=get_address(context.color)
        if current_target~=target_address then
            target_address=current_target;info.target=tostring(current_target)
        end
        local replaced_count=0
        for i=0,2 do
            local original=context.targets[i+1]
            if original then
                local entry=context.changes and context.changes[i+1]
                local actual=native_handle(context.color,i)
                local original_id=resource_id(original)
                context.targets[i+4]=original_id
                local expected_id=entry and entry.assigned_id or original_id
                local actual_id=resource_id(actual)
                local original_address=get_address(original)
                local original_path=path(original,original_id,original_address)
                local expected_path=entry and entry.expected_path or original_path
                if entry then replaced_count=replaced_count+1 end
                local slot=readback_slots[SLOT_KEYS[i]]
                if not slot then slot=setmetatable({},diagnostic_meta);readback_slots[SLOT_KEYS[i]]=slot end
                -- Keep changing addresses numeric; diagnostic text is formatted only when read.
                slot.original_address,slot.actual_address=original_address,actual and get_address(actual)
                slot.expected_id,slot.actual_id=expected_id,actual_id
                slot.original_path,slot.expected_path=original_path,expected_path
                slot.replacement,slot.requested_replacement=entry and entry.replacement or "vanilla",entry and entry.requested or "vanilla"
                slot.selected=entry~=nil
                slot.same_holder=entry~=nil and actual==entry.assigned
                slot.matched=expected_id~=0 and actual_id==expected_id
                slot.actual_path=slot.matched and expected_path or path(actual,actual_id)
                snapshot[SLOT_KEYS[i]]=slot
                if not slot.matched then error(SLOT_KEYS[i].." did not retain its requested LUT through the game parameter route") end
            end
        end
        info.slots=replaced_count
        info.applications=info.applications+1
        info.rollback_complete=nil;info.restoration=nil
        if verified_count~=replaced_count or verified_total~=context.target_count then
            verified_count,verified_total=replaced_count,context.target_count
            verified_message=replaced_count==0 and "Vanilla LUTs retained."
                or "Replacement LUTs assigned to "..replaced_count.." of "..context.target_count.." LUT slots; readback verified."
        end
        info.message=verified_message
    end
    local function check_application(context)
        local previous=context.retained_record
        if previous and previous==vanilla_record then
            read_originals(context)
            if same_originals(previous.targets,context.targets) then
                -- No inputs changed and no replacement was requested; keep the last snapshot.
                info.slots=0;info.applications=info.applications+1;info.message="Vanilla LUTs retained."
                return
            end
        end
        verify(context)
    end
    local key="rise_rehydrated_lut_apply"
    local function prepare_application(context,args,storage)
        local source=sdk.to_managed_object(args[2])
        if not source or get_type(source)~=scene_type or busy[source] then return end
        context.source=source;context.color=target(source)
        if not context.color then vanilla_record=nil;return end
        if get_field(source,"_ApplyEnable")==false or get_field(source,"_Enable")==false
            or get_field(source,"_ColorCorrectEnable")==false then vanilla_record=nil;return end
        inventory(context)
        context.selection_stamp=selection_stamp()
        if prepared_stamp~=context.selection_stamp then vanilla_record=nil;return end
        plan(context)
        if context.target_count==0 then
            vanilla_record=nil
            info.slots=0;info.message="No populated LUT slots found in the current scene parameters."
            return
        end
        -- Seed or validate the Vanilla snapshot without retaining the scene wrapper.
        if not context.changes and next(pending)==nil then context.scene=scene_address() end
        if can_retain(context) then context.retained_record=vanilla_record end
        storage[key]=context;busy[source]=true;pending[context]=true
        if context.changes then
            context.saved={}
            for i=1,3 do
                local entry=context.changes[i]
                if entry then
                    context.saved[#context.saved+1]=entry
                    -- A failing field write can partially clear the reference.
                    entry.restore_empty=true
                    set_field(source,entry.name,entry.assigned);info.writes=info.writes+1
                    local actual=source_defs[entry.name]:get_data(source)
                    entry.restore_empty=actual==nil
                    if actual~=entry.assigned then error(entry.name.." managed field assignment failed") end
                end
            end
        end
    end
    if api.available then
        local ok,err=pcall(function()
            sdk.hook(scene_apply,function(args)
                local storage=thread.get_hook_storage()
                storage[key]=nil
                if replaying or not active() then return end
                -- Slots 1..3 retain holders; 4..6 retain their Resource* at entry.
                -- Every invocation owns this snapshot, including recursive applications.
                local context={targets={}}
                local success,problem_text=pcall(prepare_application,context,args,storage)
                if not success then
                    faulted=true;problem("Prepare scene LUTs",problem_text);info.apply_error=info.error
                    if context.source then busy[context.source]=nil end
                    restore_source(context)
                    storage[key]=nil;info.rollback_complete=restore_all();info.slots=0
                    info.message="LUT replacement stopped before scene application. Toggle off/on to retry."
                end
            end,function(retval)
                local storage=thread.get_hook_storage()
                local context=storage[key];storage[key]=nil
                if not context then return retval end
                local record=context
                record.seen=frame
                if context.changes then record.modified=true end
                records[context.color]=record
                local success,problem_text=pcall(check_application,context)
                -- Completed records must not retain a chain of earlier invocations.
                context.retained_record=nil
                local restored=restore_source(context)
                context.changes=nil
                busy[context.source]=nil
                if not success or not restored then
                    faulted=true
                    if not success then problem("Apply replacement LUT",problem_text) end
                    info.apply_error=info.error;info.rollback_complete=restore_all();info.slots=0
                    info.message="LUT replacement stopped after an error. Toggle off/on to retry."
                elseif not active() then
                    info.rollback_complete=restore_all();info.slots=0
                end
                if success and restored and active() and not record.modified then vanilla_record=record
                else vanilla_record=nil end
                release_resources()
                return retval
            end)
        end)
        info.hook_available=ok
        api.available=api.available and ok
        if not ok then problem("Install LUT parameter hook",err) end
    end
    if not api.available then info.message="Required scene LUT API or holder layout unavailable." end

    -- Updates and resource cleanup ------------------------------------------
    function api.tick()
        frame=frame+1
        for key,cached in pairs(path_cache) do
            if frame-cached.seen>120 then path_cache[key]=nil;path_count=path_count-1 end
        end
        if not cfg.neutral_luts then
            faulted=false;prepared_stamp=nil
            if next(resolved) then resolved={};unavailable={};info.fallbacks={} end
            info.apply_error=nil
            if next(records)==nil and next(pending)==nil then info.error=nil end
        end
        if not active() then
            if was_active then library.request_refresh();was_active=false end
            local restored=restore_all();info.slots=0
            if faulted or not restored then info.rollback_complete=restored end
            if not api.available then info.message="Required scene LUT API or holder layout unavailable."
            elseif faulted then info.message="LUT replacement stopped after an error. Toggle off/on to retry."
            elseif not restored then info.message="Restoration incomplete; retained references will be retried."
            elseif stopped or not cfg.enabled or not cfg.neutral_luts then info.message="Off"
            elseif cfg.disable_tonemapping then info.message="Suspended while tonemapping is disabled."
            else info.message="Off" end
            if restored and path_count>0 then path_cache={};path_count=0 end
            release_resources();return
        end
        was_active=true
        if library.tick() then
            -- If a file disappears, use Neutral but keep the saved choice and holders for restoration.
            prepared_stamp=nil;preparing=nil;resolved={};unavailable={}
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
    function api.refresh_custom() library.request_refresh() end
    function api.reset()
        stopped=true
        info.rollback_complete=restore_all();info.slots=0
        if info.rollback_complete then path_cache={};path_count=0 end
        release_resources()
        info.message=info.rollback_complete and "Off" or "Restoration incomplete; restart the game before updating."
    end
    return api
end
