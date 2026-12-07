local managed=require("RiseRehydrated/managed")
local TYPE="snow.CharacterLightControl"
local MAX_FLOAT=3.4028234663852886e38

return function(cfg,status,fail)
    local api={available=false,tick=function() end,reset=function() end}
    local info={}
    status.character_fill=info

    local base=rawget(_G,"REManagedObject")
    local read_float=type(base)=="table" and base.read_float
    local write_float=type(base)=="table" and base.write_float
    local singleton,to_int64=sdk.get_managed_singleton,sdk.to_int64
    local control=sdk.find_type_definition(TYPE)
    local apply=control and control:get_method("applyData()")
    local field=control and control:get_field("<Intensity_PL>k__BackingField")
    if not apply or apply:is_static() or not field or field:is_static()
        or type(read_float)~="function" or type(write_float)~="function"
        or not singleton or not to_int64 then return api end
    local field_type=field:get_type()
    local offset=field:get_offset_from_base()
    if not field_type or field_type:get_full_name()~="System.Single"
        or math.type(offset)~="integer" or offset<0 or offset+4>control:get_size() then return api end

    local get_address,get_type=managed.get_address,managed.get_type_definition
    local object,address,original
    local stopped,confirmed,apply_after=false,false,false
    local depth=0
    local function factor()
        local value=cfg.character_fill_intensity
        if not stopped and cfg.enabled and cfg.custom_character_fill
            and type(value)=="number" and value>=0 and value<=2 and value~=1 then return value end
    end
    local function refresh_controller()
        local current=singleton(TYPE)
        local current_address=current and get_address(current)
        if current_address~=address then
            object,address,original=nil,nil,nil
            if current_address and current_address~=0 and get_type(current)==control then
                object,address=current,current_address
            end
        end
        return address
    end
    local function restore()
        if original~=nil then
            write_float(object,offset,original)
            original=nil
        end
    end
    local function problem(key,err)
        info.error=tostring(err)
        fail(key,err)
    end
    local job
    local function before(args)
        depth=depth+1
        if depth~=1 then return end
        if not confirmed then confirmed=job.observe();if not confirmed then return end end
        if original==nil and factor()==nil then return end
        local this=to_int64(args[2])
        if this==0 or (this~=address and refresh_controller()~=this) then return end
        -- applyData can leave PL untouched when there is no active light data.
        restore()
        apply_after=true
    end
    local function after(retval)
        depth=depth-1
        if depth~=0 or not apply_after then return retval end
        apply_after=false
        local multiplier=factor()
        if multiplier==nil then return retval end
        local value=read_float(object,offset)
        if value>=-MAX_FLOAT and value<=MAX_FLOAT then
            local scaled=value*multiplier
            if scaled>=-MAX_FLOAT and scaled<=MAX_FLOAT and scaled~=value then
                original=value
                write_float(object,offset,scaled)
            end
        end
        return retval
    end
    job=require("RiseRehydrated/hooks")(function()
        sdk.hook(apply,before,after)
    end,function(err)
        api.available=false
        problem("Install character fill light",err)
    end)
    info.installation=job.info
    api.available=true
    function api.tick()
        if job.info.state=="idle" and factor()~=nil then job.request(true) end
    end
    function api.reset()
        stopped=true
        apply_after=false
        if original~=nil then
            refresh_controller()
            restore()
        end
        object,address=nil,nil
    end
    return api
end
