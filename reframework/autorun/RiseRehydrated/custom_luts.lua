local settings=require("RiseRehydrated/settings")
-- Check the TEX format before loading the texture into the engine.
local HEADER="\x54\x45\x58\x00\x1c\x00\x00\x00\x20\x00\x20\x00\x20\x00\x01\x10\x1d\x00\x00\x00\xff\xff\xff\xff\x00\x00\x00\x00\x00\x08\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x38\x00\x00\x00\x00\x00\x00\x00\x80\x00\x00\x00\x00\x10\x00\x00"
-- fs.glob matches the complete path relative to natives.
local FILTER=[[.*[\\/][cC][uU][sS][tT][oO][mM]_[lL][uU][tT][\\/].*]]

return function()
    local glob=fs and fs.glob
    local open=io and io.open
    local api={info={entries={},revision=0,scanned=false,available=glob~=nil and open~=nil}}
    local queued=true
    local by_id,validated={},{}

    -- Library discovery -----------------------------------------------------
    function api.request_refresh() queued=true end

    function api.tick()
        if not queued then return false end
        queued=false
        if not glob then
            api.info.error="Custom LUTs need a newer REFramework build. Update REFramework to use them."
            return false
        end
        local ok,files=pcall(glob,FILTER,"$natives")
        if not ok or type(files)~="table" then
            api.info.error="Could not scan the custom LUT folder. "..tostring(files)
            return false -- Keep the last successful list; retry only on request.
        end
        local next_ids,entries={},{}
        for _,file in ipairs(files) do
            if type(file)=="string" then
                local normalized=file:gsub("\\","/"):lower()
                local prefix="stm/"..settings.custom_lut_root
                if normalized:sub(1,#prefix)==prefix and normalized:match("%.tex%.28$") then
                    local relative=normalized:sub(#prefix+1,-4)
                    local id=settings.custom_lut_id("custom:"..relative)
                    if id and not next_ids[id] then
                        local entry=settings.lut_replacement(id)
                        -- Keep the filename's original spelling for display; use normalized paths as IDs.
                        entry.label="Custom - "..file:gsub("\\","/"):sub(#prefix+1,-8):gsub("#","")
                        next_ids[id]=entry;entries[#entries+1]=entry
                    end
                end
            end
        end
        table.sort(entries,function(a,b) return a.id<b.id end)
        by_id=next_ids;validated={}
        api.info.entries=entries;api.info.scanned=true;api.info.error=nil
        api.info.revision=api.info.revision+1
        return true
    end

    -- Container validation --------------------------------------------------
    function api.validate(replacement)
        -- Cache failed checks too; refreshing the library clears these results.
        local cached=validated[replacement.id]
        if cached then return cached.valid,cached.error end
        local valid,err=false
        if not open then
            err="Custom LUTs need a newer REFramework build. Update REFramework to use them."
        elseif api.info.scanned and not by_id[replacement.id] then
            err="Custom LUT file was not found in natives/STM/"..settings.custom_lut_root
        else
            local ok,file=pcall(open,"$natives/STM/"..replacement.path..".28","rb")
            if not ok or not file then err="Custom LUT file is missing or unreadable."
            else
                local checked,problem=pcall(function()
                    if file:read(56)~=HEADER then error("Unsupported LUT format. Export as Monster Hunter Rise in ReShade LUT Baker.",0) end
                    if file:seek("end")~=131128 then error("Invalid LUT file length. Expected a complete 32 x 32 x 32 export.",0) end
                    if file:seek("set",56)~=56 then error("Could not read the LUT payload.",0) end
                    local payload=file:read(131072)
                    if type(payload)~="string" or #payload~=131072 then error("LUT payload is incomplete.",0) end
                    for i=4,#payload,4 do
                        if payload:byte(i)~=255 then error("Unsupported LUT alpha. Use an opaque export from ReShade LUT Baker.",0) end
                    end
                end)
                local closed=pcall(function() file:close() end)
                valid=checked and closed
                if not valid then err=checked and "Could not close the LUT file." or tostring(problem) end
            end
        end
        validated[replacement.id]={valid=valid,error=err}
        return valid,err
    end

    return api
end
