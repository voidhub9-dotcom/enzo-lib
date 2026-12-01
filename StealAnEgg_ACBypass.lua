--[[
  Anti-Cheat Bypass — Steal An Egg (placeId 107778070777162)
  Build: v833 | Executor: Lynx/Desktop

  WHAT THIS DOES
  1. Blocks Player:Kick via __namecall hook.
  2. Blocks all confirmed report/flag/alert RemoteEvents and RemoteFunctions.
  3. Disconnects GetPropertyChangedSignal AC listeners on WalkSpeed/JumpPower.
  4. Installs idempotently — re-running re-arms, never stacks.

  DOES NOT hook Humanoid.__index (shared metatable — too expensive on Lynx,
  freezes executor). Instead it kills the AC's property-change listeners.

  USAGE: execute FIRST, before any cheat that modifies WalkSpeed/JumpPower.
  To check: getgenv().__ACB.stats()
  To remove: getgenv().__ACB.disable()

  SERVER-SIDE LIMITS (cannot bypass from client):
  - Position teleports trigger server-side position validation → kick.
    Never set hrp.CFrame directly. Use in-game movement only.
  - RateLimiter causesBan=true: space remote fires ≥120ms apart.
]]

-- ── Idempotency ─────────────────────────────────────────────────────────────
if getgenv().__ACB and getgenv().__ACB.armed then
    getgenv().__ACB.disable()
    getgenv().__ACB = nil
end

-- ── Services ─────────────────────────────────────────────────────────────────
local cloneref    = cloneref or function(x) return x end
local Players     = cloneref(game:GetService("Players"))
local LocalPlayer = Players.LocalPlayer

-- ── Capability checks ────────────────────────────────────────────────────────
assert(type(hookmetamethod) == "function", "[ACB] hookmetamethod unavailable")
local HAS_NCC  = type(newcclosure)    == "function"
local HAS_CONN = type(getconnections) == "function"

local wrap = HAS_NCC and newcclosure or function(f) return f end

-- ── Path resolver ────────────────────────────────────────────────────────────
local function resolvePath(p)
    local obj = game
    for part in p:gmatch("[^%.]+") do
        local c = obj:FindFirstChild(part)
        if not c then return nil end
        obj = c
    end
    return obj
end

-- ── Confirmed report remotes ─────────────────────────────────────────────────
local PATHS = {
    "ReplicatedStorage.Packages.Networking.RE/PeteSpaceRaid/Report",
    "ReplicatedStorage.Packages.Networking.RE/FrozenCrossing/Notify",
    "ReplicatedStorage.Packages.Networking.RE/IdleRescue/SubmitIdleFlag",
    "ReplicatedStorage.Packages.Networking.RE/Alerts/Raise",
    "ReplicatedStorage.AdBoosterRemotes.LogTelemetry",
    "ReplicatedStorage.AdEggBoostRemotes.LogTelemetry",
    "ReplicatedStorage.RVBillboard_Cash_Reward.Remotes.LogTelemetry",
}
local PATS = {
    "Report","report","Flag","flag","Alert","alert",
    "Cheat","cheat","Hack","hack","IdleFlag","SubmitIdle","LogTelemetry",
}

local blockedRefs = {}
for _, p in ipairs(PATHS) do
    local o = resolvePath(p)
    if o then blockedRefs[o] = true end
end

local function isBlocked(remote)
    if blockedRefs[remote] then return true end
    local n = remote.Name
    for _, pat in ipairs(PATS) do
        if n:find(pat, 1, true) then return true end
    end
    return false
end

-- ── __namecall hooks ──────────────────────────────────────────────────────────
-- One dummy instance per type to reach the shared metatable.
-- IMPORTANT: hooks are silent (no warn/print on every pass) to avoid
-- flooding the executor with output on high-frequency remote calls.
local dRE  = Instance.new("RemoteEvent")
local dRF  = Instance.new("RemoteFunction")
local dPlr = LocalPlayer

local reMT  = getrawmetatable(dRE)
local rfMT  = getrawmetatable(dRF)
local plrMT = getrawmetatable(dPlr)

local o_re  = reMT.__namecall
local o_rf  = rfMT.__namecall
local o_plr = plrMT.__namecall

local blockedCount = 0

hookmetamethod(dRE, "__namecall", wrap(function(self, ...)
    if getnamecallmethod() == "FireServer" and isBlocked(self) then
        blockedCount += 1
        return
    end
    return o_re(self, ...)
end))

hookmetamethod(dRF, "__namecall", wrap(function(self, ...)
    if getnamecallmethod() == "InvokeServer" and isBlocked(self) then
        blockedCount += 1
        return nil
    end
    return o_rf(self, ...)
end))

hookmetamethod(dPlr, "__namecall", wrap(function(self, ...)
    local m = getnamecallmethod()
    if m == "Kick" and self == LocalPlayer then
        blockedCount += 1
        warn("[ACB] Blocked Kick()")
        return
    end
    return o_plr(self, ...)
end))

-- ── Kill AC property-change listeners (instead of __index hook) ───────────────
-- PetWheelController and HotbarImagePreloadController listen to
-- WalkSpeed/JumpPower via GetPropertyChangedSignal. Disconnect those.
-- We do NOT hook Humanoid.__index — that metatable is shared across ALL
-- Humanoids in the game and fires thousands of times per second → executor freeze.
local function killACListeners(hum)
    if not HAS_CONN then return end
    for _, prop in ipairs({"WalkSpeed", "JumpPower", "JumpHeight"}) do
        local ok, conns = pcall(getconnections, hum:GetPropertyChangedSignal(prop))
        if ok and conns then
            for _, conn in ipairs(conns) do
                -- Only disconnect connections whose source is in ReplicatedStorage
                local fn = conn.Function
                if fn and type(fn) == "function" then
                    local ok2, src = pcall(function()
                        return debug and debug.info and debug.info(fn, "s") or ""
                    end)
                    if ok2 and type(src) == "string" and src:find("ReplicatedStorage", 1, true) then
                        pcall(conn.Disconnect, conn)
                    end
                end
            end
        end
    end
end

local function hookCharacter(char)
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then killACListeners(hum) end
end

if LocalPlayer.Character then
    task.spawn(hookCharacter, LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(hookCharacter)

-- ── Public API ───────────────────────────────────────────────────────────────
getgenv().__ACB = {
    armed = true,
    stats = function()
        local n = 0; for _ in pairs(blockedRefs) do n += 1 end
        print(string.format("[ACB] blocks=%d resolved_remotes=%d", blockedCount, n))
    end,
    disable = function()
        pcall(hookmetamethod, dRE,  "__namecall", o_re)
        pcall(hookmetamethod, dRF,  "__namecall", o_rf)
        pcall(hookmetamethod, dPlr, "__namecall", o_plr)
        getgenv().__ACB = nil
        print("[ACB] disabled")
    end,
}

do
    local n = 0; for _ in pairs(blockedRefs) do n += 1 end
    print(string.format("[ACB] Armed. %d report remotes blocked by reference.", n))
end
