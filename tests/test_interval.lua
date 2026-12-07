-- Test elapsed-time discovery budgets without engine calls.
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/interval.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS interval: "..name) end

test("first use runs immediately and later calls wait for elapsed time",function()
    local now=0;local timer=factory(1,function() return now end)
    assert(timer.due());for _=1,1000 do assert(not timer.due()) end
    now=.999;assert(not timer.due());now=1;assert(timer.due());assert(not timer.due())
end)
test("discovery frequency is independent of frame rate",function()
    for _,fps in ipairs({30,60,144,240}) do
        for _,period in ipairs({1,2}) do
            local now=0;local scans=0;local timer=factory(period,function() return now end)
            for frame=0,fps*4-1 do now=frame/fps;if timer.due() then scans=scans+1 end end
            assert(scans==4/period,"discovery budget depends on FPS")
        end
    end
end)
test("forced updates restart the deadline without duplicating the next scan",function()
    local now=0;local timer=factory(2,function() return now end)
    assert(timer.due());now=.5;assert(timer.due(true));assert(not timer.due())
    now=2;assert(not timer.due());now=2.5;assert(timer.due())
end)
test("reset makes the next call immediate",function()
    local timer=factory(1,function() return 7 end)
    assert(timer.due());assert(not timer.due());timer.reset();assert(timer.due())
end)
test("backwards clocks reschedule immediately without waiting for the old deadline",function()
    local now=20;local timer=factory(2,function() return now end)
    assert(timer.due());now=19;assert(timer.due());now=20;assert(not timer.due())
    now=21;assert(timer.due())
end)
test("invalid clocks keep retries bounded and recover when time resumes",function()
    for _,bad in ipairs({false,"missing",-1,0/0,math.huge}) do
        local now=bad;local timer=factory(2,function() return now end)
        assert(timer.due());for _=1,119 do assert(not timer.due()) end;assert(timer.due())
        assert(timer.due(true));assert(not timer.due())
        now=10;assert(timer.due());assert(not timer.due());now=12;assert(timer.due())
    end
end)
test("a clock becoming invalid does not force a scan every frame",function()
    local now=1;local timer=factory(1,function() return now end)
    assert(timer.due());now=0/0
    for _=1,59 do assert(not timer.due()) end;assert(timer.due())
end)
test("idle timers never call the clock, including on reset",function()
    local reads=0;local timer=factory(1,function() reads=reads+1;return 1 end)
    for _=1,100 do timer.reset() end;assert(reads==0)
end)
print(count.." interval tests passed")
