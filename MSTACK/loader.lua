-- ==========================================
-- Fishman Hub Multi-Account Loader
-- ==========================================
local ALLOWED_PLACE_IDS = {
    [1730877806] = true, -- Lobby / Main Menu
    [3978370137] = true, -- First Sea
    [7465136166] = true, -- Second Sea
    [7369873099] = true, -- Trade Hub
    [6811831486] = true, -- Trade Hub (Trade place)
}
if game.PlaceId == 0 and not game:IsLoaded() then
    game.Loaded:Wait()
end
while game.PlaceId == 0 do
    task.wait(0.2)
end
if not ALLOWED_PLACE_IDS[game.PlaceId] then
    warn(string.format("[Fishman Loader] Unsupported PlaceId (%s). Script will not load.", tostring(game.PlaceId)))
    return
end
getgenv().FishmanAllowedPlaces = ALLOWED_PLACE_IDS

if getgenv().FishmanLoaderLastExecuted and (tick() - getgenv().FishmanLoaderLastExecuted < 10) then
    warn("[Fishman Loader] Aborting duplicate execution (preventing autoexec/queue_on_teleport overlap)")
    return
end
if getgenv().FishmanLoaderLastExecuted then
    warn("[Fishman Loader] Reloading script with updated version...")
end
getgenv().FishmanLoaderLastExecuted = tick()

local Players = game:GetService("Players")

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local LocalPlayer = Players.LocalPlayer

while not LocalPlayer do
    task.wait(1)
    LocalPlayer = Players.LocalPlayer
end

-- ==========================================
-- ANTI-AFK SYSTEM
-- ==========================================
local StarterGui = game:GetService("StarterGui")
task.spawn(function()
    task.wait(2)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = "Anti-AFK",
            Text = "Script successfully loaded and is running!",
            Duration = 5,
        })
    end)
end)

local VIM = cloneref and cloneref(game:GetService("VirtualInputManager")) or game:GetService("VirtualInputManager")

if getgenv().FishmanAntiAFKConnection then
    getgenv().FishmanAntiAFKConnection:Disconnect()
end

getgenv().FishmanAntiAFKConnection = LocalPlayer.Idled:Connect(function()
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = "Anti-AFK Triggered",
            Text = "Simulated movement to prevent disconnect.",
            Duration = 3,
        })
    end)
    VIM:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, game)
    task.wait(0.1)
    VIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
end)
-- ==========================================

-- ⚙️ GLOBAL SETTINGS
local DefaultPSCode = "qj1ttW4JG1"
local DefaultDestination = "tradeHub"

-- Apply Configuration
local playerName = LocalPlayer.Name
if type(setwindowtitle) == "function" then
    pcall(setwindowtitle, "Roblox - " .. playerName)
end
local chosenCode = DefaultPSCode
local chosenDest = DefaultDestination
if chosenDest == "Trade Hub" then chosenDest = "tradeHub" end

getgenv().FishmanDefaultPSCode = chosenCode
getgenv().FishmanDefaultDestination = chosenDest
-- The loader provides the 'Default' config to act as a starting location.

print("[Fishman Loader] Account detected: " .. playerName)
print("[Fishman Loader] Assigned PS Code: " .. chosenCode)

local ref = "main"
local ok, body = pcall(function()
    return game:HttpGet("https://api.github.com/repos/KENZAKI-arch/FISHMAN23/commits/main?t=" .. tostring(os.time()))
end)
if ok and type(body) == "string" then
    local sha = body:match('"sha"%s*:%s*"([a-f0-9]+)"')
    if sha then
        ref = sha
    end
end
getgenv().FishmanGitRef = ref

local scriptURL = "https://raw.githubusercontent.com/KENZAKI-arch/FISHMAN23/" .. ref .. "/MSTACK/Modularized/Main.lua"

print("[Fishman Loader] Loading modular Main.lua...")
local mainSource = nil
for attempt = 1, 3 do
    local fetchOk, res = pcall(function()
        return game:HttpGet(scriptURL .. "?t=" .. tostring(os.time()) .. "_" .. tostring(attempt))
    end)
    if fetchOk and type(res) == "string" and #res > 0 and not res:match("^404:") and not res:match("^<!DOCTYPE") then
        mainSource = res
        break
    end
    warn(string.format("[Fishman Loader] Attempt %d/3 failed fetching Main.lua: %s", attempt, tostring(res)))
    if attempt < 3 then task.wait(0.5) end
end

if not mainSource then
    warn("[Fishman Loader] Aborting: Could not download Main.lua after 3 attempts.")
    return
end

local mainChunk, compileErr = loadstring(mainSource, "@Main.lua")
if not mainChunk then
    warn("[Fishman Loader] Syntax/compile error in Main.lua: " .. tostring(compileErr))
    return
end

local success, err = pcall(mainChunk)
if not success then
    warn("[Fishman Loader] Failed to execute Main.lua: " .. tostring(err))
end
