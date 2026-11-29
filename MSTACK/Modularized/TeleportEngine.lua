-- Teleport Engine

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local GuiService = game:GetService("GuiService")
local LocalPlayer = Players.LocalPlayer
local env = getgenv and getgenv() or shared
local GlobalMem = env
local mySession = getgenv().FishmanSession or 0

-- ======================================================================
-- 🚀 TELEPORT MEMORY INJECTION
-- ======================================================================
getgenv().FishmanState.UpdateTeleportMemory = nil -- Forward declaration

-- ======================================================================
-- 🛡️ SAFEGUARD APP SHUTDOWN (ON DISCONNECT / RESTART)
-- ======================================================================
local function TriggerAppShutdown(reason)
    if not getgenv().FishmanState or not getgenv().FishmanState._running then return end
    if getgenv().FishmanSession ~= mySession then return end
    if getgenv().FishmanState.isScriptTeleporting then return end
    if getgenv().FishmanState.CloseRobloxApp then
        getgenv().FishmanState.CloseRobloxApp(reason)
    end
end

-- 1. GuiService Error Message (Kicks, Disconnect Error 277/268/529, Server Shutdown)
getgenv().FishmanState.addConn(GuiService.ErrorMessageChanged:Connect(function(errorMessage)
    if getgenv().FishmanState.isScriptTeleporting then return end
    if errorMessage and #errorMessage > 0 then
        TriggerAppShutdown("Disconnect / Error Detected: " .. tostring(errorMessage))
    end
end))

-- 2. CoreGui Disconnect Modal Watcher (Roblox prompt overlay — catches both existing and future modals)
task.spawn(function()
    pcall(function()
        local CoreGui = game:GetService("CoreGui")
        local promptGui = CoreGui:WaitForChild("RobloxPromptGui", 10)
        local promptOverlay = promptGui and promptGui:WaitForChild("promptOverlay", 10)
        if not promptOverlay or getgenv().FishmanSession ~= mySession or not getgenv().FishmanState._running then
            return
        end

        local function inspectOverlayChild(child)
            if not child or getgenv().FishmanState.isScriptTeleporting then return end
            -- ONLY match actual error prompts, never match teleport prompts or loading dialogs
            local name = string.lower(child.Name)
            if (child.Name == "ErrorPrompt" or name:find("error", 1, true)) and not name:find("teleport", 1, true) then
                task.delay(0.5, function()
                    if getgenv().FishmanSession == mySession
                        and getgenv().FishmanState._running
                        and not getgenv().FishmanState.isScriptTeleporting
                        and child.Parent == promptOverlay then
                        TriggerAppShutdown("Disconnect Prompt Displayed (" .. tostring(child.Name) .. ")")
                    end
                end)
            end
        end

        for _, existing in ipairs(promptOverlay:GetChildren()) do
            inspectOverlayChild(existing)
        end

        getgenv().FishmanState.addConn(promptOverlay.ChildAdded:Connect(inspectOverlayChild))
    end)
end)

-- 3. Teleport / Game Restart Failures
getgenv().FishmanState.addConn(TeleportService.TeleportInitFailed:Connect(function(player, teleportResult, errorMessage)
    if player and player ~= LocalPlayer then return end
    if teleportResult == Enum.TeleportResult.IsTeleporting then return end
    getgenv().FishmanState.isScriptTeleporting = false
    TriggerAppShutdown("Teleport / Restart Failed (" .. tostring(teleportResult) .. "): " .. tostring(errorMessage))
end))

-- 4. Server Migration / Unexpected Teleports
getgenv().FishmanState.addConn(LocalPlayer.OnTeleport:Connect(function(teleportState)
    if GlobalMem.FishmanCloseOnDisconnect == false then return end

    -- When teleport starts or is in progress, mark it and NEVER shut down the app
    if teleportState == Enum.TeleportState.Started or teleportState == Enum.TeleportState.InProgress then
        getgenv().FishmanState.isScriptTeleporting = true
        return
    end

    if teleportState == Enum.TeleportState.Failed then
        getgenv().FishmanState.isScriptTeleporting = false
        TriggerAppShutdown("Teleport Failed (OnTeleport State: Failed)")
        return
    end
end))

getgenv().FishmanState.UpdateTeleportMemory = function(willAutoTeleport)
    GlobalMem.FishmanAutoTeleport = willAutoTeleport
    getgenv().FishmanState.isScriptTeleporting = willAutoTeleport
    GlobalMem.LastTeleportTime = os.time()
    if getgenv().FishmanState.SaveConfig then
        getgenv().FishmanState.SaveConfig()
    end
end

getgenv().FishmanState.GetCurrentPSCode = function()
    local lp = Players.LocalPlayer
    if not lp then return "" end
    local playerGui = lp:FindFirstChild("PlayerGui")
    local settingsGui = playerGui and playerGui:FindFirstChild("Settings")
    local main = settingsGui and settingsGui:FindFirstChild("Main")
    local codeLabel = main and main:FindFirstChild("Code")
    if codeLabel and (codeLabel:IsA("TextLabel") or codeLabel:IsA("TextBox")) then
        return (codeLabel.Text or ""):gsub("^%s*(.-)%s*$", "%1")
    end
    return ""
end

local function isProtectedVisualDescendant(inst)
    local effects = workspace:FindFirstChild("Effects")
    if effects and inst:IsDescendantOf(effects) then
        return true
    end
    local lp = Players.LocalPlayer
    if lp and lp.Character and inst:IsDescendantOf(lp.Character) then
        return true
    end
    return false
end

local function stripPartVisuals(v)
    if v:IsA("BasePart") then
        v.CastShadow = false
        v.Material = Enum.Material.Plastic
        v.Reflectance = 0
    elseif v:IsA("Decal") or v:IsA("Texture") then
        if not isProtectedVisualDescendant(v) then
            v.Transparency = 1
        end
    elseif v:IsA("ParticleEmitter") or v:IsA("Trail") then
        if not isProtectedVisualDescendant(v) then
            v.Lifetime = NumberRange.new(0)
            v.Enabled = false
        end
    end
end

getgenv().FishmanState.ActivatePotatoGraphics = function()
    if getgenv().FishmanState._potatoGraphicsActive then return end
    getgenv().FishmanState._potatoGraphicsActive = true

    local Lighting = game:GetService("Lighting")
    local Terrain = workspace:FindFirstChildWhichIsA("Terrain")
    if Terrain then
        Terrain.WaterWaveSize = 0
        Terrain.WaterWaveSpeed = 0
        Terrain.WaterReflectance = 0
        Terrain.WaterTransparency = 1
    end

    Lighting.GlobalShadows = false
    Lighting.FogEnd = 9e9
    Lighting.FogStart = 9e9

    pcall(function() settings().Rendering.QualityLevel = 1 end)

    for _, v in ipairs(Lighting:GetDescendants()) do
        if v:IsA("PostEffect") then
            v.Enabled = false
        end
    end

    -- Chunked background pass so large maps (50k+ parts) never freeze the client thread
    if getgenv()._FishmanPotatoServerJob ~= game.JobId then
        getgenv()._FishmanPotatoServerJob = game.JobId
        task.spawn(function()
            local descendants = workspace:GetDescendants()
            for idx, v in ipairs(descendants) do
                if getgenv().FishmanSession ~= mySession or not getgenv().FishmanState._running then
                    return
                end
                if v and v.Parent then
                    pcall(stripPartVisuals, v)
                end
                if idx % 500 == 0 then
                    task.wait()
                end
            end
        end)
    end

    getgenv().FishmanState.addConn(workspace.DescendantAdded:Connect(function(child)
        if not child then return end
        if child:IsA("BasePart") then
            child.CastShadow = false
        elseif child:IsA("Sparkles") or child:IsA("Smoke") or child:IsA("Fire") then
            if not isProtectedVisualDescendant(child) then
                task.defer(function()
                    if child and child.Parent then
                        pcall(function() child:Destroy() end)
                    end
                end)
            end
        elseif child:IsA("ParticleEmitter") or child:IsA("Trail") then
            if not isProtectedVisualDescendant(child) then
                child.Enabled = false
            end
        end
    end))

    if getgenv().FishmanState.Fluent then
        getgenv().FishmanState.Fluent:Notify({ Title = "Anti-Lag", Content = "Potato Graphics Active!", Duration = 3 })
    end
    print("Anti-Lag: Active")
end
