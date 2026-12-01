if getgenv().VoidHubGame then pcall(getgenv().VoidHubGame.Unload) end

local Players = game:GetService("Players")
local RepStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local VirtualUser = game:GetService("VirtualUser")
local Workspace = game:GetService("Workspace")

local lastFire = {}
local function safeFireServer(remote, ...)
    local now = tick()
    if now - (lastFire[remote] or 0) < 0.12 then
        task.wait(0.12 - (now - (lastFire[remote] or 0)))
    end
    lastFire[remote] = tick()
    remote:FireServer(...)
end

local Hub = { Running = true, Conns = {}, Log = {} }
getgenv().VoidHubGame = Hub

local function conn(c) table.insert(Hub.Conns, c) return c end
local function log(s)
    table.insert(Hub.Log, 1, os.date("%X ") .. s)
    if #Hub.Log > 60 then table.remove(Hub.Log) end
end

conn(LocalPlayer.Idled:Connect(function() VirtualUser:CaptureController() VirtualUser:ClickButton2(Vector2.new()) end))

local Net = RepStorage.Packages.Networking
local function RF(name) return Net:FindFirstChild("RF/" .. name) end
local function RE(name) return Net:FindFirstChild("RE/" .. name) end
local ok_es, EggState = pcall(require, RepStorage:FindFirstChild("EggState", true))
if not ok_es then EggState = nil end

local function getChar() return LocalPlayer.Character end
local function getHRP() local c = getChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum2() local c = getChar() return c and c:FindFirstChildOfClass("Humanoid") end

local function tween(hrp, pos, speed)
    if not hrp then return end
    local dist = (hrp.Position - pos).Magnitude
    local t = TweenService:Create(hrp, TweenInfo.new(dist / math.max(speed or 60, 1), Enum.EasingStyle.Linear), {CFrame = CFrame.new(pos)})
    t:Play() t.Completed:Wait()
end

local RARITIES = {"Common","Uncommon","Rare","Epic","Legendary","Mythical","Divine","Eternal","Enchanted","Xenorath"}
local RARITY_RANK = {}
for i = 1, #RARITIES do RARITY_RANK[RARITIES[i]] = i end
local function getRarityRank(str)
    if not str then return 0 end
    for r, rank in pairs(RARITY_RANK) do if str:find(r) then return rank end end
    return 0
end

local WAYPOINTS = {
    Base=Vector3.new(465,68,-364), PetArea=Vector3.new(428,68,-364),
    Treadmill=Vector3.new(502,68,-375), Lobby=Vector3.new(513,68,-363),
    SellPad=Vector3.new(532,68,-425), GameZone=Vector3.new(600,68,-364),
    Zone1=Vector3.new(700,68,-364), Zone2=Vector3.new(900,68,-364),
    Zone3=Vector3.new(1100,68,-364), Zone4=Vector3.new(1300,68,-364),
    Zone5=Vector3.new(1500,68,-364), Zone6=Vector3.new(1752,68,-364),
}

-- VoidHub UI library (confirmed: CreateGroupbox, CreateInput, CreateToggle,
-- CreateButton, CreateSlider, CreateDropdown, CreateLabel all verified live)
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/voidhub9-dotcom/VoidHub-UI/main/Source.lua"))()
assert(Library, "[VoidHub] UI library failed to load")

local Window = Library:CreateVoidHubWindow({
    Name = "VoidHub", Title = "VoidHub",
    ToggleUIKeybind = "RightControl",
    ConfigurationSaving = { Enabled = true, FolderName = "VoidHub_StealAnEgg" },
})
Hub.Window = Window
local function F(flag) local f = Window.Flags and Window.Flags[flag] return f and f.Value end

local TabSteal   = Window:CreateTab("Steal",   "rbxassetid://7733715400")
local TabEggs    = Window:CreateTab("Eggs",    "rbxassetid://7733715400")
local TabPets    = Window:CreateTab("Pets",    "rbxassetid://7733715400")
local TabESP     = Window:CreateTab("ESP",     "rbxassetid://7733715400")
local TabMove    = Window:CreateTab("Movement","rbxassetid://7733715400")
local TabEvents  = Window:CreateTab("Events",  "rbxassetid://7733715400")
local TabServer  = Window:CreateTab("Server",  "rbxassetid://7733715400")
local TabWebhook = Window:CreateTab("Webhooks","rbxassetid://7733715400")
local TabSettings= Window:CreateTab("Settings","rbxassetid://7733715400")

-- ── STEAL tab ────────────────────────────────────────────────────────────────
do
    local gb = TabSteal:CreateGroupbox("Filters")
    gb:CreateDropdown({ Name="Rarity Filter", Flag="StealRarityFilter",
        Options={"All","Common","Uncommon","Rare","Epic","Legendary","Mythical","Divine","Eternal","Enchanted","Xenorath"}, Default="All" })
    gb:CreateDropdown({ Name="Target Mode", Flag="StealTargetMode",
        Options={"Rarest","Nearest","Biggest"}, Default="Rarest" })
    local gb2 = TabSteal:CreateGroupbox("Auto Steal")
    gb2:CreateToggle({ Name="Auto Steal",    Flag="AutoSteal",      Default=false })
    gb2:CreateToggle({ Name="Big Eggs Only", Flag="StealBigOnly",   Default=false })
    gb2:CreateSlider({ Name="Min Scale",     Flag="StealMinScale",  Min=1,  Max=10,  Default=2  })
    gb2:CreateSlider({ Name="Steal Speed",   Flag="StealSpeed",     Min=20, Max=200, Default=60 })
    gb2:CreateToggle({ Name="Auto Return Egg", Flag="AutoReturnEgg", Default=true })
    gb2:CreateButton({ Name="Drop Held Egg", Callback=function()
        if EggState then pcall(function() EggState.DropFieldEgg("manual") end) end
        log("Dropped egg")
    end })
    gb2:CreateLabel({ Name="Status: Idle", Flag="StealStatusText" })
end

-- ── EGGS tab ─────────────────────────────────────────────────────────────────
do
    local gb = TabEggs:CreateGroupbox("Auto Hatch")
    gb:CreateToggle({ Name="Auto Hatch Ready Eggs", Flag="AutoHatchReady", Default=false })
    local gb2 = TabEggs:CreateGroupbox("Offline Earnings")
    gb2:CreateToggle({ Name="Auto Claim Offline", Flag="AutoClaimOffline", Default=true })
    gb2:CreateButton({ Name="Claim Now", Callback=function()
        local rf = RF("AwayEarnings/AskCollect")
        if rf then pcall(function() rf:InvokeServer() end) log("Claimed offline") end
    end })
end

-- ── PETS tab ──────────────────────────────────────────────────────────────────
do
    local gb = TabPets:CreateGroupbox("Auto Fuse")
    gb:CreateToggle({ Name="Auto Fuse",         Flag="AutoFuse",     Default=false })
    gb:CreateSlider({ Name="Fuse Interval (s)", Flag="FuseInterval", Min=5, Max=120, Default=15 })
    local gb2 = TabPets:CreateGroupbox("Auto Sell Pets")
    gb2:CreateToggle({ Name="Auto Sell Pets",    Flag="AutoSellPets",    Default=false })
    gb2:CreateDropdown({ Name="Sell Rarity <=", Flag="SellPetRarity",
        Options={"Common","Uncommon","Rare","Epic","Legendary"}, Default="Common" })
    gb2:CreateToggle({ Name="Never Sell Mutated", Flag="NeverSellMutated", Default=true })
end

-- ── ESP tab ───────────────────────────────────────────────────────────────────
local ESPDrawings = {}
local function clearESP()
    for _, d in pairs(ESPDrawings) do if d.Remove then d:Remove() end end
    ESPDrawings = {}
end
do
    local gb = TabESP:CreateGroupbox("Egg ESP")
    gb:CreateToggle({ Name="World Egg ESP",  Flag="ESPWorldEgg",    Default=false })
    gb:CreateToggle({ Name="Show Rarity",    Flag="ESPShowRarity",  Default=true  })
    gb:CreateToggle({ Name="Show Distance",  Flag="ESPShowDistance",Default=true  })
    local gb2 = TabESP:CreateGroupbox("Players")
    gb2:CreateToggle({ Name="Player ESP",      Flag="ESPPlayer",    Default=false })
    gb2:CreateSlider({ Name="Render Distance", Flag="ESPRenderDist",Min=100, Max=3000, Default=1000 })
end

-- ── MOVEMENT tab ──────────────────────────────────────────────────────────────
do
    local gb = TabMove:CreateGroupbox("Character")
    gb:CreateToggle({ Name="Walk Speed Override", Flag="MovWalkSpeed",   Default=false })
    gb:CreateSlider({ Name="Walk Speed",          Flag="MovWalkSpeedVal",Min=16,  Max=300, Default=32  })
    gb:CreateToggle({ Name="Jump Power Override", Flag="MovJumpPower",   Default=false })
    gb:CreateSlider({ Name="Jump Power",          Flag="MovJumpPowerVal",Min=50,  Max=500, Default=100 })
    gb:CreateToggle({ Name="Infinite Jump", Flag="InfiniteJump", Default=false })
    gb:CreateToggle({ Name="NoClip",        Flag="NoClip",       Default=false })
    gb:CreateToggle({ Name="Fly",           Flag="FlyEnabled",   Default=false })
    gb:CreateSlider({ Name="Fly Speed",     Flag="FlySpeed",     Min=10, Max=300, Default=60 })
    local gb2 = TabMove:CreateGroupbox("Waypoints")
    for name, pos in pairs(WAYPOINTS) do
        local n, p = name, pos
        gb2:CreateButton({ Name="TP: "..n, Callback=function()
            local h = getHRP() if h then h.CFrame = CFrame.new(p) end log("TP "..n)
        end })
    end
end

-- ── EVENTS tab (Arctic Tundra) ────────────────────────────────────────────────
do
    local gb = TabEvents:CreateGroupbox("Arctic Tundra")
    gb:CreateToggle({ Name="Auto Fight Dragon",     Flag="AutoFightDragon",  Default=false })
    gb:CreateToggle({ Name="Auto Forge",            Flag="AutoForge",        Default=false })
    gb:CreateToggle({ Name="Auto Trade Snowflakes", Flag="AutoTradeSnow",    Default=false })
    gb:CreateToggle({ Name="Auto Frozen Crossing",  Flag="AutoFrozenCrossing",Default=false })
    gb:CreateButton({ Name="Forge Now", Callback=function()
        local rf = RF("TundraBoss/Forge")
        if rf then
            local ok, r = pcall(function() return rf:InvokeServer() end)
            log(ok and "Forge: "..tostring(r) or "Forge fail")
        end
    end })
end

-- ── SERVER tab ────────────────────────────────────────────────────────────────
do
    local gb = TabServer:CreateGroupbox("Server Hop")
    gb:CreateToggle({ Name="Auto Server Hop (Timed)", Flag="AutoHop",       Default=false })
    gb:CreateSlider({ Name="Hop Every (min)",         Flag="HopThreshold",  Min=1, Max=60, Default=5 })
    gb:CreateButton({ Name="Hop Now", Callback=function()
        pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer) end)
        log("Hopping...")
    end })
    gb:CreateButton({ Name="Copy Join Script", Callback=function()
        if setclipboard then
            setclipboard(('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s")'):format(game.PlaceId, game.JobId))
            log("Join script copied")
        end
    end })
end

-- ── WEBHOOKS tab ──────────────────────────────────────────────────────────────
do
    local gb = TabWebhook:CreateGroupbox("Discord Webhooks")
    gb:CreateToggle({ Name="Webhooks Enabled",   Flag="WebhookEnabled",  Default=false })
    gb:CreateInput({ Name="Webhook URL",         Flag="WebhookURL",      Default="",
        PlaceholderText="https://discord.com/api/webhooks/..." })
    gb:CreateInput({ Name="Ping ID",             Flag="WebhookPingID",   Default="",
        PlaceholderText="123456789" })
    gb:CreateSlider({ Name="Summary Interval (min)", Flag="WebhookInterval", Min=1, Max=60, Default=10 })
    gb:CreateButton({ Name="Send Summary Now", Callback=function()
        if not F("WebhookEnabled") then return end
        local url = F("WebhookURL") or "" if url == "" then return end
        local ping = F("WebhookPingID") or ""
        local pingStr = ping ~= "" and ("<@"..ping.."> ") or ""
        local ls = LocalPlayer:FindFirstChild("leaderstats")
        local ms = ls and ls:FindFirstChild("Money/s") and ls["Money/s"].Value or "?"
        local body = HttpService:JSONEncode({ content = pingStr.."**VoidHub** | Money/s: "..tostring(ms) })
        pcall(function() game:HttpPost(url, body, false, "application/json") end)
        log("Summary sent")
    end })
end

-- ── SETTINGS tab ──────────────────────────────────────────────────────────────
do
    local gb = TabSettings:CreateGroupbox("General")
    gb:CreateToggle({ Name="Anti-AFK",  Flag="AntiAFK",  Default=true  })
    gb:CreateToggle({ Name="FPS Boost", Flag="FPSBoost", Default=false })
    gb:CreateButton({ Name="Panic Stop", Callback=function()
        Hub.Running = false Hub.PanicStop = true log("PANIC STOP")
    end })
    gb:CreateButton({ Name="Unload", Callback=function() Hub.Unload() end })
end

-- ── AUTO STEAL logic ──────────────────────────────────────────────────────────
local stealCount = 0
local lastSteal = 0

local function doAutoSteal()
    if not F("AutoSteal") or not EggState then return end
    if tick() - lastSteal < 1.5 then return end
    local carryState = EggState.ReadCarryState()
    if carryState and carryState.IsCarrying then
        if F("AutoReturnEgg") then
            local hrp = getHRP()
            if hrp then
                tween(hrp, WAYPOINTS.Base, F("StealSpeed") or 60)
                task.wait(0.3)
                EggState.DropFieldEgg("delivery")
                stealCount = stealCount + 1
                log("Delivered #"..stealCount)
            end
        end
        lastSteal = tick() return
    end
    local ok, snap = pcall(function() return EggState.ReadFieldEggs() end)
    if not ok or not snap or not snap.Records or #snap.Records == 0 then return end
    local hrp = getHRP() if not hrp then return end
    local best, bestScore = nil, -math.huge
    local rm = F("StealRarityFilter") or "All"
    local tm = F("StealTargetMode") or "Rarest"
    local bo = F("StealBigOnly")
    local ms = F("StealMinScale") or 2
    for _, egg in ipairs(snap.Records) do
        local skip = false
        if egg.State ~= "Field" and egg.State ~= nil then skip = true end
        if not skip and rm ~= "All" and not (egg.AssetCategory or ""):find(rm) then skip = true end
        if not skip and bo and (egg.NestScale or 1) < ms then skip = true end
        if not skip then
            local ep = egg.BottomCFrame and Vector3.new(
                egg.BottomCFrame[1] or 0, egg.BottomCFrame[2] or 0, egg.BottomCFrame[3] or 0)
            if ep then
                local d = (hrp.Position - ep).Magnitude
                local rr = getRarityRank(egg.AssetCategory or "")
                local sc = tm == "Nearest" and -d
                    or tm == "Biggest" and (egg.NestScale or 1)*100 - d
                    or rr*1000 - d
                if sc > bestScore then bestScore = sc best = egg end
            end
        end
    end
    if not best then return end
    local ok2 = pcall(function() EggState.CarryFieldEgg(best.Uid) end)
    if ok2 then log("Carrying: "..(best.AssetCategory or "?")) end
    lastSteal = tick()
end

local lastHatch = 0
local function doAutoHatch()
    if not F("AutoHatchReady") or not EggState then return end
    if tick() - lastHatch < 3 then return end lastHatch = tick()
    local ok, owned = pcall(function() return EggState.ReadOwnedEggs() end)
    if not ok then return end
    for _, pe in pairs(owned or {}) do
        for uid, _ in pairs(pe.Records or {}) do
            if EggState.IsReadyToHatch and EggState.IsReadyToHatch(uid) then
                pcall(function() EggState.BeginHatch(uid) end) task.wait(0.5)
                pcall(function() EggState.FinishHatch(uid) end) log("Hatched "..tostring(uid))
            end
        end
    end
end

local lastFuse2 = 0
local function doAutoFuse()
    if not F("AutoFuse") then return end
    if tick() - lastFuse2 < (F("FuseInterval") or 15) then return end lastFuse2 = tick()
    local b = RF("Fusery/BeginFuse") local c = RF("Fusery/ConfirmBriefing") local f = RF("Fusery/FinishReveal")
    if not b or not c or not f then return end
    local ok, r = pcall(function() return b:InvokeServer() end)
    if ok and r then
        task.wait(0.5) pcall(function() c:InvokeServer() end)
        task.wait(2)   pcall(function() f:InvokeServer() end) log("Fused")
    end
end

local lastSell = 0
local function doAutoSellPets()
    if not F("AutoSellPets") then return end
    if tick() - lastSell < 5 then return end lastSell = tick()
    local rf = RF("PenRoster/AskLiveSnapshot") if not rf then return end
    local ok, snap = pcall(function() return rf:InvokeServer() end) if not ok then return end
    local srf = RF("PenRoster/AskSale") if not srf then return end
    local mr = RARITY_RANK[F("SellPetRarity") or "Common"] or 1
    local nm = F("NeverSellMutated")
    for _, pet in ipairs(snap.Pets or snap or {}) do
        if type(pet) == "table" then
            local doSell = getRarityRank(pet.Rarity or "") <= mr
            if doSell and nm and pet.Mutation and pet.Mutation ~= "" then doSell = false end
            if doSell then pcall(function() srf:InvokeServer(pet.Uid or pet.Id) end) task.wait(0.1) end
        end
    end
end

local lastOff = 0
local function doClaimOffline()
    if not F("AutoClaimOffline") then return end
    if tick() - lastOff < 30 then return end lastOff = tick()
    local rf = RF("AwayEarnings/PendingCheck") if not rf then return end
    local ok, p = pcall(function() return rf:InvokeServer() end)
    if ok and p then
        local c2 = RF("AwayEarnings/AskCollect")
        if c2 then pcall(function() c2:InvokeServer() end) log("Claimed offline") end
    end
end

local lastDragon = 0
local function doFightDragon()
    if not F("AutoFightDragon") then return end
    if tick() - lastDragon < 2 then return end lastDragon = tick()
    local re = RE("TundraBoss/Act") if re then safeFireServer(re, {Action="Attack"}) end
end

local lastForge = 0
local function doAutoForge()
    if not F("AutoForge") then return end
    if tick() - lastForge < 10 then return end lastForge = tick()
    local rf = RF("TundraBoss/Forge") if rf then pcall(function() rf:InvokeServer() end) end
end

local lastSnow = 0
local function doAutoTradeSnow()
    if not F("AutoTradeSnow") then return end
    if tick() - lastSnow < 10 then return end lastSnow = tick()
    local rf = RF("TundraBoss/Exchange") if rf then pcall(function() rf:InvokeServer() end) end
end

local lastCross = 0
local function doFrozenCrossing()
    if not F("AutoFrozenCrossing") then return end
    if tick() - lastCross < 1 then return end lastCross = tick()
    local re = RE("FrozenCrossing/Act") if re then safeFireServer(re) end
end

local lastHop = 0
local function doServerHop()
    if not F("AutoHop") then return end
    if tick() - lastHop < (F("HopThreshold") or 5)*60 then return end lastHop = tick()
    pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer) end)
    log("Hopping...")
end

local noclipConn
local function updateNoclip()
    if F("NoClip") then
        if not noclipConn then
            noclipConn = conn(RunService.Stepped:Connect(function()
                local c = getChar()
                if c then
                    for _, p in ipairs(c:GetDescendants()) do
                        if p:IsA("BasePart") then p.CanCollide = false end
                    end
                end
            end))
        end
    else
        if noclipConn then noclipConn:Disconnect() noclipConn = nil end
    end
end

local flyOn = false local fbv, fbg
local function updateFly()
    local sf = F("FlyEnabled") if sf == flyOn then return end flyOn = sf
    local c = getChar() if not c then return end
    local hrp = c:FindFirstChild("HumanoidRootPart") if not hrp then return end
    if flyOn then
        fbv = Instance.new("BodyVelocity")
        fbv.MaxForce = Vector3.new(1e5,1e5,1e5) fbv.Velocity = Vector3.zero fbv.Parent = hrp
        fbg = Instance.new("BodyGyro")
        fbg.MaxTorque = Vector3.new(1e5,1e5,1e5) fbg.CFrame = hrp.CFrame fbg.Parent = hrp
    else
        if fbv then fbv:Destroy() fbv = nil end
        if fbg then fbg:Destroy() fbg = nil end
    end
end

local function updateFlyMovement()
    if not flyOn or not fbv or not fbg then return end
    local hrp = getHRP() if not hrp then return end
    local spd = F("FlySpeed") or 60
    local cam = Workspace.CurrentCamera
    local dir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cam.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cam.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space)       then dir = dir + Vector3.yAxis end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.yAxis end
    fbv.Velocity = dir.Magnitude > 0 and dir.Unit * spd or Vector3.zero
    fbg.CFrame = cam.CFrame
end

conn(UserInputService.JumpRequest:Connect(function()
    if F("InfiniteJump") then local h = getHum2() if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end end
end))

local espCon
local function updateESP()
    if espCon then espCon:Disconnect() espCon = nil end
    if not F("ESPWorldEgg") and not F("ESPPlayer") then clearESP() return end
    espCon = conn(RunService.RenderStepped:Connect(function()
        clearESP()
        local cam = Workspace.CurrentCamera
        local hrp = getHRP() if not hrp then return end
        local rd = F("ESPRenderDist") or 1000
        if F("ESPWorldEgg") and EggState then
            local ok, snap = pcall(function() return EggState.ReadFieldEggs() end)
            if ok and snap and snap.Records then
                for _, egg in ipairs(snap.Records) do
                    if egg.BottomCFrame then
                        local ep = Vector3.new(
                            egg.BottomCFrame[1] or 0,
                            (egg.BottomCFrame[2] or 0) + 2,
                            egg.BottomCFrame[3] or 0)
                        if (hrp.Position - ep).Magnitude <= rd then
                            local sp, on = cam:WorldToViewportPoint(ep)
                            if on then
                                local lb = Drawing.new("Text")
                                lb.Text = (F("ESPShowRarity") and (egg.AssetCategory or "Egg") or "Egg")
                                    .. (F("ESPShowDistance") and " ["..math.round((hrp.Position-ep).Magnitude).."m]" or "")
                                lb.Size = 14 lb.Color = Color3.fromRGB(0,255,100)
                                lb.Position = Vector2.new(sp.X, sp.Y)
                                lb.Visible = true lb.Outline = true lb.Center = true
                                table.insert(ESPDrawings, lb)
                            end
                        end
                    end
                end
            end
        end
        if F("ESPPlayer") then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr.Character then
                    local oh = plr.Character:FindFirstChild("HumanoidRootPart")
                    if oh and (hrp.Position - oh.Position).Magnitude <= rd then
                        local sp, on = cam:WorldToViewportPoint(oh.Position + Vector3.yAxis*3)
                        if on then
                            local lb = Drawing.new("Text")
                            lb.Text = plr.Name
                                .. (F("ESPShowDistance") and " ["..math.round((hrp.Position-oh.Position).Magnitude).."m]" or "")
                            lb.Size = 14 lb.Color = Color3.fromRGB(255,100,100)
                            lb.Position = Vector2.new(sp.X, sp.Y)
                            lb.Visible = true lb.Outline = true lb.Center = true
                            table.insert(ESPDrawings, lb)
                        end
                    end
                end
            end
        end
    end))
end

local lastESP = 0
local function applySettings()
    local h = getHum2()
    if h then
        if F("MovWalkSpeed") then h.WalkSpeed = F("MovWalkSpeedVal") or 32 end
        if F("MovJumpPower") then h.JumpPower  = F("MovJumpPowerVal") or 100 end
    end
    if F("FPSBoost") then settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end
    updateNoclip() updateFly()
    if tick() - lastESP > 0.5 then lastESP = tick() updateESP() end
end

-- ── Main loop ─────────────────────────────────────────────────────────────────
task.spawn(function()
    while Hub.Running do
        if Hub.PanicStop then break end
        local ok2, err = pcall(function()
            doAutoSteal()       doAutoHatch()      doAutoFuse()
            doAutoSellPets()    doClaimOffline()   doFightDragon()
            doAutoForge()       doAutoTradeSnow()  doFrozenCrossing()
            doServerHop()       applySettings()    updateFlyMovement()
        end)
        if not ok2 then log("err: "..tostring(err)) end
        task.wait(0.1)
    end
end)

function Hub.Unload()
    Hub.Running = false
    clearESP()
    if fbv then fbv:Destroy() end
    if fbg then fbg:Destroy() end
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    pcall(function() Window:Destroy() end)
    getgenv().VoidHubGame = nil
    print("[VoidHub] Unloaded")
end

Window:LoadAutoload()
print("[VoidHub] Loaded OK — toggle: RightControl")
return Hub
