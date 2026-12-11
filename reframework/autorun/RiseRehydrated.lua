-- Settings and persistence --------------------------------------------------
local NAME = "Rise Rehydrated"
local VERSION = "1.3.0-preview.16"
local CONFIG = "RiseRehydrated/settings.json"
local SETTINGS_SAVE_ERROR = "Settings could not be saved. Please check the REFramework log."
local settings = require("RiseRehydrated/settings")
local preset_files = require("RiseRehydrated/preset_files")
local persistence = require("RiseRehydrated/persistence")
local menu = require("RiseRehydrated/menu")
menu.init_title_font()
local cfg = {}
local status = { calls = 0, tone_seen = false,
    hdr = "Unknown", error = nil }
local reported = {}
local stopping = false

local function fail(key, err)
    status.error = key .. ": " .. tostring(err)
    if not reported[key] then
        reported[key] = true
        log.error("[" .. NAME .. "] " .. status.error)
    end
end

cfg = persistence.load("config", settings.sanitize, fail)

local function save()
    local ok, result = pcall(json.dump_file, CONFIG, cfg)
    if not ok or result == false then
        fail("Save config", result);status.notice=SETTINGS_SAVE_ERROR;status.notice_error=true
    else
        if status.notice==SETTINGS_SAVE_ERROR then status.notice=nil;status.notice_error=false end
        return true
    end
    return false
end

local settings_save=persistence.deferred(save)
local function check_settings_save(ok,err)
    if err then fail("Save config",err);status.notice=SETTINGS_SAVE_ERROR;status.notice_error=true end
    return ok
end

local PRESETS = "RiseRehydrated/presets.json"
local function serialize_slots(candidate)
    local serializable={}
    for i=1,settings.preset_slots do if candidate[i] then serializable[tostring(i)]=candidate[i] end end
    return serializable
end
local slots = persistence.load("presets", settings.sanitize_slots, fail, serialize_slots)
local function write_slots(candidate, operation)
    local serializable=serialize_slots(candidate)
    local ok,result=pcall(json.dump_file,PRESETS,serializable)
    if not ok or result==false then
        fail(operation or "Save presets",result);status.notice="Could not save presets. Please check the REFramework log.";status.notice_error=true;return false
    end
    slots=candidate
    return true
end

-- Engine bindings and effect modules ----------------------------------------
local function resolve_type(name)
    local ok, result = pcall(sdk.find_type_definition, name)
    if ok then return result end
    fail("Type " .. name, result)
end
local root_type = resolve_type("snow.SnowPostEffectParam")
if not root_type then
    log.error("[" .. NAME .. "] Rise types missing; script inactive.")
    re.on_draw_ui(function() imgui.text(NAME .. ": Rise types missing; inactive.") end)
    return
end
local sharpening = { tick=function() end, reset=function() end, observe=function() end }
local sharpening_ok, sharpening_result=pcall(function()
    return require("RiseRehydrated/sharpening")(cfg,status,fail)
end)
if sharpening_ok then sharpening=sharpening_result else fail("Native module unavailable",sharpening_result) end
local environment={effective=cfg,view={available=false},tick=function() end,reset=function() end,changed=function() end,refresh=function() end}
local environment_ok,environment_result=pcall(function()
    return require("RiseRehydrated/environment")(cfg,fail)
end)
if environment_ok then environment=environment_result else fail("Environment Profiles unavailable",environment_result) end
local atmosphere={tick=function() end,reset=function() end,observe=function() end}
local atmosphere_ok,atmosphere_result=pcall(function()
    return require("RiseRehydrated/atmosphere")(environment.effective,status,fail)
end)
if atmosphere_ok then atmosphere=atmosphere_result else fail("Bloom and fog module unavailable",atmosphere_result) end
local catalog={available=false,observe=function() end,entries=function() return {} end,save=function() end,tick=function() end}
local catalog_ok,catalog_result=pcall(function() return require("RiseRehydrated/lut_catalog")(fail) end)
if catalog_ok then catalog=catalog_result else fail("LUT catalog unavailable",catalog_result) end
local scenery_fade = { available=false, tick=function() end, reset=function() end }
local scenery_ok,scenery_result=pcall(function()
    return require("RiseRehydrated/scenery_fade")(cfg,status,fail)
end)
if scenery_ok then scenery_fade=scenery_result else fail("Camera fade module unavailable",scenery_result) end
local scene_protection={available=false,allowed=function() return false end,gameplay_allowed=function() return false,"Game playback detection unavailable" end}
local protection_ok,protection_result=pcall(function()
    return require("RiseRehydrated/scene_protection")(environment.effective,fail)
end)
if protection_ok then scene_protection=protection_result else fail("Exposure module unavailable",protection_result) end

local proximity={hunter=false,hunter_self=false,buddy=false,npc=false,tick=function() end,reset=function() end}
local proximity_ok,proximity_result=pcall(function() return require("RiseRehydrated/character_fade")(cfg,status,fail) end)
if proximity_ok then proximity=proximity_result else fail("Proximity fade module unavailable",proximity_result) end
local camera={available=false,distance=false,contexts={},tick=function() end,reset=function() end}
local camera_ok,camera_result=pcall(function() return require("RiseRehydrated/camera")(cfg,status,fail) end)
if camera_ok then camera=camera_result else fail("Field of view module unavailable",camera_result) end

local shadows={resolution=false,variance=false,tick=function() return cfg.preserve_cinematic_shadows end,reset=function() end}
local shadows_ok,shadows_result=pcall(function() return require("RiseRehydrated/shadows")(cfg,status,fail,scene_protection.gameplay_allowed) end)
if shadows_ok then shadows=shadows_result else fail("Shadow controls unavailable",shadows_result) end
local shadow_tweaks={available=false,tick=function() end,reset=function() end}
local tweaks_ok,tweaks_result=pcall(function() return require("RiseRehydrated/shadow_tweaks")(cfg,status,fail) end)
if tweaks_ok then shadow_tweaks=tweaks_result else fail("Shadow detail unavailable",tweaks_result) end
local buff={hunter=false,buddy=false,tick=function() end,reset=function() end}
local buff_ok,buff_result=pcall(function() return require("RiseRehydrated/buff_glow")(cfg,status,fail) end)
if buff_ok then buff=buff_result else fail("Status glow unavailable",buff_result) end
local gathering={available=false,tick=function() end,reset=function() end}
local gathering_ok,gathering_result=pcall(function() return require("RiseRehydrated/gather_glow")(cfg,status,fail) end)
if gathering_ok then gathering=gathering_result else fail("Gathering glow unavailable",gathering_result) end
local fill={available=false,tick=function() end,reset=function() end}
local fill_ok,fill_result=pcall(function() return require("RiseRehydrated/character_fill")(cfg,status,fail) end)
if fill_ok then fill=fill_result else fail("Character fill light unavailable",fill_result) end
local luts = { available=false, tick=function() end, reset=function() end }
local lut_ok,lut_result=pcall(function()
    return require("RiseRehydrated/lut")(cfg,status,fail,catalog)
end)
if lut_ok then luts=lut_result else
    status.lut={message="LUT replacement module unavailable.",error=tostring(lut_result)}
    fail("LUT replacement module unavailable",lut_result)
end

-- Image controls ------------------------------------------------------------
local image={caps={},retry=function() end,tick=function() end,refresh_status=function() end,stop=function() end,reset=function() end}
local image_ok,image_result=pcall(function()
    return require("RiseRehydrated/image")(cfg,status,fail,{
        root_type=root_type,effective=environment.effective,protection=scene_protection,
        sharpening=sharpening,atmosphere=atmosphere,
    })
end)
if image_ok then image=image_result else fail("Image controls unavailable",image_result) end

if environment.configure then environment.configure({
    exposure=image.caps.exposure,
    exposure_mode=image.caps.exposure_mode,
    fog=atmosphere.fog,fog_density=atmosphere.fog_density,fog_opacity=atmosphere.fog_opacity,
    fog_distance=atmosphere.fog_distance,fog_color=atmosphere.fog_color,
    far_fog=atmosphere.far_fog,far_fog_color=atmosphere.far_fog_color,
}) end

-- Scene reads shared by the two shadow updates -------------------------------
local shadow_scene_source=shadows.current_scene or shadow_tweaks.current_scene
local shadow_scene_ready,shadow_scene_ok,shadow_scene,shadow_scene_address=false
local function read_shadow_scene()
    if not shadow_scene_ready then
        shadow_scene_ready=true
        shadow_scene_ok,shadow_scene,shadow_scene_address=pcall(shadow_scene_source)
    end
    if not shadow_scene_ok then error(shadow_scene,0) end
    return shadow_scene,shadow_scene_address
end

-- Shared preset requests ----------------------------------------------------
local preset_view={available=type(fs and fs.glob)=="function",ready=false,
    files={},invalid={},missing_luts=preset_files.missing_luts}
local preset_pending=false
local refresh_requested,export_request,import_request

local function preset_notice(message,is_error)
    status.notice=message;status.notice_error=is_error
end

local function process_preset_files()
    preset_pending=false
    local refresh,export,import=refresh_requested,export_request,import_request
    refresh_requested,export_request,import_request=nil,nil,nil
    -- Read the selected file before an export in the same frame can overwrite it.
    if import then
        local slot,reason=preset_files.read(import.file,json.load_file)
        if not slot then
            fail("Import preset",reason=="made with a newer version of Rise Rehydrated"
                and "Made with a newer version of Rise Rehydrated." or reason)
        else
            local candidate={}
            for i=1,settings.preset_slots do candidate[i]=slots[i] end
            candidate[import.index]=slot
            if write_slots(candidate,"Import preset") then
                preset_notice("Imported "..slot.name.." into slot "..import.index..".",false)
            else reason="save failed" end
        end
        if reason then preset_notice("Could not import the preset. Please check the REFramework log.",true) end
    end
    if export then
        local file=preset_files.filename(export.name)
        local ok,result=pcall(json.dump_file,preset_files.path(file),preset_files.payload(export,VERSION))
        if ok and result==true then
            preset_notice("Exported "..export.name.." to shared_presets\\"..file..".",false)
            refresh=refresh or preset_view.available
        else
            fail("Export preset",result)
            preset_notice("Could not export the preset. Please check the REFramework log.",true)
        end
    end
    if refresh then
        local ok,files,invalid=pcall(preset_files.list,fs.glob,json.load_file)
        if ok then
            local labels={}
            for i,entry in ipairs(files) do labels[i]=entry.label end
            preset_view.files=files;preset_view.labels=labels;preset_view.invalid=invalid;preset_view.ready=true
            preset_view.error=nil
        else
            fail("List preset files",files)
            preset_view.error="Could not list preset files. Please check the REFramework log."
        end
    end
end

-- Runtime lifecycle ---------------------------------------------------------
re.on_pre_application_entry("BeginRendering", function()
    check_settings_save(settings_save.tick())
    if preset_pending and not stopping then process_preset_files() end
    image.retry()
    local scenery_success,scenery_error=pcall(scenery_fade.tick)
    if not scenery_success then fail("Restore scenery fade",scenery_error) end
    local proximity_success,proximity_error=pcall(proximity.tick)
    if not proximity_success then fail("Restore proximity fade",proximity_error) end
    if not stopping then
        local ok,err=pcall(environment.tick)
        if not ok then environment.reset();fail("Environment Profiles",err) end
    end
    image.tick(false)
    if not stopping then
        if buff.tick then
            local buff_success,buff_error=pcall(buff.tick)
            if not buff_success then fail("Status buff glow",buff_error) end
        end
        local fov_success,fov_error=pcall(camera.tick)
        if not fov_success then fail("Field of view",fov_error) end
        local ok,err=pcall(sharpening.tick)
        if not ok then fail("Native controls",err) end
        local atmosphere_success,atmosphere_error=pcall(atmosphere.tick)
        if not atmosphere_success then fail("Bloom and fog controls",atmosphere_error) end
        local lut_success,lut_error=pcall(luts.tick)
        if not lut_success then fail("LUT replacement",lut_error) end
        -- A nested rendering callback gets its own snapshot and restores the outer one.
        local previous_ready,previous_ok,previous_scene,previous_address=
            shadow_scene_ready,shadow_scene_ok,shadow_scene,shadow_scene_address
        shadow_scene_ready=false;shadow_scene_ok=nil;shadow_scene=nil;shadow_scene_address=nil
        local shadows_success,paused=pcall(shadows.tick,read_shadow_scene)
        if not shadows_success then
            fail("Shadow controls",paused)
            paused=cfg.preserve_cinematic_shadows
        end
        local detail_success,detail_error=pcall(shadow_tweaks.tick,read_shadow_scene,paused)
        if not detail_success then fail("Shadow detail",detail_error) end
        shadow_scene_ready,shadow_scene_ok,shadow_scene,shadow_scene_address=
            previous_ready,previous_ok,previous_scene,previous_address
        local gathering_success,gathering_error=pcall(gathering.tick)
        if not gathering_success then fail("Gathering glow",gathering_error) end
        fill.tick()
        catalog.tick()
    end
end)
re.on_config_save(function() check_settings_save(settings_save.flush(true));catalog.save();if environment.save then environment.save() end end)
re.on_script_reset(function()
    stopping = true
    check_settings_save(settings_save.flush())
    image.stop()
    image.retry()
    environment.reset()
    local fov_success,fov_error=pcall(camera.reset)
    if not fov_success then fail("Restore field of view",fov_error) end
    scenery_fade.reset()
    local proximity_success,proximity_error=pcall(proximity.reset)
    if not proximity_success then fail("Restore proximity fade",proximity_error) end
    buff.reset()
    local fill_success,fill_error=pcall(fill.reset)
    if not fill_success then fail("Restore character fill light",fill_error) end
    local shadows_success,shadows_error=pcall(shadows.reset)
    if not shadows_success then fail("Restore shadows",shadows_error) end
    local detail_success,detail_error=pcall(shadow_tweaks.reset)
    if not detail_success then fail("Restore shadow detail",detail_error) end
    local gathering_success,gathering_error=pcall(gathering.reset)
    if not gathering_success then fail("Restore gathering glow",gathering_error) end
    local lut_success,lut_error=pcall(luts.reset)
    if not lut_success then fail("Restore LUTs",lut_error) end
    local ok,err=pcall(sharpening.reset)
    if not ok then fail("Restore native controls",err) end
    local atmosphere_success,atmosphere_error=pcall(atmosphere.reset)
    if not atmosphere_success then fail("Restore bloom and fog",atmosphere_error) end
    image.reset()
    catalog.save()
end)

-- Menu actions and drawing --------------------------------------------------
local actions = {}
function actions.change(key,value)
    if not settings.change(cfg,key,value) then return end
    environment.changed(key)
    if key=="environment_profiles" and value==true then environment.refresh() end
    settings_save.mark()
    status.notice=nil
    status.notice_error=false
end
function actions.refresh_custom_luts()
    -- Read files during the next active LUT update, outside menu drawing.
    if luts.refresh_custom then luts.refresh_custom() end
end
function actions.refresh_environment() environment.refresh() end
function actions.environment_rule(key,rule)
    if not settings.environment_key(key) then return end
    local rules={};for name,value in pairs(cfg.environment_rules) do rules[name]=value end
    rules[key]=settings.environment_rule(rule)
    actions.change("environment_rules",rules)
end
function actions.apply_builtin(name)
    local preset=settings.builtin(name,cfg)
    if not preset then return end
    settings.apply(cfg,preset);environment.changed();settings_save.mark()
    status.notice=name.." applied."
    status.notice_error=false
end
function actions.apply_shadow_preset(name)
    local preset=settings.shadow_preset(cfg,name)
    if not preset then return end
    settings.apply(cfg,preset);settings_save.mark()
    status.notice=name.." applied. Other settings are unchanged."
    status.notice_error=false
end
function actions.refresh_preset_files()
    if preset_view.available then refresh_requested=true;preset_pending=true end
end
function actions.export_slot(index)
    if slots[index] then export_request=slots[index];preset_pending=true end
end
function actions.import_file(index,file)
    if preset_view.available and type(index)=="number" and index%1==0
        and index>=1 and index<=settings.preset_slots and preset_files.path(file) then
        import_request={index=index,file=file};preset_pending=true
    end
end
function actions.save_slot(index,name)
    if index<1 or index>settings.preset_slots then return end
    local candidate=settings.sanitize_slots(slots)
    candidate[index]={name=settings.clean_name(name),settings=settings.preset_snapshot(cfg)}
    if write_slots(candidate) then status.notice="Saved "..candidate[index].name..".";status.notice_error=false end
end
function actions.load_slot(index)
    if not slots[index] then return end
    settings.apply_preset(cfg,slots[index].settings);environment.changed();settings_save.mark()
    status.notice=slots[index].name.." applied."
    status.notice_error=false
end
function actions.delete_slot(index)
    if not slots[index] then return end
    local candidate=settings.sanitize_slots(slots);candidate[index]=nil
    if write_slots(candidate) then status.notice="Preset slot cleared.";status.notice_error=false end
end
re.on_draw_ui(function()
    image.refresh_status()
    menu.draw(cfg,{
        version=VERSION,notice=status.notice,notice_error=status.notice_error,
        fov=status.fov,camera_distance=status.camera_distance,camera_curve=status.camera_curve,
        hdr=status.hdr,lut=status.lut,catalog_error=catalog.error,environment=environment.view,
        exposure_error=scene_protection.error,proximity_fade=status.proximity_fade,
        atmosphere={bloom_seen=status.bloom_seen,fog_seen=status.fog_seen},
        shadows=status.shadows,shadow_detail=status.shadow_detail,prebaked=status.prebaked,buff_glow=status.buff_glow,gather_glow=status.gather_glow,
        character_fill=status.character_fill,slots=slots,preset_files=preset_view,
        caps={
            fov=camera.available,camera_distance=camera.distance,lower_camera_curve=camera.lower_curve,fov_contexts=camera.contexts,
            scenery=scenery_fade.available,scenery_extra=scenery_fade.stage_available,character_fill=fill.available,
            proximity_hunter=proximity.hunter,proximity_buddy=proximity.buddy,proximity_npc=proximity.npc,
            proximity_hunter_self=proximity.hunter_self,
            buff_glow=buff.hunter or buff.buddy,
            buff_hunter=buff.hunter,buff_buddy=buff.buddy,
            shadow_resolution=shadows.resolution,shadow_variance=shadows.variance,shadow_detail=shadow_tweaks.available,prebaked=shadow_tweaks.prebaked,gather_glow=gathering.available,
            luts=luts.available,
            lut_paths=luts.paths and catalog.available,
            sharpness=sharpening.sharpness,
            bloom=atmosphere.bloom,bloom_intensity=atmosphere.bloom_intensity,
            bloom_threshold=atmosphere.bloom_threshold,
            fog=atmosphere.fog,fog_density=atmosphere.fog_density,
            fog_opacity=atmosphere.fog_opacity,fog_distance=atmosphere.fog_distance,
            far_fog=atmosphere.far_fog,fog_color=atmosphere.fog_color,far_fog_color=atmosphere.far_fog_color,
            contrast=image.caps.contrast,
            exposure=image.caps.exposure,
            exposure_mode=image.caps.exposure_mode,
            tonemapping=image.caps.tonemapping,
            gamma=image.caps.gamma,
            brightness=image.caps.brightness,
        },
    },actions)
end)
log.info("[" .. NAME .. "] v" .. VERSION .. " loaded")
