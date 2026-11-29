-- Config & State Setup
getgenv().FishmanState = getgenv().FishmanState or {}
-- Version 3.9
-- ======================================================================
-- 🛑 GLOBAL SETUP & DUPLICATE PREVENTION
-- ======================================================================
local env = getgenv and getgenv() or shared
local GlobalMem = env
if env.Fishman_StopPrevious then
    pcall(env.Fishman_StopPrevious)
end
if env.Fishman_DestroyUI then
    pcall(env.Fishman_DestroyUI)
end
pcall(function()
    for _, v in ipairs(game:GetService("CoreGui"):GetChildren()) do
        if v.Name == "FishmanHubCustom" or v.Name == "FishmanNotify" then
            v:Destroy()
        end
    end
    local lp = game:GetService("Players").LocalPlayer
    if lp then
        local pGui = lp:FindFirstChild("PlayerGui")
        if pGui then
            for _, v in ipairs(pGui:GetChildren()) do
                if v.Name == "FishmanHubCustom" or v.Name == "FishmanNotify" then
                    v:Destroy()
                end
            end
        end
    end
end)

env.FishmanScriptServer = game.JobId

-- Disconnect any dangling connections from prior execution before resetting connection table
if getgenv().FishmanState and getgenv().FishmanState.disconnectAll then
    pcall(getgenv().FishmanState.disconnectAll)
end

getgenv().FishmanState._running = true
getgenv().FishmanState._isEmergencyPaused = false
getgenv().FishmanState._potatoGraphicsActive = false
getgenv().FishmanState._connections = {}

getgenv().FishmanState.addConn = function(conn)
    if not conn then return nil end
    table.insert(getgenv().FishmanState._connections, conn)
    return conn
end

getgenv().FishmanState.removeConn = function(conn)
    if not conn then return end
    pcall(function() if conn.Connected then conn:Disconnect() end end)
    local idx = table.find(getgenv().FishmanState._connections, conn)
    if idx then table.remove(getgenv().FishmanState._connections, idx) end
end

getgenv().FishmanState.disconnectAll = function()
    for _, c in ipairs(getgenv().FishmanState._connections) do
        if c then
            pcall(function()
                if c.Connected then c:Disconnect() end
            end)
        end
    end
    table.clear(getgenv().FishmanState._connections)
end

-- Baseline StopPrevious handler so that even in Lobby mode, re-executions clean up safely
env.Fishman_StopPrevious = function()
    getgenv().FishmanState._running = false
    if getgenv().FishmanState.disconnectAll then
        getgenv().FishmanState.disconnectAll()
    end
end

local mySession = getgenv().FishmanSession or 0

print("--- [Fishman] Unified Script Starting ---")
if not game:IsLoaded() then game.Loaded:Wait() end

-- 📉 Ensure Graphics Quality bar is Level 1 on load
pcall(function()
    settings().Rendering.QualityLevel = 1
end)
pcall(function()
    local ugs = UserSettings():GetService("UserGameSettings")
    ugs.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel1
end)

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer

while not LocalPlayer do
    task.wait(0.5)
    LocalPlayer = Players.LocalPlayer
end

if type(setwindowtitle) == "function" then
    pcall(setwindowtitle, "Roblox - " .. tostring(LocalPlayer.Name))
end

-- Graceful exit handler on client leave (deduplicated across reloads)
if getgenv()._FishmanExitConn then
    pcall(function() getgenv()._FishmanExitConn:Disconnect() end)
    getgenv()._FishmanExitConn = nil
end
pcall(function()
    getgenv()._FishmanExitConn = Players.PlayerRemoving:Connect(function(plr)
        if plr == LocalPlayer then
            if getgenv().FishmanState and getgenv().FishmanState.SaveConfig then
                pcall(getgenv().FishmanState.SaveConfig)
            end
        end
    end)
end)

-- 🔒 Disable Shift Lock
pcall(function()
    LocalPlayer.DevEnableMouseLock = false
    getgenv().FishmanState.addConn(LocalPlayer:GetPropertyChangedSignal("DevEnableMouseLock"):Connect(function()
        if LocalPlayer.DevEnableMouseLock then LocalPlayer.DevEnableMouseLock = false end
    end))
end)

local isAppShuttingDown = false
getgenv().FishmanState.CloseRobloxApp = function(reason)
    if isAppShuttingDown then return end
    if getgenv().FishmanState.isScriptTeleporting then return end
    if GlobalMem.FishmanCloseOnDisconnect == false then return end
    isAppShuttingDown = true
    warn(string.format("[Fishman Safeguard] %s -> Shutting down Roblox App...", tostring(reason)))
    getgenv().FishmanState._running = false
    if getgenv().FishmanState.SaveConfig then pcall(getgenv().FishmanState.SaveConfig) end
    if getgenv().FishmanState.disconnectAll then pcall(getgenv().FishmanState.disconnectAll) end
    if env.Fishman_DestroyUI then pcall(env.Fishman_DestroyUI) end
    task.wait(0.3)
    pcall(function() game:Shutdown() end)
    task.wait(0.5)
    pcall(function()
        local exitFn = os.exit or exit
        if exitFn then exitFn() end
    end)
end

getgenv().FishmanState.TriggerSafeguardShutdown = function(reason)
    warn("[Fishman] WIFI SAFEGUARD TRIGGERED: " .. tostring(reason))
    getgenv().FishmanState._running = false
    getgenv().FishmanState.disconnectAll()
    if env.Fishman_DestroyUI then pcall(env.Fishman_DestroyUI) end
    if GlobalMem.FishmanCloseOnDisconnect ~= false and getgenv().FishmanState.CloseRobloxApp then
        getgenv().FishmanState.CloseRobloxApp(reason)
    end
end

getgenv().FishmanState.targetPlaceId = 1730877806
getgenv().FishmanState.isLobby = (game.PlaceId == getgenv().FishmanState.targetPlaceId)

-- Robust network/weak wifi safeguard: wait for essential player instances with strict bounded timeouts
print("[Fishman] Waiting for weak connection safeguard (" .. (getgenv().FishmanState.isLobby and "Lobby PlayerGui" or "Character & PlayerGui") .. ")...")
local safeguardDeadline = os.clock() + 60

if not getgenv().FishmanState.isLobby then
    local character = LocalPlayer.Character
    while not character and (os.clock() - (safeguardDeadline - 60)) < 60 do
        if getgenv().FishmanSession ~= mySession then return end
        task.wait(0.25)
        character = LocalPlayer.Character
    end
    if not character then
        getgenv().FishmanState.TriggerSafeguardShutdown("Character failed to spawn within 60 seconds.")
        return
    end
    if not character:FindFirstChild("HumanoidRootPart") then
        local remaining = math.max(5, safeguardDeadline - os.clock())
        local hrp = character:WaitForChild("HumanoidRootPart", remaining)
        if not hrp then
            getgenv().FishmanState.TriggerSafeguardShutdown("HumanoidRootPart failed to load within 60 seconds.")
            return
        end
    end
end

if not LocalPlayer:FindFirstChild("PlayerGui") then
    local remaining = math.max(5, safeguardDeadline - os.clock())
    local gui = LocalPlayer:WaitForChild("PlayerGui", remaining)
    if not gui then
        getgenv().FishmanState.TriggerSafeguardShutdown("PlayerGui failed to load within 60 seconds.")
        return
    end
end

task.wait(getgenv().FishmanState.isLobby and 0.5 or 2)
print("[Fishman] Game fully loaded!")

getgenv().FishmanState.AccountConfigs = {
    ["ReneButterbones"] = { code = "qj1ttW4JG1", dest = "Second Sea" },
    ["BarriacadedAlex"] = { code = "vcvq1Xp6GC", dest = "Second Sea" },
    ["pc_Romer900"] = { code = "dmNfaqsjjj", dest = "Second Sea" },
    ["LumpiangToge234"] = { code = "MCVwx2gvJv", dest = "Second Sea" },
    ["TuronLovers"] = { code = "tirAZ2rx2s", dest = "Second Sea" },
    ["SiomaiRice12369"] = { code = "dTuByY1k0O", dest = "Second Sea" },
    ["Haswell128"] = { code = "IxM1NarToN", dest = "Second Sea" },
    ["KamiSiRene"] = { code = "CnHpO5Kwa9", dest = "Second Sea" },
    ["LumpiangChina"] = { code = "gVKAsClzbt", dest = "Second Sea" },
    ["BeeswarmTensei"] = { code = "UO4gc2IyTY", dest = "Second Sea" }
}

-- ======================================================================
-- ⚙️ CONFIGURATION SYSTEM
-- ======================================================================
local configFileName = "FishmanConfig_" .. tostring(LocalPlayer.UserId) .. ".json"

local isFreshStart = true
local savedData = nil
pcall(function()
    if isfile and readfile and isfile(configFileName) then
        local decoded = HttpService:JSONDecode(readfile(configFileName))
        if type(decoded) == "table" then
            savedData = decoded
            if tonumber(savedData.LastTeleportTime) and (os.time() - tonumber(savedData.LastTeleportTime) < 180) then
                isFreshStart = false
            end
        end
    end
end)
if getgenv().FishmanQOT_Active then isFreshStart = false end

-- Always load persistent preferences from savedData first
if savedData then
    if type(savedData.FishmanPSCodeHistory) == "table" then GlobalMem.FishmanPSCodeHistory = savedData.FishmanPSCodeHistory end
    if savedData.FishmanBaitType ~= nil then GlobalMem.FishmanBaitType = savedData.FishmanBaitType end
    if savedData.FishmanCloseOnDisconnect ~= nil then GlobalMem.FishmanCloseOnDisconnect = savedData.FishmanCloseOnDisconnect end
    if GlobalMem.FishmanAutoSpawnShip == nil and savedData.FishmanAutoSpawnShip ~= nil then
        GlobalMem.FishmanAutoSpawnShip = savedData.FishmanAutoSpawnShip
    end
    if savedData.LastTeleportTime ~= nil and GlobalMem.LastTeleportTime == nil then
        GlobalMem.LastTeleportTime = savedData.LastTeleportTime
    end

    if not isFreshStart then
        -- Continuing an active teleport sequence (<3 minutes): honor saved target & flags
        if savedData.FishmanPSCode ~= nil then GlobalMem.FishmanPSCode = savedData.FishmanPSCode end
        if savedData.FishmanDestination ~= nil then GlobalMem.FishmanDestination = savedData.FishmanDestination end
        if GlobalMem.FishmanAutoTeleport == nil then GlobalMem.FishmanAutoTeleport = savedData.FishmanAutoTeleport end
        if GlobalMem.FishmanAutoJoin == nil then GlobalMem.FishmanAutoJoin = savedData.FishmanAutoJoin end
        if GlobalMem.FishmanAutoRouteLobby == nil then GlobalMem.FishmanAutoRouteLobby = savedData.FishmanAutoRouteLobby end
    else
        -- Fresh launch: fallback to saved PSCode/Destination only if loader didn't specify defaults
        if not getgenv().FishmanDefaultPSCode and savedData.FishmanPSCode ~= nil then
            GlobalMem.FishmanPSCode = savedData.FishmanPSCode
        end
        if not getgenv().FishmanDefaultDestination and savedData.FishmanDestination ~= nil then
            GlobalMem.FishmanDestination = savedData.FishmanDestination
        end
    end
    print("[Fishman] Loaded Config from file (FreshStart=" .. tostring(isFreshStart) .. ").")
end

if isFreshStart then
    if getgenv().FishmanDefaultPSCode then GlobalMem.FishmanPSCode = getgenv().FishmanDefaultPSCode end
    if getgenv().FishmanDefaultDestination then GlobalMem.FishmanDestination = getgenv().FishmanDefaultDestination end
    if getgenv().FishmanAutoSpawnShip ~= nil then GlobalMem.FishmanAutoSpawnShip = getgenv().FishmanAutoSpawnShip end
    GlobalMem.FishmanAutoTeleport = false
    GlobalMem.FishmanAutoRouteLobby = true
end

GlobalMem.FishmanPSCode = GlobalMem.FishmanPSCode or GlobalMem.FishmanDefaultPSCode or "qj1ttW4JG1"

-- Sanitize and deduplicate PS code history (max 10 valid non-empty strings)
local cleanHistory = {}
if type(GlobalMem.FishmanPSCodeHistory) == "table" then
    for _, entry in ipairs(GlobalMem.FishmanPSCodeHistory) do
        if type(entry) == "string" and entry ~= "" and not table.find(cleanHistory, entry) then
            table.insert(cleanHistory, entry)
            if #cleanHistory >= 10 then break end
        end
    end
end
if GlobalMem.FishmanPSCode ~= "" and not table.find(cleanHistory, GlobalMem.FishmanPSCode) then
    table.insert(cleanHistory, 1, GlobalMem.FishmanPSCode)
    while #cleanHistory > 10 do
        table.remove(cleanHistory)
    end
end
if #cleanHistory == 0 then
    table.insert(cleanHistory, GlobalMem.FishmanPSCode)
end
GlobalMem.FishmanPSCodeHistory = cleanHistory

GlobalMem.FishmanDestination = GlobalMem.FishmanDestination or GlobalMem.FishmanDefaultDestination or "tradeHub"
GlobalMem.FishmanAutoTeleport = GlobalMem.FishmanAutoTeleport or false
GlobalMem.FishmanAutoJoin = GlobalMem.FishmanAutoJoin or false
GlobalMem.FishmanAutoReconnect = false
if GlobalMem.FishmanAutoRouteLobby == nil then GlobalMem.FishmanAutoRouteLobby = true end
GlobalMem.FishmanBaitType = GlobalMem.FishmanBaitType or "Common Fish Bait"
if GlobalMem.FishmanCloseOnDisconnect == nil then GlobalMem.FishmanCloseOnDisconnect = true end

getgenv().FishmanState.SaveConfig = function()
    pcall(function()
        if writefile then
            local data = {
                FishmanPSCode = GlobalMem.FishmanPSCode,
                FishmanPSCodeHistory = GlobalMem.FishmanPSCodeHistory,
                FishmanDestination = GlobalMem.FishmanDestination,
                FishmanAutoTeleport = GlobalMem.FishmanAutoTeleport,
                FishmanAutoJoin = GlobalMem.FishmanAutoJoin,
                FishmanAutoReconnect = GlobalMem.FishmanAutoReconnect,
                FishmanAutoRouteLobby = GlobalMem.FishmanAutoRouteLobby,
                FishmanAutoSpawnShip = GlobalMem.FishmanAutoSpawnShip,
                FishmanBaitType = GlobalMem.FishmanBaitType,
                FishmanCloseOnDisconnect = GlobalMem.FishmanCloseOnDisconnect,
                LastTeleportTime = GlobalMem.LastTeleportTime
            }
            writefile(configFileName, HttpService:JSONEncode(data))
        end
    end)
end
