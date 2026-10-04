-- Suspend Custom exposure during Rise's title flow without changing its saved EV.
-- Cache field definitions; resolve the current singleton instead of retaining it.
return function(cfg,fail)
    local api={available=false}
    local instance_field,status_field,title,known
    local ok,err=pcall(function()
        local manager=sdk.find_type_definition("snow.SnowGameManager")
        local enum=sdk.find_type_definition("snow.SnowGameManager.StatusType")
        if not manager or not enum then error("Rise game-state types unavailable") end
        local parent=manager:get_parent_type()
        instance_field=parent and parent:get_field("_Instance")
        status_field=manager:get_field("_CurrentStatus")
        if not instance_field or not status_field or not instance_field:is_static() then
            error("Rise game-state fields unavailable")
        end
        known={}
        for _,name in ipairs({"Title","Village","Quest","Result","NetworkError","GalleryEvent"}) do
            local field=enum:get_field(name)
            local value=field and field:get_data(nil)
            if type(value)~="number" or value%1~=0 then error("Rise game-state enum unavailable: "..name) end
            known[value]=true
            if name=="Title" then title=value end
        end
        api.available=title~=nil
    end)
    if not ok then
        api.available=false
        fail("Custom exposure", "Title detection unavailable: "..tostring(err))
    end
    function api.allowed()
        if not cfg.enabled or not cfg.custom_ev or cfg.disable_tonemapping or not api.available then return false end
        local read,value=pcall(function()
            local manager=instance_field:get_data(nil)
            return manager and status_field:get_data(manager)
        end)
        if not read then fail("Custom exposure",value);return false end
        -- Missing/unknown states during initialization leave the game's EV intact.
        return type(value)=="number" and known[value]==true and value~=title
    end
    return api
end
