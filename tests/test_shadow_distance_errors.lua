local settings=require("RiseRehydrated/settings")
local boot=assert(loadfile("tests/shadow_host.lua"))()
local selected=rawget(_G,"SHADOW_ERROR_CASE")
local total=0
local function test(id,name,fn)
 if selected and selected~=id then return end
 fn();total=total+1;print("PASS shadow distance errors: "..name)
end
local function copy(value)local result={};for k,v in pairs(value)do result[k]=v end;return result end
local function same(a,b)for _,axis in ipairs({"x","y","z","w"})do if a[axis]~=b[axis]then return false end end;return true end
local function start(h)
 h.cfg.shadow_tweaks=true
 for _,option in ipairs(settings.shadow_options)do h.cfg[option.toggle]=option.property=="Partition"end
end
local function original_error(h)
 local err=h.errors[#h.errors]
 assert(type(err)=="string" and err:match("^Read shadow camera:"),"Camera failure was not reported by Read shadow camera")
end

test(11,"far at or below near is a camera error and restores both lights",function()
 for _,planes in ipairs({{near=10,far=10},{near=10,far=1}})do
  local h=boot();start(h);local a,b=copy(h.a.values.Partition),copy(h.b.values.Partition)
  h.tick();local reads=h.property_reads.ShadowMinimumAreaSize
  h.camera.near,h.camera.far=planes.near,planes.far;h.tick()
  original_error(h)
  assert(h.status.shadow_detail.error=="Shadow distances are paused: the game camera returned unusable values. Vanilla shadow bands are used meanwhile.")
  assert(same(h.a.values.Partition,a)and same(h.b.values.Partition,b))
  assert(h.property_reads.ShadowMinimumAreaSize==reads,"Invalid camera planes reached light conversion")
 end
end)

test(12,"a primary object of another type is rejected before reading camera planes",function()
 local h=boot();start(h);local a,b=copy(h.a.values.Partition),copy(h.b.values.Partition)
 h.tick();local reads=h.camera_reads
 -- Keep usable plane fields so only the receiver-type check can reject this object.
 h.camera.get_type_definition=function()return h.a:get_type_definition()end
 h.tick();original_error(h)
 assert(h.status.shadow_detail.error=="Shadow distances are paused: the game camera is not available yet. Vanilla shadow bands are used meanwhile.")
 assert(h.camera_reads==reads,"Camera getters received an incompatible object")
 assert(same(h.a.values.Partition,a)and same(h.b.values.Partition,b))
end)

test(13,"retiring a light clears its conversion error without stopping a healthy light",function()
 local h=boot();start(h);local a,b=copy(h.a.values.Partition),copy(h.b.values.Partition)
 h.tick();h.a.values.ShadowMinimumAreaSize=0;h.tick()
 assert(h.status.shadow_detail.error and same(h.a.values.Partition,a))
 assert(not same(h.b.values.Partition,b))
 h.set_lights({h.b});h.tick(61)
 assert(h.status.shadow_detail.lights==1)
 assert(h.status.shadow_detail.error==nil,"Retired light retained a stale conversion warning")
 assert(not same(h.b.values.Partition,b))
end)

test(14,"disabling distances or their master clears a camera warning",function()
 for _,key in ipairs({"custom_shadow_distances","shadow_tweaks"})do
  local h=boot();start(h);local a,b=copy(h.a.values.Partition),copy(h.b.values.Partition)
  h.tick();h.no_camera=true;h.tick();original_error(h)
  assert(h.status.shadow_detail.error)
  h.cfg[key]=false;h.tick()
  assert(h.status.shadow_detail.error==nil,"Disabled control retained Read shadow camera")
  assert(same(h.a.values.Partition,a)and same(h.b.values.Partition,b))
  h.tick(120);assert(h.status.shadow_detail.error==nil)
 end
end)
test(8,"disabling only distances clears a live light conversion warning",function()
 -- Without another active tweak, disabling distances clears the warning while retiring the light records.
 for _,other_tweak in ipairs({true,false})do
  local h=boot();start(h)
  local a,b=copy(h.a.values.Partition),copy(h.b.values.Partition)
  h.cfg.custom_shadow_culling=other_tweak
  h.tick();h.a.values.ShadowMinimumAreaSize=0;h.tick()
  assert(h.status.shadow_detail.error and h.status.shadow_detail.error:find("paused for one light",1,true))
  assert(h.status.shadow_detail.lights==2 and not same(h.b.values.Partition,b))
  h.cfg.custom_shadow_distances=false;h.tick()
  assert(h.cfg.shadow_tweaks,"The master must remain enabled")
  assert(h.status.shadow_detail.error==nil,"Disabled distances retained a live light conversion warning")
  assert(same(h.a.values.Partition,a)and same(h.b.values.Partition,b))
  assert(#h.list.values==2,"The light must remain in the scene")
  assert(h.status.shadow_detail.lights==(other_tweak and 2 or 0),"Live inventory and retired-record cleanup are distinct paths")
 end
end)

test(6,"zero lights clear a camera warning while distances stay enabled",function()
 local h=boot();start(h);h.tick();h.no_camera=true;h.tick();original_error(h)
 assert(h.status.shadow_detail.error)
 h.set_lights({});h.tick(61)
 assert(h.cfg.shadow_tweaks and h.cfg.custom_shadow_distances)
 assert(h.status.shadow_detail.lights==0)
 assert(h.status.shadow_detail.error==nil,"An empty light inventory retained Read shadow camera")
end)
assert(total==(selected and 1 or 6))
print(total.." shadow distance error tests passed")
