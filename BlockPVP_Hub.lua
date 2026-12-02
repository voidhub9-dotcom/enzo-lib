--[[
    Block PVP Hub — VoidHub UI
    Engine: ShiroVerse (custom, no Humanoid/Character)
    Executor: Lynx/Desktop (single-column layout, no CreateRightGroupbox)
    Confirmed on placeId=104293512812895

    Modules confirmed live:
      Net  = RS.Shared.Network           → Net.Fire(Net, eventName, ...)
      ER   = RS.Client.Controller_4.EntityRenderer
      MC   = RS.Client.Controller_4.MovementController_4
      LS   = RS.Shared.LookSweep         → LS.ANY_TURN = 180
      AS   = RS.Client.Controller_4.AttackStrength

    Attack packet: Net.Fire(Net, "client_request_attack_4",
        entity.id, Vector3(0, boxHeight/2, 0), ER.getLastUpdateTick(),
        entity.position, LS.ANY_TURN, entity.fromUpdateTick)

    entity.model = BasePart (centered hitbox, Size.Y ≈ 5.4 studs)
    entity.position = internal engine coords (NOT Roblox world coords)
    model.Position  = Roblox world coords — use this for ESP/aimbot

    Ping prediction: extrapolates target.position by ping/2 so the
    attack packet lands where the entity actually is server-side.

    Cooldown: 1 / newerAttackSpeed (default 0.625s at speed 1.6)
    Reach:    base 3 studs, server accepts ≤5, rejects ≥7
]]

local RS          = game:GetService("ReplicatedStorage")
local RunService  = game:GetService("RunService")
local Players     = game:GetService("Players")
local VirtualUser = game:GetService("VirtualUser")
local Workspace   = game:GetService("Workspace")
local Stats       = game:GetService("Stats")

-- require helper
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

local LP  = Players.LocalPlayer

-- unload previous instance
if getgenv().BPHub then
    pcall(getgenv().BPHub.Unload)
    task.wait(0.3)
end

local Hub = { Running = true, Conns = {} }
getgenv().BPHub = Hub

local function conn(c) table.insert(Hub.Conns, c) return c end

-- anti-AFK
conn(LP.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end))

-- ── PING SYSTEM ───────────────────────────────────────────────────────────────
-- Reads real network ping via Stats.Network or GetNetworkPing().
-- Used to predict target position and fire attack early so the packet
-- arrives server-side exactly when the cooldown expires.

local _pingCache, _pingLast = 0, 0
local PING_INTERVAL = 0.2

local function getDataPingMs()
    local ms
    pcall(function()
        local net = Stats:FindFirstChild("Network")
        local ss  = net and net:FindFirstChild("ServerStatsItem")
        local dp  = ss  and ss:FindFirstChild("Data Ping")
        if dp and dp.GetValue then
            local v = dp:GetValue()
            if type(v) == "number" and v == v then ms = v end
        end
    end)
    return ms and ms > 0 and math.clamp(ms, 1, 15000) or nil
end

local function getApiPingMs()
    local ok, p = pcall(function() return LP:GetNetworkPing() end)
    if not ok or type(p) ~= "number" or p ~= p then return 0 end
    if p > 0 and p <= 5 then return p * 1000 end
    return math.clamp(p, 0, 15000)
end

local function getPingMs()
    local now = tick()
    if now - _pingLast < PING_INTERVAL then return _pingCache end
    _pingLast = now
    local ms = getDataPingMs() or getApiPingMs()
    if ms < 1 then ms = _pingCache > 0 and _pingCache or 25 end
    _pingCache = math.clamp(ms, 1, 15000)
    return _pingCache
end

-- ── ENTITY POSITION BUFFER (velocity estimation) ─────────────────────────────
-- Tracks last N positions per entity ID so we can estimate velocity
-- and predict where the entity will be when the attack packet arrives.

local entPosBuffer = {}
local MAX_BUF      = 10

local function recordEntityPos(id, pos)
    if not entPosBuffer[id] then entPosBuffer[id] = {} end
    local buf = entPosBuffer[id]
    table.insert(buf, { t = tick(), pos = pos })
    while #buf > MAX_BUF do table.remove(buf, 1) end
end

local function estimateEntityVelocity(id)
    local buf = entPosBuffer[id]
    if not buf or #buf < 2 then return Vector3.new() end
    local newest = buf[#buf]
    local oldest = buf[1]
    local dt = newest.t - oldest.t
    if dt < 0.05 then return Vector3.new() end
    return (newest.pos - oldest.pos) / dt
end

local function getPredictedPos(entity)
    local pingS    = getPingMs() / 1000
    local halfPing = pingS * 0.5
    local vel      = estimateEntityVelocity(entity.id)
    return entity.position + vel * halfPing
end

-- ── UI LIBRARY ────────────────────────────────────────────────────────────────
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

-- tabs
local TabCombat  = Window:CreateTab("Combat",   "rbxassetid://10734975486")
local TabVisual  = Window:CreateTab("Visual",   "rbxassetid://10723346959")
local TabUtility = Window:CreateTab("Utility",  "rbxassetid://10734965572")
local TabSet     = Window:CreateTab("Settings", "rbxassetid://10734950309")

-- ── COMBAT TAB ────────────────────────────────────────────────────────────────
do
    local g = TabCombat:CreateGroupbox("Kill Aura")
    Hub.LbStatus = g:CreateLabel({ Name = "Status: OFF" })
    Hub.LbTarget = g:CreateLabel({ Name = "Target: —" })
    Hub.LbCD     = g:CreateLabel({ Name = "Cooldown: —" })
    Hub.LbPing   = g:CreateLabel({ Name = "Ping: —" })
    Hub.LbItem   = g:CreateLabel({ Name = "Item: —" })
    g:CreateToggle({ Name="Enable Kill Aura",  Flag="KAOn",    Default=true  })
    g:CreateDropdown({ Name="Target Mode",     Flag="KAMode",
        Options={"Nearest","Lowest HP","Highest HP"}, Default="Nearest" })
    g:CreateToggle({ Name="Players Only",      Flag="KAPOnly", Default=true  })
    g:CreateToggle({ Name="FOV Filter",        Flag="KAFov",   Default=false })
    g:CreateSlider({ Name="FOV Angle",         Flag="KAFovA",  Min=10, Max=360, Default=90 })
    g:CreateSlider({ Name="Reach (studs)",     Flag="KAReach", Min=3,  Max=5,   Default=5  })
    g:CreateSlider({ Name="Extra Delay (ms)",  Flag="KADelay", Min=0,  Max=500, Default=50 })
    g:CreateToggle({ Name="Skip Invisible",    Flag="KASkipInv",Default=true  })
    g:CreateToggle({ Name="Skip Spectators",   Flag="KASkipSp", Default=true  })
    g:CreateButton({ Name="Attack Once", Callback=function()
        local t = Hub._getTarget()
        if t then Hub._doAttack(t, getPredictedPos(t)) end
    end })
end

do
    local p = TabCombat:CreateGroupbox("Ping Prediction")
    p:CreateToggle({ Name="Enable Prediction", Flag="PredOn", Default=true  })
    p:CreateToggle({ Name="Ping-Aware CD",     Flag="PredCD", Default=true  })
    p:CreateLabel({ Name = "Fires early so attack lands on server CD" })
end

do
    local a = TabCombat:CreateGroupbox("Aimbot")
    a:CreateToggle({ Name="Enable Aimbot",    Flag="AimOn",   Default=false })
    a:CreateSlider({ Name="Smooth (1=snap)",  Flag="AimSmth", Min=1, Max=20, Default=8 })
    a:CreateToggle({ Name="Aim at Head",      Flag="AimHead", Default=true  })
    a:CreateToggle({ Name="Apply Prediction", Flag="AimPred", Default=true  })
end

-- ── VISUAL TAB ────────────────────────────────────────────────────────────────
do
    local g = TabVisual:CreateGroupbox("ESP")
    g:CreateToggle({ Name="Enable ESP",     Flag="ESPOn",   Default=true  })
    g:CreateToggle({ Name="Boxes",          Flag="ESPBox",  Default=true  })
    g:CreateToggle({ Name="Names",          Flag="ESPName", Default=true  })
    g:CreateToggle({ Name="Health Bar",     Flag="ESPHp",   Default=true  })
    g:CreateToggle({ Name="Distance",       Flag="ESPDist", Default=true  })
    g:CreateToggle({ Name="Tracers",        Flag="ESPTrac", Default=false })
    g:CreateToggle({ Name="Players Only",   Flag="ESPPOnly",Default=true  })
    g:CreateSlider({ Name="Max Distance",   Flag="ESPMaxD", Min=20, Max=300, Default=200 })
    g:CreateColorPicker({ Name="Box Color", Flag="ESPCol",  Default=Color3.fromRGB(255,60,60)   })
    g:CreateColorPicker({ Name="Text Color",Flag="ESPTxt",  Default=Color3.fromRGB(255,255,255) })
end

do
    local h = TabVisual:CreateGroupbox("Chams (Highlight)")
    h:CreateToggle({ Name="Enable Chams",   Flag="HLOn",   Default=false })
    h:CreateColorPicker({ Name="Fill",      Flag="HLFill", Default=Color3.fromRGB(255,0,0)   })
    h:CreateColorPicker({ Name="Outline",   Flag="HLOut",  Default=Color3.fromRGB(255,220,0) })
    h:CreateToggle({ Name="Players Only",   Flag="HLPOnly",Default=true  })
end

-- ── UTILITY TAB ───────────────────────────────────────────────────────────────
do
    local g = TabUtility:CreateGroupbox("Player Info")
    Hub.LbKills = g:CreateLabel({ Name = "Kills: —" })
    Hub.LbKS    = g:CreateLabel({ Name = "Killstreak: —" })
    Hub.LbLevel = g:CreateLabel({ Name = "Level: —" })
    Hub.LbEnt   = g:CreateLabel({ Name = "Entities: —" })
    Hub.LbHeld  = g:CreateLabel({ Name = "Held: —" })
    g:CreateButton({ Name="Refresh Stats", Callback=function() Hub._stats() end })
end

do
    local m = TabUtility:CreateGroupbox("Misc")
    m:CreateToggle({ Name="Anti-AFK",    Flag="AAFK",   Default=true  })
    m:CreateToggle({ Name="Auto Sprint", Flag="ASprint",Default=false })
    m:CreateLabel({ Name = "Sprint state may not persist server-side" })
end

-- ── SETTINGS TAB ──────────────────────────────────────────────────────────────
do
    local g = TabSet:CreateGroupbox("General")
    g:CreateToggle({ Name="Pause All", Flag="Pause", Default=false })
    g:CreateButton({ Name="Panic Stop", Callback=function()
        Hub.Running = false
        print("[BPHub] PANIC STOP — all loops halted")
    end })
    g:CreateButton({ Name="Unload Hub", Callback=function()
        Hub.Unload()
    end })
end

-- ══════════════════════════════════════════════════════════════════════════════
--  LOGIC
-- ══════════════════════════════════════════════════════════════════════════════

local function getMyPos()
    local ok, p = pcall(MC.getPosition)
    return ok and p or nil
end

-- Pick best target within reach with optional FOV and mode filters.
function Hub._getTarget()
    local myPos = getMyPos()
    if not myPos then return nil end
    local reach     = F("KAReach") or 5
    local mode      = F("KAMode") or "Nearest"
    local pOnly     = F("KAPOnly") ~= false
    local skipInv   = F("KASkipInv") ~= false
    local skipSpec  = F("KASkipSp")  ~= false
    local ok, views = pcall(ER.getEntityViewList_4)
    if not ok then return nil end
    local best, bv = nil, math.huge
    for _, e in ipairs(views) do
        if skipInv  and (e.isVanished or e.isInvisible or e.isHidden) then continue end
        if skipSpec and e.isSpectating then continue end
        if pOnly    and not e.player then continue end
        local d = (e.position - myPos).Magnitude
        if d > reach then continue end
        if F("KAFov") then
            local cam = Workspace.CurrentCamera
            if cam then
                local dot = (e.position - myPos).Unit:Dot(cam.CFrame.LookVector)
                if dot < math.cos(math.rad((F("KAFovA") or 90) / 2)) then continue end
            end
        end
        local val = (mode == "Lowest HP")  and (e.health or 20)  or
                    (mode == "Highest HP") and -(e.health or 20) or d
        if val < bv then bv = val best = e end
    end
    return best
end

-- Fire attack packet. If predictedPos is provided and prediction is on,
-- sends that instead of the current entity.position.
function Hub._doAttack(entity, predictedPos)
    local aimPos = (F("PredOn") and predictedPos) or entity.position
    pcall(Net.Fire, Net, "client_request_attack_4",
        entity.id,
        Vector3.new(0, (entity.boxHeight or 1.8) / 2, 0),
        ER.getLastUpdateTick(),
        aimPos,
        LS.ANY_TURN,
        entity.fromUpdateTick)
end

-- Update player info labels.
function Hub._stats()
    local a = LP:GetAttributes()
    local function s(lbl, txt)
        if lbl then pcall(function() lbl:Set(txt) end) end
    end
    s(Hub.LbKills, "Kills: "..(a.kills or "?"))
    s(Hub.LbKS,    "Killstreak: "..(a.killstreak or "?"))
    s(Hub.LbLevel, "Level: "..(a.level or "?"))
    s(Hub.LbHeld,  "Held: "..(tostring(a.heldItemId or "?"):sub(1, 24)))
    local ok, v = pcall(ER.getEntityViewList_4)
    s(Hub.LbEnt,   "Entities: "..(ok and #v or "?"))
end

-- Record entity positions every Heartbeat for velocity estimation.
conn(RunService.Heartbeat:Connect(function()
    local ok, views = pcall(ER.getEntityViewList_4)
    if not ok then return end
    for _, e in ipairs(views) do
        if e.player and not e.isSpectating then
            recordEntityPos(e.id, e.position)
        end
    end
end))

-- ── KILL AURA ─────────────────────────────────────────────────────────────────
local lastAtk  = 0
local lastCD   = 0
local cdCache  = 0.625

local function doKillAura()
    if not F("KAOn") or F("Pause") then
        pcall(function() Hub.LbStatus:Set("Status: OFF") end)
        return
    end
    local now    = tick()
    local pingMs = getPingMs()

    -- refresh cooldown and item info every second
    if now - lastCD > 1 then
        lastCD = now
        local ok, info = pcall(AS.getAttributeItemInfo)
        if ok and info then
            cdCache = (info.newerAttackSpeed and info.newerAttackSpeed > 0)
                      and 1 / info.newerAttackSpeed or 0.625
            pcall(function()
                Hub.LbItem:Set("Item: "..(info.displayName or "?"))
            end)
        end
        pcall(function()
            Hub.LbPing:Set(string.format("Ping: %dms  Pred: %s",
                pingMs, F("PredOn") and "ON" or "OFF"))
        end)
        pcall(function()
            Hub.LbCD:Set(string.format("CD: %.3fs  raw: %.3fs", cdCache, cdCache))
        end)
    end

    -- ping-aware CD: fire early by half RTT so the packet arrives on CD expiry
    local earlyBias = F("PredCD") and (pingMs / 1000 * 0.5) or 0
    local interval  = math.max(cdCache - earlyBias + (F("KADelay") or 50) / 1000, 0.05)

    if now - lastAtk < interval then return end

    local target = Hub._getTarget()
    if not target then
        pcall(function() Hub.LbStatus:Set("Status: Searching…") end)
        pcall(function() Hub.LbTarget:Set("Target: —") end)
        return
    end

    lastAtk = now
    local predicted = getPredictedPos(target)
    Hub._doAttack(target, predicted)

    local nm   = target.player and target.player.DisplayName or ("ent"..tostring(target.id))
    local myP  = getMyPos()
    local dist = myP and math.floor((target.position - myP).Magnitude * 10) / 10 or 0
    local off  = math.floor((predicted - target.position).Magnitude * 100) / 100

    pcall(function() Hub.LbStatus:Set("Status: Attacking") end)
    pcall(function()
        Hub.LbTarget:Set(string.format("→ %s  %.1fst  pred+%.2f", nm, dist, off))
    end)
end

-- ── AIMBOT ────────────────────────────────────────────────────────────────────
-- Smooth camera CFrame lerp toward target model center or head.
-- Uses entity.model.Position (Roblox world coords) for accuracy.
-- Optionally adds velocity prediction for fast-moving targets.

local function doAimbot()
    if not F("AimOn") then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local target = Hub._getTarget()
    if not target or not target.model then return end

    -- aim position: head = top 35% of model, center = exact center
    local aimPos
    if F("AimHead") then
        aimPos = target.model.Position + Vector3.new(0, target.model.Size.Y * 0.35, 0)
    else
        aimPos = target.model.Position
    end

    -- apply velocity prediction to aim point
    if F("AimPred") then
        local vel    = estimateEntityVelocity(target.id)
        local pingS  = getPingMs() / 1000
        -- vel is in internal engine units/s; we can't directly apply to
        -- world coords, so only apply if velocity is plausible (< 50 u/s)
        if vel.Magnitude < 50 then
            -- scale factor is approximate — tune if aim drifts
            aimPos = aimPos + Vector3.new(vel.X, 0, vel.Z) * pingS * 0.5
        end
    end

    local smooth   = math.clamp(F("AimSmth") or 8, 1, 20) / 20
    local targetCF = CFrame.lookAt(cam.CFrame.Position, aimPos)
    cam.CFrame     = cam.CFrame:Lerp(targetCF, smooth)
end

-- ── ESP ───────────────────────────────────────────────────────────────────────
-- Uses entity.model (BasePart, Size.Y ≈ 5.4, centered at model world pos)
-- for accurate screen-space boxes. Falls back to entity.position + boxHeight
-- if model is nil.

local ESPd = {}
local function clearESP()
    for _, d in pairs(ESPd) do
        if d.Remove then pcall(d.Remove, d) end
    end
    ESPd = {}
end

local function newD(cls, props)
    local ok, d = pcall(Drawing.new, cls)
    if not ok then return nil end
    for k, v in pairs(props) do pcall(function() d[k] = v end) end
    table.insert(ESPd, d)
    return d
end

local espCon
local function startESP()
    if espCon then espCon:Disconnect() espCon = nil end
    espCon = conn(RunService.RenderStepped:Connect(function()
        clearESP()
        if not F("ESPOn") then return end
        local cam = Workspace.CurrentCamera
        if not cam then return end
        local vp     = cam.ViewportSize
        local boxCol = F("ESPCol")  or Color3.fromRGB(255, 60, 60)
        local txtCol = F("ESPTxt") or Color3.fromRGB(255, 255, 255)
        local maxD   = F("ESPMaxD") or 200
        local pOnly  = F("ESPPOnly") ~= false

        local function ln(a, b, col, t)
            if a and b then
                newD("Line", { From=a, To=b, Color=col or boxCol, Thickness=t or 1.5, Visible=true })
            end
        end

        local ok, views = pcall(ER.getEntityViewList_4)
        if not ok then return end

        for _, e in ipairs(views) do
            if e.isVanished or e.isSpectating or e.isHidden or e.isInvisible then continue end
            if pOnly and not e.player then continue end

            -- world-space box from model Part
            local wCenter, wHalfH, wHalfW
            if e.model and e.model:IsA("BasePart") then
                wCenter = e.model.Position
                wHalfH  = e.model.Size.Y / 2
                wHalfW  = e.model.Size.X / 2
            else
                wCenter = e.position + Vector3.new(0, (e.boxHeight or 1.8) / 2, 0)
                wHalfH  = (e.boxHeight or 1.8) / 2
                wHalfW  = 0.4
            end

            local topV = cam:WorldToViewportPoint(wCenter + Vector3.new(0,  wHalfH, 0))
            local botV = cam:WorldToViewportPoint(wCenter - Vector3.new(0,  wHalfH, 0))

            -- skip if both top and bottom are behind camera
            if topV.Z <= 0 and botV.Z <= 0 then continue end

            local myPos = getMyPos()
            local dist  = myPos and (e.position - myPos).Magnitude or 0
            if dist > maxD then continue end

            local top = Vector2.new(topV.X, topV.Y)
            local bot = Vector2.new(botV.X, botV.Y)
            local h   = math.max(bot.Y - top.Y, 2)
            local w   = math.max(h * (wHalfW / wHalfH), 8)

            -- bounding box
            if F("ESPBox") then
                local tl = Vector2.new(top.X - w/2, top.Y)
                local tr = Vector2.new(top.X + w/2, top.Y)
                local bl = Vector2.new(bot.X - w/2, bot.Y)
                local br = Vector2.new(bot.X + w/2, bot.Y)
                ln(tl, tr) ln(tr, br) ln(br, bl) ln(bl, tl)
            end

            -- health bar (left side, green→red)
            if F("ESPHp") and e.health then
                local pct  = math.clamp(e.health / 20, 0, 1)
                local bx   = top.X - w/2 - 5
                local hpC  = Color3.fromRGB(
                    math.floor((1 - pct) * 255),
                    math.floor(pct * 255), 0)
                ln(Vector2.new(bx, top.Y), Vector2.new(bx, bot.Y), Color3.fromRGB(0,0,0), 3)
                ln(Vector2.new(bx, bot.Y - h * pct), Vector2.new(bx, bot.Y), hpC, 3)
            end

            -- name / hp / distance label
            local parts = {}
            if F("ESPName") then
                table.insert(parts, e.player and e.player.DisplayName or ("ent"..tostring(e.id):sub(1,8)))
            end
            if F("ESPHp") and e.health then
                table.insert(parts, math.floor(e.health).."HP")
            end
            if F("ESPDist") then
                table.insert(parts, math.floor(dist).."st")
            end
            if #parts > 0 then
                newD("Text", {
                    Text     = table.concat(parts, " | "),
                    Position = Vector2.new(top.X, top.Y - 15),
                    Size     = 13,
                    Color    = txtCol,
                    Visible  = true,
                    Outline  = true,
                    Center   = true,
                })
            end

            -- tracer from screen bottom center
            if F("ESPTrac") then
                ln(Vector2.new(vp.X / 2, vp.Y), bot, boxCol, 1)
            end
        end
    end))
end

-- ── CHAMS ─────────────────────────────────────────────────────────────────────
local lastHL = 0
local function doChams()
    local now = tick()
    if now - lastHL < 0.5 then return end
    lastHL = now
    local on    = F("HLOn")   or false
    local fill  = F("HLFill") or Color3.fromRGB(255, 0, 0)
    local out   = F("HLOut")  or Color3.fromRGB(255, 220, 0)
    local pOnly = F("HLPOnly") ~= false
    local ok, views = pcall(ER.getEntityViewList_4)
    if not ok then return end
    for _, e in ipairs(views) do
        if pOnly and not e.player then continue end
        if e.highlight then
            pcall(function()
                e.highlight.Enabled          = on
                e.highlight.FillColor        = fill
                e.highlight.OutlineColor     = out
                e.highlight.FillTransparency = 0.4
                e.highlight.OutlineTransparency = 0
            end)
        end
    end
end

-- ── MAIN LOOP ─────────────────────────────────────────────────────────────────
local lastStats = 0
task.spawn(function()
    while Hub.Running do
        local ok, err = pcall(function()
            if F("Pause") then return end
            doKillAura()
            doAimbot()
            doChams()
            local now = tick()
            if now - lastStats > 1 then
                lastStats = now
                Hub._stats()
            end
        end)
        if not ok then
            print("[BPHub] loop err: "..tostring(err))
        end
        task.wait(0.05)
    end
    print("[BPHub] loop exited")
end)

startESP()

-- ── UNLOAD ────────────────────────────────────────────────────────────────────
function Hub.Unload()
    Hub.Running = false
    clearESP()
    if espCon then espCon:Disconnect() espCon = nil end
    -- disable chams
    local ok, v = pcall(ER.getEntityViewList_4)
    if ok then
        for _, e in ipairs(v) do
            if e.highlight then
                pcall(function() e.highlight.Enabled = false end)
            end
        end
    end
    for _, c in ipairs(Hub.Conns) do
        pcall(function() c:Disconnect() end)
    end
    pcall(function() Window:Destroy() end)
    getgenv().BPHub = nil
    print("[BPHub] unloaded")
end

Window:LoadAutoload()
Hub._stats()
print("[BPHub] Loaded OK — toggle: RightControl")
return Hub
