if getgenv().GBHub then pcall(getgenv().GBHub.Unload) end

local Players      = game:GetService("Players")
local RepStorage   = game:GetService("ReplicatedStorage")
local RunService   = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local VirtualUser  = game:GetService("VirtualUser")
local Workspace    = game:GetService("Workspace")

local LocalPlayer  = Players.LocalPlayer
local Rem          = RepStorage.Remotes

local Hub = { Running = true, Conns = {}, Log = {}, PanicStop = false }
getgenv().GBHub = Hub

local function conn(c) table.insert(Hub.Conns, c) return c end
local function log(s)
    table.insert(Hub.Log, 1, os.date("%X ") .. s)
    if #Hub.Log > 80 then table.remove(Hub.Log) end
end

local lastFire = {}
local function fire(remote, ...)
    if not remote then return end
    local now = tick()
    if now - (lastFire[remote] or 0) < 0.12 then
        task.wait(0.12 - (now - (lastFire[remote] or 0)))
    end
    lastFire[remote] = tick()
    remote:FireServer(...)
end

local function getChar()  return LocalPlayer.Character end
local function getHRP()   local c = getChar() return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum()   local c = getChar() return c and c:FindFirstChildOfClass("Humanoid") end
local function attr(key)  return LocalPlayer:GetAttribute(key) end

conn(LocalPlayer.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end))

local Library = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/voidhub9-dotcom/VoidHub-UI/main/Source.lua"))()
assert(Library, "[GloryBound] UI library failed to load")

local Window = Library:CreateVoidHubWindow({
    Name  = "GloryBound Hub",
    Title = "GloryBound Hub",
    ToggleUIKeybind    = "RightControl",
    ConfigurationSaving = { Enabled = true, FolderName = "GBHub_GloryBound" },
})
Hub.Window = Window

local function F(flag)
    local f = Window.Flags and Window.Flags[flag]
    return f and f.Value
end

-- 4 tabs
local TabGlad = Window:CreateTab("Gladiator",     "rbxassetid://10734975486") -- sword
local TabLanc = Window:CreateTab("Lancer",        "rbxassetid://10734977012") -- target
local TabFarm = Window:CreateTab("Farm & Rewards","rbxassetid://10723396402") -- gift
local TabSet  = Window:CreateTab("Settings",      "rbxassetid://10734950309") -- settings

local HAZARD_OPTIONS = {
    "Boss Heat","Boss Leaps","Boss Leash","Boss Rings","Burning Rim",
    "Hydra Bites","Hydra Lines","Hydra Pools","Hydra Roars","Hydra Spit",
    "Hydra Sweeps","Lances","Pillar Falls","Puddles","Raid Miasma","Raid Tide",
    "Rifts","Slam Circles","Stars","Strike Lanes","Trial Aims","Trial Bands",
    "Trial Beams","Trial Charges","Trial Fans","Trial Lanes","Trial Rings",
    "Trial Tide","Trial Vortexes","Trial Waves","Volley Strikes",
}
local TYPE_OPTIONS  = { "ALL","UNDEAD","BEAST","SPECIAL","BOSS" }
local ENEMY_OPTIONS = { "Skeleton","Wolf","Boar","Troll","Titan","Hydra","Raid Boss" }

-- ══════════════════════════════════════════════════════════════════════════════
-- TAB 1: GLADIATOR
-- ══════════════════════════════════════════════════════════════════════════════
do
    -- LEFT: Auto Farm
    local af = TabGlad:CreateGroupbox("Auto Farm")
    Hub.GladStatusLabel = af:CreateLabel({ Name = "Status: Idle" })
    Hub.GladQueueLabel  = af:CreateLabel({ Name = "Queue: —" })
    af:CreateDropdown({ Name="Farm Preset", Flag="GladFarmPreset",
        Options={"Combo Behind","Custom","Ranged Front","Spear Reach","Weakest First"}, Default="Combo Behind" })
    af:CreateToggle({ Name="Enable Auto Farm", Flag="GladAutoFarm",    Default=false })
    af:CreateKeybind({ Name="Auto Farm Key",   Flag="GladAutoFarmKey", Default="None" })
    af:CreateDropdown({ Name="Target Priority", Flag="GladTargetPriority",
        Options={"Bosses First","Furthest","Highest Health","Lowest Health","Nearest","Smart"}, Default="Nearest" })
    af:CreateDropdown({ Name="Quick Select", Flag="GladQuickSelect", Options=TYPE_OPTIONS,  Default="ALL" })
    af:CreateDropdown({ Name="Enemy Types",  Flag="GladEnemyTypes",  Options=ENEMY_OPTIONS, Default="ALL", MultipleSelection=true })
    af:CreateDropdown({ Name="Farm Mods",    Flag="GladFarmMods",
        Options={"Noclip","Protect Downed"}, Default="Noclip", MultipleSelection=true })
    af:CreateSlider({ Name="Target Delay (ms)", Flag="GladTargetDelay", Min=0, Max=3000, Default=500 })

    -- LEFT: Shield Bash
    local sb = TabGlad:CreateGroupbox("Shield Bash")
    Hub.GladBashLabel = sb:CreateLabel({ Name = "Bash: OFF" })
    sb:CreateDropdown({ Name="Bash Preset", Flag="GladBashPreset",
        Options={"Crowd Control","Custom","Interrupt","Smart Bash"}, Default="Smart Bash" })
    sb:CreateToggle({ Name="Enable Bash", Flag="GladBashEnabled", Default=false })
    sb:CreateKeybind({ Name="Bash Key",   Flag="GladBashKey",     Default="None" })
    sb:CreateDropdown({ Name="Bash Timing", Flag="GladBashTiming",
        Options={"Crowds","Smart","Wind-Ups"}, Default="Smart" })
    sb:CreateDropdown({ Name="Bash Watch", Flag="GladBashWatch",
        Options={"Listed","Target"}, Default="Listed" })
    sb:CreateDropdown({ Name="Bash Enemies", Flag="GladBashEnemies",
        Options=ENEMY_OPTIONS, Default="ALL", MultipleSelection=true })
    sb:CreateSlider({ Name="Min Enemies", Flag="GladBashMinEnemies", Min=1, Max=5, Default=1 })
    sb:CreateSlider({ Name="Hold Limit",  Flag="GladHoldLimit",      Min=0, Max=1000, Default=0 })

    -- RIGHT: Farm Combat
    local fc = TabGlad:CreateRightGroupbox("Farm Combat")
    Hub.GladCombatLabel = fc:CreateLabel({ Name = "Combat: —" })
    fc:CreateDropdown({ Name="Shield Mode", Flag="GladShield",
        Options={"No Block","Parry Attacks"}, Default="No Block" })
    fc:CreateDropdown({ Name="Farm Position", Flag="GladFarmPos",
        Options={"Behind","Custom","In Front","Left","Right"}, Default="Behind" })
    fc:CreateDropdown({ Name="Avoid Hazards", Flag="GladHazardTypes",
        Options=HAZARD_OPTIONS, Default="Lances", MultipleSelection=true })
    fc:CreateSlider({ Name="Custom Angle",    Flag="GladCustomAngle",   Min=0, Max=359, Default=180 })
    fc:CreateSlider({ Name="Attack Distance", Flag="GladAttackDist",    Min=0, Max=30,  Default=8   })
    fc:CreateSlider({ Name="Target Timeout",  Flag="GladTargetTimeout", Min=5, Max=60,  Default=15  })
    fc:CreateButton({ Name="Restore Defaults", Callback=function()
        if Window.Flags.GladFarmPreset     then Window.Flags.GladFarmPreset:Set("Combo Behind") end
        if Window.Flags.GladAutoFarm       then Window.Flags.GladAutoFarm:Set(false) end
        if Window.Flags.GladTargetPriority then Window.Flags.GladTargetPriority:Set("Nearest") end
        if Window.Flags.GladShield         then Window.Flags.GladShield:Set("No Block") end
        if Window.Flags.GladFarmPos        then Window.Flags.GladFarmPos:Set("Behind") end
        if Window.Flags.GladAttackDist     then Window.Flags.GladAttackDist:Set(8) end
        if Window.Flags.GladBashEnabled    then Window.Flags.GladBashEnabled:Set(false) end
        log("Gladiator defaults restored")
    end })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- TAB 2: LANCER
-- ══════════════════════════════════════════════════════════════════════════════
do
    -- LEFT: Auto Farm
    local af = TabLanc:CreateGroupbox("Auto Farm")
    Hub.LancStatusLabel = af:CreateLabel({ Name = "Status: Idle" })
    Hub.LancQueueLabel  = af:CreateLabel({ Name = "Queue: —" })
    af:CreateDropdown({ Name="Farm Preset", Flag="LancFarmPreset",
        Options={"Combo Behind","Custom","Ranged Front","Spear Reach","Weakest First"}, Default="Spear Reach" })
    af:CreateToggle({ Name="Enable Auto Farm", Flag="LancAutoFarm",    Default=false })
    af:CreateKeybind({ Name="Auto Farm Key",   Flag="LancAutoFarmKey", Default="None" })
    af:CreateDropdown({ Name="Target Priority", Flag="LancTargetPriority",
        Options={"Bosses First","Furthest","Highest Health","Lowest Health","Nearest","Smart"}, Default="Nearest" })
    af:CreateDropdown({ Name="Quick Select", Flag="LancQuickSelect", Options=TYPE_OPTIONS,  Default="ALL" })
    af:CreateDropdown({ Name="Enemy Types",  Flag="LancEnemyTypes",  Options=ENEMY_OPTIONS, Default="ALL", MultipleSelection=true })
    af:CreateDropdown({ Name="Farm Mods",    Flag="LancFarmMods",
        Options={"Noclip","Protect Downed"}, Default="Noclip", MultipleSelection=true })
    af:CreateSlider({ Name="Target Delay (ms)", Flag="LancTargetDelay", Min=0, Max=3000, Default=500 })

    -- LEFT: Spear Tactics
    local st = TabLanc:CreateGroupbox("Spear Tactics")
    Hub.LancSpearLabel = st:CreateLabel({ Name = "Spear: OFF" })
    st:CreateDropdown({ Name="Spear Preset", Flag="LancSpearPreset",
        Options={"Crowd Sweep","Custom","Full Tactics","Line Thrust"}, Default="Full Tactics" })
    st:CreateToggle({ Name="Enable Spear Tactics", Flag="LancSpearEnabled", Default=false })
    st:CreateKeybind({ Name="Spear Key", Flag="LancSpearKey", Default="None" })
    st:CreateDropdown({ Name="Thrust Angle", Flag="LancThrustAngle",
        Options={"Farm Position","Line Up"}, Default="Farm Position" })
    st:CreateDropdown({ Name="Sweep Move", Flag="LancSweepMove",
        Options={"Crowd Center","Stay"}, Default="Crowd Center" })
    st:CreateDropdown({ Name="Spear Enemies", Flag="LancSpearEnemies",
        Options=ENEMY_OPTIONS, Default="ALL", MultipleSelection=true })
    st:CreateSlider({ Name="Min Enemies",  Flag="LancSpearMinEnemies", Min=1, Max=5,  Default=1  })
    st:CreateSlider({ Name="Thrust Range", Flag="LancThrustRange",     Min=0, Max=30, Default=12 })

    -- RIGHT: Farm Combat
    local fc = TabLanc:CreateRightGroupbox("Farm Combat")
    Hub.LancCombatLabel = fc:CreateLabel({ Name = "Combat: —" })
    fc:CreateDropdown({ Name="Dash Thrust", Flag="LancDashThrust",
        Options={"Close Gaps","Every Chance","Off"}, Default="Close Gaps" })
    fc:CreateDropdown({ Name="Farm Position", Flag="LancFarmPos",
        Options={"Behind","Custom","In Front","Left","Right"}, Default="In Front" })
    fc:CreateDropdown({ Name="Avoid Hazards", Flag="LancHazardTypes",
        Options=HAZARD_OPTIONS, Default="Lances", MultipleSelection=true })
    fc:CreateSlider({ Name="Custom Angle",    Flag="LancCustomAngle",   Min=0, Max=359, Default=180 })
    fc:CreateSlider({ Name="Attack Distance", Flag="LancAttackDist",    Min=0, Max=30,  Default=12  })
    fc:CreateSlider({ Name="Target Timeout",  Flag="LancTargetTimeout", Min=5, Max=60,  Default=15  })
    fc:CreateButton({ Name="Restore Defaults", Callback=function()
        if Window.Flags.LancFarmPreset     then Window.Flags.LancFarmPreset:Set("Spear Reach") end
        if Window.Flags.LancAutoFarm       then Window.Flags.LancAutoFarm:Set(false) end
        if Window.Flags.LancTargetPriority then Window.Flags.LancTargetPriority:Set("Nearest") end
        if Window.Flags.LancDashThrust     then Window.Flags.LancDashThrust:Set("Close Gaps") end
        if Window.Flags.LancFarmPos        then Window.Flags.LancFarmPos:Set("In Front") end
        if Window.Flags.LancAttackDist     then Window.Flags.LancAttackDist:Set(12) end
        if Window.Flags.LancSpearEnabled   then Window.Flags.LancSpearEnabled:Set(false) end
        log("Lancer defaults restored")
    end })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- TAB 3: FARM & REWARDS
-- ══════════════════════════════════════════════════════════════════════════════
do
    -- LEFT: Queue & Arena
    local qa = TabFarm:CreateGroupbox("Queue & Arena")
    qa:CreateToggle({ Name="Auto Queue",           Flag="AutoQueue",        Default=false })
    qa:CreateToggle({ Name="Train While Queued",   Flag="TrainWhileQueued", Default=true  })
    qa:CreateDropdown({ Name="Queue Mode", Flag="QueueMode",
        Options={"Normal","Trial"}, Default="Normal" })
    qa:CreateToggle({ Name="Auto Skip Break",    Flag="AutoSkipBreak",    Default=true  })
    qa:CreateToggle({ Name="Auto Skip Cutscene", Flag="AutoSkipCutscene", Default=true  })
    qa:CreateToggle({ Name="Auto Revive Accept", Flag="AutoRevive",       Default=true  })
    qa:CreateToggle({ Name="Leave on Wipe",      Flag="AutoLeaveWipe",    Default=false })
    qa:CreateButton({ Name="Join Queue Now", Callback=function()
        fire(Rem.QueueJoin, "ArenaPVE")
        log("Joined queue")
    end })
    qa:CreateButton({ Name="Leave Queue", Callback=function()
        fire(Rem.QueueLeave)
        log("Left queue")
    end })

    -- LEFT: Training
    local tr = TabFarm:CreateGroupbox("Training")
    tr:CreateToggle({ Name="Auto Train",    Flag="AutoTrain",    Default=false })
    tr:CreateDropdown({ Name="Train Type",  Flag="TrainType",
        Options={"Plain","Armored","Beast","Boss"}, Default="Plain" })
    tr:CreateToggle({ Name="Train Only Mode",  Flag="TrainOnly",     Default=false })
    tr:CreateSlider({ Name="Session Time (s)", Flag="TrainDuration", Min=10, Max=300, Default=60 })

    -- LEFT: Combat Blessing
    local cb = TabFarm:CreateGroupbox("Combat Blessing")
    cb:CreateToggle({ Name="Auto Use Blessing", Flag="AutoBlessing", Default=false })
    cb:CreateToggle({ Name="Auto Pick Boon",    Flag="AutoBoon",     Default=true  })
    cb:CreateDropdown({ Name="Boon Priority", Flag="BoonPriority",
        Options={"Balanced","Damage","Survival","Rewards"}, Default="Balanced" })
    Hub.LastBoonLabel = cb:CreateLabel({ Name = "Last Boon: —" })

    -- RIGHT: Daily & Quests
    local dc = TabFarm:CreateRightGroupbox("Daily & Quests")
    dc:CreateToggle({ Name="Auto Claim Daily",    Flag="AutoClaimDaily",    Default=true })
    dc:CreateToggle({ Name="Auto Claim Calendar", Flag="AutoClaimCalendar", Default=true })
    dc:CreateToggle({ Name="Auto Claim Quests",   Flag="AutoClaimQuests",   Default=true })
    dc:CreateButton({ Name="Claim Daily Now", Callback=function()
        fire(Rem.DailyAction, "claim")
        log("Claimed daily")
    end })
    dc:CreateButton({ Name="Claim Calendar Now", Callback=function()
        fire(Rem.MailAction)
        log("Claimed calendar")
    end })
    dc:CreateButton({ Name="Claim All Quests", Callback=function()
        fire(Rem.PassAction)
        task.wait(0.3)
        fire(Rem.AscChalAction)
        log("Claimed quests")
    end })

    -- RIGHT: Chests
    local ch = TabFarm:CreateRightGroupbox("Chests")
    ch:CreateToggle({ Name="Auto Open Chests", Flag="AutoOpenChests", Default=false })
    ch:CreateDropdown({ Name="Chest Tier", Flag="ChestTier",
        Options={"Epic","Rare","Common","Legendary"}, Default="Epic" })
    ch:CreateSlider({ Name="Session Limit", Flag="ChestSessionLimit", Min=1, Max=50, Default=10 })
    Hub.ChestLabel = ch:CreateLabel({ Name = "Chests Opened: 0" })
    ch:CreateButton({ Name="Open Chest Now", Callback=function()
        local tier = F("ChestTier") or "Epic"
        local key = tier == "Legendary" and "LegendaryChest1" or tier
        fire(Rem.ChestOpen, key)
        Hub.ChestsOpened = (Hub.ChestsOpened or 0) + 1
        if Hub.ChestLabel then pcall(function() Hub.ChestLabel:Set("Chests Opened: "..Hub.ChestsOpened) end) end
        log("Opened chest #"..Hub.ChestsOpened)
    end })

    -- RIGHT: Rebirth
    local sk = TabFarm:CreateRightGroupbox("Rebirth & Skills")
    sk:CreateToggle({ Name="Auto Spend Points", Flag="AutoSkillTree",     Default=false })
    sk:CreateSlider({ Name="Point Reserve",     Flag="SkillPointReserve", Min=0, Max=50, Default=0 })
    sk:CreateToggle({ Name="Auto Rebirth",      Flag="AutoRebirth",       Default=false })
    Hub.RebirthLabel = sk:CreateLabel({ Name = "Rebirth: —" })
    sk:CreateButton({ Name="Rebirth Now", Callback=function()
        fire(Rem.Rebirth)
        log("Rebirth fired")
    end })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- TAB 4: SETTINGS
-- ══════════════════════════════════════════════════════════════════════════════
do
    -- LEFT: Equipment
    local eq = TabSet:CreateGroupbox("Equipment")
    eq:CreateToggle({ Name="Auto Equip Best",         Flag="AutoEquipBest", Default=false })
    eq:CreateToggle({ Name="Check Set Bonuses",       Flag="CheckSetBonus", Default=true  })
    eq:CreateToggle({ Name="Respect Equipment Locks", Flag="RespectLocks",  Default=true  })
    eq:CreateDropdown({ Name="Class Override", Flag="ClassOverride",
        Options={"Auto","Gladiator","Lancer","Ranger"}, Default="Auto" })
    eq:CreateButton({ Name="Equip Best Now", Callback=function()
        local cls = F("ClassOverride") or "Auto"
        if cls ~= "Auto" then
            local kitMap = { Gladiator="Gladiator", Lancer="Lancer", Ranger="Archer" }
            fire(Rem.KitSelect, kitMap[cls] or cls)
            log("Kit: "..(kitMap[cls] or cls))
        end
        log("Equip: weapon/armor IDs unknown — kit done")
    end })

    -- LEFT: ESP
    local es = TabSet:CreateGroupbox("Enemy ESP")
    es:CreateToggle({ Name="Enemy ESP",      Flag="ESPEnemy",     Default=false })
    es:CreateToggle({ Name="Show Names",     Flag="ESPNames",     Default=true  })
    es:CreateToggle({ Name="Show Health",    Flag="ESPHealth",    Default=true  })
    es:CreateToggle({ Name="Show Distance",  Flag="ESPDist",      Default=true  })
    es:CreateSlider({ Name="Render Dist",    Flag="ESPRenderDist",Min=50, Max=2000, Default=500 })
    es:CreateColorPicker({ Name="ESP Color", Flag="ESPColor",     Default=Color3.fromRGB(255,80,80) })

    -- RIGHT: Radar
    local rd = TabSet:CreateRightGroupbox("Arena Radar")
    rd:CreateToggle({ Name="Enable Radar",  Flag="RadarEnabled", Default=false })
    rd:CreateSlider({ Name="Radar Size",    Flag="RadarSize",    Min=80,  Max=300, Default=150 })
    rd:CreateSlider({ Name="Radar Scale",   Flag="RadarScale",   Min=10,  Max=200, Default=50  })
    rd:CreateSlider({ Name="Radar Opacity", Flag="RadarOpacity", Min=10,  Max=100, Default=70  })
    rd:CreateColorPicker({ Name="Enemy Dot Color", Flag="RadarEnemyColor", Default=Color3.fromRGB(255,60,60) })
    rd:CreateColorPicker({ Name="Self Dot Color",  Flag="RadarSelfColor",  Default=Color3.fromRGB(80,200,80) })

    -- RIGHT: General
    local sg = TabSet:CreateRightGroupbox("General")
    sg:CreateToggle({ Name="Anti-AFK",  Flag="AntiAFK",  Default=true  })
    sg:CreateToggle({ Name="Pause All", Flag="PauseAll", Default=false })
    sg:CreateDropdown({ Name="Theme", Flag="HubTheme",
        Options={"Default","Dark","Light"}, Default="Default" })
    sg:CreateButton({ Name="Panic Stop", Callback=function()
        Hub.Running = false
        Hub.PanicStop = true
        log("PANIC STOP")
    end })
    sg:CreateButton({ Name="Unload", Callback=function() Hub.Unload() end })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- LOGIC
-- ══════════════════════════════════════════════════════════════════════════════

Hub.ChestsOpened = 0

local BOON_PRIORITY = {
    Balanced = { "Expose","Growth","Hearth","Reach","Torch" },
    Damage   = { "Expose","Reach","Growth","Hearth","Torch" },
    Survival = { "Growth","Hearth","Expose","Reach","Torch" },
    Rewards  = { "Torch","Growth","Hearth","Expose","Reach" },
}
local boonCycle = 1

local function getArenaEnemies()
    local hrp = getHRP() if not hrp then return {} end
    local rd = F("ESPRenderDist") or 500
    local results = {}
    local container = Workspace:FindFirstChild("ActiveEnemies")
    local targets = container and container:GetChildren() or {}
    for _, model in ipairs(targets) do
        if model:IsA("Model") then
            local hum  = model:FindFirstChildOfClass("Humanoid")
            local root = model:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then
                local d = (hrp.Position - root.Position).Magnitude
                if d <= rd then
                    table.insert(results, { model=model, hum=hum, root=root, dist=d })
                end
            end
        end
    end
    return results
end

local function pickTarget(enemies, priority)
    if #enemies == 0 then return nil end
    local p = priority or "Nearest"
    local best, bestVal = nil, math.huge
    for _, e in ipairs(enemies) do
        local val
        if p == "Nearest"            then val =  e.dist
        elseif p == "Furthest"       then val = -e.dist
        elseif p == "Highest Health" then val = -e.hum.Health
        elseif p == "Lowest Health"  then val =  e.hum.Health
        elseif p == "Bosses First"   then
            local n = e.model.Name:lower()
            val = (n:find("boss") or n:find("raid")) and -1e9 or e.dist
        else val = e.dist end
        if val < bestVal then bestVal = val best = e end
    end
    return best
end

local function tweenToward(targetRoot, distance)
    local hrp = getHRP() if not hrp or not targetRoot then return end
    local dir = (targetRoot.Position - hrp.Position)
    if dir.Magnitude <= distance + 1 then return end
    local goal = targetRoot.Position - dir.Unit * distance
    TweenService:Create(hrp, TweenInfo.new(0.4, Enum.EasingStyle.Linear),
        { CFrame = CFrame.new(goal) }):Play()
end

local noclipConn
local function updateNoclip(enable)
    if enable then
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

local lastAttack = 0
local function doAutoFarm(prefix)
    if not F(prefix.."AutoFarm") or not attr("InArena") or F("PauseAll") then return end
    local priority = F(prefix.."TargetPriority") or "Nearest"
    local atkDist  = F(prefix.."AttackDist") or 8
    local delay    = (F(prefix.."TargetDelay") or 500) / 1000
    local farmMods = F(prefix.."FarmMods") or {}
    local noclipOn = type(farmMods) == "table" and table.find(farmMods, "Noclip") ~= nil or farmMods == "Noclip"
    updateNoclip(noclipOn)
    local enemies = getArenaEnemies()
    local target  = pickTarget(enemies, priority)
    if not target then return end
    tweenToward(target.root, atkDist)
    local now = tick()
    if now - lastAttack < math.max(delay, 0.12) then return end
    lastAttack = now
    fire(Rem.Attack)
    task.wait(0.15)
    fire(Rem.AttackRelease)
    if prefix == "Lanc" and F("LancDashThrust") ~= "Off" then fire(Rem.Attack) end
    if prefix == "Glad" and F("GladShield") == "Parry Attacks" then fire(Rem.Block) end
end

local lastBash = 0
local function doShieldBash()
    if not F("GladBashEnabled") or not attr("InArena") or F("PauseAll") then return end
    local now = tick()
    if now - lastBash < 0.5 then return end lastBash = now
    if #getArenaEnemies() >= (F("GladBashMinEnemies") or 1) then fire(Rem.Block) end
end

local lastSpear = 0
local function doSpearTactics()
    if not F("LancSpearEnabled") or not attr("InArena") or F("PauseAll") then return end
    local now = tick()
    if now - lastSpear < 0.6 then return end lastSpear = now
    if #getArenaEnemies() >= (F("LancSpearMinEnemies") or 1) then
        fire(Rem.Attack) task.wait(0.2) fire(Rem.AttackRelease)
    end
end

local lastQueue = 0
local function doAutoQueue()
    if F("PauseAll") then return end
    local now = tick()
    if now - lastQueue < 5 then return end
    local inArena = attr("InArena")
    local queue   = attr("Queue") or ""
    local zone    = attr("Zone") or ""
    if F("AutoQueue") and not inArena and queue == "" and zone == "Lobby" then
        lastQueue = now
        fire(Rem.QueueJoin, "ArenaPVE")
        log("Auto queue joined")
    end
    if F("AutoSkipBreak")    and inArena then fire(Rem.BreakSkip) end
    if F("AutoSkipCutscene") and inArena then fire(Rem.BossCutsceneSkip) end
    if F("AutoRevive")       and inArena then fire(Rem.ReviveOfferAnswer) end
    if F("AutoLeaveWipe")    and inArena then
        local hum = getHum()
        if hum and hum.Health <= 0 then fire(Rem.LeaveMatch) log("Left (wipe)") end
    end
end

local lastTrain = 0
local trainSessionStart = 0
local function doAutoTrain()
    if F("PauseAll") then return end
    local inArena  = attr("InArena")
    local queue    = attr("Queue") or ""
    local training = attr("Training") or ""
    local now      = tick()
    if inArena then if training ~= "" then fire(Rem.TrainStop) end return end
    local shouldTrain = F("AutoTrain") or (F("TrainWhileQueued") and queue ~= "")
    if not shouldTrain then return end
    if training == "" then
        if now - lastTrain < 2 then return end lastTrain = now
        trainSessionStart = now
        fire(Rem.TrainingAction, "start", F("TrainType") or "Plain")
        log("Training started")
    else
        if now - lastTrain > 0.4 then lastTrain = now fire(Rem.TrainRep) end
        if now - trainSessionStart >= (F("TrainDuration") or 60) then
            fire(Rem.TrainStop) lastTrain = tick() trainSessionStart = 0
            log("Training ended")
        end
    end
end

local lastBlessing = 0
local function doAutoBlessing()
    if not F("AutoBlessing") or F("PauseAll") or not attr("InArena") then return end
    local ability = attr("AbilityEquipped") or "" if ability == "" then return end
    local now = tick()
    if now - lastBlessing < 3 then return end lastBlessing = now
    fire(Rem.AbilityCast, ability)
end

conn(Rem.BoonPick.OnClientEvent:Connect(function(offeredBoons)
    if not F("AutoBoon") or F("PauseAll") then return end
    local order = BOON_PRIORITY[F("BoonPriority") or "Balanced"] or BOON_PRIORITY.Balanced
    local offered = type(offeredBoons) == "table" and offeredBoons or {}
    local pick = nil
    for _, boonId in ipairs(order) do
        for _, oid in ipairs(offered) do if oid == boonId then pick = boonId break end end
        if pick then break end
    end
    if not pick then pick = #offered > 0 and offered[1] or order[boonCycle] boonCycle = boonCycle % #order + 1 end
    if pick then
        fire(Rem.BoonPick, pick)
        log("Boon: "..pick)
        if Hub.LastBoonLabel then pcall(function() Hub.LastBoonLabel:Set("Last Boon: "..pick) end) end
    end
end))

local lastDaily = 0
local function doAutoDaily()
    if F("PauseAll") then return end
    local now = tick()
    if now - lastDaily < 30 then return end lastDaily = now
    if F("AutoClaimDaily") and (attr("DailyReady") or 0) > 0 then
        fire(Rem.DailyAction, "claim") log("Daily claimed")
    end
    if F("AutoClaimCalendar") then fire(Rem.MailAction) end
    if F("AutoClaimQuests") then fire(Rem.PassAction) task.wait(0.3) fire(Rem.AscChalAction) end
end

local lastChestAuto = 0
local function doAutoChests()
    if not F("AutoOpenChests") or F("PauseAll") then return end
    local now = tick()
    if now - lastChestAuto < 3 then return end lastChestAuto = now
    if Hub.ChestsOpened >= (F("ChestSessionLimit") or 10) then return end
    local tier = F("ChestTier") or "Epic"
    local key = tier == "Legendary" and "LegendaryChest1" or tier
    fire(Rem.ChestOpen, key)
    Hub.ChestsOpened = Hub.ChestsOpened + 1
    if Hub.ChestLabel then pcall(function() Hub.ChestLabel:Set("Chests Opened: "..Hub.ChestsOpened) end) end
    log("Chest #"..Hub.ChestsOpened)
end

local lastSkill = 0
local function doAutoSkillTree()
    if F("PauseAll") then return end
    local now = tick()
    if now - lastSkill < 5 then return end lastSkill = now
    local pts = attr("AscTreeLeft") or 0
    if F("AutoSkillTree") and pts > (F("SkillPointReserve") or 0) then
        fire(Rem.AscTreeAction) log("Skill point spent")
    end
    if F("AutoRebirth") then
        local path = attr("AscPathView") or ""
        if path:find('"pct":100') or path:find('"ready":true') then
            fire(Rem.Rebirth) log("Rebirth fired")
        end
        local pct = path:match('"pct":(%d+)') or "?"
        if Hub.RebirthLabel then pcall(function() Hub.RebirthLabel:Set("Rebirth: "..pct.."% ready") end) end
    end
end

-- ── ESP ───────────────────────────────────────────────────────────────────────
local ESPDrawings = {}
local function clearESP()
    for _, d in pairs(ESPDrawings) do if d.Remove then d:Remove() end end
    ESPDrawings = {}
end

local espCon
local function updateESP()
    if espCon then espCon:Disconnect() espCon = nil end
    if not F("ESPEnemy") then clearESP() return end
    espCon = conn(RunService.RenderStepped:Connect(function()
        clearESP()
        local cam = Workspace.CurrentCamera
        local hrp = getHRP() if not hrp then return end
        local col = F("ESPColor") or Color3.fromRGB(255,80,80)
        for _, e in ipairs(getArenaEnemies()) do
            local sp, on = cam:WorldToViewportPoint(e.root.Position + Vector3.yAxis * 2.5)
            if on then
                local parts = {}
                if F("ESPNames")  then table.insert(parts, e.model.Name) end
                if F("ESPHealth") then table.insert(parts, math.floor(e.hum.Health).."/"..math.floor(e.hum.MaxHealth)) end
                if F("ESPDist")   then table.insert(parts, math.floor(e.dist).."m") end
                local lb = Drawing.new("Text")
                lb.Text = table.concat(parts, " | ")
                lb.Size = 13 lb.Color = col
                lb.Position = Vector2.new(sp.X, sp.Y)
                lb.Visible = true lb.Outline = true lb.Center = true
                table.insert(ESPDrawings, lb)
            end
        end
    end))
end

-- ── Radar ─────────────────────────────────────────────────────────────────────
-- Draws a top-down minimap in bottom-right corner showing enemy positions
local RadarDrawings = {}
local function clearRadar()
    for _, d in pairs(RadarDrawings) do if d.Remove then d:Remove() end end
    RadarDrawings = {}
end

local function newDrawing(class, props)
    local d = Drawing.new(class)
    for k, v in pairs(props) do d[k] = v end
    table.insert(RadarDrawings, d)
    return d
end

local radarCon
local function updateRadar()
    if radarCon then radarCon:Disconnect() radarCon = nil end
    if not F("RadarEnabled") then clearRadar() return end

    radarCon = conn(RunService.RenderStepped:Connect(function()
        clearRadar()
        local hrp = getHRP() if not hrp then return end

        local vp     = Workspace.CurrentCamera.ViewportSize
        local size   = F("RadarSize") or 150
        local scale  = F("RadarScale") or 50
        local alpha  = (F("RadarOpacity") or 70) / 100
        local margin = 10
        local cx     = vp.X - size/2 - margin
        local cy     = vp.Y - size/2 - margin

        -- Background circle
        newDrawing("Circle", {
            Position = Vector2.new(cx, cy),
            Radius   = size/2,
            Color    = Color3.fromRGB(0,0,0),
            Filled   = true,
            Visible  = true,
            Transparency = 1 - alpha,
            Thickness = 0,
        })
        -- Border
        newDrawing("Circle", {
            Position = Vector2.new(cx, cy),
            Radius   = size/2,
            Color    = Color3.fromRGB(80,80,80),
            Filled   = false,
            Visible  = true,
            Transparency = 1 - alpha,
            Thickness = 1.5,
        })
        -- Cardinal N marker
        newDrawing("Text", {
            Text     = "N",
            Position = Vector2.new(cx - 4, cy - size/2 - 14),
            Size     = 12,
            Color    = Color3.fromRGB(200,200,200),
            Visible  = true,
            Outline  = true,
        })
        -- Self dot (center)
        local selfCol = F("RadarSelfColor") or Color3.fromRGB(80,200,80)
        newDrawing("Circle", {
            Position = Vector2.new(cx, cy),
            Radius   = 4,
            Color    = selfCol,
            Filled   = true,
            Visible  = true,
            Transparency = 0,
            Thickness = 0,
        })

        local enemyCol = F("RadarEnemyColor") or Color3.fromRGB(255,60,60)
        local cam = Workspace.CurrentCamera
        local camY = cam.CFrame.LookVector
        local angle = math.atan2(camY.X, camY.Z)
        local cos_a, sin_a = math.cos(-angle), math.sin(-angle)

        for _, e in ipairs(getArenaEnemies()) do
            local dx = e.root.Position.X - hrp.Position.X
            local dz = e.root.Position.Z - hrp.Position.Z
            -- rotate relative to camera facing
            local rx = dx * cos_a - dz * sin_a
            local rz = dx * sin_a + dz * cos_a
            local px = cx + (rx / scale) * (size/2)
            local py = cy + (rz / scale) * (size/2)
            -- clamp to circle edge
            local distFromCenter = math.sqrt((px-cx)^2 + (py-cy)^2)
            if distFromCenter > size/2 - 3 then
                local ratio = (size/2 - 3) / distFromCenter
                px = cx + (px - cx) * ratio
                py = cy + (py - cy) * ratio
            end
            newDrawing("Circle", {
                Position = Vector2.new(px, py),
                Radius   = 4,
                Color    = enemyCol,
                Filled   = true,
                Visible  = true,
                Transparency = 0,
                Thickness = 0,
            })
            -- name label on radar if close
            if e.dist < 30 then
                newDrawing("Text", {
                    Text     = e.model.Name:sub(1,6),
                    Position = Vector2.new(px + 6, py - 6),
                    Size     = 10,
                    Color    = Color3.fromRGB(255,255,255),
                    Visible  = true,
                    Outline  = true,
                })
            end
        end
    end))
end

-- ── Status labels ─────────────────────────────────────────────────────────────
local lastStatus = 0
local function updateStatusLabels()
    local now = tick()
    if now - lastStatus < 0.5 then return end lastStatus = now
    local inArena = attr("InArena") or false
    local queue   = attr("Queue") or ""
    local combat  = attr("CombatState") or "None"
    local farmStatus = inArena and ("In Arena | "..combat) or (queue ~= "" and "Queued" or "Lobby")
    local queueText  = queue ~= "" and ("Queue: "..queue) or "Queue: —"
    local function setL(lbl, txt) if lbl then pcall(function() lbl:Set(txt) end) end end
    setL(Hub.GladStatusLabel, "Status: "..farmStatus)
    setL(Hub.GladQueueLabel,  queueText)
    setL(Hub.LancStatusLabel, "Status: "..farmStatus)
    setL(Hub.LancQueueLabel,  queueText)
    setL(Hub.GladCombatLabel, "Combat: "..combat)
    setL(Hub.LancCombatLabel, "Combat: "..combat)
    setL(Hub.GladBashLabel,   F("GladBashEnabled") and "Bash: ON" or "Bash: OFF")
    setL(Hub.LancSpearLabel,  F("LancSpearEnabled") and "Spear: ON" or "Spear: OFF")
end

local lastEspRadarCheck = 0
task.spawn(function()
    while Hub.Running do
        if Hub.PanicStop then break end
        local ok, err = pcall(function()
            if F("PauseAll") then return end
            doAutoQueue()
            doAutoTrain()
            doAutoFarm("Glad")
            doAutoFarm("Lanc")
            doShieldBash()
            doSpearTactics()
            doAutoBlessing()
            doAutoDaily()
            doAutoChests()
            doAutoSkillTree()
            updateStatusLabels()
            local now = tick()
            if now - lastEspRadarCheck > 0.5 then
                lastEspRadarCheck = now
                updateESP()
                updateRadar()
            end
        end)
        if not ok then log("err: "..tostring(err)) end
        task.wait(0.1)
    end
end)

function Hub.Unload()
    Hub.Running = false
    clearESP()
    clearRadar()
    updateNoclip(false)
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    pcall(function() Window:Destroy() end)
    getgenv().GBHub = nil
    print("[GloryBound] Unloaded")
end

Window:LoadAutoload()
print("[GloryBound] Loaded OK — toggle: RightControl")
return Hub
