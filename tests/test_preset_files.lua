local files=require("RiseRehydrated/preset_files")
local settings=require("RiseRehydrated/settings")

local function test(name,fn) fn();print("PASS shared presets: "..name) end
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

test("filenames are safe on Windows and usable as relative data paths",function()
    assert(files.filename('A<>:"/\\|?*\nB.  ')=="A__________B.json")
    for _,name in ipairs({"con","PRN.backup","Aux","NuL","COM1","lpt9"}) do
        assert(files.filename(name)=="_"..name..".json",name)
    end
    assert(files.filename(" .. ")=="Custom preset.json")
    assert(files.filename(" . ")=="Custom preset.json")
    assert(files.filename("Niebla 妙")=="Niebla 妙.json")
    local dotted=files.filename("My..Look")
    assert(not dotted:find("..",1,true) and files.path(dotted))
    assert(files.path("safe.JSON")=="RiseRehydrated/shared_presets/safe.JSON")
    for _,name in ipairs({"../a.json","a..b.json","nested/a.json","nested\\a.json","C:a.json","a.txt"}) do
        assert(files.path(name)==nil,name)
    end
end)

test("export round trip preserves visual settings and drops camera fields",function()
    local input=settings.sanitize({custom_ev=true,ev=2,custom_fov=true,fov_global=72})
    local payload=files.payload({name=" Mist ",settings=input},"1.3.0-preview.13")
    assert(payload.format=="RiseRehydrated.preset" and payload.format_version==1 and payload.mod_version=="1.3.0-preview.13")
    assert(payload.name=="Mist" and payload.settings.custom_fov==nil and payload.settings.fov_global==nil)
    local result=files.read("Mist.json",function() return payload end)
    assert(equal(result.settings,settings.preset_snapshot(input)))
    payload.settings={custom_ev=true,ev=2,custom_fov=true,unknown=true}
    result=files.read("Mist.json",function() return payload end)
    assert(result.settings.ev==2 and result.settings.unknown==nil and result.settings.custom_fov==nil)
    assert(result.settings.gamma==settings.defaults().gamma)
end)

test("discovery is bounded sorted and limited to direct JSON children",function()
    local prefix="RiseRehydrated\\shared_presets\\"
    local paths={prefix.."nested\\x.json",prefix.."../x.json",prefix.."note.txt"}
    for i=205,1,-1 do paths[#paths+1]=prefix..("%03d.JSON"):format(i) end
    paths[#paths+1]=prefix.."001.JSON"
    local calls=0
    local valid,invalid=files.list(function(_,modifier) assert(modifier==nil);return paths end,function(path)
        calls=calls+1
        if path:find("002",1,true) then return {format="foreign"} end
        return files.payload({name="Mist",settings={}},"")
    end)
    assert(calls==200 and #valid==199 and #invalid==1)
    assert(valid[1].label=="Mist (001.JSON)" and valid[199].file=="200.JSON")
    assert(invalid[1]=="002.JSON: not a Rise Rehydrated preset")
end)


test("shared file labels remove ImGui markers without changing import paths",function()
    local name="A##B.json"
    local path="RiseRehydrated/shared_presets/"..name
    local raw_name=string.rep("A",16).."##"..string.rep("B",20)
    local function load(requested)
        assert(requested==path)
        return {format="RiseRehydrated.preset",format_version=1,name=raw_name,settings={}}
    end
    local valid=files.list(function() return {path} end,load)
    local cleaned=string.rep("A",16)..string.rep("B",16)
    assert(valid[1].file==name and valid[1].label==cleaned.." (AB.json)")
    assert(files.read(valid[1].file,load).name==cleaned)
end)

test("preset validation reports the rejection reason",function()
    local function read(value) return select(2,files.read("Read.json",function() return value end)) end
    assert(read({format="RiseRehydrated.preset",format_version=2,settings={}})=="made with a newer version of Rise Rehydrated")
    assert(read({format="RiseRehydrated.preset",format_version=1,settings=false})=="not a Rise Rehydrated preset")
    assert(read({format="RiseRehydrated.preset",settings={}})=="not a Rise Rehydrated preset")
    assert(read({format="RiseRehydrated.preset",format_version=0,settings={}})=="not a Rise Rehydrated preset")
    assert(read(nil)=="could not be read")
    local _,reason=files.read("Read.json",function() error("Invalid JSON") end)
    assert(reason=="could not be read")
end)

test("missing custom LUTs are deduplicated and library refresh clears warnings",function()
    local payload=files.payload({name="Grade",settings={lut_custom="custom:author/grade.tex",
        lut_rules={["stage/m01/other/test.tex"]="custom:another.tex",["stage/m05/other/test.tex"]="custom:author/grade.tex"}}},"")
    local slot=files.read("Grade.json",function() return payload end)
    assert(slot.settings.lut_custom=="custom:author/grade.tex")
    assert(slot.settings.lut_rules["stage/m01/other/test.tex"]=="custom:another.tex")
    local missing=files.missing_luts(slot.settings,{})
    assert(#missing==2 and missing[1]=="custom_lut\\another.tex.28" and missing[2]=="custom_lut\\author\\grade.tex.28")
    assert(#files.missing_luts(slot.settings,{{id="custom:author/grade.tex"},{id="custom:another.tex"}})==0)
end)
