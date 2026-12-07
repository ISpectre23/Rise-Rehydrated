-- Stage object dissolve thresholds ------------------------------------------
local managed=require("RiseRehydrated/managed")
local get_type,set_field=managed.get_type_definition,managed.set_field
return function(cfg,status,fail)
    local api={available=false,tick=function() end,reset=function() end}
    local info={available=false,applied=0,restored=0,sweeps=0,last_sweep_ms=0,last_sweep_controllers=0}
    status.stage_dissolve=info
    local stopped,last_desired=false,0
    local function problem(key,err) info.error=tostring(err);fail(key,err) end
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<math.huge end
    local function field(t,name) return assert(t:get_field(name),"Missing field "..name) end
    local function method(t,name) return assert(t:get_method(name),"Missing method "..name) end
    local function td(name) return assert(sdk.find_type_definition(name),"Missing type "..name) end
    local function desired()
        if stopped or cfg.enabled~=true or cfg.disable_scenery_fade~=true then return 0 end
        return cfg.scenery_fade_extra==true and 2 or 1
    end
    local function install()
        assert(thread and thread.get_hook_storage,"Requires REFramework hook storage")
        local controller=td("snow.stage.StageObjectDissolveController")
        local data_type=td("snow.stage.StageObjectDissolveData")
        local manager=td("snow.stage.StageObjectDissolveManager")
        local controllers=td("System.Collections.Generic.List`1<snow.stage.StageObjectDissolveController>")
        local array=td("System.Array")
        local setting=field(controller,"_SettingData")
        local distance=field(data_type,"_DitherDistance")
        local maximum=field(data_type,"_EnemyCheckMaxDitherDistance")
        local enemy=field(data_type,"_DitherEnemyDistance")
        field(controller,"_DitherDistanceSq")
        field(controller,"_EnemyCheckMaxDitherDistanceSq")
        field(controller,"_DitherEnemyDistanceSq")
        local list=field(manager,"_DissolveControllerList")
        local count,item=method(controllers,"get_Count()"),method(controllers,"get_Item(System.Int32)")
        local length,element=method(array,"get_Length()"),method(array,"GetValue(System.Int32)")
        local current_scene=method(td("via.SceneManager"),"get_CurrentScene()")
        local find=method(td("via.Scene"),"findComponents(System.Type)")
        local valid=method(td("via.Component"),"get_Valid()")
        local start=method(controller,"start()")
        local runtime_type=assert(manager:get_runtime_type(),"Missing manager runtime type")
        assert(current_scene:is_static(),"Current scene getter is not static")
        local function typed(object,t) return object and get_type(object)==t end
        local function square(value)
            assert(finite(value),"Scenery dissolve distance is not finite")
            local result=value*value
            assert(finite(result) and result<=3.4028234663852886e38,"Scenery dissolve distance overflows a float")
            return result+0.0
        end
        local function write(object,a,b,c)
            set_field(object,"_DitherDistanceSq",a)
            set_field(object,"_EnemyCheckMaxDitherDistanceSq",b)
            set_field(object,"_DitherEnemyDistanceSq",c)
        end
        local function update(object,active)
            if not typed(object,controller) or not valid:call(object) then return end
            local data=setting:get_data(object)
            assert(typed(data,data_type),"Scenery dissolve controller has no valid setting data")
            -- start() squares these shared settings. Read them again when restoring;
            -- no original-value records or writes to the shared UserData are needed.
            local a,b,c=square(distance:get_data(data)),square(maximum:get_data(data)),square(enemy:get_data(data))
            if active>0 then
                -- Retain the combat camera radius only when situational fades are allowed.
                local maximum_sq=active==2 and 0.0 or b
                local ok,err=pcall(write,object,0.0,maximum_sq,0.0)
                if not ok then
                    local restored,restore_error=pcall(write,object,a,b,c)
                    error(tostring(err)..(restored and "" or "; restore failed: "..tostring(restore_error)),0)
                end
                info.applied=info.applied+1
            else
                write(object,a,b,c)
                info.restored=info.restored+1
            end
        end
        local function protected_update(object,active)
            local ok,err=pcall(update,object,active)
            if not ok then problem(active>0 and "Apply scenery dissolve thresholds" or "Restore scenery dissolve thresholds",err) end
            return ok
        end
        local function checked_count(value,limit)
            assert(finite(value) and value>=0 and value<=limit and value%1==0,"Invalid scenery dissolve inventory length")
            return math.tointeger(value)
        end
        local function inventory(active)
            local scene=current_scene:call(nil)
            if not scene then return end
            -- Managers are scene components. Query them only for a state change;
            -- controller.start covers objects created after the sweep.
            local found=find:call(scene,runtime_type)
            if not found then return end
            assert(get_type(found):is_a(array),"Scenery dissolve inventory is not an array")
            for i=0,checked_count(length:call(found),4096)-1 do
                local owner=element:call(found,i)
                if typed(owner,manager) and valid:call(owner) then
                    local entries=list:get_data(owner)
                    if entries then
                        assert(typed(entries,controllers),"Scenery dissolve list has an unexpected type")
                        for j=0,checked_count(count:call(entries),65536)-1 do
                            local object=item:call(entries,j)
                            if object then
                                info.last_sweep_controllers=info.last_sweep_controllers+1
                                protected_update(object,active)
                            end
                        end
                    end
                end
            end
        end
        local function sweep(active)
            info.sweeps=info.sweeps+1;info.last_sweep_controllers=0
            local began=os.clock()
            local ok,err=pcall(inventory,active)
            info.last_sweep_ms=(os.clock()-began)*1000
            if not ok then problem("Scan scenery dissolve controllers",err) end
        end
        local key="rise_rehydrated_stage_dissolve_start"
        local function capture(args,storage)
            local object=sdk.to_managed_object(args[2])
            if typed(object,controller) then storage[key]=object end
        end
        sdk.hook(start,function(args)
            local storage=thread.get_hook_storage();storage[key]=nil
            if desired()==0 then return end
            local ok,err=pcall(capture,args,storage)
            if not ok then problem("Read scenery dissolve controller",err) end
        end,function(retval)
            local storage=thread.get_hook_storage()
            local object=storage[key];storage[key]=nil
            local active=desired()
            if object and active>0 then protected_update(object,active) end
            return retval
        end)
        function api.tick()
            local active=desired()
            if active~=last_desired then
                last_desired=active
                sweep(active)
            end
        end
        function api.reset()
            stopped=true;last_desired=0
            sweep(0)
        end
        api.available=true;info.available=true
    end
    local ok,err=pcall(install)
    if not ok then problem("Install scenery dissolve thresholds",err) end
    return api
end
