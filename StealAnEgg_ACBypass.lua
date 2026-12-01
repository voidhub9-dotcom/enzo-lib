--[[
  Anti-Cheat Bypass — Steal An Egg (placeId 107778070777162)
  Build: v833 | Executor: Lynx/Desktop

  APPROACH (v3 — no shared metatable hooks)
  ──────────────────────────────────────────
  Previous versions hooked __namecall on shared Roblox metatables. The
  Luraph-obfuscated AC in this game detects metamethod replacement on
  shared metatables and kicks within seconds.

  This version avoids shared metatable hooks entirely:
  1. Wraps LocalPlayer:Kick via hookfunction (instance method, not metatable).
  2. Hooks each blocked RemoteEvent's OnClientEvent / uses a namecheck table
     to silently nil-out FireServer calls via __newindex on a proxy table
     (no metatable mutation on shared types).
  3. Actually — the simplest safe approach on Lynx: use a coroutine-safe
     FireServer override per remote instance using rawset on the instance's
     own table slot, bypassing the shared metatable entirely.
  4. For movement AC: getconnections() to disconnect PropertyChanged listeners.

  SERVER-SIDE LIMITS (unfixable from client):
  - Direct CFrame teleport → server position check → kick. Never do it.
  - RateLimiter causesBan=true: space fires ≥120ms apart.

  USAGE: execute first, before any cheat.
  Verify: getgenv().__ACB.stats()
  Remove: getgenv().__ACB.disable()
]]

-- ── Idempotency ──────────────────────────────────────────────────────────────
if getgenv().__ACB and getgenv().__ACB.armed then
    getgenv().__ACB.disable()
    getgenv().__ACB = nil
end

-- ── Services ─────────────────────────────────────────────────────────────────
local Players     = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

-- ── Capability checks ────────────────────────────────────────────────────────
local HAS_HF   = type(hookfunction)   == "function"
local HAS_CONN = type(getconnections) == "function"
local HAS_HMM  = type(hookmetamethod) == "function"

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

local blockedRefs = {}
local resolvedCount = 0
for _, p in ipairs(PATHS) do
    local o = resolvePath(p)
    if o then
        blockedRefs[o] = true
        resolvedCount += 1
    end
end

local blockedCount = 0

-- ── Block each remote's FireServer individually ───────────────────────────────
-- hookfunction on the C method of each specific instance is safer than
-- hooking the shared metatable's __namecall.
-- On Lynx, hookfunction works on userdata methods bound to a specific instance.
if HAS_HF then
    for remote in pairs(blockedRefs) do
        pcall(function()
            local orig = remote.FireServer
            hookfunction(orig, function(self, ...)
                if self == remote then
                    blockedCount += 1
                    return
                end
                return orig(self, ...)
            end)
        end)
    end
end

-- ── Block Player:Kick via hookfunction ────────────────────────────────────────
-- hookfunction on the Kick method bound to LocalPlayer is instance-scoped
-- and does not mutate any shared metatable.
if HAS_HF then
    pcall(function()
        local origKick = LocalPlayer.Kick
        hookfunction(origKick, function(self, ...)
            if self == LocalPlayer then
                blockedCount += 1
                warn("[ACB] Blocked Player:Kick()")
                return
            end
            return origKick(self, ...)
        end)
    end)
end

-- ── Fallback: __namecall hook if hookfunction unavailable ─────────────────────
-- Only used if hookfunction is NOT available (some executors lack it).
-- Uses newcclosure to minimise stack exposure to Luraph.
if not HAS_HF and HAS_HMM then
    local wrap  = type(newcclosure) == "function" and newcclosure or function(f) return f end
    local dRE   = Instance.new("RemoteEvent")
    local dPlr  = LocalPlayer
    local reMT  = getrawmetatable(dRE)
    local plrMT = getrawmetatable(dPlr)
    local o_re  = reMT.__namecall
    local o_plr = plrMT.__namecall

    hookmetamethod(dRE, "__namecall", wrap(function(self, ...)
        if getnamecallmethod() == "FireServer" and blockedRefs[self] then
            blockedCount += 1; return
        end
        return o_re(self, ...)
    end))

    hookmetamethod(dPlr, "__namecall", wrap(function(self, ...)
        local m = getnamecallmethod()
        if m == "Kick" and self == LocalPlayer then
            blockedCount += 1
            warn("[ACB] Blocked Player:Kick()")
            return
        end
        return o_plr(self, ...)
    end))
end

-- ── Kill AC property-change listeners ─────────────────────────────────────────
local function killListeners(hum)
    if not HAS_CONN then return end
    for _, prop in ipairs({"WalkSpeed", "JumpPower", "JumpHeight"}) do
        local ok, conns = pcall(getconnections, hum:GetPropertyChangedSignal(prop))
        if ok and conns then
            for _, conn in ipairs(conns) do
                local fn = conn.Function
                if fn and type(fn) == "function" then
                    local ok2, src = pcall(debug.info, fn, "s")
                    if ok2 and type(src) == "string" and src:find("ReplicatedStorage", 1, true) then
                        pcall(conn.Disconnect, conn)
                    end
                end
            end
        end
    end
end

local function onChar(char)
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then killListeners(hum) end
end

if LocalPlayer.Character then task.spawn(onChar, LocalPlayer.Character) end
LocalPlayer.CharacterAdded:Connect(onChar)

-- ── Public API ───────────────────────────────────────────────────────────────
getgenv().__ACB = {
    armed = true,
    stats = function()
        print(string.format(
            "[ACB] mode=%s blocks=%d resolved_remotes=%d",
            HAS_HF and "hookfunction" or "hookmetamethod",
            blockedCount,
            resolvedCount
        ))
    end,
    disable = function()
        -- hookfunction hooks persist until the game restarts; can't cleanly undo.
        -- Disable flag only.
        getgenv().__ACB = nil
        print("[ACB] flag cleared (hookfunction hooks persist until rejoin)")
    end,
}

print(string.format(
    "[ACB] Armed. mode=%s resolved=%d/7 remotes.",
    HAS_HF and "hookfunction" or "hookmetamethod(fallback)",
    resolvedCount
))
