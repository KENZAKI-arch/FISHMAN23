-- Main Loader Orchestrator
local ALLOWED_PLACE_IDS = getgenv().FishmanAllowedPlaces or {
    [1730877806] = true, -- Lobby / Main Menu
    [3978370137] = true, -- First Sea
    [7465136166] = true, -- Second Sea
    [7369873099] = true, -- Trade Hub
    [6811831486] = true, -- Trade Hub (Trade place)
}

if not game:IsLoaded() then
    game.Loaded:Wait()
end
while game.PlaceId == 0 do
    task.wait(0.2)
end

if not ALLOWED_PLACE_IDS[game.PlaceId] then
    warn(string.format("[Fishman] Unsupported PlaceId (%s). Aborting load.", tostring(game.PlaceId)))
    return
end

local Players = game:GetService("Players")
while not Players.LocalPlayer do
    task.wait(0.2)
end

print("[Fishman] Loading Modular Architecture...")

-- 🔄 Generation counter to cleanly terminate any zombie threads from previous executions
local currentSession = (getgenv().FishmanSession or 0) + 1
getgenv().FishmanSession = currentSession

local ref = getgenv().FishmanGitRef or "refs/heads/main"
local repoURL = "https://raw.githubusercontent.com/KENZAKI-arch/FISHMAN23/" .. ref .. "/MSTACK/Modularized/"

local modules = {
    "Config.lua",
    "TeleportEngine.lua",
    "FishingEngine.lua",
    "UI.lua"
}

local function isValidLuaPayload(body)
    if type(body) ~= "string" or #body == 0 then
        return false
    end
    local head = body:sub(1, 64):gsub("^%s+", "")
    if head:match("^404:") or head:match("^<!DOCTYPE") or head:match("^<[hH][tT][mM][lL]") then
        return false
    end
    return true
end

-- ⚡ CONCURRENT DOWNLOADS (with automatic retry, payload validation, and timeout guard)
local scriptCache = {}
local failedModules = {}
local completedWorkers = 0
local isAborted = false

for _, mod in ipairs(modules) do
    task.spawn(function()
        local downloaded = nil
        for attempt = 1, 3 do
            if isAborted or getgenv().FishmanSession ~= currentSession then
                completedWorkers += 1
                return
            end
            local success, result = pcall(function()
                return game:HttpGet(repoURL .. mod .. "?t=" .. tostring(tick()) .. "_" .. tostring(attempt))
            end)
            if success and isValidLuaPayload(result) then
                downloaded = result
                break
            end
            warn(string.format("[Fishman] Download attempt %d/3 failed for %s: %s", attempt, mod, tostring(result):sub(1, 120)))
            if attempt < 3 then
                task.wait(0.6 * attempt)
            end
        end

        if not isAborted and getgenv().FishmanSession == currentSession then
            if downloaded then
                scriptCache[mod] = downloaded
            else
                failedModules[mod] = true
            end
        end
        completedWorkers += 1
    end)
end

-- Wait for all download workers to finish (up to 25s for larger modules on slow connections)
local waitStart = os.clock()
while completedWorkers < #modules and (os.clock() - waitStart) < 25 do
    if getgenv().FishmanSession ~= currentSession then
        isAborted = true
        table.clear(scriptCache)
        warn("[Fishman] Newer session started during download; aborting stale loader.")
        return
    end
    task.wait(0.1)
end

-- Freeze cache acceptance so late threads cannot write or leak strings after timeout
isAborted = true

-- Verify all required modules downloaded and compile cleanly BEFORE mutating state
local compiledChunks = {}
for _, mod in ipairs(modules) do
    local src = scriptCache[mod]
    if not src or failedModules[mod] then
        table.clear(scriptCache)
        table.clear(compiledChunks)
        warn(string.format("[Fishman] Critical abort: Required module '%s' failed to download.", mod))
        return
    end

    local chunk, compileErr = loadstring(src, "@" .. mod)
    if not chunk then
        table.clear(scriptCache)
        table.clear(compiledChunks)
        warn(string.format("[Fishman] Critical abort: Syntax/compile error in '%s': %s", mod, tostring(compileErr)))
        return
    end
    compiledChunks[mod] = chunk
end

-- Free raw source strings immediately once compiled into bytecode chunks
table.clear(scriptCache)

-- 📦 SEQUENTIAL EXECUTION (Order matters!)
local allExecutedOk = true
for idx, mod in ipairs(modules) do
    if getgenv().FishmanSession ~= currentSession then
        warn("[Fishman] Newer session detected during module boot; halting old execution.")
        allExecutedOk = false
        break
    end
    if idx > 1 and (not getgenv().FishmanState or getgenv().FishmanState._running == false) then
        warn(string.format("[Fishman] Halting boot before '%s' because FishmanState stopped during initialization.", mod))
        allExecutedOk = false
        break
    end

    local success, err = pcall(compiledChunks[mod])
    compiledChunks[mod] = nil
    if not success then
        allExecutedOk = false
        warn(string.format("[Fishman] Runtime error while executing '%s': %s", mod, tostring(err)))
        -- If Config.lua failed, downstream modules cannot safely initialize
        if mod == "Config.lua" then
            break
        end
    end
end

table.clear(compiledChunks)

if allExecutedOk then
    print("[Fishman] All required modules loaded successfully!")
else
    warn("[Fishman] Module boot finished with warnings/errors.")
end
