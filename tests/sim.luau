local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V3, C3 = rb.Vector3, rb.Color3
-- lune's own CFrame.lookAt points the wrong way, so this one does what Roblox does
local CF = setmetatable({ lookAt = function(from, to)
    local f = (to - from).Unit
    local r = f:Cross(V3.new(0, 1, 0)).Unit
    local u = r:Cross(f)
    return rb.CFrame.new(from.X, from.Y, from.Z, r.X, u.X, -f.X, r.Y, u.Y, -f.Y, r.Z, u.Z, -f.Z)
end }, { __index = rb.CFrame })
do -- make sure of it
    local at = V3.new(1, 2, 3)
    for _, way in { V3.new(1, 0, 0), V3.new(-1, 0, 0), V3.new(0, 0, 1), V3.new(0, 0, -1) } do
        local c = CF.lookAt(at, at + way)
        assert((c.LookVector - way).Magnitude < 1e-4 and (c * V3.new(0, 0, -5) - at - way * 5).Magnitude < 1e-4)
        assert((c * V3.new(1, 0, 0) - at - V3.new(-way.Z, 0, way.X)).Magnitude < 1e-4)
    end
end
local function world(file, opt)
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
        local fps = opt.fps or 60
        at(math.ceil((now + math.max(t or 0, 1e-6)) * fps + 1e-6) / fps, function() resume(co, now - s) end)
        return coroutine.yield() end
    function T.spawn(f, ...) resume(coroutine.create(f), ...) end
    function T.delay(t, f, ...) local a = { ... } at(now + t, function() T.spawn(f, table.unpack(a)) end) end

    local me = { Name = "Me", DisplayName = "Cool_Builder", UserId = 77 }
    local bricks, all, stats = { Name = "Bricks" }, {}, { sent = 0, peak = 0, dropped = 0 }
    local folder = { Name = "Me", Parent = bricks }
    function bricks:GetChildren() return { folder } end
    function folder:GetDescendants() local o = {} for b in all do if b.Parent == folder then table.insert(o, b) end end return o end
    local added = {}
    function bricks:GetDescendants() local o = {} for b in all do table.insert(o, b) end return o end
    bricks.DescendantAdded = { Connect = function(_, f) added[f] = true return { Disconnect = function() added[f] = nil end } end }
    bricks.DescendantRemoving = { Connect = function() return { Disconnect = function() end } end }
    local BP = { __index = { IsA = function(_, c) return c == "BasePart" end } }
    local function mk(pos, size, color)
        local b = setmetatable({ Position = pos, Size = size, Color = color, Parent = folder, material = "none", SPos = pos, SSize = size }, BP)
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
        if opt.toolcd then -- each tool ignores clicks that come too soon after the last one
            if now - (stats[kind] or -1) < opt.toolcd then stats.dropped += 1 return end
            stats[kind] = now
        end
        if opt.loss and rand() < opt.loss then stats.dropped += 1 return end
        local tgt = kind == "Build" and a[3] or (typeof(a[1]) == "table" and (a[1].SPos or a[1].Position))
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
            if opt.cap then local s = b.SSize local has = a[2] == "R" and s.X or a[2] == "T" and s.Y or s.Z if has >= opt.cap then return end end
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
        elseif kind == "Paint" then local b = a[1] b.material = a[6] b.Material = a[6] at(reply, function() b.Color = a[5] end)
        elseif kind == "Delete" then all[a[1]] = nil at(reply, function() a[1].Parent = nil end) end
    end
    local hrp = { AssemblyLinearVelocity = 0, CFrame = CF.new(0, 3, 0) }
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
        tools = {} for _, x in opt.noDelete and { "Build", "Shape", "Paint" } or { "Build", "Shape", "Paint", "Delete" } do table.insert(tools, tool(x)) end
        bp = { Name = "Backpack" }
        ch = { Name = "char" }
        for _, t in tools do t.Parent = bp end
        local function kids(self) local o = {} for _, t in tools do if t.Parent == self then table.insert(o, t) end end return o end
        bp.GetChildren, ch.GetChildren = kids, function(s) local o = kids(s) return o end
        ch.FindFirstChild = function(_, k) return k == "HumanoidRootPart" and hrp or nil end
        ch.FindFirstChildOfClass = function() return hum end
        hrp.Position = V3.new(0, 3, 0) me.Character = ch
    end
    spawnChar()
    me.FindFirstChild = function(_, k) return k == "Backpack" and bp or nil end
    me.GetNetworkPing = function() return opt.ping end
    local running = true
    local stepped, heartbeat = {}, {}
    local function sig(set) return { Connect = function(_, f) set[f] = true return { Disconnect = function() set[f] = nil end } end } end
    local function frame()
        if not running then return end
        for f in stepped do f() end
        for f in heartbeat do f() end
        if hrp.CFrame ~= hrp.last then hrp.Position, hrp.last = hrp.CFrame.Position, hrp.CFrame end
        if now - posT > 0.05 then posT = now local p = hrp.Position at(now + opt.ping / 2, function() srvPos = p end) end
        at(now + 1 / (opt.fps or 60), frame)
    end
    at(0, frame)

    -- mock instances; every property name is checked against the real Roblox API
    local db = rb.getReflectionDatabase()
    local EVENTS = { Activated = 1, InputBegan = 1, FocusLost = 1, MouseEnter = 1, Destroying = 1, Changed = 1 }
    local M = {}
    local function hasProp(class, k)
        while class do
            local c = db:GetClass(class)
            if c.Properties[k] then return true end
            class = c.Superclass
        end
        return false
    end
    local function isA(class, k)
        while class do
            if class == k then return true end
            class = db:GetClass(class).Superclass
        end
        return false
    end
    local texts = opt.texts
    local function instance(class)
        local raw = { class = class, kids = {}, props = { Name = class }, ev = {} }
        local o = setmetatable({}, { raw = raw, __index = function(self, k)
            if M[k] then return M[k] end
            if EVENTS[k] then
                raw.ev[k] = raw.ev[k] or { list = {}, Connect = function(e, f) table.insert(e.list, f) return { Disconnect = function() end } end }
                return raw.ev[k]
            end
            if k == "AbsoluteContentSize" then return rb.Vector2.new(170, 380 * (raw.scale and raw.scale() or 1)) end
            if k == "AbsoluteSize" then return rb.Vector2.new(800, opt.screen or 700) end
            if (k == "Visible" or k == "Enabled") and raw.props[k] == nil then return true end -- Roblox's defaults
            if k == "Scale" and class == "UIScale" and raw.props.Scale == nil then return 1 end
            if raw.props[k] == nil then
                if hasProp(class, k) then return nil end
                error(`{k} is not a property of {class}`, 2)
            end
            return raw.props[k]
        end, __newindex = function(self, k, v)
            if not hasProp(class, k) and k ~= "Parent" then error(`{k} is not a property of {class}`, 2) end
            if k == "Parent" then
                if raw.dead and v then error("parent of a destroyed instance is locked", 2) end
                local function kidsOf(x)
                    if not x then return nil end
                    local m = getmetatable(x)
                    return m and m.raw and m.raw.kids or rawget(x, "kids")
                end
                local from, to = kidsOf(raw.props.Parent), kidsOf(v)
                if from then table.remove(from, table.find(from, self)) end
                if to then table.insert(to, self) end
            end
            raw.props[k] = v
            if texts and (k == "Text" or k == "PlaceholderText") then texts[v] = class end
        end })
        return o
    end
    local function rawOf(o) return getmetatable(o).raw end
    function M.IsA(o, c) return isA(rawOf(o).class, c) end
    function M.GetChildren(o) return table.clone(rawOf(o).kids) end
    function M.GetDescendants(o) local l = {} for _, k in rawOf(o).kids do table.insert(l, k) for _, d in k:GetDescendants() do table.insert(l, d) end end return l end
    function M.FindFirstChild(o, n) for _, k in rawOf(o).kids do if k.Name == n then return k end end return nil end
    function M.FindFirstChildOfClass(o, n) for _, k in rawOf(o).kids do if rawOf(k).class == n then return k end end return nil end
    function M.GetPropertyChangedSignal(o) return { Connect = function() end } end
    function M.PivotTo(o, cf) rawOf(o).pivot = cf end
    function M.Destroy(o)
        local r = rawOf(o)
        if r.dead then return end
        if r.ev.Destroying then for _, f in r.ev.Destroying.list do T.spawn(f) end end
        for _, k in table.clone(r.kids) do k:Destroy() end
        o.Parent = nil
        r.dead = true
    end

    local ws = { Terrain = { Name = "Terrain" }, kids = {} }
    function ws:FindFirstChild(k)
        if k == "Bricks" then return bricks end
        for _, x in ws.kids do if x.Name == k then return x end end
        return nil
    end
    ws.CurrentCamera = { CFrame = CF.new(0, 0, 0) }
    if not opt.oldEngine then
        function ws:GetPartBoundsInBox(cf, size, only)
            assert(only.FilterDescendantsInstances[1] == bricks)
            local lo, hi, o = cf.Position - size / 2, cf.Position + size / 2, {}
            for b in all do
                local m, n = b.Position - b.Size / 2, b.Position + b.Size / 2
                if b.Parent and m.X < hi.X and n.X > lo.X and m.Y < hi.Y and n.Y > lo.Y and m.Z < hi.Z and n.Z > lo.Z then table.insert(o, b) end
            end
            return o
        end
    end
    function ws:Raycast() return { Position = V3.new(0, 0, 0) } end
    local gui = instance("Folder")
    local files = opt.files or {}
    local json = require("@lune/serde")
    local keys = {}
    local services = {
        RunService = { Stepped = sig(stepped), Heartbeat = sig(heartbeat) },
        Players = { LocalPlayer = me },
        UserInputService = { TouchEnabled = opt.mobile or opt.touchPC or false, KeyboardEnabled = not opt.mobile, InputChanged = sig({}), InputBegan = sig(keys) },
        TextChatService = { ChatVersion = "legacy" },
        LocalizationService = { RobloxLocaleId = opt.locale or "en-us", SystemLocaleId = "en-us" },
        HttpService = { JSONEncode = function(_, t) return json.encode("json", t) end, JSONDecode = function(_, t) return json.decode("json", t) end, UrlEncode = function(_, t) return t end },
        AssetService = {
            CreateEditableImageAsync = function(_, id)
                T.wait(0.2)
                if opt.locked then error("no permission") end
                local im = (opt.images or {})[id]
                if not im then error("asset " .. tostring(id) .. " is not an image") end
                return { Size = rb.Vector2.new(im.w, im.h), ReadPixelsBuffer = function() return im.buf end, Destroy = function() end }
            end,
            -- opt.meshes: ID -> true, all of them a box of 4 x 2 x 2 with a picture on it
            CreateEditableMeshAsync = function(_, id)
                T.wait(0.1)
                if not opt.meshes or not opt.meshes[id] then error("no access to mesh " .. tostring(id)) end
                local faces = { { 0, 1, 3 }, { 0, 3, 2 }, { 4, 5, 7 }, { 4, 7, 6 }, { 0, 1, 5 }, { 0, 5, 4 }, { 2, 3, 7 }, { 2, 7, 6 }, { 0, 2, 6 }, { 0, 6, 4 }, { 1, 3, 7 }, { 1, 7, 5 } }
                return {
                    GetVertices = function() return { 0, 1, 2, 3, 4, 5, 6, 7 } end,
                    GetPosition = function(_, v) return V3.new(v % 2 * 4, v // 2 % 2 * 2, v // 4 * 2) end,
                    GetFaces = function() return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } end,
                    GetFaceVertices = function(_, f) return faces[f] end,
                    GetFaceUVs = function() return { 1, 2, 3 } end,
                    GetUV = function(_, u) return rb.Vector2.new(u / 4, 0.5) end,
                    Destroy = function() end,
                }
            end,
        },
    }
    services.InsertService = { GetFreeModelsAsync = function(_, words) if not opt.free then error("no") end return { { TotalCount = 1, Results = { { AssetId = 9, Name = words } } } } end, GetFreeDecalsAsync = function(_, words, page) T.wait(0.1) if not opt.free then error("no") end return { { TotalCount = 21, Results = opt.free(words, page) } } end }
    local chats, said, others = { Me = {}, Admin = {} }, {}, { me, { Name = "Admin", DisplayName = "Admin", UserId = 5 } }
    for _, player in others do player.Chatted = sig(chats[player.Name]) end
    services.Players.GetPlayers = function() return others end
    services.Players.PlayerAdded = sig({})
    services.ReplicatedStorage = { DefaultChatSystemChatEvents = { SayMessageRequest = { FireServer = function(_, m) table.insert(said, m) end } } }
    hrp.CFrame = CF.new(0, 3, 0)
    hrp.Position = V3.new(0, 3, 0)
    local env = { task = T, os = { clock = function() return now end, time = function() return (opt.date or 1e9) + now // 1 end }, Vector3 = V3, Vector2 = rb.Vector2, CFrame = CF, Color3 = C3,
        UDim = rb.UDim, UDim2 = rb.UDim2, ColorSequence = rb.ColorSequence, ColorSequenceKeypoint = rb.ColorSequenceKeypoint,
        Enum = setmetatable({ NormalId = { Right = "R", Top = "T", Back = "B", Left = "L" }, ChatVersion = { TextChatService = "new" }, ResamplerMode = { Pixelated = 1 } },
            { __index = function(_, k) return rb.Enum[k] end }),
        Instance = { new = instance }, Content = { fromAssetId = function(i) return i end },
        OverlapParams = { new = function() return {} end }, RaycastParams = { new = function() return {} end }, workspace = ws, gethui = function() return gui end, warn = function() end, print = function(...) files.printed = ... if opt.dbg then print(...) end end, setclipboard = function(m) files.clip = m end,
        readfile = function(f) return files[f] or error("no file") end, writefile = function(f, t) files[f] = t end,
        game = { GetService = function(_, n) return services[n] end, GetObjects = function(_, u) return opt.objects and opt.objects(u, instance) or {} end, HttpGet = function(_, u) T.wait(0.1) return opt.web and opt.web(u) or error("offline") end } }
    local src = fs.readFile(file) .. [[

return { C = C, toBlocks = toBlocks, makeBlocks = makeBlocks, voxBlocks = voxBlocks, voxelize = voxelize, simplify = simplify, cut = cutBackground, estimate = estimate, text = textGrid, SHAPES = SHAPES, shapeGrid = shapeGrid,
    report = function() return report end, guardOn = function() return guard end, patrol = patrol, learned = learned, run = runBuild, remove = runRemove, stop = function(v) stop = v end, up = function(v) upright = v end,
    state = function() return { busy = busy, status = statusL.Text, grid = lastGrid, base = lastBase, model = model, size = size, n = curN, raw = lastRaw } end,
    ui = { id = idBox, text = textBox, sizes = sizes, sizeBox = sizeBox, import = importB, auto = autoB, stop = stopB, undo = undoB, move = moveB, clear = clearB,
        rotate = rotateB, up = upB, down = downB, dir = dirB, speed = speedB, detail = detailB, bg = bgB, tabs = tabs, list = list, refresh = refreshB, saveBox = saveBox, save = saveB, more = more, status = statusL, mirror = mirrorB, copies = copiesB, guard = guardB, hex = hexBox, picture = pictureB, wipe = wipeB, board = boardB, saves = saveList, shapes = shapeList, thick = thickB, style = styleB, left = leftB, right = rightB, far = farB, near = nearB, main = main, body = body, foot = foot, scale = scale, gui = gui, close = closeB, bar = bar, fill = fill, swatches = colorRow } }]]
    local W = { said = said, chat = function(name, text) for f in chats[name] do f(text) end end,
        clearinv = function() for _, t in tools do t.Parent = nil end end, giveTools = function() for _, t in tools do t.Parent = bp end end,
        stats = stats, all = all, me = me, hum = hum, hrp = hrp, respawn = spawnChar, at = at, files = files, ws = ws, gui = gui, wait = T.wait, now = function() return now end }
    local chunk = luau.load(luau.compile(src, { optimizationLevel = 1, debugLevel = 2 }), { environment = env, injectGlobals = true, debugName = "script" })
    T.spawn(function() W.api = chunk() end)
    -- presses a button (or fires another event) and waits until the script is idle again
    function W.fire(o, ev) for _, f in rawOf(o).ev[ev or "Activated"].list do T.spawn(f) end end
    function W.press(o, ev) W.fire(o, ev) T.wait(0.05) while W.api.state().busy do T.wait(0.05) end return W.api.state().status end
    W.raw = rawOf
    W.key = function(code, typing) for f in keys do f({ KeyCode = code }, typing) end end
    W.brick, W.added = mk, added
    function W.go(f)
        local fin, t0 = false, now
        running = true
        T.spawn(function() f() fin = true end)
        while not fin do local e = pop() now = math.max(now, e.t) e.f() if now - t0 > (opt.longest or 20000) then error("sim hang: " .. W.api.state().status) end end
        return now - t0
    end
    function W.settle() W.go(function() T.wait(5) end) end
    return W
end

-- picture with shapes, gradient and noise
local function image(n, style)
    local g = { image = true, n = n }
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
        if a > 0 then g[y * n + x + 1] = c end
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
