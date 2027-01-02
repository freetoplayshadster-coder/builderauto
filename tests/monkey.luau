-- Clicks random buttons for a while and looks for script errors, a menu that stays busy, and wrong builds.
-- Run from the repo root: lune run tests/monkey [last round] [first round]
local M = require("./sim")
local rounds = tonumber(require("@lune/process").args[1] or "") or 12
local V3, CF, C3 = M.V3, M.CF, M.C3
local function picture(w, h, f)
    local buf = buffer.create(w * h * 4)
    for y = 0, h - 1 do for x = 0, w - 1 do
        local r, g, b, a = f(x / w, y / h)
        for i, v in { r, g, b, a or 255 } do buffer.writeu8(buf, (y * w + x) * 4 + i - 1, math.clamp(v // 1, 0, 255)) end
    end end
    return { w = w, h = h, buf = buf }
end
local images = {
    [1] = picture(90, 90, function(u, v) return u * 255, v * 255, math.noise(u * 9, v * 9) * 100 + 120 end),
    [2] = picture(120, 50, function(u, v) return u < .5 and 200 or 20, v < .5 and 30 or 220, 90, (u - .5) ^ 2 + (v - .5) ^ 2 < .2 and 255 or 0 end),
    [3] = picture(40, 40, function() return 250, 250, 250 end),
}
local bad, clicks, built = 0, 0, 0
for round = tonumber(require("@lune/process").args[2] or "") or 1, rounds do
    local rng = Random and Random.new(round) or nil
    math.randomseed(round)
    local W = M.world("BluePrintAuto.lua", { ping = .02, longest = 2e5, images = images, locked = round % 4 == 0, loss = round % 3 == 0 and .03 or nil, noDelete = round % 5 == 0, screen = round % 2 == 0 and 340 or nil })
    local ui, log = W.api.ui, {}
    local buttons = {}
    for name, o in ui do
        if type(o) == "table" and name ~= "tabs" and name ~= "sizes" and name ~= "more" and W.raw(o) and W.raw(o).class == "TextButton" and name ~= "close" and name ~= "auto" then table.insert(buttons, { name, o }) end
    end
    for name, o in ui.more do if name ~= "kinds" and W.raw(o).class == "TextButton" then table.insert(buttons, { "more " .. name, o }) end end
    for name, o in ui.more.kinds do table.insert(buttons, { "search " .. name, o }) end
    for name, o in ui.tabs do table.insert(buttons, { "tab " .. name, o }) end
    table.insert(buttons, { "size 8", ui.sizes[16] })
    table.insert(buttons, { "size 32", ui.sizes[32] })
    table.sort(buttons, function(a, b) return a[1] < b[1] end)
    local function look(what)
        local s = W.api.state()
        if s.status:find(":%d+:") or s.status:find("attempt to") then
            bad += 1
            print("ERROR", "round " .. round, what, s.status, table.concat(log, " > ", math.max(1, #log - 8)))
        end
    end
    W.go(function()
        for _ = 1, 150 do
            clicks += 1
            local r = math.random(14)
            local what
            if r == 1 then
                what = "import"
                ui.id.Text = ({ "1", "2", "3", "99", "", "https://nowhere.com/x.png", "BP1:abc", "abc" })[math.random(8)]
                ui.text.Text = ({ "Hi", "", "A\nB", "\u{1F600}", "3+4=7" })[math.random(5)]
                W.fire(ui.import)
            elseif r == 2 then
                what = "shape"
                local all = {}
                for _, b in ui.shapes:GetChildren() do if b:IsA("TextButton") then table.insert(all, b) end end
                W.fire(ui.sizes[16])
                W.fire(all[math.random(#all)])
            elseif r == 3 then
                what = "auto"
                W.fire(ui.auto)
                if math.random(3) == 1 then
                    W.wait(math.random() * 4)
                    W.fire(ui.stop)
                end
            elseif r == 4 then
                what = "save row"
                local all = {}
                for _, b in ui.saves:GetDescendants() do if b:IsA("TextButton") then table.insert(all, b) end end
                if #all > 0 then W.fire(all[math.random(#all)]) end
            elseif r == 5 then
                what = "walk"
                if not W.api.state().busy then W.hrp.CFrame = CF.new(math.random(-90, 90), 3, math.random(-90, 90)) * CF.Angles(0, math.random() * 6, 0) end
            else
                local b = buttons[math.random(#buttons)]
                what = b[1]
                W.fire(b[2])
            end
            table.insert(log, what)
            W.wait(math.random() < .3 and 0 or .3) -- sometimes the next click comes while something is going on
            look(what)
            local t = W.now()
            while W.api.state().busy and W.now() - t < 400 and math.random() > .02 do
                W.wait(.5)
                if W.api.state().status:find("^Guarding") then W.fire(ui.stop) end
            end
            look(what)
            if what == "auto" and W.api.state().status:find("^Done") then built += 1 end
        end
        W.fire(ui.stop)
        local t = W.now()
        while W.api.state().busy and W.now() - t < 60 do W.wait(.5) end
        if W.api.state().busy then bad += 1 print("STUCK", "round " .. round, W.api.state().status, table.concat(log, " > ", #log - 8)) end
        W.fire(ui.close)
        W.wait(1)
        if W.api.state().model then bad += 1 print("preview left behind after closing, round " .. round) end
    end)
end
print(("%d clicks, %d finished builds, %d problems"):format(clicks, built, bad))
if bad > 0 then require("@lune/process").exit(1) end
