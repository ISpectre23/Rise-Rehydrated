local settings=require("RiseRehydrated/settings")
local boot=assert(loadfile("tests/shadow_host.lua"))()
local total=0
local function test(name,fn)fn();total=total+1;print("PASS shadow distances: "..name)end
local function f(n)return string.unpack("f",string.pack("f",n))+0.0 end
local keys={"shadow_distance_near","shadow_distance_mid","shadow_distance_far","shadow_distance_end"}
local axes={"x","y","z","w"}
local function copy(v)local t={};for k,x in pairs(v)do t[k]=x end;return t end
local function same(a,b)for _,axis in ipairs(axes)do if a[axis]~=b[axis]then return false end end;return true end
local function start(h)
 h.cfg.shadow_tweaks=true
 for _,option in ipairs(settings.shadow_options)do h.cfg[option.toggle]=option.property=="Partition"end
end
local function reconstructed(h,light)
 local n=math.min(h.camera.near,light.values.MaximumNearPlane)
 local z=math.max(h.camera.far,light.values.MinimumFarPlane)
 local scale=(z-n)*light.values.ShadowMinimumAreaSize^2/16
 local values={}
 for i,axis in ipairs(axes)do values[i]=n+light.values.Partition[axis]*scale end
 return values
end
local function check_targets(h,light)
 local values=reconstructed(h,light)
 for i,key in ipairs(keys)do
  local expected=h.cfg[key]
  assert(math.abs(values[i]-expected)<=math.max(1e-5,math.abs(expected)*2e-7),key..": "..values[i].." vs "..expected)
 end
end

test("the four distance defaults match the tuned shadow bands",function()
 local cfg=settings.defaults()
 assert(cfg.shadow_distance_near==8 and cfg.shadow_distance_mid==24)
 assert(cfg.shadow_distance_far==64 and cfg.shadow_distance_end==120)
end)
test("two synthetic lights reconstruct all targets with different native projections",function()
 local h=boot();start(h);h.b.values.ShadowMinimumAreaSize=f(.4)
 h.b.values.MaximumNearPlane=-1;h.tick()
 check_targets(h,h.a);check_targets(h,h.b)
 assert(h.b.values.Partition.w>2.41 and h.b.values.Partition.w<2.42)
 assert(h.a.values.MaximumNearPlane==f(0x1.fffffep127) and h.a.values.MinimumFarPlane==0)
end)
test("area 0.4 and FLT_MAX use camera near and yield End above one",function()
 local h=boot();start(h);h.b.values.ShadowMinimumAreaSize=f(.4);h.tick()
 check_targets(h,h.b);assert(h.b.values.Partition.w>2.39 and h.b.values.Partition.w<2.40)
end)
test("negative native MaximumNear contributes the affine offset",function()
 local h=boot();start(h);h.a.values.MaximumNearPlane=-1;h.tick()
 check_targets(h,h.a)
 local scale=(5000+1)/16
 assert(h.a.values.Partition.x==f((h.cfg.shadow_distance_near+1)/scale))
end)
test("camera near is used only when it is the lower native limit",function()
 local h=boot();start(h);h.camera.near=f(.5);h.a.values.MaximumNearPlane=f(.2);h.tick()
 check_targets(h,h.a)
 local scale=(5000-f(.2))/16
 assert(h.a.values.Partition.x==f((h.cfg.shadow_distance_near-f(.2))/scale))
end)
test("live far changes recalculate both lights on the next tick",function()
 local h=boot();start(h);h.tick();local old=h.a.values.Partition.x;local writes=h.writes
 h.camera.far=f(8000);h.tick()
 assert(h.a.values.Partition.x~=old and h.writes==writes+2)
 check_targets(h,h.a);check_targets(h,h.b)
end)
test("live near changes recalculate without a new discovery",function()
 local h=boot();start(h);h.tick();local old=h.a.values.Partition.x;local scans=h.scans
 h.camera.near=f(.5);h.tick();assert(h.a.values.Partition.x~=old and h.scans==scans)
 check_targets(h,h.a)
end)
test("native MinimumFar wins until camera far exceeds it",function()
 local h=boot();start(h);h.a.values.MinimumFarPlane=f(10000);h.tick()
 local old=copy(h.a.values.Partition);h.camera.far=f(8000);h.tick();assert(same(old,h.a.values.Partition))
 h.camera.far=f(12000);h.tick();assert(not same(old,h.a.values.Partition));check_targets(h,h.a)
end)
test("native area and MaximumNear changes affect only their light",function()
 local h=boot();start(h);h.tick();local other=copy(h.b.values.Partition)
 h.a.values.ShadowMinimumAreaSize=f(.4);h.tick();check_targets(h,h.a);assert(same(other,h.b.values.Partition))
 h.a.values.MaximumNearPlane=-1;h.tick();check_targets(h,h.a)
end)
test("a changed distance invalidates the conversion with stable native inputs",function()
 local h=boot();start(h);h.tick();h.cfg.shadow_distance_mid=8.766015625;h.tick()
 check_targets(h,h.a);check_targets(h,h.b)
end)
test("unordered equal or nonfinite targets restore Partition without sorting",function()
 for _,change in ipairs({
  function(h)h.cfg.shadow_distance_mid=h.cfg.shadow_distance_near end,
  function(h)h.cfg.shadow_distance_mid=h.cfg.shadow_distance_near-1 end,
  function(h)h.cfg.shadow_distance_end=h.cfg.shadow_distance_far-1 end,
  function(h)h.cfg.shadow_distance_near=0/0 end,
  function(h)h.cfg.shadow_distance_far=math.huge end,
  function(h)h.cfg.shadow_distance_mid="bad"end,
  function(h)h.cfg.shadow_distance_near=nil end})do
  local h=boot();start(h);local a,b=copy(h.a.values.Partition),copy(h.b.values.Partition)
  h.tick();change(h);h.tick()
  assert(same(a,h.a.values.Partition)and same(b,h.b.values.Partition)and h.status.shadow_detail.error)
 end
end)
test("a light whose first converted distance is nonpositive restores independently",function()
 local h=boot();start(h);h.tick();h.camera.near=f(10);h.b.values.MaximumNearPlane=-1
 local before={x=f(.05),y=f(.15),z=f(.5),w=1.0};h.tick()
 assert(same(before,h.a.values.Partition)and h.status.shadow_detail.error)
 check_targets(h,h.b)
end)
test("invalid native projections restore one light and can recover",function()
 for _,property in ipairs({"ShadowMinimumAreaSize","MinimumFarPlane","MaximumNearPlane"})do
  local h=boot();start(h);h.tick();local original={x=f(.05),y=f(.15),z=f(.5),w=1.0}
  local value=h.a.values[property];h.a.values[property]=0/0;h.tick()
  assert(same(original,h.a.values.Partition)and h.status.shadow_detail.error);check_targets(h,h.b)
  h.a.values[property]=value;h.tick();check_targets(h,h.a);assert(not h.status.shadow_detail.error)
 end
end)
test("zero scale restores instead of clamping a light",function()
 local h=boot();start(h);h.tick();h.a.values.ShadowMinimumAreaSize=0;h.tick()
 assert(h.a.values.Partition.z==f(.5)and h.status.shadow_detail.error);check_targets(h,h.b)
end)
test("float32 underflow and collapsed ordering are rejected",function()
 local h=boot();start(h);h.a.values.ShadowMinimumAreaSize=f(0x1.fffffep127);h.a.values.MinimumFarPlane=f(0x1.fffffep127)
 h.tick();assert(h.a.values.Partition.z==f(.5)and h.status.shadow_detail.error)
 local k=boot();start(k);k.cfg.shadow_distance_mid=k.cfg.shadow_distance_near+1e-14
 k.tick();assert(k.a.values.Partition.z==f(.5)and k.status.shadow_detail.error)
end)
test("large End targets are normalized without a hidden Partition upper bound",function()
 local h=boot();start(h);h.cfg.shadow_distance_end=1000000;h.tick()
 assert(h.a.values.Partition.w>1);check_targets(h,h.a)
end)
test("read failures suspend only this light and restore the previous assignment",function()
 local h=boot();start(h);h.tick();h.a.fail_read="MinimumFarPlane";h.tick()
 assert(h.a.values.Partition.z==f(.5)and h.status.shadow_detail.error);check_targets(h,h.b)
 h.a.fail_read=nil;h.tick();check_targets(h,h.a);assert(not h.status.shadow_detail.error)
end)
test("missing camera restores distance overrides while keeping other controls active",function()
 local h=boot();h.cfg.shadow_tweaks=true;h.tick();h.no_camera=true;h.tick()
 assert(h.a.values.Partition.z==f(.5)and h.a.values.ShadowDepthBias==f(.01)and h.status.shadow_detail.error)
 h.no_camera=false;h.tick();check_targets(h,h.a);assert(not h.status.shadow_detail.error)
end)
test("invalid live camera planes restore distances and recover without suspending bias",function()
 for _,planes in ipairs({{near=0/0,far=5000},{near=.1,far=math.huge},{near=10,far=1}})do
  local h=boot();local a,b=copy(h.a.values.Partition),copy(h.b.values.Partition);h.cfg.shadow_tweaks=true;h.tick()
  local near,far=h.camera.near,h.camera.far;h.camera.near,h.camera.far=planes.near,planes.far;h.tick()
  assert(h.status.shadow_detail.error and same(h.a.values.Partition,a)and same(h.b.values.Partition,b))
  assert(h.a.values.ShadowDepthBias==f(.01))
  h.camera.near,h.camera.far=near,far;h.tick();check_targets(h,h.a);assert(not h.status.shadow_detail.error)
 end
end)

test("float32 overflow restores one light instead of publishing infinite partitions",function()
 local h=boot();start(h);h.tick();h.a.values.ShadowMinimumAreaSize=f(1e-25);h.tick()
 assert(h.status.shadow_detail.error and h.a.values.Partition.z==f(.5));check_targets(h,h.b)
end)

test("unchecked distances stop camera and projection reads after restoration",function()
 local h=boot();h.cfg.shadow_tweaks=true;h.tick();h.cfg.custom_shadow_distances=false;h.tick()
 local camera=h.camera_reads;local area=h.property_reads.ShadowMinimumAreaSize;local p=h.property_reads.Partition
 h.tick(120);assert(h.camera_reads==camera and h.property_reads.ShadowMinimumAreaSize==area and h.property_reads.Partition==p)
 assert(h.a.values.Partition.z==f(.5)and h.a.values.ShadowDepthBias==f(.01))
end)
test("empty inventories do not query the camera",function()
 local h=boot();start(h);h.set_lights({});h.tick(120)
 assert(not h.camera_reads and h.writes==0)
end)
test("stable inputs reuse conversions while reading live inputs",function()
 local h=boot();start(h);h.tick();local writes=h.writes;local lookups=h.lookups
 local original,packed=string.pack,0
 string.pack=function(...)packed=packed+1;return original(...)end
 local ok,err=pcall(function()h.tick(20)end);string.pack=original;assert(ok,err)
 assert(h.writes==writes and h.lookups==lookups and packed==0)
 assert(h.camera_reads==42)
end)
test("failed setters keep a restorable baseline and changes bypass their cooldown",function()
 local h=boot();start(h);h.a.fail_once="Partition";h.tick()
 assert(h.status.shadow_detail.error);h.camera.far=f(7000);h.tick();check_targets(h,h.a)
 h.cfg.shadow_tweaks=false;h.tick();assert(h.a.values.Partition.z==f(.5)and not h.status.shadow_detail.error)
end)
test("failed restores remain pending while the override is disabled",function()
 local h=boot();start(h);h.tick();h.a.reject="Partition";h.cfg.custom_shadow_distances=false;h.tick()
 assert(h.status.shadow_detail.error and h.a.values.Partition.z~=f(.5))
 h.a.reject=nil;h.tick();assert(h.a.values.Partition.z==f(.5)and not h.status.shadow_detail.error)
end)
test("newer external partitions survive disable and aliased getters preserve originals",function()
 local h=boot();start(h);h.alias_getter=true;h.tick()
 h.a.values.Partition.w=f(4);h.cfg.custom_shadow_distances=false;h.tick()
 assert(h.a.values.Partition.w==4 and h.a.values.Partition.z==f(.5))
end)
test("retired setter metadata is not required and missing inputs disable only distances",function()
 local h=boot({["set_MaximumNearPlane(System.Single)"]=true});start(h);h.tick();check_targets(h,h.a)
 local k=boot({["get_MinimumFarPlane()"]=true});k.cfg.shadow_tweaks=true;k.tick()
 assert(not k.status.shadow_detail.controls.shadow_distance_near)
 assert(k.a.values.Partition.z==f(.5)and k.a.values.ShadowDepthBias==f(.01))
end)
test("the three retired controls are dropped without translating their meaning",function()
 local cfg=settings.sanitize({custom_shadow_minimum_area=true,shadow_minimum_area=.2,
  custom_shadow_minimum_far=true,shadow_minimum_far=1000,custom_shadow_maximum_near=true,shadow_maximum_near=-1000})
 for _,key in ipairs({"custom_shadow_minimum_area","shadow_minimum_area","custom_shadow_minimum_far","shadow_minimum_far","custom_shadow_maximum_near","shadow_maximum_near"})do assert(cfg[key]==nil)end
 assert(cfg.shadow_distance_mid==24)
end)
test("settings retain finite distance values and invalid order for runtime diagnostics",function()
 local cfg=settings.sanitize({shadow_distance_near=-5,shadow_distance_mid=-10,shadow_distance_end=1000000})
 assert(cfg.shadow_distance_near==-5 and cfg.shadow_distance_mid==-10 and cfg.shadow_distance_end==1000000)
 settings.change(cfg,"shadow_distance_far",-20);assert(cfg.shadow_distance_far==-20)
end)
print(total.." shadow distance tests passed; native and visual candidate checks remain separate.")
