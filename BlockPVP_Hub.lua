if getgenv().BPHub then pcall(getgenv().BPHub.Unload) end

-- ── Modules (all live-verified) ───────────────────────────────────────────────
local RS   = game:GetService("ReplicatedStorage")
local RunService  = game:GetService("RunService")
local Players     = game:GetService("Players")
local VirtualUser = game:GetService("VirtualUser")
local Workspace   = game:GetService("Workspace")

local function req(path)
    local obj = RS
    for part in path:gmatch("[^%.]+") do obj = obj[part] end
    local ok, m = pcall(require, obj)
    assert(ok, "[BPHub] require failed: "..path.." — "..tostring(m))
    return m
end

local Net = req("Shared.Network")
local ER  = req("Client.Controller_4.EntityRenderer")
local MC  = req("Client.Controller_4.MovementController_4")
local LS  = req("Shared.LookSweep")
local AS  = req("Client.Controller_4.AttackStrength")

local LocalPlayer = Players.LocalPlayer

local Hub = { Running = true, Conns = {}, PanicStop = false }
getgenv().BPHub = Hub

local function conn(c) table.insert(Hub.Conns, c) return c end

conn(LocalPlayer.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end))

-- ── VoidHub UI ────────────────────────────────────────────────────────────────
local Library = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/voidhub9-dotcom/VoidHub-UI/main/Source.lua"))()
assert(Library, "[BPHub] UI library failed to load")

local Window = Library:CreateVoidHubWindow({
    Name  = "Block PVP Hub",
    Title = "Block PVP Hub",
    ToggleUIKeybind    = "RightControl",
    ConfigurationSaving = { Enabled = true, FolderName = "BPHub_BlockPVP" },
})
Hub.Window = Window

local function F(flag)
    local f = Window.Flags and Window.Flags[flag]
    return f and f.Value
end

local TabCombat = Window:CreateTab("Combat",   "rbxassetid://10734975486") -- sword
local TabVisual = Window:CreateTab("Visual",   "rbxassetid://10723346959") -- eye
local TabSet    = Window:CreateTab("Settings", "rbxassetid://10734950309") -- settings

-- ══════════════════════════════════════════════════════════════════════════════
-- TAB: COMBAT
-- ══════════════════════════════════════════════════════════════════════════════
do
    -- LEFT: Kill Aura
    local ka = TabCombat:CreateGroupbox("Kill Aura")
    Hub.AuraStatusLabel = ka:CreateLabel({ Name = "Status: OFF" })
    Hub.AuraTargetLabel = ka:CreateLabel({ Name = "Target: —" })
    ka:CreateToggle({ Name="Enable Kill Aura", Flag="KAEnabled", Default=false })
    ka:CreateKeybind({ Name="Aura Key", Flag="KAKey", Default="None" })
    ka:CreateDropdown({ Name="Target Mode", Flag="KAMode",
        Options={"Nearest","Lowest HP","Players Only","All Entities"}, Default="Nearest" })
    ka:CreateToggle({ Name="Players Only", Flag="KAPlayersOnly", Default=true })
    ka:CreateSlider({ Name="Reach (studs)", Flag="KAReach",   Min=3.0, Max=5.0, Default=3.5 })
    ka:CreateSlider({ Name="Extra Delay (ms)", Flag="KADelay", Min=0,   Max=500, Default=50  })
    ka:CreateButton({ Name="Attack Once", Callback=function()
        local target = Hub._getTarget()
        if target then Hub._doAttack(target) end
    end })

    -- RIGHT: Combat Options
    local co = TabCombat:CreateRightGroupbox("Combat Options")
    co:CreateToggle({ Name="FOV Filter",  Flag="KAFOVEnabled", Default=false })
    co:CreateSlider({ Name="FOV Angle",   Flag="KAFOVAngle",   Min=10, Max=360, Default=90 })
    co:CreateToggle({ Name="Skip Invisible", Flag="KASkipInvis", Default=true })
    co:CreateToggle({ Name="Skip Spectators", Flag="KASkipSpec", Default=true })
    Hub.CooldownLabel = co:CreateLabel({ Name = "Cooldown: —" })
    Hub.ItemLabel     = co:CreateLabel({ Name = "Item: —" })
    co:CreateButton({ Name="Restore Defaults", Callback=function()
        if Window.Flags.KAEnabled    then Window.Flags.KAEnabled:Set(false) end
        if Window.Flags.KAReach      then Window.Flags.KAReach:Set(3.5) end
        if Window.Flags.KADelay      then Window.Flags.KADelay:Set(50) end
        if Window.Flags.KAFOVEnabled then Window.Flags.KAFOVEnabled:Set(false) end
        if Window.Flags.KAFOVAngle   then Window.Flags.KAFOVAngle:Set(90) end
    end })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- TAB: VISUAL
-- ══════════════════════════════════════════════════════════════════════════════
do
    -- LEFT: ESP
    local es = TabVisual:CreateGroupbox("Entity ESP")
    es:CreateToggle({ Name="Enable ESP",    Flag="ESPEnabled",  Default=false })
    es:CreateToggle({ Name="Show Boxes",    Flag="ESPBoxes",    Default=true  })
    es:CreateToggle({ Name="Show Names",    Flag="ESPNames",    Default=true  })
    es:CreateToggle({ Name="Show Health",   Flag="ESPHealth",   Default=true  })
    es:CreateToggle({ Name="Show Distance", Flag="ESPDist",     Default=true  })
    es:CreateToggle({ Name="Show Tracers",  Flag="ESPTracers",  Default=false })
    es:CreateSlider({ Name="Render Dist",   Flag="ESPRenderDist", Min=10, Max=200, Default=80 })
    es:CreateColorPicker({ Name="Box Color",  Flag="ESPBoxColor",  Default=Color3.fromRGB(255,80,80)   })
    es:CreateColorPicker({ Name="Text Color", Flag="ESPTextColor", Default=Color3.fromRGB(255,255,255) })

    -- RIGHT: Highlight
    local hl = TabVisual:CreateRightGroupbox("Highlight")
    hl:CreateToggle({ Name="Enable Highlight",    Flag="HLEnabled",   Default=false })
    hl:CreateColorPicker({ Name="Fill Color",     Flag="HLFill",      Default=Color3.fromRGB(255,0,0)   })
    hl:CreateColorPicker({ Name="Outline Color",  Flag="HLOutline",   Default=Color3.fromRGB(255,255,0) })
    hl:CreateToggle({ Name="Players Only",        Flag="HLPlayersOnly",Default=true })
    hl:CreateLabel({ Name = "Uses engine Highlight instances" })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- TAB: SETTINGS
-- ══════════════════════════════════════════════════════════════════════════════
do
    -- LEFT: Player Info
    local pi = TabSet:CreateGroupbox("Player Info")
    Hub.InfoKills  = pi:CreateLabel({ Name = "Kills: —" })
    Hub.InfoKS     = pi:CreateLabel({ Name = "Killstreak: —" })
    Hub.InfoLevel  = pi:CreateLabel({ Name = "Level: —" })
    Hub.InfoXP     = pi:CreateLabel({ Name = "XP: —" })
    Hub.InfoKit    = pi:CreateLabel({ Name = "Kit: —" })
    Hub.InfoItem   = pi:CreateLabel({ Name = "Held: —" })
    pi:CreateButton({ Name="Refresh Stats", Callback=function()
        Hub._refreshStats()
    end })

    -- RIGHT: General
    local sg = TabSet:CreateRightGroupbox("General")
    sg:CreateToggle({ Name="Anti-AFK",  Flag="AntiAFK",  Default=true  })
    sg:CreateToggle({ Name="Pause All", Flag="PauseAll", Default=false })
    sg:CreateDropdown({ Name="Theme", Flag="Theme",
        Options={"Default","Dark","Light"}, Default="Default" })
    sg:CreateButton({ Name="Panic Stop", Callback=function()
        Hub.Running = false Hub.PanicStop = true
        print("[BPHub] PANIC STOP")
    end })
    sg:CreateButton({ Name="Unload", Callback=function() Hub.Unload() end })
end

-- ══════════════════════════════════════════════════════════════════════════════
-- LOGIC
-- ══════════════════════════════════════════════════════════════════════════════

-- ── helpers ───────────────────────────────────────────────────────────────────
local function getMyPos()
    local ok, p = pcall(MC.getPosition)
    return ok and p or nil
end

local function isFOVOk(entityPos)
    if not F("KAFOVEnabled") then return true end
    local cam = Workspace.CurrentCamera
    if not cam then return true end
    local myPos = getMyPos()
    if not myPos then return true end
    local dir = (entityPos - myPos).Unit
    local look = cam.CFrame.LookVector
    local dot = dir:Dot(look)
    local halfFOV = math.rad((F("KAFOVAngle") or 90) / 2)
    return dot >= math.cos(halfFOV)
end

local function getCooldown()
    local ok, info = pcall(AS.getAttributeItemInfo)
    if ok and info and info.newerAttackSpeed and info.newerAttackSpeed > 0 then
        return 1 / info.newerAttackSpeed
    end
    return 0.625
end

local function getValidEntities()
    local myPos = getMyPos()
    if not myPos then return {} end
    local reach     = F("KAReach") or 3.5
    local playOnly  = F("KAPlayersOnly") or false
    local skipInvis = F("KASkipInvis") ~= false
    local skipSpec  = F("KASkipSpec") ~= false
    local renderD   = F("ESPRenderDist") or 80
    local maxDist   = math.max(reach, renderD)
    local result = {}
    local ok, views = pcall(ER.getEntityViewList_4)
    if not ok then return {} end
    for _, e in ipairs(views) do
        if skipInvis and (e.isVanished or e.isInvisible or e.isHidden) then continue end
        if skipSpec  and e.isSpectating then continue end
        if playOnly  and not e.player then continue end
        local d = (e.position - myPos).Magnitude
        if d <= maxDist then
            table.insert(result, { e=e, dist=d })
        end
    end
    return result
end

function Hub._getTarget()
    local myPos = getMyPos()
    if not myPos then return nil end
    local reach  = F("KAReach") or 3.5
    local mode   = F("KAMode") or "Nearest"
    local entities = getValidEntities()
    local best, bestVal = nil, math.huge
    for _, rec in ipairs(entities) do
        local e = rec.e
        local d = rec.dist
        if d > reach then continue end
        if not isFOVOk(e.position) then continue end
        local val
        if mode == "Nearest" or mode == "Players Only" or mode == "All Entities" then
            val = d
        elseif mode == "Lowest HP" then
            val = e.health or 20
        else
            val = d
        end
        if val < bestVal then bestVal = val best = e end
    end
    return best
end

function Hub._doAttack(entity)
    local hitOffset = Vector3.new(0, (entity.boxHeight or 1.8) / 2, 0)
    pcall(Net.Fire, Net, "client_request_attack_4",
        entity.id, hitOffset,
        ER.getLastUpdateTick(),
        entity.position,
        LS.ANY_TURN,
        entity.fromUpdateTick)
end

function Hub._refreshStats()
    local attrs = LocalPlayer:GetAttributes()
    local function setL(lbl, txt) if lbl then pcall(function() lbl:Set(txt) end) end end
    setL(Hub.InfoKills,  "Kills: "..(attrs.kills or "?"))
    setL(Hub.InfoKS,     "Killstreak: "..(attrs.killstreak or "?"))
    setL(Hub.InfoLevel,  "Level: "..(attrs.level or "?"))
    setL(Hub.InfoXP,     "XP: "..(attrs.xp or "?"))
    setL(Hub.InfoKit,    "Kit: "..(attrs.kitId or "?"))
    setL(Hub.InfoItem,   "Held: "..(tostring(attrs.heldItemId or "?"):sub(1,30)))
end

-- ── Kill Aura loop ─────────────────────────────────────────────────────────────
local lastAttack  = 0
local lastCDcheck = 0
local cachedCD    = 0.625

local function doKillAura()
    if not F("KAEnabled") or F("PauseAll") then
        pcall(function() Hub.AuraStatusLabel:Set("Status: OFF") end)
        return
    end
    local now = tick()
    if now - lastCDcheck > 2 then
        lastCDcheck = now
        cachedCD = getCooldown()
        local extra = (F("KADelay") or 50) / 1000
        pcall(function()
            Hub.CooldownLabel:Set(string.format("Cooldown: %.2fs", cachedCD + extra))
        end)
        local ok, info = pcall(AS.getAttributeItemInfo)
        if ok and info then
            pcall(function() Hub.ItemLabel:Set("Item: "..(info.displayName or "?")) end)
        end
    end
    local interval = cachedCD + (F("KADelay") or 50) / 1000
    if now - lastAttack < interval then return end
    local target = Hub._getTarget()
    if not target then
        pcall(function() Hub.AuraStatusLabel:Set("Status: Searching...") end)
        pcall(function() Hub.AuraTargetLabel:Set("Target: —") end)
        return
    end
    lastAttack = now
    Hub._doAttack(target)
    local name = target.player and target.player.DisplayName or ("Entity "..tostring(target.id))
    local dist = math.floor((getMyPos() and (target.position - getMyPos()).Magnitude * 10 or 0)) / 10
    pcall(function() Hub.AuraStatusLabel:Set("Status: Attacking") end)
    pcall(function() Hub.AuraTargetLabel:Set("Target: "..name.." ("..dist.."st)") end)
end

-- ── ESP ───────────────────────────────────────────────────────────────────────
local ESPDrawings = {}
local function clearESP()
    for _, d in pairs(ESPDrawings) do if d.Remove then pcall(d.Remove, d) end end
    ESPDrawings = {}
end

local function newD(class, props)
    local ok, d = pcall(Drawing.new, class)
    if not ok then return nil end
    for k, v in pairs(props) do pcall(function() d[k] = v end) end
    table.insert(ESPDrawings, d)
    return d
end

local espCon
local function updateESP()
    if espCon then espCon:Disconnect() espCon = nil end
    if not F("ESPEnabled") then clearESP() return end
    espCon = conn(RunService.RenderStepped:Connect(function()
        clearESP()
        local cam    = Workspace.CurrentCamera
        local myPos  = getMyPos()
        if not cam or not myPos then return end
        local boxCol  = F("ESPBoxColor")  or Color3.fromRGB(255,80,80)
        local txtCol  = F("ESPTextColor") or Color3.fromRGB(255,255,255)
        local renderD = F("ESPRenderDist") or 80
        local vp      = cam.ViewportSize
        local function line(a, b, col, thick)
            if not a or not b then return end
            newD("Line", { From=a, To=b, Color=col or boxCol, Thickness=thick or 1.2, Visible=true })
        end
        local ok, views = pcall(ER.getEntityViewList_4)
        if not ok then return end
        for _, e in ipairs(views) do
            if e.isVanished or e.isSpectating or e.isInvisible or e.isHidden then continue end
            local d = (e.position - myPos).Magnitude
            if d > renderD then continue end
            local topW, topOn = cam:WorldToViewportPoint(e.position + Vector3.new(0, e.boxHeight, 0))
            local botW, botOn = cam:WorldToViewportPoint(e.position)
            if not (topOn or botOn) then continue end
            local top = Vector2.new(topW.X, topW.Y)
            local bot = Vector2.new(botW.X, botW.Y)
            local h   = bot.Y - top.Y
            local w   = math.max(h * 0.5, 10)
            -- box
            if F("ESPBoxes") then
                local tl = Vector2.new(top.X - w/2, top.Y)
                local tr = Vector2.new(top.X + w/2, top.Y)
                local bl = Vector2.new(bot.X - w/2, bot.Y)
                local br = Vector2.new(bot.X + w/2, bot.Y)
                line(tl, tr) line(tr, br) line(br, bl) line(bl, tl)
            end
            -- health bar (left side)
            if F("ESPHealth") and e.health then
                local maxHP = 20
                local pct   = math.clamp(e.health / maxHP, 0, 1)
                local barH  = h * pct
                local barX  = top.X - w/2 - 4
                local barCol = Color3.fromRGB(math.floor((1-pct)*255), math.floor(pct*255), 0)
                line(Vector2.new(barX, bot.Y), Vector2.new(barX, bot.Y - h),
                    Color3.fromRGB(0,0,0), 3)
                line(Vector2.new(barX, bot.Y), Vector2.new(barX, bot.Y - barH), barCol, 3)
            end
            -- labels
            local labelParts = {}
            local name = e.player and e.player.DisplayName or ("Ent "..tostring(e.id))
            if F("ESPNames")  then table.insert(labelParts, name) end
            if F("ESPHealth") and e.health then
                table.insert(labelParts, math.floor(e.health).."HP")
            end
            if F("ESPDist") then
                table.insert(labelParts, math.floor(d*10)/10 .."st")
            end
            if #labelParts > 0 then
                newD("Text", {
                    Text     = table.concat(labelParts, " | "),
                    Position = Vector2.new(top.X, top.Y - 14),
                    Size     = 13, Color = txtCol,
                    Visible  = true, Outline = true, Center = true,
                })
            end
            -- tracer from screen bottom center
            if F("ESPTracers") then
                line(Vector2.new(vp.X/2, vp.Y), bot, boxCol, 1)
            end
        end
    end))
end

-- ── Highlight ─────────────────────────────────────────────────────────────────
local lastHLCheck = 0
local function updateHighlight()
    local now = tick()
    if now - lastHLCheck < 0.5 then return end lastHLCheck = now
    local ok, views = pcall(ER.getEntityViewList_4)
    if not ok then return end
    local enabled   = F("HLEnabled") or false
    local playOnly  = F("HLPlayersOnly") ~= false
    local fillCol   = F("HLFill")    or Color3.fromRGB(255,0,0)
    local outCol    = F("HLOutline") or Color3.fromRGB(255,255,0)
    for _, e in ipairs(views) do
        if playOnly and not e.player then continue end
        if e.highlight then
            pcall(function()
                e.highlight.Enabled         = enabled
                e.highlight.FillColor       = fillCol
                e.highlight.OutlineColor    = outCol
                e.highlight.FillTransparency   = 0.4
                e.highlight.OutlineTransparency = 0
            end)
        end
    end
end

-- ── Status labels ─────────────────────────────────────────────────────────────
local lastStats = 0
local function updateStats()
    local now = tick()
    if now - lastStats < 1 then return end lastStats = now
    Hub._refreshStats()
end

-- ── Main loop ─────────────────────────────────────────────────────────────────
local lastEspCheck = 0
task.spawn(function()
    while Hub.Running do
        if Hub.PanicStop then break end
        local ok, err = pcall(function()
            if F("PauseAll") then return end
            doKillAura()
            updateHighlight()
            updateStats()
            local now = tick()
            if now - lastEspCheck > 0.5 then
                lastEspCheck = now
                updateESP()
            end
        end)
        if not ok then print("[BPHub] err: "..tostring(err)) end
        task.wait(0.05)
    end
end)

-- ── Unload ─────────────────────────────────────────────────────────────────────
function Hub.Unload()
    Hub.Running = false
    clearESP()
    if espCon then espCon:Disconnect() espCon = nil end
    -- restore entity highlights
    local ok, views = pcall(ER.getEntityViewList_4)
    if ok then
        for _, e in ipairs(views) do
            if e.highlight then pcall(function() e.highlight.Enabled = false end) end
        end
    end
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    pcall(function() Window:Destroy() end)
    getgenv().BPHub = nil
    print("[BPHub] Unloaded")
end

Window:LoadAutoload()
Hub._refreshStats()
print("[BPHub] Loaded OK — toggle: RightControl")
return Hub
