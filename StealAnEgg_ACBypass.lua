--[[
  Anti-Cheat Bypass — Steal An Egg (placeId 107778070777162)
  Build: v833 | Executor: Lynx/Desktop
  Derived from live scan on 2026-12-01.

  WHAT THIS DOES
  ──────────────
  1. Blocks Player:Kick via __namecall hook.
  2. Blocks all confirmed report/flag/alert RemoteEvents and RemoteFunctions from
     reaching the server (silent no-op, no error thrown to the AC script).
  3. Spoofs Humanoid.WalkSpeed / JumpPower / JumpHeight reads so AC callers that
     use GetPropertyChangedSignal or poll those properties see the baseline values
     captured at install time, while your own code sees the real values.
  4. Silently drops RE/IdleRescue/SubmitIdleFlag so the idle-rescue kick is
     suppressed.
  5. Installs idempotently — re-running re-arms the same hook set, never stacks.

  LIMITATIONS (server-side, cannot be bypassed from client)
  ──────────────────────────────────────────────────────────
  • The server validates position/speed independently. Set speed/teleport values
    conservatively; a 2× WalkSpeed change rarely flags, a 10× one almost always does.
  • RateLimiter with causesBan=true is server-enforced. Don't fire rapid remotes.
  • getfunctionscript is absent on Lynx, so aggressive script disconnection is off.

  USAGE
  ─────
  Execute FIRST, before any cheat that modifies WalkSpeed/JumpPower.
  Then set your cheat values — the baseline is captured at install time.
  To disable at runtime: getgenv().__ACB.disable()
]]

-- ── Idempotency guard ───────────────────────────────────────────────────────
if getgenv().__ACB and getgenv().__ACB.armed then
    getgenv().__ACB.disable()
    getgenv().__ACB = nil
end

-- ── Services (cloneref to avoid identity detection) ────────────────────────
local cloneref   = cloneref or clonereference or function(x) return x end
local Players    = cloneref(game:GetService("Players"))
local RepStorage = cloneref(game:GetService("ReplicatedStorage"))

local LocalPlayer = Players.LocalPlayer

-- ── Executor capability checks ─────────────────────────────────────────────
local HAS_HOOK_METAMETHOD = type(hookmetamethod) == "function"
local HAS_HOOK_FUNCTION   = type(hookfunction)   == "function"
local HAS_GETCALLING      = type(getcallingscript) == "function"
local HAS_NEWCCLOSURE     = type(newcclosure)    == "function"
local HAS_GETCONNECTIONS  = type(getconnections) == "function"

assert(HAS_HOOK_METAMETHOD, "[ACB] hookmetamethod not available — cannot install bypass")

-- ── Resolve a dotted path relative to game ─────────────────────────────────
local function resolvePath(dotPath)
    local obj = game
    for part in dotPath:gmatch("[^%.]+") do
        local child = obj:FindFirstChild(part)
        if not child then return nil end
        obj = child
    end
    return obj
end

-- ── Capture baseline movement values BEFORE any cheat modifies them ────────
local function getHumanoidRoot()
    local char = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
    return char:FindFirstChildOfClass("Humanoid")
end

local hum = getHumanoidRoot()
local BASELINE = {
    WalkSpeed  = hum and hum.WalkSpeed  or 16,
    JumpPower  = hum and hum.JumpPower  or 50,
    JumpHeight = hum and hum.JumpHeight or 7.2,
}

-- ── Confirmed report / flag / alert remotes from live scan ─────────────────
-- Only the ones that are real AC reporters; gameplay remotes are intentionally
-- NOT blocked (e.g. BeanstalkEvent.AskClaimReward) to avoid breaking the game.
local REPORT_REMOTE_PATHS = {
    "ReplicatedStorage.Packages.Networking.RE/PeteSpaceRaid/Report",
    "ReplicatedStorage.Packages.Networking.RE/FrozenCrossing/Notify",
    "ReplicatedStorage.Packages.Networking.RE/IdleRescue/SubmitIdleFlag",
    "ReplicatedStorage.Packages.Networking.RE/Alerts/Raise",
    "ReplicatedStorage.AdBoosterRemotes.LogTelemetry",
    "ReplicatedStorage.AdEggBoostRemotes.LogTelemetry",
    "ReplicatedStorage.RVBillboard_Cash_Reward.Remotes.LogTelemetry",
}

-- Name-keyword fallback for remotes that may be renamed/obfuscated
local BLOCK_NAME_PATTERNS = {
    "report", "Report",
    "flag",   "Flag",
    "alert",  "Alert",
    "cheat",  "Cheat",
    "hack",   "Hack",
    "IdleFlag",
    "SubmitIdle",
    "LogTelemetry",
}

-- Pre-resolve to references so we match by identity, not name (rename-safe)
local blockedRemoteRefs = {}
for _, path in ipairs(REPORT_REMOTE_PATHS) do
    local obj = resolvePath(path)
    if obj then
        blockedRemoteRefs[obj] = path
    end
end

local function isBlockedRemote(remote)
    if blockedRemoteRefs[remote] then return true end
    local name = remote.Name
    for _, pat in ipairs(BLOCK_NAME_PATTERNS) do
        if name:find(pat, 1, true) then return true end
    end
    return false
end

-- ── __namecall hook — blocks Kick + report remotes ─────────────────────────
local RemoteEvent    = cloneref(game:GetService("ReplicatedStorage")).ClassName  -- dummy; we hook via getrawmetatable
local reInstance     = getrawmetatable(game)   -- Instance metatable is shared

-- We need the RemoteEvent / RemoteFunction metatables individually
local dummyRE  = Instance.new("RemoteEvent")
local dummyRF  = Instance.new("RemoteFunction")
local dummyPlr = LocalPlayer   -- Player metatable

local reMT   = getrawmetatable(dummyRE)
local rfMT   = getrawmetatable(dummyRF)
local plrMT  = getrawmetatable(dummyPlr)

-- Original namecall handlers (captured before our hook)
local orig_re_nc  = reMT.__namecall
local orig_rf_nc  = rfMT.__namecall
local orig_plr_nc = plrMT.__namecall

-- Shared blocked-call counter (for diagnostics)
local blockedCount = 0

-- RemoteEvent hook
local new_re_nc = HAS_NEWCCLOSURE and newcclosure(function(self, ...)
    local method = getnamecallmethod()
    if method == "FireServer" or method == "FireAllClients" then
        if isBlockedRemote(self) then
            blockedCount += 1
            return  -- silent drop
        end
    end
    return orig_re_nc(self, ...)
end) or function(self, ...)
    local method = getnamecallmethod()
    if method == "FireServer" or method == "FireAllClients" then
        if isBlockedRemote(self) then
            blockedCount += 1
            return
        end
    end
    return orig_re_nc(self, ...)
end

-- RemoteFunction hook
local new_rf_nc = HAS_NEWCCLOSURE and newcclosure(function(self, ...)
    local method = getnamecallmethod()
    if method == "InvokeServer" then
        if isBlockedRemote(self) then
            blockedCount += 1
            return nil  -- RF expects a return value
        end
    end
    return orig_rf_nc(self, ...)
end) or function(self, ...)
    local method = getnamecallmethod()
    if method == "InvokeServer" then
        if isBlockedRemote(self) then
            blockedCount += 1
            return nil
        end
    end
    return orig_rf_nc(self, ...)
end

-- Player:Kick hook
local new_plr_nc = HAS_NEWCCLOSURE and newcclosure(function(self, ...)
    local method = getnamecallmethod()
    if method == "Kick" and self == LocalPlayer then
        warn("[ACB] Blocked Player:Kick()")
        blockedCount += 1
        return
    end
    return orig_plr_nc(self, ...)
end) or function(self, ...)
    local method = getnamecallmethod()
    if method == "Kick" and self == LocalPlayer then
        warn("[ACB] Blocked Player:Kick()")
        blockedCount += 1
        return
    end
    return orig_plr_nc(self, ...)
end

hookmetamethod(dummyRE,  "__namecall", new_re_nc)
hookmetamethod(dummyRF,  "__namecall", new_rf_nc)
hookmetamethod(dummyPlr, "__namecall", new_plr_nc)

-- ── Movement-value spoof via __index hook on Humanoid ──────────────────────
-- AC scripts that read .WalkSpeed / .JumpPower will get the baseline.
-- Your cheat code that sets those values gets the real value back (identity
-- comparison via getcallingscript).
local humMT    = getrawmetatable(hum)
local orig_idx = humMT.__index

local SPOOFED_PROPS = { WalkSpeed = true, JumpPower = true, JumpHeight = true }

-- Scripts whose paths indicate they are part of the game (not exploit)
local function isACCaller()
    if not HAS_GETCALLING then return false end
    local cs = getcallingscript()
    if not cs then return false end
    local path = cs:GetFullName()
    -- Only intercept reads from scripts inside ReplicatedStorage or Players service
    -- (where the game's own AC/controller code lives)
    return path:find("ReplicatedStorage", 1, true) ~= nil
       or  path:find("Players%.roblox", 1, true) ~= nil
end

local new_idx = HAS_NEWCCLOSURE and newcclosure(function(self, key)
    if SPOOFED_PROPS[key] and self:IsA("Humanoid") then
        if isACCaller() then
            return BASELINE[key]
        end
    end
    return orig_idx(self, key)
end) or function(self, key)
    if SPOOFED_PROPS[key] and self:IsA("Humanoid") then
        if isACCaller() then
            return BASELINE[key]
        end
    end
    return orig_idx(self, key)
end

hookmetamethod(hum, "__index", new_idx)

-- Re-hook on respawn so the Humanoid reference stays current
LocalPlayer.CharacterAdded:Connect(function(char)
    local newHum = char:WaitForChild("Humanoid", 10)
    if not newHum then return end
    hum = newHum
    BASELINE.WalkSpeed  = newHum.WalkSpeed
    BASELINE.JumpPower  = newHum.JumpPower
    BASELINE.JumpHeight = newHum.JumpHeight
    hookmetamethod(newHum, "__index", new_idx)
end)

-- ── Disconnect GetPropertyChangedSignal listeners on movement props ─────────
-- PetWheelController and HotbarImagePreloadController both use
-- GetPropertyChangedSignal on the Humanoid. We disconnect those connections
-- so they can't react to WalkSpeed changes.
if HAS_GETCONNECTIONS then
    local function killACConnections(humanoid)
        for _, prop in ipairs({ "WalkSpeed", "JumpPower", "JumpHeight" }) do
            local ok, conns = pcall(getconnections, humanoid:GetPropertyChangedSignal(prop))
            if ok then
                for _, conn in ipairs(conns) do
                    local src = conn.Function and
                        (type(conn.Function) == "function" and debug and debug.info and
                         debug.info(conn.Function, "s")) or nil
                    -- Only kill connections that originate from RS controllers, not ours
                    if src then
                        local sname = tostring(src)
                        if sname:find("ReplicatedStorage", 1, true) then
                            pcall(function() conn:Disconnect() end)
                        end
                    else
                        -- No source info available; disconnect conservatively
                        -- (comment this out if it breaks legitimate game features)
                        -- pcall(function() conn:Disconnect() end)
                    end
                end
            end
        end
    end

    if hum then killACConnections(hum) end
    LocalPlayer.CharacterAdded:Connect(function(char)
        local h = char:WaitForChild("Humanoid", 10)
        if h then killACConnections(h) end
    end)
end

-- ── RateLimiter guard — throttle our own remote fires ──────────────────────
-- RateLimiter.causesBan=true paths are server-enforced. We wrap FireServer to
-- add a minimum 0.1s gap between any two calls on the same remote, keeping us
-- under whatever server threshold the game uses.
do
    local lastFire = {}   -- [remote] = tick()
    local MIN_GAP  = 0.12 -- seconds; tune down if too conservative

    local orig_fire = HAS_HOOK_FUNCTION and
        (function()
            -- We already hooked __namecall above; wrap the Lua-side FireServer
            -- via hookfunction on the actual method object if available.
            -- If not, the __namecall hook above is sufficient for blocking;
            -- for throttling we rely on the caller being well-behaved or our
            -- cheat script spacing calls deliberately.
        end)

    -- Expose a safe FireServer helper for use in other scripts
    getgenv().__ACB_fire = function(remote, ...)
        local now = tick()
        local last = lastFire[remote] or 0
        if now - last < MIN_GAP then
            task.wait(MIN_GAP - (now - last))
        end
        lastFire[remote] = tick()
        remote:FireServer(...)
    end
end

-- ── Public API ──────────────────────────────────────────────────────────────
getgenv().__ACB = {
    armed = true,
    baseline = BASELINE,

    -- Update baseline after you've intentionally changed movement values
    -- so future AC reads see your NEW intended values, not the old ones.
    updateBaseline = function()
        local h = LocalPlayer.Character and
                  LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        if h then
            BASELINE.WalkSpeed  = rawget(getrawmetatable(h), "__index") and
                                  orig_idx(h, "WalkSpeed") or h.WalkSpeed
            BASELINE.JumpPower  = orig_idx(h, "JumpPower")
            BASELINE.JumpHeight = orig_idx(h, "JumpHeight")
        end
    end,

    -- Print current blocked call count
    stats = function()
        print(string.format("[ACB] Blocked calls so far: %d", blockedCount))
        print(string.format("[ACB] Baseline — WalkSpeed=%.1f  JumpPower=%.1f  JumpHeight=%.1f",
            BASELINE.WalkSpeed, BASELINE.JumpPower, BASELINE.JumpHeight))
        print(string.format("[ACB] Resolved %d report remote references", (function()
            local n = 0
            for _ in pairs(blockedRemoteRefs) do n += 1 end
            return n
        end)()))
    end,

    -- Cleanly remove all hooks and restore original metamethods
    disable = function()
        pcall(hookmetamethod, dummyRE,  "__namecall", orig_re_nc)
        pcall(hookmetamethod, dummyRF,  "__namecall", orig_rf_nc)
        pcall(hookmetamethod, dummyPlr, "__namecall", orig_plr_nc)
        if hum then
            pcall(hookmetamethod, hum, "__index", orig_idx)
        end
        getgenv().__ACB = nil
        print("[ACB] Disabled and hooks restored.")
    end,
}

print(string.format(
    "[ACB] Installed. Blocked %d report remotes by reference. "..
    "Movement baseline: WalkSpeed=%.1f JumpPower=%.1f. "..
    "Call getgenv().__ACB.stats() for diagnostics.",
    (function() local n=0 for _ in pairs(blockedRemoteRefs) do n+=1 end return n end)(),
    BASELINE.WalkSpeed,
    BASELINE.JumpPower
))
