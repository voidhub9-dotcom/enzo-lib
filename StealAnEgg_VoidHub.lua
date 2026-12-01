if getgenv().VoidHubGame then pcall(getgenv().VoidHubGame.Unload) end

if getgenv().__ACB and getgenv().__ACB.armed then
    getgenv().__ACB.disable()
    getgenv().__ACB = nil
end

local cloneref = cloneref or clonereference or function(x) return x end
local Players = cloneref(game:GetService("Players"))
local RepStorage = cloneref(game:GetService("ReplicatedStorage"))
local LocalPlayer = Players.LocalPlayer

local HAS_HOOK_METAMETHOD = type(hookmetamethod) == "function"
local HAS_GETCALLING = type(getcallingscript) == "function"
local HAS_NEWCCLOSURE = type(newcclosure) == "function"
local HAS_GETCONNECTIONS = type(getconnections) == "function"

local function getHumanoid()
    local char = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
    return char:FindFirstChildOfClass("Humanoid")
end

local hum = getHumanoid()
local BASELINE = {
    WalkSpeed = hum and hum.WalkSpeed or 16,
    JumpPower = hum and hum.JumpPower or 50,
    JumpHeight = hum and hum.JumpHeight or 7.2,
}

local REPORT_REMOTE_PATHS = {
    "ReplicatedStorage.Packages.Networking.RE/PeteSpaceRaid/Report",
    "ReplicatedStorage.Packages.Networking.RE/FrozenCrossing/Notify",
    "ReplicatedStorage.Packages.Networking.RE/IdleRescue/SubmitIdleFlag",
    "ReplicatedStorage.Packages.Networking.RE/Alerts/Raise",
    "ReplicatedStorage.AdBoosterRemotes.LogTelemetry",
    "ReplicatedStorage.AdEggBoostRemotes.LogTelemetry",
    "ReplicatedStorage.RVBillboard_Cash_Reward.Remotes.LogTelemetry",
}

local BLOCK_NAME_PATTERNS = { "report", "Report", "flag", "Flag", "alert", "Alert", "cheat", "Cheat", "hack", "Hack", "IdleFlag", "SubmitIdle", "LogTelemetry" }

local function resolvePath(dotPath)
    local obj = game
    for part in dotPath:gmatch("[^%.]+") do
        local child = obj:FindFirstChild(part)
        if not child then return nil end
        obj = child
    end
    return obj
end

local blockedRemoteRefs = {}
for _, path in ipairs(REPORT_REMOTE_PATHS) do
    local obj = resolvePath(path)
    if obj then blockedRemoteRefs[obj] = path end
end

local function isBlockedRemote(remote)
    if blockedRemoteRefs[remote] then return true end
    for _, pat in ipairs(BLOCK_NAME_PATTERNS) do
        if remote.Name:find(pat, 1, true) then return true end
    end
    return false
end

local blockedCount = 0

if HAS_HOOK_METAMETHOD then
    local dummyRE = Instance.new("RemoteEvent")
    local dummyRF = Instance.new("RemoteFunction")
    local dummyPlr = LocalPlayer
    local reMT = getrawmetatable(dummyRE)
    local rfMT = getrawmetatable(dummyRF)
    local plrMT = getrawmetatable(dummyPlr)
    local orig_re_nc = reMT.__namecall
    local orig_rf_nc = rfMT.__namecall
    local orig_plr_nc = plrMT.__namecall

    local new_re_nc = HAS_NEWCCLOSURE and newcclosure(function(self, ...)
        local m = getnamecallmethod()
        if (m == "FireServer" or m == "FireAllClients") and isBlockedRemote(self) then
            blockedCount += 1; return
        end
        return orig_re_nc(self, ...)
    end) or function(self, ...)
        local m = getnamecallmethod()
        if (m == "FireServer" or m == "FireAllClients") and isBlockedRemote(self) then
            blockedCount += 1; return
        end
        return orig_re_nc(self, ...)
    end

    local new_rf_nc = HAS_NEWCCLOSURE and newcclosure(function(self, ...)
        local m = getnamecallmethod()
        if m == "InvokeServer" and isBlockedRemote(self) then
            blockedCount += 1; return nil
        end
        return orig_rf_nc(self, ...)
    end) or function(self, ...)
        local m = getnamecallmethod()
        if m == "InvokeServer" and isBlockedRemote(self) then
            blockedCount += 1; return nil
        end
        return orig_rf_nc(self, ...)
    end

    local new_plr_nc = HAS_NEWCCLOSURE and newcclosure(function(self, ...)
        local m = getnamecallmethod()
        if m == "Kick" and self == LocalPlayer then
            blockedCount += 1; return
        end
        return orig_plr_nc(self, ...)
    end) or function(self, ...)
        local m = getnamecallmethod()
        if m == "Kick" and self == LocalPlayer then
            blockedCount += 1; return
        end
        return orig_plr_nc(self, ...)
    end

    hookmetamethod(dummyRE, "__namecall", new_re_nc)
    hookmetamethod(dummyRF, "__namecall", new_rf_nc)
    hookmetamethod(dummyPlr, "__namecall", new_plr_nc)

    if hum then
        local humMT = getrawmetatable(hum)
        local orig_idx = humMT.__index
        local SPOOFED = { WalkSpeed = true, JumpPower = true, JumpHeight = true }

        local function isACCaller()
            if not HAS_GETCALLING then return false end
            local cs = getcallingscript()
            if not cs then return false end
            local path = cs:GetFullName()
            return path:find("ReplicatedStorage", 1, true) ~= nil or path:find("Players%.roblox", 1, true) ~= nil
        end

        local new_idx = HAS_NEWCCLOSURE and newcclosure(function(self, key)
            if SPOOFED[key] and self:IsA("Humanoid") and isACCaller() then
                return BASELINE[key]
            end
            return orig_idx(self, key)
        end) or function(self, key)
            if SPOOFED[key] and self:IsA("Humanoid") and isACCaller() then
                return BASELINE[key]
            end
            return orig_idx(self, key)
        end

        hookmetamethod(hum, "__index", new_idx)

        LocalPlayer.CharacterAdded:Connect(function(char)
            local newHum = char:WaitForChild("Humanoid", 10)
            if not newHum then return end
            hum = newHum
            BASELINE.WalkSpeed = newHum.WalkSpeed
            BASELINE.JumpPower = newHum.JumpPower
            BASELINE.JumpHeight = newHum.JumpHeight
            hookmetamethod(newHum, "__index", new_idx)
        end)

        if HAS_GETCONNECTIONS then
            local function killACConns(humanoid)
                for _, prop in ipairs({"WalkSpeed", "JumpPower", "JumpHeight"}) do
                    local ok, conns = pcall(getconnections, humanoid:GetPropertyChangedSignal(prop))
                    if ok then
                        for _, c in ipairs(conns) do
                            local srcOk, src = false, nil
                            if c.Function and debug and debug.info then srcOk, src = pcall(debug.info, c.Function, "s") end
                            if srcOk and src and tostring(src):find("ReplicatedStorage", 1, true) then
                                pcall(function() c:Disconnect() end)
                            end
                        end
                    end
                end
            end
            killACConns(hum)
            LocalPlayer.CharacterAdded:Connect(function(char)
                local h = char:WaitForChild("Humanoid", 10)
                if h then killACConns(h) end
            end)
        end
    end

    getgenv().__ACB = {
        armed = true, baseline = BASELINE,
        disable = function()
            pcall(hookmetamethod, dummyRE, "__namecall", orig_re_nc)
            pcall(hookmetamethod, dummyRF, "__namecall", orig_rf_nc)
            pcall(hookmetamethod, dummyPlr, "__namecall", orig_plr_nc)
            getgenv().__ACB = nil
        end
    }
end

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

local RunService = cloneref(game:GetService("RunService"))
local UserInputService = cloneref(game:GetService("UserInputService"))
local TweenService = cloneref(game:GetService("TweenService"))
local HttpService = cloneref(game:GetService("HttpService"))
local VirtualUser = cloneref(game:GetService("VirtualUser"))
local StarterGui = cloneref(game:GetService("StarterGui"))
local Workspace = cloneref(game:GetService("Workspace"))

local function conn(c) table.insert(Hub.Conns, c) return c end
local function log(s)
    table.insert(Hub.Log, 1, os.date("%X ") .. s)
    if #Hub.Log > 60 then table.remove(Hub.Log) end
end

conn(LocalPlayer.Idled:Connect(function() VirtualUser:CaptureController() VirtualUser:ClickButton2(Vector2.new()) end))

local Net = RepStorage.Packages.Networking
local function R(name) return Net:FindFirstChild(name) end
local function RF(name) return Net:FindFirstChild("RF/" .. name) end
local function RE(name) return Net:FindFirstChild("RE/" .. name) end

local EggState = require(RepStorage:FindFirstChild("EggState", true))

local function getChar() return LocalPlayer.Character end
local function getHRP()
    local c = getChar()
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum2()
    local c = getChar()
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function tween(hrp, pos, speed)
    if not hrp then return end
    local dist = (hrp.Position - pos).Magnitude
    local t = TweenService:Create(hrp, TweenInfo.new(dist / math.max(speed or 60, 1), Enum.EasingStyle.Linear), {CFrame = CFrame.new(pos)})
    t:Play()
    t.Completed:Wait()
end

local function teleportTo(pos)
    local hrp = getHRP()
    if hrp then hrp.CFrame = CFrame.new(pos) end
end

local RARITIES = {"Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine", "Eternal", "Enchanted", "Xenorath"}
local RARITY_RANK = {}
for i, r in ipairs(RARITIES) do RARITY_RANK[r] = i end

local function getRarityRank(str)
    if not str then return 0 end
    for r, rank in pairs(RARITY_RANK) do
        if str:find(r) then return rank end
    end
    return 0
end

local WAYPOINTS = {
    Base       = Vector3.new(465, 68, -364),
    PetArea    = Vector3.new(428, 68, -364),
    Treadmill  = Vector3.new(502, 68, -375),
    FuseArea   = Vector3.new(428, 68, -364),
    Lobby      = Vector3.new(513, 68, -363),
    TrailShop  = Vector3.new(531, 68, -307),
    GroupReward = Vector3.new(544, 68, -288),
    SellPad    = Vector3.new(532, 68, -425),
    GameZone   = Vector3.new(600, 68, -364),
    Zone1      = Vector3.new(700, 68, -364),
    Zone2      = Vector3.new(900, 68, -364),
    Zone3      = Vector3.new(1100, 68, -364),
    Zone4      = Vector3.new(1300, 68, -364),
    Zone5      = Vector3.new(1500, 68, -364),
    Zone6      = Vector3.new(1752, 68, -364),
    Zone7      = Vector3.new(2000, 68, -364),
    Zone8      = Vector3.new(2500, 68, -364),
    Zone9      = Vector3.new(3000, 68, -364),
    AdminAbuse = Vector3.new(4010, 68, -364),
}

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/voidhub9-dotcom/VoidHub-UI/main/Source.lua"))()

local Window = Library:CreateVoidHubWindow({
    Name = "VoidHub",
    Title = "VoidHub",
    LoadingTitle = "VoidHub",
    ToggleUIKeybind = "RightControl",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "VoidHub_StealAnEgg",
    },
})
Hub.Window = Window
local function F(flag) local f = Window.Flags[flag] return f and f.Value end

local TabSteal   = Window:CreateTab("Steal",   "rbxassetid://7733715400")
local TabEggs    = Window:CreateTab("Eggs",    "rbxassetid://7733715400")
local TabPets    = Window:CreateTab("Pets",    "rbxassetid://7733715400")
local TabShop    = Window:CreateTab("Shop",    "rbxassetid://7733715400")
local TabESP     = Window:CreateTab("ESP",     "rbxassetid://7733715400")
local TabMove    = Window:CreateTab("Movement","rbxassetid://7733715400")
local TabEvents  = Window:CreateTab("Events",  "rbxassetid://7733715400")
local TabServer  = Window:CreateTab("Server",  "rbxassetid://7733715400")
local TabWebhook = Window:CreateTab("Webhooks","rbxassetid://7733715400")
local TabSettings= Window:CreateTab("Settings","rbxassetid://7733715400")

do
    local gb = TabSteal:CreateGroupBox("Filters")
    gb:CreateDropdown({
        Name = "Zone Filter", Flag = "StealZoneFilter",
        Options = {"All", "Zone1", "Zone2", "Zone3", "Zone4", "Zone5", "Zone6", "Zone7", "Zone8", "Zone9", "AdminAbuse"},
        Default = "All",
    })
    gb:CreateDropdown({
        Name = "Rarity Filter", Flag = "StealRarityFilter",
        Options = {"All", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine", "Eternal", "Enchanted", "Xenorath"},
        Default = "All",
    })
    gb:CreateDropdown({
        Name = "Target Mode", Flag = "StealTargetMode",
        Options = {"Rarest", "Nearest", "Furthest", "Biggest"},
        Default = "Rarest",
    })
    local gb2 = TabSteal:CreateGroupBox("Auto Steal")
    gb2:CreateToggle({ Name = "Auto Steal", Flag = "AutoSteal", Default = false })
    gb2:CreateToggle({ Name = "Steal Big Eggs Only", Flag = "StealBigOnly", Default = false })
    gb2:CreateSlider({ Name = "Min Scale", Flag = "StealMinScale", Min = 1, Max = 10, Default = 2, Suffix = "x" })
    gb2:CreateSlider({ Name = "Steal Speed (studs/s)", Flag = "StealSpeed", Min = 20, Max = 200, Default = 60 })
    gb2:CreateToggle({ Name = "Auto Return Egg", Flag = "AutoReturnEgg", Default = true })
    gb2:CreateToggle({ Name = "Auto Drop Egg", Flag = "AutoDropEgg", Default = false })
    gb2:CreateButton({ Name = "Drop Held Egg Now", Callback = function()
        pcall(function() EggState.DropFieldEgg("manual") end)
        log("Dropped held egg")
    end})
    local statusLabel = gb2:CreateLabel("Status: Idle")
    Hub.StealStatusLabel = statusLabel
end

do
    local gb = TabEggs:CreateGroupBox("Filters")
    gb:CreateDropdown({
        Name = "Rarity Filter", Flag = "EggRarityFilter",
        Options = {"All", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine", "Eternal", "Enchanted", "Xenorath"},
        Default = "All",
    })
    local gb2 = TabEggs:CreateGroupBox("Auto Hatch / Place")
    gb2:CreateToggle({ Name = "Auto Hatch Ready Eggs", Flag = "AutoHatchReady", Default = false })
    gb2:CreateToggle({ Name = "Auto Place Eggs", Flag = "AutoPlaceEggs", Default = false })
    local gb3 = TabEggs:CreateGroupBox("Auto Sell")
    gb3:CreateToggle({ Name = "Auto Sell Eggs", Flag = "AutoSellEggs", Default = false })
    gb3:CreateDropdown({
        Name = "Sell Rarity ≤", Flag = "SellEggRarity",
        Options = {"Common", "Uncommon", "Rare", "Epic", "Legendary"},
        Default = "Common",
    })
    gb3:CreateSlider({ Name = "Sell Interval (s)", Flag = "SellEggInterval", Min = 5, Max = 120, Default = 30 })
    gb3:CreateButton({ Name = "Sell All Now", Callback = function()
        local remote = R("RE/PetSatchel/SellEveryPet")
        if remote then safeFireServer(remote) log("Sold all satchel") end
    end})
end

do
    local gb = TabPets:CreateGroupBox("Auto Equip")
    gb:CreateToggle({ Name = "Auto Equip Best", Flag = "AutoEquipBest", Default = false })
    local gb2 = TabPets:CreateGroupBox("Auto Fuse")
    gb2:CreateToggle({ Name = "Auto Fuse", Flag = "AutoFuse", Default = false })
    gb2:CreateDropdown({
        Name = "Min Rarity to Fuse", Flag = "FuseMinRarity",
        Options = {"Common", "Uncommon", "Rare", "Epic", "Legendary"},
        Default = "Common",
    })
    gb2:CreateToggle({ Name = "Never Fuse Mutated", Flag = "NeverFuseMutated", Default = true })
    gb2:CreateToggle({ Name = "Never Fuse Equipped", Flag = "NeverFuseEquipped", Default = true })
    gb2:CreateDropdown({
        Name = "Group Mode", Flag = "FuseGroupMode",
        Options = {"Highest", "Lowest", "Duplicates"},
        Default = "Duplicates",
    })
    gb2:CreateSlider({ Name = "Max Keep Per Type", Flag = "FuseMaxKeep", Min = 1, Max = 10, Default = 3 })
    gb2:CreateSlider({ Name = "Fuse Interval (s)", Flag = "FuseInterval", Min = 5, Max = 120, Default = 15 })
    gb2:CreateButton({ Name = "Fuse Now", Callback = function()
        Window.Flags["AutoFuse"]:Set(true)
        log("Fuse Now triggered")
    end})
    local gb3 = TabPets:CreateGroupBox("Auto Sell Pets")
    gb3:CreateToggle({ Name = "Auto Sell Pets", Flag = "AutoSellPets", Default = false })
    gb3:CreateDropdown({
        Name = "Sell Rarity ≤", Flag = "SellPetRarity",
        Options = {"Common", "Uncommon", "Rare", "Epic", "Legendary"},
        Default = "Common",
    })
    gb3:CreateToggle({ Name = "Never Sell Mutated", Flag = "NeverSellMutated", Default = true })
    gb3:CreateToggle({ Name = "Never Sell Equipped", Flag = "NeverSellEquipped", Default = true })
    gb3:CreateToggle({ Name = "Auto Reveal", Flag = "AutoReveal", Default = false })
    local gb4 = TabPets:CreateGroupBox("Offline Earnings")
    gb4:CreateToggle({ Name = "Auto Claim Offline Earnings", Flag = "AutoClaimOffline", Default = true })
    gb4:CreateButton({ Name = "Claim Now", Callback = function()
        local rf = RF("AwayEarnings/AskCollect")
        if rf then pcall(function() rf:InvokeServer() end) log("Claimed offline earnings") end
    end})
end

do
    local gb = TabShop:CreateGroupBox("Upgrades")
    gb:CreateToggle({ Name = "Auto Buy Base Upgrades", Flag = "AutoBuyBase", Default = false })
    gb:CreateToggle({ Name = "Auto Buy Treadmill Upgrades", Flag = "AutoBuyTreadmill", Default = false })
    local gb2 = TabShop:CreateGroupBox("Rewards")
    gb2:CreateToggle({ Name = "Auto Claim Group Rewards", Flag = "AutoClaimGroup", Default = false })
    gb2:CreateToggle({ Name = "Auto Claim Index Rewards", Flag = "AutoClaimIndex", Default = false })
    local gb3 = TabShop:CreateGroupBox("Trail")
    gb3:CreateToggle({ Name = "Auto Buy Best Trail", Flag = "AutoBuyTrail", Default = false })
    gb3:CreateToggle({ Name = "Auto Equip Best Trail", Flag = "AutoEquipTrail", Default = false })
    local gb4 = TabShop:CreateGroupBox("Treadmill")
    gb4:CreateToggle({ Name = "Auto Treadmill Training", Flag = "AutoTreadmill", Default = false })
    local gb5 = TabShop:CreateGroupBox("Gear")
    gb5:CreateToggle({ Name = "Auto Equip Best Gear", Flag = "AutoEquipGear", Default = false })
end

local ESPDrawings = {}
local function clearESP()
    for _, d in pairs(ESPDrawings) do
        if d.Remove then d:Remove() end
    end
    ESPDrawings = {}
end

do
    local gb = TabESP:CreateGroupBox("Egg ESP")
    gb:CreateToggle({ Name = "World Egg ESP", Flag = "ESPWorldEgg", Default = false })
    gb:CreateToggle({ Name = "Carried Egg ESP", Flag = "ESPCarriedEgg", Default = false })
    gb:CreateToggle({ Name = "Dropped Egg ESP", Flag = "ESPDroppedEgg", Default = false })
    gb:CreateToggle({ Name = "Show Rarity", Flag = "ESPShowRarity", Default = true })
    gb:CreateToggle({ Name = "Show Distance", Flag = "ESPShowDistance", Default = true })
    gb:CreateToggle({ Name = "Show Owner", Flag = "ESPShowOwner", Default = true })
    local gb2 = TabESP:CreateGroupBox("World ESP")
    gb2:CreateToggle({ Name = "Guard ESP", Flag = "ESPGuard", Default = false })
    gb2:CreateToggle({ Name = "Pet ESP", Flag = "ESPPet", Default = false })
    gb2:CreateToggle({ Name = "Player ESP", Flag = "ESPPlayer", Default = false })
    gb2:CreateToggle({ Name = "Machine ESP", Flag = "ESPMachine", Default = false })
    gb2:CreateToggle({ Name = "Plot ESP", Flag = "ESPPlot", Default = false })
    gb2:CreateToggle({ Name = "Show Guard State", Flag = "ESPGuardState", Default = true })
    gb2:CreateToggle({ Name = "Show Money/s", Flag = "ESPMoneySec", Default = true })
    gb2:CreateSlider({ Name = "Render Distance", Flag = "ESPRenderDist", Min = 100, Max = 3000, Default = 1000 })
end

do
    local gb = TabMove:CreateGroupBox("Character")
    gb:CreateToggle({ Name = "Walk Speed Override", Flag = "MovWalkSpeed", Default = false })
    gb:CreateSlider({ Name = "Walk Speed", Flag = "MovWalkSpeedVal", Min = 16, Max = 300, Default = 32 })
    gb:CreateToggle({ Name = "Jump Power Override", Flag = "MovJumpPower", Default = false })
    gb:CreateSlider({ Name = "Jump Power", Flag = "MovJumpPowerVal", Min = 50, Max = 500, Default = 100 })
    gb:CreateToggle({ Name = "Infinite Jump", Flag = "InfiniteJump", Default = false })
    gb:CreateToggle({ Name = "NoClip", Flag = "NoClip", Default = false })
    gb:CreateToggle({ Name = "Fly", Flag = "FlyEnabled", Default = false })
    gb:CreateSlider({ Name = "Fly Speed", Flag = "FlySpeed", Min = 10, Max = 300, Default = 60 })
    local gb2 = TabMove:CreateGroupBox("Waypoints")
    for name, pos in pairs(WAYPOINTS) do
        local n = name
        local p = pos
        gb2:CreateButton({ Name = "TP: " .. n, Callback = function()
            teleportTo(p)
            log("Teleported to " .. n)
        end})
    end
end

do
    local gb = TabEvents:CreateGroupBox("Arctic Tundra")
    gb:CreateToggle({ Name = "Auto Thaw Gate", Flag = "AutoThawGate", Default = false })
    gb:CreateToggle({ Name = "Auto Farm Frostbound", Flag = "AutoFarmFrost", Default = false })
    gb:CreateDropdown({
        Name = "Frostbound Priority", Flag = "FrostPriority",
        Options = {"Special", "Big", "Small"},
        Default = "Special",
    })
    gb:CreateToggle({ Name = "No Frostbound Damage", Flag = "NoFrostDmg", Default = false })
    gb:CreateToggle({ Name = "Auto Summon Dragon", Flag = "AutoSummonDragon", Default = false })
    gb:CreateToggle({ Name = "Auto Fight Dragon", Flag = "AutoFightDragon", Default = false })
    gb:CreateToggle({ Name = "Auto Forge", Flag = "AutoForge", Default = false })
    gb:CreateToggle({ Name = "Auto Trade Snowflakes", Flag = "AutoTradeSnow", Default = false })
    gb:CreateToggle({ Name = "Auto Claim Dragon Pass", Flag = "AutoDragonPass", Default = false })
    gb:CreateToggle({ Name = "Auto Frozen Crossing", Flag = "AutoFrozenCrossing", Default = false })
    gb:CreateToggle({ Name = "Auto Exit Frontier", Flag = "AutoExitFrontier", Default = false })
    gb:CreateButton({ Name = "Forge Now", Callback = function()
        local rf = RF("TundraBoss/Forge")
        if rf then
            local ok, res = pcall(function() return rf:InvokeServer() end)
            log(ok and "Forge: " .. tostring(res) or "Forge failed")
        end
    end})
    gb:CreateButton({ Name = "Trade Snowflakes Now", Callback = function()
        local rf = RF("TundraBoss/Exchange")
        if rf then
            local ok, res = pcall(function() return rf:InvokeServer() end)
            log(ok and "Exchange: " .. tostring(res) or "Exchange failed")
        end
    end})
    gb:CreateButton({ Name = "Frozen Crossing Act", Callback = function()
        local re = RE("FrozenCrossing/Act")
        if re then safeFireServer(re) log("FrozenCrossing/Act fired") end
    end})
end

do
    local gb = TabServer:CreateGroupBox("Server Hop")
    gb:CreateToggle({ Name = "Auto Server Hop", Flag = "AutoHop", Default = false })
    gb:CreateDropdown({
        Name = "Hop Condition", Flag = "HopCondition",
        Options = {"No Match", "Timed", "Steal Count"},
        Default = "No Match",
    })
    gb:CreateSlider({ Name = "Threshold", Flag = "HopThreshold", Min = 1, Max = 60, Default = 5 })
    gb:CreateToggle({ Name = "Auto Reconnect", Flag = "AutoReconnect", Default = true })
    gb:CreateButton({ Name = "Hop Now", Callback = function()
        local TS = cloneref(game:GetService("TeleportService"))
        pcall(function() TS:Teleport(game.PlaceId, LocalPlayer) end)
        log("Hopping server...")
    end})
    gb:CreateButton({ Name = "Copy Join Script", Callback = function()
        if setclipboard then
            setclipboard(string.format('game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s")', game.PlaceId, game.JobId))
            log("Join script copied")
        end
    end})
end

do
    local gb = TabWebhook:CreateGroupBox("Discord Webhooks")
    gb:CreateToggle({ Name = "Webhooks Enabled", Flag = "WebhookEnabled", Default = false })
    gb:CreateTextbox({ Name = "Webhook URL", Flag = "WebhookURL", Default = "", PlaceholderText = "https://discord.com/api/webhooks/..." })
    gb:CreateTextbox({ Name = "Ping ID", Flag = "WebhookPingID", Default = "", PlaceholderText = "123456789" })
    gb:CreateSlider({ Name = "Summary Interval (min)", Flag = "WebhookInterval", Min = 1, Max = 60, Default = 10 })
    gb:CreateToggle({ Name = "Spawned Egg Reports", Flag = "WebhookEggReports", Default = false })
    gb:CreateDropdown({
        Name = "Min Rarity for Report", Flag = "WebhookEggMinRarity",
        Options = {"Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine"},
        Default = "Legendary",
    })
    gb:CreateToggle({ Name = "Disconnect Alerts", Flag = "WebhookDisconnect", Default = false })
    gb:CreateButton({ Name = "Send Summary Now", Callback = function()
        if not F("WebhookEnabled") then log("Webhooks disabled") return end
        local url = F("WebhookURL")
        if not url or url == "" then log("No webhook URL set") return end
        local ping = F("WebhookPingID") or ""
        local pingStr = ping ~= "" and ("<@" .. ping .. "> ") or ""
        local ls = LocalPlayer:FindFirstChild("leaderstats")
        local moneyS = ls and ls:FindFirstChild("Money/s") and ls["Money/s"].Value or "?"
        local speed = ls and ls:FindFirstChild("Speed") and ls.Speed.Value or "?"
        local body = HttpService:JSONEncode({
            content = pingStr .. "**VoidHub Summary** | Money/s: " .. tostring(moneyS) .. " | Speed: " .. tostring(speed)
        })
        pcall(function()
            game:HttpPost(url, body, false, "application/json")
        end)
        log("Summary sent")
    end})
end

local Priority = { slots = { false, false, false, false }, tasks = { "None", "None", "None", "None" } }
do
    local gb = TabSettings:CreateGroupBox("Priority Tasks")
    local taskOptions = {"None", "Auto Steal", "Auto Hatch", "Auto Fuse", "Auto Sell Pets", "Auto Farm Frostbound", "Auto Fight Dragon", "Auto Forge", "Auto Frozen Crossing", "Auto Server Hop"}
    for i = 1, 4 do
        local idx = i
        gb:CreateDropdown({
            Name = "Priority Slot " .. i, Flag = "PrioritySlot" .. i,
            Options = taskOptions, Default = "None",
        })
    end
    local gb2 = TabSettings:CreateGroupBox("General")
    gb2:CreateToggle({ Name = "Anti-AFK", Flag = "AntiAFK", Default = true })
    gb2:CreateToggle({ Name = "No Gameplay Paused", Flag = "NoGameplayPaused", Default = true })
    gb2:CreateToggle({ Name = "Auto Hide UI", Flag = "AutoHideUI", Default = false })
    gb2:CreateToggle({ Name = "Disable 3D", Flag = "Disable3D", Default = false })
    gb2:CreateToggle({ Name = "Stat Overlay", Flag = "StatOverlay", Default = true })
    gb2:CreateToggle({ Name = "FPS Boost", Flag = "FPSBoost", Default = false })
    gb2:CreateSlider({ Name = "FPS Cap", Flag = "FPSCap", Min = 15, Max = 240, Default = 60 })
    gb2:CreateToggle({ Name = "Auto Delete Own Pets", Flag = "AutoDeletePets", Default = false })
    gb2:CreateButton({ Name = "Export Config", Callback = function()
        if Window.SaveConfig then Window:SaveConfig() end
        log("Config exported")
    end})
    gb2:CreateButton({ Name = "Import Config", Callback = function()
        if Window.LoadConfig then Window:LoadConfig() end
        log("Config imported")
    end})
    gb2:CreateButton({ Name = "Panic Stop", Callback = function()
        Hub.Running = false
        Hub.PanicStop = true
        log("PANIC STOP — all loops halted")
    end})
    gb2:CreateButton({ Name = "Unload", Callback = function()
        Hub.Unload()
    end})
end

local lastSteal = 0
local stealCooldown = 1.5
local stealCount = 0

local function doAutoSteal()
    if not F("AutoSteal") then return end
    if tick() - lastSteal < stealCooldown then return end
    local carryState = EggState.ReadCarryState()
    if carryState.IsCarrying then
        if F("AutoReturnEgg") then
            local hrp = getHRP()
            if hrp then
                tween(hrp, WAYPOINTS.Base, F("StealSpeed") or 60)
                task.wait(0.3)
                EggState.DropFieldEgg("delivery")
                stealCount += 1
                log("Delivered egg #" .. stealCount)
            end
        elseif F("AutoDropEgg") then
            EggState.DropFieldEgg("drop")
        end
        lastSteal = tick()
        return
    end
    local ok, snapshot = pcall(function() return EggState.ReadFieldEggs() end)
    if not ok or not snapshot then return end
    local records = snapshot.Records
    if not records or #records == 0 then return end

    local zoneFilter = F("StealZoneFilter") or "All"
    local rarityFilter = F("StealRarityFilter") or "All"
    local targetMode = F("StealTargetMode") or "Rarest"
    local bigOnly = F("StealBigOnly")
    local minScale = F("StealMinScale") or 2

    local hrp = getHRP()
    if not hrp then return end

    local best = nil
    local bestScore = -math.huge

    for _, egg in ipairs(records) do
        if egg.State == "Field" or egg.State == nil then
            local rarityRank = getRarityRank(egg.AssetCategory or "")
            if rarityFilter ~= "All" and not (egg.AssetCategory or ""):find(rarityFilter) then
                goto continue
            end
            if bigOnly then
                local scale = egg.NestScale or egg.AssetScale or 1
                if scale < minScale then goto continue end
            end
            local eggPos = egg.BottomCFrame and Vector3.new(egg.BottomCFrame[1] or 0, egg.BottomCFrame[2] or 0, egg.BottomCFrame[3] or 0)
            if not eggPos then goto continue end
            local dist = (hrp.Position - eggPos).Magnitude
            local score
            if targetMode == "Rarest" then score = rarityRank * 1000 - dist
            elseif targetMode == "Nearest" then score = -dist
            elseif targetMode == "Furthest" then score = dist
            elseif targetMode == "Biggest" then score = (egg.NestScale or 1) * 100 - dist
            else score = rarityRank * 1000 - dist end
            if score > bestScore then
                bestScore = score
                best = egg
            end
        end
        ::continue::
    end

    if not best then return end

    local ok2, err = pcall(function() EggState.CarryFieldEgg(best.Uid) end)
    if ok2 then
        log("Carrying egg: " .. (best.AssetCategory or "?") .. " uid=" .. tostring(best.Uid))
        if Hub.StealStatusLabel then Hub.StealStatusLabel:Set("Carrying: " .. (best.AssetCategory or "?")) end
    else
        log("Carry failed: " .. tostring(err))
    end
    lastSteal = tick()
end

local lastHatch = 0
local function doAutoHatch()
    if not F("AutoHatchReady") then return end
    if tick() - lastHatch < 3 then return end
    lastHatch = tick()
    local ok, owned = pcall(function() return EggState.ReadOwnedEggs() end)
    if not ok then return end
    local rarityFilter = F("EggRarityFilter") or "All"
    for _, playerEggs in pairs(owned) do
        for uid, record in pairs(playerEggs.Records or {}) do
            local pass = rarityFilter == "All" or (record.AssetCategory and record.AssetCategory:find(rarityFilter))
            if pass then
                if EggState.IsReadyToHatch(uid) then
                    pcall(function() EggState.BeginHatch(uid) end)
                    task.wait(0.5)
                    pcall(function() EggState.FinishHatch(uid) end)
                    log("Hatched egg uid=" .. tostring(uid))
                end
            end
        end
    end
end

local lastEquipBest = 0
local function doAutoEquipBest()
    if not F("AutoEquipBest") then return end
    if tick() - lastEquipBest < 10 then return end
    lastEquipBest = tick()
    local rf = RF("Haul/WearBest")
    if rf then
        pcall(function() rf:InvokeServer() end)
    end
end

local lastFuse = 0
local fuseIntervalSecs = 15
local function doAutoFuse()
    if not F("AutoFuse") then return end
    fuseIntervalSecs = F("FuseInterval") or 15
    if tick() - lastFuse < fuseIntervalSecs then return end
    lastFuse = tick()
    local beginFuse = RF("Fusery/BeginFuse")
    local confirmBrief = RF("Fusery/ConfirmBriefing")
    local finishReveal = RF("Fusery/FinishReveal")
    if not beginFuse or not confirmBrief or not finishReveal then return end
    local ok, result = pcall(function() return beginFuse:InvokeServer() end)
    if ok and result then
        task.wait(0.5)
        pcall(function() confirmBrief:InvokeServer() end)
        task.wait(2)
        pcall(function() finishReveal:InvokeServer() end)
        log("Auto fuse completed")
    end
end

local lastSellPets = 0
local function doAutoSellPets()
    if not F("AutoSellPets") then return end
    if tick() - lastSellPets < 5 then return end
    lastSellPets = tick()
    local rf = RF("PenRoster/AskLiveSnapshot")
    if not rf then return end
    local ok, snapshot = pcall(function() return rf:InvokeServer() end)
    if not ok or not snapshot then return end
    local sellRf = RF("PenRoster/AskSale")
    if not sellRf then return end
    local minRarity = F("SellPetRarity") or "Common"
    local minRank = RARITY_RANK[minRarity] or 1
    local neverMutated = F("NeverSellMutated")
    local neverEquipped = F("NeverSellEquipped")
    for _, pet in ipairs(snapshot.Pets or snapshot or {}) do
        if type(pet) == "table" then
            local petRank = getRarityRank(pet.Rarity or pet.AssetCategory or "")
            if petRank <= minRank then
                if neverMutated and pet.Mutation and pet.Mutation ~= "" then goto skip end
                if neverEquipped and pet.IsEquipped then goto skip end
                pcall(function() sellRf:InvokeServer(pet.Uid or pet.Id) end)
                task.wait(0.1)
                log("Sold pet: " .. tostring(pet.Name or pet.Uid))
            end
        end
        ::skip::
    end
end

local lastReveal = 0
local function doAutoReveal()
    if not F("AutoReveal") then return end
    if tick() - lastReveal < 5 then return end
    lastReveal = tick()
    local rf = RF("Rift/AskFinishReveal")
    if rf then pcall(function() rf:InvokeServer() end) end
    local rf2 = RF("ScrambleTradeIn/AskFinishReveal")
    if rf2 then pcall(function() rf2:InvokeServer() end) end
end

local lastOffline = 0
local function doClaimOffline()
    if not F("AutoClaimOffline") then return end
    if tick() - lastOffline < 30 then return end
    lastOffline = tick()
    local rf = RF("AwayEarnings/PendingCheck")
    if rf then
        local ok, pending = pcall(function() return rf:InvokeServer() end)
        if ok and pending then
            local collect = RF("AwayEarnings/AskCollect")
            if collect then
                pcall(function() collect:InvokeServer() end)
                log("Claimed offline earnings")
            end
        end
    end
end

local lastTrail = 0
local function doAutoTrail()
    if tick() - lastTrail < 30 then return end
    lastTrail = tick()
    if F("AutoEquipTrail") then
        local rf = RF("Trailwear/AskChoose")
        if rf then pcall(function() rf:InvokeServer() end) end
    end
end

local lastTreadmill = 0
local function doAutoTreadmill()
    if not F("AutoBuyTreadmill") then return end
    if tick() - lastTreadmill < 10 then return end
    lastTreadmill = tick()
    local rf = RF("Treadmill/AskTierRaise")
    if rf then
        local ok, res = pcall(function() return rf:InvokeServer() end)
        if ok then log("Treadmill tier raise: " .. tostring(res)) end
    end
end

local lastGroup = 0
local function doClaimGroup()
    if not F("AutoClaimGroup") then return end
    if tick() - lastGroup < 15 then return end
    lastGroup = tick()
    local rf = RF("GroupPerk/RedeemPerk")
    if rf then
        pcall(function() rf:InvokeServer() end)
        log("Claimed group perk")
    end
end

local lastIndex = 0
local function doClaimIndex()
    if not F("AutoClaimIndex") then return end
    if tick() - lastIndex < 15 then return end
    lastIndex = tick()
    local rf = RF("BossMastery/AskClaimMilestone")
    if rf then
        for i = 1, 20 do
            local ok, res = pcall(function() return rf:InvokeServer(i) end)
            if not ok or not res then break end
            task.wait(0.2)
        end
    end
end

local lastDragon = 0
local function doFightDragon()
    if not F("AutoFightDragon") then return end
    if tick() - lastDragon < 2 then return end
    lastDragon = tick()
    local re = RE("TundraBoss/Act")
    if re then
        safeFireServer(re, {Action = "Attack"})
    end
end

local lastForge = 0
local function doAutoForge()
    if not F("AutoForge") then return end
    if tick() - lastForge < 10 then return end
    lastForge = tick()
    local rf = RF("TundraBoss/Forge")
    if rf then
        pcall(function() rf:InvokeServer() end)
        log("Auto forge fired")
    end
end

local lastSnow = 0
local function doAutoTradeSnow()
    if not F("AutoTradeSnow") then return end
    if tick() - lastSnow < 10 then return end
    lastSnow = tick()
    local rf = RF("TundraBoss/Exchange")
    if rf then
        pcall(function() rf:InvokeServer() end)
        log("Auto snowflake exchange fired")
    end
end

local lastCrossing = 0
local function doFrozenCrossing()
    if not F("AutoFrozenCrossing") then return end
    if tick() - lastCrossing < 1 then return end
    lastCrossing = tick()
    local re = RE("FrozenCrossing/Act")
    if re then safeFireServer(re) end
end

local lastHop = 0
local hopStealCount = 0
local function doServerHop()
    if not F("AutoHop") then return end
    local cond = F("HopCondition") or "No Match"
    local thresh = F("HopThreshold") or 5
    local shouldHop = false
    if cond == "Timed" then
        if tick() - lastHop > thresh * 60 then shouldHop = true end
    elseif cond == "Steal Count" then
        if stealCount - hopStealCount >= thresh then shouldHop = true end
    end
    if shouldHop then
        lastHop = tick()
        hopStealCount = stealCount
        local TS = cloneref(game:GetService("TeleportService"))
        pcall(function() TS:Teleport(game.PlaceId, LocalPlayer) end)
        log("Server hopping...")
    end
end

local noclipConn
local function updateNoclip()
    if F("NoClip") then
        if not noclipConn then
            noclipConn = conn(RunService.Stepped:Connect(function()
                local char = getChar()
                if char then
                    for _, part in ipairs(char:GetDescendants()) do
                        if part:IsA("BasePart") then
                            part.CanCollide = false
                        end
                    end
                end
            end))
        end
    else
        if noclipConn then
            noclipConn:Disconnect()
            noclipConn = nil
        end
    end
end

local flyEnabled = false
local flyBodyVelocity, flyBodyGyro
local function updateFly()
    local shouldFly = F("FlyEnabled")
    if shouldFly == flyEnabled then return end
    flyEnabled = shouldFly
    local char = getChar()
    if not char then return end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    if flyEnabled then
        flyBodyVelocity = Instance.new("BodyVelocity")
        flyBodyVelocity.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        flyBodyVelocity.Velocity = Vector3.zero
        flyBodyVelocity.Parent = hrp
        flyBodyGyro = Instance.new("BodyGyro")
        flyBodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
        flyBodyGyro.CFrame = hrp.CFrame
        flyBodyGyro.Parent = hrp
    else
        if flyBodyVelocity then flyBodyVelocity:Destroy() flyBodyVelocity = nil end
        if flyBodyGyro then flyBodyGyro:Destroy() flyBodyGyro = nil end
    end
end

local function updateFlyMovement()
    if not flyEnabled or not flyBodyVelocity or not flyBodyGyro then return end
    local hrp = getHRP()
    if not hrp then return end
    local spd = F("FlySpeed") or 60
    local cam = Workspace.CurrentCamera
    local dir = Vector3.zero
    local uis = UserInputService
    if uis:IsKeyDown(Enum.KeyCode.W) then dir = dir + cam.CFrame.LookVector end
    if uis:IsKeyDown(Enum.KeyCode.S) then dir = dir - cam.CFrame.LookVector end
    if uis:IsKeyDown(Enum.KeyCode.A) then dir = dir - cam.CFrame.RightVector end
    if uis:IsKeyDown(Enum.KeyCode.D) then dir = dir + cam.CFrame.RightVector end
    if uis:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.yAxis end
    if uis:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.yAxis end
    flyBodyVelocity.Velocity = dir.Magnitude > 0 and dir.Unit * spd or Vector3.zero
    flyBodyGyro.CFrame = cam.CFrame
end

conn(UserInputService.JumpRequest:Connect(function()
    if F("InfiniteJump") then
        local h = getHum2()
        if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end
end))

local lastWebhookSummary = 0
local function doWebhookSummary()
    if not F("WebhookEnabled") then return end
    local interval = (F("WebhookInterval") or 10) * 60
    if tick() - lastWebhookSummary < interval then return end
    lastWebhookSummary = tick()
    local url = F("WebhookURL") or ""
    if url == "" then return end
    local ping = F("WebhookPingID") or ""
    local pingStr = ping ~= "" and ("<@" .. ping .. "> ") or ""
    local ls = LocalPlayer:FindFirstChild("leaderstats")
    local moneyS = ls and ls:FindFirstChild("Money/s") and ls["Money/s"].Value or "?"
    local spd = ls and ls:FindFirstChild("Speed") and ls.Speed.Value or "?"
    local body = HttpService:JSONEncode({
        content = pingStr .. "**VoidHub Auto Summary**\nSteals: " .. stealCount .. " | Money/s: " .. tostring(moneyS) .. " | Speed: " .. tostring(spd)
    })
    pcall(function() game:HttpPost(url, body, false, "application/json") end)
end

local espRenderCon
local function updateESP()
    if espRenderCon then espRenderCon:Disconnect() espRenderCon = nil end
    local anyESP = F("ESPWorldEgg") or F("ESPCarriedEgg") or F("ESPDroppedEgg") or
                   F("ESPGuard") or F("ESPPet") or F("ESPPlayer") or F("ESPMachine") or F("ESPPlot")
    if not anyESP then clearESP() return end

    espRenderCon = conn(RunService.RenderStepped:Connect(function()
        clearESP()
        local cam = Workspace.CurrentCamera
        local hrp = getHRP()
        if not hrp then return end
        local renderDist = F("ESPRenderDist") or 1000

        if F("ESPWorldEgg") then
            local ok, snap = pcall(function() return EggState.ReadFieldEggs() end)
            if ok and snap and snap.Records then
                for _, egg in ipairs(snap.Records) do
                    if egg.BottomCFrame then
                        local eggPos = Vector3.new(egg.BottomCFrame[1] or 0, (egg.BottomCFrame[2] or 0) + 2, egg.BottomCFrame[3] or 0)
                        local dist = (hrp.Position - eggPos).Magnitude
                        if dist <= renderDist then
                            local screenPos, onScreen = cam:WorldToViewportPoint(eggPos)
                            if onScreen then
                                local label = Drawing.new("Text")
                                label.Text = (F("ESPShowRarity") and (egg.AssetCategory or "?") or "Egg")
                                    .. (F("ESPShowDistance") and (" [" .. math.round(dist) .. "m]") or "")
                                label.Size = 14
                                label.Color = Color3.fromRGB(0, 255, 100)
                                label.Position = Vector2.new(screenPos.X, screenPos.Y)
                                label.Visible = true
                                label.Outline = true
                                label.Center = true
                                table.insert(ESPDrawings, label)
                            end
                        end
                    end
                end
            end
        end

        if F("ESPPlayer") then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr.Character then
                    local otherHRP = plr.Character:FindFirstChild("HumanoidRootPart")
                    if otherHRP then
                        local dist = (hrp.Position - otherHRP.Position).Magnitude
                        if dist <= renderDist then
                            local screenPos, onScreen = cam:WorldToViewportPoint(otherHRP.Position + Vector3.yAxis * 3)
                            if onScreen then
                                local ls = plr:FindFirstChild("leaderstats")
                                local moneyS = ls and ls:FindFirstChild("Money/s") and ls["Money/s"].Value or ""
                                local label = Drawing.new("Text")
                                label.Text = plr.Name
                                    .. (F("ESPMoneySec") and moneyS ~= "" and (" | $" .. moneyS .. "/s") or "")
                                    .. (F("ESPShowDistance") and (" [" .. math.round(dist) .. "m]") or "")
                                label.Size = 14
                                label.Color = Color3.fromRGB(255, 100, 100)
                                label.Position = Vector2.new(screenPos.X, screenPos.Y)
                                label.Visible = true
                                label.Outline = true
                                label.Center = true
                                table.insert(ESPDrawings, label)
                            end
                        end
                    end
                end
            end
        end
    end))
end

local lastESPUpdate = 0
local function tickESP()
    if tick() - lastESPUpdate < 0.5 then return end
    lastESPUpdate = tick()
    updateESP()
end

local function applySettings()
    local h = getHum2()
    if h then
        if F("MovWalkSpeed") then
            h.WalkSpeed = F("MovWalkSpeedVal") or 32
            if getgenv().__ACB then getgenv().__ACB.updateBaseline() end
        end
        if F("MovJumpPower") then
            h.JumpPower = F("MovJumpPowerVal") or 100
        end
    end
    if F("FPSBoost") then
        settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
    end
    if F("FPSCap") then
        local fpsService = cloneref(game:GetService("RunService"))
        pcall(function() game:GetService("RunService"):Set60FpsThrottleEnabled(false) end)
    end
    if F("Disable3D") then
        Workspace.CurrentCamera.CameraType = Enum.CameraType.Fixed
    end
    updateNoclip()
    updateFly()
end

task.spawn(function()
    while Hub.Running do
        if Hub.PanicStop then break end
        local ok, err = pcall(function()
            doAutoSteal()
            doAutoHatch()
            doAutoEquipBest()
            doAutoFuse()
            doAutoSellPets()
            doAutoReveal()
            doClaimOffline()
            doAutoTrail()
            doAutoTreadmill()
            doClaimGroup()
            doClaimIndex()
            doFightDragon()
            doAutoForge()
            doAutoTradeSnow()
            doFrozenCrossing()
            doServerHop()
            doWebhookSummary()
            tickESP()
            applySettings()
            updateFlyMovement()
        end)
        if not ok then log("loop: " .. tostring(err)) end
        task.wait(0.1)
    end
end)

function Hub.Unload()
    Hub.Running = false
    if getgenv().__ACB then getgenv().__ACB.disable() end
    clearESP()
    if flyBodyVelocity then flyBodyVelocity:Destroy() end
    if flyBodyGyro then flyBodyGyro:Destroy() end
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    pcall(function() Window:Destroy() end)
    getgenv().VoidHubGame = nil
    print("[VoidHub] Unloaded")
end

Window:LoadAutoload()
return Hub
