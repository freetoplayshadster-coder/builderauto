-- Builds test pictures on a simulated server and checks every block. Run from the repo root: lune run tests/bench
local M = require("./sim")
local SCRIPT = "BluePrintAuto.lua"
local V3, CF, C3 = M.V3, M.CF, M.C3
local base = CF.new(100, 0, 40)
local function case(name, file, opt, g, n, set, speed)
    local W = M.world(file, opt)
    if speed then for k, v in speed do W.api.C[k] = v end end
    if set then set(W) end
    local blocks, done, failed, why
    W.go(function() blocks = g.W and W.api.voxBlocks(g, base) or W.api.toBlocks(g, n, base) end)
    local want = {} for i, b in blocks do want[i] = { size = b.size, center = b.center, color = b.color } end
    local last
    local t = W.go(function() done, failed, why = W.api.run(blocks, function(s) last = s end) end)
    W.settle()
    local bad, extra = M.check(W, want)
    local re = W.go(function() W.api.run(W.go and blocks, function() end) end)
    print(("%-26s %5d blocks %8.1fs  failed %d  wrong cells %d  extra %d  sent %d dropped %d  (%.0f/s) rerun %.1fs %s"):format(name, #want, t, failed, bad, extra, W.stats.sent, W.stats.dropped, W.stats.sent / t, re, why or ""))
end
local vox = { W = 20, H = 20, D = 20, n = 0 }
for y = 0, 19 do for z = 0, 19 do for x = 0, 19 do
    local r = math.sqrt((x - 9.5) ^ 2 + (y - 9.5) ^ 2 + (z - 9.5) ^ 2)
    if r < 10 and r > 8.6 then vox[(y * 20 + z) * 20 + x + 1] = y > 9 and C3.fromRGB(200, 40, 40) or C3.fromRGB(240, 240, 240) end
end end end
local FAST = { workers = 32, rate = 250 }
local ideal = { ping = .1, jitter = .02 }
local function normal(name, opt, g, n, set)
    case(name, SCRIPT, opt, g, n, set)
end
local logo32, photo32, logo64 = M.image(32, "logo"), M.image(32, "photo"), M.image(64, "logo")
normal("logo32", ideal, logo32, 32)
normal("photo32", ideal, photo32, 32)
normal("logo64", ideal, logo64, 64)
normal("ball20", ideal, vox, 20)
normal("logo32 up", ideal, logo32, 32, function(W) W.api.up(true) end)
case("photo32 FAST", SCRIPT, ideal, photo32, 32, nil, FAST)
case("photo32 SAFE", SCRIPT, ideal, photo32, 32, nil, { workers = 3, delay = .1, rate = 40, burst = false })
normal("ping 250", { ping = .25, jitter = .1 }, logo32, 32)
normal("server cap 50/s", { ping = .1, limit = 50 }, photo32, 32)
normal("server cap 20/s", { ping = .1, limit = 20 }, logo32, 32)
normal("resize cooldown", { ping = .1, cooldown = .1 }, logo32, 32)
normal("reach 12", { ping = .1, reach = 12 }, logo32, 32)
normal("bricks replaced", { ping = .1, replace = true }, logo32, 32)
normal("3% loss", { ping = .1, loss = .03 }, photo32, 32)
normal("respawn at 3s", ideal, logo32, 32, function(W) W.at(3, function() W.hum.Health = 0 end) W.at(8, function() W.respawn() W.hum.Health = 100 end) end)

do -- press Stop mid-build, then Auto Build again
    local W = M.world(SCRIPT, ideal)
    local blocks, d1, d2, f2
    W.go(function() blocks = W.api.toBlocks(photo32, 32, base) end)
    local want = table.clone(blocks)
    W.at(6, function() W.api.stop(true) end)
    local t1 = W.go(function() d1 = W.api.run(blocks, function() end) end)
    W.api.stop(false)
    W.go(function() blocks = W.api.toBlocks(photo32, 32, base) end)
    local t2 = W.go(function() d2, f2 = W.api.run(blocks, function() end) end)
    W.settle()
    local bad, extra = M.check(W, want)
    print(("stop/continue: stopped at %d after %.1fs, then %d built %d failed in %.1fs, wrong %d extra %d"):format(d1, t1, d2, f2, t2, bad, extra))
end
