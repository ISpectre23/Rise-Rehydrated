-- Saved-data helpers --------------------------------------------------------
local M={}
local files={
    config={current="RiseRehydrated/settings.json",legacy="RiseRehydrated.json",label="config"},
    presets={current="RiseRehydrated/presets.json",legacy="RiseRehydrated_Presets.json",label="presets"},
    catalog={current="RiseRehydrated/lut_catalog.json",legacy="RiseRehydrated_LUTCatalog.json",label="LUT catalog"},
    areas={current="RiseRehydrated/areas.json",legacy="RiseRehydrated_Areas.json",label="area history"},
}

local function exists(path)
    if io and type(io.open)=="function" then
        local ok,file,problem,code=pcall(io.open,path,"rb")
        if ok and file then
            local closed,err=pcall(function() file:close() end)
            if not closed then return nil,err end
            return true
        end
        if ok and code==2 then return false end -- ENOENT: file not found.
        if ok and code~=nil then return nil,problem end
    end
    -- Some wrappers omit io.open's error code; use fs.glob to confirm absence.
    if not fs or type(fs.glob)~="function" then return nil,"Update REFramework to a newer build." end
    local filter=path:gsub("%a",function(c) return "["..c:lower()..c:upper().."]" end)
        :gsub("%.","\\."):gsub("/","[\\\\/]")
    local ok,matches=pcall(fs.glob,"^"..filter.."$")
    if ok and type(matches)=="table" then return next(matches)~=nil end
    return nil,ok and "The file inventory could not be read." or matches
end

local function equal(a,b)
    -- Empty collections decode to nil even when nested inside a settings object.
    if type(a)=="table" and next(a)==nil and b==nil then return true end
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for key,value in pairs(a) do if not equal(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end

-- Startup import ------------------------------------------------------------
function M.load(key,clean,fail,serialize)
    local spec=assert(files[key],"Unknown saved-data key")
    local ok,loaded=pcall(json.load_file,spec.current)
    if not ok then fail("Load "..spec.label,loaded);return clean(nil) end
    if loaded~=nil then return clean(loaded) end

    -- Missing, null and malformed JSON all decode to nil.
    -- Do not replace existing empty or damaged files with older settings.
    local present,problem=exists(spec.current)
    if present==nil then
        fail("Load "..spec.label,"Could not check "..spec.current..". Old data was not imported. "..tostring(problem))
        return clean(nil)
    end
    if present then return clean(nil) end

    ok,loaded=pcall(json.load_file,spec.legacy)
    if not ok then fail("Load old "..spec.label,loaded);return clean(nil) end
    if type(loaded)~="table" then return clean(nil) end
    local value=clean(loaded)
    local payload=serialize and serialize(value) or value
    -- Reload the file to confirm its values were saved, even if dump_file returned success.
    local saved,result=pcall(json.dump_file,spec.current,payload)
    if saved and result~=false then
        local checked,written=pcall(json.load_file,spec.current)
        saved=checked and equal(payload,written)
        if not saved then result="The new file did not reload with the imported values." end
    else saved=false end
    if not saved then
        fail("Import "..spec.label,"Old data is active for this session but could not be saved to "..spec.current
            ..". The original "..spec.legacy.." is unchanged. Check the REFramework log. "..tostring(result))
    elseif log and type(log.info)=="function" then
        log.info("[Rise Rehydrated] Imported "..spec.legacy.." into "..spec.current.."; original file retained.")
    end
    return value
end
-- Delayed writes ------------------------------------------------------------
function M.deferred(write,clock)
    clock=clock or os.clock
    local pending,deadline,previous=false,nil,nil
    local invalid_frames,invalid_limit,delay=0,21,.35
    local function time()
        local ok,now=pcall(clock)
        if ok and type(now)=="number" and now==now and now>=0 and now<math.huge then return now end
    end
    local function schedule(seconds)
        delay=seconds
        local now=time()
        deadline=now and now+seconds or nil;previous=now
        invalid_frames=0;invalid_limit=math.max(1,math.ceil(seconds*60))
    end
    local function attempt()
        local ok,result=pcall(write)
        if ok and result==true then pending=false;deadline=nil;return true end
        pending=true;schedule(1)
        if not ok then return false,result end
        return false
    end
    local api={}
    function api.mark() pending=true;schedule(.35) end
    function api.pending() return pending end
    function api.flush(force)
        if pending or force then return attempt() end
        return true
    end
    function api.tick()
        if not pending then return false end
        local now=time()
        if now then
            if not deadline or (previous and now<previous) then deadline=now+delay end
            previous=now;invalid_frames=0
            if now>=deadline then return attempt() end
        else
            previous=nil;deadline=nil;invalid_frames=invalid_frames+1
            if invalid_frames>=invalid_limit then return attempt() end
        end
        return false
    end
    return api
end
return M
