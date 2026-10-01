-- Rise Rehydrated 1.0.0
-- Rise-specific parameter hook, inspired by the approach in GraphicTools.
-- No hardcoded addresses, offsets, or Wilds defaults.
local NAME = "Rise Rehydrated"
local VERSION = "1.0.0"
local CONFIG = "RiseRehydrated.json"
local STORAGE = "rise_rehydrated_post_effects"
local settings = require("RiseRehydrated/settings")
local menu = require("RiseRehydrated/menu")
local cfg = {}
local status = { calls = 0, tone_seen = false,
    hdr = "Unknown", error = nil, source_values = {} }
local reported = {}
local dirty = false
local stopping = false

local function fail(key, err)
    status.error = key .. ": " .. tostring(err)
    if not reported[key] then
        reported[key] = true
        log.error("[" .. NAME .. "] " .. status.error)
    end
end

local finite = settings.finite
local ok_load, loaded = pcall(json.load_file, CONFIG)
cfg = settings.sanitize(ok_load and loaded or nil)
if not ok_load then fail("Load config", loaded) end

local function save()
    local ok, result = pcall(json.dump_file, CONFIG, cfg)
    if not ok or result == false then fail("Save config", result)
    else dirty = false; return true end
    return false
end

local PRESETS = "RiseRehydrated_Presets.json"
local slots_ok, saved_slots = pcall(json.load_file, PRESETS)
local slots = settings.sanitize_slots(slots_ok and saved_slots or nil)
if not slots_ok then fail("Load presets",saved_slots) end
local function write_slots(candidate)
    local serializable={}
    for i=1,3 do if candidate[i] then serializable[tostring(i)]=candidate[i] end end
    local ok,result=pcall(json.dump_file,PRESETS,serializable)
    if not ok or result==false then
        fail("Save presets",result);status.notice="Could not save presets. Please check the REFramework log.";return false
    end
    slots=candidate
    return true
end

local function resolve_type(name)
    local ok, result = pcall(sdk.find_type_definition, name)
    if ok then return result end
    fail("Type " .. name, result)
end
local function field(td, name)
    if not td then return nil end
    local ok, result = pcall(function() return td:get_field(name) end)
    if ok then return result end
end
local function method(td, name)
    if not td then return nil end
    local ok, result = pcall(function() return td:get_method(name) end)
    if ok then return result end
end
local root_type = resolve_type("snow.SnowPostEffectParam")
-- Do not touch display settings in another RE Engine game.
if not root_type then
    log.error("[" .. NAME .. "] Rise types missing; script inactive.")
    re.on_draw_ui(function() imgui.text(NAME .. ": Rise types missing; inactive.") end)
    return
end
local tone_type = resolve_type("snow.SnowPostEffectParam.SnowToneMapping")
local tone_ref = field(root_type, "_SnowToneMapping")
local native = { tick=function() end, reset=function() end, observe=function() end }
local native_ok, native_result=pcall(function()
    return require("RiseRehydrated/native")(cfg,status,fail)
end)
if native_ok then native=native_result else fail("Native module unavailable",native_result) end
local dithering = { available=false, reset=function() end }
local dither_ok,dither_result=pcall(function()
    return require("RiseRehydrated/dithering")(cfg,status,fail)
end)
if dither_ok then dithering=dither_result else fail("Camera fade module unavailable",dither_result) end
local source_specs = {
    { key = "disable_tonemapping", group = "tone", field = field(tone_type, "_Enable"),
      name = "_Enable", wanted = function() return cfg.disable_tonemapping, false end },
    { key = "contrast", group = "tone", field = field(tone_type, "_Contrast"),
      name = "_Contrast", wanted = function() return cfg.custom_contrast, cfg.contrast end },
    { key = "ev", group = "tone", field = field(tone_type, "_Ev"),
      name = "_Ev", wanted = function() return cfg.custom_ev, cfg.ev end },
    { key = "fixed_exposure", group = "tone", field = field(tone_type, "_AutoExposure"),
      name = "_AutoExposure", wanted = function()
          return cfg.fixed_exposure, 1 -- Rise FixedEnable; automatic leaves the game untouched.
      end },
}

local function equal(a, b)
    if type(a) == "number" and type(b) == "number" then
        return math.abs(a - b) <= 0.000001 * math.max(1, math.abs(a), math.abs(b))
    end
    return a == b
end
local function restore_source(list)
    for i = #list, 1, -1 do
        local item = list[i]
        local ok, err = pcall(function()
            -- Preserve a value changed by the game during the original method.
            if equal(item.field:get_data(item.object), item.applied) then
                item.object:set_field(item.name, item.before)
            end
        end)
        if not ok then fail("Restore " .. item.name, err) end
    end
end
local hook_ready = false
local late_update = method(root_type, "lateUpdate()") or method(root_type, "lateUpdate")
if late_update and thread and thread.get_hook_storage then
    local ok, err = pcall(function()
        sdk.hook(late_update, function(args)
            local storage = thread.get_hook_storage()
            local changes = {}
            storage[STORAGE] = changes
            local success, problem = pcall(function()
                if stopping then return end
                local obj = sdk.to_managed_object(args[2])
                if not obj then return end
                if obj:get_type_definition():get_full_name() ~= "snow.SnowPostEffectParam" then return end
                status.calls = status.calls + 1
                local tone = tone_ref and tone_ref:get_data(obj)
                storage[STORAGE.."_params"]={tone=tone}
                if tone then status.tone_seen = true end
                for _, spec in ipairs(source_specs) do
                    local target = tone
                    if target and spec.field then
                        local before = spec.field:get_data(target)
                        status.source_values[spec.key] = before
                        local active, value = spec.wanted()
                        if cfg.enabled and active and (not cfg.disable_tonemapping or spec.key=="disable_tonemapping")
                            and not equal(before, value) then
                            -- Record before writing, so partial failures can still unwind.
                            changes[#changes + 1] = { object = target, field = spec.field,
                                name = spec.name, before = before, applied = value }
                            target:set_field(spec.name, value)
                        end
                    end
                end
            end)
            if not success then
                restore_source(changes)
                storage[STORAGE] = {}
                fail("Scene hook", problem)
            end
            -- Always run the original lateUpdate.
        end, function(retval)
            local storage = thread.get_hook_storage()
            local params=storage[STORAGE.."_params"]
            if params and not stopping then
                local ok,err=pcall(native.observe,params.tone)
                if not ok then fail("Observe native effects",err) end
            end
            restore_source(storage[STORAGE] or {})
            storage[STORAGE] = nil
            storage[STORAGE.."_params"]=nil
            return retval
        end)
    end)
    hook_ready = ok
    if not ok then fail("Install hook", err) end
else
    fail("Scene controls unavailable", "lateUpdate or thread.get_hook_storage missing; update REFramework")
end

-- DisplaySettings accessors in the supplied Rise TDB are STATIC.
local display_type = resolve_type("via.render.DisplaySettings")
local function static_method(name)
    local m = method(display_type, name)
    if not m then return nil end
    local ok, is_static = pcall(function() return m:is_static() end)
    if ok and is_static then return m end
end
local hdr_get = static_method("get_HDRMode")
local display = {
    { get = static_method("get_Gamma"), set = static_method("set_Gamma") },
    { get = static_method("get_OutputLowerLimit"), set = static_method("set_OutputLowerLimit") },
    { get = static_method("get_OutputUpperLimit"), set = static_method("set_OutputUpperLimit") },
}
-- Prepare both brightness writes before changing either endpoint.
local function display_task(d,active,value)
    local current=d.get:call(nil)
    if not finite(current) then error("Display getter did not return a finite number") end
    if active then
        if d.before==nil or not equal(current,d.last) then d.before=current end
        return {d=d,current=current,target=value,restore=false}
    end
    local target=current
    if d.before~=nil and equal(current,d.last) then target=d.before end
    return {d=d,current=current,target=target,restore=true}
end
local function write_display(task)
    local d=task.d
    if not equal(task.current,task.target) then
        d.last=task.target
        -- REFramework passes Lua integers as raw integer bits. These setters
        -- take System.Single via a double invoke argument, including restoration.
        d.set:call(nil,task.target + 0.0)
    end
    if task.restore then d.before,d.last=nil,nil else d.last=task.target end
end
local function update_display(force_restore)
    local sdr=false
    if hdr_get then
        local ok,value=pcall(function() return hdr_get:call(nil) end)
        if ok and type(value)=="boolean" then
            sdr=not value
            status.hdr=value and "HDR" or "SDR"
        else
            status.hdr="Unknown"
            if not ok then fail("Read HDR mode",value) end
        end
    end
    local active=not force_restore and not stopping and cfg.enabled and sdr
    local gamma=display[1]
    if gamma.get and gamma.set then
        local ok,err=pcall(function()
            write_display(display_task(gamma,active and cfg.custom_gamma,cfg.gamma))
        end)
        if not ok then fail("Display gamma",err) end
    end
    local lower,upper=display[2],display[3]
    if lower.get and lower.set and upper.get and upper.set then
        local ok,err=pcall(function()
            local low=display_task(lower,active and cfg.custom_brightness,cfg.min_brightness)
            local high=display_task(upper,active and cfg.custom_brightness,cfg.max_brightness)
            if low.target>=high.target then
                -- A newer external setting conflicts with the captured baseline.
                -- Do not create a collapsed/inverted interval while restoring.
                if low.restore and high.restore then
                    lower.before,lower.last,upper.before,upper.last=nil,nil,nil,nil
                    return
                end
                error("Brightness interval is not ordered")
            end
            if low.target>=high.current then
                write_display(high);write_display(low)
            else
                write_display(low);write_display(high)
            end
        end)
        if not ok then fail("Display brightness",err) end
    end
end
re.on_pre_application_entry("BeginRendering", function()
    update_display(false)
    if not stopping then
        local ok,err=pcall(native.tick)
        if not ok then fail("Native controls",err) end
    end
end)
re.on_config_save(save)
re.on_script_reset(function()
    stopping = true
    dithering.reset()
    local ok,err=pcall(native.reset)
    if not ok then fail("Restore native controls",err) end
    update_display(true)
    if dirty then save() end
end)

local actions = {}
function actions.change(key,value)
    cfg[key]=value
    settings.apply(cfg,cfg)
    dirty=true
    status.notice=nil
end
function actions.apply_builtin(name)
    local preset=settings.builtin(name)
    if not preset then return end
    settings.apply(cfg,preset);dirty=true
    status.notice=name.." applied."
end
function actions.save_slot(index,name)
    if index<1 or index>3 then return end
    local candidate=settings.sanitize_slots(slots)
    candidate[index]={name=settings.clean_name(name),settings=settings.sanitize(cfg)}
    if write_slots(candidate) then status.notice="Saved "..candidate[index].name.."." end
end
function actions.load_slot(index)
    if not slots[index] then return end
    settings.apply(cfg,slots[index].settings);dirty=true
    status.notice=slots[index].name.." applied."
end
function actions.delete_slot(index)
    if not slots[index] then return end
    local candidate=settings.sanitize_slots(slots);candidate[index]=nil
    if write_slots(candidate) then status.notice="Preset slot cleared." end
end
re.on_draw_ui(function()
    menu.draw(cfg,{
        version=VERSION,notice=status.notice,hdr=status.hdr,
        slots=slots,
        caps={
            scenery=dithering.available,
            sharpness=native.sharpness,
            contrast=hook_ready and tone_ref~=nil and source_specs[2].field~=nil,
            exposure=hook_ready and tone_ref~=nil and source_specs[3].field~=nil,
            exposure_mode=hook_ready and tone_ref~=nil and source_specs[4].field~=nil,
            tonemapping=hook_ready and tone_ref~=nil and source_specs[1].field~=nil,
            gamma=hdr_get~=nil and display[1].get~=nil and display[1].set~=nil,
            brightness=hdr_get~=nil and display[2].get~=nil and display[2].set~=nil
                and display[3].get~=nil and display[3].set~=nil,
        },
    },actions)
    if dirty and not save() then status.notice="Settings could not be saved. Please check the REFramework log." end
end)
log.info("[" .. NAME .. "] v" .. VERSION .. " loaded")
