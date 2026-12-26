--[[
    Block PVP Hub — Snowy Studios UI v2
    Engine: ShiroVerse (custom, no Humanoid/Character)
    placeId: 104293512812895

    Confirmed modules:
      Net  = RS.Shared.Network
      ER   = RS.Client.Controller_4.EntityRenderer
      MC   = RS.Client.Controller_4.MovementController_4
      LS   = RS.Shared.LookSweep         (LS.ANY_TURN = 180)
      AS   = RS.Client.Controller_4.AttackStrength

    Attack:  Net.Fire(Net, "client_request_attack_4",
               entity.id, Vector3(0, boxH/2, 0),
               ER.getLastUpdateTick(), position, LS.ANY_TURN, entity.fromUpdateTick)

    entity.model = BasePart centered in world coords (Size.Y ≈ 5.4)
    entity.position = internal engine coords — NOT Roblox world coords
    model.Position  = Roblox world coords — use this for ESP / aimbot

    Ping prediction: extrapolates target position by ping/2 so the
    attack packet lands where the entity is when the server processes it.

    Cooldown: 1 / newerAttackSpeed (default 0.625s at speed 1.6)
    Reach:    base 3 studs — server accepts ≤ 5, rejects ≥ 7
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
    assert(ok, "[BPHub] require failed: " .. path .. " — " .. tostring(m))
    return m
end

local Net = req("Shared.Network")
local ER  = req("Client.Controller_4.EntityRenderer")
local MC  = req("Client.Controller_4.MovementController_4")
local LS  = req("Shared.LookSweep")
local AS  = req("Client.Controller_4.AttackStrength")

local LP = Players.LocalPlayer

-- unload previous instance cleanly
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
local _pingCache, _pingLast = 0, 0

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
    if now - _pingLast < 0.2 then return _pingCache end
    _pingLast = now
    local ms = getDataPingMs() or getApiPingMs()
    if ms < 1 then ms = _pingCache > 0 and _pingCache or 25 end
    _pingCache = math.clamp(ms, 1, 15000)
    return _pingCache
end

-- ── ENTITY POSITION BUFFER ────────────────────────────────────────────────────
local entPosBuffer = {}

local function recordEntityPos(id, pos)
    if not entPosBuffer[id] then entPosBuffer[id] = {} end
    local buf = entPosBuffer[id]
    table.insert(buf, { t = tick(), pos = pos })
    while #buf > 10 do table.remove(buf, 1) end
end

local function estimateEntityVelocity(id)
    local buf = entPosBuffer[id]
    if not buf or #buf < 2 then return Vector3.new() end
    local dt = buf[#buf].t - buf[1].t
    if dt < 0.05 then return Vector3.new() end
    return (buf[#buf].pos - buf[1].pos) / dt
end

local function getPredictedPos(entity)
    local pingS = getPingMs() / 1000
    local vel   = estimateEntityVelocity(entity.id)
    return entity.position + vel * (pingS * 0.5)
end

-- ── SNOWY STUDIOS UI ──────────────────────────────────────────────────────────
local Snowy = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/0x1s2s/Snowy-Ui-Library/refs/heads/main/SnowyUi"))()
assert(Snowy, "[BPHub] Snowy UI failed to load")

local win = Snowy:Window({
    Subtitle     = "Block PVP",
    Brand        = false,
    Title        = "BPHub",
    IconPack     = "lucide",
    Keybind      = Enum.KeyCode.RightShift,
    Width        = 780,
    MobileButton = true,
})
Hub.win = win

-- shorthand flag reader
local F = Snowy.Flags

-- ── COMBAT TAB ────────────────────────────────────────────────────────────────
local tabCombat = win:Tab({
    Name        = "Combat",
    Icon        = "swords",
    Description = "Kill aura, aimbot, ping prediction",
})

local secAura  = tabCombat:Section({ Title = "Kill Aura",        Column = 1 })
local secAim   = tabCombat:Section({ Title = "Aimbot",           Column = 2 })
local secPred  = tabCombat:Section({ Title = "Ping Prediction",  Column = 2 })

-- Kill Aura — column 1
secAura:Toggle({
    Text     = "Enable Kill Aura",
    Default  = true,
    Flag     = "ka_on",
})
secAura:Dropdown({
    Text     = "Target Mode",
    Options  = { "Nearest", "Lowest HP", "Highest HP" },
    Default  = "Nearest",
    Flag     = "ka_mode",
})
secAura:Toggle({
    Text     = "Players Only",
    Default  = true,
    Flag     = "ka_players_only",
})
secAura:Toggle({
    Text     = "Skip Invisible",
    Default  = true,
    Flag     = "ka_skip_inv",
})
secAura:Toggle({
    Text     = "Skip Spectators",
    Default  = true,
    Flag     = "ka_skip_spec",
})
secAura:Toggle({
    Text     = "FOV Filter",
    Default  = false,
    Flag     = "ka_fov_on",
})
secAura:Slider({
    Text     = "FOV Angle",
    Min      = 10, Max = 360, Default = 90,
    Suffix   = "°",
    Flag     = "ka_fov_angle",
})
secAura:Slider({
    Text     = "Reach",
    Min      = 3, Max = 5, Default = 5,
    Suffix   = " st",
    Flag     = "ka_reach",
})
secAura:Slider({
    Text     = "Extra Delay",
    Min      = 0, Max = 500, Default = 50,
    Suffix   = " ms",
    Flag     = "ka_delay",
})
secAura:Keybind({
    Text     = "Aura Toggle Key",
    Default  = Enum.KeyCode.Unknown,
    Mode     = "Toggle",
    Flag     = "ka_key",
})
secAura:Button({
    Text       = "Attack Once",
    ButtonText = "Fire",
    Callback   = function()
        local t = Hub._getTarget()
        if t then Hub._doAttack(t, getPredictedPos(t)) end
    end,
})

Hub.LbStatus = secAura:Label("Status: —")
Hub.LbTarget = secAura:Label("Target: —")
Hub.LbCD     = secAura:Label("Cooldown: —")
Hub.LbPing   = secAura:Label("Ping: —")
Hub.LbItem   = secAura:Label("Item: —")

-- Aimbot — column 2
secAim:Toggle({
    Text     = "Enable Aimbot",
    Default  = false,
    Flag     = "aim_on",
})
secAim:Slider({
    Text     = "Smooth (1 = snap)",
    Min      = 1, Max = 20, Default = 8,
    Flag     = "aim_smooth",
})
secAim:Toggle({
    Text     = "Aim at Head",
    Default  = true,
    Flag     = "aim_head",
})
secAim:Toggle({
    Text     = "Apply Velocity Prediction",
    Default  = true,
    Flag     = "aim_pred",
})

-- Ping Prediction — column 2
secPred:Toggle({
    Text     = "Positional Prediction",
    Info     = "Extrapolates target position by ping/2 on attack",
    Default  = true,
    Flag     = "pred_on",
})
secPred:Toggle({
    Text     = "Ping-Aware Cooldown",
    Info     = "Fires early so attack packet lands on CD expiry",
    Default  = true,
    Flag     = "pred_cd",
})
secPred:Label("Fires early = packet lands on server CD beat")

-- ── VISUAL TAB ────────────────────────────────────────────────────────────────
local tabVisual = win:Tab({
    Name        = "Visual",
    Icon        = "scan-eye",
    Description = "ESP boxes, health bars, chams",
})

local secESP   = tabVisual:Section({ Title = "ESP",    Column = 1 })
local secChams = tabVisual:Section({ Title = "Chams",  Column = 2 })

-- ESP — column 1
secESP:Toggle({
    Text     = "Enable ESP",
    Default  = true,
    Flag     = "esp_on",
})
secESP:Toggle({
    Text     = "Boxes",
    Default  = true,
    Flag     = "esp_boxes",
})
secESP:Toggle({
    Text     = "Names",
    Default  = true,
    Flag     = "esp_names",
})
secESP:Toggle({
    Text     = "Health Bars",
    Default  = true,
    Flag     = "esp_hp",
})
secESP:Toggle({
    Text     = "Distance",
    Default  = true,
    Flag     = "esp_dist",
})
secESP:Toggle({
    Text     = "Tracers",
    Default  = false,
    Flag     = "esp_tracers",
})
secESP:Toggle({
    Text     = "Players Only",
    Default  = true,
    Flag     = "esp_players_only",
})
secESP:Slider({
    Text     = "Max Distance",
    Min      = 20, Max = 300, Default = 200,
    Suffix   = " st",
    Flag     = "esp_max_dist",
})

-- Chams — column 2
secChams:Toggle({
    Text     = "Enable Chams",
    Default  = false,
    Flag     = "hl_on",
})
secChams:Toggle({
    Text     = "Players Only",
    Default  = true,
    Flag     = "hl_players_only",
})
secChams:Label("Fill: red  Outline: yellow (defaults)")
secChams:Label("Color pickers: set via Flags in console")

-- ── UTILITY TAB ───────────────────────────────────────────────────────────────
local tabUtil = win:Tab({
    Name        = "Utility",
    Icon        = "activity",
    Description = "Stats, anti-AFK, misc",
})

local secStats = tabUtil:Section({ Title = "Player Info", Column = 1 })
local secMisc  = tabUtil:Section({ Title = "Misc",        Column = 2 })

Hub.LbKills = secStats:Label("Kills: —")
Hub.LbKS    = secStats:Label("Killstreak: —")
Hub.LbLevel = secStats:Label("Level: —")
Hub.LbEnt   = secStats:Label("Entities: —")
Hub.LbHeld  = secStats:Label("Held: —")
secStats:Button({
    Text       = "Refresh Stats",
    ButtonText = "Refresh",
    Callback   = function() Hub._stats() end,
})

secMisc:Toggle({
    Text     = "Anti-AFK",
    Default  = true,
    Flag     = "anti_afk",
})
secMisc:Toggle({
    Text     = "Auto Sprint",
    Info     = "May not persist server-side",
    Default  = false,
    Flag     = "auto_sprint",
})
secMisc:Divider()
secMisc:Label("ESP boxes use model world coords")
secMisc:Label("entity.position is internal engine space")

-- ── SETTINGS TAB ──────────────────────────────────────────────────────────────
local tabSet = win:Tab({
    Name        = "Settings",
    Icon        = "settings",
    Description = "Pause, panic stop, unload",
})

local secGen = tabSet:Section({ Title = "General", Column = 1 })

secGen:Toggle({
    Text     = "Pause All",
    Default  = false,
    Flag     = "pause_all",
})
secGen:Keybind({
    Text     = "Menu Keybind",
    Default  = Enum.KeyCode.RightShift,
    OnChanged = function(key) win:SetKeybind(key) end,
})
secGen:Button({
    Text       = "Panic Stop",
    ButtonText = "STOP",
    Callback   = function()
        Hub.Running = false
        win:Notify({ Type = "error", Title = "Panic Stop", Text = "All loops halted." })
        print("[BPHub] PANIC STOP")
    end,
})
secGen:Button({
    Text       = "Unload Hub",
    ButtonText = "Unload",
    Callback   = function() Hub.Unload() end,
})

-- ══════════════════════════════════════════════════════════════════════════════
--  LOGIC
-- ══════════════════════════════════════════════════════════════════════════════

local function getMyPos()
    local ok, p = pcall(MC.getPosition)
    return ok and p or nil
end

local function setLabel(lbl, txt)
    if lbl then pcall(function() lbl.Instance.Text = txt end) end
end

-- Pick best target within reach with optional FOV and mode filters.
function Hub._getTarget()
    local myPos = getMyPos()
    if not myPos then return nil end
    local reach    = F.ka_reach or 5
    local mode     = F.ka_mode or "Nearest"
    local pOnly    = F.ka_players_only ~= false
    local skipInv  = F.ka_skip_inv ~= false
    local skipSpec = F.ka_skip_spec ~= false
    local ok, views = pcall(ER.getEntityViewList_4)
    if not ok then return nil end
    local best, bv = nil, math.huge
    for _, e in ipairs(views) do
        if skipInv  and (e.isVanished or e.isInvisible or e.isHidden) then continue end
        if skipSpec and e.isSpectating then continue end
        if pOnly    and not e.player then continue end
        local d = (e.position - myPos).Magnitude
        if d > reach then continue end
        if F.ka_fov_on then
            local cam = Workspace.CurrentCamera
            if cam then
                local dot = (e.position - myPos).Unit:Dot(cam.CFrame.LookVector)
                if dot < math.cos(math.rad((F.ka_fov_angle or 90) / 2)) then continue end
            end
        end
        local val = (mode == "Lowest HP")  and (e.health or 20)  or
                    (mode == "Highest HP") and -(e.health or 20) or d
        if val < bv then bv = val best = e end
    end
    return best
end

-- Fire attack packet with optional predicted position.
function Hub._doAttack(entity, predictedPos)
    local aimPos = (F.pred_on and predictedPos) or entity.position
    pcall(Net.Fire, Net, "client_request_attack_4",
        entity.id,
        Vector3.new(0, (entity.boxHeight or 1.8) / 2, 0),
        ER.getLastUpdateTick(),
        aimPos,
        LS.ANY_TURN,
        entity.fromUpdateTick)
end

-- Refresh player info labels.
function Hub._stats()
    local a = LP:GetAttributes()
    setLabel(Hub.LbKills, "Kills: "       .. (a.kills       or "?"))
    setLabel(Hub.LbKS,    "Killstreak: "  .. (a.killstreak  or "?"))
    setLabel(Hub.LbLevel, "Level: "       .. (a.level       or "?"))
    setLabel(Hub.LbHeld,  "Held: "        .. tostring(a.heldItemId or "?"):sub(1, 24))
    local ok, v = pcall(ER.getEntityViewList_4)
    setLabel(Hub.LbEnt,   "Entities: "    .. (ok and #v or "?"))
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
    if not F.ka_on or F.pause_all then
        setLabel(Hub.LbStatus, "Status: OFF")
        return
    end
    local now    = tick()
    local pingMs = getPingMs()

    if now - lastCD > 1 then
        lastCD = now
        local ok, info = pcall(AS.getAttributeItemInfo)
        if ok and info then
            cdCache = (info.newerAttackSpeed and info.newerAttackSpeed > 0)
                      and 1 / info.newerAttackSpeed or 0.625
            setLabel(Hub.LbItem, "Item: " .. (info.displayName or "?"))
        end
        setLabel(Hub.LbPing, string.format("Ping: %dms  Pred: %s",
            pingMs, F.pred_on and "ON" or "OFF"))
        setLabel(Hub.LbCD,   string.format("CD: %.3fs  raw: %.3fs", cdCache, cdCache))
    end

    -- fire early by half RTT so the packet arrives on CD expiry
    local earlyBias = F.pred_cd and (pingMs / 1000 * 0.5) or 0
    local interval  = math.max(cdCache - earlyBias + (F.ka_delay or 50) / 1000, 0.05)

    if now - lastAtk < interval then return end

    local target = Hub._getTarget()
    if not target then
        setLabel(Hub.LbStatus, "Status: Searching…")
        setLabel(Hub.LbTarget, "Target: —")
        return
    end

    lastAtk = now
    local predicted = getPredictedPos(target)
    Hub._doAttack(target, predicted)

    local nm   = target.player and target.player.DisplayName or ("ent" .. tostring(target.id))
    local myP  = getMyPos()
    local dist = myP and math.floor((target.position - myP).Magnitude * 10) / 10 or 0
    local off  = math.floor((predicted - target.position).Magnitude * 100) / 100

    setLabel(Hub.LbStatus, "Status: Attacking")
    setLabel(Hub.LbTarget, string.format("→ %s  %.1fst  pred+%.2f", nm, dist, off))
end

-- ── AIMBOT ────────────────────────────────────────────────────────────────────
-- Smooth camera CFrame lerp toward target model center or head.
-- Uses entity.model.Position (Roblox world coords) for accuracy.

local function doAimbot()
    if not F.aim_on then return end
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local target = Hub._getTarget()
    if not target or not target.model then return end

    local aimPos
    if F.aim_head then
        aimPos = target.model.Position + Vector3.new(0, target.model.Size.Y * 0.35, 0)
    else
        aimPos = target.model.Position
    end

    if F.aim_pred then
        local vel   = estimateEntityVelocity(target.id)
        local pingS = getPingMs() / 1000
        if vel.Magnitude < 50 then
            aimPos = aimPos + Vector3.new(vel.X, 0, vel.Z) * pingS * 0.5
        end
    end

    local smooth   = math.clamp(F.aim_smooth or 8, 1, 20) / 20
    local targetCF = CFrame.lookAt(cam.CFrame.Position, aimPos)
    cam.CFrame     = cam.CFrame:Lerp(targetCF, smooth)
end

-- ── ESP ───────────────────────────────────────────────────────────────────────
-- Uses entity.model (BasePart, Size.Y ≈ 5.4, centered in world coords)
-- for accurate screen-space boxes.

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
        if not F.esp_on then return end
        local cam = Workspace.CurrentCamera
        if not cam then return end
        local vp     = cam.ViewportSize
        local boxCol = Color3.fromRGB(255, 60, 60)
        local txtCol = Color3.fromRGB(255, 255, 255)
        local maxD   = F.esp_max_dist or 200
        local pOnly  = F.esp_players_only ~= false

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

            local wCenter, wHalfH, wHalfW
            if e.model and e.model:IsA("BasePart") then
                wCenter = e.model.Position
                wHalfH  = e.model.Size.Y / 2
                wHalfW  = e.model.Size.X / 2
            else
                -- fallback to internal position + boxHeight
                wCenter = e.position + Vector3.new(0, (e.boxHeight or 1.8) / 2, 0)
                wHalfH  = (e.boxHeight or 1.8) / 2
                wHalfW  = 0.4
            end

            local topV = cam:WorldToViewportPoint(wCenter + Vector3.new(0,  wHalfH, 0))
            local botV = cam:WorldToViewportPoint(wCenter - Vector3.new(0,  wHalfH, 0))
            if topV.Z <= 0 and botV.Z <= 0 then continue end

            local myPos = getMyPos()
            local dist  = myPos and (e.position - myPos).Magnitude or 0
            if dist > maxD then continue end

            local top = Vector2.new(topV.X, topV.Y)
            local bot = Vector2.new(botV.X, botV.Y)
            local h   = math.max(bot.Y - top.Y, 2)
            local w   = math.max(h * (wHalfW / wHalfH), 8)

            if F.esp_boxes then
                local tl = Vector2.new(top.X - w/2, top.Y)
                local tr = Vector2.new(top.X + w/2, top.Y)
                local bl = Vector2.new(bot.X - w/2, bot.Y)
                local br = Vector2.new(bot.X + w/2, bot.Y)
                ln(tl, tr) ln(tr, br) ln(br, bl) ln(bl, tl)
            end

            if F.esp_hp and e.health then
                local pct  = math.clamp(e.health / 20, 0, 1)
                local bx   = top.X - w/2 - 5
                local hpC  = Color3.fromRGB(math.floor((1-pct)*255), math.floor(pct*255), 0)
                ln(Vector2.new(bx, top.Y), Vector2.new(bx, bot.Y), Color3.fromRGB(0,0,0), 3)
                ln(Vector2.new(bx, bot.Y - h*pct), Vector2.new(bx, bot.Y), hpC, 3)
            end

            local parts = {}
            if F.esp_names then
                table.insert(parts, e.player and e.player.DisplayName or ("ent" .. tostring(e.id):sub(1, 8)))
            end
            if F.esp_hp and e.health then
                table.insert(parts, math.floor(e.health) .. "HP")
            end
            if F.esp_dist then
                table.insert(parts, math.floor(dist) .. "st")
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

            if F.esp_tracers then
                ln(Vector2.new(vp.X/2, vp.Y), bot, boxCol, 1)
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
    local on    = F.hl_on    or false
    local pOnly = F.hl_players_only ~= false
    local ok, views = pcall(ER.getEntityViewList_4)
    if not ok then return end
    for _, e in ipairs(views) do
        if pOnly and not e.player then continue end
        if e.highlight then
            pcall(function()
                e.highlight.Enabled          = on
                e.highlight.FillColor        = Color3.fromRGB(255, 0, 0)
                e.highlight.OutlineColor     = Color3.fromRGB(255, 220, 0)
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
            if F.pause_all then return end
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
            print("[BPHub] loop err: " .. tostring(err))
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
    pcall(function() win:Destroy() end)
    getgenv().BPHub = nil
    print("[BPHub] unloaded")
end

win:Notify({ Type = "success", Title = "BPHub Loaded", Text = "Toggle: RightShift" })
Hub._stats()
print("[BPHub] Loaded OK — toggle: RightShift")
return Hub
