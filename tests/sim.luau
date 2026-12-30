local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V3, CF, C3 = rb.Vector3, rb.CFrame, rb.Color3
local function between(s, a, b) local i = s:find(a, 1, true) local _, j = s:find(b, i, true) return s:sub(i, j) end

local function world(file, opt)
    local rng = Random and Random.new(1) or nil
    local seed = 7
    local function rand() seed = (seed * 16807) % 2147483647 return seed / 2147483647 end
    local now, q, n = 0, {}, 0
    -- event queue: sorted by time then insertion
    local function at(t, f)
        n += 1
        local e = { t = t, n = n, f = f }
        local i = #q + 1
        q[i] = e
        while i > 1 do local p = i // 2
            if q[p].t < e.t or (q[p].t == e.t and q[p].n < e.n) then break end
            q[i], q[p] = q[p], e i = p end
    end
    local function pop()
        local top, last = q[1], table.remove(q)
        if #q > 0 then
            local i = 1
            while true do
                local c = i * 2
                if c > #q then break end
                if c < #q and (q[c + 1].t < q[c].t or (q[c + 1].t == q[c].t and q[c + 1].n < q[c].n)) then c += 1 end
                if last.t < q[c].t or (last.t == q[c].t and last.n < q[c].n) then break end
                q[i] = q[c] i = c
            end
            q[i] = last
        end
        return top
    end
    local function resume(co, ...) local ok, e = coroutine.resume(co, ...) if not ok then error(e .. "\n" .. debug.traceback(co)) end end
    local T = {}
    function T.wait(t) local co, s = coroutine.running(), now
        at(math.ceil((now + math.max(t or 0, 1e-6)) * 60 + 1e-6) / 60, function() resume(co, now - s) end)
        return coroutine.yield() end
    function T.spawn(f, ...) resume(coroutine.create(f), ...) end

    local me = { Name = "Me" }
    local bricks, all, stats = { Name = "Bricks" }, {}, { sent = 0, peak = 0, dropped = 0 }
    local folder = { Name = "Me", Parent = bricks }
    local added = {}
    function bricks:GetDescendants() local o = {} for b in all do table.insert(o, b) end return o end
    bricks.DescendantAdded = { Connect = function(_, f) added[f] = true return { Disconnect = function() added[f] = nil end } end }
    local BP = { __index = { IsA = function(_, c) return c == "BasePart" end } }
    local function mk(pos, size, color)
        local b = setmetatable({ Position = pos, Size = size, Color = color, Parent = folder, material = "none" }, BP)
        all[b] = true
        for f in added do f(b) end
        return b
    end
    -- server
    local srvPos, tokens, tokT, lastArr = V3.new(), opt.limit or 0, 0, 0
    local function arrive(kind, a)
        if opt.limit then
            tokens = math.min(opt.limit, tokens + (now - tokT) * opt.limit) tokT = now
            if tokens < 1 then stats.dropped += 1 return end
            tokens -= 1
        end
        if opt.loss and rand() < opt.loss then stats.dropped += 1 return end
        local tgt = kind == "Build" and a[3] or (typeof(a[1]) == "table" and a[1].Position)
        if opt.reach and tgt and (tgt - srvPos).Magnitude > opt.reach then stats.dropped += 1 return end
        local reply = now + opt.ping / 2
        if kind == "Build" then
            local c = V3.new(math.floor(a[3].X) + .5, math.floor(a[3].Y) + .5, math.floor(a[3].Z) + .5)
            for b in all do local d, s = c - b.SPos, b.SSize / 2
                if math.abs(d.X) < s.X and math.abs(d.Y) < s.Y and math.abs(d.Z) < s.Z then stats.blocked = (stats.blocked or 0) + 1 return end end
            local fake = { SPos = c, SSize = V3.one }
            local b = setmetatable({ Position = c, Size = V3.one, Color = C3.fromRGB(163, 162, 165), SPos = c, SSize = V3.one, Parent = nil }, BP)
            all[b] = true
            at(reply, function() b.Parent = folder for f in added do f(b) end end)
        elseif not all[a[1]] then return
        elseif kind == "Shape" then
            local b = a[1]
            if opt.cooldown and b.last and now - b.last < opt.cooldown then stats.dropped += 1 return end
            b.last = now
            local d = a[2] == "R" and V3.new(1, 0, 0) or a[2] == "T" and V3.new(0, 1, 0) or V3.new(0, 0, 1)
            local p, s = b.SPos + d / 2, b.SSize + d
            if opt.replace then
                all[b] = nil
                local nb = setmetatable({ Position = p, Size = s, Color = b.Color, SPos = p, SSize = s, material = b.material }, BP)
                all[nb] = true
                at(reply, function() b.Parent = nil nb.Parent = folder for f in added do f(nb) end end)
            else
                b.SPos, b.SSize = p, s
                at(reply, function() b.Position, b.Size = p, s end)
            end
        elseif kind == "Paint" then local b = a[1] b.material = a[6] at(reply, function() b.Color = a[5] end)
        elseif kind == "Delete" then all[a[1]] = nil at(reply, function() a[1].Parent = nil end) end
    end
    local hrp = { AssemblyLinearVelocity = 0 }
    local hum = { Health = 100 }
    local posT = 0
    local ch, bp
    local function tool(name)
        local ev = { FireServer = function(_, ...)
            local a = { ... } stats.sent += 1
            local t = math.max(lastArr, now + opt.ping / 2 + rand() * (opt.jitter or 0)) lastArr = t
            at(t, function() arrive(name, a) end)
        end }
        ev.Parent = {}
        local t = { Name = name, IsA = function(_, c) return c == "Tool" end }
        function t:FindFirstChild() return { FindFirstChild = function() return ev end } end
        return t
    end
    local tools
    local function spawnChar()
        tools = {} for _, x in { "Build", "Shape", "Paint", "Delete" } do table.insert(tools, tool(x)) end
        bp = { Name = "Backpack" }
        ch = { Name = "char" }
        for _, t in tools do t.Parent = bp end
        local function kids(self) local o = {} for _, t in tools do if t.Parent == self then table.insert(o, t) end end return o end
        bp.GetChildren, ch.GetChildren = kids, function(s) local o = kids(s) return o end
        ch.FindFirstChild = function(_, k) return k == "HumanoidRootPart" and hrp or nil end
        ch.FindFirstChildOfClass = function() return hum end
        hrp.Position = V3.new() me.Character = ch
    end
    spawnChar()
    me.FindFirstChild = function(_, k) return k == "Backpack" and bp or nil end
    me.GetNetworkPing = function() return opt.ping end
    local hb = {}
    local running = true
    local function frame()
        if not running then return end
        for f in hb do f() end
        if hrp.CFrame then hrp.Position = hrp.CFrame.Position end
        if now - posT > 0.05 then posT = now local p = hrp.Position at(now + opt.ping / 2, function() srvPos = p end) end
        at(now + 1 / 60, frame)
    end
    at(0, frame)
    local ws = { Terrain = { Name = "Terrain" }, FindFirstChild = function(_, k) return k == "Bricks" and bricks or nil end }
    local sig = { Connect = function(_, f) hb[f] = true return { Disconnect = function() hb[f] = nil end } end }
    local env = { S = { RunService = { Stepped = { Connect = function() return { Disconnect = function() end } end }, Heartbeat = sig } }, LP = me,
        workspace = ws, task = T, os = { clock = function() return now end }, Vector3 = V3, CFrame = CF, Color3 = C3,
        Enum = { NormalId = { Right = "R", Top = "T", Back = "B", Left = "L" } } }
    local src = fs.readFile(file)
    local ms = src:find("--MERGE-START", 1, true) or src:find("-- grid -> list of", 1, true)
    local cstart = src:find("local C = {", 1, true)
    local code = "local stop, upright = false, false\n" .. src:sub(cstart, (src:find("\n}\n", cstart, true)) + 2)
        .. src:sub(ms, select(2, src:find("--VOXEL-END", 1, true))) .. "\n" .. between(src, "--ENGINE-START", "--ENGINE-END")
        .. "\nreturn { C = C, toBlocks = toBlocks, voxBlocks = voxBlocks, run = runBuild, stop = function(v) stop = v end, up = function(v) upright = v end }"
    local api = luau.load(code, { environment = env, injectGlobals = true, debugName = file })()
    local W = { api = api, stats = stats, all = all, env = env, me = me, hum = hum, respawn = spawnChar, at = at }
    function W.go(f)
        local fin, t0 = false, now
        running = true
        T.spawn(function() f() fin = true end)
        while not fin do local e = pop() now = math.max(now, e.t) e.f() if now - t0 > 20000 then error("sim hang") end end
        return now - t0
    end
    function W.settle() W.go(function() T.wait(5) end) end
    return W
end

-- picture with shapes, gradient and noise
local function image(n, style)
    local g = {}
    for y = 0, n - 1 do for x = 0, n - 1 do
        local u, v = x / n, y / n
        local r = math.sqrt((u - .5) ^ 2 + (v - .5) ^ 2)
        local c, a = nil, 1
        if style == "logo" then
            c = r < .2 and C3.fromRGB(240, 60, 60) or r < .35 and C3.fromRGB(250, 250, 250) or (u + v < 1) and C3.fromRGB(30, 80, 200) or C3.fromRGB(20, 20, 40)
            if r > .6 then a = 0 end
        else
            local k = math.noise(u * 6, v * 6, 3) * .5 + .5
            c = C3.new(math.clamp(k, 0, 1), math.clamp(u * .7 + k * .2, 0, 1), math.clamp(v, 0, 1))
        end
        g[y * n + x + 1] = { color = c, alpha = a }
    end end
    return g
end
local function check(W, want, base) -- every wanted cell present once, right colour, nothing extra
    local cells, extra, bad = {}, 0, 0
    local cnt = 0
    for b in W.all do
        local lo = b.SPos - b.SSize / 2
        for x = 0, b.SSize.X - 1 do for y = 0, b.SSize.Y - 1 do for z = 0, b.SSize.Z - 1 do
            local k = `{math.round(lo.X + x)},{math.round(lo.Y + y)},{math.round(lo.Z + z)}`
            if cells[k] then extra += 1 end cells[k] = b
        end end end
    end
    for _, k in want do
        local lo = k.center - k.size / 2
        for x = 0, k.size.X - 1 do for y = 0, k.size.Y - 1 do for z = 0, k.size.Z - 1 do
            local key = `{math.round(lo.X + x)},{math.round(lo.Y + y)},{math.round(lo.Z + z)}`
            local b = cells[key]
            if not b or b.material ~= "plastic" or math.abs(b.Color.R - k.color.R) + math.abs(b.Color.G - k.color.G) + math.abs(b.Color.B - k.color.B) > .02 then bad += 1 end
            cells[key] = nil
        end end end
    end
    for _ in cells do extra += 1 end
    return bad, extra
end
return { world = world, image = image, check = check, V3 = V3, CF = CF, C3 = C3 }
