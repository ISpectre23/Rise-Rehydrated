-- Bloom/fog controls. No texture replacement or scene-wide searches.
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
    local function guarded(key,fn)
        local ok,err=pcall(fn)
        if not ok then fail(key,err) end
        return ok
    end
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
    -- Each control retains a separate baseline for each component until restored.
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
        if c.property=="OutputRatio" then c.source_name="_OuputRatio" end -- Rise's original spellings.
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
    local function valid(c,value)
        return c.kind=="boolean" and type(value)=="boolean" or c.kind=="number" and finite(value)
            or c.kind=="color" and type(value)=="table" and finite(value.x) and finite(value.y) and finite(value.z)
    end
    local function snapshot(c,value)
        if c.kind~="color" or not value then return value end
        -- REFramework converts via.Float3 to Vector3f; retain plain numeric copies.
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
        if c.kind=="number" then argument=value+0.0 end -- System.Single needs a Lua float, including zero/one.
        if c.kind=="color" then
            argument=Vector3f.new(value.x+0.0,value.y+0.0,value.z+0.0)
        end
        c.set:call(object,argument)
        if not same(read(c,object),value) then error(c.property.." readback mismatch") end
    end
    local function restore(c,object,state)
        local current=read(c,object)
        -- A newer write by the game or another mod owns the current value.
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
    local fallback={}
    function api.observe(bloom,fog)
        for group,params in pairs({bloom=bloom,fog=fog}) do
            if params and components[group] and needed(group) then guarded("Observe "..group,function()
                local object=components[group]:call(params)
                fallback[group]=object
                -- Only recapture a baseline when native readback matches the
                -- unmodified scene input. A root update alone does not prove
                -- that this component applied parameters (e.g. a paused scene).
                if object and params:get_field("_ApplyEnable")~=false then
                    for _,c in ipairs(controls) do
                        local state=c.group==group and c.states[object]
                        if state then
                            local current=read(c,object)
                            local expected=snapshot(c,params:get_field(c.source_name))
                            if valid(c,expected) and same(current,expected) then state.before=current end
                        end
                    end
                end
            end) end
        end
    end
    local function discover()
        local objects={}
        local groups={bloom=needed("bloom"),fog=needed("fog"),render=needed("render")}
        if (groups.bloom and runtime.bloom) or (groups.fog and runtime.fog) then guarded("Discover bloom and fog",function()
            local camera=sdk.get_primary_camera()
            local go=camera and camera:call("get_GameObject")
            if go then
                for group,type in pairs(runtime) do
                    if groups[group] then objects[group]=go:call("getComponent(System.Type)",type) end
                end
            end
        end) end
        for group,object in pairs(fallback) do if groups[group] and not objects[group] then objects[group]=object end end
        fallback={}
        if groups.render and render_get then guarded("Discover bloom settings",function() objects.render=render_get:call(nil) end) end
        status.bloom_seen=nil;status.fog_seen=nil
        if groups.bloom then status.bloom_seen=objects.bloom~=nil end
        if groups.fog then status.fog_seen=objects.fog~=nil end
        return objects
    end
    function api.tick()
        local objects=discover()
        for _,c in ipairs(controls) do
            local object=objects[c.group]
            local enabled=c.available and active(c)
            for old,state in pairs(c.states) do
                if not enabled or old~=object then guarded("Restore "..c.id,function() restore(c,old,state) end) end
            end
            if object and enabled then guarded("Apply "..c.id,function()
                local current=read(c,object)
                local state=c.states[object]
                if not state then state={before=current};c.states[object]=state
                elseif not same(current,state.last) then state.before=current end
                local value=false
                if c.mode=="enable" then value=true
                elseif c.mode=="scale" then value=state.before*cfg[c.key]
                elseif c.mode=="absolute" then value=cfg[c.key]
                elseif c.mode=="color" then
                    value={x=cfg[c.key.."_red"],y=cfg[c.key.."_green"],z=cfg[c.key.."_blue"]}
                end
                -- Store the attempted write first so a partial setter failure can restore.
                state.last=value
                if not same(current,value) then write(c,object,value) end
            end) end
        end
    end
    function api.reset()
        fallback={}
        for _,c in ipairs(controls) do
            for object,state in pairs(c.states) do guarded("Restore "..c.id,function() restore(c,object,state) end) end
        end
    end
    return api
end
