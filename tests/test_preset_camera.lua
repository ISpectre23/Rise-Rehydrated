local settings=require("RiseRehydrated/settings")
local count=0
local function test(name,fn) fn();count=count+1;print("PASS preset camera: "..name) end
local function camera_key(key)
    return key=="custom_fov" or key=="custom_camera_distance" or key:match("^fov_") or key:match("^camera_distance_")
end
local function configured()
    local cfg=settings.defaults()
    cfg.custom_fov=true;cfg.fov_global_enabled=true;cfg.fov_global=91
    cfg.custom_camera_distance=true;cfg.camera_distance_global_enabled=false;cfg.camera_distance_global=1.6
    cfg.camera_distance_lower_curve=true
    for i,c in ipairs(settings.fov_contexts) do
        cfg["fov_"..c.id.."_mode"]=i%3;cfg["fov_"..c.id]=60+i
        cfg["camera_distance_"..c.id.."_mode"]=(i+1)%3;cfg["camera_distance_"..c.id]=.3+i/10
    end
    return cfg
end
local function same_camera(a,b)
    local checked=0
    for key,value in pairs(a) do
        if camera_key(key) then assert(b[key]==value,key);checked=checked+1 end
    end
    assert(checked==7+4*#settings.fov_contexts)
end
local function no_camera(snapshot)
    for key in pairs(snapshot) do assert(not camera_key(key),key) end
end

test("current config retains every camera setting while custom snapshots omit all of them",function()
    local cfg=configured();cfg.custom_ev=true;cfg.ev=2
    same_camera(cfg,settings.sanitize(cfg))
    local snapshot=settings.preset_snapshot(cfg);no_camera(snapshot)
    assert(snapshot.ev==2 and snapshot.custom_ev)
    local slots=settings.sanitize_slots({["1"]={name="Look",settings=cfg}})
    no_camera(slots[1].settings);assert(slots[1].settings.ev==2)
end)

test("loading custom presets changes the look and retains all current camera values",function()
    local cfg=configured();local before=settings.sanitize(cfg)
    local preset=settings.preset_snapshot({custom_ev=true,ev=-2,custom_fov=false,fov_global=20})
    settings.apply_preset(cfg,preset);same_camera(before,cfg)
    assert(cfg.custom_ev and cfg.ev==-2)
end)

test("older preset camera values and switches are discarded and cannot replace current settings",function()
    local cfg=configured();local before=settings.sanitize(cfg)
    local old=settings.defaults();old.custom_ev=true;old.ev=3
    old.custom_fov=false;old.fov_sheathed_enabled=true;old.fov_sheathed=110
    old.custom_camera_distance=false;old.camera_distance_global=3
    local slots=settings.sanitize_slots({["2"]={name="Older look",settings=old}})
    no_camera(slots[2].settings)
    settings.apply_preset(cfg,slots[2].settings);same_camera(before,cfg);assert(cfg.ev==3)
    settings.apply_preset(cfg,old);same_camera(before,cfg)
end)

test("disabled camera switches stay disabled and inactive values survive repeated presets",function()
    local cfg=configured();cfg.custom_fov=false;cfg.custom_camera_distance=false
    local before=settings.sanitize(cfg)
    for _,name in ipairs({"Vanilla","Vanilla+","Realistic [WIP]","SD Shadows","HD Shadows"}) do
        local preset=name:find("Shadows") and settings.shadow_preset(cfg,name) or settings.builtin(name,cfg)
        settings.apply(cfg,preset);same_camera(before,cfg)
        settings.apply_preset(cfg,settings.preset_snapshot({custom_ev=true,ev=1}));same_camera(before,cfg)
    end
end)

test("saving or reading presets does not alter active settings or alias saved look rules",function()
    local cfg=configured();cfg.environment_rules={["m01:*:day"]={custom_ev=true,ev=2}}
    local before=settings.sanitize(cfg)
    local slots=settings.sanitize_slots({{name="Look",settings=cfg}})
    slots[1].settings.environment_rules["m01:*:day"].ev=-2
    same_camera(before,cfg);assert(cfg.environment_rules["m01:*:day"].ev==2)
end)

test("transition has a fifteen-second default, thirty-second cap and retains saved durations",function()
    assert(settings.defaults().environment_transition==15)
    for _,n in ipairs({0,1,5,10,15,30}) do assert(settings.sanitize({environment_transition=n}).environment_transition==n) end
    assert(settings.sanitize({environment_transition=99}).environment_transition==30)
    assert(settings.sanitize({environment_transition=-1}).environment_transition==0)
    assert(settings.sanitize({environment_transition=0/0}).environment_transition==15)
    assert(settings.sanitize_slots({{settings={environment_transition=30}}})[1].settings.environment_transition==30)
end)

print(count.." preset camera tests passed (offline settings and persistence behavior).")
