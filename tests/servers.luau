-- Compares Normal speed with Old (how the first version built) on many kinds of simulated servers.
-- Run from the repo root: lune run tests/servers
local M = require("./sim")
local cases = {
    { "ping 100", { ping = .1 } }, { "ping 20", { ping = .02 } }, { "ping 60, 15 fps", { ping = .06, fps = 15 } }, { "jitter 200", { ping = .1, jitter = .2 } },
    { "5% lost", { ping = .05, loss = .05 } }, { "80 actions/s", { ping = .02, limit = 80 } }, { "20 actions/s", { ping = .05, limit = 20 } },
    { "resize cooldown .03", { ping = .02, cooldown = .03 } }, { "resize cooldown .05", { ping = .05, cooldown = .05 } }, { "resize cooldown .2", { ping = .05, cooldown = .2 } },
    { "tool cooldown .02", { ping = .05, toolcd = .02 } }, { "tool cooldown .05", { ping = .05, toolcd = .05 } }, { "tool cooldown .1", { ping = .05, toolcd = .1 } },
    { "reach 9", { ping = .05, reach = 9 } }, { "reach 10", { ping = .05, reach = 10 } }, { "reach 12", { ping = .05, reach = 12 } },
    { "reach 10 + cooldown", { ping = .05, reach = 10, cooldown = .05 } }, { "new brick on resize", { ping = .05, replace = true } },
    { "blocks up to 8", { ping = .05, cap = 8 } }, { "blocks up to 10", { ping = .05, cap = 10 } }, { "reach 20", { ping = .05, reach = 20 } },
}
local OLD = { workers = 4, rate = math.huge, burst = false }
local bad = 0
local function build(opt, style, set)
    local W = M.world("BluePrintAuto.lua", table.clone(opt))
    for k, v in set or {} do W.api.C[k] = v end
    local blocks, want, failed
    W.go(function() blocks = W.api.toBlocks(M.image(32, style), 32, M.CF.new(100, 0, 40)) end)
    want = {}
    for i, b in blocks do want[i] = { size = b.size, center = b.center, color = b.color } end
    local t = W.go(function() _, failed = W.api.run(blocks, function() end) end)
    W.settle()
    local wrong, extra = M.check(W, want)
    return t, failed + wrong + extra
end
print(("%-22s %18s %18s"):format("server", "logo old -> new", "photo old -> new"))
for _, c in cases do
    local line = ("%-22s"):format(c[1])
    for _, style in { "logo", "photo" } do
        local old = build(c[2], style, OLD)
        local new, wrong = build(c[2], style)
        local fail = wrong > 0 or new > old * 1.3 + 8
        if fail then bad += 1 end
        line ..= ("  %6.1fs -> %5.1fs%s"):format(old, new, fail and " FAIL" or "")
    end
    print(line)
end
-- what it learns about a server must never make the next builds slower
print("3D shapes when the server only lets you build close by")
for _, reach in { 9, 12 } do
    local line = ("reach %-16d"):format(reach)
    for _, name in { "Heart", "Castle", "Tree" } do
        local W = M.world("BluePrintAuto.lua", { ping = .06, reach = reach })
        local blocks, failed, shape
        for _, s in W.api.SHAPES do if s[1] == name then shape = s end end
        W.go(function() blocks = W.api.voxBlocks(W.api.shapeGrid(shape, 24, M.C3.fromRGB(110, 160, 90)), M.CF.new(100, 0, 40)) end)
        local t = W.go(function() _, failed = W.api.run(blocks, function() end) end)
        local fail = failed > 0 or t > 40
        if fail then bad += 1 end
        line ..= ("  %s %5.1fs%s"):format(name, t, fail and " FAIL" or "")
    end
    print(line)
end
print("five builds in a row")
for _, c in { { "ping 100", { ping = .1 } }, { "80 actions/s", { ping = .02, limit = 80 } }, { "12% lost", { ping = .05, loss = .12 } }, { "tool cooldown .05", { ping = .05, toolcd = .05 } }, { "reach 10 + cooldown", { ping = .05, reach = 10, cooldown = .05 } } } do
    local W = M.world("BluePrintAuto.lua", c[2])
    local times, text = {}, {}
    for i = 1, 5 do
        local blocks
        W.go(function() blocks = W.api.toBlocks(M.image(32, "logo"), 32, M.CF.new(100 * i, 0, 40)) end)
        times[i] = W.go(function() W.api.run(blocks, function() end) end)
        text[i] = ("%.1fs"):format(times[i])
    end
    local fail = times[4] + times[5] > (times[1] + times[2]) * 1.15 + 2
    if fail then bad += 1 end
    print(("%-22s  %s%s"):format(c[1], table.concat(text, "  "), fail and " FAIL" or ""))
end
print(bad == 0 and "all good" or bad .. " failed")
if bad > 0 then require("@lune/process").exit(1) end
