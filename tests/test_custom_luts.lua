-- Validate generated TEX fixtures without creating native resources.

-- Test helpers --------------------------------------------------------------
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/custom_luts.lua"))()
local settings=require("RiseRehydrated/settings")
local fixture_file=assert(io.open("tests/fixtures/Identity32.tex.28","rb"))
local fixture=assert(fixture_file:read("*a"));fixture_file:close()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS custom LUT: "..name) end
local function boot(options)
    options=options or {}
    local h={scans=0,opens=0,reads=0,closes=0,files=options.files or {"STM\\rise_rehydrated\\custom_lut\\Look.tex.28"}}
    local original_io,original_fs=io,fs
    fs={glob=function(filter,modifier)
        assert(modifier=="$natives" and type(filter)=="string")
        h.scans=h.scans+1
        if options.scan_error then error("injected scan failure") end
        return h.files
    end}
    io={open=function(path,mode)
        assert(path:match("^%$natives/STM/rise_rehydrated/custom_lut/.+%.tex%.28$") and mode=="rb")
        h.opens=h.opens+1
        if options.open_error then error("injected open failure") end
        if options.missing then return nil end
        local bytes=options.bytes or fixture;local pos=0
        return {read=function(_,n)
            h.reads=h.reads+1
            if options.read_error then error("injected read failure") end
            local value=bytes:sub(pos+1,pos+n);pos=pos+#value;return #value>0 and value or nil
        end,seek=function(_,whence,offset)
            if options.seek_error then error("injected seek failure") end
            if whence=="end" then pos=#bytes+(offset or 0) else assert(whence=="set");pos=offset end
            return pos
        end,close=function()
            h.closes=h.closes+1
            if options.close_error then error("injected close failure") end
        end}
    end}
    if options.no_fs then fs=nil end
    if options.no_io then io=nil end
    h.api=factory();io,fs=original_io,original_fs
    return h
end
local function choice(path) return assert(settings.lut_replacement("custom:"..(path or "look.tex"))) end

-- Behavior checks -----------------------------------------------------------
test("construction and refresh requests have no filesystem side effects",function()
    local h=boot();h.api.request_refresh()
    assert(h.scans==0 and h.opens==0 and not h.api.info.scanned)
    assert(h.api.tick() and h.scans==1 and h.opens==0)
    for _=1,100 do assert(not h.api.tick()) end
    assert(h.scans==1 and h.opens==0)
end)
test("discovery is sorted, deduplicated, scoped and independent of filename case",function()
    local h=boot({files={"STM/rise_rehydrated/custom_lut/Zulu.tex.28","STM/rise_rehydrated/custom_lut/Day/Amber.tex.28",
        "STM\\rise_rehydrated\\custom_lut\\Zulu.tex.28","STM/rise_rehydrated/custom_lut/Identity.TEX.28",
        "STM/rise_rehydrated/lut/ColorBoost_010.tex.28","STM/another_mod/custom_lut/Look.tex.28",
        "STM/rise_rehydrated/custom_lut/../outside.tex.28","STM/rise_rehydrated/custom_lut/Wrong.tex.30",
        "STM/rise_rehydrated/custom_lut/Preview.png","C:/other/Look.tex.28",false}})
    h.api.tick();local entries=h.api.info.entries
    assert(#entries==3 and entries[1].id=="custom:day/amber.tex" and entries[2].id=="custom:identity.tex")
    assert(entries[1].label=="Custom - Day/Amber" and entries[3].label=="Custom - Zulu")
    assert(h.opens==0,"unused custom files must not be read during discovery")
end)
test("requested LUTs validate once and close the real-format payload",function()
    local h=boot();h.api.tick();assert(h.api.validate(choice()))
    for _=1,100 do assert(h.api.validate(choice())) end
    assert(h.opens==1 and h.closes==1 and h.reads==2)
end)
test("missing discovered choices never open a guessed path",function()
    local h=boot({files={}});h.api.tick()
    local valid,err=h.api.validate(choice("absent.tex"));assert(not valid and err:find("not found",1,true))
    assert(h.opens==0)
end)
test("wrong header, TEX version, payload length and alpha fail before native loading",function()
    local invalid={"BAD!"..fixture:sub(5),fixture:sub(1,4).."\x1d"..fixture:sub(6),
        fixture:sub(1,-2),fixture.."x",fixture:sub(1,59).."\0"..fixture:sub(61)}
    for _,bytes in ipairs(invalid) do
        local h=boot({bytes=bytes});h.api.tick();local valid,err=h.api.validate(choice())
        assert(not valid and type(err)=="string" and h.closes==1)
        h.api.validate(choice());assert(h.opens==1)
    end
end)
test("all IO failures are contained and opened handles are always closed",function()
    for _,failure in ipairs({"missing","open_error","read_error","seek_error","close_error","no_io"}) do
        local h=boot({[failure]=true});h.api.tick();local valid,err=h.api.validate(choice())
        assert(not valid and type(err)=="string")
        if failure=="read_error" or failure=="seek_error" or failure=="close_error" then assert(h.closes==1) end
        local opens=h.opens;h.api.validate(choice());assert(h.opens==opens)
    end
end)
test("failed scans keep history and retry only when requested",function()
    local options={};local h=boot(options);h.api.tick();local entries=h.api.info.entries
    options.scan_error=true;h.api.request_refresh();assert(not h.api.tick())
    assert(h.api.info.entries==entries and h.api.info.error)
    for _=1,30 do h.api.tick() end
    assert(h.scans==2)
    options.scan_error=false;h.api.request_refresh();assert(h.api.tick() and h.scans==3 and not h.api.info.error)
end)
test("manual refresh picks up additions and removes validation caches",function()
    local h=boot();h.api.tick();assert(h.api.validate(choice()))
    h.files={"STM/rise_rehydrated/custom_lut/Added.tex.28"};h.api.request_refresh();h.api.tick()
    assert(h.api.info.revision==2 and #h.api.info.entries==1 and h.api.info.entries[1].id=="custom:added.tex")
    assert(not h.api.validate(choice()))
    assert(h.api.validate(choice("added.tex")) and h.opens==2)
end)
test("unsupported discovery is contained and does not scan repeatedly",function()
    local h=boot({no_fs=true});assert(not h.api.info.available)
    assert(not h.api.tick() and h.api.info.error)
    for _=1,30 do assert(not h.api.tick()) end
    assert(h.scans==0 and h.opens==0)
end)
print(count.." custom LUT tests passed")
