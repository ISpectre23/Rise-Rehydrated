-- Cached bindings must not resolve methods from individual wrappers.
local file="reframework/autorun/RiseRehydrated/managed.lua"
local count=0
local function test(name,run) run();count=count+1;print("PASS managed API: "..name) end
local names={"get_type_definition","get_address","get_field","set_field","read_qword"}
local function load(base)
    REManagedObject=base
    return assert(loadfile(file))()
end
for _,name in ipairs(names) do
    test(name.." caches the generic function and preserves every result",function()
        local calls=0
        local fn=function(object,a,b)
            calls=calls+1;assert(object.marker==calls)
            return a,nil,b
        end
        local api=load({[name]=fn})
        REManagedObject[name]=function() error("late lookup") end
        local function object(n)
            return setmetatable({marker=n},{__index=function()error("wrapper method lookup")end})
        end
        local a,b,c=api[name](object(1),"first",3)
        assert(a=="first" and b==nil and c==3)
        a,b,c=api[name](object(2),4,"last")
        assert(a==4 and b==nil and c=="last" and calls==2)
        assert(api[name]==fn)
    end)
end
test("missing generic table preserves dynamic receiver semantics",function()
    local api=load(nil);local object={value=7,get_address=function(o)return o.value end}
    assert(api.get_address(object)==7)
    object.get_address=function()return 9 end
    assert(api.get_address(object)==9)
end)
test("missing individual bindings retain their original access path",function()
    local api=load({get_address=false})
    local object={get_address=function(o,a)return a,nil,o end}
    local a,b,c=api.get_address(object,12)
    assert(a==12 and b==nil and c==object)
end)
test("cached binding errors propagate without retrying a receiver method",function()
    local api=load({set_field=function()error("native field failure")end})
    local object={set_field=function()error("must not retry")end}
    local ok,err=pcall(api.set_field,object,"x",1)
    assert(not ok and tostring(err):find("native field failure",1,true))
end)
test("resource-pointer reads remain live across mutations",function()
    local api=load({read_qword=function(object,offset)assert(offset==16);return object.resource end})
    local object={resource=10};assert(api.read_qword(object,16)==10)
    object.resource=20;assert(api.read_qword(object,16)==20)
end)
REManagedObject=assert(loadfile("tests/managed_host.lua"))()
print(count.." managed API tests passed (mock host; generic casts require native validation).")
