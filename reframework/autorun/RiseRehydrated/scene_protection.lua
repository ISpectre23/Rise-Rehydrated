-- Scene protection ----------------------------------------------------------
return function(cfg,fail)
    local api={available=true}
    local instance_field,status_field,title,known,playing
    local ready=false
    local function report(err)
        api.error=tostring(err)
        fail("Exposure protection",api.error)
    end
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
        local events=sdk.find_type_definition("snow.eventcut.EventManager")
        playing=events and events:get_method("get_Playing()")
        if not playing or not playing:is_static() then error("Rise cutscene playback API unavailable") end
        ready=title~=nil
    end)
    if not ok then report(err) end
    -- Read the current game manager each time; loading screens can replace it.
    function api.gameplay_allowed()
        if not ready then return false,api.error end
        local read,value=pcall(function()
            local manager=instance_field:get_data(nil)
            local state=manager and status_field:get_data(manager)
            -- Unknown states suspend protected overrides.
            if type(state)~="number" or not known[state] or state==title then return false end
            -- Check playback at application time so cuts and skips need no polling delay.
            local active=playing:call(nil)
            if type(active)~="boolean" then error("Rise cutscene playback status is not a boolean") end
            return not active
        end)
        if not read then report(value);return false,api.error end
        api.error=nil
        return value==true
    end
    function api.allowed()
        if not cfg.enabled or not cfg.custom_ev or cfg.disable_tonemapping then return false end
        if not cfg.preserve_cinematic_exposure then return true end
        return api.gameplay_allowed()
    end
    return api
end
