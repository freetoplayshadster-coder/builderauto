--[[ BluePrint Auto - MuZo (direct build)
    Type a decal, image, mesh or model ID, or a link to a picture: pictures become flat grids, meshes and models become 3D grids.
    Text tab = build words. Shapes tab = balls, hearts, towers... Decals tab = search the Creator Store for decals, meshes and models, or click one of your own.
    Saves tab = keep what you built in a file and build it again later. Right Shift hides the menu.
    Import = ghost preview in front of you. Auto = builds it with the Build/Shape/Paint tools. Stop = stop.
    Detail = fewer colors means fewer blocks and a faster build. BG = cut out a plain background.
    Undo = deletes the last build (only blocks this script placed). Needs the Delete tool.
    Pressing Auto again on the same preview repairs / continues the build instead of starting over.
]]

local S = setmetatable({}, { __index = function(t, k) local s = game:GetService(k) t[k] = s return s end })
local LP = S.Players.LocalPlayer

local C = {
    merge = true,    -- same color neighbors become one bigger block
    snap = 8,        -- color rounding so merging works better (1 = exact)
    meshSnap = 24,   -- same, for meshes (textures have more noise)
    maxSide = 16,    -- longest merged block (servers that don't allow that are noticed, see learned.side)
    workers = 24,    -- most blocks built at the same time (it slows down by itself if the server drops some)
    rate = 400,      -- most tool actions sent per second. It starts at half of that, and only goes up while nothing gets lost
    burst = true,    -- send all resizes of a block at once instead of waiting for each one
    delay = 0,       -- pause after each block
    retries = 5,     -- extra passes over failed blocks
    zone = 16,       -- you hover over one zone of this many studs at a time
    minZone = 8,     -- zone height, and the zone size at the Safe and Old speeds
    hover = 6,       -- height above the zone
    giveUp = 30,     -- stop after this many failures in a row
    goBack = true,   -- return to where you started when the build is finished
    announce = true, -- chat messages: credit on start, and an answer when somebody uses an admin command on you
    sound = true,    -- short sound when a build is finished
}
local PLATE = Color3.fromRGB(163, 162, 165)
local WIDTH, ROW = 190, 22
local BG, PANEL, ACCENT = Color3.fromRGB(22, 22, 28), Color3.fromRGB(38, 38, 50), Color3.fromRGB(70, 110, 255)
local GOOD, BAD, WARN, TEXT = Color3.fromRGB(90, 210, 130), Color3.fromRGB(240, 90, 90), Color3.fromRGB(240, 190, 80), Color3.fromRGB(230, 230, 240)

local size, busy, stop, model, curN = 16, false, false, nil, 16
local lastRaw, lastGrid, lastBase -- what was read, the same after Detail/BG (image grid or 3D grid with .W), and where it goes
local function myCFrame()
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.CFrame
end
local home = myCFrame()
local upright = false

local function say(m)
    pcall(function()
        if S.TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
            S.TextChatService.TextChannels.RBXGeneral:SendAsync(m)
        else
            S.ReplicatedStorage.DefaultChatSystemChatEvents.SayMessageRequest:FireServer(m, "All")
        end
    end)
end

---------------------------------------------------------------- language
-- every text is written in English in the code and goes through put(), which shows it in the chosen language
local put, setLanguage
do
    local turkish, shown = false, {} -- shown: object -> { property, English text } (not a weak table: Roblox can drop objects from those)
    local WORDS = {
        ID = "ID", Text = "Yazı", Shapes = "Şekiller", Decals = "Decaller", Saves = "Kayıtlar", More = "Diğer",
        ["Your own chat answer"] = "Kendi sohbet cevabın", ["ID, link or build code"] = "ID, link veya yapı kodu", ["Your text (Enter = new line)"] = "Yazın (Enter = yeni satır)", ["Name for this save"] = "Kaydın adı",
        ["My picture"] = "Resmim", ["Save everything I built"] = "Yaptığım her şeyi kaydet", ["Delete everything I built"] = "Yaptığım her şeyi sil", ["Copy the build next to me"] = "Yanımdaki yapıyı kopyala", ["Search..."] = "Ara...", Search = "Ara", ["My decals"] = "Decallerim", ["My meshes"] = "Meshlerim", ["My models"] = "Modellerim", Meshes = "Meshler", Models = "Modeller", Next = "Sonraki",
        ["1. Import (preview)"] = "1. İçe aktar (önizleme)", ["2. Auto Build"] = "2. İnşa et", Stop = "Durdur", Move = "Taşı", Clear = "Kaldır", Undo = "Geri al", Guard = "Koru",
        Rotate = "Çevir", Mirror = "Ayna", Up = "Yukarı", Down = "Aşağı", Left = "Sol", Right = "Sağ", Away = "Uzak", Near = "Yakın", Spot = "Yeri", Share = "Paylaş",
        ["Find the fastest speed"] = "En hızlı ayarı bul", ["Language: English"] = "Dil: Türkçe",
        House = "Ev", Car = "Araba", Boat = "Tekne", Cake = "Pasta", Lighthouse = "Fener", Bridge = "Köprü", Cat = "Kedi", Robot = "Robot", Plane = "Uçak", Flower = "Çiçek", Crown = "Taç", Throne = "Taht", Pumpkin = "Balkabağı", Duck = "Ördek", Skull = "Kafatası", Tank = "Tank", ["Ice cream"] = "Dondurma", Castle = "Kale", Snowman = "Kar adam", Mushroom = "Mantar", Rocket = "Roket", Gift = "Hediye", Smiley = "Gülen yüz", Sword = "Kılıç", Maze = "Labirent",
        Ball = "Top", Dome = "Kubbe", Cube = "Küp", Pyramid = "Piramit", Tower = "Kule", Cone = "Koni", Heart = "Kalp", Star = "Yıldız", Diamond = "Elmas", Ring = "Halka",
        Arch = "Kemer", Stairs = "Merdiven", Spiral = "Sarmal", Tree = "Ağaç", Wall = "Duvar", Floor = "Zemin",
    }
    -- "Name: Value" buttons
    local NAMES = { Direction = "Yön", Speed = "Hız", Detail = "Detay", BG = "Fon", Thick = "Kalınlık", Style = "Stil", Board = "Pano", Letters = "Harfler", Frame = "Çerçeve", Sound = "Ses", ["Go back"] = "Geri dön", Chat = "Sohbet" }
    local VALUES = {
        Flat = "Yatay", Up = "Dik", Safe = "Güvenli", Normal = "Normal", Fast = "Hızlı", Old = "Eski", Full = "Tam", High = "Yüksek", Medium = "Orta", Low = "Düşük", Keep = "Kalsın", Remove = "Sil",
        Relief = "Kabartma", Bold = "Kalın", Outline = "Çerçeveli", Both = "İkisi", Vivid = "Canlı", Bright = "Parlak", Dark = "Koyu", Gray = "Gri", Sepia = "Sepya", Invert = "Negatif", None = "Yok", Black = "Siyah", White = "Beyaz", Blue = "Mavi", Red = "Kırmızı", Wood = "Ahşap",
        On = "Açık", Off = "Kapalı",
    }
    -- parts of status messages, in this order. %1, %2 = what was in the brackets
    local PARTS = {
        { "^Ready%. Import first, then Auto Build%.", "Hazır. Önce İçe aktar, sonra İnşa et." },
        { "^Error: ", "Hata: " },
        -- pictures
        { "The picture file is cut off", "Resim dosyası yarım kalmış" }, { "The picture file is damaged", "Resim dosyası bozuk" }, { "That isn't a PNG picture", "Bu bir PNG resmi değil" }, { "That picture is too big", "Bu resim çok büyük" },
        { "That link doesn't lead to a picture I can read", "Bu linkte okuyabildiğim bir resim yok" }, { "Roblox has no preview for it", "Roblox'ta bunun önizlemesi yok" }, { "Roblox's preview couldn't be loaded", "Roblox önizlemesi yüklenemedi" },
        { "Roblox returned no image", "Roblox resim göndermedi" }, { "Roblox returned no mesh", "Roblox mesh göndermedi" }, { "The mesh is empty", "Mesh boş" }, { "^Reading shape (%d+) / (%d+)%.%.%.", "Şekil okunuyor %1 / %2..." },
        { "That isn't a build code", "Bu bir yapı kodu değil" }, { "The build code is cut off, copy all of it", "Yapı kodu yarım, hepsini kopyala" }, { "The build code is damaged", "Yapı kodu bozuk" },
        { "Import a picture on the ID tab first, then come back", "Önce ID sekmesinden bir resim aç, sonra buraya dön" }, { "Can't read this ID: ", "Bu ID okunamadı: " },
        { "^Downloading the picture%.%.%.", "Resim indiriliyor..." }, { "^Checking what this ID is%.%.%.", "Bu ID'nin ne olduğuna bakılıyor..." }, { "^Reading pixels%.%.%.", "Pikseller okunuyor..." },
        { "^Not a readable image, trying it as a mesh%.%.%.", "Okunabilir bir resim değil, mesh olarak deneniyor..." }, { "^Using Roblox's preview picture%.%.%.", "Roblox'un önizleme resmi kullanılıyor..." },
        { "Type an ID or a picture link first, or pick one in the Decals tab%.", "Önce bir ID veya resim linki yaz ya da Decaller sekmesinden seç." }, { "That image is fully transparent%.", "Bu resim tamamen şeffaf." },
        { "Locked mesh, so the shape is rough%.", "Kilitli mesh, o yüzden şekil kaba." }, { "No plain background found, so it was kept%.", "Düz bir arka plan bulunamadı, o yüzden kaldı." },
        { "^Preview ready: ", "Önizleme hazır: " }, { "To keep it: Auto Build, then save it in the Saves tab%.", "Saklamak için: İnşa et, sonra Kayıtlar sekmesinden kaydet." },
        { "Press Auto Build to continue, or Undo to remove it%.", "Devam için İnşa et, silmek için Geri al." }, { "Press Auto Build to retry%.", "Tekrar denemek için İnşa et'e bas." }, { "Press Auto Build%.", "İnşa et'e bas." },
        { "^Text ready: (%d+) studs wide, ", "Yazı hazır: %1 stud geniş, " }, { "Skipped: ", "Atlanan: " }, { "^Type some text first%.", "Önce bir yazı yaz." }, { "^I don't know these letters: ", "Bu harfleri bilmiyorum: " }, { "^Making the shape%.%.%.", "Şekil hazırlanıyor..." }, { "^([%a ]-) ready: (%d+x)", "%1 hazır: %2" },
        { "^Turbo sends up to 1000 actions per second%. Some games may kick you for that, so try it on something small first%.", "Turbo saniyede 1000 işleme kadar gönderir. Bazı oyunlar bunun için seni atabilir, önce küçük bir şeyde dene." },
        { "^Direction changed%. Press Import again%.", "Yön değişti. Tekrar İçe aktar'a bas." }, { "^Size set to (%d+) %(8 to 128, even numbers%)%.", "Boyut %1 oldu (8-128 arası, çift sayılar)." },
        { "^Nothing placed yet%.", "Henüz bir şey yok." }, { "^Moved in front of you %(snapped to studs%)%.", "Önüne taşındı (studlara hizalandı)." }, { "^Import something first%.", "Önce bir şey aç." }, { "^Cleared%.", "Temizlendi." }, { "^Went back to your spot%.", "Yerine geri döndün." },
        { "Your character isn't loaded yet", "Karakterin henüz yüklenmedi" }, { "Your character isn't loaded", "Karakterin yüklü değil" },
        { "^Wait for the current job, or press Stop on the ID tab%.", "Şu anki işi bekle ya da ID sekmesinde Durdur'a bas." }, { "^Wait for the current job, or press Stop%.", "Şu anki işi bekle ya da Durdur'a bas." },
        -- building
        { "^Press Import first so there is a preview to build%.", "Önce İçe aktar'a bas ki yapılacak bir önizleme olsun." }, { "Nothing to build, it's fully transparent", "Yapılacak bir şey yok, tamamen şeffaf" }, { "Starting%.%.%.", "Başlıyor..." },
        { "Checking how fast the build tool can go%.%.%.", "Build aletinin hızı ölçülüyor..." }, { "Checking how fast the shape tool can go%.%.%.", "Shape aletinin hızı ölçülüyor..." }, { "Checking how fast the paint tool can go%.%.%.", "Paint aletinin hızı ölçülüyor..." },
        { "Fixing %(pass (%d+)%): ", "Düzeltiliyor (%1. tur): " }, { "Built (%d+) / (%d+)", "Yapıldı: %1 / %2" }, { ", (%d+) to retry", ", %1 tekrar denenecek" }, { ", about (%d[%dms ]*) left", ", yaklaşık %1 kaldı" },
        { "^Your tools are gone%. Get them back and the build goes on by itself, or press Stop%.", "Aletlerin gitti. Geri alınca yapı kendiliğinden devam eder, ya da Durdur'a bas." },
        { "Waiting for your character and tools%.%.%.", "Karakterin ve aletlerin bekleniyor..." }, { "^Stopped at (%d+) / (%d+)%.", "%1 / %2 blokta durdu." },
        { "^Done: all (%d+) blocks built in (%d[%dms ]*)%. Speed report copied%.", "Bitti: %1 bloğun hepsi %2 içinde yapıldı. Hız raporu kopyalandı." }, { "^Built (%d+), failed (%d+): ", "%1 yapıldı, %2 olmadı: " },
        { "Missing tools: ", "Eksik aletler: " }, { "No Bricks folder, this game isn't supported", "Bricks klasörü yok, bu oyun desteklenmiyor" }, { "You need the Delete tool for this", "Bunun için Delete aleti lazım" },
        { "Too many failures in a row", "Üst üste çok fazla hata oldu" }, { "Character or tools didn't come back", "Karakter veya aletler geri gelmedi" },
        { "block disappeared", "blok kayboldu" }, { "(%a+) tool missing", "%1 aleti yok" }, { "out of reach", "çok uzakta" }, { "server didn't resize", "sunucu boyutu değiştirmedi" }, { "server didn't paint", "sunucu boyamadı" },
        { "server didn't place %(too far, block limit or no permission%?%)", "sunucu bloğu koymadı (çok uzak, blok sınırı veya izin yok?)" }, { "another block is in the way", "yolda başka bir blok var" }, { "block grew too far", "blok fazla büyüdü" },
        { "changed after it was built", "yapıldıktan sonra değişti" }, { "unknown%.", "bilinmiyor." },
        { "^Guarding your build %((%d+) repaired, (%d+) added blocks deleted%)%. Press Stop or Guard to end%.", "Yapın korunuyor (%1 onarıldı, %2 yabancı blok silindi). Bitirmek için Durdur veya Koru'ya bas." },
        { "Last added by (.-)%.", "Son ekleyen: %1." }, { "(%d+) blocks can't be repaired yet: ", "%1 blok henüz onarılamadı: " }, { "You need the Delete tool to remove what others add%.", "Başkalarının eklediğini silmek için Delete aleti lazım." },
        { "It goes on when you have them back%.", "Geri alınca devam eder." }, { "^The normal answer is back:", "Normal cevap geri geldi:" }, { "^Answer saved%. %%user%% becomes the player who did it and %%command%% what they did%.", "Cevap kaydedildi. %%user%% yapan oyuncunun adı, %%command%% yaptığı şey olur." },
        { "^Your tools were cleared%. Get them back, then Auto Build continues where it was%.", "Aletlerin silindi. Geri al, sonra İnşa et kaldığı yerden devam eder." },
        { "^Stopped guarding, (%d+) blocks were repaired and (%d+) added ones deleted%.", "Koruma bitti: %1 blok onarıldı, %2 yabancı blok silindi." },
        { "^Guard on: after Auto Build the build is watched until you press Stop%. It's repaired, and what others add is deleted%.", "Koruma açık: İnşa et bitince Durdur'a basana kadar yapı izlenir, onarılır ve başkalarının eklediği silinir." }, { "^Guard off%.", "Koruma kapalı." },
        -- removing
        { "^Nothing to undo%. It only removes blocks built since the script started%.", "Geri alınacak bir şey yok. Sadece script açıldıktan sonra yapılanları siler." }, { "^Delete your last build %((%d+) blocks%)%? Press Undo again%.", "Son yapın silinsin mi (%1 blok)? Tekrar Geri al'a bas." },
        { "^Removing%.%.%.", "Siliniyor..." }, { "^Stopped, (%d+) removed%.", "Durdu, %1 blok silindi." }, { "Press Undo to continue%.", "Devam için Geri al'a bas." }, { "Removed (%d+) / (%d+)", "Silindi: %1 / %2" }, { "^Removed all (%d+) blocks%.", "%1 bloğun hepsi silindi." },
        { "^Removed (%d+) blocks%.", "%1 blok silindi." }, { "^Removed (%d+), (%d+) wouldn't go%.", "%1 silindi, %2 silinemedi." }, { "Press Undo to retry%.", "Tekrar denemek için Geri al'a bas." }, { "Try again%.", "Tekrar dene." },
        { "^You haven't built anything on this server yet%.", "Bu sunucuda henüz bir şey yapmadın." }, { "^Delete ALL your (%d+) blocks on this server, also ones you placed by hand%? Press again%.", "Bu sunucudaki %1 bloğunun HEPSİ silinsin mi, elle koydukların da? Tekrar bas." },
        -- saves
        { "^There's no build within 30 studs of you%.", "30 stud yakınında bir yapı yok." },
        { "Your executor can't save files", "Executor'ın dosya kaydedemiyor" }, { "Your executor can't copy to the clipboard", "Executor'ın panoya kopyalayamıyor" },
        { "^Copied (.-) as a code of (%d+) letters%. A friend can paste it %(or a link to it%) in the ID box%.", "%1, %2 harflik bir kod olarak kopyalandı. Arkadaşın kodu (ya da linkini) ID kutusuna yapıştırabilir." },
        { "^Delete the save (\".-\")%? Press X again%.", "%1 kaydı silinsin mi? Tekrar X'e bas." }, { "^Save deleted%.", "Kayıt silindi." }, { "^Saved (\".-\"): (%d+) blocks%.", "%1 kaydedildi: %2 blok." }, { "(%d+) odd%-shaped ones were skipped%.", "%1 garip şekilli blok atlandı." },
        { "^Click a name to place it in front of you, or Spot for where it stood%. Spot on Last build continues it%.", "Önüne koymak için isme, eski yerine koymak için Yeri'ne bas. Son yapı'nın Yeri düğmesi ona devam eder." },
        -- decals
        { "^Searching%.%.%.", "Aranıyor..." }, { "^No more results%.", "Başka sonuç yok." },
        { "^Nothing found%. Try other words%.", "Hiçbir şey bulunamadı. Başka kelimeler dene." }, { "^Type what you're looking for in the box first%.", "Önce kutuya ne aradığını yaz." },
        { "^The search didn't work%. Your executor may not be allowed to ask Roblox%.", "Arama çalışmadı. Executor'ının Roblox'a sormasına izin olmayabilir." },
        { "^Loading your decals%.%.%.", "Decallerin yükleniyor..." }, { "^(%d+) decals%. Click one to import it%.", "%1 decal. Açmak için birine tıkla." }, { "^You don't have any decals%.", "Hiç decalin yok." },
        { "^Page (%d+): (%d+) decals found%. Click one to import it%.", "Sayfa %1: %2 decal bulundu. Açmak için birine tıkla." },
        { "^Loading your meshes%.%.%.", "Meshlerin yükleniyor..." }, { "^(%d+) meshes%. Click one to import it%.", "%1 mesh. Açmak için birine tıkla." }, { "^You don't have any meshes%.", "Hiç meshin yok." },
        { "^Page (%d+): (%d+) meshes found%. Click one to import it%.", "Sayfa %1: %2 mesh bulundu. Açmak için birine tıkla." },
        { "^Loading your models%.%.%.", "Modellerin yükleniyor..." }, { "^(%d+) models%. Click one to import it%.", "%1 model. Açmak için birine tıkla." }, { "^You don't have any models%.", "Hiç modelin yok." },
        { "^Page (%d+): (%d+) models found%. Click one to import it%.", "Sayfa %1: %2 model bulundu. Açmak için birine tıkla." },
        { "^Can't see your inventory%. Set Inventory to Everyone in Roblox privacy settings, then try again%.", "Envanterin görünmüyor. Roblox gizlilik ayarlarında Envanter'i Herkes yap, sonra tekrar dene." },
        { "That mesh can't be read, so this is only its picture%.", "Bu mesh okunamıyor, bu yüzden sadece resmi." },
        -- speed test
        { "^Speed test (%d) of (%d) %(Old%): ", "Hız testi %1/%2 (Eski): " }, { "^Speed test (%d) of (%d) %(Normal%): ", "Hız testi %1/%2 (Normal): " }, { "^Speed test (%d) of (%d) %(Fast%): ", "Hız testi %1/%2 (Hızlı): " },
        { "^Speed test stopped%.", "Hız testi durdu." }, { "There are blocks here%. Walk to an empty flat spot and try again%.", "Burada bloklar var. Boş ve düz bir yere gidip tekrar dene." },
        { "^Fastest here: Old%.", "Burada en hızlısı: Eski." }, { "^Fastest here: Normal%.", "Burada en hızlısı: Normal." }, { "^Fastest here: Fast%.", "Burada en hızlısı: Hızlı." }, { "It's switched on now%. Report copied%.", "Şimdi o seçili. Rapor kopyalandı." },
        { "None of the speeds worked: ", "Hiçbir hız çalışmadı: " }, { "Old (%d+%.%d)s", "Eski %1 sn" }, { "Normal (%d+%.%d)s", "Normal %1 sn" }, { "Fast (%d+%.%d)s", "Hızlı %1 sn" }, { "(%a+) failed", "%1 olmadı" },
        { "^Builds the same 54 blocks at every speed, deletes them again and picks the fastest%.", "Aynı 54 bloğu her hızda yapar, sonra siler ve en hızlısını seçer." },
        -- everywhere
        { "Last build", "Son yapı" },
        { "(%d+) blocks, about (%d[%dms ]*)", "%1 blok, yaklaşık %2" }, { "(%d+) blocks", "%1 blok" }, { "(%d+)m (%d+)s%f[%W]", "%1 dk %2 sn" }, { "(%d+)s%f[%W]", "%1 sn" },
    }

    local function translate(text)
        local word = WORDS[text]
        if word then return word end
        local name, value = text:match("^([%a ]+): (%w+)$")
        if NAMES[name] then return NAMES[name] .. ": " .. (VALUES[value] or value) end
        for _, p in PARTS do text = text:gsub(p[1], p[2]) end
        return (text:gsub("^([%a ]+) hazır: ", function(w) return (WORDS[w] or w) .. " hazır: " end))
    end

    -- once: the object is made again before the language can change, so it doesn't have to be remembered
    function put(o, text, property, once)
        property = property or "Text"
        if not once then shown[o] = { property, text } end
        o[property] = turkish and translate(text) or text
        return o
    end

    function setLanguage(tr)
        turkish = tr
        for o, v in shown do o[v[1]] = tr and translate(v[2]) or v[2] end
    end
end

---------------------------------------------------------------- GUI
-- phones and tablets get a smaller menu that scrolls, with slightly taller buttons so they are still easy to tap
do
    local input = S.UserInputService
    local ok, platform = pcall(function() return input:GetPlatform().Name end)
    C.mobile = ok and (platform == "Android" or platform == "IOS") or input.TouchEnabled and not input.KeyboardEnabled or false
    if C.mobile then ROW = 26 end
end
local function new(class, props, parent)
    local i = Instance.new(class)
    for k, v in props do i[k] = v end
    i.Parent = parent
    return i
end
local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) return o end

local root = gethui and gethui()
if not root then
    root = pcall(function() return game.CoreGui:GetChildren() end) and game.CoreGui or LP:WaitForChild("PlayerGui")
end
for _, p in { root, workspace } do
    for _, n in { "BluePrintGui", "BluePrintLocal" } do
        local o = p:FindFirstChild(n)
        if o then o:Destroy() end
    end
end

local gui = new("ScreenGui", { Name = "BluePrintGui", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, root)
local main = round(new("Frame", { Size = UDim2.fromOffset(WIDTH, 315), Position = UDim2.fromOffset(12, 40), BackgroundColor3 = BG, BorderSizePixel = 0, Active = true }, gui), 8)
local title = round(new("TextLabel", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "   Blue Print | MuZo", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = TEXT, Font = Enum.Font.GothamBold, TextSize = 12, Active = true }, main), 8)
local closeB = round(new("TextButton", { Size = UDim2.fromOffset(20, 20), Position = UDim2.new(1, -23, 0, 3), BackgroundColor3 = BAD, BorderSizePixel = 0, Text = "X", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 11 }, title), 5)

local miniB = round(new("TextButton", { Size = UDim2.fromOffset(20, 20), Position = UDim2.new(1, -46, 0, 3), BackgroundColor3 = BG, BorderSizePixel = 0, Text = "-", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 13 }, title), 5)

local body = new(C.mobile and "ScrollingFrame" or "Frame", { Size = UDim2.new(1, -16, 1, -34), Position = UDim2.fromOffset(8, 30), BackgroundTransparency = 1 }, main)
local foot = body -- holds Import, Auto Build, Stop and the messages. On phones it stays in place below the part that scrolls
if C.mobile then
    body.BorderSizePixel, body.ScrollBarThickness, body.ScrollingDirection = 0, 3, Enum.ScrollingDirection.Y
    body.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
    foot = new("Frame", { BackgroundTransparency = 1 }, main)
    new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, foot)
    for i, b in { closeB, miniB } do b.Size, b.Position = UDim2.fromOffset(26, 24), UDim2.new(1, -28 * i, 0, 1) end
end
local small, scale = false, new("UIScale", {}, main)
-- the menu is as tall as its content, shrinks when the screen is too small for that and stays on the screen
local function heightOf(frame)
    local tall = 0
    for _, o in frame:GetChildren() do
        if o:IsA("GuiObject") and o.Visible then tall += o.Size.Y.Offset + 4 end
    end
    return tall
end
local function fit()
    local content = heightOf(body)
    local tall, screen = 34 + content, gui.AbsoluteSize.Y
    if C.mobile then
        local low = heightOf(foot)
        scale.Scale = screen >= 600 and 0.9 or 0.75 -- tablet, phone
        tall = math.min(tall + low, math.max(200, math.floor(screen * 0.65 / scale.Scale))) -- at most two thirds of the screen
        body.Size = UDim2.new(1, -13, 1, -34 - low)
        body.CanvasSize = UDim2.fromOffset(0, content)
        foot.Size, foot.Position = UDim2.new(1, -16, 0, low), UDim2.new(0, 8, 1, -low)
    end
    main.Size = UDim2.fromOffset(WIDTH, small and 26 or tall)
    if screen < 100 then return end -- not known yet
    if not small and not C.mobile then scale.Scale = math.clamp((screen - 12) / tall, 0.5, 1) end
    local at, height = main.Position, (small and 26 or tall) * scale.Scale
    if at.Y.Offset + height > screen - 4 then main.Position = UDim2.new(at.X.Scale, at.X.Offset, 0, math.max(4, screen - 4 - height)) end
end
miniB.Activated:Connect(function()
    small = not small
    body.Visible, foot.Visible, miniB.Text = not small, not small, small and "+" or "-"
    fit()
end)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, body):GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

local order = 0
local function nxt() order += 1 return order end

local function btn(text, col, parent, half)
    local b = new("TextButton", {
        Size = half and UDim2.new(0.5, -3, 1, 0) or UDim2.new(1, 0, 0, ROW),
        BackgroundColor3 = col, BorderSizePixel = 0, TextColor3 = Color3.new(1, 1, 1),
        Font = Enum.Font.GothamBold, TextSize = 12, LayoutOrder = nxt(),
    }, parent)
    put(b, text)
    return round(b, 6)
end
local function row()
    local f = new("Frame", { Size = UDim2.new(1, 0, 0, ROW), BackgroundTransparency = 1, LayoutOrder = nxt() }, body)
    new("UIListLayout", { Padding = UDim.new(0, 5), FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder }, f)
    return f
end

-- a row of equal buttons
local function buttons(names, size)
    local f, out = row(), {}
    for i, n in names do
        out[i] = btn(n, PANEL, f, true)
        out[i].Size, out[i].TextSize = UDim2.new(1 / #names, math.floor(-5 + 5 / #names), 1, 0), size or 11
    end
    return f, table.unpack(out)
end

local tabs = {}
for _, names in { { "ID", "Text", "Shapes" }, { "Decals", "Saves", "More" } } do
    for i, b in { select(2, buttons(names)) } do tabs[names[i]] = b end
end

local idBox = round(new("TextBox", {
    Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", PlaceholderText = "ID, link or build code",
    PlaceholderColor3 = Color3.fromRGB(140, 140, 155), TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 12,
    ClearTextOnFocus = false, LayoutOrder = nxt(),
}, body), 6)
local textBox = round(new("TextBox", {
    Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", PlaceholderText = "Your text (Enter = new line)",
    PlaceholderColor3 = Color3.fromRGB(140, 140, 155), TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 12, MultiLine = true,
    TextWrapped = true, ClearTextOnFocus = false, LayoutOrder = nxt(),
}, body), 6)

-- textColor: a Color3, a function(letterNumber) for rainbow, or "picture"
local more = {} -- the buttons of the More tab, and a few others
local tabRows = {} -- rows that only some tabs show
local colorRow, colorRow2, textColor, onColor = row(), row(), nil, nil
local function rainbow(i) return Color3.fromHSV(i * 0.13 % 1, 0.8, 1) end
local hexBox, pictureB
do
    colorRow.Size, colorRow2.Size = UDim2.new(1, 0, 0, 16), UDim2.new(1, 0, 0, 18)
    local swatches = {}
    local function pick(ring, col)
        textColor = col
        for s in swatches do s.Color, s.Thickness = s == ring and ACCENT or Color3.fromRGB(90, 90, 105), s == ring and 2 or 1 end
        if onColor then onColor() end
    end
    local function ringed(o)
        local ring = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
        swatches[ring] = true
        return ring
    end
    local function swatch(col, parent, size)
        local b = btn("", type(col) == "function" and Color3.new(1, 1, 1) or col, parent)
        b.Size = UDim2.fromOffset(size, size)
        local ring = ringed(b)
        b.Activated:Connect(function() pick(ring, col) end)
        return b, ring
    end
    local _, first = swatch(Color3.new(1, 1, 1), colorRow, 14)
    for _, c in { { 20, 20, 20 }, { 230, 50, 50 }, { 255, 140, 30 }, { 255, 215, 50 }, { 60, 190, 80 }, { 50, 120, 255 }, { 170, 70, 230 } } do swatch(Color3.fromRGB(c[1], c[2], c[3]), colorRow, 14) end
    local stops = {}
    for k = 0, 6 do stops[k + 1] = ColorSequenceKeypoint.new(k / 6, Color3.fromHSV(k / 6 % 1, 0.8, 1)) end
    new("UIGradient", { Color = ColorSequence.new(stops) }, (swatch(rainbow, colorRow, 14)))
    for _, c in { { 255, 150, 200 }, { 120, 80, 45 }, { 130, 130, 135 } } do swatch(Color3.fromRGB(c[1], c[2], c[3]), colorRow2, 14) end
    hexBox = round(new("TextBox", {
        Size = UDim2.new(0, 52, 1, 0), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", PlaceholderText = "#ff8800",
        PlaceholderColor3 = Color3.fromRGB(140, 140, 155), TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 10, ClearTextOnFocus = false, LayoutOrder = nxt(),
    }, colorRow2), 5)
    local hexRing = ringed(hexBox)
    hexBox.FocusLost:Connect(function()
        local h = hexBox.Text:match("%x+")
        if h and #h == 3 then h = h:gsub("%x", "%0%0") end -- #f80 = #ff8800
        if h and #h == 6 then pick(hexRing, Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16))) end
    end)
    pictureB = btn("My picture", PANEL, colorRow2)
    pictureB.Size, pictureB.TextSize = UDim2.new(0, 58, 1, 0), 9
    local pictureRing = ringed(pictureB)
    pictureB.Activated:Connect(function() pick(pictureRing, "picture") end)
    pick(first, Color3.new(1, 1, 1))
end

local function scroller(height)
    return round(new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = PANEL, BorderSizePixel = 0, ScrollBarThickness = 4,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, LayoutOrder = nxt(),
    }, body), 6)
end
local shapeList = scroller(110) -- cuts through a row on purpose, so you can see that there's more
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, shapeList)
new("UIGridLayout", { CellSize = UDim2.fromOffset(51, 20), CellPadding = UDim2.fromOffset(4, 4), SortOrder = Enum.SortOrder.LayoutOrder }, shapeList)
local saveBox = round(new("TextBox", {
    Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", PlaceholderText = "Name for this save",
    PlaceholderColor3 = Color3.fromRGB(140, 140, 155), TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 12,
    ClearTextOnFocus = false, LayoutOrder = nxt(),
}, body), 6)
local saveB = btn("Save everything I built", Color3.fromRGB(60, 160, 100), body)
more.copy = btn("Copy the build next to me", PANEL, body)
local saveList = scroller(96)
local wipeB = btn("Delete everything I built", BAD, body)
new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 2), PaddingBottom = UDim.new(0, 4) }, saveList)
new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, saveList)
more.kinds = {} -- what the search looks for -> button
tabRows.kinds, more.kinds.Decals, more.kinds.Meshes, more.kinds.Models = buttons({ "Decals", "Meshes", "Models" }, 10)
more.search = round(new("TextBox", {
    Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", PlaceholderText = "Search...",
    PlaceholderColor3 = Color3.fromRGB(140, 140, 155), TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 12,
    ClearTextOnFocus = false, LayoutOrder = nxt(),
}, body), 6)
local refreshB
tabRows.decals, more.find, refreshB, more.next = buttons({ "Search", "My decals", "Next" }, 10)
local list = scroller(190)
new("UIGridLayout", { CellSize = UDim2.fromOffset(53, 53), CellPadding = UDim2.fromOffset(4, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)

local r = row()
tabRows.size = r
local sizes = {} -- 16, 32, 64, 128 -> button
for _, n in { 16, 32, 64, 128 } do
    sizes[n] = btn(tostring(n), PANEL, r, true)
    sizes[n].Size = UDim2.new(1 / 5, -4, 1, 0)
end
local sizeBox = round(new("TextBox", {
    Size = UDim2.new(1 / 5, -4, 1, 0), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", PlaceholderText = "...",
    PlaceholderColor3 = Color3.fromRGB(140, 140, 155), TextColor3 = TEXT, Font = Enum.Font.GothamBold, TextSize = 12,
    ClearTextOnFocus = true, LayoutOrder = nxt(),
}, r), 6)
local _, dirB, speedB = buttons({ "Direction: Flat", "Speed: Normal" }, 10)
local detailB, bgB
tabRows.look, detailB, bgB, more.letters = buttons({ "Detail: High", "BG: Keep", "Letters: Normal" }, 10)
local thickB, styleB, boardB
tabRows.thick, thickB, styleB, boardB = buttons({ "Thick: 1", "Style: Normal", "Board: None" }, 10)
more.test = btn("Find the fastest speed", Color3.fromRGB(60, 160, 100), body)
more.row1, more.language, more.sound = buttons({ "Language: English", "Sound: On" }, 10)
more.row2, more.back, more.credit = buttons({ "Go back: On", "Chat: On" }, 10)
more.reply = round(new("TextBox", {
    Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", PlaceholderText = "Your own chat answer",
    PlaceholderColor3 = Color3.fromRGB(140, 140, 155), TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 10,
    TextTruncate = Enum.TextTruncate.AtEnd, ClearTextOnFocus = false, LayoutOrder = nxt(),
}, body), 6)
more.frameRow, more.frame = buttons({ "Frame: None" }, 10)
local importB = btn("1. Import (preview)", Color3.fromRGB(60, 160, 100), body)
r = row()
tabRows.build = r
local autoB, stopB = btn("2. Auto Build", Color3.fromRGB(200, 120, 40), r, true), btn("Stop", Color3.fromRGB(170, 60, 60), r, true)
local moveB, clearB, undoB, guardB
tabRows.move, moveB, clearB, undoB, guardB = buttons({ "Move", "Clear", "Undo", "Guard" }, 10)
local rotateB, mirrorB, upB, downB
tabRows.nudge, rotateB, mirrorB, upB, downB = buttons({ "Rotate", "Mirror", "Up", "Down" }, 10)
local leftB, rightB, farB, nearB, copiesB
tabRows.slide, leftB, rightB, farB, nearB, copiesB = buttons({ "Left", "Right", "Away", "Near", "x1" }, 10)
local bar = round(new("Frame", { Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = PANEL, BorderSizePixel = 0, Visible = false, LayoutOrder = nxt() }, foot), 3)
local fill = round(new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = GOOD, BorderSizePixel = 0 }, bar), 3)
local statusL = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, Text = "Ready. Import first, then Auto Build.", TextColor3 = TEXT,
    Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = nxt(),
}, foot)
if C.mobile then -- long messages get smaller letters instead of more lines
    importB.Parent, tabRows.build.Parent = foot, foot
    statusL.Size, statusL.TextScaled = UDim2.new(1, 0, 0, 42), true
    new("UITextSizeConstraint", { MaxTextSize = 11, MinTextSize = 7 }, statusL)
end

put(statusL, statusL.Text)
for _, o in { idBox, textBox, saveBox, more.reply, more.search } do put(o, o.PlaceholderText, "PlaceholderText") end

local function st(text, col)
    put(statusL, text)
    statusL.TextColor3 = col or TEXT
end
local function progress(text, part) -- part: 0-1, how much is done
    st(text)
    if part then
        part = math.clamp(part, 0, 1)
        fill.Size = UDim2.fromScale(part, 1)
        title.Text = ("   Blue Print | %d%%"):format(part * 100 // 1) -- also there when the menu is small
    end
end
local function clockText(s)
    s = math.ceil(s)
    return s >= 60 and ("%dm %ds"):format(s // 60, s % 60) or ("%ds"):format(s)
end

-- each tab shows its own inputs; the build buttons are shared by all tabs but Decals
local tab
local function setTab(name)
    tab = name
    for n, t in tabs do t.BackgroundColor3 = n == name and ACCENT or PANEL end
    local id, text, shapes, decals, saves = name == "ID", name == "Text", name == "Shapes", name == "Decals", name == "Saves"
    local extra = name == "More"
    for o, visible in {
        [idBox] = id, [textBox] = text, [colorRow] = text or shapes, [colorRow2] = text or shapes, [shapeList] = shapes,
        [tabRows.kinds] = decals, [more.search] = decals, [tabRows.decals] = decals, [list] = decals, [saveBox] = saves, [saveB] = saves, [more.copy] = saves, [saveList] = saves, [wipeB] = saves, [more.test] = extra, [more.row1] = extra, [more.row2] = extra, [more.reply] = extra,
        [tabRows.size] = id or text or shapes, [sizeBox] = id or shapes, [dirB] = id or text, [tabRows.look] = id or text, [detailB] = id, [bgB] = id, [more.letters] = text, [more.frameRow] = id, [tabRows.thick] = id or text, [styleB] = id, [boardB] = text,
        [importB] = id or text, [dirB.Parent] = not decals, [tabRows.build] = not decals, [tabRows.move] = not decals and not extra, [tabRows.nudge] = not decals and not extra, [tabRows.slide] = not decals and not extra,
    } do o.Visible = visible end
    for a, b in { [dirB] = speedB, [speedB] = dirB, [thickB] = false, [styleB] = false, [boardB] = false, [detailB] = false, [bgB] = false, [more.letters] = bgB } do -- alone in its row: use the whole row
        a.Size = (not b or b.Visible) and UDim2.new(0.5, -3, 1, 0) or UDim2.fromScale(1, 1)
    end
    for n, label in { [16] = "S", [32] = "M", [64] = "L", [128] = "XL" } do
        put(sizes[n], text and label or tostring(n))
    end
    fit()
end
setTab("ID")

local dragConn
do
local drag, d0, p0
title.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        drag, d0, p0 = true, i.Position, main.Position
        i.Changed:Connect(function()
            if i.UserInputState == Enum.UserInputState.End then drag = false end
        end)
    end
end)
dragConn = S.UserInputService.InputChanged:Connect(function(i)
    if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
        local d = i.Position - d0
        main.Position = UDim2.new(p0.X.Scale, p0.X.Offset + d.X, p0.Y.Scale, p0.Y.Offset + d.Y)
    end
end)
end

---------------------------------------------------------------- PNG files
--PNG-START
local decodePng
do
-- unpacks zlib data into a buffer of at most `size` bytes
local LEN_BASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
local LEN_BITS = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DIST_BASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 }
local DIST_BITS = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local function inflate(data, size)
    local src, total, pos = buffer.fromstring(data), #data, 2 -- 2 = after the zlib header
    local out, n, bits, have = buffer.create(size), 0, 0, 0

    local function need(k)
        while have < k do
            if pos < total then bits += buffer.readu8(src, pos) * 2 ^ have end
            if pos > total + 8 then error("The picture file is cut off", 0) end
            pos += 1
            have += 8
        end
    end
    local function take(k)
        if k == 0 then return 0 end
        need(k)
        local v = bits % 2 ^ k
        bits = bits // 2 ^ k
        have -= k
        return v
    end
    -- code lengths -> lookup: next `max` bits -> symbol * 16 + length
    local function tree(lens, count)
        local max, num, first, code = 0, {}, {}, 0
        for i = 1, count do
            local l = lens[i] or 0
            if l > 0 then num[l] = (num[l] or 0) + 1 max = math.max(max, l) end
        end
        for l = 1, 15 do
            code = (code + (num[l - 1] or 0)) * 2
            first[l] = code
        end
        local map = table.create(2 ^ max, 0)
        for i = 1, count do
            local l = lens[i] or 0
            if l > 0 then
                local c, rev = first[l], 0
                first[l] += 1
                for _ = 1, l do rev = rev * 2 + c % 2 c = c // 2 end
                for k = rev, 2 ^ max - 1, 2 ^ l do map[k + 1] = (i - 1) * 16 + l end
            end
        end
        return map, max
    end
    local function symbol(map, max)
        need(max)
        local v = map[bits % 2 ^ max + 1]
        if not v or v == 0 then error("The picture file is damaged", 0) end
        local l = v % 16
        bits = bits // 2 ^ l
        have -= l
        return v // 16
    end

    local fixedL, fixedLMax, fixedD, fixedDMax
    local clock = os.clock()
    repeat
        local last, kind = take(1), take(2)
        if kind == 0 then
            take(have % 8)
            local len = take(16)
            take(16)
            while len > 0 and have > 0 do -- bytes that were already read ahead
                if n < size then buffer.writeu8(out, n, take(8)) else take(8) end
                n += 1
                len -= 1
            end
            local fits = math.min(len, size - n, total - pos)
            if fits > 0 then buffer.copy(out, n, src, pos, fits) end
            n += len
            pos += len
        elseif kind == 3 then
            error("The picture file is damaged", 0)
        else
            local lit, litMax, dst, dstMax
            if kind == 1 then
                if not fixedL then
                    local l, d = {}, {}
                    for i = 0, 287 do l[i + 1] = i < 144 and 8 or i < 256 and 9 or i < 280 and 7 or 8 end
                    for i = 1, 30 do d[i] = 5 end
                    fixedL, fixedLMax = tree(l, 288)
                    fixedD, fixedDMax = tree(d, 30)
                end
                lit, litMax, dst, dstMax = fixedL, fixedLMax, fixedD, fixedDMax
            else
                local nl, nd, nc = take(5) + 257, take(5) + 1, take(4) + 4
                local cl = {}
                for i = 1, nc do cl[({ 17, 18, 19, 1, 9, 8, 10, 7, 11, 6, 12, 5, 13, 4, 14, 3, 15, 2, 16 })[i]] = take(3) end
                local map, max = tree(cl, 19)
                local lens = {}
                while #lens < nl + nd do
                    local s = symbol(map, max)
                    if s < 16 then
                        table.insert(lens, s)
                    else
                        local v = s == 16 and lens[#lens] or 0
                        for _ = 1, s == 16 and 3 + take(2) or s == 17 and 3 + take(3) or 11 + take(7) do table.insert(lens, v) end
                    end
                end
                lit, litMax = tree(lens, nl)
                dst, dstMax = tree(table.move(lens, nl + 1, nl + nd, 1, {}), nd)
            end
            local steps = 0
            while true do
                local s = symbol(lit, litMax)
                if s < 256 then
                    if n < size then buffer.writeu8(out, n, s) end
                    n += 1
                elseif s == 256 then
                    break
                else
                    local len = LEN_BASE[s - 256] + take(LEN_BITS[s - 256])
                    local d = symbol(dst, dstMax) + 1
                    local back = DIST_BASE[d] + take(DIST_BITS[d])
                    if back > n then error("The picture file is damaged", 0) end
                    len = math.min(len, size - n)
                    if len <= back then
                        if len > 0 then buffer.copy(out, n, out, n - back, len) end
                    else
                        for i = n, n + len - 1 do buffer.writeu8(out, i, buffer.readu8(out, i - back)) end
                    end
                    n += len
                end
                steps += 1
                if n > size + 1000 then error("The picture file is damaged", 0) end
                if steps % 5000 == 0 and os.clock() - clock > 0.03 then
                    task.wait()
                    clock = os.clock()
                end
            end
        end
    until last == 1 or n >= size
    return out
end

-- PNG file -> sample(x, y) -> r, g, b, a (0-1), width, height
function decodePng(data)
    if data:sub(1, 8) ~= "\137PNG\r\n\26\n" then error("That isn't a PNG picture", 0) end
    local W, H, depth, kind, lace
    local pal, alpha, packed, at = nil, nil, {}, 9
    while at + 7 <= #data do
        local len, name = string.unpack(">I4c4", data, at)
        local from = at + 8
        if name == "IHDR" then
            W, H, depth, kind = string.unpack(">I4I4BB", data, from)
            lace = data:byte(from + 12)
        elseif name == "PLTE" then
            pal = from
        elseif name == "tRNS" then
            alpha = data:sub(from, from + len - 1)
        elseif name == "IDAT" then
            table.insert(packed, data:sub(from, from + len - 1))
        elseif name == "IEND" then
            break
        end
        at = from + len + 4
    end
    if not W or W < 1 or H < 1 or #packed == 0 then error("The picture file is damaged", 0) end
    if W * H > 4096 * 4096 then error("That picture is too big (" .. W .. "x" .. H .. ")", 0) end

    local channels = ({ [0] = 1, [2] = 3, [3] = 1, [4] = 2, [6] = 4 })[kind]
    if not channels then error("The picture file is damaged", 0) end
    local passes = lace == 1 and { { 0, 0, 8, 8 }, { 4, 0, 8, 8 }, { 0, 4, 4, 8 }, { 2, 0, 4, 4 }, { 0, 2, 2, 4 }, { 1, 0, 2, 2 }, { 0, 1, 1, 2 } } or { { 0, 0, 1, 1 } }
    local perPixel, size = channels * depth, 0
    for _, p in passes do
        p.w, p.h = math.max(0, math.ceil((W - p[1]) / p[3])), math.max(0, math.ceil((H - p[2]) / p[4]))
        p.row = math.ceil(p.w * perPixel / 8)
        if p.w > 0 then size += p.h * (p.row + 1) end
    end
    local raw = inflate(table.concat(packed), size)
    local out, max = buffer.create(W * H * 4), 2 ^ depth - 1
    local step, start, clock = math.max(1, perPixel // 8), 0, os.clock()
    local keyR, keyG, keyB
    if alpha and kind == 0 and #alpha >= 2 then keyR = string.unpack(">I2", alpha)
    elseif alpha and kind == 2 and #alpha >= 6 then keyR, keyG, keyB = string.unpack(">I2I2I2", alpha) end

    for _, p in passes do
        if p.w > 0 then
            for y = 0, p.h - 1 do
                local filter, row = buffer.readu8(raw, start), start + 1
                local above = y > 0 and row - p.row - 1 or nil
                -- undo the row filter
                if filter > 0 then
                    for i = 0, p.row - 1 do
                        local a = i >= step and buffer.readu8(raw, row + i - step) or 0
                        local b = above and buffer.readu8(raw, above + i) or 0
                        local add
                        if filter == 1 then add = a
                        elseif filter == 2 then add = b
                        elseif filter == 3 then add = (a + b) // 2
                        else
                            local c = above and i >= step and buffer.readu8(raw, above + i - step) or 0
                            local pa, pb, pc = math.abs(b - c), math.abs(a - c), math.abs(a + b - 2 * c)
                            add = pa <= pb and pa <= pc and a or pb <= pc and b or c
                        end
                        buffer.writeu8(raw, row + i, (buffer.readu8(raw, row + i) + add) % 256)
                    end
                end
                local function value(i) -- i-th number of this row
                    if depth == 8 then return buffer.readu8(raw, row + i) end
                    if depth == 16 then return buffer.readu8(raw, row + i * 2) * 256 + buffer.readu8(raw, row + i * 2 + 1) end
                    local bit = i * depth
                    return buffer.readu8(raw, row + bit // 8) // 2 ^ (8 - depth - bit % 8) % 2 ^ depth
                end
                local ty = p[2] + y * p[4]
                for x = 0, p.w - 1 do
                    local r, g, b, a = 0, 0, 0, 255
                    if kind == 3 then
                        local i = value(x)
                        if pal then r, g, b = data:byte(pal + i * 3, pal + i * 3 + 2) end
                        a = alpha and alpha:byte(i + 1) or 255
                    else
                        local i = x * channels
                        r = value(i)
                        if kind == 2 or kind == 6 then g, b = value(i + 1), value(i + 2) else g, b = r, r end
                        if kind == 4 then a = value(i + 1) * 255 // max elseif kind == 6 then a = value(i + 3) * 255 // max end
                        if keyR and r == keyR and (kind == 0 or g == keyG and b == keyB) then a = 0 end
                        r, g, b = r * 255 // max, g * 255 // max, b * 255 // max
                    end
                    buffer.writeu32(out, (ty * W + p[1] + x * p[3]) * 4, r + g * 256 + b * 65536 + a * 16777216)
                end
                start = row + p.row
                if os.clock() - clock > 0.03 then
                    task.wait()
                    clock = os.clock()
                end
            end
        end
    end
    return function(x, y)
        local o = (y * W + x) * 4
        return buffer.readu8(out, o) / 255, buffer.readu8(out, o + 1) / 255, buffer.readu8(out, o + 2) / 255, buffer.readu8(out, o + 3) / 255
    end, W, H
end
end
--PNG-END

---------------------------------------------------------------- image -> grid
local openLink, openThumbnail, openPixels
do
local function download(url)
    local req = request or http_request or (syn and syn.request)
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET" })
        if ok and type(res) == "table" and res.StatusCode == 200 and type(res.Body) == "string" and #res.Body > 0 then return res.Body end
    end
    local ok, res = pcall(function() return game:HttpGet(url) end)
    return ok and type(res) == "string" and #res > 0 and res or nil
end

-- a picture (or a build code, as text) from a web link. PNG is read directly, other kinds (JPG, WebP, GIF) are turned into PNG by the free service wsrv.nl
function openLink(url)
    local data = download(url)
    local png = data and #data > 24 and data:sub(1, 4) == "\137PNG" and data
    -- decoding a huge picture here takes too long, so let the service shrink it first
    if png and string.unpack(">I4", png, 17) * string.unpack(">I4", png, 21) <= 2250000 then return decodePng(png) end
    if data and data:sub(1, 200):find("BP1:", 1, true) then return data end -- a shared build
    data = download("https://wsrv.nl/?w=512&h=512&fit=inside&output=png&url=" .. S.HttpService:UrlEncode(url))
    if data and data:sub(1, 4) == "\137PNG" then return decodePng(data) end
    if png then return decodePng(png) end
    error("That link doesn't lead to a picture I can read", 0)
end

-- Roblox's own preview picture of any asset: works when scripts aren't allowed to read the asset itself
function openThumbnail(id)
    for try = 1, 4 do
        local data = download(("https://thumbnails.roblox.com/v1/assets?assetIds=%d&size=420x420&format=Png&isCircular=false"):format(id))
        local ok, res = pcall(function() return S.HttpService:JSONDecode(data) end)
        local info = ok and type(res) == "table" and type(res.data) == "table" and res.data[1]
        if not info then break end
        if info.state == "Completed" and type(info.imageUrl) == "string" then
            data = download(info.imageUrl)
            if data then return decodePng(data) end
            break
        elseif info.state ~= "Pending" then
            error("Roblox has no preview for it (" .. tostring(info.state) .. ")", 0)
        end
        task.wait(try)
    end
    error("Roblox's preview couldn't be loaded", 0)
end

local imageTries = 3
local function openImage(imgId)
    local err
    for try = 1, imageTries do
        local ok, img = pcall(function() return S.AssetService:CreateEditableImageAsync(Content.fromAssetId(imgId)) end)
        if ok and img then
            imageTries = 3
            return img
        end
        err = ok and "Roblox returned no image" or img
        if try < imageTries then task.wait(0.4 * try) end
    end
    imageTries = 1 -- it probably never works here, so don't wait for it again
    error(tostring(err), 0)
end

-- returns sample(x, y) -> r, g, b, a (0-1), width, height
function openPixels(imgId)
    local img = openImage(imgId)
    local W, H = math.floor(img.Size.X), math.floor(img.Size.Y)
    local okB, buf = pcall(function() return img:ReadPixelsBuffer(Vector2.zero, Vector2.new(W, H)) end)
    okB = okB and buf ~= nil
    local px = not okB and img:ReadPixels(Vector2.zero, Vector2.new(W, H))
    pcall(function() img:Destroy() end)
    local function sample(x, y)
        local o = (y * W + x) * 4
        if okB then
            return buffer.readu8(buf, o) / 255, buffer.readu8(buf, o + 1) / 255, buffer.readu8(buf, o + 2) / 255, buffer.readu8(buf, o + 3) / 255
        end
        return px[o + 1], px[o + 2], px[o + 3], px[o + 4]
    end
    return sample, W, H
end
end
-- image grid: { image = true, n = n, [y * n + x + 1] = Color3 or nil when see-through }
-- the picture keeps its own shape: wide or tall ones get empty space instead of being stretched
local function readGrid(n, sample, W, H)
    local g = { image = true, n = n, up = upright }
    local w, h = n, n
    if W > H then h = math.max(1, math.round(n * H / W)) else w = math.max(1, math.round(n * W / H)) end
    local left, top = (n - w) // 2, upright and n - h or (n - h) // 2 -- standing pictures touch the ground
    for gy = 0, h - 1 do
        local y0 = math.floor(gy * H / h)
        local y1 = math.min(H, math.max(y0 + 1, math.floor((gy + 1) * H / h)))
        local sy = math.max(1, (y1 - y0) // 8)
        for gx = 0, w - 1 do
            local x0 = math.floor(gx * W / w)
            local x1 = math.min(W, math.max(x0 + 1, math.floor((gx + 1) * W / w)))
            local sx = math.max(1, (x1 - x0) // 8)
            local R, G, B, A, cnt = 0, 0, 0, 0, 0
            for y = y0, y1 - 1, sy do
                for x = x0, x1 - 1, sx do
                    local pr, pg, pb, pa = sample(x, y)
                    R += pr * pa G += pg * pa B += pb * pa A += pa cnt += 1
                end
            end
            if A / cnt > 0.1 then g[(top + gy) * n + left + gx + 1] = Color3.new(R / A, G / A, B / A) end
        end
        if gy % 16 == 15 then task.wait() end
    end
    return g
end

--LOOKS-START
-- cuts out a plain background: everything connected to the picture's edge that has the edge's main color.
-- Returns nil when there is no plain background.
local function cutBackground(g)
    local n, edge, groups = g.n, {}, {}
    local function far(a, b) return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) end
    local function at(x, y) return x >= 0 and y >= 0 and x < n and y < n and g[y * n + x + 1] or nil end
    for y = 0, n - 1 do
        for x = 0, n - 1 do
            if at(x, y) and not (at(x - 1, y) and at(x + 1, y) and at(x, y - 1) and at(x, y + 1)) then
                table.insert(edge, { x, y })
                local c, found = at(x, y), nil
                for _, k in groups do
                    if far(k.color, c) < 0.2 then found = k break end
                end
                if found then found.count += 1 else table.insert(groups, { color = c, count = 1 }) end
            end
        end
    end
    local top = groups[1]
    for _, k in groups do if k.count > top.count then top = k end end
    if not top or top.count < #edge * 0.4 then return nil end

    local out, queue, i = table.clone(g), {}, 1
    local function take(x, y)
        local c = at(x, y)
        if c and out[y * n + x + 1] and far(c, top.color) < 0.3 then
            out[y * n + x + 1] = nil
            table.insert(queue, { x, y })
        end
    end
    for _, p in edge do take(p[1], p[2]) end
    while queue[i] do
        local x, y = queue[i][1], queue[i][2]
        take(x - 1, y) take(x + 1, y) take(x, y - 1) take(x, y + 1)
        i += 1
    end
    for k in out do
        if type(k) == "number" then return out end
    end
    return nil -- the whole picture is one color, so keep it
end

-- cols: [(y * D + z) * W + x + 1] = Color3. Cuts the picture down to `count` colors and lets each cell
-- lean towards its neighbors (`smooth` = how much), so far fewer and bigger blocks come out.
local function simplify(cols, W, H, D, count, smooth)
    local cells, R, G, B, hist, order = {}, {}, {}, {}, {}, {}
    for i = 1, W * H * D do
        local c = cols[i]
        if c then
            local r, g, b = c.R * 255, c.G * 255, c.B * 255
            table.insert(cells, i)
            R[i], G[i], B[i] = r, g, b
            local key = r // 8 * 1024 + g // 8 * 32 + b // 8
            local h = hist[key]
            if not h then
                h = { 0, 0, 0, 0 }
                hist[key] = h
                table.insert(order, h)
            end
            h[1] += r h[2] += g h[3] += b h[4] += 1
        end
    end
    for _, h in order do h[1] /= h[4] h[2] /= h[4] h[3] /= h[4] end
    -- eyes notice green more than red and blue
    local function dist(r, g, b, p)
        local x, y, z = r - p[1], g - p[2], b - p[3]
        return 0.9 * x * x + 1.5 * y * y + 0.6 * z * z
    end

    -- pick start colors that are common and far apart, then settle them (k-means)
    local pal, far = {}, {}
    local first = order[1]
    for i, h in order do
        far[i] = math.huge
        if h[4] > first[4] then first = h end
    end
    local pick = first
    while #pal < count and pick do
        local p = { pick[1], pick[2], pick[3] }
        table.insert(pal, p)
        local best = 0
        pick = nil
        for i, h in order do
            far[i] = math.min(far[i], dist(h[1], h[2], h[3], p))
            local score = far[i] * math.sqrt(h[4])
            if far[i] > 30 and score > best then best, pick = score, h end
        end
    end
    local function nearest(r, g, b)
        local at, low = 1, math.huge
        for k, p in pal do
            local e = dist(r, g, b, p)
            if e < low then at, low = k, e end
        end
        return at
    end
    for _ = 1, 8 do
        local sum = {}
        for k in pal do sum[k] = { 0, 0, 0, 0 } end
        for _, h in order do
            local s, w = sum[nearest(h[1], h[2], h[3])], math.sqrt(h[4]) -- rare colors still count
            s[1] += h[1] * w s[2] += h[2] * w s[3] += h[3] * w s[4] += w
        end
        for k, s in sum do
            if s[4] > 0 then pal[k] = { s[1] / s[4], s[2] / s[4], s[3] / s[4] } end
        end
        task.wait()
    end

    local label = {}
    for n, i in cells do
        label[i] = nearest(R[i], G[i], B[i])
        if n % 4000 == 0 then task.wait() end
    end
    local near = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
    for _ = 1, 4 do
        for n, i in cells do
            if n % 4000 == 0 then task.wait() end
            local x, y, z = (i - 1) % W, (i - 1) // (W * D), (i - 1) // W % D
            local votes, own = {}, label[i]
            votes[own] = 0
            for _, o in near do
                local a, b, c = x + o[1], y + o[2], z + o[3]
                if a >= 0 and b >= 0 and c >= 0 and a < W and b < H and c < D then
                    local l = label[(b * D + c) * W + a + 1]
                    if l then votes[l] = (votes[l] or 0) + 1 end
                end
            end
            local best, low = own, math.huge
            for l, v in votes do
                local cost = dist(R[i], G[i], B[i], pal[l]) - v * smooth
                if cost < low or cost == low and l < best then best, low = l, cost end
            end
            label[i] = best
        end
        task.wait()
    end
    local final, out = {}, {}
    for k, p in pal do final[k] = Color3.fromRGB(math.round(p[1]), math.round(p[2]), math.round(p[3])) end
    for i, l in label do out[i] = final[l] end
    return out
end
--LOOKS-END

--BLOCKS-START
local function quantize(col, step)
    local function q(v) return math.clamp(math.round(v * 255 / step) * step, 0, 255) end
    local r, g, b = q(col.R), q(col.G), q(col.B)
    return r * 65536 + g * 256 + b, r, g, b
end

-- grid -> list of { size, center, corner, color } at the preview's exact spot
local function toBlocks(g, n, b)
    local keys, colors = {}, {}
    for i = 1, n * n do
        if g[i] then
            local key, cr, cg, cb = quantize(g[i], g.snap or C.snap)
            keys[i] = key
            colors[key] = colors[key] or Color3.fromRGB(cr, cg, cb)
        end
    end

    local function snap(v) return math.round(v * 2) / 2 end -- blocks sit on whole or half studs
    local out, half = {}, (n - 1) / 2
    local turned = math.abs(b.LookVector.X) > 0.5
    local function add(r, c, w, d)
        local sz, at
        if upright then
            sz = Vector3.new(turned and 1 or w, d, turned and w or 1)
            at = CFrame.new(c + (w - 1) / 2 - half, n - r - d / 2, -0.5)
        else
            sz = Vector3.new(turned and d or w, 1, turned and w or d)
            at = CFrame.new(c + (w - 1) / 2 - half, 0.5, r + (d - 1) / 2 - half)
        end
        local p = (b * at).Position
        local center = Vector3.new(snap(p.X), snap(p.Y), snap(p.Z))
        table.insert(out, { size = sz, center = center, corner = center - sz / 2 + Vector3.new(0.5, 0.5, 0.5), color = colors[keys[r * n + c + 1]] })
    end

    -- A block of w x d takes w + d actions, so the sizes that cover the most studs per action are cut out first
    local side, sizes = C.merge and math.min(C.maxSide, C.longest()) or 1, {}
    for w = 1, side do
        for d = 1, side do table.insert(sizes, { w, d, w * d / (w + d) }) end
    end
    table.sort(sizes, function(a, c)
        if a[3] ~= c[3] then return a[3] > c[3] end
        return a[1] > c[1]
    end)
    local run = {} -- how many cells of the same color follow to the right, this one included
    local function count(r, from, changed)
        for c = from, 0, -1 do
            local i = r * n + c + 1
            if c < changed and not keys[i] then break end -- nothing changes further left
            run[i] = not keys[i] and 0 or c + 1 < n and keys[i + 1] == keys[i] and run[i + 1] + 1 or 1
        end
    end
    for r = 0, n - 1 do count(r, n - 1, 0) end
    local work = 0
    for _, q in sizes do
        local w, d = q[1], q[2]
        for r = 0, n - d do
            for c = 0, n - w do
                local i = r * n + c + 1
                if run[i] >= w then
                    local key, fits = keys[i], true
                    for e = 1, d - 1 do
                        if run[i + e * n] < w or keys[i + e * n] ~= key then fits = false break end
                    end
                    if fits then
                        add(r, c, w, d)
                        for e = r, r + d - 1 do
                            for x = c, c + w - 1 do keys[e * n + x + 1] = nil end
                            count(e, c + w - 1, c)
                        end
                    end
                end
            end
            work += n
            if work > 60000 then work = 0 task.wait() end
        end
    end
    return out
end

---------------------------------------------------------------- mesh -> 3D grid
--VOXEL-START
-- tris: { a, b, c, color = Color3, tex = function(u, v) or nil, ua, ub, uc }   points: { p = Vector3, color = Color3 }
-- Longest side becomes n cells. Returns { W, H, D, n = cells used, [index] = Color3 }
local function voxelize(tris, points, n)
    local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
    local function grow(p)
        lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
        hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
    end
    for _, t in tris do grow(t.a) grow(t.b) grow(t.c) end
    for _, q in points do grow(q.p) end
    local ext = hi - lo
    local scale = n / math.max(ext.X, ext.Y, ext.Z, 1e-4)
    local function dim(v) return math.clamp(math.ceil(v * scale - 0.01), 1, n) end
    local W, H, D = dim(ext.X), dim(ext.Y), dim(ext.Z)
    local vox = { W = W, H = H, D = D, n = 0 }

    local sr, sg, sb, cnt = {}, {}, {}, {}
    local work = 0
    local function put(p, r, g, b)
        local x = math.clamp(math.floor((p.X - lo.X) * scale), 0, W - 1)
        local y = math.clamp(math.floor((p.Y - lo.Y) * scale), 0, H - 1)
        local z = math.clamp(math.floor((p.Z - lo.Z) * scale), 0, D - 1)
        local i = (y * D + z) * W + x + 1
        sr[i], sg[i], sb[i], cnt[i] = (sr[i] or 0) + r, (sg[i] or 0) + g, (sb[i] or 0) + b, (cnt[i] or 0) + 1
        work += 1
        if work % 60000 == 0 then task.wait() end
    end
    for _, q in points do put(q.p, q.color.R, q.color.G, q.color.B) end

    -- cover every triangle with sample points closer together than one cell, so no holes
    for _, t in tris do
        local a, b, c, ua, ub, uc = t.a, t.b, t.c, t.ua, t.ub, t.uc
        local ab, bc, ca = (a - b).Magnitude, (b - c).Magnitude, (c - a).Magnitude
        if ab <= bc and ab <= ca then a, b, c, ua, ub, uc = c, a, b, uc, ua, ub
        elseif ca <= ab and ca <= bc then a, b, c, ua, ub, uc = b, c, a, ub, uc, ua end
        local long, short = math.max(ab, bc, ca) * scale, math.min(ab, bc, ca) * scale -- b-c is the short edge
        local ki = math.max(1, math.ceil(long / 0.4))
        for i = 0, ki do
            local s = i / ki
            local p, q = a + (b - a) * s, a + (c - a) * s
            local kj = math.max(1, math.ceil(short * s / 0.4))
            for j = 0, kj do
                local f = j / kj
                local R, G, B = t.color.R, t.color.G, t.color.B
                if t.tex and ua then
                    local wa, wb, wc = 1 - s, s * (1 - f), s * f
                    local r, g, bl, al = t.tex(ua.X * wa + ub.X * wb + uc.X * wc, ua.Y * wa + ub.Y * wb + uc.Y * wc)
                    R, G, B = R + (r - R) * al, G + (g - G) * al, B + (bl - B) * al
                end
                put(p + (q - p) * f, R, G, B)
            end
        end
    end
    for i, k in cnt do vox[i] = Color3.new(sr[i] / k, sg[i] / k, sb[i] / k) end

    -- close one-cell pinholes: empty cells boxed in on two axes
    local fill = {}
    local function at(x, y, z)
        if x < 0 or y < 0 or z < 0 or x >= W or y >= H or z >= D then return nil end
        return vox[(y * D + z) * W + x + 1]
    end
    for y = 0, H - 1 do
        for z = 0, D - 1 do
            for x = 0, W - 1 do
                if not at(x, y, z) then
                    local x1, y1, z1 = at(x - 1, y, z), at(x, y - 1, z), at(x, y, z - 1)
                    local ax, ay, az = x1 and at(x + 1, y, z), y1 and at(x, y + 1, z), z1 and at(x, y, z + 1)
                    if (ax and ay) or (ay and az) or (ax and az) then fill[(y * D + z) * W + x + 1] = x1 or z1 end
                end
            end
        end
        if y % 8 == 7 then task.wait() end
    end
    for i, col in fill do vox[i] = col end
    -- walk through the empty cells from the outside: empty cells that can't be reached are inside, so nobody sees them
    local outside, queue = {}, {}
    local function visit(i)
        if not outside[i] and not vox[i] then
            outside[i] = true
            queue[#queue + 1] = i
        end
    end
    for y = 0, H - 1 do for z = 0, D - 1 do for x = 0, W - 1 do
        if x == 0 or y == 0 or z == 0 or x == W - 1 or y == H - 1 or z == D - 1 then visit((y * D + z) * W + x + 1) end
    end end end
    local done = 0
    while #queue > 0 do
        local i = table.remove(queue) - 1
        local x, z, y = i % W, i // W % D, i // (W * D)
        if x > 0 then visit(i) end
        if x < W - 1 then visit(i + 2) end
        if z > 0 then visit(i + 1 - W) end
        if z < D - 1 then visit(i + 1 + W) end
        if y > 0 then visit(i + 1 - W * D) end
        if y < H - 1 then visit(i + 1 + W * D) end
        done += 1
        if done % 60000 == 0 then task.wait() end
    end
    vox.free = {}
    for i = 1, W * H * D do
        if vox[i] then vox.n += 1 elseif not outside[i] then vox.free[i] = true end
    end
    return vox
end

-- 3D grid -> merged blocks in front of you, with the mesh's front facing you
local function voxMerge(vox, b, max)
    local W, H, D = vox.W, vox.H, vox.D
    local keys, colors = {}, {}
    for i = 1, W * H * D do
        if vox[i] then
            local key, cr, cg, cb = quantize(vox[i], vox.snap or C.meshSnap)
            keys[i] = key
            colors[key] = colors[key] or Color3.fromRGB(cr, cg, cb)
        end
    end
    local free = vox.free and table.clone(vox.free) or {} -- cells inside, where nobody can see what's there
    local rowUp, layerUp = W, W * D
    -- is this slab usable for a block with this color? Second result: does it hold any cell that must be built
    local function slab(key, from, stepA, a, stepB, b2)
        local needed = false
        for i = 0, a - 1 do
            local at = from + i * stepA
            for _ = 1, b2 do
                local k = keys[at]
                if k == key then needed = true elseif k ~= nil or not free[at] then return false end
                at += stepB
            end
        end
        return true, needed
    end
    local ORDERS = { { 1, 2, 3 }, { 2, 3, 1 }, { 3, 1, 2 }, { 1, 3, 2 }, { 2, 1, 3 }, { 3, 2, 1 } } -- 1 = x, 2 = z, 3 = y
    local STEP = { 1, rowUp, layerUp }
    -- the block that covers the most cells per action, growing from this cell. Returns its size in x, z, y
    local function grow(key, from, room, quick)
        local best, bw, bd, bh = -1, 1, 1, 1
        for way, order in ORDERS do
            if quick and way > 3 then break end -- big ones: half of the ways, the result is the same or very close
            local dims = { 1, 1, 1 }
            for _, axis in order do
                local o1, o2 = axis % 3 + 1, (axis + 1) % 3 + 1
                local last = 1
                for n = 1, math.min(max, room[axis]) - 1 do
                    local good, needed = slab(key, from + n * STEP[axis], STEP[o1], dims[o1], STEP[o2], dims[o2])
                    if not good then break end
                    if needed then last = n + 1 end -- hidden cells only count when something visible comes after them
                end
                dims[axis] = last
            end
            local w, d, h = dims[1], dims[2], dims[3]
            local covers = 0
            for y = 0, h - 1 do for z = 0, d - 1 do
                local at = from + y * layerUp + z * rowUp
                for x = at, at + w - 1 do if keys[x] == key then covers += 1 end end
            end end
            local score = covers / (w + d + h + 1) -- place + paint + resizes, and a bit for the block itself
            if score > best + 1e-6 then best, bw, bd, bh = score, w, d, h end
        end
        return bw, bd, bh, best
    end
    local out, turned = {}, math.abs(b.LookVector.X) > 0.5
    local function snap(v) return math.round(v * 2) / 2 end
    local scores, work = {}, 0 -- what each cell could cover the last time: that only gets less, so most cells are looked at once
    local LEVELS = max > 1 and { 12, 8, 5.5, 4, 3, 2.3, 1.8, 1.4, 1.1, 0 } or { 0 }
    -- the blocks that cover the most per action first, then smaller and smaller ones around them
    for _, level in LEVELS do for y = 0, H - 1 do for z = 0, D - 1 do for x = 0, W - 1 do
        local from = (y * D + z) * W + x + 1
        local key = keys[from]
        if key and (scores[from] or math.huge) >= level then
            local w, d, h, score = grow(key, from, { W - x, D - z, H - y }, level > 0 and (vox.n or 0) > 20000)
            scores[from] = score
            work += 1
            if work % 400 == 0 then task.wait() end
            if score < level then continue end
            for yy = 0, h - 1 do for zz = 0, d - 1 do
                local at = from + yy * layerUp + zz * rowUp
                for xx = at, at + w - 1 do keys[xx], free[xx] = nil, nil end
            end end
            local sz = Vector3.new(turned and d or w, h, turned and w or d)
            -- half turn around Y so the front looks at you
            local p = (b * CFrame.new(W // 2 - (x + w / 2), y + h / 2, D // 2 - (z + d / 2))).Position
            local center = Vector3.new(snap(p.X), snap(p.Y), snap(p.Z))
            table.insert(out, { size = sz, center = center, corner = center - sz / 2 + Vector3.new(0.5, 0.5, 0.5), color = colors[key] })
        end
    end end end end
    return out
end
-- big blocks save a lot on walls and floors but cost more on round things, so both are tried and the one with the fewest actions wins
local function voxBlocks(vox, b)
    local max = C.merge and math.min(C.maxSide, C.longest()) or 1
    local function merge(side) -- also counts the actions, and how many of them are for blocks that are as long as they can be
        local out, actions, full = voxMerge(vox, b, side), 0, 0
        for _, k in out do
            local n = k.size.X + k.size.Y + k.size.Z - 1
            actions += n
            if math.max(k.size.X, k.size.Y, k.size.Z) >= side then full += n end
        end
        return out, actions, full
    end
    local best, least, full = merge(math.min(max, 8))
    if max > 8 and full > least * 0.42 then -- with less than that, longer blocks never helped
        local other, actions = merge(max)
        if actions < least then best = other end
    end
    return best
end
--VOXEL-END

--MESH-START
local texId, addMesh, readParts
do

function texId(s) return s and tonumber(tostring(s):match("id=(%d+)") or tostring(s):match("(%d+)")) end

-- texture reader with a cache; nil when Roblox won't let us read it
local texCache = {}
local function texReader(s)
    local id = texId(s)
    if not id then return nil end
    if texCache[id] == nil then
        local ok, sample, W, H = pcall(openPixels, id)
        texCache[id] = ok and function(u, v)
            return sample(math.min(W - 1, math.floor((u % 1) * W)), math.min(H - 1, math.floor((v % 1) * H)))
        end or false
    end
    return texCache[id] or nil
end

C.texReader = texReader

-- adds the real triangles of a mesh asset. place(position, center, meshSize) -> world position
function addMesh(tris, id, place, color, tex)
    local em = S.AssetService:CreateEditableMeshAsync(Content.fromAssetId(id))
    assert(em, "Roblox returned no mesh")
    local ok, err = pcall(function()
        local pos, lo, hi = {}, Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
        for _, v in em:GetVertices() do
            local p = em:GetPosition(v)
            pos[v] = p
            lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
            hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
        end
        local mid, ext, found = (lo + hi) / 2, hi - lo, {}
        for v, p in pos do pos[v] = place(p, mid, ext) end
        for i, f in em:GetFaces() do
            local vs = em:GetFaceVertices(f)
            local uv = {}
            if tex then
                pcall(function() for k, u in em:GetFaceUVs(f) do uv[k] = em:GetUV(u) end end)
            end
            for k = 2, #vs - 1 do
                local whole = uv[1] and uv[k] and uv[k + 1]
                table.insert(found, { a = pos[vs[1]], b = pos[vs[k]], c = pos[vs[k + 1]], color = color, tex = whole and tex or nil, ua = uv[1], ub = uv[k], uc = uv[k + 1] })
            end
            if i % 3000 == 0 then task.wait() end
        end
        assert(#found > 0, "The mesh is empty")
        for _, t in found do table.insert(tris, t) end
    end)
    pcall(function() em:Destroy() end)
    if not ok then error(err, 0) end
end

local function addBox(tris, cf, size, color)
    local v = {}
    for i = 0, 7 do
        v[i] = cf * Vector3.new((i % 2 - 0.5) * size.X, (i // 2 % 2 - 0.5) * size.Y, (i // 4 - 0.5) * size.Z)
    end
    for _, f in { { 0, 1, 3, 2 }, { 4, 5, 7, 6 }, { 0, 1, 5, 4 }, { 2, 3, 7, 6 }, { 0, 2, 6, 4 }, { 1, 3, 7, 5 } } do
        table.insert(tris, { a = v[f[1]], b = v[f[2]], c = v[f[3]], color = color })
        table.insert(tris, { a = v[f[1]], b = v[f[3]], c = v[f[4]], color = color })
    end
end

-- rougher backup for locked meshes, unions, balls...: scan a hidden local copy with rays from all 6 sides
local function addScan(points, p, step)
    local copy = p:Clone()
    copy:ClearAllChildren()
    copy.Anchored, copy.CanCollide, copy.CanTouch, copy.CanQuery, copy.Transparency = true, false, false, true, 1
    local spot = CFrame.new(0, 2000, 0)
    copy.CFrame = spot
    copy.Parent = workspace
    local ok, err = pcall(function()
        task.wait(0.15)
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Include
        rp.FilterDescendantsInstances = { copy }
        local size, hits, rays = copy.Size, 0, 0
        local X, Y, Z = Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1)
        for _, ax in { { X, Y, Z, size.X, size.Y, size.Z }, { Y, X, Z, size.Y, size.X, size.Z }, { Z, X, Y, size.Z, size.X, size.Y } } do
            local dir, u, v, len, su, sv = ax[1], ax[2], ax[3], ax[4], ax[5], ax[6]
            local nu, nv = math.max(1, math.ceil(su / step)), math.max(1, math.ceil(sv / step))
            for i = 0, nu - 1 do
                for j = 0, nv - 1 do
                    local off = u * (((i + 0.5) / nu - 0.5) * su) + v * (((j + 0.5) / nv - 0.5) * sv)
                    for _, side in { 1, -1 } do
                        local reach = len / 2 + 1
                        local hit = workspace:Raycast(spot.Position + off - dir * (side * reach), dir * (side * reach * 2), rp)
                        if hit then
                            hits += 1
                            table.insert(points, { p = p.CFrame * (hit.Position - spot.Position), color = p.Color })
                        end
                        rays += 1
                        if rays % 4000 == 0 then task.wait() end
                    end
                end
            end
        end
        if hits == 0 then table.insert(points, { p = p.CFrame.Position, color = p.Color }) end
    end)
    copy:Destroy()
    if not ok then error(err, 0) end
end

-- parts of a loaded model -> 3D grid. Second result: how many meshes only got the rough scan
function readParts(parts, n)
    local tris, points, rough = {}, {}, 0
    local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
    for _, p in parts do
        local r = p.Size.Magnitude / 2
        local q = p.CFrame.Position
        lo = Vector3.new(math.min(lo.X, q.X - r), math.min(lo.Y, q.Y - r), math.min(lo.Z, q.Z - r))
        hi = Vector3.new(math.max(hi.X, q.X + r), math.max(hi.Y, q.Y + r), math.max(hi.Z, q.Z + r))
    end
    local ext = hi - lo
    -- the box above is bigger than the model, so rays are packed tighter than the final cells
    local step = math.max(ext.X, ext.Y, ext.Z) / n * 0.35

    for i, p in parts do
        st(("Reading shape %d / %d..."):format(i, #parts))
        local special = p:FindFirstChildOfClass("SpecialMesh")
        local isFile = special and special.MeshType == Enum.MeshType.FileMesh
        local id = p:IsA("MeshPart") and texId(p.MeshId) or isFile and texId(special.MeshId)
        local done = false
        if id then
            local skin = p:FindFirstChildOfClass("SurfaceAppearance") -- newer meshes have their colors in here
            local tex = texReader(isFile and special.TextureId or p.TextureID) or skin and texReader(skin.ColorMap) or nil
            local cf, sz = p.CFrame, p.Size
            done = pcall(addMesh, tris, id, function(v, mid, e)
                if isFile then return cf * (v * special.Scale + special.Offset) end
                local d = v - mid
                return cf * Vector3.new(d.X / math.max(e.X, 1e-5) * sz.X, d.Y / math.max(e.Y, 1e-5) * sz.Y, d.Z / math.max(e.Z, 1e-5) * sz.Z)
            end, p.Color, tex)
            if not done then rough += 1 end
        elseif p:IsA("Part") and p.Shape == Enum.PartType.Block and not special then
            addBox(tris, p.CFrame, p.Size, p.Color)
            done = true
        end
        if not done then addScan(points, p, step) end
    end
    return voxelize(tris, points, n), rough
end
end
--MESH-END

-- decides what an ID is: "parts" (model / mesh), or "image" with the real image ID
local function identify(id)
    local ok, objs = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
    if not ok or type(objs) ~= "table" or not objs[1] then return "unknown", id end
    local parts, image = {}, nil
    local function look(o)
        if o:IsA("BasePart") then
            if o.Transparency < 0.95 then table.insert(parts, o) end
        elseif (o:IsA("Decal") or o:IsA("Texture")) and not image then
            image = texId(o.Texture)
        end
    end
    for _, o in objs do
        look(o)
        for _, d in o:GetDescendants() do look(d) end
    end
    if #parts > 0 then return "parts", parts end
    return image and "image" or "unknown", image or id
end

---------------------------------------------------------------- text -> grid
--TEXT-START
local textGrid
do
-- 5x7 pixel font: 7 rows per letter, each row is two hex digits (5 bits)
local FONT = {}
for ch, rows in string.gmatch([[
A0E11111F111111 B1E11111E11111E C0E11101010110E D1E11111111111E E1F10101E10101F F1F10101E101010 G0E11101711110F
H1111111F111111 I0E04040404040E J0702020202120C K11121418141211 L1010101010101F M111B1515111111 N11111915131111
O0E11111111110E P1E11111E101010 Q0E11111115120D R1E11111E141211 S0F10100E01011E T1F040404040404 U1111111111110E
V11111111110A04 W1111111515150A X11110A040A1111 Y1111110A040404 Z1F01020408101F
a00000E010F110F b1010161911111E c00000E1010110E d01010D1311110F e00000E111F100E f0609081C080808 g000F11110F010E
h10101619111111 i04000C0404040E j0200060202120C k10101214181412 l0C04040404040E m00001A15151111 n00001619111111
o00000E1111110E p00001E111E1010 q00000D130F0101 r00001619101010 s00000E100E011E t08081C08080906 u0000111111130D
v00001111110A04 w0000111115150A x0000110A040A11 y000011110F010E z00001F0204081F
00E11131519110E 1040C040404040E 20E11010204081F 31F02040201110E 402060A121F0202 51F101E0101110E 60608101E11110E
71F010204080808 80E11110E11110E 90E11110F01020C
!04040404040004 ?0E110102040004 .00000000000C0C ,000000000C0408 '0C040800000000 "0A0A0A00000000 :000C0C000C0C00 ;000C0C000C0408
-0000001F000000 +0004041F040400 =00001F001F0000 _0000000000001F /00010204081000 \00100804020100 (02040808080402 )08040202020408
[0E08080808080E ]0E02020202020E <02040810080402 >08040201020408 *0004150E150400 #0A0A1F0A1F0A0A $040F140E051E04 %18190204081303
&0C12140815120D @0E11010D15150E ^040A1100000000 ~00000815020000 |04040404040404
]], "(%S)(%x%x%x%x%x%x%x%x%x%x%x%x%x%x)%s") do FONT[ch] = rows end
FONT["{"], FONT["}"] = "02040408040402", "08040402040408"
FONT["ı"], FONT["♥"], FONT["☺"] = "00000C0404040E", "000A1F1F0E0400", "000A0A00110E00"
FONT["☹"], FONT["★"], FONT["→"], FONT["←"] = "000A0A000E1100", "04041F0E0E1B11", "0004021F020400", "0004081F080400"
FONT["↑"], FONT["↓"], FONT["✓"], FONT["•"] = "040E1504040404", "04040404150E04", "00010102140800", "00000E0E0E0000"
FONT["₺"], FONT["€"], FONT["£"], FONT["°"] = "080A0C1A0D0906", "07081E081E0807", "0609081C08081F", "06090906000000"
FONT["ß"], FONT["¿"], FONT["¡"], FONT["…"] = "0C12121C12121C", "0400040810110E", "04000404040404", "00000000000015"
FONT["–"], FONT["—"] = FONT["-"], FONT["-"]

-- accents: base letter, rows above (nearest to the letter first), rows below
local ACCENT_OF = {
    ["Ç"] = { "C", {}, { 4, 8 } }, ["ç"] = { "c", {}, { 4, 8 } }, ["Ş"] = { "S", {}, { 4, 8 } }, ["ş"] = { "s", {}, { 4, 8 } },
    ["Ğ"] = { "G", { 0, 14, 17 }, {} }, ["ğ"] = { "g", { 14, 17 }, {} }, ["İ"] = { "I", { 0, 4 }, {} },
    ["Ö"] = { "O", { 0, 10 }, {} }, ["ö"] = { "o", { 10 }, {} }, ["Ü"] = { "U", { 0, 10 }, {} }, ["ü"] = { "u", { 10 }, {} },
}

-- letters of other languages: rows above (nearest to the letter first), the letters, what they are made of
for _, set in {
    { { 4, 2 }, "ÁáÉéÍíÓóÚúÝýĆćŃńŚśŹź", "AaEeIıOoUuYyCcNnSsZz" }, { { 4, 8 }, "ÀàÈèÌìÒòÙù", "AaEeIıOoUu" }, { { 10, 4 }, "ÂâÊêÎîÔôÛû", "AaEeIıOoUu" },
    { { 10 }, "ÄäËëÏï", "AaEeIı" }, { { 22, 13 }, "ÃãÑñÕõ", "AaNnOo" }, { { 4 }, "ÅåŻż", "AaZz" }, { { 4, 10 }, "ČčĚěŘřŠšŽž", "CcEeRrSsZz" },
} do
    local bases = {}
    for _, c in utf8.codes(set[3]) do table.insert(bases, utf8.char(c)) end
    local n = 0
    for _, c in utf8.codes(set[2]) do
        n += 1
        local rows = table.clone(set[1])
        if n % 2 == 1 then table.insert(rows, 1, 0) end -- capitals: one row of air
        ACCENT_OF[utf8.char(c)] = { bases[n], rows, {} }
    end
end

-- letter -> set of pixels { x, y } (y 0 = top of a normal letter) and its width; empty side columns are cut
local function glyph(ch)
    if ch == " " then return {}, 3 end
    local acc = ACCENT_OF[ch]
    local rows = FONT[acc and acc[1] or ch]
    if not rows then return nil, 0 end
    local px, lo, hi = {}, 5, 0
    local function line(bits, y)
        for x = 0, 4 do
            if bit32.band(bits, bit32.lshift(1, 4 - x)) ~= 0 then
                table.insert(px, { x, y })
                lo, hi = math.min(lo, x), math.max(hi, x)
            end
        end
    end
    for y = 0, 6 do line(tonumber(rows:sub(y * 2 + 1, y * 2 + 2), 16), y) end
    if acc then
        for i, bits in acc[2] do line(bits, -i) end
        for i, bits in acc[3] do line(bits, 6 + i) end
    end
    for _, p in px do p[1] -= lo end
    return px, hi - lo + 1
end

-- color: a Color3, or a function that gives each letter (by number) its own
-- returns a grid like the mesh one (or nil if there is nothing to draw) and the letters it doesn't know
-- gap: empty pixels between letters
function textGrid(text, color, scale, flat, bold, gap)
    gap = gap or 1
    text = text:gsub("\r\n?", "\n"):gsub("<3", "♥"):gsub(":%)", "☺"):gsub(":%(", "☹")
    for from, to in { ["“"] = '"', ["”"] = '"', ["‘"] = "'", ["’"] = "'", ["❤"] = "♥", ["\u{FE0F}"] = "" } do text = text:gsub(from, to) end -- what phones type
    local lines = {}
    for raw in (text .. "\n"):gmatch("(.-)\n") do
        local cur = ""
        for word in raw:gmatch("%S+") do -- long lines wrap between words
            if cur ~= "" and (utf8.len(cur) or #cur) + (utf8.len(word) or #word) + 1 > 16 then
                table.insert(lines, cur)
                cur = word
            else
                cur = cur == "" and word or cur .. " " .. word
            end
        end
        table.insert(lines, cur)
    end

    local laid, width, unknown, tall, letter = {}, 0, {}, false, 0
    for _, l in lines do
        local px, x = {}, 0
        for ch in l:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            local g, w = glyph(ch)
            if g then
                if bold and w > 0 and ch ~= " " then
                    local has = {}
                    for _, q in g do has[q[2] * 16 + q[1]] = true end
                    for i = 1, #g do
                        local at = g[i][2] * 16 + g[i][1]
                        if has[at + 1] or not has[at + 2] then table.insert(g, { g[i][1] + 1, g[i][2] }) end -- holes of one pixel stay open
                    end
                    w += 1
                end
                tall = tall or ACCENT_OF[ch] ~= nil
                if w > 0 and ch ~= " " then letter += 1 end
                for _, p in g do table.insert(px, { x + p[1], p[2], letter }) end
                x += w + gap
            else
                table.insert(unknown, ch)
            end
        end
        table.insert(laid, { px = px, w = math.max(0, x - gap) })
        width = math.max(width, x - gap)
    end

    local all, top, bottom, step = {}, math.huge, -math.huge, (tall and 12 or 8) + gap
    for i, l in laid do
        local off = (width - l.w) // 2 -- centered
        for _, p in l.px do
            local y = p[2] + (i - 1) * step
            table.insert(all, { p[1] + off, y, p[3] })
            top, bottom = math.min(top, y), math.max(bottom, y)
        end
    end
    if #all == 0 then return nil, unknown end

    local W, rows = width * scale, (bottom - top + 1) * scale
    local vox = { text = true, W = W, H = flat and 1 or rows, D = flat and rows or 1, n = 0, snap = 1 }
    for _, p in all do
        for sx = 0, scale - 1 do
            for sy = 0, scale - 1 do
                -- voxBlocks turns grids around to face you, so columns go in backwards here
                local x, up = W - 1 - (p[1] * scale + sx), rows - 1 - ((p[2] - top) * scale + sy)
                local i = up * W + x + 1 -- same index standing (up = y) and flat (up = z)
                if not vox[i] then vox.n += 1 end
                vox[i] = type(color) == "function" and color(p[3]) or color
            end
        end
    end
    return vox, unknown
end
end
--TEXT-END

---------------------------------------------------------------- shapes
--SHAPES-START
local SHAPES, shapeGrid, relief
do
-- name, width, height, depth (parts of the chosen size, 0 = one stud), inside(x, y, z): each from -1 to 1, y up, z = 1 is the side near you.
-- inside can also return a Color3
local BROWN, GREEN = Color3.fromRGB(120, 80, 45), Color3.fromRGB(60, 150, 60)
local WHITE, BLACK, RED, DARKRED = Color3.fromRGB(245, 245, 245), Color3.fromRGB(25, 25, 25), Color3.fromRGB(200, 45, 40), Color3.fromRGB(160, 30, 30)
local ORANGE, YELLOW, STEEL, STONE = Color3.fromRGB(240, 130, 30), Color3.fromRGB(250, 205, 50), Color3.fromRGB(190, 200, 210), Color3.fromRGB(125, 125, 130)
local PINK = Color3.fromRGB(245, 150, 185)
local WOOD, CREAM, GLASS = Color3.fromRGB(110, 70, 40), Color3.fromRGB(235, 220, 185), Color3.fromRGB(130, 200, 240)
SHAPES = {
    { "Ball", 1, 1, 1, function(x, y, z) return x * x + y * y + z * z <= 1 end },
    { "Dome", 1, 0.5, 1, function(x, y, z) local h = (y + 1) / 2 return x * x + h * h + z * z <= 1 end },
    { "Cube", 1, 1, 1, function() return true end },
    { "Pyramid", 1, 0.5, 1, function(x, y, z) return math.max(math.abs(x), math.abs(z)) <= (1 - y) / 2 + 0.02 end },
    { "Tower", 0.5, 1, 0.5, function(x, _, z) return x * x + z * z <= 1 end },
    { "Cone", 0.75, 1, 0.75, function(x, y, z) return math.sqrt(x * x + z * z) <= (1 - y) / 2 + 0.02 end },
    { "Heart", 1, 0.9, 0.3, function(x, y, z)
        local a, b = x * 1.16, y * 1.12 + 0.13
        local k = a * a + b * b - 1 + z * z * 0.35
        return k * k * k - a * a * b * b * b <= 0
    end },
    { "Star", 1, 1, 0.2, function(x, y, z)
        local r, a = math.sqrt(x * x + y * y), math.atan2(x, y) % (math.pi * 0.4)
        a = math.min(a, math.pi * 0.4 - a) -- 0 = towards a point, pi / 5 = towards a notch
        return r * (math.cos(a) + math.sin(a) * 2.23) <= 1 - math.abs(z) * 0.3
    end },
    { "Diamond", 0.75, 1, 0.75, function(x, y, z) return math.abs(x) + math.abs(y) + math.abs(z) <= 1.02 end },
    { "Ring", 1, 1, 0.25, function(x, y, z) local r = (math.sqrt(x * x + y * y) - 0.75) * 4 return r * r + z * z <= 1 end },
    { "Arch", 1, 0.75, 0.25, function(x, y) local h = (y + 1) * 0.75 return x * x + h * h > 0.45 end },
    { "Stairs", 0.5, 1, 1, function(_, y, z) return y <= 0.001 - z end },
    { "Spiral", 1, 1, 1, function(x, y, z)
        local r = math.sqrt(x * x + z * z)
        if r <= 0.16 then return true end
        return r <= 1 and (math.atan2(z, x) / math.pi - y * 2) % 2 < 0.28 -- one step per slice, two turns
    end },
    { "Tree", 0.75, 1, 0.75, function(x, y, z)
        local up = (y - 0.35) / 0.65
        if x * x + up * up + z * z <= 1 then return GREEN end
        return y < 0 and x * x + z * z <= 0.045 and BROWN
    end },
    { "Wall", 1, 0.5, 0, function() return true end },
    { "Floor", 1, 0, 1, function() return true end },
    -- ready-made builds with their own colors. i, j, k = studs from the left, the ground and the front, of W, H, D
    { "House", 1, 0.95, 0.8, function(_, _, _, i, j, k, W, H, D)
        local wall, mid = math.floor(H * 0.5), (W - 1) / 2
        local edge = i == 0 or i == W - 1 or k == 0 or k == D - 1
        local side = math.abs(i - mid)
        if j == 0 then return edge and STONE or WOOD end
        if j < wall then
            if not edge then return nil end
            local door = math.max(1.5, W // 14)
            if k == 0 and side <= door and j <= math.max(5, wall * 0.6) then return nil end
            local mid2, high = (D - 1) / 2, j >= wall * 0.4 and j <= wall * 0.75
            local corner = (i == 0 or i == W - 1) and (k == 0 or k == D - 1)
            if high and not corner then
                if (k == 0 or k == D - 1) and math.abs(side - W * 0.32) <= W * 0.08 then return GLASS end
                if (i == 0 or i == W - 1) and math.abs(k - mid2) <= D * 0.14 then return GLASS end
            end
            return corner and WOOD or CREAM
        end
        local half = (W / 2) * (1 - (j - wall) / math.max(1, H - wall)) -- the roof gets narrower towards the top
        local slope = W / 2 / math.max(1, H - wall)
        if side <= half and side > half - slope - 0.6 then return RED end
        return side <= half and (k == 0 or k == D - 1) and CREAM or nil
    end },
    { "Castle", 1, 0.7, 1, function(x, _, z, i, j, k, W, H, D)
        local r = 0.24
        local tx, tz = math.abs(x) - (1 - r), math.abs(z) - (1 - r)
        local d = math.sqrt(tx * tx + tz * tz)
        local top, wall = math.floor(H * 0.7), math.floor(H * 0.45)
        if d <= r then -- four round towers with pointed roofs
            if j < top then return d > r - 3 / W and STONE or nil end
            return d <= r * (H - j) / math.max(1, H - top) and RED or nil
        end
        local a, b = i, k
        local inset = math.max(1, math.floor(W * 0.08))
        local onX = b >= inset and b <= inset + 1 or b <= D - 1 - inset and b >= D - 2 - inset
        local onZ = a >= inset and a <= inset + 1 or a <= W - 1 - inset and a >= W - 2 - inset
        if not (onX and a >= inset and a <= W - 1 - inset or onZ and b >= inset and b <= D - 1 - inset) then return nil end
        if b <= inset + 1 and math.abs(x) <= 0.16 and j <= wall * 0.65 then return nil end -- gate
        if j < wall then return STONE end
        return j == wall and (onX and a or b) // math.max(1, W // 16) % 2 == 0 and STONE or nil
    end },
    { "Snowman", 0.6, 1, 0.6, function(x, y, z)
        local function ball(cy, r) local a, b = (y - cy) / (r * 0.6), z / r return (x / r) ^ 2 + a * a + b * b <= 1 end
        if y > 0.72 then return x * x + z * z <= 0.12 and BLACK or nil end
        if y > 0.66 then return x * x + z * z <= 0.33 and BLACK or nil end
        if z > 0.1 and math.abs(x) < 0.12 and y > 0.36 and y < 0.45 then return ORANGE end
        if ball(0.45, 0.5) then
            return z > 0 and y > 0.47 and y < 0.58 and math.abs(math.abs(x) - 0.22) < 0.1 and BLACK or WHITE
        end
        if ball(-0.02, 0.7) then return z > 0 and math.abs(x) < 0.09 and (y * 10 + 10) % 2.4 < 1 and BLACK or WHITE end
        return ball(-0.55, 0.98) and WHITE or nil
    end },
    { "Mushroom", 1, 0.9, 1, function(x, y, z)
        local r2 = x * x + z * z
        if y < 0.05 then return r2 <= 0.1 + (y < -0.8 and 0.05 or 0) and CREAM or nil end
        if r2 + ((y - 0.05) / 0.95) ^ 2 > 1 then return nil end
        local a = math.atan2(z, x) / math.pi * 3
        local spot = y > 0.2 and y < 0.6 and (a % 1 - 0.5) ^ 2 * 2 + ((y - 0.4) / 0.2) ^ 2 * 0.2 < 0.12 or r2 < 0.08
        return spot and WHITE or RED
    end },
    { "Rocket", 0.5, 1, 0.5, function(x, y, z)
        local r = math.sqrt(x * x + z * z)
        if y > 0.45 then return r <= 0.6 * math.sqrt(math.max(0, (1 - y) / 0.55)) + 0.03 and RED or nil end
        if y < -0.85 then return r <= 0.4 and ORANGE or nil end
        if r <= 0.6 then return z > 0 and x * x + ((y - 0.15) * 2) ^ 2 < 0.09 and GLASS or math.abs(y + 0.3) < 0.04 and RED or WHITE end
        return y < -0.3 and math.min(math.abs(x), math.abs(z)) < 0.13 and r <= 0.6 + (-0.3 - y) * 0.75 and RED or nil -- fins
    end },
    { "Gift", 0.8, 0.9, 0.8, function(x, y, z)
        if y <= 0.6 then return (math.abs(x) < 0.16 or math.abs(z) < 0.16) and YELLOW or (y > 0.35 and DARKRED or math.max(math.abs(x), math.abs(z)) < 0.93 and RED or nil) end
        local a, b = (math.abs(x) - 0.3) / 0.3, (y - 0.8) / 0.2
        return math.abs(z) < 0.2 and (a * a + b * b <= 1 and a * a + b * b > 0.12 or math.abs(x) < 0.12) and YELLOW or nil
    end },
    { "Smiley", 1, 1, 1, function(x, y, z)
        if x * x + y * y + z * z > 1 then return nil end
        if z > 0 then
            if ((math.abs(x) - 0.33) / 0.12) ^ 2 + ((y - 0.28) / 0.2) ^ 2 <= 1 then return BLACK end
            local r = math.sqrt(x * x + y * y)
            if y < -0.12 and r > 0.46 and r < 0.64 then return BLACK end
        end
        return YELLOW
    end },
    { "Sword", 0.4, 1, 0, function(x, y)
        if y < -0.88 then return math.abs(x) < 0.3 and YELLOW or nil end
        if y < -0.55 then return math.abs(x) < 0.2 and BROWN or nil end
        if y < -0.42 then return YELLOW end
        return math.abs(x) < math.min(0.42, (1 - y) * 1.6) and (x < 0 and WHITE or STEEL) or nil
    end },
    { "Car", 1, 0.4, 0.5, function(x, y, z)
        local wx, wy = (math.abs(x) - 0.58) / 0.2, (y + 0.5) / 0.5
        local wheel = wx * wx + wy * wy
        if wheel <= 1 and math.abs(z) > 0.7 then return wheel < 0.2 and STEEL or BLACK end
        if y < -0.65 or wheel <= 1.3 and math.abs(z) > 0.7 then return nil end
        if y < 0.15 then
            if math.abs(x) > 0.94 and y > -0.3 and math.abs(z) > 0.45 then return x > 0 and YELLOW or DARKRED end -- lights
            return RED
        end
        local cx = math.abs(x + 0.1)
        if cx > 0.62 - (y - 0.15) * 0.25 or math.abs(z) > 0.85 then return nil end
        return (y > 0.75 or cx < 0.06) and RED or GLASS
    end },
    { "Boat", 1, 0.95, 0.4, function(x, y, z, _, _, _, W, _, D)
        if y < -0.55 then
            local long = 0.98 + (y + 0.55) * 0.5
            local a = x / long
            if a * a > 1 or math.abs(z) > (1 - a * a) ^ 0.5 * (0.95 + (y + 0.55) * 0.6) then return nil end
            return y > -0.68 and WHITE or BROWN
        end
        if math.abs(z) > 1.5 / D then return nil end
        if math.abs(x) < 1.5 / W then return WOOD end -- mast
        if y < -0.38 or y > 0.92 then return nil end
        local wide = (0.92 - y) / 1.3
        return x > 0 and (x <= wide * 0.85 and WHITE) or x < 0 and (-x <= wide * 0.6 and RED) or nil
    end },
    { "Cake", 1, 0.85, 1, function(x, y, z, _, _, _, W)
        local r, a = math.sqrt(x * x + z * z), math.atan2(z, x)
        if y < 0.35 then
            local low = y < -0.3
            local top, wide = low and -0.3 or 0.35, low and 1 or 0.65
            return r <= wide and (y > top - 0.22 - math.sin(a * (low and 9 or 6)) * 0.1 and WHITE or PINK) or nil
        end
        if math.max(math.abs(math.abs(x) - 0.3), math.abs(math.abs(z) - 0.3)) < 1.1 / W then return y < 0.75 and GLASS or ORANGE end -- candles
        return r < 0.16 and y < 0.6 and RED or nil -- cherry
    end },
    { "Lighthouse", 0.5, 1, 0.5, function(x, y, z)
        local r = math.sqrt(x * x + z * z)
        if y < -0.86 then return r <= 1 and STONE or nil end
        if y < 0.5 then
            if r > 0.72 - (y + 0.86) * 0.18 then return nil end
            if z > 0 and math.abs(x) < 0.17 and y < -0.6 then return WOOD end
            return math.floor((y + 0.86) / 0.272) % 2 == 0 and WHITE or RED
        end
        if y < 0.58 then return r <= 0.7 and BLACK or nil end
        if y < 0.78 then return r <= 0.38 and YELLOW or nil end
        return r <= 0.55 * (1 - y) / 0.22 + 0.05 and RED or nil
    end },
    { "Bridge", 1, 0.35, 0.3, function(x, y, z, _, _, _, _, H, D)
        local top = 0.62 * (1 - x * x) - 0.3
        if y > top then return y <= top + 2.5 / H and math.abs(z) > 1 - 2.1 / D and WOOD or nil end
        return (x / 0.62) ^ 2 + ((y + 1) / 0.95) ^ 2 > 1 and STONE or nil
    end },
    { "Cat", 0.6, 1, 0.75, function(x, y, z)
        local function ball(cy, cz, rx, ry, rz) return (x / rx) ^ 2 + ((y - cy) / ry) ^ 2 + ((z - cz) / rz) ^ 2 <= 1 end
        local side = math.abs(x)
        if y > 0.45 and math.abs(z - 0.15) < 0.2 and math.abs(side - 0.52) < (1.05 - y) * 0.55 then return ORANGE end -- ears
        if ball(0.28, 0.15, 0.85, 0.42, 0.62) then
            if z > 0.3 then
                if (side - 0.38) ^ 2 * 40 + (y - 0.36) ^ 2 * 90 < 1 then return BLACK end
                if side < 0.14 and y > 0.12 and y < 0.24 then return PINK end
                if side < 0.42 and y < 0.18 then return WHITE end
            end
            return ORANGE
        end
        if y < -0.82 and side > 0.2 and side < 0.75 and z > 0 and z < 0.95 then return WHITE end -- paws
        if ball(-0.5, -0.1, 0.85, 0.62, 0.72) then return z > 0.2 and side < 0.4 and WHITE or ORANGE end
        return side < 0.18 and (z + 0.75) ^ 2 * 14 + (y + 0.45) ^ 2 * 3.5 < 1 and ORANGE or nil -- tail
    end },
    { "Robot", 0.6, 1, 0.45, function(x, y, z)
        local side = math.abs(x)
        if y > 0.86 then return side < 0.09 and math.abs(z) < 0.2 and (y > 0.93 and YELLOW or STEEL) or nil end -- antenna
        if y > 0.4 then
            if side > 0.55 or math.abs(z) > 0.8 then return side < 0.68 and math.abs(y - 0.62) < 0.09 and math.abs(z) < 0.3 and STEEL or nil end
            if z > 0.55 then
                if math.abs(side - 0.26) < 0.13 and math.abs(y - 0.68) < 0.07 then return GLASS end
                if side < 0.33 and math.abs(y - 0.5) < 0.035 then return BLACK end
            end
            return RED
        end
        if y > 0.33 then return side < 0.22 and math.abs(z) < 0.4 and STEEL or nil end -- neck
        if y > -0.35 then
            if side > 0.72 then return math.abs(z) < 0.45 and (y < -0.22 and STEEL or RED) or nil end -- arms
            if side > 0.64 then return y > 0.12 and math.abs(z) < 0.4 and STEEL or nil end
            if z > 0.7 and side < 0.36 and y > -0.12 and y < 0.2 then return side < 0.12 and y > 0 and YELLOW or BLACK end
            return RED
        end
        if side < 0.12 or side > 0.55 then return nil end
        return y < -0.85 and RED or math.abs(z) < 0.55 and STEEL or nil -- feet and legs
    end },
    { "Plane", 1, 0.35, 0.95, function(x, y, z, _, _, _, W)
        local side = math.abs(x)
        -- flies towards you: nose at z = 1
        local wide = z > 0.6 and 0.16 * math.sqrt(math.max(0, 1 - ((z - 0.6) / 0.4) ^ 2)) or z < -0.4 and 0.16 * (1 + (z + 0.4) * 0.9) or 0.16
        local r = (x / wide) ^ 2 + ((y + 0.35) / (wide * 3)) ^ 2
        if wide > 0.01 and r <= 1 then
            if z > 0.55 and z < 0.75 and y > -0.2 then return GLASS end
            return side > wide * 0.75 and math.abs(y + 0.3) < 0.1 and z < 0.5 and z > -0.5 and (z * 10) % 2 < 1 and GLASS or WHITE
        end
        if math.abs(y + 0.45) < 0.1 and z < 0.32 - side * 0.5 and z > -0.05 - side * 0.35 then return RED end -- wings
        if (side - 0.45) ^ 2 * 180 + ((y + 0.72) / 0.26) ^ 2 < 1 and z > -0.08 and z < 0.3 then return STEEL end -- engines
        if z < -0.72 and side < 0.4 and math.abs(y + 0.2) < 0.1 and z > -0.98 then return RED end
        return side < math.max(0.035, 1.1 / W) and y > -0.2 and z < -0.62 - (y + 0.2) * 0.12 and RED or nil -- tail
    end },
    { "Flower", 0.8, 1, 0.3, function(x, y, z)
        local cy = (y - 0.42) / 0.8
        local r, a = math.sqrt(x * x + cy * cy), math.atan2(x, cy)
        if r < 0.24 and math.abs(z) < 0.95 then return YELLOW end
        if r <= 0.44 + 0.28 * math.abs(math.cos(a * 3)) and math.abs(z) < 0.6 then return PINK end
        if y > 0.1 then return nil end
        if math.abs(x) < 0.07 and math.abs(z) < 0.35 then return GREEN end
        local lx, ly = (math.abs(x) - 0.33) / 0.3, (y + 0.55 - math.abs(x) * 0.45) / 0.11
        return lx * lx + ly * ly <= 1 and math.abs(z) < 0.35 and GREEN or nil -- leaves
    end },
    { "Crown", 1, 0.6, 1, function(x, y, z, _, _, _, W)
        local r, a = math.sqrt(x * x + z * z), math.atan2(x, z)
        if r > 1 or r < 1 - math.max(0.14, 4.2 / W) then return nil end
        local point = math.abs((a / math.pi * 4 + 0.5) % 1 - 0.5) * 2 -- 0 = at one of the 8 points
        if y > 0.86 - point * 1.05 then return nil end
        if y > 0.62 then return WHITE end
        if y < -0.8 or math.abs(y + 0.2) < 0.06 then return ORANGE end
        return ((point * 0.39) / 0.13) ^ 2 + ((y + 0.5) / 0.2) ^ 2 <= 1 and RED or YELLOW -- gems
    end },
    { "Throne", 0.6, 1, 0.6, function(x, y, z)
        local side = math.abs(x)
        if y < -0.88 then return STONE end
        if z < -0.6 then -- back
            if side > 0.72 then return y < 0.75 and YELLOW or side > 0.76 and y < 0.95 and RED or nil end
            local top = 0.62 + 0.3 * math.sqrt(1 - (side / 0.75) ^ 2)
            if y > top then return nil end
            return (y > top - 0.12 or side > 0.6) and YELLOW or RED
        end
        if z > 0.85 then return nil end
        if y < -0.32 then return side < 0.72 and y > -0.45 and RED or YELLOW end
        return side > 0.72 and y < -0.05 and (y > -0.14 or z > 0.65) and YELLOW or nil -- arm rests
    end },
    { "Pumpkin", 1, 0.95, 1, function(x, y, z)
        local r, a = math.sqrt(x * x + z * z), math.atan2(x, z)
        if y > 0.62 then return (x - (y - 0.62) * 0.35) ^ 2 + z * z < 0.022 and GREEN or nil end -- stem
        local cy = (y + 0.17) / 0.83
        local wide = 0.88 + 0.12 * math.abs(math.cos(a * 5)) -- ribs
        local dent = y > 0.4 and r < 0.3 and (0.3 - r) * 0.5 or 0
        if (r / wide) ^ 2 + (cy + dent) ^ 2 > 1 then return nil end
        if z > 0.2 then
            local side = math.abs(x)
            if y > 0.02 and y < 0.32 and math.abs(side - 0.34) < (0.34 - y) * 0.6 then return YELLOW end -- eyes
            if y > -0.14 and y < 0.02 and side < (0.04 - y) * 0.5 then return YELLOW end -- nose
            local smile = -0.5 + x * x * 0.7
            if side < 0.56 and y > smile and y < smile + 0.2 and not (math.abs(side - 0.22) < 0.07 and y > smile + 0.09) then return YELLOW end
        end
        return ORANGE
    end },
    { "Duck", 0.7, 0.95, 1, function(x, y, z)
        local function ball(cy, cz, rx, ry, rz) return (x / rx) ^ 2 + ((y - cy) / ry) ^ 2 + ((z - cz) / rz) ^ 2 <= 1 end
        local side = math.abs(x)
        if ball(0.4, 0.84, 0.3, 0.09, 0.2) then return ORANGE end -- beak
        if ball(0.5, 0.35, 0.62, 0.46, 0.43) then
            return z > 0.45 and (side - 0.36) ^ 2 * 50 + (y - 0.62) ^ 2 * 90 < 1 and BLACK or YELLOW
        end
        if side > 0.72 and ball(-0.4, -0.1, 1, 0.28, 0.45) then return WHITE end -- wings
        if ball(-0.5, -0.05, 0.92, 0.5, 0.82) then return YELLOW end
        return z < -0.6 and z > -0.98 and side < 0.34 and y > -0.5 and y < -0.72 - z * 0.75 and YELLOW or nil -- tail
    end },
    { "Skull", 0.8, 1, 0.85, function(x, y, z)
        local side = math.abs(x)
        local head = (x / 0.98) ^ 2 + ((y - 0.25) / 0.75) ^ 2 + (z / 0.98) ^ 2 <= 1
        local jaw = y < -0.2 and side < 0.56 and z > 0 and z < 0.8 - side * 0.3
        if not head and not jaw then return nil end
        if z > 0.1 then
            if ((side - 0.38) / 0.25) ^ 2 + ((y - 0.18) / 0.2) ^ 2 <= 1 then return BLACK end
            if y > -0.22 and y < 0.02 and side < (0.06 - y) * 0.6 then return BLACK end
            if y < -0.5 and y > -0.88 and side < 0.5 and (math.abs(y + 0.69) < 0.035 or (side * 10 + 0.4) % 2.2 < 0.6) then return BLACK end -- teeth
        end
        return WHITE
    end },
    { "Tank", 0.6, 0.5, 1, function(x, y, z)
        local side = math.abs(x)
        if side > 0.62 and y < -0.1 then -- tracks
            local long = 0.78 - math.max(0, math.abs(y + 0.55) - 0.2) * 0.6
            if math.abs(z + 0.15) > long then return nil end
            return side > 0.9 and math.abs(y + 0.55) < 0.22 and (z * 10 + 10) % 3 < 1.8 and STEEL or BLACK
        end
        if y > -0.8 and y < 0.15 then return side <= 0.95 and z > -0.9 and z < 0.55 - math.max(0, y + 0.3) * 0.4 and GREEN or nil end
        if y >= 0.15 and z > 0.1 and side < 0.12 and math.abs(y - 0.45) < 0.13 then return z > 0.88 and BLACK or STEEL end -- barrel
        if y >= 0.15 and y < 0.75 then return (x / 0.62) ^ 2 + ((z + 0.25) / 0.48) ^ 2 <= 1 - (y - 0.15) * 0.35 and GREEN or nil end
        return y >= 0.75 and (x - 0.15) ^ 2 * 12 + (z + 0.3) ^ 2 * 40 < 1 and BLACK or nil -- hatch
    end },
    { "Ice cream", 0.5, 1, 0.5, function(x, y, z)
        local r2 = x * x + z * z
        if y < 0 then -- cone
            local r = (y + 1) * 0.72 + 0.06
            if r2 > r * r then return nil end
            return (math.floor((math.atan2(z, x) / math.pi * 5 + y * 5)) + math.floor((math.atan2(z, x) / math.pi * 5 - y * 5))) % 2 == 0 and WOOD or CREAM
        end
        if r2 + ((y - 0.93) / 0.09) ^ 2 * 0.03 < 0.03 then return RED end -- cherry
        if r2 / 0.55 + ((y - 0.6) / 0.27) ^ 2 <= 1 then return WHITE end
        return r2 / 0.9 + ((y - 0.18) / 0.36) ^ 2 <= 1 and PINK or nil
    end },
    -- a new one every time. "make" gets the size and returns inside()
    { "Maze", 1, 0.25, 1, make = function(W, _, D)
        local cols, rows = math.max(2, (W - 1) // 5), math.max(2, (D - 1) // 5) -- paths are 4 studs wide, so you fit through
        local open, seen, path = {}, { [0] = true }, { 0 }
        while #path > 0 do
            local at = path[#path]
            local x, z, ways = at % cols, at // cols, {}
            for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
                local a, b = x + d[1], z + d[2]
                if a >= 0 and b >= 0 and a < cols and b < rows and not seen[b * cols + a] then table.insert(ways, d) end
            end
            if #ways == 0 then
                table.remove(path)
            else
                local d = ways[math.random(#ways)]
                local to = (z + d[2]) * cols + x + d[1]
                open[math.min(at, to) .. (d[1] ~= 0 and "x" or "z")] = true
                seen[to] = true
                table.insert(path, to)
            end
        end
        return function(_, _, _, i, _, k)
            if i > cols * 5 or k > rows * 5 then return nil end
            local x, z, a, b = i // 5, k // 5, i % 5, k % 5
            if a > 0 and b > 0 then return nil end -- path
            if a == 0 and b == 0 then return true end -- corner
            if a == 0 then return x == 0 or x == cols or not open[(z * cols + x - 1) .. "x"] end
            if z == 0 then return x ~= 0 end -- the way in, front left
            if z == rows then return x ~= cols - 1 end -- the way out, back right
            return not open[((z - 1) * cols + x) .. "z"]
        end
    end },
}

-- the part of a ready-made build that gets the color you choose. White = its own colors
local MAIN = { House = RED, Castle = RED, Mushroom = RED, Rocket = RED, Gift = RED, Car = RED, Boat = RED, Lighthouse = RED, Smiley = YELLOW, Cake = PINK, Cat = ORANGE, Robot = RED, Plane = RED, Flower = PINK, Crown = YELLOW, Throne = RED, Pumpkin = ORANGE, Duck = YELLOW, Skull = WHITE, Tank = GREEN, ["Ice cream"] = PINK }

-- all = every filled cell. Only the outside is built: the inside can't be seen and would only cost time
local function shell(all, W, H, D, colorOf)
    local vox = { W = W, H = H, D = D, n = 0, snap = 1, free = {} }
    for i, v in all do
        local x, y, z = (i - 1) % W, (i - 1) // (W * D), (i - 1) // W % D
        local hidden = x > 0 and y > 0 and z > 0 and x < W - 1 and y < H - 1 and z < D - 1
            and all[i - 1] and all[i + 1] and all[i - W] and all[i + W] and all[i - W * D] and all[i + W * D]
        if hidden then
            vox.free[i] = true
        else
            vox[i] = colorOf(v, y)
            vox.n += 1
        end
    end
    return vox
end

-- a picture where bright parts stick out further
function relief(g)
    local n = g.n
    local high = math.max(4, n // 8)
    local W, H, D = n, g.up and n or high, g.up and high or n
    local all = {}
    for i, c in g do
        if type(i) == "number" then
            local x, row = n - 1 - (i - 1) % n, n - 1 - (i - 1) // n -- 3D grids run from right to left and from bottom to top
            for h = 0, math.round((c.R * 0.3 + c.G * 0.59 + c.B * 0.11) * (high - 1)) do
                all[(g.up and row * D + (D - 1 - h) or h * D + row) * W + x + 1] = c
            end
        end
    end
    local out = shell(all, W, H, D, function(c) return c end)
    out.relief = true
    return out
end

function shapeGrid(shape, n, color)
    local function dim(k) return math.max(1, math.round(n * k)) end
    local W, H, D = dim(shape[2]), dim(shape[3]), dim(shape[4])
    local inside, all = shape.make and shape.make(W, H, D) or shape[5], {}
    for y = 0, H - 1 do
        for z = 0, D - 1 do
            for x = 0, W - 1 do
                -- voxBlocks turns grids around, so columns run backwards here
                local v = inside(1 - (x * 2 + 1) / W, (y * 2 + 1) / H - 1, 1 - (z * 2 + 1) / D, W - 1 - x, y, z, W, H, D)
                if v then all[(y * D + z) * W + x + 1] = v end
            end
        end
        if y % 8 == 7 then task.wait() end
    end
    local main = MAIN[shape[1]]
    if main and typeof(color) == "Color3" and math.min(color.R, color.G, color.B) > 0.95 then main = nil end
    return shell(all, W, H, D, function(v, y)
        if v == DARKRED and main and shape[1] == "Gift" then -- the lid is a bit darker
            v = type(color) == "function" and true or color:Lerp(Color3.new(), 0.2)
        elseif v == main then
            v = true
        end
        if typeof(v) == "Color3" then return v end
        return type(color) == "function" and Color3.fromHSV(y * 12 // H / 13, 0.8, 1) or color -- rainbow: 12 bands
    end)
end
end
--SHAPES-END

---------------------------------------------------------------- saved builds
--SAVED-START
local savedBlocks, myBricks, nearBricks, readBuild, keepPlan, LAST, toCode, fromCode
do
-- g.list = { x, y, z, w, h, d, color, ... }: lowest corner and size of every block, from the build's lowest corner
function savedBlocks(g, b)
    local out, l = {}, g.list
    local turned = math.abs(b.LookVector.X) > 0.5
    local function snap(v) return math.round(v * 2) / 2 end
    for i = 1, #l, 7 do
        local x, y, z, w, h, d, c = l[i], l[i + 1], l[i + 2], l[i + 3], l[i + 4], l[i + 5], l[i + 6]
        local sz = Vector3.new(turned and d or w, h, turned and w or d)
        local p = (b * CFrame.new(x + w / 2 - g.W // 2, y + h / 2, z + d / 2 - g.D // 2)).Position
        local center = Vector3.new(snap(p.X), snap(p.Y), snap(p.Z))
        table.insert(out, { size = sz, center = center, corner = center - sz / 2 + Vector3.new(0.5, 0.5, 0.5), color = Color3.fromRGB(c // 65536, c // 256 % 256, c % 256) })
    end
    return out
end

-- found = { { lowest corner, w, h, d, color }, ... } -> { x, y, z = where it stands, W, H, D, list }
local function pack(found)
    local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
    for _, f in found do
        local low = f[1]
        lo = Vector3.new(math.min(lo.X, low.X), math.min(lo.Y, low.Y), math.min(lo.Z, low.Z))
        hi = Vector3.new(math.max(hi.X, low.X + f[2]), math.max(hi.Y, low.Y + f[3]), math.max(hi.Z, low.Z + f[4]))
    end
    local l = {}
    for _, f in found do
        local at, c = f[1] - lo, f[5]
        for _, v in { at.X, at.Y, at.Z, f[2], f[3], f[4], math.round(c.R * 255) * 65536 + math.round(c.G * 255) * 256 + math.round(c.B * 255) } do table.insert(l, v) end
    end
    return { x = lo.X, y = lo.Y, z = lo.Z, W = hi.X - lo.X, H = hi.Y - lo.Y, D = hi.Z - lo.Z, list = l }
end

function myBricks()
    local bricks, out = workspace:FindFirstChild("Bricks"), {}
    for _, o in bricks and bricks:GetDescendants() or {} do
        if o:IsA("BasePart") and o.Parent and o.Parent.Name == LP.Name then table.insert(out, o) end
    end
    return out
end

-- the build closest to you, no matter whose: starts at the nearest block and goes on to everything that touches it
function nearBricks()
    local cf, bricks = myCFrame(), workspace:FindFirstChild("Bricks")
    if not cf or not bricks then return {} end
    local cells, first, best = {}, nil, 30 -- cells: space cut in cubes of 8 studs -> the blocks in it
    local function cellsOf(o, f)
        local lo, hi = o.Position - o.Size / 2 - Vector3.new(0.6, 0.6, 0.6), o.Position + o.Size / 2 + Vector3.new(0.6, 0.6, 0.6)
        for x = lo.X // 8, hi.X // 8 do for y = lo.Y // 8, hi.Y // 8 do for z = lo.Z // 8, hi.Z // 8 do f(x .. "," .. y .. "," .. z) end end end
    end
    for i, o in bricks:GetDescendants() do
        if o:IsA("BasePart") and math.max(o.Size.X, o.Size.Y, o.Size.Z) <= 256 then
            local d, half = cf.Position - o.Position, o.Size / 2
            local off = Vector3.new(math.max(0, math.abs(d.X) - half.X), math.max(0, math.abs(d.Y) - half.Y), math.max(0, math.abs(d.Z) - half.Z)).Magnitude
            if off < best then first, best = o, off end
            cellsOf(o, function(k)
                cells[k] = cells[k] or {}
                table.insert(cells[k], o)
            end)
            if i % 2000 == 0 then task.wait() end
        end
    end
    local out, seen, at = { first }, first and { [first] = true } or {}, 0
    while at < #out and #out < 20000 do
        at += 1
        local o = out[at]
        cellsOf(o, function(k)
            local rest = cells[k]
            if not rest then return end
            for i = #rest, 1, -1 do
                local n = rest[i]
                local d, reach = n.Position - o.Position, (n.Size + o.Size) / 2
                if not seen[n] and math.abs(d.X) < reach.X + 0.6 and math.abs(d.Y) < reach.Y + 0.6 and math.abs(d.Z) < reach.Z + 0.6 then
                    seen[n] = true
                    table.insert(out, n)
                end
                if seen[n] then -- done with it in this cube
                    rest[i] = rest[#rest]
                    rest[#rest] = nil
                end
            end
        end)
        if at % 500 == 0 then task.wait() end
    end
    return out
end

-- these blocks (normally everything you built on this server), packed. Second result: how many blocks don't fit the grid
function readBuild(from)
    local found, skipped = {}, 0
    for _, o in from or myBricks() do
        local s, r = o.Size, o.Orientation
        local w, h, d = math.round(s.X), math.round(s.Y), math.round(s.Z)
        local straight = not r or math.abs(r.X) + math.abs(r.Y) + math.abs(r.Z) < 0.1
        if straight and w > 0 and h > 0 and d > 0 and (s - Vector3.new(w, h, d)).Magnitude < 0.05 then
            local low = o.Position - s / 2
            table.insert(found, { Vector3.new(math.round(low.X), math.round(low.Y), math.round(low.Z)), w, h, d, o.Color })
        else
            skipped += 1
        end
    end
    if #found == 0 then return nil, skipped end
    return pack(found), skipped
end

-- a build as text, to send to friends: "BP1:" and base64 of name, W, H, D, colors and blocks
do
    local ABC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
    local VALUE = {}
    for i = 1, 64 do VALUE[ABC:byte(i)] = i - 1 end

    function toCode(g)
        local out, bits, n = {}, 0, 0
        local function byte(v)
            bits, n = bits * 256 + v, n + 8
            while n >= 6 do
                local d = 2 ^ (n - 6)
                local i = bits // d
                out[#out + 1] = ABC:sub(i + 1, i + 1)
                bits, n = bits - i * d, n - 6
            end
        end
        local function num(v) -- small numbers take one byte
            while v >= 128 do byte(v % 128 + 128) v //= 128 end
            byte(v)
        end
        local name = tostring(g.name or "Build"):sub(1, 40)
        num(#name)
        for i = 1, #name do byte(name:byte(i)) end
        num(g.W) num(g.H) num(g.D)
        local colors, index = {}, {}
        for i = 7, #g.list, 7 do
            local c = g.list[i]
            if not index[c] then
                table.insert(colors, c)
                index[c] = #colors - 1
            end
        end
        num(#colors)
        for _, c in colors do byte(c // 65536) byte(c // 256 % 256) byte(c % 256) end
        num(#g.list // 7)
        for i = 1, #g.list, 7 do
            for k = 0, 5 do num(g.list[i + k]) end
            num(index[g.list[i + 6]])
        end
        if n > 0 then byte(0) end
        return "BP1:" .. table.concat(out)
    end

    -- the text can come from anybody, so everything is checked
    function fromCode(text)
        local data = text:match("BP1:([%w%-_]+)")
        if not data then error("That isn't a build code", 0) end
        local bits, n, at = 0, 0, 0
        local function byte()
            while n < 8 do
                at += 1
                local v = VALUE[data:byte(at)]
                if not v then error("The build code is cut off, copy all of it", 0) end
                bits, n = bits * 64 + v, n + 6
            end
            local d = 2 ^ (n - 8)
            local v = bits // d
            bits, n = bits - v * d, n - 8
            return v
        end
        local function num(low, high)
            local v, m = 0, 1
            for _ = 1, 4 do
                local b = byte()
                v += b % 128 * m
                m *= 128
                if b < 128 then break end
            end
            if v < low or v > high then error("The build code is damaged", 0) end
            return v
        end
        local name = {}
        for i = 1, num(0, 40) do name[i] = string.char(byte()) end
        local g = { name = table.concat(name), x = 0, y = 0, z = 0, W = num(1, 4000), H = num(1, 4000), D = num(1, 4000), list = {} }
        if not utf8.len(g.name) or g.name == "" then g.name = "Build" end
        local colors = {}
        for i = 0, num(1, 1e5) - 1 do colors[i] = byte() * 65536 + byte() * 256 + byte() end
        local l = g.list
        for i = 1, num(1, 1e5) do
            local x, y, z, w, h, d = num(0, g.W - 1), num(0, g.H - 1), num(0, g.D - 1), num(1, 256), num(1, 256), num(1, 256)
            local c = colors[num(0, 1e5)]
            if not c or x + w > g.W or y + h > g.H or z + d > g.D then error("The build code is damaged", 0) end
            for _, v in { x, y, z, w, h, d, c } do l[#l + 1] = v end
            if i % 2000 == 0 then task.wait() end
        end
        return g
    end
end

-- the plan of the build that was started last, so it can be continued after a kick or crash
LAST = "BluePrintLast.json"
function keepPlan(blocks)
    pcall(function()
        local found = {}
        for i, k in blocks do found[i] = { k.corner - Vector3.new(0.5, 0.5, 0.5), k.size.X, k.size.Y, k.size.Z, k.color } end
        local g = pack(found)
        g.name = "Last build"
        writefile(LAST, S.HttpService:JSONEncode(g))
    end)
end
end
--SAVED-END

---------------------------------------------------------------- grid -> blocks
-- fills text or a shape with the last picture, as if it was projected on the front
local picture -- the last picture grid, after Detail, BG and Style
local function wrap(g)
    if not picture then error("Import a picture on the ID tab first, then come back", 0) end
    local n, l, r, t, b = picture.n, math.huge, -1, math.huge, -1
    for i in picture do
        if type(i) == "number" then
            local x, y = (i - 1) % n, (i - 1) // n
            l, r, t, b = math.min(l, x), math.max(r, x), math.min(t, y), math.max(b, y)
        end
    end
    local flat = g.H == 1
    local rows = flat and g.D or g.H
    -- the whole width and height is covered without stretching the picture
    local pw, ph = r - l + 1, b - t + 1
    local k = math.min(pw / g.W, ph / rows)
    local x0, y0 = l + (pw - g.W * k) / 2, t + (ph - rows * k) / 2
    local out = table.clone(g)
    out.snap = 1 -- the colors were already rounded by Detail
    for i in g do
        if type(i) == "number" then
            local x, y = (i - 1) % g.W, flat and (i - 1) // g.W or (i - 1) // (g.W * g.D)
            -- grids run from right to left and from bottom to top
            local px = math.clamp(math.floor(x0 + (g.W - x - 0.5) * k), 0, n - 1)
            local py = math.clamp(math.floor(y0 + (rows - y - 0.5) * k), 0, n - 1)
            out[i] = picture[py * n + px + 1] or Color3.new(1, 1, 1)
        end
    end
    return out
end

local thick = 1 -- studs, for pictures and text. 0 = relief

-- a board behind (between) the letters, one stud bigger on every side
local BOARDS = { { "None" }, { "Black", Color3.fromRGB(25, 25, 25) }, { "White", Color3.fromRGB(245, 245, 245) }, { "Blue", Color3.fromRGB(30, 70, 170) }, { "Red", Color3.fromRGB(170, 35, 35) }, { "Wood", Color3.fromRGB(125, 85, 50) } }
local board = 1
local addOutline
local function addBoard(g, color)
    local up = g.D == 1
    local rows = (up and g.H or g.D) + 2
    local out = table.clone(g)
    for k in g do
        if type(k) == "number" then out[k] = nil end
    end
    out.W, out.H, out.D, out.n = g.W + 2, up and rows or 1, up and 1 or rows, (g.W + 2) * rows
    for r = 0, rows - 1 do
        for x = 0, out.W - 1 do
            local inside = x > 0 and x <= g.W and r > 0 and r < rows - 1
            out[r * out.W + x + 1] = inside and g[(r - 1) * g.W + x] or color
        end
    end
    return out
end

-- a black line around the letters (white if the letters are dark)
function addOutline(g, wide)
    local up = g.D == 1
    local rows, light, count = up and g.H or g.D, 0, 0
    for k, c in g do
        if type(k) == "number" then
            light += c.R * 0.3 + c.G * 0.59 + c.B * 0.11
            count += 1
        end
    end
    local color = light / count > 0.3 and Color3.fromRGB(20, 20, 20) or Color3.fromRGB(245, 245, 245)
    local W, H = g.W + wide * 2, rows + wide * 2
    local out = table.clone(g)
    for k in g do
        if type(k) == "number" then out[k] = nil end
    end
    out.W, out.H, out.D, out.n = W, up and H or 1, up and 1 or H, 0
    for k, c in g do
        if type(k) == "number" then
            local x, r = (k - 1) % g.W + wide, (k - 1) // g.W + wide
            for a = x - wide, x + wide do
                for b = r - wide, r + wide do
                    local i = b * W + a + 1
                    if not out[i] then out[i], out.n = color, out.n + 1 end
                end
            end
        end
    end
    for k, c in g do
        if type(k) == "number" then out[((k - 1) // g.W + wide) * W + (k - 1) % g.W + wide + 1] = c end
    end
    return out
end

local mirrored, copies = false, 1
local function makeBlocks(g, n, b)
    local blocks = g.list and savedBlocks(g, b) or g.W and voxBlocks(g, b) or toBlocks(g, n, b)
    if thick > 1 and (g.image or g.text) then
        -- lying ones get thicker upwards, standing ones away from you
        local flat = g.image and not g.up or g.text and g.H == 1
        local l = b.LookVector
        local way = flat and Vector3.new(0, 1, 0) or Vector3.new(math.round(l.X), 0, math.round(l.Z))
        for _, k in blocks do
            k.size += Vector3.new(math.abs(way.X), way.Y, math.abs(way.Z)) * (thick - 1)
            k.center += way * ((thick - 1) / 2)
            k.corner = k.center - k.size / 2 + Vector3.new(0.5, 0.5, 0.5)
        end
    end
    local half = Vector3.new(0.5, 0.5, 0.5)
    local right = Vector3.new(math.round(b.RightVector.X), 0, math.round(b.RightVector.Z))
    if mirrored then
        for _, k in blocks do
            k.center -= right * (2 * (k.center - b.Position):Dot(right))
            k.corner = k.center - k.size / 2 + half
        end
    end
    if copies > 1 then -- side by side, to the right
        local lo, hi = math.huge, -math.huge
        for _, k in blocks do
            local at, w = k.center:Dot(right), math.abs(k.size:Dot(right)) / 2
            lo, hi = math.min(lo, at - w), math.max(hi, at + w)
        end
        for c = 1, copies - 1 do
            local by = right * math.round((hi - lo) * c)
            for i = 1, #blocks // c do
                local k = blocks[i]
                table.insert(blocks, { size = k.size, center = k.center + by, corner = k.corner + by, color = k.color })
            end
        end
    end
    return blocks
end

local STYLES = {
    { "Normal" },
    { "Vivid", function(c) local h, s, v = c:ToHSV() return Color3.fromHSV(h, math.min(1, s * 1.5), math.min(1, v * 1.1)) end },
    { "Bright", function(c) return c:Lerp(Color3.new(1, 1, 1), 0.3) end },
    { "Dark", function(c) return c:Lerp(Color3.new(), 0.35) end },
    { "Gray", function(c) local l = c.R * 0.3 + c.G * 0.59 + c.B * 0.11 return Color3.new(l, l, l) end },
    { "Sepia", function(c)
        local l = c.R * 0.3 + c.G * 0.59 + c.B * 0.11
        return Color3.new(math.min(1, l * 1.1 + 0.08), math.min(1, l * 0.9 + 0.04), l * 0.7)
    end },
    { "Invert", function(c) return Color3.new(1 - c.R, 1 - c.G, 1 - c.B) end },
}
local style = 1

local DETAIL = { { "Full" }, { "High", 48, 60 }, { "Medium", 32, 150 }, { "Low", 20, 300 } } -- colors, smoothing
local detail, dropBG = 2, false

-- applies Detail and BG to a freshly read grid. Second result: a warning
local function applyLooks(raw)
    local g, note = raw, nil
    if dropBG and raw.image then
        g = cutBackground(raw)
        if not g then g, note = raw, "No plain background found, so it was kept." end
    end
    local paint = STYLES[style][2]
    if paint then
        local out = {}
        for k, v in g do out[k] = type(k) == "number" and paint(v) or v end
        g = out
    end
    local d = DETAIL[detail]
    if d[2] then
        local W, H, D = g.W or g.n, g.H or 1, g.D or g.n
        local out = simplify(g, W, H, D, d[2], d[3])
        for k, v in g do
            if type(k) == "string" then out[k] = v end
        end
        out.snap = 1 -- the colors are final, don't round them again
        g = out
    end
    return g, note
end

---------------------------------------------------------------- preview
local function clear()
    if model then model:Destroy() model = nil end
    local o = workspace:FindFirstChild("BluePrintLocal")
    if o then o:Destroy() end
end

local function groundCFrame(n, depth) -- depth: only for 3D grids
    local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances = { LP.Character, model }
    local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -50, 0), p)
    local y = hit and hit.Position.Y or hrp.Position.Y - 3
    local l = hrp.CFrame.LookVector
    local flat = math.abs(l.X) > math.abs(l.Z) and Vector3.new(l.X > 0 and 1 or -1, 0, 0) or Vector3.new(0, 0, l.Z >= 0 and 1 or -1)
    local raw = hrp.Position + flat * (depth and depth / 2 + 5 or upright and math.max(10, n / 2) or n / 2 + 3)
    -- Y is rounded too: the build grid is whole studs
    local c = Vector3.new(math.round(raw.X), math.round(y), math.round(raw.Z))
    return CFrame.lookAt(c, c + flat)
end

local function part(parent, sz, cf, col, tr)
    return new("Part", {
        Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false,
        TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
        Size = sz, CFrame = cf, Color = col or PLATE, Transparency = tr or 0,
    }, parent)
end

-- shows the merged blocks, so the preview is what gets built (and 128x128 lags far less)
local function preview(blocks, b)
    local m = new("Model", { Name = "BluePrintLocal" })
    for i, k in blocks do
        part(m, k.size, CFrame.new(k.center), k.color, 0.2)
        if i % 500 == 0 then task.wait() end
    end
    m.WorldPivot = b
    m.Parent = workspace
    model = m
end

---------------------------------------------------------------- build engine
local guard = false
--ENGINE-START
local alive, report, learned, rememberServer, estimate, runBuild, runRemove
local patrol = {} -- what Guard needs: patrol.present, patrol.look, patrol.start
do
local TOOLS = { "Build", "Shape", "Paint" }
local ours = setmetatable({}, { __mode = "k" }) -- bricks this script resized, only these may be deleted
local painted = setmetatable({}, { __mode = "k" }) -- when this script painted a brick, so repairs can skip them
local toolCache = {}

function alive()
    local ch = LP.Character
    local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hrp and hum and hum.Health > 0 then return hrp, ch end
    return nil
end

-- finds the tool's remote and keeps the tool equipped (also works after a respawn)
local function getTool(name)
    local _, ch = alive()
    if not ch then return nil end
    local known = toolCache[name]
    if known and known.tool.Parent == ch and known.ev.Parent then return known.ev end
    for _, place in { ch, LP:FindFirstChild("Backpack") } do
        for _, t in place:GetChildren() do
            if t:IsA("Tool") and t.Name == name then
                local holder = t:FindFirstChild("Script", true)
                local ev = holder and holder:FindFirstChild("Event")
                if ev then
                    if t.Parent ~= ch then t.Parent = ch end
                    toolCache[name] = { tool = t, ev = ev }
                    return ev
                end
            end
        end
    end
    return nil
end

local function lag()
    local ok, p = pcall(function() return LP:GetNetworkPing() end)
    return ok and type(p) == "number" and math.clamp(p, 0, 1) or 0.1
end

local function waitFor(cond, timeout)
    local deadline = os.clock() + timeout
    repeat
        if cond() then return true end
        if stop then return false end
        task.wait(C.burst and 0 or 0.03)
    until os.clock() > deadline
    return cond() and true or false
end

local function missingTools()
    local miss = {}
    for _, n in TOOLS do
        if not getTool(n) then table.insert(miss, n) end
    end
    return #miss > 0 and table.concat(miss, ", ") or nil
end

report = "" -- how the last build went, for finding out why it was slow
-- what this server turned out to need, kept for the next build: seconds between two uses of a tool (0 = no limit),
-- gap = between two resizes of the same block, tests = how often each tool was tested
-- single = resizes only work one by one, rate = actions per second of all tools together (nil = no limit found),
-- side = longest block that can be made (nil = not tried yet), wide = from how far away something was built (0 = don't count on it), clean = nothing got lost in the last build
-- near = things close by that got lost since the script started, base = the limits as they were measured, floor = going faster than this was tried and didn't work
learned = { reach = nil, rate = nil, near = { build = 0, shape = 0, block = 0 }, build = 0, shape = 0, brush = 0, gap = 0, single = false, base = { build = 0, shape = 0, brush = 0 }, floor = { build = 0, shape = 0, brush = 0 },
    tests = { build = 0, shape = 0, brush = 0 } }

-- kept in a file per game for a day, so the first build of a new session doesn't have to find it all out again
local LEARNED = "BluePrintServers.json" -- not the first name: old files can hold limits that were measured wrong
local function learnedFile()
    local ok, t = pcall(function() return S.HttpService:JSONDecode(readfile(LEARNED)) end)
    return ok and type(t) == "table" and t or {}
end
function rememberServer()
    pcall(function()
        local all = learnedFile()
        for k, v in all do
            if type(v) ~= "table" or type(v.time) ~= "number" or os.time() - v.time > 86400 then all[k] = nil end
        end
        local mine = table.clone(learned)
        mine.time = all[tostring(game.PlaceId)] and all[tostring(game.PlaceId)].time or os.time() -- the day starts at the first measurement
        all[tostring(game.PlaceId)] = mine
        writefile(LEARNED, S.HttpService:JSONEncode(all))
    end)
end
pcall(function()
    local v = learnedFile()[tostring(game.PlaceId)]
    if type(v) ~= "table" or os.time() - v.time > 86400 then return end
    local function num(n, low, high) return type(n) == "number" and n >= low and n <= high and n or nil end
    learned.reach, learned.single, learned.rate = num(v.reach, 6, 40), v.single == true, num(v.rate, 5, 1000)
    learned.gap = num(v.gap, 0, 1) or 0
    learned.side = num(v.side, 2, 16)
    for _, name in { "build", "shape", "brush" } do
        learned[name] = num(v[name], 0, 1) or 0
        learned.base[name] = type(v.base) == "table" and num(v.base[name], 0, 1) or learned[name]
        learned.floor[name] = type(v.floor) == "table" and num(v.floor[name], 0, 1) or 0
        learned.tests[name] = num(v.tests[name], 0, 2) or 0
    end
end)
function C.longest() return learned.reach and 8 or learned.side or 16 end -- how long blocks can be on this server
local TRY = { 0, 0.02, 0.035, 0.05, 0.07, 0.1, 0.13, 0.18, 0.25, 0.35, 0.5 }

-- every tool gets its own pace (0-1): up while the server keeps up, down when it ignores that tool.
-- all: shared by the tools, so together they never send more than all.rate actions per second.
-- all.limited: the server limits the tools together, so that rate goes up and down instead of the pace of one tool
-- name: its limit in `learned`
local function newPacer(all, name)
    local lastDrop, lastGood, lastUse, slot, trouble, roof = 0, 0, 0, 0, 0, 1 -- roof: the pace that was too fast last time
    local p = { pace = C.burst and (learned.clean and 0.9 or 0.5) or 1 }
    function p.good()
        local now = os.clock()
        -- quickly back to what worked before, then carefully further
        p.pace = math.min(1, p.pace + math.min(now - lastGood, 0.5) * ((lastDrop == 0 or p.pace < roof * 0.8) and 0.15 or 0.03))
        if all.limited then
            all.rate = math.min(C.rate, all.rate + math.min(now - all.good, 0.5) * 1.5)
            all.good = now
        end
        lastGood, trouble = now, trouble * 0.9
    end
    function p.bad(part) -- part: how much of it was lost (0-1)
        trouble = trouble * 0.9 + 0.1 * (part or 1)
        -- one lost action now and then is normal, several close together means we are too fast
        if not C.burst or trouble < 0.3 or os.clock() - lastDrop < 1 then return end
        if all.limited then
            if os.clock() - all.drop > 1 then all.drop, all.rate = os.clock(), math.max(5, all.rate * 0.85) end
            return
        end
        lastDrop, roof, p.pace = os.clock(), p.pace, math.max(0.02, p.pace * 0.6)
    end
    -- waits for this action's turn
    function p.turn()
        local now = os.clock()
        local every = 1 / (C.rate * p.pace)
        local least = name and C.burst and learned[name] or 0
        if least > 0 then slot = math.max(slot + math.max(every, least), now) else slot = math.max(slot, now - 0.05) + every end
        all.slot = math.max(all.slot, now - 0.05) + 1 / all.rate
        local at = math.max(slot, all.slot)
        if at > now then task.wait(at - now) end
        -- waits end on a frame, so two uses can still come out too close together
        while least > 0 and os.clock() - lastUse < least - 0.004 and not stop do task.wait() end
        lastUse = os.clock()
        return not stop
    end
    return p
end

-- one zone at a time, bottom first, snaking back and forth: every block being worked on is in reach
-- reach: how far away the server lets you build, when that's known to be limited. Then zones are lower and you hover closer
local function zonesOf(todo, zone, reach)
    local zones, list, from, top = {}, {}, Vector3.new(math.huge, math.huge, math.huge), -math.huge
    for _, k in todo do -- counted from the corner of the build, so it takes as few zones as possible
        local p = k.corner
        from = Vector3.new(math.min(from.X, p.X), math.min(from.Y, p.Y), math.min(from.Z, p.Z))
        top = math.max(top, p.Y)
    end
    local tall, above = C.minZone, C.hover
    if reach then
        tall, above = math.min(math.clamp(math.floor(reach * 0.4), 2, 8), top - from.Y + 1), 4
        local side = math.sqrt(math.max(0, reach * reach - (tall - 1 + above) ^ 2) / 2) * 2 -- the most that fits below you
        zone = math.clamp(math.floor((side - 2.5) / 2) * 2, 4, zone) -- 2.5: the middle of a long block sticks out
    end
    for _, k in todo do
        local p = k.corner
        local zx, zy, zz = (p.X - from.X) // zone, (p.Y - from.Y) // tall, (p.Z - from.Z) // zone
        local id = zx .. "," .. zy .. "," .. zz
        local z = zones[id]
        if not z then
            z = { x = zx, y = zy, z = zz, lo = p, hi = p, far = p }
            zones[id] = z
            table.insert(list, z)
        end
        table.insert(z, k)
        z.lo = Vector3.new(math.min(z.lo.X, p.X), math.min(z.lo.Y, p.Y), math.min(z.lo.Z, p.Z))
        z.hi = Vector3.new(math.max(z.hi.X, p.X), math.max(z.hi.Y, p.Y), math.max(z.hi.Z, p.Z))
        local mid = p + (k.size or Vector3.zero) / 2 -- big blocks reach further than their corner
        z.far = Vector3.new(math.max(z.far.X, mid.X), 0, math.max(z.far.Z, mid.Z))
    end
    table.sort(list, function(m, n)
        if m.y ~= n.y then return m.y < n.y end
        if m.x ~= n.x then return m.x < n.x end
        if m.x % 2 == 1 then return m.z > n.z end
        return m.z < n.z
    end)
    for _, z in list do
        z.reach = reach
        z.hover = Vector3.new((z.lo.X + z.far.X) / 2, z.hi.Y + above, (z.lo.Z + z.far.Z) / 2)
    end
    return list
end

-- runs fn(fly, conns) while you float at the last fly(position), and always lets you go afterwards
local function flying(fn)
    local hover, conns, collide = nil, {}, {}
    local function fly(p) hover = p end
    local ok, a, b, c = pcall(function()
        table.insert(conns, S.RunService.Stepped:Connect(function()
            local ch = LP.Character
            if not ch then return end
            if not hover then -- let go for a while: you need a floor again
                for p, v in collide do p.CanCollide = v end
                table.clear(collide)
                return
            end
            for _, p in ch:GetChildren() do
                if p:IsA("BasePart") then
                    if collide[p] == nil then collide[p] = p.CanCollide end
                    p.CanCollide = false
                end
            end
        end))
        table.insert(conns, S.RunService.Heartbeat:Connect(function()
            local hrp = alive()
            if hrp and hover then
                hrp.CFrame = CFrame.new(hover)
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end
        end))
        return fn(fly, conns)
    end)
    hover = nil
    for _, conn in conns do conn:Disconnect() end
    for p, v in collide do pcall(function() p.CanCollide = v end) end
    if not ok then error(a, 0) end
    return a, b, c
end

-- rough build time in seconds
function estimate(blocks)
    local grows = 0
    for _, k in blocks do grows += k.size.X + k.size.Y + k.size.Z - 3 end
    local actions = grows + #blocks * 2 -- place + paint + one per extra stud
    if not C.burst then return (actions * (lag() + 0.03) + #blocks * C.delay) / C.workers * 1.1 + 2 end
    -- the slowest of: all actions together, each tool on its own (when this server is known to limit it), and waiting for answers
    local slowest = math.max(actions / (math.min(learned.rate or C.rate, C.rate) * 0.85), #blocks * (0.1 + lag() * 2) / (C.workers * math.clamp((0.05 + lag()) / 0.05, 1, 3)),
        #blocks * learned.build * 1.15, grows * learned.shape * 1.15, #blocks * learned.brush * 1.15)
    return slowest + #zonesOf(blocks, C.zone, learned.reach) * (learned.reach and 0.3 or (learned.wide or 0) > 0 and 0.03 or 0.15) + 0.8
end

-- onStatus(text, part done 0-1). mine: set that gets every brick this script placed
-- returns: built, failed, reason
function runBuild(blocks, onStatus, mine)
    local bricks = workspace:FindFirstChild("Bricks")
    assert(bricks, "No Bricks folder, this game isn't supported")
    waitFor(function() return not missingTools() end, 10)
    if stop then return 0, #blocks end
    if not alive() then error("Your character isn't loaded", 0) end
    local miss = missingTools()
    if miss then error("Missing tools: " .. miss, 0) end

    -- Bricks are looked up by their lowest corner. Growing a brick never moves that corner,
    -- so new, half grown and finished bricks are all found the same way.
    local index = {}
    local function key(p) return math.floor(p.X) .. "," .. math.floor(p.Y) .. "," .. math.floor(p.Z) end
    local function add(o)
        if o:IsA("BasePart") and o.Parent and o.Parent.Name == LP.Name then
            index[key(o.Position - o.Size / 2 + Vector3.new(0.5, 0.5, 0.5))] = o
        end
    end
    local function brickOf(block)
        local b = index[block.key]
        return b and b.Parent and b or nil
    end

    return flying(function(fly, conns)
        table.insert(conns, bricks.DescendantAdded:Connect(add))
        local found = false
        for _, f in bricks:GetChildren() do -- only your own folder: much less to go through than everybody's bricks
            if f.Name == LP.Name then
                found = true
                for _, o in f:GetDescendants() do add(o) end
            end
        end
        if not found then for _, o in bricks:GetDescendants() do add(o) end end

        local all = { slot = 0, rate = C.burst and math.min(learned.rate or C.rate, C.rate) or C.rate, limited = C.burst and learned.rate ~= nil, good = 0, drop = 0 }
        local build, shape, brush = newPacer(all, "build"), newPacer(all, "shape"), newPacer(all, "brush") -- Build, Shape and Paint tool

        -- a tool was gone just now (you died): the block goes back in line, that says nothing about the server
        local function gone()
            task.wait(0.1)
            return "hold"
        end

        local function tooBig(brick, want)
            local s = brick.Size
            return s.X > want.X + 0.1 or s.Y > want.Y + 0.1 or s.Z > want.Z + 0.1
        end

        local FACES = { { "X", Enum.NormalId.Right }, { "Y", Enum.NormalId.Top }, { "Z", Enum.NormalId.Back } }
        local burstOn = C.burst and not learned.single
        local suspect = { build = 0, shape = 0, brush = 0 } -- actions a tool ignored since its last test
        -- every success takes a little suspicion away, so a few lost messages (bad connection) don't count as "too fast"
        for name, p in { build = build, shape = shape, brush = brush } do
            local good = p.good
            p.good = function(slow) -- slow: it had all the time, so it says nothing about speed
                if not slow then suspect[name] = math.max(0, suspect[name] - 0.2) end
                good()
            end
        end
        local zone, reach = C.burst and C.zone or C.minZone, learned.reach
        local shrink, farBad = false, { build = 0, shape = 0, block = 0 }
        local stats = { sent = 0, answers = 0, wait = 0, partial = 0, failed = 0, lost = 0 }

        -- how long to wait for an answer: measured, so a lost action doesn't cost seconds
        local rtt
        local function answered(since)
            local t = os.clock() - since
            rtt = rtt and rtt * 0.9 + t * 0.1 or t
            stats.answers += 1
            stats.wait += t
        end
        -- slow answers: work on more blocks at once, or most of the time would be waiting. The actions per second stay the same
        local function inFlight()
            return C.burst and rtt and math.clamp((rtt + learned.gap * 4) / 0.05, 1, 3) or 1
        end
        local function patience(times, least)
            local long = 2 + lag() * 4
            return C.burst and rtt and stats.answers > 5 and math.clamp(rtt * times, least, long) or long
        end

        -- how many actions worked and how many got lost, per second
        local tally = {}
        local function note(good, lost)
            local t = tally[os.clock() // 1] or { 0, 0 }
            t[1] += good
            t[2] += lost
            stats.lost += lost
            local trial = all.trial
            if trial then -- does it help to go slower? If not, messages just get lost on the way here
                trial.good, trial.lost = trial.good + good, trial.lost + lost
                if trial.good + trial.lost >= 100 then
                    all.trial = nil
                    if trial.lost / (trial.good + trial.lost) > trial.before * 0.5 then all.limited, all.rate, all.useless, learned.rate = false, C.rate, true, nil end
                end
            end
            tally[os.clock() // 1] = t
        end

        local hold = false -- true: put unfinished blocks back, something has to be measured first
        local doubt -- a block that may be out of reach, and the zone it was built from
        local nearBad = learned.near
        local reached = 0 -- the farthest that something was built from: within that, distance can't be the problem
        local function distance(block, z)
            local br = brickOf(block)
            return ((br and br.Position or block.corner) - z.hover).Magnitude
        end
        -- something far away was ignored: probably out of reach, so use small zones from now on
        -- z: the zone it was built from. Returns true when distance is the likely reason
        -- kind: what was ignored
        local function ignored(block, z, kind)
            if reach and (z.reach or math.huge) > reach then return true end -- the zones just got smaller, it's done again from closer by
            local far = distance(block, z)
            if reach and reach <= 6 or far <= reached - 0.6 then -- 0.6: a block's middle moves half a stud per resize
                nearBad[kind] += 1
                return false
            end
            farBad[kind] += 1
            -- when things close by get lost too, it takes more to blame the distance
            local near = nearBad[kind] + (kind == "block" and nearBad.build or 0)
            if farBad[kind] >= (reached > 0 and 2 or 8) + near * 2 then
                doubt = doubt or { block, z } -- tried on its own first, see checkReach
                farBad[kind] = 0
            end
            return true
        end

        local function sizeLeft(block)
            local br = brickOf(block)
            if not br then return 0 end
            local s, w = br.Size, block.size
            return math.max(0, math.round(w.X - s.X)) + math.max(0, math.round(w.Y - s.Y)) + math.max(0, math.round(w.Z - s.Z))
        end

        -- fast way: every resize is sent without waiting for answers. Returns how many were sent
        local function sendGrow(block)
            local brick, sent = brickOf(block), 0
            if not brick then return 0 end
            local s, gap = brick.Size, learned.gap
            for _, f in FACES do
                for _ = 1, math.round(block.size[f[1]] - s[f[1]]) do
                    if sent > 0 and gap > 0 then task.wait(gap) end
                    if not shape.turn() then return sent end
                    local ev, hrp = getTool("Shape"), alive()
                    if not ev or not hrp then return sent end
                    ours[brick] = true
                    ev:FireServer(brick, f[2], hrp.Position, "increase")
                    stats.sent += 1
                    sent += 1
                end
            end
            return sent
        end

        -- waits until the sent resizes are in, or until nothing has changed for a while. Returns how many are missing
        local function waitGrow(block)
            local left = sizeLeft(block)
            local deadline = os.clock() + patience(8, 0.6)
            while left > 0 and not stop and os.clock() < deadline do
                task.wait()
                local now = sizeLeft(block)
                if now < left then deadline = os.clock() + patience(5, 0.4) end
                left = now
            end
            return left
        end

        -- safe way: one resize at a time
        local function grow(block, z)
            local last = 0
            for _, f in FACES do
                local axis, face = f[1], f[2]
                local misses = 0
                while true do
                    if stop then return false, "stopped" end
                    if hold then return false, "hold" end
                    local brick = brickOf(block)
                    if not brick then return false, "block disappeared" end
                    local before = brick.Size[axis]
                    if before >= block.size[axis] - 0.1 then break end
                    local early = C.burst and last + learned.gap - os.clock() or 0
                    if early > 0 then task.wait(early) end
                    if not shape.turn() then return false, "stopped" end
                    last = os.clock()
                    local ev, hrp = getTool("Shape"), alive()
                    if not ev or not hrp then return false, gone() end
                    ours[brick] = true
                    ev:FireServer(brick, face, hrp.Position, "increase")
                    stats.sent += 1
                    if waitFor(function()
                        local l = brickOf(block)
                        return l and l.Size[axis] > before + 0.5
                    end, patience(10, 0.8)) then
                        misses = 0
                        note(1, 0)
                        shape.good(true)
                    else
                        if stop then return false, "stopped" end
                        if ignored(block, z, "shape") then return false, "out of reach" end
                        note(0, 1)
                        shape.bad()
                        misses += 1
                        suspect.shape += 1
                        if misses >= 2 then return false, "server didn't resize" end
                    end
                end
            end
            return true
        end

        local function colorOk(block)
            local br = brickOf(block)
            if not br then return false end
            if block.material and br.Material ~= block.material then return false end
            local x, y = br.Color, block.color
            return math.abs(x.R - y.R) + math.abs(x.G - y.G) + math.abs(x.B - y.B) < 0.05
        end

        local function sendPaint(block)
            if not brush.turn() then return false, "stopped" end
            local brick, ev, hrp = brickOf(block), getTool("Paint"), alive()
            if not brick then return false, "block disappeared" end
            if not ev or not hrp then return false, gone() end
            ev:FireServer(brick, Enum.NormalId.Left, hrp.Position, "both 🤝", block.color, "plastic", "")
            stats.sent += 1
            painted[brick] = os.clock()
            return true
        end

        local function paint(block)
            for try = 1, 3 do
                if hold then return false, "hold" end
                local brick = brickOf(block)
                if not brick then return false, "block disappeared" end
                -- painted long ago and still the wrong color (it was put back for a while): that paint got lost
                if not painted[brick] or try > 1 or os.clock() - painted[brick] > 1.5 and not colorOk(block) then
                    local sent, why = sendPaint(block)
                    if not sent then return false, why end
                end
                if waitFor(function() return colorOk(block) end, math.min(patience(10, 1), 1.5 + lag() * 4)) then
                    note(1, 0)
                    brush.good()
                    return true
                end
                if not stop then
                    note(0, 1)
                    brush.bad()
                    suspect.brush += 1
                end
                if stop then return false, "stopped" end
            end
            return false, "server didn't paint"
        end

        local function finished(block)
            local br = brickOf(block)
            if not br or (br.Size - block.size).Magnitude > 0.1 or not colorOk(block) then return false end
            local c = block.color -- a color that new blocks don't have means it was painted, maybe before the script restarted
            return painted[br] or math.abs(c.R - PLATE.R) + math.abs(c.G - PLATE.G) + math.abs(c.B - PLATE.B) > 0.1
        end

        -- quick: send everything at once. sent() is called when only the server's answers are missing
        local function place(block, quick, sent, z)
            for try = 1, 2 do
                if brickOf(block) then break end
                if hold then return false, "hold" end
                if not build.turn() then return false, "stopped" end
                local ev = getTool("Build")
                if not ev then return false, gone() end
                block.mine = true
                ev:FireServer(workspace.Terrain, Enum.NormalId.Top, block.corner, "detailed")
                stats.sent += 1
                local since = os.clock()
                if waitFor(function() return brickOf(block) ~= nil end, patience(6, 0.6)) then
                    answered(since)
                    note(1, 0)
                    build.good()
                    reached = math.max(reached, distance(block, z))
                else
                    local far = not stop and ignored(block, z, "build")
                    if not stop and not far then
                        note(0, 1)
                        build.bad()
                        suspect.build += 1
                    end
                    if try == 2 or far or stop or not quick then return false, "server didn't place (too far, block limit or no permission?)" end
                end
            end
            local brick = brickOf(block)
            if not brick then return false, "block disappeared" end

            local sized, why = true, nil
            if not tooBig(brick, block.size) then
                if quick and (burstOn or C.burst and sizeLeft(block) == 0) then
                    for try = 1, 2 do
                        if hold then return false, "hold" end
                        local wanted = sizeLeft(block)
                        if sendGrow(block) < wanted and not stop then return false, gone() end -- you died in the middle of it
                        if not painted[brick] then sendPaint(block) end -- no need to wait for the resizes
                        if try == 1 then sent() end
                        local left = waitGrow(block)
                        note(wanted - left, 0)
                        if left == 0 and wanted > 0 then
                            shape.good()
                            reached = math.max(reached, math.min(distance(block, z), (block.corner - z.hover).Magnitude)) -- its middle moved while it grew, so only the nearest of the two is sure
                        end
                        if left == 0 or stop or not brickOf(block) then break end
                        -- the server skipped some, find out why
                        stats.partial += 1
                        if brickOf(block) ~= brick then burstOn, learned.single = false, true break end -- resizing makes a new brick here, so only one by one works
                        if ignored(block, z, "shape") then return false, "out of reach" end
                        note(0, left)
                        suspect.shape += left / wanted * (left > wanted * 0.4 and 2 or 1) -- losing most of a series is hardly ever bad luck
                        shape.bad(left / wanted)
                    end
                end
                brick = brickOf(block)
                if brick and not tooBig(brick, block.size) then sized, why = grow(block, z) end
            end
            brick = brickOf(block)
            -- a late reply can grow a block one step too far, and that can't be undone: delete it and redo it
            if brick and tooBig(brick, block.size) then
                if not ours[brick] then return false, "another block is in the way" end
                local ev, hrp = getTool("Delete"), alive()
                if ev and hrp then
                    ev:FireServer(brick, hrp.Position)
                    waitFor(function() return not brickOf(block) end, 1.5 + lag() * 4)
                end
                return false, "block grew too far"
            end
            local colored, why2 = paint(block)
            return sized and colored, why or why2
        end

        for _, k in blocks do k.key = key(k.corner) end

        -- When a tool keeps ignoring us, measure how quickly it can be used: use it twice with less and less hurry
        -- until both work. list[from...]: blocks nobody is working on, they get finished normally afterwards.
        local function measure(name, list, from)
            local function pick(want, skip)
                for i = from, #list do
                    if list[i] ~= skip and want(list[i]) then return list[i] end
                end
                return nil
            end
            local function use(tool, ...)
                local ev = getTool(tool)
                if ev then ev:FireServer(...) end
            end
            local function here() return alive().Position end
            local function put(k)
                k.mine = true
                use("Build", workspace.Terrain, Enum.NormalId.Top, k.corner, "detailed")
            end
            local function placed(n, useful) -- makes sure enough test blocks exist
                local wait, made = math.max(0.1, learned.build * 1.5), {}
                for i = from, #list do
                    local k = list[i]
                    if n <= 0 or stop then break end
                    if useful(k) then
                        n -= 1
                        if not brickOf(k) then
                            put(k)
                            table.insert(made, k)
                            task.wait(wait)
                        end
                    end
                end
                waitFor(function()
                    for _, k in made do
                        if not brickOf(k) then return false end
                    end
                    return true
                end, patience(4, 0.35))
            end
            local function resize(k, skip)
                local br = brickOf(k)
                for _, f in FACES do
                    local need = math.round(k.size[f[1]] - br.Size[f[1]])
                    if need > skip then
                        ours[br] = true
                        return use("Shape", br, f[2], here(), "increase")
                    end
                    skip -= math.max(0, need)
                end
            end
            -- first(), pause, second(): returns the shortest pause where both worked, false when none did, nil when it can't be tested.
            -- guess: the pause to try first, the search goes down or up from there. enough: stop when this pause works
            local answer -- seconds until the server answers
            local function find(prepare, guess, enough)
                local function works(pause, sure)
                    for try = 1, pause == 0 and 3 or 2 do -- saying there is a limit when there is none costs the most
                        task.wait(math.max(0.3, pause * 1.5)) -- so the last test can't get in the way
                        if stop then return nil end
                        local first, second, okA, okB = prepare()
                        if not first then return nil end
                        local at = os.clock()
                        first()
                        if pause > 0 then task.wait(pause) end
                        local real = os.clock() - at -- waits end on a frame, so it's a bit longer than asked
                        second()
                        -- the first answer tells how long the second one can take
                        local deadline, seen = os.clock() + (answer and answer * 2 + 0.3 or patience(4, 0.35)), false
                        while not (okA() and okB()) and not stop and os.clock() < deadline do
                            if not seen and (okA() or okB()) then
                                seen, answer = true, math.max(answer or 0, os.clock() - at)
                                deadline = os.clock() + answer + 0.2
                            end
                            task.wait()
                        end
                        if okA() and okB() then return pause > 0 and real or 0 end
                        if try == 1 and not sure and (okA() or okB()) then return false end -- both lost: something else went wrong, try once more
                    end
                    return false
                end
                local at = 1
                while at < #TRY and TRY[at] < guess do at += 1 end
                local best = works(TRY[at], true)
                if best == nil or best and enough then return best end
                if best and at > 1 then -- most of the time there is no limit at all
                    local r = works(0, true)
                    if r ~= false then return r end
                end
                local step = best and -1 or 1
                while TRY[at + step] and at + step > (best and 1 or 0) do
                    at += step
                    local r = works(TRY[at], step == -1) -- a lost message must not end the search too early
                    if r == nil then return best or nil end
                    if step == 1 and r then return works(0, true) or r end -- was the first one just bad luck?
                    if step == -1 then
                        if not r then return best end
                        best = r
                    end
                end
                return best
            end
            local usual = math.max(learned.build, learned.shape, learned.brush) -- the tools are often limited in the same way
            if usual == 0 then usual = 0.05 end

            if name == "build" then
                return find(function()
                    local a = pick(function(k) return not brickOf(k) end)
                    local b = a and pick(function(k) return not brickOf(k) end, a)
                    if not b then return nil end
                    return function() put(a) end, function() put(b) end, function() return brickOf(a) end, function() return brickOf(b) end
                end, usual)
            elseif name == "brush" then
                placed(16, function(k) return math.abs(k.color.R - PLATE.R) + math.abs(k.color.G - PLATE.G) + math.abs(k.color.B - PLATE.B) > 0.1 end)
                return find(function()
                    local function plain(k) return brickOf(k) and not painted[brickOf(k)] and not colorOk(k) end
                    local a = pick(plain)
                    local b = a and pick(plain, a)
                    if not b then return nil end
                    local function color(k) return function() use("Paint", brickOf(k), Enum.NormalId.Left, here(), "both 🤝", k.color, "plastic", "") end end
                    return color(a), color(b), function() return colorOk(a) end, function() return colorOk(b) end
                end, usual)
            end
            placed(12, function(k) return k.size.X + k.size.Y + k.size.Z > 4.5 end) -- at least two resizes
            local tool = find(function()
                local a = pick(function(k) return sizeLeft(k) > 0 end)
                local b = a and pick(function(k) return sizeLeft(k) > 0 end, a)
                if not b then return nil end
                local la, lb = sizeLeft(a), sizeLeft(b)
                return function() resize(a, 0) end, function() resize(b, 0) end, function() return sizeLeft(a) < la end, function() return sizeLeft(b) < lb end
            end, usual)
            -- the same block twice: only interesting when that needs a longer pause than two blocks
            local one = find(function()
                local a = pick(function(k) return sizeLeft(k) > 1 end)
                if not a then return nil end
                local la = sizeLeft(a)
                return function() resize(a, 0) end, function() resize(a, 1) end, function() return sizeLeft(a) < la end, function() return sizeLeft(a) < la - 1 end
            end, tool or usual, (tool or 0) > 0)
            return tool, one
        end

        -- true when it's time to stop and measure
        local nudged = {}
        local function suspicious()
            if not C.burst then return nil end
            for _, name in { "build", "shape", "brush" } do
                if learned[name] > 0 and suspect[name] >= 4 then
                    suspect[name] = 0
                    if os.clock() - (nudged[name] or 0) < 2 then continue end -- those were already on their way
                    nudged[name] = os.clock()
                    if learned[name] < learned.base[name] * 1.3 then -- measured before, but a little too fast
                        learned.floor[name] = learned[name] * 1.1
                        learned[name] = math.min(1, learned[name] * 1.15 + 0.005)
                    else -- going slower doesn't help, so that limit wasn't real: forget it, and measure again if it stays bad
                        learned[name], learned.base[name], learned.floor[name], learned.tests[name] = 0, 0, 0, 1
                        if name == "shape" then learned.gap = 0 end
                    end
                end
                if suspect[name] >= (learned.tests[name] >= 1 and 15 or 4) and learned.tests[name] < 2 then return name end
            end
            return nil
        end
        local function test(name, list, from)
            onStatus("Checking how fast the " .. (name == "brush" and "paint" or name) .. " tool can go...")
            local good, limit, one = pcall(measure, name, list, from)
            suspect[name] = 0
            learned.tests[name] += limit and 1 or 0.25
            if good and one == false then burstOn = false end -- only one by one works here
            if not good or not limit then return end -- not possible with these blocks, maybe later
            learned[name], learned.base[name] = limit, limit
            local p = name == "build" and build or name == "shape" and shape or brush
            if limit > 0 then p.pace = 1 end -- the limit is known now, so no more guessing
            if name == "shape" and one then learned.gap = one > limit + 0.02 and one or 0 end
            -- this tool has no limit of its own, but actions still get lost: maybe the server counts all tools together
            if limit > 0 or name == "shape" and learned.gap > 0 or all.limited or all.useless then return end
            local fine, lost, best = 0, 0, 0
            for t = os.clock() // 1 - 7, os.clock() // 1 do
                local n = tally[t]
                if n then fine, lost, best = fine + n[1], lost + n[2], math.max(best, n[1]) end
            end
            if lost > 10 and lost > (fine + lost) * 0.1 then
                all.limited, all.rate, all.good = true, math.clamp(best, 10, C.rate), os.clock()
                all.trial = { good = 0, lost = 0, before = lost / (fine + lost) }
                build.pace, shape.pace, brush.pace = 1, 1, 1
            end
        end

        -- things far away got ignored. Too far, or just too fast? One action on its own tells
        local function checkReach(current)
            local block, z = doubt[1], doubt[2]
            doubt = nil
            if reach and (z.reach or math.huge) > reach then return end
            fly(z.hover)
            task.wait(0.3 + lag() * 2)
            for try = 1, 2 do
                local br, hrp = brickOf(block), alive()
                local ev = getTool(not br and "Build" or sizeLeft(block) > 0 and "Shape" or "Paint")
                if stop or not ev or not hrp or br and tooBig(br, block.size) then break end
                local far, before, works = distance(block, z), br and br.Size, nil
                if not br then
                    block.mine = true
                    ev:FireServer(workspace.Terrain, Enum.NormalId.Top, block.corner, "detailed")
                    works = function() return brickOf(block) ~= nil end
                elseif sizeLeft(block) > 0 then
                    local face
                    for _, f in FACES do
                        if block.size[f[1]] - br.Size[f[1]] > 0.5 then face = f[2] end
                    end
                    ours[br] = true
                    ev:FireServer(br, face, hrp.Position, "increase")
                    works = function() local now = brickOf(block) return now and (now.Size - before).Magnitude > 0.5 end
                elseif colorOk(block) then
                    break
                else
                    ev:FireServer(br, Enum.NormalId.Left, hrp.Position, "both 🤝", block.color, "plastic", "")
                    works = function() return colorOk(block) end
                end
                stats.sent += 1
                if waitFor(works, math.min(patience(6, 0.6), 0.5 + lag() * 5)) then
                    reached = math.max(reached, far + 0.6)
                    break
                elseif try == 2 then
                    local low, high = math.max(reached, 6), math.min(far - 0.2, 40)
                    if not reach then -- how far exactly? Place a few blocks from straight above, each time halfway between what works and what doesn't
                        for _ = 1, 4 do
                            local k
                            for _, other in blocks do
                                if not brickOf(other) and not other.testing then k = other break end
                            end
                            local tool = getTool("Build")
                            if high - low < 0.8 or not k or not tool or stop then break end
                            local middle = (low + high) / 2
                            fly(k.corner + Vector3.new(0, middle, 0))
                            task.wait(0.15 + lag() * 2)
                            k.mine = true
                            tool:FireServer(workspace.Terrain, Enum.NormalId.Top, k.corner, "detailed")
                            stats.sent += 1
                            if waitFor(function() return brickOf(k) ~= nil end, math.min(patience(6, 0.5), 0.4 + lag() * 4)) then low = middle else high = middle end
                        end
                        reached = math.max(reached, low)
                    end
                    reach = math.clamp(math.min(reached + 0.5, far - 0.2, high, (reach or math.huge) - 0.5), 6, 40)
                    local firstTime = not learned.reach
                    learned.reach, shrink = reach, true
                    table.clear(tally) -- what got lost until now was too far away, not too fast
                    if firstTime then suspect.build, suspect.shape, suspect.brush = 0, 0, 0 end
                end
            end
            if current and not shrink then
                fly(current.hover)
                task.wait(0.12 + lag())
            end
        end

        local pending, done, inRow, fatal, reasons = {}, 0, 0, nil, {}
        for _, k in blocks do -- continuing a build: don't even visit what is already right
            local br = brickOf(k)
            k.mine = br and mine and mine[br] or nil
            k.ok = finished(k) and true or false
            if k.ok then done += 1 else table.insert(pending, k) end
        end

        local began, skipped, lastText = os.clock(), done, 0
        local function timeLeft()
            local built = done - skipped
            if built < 5 then return "" end
            return ", about " .. clockText((os.clock() - began) / built * (#blocks - done)) .. " left"
        end

        -- cuts a block into pieces that aren't longer than most. The first piece stays in the same place, the rest is added to list
        local function split(k, most, list)
            local old, sz = k.size, k.size
            local br = brickOf(k)
            if br and (br.Size.X > most + 0.1 or br.Size.Y > most + 0.1 or br.Size.Z > most + 0.1) then return end -- already bigger than that
            if sz.X <= most and sz.Y <= most and sz.Z <= most then return end
            local low = k.corner - Vector3.new(0.5, 0.5, 0.5)
            for x = 0, old.X - 1, most do for y = 0, old.Y - 1, most do for z = 0, old.Z - 1, most do
                local from = Vector3.new(x, y, z)
                sz = Vector3.new(math.min(most, old.X - x), math.min(most, old.Y - y), math.min(most, old.Z - z))
                if x + y + z == 0 then
                    k.size, k.center = sz, low + sz / 2
                else
                    local corner = low + from + Vector3.new(0.5, 0.5, 0.5)
                    local e = { size = sz, center = low + from + sz / 2, corner = corner, color = k.color, key = key(corner) }
                    table.insert(blocks, e)
                    table.insert(list, e)
                end
            end end end
        end
        -- can blocks be longer than 8 here? One is built first to find out
        if C.burst and not learned.side and not reach then
            local long
            for _, k in pending do
                local side = math.max(k.size.X, k.size.Y, k.size.Z)
                if side > 8 and not brickOf(k) and (not long or side > math.max(long.size.X, long.size.Y, long.size.Z)) then long = k end
            end
            if long and not stop then
                local up = long.size.Y > 8
                local z = { hover = long.corner + long.size / 4 + Vector3.new(up and 4 or 0, up and 0 or 4, 0) } -- close to both its corner and its middle, so distance can't be the problem
                fly(z.hover)
                task.wait(0.12 + lag())
                local ev = getTool("Build")
                local since = os.clock()
                if ev and build.turn() then
                    long.mine = true
                    ev:FireServer(workspace.Terrain, Enum.NormalId.Top, long.corner, "detailed")
                    stats.sent += 1
                end
                if waitFor(function() return brickOf(long) ~= nil end, 1 + lag() * 4) then
                    answered(since)
                    local first = brickOf(long)
                    local answer, still, left = os.clock() - since, 0, sizeLeft(long)
                    for try = 1, 5 do
                        local wanted = left
                        sendGrow(long)
                        local seen = os.clock()
                        while left > 0 and not stop and os.clock() - seen < answer * 1.5 + 0.15 do
                            task.wait()
                            local now = sizeLeft(long)
                            if now < left then left, seen = now, os.clock() end
                        end
                        if left > 0 and brickOf(long) and brickOf(long) ~= first then -- resizing makes a new brick here: only one by one works, and long blocks take too long that way
                            burstOn, learned.single, learned.side = false, true, 8
                            break
                        end
                        if try == 1 and left > wanted * 0.4 and brickOf(long) then -- most of it ignored: too fast, or too long?
                            local br = brickOf(long)
                            if math.max(br.Size.X, br.Size.Y, br.Size.Z) < 7.5 then break end
                        end
                        still = left == wanted and still + 1 or 0
                        if left == 0 or stop or still == 2 or not brickOf(long) then break end
                    end
                    local br = brickOf(long)
                    if br and left == 0 then
                        learned.side = 16
                    elseif br and still == 2 then
                        local most = 16
                        for _, f in FACES do
                            local has = br.Size[f[1]]
                            if has < long.size[f[1]] - 0.1 and has > 7.5 then most = math.min(most, math.floor(has + 0.1)) end
                        end
                        if most < 16 then learned.side = most end
                    end
                end
            end
        end

        -- Building from far away works? Then there's no need to wait at every new spot until the server knows you are there.
        -- One block at the other end is placed to find out
        local wide = not reach and C.burst and learned.wide or 0
        local function far(z, from) -- the longest distance between a spot and the blocks of a zone
            local most = 0
            for _, k in ipairs(z) do most = math.max(most, (k.corner - from).Magnitude, (k.corner + k.size / 2 - from).Magnitude) end
            return most
        end
        local function tryFar(list)
            if not C.burst or learned.wide or reach or #list < 2 then return end
            local from, best, most = list[1].hover, nil, 0
            for i = 2, #list do
                for _, k in ipairs(list[i]) do
                    local d = (k.corner - from).Magnitude
                    if d > most and d <= 36 and not brickOf(k) then best, most = k, d end
                end
            end
            local near, off = nil, 9 -- and one at the edge of this spot: when that fails too, the distance is checked right away
            for _, k in ipairs(list[1]) do
                local d = (k.corner - from).Magnitude
                if d > off and not brickOf(k) then near, off = k, d end
            end
            if not best then return end
            learned.wide = 0
            for _, k in { best, near } do
                local ev = getTool("Build")
                if not ev then return end
                k.mine, k.testing = true, true
                ev:FireServer(workspace.Terrain, Enum.NormalId.Top, k.corner, "detailed")
                stats.sent += 1
            end
            task.spawn(function()
                if waitFor(function() return brickOf(best) ~= nil end, 0.5 + lag() * 4) then
                    wide, learned.wide = most, most
                elseif near and near.testing and not brickOf(near) and not stop then
                    doubt = doubt or { near, list[1] }
                end
                best.testing = nil
                if near then near.testing = nil end
            end)
        end
        local trouble = 0 -- what was lost when flying on without waiting started

        for pass = 1, C.retries + 1 do
            if #pending == 0 or stop or fatal then break end
            local failedNow, running, unsent = {}, 0, 0
            reasons = {}

            local todo, current = pending, nil -- current: the zone you are at
            local function work(block, z)
                while block.testing do task.wait() end
                local waiting = true
                local function sent()
                    if waiting then waiting = false unsent -= 1 end
                end
                local good, res, why = pcall(place, block, pass <= 2, sent, z)
                sent()
                if good and res then
                    block.ok = true
                    done += 1
                    inRow = 0
                elseif good and not stop and missingTools() then -- not the fault of this block
                    table.insert(todo, block)
                elseif good and why == "hold" then
                    table.insert(z == current and z or todo, block)
                else
                    why = tostring(good and why or res)
                    reasons[why] = (reasons[why] or 0) + 1
                    if not brickOf(block) then inRow += 1 end
                    local far = not stop and ignored(block, z, "block")
                    if far then inRow = 0 end
                    if inRow >= C.giveUp and not stop then fatal = "Too many failures in a row" end
                    if far and (block.far or 0) < 2 then -- again later in this pass, from closer by if the zones got smaller
                        block.far = (block.far or 0) + 1
                        table.insert(todo, block)
                    else
                        if not stop then stats.failed += 1 end
                        table.insert(failedNow, block)
                    end
                end
                if os.clock() - lastText > 0.1 or done == #blocks then
                    lastText = os.clock()
                    onStatus(("%sBuilt %d / %d%s%s"):format(pass > 1 and "Fixing (pass " .. pass .. "): " or "", done, #blocks, #failedNow > 0 and ", " .. #failedNow .. " to retry" or "", timeLeft()), done / #blocks)
                end
                if C.delay > 0 then task.wait(C.delay) end
                running -= 1
            end

            while #todo > 0 and not stop and not fatal do
                local most = reach and 8 or learned.side or 16
                if most < 16 then
                    for i = 1, #todo do split(todo[i], most, todo) end
                end
                -- what failed is tried again from right above it: the middle of a long block can be out of reach even in a small zone
                local list = zonesOf(todo, pass > 1 and (reach or pass > 2) and 4 or zone, reach)
                todo, shrink = {}, false
                local last -- where you were before
                for i, z in list do
                    if stop or fatal then break end
                    local nextOne = 1
                    current = z
                    if not shrink then
                        -- bottom first, and at the same height the blocks with the most resizes first, so none of those is left for the end
                        -- (not when the Shape tool is limited: then a mix keeps all three tools busy)
                        local mix = learned.shape > 0
                        table.sort(z, function(m, n)
                            if m.corner.Y ~= n.corner.Y then return m.corner.Y < n.corner.Y end
                            return not mix and m.size.X + m.size.Y + m.size.Z > n.size.X + n.size.Y + n.size.Z
                        end)
                        fly(z.hover)
                        if wide > 0 and stats.lost + stats.partial > trouble + 5 + stats.sent * 0.02 then wide = 0 end -- maybe that's why things get lost
                        if not last or wide == 0 or far(z, last) > wide then
                            task.wait(0.12 + lag()) -- let the server see the new position before building
                        end
                        last = z.hover
                        if i == 1 and pass == 1 then tryFar(list) end
                    end
                    while nextOne <= #z and not stop and not fatal and not shrink do
                        if missingTools() then
                            onStatus("Waiting for your character and tools...")
                            local function back() return not missingTools() end
                            if not waitFor(back, 6) and not stop then
                                -- not just a new character: somebody took them. Put you back on the ground, so you can go and get them
                                fly(nil)
                                local hrp = alive()
                                if hrp and home then hrp.AssemblyLinearVelocity, hrp.CFrame = Vector3.zero, home end
                                onStatus("Your tools are gone. Get them back and the build goes on by itself, or press Stop.")
                                waitFor(back, 900)
                            end
                            if back() then
                                fly(z.hover)
                                task.wait(0.3 + lag() * 2)
                            elseif not stop then
                                fatal = "Character or tools didn't come back"
                            end
                        elseif hold and running > 0 then
                            task.wait()
                        elseif doubt then
                            hold = running > 0
                            if hold then task.wait() else checkReach(z) end
                        elseif suspicious() then
                            hold = running > 0
                            if hold then task.wait() else test(suspicious(), z, nextOne) end
                        elseif running < math.max(1, 2 // pass, math.ceil(C.workers * inFlight() * math.min(build.pace, shape.pace, brush.pace) / pass)) then -- slower on every retry pass
                            hold = false
                            running += 1
                            unsent += 1
                            nextOne += 1
                            task.spawn(work, z[nextOne - 1], z)
                        else
                            task.wait()
                        end
                    end
                    local ahead = list[i + 1]
                    local quick = ahead and wide > 0 and far(z, ahead.hover) <= wide and far(ahead, z.hover) <= wide
                    while not quick and unsent > 0 or hold and running > 0 do task.wait() end -- the answers can come in while flying to the next zone
                    for i = nextOne, #z do table.insert(todo, z[i]) end -- only when the zones just got smaller
                    hold, current = false, nil
                end
            end
            while running > 0 do task.wait() end
            for _, k in todo do table.insert(failedNow, k) end
            if doubt and not stop and not fatal then checkReach() end
            -- late server replies can still change finished blocks, so check them all again
            if not stop and not fatal then
                -- nothing was lost and everything was answered: then nothing can be on its way anymore
                task.wait(stats.lost + stats.partial == 0 and pass == 1 and #failedNow == 0 and 0.15 + lag() or 0.5 + lag() * 4)
                for _, k in blocks do
                    if k.ok then
                        local br = brickOf(k)
                        if not br or (br.Size - k.size).Magnitude > 0.1 or not colorOk(k) then
                            k.ok = false
                            done -= 1
                            reasons["changed after it was built"] = (reasons["changed after it was built"] or 0) + 1
                            table.insert(failedNow, k)
                        end
                    end
                end
            end
            -- a block that won't reach full size keeps the size it has, and new smaller blocks fill the rest
            if pass >= 2 and not stop and not fatal then
                for i = 1, #failedNow do
                    local k = failedNow[i]
                    local br = brickOf(k)
                    local cur, want = br and br.Size or Vector3.new(1, 1, 1), k.size
                    if not tooBig({ Size = cur }, want) and (want - cur).Magnitude > 0.1 then
                        local low = k.corner - Vector3.new(0.5, 0.5, 0.5)
                        local function extra(from, sz)
                            if sz.X < 0.9 or sz.Y < 0.9 or sz.Z < 0.9 then return end
                            local corner = low + from + Vector3.new(0.5, 0.5, 0.5)
                            local e = { size = sz, center = low + from + sz / 2, corner = corner, color = k.color, key = key(corner) }
                            table.insert(blocks, e)
                            table.insert(failedNow, e)
                        end
                        extra(Vector3.new(cur.X, 0, 0), Vector3.new(want.X - cur.X, want.Y, want.Z))
                        extra(Vector3.new(0, 0, cur.Z), Vector3.new(cur.X, want.Y, want.Z - cur.Z))
                        extra(Vector3.new(0, cur.Y, 0), Vector3.new(cur.X, want.Y - cur.Y, cur.Z))
                        k.size = cur
                    end
                end
            end
            pending = failedNow
        end

        if mine then
            if stop then task.wait(0.3 + lag() * 2) end -- blocks that were still on their way
            for _, k in blocks do
                local br = brickOf(k)
                if br and k.mine then mine[br] = true end
            end
        end

        local top, count = nil, 0
        for why, n in reasons do
            if n > count then top, count = why, n end
        end
        -- nothing at all got lost: go back towards what was measured
        if C.burst and stats.lost == 0 and stats.sent > 200 then
            for name in learned.base do
                if learned[name] > 0 then learned[name] = math.max(learned.floor[name], learned.base[name], learned[name] * 0.92) end
            end
        end
        learned.clean = C.burst and stats.lost == 0 and stats.partial == 0 and stats.sent > 100
        if all.limited then learned.rate = all.rate < C.rate * 0.95 and all.rate or nil end
        local spent = math.max(0.1, os.clock() - began)
        report = ("%d blocks in %.1fs, %.0f actions/s, answer %.0f ms, ping %.0f ms, partial %d, failed %d, reach %s, gap %.2f, tool limits %.2f/%.2f/%.2f, all tools %s/s, together %s, pace %.2f/%.2f/%.2f, workers %d"):format(
            done - skipped, spent, stats.sent / spent, stats.wait / math.max(1, stats.answers) * 1000, lag() * 1000, stats.partial, stats.failed, reach and ("%.1f"):format(reach) or "-",
            learned.gap, learned.build, learned.shape, learned.brush, all.limited and math.round(all.rate) or "-", burstOn and "yes" or "no", build.pace, shape.pace, brush.pace, C.workers)
        if fatal then top = fatal .. (top and " - " .. top or "") end
        return done, #blocks - done, top
    end)

end

local function halfKey(p) return math.floor(p.X * 2 + 0.5) .. "," .. math.floor(p.Y * 2 + 0.5) .. "," .. math.floor(p.Z * 2 + 0.5) end
-- the same as one number, for the scans that run all the time (half studs, up to 32000 studs from the middle of the map)
local function spot(p) return (math.floor(p.X * 2 + 0.5) + 65536) * 17179869184 + (math.floor(p.Y * 2 + 0.5) + 65536) * 131072 + math.floor(p.Z * 2 + 0.5) + 65536 end
-- by owner, place and size instead of the brick itself: far away bricks can be unloaded and come back
local function brickKey(o) return o.Parent.Name .. ":" .. halfKey(o.Position) .. ":" .. halfKey(o.Size) end

-- the space Guard looks after: around the build, and what hangs over it. Returns its lowest and highest corner
local boxOf, boxCount, boxLow, boxHigh -- the last answer, it's asked for again and again
function patrol.box(blocks)
    if boxOf == blocks and boxCount == #blocks then return boxLow, boxHigh end
    local x0, y0, z0, x1, y1, z1 = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
    for _, k in blocks do
        local a = k.corner - Vector3.new(0.5, 0.5, 0.5)
        local b = a + k.size
        x0, y0, z0 = math.min(x0, a.X), math.min(y0, a.Y), math.min(z0, a.Z)
        x1, y1, z1 = math.max(x1, b.X), math.max(y1, b.Y), math.max(z1, b.Z)
    end
    boxOf, boxCount, boxLow, boxHigh = blocks, #blocks, Vector3.new(x0 - 3, y0 - 3, z0 - 3), Vector3.new(x1 + 3, y1 + 10, z1 + 3)
    return boxLow, boxHigh
end

-- every brick that touches a box. Going through all bricks of a full server freezes the game for a moment, so Roblox does the searching
-- expected: there should be something, so when nothing is found look again the slow way
local function bricksIn(lo, hi, expected)
    local bricks = workspace:FindFirstChild("Bricks")
    if not bricks then return {} end
    local ok, found = pcall(function()
        local only = OverlapParams.new()
        only.FilterType = Enum.RaycastFilterType.Include
        only.FilterDescendantsInstances = { bricks }
        return workspace:GetPartBoundsInBox(CFrame.new((lo + hi) / 2), hi - lo, only)
    end)
    if ok and (#found > 0 or not expected) then return found end
    local out = {}
    for _, o in bricks:GetDescendants() do
        if o:IsA("BasePart") and o.Parent then
            local a, b = o.Position - o.Size / 2, o.Position + o.Size / 2
            if a.X < hi.X and b.X > lo.X and a.Y < hi.Y and b.Y > lo.Y and a.Z < hi.Z and b.Z > lo.Z then table.insert(out, o) end
        end
    end
    return out
end

-- what is there right now, so Guard never touches what was there before you built
function patrol.present(blocks)
    local set = {}
    for _, o in bricksIn(patrol.box(blocks)) do
        if o.Parent then set[brickKey(o)] = true end
    end
    return set
end

-- looks at a finished build, changes nothing. before: from patrol.present
-- returns: how many blocks are gone or changed, bricks that don't belong there (brick -> its key), how many, who placed one of them
patrol.missing = missingTools
function patrol.look(blocks, before)
    local at, odd, n = {}, {}, 0
    local bad, count, who = {}, 0, nil
    local lo, hi = patrol.box(blocks)
    for i, o in bricksIn(lo, hi, true) do
        if i % 500 == 0 then task.wait() end -- big builds: a bit per frame, so the game never stutters
        if not o.Parent then
            continue
        elseif o.Parent.Name == LP.Name then
            at[spot(o.Position)] = o
            odd[o] = true
        elseif not before[brickKey(o)] then
            bad[o] = brickKey(o)
            count += 1
            who = o.Parent.Name
        end
    end
    for i, k in blocks do
        if i % 500 == 0 then task.wait() end
        if k.spotSize ~= k.size then -- the size of a block can change when it's split up
            k.spotSize, k.spot = k.size, spot(k.corner - Vector3.new(0.5, 0.5, 0.5) + k.size / 2)
        end
        local o = at[k.spot]
        if o and o.Parent and (o.Size - k.size).Magnitude <= 0.1 then
            odd[o] = nil
            local c = o.Color
            if math.abs(c.R - k.color.R) + math.abs(c.G - k.color.G) + math.abs(c.B - k.color.B) >= 0.05 or k.material and o.Material ~= k.material then
                n += 1
            elseif k.material == nil and painted[o] then
                k.material = o.Material -- how it looks when it's right, to notice when somebody changes that
            end
        else
            n += 1
        end
    end
    for o in odd do -- not a part of the build, but it was already there or it's gone by now
        if not o.Parent or before[brickKey(o)] then odd[o] = nil end
    end
    -- your own blocks that somebody resized: a piece that's too small can grow again, anything else is in the way
    for o in odd do
        local a, b = o.Position - o.Size / 2, o.Position + o.Size / 2
        local wrong = false
        for _, k in blocks do
            local c = k.corner - Vector3.new(0.5, 0.5, 0.5)
            local d = c + k.size
            if a.X < d.X - 0.1 and b.X > c.X + 0.1 and a.Y < d.Y - 0.1 and b.Y > c.Y + 0.1 and a.Z < d.Z - 0.1 and b.Z > c.Z + 0.1 then
                wrong = (a - c).Magnitude > 0.1 or b.X > d.X + 0.1 or b.Y > d.Y + 0.1 or b.Z > d.Z + 0.1
                if not wrong then break end
            end
        end
        if wrong then
            bad[o] = brickKey(o)
            count += 1
        end
    end
    return n, bad, count, who
end

-- deletes bricks from a set made by runBuild. returns: removed, left
function runRemove(mine, onStatus)
    if not getTool("Delete") then error("You need the Delete tool for this", 0) end
    local todo = {}
    for br in mine do
        if br.Parent then table.insert(todo, { brick = br, corner = br.Position - br.Size / 2 }) else mine[br] = nil end
    end
    local total, gone = #todo, 0
    return flying(function(fly)
        local pacer, rtt = newPacer({ slot = 0, rate = C.rate }), 0.1 + lag() * 1.5
        local zone, reach = C.burst and C.zone or C.minZone, nil -- not learned.reach: a try from further away costs little here, and often works
        local reached, tooFar = 0, 0 -- see runBuild: finds out whether blocks at the edge of a zone are out of reach
        for _ = 1, 5 do
            if stop or #todo == 0 then break end
            local left, shrink = {}, false
            for _, z in zonesOf(todo, zone, reach) do
                if stop then break end
                -- from the middle of the zone instead of above it: everything is closer
                z.hover = Vector3.new(z.hover.X, math.max((z.lo.Y + z.hi.Y) / 2, z.lo.Y + 3), z.hover.Z)
                if not shrink then
                    fly(z.hover)
                    task.wait(0.12 + lag())
                end
                local function distance(k)
                    return (k.brick.Position - z.hover).Magnitude
                end
                -- deletes are sent without waiting, and the ones that didn't work are sent again
                local nextOne, again, sent = 1, {}, {}
                while not stop and not shrink and (nextOne <= #z or #again > 0 or #sent > 0) do
                    local k = #sent < 80 and table.remove(again) or nil
                    if not k and #sent < 80 and nextOne <= #z then
                        k = z[nextOne]
                        nextOne += 1
                    end
                    if k then
                        table.insert(sent, k)
                        k.at, k.tries = os.clock(), k.tries or 0
                        if not waitFor(function() return getTool("Delete") ~= nil end, 20) or not pacer.turn() then break end
                        local ev, hrp = getTool("Delete"), alive()
                        if ev and hrp and k.brick.Parent then ev:FireServer(k.brick, hrp.Position) end
                        k.at, k.tries = os.clock(), k.tries + 1
                    else
                        task.wait()
                    end
                    local now, still = os.clock(), {}
                    for _, w in sent do
                        if not w.brick.Parent then
                            rtt = rtt * 0.9 + math.min(now - w.at, 1) * 0.1
                            reached = math.max(reached, distance(w))
                            mine[w.brick] = nil
                            gone += 1
                            pacer.good()
                        elseif now - w.at > math.max(0.35, rtt * 4) then
                            if (reach or 7) > 6 and distance(w) > reached + 0.1 then
                                tooFar += 1
                                shrink = shrink or tooFar >= (reached > 0 and 2 or 8)
                            else
                                pacer.bad()
                            end
                            table.insert(w.tries >= 6 and left or again, w)
                        else
                            table.insert(still, w)
                        end
                    end
                    sent = still
                    if now % 0.1 < 0.03 then onStatus(("Removed %d / %d"):format(gone, total), gone / total) end
                end
                for _, list in { again, sent } do
                    for _, k in list do table.insert(left, k) end
                end
                for i = nextOne, #z do table.insert(left, z[i]) end
            end
            for _, k in left do k.tries = 0 end
            if shrink then
                reach, tooFar = math.clamp(math.min(reached, (reach or math.huge) - 1), 6, 40), 0
            end
            if stop then break end
            todo = left
        end
        return gone, total - gone
    end)
end
end
--ENGINE-END

--JOBS-START
local auto, undo, wipe, halt, job, goBack, chime
do
local jobs = {} -- finished or stopped builds, newest last: { grid, base, mine = set of bricks }

-- a short sound when something long is finished
function chime()
    if not C.sound then return end
    pcall(function()
        local s = new("Sound", { SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.6 }, gui)
        s:Play()
        task.delay(3, function() s:Destroy() end)
    end)
end
function goBack()
    local hrp = alive()
    if C.goBack and hrp and home then
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.CFrame = home
    end
end

-- runs fn in the background with the progress bar on; errors end up in the status text
function job(fn)
    busy, stop = true, false
    -- Roblox kicks after 20 minutes without input, big builds and Guard can take longer
    local idle
    pcall(function()
        idle = LP.Idled:Connect(function()
            S.VirtualUser:CaptureController()
            S.VirtualUser:ClickButton2(Vector2.new())
        end)
    end)
    home = myCFrame() or home
    task.spawn(function()
        fill.Size, bar.Visible = UDim2.fromScale(0, 1), true
        local ok, err = pcall(fn)
        if not ok then st("Error: " .. tostring(err), BAD) end
        if idle then idle:Disconnect() end
        bar.Visible = false
        title.Text = "   Blue Print | MuZo"
        busy = false
    end)
end

-- deletes what others added to the build. returns how many, and the problem if there is one
local function clean(bad, before)
    local ok, gone = pcall(runRemove, bad, progress)
    if not ok then return 0, tostring(gone) end
    if not stop then
        for o, key in bad do -- it won't go: leave it, or this would never end
            if o.Parent then before[key] = true end
        end
    end
    return gone
end

-- Guard: keeps looking at the finished build until Stop. What disappears or changes is repaired, what others add is deleted
local function watch(blocks, this)
    local repaired, removed, who, why = 0, 0, nil, nil
    local pause, noDelete = 1, 0
    local gone -- tools you don't have right now
    local changed = false
    local conns = {}
    local bricks = workspace:FindFirstChild("Bricks")
    if bricks then
        local lo, hi = patrol.box(blocks)
        for _, event in { bricks.DescendantAdded, bricks.DescendantRemoving } do
            table.insert(conns, event:Connect(function(o)
                if changed or not o:IsA("BasePart") then return end
                local a, b = o.Position - o.Size / 2, o.Position + o.Size / 2 -- only what happens here, not on the rest of the server
                changed = a.X < hi.X and b.X > lo.X and a.Y < hi.Y and b.Y > lo.Y and a.Z < hi.Z and b.Z > lo.Z
            end))
        end
    end
    local left = 0
    while not stop and guard and gui.Parent do
        bar.Visible = false
        title.Text = "   Blue Print | MuZo"
        local text = ("Guarding your build (%d repaired, %d added blocks deleted). Press Stop or Guard to end."):format(repaired, removed)
        if who then text ..= " Last added by " .. who .. "." end
        if left > 0 then text ..= (" %d blocks can't be repaired yet: %s."):format(left, why or "unknown") end
        if os.clock() < noDelete then text ..= " You need the Delete tool to remove what others add." end
        if gone then text ..= " Missing tools: " .. gone .. ". It goes on when you have them back." end
        st(text, (gone or left > 0 or os.clock() < noDelete) and WARN or GOOD)
        -- right after something is placed or deleted, or every 3 seconds: paint gives no signal
        local began = os.clock()
        while not stop and guard and os.clock() - began < math.max(3, pause) and not (changed and os.clock() - began >= pause) do task.wait(0.1) end
        if stop or not guard then break end
        changed = false
        local n, bad, count, name = patrol.look(blocks, this.before)
        if os.clock() < noDelete then count = 0 end
        gone = (n > 0 or count > 0) and alive() and patrol.missing() or nil
        if (n > 0 or count > 0) and alive() and not gone then
            home, bar.Visible = myCFrame() or home, true
            if count > 0 then
                local deleted, problem = clean(bad, this.before)
                removed += deleted
                who = name or who
                if problem then noDelete = os.clock() + 10 end
            end
            left = 0
            if n > 0 and not stop then
                local ok, _, failed, reason = pcall(runBuild, blocks, progress, this.mine)
                if not ok then failed, reason = n, tostring(_) end -- for example: the tools were taken away right now
                left, why = failed, reason
                repaired += math.max(0, n - failed)
            end
            goBack()
            pause = left > 0 and math.min(60, math.max(5, pause * 2)) or 1 -- somebody may be standing in the way
        end
    end
    for _, c in conns do c:Disconnect() end
    st(("Stopped guarding, %d blocks were repaired and %d added ones deleted."):format(repaired, removed))
    return left == 0
end

-- Guard pressed after a build was already finished: guard that one. false when there is nothing to guard
function patrol.start()
    local last = jobs[#jobs]
    if busy or model or not last or not last.blocks or not next(last.mine) then return false end
    job(function() watch(last.blocks, last) end)
    return true
end

function auto()
    if busy then return end
    if not lastGrid then return st("Press Import first so there is a preview to build.", WARN) end
    job(function()
        local allGood = false
        local ok, err = pcall(function()
            local blocks, began = makeBlocks(lastGrid, curN, lastBase), os.clock()
            assert(#blocks > 0, "Nothing to build, it's fully transparent")
            st("Starting...")
            keepPlan(blocks)
            if model then model.Parent = nil end
            local this = jobs[#jobs]
            if not this or this.grid ~= lastGrid or this.base ~= lastBase then
                this = { grid = lastGrid, base = lastBase, mine = {}, before = patrol.present(blocks) }
                table.insert(jobs, this)
            elseif guard then -- building it again: first remove what others put there in the meantime
                local _, bad, count = patrol.look(blocks, this.before)
                if count > 0 then clean(bad, this.before) end
            end
            local done, failed, why = runBuild(blocks, progress, this.mine)
            report = ("[BluePrint] %s: %s%s"):format(C.mode, report, why and ", problem: " .. why or "")
            print(report)
            pcall(function() setclipboard(report) end)
            if C.burst and failed == 0 then rememberServer() end
            if stop then return st(("Stopped at %d / %d. Press Auto Build to continue, or Undo to remove it."):format(done, #blocks), WARN) end
            allGood = failed == 0
            goBack()
            chime()
            if allGood then
                st(("Done: all %d blocks built in %s. Speed report copied."):format(done, clockText(os.clock() - began)), GOOD)
            else
                st(("Built %d, failed %d: %s. Press Auto Build to retry."):format(done, failed, why or "unknown"), WARN)
            end
            if allGood then this.blocks = blocks end
            if guard and done > 0 then allGood = watch(blocks, this) or allGood end
        end)
        if allGood or not gui.Parent then
            clear()
            if model then model:Destroy() model = nil end
        elseif model then
            model.Parent = workspace
        end
        if not ok then error(err, 0) end
    end)
end

local sure = 0
function undo()
    if busy then return end
    local last = jobs[#jobs]
    while last and not next(last.mine) do
        table.remove(jobs)
        last = jobs[#jobs]
    end
    if not last then return st("Nothing to undo. It only removes blocks built since the script started.", WARN) end
    if os.clock() > sure then
        local n = 0
        for _ in last.mine do n += 1 end
        sure = os.clock() + 4
        return st(("Delete your last build (%d blocks)? Press Undo again."):format(n), WARN)
    end
    sure = 0
    job(function()
        st("Removing...")
        local gone, left = runRemove(last.mine, progress)
        if stop then return st(("Stopped, %d removed. Press Undo to continue."):format(gone), WARN) end
        goBack()
        st(left == 0 and ("Removed %d blocks."):format(gone) or ("Removed %d, %d wouldn't go. Press Undo to retry."):format(gone, left), left == 0 and GOOD or WARN)
    end)
end

local wipeSure = 0
function wipe()
    if busy then return st("Wait for the current job, or press Stop.", WARN) end
    local mine, n = {}, 0
    for _, o in myBricks() do
        mine[o] = true
        n += 1
    end
    if n == 0 then return st("You haven't built anything on this server yet.", WARN) end
    if os.clock() > wipeSure then
        wipeSure = os.clock() + 4
        return st(("Delete ALL your %d blocks on this server, also ones you placed by hand? Press again."):format(n), WARN)
    end
    wipeSure = 0
    job(function()
        st("Removing...")
        local gone, left = runRemove(mine, progress)
        if stop then return st(("Stopped, %d removed."):format(gone), WARN) end
        goBack()
        st(left == 0 and ("Removed all %d blocks."):format(gone) or ("Removed %d, %d wouldn't go. Try again."):format(gone, left), left == 0 and GOOD or WARN)
    end)
end

function halt() stop = true end
end
--JOBS-END

---------------------------------------------------------------- decals tab
local loadRecent, addRecent, fetchMine
do
local RECENT = "BluePrintRecent.json"
function loadRecent()
    local ok, t = pcall(function() return S.HttpService:JSONDecode(readfile(RECENT)) end)
    return ok and type(t) == "table" and t or {}
end
function addRecent(id)
    local list = { id }
    for _, v in loadRecent() do
        if v ~= id and #list < 30 then table.insert(list, v) end
    end
    pcall(function() writefile(RECENT, S.HttpService:JSONEncode(list)) end)
end

local function getJson(url)
    local function read(text)
        local good, data = pcall(function() return S.HttpService:JSONDecode(text) end)
        return good and type(data) == "table" and not data.errors and data or nil
    end
    local ok, res = pcall(function() return game:HttpGet(url) end)
    local data = ok and read(res)
    if data then return data end
    local req = request or http_request or (syn and syn.request) -- some executors only let this one talk to Roblox
    if not req then return nil end
    ok, res = pcall(req, { Url = url, Method = "GET" })
    return ok and type(res) == "table" and res.StatusCode == 200 and read(res.Body) or nil
end

-- what can be searched: Roblox's number for it, its name in the Creator Store, and how the game itself can search for it
local KINDS = { Decals = { 13, "Decal", "GetFreeDecalsAsync" }, Meshes = { 40, "MeshPart" }, Models = { 10, "Model", "GetFreeModelsAsync" } }
C.meshes = {} -- ID of a mesh that was found -> { the ID of its shape, the ID of its picture }

-- searches the Creator Store. page: from 0. Calls add(id, name) for each one; returns how many there are in total, or nil when no way to search worked
function C.searchStore(kind, words, page, add)
    local k, q = KINDS[kind], S.HttpService:UrlEncode(words)
    local d = getJson(("https://apis.roblox.com/toolbox-service/v2/assets:search?searchCategoryType=%s&query=%s&maxPageSize=30&pageNumber=%d&includeOnlyVerifiedCreators=false"):format(k[2], q, page))
    if d and type(d.creatorStoreAssets) == "table" then
        for _, a in d.creatorStoreAssets do
            a = type(a) == "table" and a.asset
            local id = type(a) == "table" and tonumber(a.id)
            if id then
                if tonumber(a.meshId) then C.meshes[id] = { tonumber(a.meshId), tonumber(a.textureId) } end
                add(id, a.name)
            end
        end
        return tonumber(d.totalResults) or 0
    end
    d = getJson(("https://apis.roblox.com/toolbox-service/v1/marketplace/%d?limit=30&pageNumber=%d&keyword=%s&includeOnlyVerifiedCreators=false"):format(k[1], page, q))
    if d and type(d.data) == "table" then
        for _, a in d.data do add(tonumber(a.id), a.name) end
        return tonumber(d.totalResults) or #d.data
    end
    if not k[3] then return nil end
    -- no web requests to Roblox allowed: the game itself can search too, but finds less
    local ok, found = pcall(function() return S.InsertService[k[3]](S.InsertService, words, page) end)
    found = ok and type(found) == "table" and (found[1] or found)
    if not found or type(found.Results) ~= "table" then return nil end
    local n = 0
    for _, a in found.Results do
        add(tonumber(a.AssetId), a.Name)
        n += 1
    end
    return math.max(tonumber(found.TotalCount) or 0, n)
end

-- calls add(id, name) for each one you own; returns false if Roblox wouldn't show your inventory
function fetchMine(kind, add)
    local open, cursor, number = false, "", KINDS[kind][1]
    for _ = 1, 5 do
        local d = getJson(("https://inventory.roblox.com/v2/users/%d/inventory/%d?limit=100&sortOrder=Desc&cursor=%s"):format(LP.UserId, number, S.HttpService:UrlEncode(cursor)))
        if not d or type(d.data) ~= "table" then break end
        open = true
        for _, a in d.data do add(tonumber(a.assetId), a.assetName) end
        cursor = d.nextPageCursor
        if type(cursor) ~= "string" or cursor == "" then break end
    end
    if not open then -- private inventory: what you published on the Creator Store still shows up
        local d = getJson(("https://apis.roblox.com/toolbox-service/v1/marketplace/%d?limit=100&creatorTargetId=%d&creatorType=1"):format(number, LP.UserId))
        for _, a in d and type(d.data) == "table" and d.data or {} do add(tonumber(a.id)) end
    end
    return open
end
end

---------------------------------------------------------------- import
--IMPORT-START
local show, guarded, import, importText, showSaves, showDecals, loaded
do
-- a colored edge around a picture, around what is there when it doesn't fill the square
local function framed(g, color)
    local n = g.n
    local wide = math.max(1, n // 32)
    local l, r, t, b = n, -1, n, -1
    for i in g do
        if type(i) == "number" then
            local x, y = (i - 1) % n, (i - 1) // n
            l, r, t, b = math.min(l, x), math.max(r, x), math.min(t, y), math.max(b, y)
        end
    end
    if r < 0 then return g end
    l, r, t, b = math.max(0, l - wide), math.min(n - 1, r + wide), math.max(0, t - wide), math.min(n - 1, b + wide)
    local out = table.clone(g)
    for y = t, b do
        for x = l, r do
            if math.min(x - l, r - x, y - t, b - y) < wide then out[y * n + x + 1] = color end
        end
    end
    return out
end

-- (re)draws the preview of lastRaw at lastBase with the current Detail and BG
function show()
    local g, note = applyLooks(lastRaw)
    if g.image then
        picture = g
        if BOARDS[C.frame][2] then g = framed(g, BOARDS[C.frame][2]) end
        if thick == 0 then g = relief(g) end
    end
    local blocks = makeBlocks(g, curN, lastBase)
    clear()
    lastGrid = g
    preview(blocks, lastBase)
    local what = g.D and ("3D %dx%dx%d"):format(g.W, g.H, g.D) or ("%dx%d"):format(curN, curN)
    return ("%s, %d blocks, about %s."):format(what, #blocks, clockText(estimate(blocks))), note
end

-- shows a grid that needs no Detail/BG (text, shapes, saves). at: where, or nil for in front of you. Returns "120 blocks, about 9s."
local function showGrid(g, n, at)
    local b = at or groundCFrame(n, g.D)
    if not b then error("Your character isn't loaded yet", 0) end
    local blocks = makeBlocks(g, n, b)
    clear()
    curN = n
    lastRaw, lastGrid, lastBase = nil, g, b
    preview(blocks, b)
    return ("%d blocks, about %s."):format(#blocks, clockText(estimate(blocks)))
end

-- reads whatever the ID box holds. Returns: grid, note, asset ID for the recent list
local function read(text, n)
    if text:find("BP1:", 1, true) then return fromCode(text) end
    if text:lower():find("https?://") and not text:lower():find("roblox%.com") then
        st("Downloading the picture...")
        local sample, W, H = openLink(text:match("%S+"))
        if type(sample) == "string" then return fromCode(sample) end
        return readGrid(n, sample, W, H)
    end
    local id = tonumber(text:match("%d+") or "")
    if not id then return nil end

    st("Checking what this ID is...")
    local kind, found = identify(id)
    if kind == "parts" then
        local g, rough = readParts(found, n)
        return g, rough > 0 and "Locked mesh, so the shape is rough." or nil, id
    end

    st("Reading pixels...")
    local ok, sample, W, H = pcall(openPixels, found)
    if ok then return readGrid(n, sample, W, H), nil, id end
    local why = tostring(sample)
    if kind == "unknown" then
        st("Not a readable image, trying it as a mesh...")
        local tris, known = {}, C.meshes[id] or {}
        if pcall(addMesh, tris, known[1] or id, function(v) return v end, PLATE, C.texReader(known[2])) then return voxelize(tris, {}, n), nil, id end
    end
    st("Using Roblox's preview picture...")
    ok, sample, W, H = pcall(openThumbnail, id)
    if ok then return readGrid(n, sample, W, H), C.meshes[id] and "That mesh can't be read, so this is only its picture." or nil, id end
    warn("[BluePrint] can't read " .. id .. ": " .. why .. " / " .. tostring(sample))
    error("Can't read this ID: " .. tostring(sample), 0)
end

function import()
    if busy then return end
    local text = idBox.Text
    if not text:find("%d") and not text:find("://") and not text:find("BP1:", 1, true) then return st("Type an ID or a picture link first, or pick one in the Decals tab.", BAD) end

    busy = true
    local ok, err = pcall(function()
        local n = size
        local g, note, id = read(text, n)
        if g and g.list then
            local info = showGrid(g, n)
            return st(("%s: %s To keep it: Auto Build, then save it in the Saves tab."):format(g.name, info), GOOD)
        end
        local b = g and groundCFrame(n, g.D)
        if not b then return st("Your character isn't loaded yet.", BAD) end
        local empty = true
        for k in g do
            if type(k) == "number" then empty = false break end
        end
        if empty then return st("That image is fully transparent.", BAD) end
        curN, lastRaw, lastBase = n, g, b
        if id then addRecent(id) end
        local info, note2 = show()
        note = note or note2
        st(("Preview ready: %s %sPress Auto Build."):format(info, note and note .. " " or ""), note and WARN or GOOD)
    end)
    busy = false
    if not ok then st("Error: " .. tostring(err), BAD) end
end

-- runs fn unless something else is going on; errors end up in the status text
function guarded(fn)
    if busy then return st("Wait for the current job, or press Stop.", WARN) end
    busy = true
    local ok, err = pcall(fn)
    busy = false
    if not ok then st("Error: " .. tostring(err), BAD) end
end

-- at: where to put it, nil for in front of you
function importText(at)
    guarded(function()
        local g, unknown = textGrid(textBox.Text, textColor == "picture" and Color3.new(1, 1, 1) or textColor, math.max(1, size // 16), not upright, C.bold, C.outline and size < 32 and 2 or 1)
        if not g then return st(#unknown > 0 and "I don't know these letters: " .. table.concat(unknown, " ") or "Type some text first.", BAD) end
        if textColor == "picture" then g = wrap(g) end
        if C.outline then g = addOutline(g, math.max(1, size // 64)) end
        if BOARDS[board][2] then g = addBoard(g, BOARDS[board][2]) end
        local info = showGrid(g, size, at)
        local skipped = #unknown > 0 and " Skipped: " .. table.concat(unknown, " ") .. "." or ""
        st(("Text ready: %d studs wide, %s%s Press Auto Build."):format(g.W, info, skipped), #unknown > 0 and WARN or GOOD)
    end)
end

local function makeShape(shape, at)
    guarded(function()
        st("Making the shape...")
        local g = shapeGrid(shape, at and curN or size, textColor == "picture" and Color3.new(1, 1, 1) or textColor)
        if textColor == "picture" then g = wrap(g) end
        g.shape = shape
        st(("%s ready: %dx%dx%d, %s Press Auto Build."):format(shape[1], g.W, g.H, g.D, showGrid(g, at and curN or size, at)), GOOD)
    end)
end
for i, shape in SHAPES do
    local b = btn(shape[1], BG, shapeList)
    b.TextSize, b.LayoutOrder = 10, i > 16 and i - 100 or i -- ready-made builds first
    b.Activated:Connect(function()
        makeShape(shape)
    end)
end
-- another color: redraw what is there, in the same place
onColor = function()
    if busy or not model or not lastGrid then return end
    if lastGrid.text then importText(lastBase) elseif lastGrid.shape then makeShape(lastGrid.shape, lastBase) end
end

local SAVES = "BluePrintSaves.json"
local function loadSaves()
    local ok, t = pcall(function() return S.HttpService:JSONDecode(readfile(SAVES)) end)
    return ok and type(t) == "table" and t or {}
end
local function storeSaves(t)
    if not pcall(function() writefile(SAVES, S.HttpService:JSONEncode(t)) end) then error("Your executor can't save files", 0) end
end

function showSaves()
    for _, o in saveList:GetChildren() do
        if o:IsA("Frame") then o:Destroy() end
    end
    local all = loadSaves()
    local ok, last = pcall(function() return S.HttpService:JSONDecode(readfile(LAST)) end)
    if ok and type(last) == "table" then table.insert(all, 1, last) end
    for i, s in all do
        local isLast = s == last
        if type(s) == "table" and type(s.list) == "table" then
            local f = new("Frame", { Size = UDim2.new(1, -6, 0, 20), BackgroundTransparency = 1, LayoutOrder = i }, saveList)
            local function add(text, col, x, w)
                return round(new("TextButton", {
                    Size = UDim2.new(0, w, 1, 0), Position = UDim2.fromOffset(x, 0), BackgroundColor3 = col, BorderSizePixel = 0, Text = text,
                    TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 10, TextTruncate = Enum.TextTruncate.AtEnd,
                }, f), 5)
            end
            local function open(sameSpot)
                guarded(function()
                    local at = sameSpot and CFrame.new(s.x + s.W // 2, s.y, s.z + s.D // 2) or nil
                    st(("%s: %s Press Auto Build."):format(s.name, showGrid(s, size, at)), GOOD)
                end)
            end
            local title = ("%s (%d)"):format(s.name, #s.list // 7)
            local nameB = add(title, BG, 2, 68)
            if isLast then put(nameB, title, nil, true) end -- the names you typed yourself are never translated
            nameB.Activated:Connect(function() open(false) end)
            put(add("Spot", BG, 73, 32), "Spot", nil, true).Activated:Connect(function() open(true) end)
            put(add("Share", BG, 108, 37), "Share", nil, true).Activated:Connect(function()
                guarded(function()
                    local code = toCode(s)
                    if not pcall(function() setclipboard(code) end) then error("Your executor can't copy to the clipboard", 0) end
                    st(("Copied %s as a code of %d letters. A friend can paste it (or a link to it) in the ID box."):format(s.name, #code), GOOD)
                end)
            end)
            local x, sureUntil = add("X", BAD, 148, 18), 0
            x.Activated:Connect(function()
                if os.clock() > sureUntil then
                    sureUntil = os.clock() + 4
                    return st(("Delete the save \"%s\"? Press X again."):format(s.name), WARN)
                end
                guarded(function()
                    if isLast then
                        writefile(LAST, "")
                    else
                        local t = loadSaves()
                        for k, v in t do
                            if v.name == s.name then table.remove(t, k) break end
                        end
                        storeSaves(t)
                    end
                    showSaves()
                    st("Save deleted.")
                end)
            end)
        end
    end
end

local function keep(from, none)
    guarded(function()
        local g, skipped = readBuild(from and from())
        if not g then return st(none, WARN) end
        local t = loadSaves()
        local name = saveBox.Text:match("^%s*(.-)%s*$")
        if name == "" then name = "Build " .. #t + 1 end
        g.name = name
        local at = #t + 1
        for k, v in t do
            if v.name == name then at = k end -- same name: replace it
        end
        t[at] = g
        storeSaves(t)
        showSaves()
        saveBox.Text = ""
        st(("Saved \"%s\": %d blocks.%s"):format(name, #g.list // 7, skipped > 0 and (" %d odd-shaped ones were skipped."):format(skipped) or ""), skipped > 0 and WARN or GOOD)
    end)
end
saveB.Activated:Connect(function() keep(nil, "You haven't built anything on this server yet.") end)
more.copy.Activated:Connect(function() keep(nearBricks, "There's no build within 30 studs of you.") end)

loaded = false
local turn, words, page, kind = 0, "", 0, "Decals" -- turn: goes up with every new list, so a slow answer never ends up in the wrong one
local seen, count
local function newList()
    turn += 1
    loaded, seen, count = true, {}, 0
    for _, o in list:GetChildren() do
        if o:IsA("GuiButton") then o:Destroy() end
    end
    list.CanvasPosition = Vector2.zero
    return turn
end
-- returns add(id, name), which puts a picture in the list
local function adder(mine)
    return function(id, name)
        if mine ~= turn or not id or seen[id] or not gui.Parent then return end
        seen[id] = true
        count += 1
        local b = round(new("ImageButton", {
            BackgroundColor3 = BG, BorderSizePixel = 0, LayoutOrder = count, ScaleType = Enum.ScaleType.Fit,
            Image = ("rbxthumb://type=Asset&id=%d&w=150&h=150"):format(id),
        }, list), 5)
        b.MouseEnter:Connect(function() if not busy then st(("%s (%d)"):format(name or "ID", id)) end end)
        b.Activated:Connect(function()
            if busy then return st("Wait for the current job, or press Stop on the ID tab.", WARN) end
            idBox.Text = tostring(id)
            setTab("ID")
            import()
        end)
    end
end

function showDecals() -- your own decals, meshes or models
    local mine, what = newList(), kind:lower()
    words = ""
    more.next.Visible = false
    local add = adder(mine)
    if not busy then st(("Loading your %s..."):format(what)) end
    local ok, open = pcall(function()
        for _, id in kind == "Decals" and loadRecent() or {} do add(tonumber(id), "Recent") end
        return fetchMine(kind, add)
    end)
    if busy or mine ~= turn then return end
    if not ok then st("Error: " .. tostring(open), BAD)
    elseif open then st((count > 0 and "%d %s. Click one to import it." or "You don't have any %s."):format(table.unpack(count > 0 and { count, what } or { what })), GOOD)
    else st("Can't see your inventory. Set Inventory to Everyone in Roblox privacy settings, then try again.", WARN) end
end

local function search(text, from)
    local mine = newList()
    words, page = text, from
    more.next.Visible = false
    if not busy then st("Searching...") end
    local ok, total = pcall(C.searchStore, kind, text, from, adder(mine))
    if mine ~= turn or not gui.Parent then return end
    local all = ok and total and from * 30 + count < total and count > 0
    more.next.Visible = all and true or false
    if busy then return end
    if not ok or not total then st("The search didn't work. Your executor may not be allowed to ask Roblox.", BAD)
    elseif count == 0 then st(from > 0 and "No more results." or "Nothing found. Try other words.", WARN)
    else st(("Page %d: %d %s found. Click one to import it."):format(from + 1, count, kind:lower()), GOOD) end
end
local function searchBox()
    local text = more.search.Text:gsub("%s+", " "):match("^ ?(.-) ?$")
    if text == "" then
        if words ~= "" then showDecals() end -- emptied: back to your own decals
    elseif text ~= words then
        search(text, 0)
    end
end
more.search.FocusLost:Connect(searchBox) -- Enter, or just clicking somewhere else
more.find.Activated:Connect(function()
    if more.search.Text:match("%S") then
        if page > 0 then words = "" end -- pressed again on a later page: back to the first one
        searchBox()
    elseif not busy then st("Type what you're looking for in the box first.", WARN) end
end)
local function setKind(name)
    kind = name
    for n, b in more.kinds do b.BackgroundColor3 = n == name and ACCENT or PANEL end
    put(refreshB, "My " .. name:lower())
end
setKind("Decals")
for n, b in more.kinds do
    b.Activated:Connect(function()
        if n == kind then return end
        setKind(n)
        words = ""
        if more.search.Text:match("%S") then searchBox() else showDecals() end -- the same words again, but for something else
    end)
end
more.next.Activated:Connect(function() if words ~= "" then search(words, page + 1) end end)
end
--IMPORT-END

---------------------------------------------------------------- wiring
do
for n, t in tabs do
    t.Activated:Connect(function()
        setTab(n)
        if n == "Decals" and not loaded then showDecals() end
        if n == "More" and not busy then st("Builds the same 54 blocks at every speed, deletes them again and picks the fastest.") end
        if n == "Saves" then
            showSaves()
            st("Click a name to place it in front of you, or Spot for where it stood. Spot on Last build continues it.")
        end
    end)
end
refreshB.Activated:Connect(function()
    more.search.Text = ""
    showDecals()
end)

-- settings are remembered between runs (when the executor can save files)
local SETTINGS = "BluePrintSettings.json"
-- name, blocks at once, pause, actions per second, send resizes together. Old = how the first version built, to compare
local speeds = { { "Safe", 3, 0.1, 40, false }, { "Normal", C.workers, C.delay, C.rate, C.burst }, { "Fast", 48, 0, 600, true }, { "Old", 4, 0, math.huge, false }, { "Turbo", 64, 0, 1000, true } }
local speed = 2
local turkish = false
local function save()
    pcall(function()
        writefile(SETTINGS, S.HttpService:JSONEncode({ size = size, speed = speed, up = upright, detail = detail, bg = dropBG, style = style, thick = thick, board = board,
            frame = C.frame, bold = C.bold, outline = C.outline, turkish = turkish, sound = C.sound, back = C.goBack, credit = C.announce, guard = guard, reply = C.reply }))
    end)
end

local function setSize(n)
    size = math.clamp(math.round(n / 2) * 2, 8, 128) -- even, so blocks line up with the stud grid
    for m, o in sizes do o.BackgroundColor3 = m == size and ACCENT or PANEL end
    sizeBox.Text = sizes[size] and "" or tostring(size)
    sizeBox.BackgroundColor3 = sizes[size] and PANEL or ACCENT
end
local function setSpeed(i)
    speed = i
    local v = speeds[i]
    C.workers, C.delay, C.rate, C.burst, C.mode = v[2], v[3], v[4], v[5], v[1]
    put(speedB, "Speed: " .. v[1])
end
local function setUp(v) upright = v put(dirB, v and "Direction: Up" or "Direction: Flat") end
local function setDetail(i) detail = i put(detailB, "Detail: " .. DETAIL[i][1]) end
local function setStyle(i) style = i put(styleB, "Style: " .. STYLES[i][1]) end
local function setBoard(i) board = i put(boardB, "Board: " .. BOARDS[i][1]) end
local function setLetters(bold, outline)
    C.bold, C.outline = bold, outline
    put(more.letters, "Letters: " .. (bold and outline and "Both" or bold and "Bold" or outline and "Outline" or "Normal"))
end
local function setFrame(i) C.frame = i put(more.frame, "Frame: " .. BOARDS[i][1]) end
local function setThick(n) thick = n put(thickB, n == 0 and "Thick: Relief" or "Thick: " .. n) end
local function setBG(v) dropBG = v put(bgB, v and "BG: Remove" or "BG: Keep") end

local okS, saved = pcall(function() return S.HttpService:JSONDecode(readfile(SETTINGS)) end)
if not okS or type(saved) ~= "table" then saved = {} end
setSize(type(saved.size) == "number" and saved.size or 16)
setSpeed(speeds[saved.speed] and saved.speed or 2)
setUp(saved.up == true)
setDetail(DETAIL[saved.detail] and saved.detail or 2)
setBG(saved.bg == true)
guard = saved.guard == true
guardB.BackgroundColor3 = guard and ACCENT or PANEL
do -- More tab
    turkish = saved.turkish
    if turkish == nil then -- never chosen: follow Roblox
        pcall(function() turkish = S.LocalizationService.RobloxLocaleId:sub(1, 2) == "tr" or S.LocalizationService.SystemLocaleId:sub(1, 2) == "tr" end)
    end
    turkish = turkish == true
    setLanguage(turkish)
    more.language.Activated:Connect(function()
        turkish = not turkish
        setLanguage(turkish)
        save()
    end)
    for key, v in { sound = { "sound", "Sound: ", more.sound }, back = { "goBack", "Go back: ", more.back }, credit = { "announce", "Chat: ", more.credit } } do
        if saved[key] ~= nil then C[v[1]] = saved[key] == true end
        local function label() put(v[3], v[2] .. (C[v[1]] and "On" or "Off")) end
        label()
        v[3].Activated:Connect(function()
            C[v[1]] = not C[v[1]]
            label()
            save()
        end)
    end

    C.reply = type(saved.reply) == "string" and saved.reply or ""
    more.reply.Text = C.reply
    more.reply.FocusLost:Connect(function()
        local text = more.reply.Text:gsub("%c", " "):match("^%s*(.-)%s*$")
        while #text > 150 do text = text:sub(1, (utf8.offset(text, -1) or #text) - 1) end -- Roblox cuts off long messages
        C.reply, more.reply.Text = text, text
        save()
        if busy then return end
        st(text == "" and "The normal answer is back: Aye mate! Why you %command% me!" or "Answer saved. %user% becomes the player who did it and %command% what they did.", GOOD)
    end)

    -- builds the same small thing at every speed and keeps the fastest
    more.test.Activated:Connect(function()
        if busy then return st("Wait for the current job, or press Stop.", WARN) end
        local b = groundCFrame(12, 12)
        if not b then return st("Your character isn't loaded yet.", BAD) end
        local g = { list = {}, W = 12, H = 1, D = 12 }
        for cx = 0, 8, 4 do for cz = 0, 8, 4 do -- 4x4 tiles of 6 blocks, like a picture: big and small ones
            for i, k in { { 0, 0, 3, 2 }, { 3, 0, 1, 2 }, { 0, 2, 2, 1 }, { 2, 2, 2, 2 }, { 0, 3, 1, 1 }, { 1, 3, 1, 1 } } do
                for _, v in { cx + k[1], 0, cz + k[2], k[3], 1, k[4], ({ 0xE63232, 0xFFD732, 0x3CBE50, 0x3278FF, 0xAA46E6, 0x282828 })[i] } do table.insert(g.list, v) end
            end
        end end
        local folder = workspace:FindFirstChild("Bricks")
        for _, o in folder and folder:GetDescendants() or {} do
            if o:IsA("BasePart") then
                local d, half = o.Position - b.Position, o.Size / 2
                if math.abs(d.X) < 7 + half.X and math.abs(d.Z) < 7 + half.Z and math.abs(d.Y) < 2 + half.Y then return st("There are blocks here. Walk to an empty flat spot and try again.", WARN) end
            end
        end
        local before = speed
        job(function()
            local order, best, lines, why = { 2, 4, 2, 3 }, {}, {}, nil -- Normal first once, to find out what the server allows
            local ok, err = pcall(function()
                for n, i in order do
                    setSpeed(i)
                    local function status(text, part) progress(("Speed test %d of %d (%s): %s"):format(n, #order, speeds[i][1], text), part) end
                    status("Starting...")
                    local mine, began = {}, os.clock()
                    local _, failed, reason = runBuild(savedBlocks(g, b), status, mine)
                    local took = os.clock() - began
                    table.insert(lines, ("[BluePrint] test %s: %s%s"):format(speeds[i][1], report, reason and ", problem: " .. reason or ""))
                    local halted = stop
                    stop = false -- clean up, also after Stop
                    runRemove(mine, status)
                    stop = halted
                    if stop then return end
                    if failed == 0 then best[i] = math.min(best[i] or math.huge, took) else why = reason end
                end
            end)
            goBack()
            setSpeed(before)
            if not ok then error(err, 0) end
            if stop then return st("Speed test stopped.", WARN) end
            print(table.concat(lines, "\n"))
            pcall(function() setclipboard(table.concat(lines, "\n")) end)
            local pick
            for _, i in { 2, 3, 4 } do -- another speed has to be clearly faster than Normal
                if best[i] and (not pick or best[i] < best[pick] * 0.9) then pick = i end
            end
            if not pick then return st("None of the speeds worked: " .. (why or "unknown."), BAD) end
            setSpeed(pick)
            save()
            rememberServer()
            chime()
            local times = {}
            for _, i in { 4, 2, 3 } do table.insert(times, best[i] and ("%s %.1fs"):format(speeds[i][1], best[i]) or speeds[i][1] .. " failed") end
            st(("Fastest here: %s. (%s) It's switched on now. Report copied."):format(speeds[pick][1], table.concat(times, ", ")), GOOD)
        end)
    end)
end
setStyle(STYLES[saved.style] and saved.style or 1)
setBoard(BOARDS[saved.board] and saved.board or 1)
setLetters(saved.bold == true, saved.outline == true)
setFrame(BOARDS[saved.frame] and saved.frame or 1)
setThick(type(saved.thick) == "number" and math.clamp(math.round(saved.thick), 0, 8) or 1)

for n, b in sizes do
    b.Activated:Connect(function() setSize(n) save() end)
end
sizeBox.FocusLost:Connect(function()
    local n = tonumber(sizeBox.Text:match("%d+") or "")
    setSize(n or size)
    save()
    if n then st(("Size set to %d (8 to 128, even numbers)."):format(size)) end
end)

-- Detail and BG change the preview right away, no new import needed
local function relook()
    save()
    if not lastRaw or not model then return end
    busy = true
    local ok, info, note = pcall(show)
    busy = false
    if not ok then return st("Error: " .. tostring(info), BAD) end
    st(("%s %sPress Auto Build."):format(info, note and note .. " " or ""), note and WARN or GOOD)
end
detailB.Activated:Connect(function()
    if busy then return end
    setDetail(detail % #DETAIL + 1)
    relook()
end)
more.frame.Activated:Connect(function()
    if busy then return end
    setFrame(C.frame % #BOARDS + 1)
    save()
    relook()
end)
styleB.Activated:Connect(function()
    if busy then return end
    setStyle(style % #STYLES + 1)
    relook()
end)
-- the same thing in the same place, after Thick, Mirror or the number of copies changed
local function redraw()
    if not model or not lastGrid then return end
    guarded(function()
        local blocks = makeBlocks(lastGrid, curN, lastBase)
        clear()
        preview(blocks, lastBase)
        st(("%d blocks, about %s. Press Auto Build."):format(#blocks, clockText(estimate(blocks))), GOOD)
    end)
end
mirrorB.Activated:Connect(function()
    if busy then return end
    mirrored = not mirrored
    mirrorB.BackgroundColor3 = mirrored and ACCENT or PANEL
    redraw()
end)
copiesB.Activated:Connect(function()
    if busy then return end
    copies = ({ [1] = 2, [2] = 3, [3] = 5, [5] = 10 })[copies] or 1
    put(copiesB, "x" .. copies)
    copiesB.BackgroundColor3 = copies > 1 and ACCENT or PANEL
    redraw()
end)
boardB.Activated:Connect(function()
    if busy then return end
    setBoard(board % #BOARDS + 1)
    save()
    if model and lastGrid and lastGrid.text then importText(lastBase) end
end)
more.letters.Activated:Connect(function() -- normal, bold, outline, both
    if busy then return end
    local n = ((C.bold and 1 or 0) + (C.outline and 2 or 0) + 1) % 4
    setLetters(n % 2 == 1, n >= 2)
    save()
    if model and lastGrid and lastGrid.text then importText(lastBase) end
end)
thickB.Activated:Connect(function()
    if busy then return end
    setThick(thick == 0 and 1 or thick >= 8 and 0 or thick * 2) -- 1, 2, 4, 8, relief
    if lastRaw and lastGrid and (lastGrid.image or lastGrid.relief) then return relook() end
    save()
    if model and lastGrid and lastGrid.text then redraw() end
end)
bgB.Activated:Connect(function()
    if busy then return end
    setBG(not dropBG)
    relook()
end)

dirB.Activated:Connect(function()
    if busy then return end
    setUp(not upright)
    save()
    clear()
    lastRaw, lastGrid, lastBase = nil, nil, nil
    st("Direction changed. Press Import again.")
end)

importB.Activated:Connect(function() if tab == "Text" then importText(nil) else import() end end)
autoB.Activated:Connect(auto)
stopB.Activated:Connect(halt)
undoB.Activated:Connect(undo)
guardB.Activated:Connect(function()
    guard = not guard
    guardB.BackgroundColor3 = guard and ACCENT or PANEL
    save()
    if busy or guard and patrol.start() then return end
    st(guard and "Guard on: after Auto Build the build is watched until you press Stop. It's repaired, and what others add is deleted." or "Guard off.")
end)
wipeB.Activated:Connect(wipe)

moveB.Activated:Connect(function()
    if busy then return end
    if not model then return st("Nothing placed yet.", WARN) end
    local b = groundCFrame(curN, lastGrid and lastGrid.D)
    if b then
        model:PivotTo(b)
        lastBase = b
        st("Moved in front of you (snapped to studs).", GOOD)
    end
end)

local function shift(change)
    if busy then return end
    if not model or not lastBase then return st("Import something first.", WARN) end
    lastBase = change(lastBase)
    model:PivotTo(lastBase)
end
rotateB.Activated:Connect(function() shift(function(b) return b * CFrame.Angles(0, math.pi / 2, 0) end) end)
upB.Activated:Connect(function() shift(function(b) return b + Vector3.new(0, 1, 0) end) end)
downB.Activated:Connect(function() shift(function(b) return b - Vector3.new(0, 1, 0) end) end)

-- one stud left / right / away / near, seen from the camera
local function slide(side, ahead)
    shift(function(b)
        local cam = workspace.CurrentCamera
        local l = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
        local f = math.abs(l.X) > math.abs(l.Z) and Vector3.new(l.X > 0 and 1 or -1, 0, 0) or Vector3.new(0, 0, l.Z > 0 and 1 or -1)
        return b + f * ahead + Vector3.new(-f.Z, 0, f.X) * side
    end)
end
leftB.Activated:Connect(function() slide(-1, 0) end)
rightB.Activated:Connect(function() slide(1, 0) end)
farB.Activated:Connect(function() slide(0, 1) end)
nearB.Activated:Connect(function() slide(0, -1) end)

local keyConn = S.UserInputService.InputBegan:Connect(function(i, typing)
    if not typing and i.KeyCode == Enum.KeyCode.RightShift then gui.Enabled = not gui.Enabled end
end)

speedB.Activated:Connect(function()
    setSpeed(speed % #speeds + 1)
    save()
    if busy then return end
    if C.mode == "Turbo" then
        st("Turbo sends up to 1000 actions per second. Some games may kick you for that, so try it on something small first.", WARN)
    elseif speed == 1 then
        st("Ready. Import first, then Auto Build.")
    end
end)

clearB.Activated:Connect(function()
    if busy then return end
    clear()
    lastRaw, lastGrid, lastBase = nil, nil, nil
    st("Cleared.")
end)

closeB.Activated:Connect(function()
    halt()
    clear()
    gui:Destroy()
end)

-- chat (a function of its own, because Luau allows 200 local variables per function)
task.spawn(function()
local chatConns = {}
local function plain(text) return (tostring(text):lower():gsub("[^%w]", "")) end
-- is this you? The start of your username or display name is enough, like in admin commands
local function isMe(who)
    who = plain(who)
    for _, name in { plain(LP.Name), plain(LP.DisplayName) } do
        if #name > 0 and (who == name or #who >= 3 and name:sub(1, #who) == who) then return true end
    end
    return false
end

-- say "glitch" and your own name (or "glitch me") to stop and go back to where you started. Other players can't trigger it
local returning = false
local function goHome()
    if returning then return end
    returning = true
    task.spawn(function()
        if busy then
            halt()
            local deadline = os.clock() + 10
            while busy and os.clock() < deadline do task.wait(0.1) end
        end
        local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
        if hrp and home then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.CFrame = home
            st("Went back to your spot.", GOOD)
        end
        returning = false
    end)
end

-- answers when somebody uses an admin command on you
local COMMANDS = { clearinventory = "clearinv", clrinv = "clearinv", unalive = "kill" } -- other names for the same
for word in string.gmatch("clearinv glitch kill loopkill jail cage freeze ice fling punish explode nuke smite blind burn fire ragdoll trip stun slap spin sit mute shrink", "%a+") do COMMANDS[word] = word end
local quiet = 0 -- no answers before this time, so it never spams
local function complain(command, who)
    if not C.announce or os.clock() < quiet then return end
    quiet = os.clock() + 10
    local text = C.reply ~= "" and C.reply or "Aye mate! Why you %command% me!"
    local words = { command = command, user = who or "mate" }
    task.delay(0.7, say, (text:gsub("%%(%a+)%%", words)))
end

local function heard(text, own, name)
    text = tostring(text)
    if own then
        local who = plain(text):match("^glitch(.+)$")
        if who and (who == "me" or isMe(who)) then goHome() end
    end
    local sign, word, who = text:match("^%s*(%p*)(%a+)%s+(%S+)%s*$") -- ;clearinv name  or  clearinv name1,name2
    local command = word and COMMANDS[word:lower()]
    if not command or sign == "" and command ~= "clearinv" then return end -- without a sign in front, "kill bob" is just talking
    for one in who:gmatch("[^,]+") do
        local all = one:lower() == "all" or one:lower() == "everyone" or one:lower() == "others" and not own
        if all or isMe(one) or own and one:lower() == "me" then
            if own then quiet = os.clock() + 10 else complain(command, name) end -- you did it yourself
            return
        end
    end
end

if S.TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
    table.insert(chatConns, S.TextChatService.MessageReceived:Connect(function(m)
        local from = m.TextSource
        if not from then return end
        local player = S.Players:GetPlayerByUserId(from.UserId)
        heard(m.Text, from.UserId == LP.UserId, player and player.DisplayName)
    end))
else
    local function listen(player)
        table.insert(chatConns, player.Chatted:Connect(function(text) heard(text, player == LP, player.DisplayName) end))
    end
    for _, player in S.Players:GetPlayers() do listen(player) end
    table.insert(chatConns, S.Players.PlayerAdded:Connect(listen))
end

-- commands don't always show up in the chat: all your tools gone at once while you are alive means the same
local function toolCount()
    local ch, n = LP.Character, 0
    local human = ch and ch:FindFirstChildOfClass("Humanoid")
    if not human or human.Health <= 0 then return nil end
    for _, place in { ch, LP:FindFirstChild("Backpack") } do
        for _, t in place:GetChildren() do
            if t:IsA("Tool") then n += 1 end
        end
    end
    return n, ch
end
task.spawn(function()
    local had, body = toolCount()
    while gui.Parent do
        task.wait(1)
        local n, ch = toolCount()
        if n == 0 and had and had >= 3 and ch == body then
            task.wait(1) -- a new character gets its tools a moment later, so look twice
            n, ch = toolCount()
            if n == 0 and ch == body and gui.Parent then
                complain("clearinv")
                if not busy then st("Your tools were cleared. Get them back, then Auto Build continues where it was.", WARN) end
            end
        end
        had, body = n, ch
    end
end)
gui.Destroying:Connect(function()
    for _, c in chatConns do c:Disconnect() end
end)
end)
gui.Destroying:Connect(function()
    halt()
    dragConn:Disconnect()
    keyConn:Disconnect()
end)

if C.announce then task.delay(1, say, "Blue Print script made by MuZo") end
end
