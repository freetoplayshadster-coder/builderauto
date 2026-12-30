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
        local blocks = s.grid.W and W.api.voxBlocks(s.grid, s.base) or W.api.toBlocks(s.grid, s.n, s.base)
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
    ok("report", W.files.clip and W.files.clip:find("483 blocks in"), W.files.clip)
    ok("bar hides", not ui.bar.Visible)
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

-- time estimate against the simulated time
for _, speed in { "Normal", "Fast", "Safe", "Old" } do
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
