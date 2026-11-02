-- Effect bindings -----------------------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_field=managed.get_field
return function(cfg,status,fail)
    local finite=require("RiseRehydrated/settings").finite
    local api={}
    local function td(name) return sdk.find_type_definition(name) end
    local function method(t,name) return t and t:get_method(name) end
    local function same(a,b)
        if type(a)=="number" and type(b)=="number" then
            return math.abs(a-b)<=0.000001*math.max(0.000001,math.abs(a),math.abs(b))
        end
        if type(a)=="table" and type(b)=="table" then
            return same(a.x,b.x) and same(a.y,b.y) and same(a.z,b.z)
        end
        return a==b
    end
    local function guarded(key,fn,...)
        local ok,err=pcall(fn,...)
        if not ok then fail(key,err) end
        return ok
    end
    local camera_object=method(td("via.Component"),"get_GameObject()")
    local get_component=method(td("via.GameObject"),"getComponent(System.Type)")
    local types={bloom=td("via.render.SoftBloom"),fog=td("via.render.Fog"),render=td("via.render.RenderConfig")}
    local float3=td("via.Float3")
    local colors_available=float3~=nil and Vector3f~=nil and Vector3f.new~=nil
    local runtime,components={},{}
    local function runtime_type(group)
        local result
        if types[group] then guarded("Resolve "..group.." runtime type",function() result=types[group]:get_runtime_type() end) end
        return result
    end
    for group,name in pairs({bloom="SoftBloom",fog="Fog"}) do
        runtime[group]=runtime_type(group)
        components[group]=method(td("snow.SnowPostEffectParam.PostEffectBase`1<via.render."..name..">"),"getComponent")
    end
    local render_get=method(td("via.render.Renderer"),"get_RenderConfig")
    if render_get and not render_get:is_static() then render_get=nil end
    -- Keep original values per component so changing cameras restores the right values.
    local controls={
        {id="bloom_enabled",group="bloom",property="Enabled",kind="boolean",mode="disable",toggle="disable_bloom",cap="bloom"},
        {id="bloom_global",group="render",property="BloomEnable",kind="boolean",mode="disable",toggle="disable_bloom",cap="bloom"},
        {id="bloom_intensity",group="bloom",property="OutputRatio",kind="number",mode="scale",toggle="custom_bloom_intensity",key="bloom_intensity"},
        {id="bloom_threshold",group="bloom",property="Threshold",kind="number",mode="absolute",toggle="custom_bloom_threshold",key="bloom_threshold"},
        {id="fog_enabled",group="fog",property="Enabled",kind="boolean",mode="disable",toggle="disable_fog",cap="fog"},
        {id="fog_density",group="fog",property="Density",kind="number",mode="scale",toggle="custom_fog_density",key="fog_density"},
        {id="fog_mask_density",group="fog",property="FMTDensity",kind="number",mode="scale",toggle="custom_fog_density",key="fog_density"},
        {id="fog_opacity",group="fog",property="MaxOpacity",kind="number",mode="absolute",toggle="custom_fog_opacity",key="fog_opacity"},
        {id="fog_mask_opacity",group="fog",property="FMTMaxOpacity",kind="number",mode="absolute",toggle="custom_fog_opacity",key="fog_opacity"},
        {id="fog_sky_opacity",group="fog",property="SkyMaxOpacity",kind="number",mode="absolute",toggle="custom_fog_opacity",key="fog_opacity"},
        {id="fog_distance",group="fog",property="StartDistance",kind="number",mode="absolute",toggle="custom_fog_distance",key="fog_distance"},
        {id="fog_mask_distance",group="fog",property="FMTStartDistance",kind="number",mode="absolute",toggle="custom_fog_distance",key="fog_distance"},
        {id="fog_color",group="fog",property="InscatteringColor",kind="color",mode="color",toggle="custom_fog_color",key="fog",cap="fog_color"},
        {id="fog_mask_color",group="fog",property="FMTInscatteringColor",kind="color",mode="color",toggle="custom_fog_color",key="fog",cap="fog_color"},
        {id="far_enabled",group="fog",property="BlendEnabled",kind="boolean",mode="enable",toggle="custom_far_fog",cap="far_fog"},
        {id="far_end",group="fog",property="BlendEndDistance",kind="number",mode="absolute",toggle="custom_far_fog",key="far_fog_end",cap="far_fog"},
        {id="far_range",group="fog",property="BlendRange",kind="number",mode="absolute",toggle="custom_far_fog",key="far_fog_range",cap="far_fog"},
        {id="far_color",group="fog",property="BlendInscatteringColor",kind="color",mode="color",toggle="custom_far_fog_color",key="far_fog",cap="far_fog_color"},
    }
    local by_id={}
    for _,c in ipairs(controls) do
        c.get=method(types[c.group],"get_"..c.property)
        c.set=method(types[c.group],"set_"..c.property)
        c.available=c.get~=nil and c.set~=nil and
            (c.group=="render" and render_get~=nil or runtime[c.group]~=nil)
            and (c.kind~="color" or colors_available)
        c.states={};by_id[c.id]=c
        c.source_name=c.property=="Enabled" and "_Enable" or "_"..c.property
        -- These field names are misspelled in the engine itself.
        if c.property=="OutputRatio" then c.source_name="_OuputRatio" end
        if c.property=="Threshold" then c.source_name="_Threshould" end
    end
    api.bloom=by_id.bloom_enabled.available and by_id.bloom_global.available
    api.bloom_intensity=by_id.bloom_intensity.available
    api.bloom_threshold=by_id.bloom_threshold.available
    api.fog=by_id.fog_enabled.available
    api.fog_density=by_id.fog_density.available and by_id.fog_mask_density.available
    api.fog_opacity=by_id.fog_opacity.available and by_id.fog_mask_opacity.available and by_id.fog_sky_opacity.available
    api.fog_distance=by_id.fog_distance.available and by_id.fog_mask_distance.available
    api.far_fog=by_id.far_enabled.available and by_id.far_end.available and by_id.far_range.available
    api.fog_color=by_id.fog_color.available and by_id.fog_mask_color.available
    api.far_fog_color=by_id.far_color.available

    -- Control values and restoration ----------------------------------------
    local function valid(c,value)
        return c.kind=="boolean" and type(value)=="boolean" or c.kind=="number" and finite(value)
            or c.kind=="color" and type(value)=="table" and finite(value.x) and finite(value.y) and finite(value.z)
    end
    local function snapshot(c,value)
        if c.kind~="color" or not value then return value end
        -- REFramework converts via.Float3 to Vector3f; save copies of the numeric values.
        return {x=value.x,y=value.y,z=value.z}
    end
    local function read(c,object)
        local value=snapshot(c,c.get:call(object))
        if not valid(c,value) then error(c.property.." getter returned an invalid value") end
        return value
    end
    local function write(c,object,value)
        if not valid(c,value) then error("Invalid target for "..c.property) end
        local argument=value
        if c.kind=="number" then argument=value+0.0 end -- System.Single requires a Lua float.
        if c.kind=="color" then
            argument=Vector3f.new(value.x+0.0,value.y+0.0,value.z+0.0)
        end
        c.set:call(object,argument)
        if not same(read(c,object),value) then error(c.property.." readback mismatch") end
    end
    local function restore(c,object,state)
        local current=read(c,object)
        -- Leave newer values from the game or another mod unchanged.
        if same(current,state.last) and not same(current,state.before) then write(c,object,state.before) end
        c.states[object]=nil
    end
    local function active(c)
        if not cfg.enabled or not cfg[c.toggle] then return false end
        if c.group=="bloom" and c.mode~="disable" and cfg.disable_bloom then return false end
        if c.group=="fog" and c.mode~="disable" and cfg.disable_fog then return false end
        return api[c.cap or c.key]
    end
    local function needed(group)
        for _,c in ipairs(controls) do
            if c.group==group and ((c.available and active(c)) or next(c.states)~=nil) then return true end
        end
        return false
    end
    function api.observation_needed() return needed("bloom"),needed("fog") end
    local fallback={}

    -- Scene observation and updates -----------------------------------------
    local function observe_group(group,params)
        local object=components[group]:call(params)
        fallback[group]=object
        -- Save a new baseline only when the component matches the scene input.
        -- Paused updates may not have applied that input yet.
        if object and get_field(params,"_ApplyEnable")~=false then
            for _,c in ipairs(controls) do
                local state=c.group==group and c.states[object]
                if state then
                    local current=read(c,object)
                    local expected=snapshot(c,get_field(params,c.source_name))
                    if valid(c,expected) and same(current,expected) then state.before=current end
                end
            end
        end
    end
    function api.observe(bloom,fog)
        for group,params in pairs({bloom=bloom,fog=fog}) do
            if params and components[group] and needed(group) then guarded("Observe "..group,observe_group,group,params) end
        end
    end
    local function discover_components(objects,groups)
        local camera=sdk.get_primary_camera()
        local go
        if camera then
            if camera_object then go=camera_object:call(camera) else go=camera:call("get_GameObject") end
        end
        if go then
            for group,type in pairs(runtime) do
                if groups[group] then
                    if get_component then objects[group]=get_component:call(go,type)
                    else objects[group]=go:call("getComponent(System.Type)",type) end
                end
            end
        end
    end
    local function discover_render(objects) objects.render=render_get:call(nil) end
    local function discover(objects,groups)
        local bloom,fog,render=needed("bloom"),needed("fog"),needed("render")
        if not bloom and not fog and not render then
            fallback.bloom,fallback.fog=nil,nil
            status.bloom_seen,status.fog_seen=nil,nil
            return
        end
        groups.bloom,groups.fog,groups.render=bloom,fog,render
        if (groups.bloom and runtime.bloom) or (groups.fog and runtime.fog) then guarded("Discover bloom and fog",discover_components,objects,groups) end
        for group,object in pairs(fallback) do if groups[group] and not objects[group] then objects[group]=object end end
        fallback.bloom,fallback.fog=nil,nil
        if groups.render and render_get then guarded("Discover bloom settings",discover_render,objects) end
        status.bloom_seen=nil;status.fog_seen=nil
        if groups.bloom then status.bloom_seen=objects.bloom~=nil end
        if groups.fog then status.fog_seen=objects.fog~=nil end
        return objects
    end
    local function color_target(c)
        local r,g,b=cfg[c.key.."_red"],cfg[c.key.."_green"],cfg[c.key.."_blue"]
        local target=c.target
        if not target or target.x~=r or target.y~=g or target.z~=b then
            -- Pending restorations may still refer to the previous target.
            target={x=r,y=g,z=b};c.target=target
        end
        return target
    end
    local function apply_control(c,object)
        local current=read(c,object)
        local state=c.states[object]
        if not state then state={before=current};c.states[object]=state
        elseif not same(current,state.last) then state.before=current end
        local value=false
        if c.mode=="enable" then value=true
        elseif c.mode=="scale" then value=state.before*cfg[c.key]
        elseif c.mode=="absolute" then value=cfg[c.key]
        elseif c.mode=="color" then
            value=color_target(c)
        end
        -- Record the target before writing so a failed setter can still be undone.
        state.last=value
        if not same(current,value) then write(c,object,value) end
    end
    local function update(work)
        local objects=discover(work.objects,work.groups)
        if not objects then return end
        for _,c in ipairs(controls) do
            local object=objects[c.group]
            local enabled=c.available and active(c)
            for old,state in pairs(c.states) do
                if not enabled or old~=object then guarded("Restore "..c.id,restore,c,old,state) end
            end
            if object and enabled then guarded("Apply "..c.id,apply_control,c,object) end
        end
    end
    local scratch={objects={},groups={}}
    local function clear_work(work)
        work.objects.bloom,work.objects.fog,work.objects.render=nil,nil,nil
        work.groups.bloom,work.groups.fog,work.groups.render=nil,nil,nil
    end
    function api.tick()
        -- A nested update must not clear the outer update's components.
        local work=scratch or {objects={},groups={}}
        scratch=nil
        local ok,err=pcall(update,work)
        clear_work(work)
        if not scratch then scratch=work end
        if not ok then error(err,0) end
    end
    function api.reset()
        fallback.bloom,fallback.fog=nil,nil
        for _,c in ipairs(controls) do
            for object,state in pairs(c.states) do guarded("Restore "..c.id,restore,c,object,state) end
        end
    end
    return api
end
