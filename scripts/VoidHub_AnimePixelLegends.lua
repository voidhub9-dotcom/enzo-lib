if getgenv().VoidHubGame then pcall(getgenv().VoidHubGame.Unload) end
local Hub = { Running = true, Conns = {}, Log = {}, Stats = {} }
getgenv().VoidHubGame = Hub

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local LP = Players.LocalPlayer

local function conn(c) table.insert(Hub.Conns, c) return c end
local function log(s)
    local line = os.date("%X ") .. tostring(s)
    table.insert(Hub.Log, 1, line)
    if #Hub.Log > 80 then table.remove(Hub.Log) end
    if Hub.UiLog then pcall(function() Hub.UiLog:Add(line) end) end
end

local AntiAfkOn = true
conn(LP.Idled:Connect(function()
    if AntiAfkOn then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end))

local Remotes = RS:WaitForChild("Remotes")
local PlayerData = require(RS.Client.PlayerData)
local Meta = require(RS.Shared.Meta)

local function data()
    local ok, d = pcall(PlayerData.Get)
    if ok and type(d) == "table" then return d end
    return nil
end

local function setting(...)
    local ok, err = pcall(function(...) Remotes.Setting:FireServer(...) end, ...)
    if not ok then log("Setting failed: " .. tostring(err)) end
    return ok
end

local function invoke(name, ...)
    local args = table.pack(...)
    local ok, res = pcall(function() return Remotes[name]:InvokeServer(table.unpack(args, 1, args.n)) end)
    if not ok then
        log(name .. " error: " .. tostring(res))
        return nil
    end
    return res
end

local function val(v)
    if type(v) == "table" then return v[1] end
    return v
end

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/voidhub9-dotcom/VoidHub-UI/main/Source.lua"))()
local Window = Library:CreateVoidHubWindow({
    Name = "VoidHub",
    Title = "VoidHub",
    LoadingTitle = "VoidHub",
    ToggleUIKeybind = "RightControl",
    ConfigurationSaving = { Enabled = true, FolderName = "VoidHub_AnimePixelLegends" },
})
Hub.Window = Window

local function F(flag)
    local f = Window.Flags[flag]
    return f and f.Value
end

local function notify(title, text)
    pcall(function() Window:Notify({ Title = title, Content = text, Duration = 4 }) end)
end

local function Toggle(host, flag, name, default, cb)
    return host:CreateToggle({
        Name = name,
        Flag = flag,
        CurrentValue = default or false,
        Callback = function(v)
            if cb then
                local ok, err = pcall(cb, v)
                if not ok then log(flag .. ": " .. tostring(err)) end
            end
        end,
    })
end

local function Slider(host, flag, name, min, max, default, step, cb)
    return host:CreateSlider({
        Name = name,
        Flag = flag,
        Range = { min, max },
        Increment = step or 1,
        CurrentValue = default,
        Callback = function(v)
            if cb then pcall(cb, v) end
        end,
    })
end

local function Dropdown(host, flag, name, options, default, cb)
    return host:CreateDropdown({
        Name = name,
        Flag = flag,
        Options = options,
        CurrentOption = { default },
        MultipleOptions = false,
        Callback = function(v)
            if cb then pcall(cb, val(v)) end
        end,
    })
end

local d0 = data() or {}
local o0 = d0.opts or {}

local function storyLabel(v)
    if v == "repeat" then return "Repeat" end
    if v == true then return "On" end
    return "Off"
end

local BattleTab = Window:CreateTab("Battle", "swords")
local ProgressTab = Window:CreateTab("Progress", "users")
local MiscTab = Window:CreateTab("Misc", "settings")

local Waves = BattleTab:CreateSubTab({ Name = "Waves", Icon = "waves" })
local Modes = BattleTab:CreateSubTab({ Name = "Story & Modes", Icon = "map" })

local BattleBox = Waves:AddLeftGroupbox("Battle Control", "swords")
Toggle(BattleBox, "AutoBattle", "Auto Battle (use specials)", d0.auto == true, function(v)
    setting("auto", v == true)
end)
Dropdown(BattleBox, "BattleSpeed", "Battle Speed", { "1", "2", "3" }, tostring(d0.speed or 2), function(v)
    local n = tonumber(v)
    if n then setting("speed", n) end
end)
Toggle(BattleBox, "ForceSpeed", "Keep speed enforced", false)
BattleBox:CreateLabel({ Name = "Speed 3 needs the 3X SPEED pass" })

local InfiniteBox = Waves:AddRightGroupbox("Infinite & Summons", "infinity")
Slider(InfiniteBox, "WaveReset", "Return to Infinite - wave reset (0 = off)", 0, 100, tonumber(o0.waveReset) or 0, 1, function(v)
    setting("opt", { "waveReset", math.floor(v) })
end)
Toggle(InfiniteBox, "SkipSummon", "Skip summon animation", o0.skipSummon == true, function(v)
    setting("opt", { "skipSummon", v == true })
end)

local StoryBox = Modes:AddLeftGroupbox("Story", "book-open")
Dropdown(StoryBox, "StoryMode", "Auto Story", { "Off", "On", "Repeat" }, storyLabel(d0.storyAuto), function(v)
    if v == "Repeat" then
        setting("storyAuto", "repeat")
    else
        setting("storyAuto", v == "On")
    end
end)
StoryBox:CreateLabel({ Name = "On = map after map. Repeat = same stage again" })

local RaidBox = Modes:AddRightGroupbox("Raids & Bosses", "skull")
Toggle(RaidBox, "AutoRaid", "Auto Raid", d0.raidAuto == true, function(v)
    setting("raidAuto", v == true)
end)
Toggle(RaidBox, "AutoRush", "Auto Boss Rush", o0.rushAuto == true, function(v)
    setting("opt", { "rushAuto", v == true })
end)
Toggle(RaidBox, "AutoSecretBoss", "Auto Secret Boss", o0.sbAuto == true, function(v)
    setting("opt", { "sbAuto", v == true })
end)
Toggle(RaidBox, "SecretIgnore", "Secret Boss - ignore", o0.sbIgnore == true, function(v)
    setting("opt", { "sbIgnore", v == true })
end)

local TeamTab = ProgressTab:CreateSubTab({ Name = "Team", Icon = "users" })
local RewardTab = ProgressTab:CreateSubTab({ Name = "Rewards", Icon = "gift" })

local function teamPowerOf(d, team)
    local c = table.clone(d)
    c.team = team
    local ok, p = pcall(Meta.TeamPower, c)
    if ok and type(p) == "number" and p == p then return p end
    return nil
end

local function bestTeam()
    local d = data()
    if not d or type(d.owned) ~= "table" or type(d.team) ~= "table" then return nil end
    local scored = {}
    for key in pairs(d.owned) do
        local okS, stats = pcall(Meta.FighterStats, d, key)
        if okS and type(stats) == "table" then
            local okP, p = pcall(Meta.Power, stats)
            if okP and type(p) == "number" and p == p and p < math.huge then
                table.insert(scored, { key = key, power = p })
            end
        end
    end
    table.sort(scored, function(a, b)
        if a.power == b.power then return a.key < b.key end
        return a.power > b.power
    end)
    local size = #d.team
    if size < 1 or #scored < size then return nil end
    local team = {}
    for i = 1, size do team[i] = scored[i].key end
    return team, teamPowerOf(d, d.team), teamPowerOf(d, team)
end

local BestBox = TeamTab:AddLeftGroupbox("Best Team", "crown")
Toggle(BestBox, "AutoBestTeam", "Auto Team (best by power)", false)
Slider(BestBox, "TeamInterval", "Check interval (s)", 5, 120, 20, 5)
BestBox:CreateButton({
    Name = "Equip best team now",
    Callback = function()
        local team, cur, new = bestTeam()
        if not team then notify("VoidHub", "Team could not be computed") return end
        if cur and new and new <= cur then
            notify("VoidHub", "Team is already the best by power")
            return
        end
        Remotes.SetTeam:FireServer(team)
        log(("SetTeam %s (power %s -> %s)"):format(table.concat(team, ","), tostring(cur), tostring(new)))
    end,
})
local TeamInfoBox = TeamTab:AddRightGroupbox("Current Team", "shield")
local TeamLabel = TeamInfoBox:CreateLabel({ Name = "Team: loading" })
local PowerLabel = TeamInfoBox:CreateLabel({ Name = "Power: loading" })

local ClaimBox = RewardTab:AddLeftGroupbox("Claims", "gift")
Toggle(ClaimBox, "AutoClaimAll", "Auto Claim (daily, missions, milestones, index)", false)
Toggle(ClaimBox, "AutoClaimOffline", "Auto Claim Offline Loot", false)
Toggle(ClaimBox, "AutoClaimGroup", "Auto Claim Group Gifts", false)
Slider(ClaimBox, "ClaimDelay", "Claim delay (s)", 5, 300, 30, 5)

local CodeBox = RewardTab:AddRightGroupbox("Codes", "ticket")
local ExtraCodes = ""
CodeBox:CreateInput({
    Name = "Codes (comma separated)",
    Flag = "ExtraCodes",
    CurrentValue = "",
    PlaceholderText = "CODE1, CODE2",
    Callback = function(v) ExtraCodes = tostring(v or "") end,
})
Slider(CodeBox, "CodeDelay", "Delay between codes (s)", 1, 10, 2, 1)
CodeBox:CreateButton({
    Name = "Redeem codes now",
    Callback = function()
        task.spawn(function()
            for code in ExtraCodes:gmatch("[^,%s]+") do
                local r = invoke("Code", code)
                log(("Code %s -> ok=%s msg=%s"):format(code, tostring(r and r.ok), tostring(r and r.msg)))
                task.wait(F("CodeDelay") or 2)
            end
        end)
    end,
})

local HubTab = MiscTab:CreateSubTab({ Name = "Hub", Icon = "layout-dashboard" })
local SafetyBox = HubTab:AddLeftGroupbox("Safety", "shield-check")
Toggle(SafetyBox, "AntiAFK", "Anti-AFK", true, function(v) AntiAfkOn = v == true end)
SafetyBox:CreateButton({
    Name = "Copy log",
    Callback = function()
        pcall(function() setclipboard(table.concat(Hub.Log, "\n")) end)
    end,
})
SafetyBox:CreateButton({ Name = "Unload VoidHub", Callback = function() Hub.Unload() end })

local StatusBox = HubTab:AddRightGroupbox("Live Status", "activity")
local StatusLabel = StatusBox:CreateLabel({ Name = "Starting" })
local StatusLabel2 = StatusBox:CreateLabel({ Name = "" })
local ActivityLog = StatusBox:CreateLog({ Name = "Activity" })
Hub.UiLog = ActivityLog

local RoadmapTab = MiscTab:CreateSubTab({ Name = "Roadmap", Icon = "list-checks" })
local RoadmapBox = RoadmapTab:AddLeftGroupbox("Not built yet", "construction")
RoadmapBox:CreateParagraph({
    Title = "Pending features",
    Content = "Summon, Hatch, Gear, Pets, Crests, Guild, Tavern, Ramen, Bond, Skill Tree and World Boss are mapped but not built or tested yet.",
})

local function loop(period, fn)
    task.spawn(function()
        while Hub.Running do
            local ok, err = pcall(fn)
            if not ok then log("loop: " .. tostring(err)) end
            local p = type(period) == "function" and period() or period
            task.wait(p or 1)
        end
    end)
end

loop(2, function()
    if F("ForceSpeed") then
        local d = data()
        local want = tonumber(val(F("BattleSpeed")))
        if d and want and d.speed ~= want then setting("speed", want) end
    end
end)

local function every(intervalFn, fn)
    local last = 0
    loop(1, function()
        local now = os.clock()
        if now - last >= (intervalFn() or 10) then
            last = now
            fn()
        end
    end)
end

every(function() return F("TeamInterval") or 20 end, function()
    if not F("AutoBestTeam") then return end
    local team, cur, new = bestTeam()
    if team and cur and new and new > cur then
        Remotes.SetTeam:FireServer(team)
        Hub.Stats.teamSwaps = (Hub.Stats.teamSwaps or 0) + 1
        log(("Auto team power %s -> %s"):format(tostring(cur), tostring(new)))
    end
end)

every(function() return F("ClaimDelay") or 30 end, function()
    if F("AutoClaimAll") then
        local d = data()
        local ok, c = pcall(Meta.Claimable, d)
        if ok and type(c) == "table" then
            local any = false
            for _, v in pairs(c) do if v then any = true end end
            if any then
                local r = invoke("Claim", "all")
                if r and r.ok then
                    Hub.Stats.claimAll = (Hub.Stats.claimAll or 0) + 1
                    log("Claim all -> " .. tostring(r.reward and r.reward.count) .. " rewards")
                end
            end
        end
    end
    if F("AutoClaimOffline") then
        local r = invoke("Claim", "offline")
        if r and r.ok then log("Offline loot claimed") end
    end
    if F("AutoClaimGroup") then
        local r = invoke("Claim", "group")
        if r and r.ok then log("Group gift claimed") end
    end
end)

loop(1, function()
    local d = data()
    if not d then return end
    StatusLabel:Set(("Wave %s | Speed x%s | Auto %s"):format(tostring(d.wave), tostring(d.speed), tostring(d.auto)))
    StatusLabel2:Set(("Gems %s | Power %s"):format(tostring(d.gems), tostring(LP:GetAttribute("Power"))))
    if type(d.team) == "table" then
        TeamLabel:Set("Team: " .. table.concat(d.team, ", "))
        local ok, p = pcall(Meta.TeamPower, d, d.team)
        PowerLabel:Set("Power: " .. tostring(ok and p or "n/a"))
    end
end)

function Hub.Unload()
    Hub.Running = false
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    pcall(function() Window:Destroy() end)
    getgenv().VoidHubGame = nil
end

pcall(function() Window:LoadAutoload() end)
log("VoidHub loaded")
return Hub
