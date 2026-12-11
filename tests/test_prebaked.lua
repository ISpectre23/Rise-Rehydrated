local boot=assert(loadfile("tests/prebaked_host.lua"))()
local count=0
local function test(name,fn)fn();count=count+1;print("PASS prebaked: "..name)end

test("prebaked drops restored holders without collecting and batches unbound holders",function()
    local h=boot()
    local collect=collectgarbage
    local full_collections=0
    collectgarbage=function(mode,...)
        assert(mode=="collect")
        full_collections=full_collections+1
        return collect(mode,...)
    end
    h.on();assert(full_collections==0 and h.pinned[1] and h.pinned[2])
    h.off();assert(full_collections==0 and h.a.sst==1001 and h.b.sst==1002)
    collect("collect");assert(not h.pinned[1] and not h.pinned[2])

    h.on()
    h.api.tick(nil,true)
    assert(full_collections==0 and h.a.sst==1001 and h.b.sst==1002)
    collect("collect");assert(not h.pinned[3] and not h.pinned[4])

    h.on();h.scene=nil;h.tick()
    assert(full_collections==1 and not h.pinned[5] and not h.pinned[6])
    h.tick();assert(full_collections==1)
    assert(h.holder_release_calls==0)
    collectgarbage=collect
end)

test("prebaked collects displaced holders on disable or replacement",function()
    for _,disable in ipairs({true,false}) do
        local h=boot()
        local collect=collectgarbage
        local calls=0
        collectgarbage=function(mode) assert(mode=="collect");calls=calls+1;return collect(mode) end
        h.on();h.a.sst=2222;h.b.sst=3333
        if disable then h.off() else h.next_scan() end
        assert(calls==1 and not h.pinned[1] and not h.pinned[2])
        if disable then
            assert(h.a.sst==2222 and h.b.sst==3333)
        else
            assert(h.a.sst==nil and h.b.sst==nil and h.pinned[3] and h.pinned[4])
            h.off();assert(calls==1 and h.a.sst==2222 and h.b.sst==3333)
        end
        assert(h.holder_release_calls==0)
        collectgarbage=collect
    end
end)

test("off performs no native work",function()
    local h=boot();assert(h.api.prebaked);h.tick(240)
    assert(h.scans==0 and h.scene_reads==0 and h.gets==0 and h.sets==0 and h.numeric_reads==0)
end)
test("standalone removal shares one inventory and does not touch numeric settings",function()
    local h=boot();h.on();assert(h.a.sst==nil and h.b.sst==nil and h.scans==1 and h.pins==2)
    h.tick(100);assert(h.scans==1 and h.gets==4 and h.sets==2 and h.numeric_reads==0)
    h.next_scan();assert(h.scans==2 and h.gets==6 and h.sets==2 and h.numeric_writes==0)
end)
test("removal and tweaks use the same inventory in the same tick",function()
    local h=boot();h.cfg.shadow_tweaks=true;h.on()
    assert(h.scans==1 and h.counts==1 and h.items==2 and h.numeric_writes>0)
    h.next_scan();assert(h.scans==2 and h.counts==2 and h.items==4)
end)
test("first enabling numeric controls while removal is active applies immediately",function()
    local h=boot();h.on();h.cfg.shadow_tweaks=true;h.tick()
    assert(h.numeric_writes>0 and h.scans==2)
end)
test("disable restores immediately and returns to idle",function()
    local h=boot();h.on();h.off();assert(h.a.sst==1001 and h.b.sst==1002)
    local scans,gets,sets=h.scans,h.gets,h.sets;h.tick(240)
    assert(h.scans==scans and h.gets==gets and h.sets==sets and not h.status.prebaked.error)
end)
test("Enable off restores resources without altering preferences",function()
    local h=boot();h.on();h.cfg.enabled=false;h.tick();assert(h.a.sst==1001 and h.b.sst==1002)
    assert(h.cfg.disable_prebaked_shadows)
end)
test("reset uses a fresh list before restoring",function()
    local h=boot();h.on();local scans=h.scans;h.api.reset()
    assert(h.scans==scans+1 and h.a.sst==1001 and h.b.sst==1002)
    h.tick(240);assert(h.a.sst==1001 and h.sets==4)
end)
test("cinematic pause restores SST and every advanced property, and resumes in the same tick",function()
    local h=boot();local settings=require("RiseRehydrated/settings")
    local original=h.a.values
    local baseline={}
    for property,value in pairs(original) do baseline[property]=value end
    h.cfg.shadow_tweaks=true
    h.cfg.custom_shadow_bias=true;h.cfg.custom_shadow_slope_bias=true
    h.cfg.shadow_slope_bias=2
    h.on()
    local overridden={}
    for property,value in pairs(original) do overridden[property]=value end
    assert(h.a.sst==nil and h.b.sst==nil)
    for _,control in ipairs(settings.shadow_controls) do
        local p=control.property
        assert(overridden[p]~=baseline[p],"Expected an override for "..p)
    end
    for _=1,2 do
        h.api.tick(nil,true)
        assert(h.a.sst==1001 and h.b.sst==1002)
        for _,control in ipairs(settings.shadow_controls) do
            local p=control.property;local axis=control.axis
            assert(axis and original[p][axis]==baseline[p][axis] or not axis and original[p]==baseline[p],p)
        end
        h.api.tick(nil,false)
        assert(h.a.sst==nil and h.b.sst==nil)
        for _,control in ipairs(settings.shadow_controls) do
            local p=control.property;local axis=control.axis
            assert(axis and original[p][axis]==overridden[p][axis] or not axis and original[p]==overridden[p],p)
        end
    end
    h.api.tick(nil,true);h.api.reset();h.tick()
    assert(h.a.sst==1001 and h.b.sst==1002 and #h.errors==0)
end)
test("external SST is preserved on disable and reset",function()
    for _,reset in ipairs({false,true})do
        local h=boot();h.on();h.a.sst=2222;local sets=h.sets
        if reset then h.api.reset()else h.off()end
        assert(h.a.sst==2222 and h.b.sst==1002 and h.sets==sets+1)
    end
end)
test("a new game SST becomes the captured original on the next discovery",function()
    local h=boot();h.on();h.a.sst=2222;h.next_scan()
    assert(h.a.sst==nil and h.pins==3);h.off()
    assert(h.a.sst==2222 and h.b.sst==1002)
end)
test("reassigned wrappers for the same Resource do not replace the original pin",function()
    local h=boot();h.on();h.a.sst=1001;h.next_scan();assert(h.a.sst==nil and h.pins==2)
    h.off();assert(h.a.sst==1001)
end)
test("lights without SST are never written or pinned",function()
    for _,empty in ipairs({false,true})do
        local h=boot();h.empty_holder=empty;h.a.sst=nil;h.b.sst=nil;h.on();h.next_scan();h.off()
        assert(h.sets==0 and h.pins==0)
    end
end)
test("new main lights are handled in their first scheduled discovery",function()
    local h=boot();h.on();local c=h.light(102,1003);h.list.values[3]={component=c,get_type_definition=h.list.values[1].get_type_definition}
    h.tick(10);assert(c.sst==1003);h.next_scan();assert(c.sst==nil);h.off();assert(c.sst==1003)
end)
test("a missing light is discarded without reading or restoring it",function()
    local h=boot();h.on();h.set_lights({h.b});h.a.fail_get=true;h.off()
    assert(h.a.sst==nil and h.b.sst==nil and not h.status.prebaked.error)
end)
test("a reused component address cannot inherit a removed light's resource",function()
    local h=boot();h.on();local c=h.light(100,nil);h.list.values[1].component=c;h.off()
    assert(c.sst==nil and h.a.sst==nil and h.b.sst==1002)
end)
test("a new main-list entry or list at the same scene invalidates old ownership",function()
    for _,kind in ipairs({"entry","list"})do
        local h=boot();h.on()
        if kind=="entry"then local a=h.list.values[1];h.list.values[1]={component=h.a,get_type_definition=a.get_type_definition}
        else h.set_lights({h.a,h.b})end
        h.off();assert(h.a.sst==nil)
    end
end)
test("scene change discards old ownership and discovers new resources immediately",function()
    local h=boot();h.on();local c=h.light(100,5001);h.set_lights({c});h.new_scene();h.tick()
    assert(c.sst==nil and h.a.sst==nil and h.b.sst==nil and h.scans==2)
    h.off();assert(c.sst==5001)
end)
test("no scene releases stale records without writing old lights",function()
    local h=boot();h.on();h.scene=nil;h.tick();assert(not h.pinned[1] and not h.pinned[2] and h.sets==2)
end)
test("incomplete discovery cannot authorize any resource write",function()
    local h=boot();h.on();h.fail_item=1;h.off()
    assert(h.a.sst==nil and h.b.sst==nil and h.status.prebaked.error)
    h.fail_item=nil;h.next_scan();assert(h.a.sst==1001 and h.b.sst==1002)
end)
test("failed scene discovery keeps pins for a later retry",function()
    local h=boot();h.on();h.fail_scene=true;h.off();assert(h.pinned[1] and h.status.prebaked.error)
    h.fail_scene=false;h.next_scan();assert(h.a.sst==1001)
end)
test("rejected removal retains the original until disabling",function()
    local h=boot();h.a.reject_clear=true;h.on();assert(h.status.prebaked.error and h.a.sst==1001)
    h.off();assert(h.a.sst==1001 and not h.status.prebaked.error)
end)
test("a setter failing after removal retains restoration ownership",function()
    local h=boot();h.a.fail_after=true;h.on();assert(h.a.sst==nil and h.status.prebaked.error)
    h.off();assert(h.a.sst==1001)
end)
test("a setter failing before removal does not lose the captured resource",function()
    local h=boot();h.a.fail_before=true;h.on();assert(h.a.sst==1001 and h.status.prebaked.error)
    h.a.fail_before=false;h.next_scan();assert(h.a.sst==nil);h.off();assert(h.a.sst==1001)
end)
test("failed restore remains pinned and retries only at the discovery interval",function()
    local h=boot();h.on();h.a.reject_restore=true;h.off();assert(h.a.sst==nil and h.status.prebaked.error)
    local sets=h.sets;h.tick(100);assert(h.sets==sets)
    h.a.reject_restore=false;h.next_scan();assert(h.a.sst==1001 and not h.status.prebaked.error)
end)
test("restore failing after a successful write retries without another setter",function()
    local h=boot();h.on();h.a.fail_after=true;h.off();assert(h.a.sst==1001 and h.status.prebaked.error)
    local sets=h.sets;h.next_scan();assert(h.sets==sets and not h.status.prebaked.error)
end)
test("Dynamic Shadows off or unknown does not remove SST",function()
    for _,dynamic in ipairs({false,"unknown"})do
        local h=boot();if dynamic=="unknown"then h.status.shadows.dynamic_shadows=nil else h.status.shadows.dynamic_shadows=dynamic end;h.on();h.tick(240)
        assert(h.sets==0 and h.scans==0 and h.gets==0)
    end
end)
test("Dynamic Shadows suspension restores and recovery removes again",function()
    local h=boot();h.on();h.status.shadows.dynamic_shadows=false;h.tick();assert(h.a.sst==1001)
    h.status.shadows.dynamic_shadows=true;h.tick();assert(h.a.sst==nil);h.off();assert(h.a.sst==1001 and h.b.sst==1002)
end)
test("missing bindings and unsupported layout leave numeric tweaks operational",function()
    for _,key in ipairs({"get_BakedShadowMap()","set_BakedShadowMap(via.render.SparseShadowTreeHolder)","layout"})do
        local h=boot({[key]=true});assert(not h.api.prebaked);h.cfg.shadow_tweaks=true;h.on()
        assert(h.gets==0 and h.sets==0 and h.numeric_writes>0)
    end
end)
test("the shared scene reader is used by standalone removal",function()
    local h=boot();h.cfg.disable_prebaked_shadows=true;local calls=0
    h.api.tick(function()calls=calls+1;return h.scene,h.scene.address end)
    assert(calls==1 and h.scene_reads==0 and h.a.sst==nil)
end)
test("failed reset discovery does not write stale lights and remains retryable",function()
    local h=boot();h.on();h.fail_scan=true;h.api.reset()
    assert(h.a.sst==nil and h.status.prebaked.error)
    h.fail_scan=false;h.next_scan();assert(h.a.sst==1001)
end)
test("failed getter retains ownership and recovers without a new pin",function()
    local h=boot();h.on();h.a.fail_get=true;h.off()
    assert(h.status.prebaked.error);h.a.fail_get=false;h.next_scan()
    assert(h.a.sst==1001 and h.pins==2)
end)
test("rebuilt list at disable is not allowed to restore any old resource",function()
    local h=boot();h.on();h.set_lights({h.a,h.b});h.off()
    assert(h.a.sst==nil and h.b.sst==nil and h.sets==2)
end)


test("scene identity alone invalidates restoration even with unchanged list wrappers",function()
    local h=boot();h.on();h.new_scene();h.off()
    assert(h.a.sst==nil and h.b.sst==nil and h.sets==2)
end)
test("a new list container cannot authorize an older list's restoration",function()
    local h=boot();h.on();local old=h.list
    h.set_lights({});h.list.values=old.values;h.off()
    assert(h.a.sst==nil and h.b.sst==nil and h.sets==2)
end)

test("pin failure cannot detach an unprotected resource",function()
    local h=boot();h.fail_pin=true;h.on()
    assert(h.sets==0 and h.pins==0 and h.status.prebaked.error)
    h.fail_pin=false;h.next_scan();assert(h.a.sst==nil and h.pins==2)
    h.off();assert(h.a.sst==1001)
end)
test("an invalid Resource pointer cannot reach the setter",function()
    local h=boot();h.a.sst=-1;h.on()
    assert(h.a.sst==-1 and h.pins==1 and h.status.prebaked.error)
    h.a.sst=1001;h.next_scan();assert(h.a.sst==nil);h.off()
    assert(h.a.sst==1001)
end)

test("disabling after failed first discovery clears idle errors without scanning forever",function()
    local h=boot();h.fail_scene=true;h.on();assert(h.status.prebaked.error)
    h.off();h.tick();assert(not h.status.prebaked.error and not h.status.shadow_detail.error)
    local reads=h.scene_reads;h.tick(240);assert(h.scene_reads==reads and h.pins==0)
end)


test("unexpected holder type fails before pinning or assigning a resource",function()
 local h=boot();local original=h.holder
 h.holder=function(id)local v=original(id);v.get_type_definition=function()return{is_a=function()return false end}end;return v end
 h.on();assert(h.pins==0 and h.sets==0 and h.status.prebaked.error)
end)
test("successful discovery clears its previous error",function()
 local h=boot();h.fail_scan=true;h.on();assert(h.status.prebaked.error or h.status.shadow_detail.error)
 h.fail_scan=false;h.next_scan();assert(not h.status.prebaked.error and not h.status.shadow_detail.error and h.a.sst==nil)
end)


print(count.." prebaked tests passed (mock host; distant shadows and GPU cost still require gameplay checks)")
