-- Pure path/history behavior; the catalog never loads or retains game resources.

-- Test helpers --------------------------------------------------------------
local module=assert(loadfile("reframework/autorun/RiseRehydrated/lut_catalog.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS LUT catalog: "..name) end
local function boot(input,options)
    options=options or {}
    local h={writes=0,failures={}}
    json={load_file=function(path)
        if path=="RiseRehydrated_LUTCatalog.json" then return options.legacy end
        assert(path=="RiseRehydrated/lut_catalog.json")
        if options.load_error then error("bad JSON") end
        return h.saved or input
    end,dump_file=function(path,data)
        assert(path=="RiseRehydrated/lut_catalog.json");h.writes=h.writes+1
        if options.save_error then error("write failed") end
        if options.save_false then return false end
        h.saved=data;return true
    end}
    h.api=module(function(key,err) h.failures[#h.failures+1]=key..": "..tostring(err) end)
    return h
end

-- Behavior checks -----------------------------------------------------------
test("discoveries deduplicate paths, remember every slot and classify names",function()
    local h=boot()
    h.api.observe("cube0","STAGE\\M31\\other\\LUT\\m31_EventNight_ColorCube_00.tex.28")
    h.api.observe("cube2","stage/m31/other/lut/m31_eventnight_colorcube_00.tex")
    h.api.observe("cube0","stage/m31/other/lut/m31_eventnight_colorcube_00.tex")
    h.api.observe("cube1","stage/m32/other/LUT/Storm_ColorCube_01.tex")
    h.api.observe("cube2","stage/v01/a02/other/LUT/v01_Day.tex")
    h.api.observe("cube0","stage/common/tent/colorcube.tex")
    h.api.observe("cube1","systems/rendering/ColorCubeLinear.tex")
    local found=h.api.entries();assert(#found==5)
    local bypath={};for _,entry in ipairs(found) do bypath[entry.path]=entry end
    local event=bypath["stage/m31/other/lut/m31_eventnight_colorcube_00.tex"]
    assert(event.group=="Map m31" and event.variant=="Event / Night" and event.slots.cube0 and event.slots.cube2)
    assert(bypath["stage/m32/other/lut/storm_colorcube_01.tex"].variant=="Special")
    assert(bypath["stage/v01/a02/other/lut/v01_day.tex"].group=="Village v01 / a02")
    assert(bypath["stage/common/tent/colorcube.tex"].group=="Shared scenery")
    assert(found[1].group=="Map m31" and found[5].group=="Village v01 / a02")
end)
test("invalid paths, empty holders and invalid slot indices cannot pollute history",function()
    local h=boot()
    for _,path in ipairs({"Unknown","nil","../bad.tex","/bad.tex","a.txt"}) do h.api.observe("cube0",path) end
    for _,key in ipairs({"cube3","element0","element511","element512","element01","bad"}) do h.api.observe(key,"stage/m31/day.tex") end
    assert(#h.api.entries()==0);h.api.save();assert(h.writes==0)
end)
test("history survives disk reload and merges normalized duplicate resource paths",function()
    local h=boot({["STAGE/M31/Day.tex.28"]={cube0=true,bad=true},["stage/m31/day.tex"]={cube1=true},
        ["stage/m31/invalid.tex"]={cube1=false},["../bad.tex"]={cube0=true}})
    local entries=h.api.entries();assert(#entries==1 and entries[1].slots.cube0 and entries[1].slots.cube1)
    assert(entries[1].slots.bad==nil)
    h.api.observe("cube2","stage/m31/night.tex");h.api.save();assert(h.writes==1)
    local reloaded=boot(h.saved);assert(#reloaded.api.entries()==2)
    assert(reloaded.api.entries()[2].variant=="Night")
end)
test("unchanged observations do not save repeatedly and new entries save after 120 frames",function()
    local h=boot();h.api.observe("cube0","stage/m31/day.tex")
    for _=1,119 do h.api.tick() end;assert(h.writes==0)
    h.api.tick();assert(h.writes==1)
    h.api.observe("cube0","stage/m31/day.tex");for _=1,240 do h.api.tick() end
    assert(h.writes==1)
    h.api.observe("cube1","stage/m31/day.tex");h.api.save();assert(h.writes==2 and h.saved["stage/m31/day.tex"].cube1)
end)
test("failed saves remain dirty and retry without losing observations",function()
    for _,failure in ipairs({"save_error","save_false"}) do
        local options={[failure]=true};local h=boot(nil,options)
        h.api.observe("cube0","stage/m31/day.tex");assert(h.api.save()==false and h.api.error)
        options[failure]=false;for _=1,120 do h.api.tick() end
        assert(h.writes==2 and h.saved["stage/m31/day.tex"].cube0 and h.api.error==nil)
    end
end)
test("bad JSON permits fresh discoveries and saving a valid catalog",function()
    local h=boot(nil,{load_error=true});assert(h.api.error and #h.failures==1)
    h.api.observe("cube0","stage/m31/day.tex");assert(h.api.save() and h.api.error==nil)
    assert(h.saved["stage/m31/day.tex"].cube0)
end)
test("catalog is bounded but existing paths can still gain slots",function()
    local h=boot()
    for i=1,513 do h.api.observe("cube0","stage/m31/lut/"..i..".tex") end
    assert(#h.api.entries()==512 and h.api.error)
    h.api.observe("cube1","stage/m31/lut/1.tex");h.api.save()
    assert(h.saved["stage/m31/lut/1.tex"].cube1 and h.saved["stage/m31/lut/513.tex"]==nil)
    local input={["ZZ.tex"]={cube0=true},["zz.tex"]={cube1=true}}
    for i=1,511 do input["stage/m31/lut/"..i..".tex"]={cube0=true} end
    local loaded=boot(input)
    assert(#loaded.api.entries()==512)
    local last=loaded.api.entries()[512];assert(last.path=="zz.tex" and last.slots.cube0 and last.slots.cube1)
end)
test("catalog snapshots do not alias loaded JSON or saved JSON tables",function()
    local input={["stage/m31/day.tex"]={cube0=true}};local h=boot(input)
    h.api.observe("cube1","stage/m31/day.tex");assert(input["stage/m31/day.tex"].cube1==nil)
    h.api.save();h.saved["stage/m31/day.tex"].cube0=nil
    assert(h.api.entries()[1].slots.cube0)
end)
test("old catalog imports normalized history and keeps existing slot observations",function()
    local old={["STAGE/M31/Night.tex.28"]={cube0=true,cube2=true,bad=true}}
    local h=boot(nil,{legacy=old});local entry=h.api.entries()[1]
    assert(entry.path=="stage/m31/night.tex" and entry.slots.cube0 and entry.slots.cube2 and not entry.slots.bad)
    assert(h.writes==1 and old["STAGE/M31/Night.tex.28"].bad==true)
    for _=1,240 do h.api.tick() end;assert(h.writes==1)
end)
test("current catalog is independent of a stale old catalog",function()
    local h=boot({["stage/m31/day.tex"]={cube1=true}},{legacy={["stage/m31/night.tex"]={cube0=true}}})
    assert(#h.api.entries()==1 and h.api.entries()[1].path=="stage/m31/day.tex" and h.writes==0)
end)
print(count.." LUT catalog tests passed")
