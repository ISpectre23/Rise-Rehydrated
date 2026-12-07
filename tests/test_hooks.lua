-- Registration and installation timing in a simulated ScriptRunner.
local factory=assert(loadfile("reframework/autorun/RiseRehydrated/hooks.lua"))()
local count=0
local function test(name,fn) fn();count=count+1;print("PASS deferred hooks: "..name) end
local function boot(register)
    local h={hooks={},errors={}}
    require("tests/hook_host")(h)
    h.job=factory(function(job) register(h,job) end,function(err) h.errors[#h.errors+1]=err end)
    return h
end

test("inactive features do not register hooks or frame callbacks",function()
    local h=boot(function() error("must stay dormant") end)
    for _=1,20 do h.job.request(false) end
    assert(h.job.info.state=="idle" and not h.job.ready() and h.registrations==0 and h.frame_callbacks()==0)
end)

test("first request registers once and does not claim native confirmation",function()
    local h=boot(function(h,job) h.queue_hook("update",function()job.observe()end,function(x)return x end) end)
    h.job.request(true);h.job.request(true);h.job.request(false)
    assert(h.registrations==1 and not h.job.ready() and h.job.info.state=="queued" and not h.hooks.update)
end)

test("two frame passes release deferred refresh and remove the temporary callback",function()
    local h=boot(function(h) h.queue_hook("update",function()end,function(x)return x end) end)
    h.job.request(true);h.frame()
    assert(h.hooks.update and not h.job.ready() and h.job.info.state=="queued")
    h.frame();assert(h.job.ready() and h.job.info.state=="waiting" and h.frame_callbacks()==0)
    for _=1,20 do h.frame() end
    assert(h.registrations==1 and h.job.info.state=="waiting")
end)

test("an actual native callback confirms the job before the second frame",function()
    local h=boot(function(h,job) h.queue_hook("update",function()assert(job.observe())end,function(x)return x end) end)
    h.job.request(true);h.frame();h.hooks.update.pre()
    assert(h.job.ready() and h.job.info.state=="active")
    h.frame();assert(h.job.info.state=="active" and h.frame_callbacks()==0)
end)

test("registration cannot confirm itself before the whole group is accepted",function()
    local h=boot(function(h,job)
        assert(not job.observe());h.queue_hook("update",function()job.observe()end,function(x)return x end)
    end)
    h.job.request(true);assert(h.job.info.state=="queued" and not h.job.ready())
end)

test("partial registration leaves queued callbacks unable to activate",function()
    local h=boot(function(h,job)
        h.queue_hook("first",function()assert(not job.observe())end,function(x)return x end)
        error("second method failed")
    end)
    h.job.request(true);h.frame();h.hooks.first.pre()
    assert(h.job.info.state=="failed" and not h.job.ready() and #h.errors==1)
    h.job.request(false);h.job.request(true);assert(h.registrations==1 and #h.errors==1)
end)

test("failed frame registration leaves accepted SDK requests disarmed",function()
    local h=boot(function(h,job) h.queue_hook("update",function()assert(not job.observe())end,function(x)return x end) end)
    h.fail_schedule=true;h.job.request(true);h.frame();h.hooks.update.pre()
    assert(h.job.info.state=="failed" and not h.job.ready() and #h.errors==1)
end)

test("older callback APIs still wait for the installation barrier",function()
    local h=boot(function(h,job) h.queue_hook("update",function()job.observe()end,function(x)return x end) end)
    re.CallbackNextAction=nil;h.job.request(true)
    assert(not h.job.ready() and h.job.info.state=="queued")
    h.frame();assert(not h.job.ready());h.frame()
    assert(h.job.ready() and h.job.info.state=="waiting" and h.frame_callbacks()==1)
    h.hooks.update.pre();assert(h.job.info.state=="active")
end)

test("a queued request remains one request after options change",function()
    local h=boot(function(h) h.queue_hook("update",function()end,function(x)return x end) end)
    h.job.request(true);for _=1,20 do h.job.request(false) end
    h.frame();h.frame();h.job.request(true)
    assert(h.registrations==1 and h.job.ready())
end)


test("auxiliary callbacks do not announce the effect hook as active",function()
    local h=boot(function(h,job)h.queue_hook("aux",function()assert(job.observe(false))end,function(x)return x end)end)
    h.job.request(true);h.frame();h.hooks.aux.pre()
    assert(h.job.ready() and h.job.info.state~="active")
    h.frame();assert(h.job.info.state=="waiting")
    assert(h.job.observe() and h.job.info.state=="active")
end)

print(count.." deferred hook tests passed")
