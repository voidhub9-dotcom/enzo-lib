if getgenv().VoidHubGame then pcall(getgenv().VoidHubGame.Unload) end
local Hub = { Running = true, Conns = {}, Log = {}, Stats = {} }
getgenv().VoidHubGame = Hub

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local LP = Players.LocalPlayer

local function conn(c) table.insert(Hub.Conns, c) return c end
local function log(s)
    table.insert(Hub.Log, 1, os.date("%X ") .. tostring(s))
    if #Hub.Log > 80 then table.remove(Hub.Log) end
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

local BattleTab = Window:CreateTab("Battle")
local ProgressTab = Window:CreateTab("Progress")
local MiscTab = Window:CreateTab("Misc")

local Waves = BattleTab:CreateSubTab({ Name = "Battle & Waves" })
local Modes = BattleTab:CreateSubTab({ Name = "Story & Modes" })

Waves:CreateSection({ Name = "Battle" })
Toggle(Waves, "AutoBattle", "Auto Battle (use specials)", false, function(v)
    setting("auto", v == true)
end)
Dropdown(Waves, "BattleSpeed", "Battle Speed", { "1", "2", "3" }, "2", function(v)
    local n = tonumber(v)
    if n then setting("speed", n) end
end)
Toggle(Waves, "ForceSpeed", "Keep Battle Speed enforced", false)
Waves:CreateSection({ Name = "Infinite" })
Slider(Waves, "WaveReset", "Auto Return to Infinite - wave reset (0 = off)", 0, 100, 0, 1, function(v)
    setting("opt", { "waveReset", math.floor(v) })
end)
Toggle(Waves, "SkipSummon", "Skip summon animation", false, function(v)
    setting("opt", { "skipSummon", v == true })
end)

Modes:CreateSection({ Name = "Story" })
Dropdown(Modes, "StoryMode", "Auto Story", { "Off", "On", "Repeat" }, "Off", function(v)
    if v == "Repeat" then
        setting("storyAuto", "repeat")
    else
        setting("storyAuto", v == "On")
    end
end)
Modes:CreateSection({ Name = "Raids & Bosses" })
Toggle(Modes, "AutoRaid", "Auto Raid", false, function(v)
    setting("raidAuto", v == true)
end)
Toggle(Modes, "AutoRush", "Auto Boss Rush", false, function(v)
    setting("opt", { "rushAuto", v == true })
end)
Toggle(Modes, "AutoSecretBoss", "Auto Secret Boss", false, function(v)
    setting("opt", { "sbAuto", v == true })
end)
Toggle(Modes, "SecretIgnore", "Secret Boss - ignore", false, function(v)
    setting("opt", { "sbIgnore", v == true })
end)

local TeamBox = ProgressTab:CreateSubTab({ Name = "Team" })
local RewardBox = ProgressTab:CreateSubTab({ Name = "Rewards & Codes" })

local function bestTeam()
    local d = data()
    if not d or type(d.owned) ~= "table" or type(d.team) ~= "table" then return nil end
    local scored = {}
    for key in pairs(d.owned) do
        local ok, p = pcall(Meta.TeamPower, d, { key })
        if ok and type(p) == "number" and p == p and p < math.huge then
            table.insert(scored, { key = key, power = p })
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
    local okc, cur = pcall(Meta.TeamPower, d, d.team)
    local okn, new = pcall(Meta.TeamPower, d, team)
    return team, okc and cur or nil, okn and new or nil
end

TeamBox:CreateSection({ Name = "Best Team" })
Toggle(TeamBox, "AutoBestTeam", "Auto Team (best by power)", false)
Slider(TeamBox, "TeamInterval", "Team check interval (s)", 5, 120, 20, 5)
TeamBox:CreateButton({
    Name = "Equip best team now",
    Callback = function()
        local team, cur, new = bestTeam()
        if not team then notify("VoidHub", "Team could not be computed") return end
        Remotes.SetTeam:FireServer(team)
        log(("SetTeam %s (power %s -> %s)"):format(table.concat(team, ","), tostring(cur), tostring(new)))
    end,
})

RewardBox:CreateSection({ Name = "Claims" })
Toggle(RewardBox, "AutoClaimAll", "Auto Claim (daily, missions, milestones, index)", false)
Toggle(RewardBox, "AutoClaimOffline", "Auto Claim Offline Loot", false)
Toggle(RewardBox, "AutoClaimGroup", "Auto Claim Group Gifts", false)
Slider(RewardBox, "ClaimDelay", "Claim delay (s)", 5, 300, 30, 5)
RewardBox:CreateSection({ Name = "Codes" })
local ExtraCodes = ""
RewardBox:CreateInput({
    Name = "Codes (comma separated)",
    Flag = "ExtraCodes",
    CurrentValue = "",
    PlaceholderText = "CODE1, CODE2",
    Callback = function(v) ExtraCodes = tostring(v or "") end,
})
Slider(RewardBox, "CodeDelay", "Delay between codes (s)", 1, 10, 2, 1)
RewardBox:CreateButton({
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

local Info = MiscTab:CreateSubTab({ Name = "Hub" })
Info:CreateSection({ Name = "Safety" })
Toggle(Info, "AntiAFK", "Anti-AFK", true, function(v) AntiAfkOn = v == true end)
Info:CreateSection({ Name = "Status" })
local StatusLabel = Info:CreateLabel({ Name = "Starting" })
Info:CreateButton({
    Name = "Copy log",
    Callback = function()
        pcall(function() setclipboard(table.concat(Hub.Log, "\n")) end)
    end,
})
Info:CreateButton({ Name = "Unload VoidHub", Callback = function() Hub.Unload() end })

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

loop(function() return F("TeamInterval") or 20 end, function()
    if not F("AutoBestTeam") then return end
    local team, cur, new = bestTeam()
    if team and cur and new and new > cur then
        Remotes.SetTeam:FireServer(team)
        Hub.Stats.teamSwaps = (Hub.Stats.teamSwaps or 0) + 1
        log(("Auto team power %s -> %s"):format(tostring(cur), tostring(new)))
    end
end)

loop(function() return F("ClaimDelay") or 30 end, function()
    if F("AutoClaimAll") then
        local d = data()
        local ok, c = pcall(Meta.Claimable, d)
        if ok and type(c) == "table" then
            local any = false
            for _, v in pairs(c) do if v then any = true end end
            if any then
                local r = invoke("Claim", "all")
                Hub.Stats.claimAll = (Hub.Stats.claimAll or 0) + 1
                log("Claim all -> ok=" .. tostring(r and r.ok) .. " count=" .. tostring(r and r.reward and r.reward.count))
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
    if d then
        StatusLabel:Set(("wave %s | speed %s | auto %s | story %s | raid %s | gems %s | power %s"):format(
            tostring(d.wave), tostring(d.speed), tostring(d.auto), tostring(d.storyAuto), tostring(d.raidAuto),
            tostring(d.gems), tostring(LP:GetAttribute("Power"))))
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
