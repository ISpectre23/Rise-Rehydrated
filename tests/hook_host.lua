-- Model ScriptRunner's frame callbacks followed by its hook-installation flush.
return function(h)
    package.loaded["RiseRehydrated/hooks"]=nil
    local pending,frames={},{}
    local stop={}
    h.auto_step=true;h.registrations=0
    re={CallbackNextAction={STOP=stop},on_frame=function(fn)
        if h.fail_schedule then error("frame registration failed") end
        frames[#frames+1]=fn
    end}
    function h.queue_hook(key,pre,post)
        h.registrations=h.registrations+1
        if h.fail_hook==key or h.fail_registration==h.registrations then error("hook registration failed") end
        pending[#pending+1]={key=key,pre=pre,post=post}
    end
    function h.frame()
        local keep={}
        for _,fn in ipairs(frames) do if fn()~=stop then keep[#keep+1]=fn end end
        frames=keep
        for _,entry in ipairs(pending) do h.hooks[entry.key]={pre=entry.pre,post=entry.post} end
        pending={}
    end
    function h.pending_count() return #pending end
    function h.frame_callbacks() return #frames end
    function h.sync(key)
        if not h.auto_step or h.hooks[key] then return end
        h.api.tick()
        if #pending>0 or #frames>0 then h.frame();h.frame();h.api.tick() end
    end
    function h.wrap_tick()
        local tick=h.api.tick;h.raw_tick=tick
        h.api.tick=function()
            tick()
            if h.auto_step and #pending>0 then h.frame();h.frame();tick() end
        end
    end
end
