-- Bindings and native properties -------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_address,get_type=managed.get_address,managed.get_type_definition
return function(cfg,status,fail,clock)
    local settings=require("RiseRehydrated/settings")
    local api={available=false}
    local info={lights=0,controls={}};status.shadow_detail=info
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function field(t,name) return t and t:get_field(name) end
    local function typed(object,t) return object and t and get_type(object):is_a(t) end
    local function finite(n) return settings.finite(n) end
    local function single(n)
        local value=string.unpack("f",string.pack("f",n))+0.0
        if not finite(value) then error("Shadow value exceeds Single precision") end
        return value
    end
    -- Keep one rounded value per control until its setting changes.
    local rounded={}
    local function single_setting(control,value)
        local cached=rounded[control.key]
        if not cached then cached={};rounded[control.key]=cached end
        if cached.input~=value then cached.value=single(value);cached.input=value end
        return cached.value
    end
    local light=td("via.render.DirectionalLight")
    local manager_type=td("snow.stage.StageLightManager")
    local item_type=td("snow.stage.StageLightManager.MainDirectionalLight")
    local list_type=td("System.Collections.Generic.List`1<snow.stage.StageLightManager.MainDirectionalLight>")
    local main_lights=field(manager_type,"_MainDirectionalLight")
    local component=field(item_type,"_Component")
    local count,item=method(list_type,"get_Count()"),method(list_type,"get_Item(System.Int32)")
    local scene_get=method(td("via.SceneManager"),"get_CurrentScene()")
    if scene_get and not scene_get:is_static() then scene_get=nil end
    local function current_scene()
        local scene=scene_get:call(nil)
        return scene,scene and get_address(scene)
    end
    if scene_get then api.current_scene=current_scene end
    local discovery=main_lights~=nil and component~=nil and count~=nil and item~=nil
        and scene_get~=nil
    local prebaked=require("RiseRehydrated/prebaked")(status,fail,discovery)
    api.prebaked=prebaked.available
    local numeric_active,baked_active,baked_previous=false,false,false
    local empty={}
    local properties,by_name={},{}
    local kinds={number={type="System.Single",axes={"value"}},
        float4={type="via.Float4",axes={"x","y","z","w"},new=Vector4f and Vector4f.new},
        distances={type="via.Float4",axes={"x","y","z","w"},new=Vector4f and Vector4f.new}}
    local camera_type=td("via.Camera")
    local camera_near=method(camera_type,"get_NearClipPlane()")
    local camera_far=method(camera_type,"get_FarClipPlane()")
    local minimum_area=method(light,"get_ShadowMinimumAreaSize()")
    local minimum_far=method(light,"get_MinimumFarPlane()")
    local maximum_near=method(light,"get_MaximumNearPlane()")
    local distance_inputs=camera_type and camera_near and camera_far and minimum_area and minimum_far and maximum_near
        and type(sdk.get_primary_camera)=="function"
    for _,control in ipairs(settings.shadow_controls) do
        local p=by_name[control.property]
        if not p then
            local kind=kinds[control.kind]
            p={name=control.property,kind=control.kind,axes=kind.axes,new=kind.new,controls={}}
            p.get=method(light,"get_"..p.name.."()")
            p.set=method(light,"set_"..p.name.."("..kind.type..")")
            p.available=discovery and p.get~=nil and p.set~=nil
                and (control.kind=="number" or type(kind.new)=="function")
                and (control.kind~="distances" or not not distance_inputs)
            properties[#properties+1]=p;by_name[p.name]=p
        end
        p.controls[#p.controls+1]=control
        info.controls[control.key]=p.available
        if p.available then api.available=true end
    end
    local partition=by_name.Partition
    local function snapshot(p,value,out)
        if p.kind=="number" then
            if not finite(value) then error(p.name.." returned an invalid number") end
            out.value=value
        else
            for _,axis in ipairs(p.axes) do
                local n=value and value[axis]
                if not finite(n) then error(p.name.." returned an invalid vector") end
                out[axis]=n
            end
        end
        return out
    end
    local function equal(p,a,b)
        for _,axis in ipairs(p.axes) do if a[axis]~=b[axis] then return false end end
        return true
    end
    local function valid(control,value)
        return finite(value) and value>=control.range[1] and value<=control.range[2]
    end

    -- Per-component ownership and restoration -------------------------------
    -- Retaining each Lua wrapper keeps its borrowed light alive during restoration.
    local records,errors={},{}
    local lights,scene_id,frame,stopped={},nil,0,false
    local scans=require("RiseRehydrated/interval")(1,clock)
    local function refresh_error() local _,err=next(errors);info.error=err end
    local function guarded(key,fn,...)
        local ok,err,extra=pcall(fn,...)
        if ok then errors[key]=nil else errors[key]=tostring(err);fail(key,err) end
        refresh_error();return ok,err,extra
    end
    local function retry_unchanged(p,retry,wanted)
        if not retry or frame>=retry.frame then return false end
        for _,c in ipairs(p.controls) do
            if retry[c.key]~=wanted[c.key] then return false end
        end
        return true
    end
    -- Scratch values belong to one light; never retain a native vector's mutable view.
    local function update_property(entry,p,wanted)
        local work=entry.work[p.name]
        if not work then
            work={current={},desired={},clear={},state={before={},last={},owned={}}}
            entry.work[p.name]=work
        end
        local current=snapshot(p,p.get:call(entry.object),work.current)
        local desired,state,clear=work.desired,work.state,work.clear
        for _,axis in ipairs(p.axes) do desired[axis]=current[axis];clear[axis]=nil end
        for _,c in ipairs(p.controls) do
            local axis=c.axis or "value"
            local target=wanted[c.key]
            if target~=nil then
                if not state.owned[axis] or current[axis]~=state.last[axis] then state.before[axis]=current[axis] end
                desired[axis]=target
                if state.owned[axis] or current[axis]~=target then
                    state.owned[axis]=true;state.last[axis]=target
                end
            elseif state.owned[axis] then
                if current[axis]==state.last[axis] then desired[axis]=state.before[axis] end
                -- Keep ownership until the restoration and its readback succeed.
                clear[axis]=true
            end
        end
        if next(state.owned) then entry.states[p.name]=state end
        if not equal(p,current,desired) then
            local argument=desired.value
            if p.kind~="number" then argument=p.new(desired.x,desired.y,desired.z,desired.w) end
            p.set:call(entry.object,argument)
            if not equal(p,snapshot(p,p.get:call(entry.object),work.current),desired) then
                error(p.name.." assignment did not match. The original value is retained for restoration; disable this override to restore it.")
            end
        end
        for axis in pairs(clear) do state.owned[axis],state.before[axis],state.last[axis]=nil,nil,nil end
        if not next(state.owned) then entry.states[p.name]=nil end
    end
    local function update(entry,p,wanted)
        local active=false
        for _,c in ipairs(p.controls) do if wanted[c.key]~=nil then active=true;break end end
        local operation=entry.operations[p.name]
        if not active and not entry.states[p.name] then errors[operation]=nil;entry.retry[p.name]=nil;return end
        if active and retry_unchanged(p,entry.retry[p.name],wanted) then return end
        local ok=guarded(operation,update_property,entry,p,wanted)
        if ok or not active then entry.retry[p.name]=nil
        else
            local retry={frame=frame+60}
            for _,c in ipairs(p.controls) do retry[c.key]=wanted[c.key] end
            entry.retry[p.name]=retry
        end
    end
    -- Camera planes belong to this tick; lights retain only their last conversion inputs.
    local function read_camera()
        local camera=sdk.get_primary_camera()
        if not typed(camera,camera_type) then error("Shadow distances are paused: the game camera is not available yet. Vanilla shadow bands are used meanwhile.",0) end
        local near,far=camera_near:call(camera),camera_far:call(camera)
        if not finite(near) or not finite(far) or far<=near then error("Shadow distances are paused: the game camera returned unusable values. Vanilla shadow bands are used meanwhile.",0) end
        return near,far
    end
    local function convert_distances(entry,wanted,near,far)
        local area=minimum_area:call(entry.object)
        local min_far=minimum_far:call(entry.object)
        local max_near=maximum_near:call(entry.object)
        if not finite(area) or not finite(min_far) or not finite(max_near) then
            error("Shadow distances are paused for one light: the game returned unusable shadow values. That light keeps vanilla shadow bands.",0)
        end
        local cache=entry.distances
        if not cache then cache={wanted={}};entry.distances=cache end
        local unchanged=cache.valid and cache.near==near and cache.far==far
            and cache.area==area and cache.min_far==min_far and cache.max_near==max_near
        for _,c in ipairs(partition.controls) do
            if cache[c.key]~=wanted[c.key] then unchanged=false end
        end
        if unchanged then return cache.wanted end
        cache.valid=false
        local near_plane=math.min(near,max_near)
        local far_plane=math.max(far,min_far)
        local scale=(far_plane-near_plane)*area*area/16
        if not finite(scale) or scale<=0 then
            error("Shadow distances are paused for one light: the game returned unusable shadow values. That light keeps vanilla shadow bands.",0)
        end
        local previous_distance,previous_partition=-math.huge,0
        for _,c in ipairs(partition.controls) do
            local distance=wanted[c.key]
            if not finite(distance) or distance<=previous_distance then
                error("Shadow distances are paused: each value from Near to End must be larger than the previous one. Correct them or turn off Custom shadow distances.",0)
            end
            local value=single((distance-near_plane)/scale)
            if value<=previous_partition then
                error("Shadow distances are paused for one light: Near is too close to the camera, or two values are too close together. Increase them or turn off Custom shadow distances.",0)
            end
            cache.wanted[c.key]=value
            previous_distance,previous_partition=distance,value
        end
        cache.near,cache.far,cache.area,cache.min_far,cache.max_near=near,far,area,min_far,max_near
        for _,c in ipairs(partition.controls) do cache[c.key]=wanted[c.key] end
        cache.valid=true
        return cache.wanted
    end
    local function forget(id)
        records[id]=nil
        errors["Convert shadow distances "..id]=nil
        for _,p in ipairs(properties) do errors["Update native shadow "..id.." "..p.name]=nil end
    end
    local function restore(id,entry)
        for _,p in ipairs(properties) do if entry.states[p.name] then update(entry,p,{}) end end
        if not next(entry.states) then forget(id) end
    end

    -- Main-light discovery -------------------------------------------------
    local function scan()
        local found,seen={},{}
        local manager=sdk.get_managed_singleton("snow.stage.StageLightManager")
        if not manager then return found end
        if not typed(manager,manager_type) then error("Invalid stage light manager") end
        local list=main_lights:get_data(manager)
        if not list then return found end
        if not typed(list,list_type) then error("Invalid main stage light list") end
        local size=count:call(list)
        if not finite(size) or size<0 or size>128 or size~=math.floor(size) then error("Main stage light count is invalid or exceeds 128") end
        for i=0,math.tointeger(size)-1 do
            local value=item:call(list,i)
            if value then
                if not typed(value,item_type) then error("Invalid main stage light entry") end
                local object=component:get_data(value)
                if object then
                    if not typed(object,light) then error("Invalid main stage light component") end
                    local id=tostring(get_address(object))
                    if not seen[id] then seen[id]=true;found[#found+1]={id=id,object=object,anchor=value,list=list} end
                end
            end
        end
        return found
    end
    local function discover_lights()
        local found=scan();lights={}
        for _,value in ipairs(found) do
            if numeric_active and not records[value.id] then
                local operations={}
                for _,p in ipairs(properties) do operations[p.name]="Update native shadow "..value.id.." "..p.name end
                records[value.id]={object=value.object,states={},retry={},work={},operations=operations,
                    distance_operation="Convert shadow distances "..value.id}
            end
            if numeric_active then lights[#lights+1]=value.id end
        end
        prebaked.discovered()
        prebaked.sync(found,scene_id,baked_active)
    end
    local function read_scene(shared_scene,force)
        local scene,id
        if shared_scene then scene,id=shared_scene()
        else scene,id=current_scene() end
        if not scene then
            lights={};scene_id=nil;scans.reset();errors["Find native shadow lights"]=nil
            prebaked.sync({},nil,false);return
        end
        if scans.due(force or id~=scene_id) then
            scene_id=id
            local ok,err=guarded("Find native shadow lights",discover_lights)
            if not ok then
                lights={}
                if baked_active or prebaked.pending() then prebaked.failed(err) end
            end
        end
    end
    -- Runtime lifecycle -----------------------------------------------------
    function api.tick(shared_scene,paused)
        local wanted=not stopped and cfg.enabled and not paused
        local enabled=wanted and api.available and settings.shadow_active(cfg)
        baked_active=wanted and api.prebaked and cfg.disable_prebaked_shadows
            and status.shadows~=nil and status.shadows.dynamic_shadows==true or false
        local baked_changed=baked_active~=baked_previous
        baked_previous=baked_active
        if not enabled and not baked_active and not baked_changed and not prebaked.pending() and next(records)==nil and next(errors)==nil then
            if scene_id~=nil then lights={};scene_id=nil;scans.reset() end
            return
        end
        local wanted=enabled and {} or empty
        if enabled then
            for _,c in ipairs(settings.shadow_controls) do
                if info.controls[c.key] and cfg[c.toggle] then
                    if c.kind=="distances" then wanted[c.key]=cfg[c.key]
                    elseif valid(c,cfg[c.key]) then wanted[c.key]=single_setting(c,cfg[c.key]) end
                end
            end
        end
        local distances_active=enabled and partition and partition.available and cfg[partition.controls[1].toggle]
        local active=next(wanted)~=nil or not not distances_active
        local numeric_changed=active~=numeric_active
        numeric_active=active
        if not active and not baked_active and not baked_changed and not prebaked.pending() and next(records)==nil and next(errors)==nil then
            if scene_id~=nil then lights={};scene_id=nil;scans.reset() end
            return
        end
        frame=frame+1
        if active or baked_active or baked_changed or prebaked.pending() then
            local ok,err=guarded("Read native shadow scene",read_scene,shared_scene,baked_changed or numeric_changed)
            if not ok then
                lights={}
                if baked_active or prebaked.pending() then prebaked.failed(err) end
            end
        else
            lights={};scene_id=nil;scans.reset()
            errors["Read native shadow scene"]=nil;errors["Find native shadow lights"]=nil
            prebaked.sync(empty,nil,false)
        end
        info.lights=#lights
        if not distances_active then errors["Read shadow camera"]=nil end
        if not active and next(records)==nil then refresh_error();return end
        local camera_ok,near,far
        if distances_active and #lights>0 then camera_ok,near,far=guarded("Read shadow camera",read_camera)
        else errors["Read shadow camera"]=nil end
        local keep={}
        for _,id in ipairs(lights) do
            keep[id]=true
            local entry=records[id]
            for _,p in ipairs(properties) do if p.available then
                if p==partition then
                    local converted=empty
                    if distances_active and camera_ok then
                        local ok,result=guarded(entry.distance_operation,convert_distances,entry,wanted,near,far)
                        if ok then converted=result end
                    else errors[entry.distance_operation]=nil end
                    update(entry,p,converted)
                else update(entry,p,wanted) end
            end end
        end
        for id,entry in pairs(records) do if not keep[id] then restore(id,entry) end end
        refresh_error()
    end
    function api.reset()
        stopped=true;baked_active=false;baked_previous=false;numeric_active=false
        errors["Read shadow camera"]=nil
        if prebaked.pending() then
            local ok,err=guarded("Read native shadow scene",read_scene,nil,true)
            if not ok then prebaked.failed(err) end
        end
        lights={};info.lights=0;scene_id=nil;scans.reset()
        errors["Read native shadow scene"]=nil;errors["Find native shadow lights"]=nil
        for id,entry in pairs(records) do restore(id,entry) end
        refresh_error()
    end
    return api
end
