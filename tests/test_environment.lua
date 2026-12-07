-- Test rule priority and location detection with a read-only mock game state.

-- Test helpers --------------------------------------------------------------
local settings=require("RiseRehydrated/settings")
local count=0
local function test(name,fn) fn();count=count+1;print("PASS environment: "..name) end
local function near(a,b) assert(math.abs(a-b)<1e-9,tostring(a).." ~= "..tostring(b)) end
local boot=require("tests/environment_host")

-- Behavior checks -----------------------------------------------------------
test("rules validate map namespaces, area bounds and exact canonical keys",function()
    for _,key in ipairs({"m31:*:day","v01:0:night","v02:2:day","m42_a:15:any"}) do assert(settings.environment_key(key)) end
    for _,key in ipairs({"m12:*:day","m99:*:any","v00:*:any","v03:*:any","m01:16:day","m01:03:night","m01:-1:any","m01:*:event","M01:*:day","v01:0.0:any","m01:*:day:extra"}) do
        assert(not settings.environment_key(key),key)
    end
end)
test("rule sanitation preserves explicit false and clamps every fog/exposure value",function()
    local cfg=settings.sanitize({environment_transition=50,environment_rules={
        ["m01:*:night"]={custom_ev=true,ev=99,fixed_exposure=false,custom_fog_density=false,fog_density=-1,
            custom_far_fog=true,far_fog_end=20000,far_fog_range=30000,custom_fog_color=true,fog_red=0/0,fog_green=-1,fog_blue=8},
        ["m01:3:any"]={enabled=false,custom_fog_opacity=true,fog_opacity=math.huge},
        ["m01:4:any"]={ev=1},["v01:1:day"]={custom_ev="yes"},["m99:*:any"]={custom_ev=true}}})
    local r=cfg.environment_rules["m01:*:night"]
    assert(cfg.environment_transition==30 and r.custom_fog_density==false and r.fixed_exposure==false)
    assert(r.ev==5 and r.fog_density==0 and r.far_fog_end==10000 and r.far_fog_range==10000)
    assert(r.fog_red==1 and r.fog_green==0 and r.fog_blue==1)
    assert(cfg.environment_rules["m01:3:any"].enabled==false and cfg.environment_rules["m01:3:any"].fog_opacity==1)
    assert(not cfg.environment_rules["m01:4:any"] and not cfg.environment_rules["v01:1:day"] and not cfg.environment_rules["m99:*:any"])
end)
test("each control resolves area+time, area, map+time, map, then global",function()
    local cfg=settings.sanitize({custom_ev=true,ev=-1,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=1,custom_fog_density=true,fog_density=.5},
        ["m01:*:night"]={custom_ev=true,ev=2,custom_fog_color=true,fog_red=.4},
        ["m01:3:any"]={custom_ev=true,ev=3,custom_fog_opacity=true,fog_opacity=.2},
        ["m01:3:night"]={custom_ev=true,ev=4}}})
    local e,s=settings.environment_resolve(cfg,{map="m01",area="3",period="night"})
    assert(e.ev==4 and s.custom_ev=="m01:3:night" and e.fog_density==.5 and e.fog_opacity==.2 and e.fog_red==.4)
    cfg.environment_rules["m01:3:night"]=nil;e=settings.environment_resolve(cfg,{map="m01",area="3",period="night"});assert(e.ev==3)
    cfg.environment_rules["m01:3:any"]=nil;e=settings.environment_resolve(cfg,{map="m01",area="3",period="night"});assert(e.ev==2)
    e=settings.environment_resolve(cfg,{map="m01",period="day"});assert(e.ev==1)
    e=settings.environment_resolve(cfg,{map="v01",area="3",period="night"});assert(e.ev==-1)
end)
test("explicit off overrides global and lower rules without clearing other controls",function()
    local cfg=settings.sanitize({fixed_exposure=true,custom_ev=true,ev=1,disable_fog=true,environment_rules={
        ["m01:*:any"]={custom_fog_density=true,fog_density=.6,custom_ev=true,ev=2},
        ["m01:3:night"]={custom_ev=false,fixed_exposure=false,disable_fog=false}}})
    local e=settings.environment_resolve(cfg,{map="m01",area="3",period="night"})
    assert(not e.custom_ev and not e.fixed_exposure and not e.disable_fog and e.custom_fog_density and e.fog_density==.6)
end)
test("custom presets deeply copy every rule, toggle, color and mode",function()
    local cfg=settings.sanitize({environment_profiles=true,environment_transition=2,environment_rules={
        ["m31:15:night"]={custom_ev=true,ev=3,fixed_exposure=false,custom_far_fog_color=true,far_fog_red=.2,enabled=false}}})
    local slot=settings.sanitize_slots({["1"]={name="Context",settings=cfg}})[1]
    assert(slot.settings.environment_profiles and slot.settings.environment_transition==2)
    local saved=slot.settings.environment_rules["m31:15:night"]
    cfg.environment_rules["m31:15:night"].far_fog_red=.9
    assert(saved.far_fog_red==.2 and saved.fixed_exposure==false and saved.enabled==false)
    settings.apply(cfg,slot.settings);cfg.environment_rules["m31:15:night"].ev=0
    assert(saved.ev==3)
end)
test("Vanilla looks clear environment rules, old configurations keep global behavior",function()
    for _,name in ipairs({"Vanilla","Vanilla+"}) do
        local cfg=settings.builtin(name);assert(not cfg.environment_profiles and next(cfg.environment_rules)==nil)
    end
    local cfg=settings.sanitize({custom_ev=true,ev=1})
    assert(cfg.ev==1 and not cfg.environment_profiles and cfg.environment_transition==15)
end)
test("Realistic resolves map and time rules over its global exposure and fog",function()
    local cfg=settings.builtin("Realistic [WIP]")
    assert(cfg.environment_profiles and cfg.environment_transition==15)
    assert(not cfg.custom_bloom_threshold and not cfg.custom_fog_density and not cfg.custom_far_fog)
    local total=0;for _ in pairs(cfg.environment_rules) do total=total+1 end;assert(total==19)
    for _,case in ipairs({
        {"m01","day",0.5,false},{"m01","night",1.4,true,1.2},
        {"m03","day",0.4,false},{"m03","night",1,true,1.25},
        {"m05","day",0,true,1.25},{"m31","night",1.7,false},
        {"m32","day",0.3,true,1.5},{"m32","night",0.6,true,1.5},
        {"m22","day",1,false},
    }) do
        local e=settings.environment_resolve(cfg,{map=case[1],area="0",period=case[2]})
        assert(e.custom_ev);near(e.ev,case[3]);assert(e.custom_fog_density==case[4])
        if case[5] then near(e.fog_density,case[5]) end
        if case[1]=="m05" then assert(e.custom_fog_distance and e.fog_distance==0) end
        if case[1]=="m32" then assert(e.custom_far_fog and e.far_fog_end==1000 and e.far_fog_range==1000) end
    end
end)

test("Realistic explicit exposure off retains independent village fog rules",function()
    local cfg=settings.builtin("Realistic [WIP]")
    for _,map in ipairs({"m09","m42","v01","v02"}) do
        local e,s=settings.environment_resolve(cfg,{map=map,area="5",period="day"})
        assert(not e.custom_ev and s.custom_ev==(map:sub(1,1)=="v" and map..":5:any" or map..":*:day"))
        if map=="v01" then assert(e.custom_fog_density);near(e.fog_density,0.7) end
        if map=="v02" then
            assert(e.custom_fog_density and e.custom_fog_color and e.custom_far_fog)
            near(e.fog_density,1.2);near(e.fog_red,30/255);near(e.fog_green,55/255);near(e.fog_blue,80/255)
            assert(e.far_fog_end==1000 and e.far_fog_range==1000)
        end
    end
    local e=settings.environment_resolve(cfg,{map="v02",area="0",period="day"});assert(e.custom_ev and e.ev==1)
end)

test("inactive Realistic controls retain Vanilla values without changing shadows",function()
    local cfg,vanilla=settings.builtin("Realistic [WIP]"),settings.builtin("Vanilla")
    for _,spec in ipairs({
        {"custom_bloom_threshold","bloom_threshold"},
        {"custom_fog_density","fog_density"},
        {"custom_far_fog","far_fog_end","far_fog_range"},
        {"custom_gamma","gamma"},
        {"custom_brightness","min_brightness","max_brightness"},
    }) do
        assert(not cfg[spec[1]])
        for i=2,#spec do assert(cfg[spec[i]]==vanilla[spec[i]],spec[i]) end
    end
    for _,rule in pairs(cfg.environment_rules) do
        for _,control in ipairs(settings.environment_controls) do
            if rule[control.key]==false then
                for _,key in ipairs(control.values) do assert(rule[key]==vanilla[key],key) end
            end
        end
    end
    assert(cfg.custom_shadow_variance and cfg.shadow_variance==0.0007)
    assert(not cfg.shadow_tweaks and not cfg.custom_shadow_resolution)
end)

test("Realistic rules are private and replace the previous look rules",function()
    local cfg=settings.sanitize({environment_rules={["m22:*:day"]={custom_ev=true,ev=4}},
        lut_rules={["stage/m22/test.tex"]="neutral"}})
    settings.apply(cfg,settings.builtin("Realistic [WIP]",cfg))
    assert(not cfg.environment_rules["m22:*:day"] and not cfg.lut_rules["stage/m22/test.tex"])
    cfg.environment_rules["m01:*:night"].ev=4
    cfg.environment_rules["v02:*:any"].fog_red=0
    cfg.lut_rules["stage/m01/other/lut/m01_colorcubelinear.tex"]="vanilla"
    local fresh=settings.builtin("Realistic [WIP]")
    assert(fresh.environment_rules["m01:*:night"].ev==1.4)
    assert(fresh.environment_rules["v02:*:any"].fog_red==30/255)
    assert(fresh.lut_rules["stage/m01/other/lut/m01_colorcubelinear.tex"]=="boost_subtle")
    for _,name in ipairs({"Vanilla+","Vanilla"}) do
        settings.apply(cfg,settings.builtin(name,cfg))
        assert(not cfg.environment_profiles and next(cfg.environment_rules)==nil)
    end
end)

test("global snapshot copies off controls and all fog fields but no unrelated effects",function()
    local cfg=settings.defaults();cfg.custom_ev=true;cfg.ev=-2;cfg.custom_far_fog=true;cfg.far_fog_end=9000
    local copy=settings.environment_snapshot(cfg)
    assert(copy.ev==-2 and copy.custom_ev and not copy.disable_fog and copy.far_fog_end==9000)
    assert(copy.gamma==nil and copy.neutral_luts==nil and copy.sharpness==nil and copy.environment_rules==nil)
    cfg.ev=1;assert(copy.ev==-2)
end)
test("off mode does zero singleton, location and elapsed-time reads",function()
    local h=boot({config={environment_profiles=false,custom_ev=true,ev=-1}})
    for _=1,100 do h.tick(.02) end
    assert(h.reads==0 and h.clock_reads==0 and h.e.ev==-1 and h.view.overrides==0)
end)
test("empty or disabled-only rules do not poll until an explicit refresh",function()
    for _,rules in ipairs({{}, {["m01:*:day"]={enabled=false,custom_ev=true,ev=4}}}) do
        local h=boot({config={environment_rules=rules}})
        for _=1,100 do h.tick(.02) end
        assert(h.reads==0 and h.clock_reads==0)
        h.api.refresh();h.tick();assert(h.view.map=="m01" and h.view.area=="3" and h.view.period=="day")
        local reads=h.reads;for _=1,100 do h.tick(.02) end;assert(h.reads==reads)
    end
end)
test("metadata definitions are cached and location polls are limited to 5 Hz",function()
    local h=boot();local lookups=h.lookups;h.tick();local reads=h.reads
    for _=1,19 do h.tick(.01) end;assert(h.reads==reads)
    h.tick(.011);assert(h.reads>reads and h.lookups==lookups)
    for _=1,100 do h.tick(.016) end;assert(h.lookups==lookups)
end)
test("rule and slider edits immediately resolve cached context without extra native polls",function()
    local h=boot();h.tick();local reads=h.reads
    for i=1,30 do
        h.rules({["m01:*:any"]={custom_ev=true,ev=i/10}});h.tick(.001)
        near(h.e.ev,i/10)
    end
    assert(h.reads==reads)
end)
test("map enum identities include non-contiguous Sunbreak maps and separate villages",function()
    local h=boot({config={environment_rules={
        ["m31:*:any"]={custom_ev=true,ev=3},["m42_a:*:any"]={custom_ev=true,ev=4},["v01:*:any"]={custom_ev=true,ev=-2},
        ["m01:*:any"]={custom_ev=true,ev=1}}}})
    h.quest.map=12;h.tick();assert(h.view.map=="m31" and h.e.ev==3)
    h.quest.map=16;h.tick(.21);assert(h.view.map=="m42_a" and h.e.ev==4)
    h.game.status=1;h.tick(.21);assert(h.view.map=="v01" and h.view.area=="2" and h.e.ev==-2)
end)
test("different villages keep separate rules with the same internal map index and area",function()
    local h=boot({config={environment_transition=5,environment_rules={
        ["v01:2:day"]={custom_ev=true,ev=1,custom_fog_density=true,fog_density=.3},
        ["v02:2:day"]={custom_ev=true,ev=-2,custom_fog_density=true,fog_density=.8}}}})
    h.game.status=1;h.tick()
    assert(h.view.map=="v01" and h.view.area=="2" and h.e.ev==1 and h.e.fog_density==.3)
    h.area.village=2;h.tick(.21)
    assert(h.village.map==1 and h.view.map=="v02" and h.view.area=="2","VillageMapManager's index is not the village identity")
    assert(h.e.ev==-2 and h.e.fog_density==.8 and not h.view.transition)
    assert(h.view.sources.custom_ev=="v02:2:day" and h.view.sources.custom_fog_density=="v02:2:day")
    h.area.village=1;h.tick(.21);assert(h.view.map=="v01" and h.e.ev==1 and h.e.fog_density==.3)
    assert(not h.read_counts.getCurrentMapNo and h.read_counts.get_CurrentVillageNo==3)
end)
test("the internal village map index does not select a different village",function()
    local h=boot({config={environment_rules={["v02:*:any"]={custom_ev=true,ev=3}}}})
    h.game.status=1;h.area.village=2
    for _,index in ipairs({0,1,0,1}) do
        h.village.map=index;h.tick(.21);assert(h.view.map=="v02" and h.e.ev==3)
    end
    assert(not h.read_counts.getCurrentMapNo)
end)
test("changing village or map suspends rules until the destination is ready",function()
    local h=boot({config={environment_transition=5,custom_ev=true,ev=-1,custom_fog_density=true,fog_density=1.3,environment_rules={
        ["v01:*:any"]={custom_ev=true,ev=1,custom_fog_density=true,fog_density=.3},
        ["v02:*:any"]={custom_ev=true,ev=2,custom_fog_density=true,fog_density=.7}}}})
    h.game.status=1;h.tick();assert(h.e.ev==1)
    local reads=h.read_counts.get_CurrentVillageNo
    h.area.changing=true;h.area.village=2;h.village.switching=true;h.tick(.21)
    assert(not h.view.map and h.e.ev==-1 and h.e.fog_density==1.3 and h.view.overrides==0)
    assert(h.read_counts.get_CurrentVillageNo==reads)
    h.village.switching=true;h.tick(.21)
    assert(not h.view.map and h.read_counts.get_CurrentVillageNo==reads)
    h.village.switching=false;h.tick(.21)
    assert(h.view.map=="v02" and h.e.ev==2 and h.e.fog_density==.7 and not h.view.transition)
end)
test("VillageNone and unknown village identities do not inherit an internal map index",function()
    local h=boot({config={custom_ev=true,ev=-1,environment_rules={["v01:*:any"]={custom_ev=true,ev=4}}}})
    h.game.status=1;h.tick();assert(h.e.ev==4)
    for _,number in ipairs({0,3,-1,1.5,4294967295,0/0}) do
        h.area.village=number;h.tick(.21)
        assert(not h.view.map and h.e.ev==-1 and h.view.overrides==0 and not h.view.error)
    end
    h.area.village=1;h.tick(.21);assert(h.view.map=="v01" and h.e.ev==4)
end)
test("missing village identity metadata leaves quests usable without guessing a village",function()
    for _,missing in ipairs({
        {["snow.VillageAreaManager"]="get_CurrentVillageNo"},
        {["snow.VillageDefine.VillageNo"]=true},
    }) do
        local h=boot({missing=missing})
        h.tick();assert(h.view.available and h.view.map=="m01" and h.e.ev==2)
        h.game.status=1;h.tick(.21);assert(not h.view.map and not h.e.custom_ev and h.view.overrides==0)
        assert(not h.read_counts.getCurrentMapNo)
    end
end)
test("a replaced or absent village manager cannot reuse the previous village identity",function()
    local h=boot({config={environment_rules={
        ["v01:*:any"]={custom_ev=true,ev=1},["v02:*:any"]={custom_ev=true,ev=2}}}})
    h.game.status=1;h.tick();assert(h.view.map=="v01" and h.e.ev==1)
    h.objects["snow.VillageAreaManager"]=nil;h.tick(.21);assert(not h.view.map and not h.e.custom_ev)
    h.objects["snow.VillageAreaManager"]={area=5,village=2,changing=false}
    h.tick(.21);assert(h.view.map=="v02" and h.view.area=="5" and h.e.ev==2 and h.area.village==1)
end)
test("village identity reads keep the 5 Hz budget and stop when profiles turn off",function()
    local h=boot({config={environment_rules={["v02:*:any"]={custom_ev=true,ev=2}}}})
    h.game.status=1;h.area.village=2;h.tick();local lookups,reads=h.lookups,h.reads
    for _=1,19 do h.tick(.01) end;assert(h.reads==reads)
    h.tick(.011);assert(h.read_counts.get_CurrentVillageNo==2 and h.lookups==lookups)
    h.change("environment_profiles",false);reads=h.reads;local clocks=h.clock_reads
    for _=1,100 do h.tick(.02) end
    assert(h.reads==reads and h.clock_reads==clocks and not h.view.map and not h.e.custom_ev)
end)
test("clock boundaries match Rise: 06:00 day, 18:00 night",function()
    local h=boot({config={environment_rules={
        ["m01:*:day"]={custom_ev=true,ev=1},["m01:*:night"]={custom_ev=true,ev=2}}}})
    for _,time in ipairs({{5,59,2,"night"},{6,0,1,"day"},{17,59,1,"day"},{18,0,2,"night"},{23,59,2,"night"},{0,0,2,"night"}}) do
        h.stage.clocks[1].hour=time[1];h.stage.clocks[1].minute=time[2];h.tick(.21)
        assert(h.e.ev==time[3] and h.view.period==time[4])
    end
end)
test("missing or invalid clocks use Any time rather than pretending to be day",function()
    local h=boot({config={environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=1},["m01:*:day"]={custom_ev=true,ev=3}}}})
    for _,clocks in ipairs({{},{{hour=24,minute=0,second=0}},{{hour=12,minute=60,second=0}},{{hour=0/0,minute=0,second=0}}}) do
        h.stage.clocks=clocks;h.tick(.21);assert(h.view.period=="unknown" and h.e.ev==1 and not h.view.time)
    end
end)
test("a null registered clock is skipped before using the first valid clock",function()
    local h=boot();h.stage.count=2;h.stage.clocks={[2]={hour=21,minute=30,second=0}}
    h.tick();assert(h.view.period=="night" and h.view.time=="21:30")
end)
test("unavailable clock metadata keeps map and area rules functional",function()
    local h=boot({missing={["snow.stage.StageTimeChange"]="_CurrentTimeHour"}})
    h.tick();assert(h.view.available and not h.view.clock_available and h.view.period=="unknown" and h.e.ev==2)
end)
test("missing area returns map rules, and invalid area enum never selects an area rule",function()
    local h=boot({config={environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=1},["m01:3:any"]={custom_ev=true,ev=3}}}})
    for _,area in ipairs({-1,4294967295,16,3.5}) do h.player.area=area;h.tick(.21);assert(not h.view.area and h.e.ev==1) end
    h.objects["snow.player.PlayerManager"]=nil;h.tick(.21);assert(h.view.map=="m01" and h.e.ev==1)
end)
test("a absent map singleton or unknown map safely clears contextual overrides",function()
    local h=boot();h.tick();assert(h.e.custom_ev)
    h.objects["snow.QuestMapManager"]=nil;h.tick(.21);assert(not h.view.map and not h.e.custom_ev and h.view.overrides==0)
    h.objects["snow.QuestMapManager"]={map=4294967295,switching=false};h.tick(.21);assert(not h.view.map and not h.e.custom_ev)
end)
test("replacing manager instances does not reuse old scene objects",function()
    local h=boot();h.tick();h.objects["snow.QuestMapManager"]={map=3,switching=false}
    h.tick(.21);assert(h.view.map=="m03" and not h.e.custom_ev and h.quest.map==1)
end)
test("map loads and all non-gameplay states return to global settings",function()
    local h=boot({config={custom_ev=true,ev=-1,custom_fog_density=true,fog_density=1.3}})
    h.tick();assert(h.e.ev==2)
    h.quest.switching=true;h.tick(.21);assert(h.e.ev==-1 and h.e.fog_density==1.3 and not h.view.map)
    h.quest.switching=false;h.tick(.21);assert(h.e.ev==2)
    for _,state in ipairs({0,3,4,5,-1,4294967295}) do
        h.game.status=state;h.tick(.21);assert(h.e.ev==-1 and h.e.fog_density==1.3 and h.view.overrides==0)
    end
end)
test("read failures fall back to global, recover and do not erase saved rules",function()
    local h=boot();h.tick();h.fail="get_CurrentMapNo";h.tick(.21)
    assert(not h.e.custom_ev and h.view.error and #h.errors==1 and h.cfg.environment_rules["m01:*:any"].ev==2)
    h.fail=nil;h.tick(.21);assert(h.e.custom_ev and h.e.ev==2 and not h.view.error)
end)
test("unsupported location metadata performs no runtime reads",function()
    local h=boot({missing={["snow.QuestMapManager"]=true,["snow.VillageMapManager"]=true}})
    for _=1,20 do h.tick(.1) end
    assert(not h.view.available and h.view.error and h.reads==0 and h.e.ev==0)
end)
test("master off, profiles off and clearing rules restore effective globals immediately",function()
    local h=boot();h.tick();h.change("enabled",false);assert(h.e.ev==0 and h.view.overrides==0)
    local reads=h.reads;for _=1,30 do h.tick(.02) end;assert(h.reads==reads)
    h.change("enabled",true);h.tick();assert(h.e.ev==2)
    h.change("environment_profiles",false);assert(h.e.ev==0);h.tick();assert(h.e.ev==0)
    h.change("environment_profiles",true);h.tick();h.rules({});h.tick();assert(h.e.ev==0 and h.view.overrides==0)
end)
test("exposure-only rules do not poll with tonemapping off; fog rules still work",function()
    local h=boot({config={disable_tonemapping=true,environment_rules={["m01:*:any"]={custom_ev=true,ev=1}}}})
    h.tick();assert(h.reads==0)
    h.rules({["m01:*:any"]={custom_fog_density=true,fog_density=.7}});h.tick()
    assert(h.reads>0 and h.e.fog_density==.7)
end)
test("area changes blend only active numeric controls with no extra location reads",function()
    for _,duration in ipairs({1,15,30}) do
        local h=boot({config={environment_transition=duration,environment_rules={
            ["m01:*:any"]={custom_ev=true,ev=0,custom_fog_density=true,fog_density=1},
            ["m01:4:any"]={custom_ev=true,ev=2,custom_fog_density=true,fog_density=.2}}}})
        h.tick();h.player.area=4;h.tick(.21);near(h.e.ev,0);assert(h.view.transition)
        local reads=h.reads;h.tick(.1);assert(h.reads==reads and h.e.ev>0 and h.e.ev<2)
        h.tick(duration/2-.1);near(h.e.ev,1);near(h.e.fog_density,.6)
        h.tick(duration/2);near(h.e.ev,2);near(h.e.fog_density,.2);assert(not h.view.transition)
    end
end)
test("Day/Night changes blend RGB and keep distant fog distances ordered",function()
    local h=boot({config={environment_transition=1,environment_rules={
        ["m01:*:day"]={custom_far_fog=true,far_fog_end=100,far_fog_range=50,custom_fog_color=true,fog_red=0},
        ["m01:*:night"]={custom_far_fog=true,far_fog_end=1000,far_fog_range=1000,custom_fog_color=true,fog_red=1}}}})
    h.tick();h.stage.clocks[1].hour=18;h.tick(.21)
    h.tick(.5);near(h.e.fog_red,.5);near(h.e.far_fog_end,550);near(h.e.far_fog_range,525)
    assert(h.e.far_fog_range<=h.e.far_fog_end)
end)
test("boolean overrides and Automatic/Fixed are immediate even with blending enabled",function()
    local h=boot({config={environment_transition=5,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=1,custom_fog_density=true,fog_density=1,fixed_exposure=true},
        ["m01:4:any"]={custom_ev=false,custom_fog_density=false,fixed_exposure=false,disable_fog=true}}}})
    h.tick();h.player.area=4;h.tick(.21)
    assert(not h.e.custom_ev and not h.e.custom_fog_density and not h.e.fixed_exposure and h.e.disable_fog)
    assert(not h.view.transition)
end)
test("different maps never interpolate profiles from the previous scene",function()
    local h=boot({config={environment_transition=5,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=0},["m03:*:any"]={custom_ev=true,ev=4}}}})
    h.tick();h.quest.map=3;h.tick(.21);assert(h.e.ev==4 and not h.view.transition)
end)
test("editing rules during a transition snaps to the edited target",function()
    local h=boot({config={environment_transition=1,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=0},["m01:4:any"]={custom_ev=true,ev=2}}}})
    h.tick();h.player.area=4;h.tick(.21);h.tick(.2);assert(h.view.transition)
    h.rules({["m01:*:any"]={custom_ev=true,ev=4}});h.tick(.01)
    assert(h.e.ev==4 and not h.view.transition)
end)
test("an interrupted area transition starts from the displayed value without a jump",function()
    local h=boot({config={environment_transition=1,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=0},["m01:4:any"]={custom_ev=true,ev=2}}}})
    h.tick();h.player.area=4;h.tick(.21);h.tick(.5);near(h.e.ev,1)
    h.player.area=3;h.tick(.21);local value=h.e.ev;assert(value>1 and value<2)
    h.tick(.1);assert(h.e.ev<value);h.tick(1);near(h.e.ev,0)
end)
test("global edits, saves and resets never bake contextual values into config",function()
    local h=boot({config={custom_ev=true,ev=-1,custom_fog_density=true,fog_density=1.2}})
    h.tick();assert(h.e.ev==2 and h.cfg.ev==-1 and h.cfg.fog_density==1.2)
    h.change("ev",-2);h.tick();assert(h.e.ev==2 and h.cfg.ev==-2)
    local saved=settings.sanitize(h.cfg);h.api.reset();assert(h.e.ev==-2 and saved.ev==-2 and saved.environment_rules["m01:*:any"].ev==2)
end)
test("failed or backwards elapsed clock completes the target and keeps detection bounded",function()
    local h=boot({config={environment_transition=1,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=0},["m01:4:any"]={custom_ev=true,ev=2}}}})
    h.tick();h.player.area=4;h.tick(.21);h.tick(.5);h.now=-1;h.tick()
    assert(h.e.ev==2 and not h.view.transition)
    local reads=h.reads;for _=1,14 do h.tick() end;assert(h.reads<=reads+20)
    h.now=1;h.tick();assert(h.view.map=="m01")
end)
test("zero transition applies new targets immediately",function()
    local h=boot();h.rules({["m01:3:any"]={custom_ev=true,ev=1},["m01:4:any"]={custom_ev=true,ev=4}})
    h.tick();h.player.area=4;h.tick(.21);assert(h.e.ev==4 and not h.view.transition)
end)
test("unsupported effect controls do not trigger context polling or override supported globals",function()
    local h=boot();h.api.configure({})
    for _=1,100 do h.tick(.02) end;assert(h.reads==0)
    h.api.configure({fog_density=true});h.tick()
    assert(h.e.fog_density==.5 and not h.e.custom_ev and h.view.sources.custom_ev==nil)
end)
test("off-only rules with off global controls do no work, but become useful when globals turn on",function()
    local h=boot({config={environment_rules={["m01:*:any"]={custom_ev=false,custom_fog_density=false,fixed_exposure=false}}}})
    for _=1,100 do h.tick(.02) end;assert(h.reads==0 and h.clock_reads==0)
    h.change("custom_ev",true);h.tick();assert(h.reads>0 and not h.e.custom_ev)
    h.player.area=3;h.quest.map=3;h.tick(.21);assert(h.e.custom_ev)
end)
test("fog disabling suspends numeric transitions even if their own toggles remain on",function()
    local h=boot({config={environment_transition=2,environment_rules={
        ["m01:*:any"]={custom_fog_density=true,fog_density=1},
        ["m01:4:any"]={custom_fog_density=true,fog_density=.2,disable_fog=true}}}})
    h.tick();h.player.area=4;h.tick(.21)
    assert(h.e.disable_fog and h.e.fog_density==.2 and not h.view.transition)
end)
test("area discovery is only requested explicitly; observations reuse existing location reads",function()
    local h=boot({mock_areas=true});h.tick();assert(h.area_observations==1 and not h.area_scans)
    h.api.refresh();h.tick();assert(h.area_scans==1 and h.area_scan_context.map=="m01")
    for _=1,100 do h.tick(.02) end;assert(h.area_observations>1 and h.area_scans==1)
    h.change("ev",-1);h.tick(.001);assert(h.area_scans==1)
    h.change("environment_profiles",false);local reads=h.reads;local observations=h.area_observations
    h.api.refresh();for _=1,100 do h.tick(.02) end
    assert(h.reads==reads and h.area_observations==observations and h.area_scans==1)
    h.api.save();assert(h.area_saves==1)
    h.change("environment_profiles",true);h.rules({});h.api.refresh();h.tick()
    assert(h.area_scans==2 and h.area_scan_context.map=="m01")
end)
test("travel between villages detects the destination while its change flag remains set",function()
    local h=boot({config={environment_rules={
        ["v01:*:any"]={custom_ev=true,ev=1},["v02:*:any"]={custom_ev=true,ev=2}}}})
    h.game.status=1;h.tick();assert(h.view.map=="v01")
    for _,id in ipairs({2,1,2,1}) do
        h.area.changing=true;h.area.village=id;h.village.switching=false
        h.api.refresh();h.tick()
        assert(h.view.map=="v0"..id and h.e.ev==id and not h.view.error,"arrived village was rejected")
        local reads=h.reads;for _=1,10 do h.tick(.01) end;assert(h.reads==reads,"manual detection must retain the polling budget")
    end
end)
test("manual village detection with no rules survives idle frames after inter-village travel",function()
    local h=boot({mock_areas=true,config={environment_rules={}}})
    h.game.status=1;h.area.village=2;h.area.area=6;h.area.changing=true
    h.api.refresh();h.tick()
    assert(h.view.map=="v02" and h.view.area=="6" and h.area_scans==1)
    local reads=h.reads;for _=1,100 do h.tick(.02) end
    assert(h.reads==reads and h.view.map=="v02" and h.view.area=="6" and h.area_scans==1)
    assert(h.view.overrides==0 and next(h.cfg.environment_rules)==nil)
end)
test("village detection does not require the persistent village-change field",function()
    local h=boot({missing={["snow.VillageAreaManager"]="_IsChangingVillage"},config={environment_rules={
        ["v02:*:any"]={custom_ev=true,ev=2}}}})
    h.game.status=1;h.area.village=2;h.tick()
    assert(h.view.map=="v02" and h.e.ev==2 and not h.read_counts._IsChangingVillage)
end)


test("idle views retain empty tables without changing cleared snapshots or global inheritance",function()
    local h=boot();h.tick()
    local previous_active,previous_sources=h.view.active,h.view.sources
    assert(next(previous_active) and next(previous_sources))
    h.rules({});h.tick()
    local active,sources=h.view.active,h.view.sources
    local reads,clock=h.reads,h.clock_reads
    for _=1,120 do h.tick(.02) end
    assert(h.view.active==active and h.view.sources==sources and not next(active) and not next(sources))
    assert(next(previous_active) and next(previous_sources) and h.reads==reads and h.clock_reads==clock)
    h.change("ev",-1);assert(h.e.ev==-1)
    h.rules({["m01:*:any"]={custom_ev=true,ev=3}});h.tick();assert(h.e.ev==3 and next(h.view.active))
end)


test("unrelated changes preserve rule compilation and a running transition",function()
 local h=boot({config={environment_transition=15}});h.tick()
 local rules=h.cfg.environment_rules;local reads=0
 setmetatable(rules,{__pairs=function(t)reads=reads+1;return next,t,nil end})
 h.api.changed();h.tick();local compiled=reads
 h.change("gamma",2);h.tick(.01);assert(h.cfg.environment_rules==rules and reads==compiled)
 h.change("fov_global",80);h.tick(.01);assert(reads==compiled)
end)
test("global control switches recompile suspension rules without a new rule table",function()
 local h=boot({config={custom_ev=false,environment_rules={["m01:*:any"]={custom_ev=false}}}});h.tick()
 local rules=h.cfg.environment_rules;h.change("custom_ev",true);h.tick()
 assert(h.cfg.environment_rules==rules and h.e.custom_ev==false and h.view.overrides>0)
end)


test("unrelated edits do not snap an active area transition to its target",function()
    local h=boot({config={environment_transition=15,environment_rules={
        ["m01:*:any"]={custom_ev=true,ev=1},["m01:4:any"]={custom_ev=true,ev=3}}}})
    h.tick();h.player.area=4;h.tick(.21);h.tick(1)
    local before=h.e.ev;assert(h.view.transition and before>1 and before<3)
    h.change("gamma",2);h.tick(.01)
    assert(h.view.transition and h.e.ev>before and h.e.ev<3)
end)

print(count.." environment tests passed (mock host; actual map/area behavior needs in-game validation).")
