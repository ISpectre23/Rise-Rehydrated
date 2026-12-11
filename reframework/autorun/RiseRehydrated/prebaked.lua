-- Prebaked shadow resource ownership ---------------------------------------
local managed=require("RiseRehydrated/managed")
local get_type,read_qword=managed.get_type_definition,managed.read_qword
return function(status,fail,discovery)
    local info={lights=0};status.prebaked=info
    local function method(t,name) return t and t:get_method(name) end
    local light=sdk.find_type_definition("via.render.DirectionalLight")
    local holder=sdk.find_type_definition("via.ResourceHolder")
    local tree=sdk.find_type_definition("via.render.SparseShadowTreeHolder")
    local get=method(light,"get_BakedShadowMap()")
    local set=method(light,"set_BakedShadowMap(via.render.SparseShadowTreeHolder)")
    local api={available=discovery and holder~=nil and tree~=nil and get~=nil and set~=nil
        and holder:get_size()==24 and tree:get_size()==24}
    local records,errors={},{}
    local collect_unbound=false
    local function refresh_error() local _,err=next(errors);info.error=err end
    local function guarded(id,fn,...)
        local ok,err=pcall(fn,...)
        if ok then errors[id]=nil
        else errors[id]=tostring(err);fail("Prebaked scenery shadows",err) end
        return ok
    end
    local function resource_id(value)
        if not value then return 0 end
        if not get_type(value):is_a(tree) then error("Unexpected prebaked shadow holder type") end
        -- The supported holder layout stores Resource* after its 16-byte header.
        local id=read_qword(value,16)
        if type(id)~="number" or id<0 or id%1~=0 then error("Invalid prebaked shadow resource pointer") end
        return id
    end
    local function forget(id,entry,returned)
        if entry.holder and not returned then collect_unbound=true end
        entry.holder=nil
        records[id]=nil;errors[id]=nil
    end
    local function same(entry,light,scene)
        return not entry.retired and light and entry.scene==scene and entry.object==light.object
            and entry.anchor==light.anchor and entry.list==light.list
    end
    local function retire(id,entry)
        -- A missing light or a new list entry cannot inherit an old resource.
        entry.retired=true;entry.object=nil;entry.anchor=nil;entry.list=nil
        forget(id,entry)
    end
    local function update(light,scene,enabled)
        local id=light.id
        local entry=records[id]
        if entry and entry.retired then return end
        local value=get:call(light.object)
        local current=resource_id(value)
        if not enabled then
            if entry then
                -- Restore only our empty binding; preserve resources assigned by the game.
                if current==0 then
                    set:call(light.object,entry.holder)
                    if resource_id(get:call(light.object))~=entry.resource then error("Prebaked shadow restoration was rejected. Disable the option and retry; restart the game if restoration keeps failing.") end
                    current=entry.resource
                end
                forget(id,entry,current==entry.resource)
            end
            return
        end
        if current==0 then return end
        if not entry or current~=entry.resource then
            if entry then forget(id,entry) end
            -- The getter creates this holder. Pin it before detaching its resource.
            value:add_ref()
            entry={object=light.object,anchor=light.anchor,list=light.list,scene=scene,
                holder=value,resource=current}
            records[id]=entry
        end
        -- Record ownership before calling a setter that may fail after writing.
        set:call(light.object,nil)
        if resource_id(get:call(light.object))~=0 then error("Prebaked shadow removal was rejected. Disable the option to restore its captured resource.") end
    end

    -- Only fresh, complete main-light inventories may authorize resource writes.
    function api.sync(found,scene,enabled)
        if not api.available then return end
        if not enabled and not next(records) then
            for id in pairs(errors) do errors[id]=nil end
            info.lights=0;refresh_error();return
        end
        local present={}
        for _,light in ipairs(found) do present[light.id]=light end
        for id,entry in pairs(records) do
            if not same(entry,present[id],scene) then guarded(id,retire,id,entry) end
        end
        for _,light in ipairs(found) do
            local entry=records[light.id]
            if (enabled or entry) and not (entry and entry.retired) then guarded(light.id,update,light,scene,enabled) end
        end
        if collect_unbound then
            collect_unbound=false
            -- An old wrapper may be the last owner of a resource no light uses.
            collectgarbage("collect")
        end
        if not enabled and not next(records) then
            for id in pairs(errors) do errors[id]=nil end
        end
        info.lights=enabled and #found or 0
        refresh_error()
    end
    function api.failed(err)
        errors.discovery=tostring(err);refresh_error()
    end
    function api.discovered() errors.discovery=nil;refresh_error() end
    function api.pending() return next(records)~=nil end
    return api
end
