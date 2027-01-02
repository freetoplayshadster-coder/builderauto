-- Clicks through the real menu on a mock Roblox. Run from the repo root: lune run tests/ui
local M = require("./sim")
local V3, CF, C3 = M.V3, M.CF, M.C3
local passed, bad = 0, 0
local function ok(name, cond, extra)
    if cond then passed += 1 else bad += 1 print("FAIL", name, extra) end
end

local function picture(w, h, f)
    local buf = buffer.create(w * h * 4)
    for y = 0, h - 1 do for x = 0, w - 1 do
        local r, g, b, a = f(x / w, y / h)
        for i, v in { r, g, b, a or 255 } do buffer.writeu8(buf, (y * w + x) * 4 + i - 1, math.clamp(math.floor(v), 0, 255)) end
    end end
    return { w = w, h = h, buf = buf }
end
local function photo(u, v)
    local k = math.noise(u * 7, v * 7, 1) * 90 + math.noise(u * 40, v * 40, 2) * 25
    return 130 + k + u * 60, 110 + k, 90 + k * 0.5 + v * 80
end
local images = {
    [1] = picture(256, 256, photo),
    [2] = picture(400, 200, photo),
    [3] = picture(128, 128, function(u, v) -- red ball with a white dot on white
        local r = math.sqrt((u - .5) ^ 2 + (v - .5) ^ 2)
        if r < .1 then return 255, 255, 255 elseif r < .35 then return 220, 30, 30 end
        return 252, 252, 255
    end),
    [4] = picture(64, 64, function() return 0, 0, 0, 0 end),
    [5] = picture(100, 300, photo),
    [6] = picture(64, 64, function(u, v)
        if v < .2 then return 40, 200, 60 elseif u < .5 then return 220, 30, 30 end
        return 40, 60, 220
    end),
}
local function count(W) local n = 0 for b in W.all do n += b.SSize.X * b.SSize.Y * b.SSize.Z end return n end
local function cellsOf(g) local n = 0 for k in g do if type(k) == "number" then n += 1 end end return n end
local function open(opt)
    opt = opt or {}
    opt.ping, opt.images = opt.ping or .1, images
    local W = M.world("BluePrintAuto.lua", opt)
    W.ui = W.api.ui
    function W.import(id) W.ui.id.Text = tostring(id) return W.press(W.ui.import) end
    function W.built() -- does the world match the grid that was built?
        local s = W.api.state()
        local blocks = W.api.makeBlocks(s.grid, s.n, s.base)
        W.wait(3)
        return M.check(W, blocks)
    end
    return W
end
local function test(name, opt, f)
    local W = open(opt)
    W.go(function() f(W, W.ui) end)
    return W
end

local files = {}
test("image build and undo", { files = files }, function(W, ui)
    ok("no id", W.press(ui.import):find("Type an ID"))
    ok("auto without import", W.press(ui.auto):find("Import first"))
    ok("undo with nothing", W.press(ui.undo):find("Nothing to undo"))
    ok("transparent", W.import(4):find("transparent"), W.api.state().status)
    ok("bad id", W.import(99):find("Can't read"), W.api.state().status)

    local s = W.import(1)
    ok("preview", s:find("Preview ready: 16x16"), s)
    ok("preview parts", W.api.state().model and #W.raw(W.api.state().model).kids > 10)
    W.press(ui.sizes[32])
    s = W.import(1)
    ok("32", s:find("32x32"), s)
    local high = tonumber(s:match("(%d+) blocks"))
    s = W.press(ui.detail) local medium = tonumber(s:match("(%d+) blocks"))
    s = W.press(ui.detail) local low = tonumber(s:match("(%d+) blocks"))
    s = W.press(ui.detail) local full = tonumber(s:match("(%d+) blocks"))
    ok("detail lowers blocks", full > high and high > medium and medium > low, `{full} {high} {medium} {low}`)
    print("detail 32x32 blocks: full", full, "high", high, "medium", medium, "low", low)
    W.press(ui.detail)

    W.fire(ui.auto) W.wait(3)
    ok("bar shows", ui.bar.Visible and ui.fill.Size.X.Scale > 0 and ui.fill.Size.X.Scale < 1)
    while W.api.state().busy do W.wait(.1) end
    ok("built", W.api.state().status:find("^Done"), W.api.state().status)
    print(W.api.state().status)
    print(W.files.clip)
    ok("report", W.files.clip and W.files.clip:find("487 blocks in"), W.files.clip)
    ok("bar hides", not ui.bar.Visible)
    W.wait(.1) -- the simulated character moves on the next frame
    ok("went home", (W.hrp.Position - V3.new(0, 3, 0)).Magnitude < 1, W.hrp.Position)
    local wrong, extra = W.built()
    ok("world matches", wrong == 0 and extra == 0, `{wrong} {extra}`)
    ok("full picture", count(W) == 1024, count(W))
    s = W.press(ui.auto)
    ok("rebuild is instant", s:find("^Done") and s:find("in 0s") or s:find("in 1s"), s)

    ok("undo asks first", W.press(ui.undo):find("Undo again") and count(W) == 1024, W.api.state().status)
    s = W.press(ui.undo)
    ok("undo removes all", s:find("^Removed") and count(W) == 0, s .. count(W))
    print(s)
    ok("nothing left to undo", W.press(ui.undo):find("Nothing"))
    W.press(ui.speed) W.press(ui.dir)
end)
test("settings are kept", { files = files }, function(W, ui)
    ok("speed", ui.speed.Text == "Speed: Fast", ui.speed.Text)
    ok("direction", ui.dir.Text == "Direction: Up", ui.dir.Text)
    ok("size", W.api.state().size == 32)
end)
test("broken settings file", { files = { ["BluePrintSettings.json"] = '{"size":"x","speed":99,"detail":-1}' } }, function(W, ui)
    ok("defaults", W.api.state().size == 16 and ui.speed.Text == "Speed: Normal" and ui.detail.Text == "Detail: High")
end)

test("shapes and background", {}, function(W, ui)
    W.press(ui.sizes[32])
    W.import(2)
    ok("wide keeps shape", cellsOf(W.api.state().raw) == 32 * 16, cellsOf(W.api.state().raw))
    W.import(5)
    ok("tall keeps shape", cellsOf(W.api.state().raw) == 32 * 11, cellsOf(W.api.state().raw))
    W.press(ui.dir)
    W.import(2)
    ok("standing touches ground", W.api.state().raw[31 * 32 + 1] ~= nil and W.api.state().raw[1] == nil)
    local s = W.press(ui.auto)
    ok("standing built", s:find("^Done"), s)
    local wrong, extra = W.built()
    ok("standing matches", wrong == 0 and extra == 0, `{wrong} {extra}`)
    local low = math.huge
    for b in W.all do low = math.min(low, b.SPos.Y - b.SSize.Y / 2) end
    ok("bottom on the floor", low == 0, low)

    W.import(3)
    s = W.press(ui.bg)
    local cells = cellsOf(W.api.state().grid)
    ok("background gone, inner white kept", cells > 350 and cells < 420 and W.api.state().grid[16 * 32 + 17].G > .9, cells)
    s = W.import(1)
    ok("no plain background", s:find("No plain background") and cellsOf(W.api.state().grid) == 1024, s)
    ui.sizeBox.Text = "47" W.press(ui.sizeBox, "FocusLost")
    ok("custom size", W.api.state().size == 48)
    ui.sizeBox.Text = "9999" W.press(ui.sizeBox, "FocusLost")
    ok("custom size limit", W.api.state().size == 128)
    ui.sizeBox.Text = "abc" W.press(ui.sizeBox, "FocusLost")
    ok("nonsense size ignored", W.api.state().size == 128)
end)

test("text", {}, function(W, ui)
    W.press(ui.tabs.Text)
    ok("empty text", W.press(ui.import):find("Type some text"))
    ui.text.Text = "Hi MuZo <3"
    for _, b in W.raw(ui.swatches).kids do if W.raw(b).class == "TextButton" and b.LayoutOrder and #W.raw(b).kids == 3 then W.press(b) end end
    local s = W.press(ui.import)
    ok("text preview", s:find("Text ready"), s)
    local seen, n = {}, 0
    for k, c in W.api.state().grid do if type(k) == "number" and not seen[tostring(c)] then seen[tostring(c)] = true n += 1 end end
    ok("rainbow letters", n == 7, n)
    s = W.press(ui.auto)
    ok("text built", s:find("^Done"), s)
    local wrong, extra = W.built()
    ok("text matches", wrong == 0 and extra == 0, `{wrong} {extra}`)
    s = W.press(ui.detail)
    ok("detail keeps text", W.api.state().grid ~= nil)
end)

local fs = require("@lune/fs")
local png = fs.readFile("tests/ball.png")
local asked = {}
local function web(url)
    table.insert(asked, url)
    if url:find("thumbnails.roblox.com", 1, true) then
        local id = url:match("assetIds=(%d+)")
        if id == "13" then return '{"data":[{"targetId":13,"state":"Blocked","imageUrl":""}]}' end
        if id == "12" and #asked < 3 then return '{"data":[{"targetId":12,"state":"Pending","imageUrl":""}]}' end
        return '{"data":[{"targetId":11,"state":"Completed","imageUrl":"https://tr.rbxcdn.com/pic"}]}'
    elseif url == "https://tr.rbxcdn.com/pic" or url == "https://site.com/a.png" then return png
    elseif url == "https://site.com/huge.png" then return png:sub(1, 16) .. string.pack(">I4I4", 6000, 4000) .. png:sub(25)
    elseif url:find("^https://wsrv.nl/") and url:find("huge.png", 1, true) then return png
    elseif url == "https://site.com/b.jpg" then return "\255\216\255 jpg"
    elseif url:find("^https://wsrv.nl/") and url:find("b.jpg", 1, true) then return png
    elseif url == "https://site.com/page" then return "<html>" end
    return nil
end
test("locked decals and links", { locked = true, web = web }, function(W, ui)
    local s = W.import(11)
    ok("thumbnail", s:find("Preview ready: 16x16"), s)
    ok("thumbnail pixels", W.api.state().raw[8 * 16 + 9] and W.api.state().raw[8 * 16 + 9].R > .7 and not W.api.state().raw[1])
    s = W.press(ui.auto)
    ok("thumbnail built", s:find("^Done"), s)
    asked = {}
    ok("thumbnail not ready at first", W.import(12):find("Preview ready"), W.api.state().status)
    ok("blocked", W.import(13):find("Blocked"), W.api.state().status)
    ok("png link", W.import("https://site.com/a.png"):find("Preview ready"), W.api.state().status)
    asked = {}
    ok("jpg link", W.import("https://site.com/b.jpg"):find("Preview ready"), W.api.state().status)
    ok("jpg went through the converter", #asked == 2 and asked[2]:find("wsrv"))
    asked = {}
    ok("huge png goes through the converter", W.import("https://site.com/huge.png"):find("Preview ready") and #asked == 2 and asked[2]:find("wsrv"), W.api.state().status)
    ok("page link", W.import("https://site.com/page"):find("doesn't lead to a picture"), W.api.state().status)
    asked = {}
    ok("roblox link is an ID", W.import("https://create.roblox.com/store/asset/11/Name"):find("Preview ready") and asked[1]:find("assetIds=11"), W.api.state().status)
    ok("failed import keeps the old preview", W.import(13):find("Error") and W.api.state().model ~= nil)
end)

test("stop, keep going, undo", {}, function(W, ui)
    W.press(ui.sizes[32]) W.import(1)
    W.fire(ui.auto) W.wait(4)
    local s = W.press(ui.stop)
    ok("stopped", s:find("^Stopped"), s)
    s = W.press(ui.auto)
    ok("continued", s:find("^Done"), s)
    local wrong, extra = W.built()
    ok("continued matches", wrong == 0 and extra == 0, `{wrong} {extra}`)
    W.press(ui.undo) W.fire(ui.undo) W.wait(1)
    s = W.press(ui.stop)
    ok("undo stopped", s:find("^Stopped") and count(W) > 0, s)
    W.press(ui.undo) s = W.press(ui.undo)
    ok("undo finished", count(W) == 0, s)
end)

test("undo right after stop leaves nothing", {}, function(W, ui)
    W.press(ui.sizes[32]) W.import(1)
    W.fire(ui.auto) W.wait(3.3) W.press(ui.stop)
    W.press(ui.undo) W.press(ui.undo) W.wait(2)
    ok("no leftovers", count(W) == 0, count(W))
end)

test("two builds, undo only the last, moved and rotated", {}, function(W, ui)
    W.import(1) W.press(ui.auto)
    ok("first", count(W) == 256, count(W))
    W.hrp.CFrame = CF.new(200, 3, 0) W.wait(.2)
    W.import(2) W.press(ui.move) W.press(ui.rotate) W.press(ui.up)
    local s = W.press(ui.auto)
    ok("second", count(W) == 256 + 128, s)
    W.press(ui.undo) W.press(ui.undo)
    ok("first one stays", count(W) == 256, count(W))
end)

test("model", { objects = function(u, new)
    local function box(sz, cf, col)
        local p = new("Part")
        p.Size, p.CFrame, p.Color, p.Transparency, p.Shape = sz, cf, col, 0, 1
        return p
    end
    local m = new("Model")
    local rb = require("@lune/roblox")
    for _, p in { box(V3.new(4, 1, 4), CF.new(0, 0, 0), C3.new(1, 0, 0)), box(V3.new(1, 6, 1), CF.new(0, 3, 0), C3.new(0, 1, 0)) } do
        p.Shape = rb.Enum.PartType.Block
        p.Parent = m
    end
    return { m }
end }, function(W, ui)
    local s = W.import(77)
    ok("model preview", s:find("3D"), s)
    s = W.press(ui.auto)
    ok("model built", s:find("^Done"), s)
    local wrong, extra = W.built()
    ok("model matches", wrong == 0 and extra == 0, `{wrong} {extra}`)
end)

test("no delete tool, close while building", { noDelete = true }, function(W, ui)
    W.import(1)
    W.press(ui.auto) W.press(ui.undo)
    local s = W.press(ui.undo)
    ok("needs delete tool", s:find("Delete tool"), s)
    W.import(1) W.fire(ui.auto) W.wait(1)
    W.press(ui.close) W.wait(2)
    ok("closes cleanly", not W.api.state().busy and #W.gui:GetChildren() == 0)
end)

local function child(o, text)
    for _, k in o:GetDescendants() do
        if k:IsA("TextButton") and k.Text:find(text, 1, true) then return k end
    end
    return nil
end

-- a button in the row of one save
local function saved(ui, name, button)
    for _, f in ui.saves:GetChildren() do
        if f:IsA("Frame") and child(f, name .. " (") then return button and child(f, button) or child(f, name .. " (") end
    end
    return nil
end

test("shapes", {}, function(W, ui)
    W.press(ui.tabs.Shapes)
    ok("speed uses the whole row", ui.speed.Size.X.Scale == 1)
    W.press(ui.tabs.ID)
    ok("speed shares its row", ui.speed.Size.X.Scale == .5 and ui.dir.Size.X.Scale == .5)
    W.press(ui.tabs.Shapes)
    ok("import hidden", not ui.import.Visible and ui.auto.Parent.Visible)
    local names = {}
    for _, b in ui.shapes:GetChildren() do if b:IsA("TextButton") then table.insert(names, b) end end
    ok("shape count", #names == #W.api.SHAPES, #names)
    for _, b in names do
        local s = W.press(b)
        ok("shape " .. b.Text, s:find("ready") and W.api.state().model, s)
    end
    W.press(child(ui.shapes, "Stairs"))
    local at = W.api.state().base.Position
    local tallest = 0
    for _, k in W.raw(W.api.state().model).kids do
        if k.CFrame.Position.Z + k.Size.Z / 2 > at.Z + 7 then tallest = math.max(tallest, k.CFrame.Position.Y + k.Size.Y / 2) end
    end
    ok("stairs start near you", tallest > 0 and tallest < 8, tallest)
    for _, name in { "Ball", "Star", "Stairs", "Tree", "Spiral" } do
        W.press(child(ui.shapes, name))
        W.press(ui.rotate)
        local before = count(W)
        local s = W.press(ui.auto)
        ok(name .. " built", s:find("^Done"), s)
        local wrong, extra = W.built()
        ok(name .. " matches", wrong == 0 and extra == 0 and count(W) > before, `{wrong} {extra}`)
        W.press(ui.undo) W.press(ui.undo)
        ok(name .. " undone", count(W) == 0)
    end
end)

-- every cell that must be there is built once in its own color, and blocks only stick into hidden cells
local function covers(W, g)
    local blocks = W.api.voxBlocks(g, CF.new(0, 0, 0))
    local got, twice = {}, 0
    for _, k in blocks do
        local lo = k.center - k.size / 2
        for x = lo.X, lo.X + k.size.X - 1 do for y = lo.Y, lo.Y + k.size.Y - 1 do for z = lo.Z, lo.Z + k.size.Z - 1 do
            local i = (y * g.D + (g.D // 2 - z - 1)) * g.W + (g.W // 2 - x - 1) + 1
            if got[i] then twice += 1 end
            got[i] = k.color
        end end end
    end
    local missing, outside = 0, 0
    for i, c in g do
        if type(i) == "number" and (not got[i] or math.abs(got[i].R - c.R) + math.abs(got[i].G - c.G) + math.abs(got[i].B - c.B) > .2) then missing += 1 end
    end
    for i in got do if not g[i] and not (g.free and g.free[i]) then outside += 1 end end
    return missing == 0 and outside == 0 and twice == 0, `missing {missing} outside {outside} twice {twice}`, #blocks
end
test("no gaps in shapes and meshes", {}, function(W, ui)
    for _, s in W.api.SHAPES do
        for _, n in { 8, 20, 33 } do
            local good, why = covers(W, W.api.shapeGrid(s, n, C3.new(1, 0, 0)))
            ok(s[1] .. " " .. n, good, why)
        end
    end
    -- a closed box with a different color on every side, as a mesh
    local tris = {}
    local function quad(a, b, c, d, col) table.insert(tris, { a = a, b = b, c = c, color = col }) table.insert(tris, { a = a, b = c, c = d, color = col }) end
    local p = {}
    for i = 0, 7 do p[i] = V3.new(i % 2, i // 2 % 2, i // 4) end
    quad(p[0], p[1], p[3], p[2], C3.new(1, 0, 0)) quad(p[4], p[5], p[7], p[6], C3.new(0, 1, 0))
    quad(p[0], p[2], p[6], p[4], C3.new(0, 0, 1)) quad(p[1], p[3], p[7], p[5], C3.new(1, 1, 0))
    quad(p[0], p[1], p[5], p[4], C3.new(0, 1, 1)) quad(p[2], p[3], p[7], p[6], C3.new(1, 0, 1))
    local g = W.api.voxelize(tris, {}, 12)
    local inside = 0
    for _ in g.free do inside += 1 end
    ok("mesh is hollow inside", inside == 1000, inside)
    ok("mesh covered", covers(W, g))
    table.remove(tris) table.remove(tris) -- open at the top: now you can look in
    g = W.api.voxelize(tris, {}, 12)
    ok("open mesh has no hidden cells", next(g.free) == nil)
end)

-- what the player sees: rows of # and ., for each way they can look
for _, yaw in { 0, 90, 180, 270 } do
    test("text faces the player, turned " .. yaw, {}, function(W, ui)
        local cf = CF.new(0, 3, 0) * CF.Angles(0, math.rad(yaw), 0)
        W.hrp.CFrame = cf W.wait(.1)
        W.press(ui.tabs.Text) W.press(ui.dir)
        ui.text.Text = "F"
        W.press(ui.import)
        local f = cf.LookVector
        local rows, lo = {}, math.huge
        for _, k in W.raw(W.api.state().model).kids do
            local p, s = k.CFrame.Position, k.Size
            for x = p.X - s.X / 2 + .5, p.X + s.X / 2 do for y = p.Y - s.Y / 2 + .5, p.Y + s.Y / 2 do for z = p.Z - s.Z / 2 + .5, p.Z + s.Z / 2 do
                local a = math.floor(x * math.round(-f.Z) + z * math.round(f.X) + .25)
                rows[y // 1] = rows[y // 1] or {}
                rows[y // 1][a] = true
                lo = math.min(lo, a)
            end end end
        end
        local see = {}
        for y = 6, 0, -1 do
            local l = ""
            for a = lo, lo + 4 do l ..= rows[y][a] and "#" or "." end
            table.insert(see, l)
        end
        ok("F reads right", table.concat(see, " ") == "##### #.... #.... ####. #.... #.... #....", table.concat(see, " "))
    end)
end

test("thick and style", {}, function(W, ui)
    W.import(1)
    local plain = W.api.state().grid[100]
    while ui.style.Text ~= "Style: Gray" do W.press(ui.style) end
    local c = W.api.state().grid[100]
    ok("gray", math.abs(c.R - c.G) < .01 and math.abs(c.G - c.B) < .01 and math.abs(plain.R - plain.B) > .02, `{plain} {c}`)
    W.press(ui.thick) W.press(ui.thick)
    local s = W.press(ui.auto)
    ok("thick flat built", s:find("^Done") and count(W) == 16 * 16 * 4, count(W))
    local low, high = math.huge, 0
    for b in W.all do low = math.min(low, b.SPos.Y - b.SSize.Y / 2) high = math.max(high, b.SPos.Y + b.SSize.Y / 2) end
    ok("thick goes up", low == 0 and high == 4, `{low} {high}`)
    W.press(ui.undo) W.press(ui.undo)
    W.press(ui.dir) W.press(ui.tabs.Text)
    ui.text.Text = "Hi"
    W.press(ui.import)
    s = W.press(ui.auto)
    local near, far = -math.huge, math.huge
    for b in W.all do near = math.max(near, b.SPos.Z + b.SSize.Z / 2) far = math.min(far, b.SPos.Z - b.SSize.Z / 2) end
    ok("thick text", s:find("^Done") and near - far == 4, `{near} {far} {s}`)
end)

test("colors and pictures on shapes", {}, function(W, ui)
    W.press(ui.tabs.Shapes)
    W.press(ui.picture)
    ok("needs a picture first", W.press(child(ui.shapes, "Ball")):find("Import a picture"), W.api.state().status)
    ui.hex.Text = "#f80"
    W.press(ui.hex, "FocusLost")
    W.press(child(ui.shapes, "Ball"))
    local c = select(2, next(W.raw(W.api.state().model).kids)).Color
    ok("own color", math.abs(c.R - 1) < .02 and math.abs(c.G - 136 / 255) < .02 and c.B < .02, c)
    W.press(ui.tabs.ID) W.press(ui.sizes[32]) W.import(3)
    W.press(ui.tabs.Shapes) W.press(child(ui.shapes, "Ball"))
    W.press(ui.right) W.press(ui.right)
    local at = W.api.state().base.Position
    W.press(ui.picture)
    local s, g = W.api.state(), W.api.state().grid
    ok("redrawn in the same place", s.base.Position == at and s.status:find("Ball ready"), s.status)
    local red, white = 0, 0
    for i, v in g do if type(i) == "number" then if v.R > .7 and v.G < .3 then red += 1 elseif v.G > .9 then white += 1 end end end
    ok("ball shows the picture", red > 100 and white > 100, `{red} {white}`)
    ok("built", W.press(ui.auto):find("^Done"), W.api.state().status)
    local wrong, extra = W.built()
    ok("picture ball matches", wrong == 0 and extra == 0, `{wrong} {extra}`)
    W.press(ui.tabs.Text)
    ui.text.Text = "OK"
    ok("text with picture", W.press(ui.import):find("Text ready"), W.api.state().status)
end)

test("picture fill is not mirrored", {}, function(W, ui)
    W.import(6) -- red left, blue right, green on top
    W.press(ui.tabs.Shapes) W.press(ui.picture)
    for _, name in { "Wall", "Floor" } do
        W.press(child(ui.shapes, name))
        local s = W.api.state()
        local seen = {}
        for _, k in W.raw(s.model).kids do
            local p = k.CFrame.Position - s.base.Position
            local up = name == "Wall" and p.Y - 4 or -p.Z
            local spot = up > 5 and "top" or name == "Wall" and up > 2.5 and "top" or p.X < 0 and "left" or "right"
            local c = k.Color
            seen[spot] = c.R > .6 and "red" or c.B > .6 and "blue" or c.G > .6 and "green" or "?"
        end
        if name == "Wall" then ok("wall", seen.left == "red" and seen.right == "blue", `{seen.left} {seen.right}`)
        else ok("floor", seen.left == "red" and seen.right == "blue" and seen.top == "green", `{seen.left} {seen.right} {seen.top}`) end
    end
end)

test("guard", {}, function(W, ui)
    W.import(3)
    ok("guard on", W.press(ui.guard):find("Guard on"))
    W.fire(ui.auto)
    local t = W.now()
    repeat W.wait(.2) until W.api.state().status:find("^Guarding") or W.now() - t > 100
    ok("guards after the build", W.api.state().status:find("Guarding your build %(0"), W.api.state().status)
    local n, gone = count(W), 0
    for b in table.clone(W.all) do if gone < 5 then gone += 1 W.all[b] = nil b.Parent = nil end end
    ok("blocks were deleted", count(W) < n)
    t = W.now()
    repeat W.wait(.2) until W.api.state().status:find("%(5 repaired") or W.now() - t > 60
    ok("repaired", count(W) == n and W.api.state().status:find("5 repaired"), W.api.state().status)
    W.press(ui.stop)
    W.wait(1)
    ok("stop ends it", not W.api.state().busy and W.api.state().status:find("Stopped guarding"), W.api.state().status)
end)

local guardFiles = {}
test("guard against griefers", { files = guardFiles }, function(W, ui)
    local function by(name, pos, size) local b = W.brick(pos, size, C3.new(1, 0, 0)) b.Parent = { Name = name } return b end
    local function alive(b) return W.all[b] ~= nil end
    W.import(3)
    local base = W.api.state().base.Position
    local neighbor = by("Neighbor", base + V3.new(1.5, 4.5, .5), V3.one) -- was there before the build
    W.press(ui.guard)
    W.fire(ui.auto)
    local function status() return W.api.state().status end
    local function until_(text, most) local t = W.now() repeat W.wait(.1) until status():find(text) or W.now() - t > most return W.now() - t end
    until_("^Guarding", 100)
    local blocks = {}
    for b in W.all do if b ~= neighbor then table.insert(blocks, b) end end
    table.sort(blocks, function(m, n) return m.SPos.X * 1000 + m.SPos.Z < n.SPos.X * 1000 + n.SPos.Z end)
    local n = count(W)
    -- one brick on top of the build, one hanging above it, one far away
    local top, above, far = by("Griefer", base + V3.new(.5, 1.5, .5), V3.one), by("Griefer", base + V3.new(3.5, 7.5, 3.5), V3.new(4, 1, 4)), by("Griefer", base + V3.new(60, .5, 0), V3.one)
    for f in W.added do f(top) end
    local took = until_("2 added blocks deleted", 30)
    ok("added blocks go", not alive(top) and not alive(above) and took < 8, `{took} {status()}`)
    ok("names the griefer", status():find("Last added by Griefer"), status())
    ok("leaves the neighbors alone", alive(neighbor) and alive(far))
    -- painted, another material, made bigger, deleted
    blocks[1].Color = C3.new(0, 0, 0)
    blocks[2].Material, blocks[2].material = "neon", "neon"
    blocks[3].Size += V3.new(0, 1, 0) blocks[3].Position += V3.new(0, .5, 0) blocks[3].SSize, blocks[3].SPos = blocks[3].Size, blocks[3].Position
    W.all[blocks[4]] = nil blocks[4].Parent = nil
    until_("4 repaired", 60)
    W.wait(1)
    W.all[neighbor], W.all[far] = nil, nil
    local wrong, extra = W.built()
    ok("everything is right again", wrong == 0 and extra == 0 and count(W) == n - 1, `{wrong} {extra} {count(W)} {n} {status()}`)
    W.press(ui.stop) W.wait(1)
    ok("tells what it did", status():find("4 blocks were repaired and 3 added ones deleted"), status())
    -- while nobody was watching
    local late = by("Griefer", base + V3.new(2.5, 1.5, .5), V3.one)
    W.press(ui.guard) W.wait(3)
    ok("guard off leaves it", alive(late))
    W.fire(ui.guard)
    until_("1 added blocks deleted", 30)
    ok("guard on again starts right away", not alive(late), status())
    W.press(ui.stop)
end)

test("guard stays on", { files = guardFiles }, function(W, ui)
    ok("remembered", W.api.guardOn(), guardFiles["BluePrintSettings.json"])
end)

test("guard without the Delete tool or fast search", { noDelete = true, oldEngine = true }, function(W, ui)
    W.import(3)
    local base = W.api.state().base.Position
    W.press(ui.guard) W.fire(ui.auto)
    local function status() return W.api.state().status end
    local t = W.now() repeat W.wait(.2) until status():find("^Guarding") or W.now() - t > 100
    W.brick(base + V3.new(.5, 1.5, .5), V3.one, C3.new(1, 0, 0)).Parent = { Name = "Griefer" }
    t = W.now() repeat W.wait(.2) until status():find("need the Delete tool") or W.now() - t > 30
    ok("says so and keeps repairing", status():find("need the Delete tool") and status():find("^Guarding"), status())
    W.press(ui.stop)
end)

for _, cap in { 8, 11, 0 } do
    test("blocks no longer than " .. cap, { cap = cap > 0 and cap or nil }, function(W, ui)
        local before = 0
        for i, name in { "Wall", "Arch", "Cube" } do
            W.hrp.CFrame = CF.new(0, 3, i * 60) W.wait(.2)
            local shape
            for _, s in W.api.SHAPES do if s[1] == name then shape = s end end
            local blocks, want, failed = nil, {}, nil
            W.go(function() blocks = W.api.voxBlocks(W.api.shapeGrid(shape, 20, C3.fromRGB(200, 50, 50)), CF.new(100 * i, 0, 40)) end)
            local longest = 0
            for n, b in blocks do want[n] = { size = b.size, center = b.center, color = b.color } longest = math.max(longest, b.size.X, b.size.Y, b.size.Z) end
            local t = W.go(function() _, failed = W.api.run(blocks, function() end) end)
            W.settle()
            local wrong, extra = M.check(W, want)
            extra -= before -- what was built before this one
            for _, b in want do before += b.size.X * b.size.Y * b.size.Z end
            ok(name .. " is right", failed + wrong + extra == 0, `{failed} {wrong} {extra}`)
            ok(name .. " is quick", t < 12, t)
            ok(name .. " knows the limit", i == 1 or longest <= (cap > 0 and cap or 16), longest)
        end
    end)
end

test("chat commands", {}, function(W, ui)
    W.wait(12)
    ok("credit", #W.said == 1 and W.said[1]:find("MuZo"), #W.said)
    local function answers(who, text)
        local n = #W.said
        W.chat(who, text) W.wait(1)
        local answer = #W.said > n and W.said[#W.said] or nil
        W.wait(11)
        return answer
    end
    for _, text in { "clearinv Me", ";clearinv cool", ":clearinv coolbuilder,bob", "clearinv Cool_Builder", ";clearinv all" } do
        ok("answers " .. text, answers("Admin", text) == "Aye mate! Why you clearinv me!", text)
    end
    ok("other commands", answers("Admin", ";kill cool") == "Aye mate! Why you kill me!")
    for _, text in { "clearinv bob", "clearinv co", "kill me", "kill cool", "I will clearinv cool now", "clearinv", "hi", ";kick cool" } do ok("silent at " .. text, answers("Admin", text) == nil, text) end
    ok("not at yourself", answers("Me", ";clearinv me") == nil)
    W.chat("Admin", "clearinv cool") W.chat("Admin", "clearinv cool") W.wait(1)
    local n = #W.said W.chat("Admin", "clearinv cool") W.wait(3)
    ok("doesn't spam", #W.said == n, `{n} {#W.said}`)
    W.wait(12)
    n = #W.said
    W.clearinv() W.wait(5)
    ok("notices empty hands", #W.said == n + 1 and ui.status.Text:find("tools were cleared"), ui.status.Text)
    W.wait(20)
    ok("says it once", #W.said == n + 1)
    W.giveTools() W.wait(3) W.hum.Health = 0 W.wait(1) W.clearinv() W.wait(5) W.respawn() W.hum.Health = 100 W.wait(5)
    ok("dying is not a clearinv", #W.said == n + 1)
    W.press(ui.more.credit)
    ok("can be switched off", answers("Admin", "clearinv cool") == nil)
end)

test("glitch and your name", {}, function(W, ui)
    W.press(ui.sizes[64])
    W.import(1)
    local home = W.hrp.CFrame
    for _, text in { "glitch cool", "GlitchCool_Builder", "glitch me", ";glitch Me" } do
        W.fire(ui.auto) W.wait(2)
        W.chat("Admin", text) W.chat("Me", "glitch bob") W.wait(.5)
        ok("others can't stop you", W.api.state().busy)
        W.chat("Me", text) W.wait(3)
        ok("stops and goes back: " .. text, not W.api.state().busy and (W.hrp.CFrame.Position - home.Position).Magnitude < 1, W.api.state().status)
    end
end)

test("build survives a clearinv", {}, function(W, ui)
    W.press(ui.sizes[64])
    W.import(1)
    local home = W.hrp.CFrame.Position
    local function status() return W.api.state().status end
    W.fire(ui.auto) W.wait(3)
    W.clearinv() W.wait(12)
    ok("build waits for the tools", W.api.state().busy and status():find("^Your tools are gone"), status())
    ok("puts you back on the ground", (W.hrp.CFrame.Position - home).Magnitude < 1)
    local n = count(W) W.wait(60)
    ok("keeps waiting", W.api.state().busy and count(W) == n, status())
    W.giveTools()
    local t = W.now() repeat W.wait(.5) until not W.api.state().busy or W.now() - t > 200
    ok("finishes by itself", status():find("^Done: all"), status())
    W.press(ui.sizes[64]) W.import(2) W.fire(ui.auto) W.wait(3) W.clearinv() W.wait(12)
    W.press(ui.stop) W.wait(3)
    ok("can be stopped while waiting", not W.api.state().busy, status())
end)

test("own chat answer", { files = files }, function(W, ui)
    local function answer(text) local n = #W.said W.chat("Admin", text) W.wait(1) local a = #W.said > n and W.said[#W.said] W.wait(11) return a end
    local function set(text) ui.more.reply.Text = text W.fire(ui.more.reply, "FocusLost") W.wait(.5) end
    W.wait(12)
    set("  stop %command% %user% 100% %what%  ")
    ok("own answer", answer(";jail cool") == "stop jail Admin 100% %what%", W.said[#W.said])
    set(("ş"):rep(200))
    ok("not too long", #ui.more.reply.Text <= 150 and utf8.len(ui.more.reply.Text) ~= nil, #ui.more.reply.Text)
    set("")
    ok("normal answer again", answer(";loopkill cool") == "Aye mate! Why you loopkill me!", W.said[#W.said])
    set("hey %user%")
end)

test("own chat answer is kept", { files = files }, function(W, ui)
    ok("kept", ui.more.reply.Text == "hey %user%", ui.more.reply.Text)
    ui.more.reply.Text = "" W.fire(ui.more.reply, "FocusLost") W.wait(.5)
end)

test("guard survives a clearinv", {}, function(W, ui)
    W.import(3)
    W.press(ui.guard) W.fire(ui.auto)
    local function status() return W.api.state().status end
    local function until_(text, most) local t = W.now() repeat W.wait(.1) until status():find(text) or W.now() - t > most end
    until_("^Guarding", 100)
    local n, gone = count(W), 0
    W.clearinv()
    for b in table.clone(W.all) do if gone < 3 then gone += 1 W.all[b] = nil b.Parent = nil end end
    until_("Missing tools", 30)
    ok("waits for the tools", status():find("^Guarding") and status():find("Missing tools: Build, Shape, Paint"), status())
    W.giveTools()
    until_("3 repaired", 30)
    ok("goes on", count(W) == n and status():find("3 repaired"), status())
    W.press(ui.stop)
end)

test("relief", {}, function(W, ui)
    W.import(1)
    while ui.thick.Text ~= "Thick: Relief" do W.press(ui.thick) end
    local g = W.api.state().grid
    ok("relief is 3D", g.D == 16 and g.H == 4 and W.api.state().status:find("3D 16x4x16"), W.api.state().status)
    local lows, bright = 0, 0
    for x = 0, 15 do for z = 0, 15 do if g[z * 16 + x + 1] or g.free[z * 16 + x + 1] then lows += 1 end end end
    ok("no holes in the ground", lows == 256, lows)
    ok("relief covered", covers(W, g))
    ok("relief built", W.press(ui.auto):find("^Done"), W.api.state().status)
    W.press(ui.dir) W.import(1)
    g = W.api.state().grid
    ok("standing relief", g.D == 4 and g.H == 16, `{g.W} {g.H} {g.D}`)
    ok("standing relief covered", covers(W, g))
    W.press(ui.thick)
    ok("back to flat", ui.thick.Text == "Thick: 1" and W.api.state().grid.image, W.api.state().status)
end)

test("every maze has a way through", {}, function(W)
    local maze
    for _, s in W.api.SHAPES do if s[1] == "Maze" then maze = s end end
    for _, n in { 8, 16, 32, 47 } do
        local g = W.api.shapeGrid(maze, n, C3.new(1, 0, 0))
        local cols = math.max(2, (g.W - 1) // 5)
        local size = cols * 5
        local function wall(i, k) return i < 0 or k < -1 or i > size or k > size + 1 or g[k * g.W + (g.W - 1 - i) + 1] ~= nil and k >= 0 and k <= size end
        local seen, queue, out = {}, { { 2, -1 } }, false
        while #queue > 0 do
            local q = table.remove(queue)
            local i, k = q[1], q[2]
            if k == size + 1 then out = true end
            if not seen[k * 1000 + i] and not wall(i, k) then
                seen[k * 1000 + i] = true
                if k >= 0 then for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do table.insert(queue, { i + d[1], k + d[2] }) end
                else table.insert(queue, { i, 0 }) end
            end
        end
        ok("maze " .. n, out)
    end
end)

test("mirror and copies", {}, function(W, ui)
    W.import(6) -- red left, blue right
    local function side(x) -- the color at the left (-1) or right (1) end, near the player
        local best, col = -math.huge, nil
        for _, k in W.raw(W.api.state().model).kids do
            local p = k.CFrame.Position
            local score = p.X * x + p.Z * .1
            if score > best then best, col = score, k.Color end
        end
        return col.R > .6 and "red" or col.B > .6 and "blue" or "?", best
    end
    ok("before", side(-1) == "red" and side(1) == "blue")
    W.press(ui.mirror)
    ok("mirrored", side(-1) == "blue" and side(1) == "red", `{side(-1)} {side(1)}`)
    W.press(ui.mirror)
    for _, n in { 2, 3 } do W.press(ui.copies) ok("x" .. n, ui.copies.Text == "x" .. n) end
    local s = W.press(ui.auto)
    ok("three built", s:find("^Done") and count(W) == 3 * 256, `{s} {count(W)}`)
    local lo, hi = math.huge, -math.huge
    for b in W.all do lo = math.min(lo, b.SPos.X - b.SSize.X / 2) hi = math.max(hi, b.SPos.X + b.SSize.X / 2) end
    ok("next to each other", hi - lo == 48, hi - lo)
    local wrong, extra = W.built()
    ok("copies match", wrong == 0 and extra == 0, `{wrong} {extra}`)
    -- odd sizes, turned, mirrored and copied: still on whole studs
    W.press(ui.undo) W.press(ui.undo)
    W.press(ui.tabs.Shapes) W.press(ui.mirror) W.press(child(ui.shapes, "Heart")) W.press(ui.rotate)
    s = W.press(ui.auto)
    wrong, extra = W.built()
    ok("turned copies match", s:find("^Done") and wrong == 0 and extra == 0, `{s} {wrong} {extra}`)
    for b in W.all do
        local low = b.SPos - b.SSize / 2
        if (low - V3.new(math.round(low.X), math.round(low.Y), math.round(low.Z))).Magnitude > .01 then ok("on the grid", false, low) break end
    end
end)

local mine = {}
test("save a build", { files = mine }, function(W, ui)
    W.press(ui.tabs.Saves)
    ok("nothing to save", W.press(ui.save):find("haven't built"), W.api.state().status)
    W.press(ui.tabs.Shapes)
    W.press(child(ui.shapes, "Tree")) W.press(ui.auto)
    W.wait(1)
    W.brick(V3.new(60.25, 1, 1), V3.new(1.5, 1, 1), C3.new(1, 0, 0)) -- not on the grid
    W.press(ui.tabs.Saves)
    ui.saveBox.Text = " My tree "
    local s = W.press(ui.save)
    ok("saved", s:find('Saved "My tree"') and s:find("1 odd"), s)
    ui.saveBox.Text = "My tree"
    W.press(ui.save)
    local rows = 0
    for _, k in ui.saves:GetChildren() do if k:IsA("Frame") then rows += 1 end end
    ok("same name replaces", rows == 2, rows) -- it and "Last build"
    mine.cells = count(W) - 1.5
    mine.spots = {}
    for b in W.all do if b.SSize.X ~= 1.5 then mine.spots[tostring(b.SPos)] = tostring(b.SSize) end end
end)
test("load it on another server", { files = mine }, function(W, ui)
    W.hrp.CFrame = CF.new(300, 3, 0) W.wait(.2)
    W.press(ui.tabs.Saves)
    local s = W.press(saved(ui, "My tree", "Spot"))
    ok("spot ready", s:find("My tree"), s)
    s = W.press(ui.auto)
    ok("rebuilt", s:find("^Done") and count(W) == mine.cells, `{s} {count(W)} {mine.cells}`)
    local same = true
    for b in W.all do if mine.spots[tostring(b.SPos)] ~= tostring(b.SSize) then same = false end end
    ok("exact same spots", same)
    W.hrp.CFrame = CF.new(100, 3, 0) W.wait(.2) -- away from the first one
    W.press(saved(ui, "My tree")) W.press(ui.rotate)
    s = W.press(ui.auto)
    ok("second copy in front", s:find("^Done") and count(W) == mine.cells * 2, `{s} {count(W)} of {mine.cells * 2}`)
    s = W.press(saved(ui, "My tree", "Share"))
    ok("share", s:find("Copied My tree") and W.files.clip:find("^BP1:"), s)
    mine.code = W.files.clip
    ok("delete asks", W.press(saved(ui, "My tree", "X")):find("again"))
    W.press(saved(ui, "My tree", "X"))
    ok("deleted", saved(ui, "My tree") == nil and saved(ui, "Last build") ~= nil)
    W.press(saved(ui, "Last build", "X")) W.press(saved(ui, "Last build", "X"))
    ok("last build deleted", saved(ui, "Last build") == nil)
    ok("wipe asks", W.press(ui.wipe):find("ALL your " .. "%d+ blocks"), W.api.state().status)
    ok("wiped", W.press(ui.wipe):find("Removed all") and count(W) == 0, W.api.state().status)
    ok("nothing left to wipe", W.press(ui.wipe):find("haven't built"))
end)

test("a friend uses the code", { web = function(u) return u == "https://site.com/raw/abc" and mine.code or nil end }, function(W, ui)
    print("code of the tree:", #mine.code, "letters")
    local s = W.import(" " .. mine.code .. "\n")
    ok("code read", s:find("^My tree: %d+ blocks"), s)
    s = W.press(ui.auto)
    ok("code built", s:find("^Done") and count(W) == mine.cells, s)
    ok("link to a code", W.import("https://site.com/raw/abc"):find("^My tree"), W.api.state().status)
    ok("cut off code", W.import(mine.code:sub(1, 200)):find("cut off"), W.api.state().status)
    ok("empty code", W.import("BP1:"):find("isn't a build code"), W.api.state().status)
    local bad = 0
    for i = 5, #mine.code, 7 do -- damaged codes never crash or make weird blocks
        local s2 = W.import(mine.code:sub(1, i - 1) .. "_" .. mine.code:sub(i + 1))
        if not s2:find("damaged") and not s2:find("cut off") and not s2:find("blocks, about") then bad += 1 print(s2) end
    end
    ok("damaged codes", bad == 0, bad)
end)

local kicked = {}
test("kicked in the middle of a build", { files = kicked }, function(W, ui)
    W.press(ui.sizes[32]) W.import(1)
    W.fire(ui.auto) W.wait(4)
    kicked.bricks = {}
    for b in W.all do table.insert(kicked.bricks, { b.SPos, b.SSize, b.Color, b.material }) end
    ok("kicked halfway", #kicked.bricks > 50 and W.api.state().busy, #kicked.bricks)
end)
test("back after the kick", { files = kicked }, function(W, ui)
    for _, b in kicked.bricks do W.brick(b[1], b[2], b[3]).material = b[4] end
    W.hrp.CFrame = CF.new(200, 3, 90) W.wait(.2)
    W.press(ui.tabs.Saves)
    W.press(saved(ui, "Last build", "Spot"))
    local s = W.press(ui.auto)
    ok("continued", s:find("^Done"), s)
    local wrong, extra = W.built()
    ok("continued build is right", wrong == 0 and extra == 0, `{wrong} {extra}`)
end)

test("text board", {}, function(W, ui)
    W.press(ui.tabs.Text)
    ui.text.Text = "Hi"
    W.press(ui.import)
    local plain = W.api.state().grid
    W.press(ui.board)
    local g = W.api.state().grid
    ok("board redraws the text", g.W == plain.W + 2 and g.D == plain.D + 2 and ui.board.Text == "Board: Black", `{g.W} {g.D}`)
    local s = W.press(ui.auto)
    ok("board built", s:find("^Done") and count(W) == g.W * g.D, `{s} {count(W)}`)
end)

local memory = {}
local function timed(date)
    local took
    test("server memory " .. date, { files = memory, toolcd = .05, date = date }, function(W, ui)
        W.press(ui.sizes[32]) W.import(1)
        local t = W.now()
        ok("built", W.press(ui.auto):find("^Done"), W.api.state().status)
        took = W.now() - t
    end)
    return took
end
do
    local first, second, later = timed(1e9), timed(1e9 + 3600), timed(1e9 + 90000)
    ok("remembers the server", second < first - 3, `{first} {second}`)
    ok("forgets after a day", math.abs(later - first) < 1, `{first} {later}`)
    print(("first build %.1fs, next session %.1fs, a day later %.1fs"):format(first, second, later))
end

local function inventory(url)
    if url:find("inventory.roblox.com/v2/users/77/", 1, true) then
        if url:find("cursor=next", 1, true) then return '{"data":[{"assetId":1,"assetName":"Ball"}]}' end
        return '{"nextPageCursor":"next","data":[{"assetId":2,"assetName":"Cat"},{"assetId":3,"assetName":"Dog"}]}'
    end
    return nil
end
test("decals tab", { web = inventory }, function(W, ui)
    W.press(ui.tabs.Decals) W.wait(1)
    ok("lists both pages", W.api.state().status:find("3 decals"), W.api.state().status)
    local first
    for _, k in ui.list:GetChildren() do if k:IsA("GuiButton") and k.LayoutOrder == 3 then first = k end end
    W.press(first)
    ok("click imports it", W.api.state().status:find("Preview ready"), W.api.state().status)
end)
local function store(url)
    local words, page = url:match("v2/assets:search%?searchCategoryType=Decal&query=([^&]*)&maxPageSize=30&pageNumber=(%d+)&includeOnlyVerifiedCreators=false$")
    if not words then return inventory(url) end
    local out, from = {}, tonumber(page) * 30
    for i = from + 1, math.min(from + 30, words == "cat" and 70 or words == "one dog" and 1 or 0) do table.insert(out, `\{"asset":\{"id":{i},"name":"{words} {i}"}}`) end
    return `\{"totalResults":{words == "cat" and 70 or #out},"creatorStoreAssets":[{table.concat(out, ",")}]}`
end
local function pictures(ui) local n = 0 for _, k in ui.list:GetChildren() do if k:IsA("GuiButton") then n += 1 end end return n end
local function look(W, ui, words) ui.more.search.Text = words W.fire(ui.more.search, "FocusLost") W.wait(1) return W.api.state().status end
test("decal search", { web = store }, function(W, ui)
    W.press(ui.tabs.Decals) W.wait(1)
    ok("starts with your own", pictures(ui) == 3 and not ui.more.next.Visible)
    local s = look(W, ui, "  cat ")
    ok("finds", s == "Page 1: 30 decals found. Click one to import it." and pictures(ui) == 30 and ui.more.next.Visible, s)
    W.press(ui.more.next) W.press(ui.more.next) W.wait(1)
    s = W.api.state().status
    ok("last page", s:find("^Page 3: 10 decals") and pictures(ui) == 10 and not ui.more.next.Visible, s)
    W.press(ui.more.find) W.wait(1)
    ok("search again: first page", W.api.state().status:find("^Page 1") and pictures(ui) == 30, W.api.state().status)
    s = look(W, ui, "one   dog")
    ok("one result", s:find("^Page 1: 1 decals") and pictures(ui) == 1 and not ui.more.next.Visible, s)
    s = look(W, ui, "xyz")
    ok("nothing", s:find("^Nothing found") and pictures(ui) == 0, s)
    ui.more.search.Text = "cat" W.fire(ui.more.search, "FocusLost") W.fire(ui.more.find) ui.more.search.Text = "one dog" W.fire(ui.more.search, "FocusLost") W.wait(1)
    ok("only the last search counts", pictures(ui) == 1, pictures(ui))
    look(W, ui, "")
    ok("emptied: your own again", pictures(ui) == 3, pictures(ui))
    ok("empty search", W.press(ui.more.find):find("^Type what"))
    look(W, ui, "cat") W.press(ui.tabs.ID) W.press(ui.tabs.Decals) W.wait(1)
    ok("results stay", pictures(ui) == 30)
    local first
    for _, k in ui.list:GetChildren() do if k:IsA("GuiButton") and k.LayoutOrder == 2 then first = k end end
    W.press(first)
    ok("click imports it", ui.id.Text == "2" and W.api.state().status:find("Preview ready"), W.api.state().status)
    W.press(ui.tabs.Decals) W.press(ui.refresh) W.wait(1)
    ok("my decals", pictures(ui) == 3 and ui.more.search.Text == "", pictures(ui))
end)
test("decal search, old way", { web = function(url) return url:find("v1/marketplace/13?limit=30&pageNumber=0&keyword=cat&", 1, true) and '{"totalResults":2,"data":[{"id":1},{"id":2,"name":"x"}]}' or nil end }, function(W, ui)
    W.press(ui.tabs.Decals) W.wait(1)
    local s = look(W, ui, "cat")
    ok("finds", s:find("^Page 1: 2 decals") and pictures(ui) == 2, s)
end)
test("decal search without web requests", { free = function(words) return words == "cat" and { { AssetId = 1, Name = "a" }, { AssetId = 3, Name = "b" } } or {} end }, function(W, ui)
    W.press(ui.tabs.Decals) W.wait(1)
    local s = look(W, ui, "cat")
    ok("finds", s:find("^Page 1: 2 decals") and pictures(ui) == 2, s)
end)
local function meshStore(url)
    if url:find("searchCategoryType=MeshPart&query=sword&", 1, true) then
        return '{"totalResults":2,"creatorStoreAssets":[{"asset":{"id":501,"name":"Sword","meshId":601,"textureId":6}},{"asset":{"id":502,"name":"Locked sword","meshId":602}}]}'
    elseif url:find("searchCategoryType=Model&query=sword&", 1, true) then return '{"totalResults":1,"creatorStoreAssets":[{"asset":{"id":701,"name":"Sword model"}}]}'
    elseif url:find("users/77/inventory/40?", 1, true) then return '{"data":[{"assetId":501,"assetName":"My mesh"}]}'
    elseif url:find("thumbnails", 1, true) then return '{"data":[{"state":"Completed","imageUrl":"https://t/x.png"}]}'
    elseif url:find("https://t/", 1, true) then return png end
    return inventory(url)
end
test("mesh and model search", { web = meshStore, meshes = { [601] = true } }, function(W, ui)
    local function status() return W.api.state().status end
    local function at(n) for _, k in ui.list:GetChildren() do if k:IsA("GuiButton") and k.LayoutOrder == n then return k end end return nil end
    W.press(ui.tabs.Decals) W.wait(1)
    W.press(ui.more.kinds.Meshes) W.wait(1)
    ok("your own meshes", status() == "1 meshes. Click one to import it." and pictures(ui) == 1 and ui.refresh.Text == "My meshes", status())
    local s = look(W, ui, "sword")
    ok("finds meshes", s == "Page 1: 2 meshes found. Click one to import it." and pictures(ui) == 2, s)
    W.press(at(1)) W.wait(1)
    ok("mesh in 3D", status():find("^Preview ready: 3D 16x8x8"), status())
    local colors, n = {}, 0
    for k, v in W.api.state().grid do if type(k) == "number" and not colors[tostring(v)] then colors[tostring(v)] = true n += 1 end end
    ok("with its colors", n > 1, n)
    s = W.press(ui.auto)
    local wrong, extra = W.built()
    ok("built", s:find("^Done") and wrong == 0 and extra == 0, s)
    W.press(ui.tabs.Decals) W.press(ui.more.kinds.Models) W.wait(1)
    ok("same words, now models", status() == "Page 1: 1 models found. Click one to import it." and ui.refresh.Text == "My models", status())
    W.press(ui.more.kinds.Decals) W.wait(1)
    ok("decals again", ui.refresh.Text == "My decals" and pictures(ui) == 0, status())
    W.press(ui.more.kinds.Meshes) W.wait(1)
    W.press(at(2)) W.wait(1)
    ok("locked mesh: its picture", status():find("only its picture"), status())
end)
test("mesh with its colors in a SurfaceAppearance", { meshes = { [601] = true }, objects = function(u, new)
    local p, skin = new("MeshPart"), new("SurfaceAppearance")
    p.Size, p.CFrame, p.Color, p.Transparency, p.MeshId, p.TextureID = V3.new(4, 2, 2), CF.new(0, 0, 0), C3.new(1, 1, 1), 0, "rbxassetid://601", ""
    skin.ColorMap = "rbxassetid://6"
    skin.Parent = p
    return { p }
end }, function(W, ui)
    local s = W.import(88)
    local colors, n = {}, 0
    for k, v in W.api.state().grid do if type(k) == "number" and not colors[tostring(v)] then colors[tostring(v)] = true n += 1 end end
    ok("3D and in color", s:find("^Preview ready: 3D 16x8x8") and n > 1, `{s} {n}`)
end)
test("mesh search without web requests", { free = function() return {} end }, function(W, ui)
    W.press(ui.tabs.Decals) W.press(ui.more.kinds.Meshes) W.wait(1)
    local s = look(W, ui, "cat")
    ok("meshes can't", s:find("^The search didn't work"), s)
    W.press(ui.more.kinds.Models) W.wait(1)
    ok("models can", W.api.state().status:find("^Page 1: 1 models"), W.api.state().status)
end)
test("decal search blocked", {}, function(W, ui)
    W.press(ui.tabs.Decals) W.wait(1)
    local s = look(W, ui, "cat")
    ok("says so", s:find("^The search didn't work"), s)
end)
test("private inventory", {}, function(W, ui)
    W.press(ui.tabs.Decals) W.wait(1)
    ok("says what to do", W.api.state().status:find("privacy settings"), W.api.state().status)
end)

-- More tab
files = {}
for name, opt in { fine = {}, laggy = { ping = .3 }, ["tool limit"] = { cooldown = .05 }, ["loses some"] = { loss = .05 } } do
    opt.files = if name == "fine" then files else nil
    test("speed test: " .. name, opt, function(W, ui)
        W.press(ui.tabs.More)
        ok("only the buttons of this tab", ui.more.test.Visible and not ui.id.Visible and not ui.undo.Parent.Visible)
        local t = W.now()
        local s = W.press(ui.more.test)
        local pick = s:match("^Fastest here: (%a+)%.")
        print(("speed test, %s: %.0fs, %s"):format(name, W.now() - t, s))
        ok("found one, " .. name, pick and ui.speed.Text == "Speed: " .. pick, s)
        W.wait(3)
        ok("cleaned up, " .. name, count(W) == 0, count(W))
        ok("didn't touch the undo list", W.press(ui.undo):find("Nothing to undo"))
        if name ~= "fine" then return end
        -- stopped half way
        W.fire(ui.more.test) W.wait(1.5) W.fire(ui.stop)
        while W.api.state().busy do W.wait(.1) end
        W.wait(3)
        ok("stopped", W.api.state().status == "Speed test stopped." and count(W) == 0, `{W.api.state().status} {count(W)}`)
        ok("same speed as before", ui.speed.Text == "Speed: " .. pick, ui.speed.Text)
        -- something in the way
        W.press(ui.tabs.Shapes) W.press(child(ui.shapes, "Ball")) W.press(ui.auto)
        W.wait(3)
        local before = count(W)
        ok("not on top of a build", W.press(ui.more.test):find("^There are blocks here") and count(W) == before)
        W.press(ui.more.sound) W.press(ui.more.credit) W.press(ui.more.back)
        ok("switches", ui.more.sound.Text == "Sound: Off" and ui.more.credit.Text == "Chat: Off" and ui.more.back.Text == "Go back: Off")
    end)
end
test("switches are remembered", { files = files }, function(W, ui)
    ok("switches kept", ui.more.sound.Text == "Sound: Off" and ui.more.credit.Text == "Chat: Off" and ui.more.back.Text == "Go back: Off")
    ok("still English", ui.auto.Text == "2. Auto Build")
end)

files = {}
test("Turkish", { locale = "tr-tr", files = files }, function(W, ui)
    ok("follows Roblox", ui.auto.Text == "2. İnşa et" and ui.speed.Text == "Hız: Normal" and ui.id.PlaceholderText:find("link veya"), ui.auto.Text)
    ok("messages", W.press(ui.auto) == "Önce İçe aktar'a bas ki yapılacak bir önizleme olsun.", ui.status.Text)
    W.import(1)
    ok("numbers", ui.status.Text:find("^Önizleme hazır: 16x16, %d+ blok, yaklaşık %d+ sn%. İnşa et'e bas%.$"), ui.status.Text)
    W.press(ui.auto)
    ok("done", ui.status.Text:find("^Bitti: %d+ bloğun hepsi %d+ sn içinde yapıldı%."), ui.status.Text)
    ok("built right", select(2, W.built()) == 0)
    W.press(ui.detail)
    ok("buttons", ui.detail.Text:find("^Detay: "), ui.detail.Text)
    W.press(ui.tabs.Saves)
    local row for _, k in ui.saves:GetChildren() do if k:IsA("Frame") then row = row or k:GetChildren()[1].Text end end
    ok("last build in Turkish", row and row:find("^Son yapı %("), row)
    W.press(ui.more.language)
    ok("English again", ui.auto.Text == "2. Auto Build" and ui.detail.Text:find("^Detail: ") and ui.more.language.Text == "Language: English")
end)
test("language is remembered", { locale = "tr-tr", files = files }, function(W, ui)
    ok("stays English", ui.auto.Text == "2. Auto Build")
end)

test("copy the build next to me", { files = {} }, function(W, ui)
    W.press(ui.tabs.Saves)
    ok("nothing near", W.press(ui.more.copy):find("no build within 30"), W.api.state().status)
    -- a table of a friend, a tower that only touches it with a corner, and something else further away
    for x = 0, 3 do W.brick(V3.new(x * 4 + 2, 3.5, -10), V3.new(4, 1, 4), C3.fromRGB(200, 100, 50)) end
    W.brick(V3.new(.5, 1.5, -11.5), V3.new(1, 3, 1), C3.fromRGB(90, 60, 30))
    W.brick(V3.new(16.5, 5.5, -7.5), V3.new(1, 3, 1), C3.fromRGB(0, 0, 255))
    W.brick(V3.new(30, .5, -10), V3.new(4, 1, 4), C3.fromRGB(255, 0, 0))
    ui.saveBox.Text = "Table"
    local s = W.press(ui.more.copy)
    ok("copied what touches", s == 'Saved "Table": 6 blocks.', s)
    W.hrp.CFrame = CF.new(200, 3, 0) W.wait(.2)
    W.press(saved(ui, "Table"))
    local before = count(W)
    s = W.press(ui.auto)
    ok("built it again", s:find("^Done") and count(W) == before + 4 * 16 + 3 + 3, `{s} {count(W) - before}`)
end)
test("percentage in the title", {}, function(W, ui)
    local title = ui.close.Parent
    W.import(1)
    W.fire(ui.auto) W.wait(.8)
    ok("shows it", title.Text:find("Blue Print | %d+%%$"), title.Text)
    while W.api.state().busy do W.wait(.1) end
    ok("and the name again", title.Text:find("MuZo$"), title.Text)
end)

test("frame", { files = {} }, function(W, ui)
    local function at(x, y) local g = W.api.state().grid return g[y * g.n + x + 1] end
    local function dark(c) return c and c.R < .15 and c.G < .15 end
    W.import(6)
    ok("no frame", not dark(at(0, 0)))
    W.press(ui.more.frame)
    ok("black frame", ui.more.frame.Text == "Frame: Black" and dark(at(0, 0)) and dark(at(15, 7)) and dark(at(7, 15)) and not dark(at(1, 1)))
    W.import(2) -- twice as wide as high: the frame goes around the picture, not around the square
    ok("around a wide picture", dark(at(0, 3)) and dark(at(15, 12)) and dark(at(7, 3)) and not at(7, 1) and not dark(at(7, 8)), tostring(at(7, 2)))
    local s = W.press(ui.auto)
    local wrong, extra = W.built()
    ok("frame built", s:find("^Done") and wrong == 0 and extra == 0, `{s} {wrong} {extra}`)
    W.import(1)
    for _ = 1, 5 do W.press(ui.more.frame) end
    ok("round and off again", ui.more.frame.Text == "Frame: None" and not dark(at(0, 0)))
    W.press(ui.tabs.Text)
    ok("only for pictures", not ui.more.frame.Parent.Visible)
end)

test("ready-made builds in your color", {}, function(W, ui)
    W.press(ui.tabs.Shapes)
    W.press(child(ui.shapes, "Car"))
    local function colors() local red, green, all = 0, 0, 0 for k, c in W.api.state().grid do if type(k) == "number" then all += 1 if c.R > .7 and c.G < .3 then red += 1 elseif c.G > .9 and c.R < .1 then green += 1 end end end return red, green, all end
    local red, green, all = colors()
    ok("its own color", red > all * .3 and green == 0, `{red} {green} {all}`)
    ui.hex.Text = "#00ff00"
    W.press(ui.hex, "FocusLost")
    local r2, g2, a2 = colors()
    ok("green car", r2 == 0 and g2 == red and a2 == all, `{r2} {g2} {a2}`)
end)

test("turbo", { files = {} }, function(W, ui)
    W.press(ui.sizes[32])
    W.import(1)
    local t = W.now()
    W.press(ui.auto)
    local normal = W.now() - t
    W.press(ui.undo) W.press(ui.undo)
    local s
    while ui.speed.Text ~= "Speed: Turbo" do s = W.press(ui.speed) end
    ok("warns", s:find("may kick you"), s)
    W.import(1)
    t = W.now()
    s = W.press(ui.auto)
    local took = W.now() - t
    local wrong, extra = W.built()
    ok("turbo is right and faster", s:find("^Done") and wrong == 0 and extra == 0 and took < normal * .7, `{s} {wrong} {extra} {took} {normal}`)
    ok("and back to Safe", W.press(ui.speed) and ui.speed.Text == "Speed: Safe")
end)

test("bold and outlined letters", { files = {} }, function(W, ui)
    W.press(ui.tabs.Text)
    ui.text.Text = "Hm\n1"
    W.press(ui.import)
    ok("letters button only for text", ui.more.letters.Visible and not ui.detail.Visible and not ui.bg.Visible)
    local n = {}
    for i, name in { "Normal", "Bold", "Outline", "Both" } do
        ok("letters " .. name, ui.more.letters.Text == "Letters: " .. name, ui.more.letters.Text)
        local g = W.api.state().grid
        n[i] = cellsOf(g)
        ok("counted " .. name, g.n == n[i], `{g.n} {n[i]}`)
        W.press(ui.more.letters)
    end
    ok("more and more studs", n[1] < n[2] and n[2] < n[3] and n[3] < n[4], table.concat(n, " "))
    W.press(ui.more.letters) W.press(ui.more.letters) W.press(ui.board) W.press(ui.dir) -- outline + board, standing
    W.press(ui.import)
    local s = W.press(ui.auto)
    local wrong, extra = W.built()
    ok("built with outline and board", s:find("^Done") and wrong == 0 and extra == 0, `{s} {wrong} {extra}`)
    ui.text.Text = " " -- nothing to draw
    ok("empty text", W.press(ui.import) == "Type some text first.")
    ui.text.Text = "ÇçĞğIıİiÖöŞşÜüÂâÎîÛû ÉéÑñÀàÅåŻżČč ₺€£°✓•– “hi” ❤\u{FE0F}"
    local said = W.press(ui.import)
    ok("letters of other languages", said:find("^Text ready") and not said:find("Skipped"), said)
    ui.text.Text = "Жя"
    ok("unknown letters", W.press(ui.import):find("don't know these letters: Ж я"), W.api.state().status)
    W.press(ui.tabs.ID)
    ok("gone on the ID tab", not ui.more.letters.Visible and ui.detail.Visible and ui.bg.Visible and ui.detail.Size.X.Scale == .5)
end)

for screen, most in { [330] = .66, [390] = .66, [800] = .66 } do
    test(`phone or tablet {screen}`, { screen = screen, mobile = true }, function(W, ui)
        for name, t in ui.tabs do
            W.press(t)
            local tall = ui.main.Size.Y.Offset * ui.scale.Scale
            ok("small: " .. name, tall <= math.max(screen * most, 151) and ui.main.Position.Y.Offset + tall <= screen, tall)
            local room = ui.main.Size.Y.Offset + ui.body.Size.Y.Offset
            ok("room to scroll: " .. name, room >= 60 and ui.body.CanvasSize.Y.Offset > 0, room)
        end
        ok("always in view", ui.import.Parent == ui.foot and ui.status.Parent == ui.foot and ui.auto.Parent.Parent == ui.foot and ui.stop.Parent.Parent == ui.foot and ui.bar.Parent == ui.foot)
        W.press(ui.tabs.ID)
        W.import(3)
        ok("builds", W.press(ui.auto):find("^Done"))
    end)
end
test("laptop with a touch screen", { touchPC = true }, function(W, ui) ok("normal menu", ui.scale.Scale == 1 and ui.body == ui.foot) end)

test("small screen, arrows, hide key", { screen = 330 }, function(W, ui)
    ok("shrinks", ui.scale.Scale < .85 and ui.main.Size.Y.Offset * ui.scale.Scale <= 330, `{ui.scale.Scale} {ui.main.Size}`)
    for name, t in ui.tabs do
        W.press(t)
        local bottom = ui.main.Position.Y.Offset + ui.main.Size.Y.Offset * ui.scale.Scale
        ok("fits: " .. name, bottom <= 330 and ui.main.Position.Y.Offset >= 4, bottom)
    end
    W.press(ui.tabs.ID)
    ok("on screen", ui.main.Position.Y.Offset + ui.main.Size.Y.Offset * ui.scale.Scale <= 330)
    ok("arrows need a preview", W.press(ui.left):find("Import something"))
    W.import(1)
    local a = W.api.state().base.Position
    W.press(ui.left) W.press(ui.far) W.press(ui.far)
    local d = W.api.state().base.Position - a
    ok("left is left, away is away", d.X == -1 and d.Z == -2 and d.Y == 0, d)
    W.press(ui.right) W.press(ui.near) W.press(ui.near)
    ok("and back", (W.api.state().base.Position - a).Magnitude == 0)
    W.key(require("@lune/roblox").Enum.KeyCode.RightShift, true)
    ok("typing doesn't hide", ui.gui.Enabled ~= false)
    ui.gui.Enabled = true
    W.key(require("@lune/roblox").Enum.KeyCode.RightShift, false)
    ok("hidden", ui.gui.Enabled == false)
end)

-- time estimate against the simulated time
for _, speed in { "Normal", "Fast", "Turbo", "Safe", "Old" } do
    test("estimate", {}, function(W, ui)
        while ui.speed.Text ~= "Speed: " .. speed do W.press(ui.speed) end
        W.press(ui.sizes[32])
        local s = W.import(1)
        local t = W.now()
        W.press(ui.auto)
        print(speed, s:match("%d+ blocks, about [^.]*"), ("real %.0fs"):format(W.now() - t))
    end)
end
print(passed .. " passed, " .. bad .. " failed")
if bad > 0 then require("@lune/process").exit(1) end
