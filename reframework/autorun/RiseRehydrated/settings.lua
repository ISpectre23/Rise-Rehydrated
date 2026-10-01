-- Settings and complete preset snapshots. No compatibility conversions.
local M = {}
local defaults = {
    enabled=true, disable_tonemapping=false,
    custom_contrast=false, contrast=1, custom_ev=false, ev=0,
    fixed_exposure=false, custom_gamma=false, gamma=1,
    custom_brightness=false, min_brightness=0, max_brightness=1,
    custom_sharpness=false, sharpness=0,
    disable_scenery_fade=true,
}
M.ranges = {
    contrast={0,5}, ev={-5,5}, gamma={0.1,4.999},
    min_brightness={-0.999,0.999}, max_brightness={0.01,4.999},
    sharpness={0,1},
}
function M.finite(value)
    return type(value)=="number" and value==value and math.abs(value)<math.huge
end
function M.sanitize(input)
    input=type(input)=="table" and input or {}
    local out={}
    for key, default in pairs(defaults) do
        local value=input[key]
        if type(default)=="boolean" then
            if type(value)=="boolean" then out[key]=value else out[key]=default end
        else
            local range=M.ranges[key]
            out[key]=M.finite(value) and math.max(range[1],math.min(range[2],value)) or default
        end
    end
    if out.min_brightness>out.max_brightness-0.001 then
        out.min_brightness,out.max_brightness=0,1
    end
    return out
end
function M.defaults() return M.sanitize(nil) end
function M.apply(cfg,input)
    local clean=M.sanitize(input)
    for key in pairs(cfg) do cfg[key]=nil end
    for key,value in pairs(clean) do cfg[key]=value end
    return cfg
end
function M.builtin(name)
    if name~="Vanilla" and name~="Vanilla+" and name~="Realistic" then return nil end
    local out=M.defaults()
    out.disable_scenery_fade=name~="Vanilla"
    if name~="Vanilla" then
        out.custom_sharpness=true
        out.custom_contrast=true
        out.custom_brightness=true
        out.min_brightness=name=="Realistic" and -0.01 or -0.02
        out.max_brightness=name=="Realistic" and 1.05 or 1
        out.custom_ev=name=="Realistic"
        out.ev=name=="Realistic" and 1 or 0
    end
    return out
end
function M.clean_name(name)
    if type(name)~="string" then return "Custom preset" end
    name=name:gsub("[%c#]",""):match("^%s*(.-)%s*$")
    if name=="" or not utf8.len(name) then return "Custom preset" end
    name=name:sub(1,32)
    while not utf8.len(name) do name=name:sub(1,-2) end
    return name
end
function M.sanitize_slots(input)
    local out={}
    if type(input)~="table" then return out end
    for i=1,3 do
        local slot=input[i] or input[tostring(i)]
        if type(slot)=="table" and type(slot.settings)=="table" then
            out[i]={name=M.clean_name(slot.name),settings=M.sanitize(slot.settings)}
        end
    end
    return out
end
return M
