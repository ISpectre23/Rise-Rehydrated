-- Test helpers --------------------------------------------------------------
local native = assert(loadfile("reframework/autorun/RiseRehydrated/sharpening.lua"))()
local passed = 0

local function check(value, message)
    assert(value, message)
end

local function eq(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function copy(values)
    local result = {}
    for key, value in pairs(values) do result[key] = value end
    return result
end

local defaults = {
    enabled = true, custom_sharpness = true, sharpness = 0.5,
    disable_tonemapping = false, disable_vignette = true,
    disable_temporal_jitter = true, separate_ui_color = true,
    custom_saturation = true, disable_color_grading = true,
}

local function make_host(options)
    options = options or {}
    local host = { calls = {}, failures = {}, types = {}, reads = {},
        camera_reads = 0, config_reads = 0, component_reads = 0, observe_reads = 0 }
    local tone = { Sharpness = options.tone or 0.22, EchoEnabled = true, Vignetting = 0 }
    local render = { SharpnessSetting = options.render or 1 }
    local ui = { SourceType = 0, color = {} }

    local function method(fn, is_static)
        return { call = function(_, ...) return fn(...) end,
            is_static = function() return is_static == true end }
    end
    local function property(object, key)
        return method(function(object, value)
            if value == nil then
                host.reads[key] = (host.reads[key] or 0) + 1
                return object[key]
            end
            if key=="Sharpness" then eq(math.type(value),"float","Single argument")
            elseif key=="SharpnessSetting" then eq(math.type(value),"integer","enum argument") end
            if object.fail_set == key then error("injected setter failure") end
            object[key] = value
            host.calls[key] = (host.calls[key] or 0) + 1
            if object.fail_after_set == key then error("injected failure after write") end
        end)
    end
    local function type_definition(name, methods)
        local definition = { methods = methods or {} }
        function definition:get_method(key) return self.methods[key] end
        function definition:get_runtime_type() return self end
        host.types[name] = definition
        return definition
    end

    local tone_methods = {
        get_Sharpness = property(tone, "Sharpness"),
        set_Sharpness = property(tone, "Sharpness"),
        get_EchoEnabled = property(tone, "EchoEnabled"),
        set_EchoEnabled = property(tone, "EchoEnabled"),
        getVignetting = property(tone, "Vignetting"),
        setVignetting = property(tone, "Vignetting"),
    }
    if options.no_tone_set then tone_methods.set_Sharpness = nil end
    local render_methods = {
        get_SharpnessSetting = property(render, "SharpnessSetting"),
        set_SharpnessSetting = property(render, "SharpnessSetting"),
    }
    if options.no_render_set then render_methods.set_SharpnessSetting = nil end

    type_definition("via.render.ToneMapping", tone_methods)
    type_definition("via.render.LDRPostProcess", {
        get_ColorCorrect = method(function() return {} end),
    })
    type_definition("via.render.UIPostProcess", {
        get_ColorCorrect = method(function() return ui.color end),
    })
    type_definition("via.render.UIColorCorrect", {
        getUIColorCorrect = method(function() return ui.color end),
        getSourceType = property(ui, "SourceType"),
        setSourceType = property(ui, "SourceType"),
    })
    type_definition("via.render.RenderConfig", render_methods)
    type_definition("via.render.Renderer", {
        get_RenderConfig = method(function() host.config_reads=host.config_reads+1;return render end, true),
    })
    local scene_type = type_definition("snow.SnowPostEffectParam.PostEffectBase`1<via.render.ToneMapping>", {})
    scene_type.methods.getComponent = method(function(object) host.observe_reads=host.observe_reads+1;return object.component end)

    local tone_type = host.types["via.render.ToneMapping"]
    local function camera(tone_object)
        local game_object = { components = { [tone_type] = tone_object } }
        function game_object:call(name, runtime_type)
            eq(name, "getComponent(System.Type)")
            check(not options.cached_accessors,"uncached component accessor")
            host.component_reads=host.component_reads+1
            return self.components[runtime_type]
        end
        return {game_object=game_object,call = function(_, name)
            eq(name, "get_GameObject")
            check(not options.cached_accessors,"uncached camera accessor")
            return game_object
        end }
    end

    if options.cached_accessors then
        local component=type_definition("via.Component",{})
        local object=type_definition("via.GameObject",{})
        function component:get_method(name)
            eq(name,"get_GameObject()");host.cached_lookups=(host.cached_lookups or 0)+1
            return method(function(value)
                host.cached_objects=(host.cached_objects or 0)+1
                if not host.no_game_object then return value.game_object end
            end)
        end
        function object:get_method(name)
            eq(name,"getComponent(System.Type)");host.cached_lookups=(host.cached_lookups or 0)+1
            return method(function(value,runtime)
                host.cached_components=(host.cached_components or 0)+1
                return value.components[runtime]
            end)
        end
    end
    host.new_camera = camera
    host.tone, host.render, host.ui = tone, render, ui
    host.camera = camera(tone)
    _G.sdk = {
        find_type_definition = function(name) return host.types[name] end,
        get_primary_camera = function() host.camera_reads=host.camera_reads+1;return host.camera end,
    }
    return host
end

local function boot(overrides, options)
    local host = make_host(options)
    local config = copy(defaults)
    for key, value in pairs(overrides or {}) do config[key] = value end
    local status = {}
    local api = native(config, status, function(key) host.failures[#host.failures + 1] = key end)
    host.config, host.status, host.api = config, status, api
    return host
end

local function test(name, fn)
    fn()
    passed = passed + 1
    print("PASS " .. name)
end

-- Behavior checks -----------------------------------------------------------
test("sharpness endpoints map UI 0/.5/1 to engine 0/.25/.5", function()
    for _, value in ipairs({ 0, 0.5, 1 }) do
        local host = boot({ sharpness = value }, { tone = 0.13 })
        host.api.tick()
        eq(host.tone.Sharpness, value * 0.5)
        eq(host.render.SharpnessSetting, 0)
    end
end)

test("master bypass restores tone and render baselines", function()
    local host = boot({ sharpness = 1 }, { tone = 0.17, render = 2 })
    host.api.tick()
    host.config.enabled = false
    host.api.tick()
    eq(host.tone.Sharpness, 0.17)
    eq(host.render.SharpnessSetting, 2)
end)

test("tonemapping bypass restores and resumes both controls", function()
    local host = boot({ sharpness = 0.5 }, { tone = 0.11, render = 1 })
    host.api.tick()
    host.config.disable_tonemapping = true
    host.api.tick()
    eq(host.tone.Sharpness, 0.11)
    eq(host.render.SharpnessSetting, 1)
    host.config.disable_tonemapping = false
    host.api.tick()
    eq(host.tone.Sharpness, 0.25)
    eq(host.render.SharpnessSetting, 0)
end)

test("disabling custom sharpness restores both native controls", function()
    local host = boot({ sharpness = 1 }, { tone = 0.14, render = 2 })
    host.api.tick()
    host.config.custom_sharpness = false
    host.api.tick()
    eq(host.tone.Sharpness, 0.14)
    eq(host.render.SharpnessSetting, 2)
end)

test("camera change restores old object before applying new object", function()
    local host = boot({ sharpness = 1 }, { tone = 0.2 })
    host.api.tick()
    local old_tone = host.tone
    local new_tone = { Sharpness = 0.31, EchoEnabled = true, Vignetting = 0 }
    host.camera = host.new_camera(new_tone)
    host.api.tick()
    eq(old_tone.Sharpness, 0.2)
    eq(new_tone.Sharpness, 0.5)
    host.api.reset()
    eq(new_tone.Sharpness, 0.31)
end)

test("scene observe tone is a one-frame fallback", function()
    local host = boot({ sharpness = 0.5 }, { tone = 0.08 })
    host.camera = nil
    host.api.observe({ component = host.tone })
    host.api.tick()
    eq(host.status.native_route, "Scene parameter fallback")
    eq(host.tone.Sharpness, 0.25)
    host.api.tick()
    eq(host.status.native_tone, false)
    eq(host.tone.Sharpness, 0.08)
end)

test("obsolete flags do not write removed controls", function()
    local host = boot({ sharpness = 0.5, disable_vignette = true,
        disable_temporal_jitter = true, separate_ui_color = true })
    host.api.tick()
    eq(host.tone.Vignetting, 0)
    eq(host.tone.EchoEnabled, true)
    eq(host.ui.SourceType, 0)
    check(host.calls.Vignetting == nil and host.calls.EchoEnabled == nil and host.calls.SourceType == nil,
        "obsolete control write")
end)

test("missing sharpness setter fails closed without partial write", function()
    local host = boot({ sharpness = 1 }, { tone = 0.19, render = 2, no_tone_set = true })
    host.api.tick()
    eq(host.tone.Sharpness, 0.19)
    eq(host.render.SharpnessSetting, 2)
    eq(host.api.sharpness, false)
    eq(#host.failures, 0)
end)

test("missing render setter fails closed without render write", function()
    local host = boot({ sharpness = 1 }, { tone = 0.19, render = 2, no_render_set = true })
    host.api.tick()
    eq(host.tone.Sharpness, 0.19)
    eq(host.render.SharpnessSetting, 2)
    eq(host.api.sharpness, false)
    eq(#host.failures, 0)
end)

test("readonly diagnostics expose discovered native values", function()
    local host = boot({ sharpness = 0.5 }, { tone = 0.23, render = 1 })
    host.api.tick()
    eq(host.status.native_tone, true)
    eq(host.status.sharpness_input, 0.23)
    eq(host.status.sharpness_actual, 0.25)
    eq(host.status.sharpness_baseline, 0.23)
end)

test("inactive sharpening performs no camera, scene or renderer queries", function()
    for _,overrides in ipairs({{custom_sharpness=false},{enabled=false},{disable_tonemapping=true}}) do
        local h=boot(overrides)
        for _=1,100 do h.api.observe({component=h.tone});h.api.tick() end
        eq(h.camera_reads,0);eq(h.config_reads,0);eq(h.component_reads,0);eq(h.observe_reads,0)
        check(next(h.reads)==nil and next(h.calls)==nil,"inactive native access")
    end
end)

test("enabling after idle captures the current camera values", function()
    local h=boot({custom_sharpness=false})
    h.api.tick();h.tone.Sharpness=.31;h.render.SharpnessSetting=2
    h.config.custom_sharpness=true;h.api.tick();eq(h.tone.Sharpness,.25)
    h.config.custom_sharpness=false;h.api.tick()
    eq(h.tone.Sharpness,.31);eq(h.render.SharpnessSetting,2)
    local reads=h.camera_reads
    for _=1,100 do h.api.tick() end
    eq(h.camera_reads,reads)
end)

test("inactive sharpening retries a failed restoration without losing its object", function()
    local h=boot({sharpness=1},{tone=.19,render=2});h.api.tick()
    h.tone.fail_set="Sharpness";h.config.custom_sharpness=false;h.api.tick()
    eq(h.tone.Sharpness,.5);eq(h.render.SharpnessSetting,2);eq(#h.failures,1)
    eq(h.status.sharpness_baseline,.19)
    h.camera=nil;h.tone.fail_set=nil;h.api.tick();eq(h.tone.Sharpness,.19)
    eq(h.status.sharpness_baseline,nil)
    local reads=h.camera_reads;h.api.tick();eq(h.camera_reads,reads)
end)

test("idle sharpening preserves a newer external write and releases ownership", function()
    local h=boot({sharpness=1},{tone=.17});h.api.tick()
    h.tone.Sharpness=.29;h.config.enabled=false;h.api.tick();eq(h.tone.Sharpness,.29)
    h.tone.fail_set="Sharpness";h.api.tick();eq(#h.failures,0)
end)

test("re-enabling during pending restoration keeps both sharpening bindings valid", function()
    local h=boot({sharpness=1},{tone=.19,render=2});h.api.tick()
    h.tone.fail_set="Sharpness";h.config.custom_sharpness=false;h.api.tick()
    eq(h.render.SharpnessSetting,2)
    h.tone.fail_set=nil;h.config.custom_sharpness=true;h.api.tick()
    eq(h.tone.Sharpness,.5);eq(h.render.SharpnessSetting,0)
    h.api.reset();eq(h.tone.Sharpness,.19);eq(h.render.SharpnessSetting,2)
end)

test("unchanged sharpening avoids repeated native writes",function()
    local h=boot({sharpness=1},{tone=.19,render=2});h.api.tick()
    local tone,render=h.calls.Sharpness,h.calls.SharpnessSetting
    local tone_reads,render_reads=h.reads.Sharpness,h.reads.SharpnessSetting
    for _=1,100 do h.api.tick() end
    eq(h.calls.Sharpness,tone);eq(h.calls.SharpnessSetting,render)
    eq(h.reads.Sharpness-tone_reads,100);eq(h.reads.SharpnessSetting-render_reads,100)
    h.tone.Sharpness=.21;h.api.tick();eq(h.tone.Sharpness,.5)
    h.config.custom_sharpness=false;h.api.tick();eq(h.tone.Sharpness,.21)
end)
test("a partial first sharpening write still restores the game value",function()
    local h=boot({sharpness=1},{tone=.19});h.tone.fail_after_set="Sharpness"
    h.api.tick();eq(#h.failures,1);eq(h.tone.Sharpness,.5)
    h.tone.fail_after_set=nil;h.config.custom_sharpness=false;h.api.tick()
    eq(h.tone.Sharpness,.19)
end)
test("a failed sharpening write keeps ownership of the previous target",function()
    local h=boot({sharpness=.5},{tone=.19});h.api.tick()
    h.config.sharpness=1;h.tone.fail_set="Sharpness";h.api.tick()
    eq(h.tone.Sharpness,.25);eq(#h.failures,1)
    h.tone.fail_set=nil;h.config.custom_sharpness=false;h.api.tick();eq(h.tone.Sharpness,.19)
end)
test("camera handoff retries restoration without discarding the old baseline",function()
    local h=boot({sharpness=1},{tone=.19});h.api.tick()
    local first=h.tone;first.fail_set="Sharpness"
    local second={Sharpness=.31};h.camera=h.new_camera(second);h.api.tick()
    eq(second.Sharpness,.31);eq(#h.failures,1)
    first.fail_set=nil;h.api.tick();eq(first.Sharpness,.19);eq(second.Sharpness,.5)
    h.api.reset();eq(second.Sharpness,.31)
end)
test("camera handoff preserves a newer external value during a pending restore",function()
    local h=boot({sharpness=1},{tone=.19});h.api.tick()
    h.tone.fail_set="Sharpness";local second={Sharpness=.31}
    h.camera=h.new_camera(second);h.api.tick()
    h.tone.Sharpness=.29;h.tone.fail_set=nil;h.api.tick()
    eq(h.tone.Sharpness,.29);eq(second.Sharpness,.5);h.api.reset();eq(second.Sharpness,.31)
end)
test("already matching sharpening values need no setter or restoration write",function()
    local h=boot({sharpness=.5},{tone=.25,render=0});h.api.tick()
    h.config.custom_sharpness=false;h.api.tick();check(next(h.calls)==nil,"no-op writes")
end)

test("pending camera handoff follows the latest camera after recovery",function()
    local h=boot({sharpness=1},{tone=.19});h.api.tick();h.tone.fail_set="Sharpness"
    local second={Sharpness=.31};h.camera=h.new_camera(second);h.api.tick()
    local third={Sharpness=.27};h.camera=h.new_camera(third);h.api.tick()
    eq(second.Sharpness,.31);eq(third.Sharpness,.27)
    h.tone.fail_set=nil;h.api.tick();eq(h.tone.Sharpness,.19)
    eq(second.Sharpness,.31);eq(third.Sharpness,.5)
    h.api.reset();eq(third.Sharpness,.27)
end)


test("cached inherited camera accessors keep discovery and restoration intact",function()
    local h=boot({sharpness=1},{cached_accessors=true,tone=.19})
    h.api.tick();local lookups=h.cached_lookups
    for _=1,120 do h.api.tick() end
    eq(h.cached_lookups,lookups);eq(h.cached_objects,121);eq(h.cached_components,121)
    eq(h.tone.Sharpness,.5);check(#h.failures==0)
    h.config.custom_sharpness=false;h.api.tick();eq(h.tone.Sharpness,.19)
end)
test("a cached camera getter returning nil does not retry through string lookup",function()
    local h=boot(nil,{cached_accessors=true});h.no_game_object=true
    h.api.tick()
    eq(h.cached_objects,1);eq(h.cached_components or 0,0);check(#h.failures==0)
end)


test("idle sharpening skips empty restorations and still resumes normally",function()
    local h=boot({custom_sharpness=false},{tone=.19,render=2})
    local call,calls=pcall,0
    pcall=function(...) calls=calls+1;return call(...) end
    local ok,err=call(function() for _=1,120 do h.api.tick() end end)
    pcall=call;assert(ok,err);eq(calls,0);eq(h.camera_reads,0)
    h.config.custom_sharpness=true;h.api.tick();h.config.custom_sharpness=false;h.api.tick()
    eq(h.tone.Sharpness,.19);eq(h.render.SharpnessSetting,2);eq(#h.failures,0)
end)

test("extracted sharpening handlers keep fresh targets after a failed restore",function()
    local h=boot({sharpness=1},{tone=.19,render=2});h.api.tick()
    h.config.enabled=false;h.tone.fail_set="Sharpness";h.api.tick();eq(h.tone.Sharpness,.5)
    h.tone.fail_set=nil;h.api.tick();eq(h.tone.Sharpness,.19);eq(h.render.SharpnessSetting,2)
    local reads=h.camera_reads;for _=1,120 do h.api.tick() end;eq(h.camera_reads,reads)
    h.config.enabled=true;h.config.sharpness=.4;h.api.tick();eq(h.tone.Sharpness,.2)
    h.api.reset();eq(h.tone.Sharpness,.19);eq(h.render.SharpnessSetting,2)
end)

test("failed tone discovery never binds the error as a component",function()
    local h=boot({sharpness=1},{cached_accessors=true,tone=.19,render=2})
    sdk.get_primary_camera=function() error("injected camera discovery failure") end
    h.api.tick()
    eq(#h.failures,1);check(not h.status.native_tone)
    eq(h.tone.Sharpness,.19);eq(h.render.SharpnessSetting,2)
    check(next(h.calls)==nil)
    h.api.reset();eq(#h.failures,1)
end)

print(tostring(passed) .. " native tests passed")
