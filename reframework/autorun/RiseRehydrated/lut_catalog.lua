-- Catalog history -----------------------------------------------------------
return function(fail)
    local settings=require("RiseRehydrated/settings")
    local FILE="RiseRehydrated/lut_catalog.json"
    local MAX=512
    local api={available=true,error=nil}
    local entries,dirty,frames,cached={},false,0,nil
    local function variant(path)
        local file=path:match("([^/]+)$")
        local time=file:find("night",1,true) and "Night" or file:find("day",1,true) and "Day" or nil
        if file:find("event",1,true) then return "Event"..(time and " / "..time or "") end
        if file:find("storm",1,true) or file:find("climax",1,true) or file:find("classic",1,true) then
            return "Special"..(time and " / "..time or "")
        end
        return time or "Other"
    end
    local function group(path)
        local map=path:match("^stage/(m%d+)/")
        if map then return "Map "..map end
        local village,area=path:match("^stage/(v%d+)/(a%d+)/")
        if village then return "Village "..village.." / "..area end
        village=path:match("^stage/(v%d+)/")
        if village then return "Village "..village end
        if path:match("^stage/common/") then return "Shared scenery" end
        return "Other resources"
    end
    local function clean(input)
        local out,total={},0
        if type(input)~="table" then return out end
        -- Sort paths so the size limit keeps the same entries on every load.
        local keys={}
        for path in pairs(input) do if type(path)=="string" then keys[#keys+1]=path end end
        table.sort(keys)
        for _,raw in ipairs(keys) do
            local path=settings.lut_path(raw)
            local source=input[raw]
            if path and type(source)=="table" then
                local slots={}
                for key,value in pairs(source) do if settings.lut_slot_key(key) and value==true then slots[key]=true end end
                if next(slots) then
                    if out[path] then for key in pairs(slots) do out[path][key]=true end
                    elseif total<MAX then out[path]=slots;total=total+1 end
                end
            end
        end
        return out
    end
    entries=require("RiseRehydrated/persistence").load("catalog",clean,function(key,err)
        fail(key,err);api.error="The LUT catalog could not be loaded or saved. Check the REFramework log."
    end)

    -- Discovery and persistence ---------------------------------------------
    function api.observe(key,raw)
        local path=settings.lut_path(raw)
        if not path or not settings.lut_slot_key(key) then return end
        local slot=entries[path]
        if not slot then
            local size=0;for _ in pairs(entries) do size=size+1 end
            if size>=MAX then api.error="LUT catalog is full; existing choices remain available.";return end
            slot={};entries[path]=slot
        end
        if not slot[key] then slot[key]=true;dirty=true;cached=nil end
    end
    function api.entries()
        if not cached then
            cached={}
            for path,slots in pairs(entries) do
                local slot_copy={};for key in pairs(slots) do slot_copy[key]=true end
                cached[#cached+1]={path=path,label=path:match("([^/]+)$"),group=group(path),variant=variant(path),slots=slot_copy}
            end
            table.sort(cached,function(a,b)
                if a.group~=b.group then return a.group<b.group end
                if a.variant~=b.variant then return a.variant<b.variant end
                return a.path<b.path
            end)
        end
        return cached
    end
    function api.save()
        if not dirty then return true end
        local ok,result=pcall(json.dump_file,FILE,clean(entries))
        if not ok or result==false then
            fail("Save LUT catalog",result);api.error="Could not save the LUT catalog; retrying.";return false
        end
        dirty=false;frames=0;api.error=nil;return true
    end
    -- Batch observations so the scene hook does not write to disk.
    function api.tick()
        if dirty then frames=frames+1;if frames>=120 then frames=0;api.save() end end
    end
    return api
end
