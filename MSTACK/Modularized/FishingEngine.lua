-- Fishing Engine

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local PathfindingService = game:GetService("PathfindingService")
local LocalPlayer = Players.LocalPlayer
local env = getgenv and getgenv() or shared
local GlobalMem = env
local isLobby = getgenv().FishmanState.isLobby
local mySession = getgenv().FishmanSession or 0

-- ======================================================================
-- 🎣 FISHING ENGINE CORE (Only initialized if NOT in lobby)
-- ======================================================================
getgenv().FishmanState.Model = { State = {} }
local shopEvent, buyableItems, sellEvent, questEvent, craftingRemote, Remote
local statsFolder, inventoryObj, peliObject
local cachedBaitItems = nil
local cachedOceanLevel = nil
local noclipCache = {}
local lastCharacter = nil
local activeCycleThread = nil
local activeCycleStart = nil

getgenv().FishmanState.isAFKModeActive = false
getgenv().FishmanState.secondsSinceLastInput = 0
getgenv().FishmanState.LEGENDARY_FISHES = {
    "Anglerfish", "Swordfish", "Golden Ribbon Angelfish", "Golden Polka Puffer", "Golden Tigerfin", "Dark Skeletal Shark", "Jack-O'-Bite"
}
getgenv().FishmanState.SessionStats = {
    startTime = os.time(),
    totalCasts = 0,
    totalLegendaryCaught = 0,
    legendaryByType = {},
    lastInventoryCounts = nil
}

local EVASION_DIRECTIONS = {
    Vector3.new(1, 0, 0),   -- 1. Slide Right
    Vector3.new(0, 1, 0)    -- 2. Climb Up (Only if cornered/trapped)
}

getgenv().FishmanState.Model.State = {
    isFishing             = false,
    strictReel            = false,
    autoBuy               = not isLobby,
    autoSell              = false,
    isBuying              = false,
    isAutoTraveling       = false,
    travelStage           = 1,
    waypoint1             = Vector3.new(406.69, 48.32, -32.21),
    waypoint2             = Vector3.new(174.10, 10.32, -48.09),
    finalTarget           = Vector3.new(104, 9, -56),
    travelMessage         = "",
    autoCraft             = false,
    isCurrentlyCrafting   = false,
    waitingForArrivalToFish = false,
    isCraftFlying         = false,
    activeNavigation      = nil,
    shipSpeed             = 60,
    selectedBait          = GlobalMem.FishmanBaitType or "Common Fish Bait",
}

-- Safe default stubs so UI controls never error if invoked in Lobby or before remotes finish loading
local function noopFalse() return false end
local function noopZero() return 0 end
local function noopNil() return nil end
local function noopEmpty() end

getgenv().FishmanState.Model.EnableFlight = noopEmpty
getgenv().FishmanState.Model.DisableFlight = noopEmpty
getgenv().FishmanState.Model.NavigateTo = noopNil
getgenv().FishmanState.Model.HandleMovement = noopEmpty
getgenv().FishmanState.Model.StartTraveling = noopEmpty
getgenv().FishmanState.Model.StopMovingToFishingSpot = noopEmpty
getgenv().FishmanState.Model.MoveToFishingSpot = noopFalse
getgenv().FishmanState.Model.CraftFlyPath = noopEmpty
getgenv().FishmanState.Model.ReturnToShip = noopFalse
getgenv().FishmanState.Model.ExecuteLegendaryCraft = noopEmpty
getgenv().FishmanState.Model.GetInventoryData = noopNil
getgenv().FishmanState.Model.GetLegendaryBaitCount = noopZero
getgenv().FishmanState.Model.EnsureAtFishingSpot = noopEmpty
getgenv().FishmanState.Model.ForceCraftAll = noopEmpty
getgenv().FishmanState.Model.EquipRod = noopEmpty
getgenv().FishmanState.Model.UnequipRod = noopEmpty
getgenv().FishmanState.Model.BuyNearestBait = noopEmpty
getgenv().FishmanState.Model.SaveHoverboardPos = noopEmpty
getgenv().FishmanState.Model.LoadHoverboardPos = noopNil
getgenv().FishmanState.Model.FindHoverboard = noopNil
getgenv().FishmanState.Model.RefillMegBait = noopEmpty
getgenv().FishmanState.Model.CheckInventory = noopEmpty
getgenv().FishmanState.Model.countMegalodons = noopZero
getgenv().FishmanState.Model.AbortActiveFishingCycle = noopEmpty

local function restoreCoreBodyCollision(char)
    if not char then return end
    for _, p in ipairs(char:GetDescendants()) do
        if p:IsA("BasePart") and (p.Name == "UpperTorso" or p.Name == "LowerTorso" or p.Name == "Torso" or p.Name == "Head") then
            p.CanCollide = true
        end
    end
end

local function safeFlatUnit(vec, fallback)
    local flat = Vector3.new(vec.X, 0, vec.Z)
    if flat.Magnitude > 1e-4 then
        return flat.Unit
    end
    if fallback then
        local fbFlat = Vector3.new(fallback.X, 0, fallback.Z)
        if fbFlat.Magnitude > 1e-4 then
            return fbFlat.Unit
        end
    end
    return Vector3.new(0, 0, -1)
end

getgenv().FishmanState.UpdateSessionStats = function(inventoryData)
    if type(inventoryData) ~= "table" then return end
    local stats = getgenv().FishmanState.SessionStats
    if not stats then return end

    local legList = getgenv().FishmanState.LEGENDARY_FISHES or {}
    if not stats.lastInventoryCounts then
        stats.lastInventoryCounts = {}
        for _, legFish in ipairs(legList) do
            stats.lastInventoryCounts[legFish] = tonumber(inventoryData[legFish]) or 0
            stats.legendaryByType[legFish] = stats.legendaryByType[legFish] or 0
        end
        return
    end

    for _, legFish in ipairs(legList) do
        local cur = tonumber(inventoryData[legFish]) or 0
        local prev = stats.lastInventoryCounts[legFish] or 0
        if cur > prev then
            local gained = cur - prev
            stats.totalLegendaryCaught = stats.totalLegendaryCaught + gained
            stats.legendaryByType[legFish] = (stats.legendaryByType[legFish] or 0) + gained
        end
        stats.lastInventoryCounts[legFish] = cur
    end
end

getgenv().FishmanState.ResetSessionStats = function()
    local stats = getgenv().FishmanState.SessionStats
    if not stats then return end
    stats.startTime = os.time()
    stats.totalCasts = 0
    stats.totalLegendaryCaught = 0
    table.clear(stats.legendaryByType)
    stats.lastInventoryCounts = nil
    local inv = getgenv().FishmanState.Model and getgenv().FishmanState.Model.GetInventoryData and getgenv().FishmanState.Model.GetInventoryData()
    if inv then
        getgenv().FishmanState.UpdateSessionStats(inv)
    end
end

local function getActionRemote()
    if Remote then return Remote end
    local fishingFolder = ReplicatedStorage:FindFirstChild("Fishing")
    local remotesFolder = fishingFolder and fishingFolder:FindFirstChild("Remotes")
    Remote = remotesFolder and remotesFolder:FindFirstChild("Action")
    return Remote
end

local function clearSessionKeys()
    if getgenv().FishmanState then
        getgenv().FishmanState._activeSessionKey = nil
        getgenv().FishmanState._activeActionKey = nil
    end
end

local function setSessionKeys(sessionKey, actionKey)
    if getgenv().FishmanState then
        getgenv().FishmanState._activeSessionKey = sessionKey
        getgenv().FishmanState._activeActionKey = actionKey
    end
end

local function invokeFishingAction(actionRemote, payload)
    local ok, resp = pcall(function()
        return actionRemote:InvokeServer(payload)
    end)
    if ok and type(resp) == "table" and resp.ActionKey and getgenv().FishmanState then
        getgenv().FishmanState._activeActionKey = resp.ActionKey
    end
    return ok, resp
end

local function closeFishingSession(actionRemote, hook, sessionKey, actionKey, fullSequence)
    if actionRemote then
        if fullSequence and sessionKey then
            for _, act in ipairs({ "Reel", "HookReturning", "Cancel" }) do
                local ok, resp = invokeFishingAction(actionRemote, {
                    Action = act,
                    SessionKey = sessionKey,
                    ActionKey = actionKey
                })
                if ok and type(resp) == "table" and resp.ActionKey then
                    actionKey = resp.ActionKey
                end
            end
        elseif sessionKey then
            invokeFishingAction(actionRemote, {
                Action = "Cancel",
                SessionKey = sessionKey,
                ActionKey = actionKey
            })
        else
            pcall(function() actionRemote:InvokeServer({ Action = "Cancel" }) end)
        end
    end
    if hook and hook.Parent then
        pcall(function() hook:Destroy() end)
    end
    clearSessionKeys()
end

if not isLobby then
    -- Resolve remotes & stats non-blockingly so UI.lua always loads even in Trade Hub or slow servers
    task.spawn(function()
        local events = ReplicatedStorage:WaitForChild("Events", 30)
        if events then
            shopEvent = events:WaitForChild("Shop", 30)
            questEvent = events:WaitForChild("Quest", 30)
        end
    end)
    task.spawn(function() buyableItems = workspace:WaitForChild("BuyableItems", 30) end)
    task.spawn(function() sellEvent = ReplicatedStorage:WaitForChild("FishingShopRemote", 30) end)
    task.spawn(function() craftingRemote = ReplicatedStorage:WaitForChild("CraftingRemote", 30) end)
    task.spawn(function()
        local fishingFolder = ReplicatedStorage:WaitForChild("Fishing", 30)
        local remotesFolder = fishingFolder and fishingFolder:WaitForChild("Remotes", 30)
        if remotesFolder then
            Remote = remotesFolder:WaitForChild("Action", 30)
        end
    end)
    task.spawn(function()
        statsFolder = ReplicatedStorage:WaitForChild("Stats" .. LocalPlayer.Name, 60)
        if statsFolder then
            local invContainer = statsFolder:WaitForChild("Inventory", 30)
            inventoryObj = invContainer and invContainer:WaitForChild("Inventory", 30)
            local stContainer = statsFolder:WaitForChild("Stats", 30)
            peliObject = stContainer and stContainer:WaitForChild("Peli", 30)
            if inventoryObj and getgenv().FishmanState._running then
                if getgenv().FishmanState.Model and getgenv().FishmanState.Model.CheckInventory then
                    task.defer(getgenv().FishmanState.Model.CheckInventory)
                end
                getgenv().FishmanState.addConn(inventoryObj:GetPropertyChangedSignal("Value"):Connect(function()
                    if getgenv().FishmanState.Model and getgenv().FishmanState.Model.CheckInventory then
                        getgenv().FishmanState.Model.CheckInventory()
                    end
                    if getgenv().FishmanState.BroadcastFleetSnapshot then
                        task.defer(getgenv().FishmanState.BroadcastFleetSnapshot, false)
                    end
                end))
            end
        end
    end)
    
    local LEGENDARY_FISHES  = getgenv().FishmanState.LEGENDARY_FISHES
    local MAX_PELI            = 1000000
    local BAIT_NAME           = "Common Fish Bait"
    local MIN_BAIT            = 1
    local BUY_AMOUNT          = 300
    local BAIT_SEARCH_RADIUS  = 25
    local fishToSell = { "Crimson Snapper", "Exotic Tigerfin", "Fangfish", "Zebra Ribbon Angelfish", "Blue-Lip Grouper", "Tigerfin", "Crimson Polka Puffer", "Skeletal Shark", "Candy Corn Squid" }
    local VALID_RODS = {
        "Devil Fruit Rod", "Lovestruck Rod", "Merchants Banana Rod",
        "Angler Rod", "Jack-O'Rod", "Epic Fishing Rod", "Rare Fishing Rod", "Fishing Rod"
    }
    
    -- ======================================================================
    -- 🚀 FLIGHT & MOVEMENT SUBSYSTEM
    -- ======================================================================
    getgenv().FishmanState.Model.EnableFlight = function()
        local character = LocalPlayer.Character
        if not character then return end
        local rootPart = character:FindFirstChild("HumanoidRootPart")
        local humanoid = character:FindFirstChild("Humanoid")
        if rootPart and humanoid then
            humanoid.PlatformStand = true
            local bg = rootPart:FindFirstChild("AutoTravel_Gyro") or Instance.new("BodyGyro")
            bg.Name = "AutoTravel_Gyro"
            bg.P = 9e4
            bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
            bg.CFrame = rootPart.CFrame
            bg.Parent = rootPart
            local bv = rootPart:FindFirstChild("AutoTravel_Velocity") or Instance.new("BodyVelocity")
            bv.Name = "AutoTravel_Velocity"
            bv.Velocity = Vector3.new(0, 0, 0)
            bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
            bv.Parent = rootPart
        end
    end

    getgenv().FishmanState.Model.DisableFlight = function()
        local character = LocalPlayer.Character
        if not character then return end
        local rootPart = character:FindFirstChild("HumanoidRootPart")
        local humanoid = character:FindFirstChild("Humanoid")
        if rootPart then
            for _, child in ipairs(rootPart:GetChildren()) do
                if child.Name == "AutoTravel_Gyro" or child.Name == "AutoTravel_Velocity" or child.Name == "AntiRotation" or child.Name == "AntiGravity" or child.Name == "FishingSpotBV" or child.Name == "FishingSpotBG" or child:IsA("BodyVelocity") or child:IsA("BodyGyro") then
                    pcall(function() child:Destroy() end)
                end
            end
            rootPart.AssemblyLinearVelocity = Vector3.zero
            rootPart.AssemblyAngularVelocity = Vector3.zero
            rootPart.Velocity = Vector3.zero
            rootPart.RotVelocity = Vector3.zero
        end
        restoreCoreBodyCollision(character)
        if humanoid then humanoid.PlatformStand = false end
        if getgenv().FishmanState.Model.State then
            getgenv().FishmanState.Model.State.isCraftFlying = false
        end
    end
    
    getgenv().FishmanState.Model.NavigateTo = function(object, targetPosition, speed, arrivalDistance)
        speed = speed or 100
        arrivalDistance = arrivalDistance or 20
        
        local primaryPart = object:IsA("Model") and object.PrimaryPart or (object:IsA("BasePart") and object or nil)
        if not primaryPart then return nil end

        local startPosition = primaryPart.Position
        local size = primaryPart.Size
        if object:IsA("Model") then
            local _, modelSize = object:GetBoundingBox()
            size = modelSize
        end

        local downwardParams = RaycastParams.new()
        downwardParams.FilterType = Enum.RaycastFilterType.Exclude
        downwardParams.FilterDescendantsInstances = {object, LocalPlayer.Character}
        downwardParams.IgnoreWater = false 

        local forwardParams = RaycastParams.new()
        forwardParams.FilterType = Enum.RaycastFilterType.Exclude
        
        local ignoreList = {object, LocalPlayer.Character}
        local oceanModel = workspace:FindFirstChild("Ocean")
        if oceanModel then table.insert(ignoreList, oceanModel) end
        local envFolder = workspace:FindFirstChild("Env")
        local waterStuff = envFolder and envFolder:FindFirstChild("WaterStuff")
        if waterStuff then table.insert(ignoreList, waterStuff) end

        if not cachedOceanLevel then
            local level = 0
            if oceanModel then
                local highestWater = -math.huge
                for _, part in ipairs(oceanModel:GetDescendants()) do
                    if part:IsA("BasePart") then
                        local topSurface = part.Position.Y + (part.Size.Y / 2)
                        if topSurface > highestWater then highestWater = topSurface end
                    end
                end
                if highestWater ~= -math.huge then level = highestWater end
            end
            if waterStuff then
                local highestWater = -math.huge
                for _, part in ipairs(waterStuff:GetDescendants()) do
                    if part:IsA("BasePart") then
                        local topSurface = part.Position.Y + (part.Size.Y / 2)
                        if topSurface > highestWater then highestWater = topSurface end
                    end
                end
                if highestWater ~= -math.huge and highestWater > level then level = highestWater end
            end
            cachedOceanLevel = level
        end
        local OCEAN_LEVEL = cachedOceanLevel
        
        local npcsFolder = workspace:FindFirstChild("NPCs")
        if npcsFolder then
            table.insert(ignoreList, npcsFolder)
            local downIgnore = downwardParams.FilterDescendantsInstances
            table.insert(downIgnore, npcsFolder)
            downwardParams.FilterDescendantsInstances = downIgnore
        end
        
        forwardParams.FilterDescendantsInstances = ignoreList
        forwardParams.IgnoreWater = true 

        local humanoid = object:FindFirstChildOfClass("Humanoid")
        if humanoid then humanoid.PlatformStand = true end

        local bv = Instance.new("BodyVelocity")
        bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
        bv.Velocity = Vector3.zero
        bv.Parent = primaryPart

        local bg = Instance.new("BodyGyro")
        bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
        bg.CFrame = primaryPart.CFrame
        bg.Parent = primaryPart

        local navigator = { 
            _isNavigating = true,
            _isPaused = false,
            _evadingTimer = 0,
            _evasionDir = nil,
            _roboTarget = nil,
            _lastScan = 0,
            Distance = 0
        }
        local connection = nil
        local noclipConnection = nil
        
        function navigator:TogglePause()
            self._isPaused = not self._isPaused
            if self._isPaused then
                if bv then bv.Velocity = Vector3.zero end
            end
            return self._isPaused
        end

        local function raycastSolid(origin, direction, params)
            local baseList = params.FilterDescendantsInstances
            local result = workspace:Raycast(origin, direction, params)
            local loops = 0
            local currentList = nil
            while result and not result.Instance.CanCollide and loops < 10 do
                if not currentList then currentList = table.clone(baseList) end
                table.insert(currentList, result.Instance)
                params.FilterDescendantsInstances = currentList
                loops = loops + 1
                result = workspace:Raycast(origin, direction, params)
            end
            if currentList then params.FilterDescendantsInstances = baseList end
            return result
        end

        local function blockcastSolid(cframe, extents, dir, params)
            local baseList = params.FilterDescendantsInstances
            local result = workspace:Blockcast(cframe, extents, dir, params)
            local loops = 0
            local currentList = nil
            while result and not result.Instance.CanCollide and loops < 10 do
                if not currentList then currentList = table.clone(baseList) end
                table.insert(currentList, result.Instance)
                params.FilterDescendantsInstances = currentList
                loops = loops + 1
                result = workspace:Blockcast(cframe, extents, dir, params)
            end
            if currentList then params.FilterDescendantsInstances = baseList end
            return result
        end

        local cachedParts = {}
        for _, part in ipairs(object:GetDescendants()) do
            if part:IsA("BasePart") then table.insert(cachedParts, part) end
        end
        local descAdded = getgenv().FishmanState.addConn(object.DescendantAdded:Connect(function(part)
            if part:IsA("BasePart") then table.insert(cachedParts, part) end
        end))

        function navigator:Cancel()
            if not self._isNavigating and not connection and not noclipConnection then return end
            self._isNavigating = false
            if descAdded then
                getgenv().FishmanState.removeConn(descAdded)
                descAdded = nil
            end
            if connection then
                getgenv().FishmanState.removeConn(connection)
                connection = nil
            end
            if noclipConnection then
                getgenv().FishmanState.removeConn(noclipConnection)
                noclipConnection = nil
            end
            if bv then pcall(function() bv:Destroy() end); bv = nil end
            if bg then pcall(function() bg:Destroy() end); bg = nil end
            if object and object.Parent then
                restoreCoreBodyCollision(object)
            end
            if humanoid and humanoid.Parent then
                humanoid.PlatformStand = false
            end
        end

        noclipConnection = getgenv().FishmanState.addConn(RunService.Stepped:Connect(function()
            if not getgenv().FishmanState._running or getgenv().FishmanSession ~= mySession then
                navigator:Cancel()
                return
            end
            if not navigator._isNavigating or navigator._isPaused then return end
            for _, part in ipairs(cachedParts) do
                if part and part.Parent and part.CanCollide then part.CanCollide = false end
            end
        end))

        connection = getgenv().FishmanState.addConn(RunService.Heartbeat:Connect(function(deltaTime)
            if not getgenv().FishmanState._running or getgenv().FishmanSession ~= mySession then navigator:Cancel() return end
            if not navigator._isNavigating or not primaryPart or not primaryPart.Parent then
                navigator:Cancel()
                return
            end
            
            if navigator._isPaused then return end
            
            local currentPos = primaryPart.Position
            local flatCurrent = Vector3.new(currentPos.X, 0, currentPos.Z)
            local flatTarget = Vector3.new(targetPosition.X, 0, targetPosition.Z)
            
            local directionToTarget = (flatTarget - flatCurrent)
            local distToTarget = directionToTarget.Magnitude
            
            navigator.Distance = math.floor(distToTarget)
            
            if not navigator._roboTarget and distToTarget <= 1500 then
                local now = tick()
                if now - navigator._lastScan > 1 then
                    navigator._lastScan = now
                    if npcsFolder then
                        local closestRobo = nil
                        local shortestDist = 1500
                        
                        for _, npc in ipairs(npcsFolder:GetChildren()) do
                            if string.find(string.lower(npc.Name), "robo") then
                                local root = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChildWhichIsA("BasePart")
                                if root then
                                    local distToDestination = (root.Position - targetPosition).Magnitude
                                    local distToStart = (root.Position - startPosition).Magnitude
                                    
                                    if distToDestination < shortestDist and distToDestination < distToStart then
                                        shortestDist = distToDestination
                                        closestRobo = root
                                    end
                                end
                            end
                        end
                        
                        if closestRobo then
                            navigator._roboTarget = closestRobo
                        end
                    end
                end
            end
            
            if navigator._roboTarget then
                local roboPos = navigator._roboTarget.Position
                local roboLook = navigator._roboTarget.CFrame.LookVector
                targetPosition = roboPos + (roboLook * 15)
                flatTarget = Vector3.new(targetPosition.X, 0, targetPosition.Z)
                directionToTarget = (flatTarget - flatCurrent)
                distToTarget = directionToTarget.Magnitude
                arrivalDistance = 8 
            end
            
            local moveDir = safeFlatUnit(directionToTarget, primaryPart.CFrame.LookVector)
            
            local targetVelocity = (moveDir * speed)
            local targetRotation = CFrame.lookAt(currentPos, currentPos + moveDir)
            
            local lookAheadDir = safeFlatUnit(targetVelocity, moveDir)
            local lookAheadPos = flatCurrent + (lookAheadDir * 5)
            local rayOrigin = Vector3.new(lookAheadPos.X, currentPos.Y + 500, lookAheadPos.Z)
            local groundHit = raycastSolid(rayOrigin, Vector3.new(0, -1000, 0), downwardParams)
            
            if distToTarget <= arrivalDistance then
                if navigator._roboTarget then
                    navigator:Cancel()
                    return
                else
                    if groundHit and groundHit.Position.Y > (OCEAN_LEVEL + 3) then
                        navigator:Cancel()
                        return
                    end
                    if distToTarget <= 20 then
                        navigator:Cancel()
                        return
                    end
                end
            end
            
            local targetY = currentPos.Y
            if groundHit then
                targetY = groundHit.Position.Y + 5 + (size.Y / 2)
            end
            
            local minAllowedHeight = OCEAN_LEVEL + 5 + (size.Y / 2)
            if targetY < minAllowedHeight then targetY = minAllowedHeight end
            
            local wallCheckCFrame = primaryPart.CFrame + Vector3.new(0, 3, 0)
            local isCloseToArrival = (distToTarget <= arrivalDistance + 15)
            
            if navigator._evadingTimer > 0 and not isCloseToArrival then
                navigator._evadingTimer = navigator._evadingTimer - deltaTime
                local evadeWallCast = blockcastSolid(wallCheckCFrame, size, navigator._evasionDir * 15, forwardParams)
                if evadeWallCast and evadeWallCast.Distance <= 5 then
                    navigator._evadingTimer = 0
                else
                    targetVelocity = (navigator._evasionDir * speed)
                    if navigator._evasionDir.Y >= 0.99 or navigator._evasionDir.Y <= -0.99 then
                        targetRotation = CFrame.lookAt(currentPos, currentPos + navigator._evasionDir + (moveDir * 0.01))
                    else
                        targetRotation = CFrame.lookAt(currentPos, currentPos + navigator._evasionDir)
                    end
                end
            elseif not isCloseToArrival then
                local wallCast = blockcastSolid(wallCheckCFrame, size, moveDir * 10, forwardParams)
                if wallCast and wallCast.Distance <= 5 then
                    if wallCast.Distance > 0.5 then
                        local evaded = false
                        local baseLook = CFrame.lookAt(currentPos, currentPos + moveDir)
                        for _, evasionDir in ipairs(EVASION_DIRECTIONS) do
                            local relativeVector = evasionDir
                            if evasionDir.X ~= 0 then relativeVector = baseLook:VectorToWorldSpace(evasionDir) end
                            local evadeCast = blockcastSolid(wallCheckCFrame, size, relativeVector * 15, forwardParams)
                            if not evadeCast then
                                navigator._evadingTimer = 0.3 
                                navigator._evasionDir = relativeVector
                                targetVelocity = (relativeVector * speed)
                                if relativeVector.Y >= 0.99 or relativeVector.Y <= -0.99 then
                                    targetRotation = CFrame.lookAt(currentPos, currentPos + relativeVector + (moveDir * 0.01))
                                else
                                    targetRotation = CFrame.lookAt(currentPos, currentPos + relativeVector)
                                end
                                evaded = true
                                break
                            end
                        end
                        if not evaded then
                            navigator._evadingTimer = 0.3
                            navigator._evasionDir = Vector3.new(0, 1, 0)
                        end
                    end
                end
            end
            
            if navigator._evadingTimer <= 0 or isCloseToArrival then
                local heightDiff = targetY - currentPos.Y
                local yVelocity = math.clamp(heightDiff * 5, -speed, speed)
                targetVelocity = Vector3.new(targetVelocity.X, yVelocity, targetVelocity.Z)
            end
            
            bv.Velocity = targetVelocity
            bg.CFrame = targetRotation
        end))
        
        return navigator
    end
    
    local cachedTravelParams = RaycastParams.new()
    cachedTravelParams.FilterType = Enum.RaycastFilterType.Exclude
    local travelCharFilter = {LocalPlayer.Character}
    cachedTravelParams.FilterDescendantsInstances = travelCharFilter
    getgenv().FishmanState.addConn(LocalPlayer.CharacterAdded:Connect(function(newChar)
        travelCharFilter[1] = newChar
        cachedTravelParams.FilterDescendantsInstances = travelCharFilter
    end))

    getgenv().FishmanState.Model.HandleMovement = function(deltaTime)
        local rootPart = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not rootPart then return end
        local cur = rootPart.Position
        
        local tgt
        if getgenv().FishmanState.Model.State.travelStage == 1 then tgt = getgenv().FishmanState.Model.State.waypoint1
        elseif getgenv().FishmanState.Model.State.travelStage == 2 then tgt = getgenv().FishmanState.Model.State.waypoint2
        else tgt = getgenv().FishmanState.Model.State.finalTarget end
        
        local tgtY = tgt.Y
        local nextPoint
        local goingUp = (tgtY > cur.Y)

        if goingUp and math.abs(cur.Y - tgtY) > 1 then nextPoint = Vector3.new(cur.X, tgtY, cur.Z)
        elseif math.abs(cur.X - tgt.X) > 1 then nextPoint = Vector3.new(tgt.X, cur.Y, cur.Z)
        elseif math.abs(cur.Z - tgt.Z) > 1 then nextPoint = Vector3.new(tgt.X, cur.Y, tgt.Z)
        elseif not goingUp and math.abs(cur.Y - tgtY) > 1 then nextPoint = Vector3.new(tgt.X, tgtY, tgt.Z)
        else
            if getgenv().FishmanState.Model.State.travelStage == 1 then
                getgenv().FishmanState.Model.State.travelStage = 2
                local humanoid = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
                if humanoid then humanoid.PlatformStand = false end
                return
            elseif getgenv().FishmanState.Model.State.travelStage == 2 then
                getgenv().FishmanState.Model.State.travelStage = 3
                return
            end
            
            getgenv().FishmanState.Model.State.isAutoTraveling = false
            getgenv().FishmanState.Model.DisableFlight()
            getgenv().FishmanState.Model.State.travelMessage = "Arrived at Bait"
            return
        end

        local newX, newZ = cur.X, cur.Z
        local horizNext = Vector3.new(nextPoint.X, cur.Y, nextPoint.Z)
        local horizDist = (Vector3.new(cur.X, 0, cur.Z) - Vector3.new(nextPoint.X, 0, nextPoint.Z)).Magnitude
        
        if horizDist > 0 then
            local alpha = math.clamp((90 * deltaTime) / horizDist, 0, 1)
            local hLerp = cur:Lerp(horizNext, alpha)
            newX, newZ = hLerp.X, hLerp.Z
        end

        local newY = cur.Y
        if getgenv().FishmanState.Model.State.travelStage > 1 and not goingUp then
            if travelCharFilter[1] ~= LocalPlayer.Character then
                travelCharFilter[1] = LocalPlayer.Character
                cachedTravelParams.FilterDescendantsInstances = travelCharFilter
            end

            local floorY = tgtY
            local rayStart = Vector3.new(newX, cur.Y + 10, newZ)
            local remainingDist = 500
            
            while remainingDist > 0 do
                local res = workspace:Raycast(rayStart, Vector3.new(0, -remainingDist, 0), cachedTravelParams)
                if res then
                    if res.Instance.CanCollide and res.Instance.Anchored then
                        floorY = math.max(tgtY, res.Position.Y + 3.5)
                        break
                    else
                        local advance = (rayStart - res.Position).Magnitude + 0.1
                        rayStart = res.Position - Vector3.new(0, 0.1, 0)
                        remainingDist = remainingDist - advance
                    end
                else
                    break
                end
            end

            if cur.Y > floorY then
                newY = cur.Y - (150 * deltaTime)
                if newY < floorY then newY = floorY end
            else
                newY = floorY
            end
        else
            local yDist = math.abs(nextPoint.Y - cur.Y)
            if yDist > 0 then
                local alpha = math.clamp((90 * deltaTime) / yDist, 0, 1)
                newY = cur.Y + (nextPoint.Y - cur.Y) * alpha
            end
        end

        rootPart.CFrame = CFrame.new(newX, newY, newZ) * rootPart.CFrame.Rotation
        rootPart.AssemblyLinearVelocity = Vector3.zero
        rootPart.AssemblyAngularVelocity = Vector3.zero
    end
    
    getgenv().FishmanState.Model.StartTraveling = function()
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        
        local pos = hrp.Position
        local d1 = (pos - getgenv().FishmanState.Model.State.waypoint1).Magnitude
        local d2 = (pos - getgenv().FishmanState.Model.State.waypoint2).Magnitude
        local d3 = (pos - getgenv().FishmanState.Model.State.finalTarget).Magnitude

        if d3 < d2 and d3 < d1 then getgenv().FishmanState.Model.State.travelStage = 3
        elseif d2 < d1 then getgenv().FishmanState.Model.State.travelStage = 2
        else getgenv().FishmanState.Model.State.travelStage = 1 end

        getgenv().FishmanState.Model.State.travelMessage = "Traveling..."
        getgenv().FishmanState.Model.State.isAutoTraveling = true
        getgenv().FishmanState.Model.EnableFlight()
    end

    local isMovingToSpot = false
    local spotMoveThread = nil
    local spotNoclipConn = nil
    local spotDescAddedConn = nil
    local spotAnimConn = nil
    local spotSeatedConn = nil

    getgenv().FishmanState.Model.StopMovingToFishingSpot = function()
        isMovingToSpot = false

        -- Destroy any leftover safety platform
        local oldPlat = workspace:FindFirstChild("FishingSafetyPlatform")
        if oldPlat then
            pcall(function() oldPlat:Destroy() end)
        end

        if spotSeatedConn then
            getgenv().FishmanState.removeConn(spotSeatedConn)
            spotSeatedConn = nil
        end
        if spotAnimConn then
            getgenv().FishmanState.removeConn(spotAnimConn)
            spotAnimConn = nil
        end
        if spotNoclipConn then
            getgenv().FishmanState.removeConn(spotNoclipConn)
            spotNoclipConn = nil
        end
        if spotDescAddedConn then
            getgenv().FishmanState.removeConn(spotDescAddedConn)
            spotDescAddedConn = nil
        end
        
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            for _, child in ipairs(hrp:GetChildren()) do
                if child.Name == "FishingSpotBV" or child.Name == "FishingSpotBG" or child.Name == "AutoTravel_Velocity" or child.Name == "AutoTravel_Gyro" or child:IsA("BodyVelocity") or child:IsA("BodyGyro") then
                    pcall(function() child:Destroy() end)
                end
            end
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
            hrp.Velocity = Vector3.zero
            hrp.RotVelocity = Vector3.zero
        end

        if char then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") and (p.Name == "UpperTorso" or p.Name == "LowerTorso" or p.Name == "Torso" or p.Name == "Head") then
                    p.CanCollide = true
                end
            end
        end

        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        if humanoid then 
            humanoid.PlatformStand = false 
            pcall(function()
                humanoid:Move(Vector3.zero, false)
                humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
                humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
            end)
        end

        local fluent = getgenv().FishmanState.Fluent
        if fluent and fluent.Options and fluent.Options.T_MoveToFishingSpot and fluent.Options.T_MoveToFishingSpot.Value == true then
            fluent.Options.T_MoveToFishingSpot:SetValue(false)
        end

        pcall(function()
            if spotMoveThread and spotMoveThread ~= coroutine.running() then
                task.cancel(spotMoveThread)
            end
        end)
        spotMoveThread = nil
    end

    getgenv().FishmanState.Model.MoveToFishingSpot = function(targetPos)
        targetPos = targetPos or Vector3.new(104, 9, -56)
        
        if isMovingToSpot then
            getgenv().FishmanState.Model.StopMovingToFishingSpot()
            task.wait(0.05)
        end

        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp or not humanoid then
            warn("[Fishman] Character or HumanoidRootPart missing.")
            return false
        end

        isMovingToSpot = true

        pcall(function()
            humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
            humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
            humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
            humanoid.Sit = false
        end)

        spotSeatedConn = getgenv().FishmanState.addConn(humanoid.Seated:Connect(function(isSeated, seat)
            if isMovingToSpot and isSeated then
                task.defer(function()
                    if isMovingToSpot and humanoid then
                        humanoid.Sit = false
                        pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Running) end)
                        if seat and seat:FindFirstChild("SeatWeld") then
                            pcall(function() seat.SeatWeld:Destroy() end)
                        end
                    end
                end)
            end
        end))

        -- Disable CanCollide (Noclip) on character body parts to prevent obstacle snagging
        local cachedParts = {}
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                table.insert(cachedParts, part)
                part.CanCollide = false
            end
        end
        spotDescAddedConn = getgenv().FishmanState.addConn(char.DescendantAdded:Connect(function(part)
            if part:IsA("BasePart") then
                table.insert(cachedParts, part)
                part.CanCollide = false
            end
        end))
        spotNoclipConn = getgenv().FishmanState.addConn(RunService.Stepped:Connect(function()
            if not isMovingToSpot or not getgenv().FishmanState._running then return end
            for _, part in ipairs(cachedParts) do
                if part and part.Parent and part.CanCollide then
                    part.CanCollide = false
                end
            end
        end))

        -- Suppress running/walking animations
        local animator = humanoid:FindFirstChildOfClass("Animator")
        if animator then
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                local name = string.lower(track.Name or (track.Animation and track.Animation.Name) or "")
                if string.find(name, "run") or string.find(name, "walk") or string.find(name, "swim") then
                    track:Stop(0)
                end
            end
            spotAnimConn = getgenv().FishmanState.addConn(animator.AnimationPlayed:Connect(function(track)
                if not isMovingToSpot then return end
                local name = string.lower(track.Name or (track.Animation and track.Animation.Name) or "")
                if string.find(name, "run") or string.find(name, "walk") or string.find(name, "swim") then
                    task.defer(function()
                        if isMovingToSpot then
                            track:Stop(0)
                        end
                    end)
                end
            end))
        end

        spotMoveThread = task.spawn(function()
            if getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Notify then
                getgenv().FishmanState.Fluent:Notify({
                    Title = "Move to Fishing Spot",
                    Content = "Moving to (104, 9, -56)...",
                    Duration = 3
                })
            end

            if getgenv().FishmanState.Model.DisableFlight then
                pcall(getgenv().FishmanState.Model.DisableFlight)
            end
            for _, child in ipairs(hrp:GetChildren()) do
                if child.Name == "AutoTravel_Velocity" or child.Name == "AutoTravel_Gyro" or child.Name == "AntiRotation" or child.Name == "AntiGravity" then
                    pcall(function() child:Destroy() end)
                end
            end
            humanoid.PlatformStand = false
            pcall(function()
                humanoid:ChangeState(Enum.HumanoidStateType.Running)
            end)

            -- Cancel any existing upward momentum immediately so we drop to ground level right away
            if hrp.AssemblyLinearVelocity.Y > 0 then
                hrp.AssemblyLinearVelocity = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z)
            end

            local minFloorY = 8

            -- Destroy any leftover safety platform
            local oldPlat = workspace:FindFirstChild("FishingSafetyPlatform")
            if oldPlat then
                pcall(function() oldPlat:Destroy() end)
            end

            -- If starting below the floor limit (Y=8), immediately raise to Y=8
            if hrp.Position.Y < minFloorY then
                hrp.CFrame = CFrame.new(hrp.Position.X, minFloorY, hrp.Position.Z) * hrp.CFrame.Rotation
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.Velocity = Vector3.zero
            end

            local function computeWaypoints(fromPos)
                local startPos = fromPos
                -- If starting in mid-air, raycast down to find ground for pathfinding
                local rpParams = RaycastParams.new()
                rpParams.FilterDescendantsInstances = {char}
                rpParams.FilterType = Enum.RaycastFilterType.Exclude
                local floorRay = workspace:Raycast(fromPos, Vector3.new(0, -300, 0), rpParams)
                if floorRay then
                    startPos = floorRay.Position + Vector3.new(0, 2, 0)
                end
                if startPos.Y < minFloorY then
                    startPos = Vector3.new(startPos.X, minFloorY, startPos.Z)
                end

                local path = PathfindingService:CreatePath({
                    AgentRadius = 2.0,
                    AgentHeight = 5,
                    AgentCanJump = false,
                    WaypointSpacing = 3.5,
                    Costs = { Water = 50 }
                })

                local pathSuccess = pcall(function()
                    path:ComputeAsync(startPos, targetPos)
                end)

                local pts = {}
                if pathSuccess and path.Status == Enum.PathStatus.Success then
                    pts = path:GetWaypoints()
                else
                    local dist = (fromPos - targetPos).Magnitude
                    local steps = math.max(2, math.floor(dist / 4))
                    for i = 1, steps do
                        local alpha = i / steps
                        local p = fromPos:Lerp(targetPos, alpha)
                        table.insert(pts, { Position = p, Action = Enum.PathWaypointAction.Walk })
                    end
                end
                return pts
            end

            local bv = hrp:FindFirstChild("FishingSpotBV") or Instance.new("BodyVelocity")
            bv.Name = "FishingSpotBV"
            bv.MaxForce = Vector3.new(9e5, 9e5, 9e5)
            bv.Velocity = Vector3.zero
            bv.Parent = hrp

            local bg = hrp:FindFirstChild("FishingSpotBG") or Instance.new("BodyGyro")
            bg.Name = "FishingSpotBG"
            bg.MaxTorque = Vector3.new(0, 9e5, 0) -- Only yaw: keeps character upright and turns naturally
            bg.P = 2e4
            bg.D = 500
            bg.CFrame = hrp.CFrame
            bg.Parent = hrp

            local hipOffset = 3.0
            if humanoid and humanoid.HipHeight and humanoid.HipHeight > 0 then
                hipOffset = humanoid.HipHeight + (hrp.Size.Y / 2)
            end

            local moveSpeed = 60
            local reachedTarget = false

            local waypoints = computeWaypoints(hrp.Position)
            local currentWpIndex = 1

            local rpParams = RaycastParams.new()
            rpParams.FilterDescendantsInstances = {char}
            rpParams.FilterType = Enum.RaycastFilterType.Exclude

            while isMovingToSpot and getgenv().FishmanState._running and hrp.Parent and currentWpIndex <= #waypoints do
                local wp = waypoints[currentWpIndex]
                local wpPos = wp.Position
                local isLast = (currentWpIndex == #waypoints)
                local wpThreshold = isLast and 2.0 or 3.5

                local stuckTimer = 0
                local lastPos = hrp.Position

                while isMovingToSpot and getgenv().FishmanState._running and hrp.Parent do
                    if humanoid.Health <= 0 then break end

                    -- Prevent getting seated on chairs/benches while traveling
                    if humanoid.Sit or humanoid:GetState() == Enum.HumanoidStateType.Seated then
                        humanoid.Sit = false
                        pcall(function()
                            humanoid:ChangeState(Enum.HumanoidStateType.Running)
                        end)
                        for _, child in ipairs(char:GetDescendants()) do
                            if child:IsA("Weld") and (child.Name == "SeatWeld" or string.find(child.Name:lower(), "seat")) then
                                pcall(function() child:Destroy() end)
                            end
                        end
                    end

                    local curPos = hrp.Position

                    -- Minimum floor limit: character can never go down below Y = 8
                    if curPos.Y < minFloorY then
                        hrp.CFrame = CFrame.new(curPos.X, minFloorY, curPos.Z) * hrp.CFrame.Rotation
                        curPos = hrp.Position
                        if hrp.AssemblyLinearVelocity.Y < 0 then
                            hrp.AssemblyLinearVelocity = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z)
                        end
                    end

                    local distToFinal = (Vector3.new(curPos.X, 0, curPos.Z) - Vector3.new(targetPos.X, 0, targetPos.Z)).Magnitude
                    if distToFinal <= 3.0 then
                        reachedTarget = true
                        break
                    end

                    local horizDiff = Vector3.new(wpPos.X - curPos.X, 0, wpPos.Z - curPos.Z)
                    local horizDist = horizDiff.Magnitude

                    if horizDist <= wpThreshold then
                        currentWpIndex = currentWpIndex + 1
                        break
                    end

                    local dt = RunService.Heartbeat:Wait()
                    local moveDir = safeFlatUnit((horizDist > 0.1) and horizDiff or (targetPos - curPos), hrp.CFrame.LookVector)

                    if (curPos - lastPos).Magnitude < 0.25 then
                        stuckTimer = stuckTimer + dt
                        -- Natural jump attempt when approaching small fences or curbs
                        if stuckTimer > 0.12 and stuckTimer < 0.25 then
                            pcall(function()
                                humanoid.Jump = true
                            end)
                        end
                        if stuckTimer > 0.35 then
                            -- Teleport 2 studs forward past obstacle, preserving altitude but at least minFloorY 8
                            local teleY = math.max(curPos.Y, minFloorY) + 0.5
                            hrp.CFrame = CFrame.new(curPos.X + (moveDir.X * 2.0), teleY, curPos.Z + (moveDir.Z * 2.0)) * hrp.CFrame.Rotation
                            hrp.AssemblyLinearVelocity = Vector3.zero
                            hrp.Velocity = Vector3.zero

                            -- Re-pathfind from the new position 2 studs away
                            waypoints = computeWaypoints(hrp.Position)
                            currentWpIndex = 1
                            break
                        end
                    else
                        stuckTimer = 0
                        lastPos = curPos
                    end

                    -- Find true ground surface below player or use waypoint ground height
                    local groundY = wpPos.Y
                    local groundHit = workspace:Raycast(curPos + Vector3.new(0, 3, 0), Vector3.new(0, -20, 0), rpParams)
                    if groundHit and groundHit.Position and math.abs(groundHit.Position.Y - wpPos.Y) < 5 then
                        groundY = groundHit.Position.Y
                    end

                    -- Target altitude: ground surface + hip standing offset (feet right on the ground), floor limit at least minFloorY
                    local desiredY = math.max(groundY + hipOffset, minFloorY)
                    local yDiff = desiredY - curPos.Y

                    local yVelocity = math.clamp(yDiff * 15, -20, 25)
                    if curPos.Y <= minFloorY and yVelocity < 0 then
                        yVelocity = 0
                    end

                    bv.MaxForce = Vector3.new(9e5, 9e5, 9e5)
                    bv.Velocity = Vector3.new(moveDir.X * moveSpeed, yVelocity, moveDir.Z * moveSpeed)

                    -- Suppress running/walking animation
                    pcall(function()
                        humanoid:Move(Vector3.zero, false)
                    end)

                    if horizDist > 0.5 then
                        bg.CFrame = CFrame.lookAt(curPos, curPos + Vector3.new(moveDir.X, 0, moveDir.Z))
                    end
                end

                if reachedTarget then break end
            end

            getgenv().FishmanState.Model.StopMovingToFishingSpot()

            if reachedTarget or (hrp and (hrp.Position - targetPos).Magnitude <= 5) then
                print("[Fishman] Arrived at Fishing Spot (104, 9, -56)! Stopping completely.")
                if getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Notify then
                    getgenv().FishmanState.Fluent:Notify({
                        Title = "Move to Fishing Spot",
                        Content = "Arrived at Fishing Spot (104, 9, -56)! Movement stopped.",
                        Duration = 4
                    })
                end
            end
        end)

        return true
    end

    getgenv().MoveToFishingSpot = getgenv().FishmanState.Model.MoveToFishingSpot

    
    -- ======================================================================
    -- 🔨 CRAFTING SUBSYSTEM
    -- ======================================================================
    local lastGeppoEffectTick = 0
    local lastGeppoRemoteTick = 0
    local function PlayGeppoEffect(character, rootPart)
        local currentTick = tick()
        local cf = rootPart.CFrame * CFrame.new(0, -3, 0)
        
        if currentTick - lastGeppoEffectTick >= 0.2 then
            lastGeppoEffectTick = currentTick
            pcall(function()
                if _G.PlayEffect then
                    _G.PlayEffect("Geppo", nil, {char = character, cf = cf})
                end
            end)
        end
        
        if currentTick - lastGeppoRemoteTick >= 2 then
            lastGeppoRemoteTick = currentTick
            pcall(function()
                local stats = game.ReplicatedStorage:FindFirstChild("Stats" .. LocalPlayer.Name)
                local fs = stats and stats:FindFirstChild("Stats") and stats.Stats:FindFirstChild("FightingStyle")
                local skillName = "Sky Walk2"
                if fs then
                    if fs.Value == "Rokushiki" then skillName = "Geppo"
                    elseif fs.Value == "BlackLeg" then skillName = "Sky Walk"
                    elseif fs.Value == "Kamishiki" then skillName = "KamishikiGeppo"
                    end
                end
                game.ReplicatedStorage.Events.Skill:InvokeServer(skillName, {char = character, cf = cf})
            end)
        end
    end

    local function CraftFlyToAndWait(targetVector)
        local character = LocalPlayer.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not rootPart or not humanoid then return end
        
        getgenv().FishmanState.Model.State.isCraftFlying = true
        local speed = getgenv().FishmanState.Model.State.shipSpeed or 150
        
        print(string.format("[AutoCraft] going to %d %d %d...", math.round(targetVector.X), math.round(targetVector.Y), math.round(targetVector.Z)))
        
        humanoid.PlatformStand = true
        local bg = rootPart:FindFirstChild("AutoTravel_Gyro") or Instance.new("BodyGyro")
        bg.Name = "AutoTravel_Gyro"
        bg.P = 9e4
        bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
        bg.CFrame = rootPart.CFrame
        bg.Parent = rootPart
        
        local bv = rootPart:FindFirstChild("AutoTravel_Velocity") or Instance.new("BodyVelocity")
        bv.Name = "AutoTravel_Velocity"
        bv.Velocity = Vector3.zero
        bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        bv.Parent = rootPart
        
        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.FilterDescendantsInstances = {character}
        
        local maxDuration = 30
        local startTime = tick()
        
        local craftParts = {}
        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") then table.insert(craftParts, part) end
        end
        
        local reachedDestination = false
        local wasCancelled = false
        while getgenv().FishmanState.Model.State.isCraftFlying
            and getgenv().FishmanState._running
            and getgenv().FishmanSession == mySession
            and not getgenv().FishmanState._isEmergencyPaused
            and rootPart.Parent
            and (tick() - startTime) < maxDuration do
            if not getgenv().FishmanState.Model.State.autoCraft and not getgenv().FishmanState.Model.State.isRefillingMegBait and not getgenv().FishmanState.Model.State.isManualTraveling and not getgenv().FishmanState.Model.State.isCurrentlyCrafting then
                wasCancelled = true
                break
            end
            
            local currentPos = rootPart.Position
            local flatDiff = Vector3.new(targetVector.X - currentPos.X, 0, targetVector.Z - currentPos.Z)
            local flatDist = flatDiff.Magnitude
            local totalDist = (targetVector - currentPos).Magnitude
            
            if totalDist <= 4 or (flatDist <= 3 and math.abs(targetVector.Y - currentPos.Y) <= 5) then
                reachedDestination = true
                break
            end
            
            -- Raycast down to keep on ground dynamically
            local groundRay = workspace:Raycast(currentPos + Vector3.new(0, 5, 0), Vector3.new(0, -30, 0), rayParams)
            local groundY = groundRay and (groundRay.Position.Y + 3.5) or targetVector.Y
            
            local targetPos = Vector3.new(targetVector.X, groundY, targetVector.Z)
            local moveDir = (targetPos - currentPos)
            local moveDist = moveDir.Magnitude
            
            if moveDist > 0.5 then
                local unitDir = moveDir.Unit
                bv.Velocity = unitDir * math.min(speed, moveDist * 15 + 10)
                local lookDir = safeFlatUnit(unitDir, rootPart.CFrame.LookVector)
                bg.CFrame = CFrame.lookAt(currentPos, currentPos + lookDir)
            else
                bv.Velocity = Vector3.zero
            end
            
            for _, part in ipairs(craftParts) do
                if part.Parent and part.CanCollide then
                    part.CanCollide = false
                end
            end
            
            PlayGeppoEffect(character, rootPart)
            task.wait(0.03)
        end
        
        if bv and bv.Parent then bv.Velocity = Vector3.zero end
        if rootPart and rootPart.Parent then
            if reachedDestination or (not wasCancelled and not getgenv().FishmanState._isEmergencyPaused and getgenv().FishmanState._running and (rootPart.Position - targetVector).Magnitude <= 35) then
                rootPart.CFrame = CFrame.new(targetVector) * rootPart.CFrame.Rotation
                print(string.format("[AutoCraft] Arrived at %d %d %d!", math.round(targetVector.X), math.round(targetVector.Y), math.round(targetVector.Z)))
            else
                print("[AutoCraft] Flight stopped early before reaching destination.")
            end
            rootPart.AssemblyLinearVelocity = Vector3.zero
            rootPart.AssemblyAngularVelocity = Vector3.zero
        end
        restoreCoreBodyCollision(character)
        getgenv().FishmanState.Model.State.isCraftFlying = false
    end

    getgenv().FishmanState.Model.CraftFlyPath = function(pathTable)
        for _, targetPos in ipairs(pathTable) do 
            if not getgenv().FishmanState.Model.State.autoCraft and not getgenv().FishmanState.Model.State.isRefillingMegBait and not getgenv().FishmanState.Model.State.isManualTraveling and not getgenv().FishmanState.Model.State.isCurrentlyCrafting then break end
            CraftFlyToAndWait(targetPos) 
        end
    end
    
    getgenv().FishmanState.Model.ReturnToShip = function()
        local hoverboard = getgenv().FishmanState.Model.FindHoverboard()
        local targetVector = nil
        
        if hoverboard then
            local hbCFrame = hoverboard:IsA("Model") and hoverboard:GetPivot() or hoverboard.CFrame
            targetVector = (hbCFrame * CFrame.new(0, 3, 4)).Position
            getgenv().FishmanState.Model.SaveHoverboardPos(targetVector)
        elseif getgenv().FishmanState.Model.LoadHoverboardPos() then
            targetVector = getgenv().FishmanState.Model.LoadHoverboardPos()
        else
            return false
        end
        
        local character = LocalPlayer.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        if not rootPart then return false end
        
        getgenv().FishmanState.Model.State.isCraftFlying = true
        getgenv().FishmanState.Model.DisableFlight()
        task.wait(0.1)
        getgenv().FishmanState.Model.EnableFlight()
        local speed = getgenv().FishmanState.Model.State.shipSpeed or 60 
        
        local function TweenTo(point, customSpeed)
            local currentSpeed = customSpeed or speed
            if not getgenv().FishmanState.Model.State.isCraftFlying then return end
            local dist = (rootPart.Position - point).Magnitude
            if dist < 1 then return end
            
            local tweenInfo = TweenInfo.new(dist / currentSpeed, Enum.EasingStyle.Linear)
            local tween = TweenService:Create(rootPart, tweenInfo, {CFrame = CFrame.new(point) * rootPart.CFrame.Rotation})
            tween:Play()
            
            while tween.PlaybackState == Enum.PlaybackState.Playing do
                if not getgenv().FishmanState.Model.State.isCraftFlying then 
                    tween:Cancel()
                    break 
                end
                PlayGeppoEffect(character, rootPart)
                task.wait(0.1)
            end
            pcall(function() tween:Destroy() end)
        end

        local cur = rootPart.Position
        local upPoint = Vector3.new(cur.X, math.max(cur.Y, targetVector.Y) + 500, cur.Z)
        local overPoint = Vector3.new(targetVector.X, upPoint.Y, targetVector.Z)
        
        TweenTo(upPoint, speed * 0.5) -- 50% slower for going up
        TweenTo(overPoint)
        TweenTo(targetVector)
        
        getgenv().FishmanState.Model.DisableFlight()
        getgenv().FishmanState.Model.State.isCraftFlying = false
        return true
    end
    
    local function SafeInvokeQuest(chatState)
        pcall(function() questEvent:InvokeServer({ [1] = "npcChat", [2] = chatState }) end)
    end
    
    getgenv().FishmanState.Model.ExecuteLegendaryCraft = function()
        getgenv().FishmanState.Model.ForceCraftAll()
    end

    getgenv().FishmanState.Model.GetInventoryData = function()
        if inventoryObj and inventoryObj.Value and inventoryObj.Value ~= "" then
            local ok, data = pcall(function() return HttpService:JSONDecode(inventoryObj.Value) end)
            if ok and type(data) == "table" then return data end
        end
        local pguiObj = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("ui") and LocalPlayer.PlayerGui.ui:FindFirstChild("inventoryObj")
        if pguiObj and pguiObj.Value and pguiObj.Value ~= "" then
            local ok, data = pcall(function() return HttpService:JSONDecode(pguiObj.Value) end)
            if ok and type(data) == "table" then return data end
        end
        return nil
    end

    getgenv().FishmanState.Model.GetLegendaryBaitCount = function(inv)
        inv = inv or getgenv().FishmanState.Model.GetInventoryData()
        if not inv or type(inv) ~= "table" then return 0 end
        local val = inv["Legendary Fish Bait"] or inv["Legendary Bait"]
        if val then return tonumber(val) or 0 end
        for k, v in pairs(inv) do
            if type(k) == "string" and string.find(k:lower(), "legendary") and string.find(k:lower(), "bait") then
                return tonumber(v) or 0
            end
        end
        return 0
    end

    getgenv().FishmanState.Model.EnsureAtFishingSpot = function()
        local fishingSpot = getgenv().FishmanState.Model.State.finalTarget or Vector3.new(104, 9, -56)
        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        
        local craftPos = Vector3.new(162, 9, -54)
        local distToSpot = (hrp.Position - fishingSpot).Magnitude
        local distToSen = (hrp.Position - craftPos).Magnitude
        
        if distToSpot > 12 or distToSen < 50 then
            print(string.format("[Fishman Safeguard] Repositioning: Character is %d studs from fishing spot (dist to Sen: %d). Flying to (104, 9, -56)...", math.round(distToSpot), math.round(distToSen)))
            getgenv().FishmanState.Model.State.isCurrentlyCrafting = true
            getgenv().FishmanState.Model.EnableFlight()
            getgenv().FishmanState.Model.CraftFlyPath({ fishingSpot })
            getgenv().FishmanState.Model.DisableFlight()
            getgenv().FishmanState.Model.State.isCurrentlyCrafting = false
            task.wait(0.3)
        end

        local opts = getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Options
        local isFishOn = getgenv().FishmanState.Model.State.isFishing or (opts and opts.T_Fish and opts.T_Fish.Value == true)
        local isDeepSeaOn = getgenv().FishmanState.Model.State.isDeepSeaCatcher or (opts and opts.T_DeepSea and opts.T_DeepSea.Value == true)
        if isFishOn or isDeepSeaOn or getgenv().FishmanState.isAFKModeActive then
            getgenv().FishmanState.Model.EquipRod()
            if isFishOn then getgenv().FishmanState.Model.State.isFishing = true end
            if isDeepSeaOn then getgenv().FishmanState.Model.State.isDeepSeaCatcher = true end
        end
    end

    getgenv().FishmanState.Model.ForceCraftAll = function()
        if getgenv().FishmanState.Model.State.isCurrentlyCrafting then 
            print("[AutoCraft] Crafting is already in progress!")
            return 
        end
        
        print("[AutoCraft] Checking inventory for Legendary Fish and Bait status...")
        local inventoryData = getgenv().FishmanState.Model.GetInventoryData()
        if not inventoryData then
            print("[AutoCraft] ⚠️ Could not retrieve inventory data!")
            if getgenv().FishmanState.Fluent then
                getgenv().FishmanState.Fluent:Notify({ Title = "Craft All", Content = "Could not load inventory data!", Duration = 3 })
            end
            return
        end
        
        -- SAFEGUARD: If Legendary Bait is full (300/300), do NOT craft, do NOT go to Sen!
        local currentLegBait = getgenv().FishmanState.Model.GetLegendaryBaitCount(inventoryData)
        if currentLegBait >= 300 then
            print(string.format("[AutoCraft Safeguard] ⚠️ Legendary Bait is FULL (%d/300)! Skipping craft. Never going to Sen. Returning to fishing spot.", currentLegBait))
            if getgenv().FishmanState.Fluent then
                getgenv().FishmanState.Fluent:Notify({ Title = "Craft Safeguard", Content = "Legendary Bait full (300/300)! Staying at fishing spot.", Duration = 4 })
            end
            getgenv().FishmanState.Model.EnsureAtFishingSpot()
            return
        end
        
        local hasAnyLegendary = false
        for _, legFish in ipairs(LEGENDARY_FISHES) do
            local fishCount = tonumber(inventoryData[legFish]) or 0
            if fishCount > 0 then
                hasAnyLegendary = true
                print(string.format("[AutoCraft] Found %s: %d", legFish, fishCount))
            end
        end
        
        if not hasAnyLegendary then
            print("[AutoCraft] ❌ No Legendary Fish found in inventory!")
            if getgenv().FishmanState.Fluent then
                getgenv().FishmanState.Fluent:Notify({ Title = "Craft All", Content = "No Legendary Fish to craft!", Duration = 3 })
            end
            return
        end
        
        local craftPos = Vector3.new(162, 9, -54)
        print("[AutoCraft] Going to 162, 9, -54 to craft legendary bait...")
        if getgenv().FishmanState.Fluent then
            getgenv().FishmanState.Fluent:Notify({ Title = "Craft All", Content = "Going to 162, 9, -54 to craft Legendary Bait...", Duration = 4 })
        end
        
        getgenv().FishmanState.Model.State.isCurrentlyCrafting = true
        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then 
            getgenv().FishmanState.Model.State.isCurrentlyCrafting = false 
            return 
        end
        
        -- Preserve previous states
        local wasFishing = getgenv().FishmanState.Model.State.isFishing
        local wasDeepSea = getgenv().FishmanState.Model.State.isDeepSeaCatcher
        local wasAutoSell = getgenv().FishmanState.Model.State.autoSell
        local wasAutoTravel = getgenv().FishmanState.Model.State.isAutoTraveling
        local wasAutoCraft = getgenv().FishmanState.Model.State.autoCraft
        
        local craftOk, craftErr = pcall(function()
            -- Temporarily suspend fishing, selling, and normal auto-travel
            getgenv().FishmanState.Model.State.isFishing = false
            getgenv().FishmanState.Model.State.isDeepSeaCatcher = false
            getgenv().FishmanState.Model.State.autoSell = false
            getgenv().FishmanState.Model.State.isAutoTraveling = false
            getgenv().FishmanState.Model.State.autoCraft = true
            getgenv().FishmanState.Model.State.travelMessage = "Going to 162 9 -54..."
            
            getgenv().FishmanState.Model.DisableFlight()
            getgenv().FishmanState.Model.UnequipRod()
            task.wait(1)
            if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused or getgenv().FishmanSession ~= mySession then
                return
            end
            
            getgenv().FishmanState.Model.EnableFlight()
            getgenv().FishmanState.Model.CraftFlyPath({ craftPos })
            if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused or getgenv().FishmanSession ~= mySession then
                return
            end
            
            print("[AutoCraft] Arrived at 162 9 -54! Talking to Sen and crafting Legendary Bait...")
            task.wait(0.5)
            SafeInvokeQuest(true)
            task.wait(0.5)
            
            local currentInv = getgenv().FishmanState.Model.GetInventoryData() or inventoryData
            local currentBaitCount = getgenv().FishmanState.Model.GetLegendaryBaitCount(currentInv)
            for _, legFish in ipairs(LEGENDARY_FISHES) do
                if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused then break end
                local remainingCap = 300 - currentBaitCount
                if remainingCap <= 0 then
                    print("[AutoCraft] Reached 300/300 Legendary Fish Bait cap; stopping craft loop.")
                    break
                end
                local owned = tonumber(currentInv[legFish]) or 0
                local craftCount = math.min(owned, remainingCap)
                if craftCount > 0 and craftingRemote then
                    print(string.format("[AutoCraft] Crafting %dx %s into Legendary Bait (space left: %d)...", craftCount, legFish, remainingCap))
                    local craftedOk, craftedRes = pcall(function()
                        return craftingRemote:InvokeServer({
                            Count = craftCount,
                            ExtraData = { ["Legendary Fish"] = legFish },
                            Method = "Craft",
                            BlueprintItem = "Legendary Fish Bait"
                        })
                    end)
                    if craftedOk and craftedRes == true then
                        currentBaitCount += craftCount
                    end
                    task.wait(0.5)
                end
            end
            
            SafeInvokeQuest(false)
            task.wait(0.3)
            if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused then
                return
            end
            
            local returnTarget = getgenv().FishmanState.Model.State.finalTarget or Vector3.new(104, 9, -56)
            print(string.format("[AutoCraft] Crafting completed! Returning to fishing spot (%d %d %d)...", math.round(returnTarget.X), math.round(returnTarget.Y), math.round(returnTarget.Z)))
            getgenv().FishmanState.Model.State.travelMessage = "Returning to fishing spot..."
            getgenv().FishmanState.Model.CraftFlyPath({ returnTarget })
        end)

        pcall(getgenv().FishmanState.Model.DisableFlight)
        getgenv().FishmanState.Model.State.isCurrentlyCrafting = false
        getgenv().FishmanState.Model.State.travelMessage = ""

        if not craftOk then
            warn("[AutoCraft] Error during ForceCraftAll: " .. tostring(craftErr))
            SafeInvokeQuest(false)
        end

        if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused or getgenv().FishmanSession ~= mySession then
            return
        end

        getgenv().FishmanState.Model.State.autoCraft = wasAutoCraft
        local opts = getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Options
        local resumeFishing = wasFishing or (opts and opts.T_Fish and opts.T_Fish.Value == true) or false
        local resumeDeepSea = wasDeepSea or (opts and opts.T_DeepSea and opts.T_DeepSea.Value == true) or false

        getgenv().FishmanState.Model.State.autoSell = wasAutoSell
        getgenv().FishmanState.Model.State.isAutoTraveling = wasAutoTravel
        getgenv().FishmanState.Model.State.isDeepSeaCatcher = resumeDeepSea
        getgenv().FishmanState.Model.State.isFishing = resumeFishing
        
        if resumeFishing or resumeDeepSea or getgenv().FishmanState.isAFKModeActive then
            pcall(getgenv().FishmanState.Model.EquipRod)
        end
        
        if craftOk then
            print(string.format("[AutoCraft] ✅ Successfully crafted legendary bait and returned to fishing spot! (Resumed AutoFish: %s, DeepSea: %s)", tostring(resumeFishing), tostring(resumeDeepSea)))
            if getgenv().FishmanState.Fluent then
                getgenv().FishmanState.Fluent:Notify({ Title = "Craft All", Content = "Finished crafting Legendary Bait and returned to fishing spot!", Duration = 4 })
            end
        end
    end
    
    -- ======================================================================
    -- 🎣 FISHING & INVENTORY MANAGEMENT
    -- ======================================================================
    getgenv().FishmanState.Model.EquipRod = function()
        local character = LocalPlayer.Character
        local humanoid  = character and character:FindFirstChildOfClass("Humanoid")
        if not humanoid then return end
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") and (table.find(VALID_RODS, tool.Name) or tool.Name:match("Rod")) then return end
        end
        local backpack = LocalPlayer:FindFirstChild("Backpack")
        if backpack then
            for _, tool in ipairs(backpack:GetChildren()) do
                if tool:IsA("Tool") and (table.find(VALID_RODS, tool.Name) or tool.Name:match("Rod")) then
                    humanoid:EquipTool(tool)
                    task.wait(0.2)
                    return
                end
            end
        end
    end

    getgenv().FishmanState.Model.UnequipRod = function()
        local character = LocalPlayer.Character
        if not character then return end
        local humanoid  = character and character:FindFirstChildOfClass("Humanoid")
        if not humanoid then return end
        for _, tool in ipairs(character:GetChildren()) do
            if tool:IsA("Tool") and (table.find(VALID_RODS, tool.Name) or tool.Name:match("Rod")) then
                humanoid:UnequipTools()
                task.wait(0.2)
                return
            end
        end
    end
    
    getgenv().FishmanState.Model.BuyNearestBait = function()
        if getgenv().FishmanState.Model.State.isBuying then return end
        if not buyableItems or not shopEvent then return end
        local character = LocalPlayer.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        if not rootPart then return end

        getgenv().FishmanState.Model.State.isBuying = true
        pcall(function()
            local nearest, nearestDist = nil, BAIT_SEARCH_RADIUS

            if not cachedBaitItems then
                cachedBaitItems = {}
                for _, item in ipairs(buyableItems:GetChildren()) do
                    if string.find(string.lower(item.Name), "bait", 1, true) then
                        table.insert(cachedBaitItems, item)
                    end
                end
                getgenv().FishmanState.addConn(buyableItems.ChildAdded:Connect(function(item)
                    if item and string.find(string.lower(item.Name), "bait", 1, true) then
                        table.insert(cachedBaitItems, item)
                    end
                end))
            end

            for idx = #cachedBaitItems, 1, -1 do
                local item = cachedBaitItems[idx]
                if not item or not item.Parent then
                    table.remove(cachedBaitItems, idx)
                else
                    local pos = nil
                    if item:IsA("BasePart") then
                        pos = item.Position
                    elseif item:IsA("Model") then
                        pos = (item.PrimaryPart and item.PrimaryPart.Position) or item:GetPivot().Position
                    end
                    if pos then
                        local d = (rootPart.Position - pos).Magnitude
                        if d < nearestDist then
                            nearestDist = d
                            nearest = item
                        end
                    end
                end
            end

            if nearest then
                local inv = getgenv().FishmanState.Model.GetInventoryData()
                local curOwned = (inv and tonumber(inv[nearest.Name])) or 0
                local amountToBuy = math.clamp(BUY_AMOUNT - curOwned, 0, BUY_AMOUNT)
                if amountToBuy > 0 then
                    pcall(function()
                        if shopEvent:IsA("RemoteFunction") then shopEvent:InvokeServer(nearest, amountToBuy)
                        else shopEvent:FireServer(nearest, amountToBuy) end
                    end)
                end
            end
        end)
        task.wait(0.5)
        getgenv().FishmanState.Model.State.isBuying = false
    end

    local hoverboardSaveFile = "FISHMAN23_HoverboardPos_" .. LocalPlayer.Name .. ".json"
    
    getgenv().FishmanState.Model.SaveHoverboardPos = function(pos)
        getgenv().CachedHoverboardTailPos = pos
        if writefile and HttpService then
            local data = { X = pos.X, Y = pos.Y, Z = pos.Z }
            pcall(function()
                writefile(hoverboardSaveFile, HttpService:JSONEncode(data))
            end)
        end
    end
    
    getgenv().FishmanState.Model.LoadHoverboardPos = function()
        if getgenv().CachedHoverboardTailPos then
            return getgenv().CachedHoverboardTailPos
        end
        if isfile and readfile and HttpService and isfile(hoverboardSaveFile) then
            local success, decoded = pcall(function()
                return HttpService:JSONDecode(readfile(hoverboardSaveFile))
            end)
            if success and type(decoded) == "table" and decoded.X and decoded.Y and decoded.Z then
                local pos = Vector3.new(decoded.X, decoded.Y, decoded.Z)
                getgenv().CachedHoverboardTailPos = pos
                return pos
            end
        end
        return nil
    end

    getgenv().FishmanState.Model.FindHoverboard = function()
        if getgenv().CachedHoverboard and getgenv().CachedHoverboard.Parent then
            return getgenv().CachedHoverboard
        end
        local character = LocalPlayer.Character
        local possibleNames = {
            LocalPlayer.Name .. "Ship",
            LocalPlayer.Name .. "Striker",
            LocalPlayer.Name .. "Hoverboard",
            LocalPlayer.Name .. "Coffin",
            LocalPlayer.Name .. "Boat"
        }
        if character then
            local hum = character:FindFirstChild("Humanoid")
            if hum and hum.SeatPart and hum.SeatPart.Name == "VehicleSeat" and hum.SeatPart.Parent then
                local pName = hum.SeatPart.Parent.Name
                if table.find(possibleNames, pName) or pName:find(LocalPlayer.Name) then
                    getgenv().CachedHoverboard = hum.SeatPart
                    return hum.SeatPart
                end
            end
        end
        local shipsFolder = workspace:FindFirstChild("Ships")
        if shipsFolder then
            local myShip = nil
            for _, name in ipairs(possibleNames) do
                myShip = shipsFolder:FindFirstChild(name)
                if myShip then break end
            end
            if myShip then
                local seat = myShip:FindFirstChild("VehicleSeat", true) or myShip:FindFirstChildOfClass("VehicleSeat")
                if seat then
                    getgenv().CachedHoverboard = seat
                    return seat
                else
                    getgenv().CachedHoverboard = myShip
                    return myShip
                end
            end
        end
        return nil
    end

    getgenv().FishmanState.Model.RefillMegBait = function()
        if getgenv().FishmanState.Model.State.isRefillingMegBait then return end
        local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end

        getgenv().FishmanState.Model.State.isRefillingMegBait = true
        local originalPos = hrp.Position
        local wasAutoCraft = getgenv().FishmanState.Model.State.autoCraft

        local ok, err = pcall(function()
            getgenv().FishmanState.Model.State.isAutoTraveling = false
            getgenv().FishmanState.Model.DisableFlight()
            getgenv().FishmanState.Model.UnequipRod()
            task.wait(1)
            if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused or getgenv().FishmanSession ~= mySession then
                return
            end

            getgenv().FishmanState.Model.EnableFlight()
            getgenv().FishmanState.Model.State.autoCraft = true

            print("🚀 [MegStackLoc] 0 Common Fish Bait detected! Flying to island (-6760, 27, 9191)...")
            getgenv().FishmanState.Model.CraftFlyPath({ Vector3.new(-6760, 27, 9191) })
            if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused or getgenv().FishmanSession ~= mySession then
                return
            end

            print("⏳ [MegStackLoc] Arrived! Waiting 5 seconds for your macro to buy baits...")
            task.wait(5)
            if not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused or getgenv().FishmanSession ~= mySession then
                return
            end

            print("🚀 [MegStackLoc] Flying back to fishing spot...")
            local hoverboard = getgenv().FishmanState.Model.FindHoverboard()
            if hoverboard then
                local hbCFrame = hoverboard:IsA("Model") and hoverboard:GetPivot() or hoverboard.CFrame
                local tailPos = (hbCFrame * CFrame.new(0, 3, 4)).Position
                getgenv().FishmanState.Model.SaveHoverboardPos(tailPos)
                getgenv().FishmanState.Model.CraftFlyPath({ tailPos })
            elseif getgenv().FishmanState.Model.LoadHoverboardPos() then
                getgenv().FishmanState.Model.CraftFlyPath({ getgenv().FishmanState.Model.LoadHoverboardPos() })
            else
                getgenv().FishmanState.Model.CraftFlyPath({ originalPos })
            end
        end)

        if not ok then
            warn("[MegStackLoc] Error during RefillMegBait: " .. tostring(err))
        end

        getgenv().FishmanState.Model.State.autoCraft = wasAutoCraft
        pcall(getgenv().FishmanState.Model.DisableFlight)
        getgenv().FishmanState.Model.State.isRefillingMegBait = false

        if getgenv().FishmanState._running and not getgenv().FishmanState._isEmergencyPaused then
            pcall(getgenv().FishmanState.Model.EquipRod)
            if ok then
                print("✅ [MegStackLoc] Returned to fishing spot. Resuming operations.")
            end
        end
    end

    getgenv().FishmanState.Model.CheckInventory = function()
        local inventoryData = getgenv().FishmanState.Model.GetInventoryData()
        if not inventoryData then return end

        if getgenv().FishmanState.UpdateSessionStats then
            getgenv().FishmanState.UpdateSessionStats(inventoryData)
        end
        
        if getgenv().FishmanState.Model.State.isMegStackLoc and not getgenv().FishmanState.Model.State.isRefillingMegBait then
            if (tonumber(inventoryData["Common Fish Bait"]) or 0) <= 0 then
                task.spawn(getgenv().FishmanState.Model.RefillMegBait)
            end
        end

        if getgenv().FishmanState.Model.State.autoBuy and not getgenv().FishmanState.Model.State.isBuying then
            if (tonumber(inventoryData[BAIT_NAME]) or 0) < MIN_BAIT then getgenv().FishmanState.Model.BuyNearestBait() end
        end

        if getgenv().FishmanState.Model.State.autoSell and sellEvent then
            local currentPeli = (peliObject and tonumber(peliObject.Value)) or 0
            if currentPeli < MAX_PELI then
                for _, fishName in ipairs(fishToSell) do
                    if peliObject and (tonumber(peliObject.Value) or 0) >= MAX_PELI then
                        break
                    end
                    if (tonumber(inventoryData[fishName]) or 0) >= 1 then
                        pcall(function() sellEvent:InvokeServer({ Fish = fishName, All = true, Method = "SellFish" }) end)
                    end
                end
            end
        end
    end
    getgenv().FishmanState.Model.countMegalodons = function()
        local count = 0
        local folders = {workspace:FindFirstChild("NPCs"), workspace:FindFirstChild("Env")}
        for _, folder in ipairs(folders) do
            if folder then
                for _, child in ipairs(folder:GetChildren()) do
                    if child.Name == "Megalodon" and child:FindFirstChild("Humanoid") and child.Humanoid.Health > 0 then
                        count = count + 1
                    end
                end
            end
        end
        return count
    end
    
-- === FISHING LOGIC ===
local function EquipRod()
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChild("Backpack") or LocalPlayer:WaitForChild("Backpack", 5)
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    if not humanoid then return false end
    
    for _, tool in ipairs(char:GetChildren()) do
        if tool:IsA("Tool") and (table.find(VALID_RODS, tool.Name) or tool.Name:match("Rod")) then return true end
    end
    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if tool:IsA("Tool") and (table.find(VALID_RODS, tool.Name) or tool.Name:match("Rod")) then
                humanoid:EquipTool(tool)
                task.wait() 
                return true
            end
        end
    end
    return false
end

local waterRayParams = RaycastParams.new()
waterRayParams.FilterType = Enum.RaycastFilterType.Exclude
waterRayParams.IgnoreWater = false
local waterCharFilter = { LocalPlayer.Character }
waterRayParams.FilterDescendantsInstances = waterCharFilter
getgenv().FishmanState.addConn(LocalPlayer.CharacterAdded:Connect(function(newChar)
    waterCharFilter[1] = newChar
    waterRayParams.FilterDescendantsInstances = waterCharFilter
end))
local cachedFallbackWaterY = nil

local function GetWaterLevel(targetPos)
    -- Match game's exact Bobble._bobbleFall threshold (workspace.Env.WaterStuff.Falls.Position.Y) when loaded
    local envFolder = workspace:FindFirstChild("Env")
    local waterStuff = envFolder and envFolder:FindFirstChild("WaterStuff")
    local falls = waterStuff and waterStuff:FindFirstChild("Falls")
    if falls and falls:IsA("BasePart") then
        return falls.Position.Y
    end

    if waterCharFilter[1] ~= LocalPlayer.Character then
        waterCharFilter[1] = LocalPlayer.Character
        waterRayParams.FilterDescendantsInstances = waterCharFilter
    end
    
    local rayY = (targetPos and targetPos.Y or 10) + 30
    local rayStart = Vector3.new(targetPos.X, rayY, targetPos.Z)
    local hit = workspace:Raycast(rayStart, Vector3.new(0, -150, 0), waterRayParams)
    if hit then
        if hit.Material == Enum.Material.Water or string.find(string.lower(hit.Instance.Name), "water") or string.find(string.lower(hit.Instance.Name), "sea") or string.find(string.lower(hit.Instance.Name), "ocean") then
            return hit.Position.Y
        end
    end
    
    if cachedFallbackWaterY then
        return cachedFallbackWaterY
    end
    local ocean = workspace:FindFirstChild("Ocean")
    if ocean then
        for _, part in ipairs(ocean:GetDescendants()) do
            if part:IsA("BasePart") then
                cachedFallbackWaterY = part.Position.Y + (part.Size.Y / 2)
                return cachedFallbackWaterY
            end
        end
    end
    
    if hit then return hit.Position.Y end
    return targetPos and targetPos.Y or 0
end

local function pullHookToPlayer(hook)
    if not hook or not hook.Parent then return end
    local char = LocalPlayer.Character
    local targetRoot = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
    if not targetRoot then return end

    local targetPos = targetRoot.Position
    local existingBp = hook:FindFirstChildOfClass("BodyPosition")
    if existingBp then
        existingBp.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        existingBp.P = 100000
        existingBp.D = 1000
        existingBp.Position = targetPos
    end
    if hook:IsA("BasePart") then
        hook.Anchored = false
        hook.AssemblyLinearVelocity = Vector3.zero
    end
    hook:PivotTo(CFrame.new(targetPos))
end

local function DoFishingCycle()
    getgenv().FishmanLastCycleTime = os.clock()
    if getgenv().FishmanState.Model.State.isCurrentlyCrafting or getgenv().FishmanState.Model.State.isCraftFlying then
        return true
    end

    local actionRemote = getActionRemote()
    if not actionRemote then
        task.wait(0.5)
        return true
    end

    local rootPart = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not rootPart then return true end

    -- Clean up any stuck hook or unclosed session from an earlier disconnect/timeout (0ms delay if none exists)
    local effectsFolder = workspace:FindFirstChild("Effects")
    local hookName = LocalPlayer.Name .. "'s hook"
    local existingHook = effectsFolder and effectsFolder:FindFirstChild(hookName)
    local staleSessionKey = getgenv().FishmanState._activeSessionKey
    local staleActionKey = getgenv().FishmanState._activeActionKey
    if existingHook or staleSessionKey then
        closeFishingSession(actionRemote, existingHook, staleSessionKey, staleActionKey, existingHook ~= nil)
        task.wait()
    end

    if not EquipRod() then
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hum or hum.Health <= 0 then
            -- Respawning: wait patiently without disabling auto-fish
            task.wait(1)
            return true
        end
        -- Give Backpack replication one brief retry before stopping auto-fish
        task.wait(1.5)
        if not EquipRod() then
            warn("[Fishman] No Fishing Rod found in Character or Backpack! Stopping auto-fish.")
            if getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Notify then
                getgenv().FishmanState.Fluent:Notify({
                    Title = "Missing Fishing Rod",
                    Content = "No Fishing Rod found in inventory! Auto-Fish stopped.",
                    Duration = 5
                })
            end
            return false
        end
    end
    local castDistance = 10
    local forwardVec = rootPart and rootPart.CFrame.LookVector or Vector3.new(0, 0, -1)
    local flatForward = Vector3.new(forwardVec.X, 0, forwardVec.Z)
    if flatForward.Magnitude > 0.01 then
        flatForward = flatForward.Unit
    else
        flatForward = Vector3.new(0, 0, -1)
    end
    
    local castOrigin = rootPart and rootPart.Position or Vector3.new(104, 9, -56)
    local targetX = castOrigin.X + (flatForward.X * castDistance)
    local targetZ = castOrigin.Z + (flatForward.Z * castDistance)
    local waterLevelY = GetWaterLevel(Vector3.new(targetX, castOrigin.Y, targetZ))
    
    local throwGoal = Vector3.new(targetX, waterLevelY, targetZ)
    
    local activeBait = (getgenv().FishmanState.Model and getgenv().FishmanState.Model.State and getgenv().FishmanState.Model.State.selectedBait) or GlobalMem.FishmanBaitType or BAIT_NAME or "Common Fish Bait"

    if activeBait == "Legendary Fish Bait" or activeBait == "Rare Fish Bait" then
        local inv = getgenv().FishmanState.Model.GetInventoryData and getgenv().FishmanState.Model.GetInventoryData()
        local specialBaitCount = 0
        if activeBait == "Legendary Fish Bait" then
            specialBaitCount = getgenv().FishmanState.Model.GetLegendaryBaitCount and getgenv().FishmanState.Model.GetLegendaryBaitCount(inv) or 0
        elseif inv then
            specialBaitCount = tonumber(inv["Rare Fish Bait"]) or 0
        end
        if specialBaitCount <= 0 then
            if not getgenv().FishmanState._lastBaitWarn or (tick() - getgenv().FishmanState._lastBaitWarn > 10) then
                getgenv().FishmanState._lastBaitWarn = tick()
                print("[Fishman] ⚠️ Out of " .. tostring(activeBait) .. "!")
                if getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Notify then
                    getgenv().FishmanState.Fluent:Notify({
                        Title = "Bait Warning",
                        Content = "Out of " .. tostring(activeBait) .. "!",
                        Duration = 3
                    })
                end
            end
            task.wait(2)
            return true
        end
    end

    getgenv().FishmanLastCycleTime = os.clock()
    local success, throwResponse = pcall(function()
        return actionRemote:InvokeServer({ 
            Bait = activeBait, 
            Action = "Throw", 
            Goal = throwGoal 
        })
    end)
    getgenv().FishmanLastCycleTime = os.clock()
    
    if not success or type(throwResponse) ~= "table" or not throwResponse.Accepted then
        pcall(function() actionRemote:InvokeServer({ Action = "Cancel" }) end)
        task.wait(0.5)
        return true 
    end

    if getgenv().FishmanState.SessionStats then
        getgenv().FishmanState.SessionStats.totalCasts = (getgenv().FishmanState.SessionStats.totalCasts or 0) + 1
    end
    
    local sessionKey = throwResponse.SessionKey
    local actionKey = throwResponse.ActionKey
    setSessionKeys(sessionKey, actionKey)

    effectsFolder = effectsFolder or workspace:FindFirstChild("Effects")
    local hook = effectsFolder and effectsFolder:WaitForChild(hookName, 5)
    
    if not hook then
        closeFishingSession(actionRemote, nil, sessionKey, actionKey, false)
        return true
    end
    
    local surfacePosition = Vector3.new(throwGoal.X, waterLevelY, throwGoal.Z)
    
    hook:PivotTo(CFrame.new(surfacePosition))
    if hook:IsA("BasePart") then
        hook.AssemblyLinearVelocity = Vector3.zero
    end
    
    local bp = Instance.new("BodyPosition")
    bp.MaxForce = Vector3.new(0, 2000000000, 0)
    bp.Position = surfacePosition
    bp.Parent = hook
    
    -- Send Landed immediately (0ms delay); only retry if server rejects while idle/lagging
    local landedAccepted = false
    for attempt = 1, 3 do
        getgenv().FishmanLastCycleTime = os.clock()
        local landSuccess, landedResponse = invokeFishingAction(actionRemote, {
            Action = "Landed",
            SessionKey = sessionKey,
            ActionKey = actionKey
        })
        if landSuccess and type(landedResponse) == "table" then
            if landedResponse.ActionKey then
                actionKey = landedResponse.ActionKey
            end
            if landedResponse.Accepted then
                landedAccepted = true
                break
            end
        end
        if attempt < 3 and hook.Parent and (getgenv().FishmanState.Model.State.isFishing or getgenv().FishmanState.Model.State.isDeepSeaCatcher) then
            task.wait(0.05)
        end
    end
    
    if not landedAccepted then
        closeFishingSession(actionRemote, hook, sessionKey, actionKey, false)
        task.wait(0.5)
        return true
    end
    
    local maxWait = 30 
    local waitStart = os.clock()
    local fishBitten = false
    
    while (os.clock() - waitStart) < maxWait do
        getgenv().FishmanLastCycleTime = os.clock()
        if not (getgenv().FishmanState.Model.State.isFishing or getgenv().FishmanState.Model.State.isDeepSeaCatcher) then
            closeFishingSession(actionRemote, hook, sessionKey, actionKey, false)
            return true
        end
        if not hook.Parent then
            break
        end
        
        if hook:GetAttribute("Caught") == true or hook:FindFirstChild("ReelLoop") then
            fishBitten = true
            break
        end
        task.wait(0.05)
    end
    
    if fishBitten then
        local isBeast = true
        if getgenv().FishmanState.Model.State.isDeepSeaCatcher and not getgenv().FishmanState.Model.State.isFishing then
            local beastDetected = false
            local bWaited = 0
            local initialSoundTime = nil
            local charRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            
            if not getgenv().DSC_SoundCache then
                getgenv().DSC_SoundCache = {}
                local function onNewSound(child)
                    if child:IsA("Sound") and string.find(child.Name, "DeepSea") then
                        if not table.find(getgenv().DSC_SoundCache, child) then
                            table.insert(getgenv().DSC_SoundCache, child)
                        end
                    end
                end
                getgenv().FishmanState.addConn(workspace.DescendantAdded:Connect(onNewSound))
                getgenv().FishmanState.addConn(game:GetService("SoundService").DescendantAdded:Connect(onNewSound))
                local charDescConn = nil
                if LocalPlayer.Character then
                    charDescConn = LocalPlayer.Character.DescendantAdded:Connect(onNewSound)
                    getgenv().FishmanState.addConn(charDescConn)
                end
                getgenv().FishmanState.addConn(LocalPlayer.CharacterAdded:Connect(function(char)
                    if charDescConn then
                        if getgenv().FishmanState.removeConn then
                            getgenv().FishmanState.removeConn(charDescConn)
                        else
                            pcall(function() charDescConn:Disconnect() end)
                        end
                        charDescConn = nil
                    end
                    charDescConn = char.DescendantAdded:Connect(onNewSound)
                    getgenv().FishmanState.addConn(charDescConn)
                end))
                if charRoot then
                    for _, child in ipairs(charRoot:GetChildren()) do onNewSound(child) end
                end
            end
            
            while getgenv().FishmanState._running and hook.Parent do
                getgenv().FishmanLastCycleTime = os.clock()
                if not (getgenv().FishmanState.Model.State.isFishing or getgenv().FishmanState.Model.State.isDeepSeaCatcher) then
                    closeFishingSession(actionRemote, hook, sessionKey, actionKey, false)
                    return true
                end
                local beastSounds = {}
                for i = #getgenv().DSC_SoundCache, 1, -1 do
                    local s = getgenv().DSC_SoundCache[i]
                    if s.Parent then table.insert(beastSounds, s) else table.remove(getgenv().DSC_SoundCache, i) end
                end
                if charRoot then
                    for _, child in ipairs(charRoot:GetChildren()) do
                        if child:IsA("Sound") and child.Playing then
                            if not initialSoundTime and (child.Name == "Small" or child.Name == "Medium" or child.Name == "Large" or child.Name == "Giant") then
                                print("🐟 Initial sound detected:", child.Name, "- Waiting 0.3s for possible Beast sound...")
                                initialSoundTime = bWaited
                            end
                        end
                    end
                end
                for _, s in ipairs(beastSounds) do
                    if s.Playing and s.TimePosition < 3.0 then
                        print("🔥 BEAST SOUND DETECTED! Name:", s.Name)
                        beastDetected = true
                        break
                    end
                end
                
                if beastDetected then break end
                if initialSoundTime and (bWaited - initialSoundTime >= 0.3) then break end
                if bWaited >= 5.0 then break end
                
                task.wait(0.1)
                bWaited += 0.1
            end
            
            if not beastDetected then
                print("❌ No Megalodon detected. Cancelling normal fish.")
                isBeast = false
            else
                print("🔥 REELING IN THE BEAST! 🔥")
            end
        else
            local diffMult = hook:GetAttribute("MoveMultiplier")
            if diffMult == nil then
                task.wait(0.05)
                diffMult = hook:GetAttribute("MoveMultiplier") or 1.0
            end
            print("🐟 Fish caught! MoveMultiplier:", diffMult)
            
            if getgenv().FishmanState.Model.State.strictReel then
                if diffMult <= 1.0 then
                    print("⏩ Skipping fish: Multiplier (" .. tostring(diffMult) .. ") <= 1.0 (Strict Reel active)")
                    isBeast = false
                else
                    print("🔥 Reeling rare/legendary fish! Multiplier:", diffMult)
                end
            end
        end
        
        if isBeast then
            local reelStart = os.clock()
            while (os.clock() - reelStart) < 5.5 do
                getgenv().FishmanLastCycleTime = os.clock()
                if not (getgenv().FishmanState.Model.State.isFishing or getgenv().FishmanState.Model.State.isDeepSeaCatcher) then
                    closeFishingSession(actionRemote, hook, sessionKey, actionKey, false)
                    return true
                end
                if not hook.Parent then break end
                task.wait()
            end
            
            -- Invoke Reel immediately (0ms extra wait); retry only if server rejects due to idle/timer drift
            local reelDeadline = os.clock() + 2.5
            local nilRetries = 0
            while true do
                getgenv().FishmanLastCycleTime = os.clock()
                if not (getgenv().FishmanState.Model.State.isFishing or getgenv().FishmanState.Model.State.isDeepSeaCatcher) then
                    closeFishingSession(actionRemote, hook, sessionKey, actionKey, false)
                    return true
                end
                local reelSuccess, reelResponse = invokeFishingAction(actionRemote, {
                    Action = "Reel",
                    SessionKey = sessionKey,
                    ActionKey = actionKey
                })
                if reelSuccess and type(reelResponse) == "table" then
                    if reelResponse.ActionKey then
                        actionKey = reelResponse.ActionKey
                    end
                    if reelResponse.Accepted ~= false then
                        break
                    end
                elseif reelSuccess and reelResponse == nil then
                    nilRetries += 1
                    if nilRetries >= 2 then break end
                end
                if os.clock() >= reelDeadline or not hook.Parent then
                    break
                end
                task.wait(0.1)
            end
            
            -- Pull the unanchored hook to the player BEFORE HookReturning so position
            -- replicates during the HookReturning InvokeServer round-trip (0ms extra wait)
            pullHookToPlayer(hook)

            local retDeadline = os.clock() + 1.5
            local retNilRetries = 0
            while true do
                getgenv().FishmanLastCycleTime = os.clock()
                local retSuccess, retResponse = invokeFishingAction(actionRemote, {
                    Action = "HookReturning",
                    SessionKey = sessionKey,
                    ActionKey = actionKey
                })
                if retSuccess and type(retResponse) == "table" then
                    if retResponse.ActionKey then
                        actionKey = retResponse.ActionKey
                    end
                    if retResponse.Accepted ~= false then
                        break
                    end
                elseif retSuccess and retResponse == nil then
                    retNilRetries += 1
                    if retNilRetries >= 2 then break end
                end
                if os.clock() >= retDeadline or not hook.Parent then
                    break
                end
                pullHookToPlayer(hook)
                task.wait(0.1)
            end
        else
            local reelOk, reelResp = invokeFishingAction(actionRemote, {
                Action = "Reel",
                SessionKey = sessionKey,
                ActionKey = actionKey
            })
            if reelOk and type(reelResp) == "table" and reelResp.ActionKey then
                actionKey = reelResp.ActionKey
            end
            closeFishingSession(actionRemote, hook, sessionKey, actionKey, false)
            return true
        end
    end
    
    closeFishingSession(actionRemote, hook, sessionKey, actionKey, false)
    return true
end

-- === MAIN LOOP & WATCHDOG SUPERVISOR ===
getgenv().FishmanLastCycleTime = os.clock()
local isRecovering = false
local recoverStartTime = nil

getgenv().FishmanState.Model.AbortActiveFishingCycle = function()
    if activeCycleThread and coroutine.status(activeCycleThread) ~= "dead" then
        pcall(task.cancel, activeCycleThread)
    end
    activeCycleThread = nil
    activeCycleStart = nil
    local staleSessionKey = getgenv().FishmanState._activeSessionKey
    local staleActionKey = getgenv().FishmanState._activeActionKey
    clearSessionKeys()
    task.spawn(function()
        pcall(function()
            local effectsFolder = workspace:FindFirstChild("Effects")
            local activeHook = effectsFolder and effectsFolder:FindFirstChild(LocalPlayer.Name .. "'s hook")
            if activeHook or staleSessionKey then
                closeFishingSession(getActionRemote(), activeHook, staleSessionKey, staleActionKey, false)
            end
        end)
    end)
end

task.spawn(function()
    print("Auto-Fisher started with Watchdog Supervisor.")
    while getgenv().FishmanSession == mySession and getgenv().FishmanState._running do
        if (getgenv().FishmanState.Model.State.isFishing or getgenv().FishmanState.Model.State.isDeepSeaCatcher)
            and not isRecovering
            and not getgenv().FishmanState._isEmergencyPaused
            and not getgenv().FishmanState.Model.State.isCurrentlyCrafting
            and not getgenv().FishmanState.Model.State.isCraftFlying then
            local cycleDone = false
            local cycleOk, cycleResult = true, true
            activeCycleStart = os.clock()
            getgenv().FishmanLastCycleTime = activeCycleStart

            activeCycleThread = task.spawn(function()
                cycleOk, cycleResult = pcall(DoFishingCycle)
                cycleDone = true
            end)

            while not cycleDone
                and activeCycleThread
                and coroutine.status(activeCycleThread) ~= "dead"
                and getgenv().FishmanSession == mySession
                and getgenv().FishmanState._running do
                task.wait()
            end

            activeCycleThread = nil
            activeCycleStart = nil
            if not cycleOk then
                warn("[Fishman Watchdog] Caught cycle error: " .. tostring(cycleResult) .. " -> Auto-recovering...")
                task.wait(0.5)
            elseif cycleResult == false then
                getgenv().FishmanState.Model.State.isFishing = false
                getgenv().FishmanState.Model.State.isDeepSeaCatcher = false
                local opts = getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Options
                if opts then
                    if opts.T_Fish and opts.T_Fish.Value then opts.T_Fish:SetValue(false, true) end
                    if opts.T_DeepSea and opts.T_DeepSea.Value then opts.T_DeepSea:SetValue(false, true) end
                end
            end
            getgenv().FishmanLastCycleTime = os.clock()
        else
            activeCycleStart = nil
        end
        task.wait() -- Delay between casts
    end
end)

-- Active Watchdog Thread: Guarantees fishing never gets permanently frozen during idle or lag
task.spawn(function()
    while getgenv().FishmanSession == mySession and getgenv().FishmanState._running do
        task.wait(5)
        local now = os.clock()
        if isRecovering and recoverStartTime and (now - recoverStartTime) > 10 then
            isRecovering = false
            recoverStartTime = nil
        end
        local state = getgenv().FishmanState.Model and getgenv().FishmanState.Model.State
        if state and (state.isFishing or state.isDeepSeaCatcher) and not state.isCurrentlyCrafting and not state.isCraftFlying and not isRecovering then
            local progressStalled = (now - (getgenv().FishmanLastCycleTime or now)) > 15
            local cycleTimedOut = activeCycleStart and (now - activeCycleStart) > 50
            if progressStalled or cycleTimedOut then
                warn(string.format("[Fishman Watchdog] ⚠️ Fishing stalled (%s)! Canceling stuck cycle & forcing recovery...", progressStalled and "no progress >15s" or "cycle >50s"))
                
                -- Clear all stuck locks
                state.isCurrentlyCrafting = false
                state.isCraftFlying = false
                state.isBuying = false
                
                -- Cancel frozen cycle thread so the main loop can start a fresh cast
                if activeCycleThread and coroutine.status(activeCycleThread) ~= "dead" then
                    pcall(task.cancel, activeCycleThread)
                end
                activeCycleThread = nil
                activeCycleStart = nil
                getgenv().FishmanLastCycleTime = os.clock()

                -- Clean up stuck hook, close remembered session keys, and reset rod before next cast
                local staleSessionKey = getgenv().FishmanState._activeSessionKey
                local staleActionKey = getgenv().FishmanState._activeActionKey
                clearSessionKeys()
                isRecovering = true
                recoverStartTime = os.clock()
                task.spawn(function()
                    pcall(function()
                        local effectsFolder = workspace:FindFirstChild("Effects")
                        local stuckHook = effectsFolder and effectsFolder:FindFirstChild(LocalPlayer.Name .. "'s hook")
                        closeFishingSession(getActionRemote(), stuckHook, staleSessionKey, staleActionKey, true)
                        local char = LocalPlayer.Character
                        local hum = char and char:FindFirstChildOfClass("Humanoid")
                        if hum then pcall(function() hum:UnequipTools() end) end
                        pcall(EquipRod)
                    end)
                    isRecovering = false
                    recoverStartTime = nil
                    getgenv().FishmanLastCycleTime = os.clock()
                end)
            end
        else
            getgenv().FishmanLastCycleTime = os.clock()
        end
    end
end)
    
    -- ======================================================================
    -- ⏱️ BACKGROUND LOOPS
    -- ======================================================================
    task.spawn(function()
        while getgenv().FishmanSession == mySession and getgenv().FishmanState._running and task.wait(1) do
            if getgenv().FishmanState.isAFKModeActive then
                getgenv().FishmanState.secondsSinceLastInput += 1
                if getgenv().FishmanState.secondsSinceLastInput == 10 then
                    if getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Options then
                        if getgenv().FishmanState.Fluent.Options.T_Buy then getgenv().FishmanState.Fluent.Options.T_Buy:SetValue(true) end
                        if getgenv().FishmanState.Fluent.Options.T_Sell then getgenv().FishmanState.Fluent.Options.T_Sell:SetValue(true) end
                        if getgenv().FishmanState.Fluent.Options.T_Craft then getgenv().FishmanState.Fluent.Options.T_Craft:SetValue(true) end
                        if getgenv().FishmanState.Fluent.Options.T_Travel then getgenv().FishmanState.Fluent.Options.T_Travel:SetValue(true) end
                        
                        -- Anti-Lag
                        if getgenv().FishmanState.Fluent.Options.T_AntiLag then getgenv().FishmanState.Fluent.Options.T_AntiLag:SetValue(true) else RunService:Set3dRenderingEnabled(false) end
                    else
                        getgenv().FishmanState.Model.State.autoBuy = true
                        getgenv().FishmanState.Model.State.autoSell = true
                        getgenv().FishmanState.Model.State.autoCraft = true
                        getgenv().FishmanState.Model.StartTraveling()
                        RunService:Set3dRenderingEnabled(false)
                    end
                    if getgenv().FishmanState.ActivatePotatoGraphics then
                        getgenv().FishmanState.ActivatePotatoGraphics()
                    end
                    getgenv().FishmanState.Model.State.waitingForArrivalToFish = true
                end
            end
        end
    end)

    task.spawn(function()
        while getgenv().FishmanSession == mySession and getgenv().FishmanState._running and task.wait(3) do
            if not getgenv().FishmanState.Model.State.autoCraft or getgenv().FishmanState.Model.State.isCurrentlyCrafting then continue end
            local inventoryData = getgenv().FishmanState.Model.GetInventoryData()
            if not inventoryData then continue end
            
            -- SAFEGUARD: If Legendary Fish Bait is full (300/300), NEVER craft, NEVER go to Sen!
            -- Ensure player stays at the fishing spot and keeps fishing!
            local currentLegBait = getgenv().FishmanState.Model.GetLegendaryBaitCount(inventoryData)
            if currentLegBait >= 300 then
                local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                local fishingSpot = getgenv().FishmanState.Model.State.finalTarget or Vector3.new(104, 9, -56)
                local craftPos = Vector3.new(162, 9, -54)
                if hrp and ((hrp.Position - fishingSpot).Magnitude > 12 or (hrp.Position - craftPos).Magnitude < 50) then
                    print("[AutoCraft Safeguard] Bait full (300/300) and character is away from fishing spot! Repositioning to (104, 9, -56)...")
                    getgenv().FishmanState.Model.EnsureAtFishingSpot()
                end
                local opts = getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Options
                if opts and opts.T_Fish and opts.T_Fish.Value == true then
                    getgenv().FishmanState.Model.State.isFishing = true
                end
                continue
            end
            
            local shouldCraft = false
            for _, legFish in ipairs(LEGENDARY_FISHES) do
                if (tonumber(inventoryData[legFish]) or 0) >= 40 then
                    shouldCraft = true
                    break
                end
            end
            
            if shouldCraft then
                print("[AutoCraft] 40 cap reached on a legendary fish! Auto-crafting all legendary fish...")
                getgenv().FishmanState.Model.ForceCraftAll()
            end
        end
    end)

    task.spawn(function() while getgenv().FishmanSession == mySession and getgenv().FishmanState._running and task.wait(2) do if getgenv().FishmanState.Model.State.autoBuy or getgenv().FishmanState.Model.State.isMegStackLoc or getgenv().FishmanState.Model.State.autoSell then getgenv().FishmanState.Model.CheckInventory() end end end)

    -- Auto-track hoverboard position to memory every 3 seconds to prevent StreamingEnabled drop-off
    task.spawn(function()
        while getgenv().FishmanSession == mySession and getgenv().FishmanState._running and task.wait(3) do
            local hb = getgenv().FishmanState.Model.FindHoverboard and getgenv().FishmanState.Model.FindHoverboard()
            if hb then
                local hbCFrame = hb:IsA("Model") and hb:GetPivot() or hb.CFrame
                getgenv().CachedHoverboardTailPos = (hbCFrame * CFrame.new(0, 3, 4)).Position
            end
        end
    end)

    -- Auto-return background loop
    task.spawn(function()
        while getgenv().FishmanSession == mySession and getgenv().FishmanState._running and task.wait(1) do
            if getgenv().FishmanState.Model.State.autoReturn and not getgenv().FishmanState.Model.State.isCraftFlying and not getgenv().FishmanState.Model.State.isAutoTraveling and not getgenv().FishmanState.Model.State.isRefillingMegBait and not getgenv().FishmanState.Model.State.isManualTraveling and not getgenv().FishmanState.Model.State.isCurrentlyCrafting then
                local character = LocalPlayer.Character
                local hum = character and character:FindFirstChild("Humanoid")
                local hrp = character and character:FindFirstChild("HumanoidRootPart")
                if hum and hum.SeatPart == nil and hrp then
                    local targetVector = nil
                    local hb = getgenv().FishmanState.Model.FindHoverboard and getgenv().FishmanState.Model.FindHoverboard()
                    if hb then
                        local hbCFrame = hb:IsA("Model") and hb:GetPivot() or hb.CFrame
                        targetVector = (hbCFrame * CFrame.new(0, 3, 4)).Position
                    elseif getgenv().FishmanState.Model.LoadHoverboardPos then
                        targetVector = getgenv().FishmanState.Model.LoadHoverboardPos()
                    end
                    
                    if targetVector and (hrp.Position - targetVector).Magnitude > 20 then
                        print("🚀 [Auto Return] Distance > 20 studs! Flying back to the hoverboard now...")
                        -- Trigger return!
                        local success = getgenv().FishmanState.Model.ReturnToShip()
                        
                        if success then 
                            print("✅ [Auto Return] Safely landed on the hoverboard platform!")
                            task.wait(1) 
                        end
                    end
                end
            end
        end
    end)

    getgenv().FishmanState.addConn(RunService.Heartbeat:Connect(function(dt)
        if getgenv().FishmanSession == mySession and getgenv().FishmanState._running and getgenv().FishmanState.Model.State.isAutoTraveling then getgenv().FishmanState.Model.HandleMovement(dt) end
    end))
    
    local descAddedConn = nil

    getgenv().FishmanState.addConn(LocalPlayer.CharacterAdded:Connect(function()
        lastCharacter = nil
        table.clear(noclipCache)
    end))

    getgenv().FishmanState.addConn(RunService.Stepped:Connect(function()
        if not getgenv().FishmanState._running then return end
        if getgenv().FishmanState.Model.State.isAutoTraveling and getgenv().FishmanState.Model.State.travelStage == 1 then 
            local character = LocalPlayer.Character
            if character then
                if character ~= lastCharacter then
                    lastCharacter = character
                    table.clear(noclipCache)
                    if descAddedConn then
                        descAddedConn:Disconnect()
                        local idx = table.find(getgenv().FishmanState._connections, descAddedConn)
                        if idx then table.remove(getgenv().FishmanState._connections, idx) end
                    end
                    for _, part in ipairs(character:GetDescendants()) do
                        if part:IsA("BasePart") then table.insert(noclipCache, part) end
                    end
                    descAddedConn = character.DescendantAdded:Connect(function(part)
                        if part:IsA("BasePart") then table.insert(noclipCache, part) end
                    end)
                    getgenv().FishmanState.addConn(descAddedConn)
                end
                for _, part in ipairs(noclipCache) do if part.CanCollide then part.CanCollide = false end end
            end
        end
    end))
end

getgenv().FishmanState.ShutdownEverything = function()
    getgenv().FishmanState._running = false
    getgenv().FishmanSession = (getgenv().FishmanSession or 0) + 1
    getgenv().FishmanLoaderLastExecuted = nil
    if getgenv().FishmanState.BroadcastFleetSnapshot then
        pcall(getgenv().FishmanState.BroadcastFleetSnapshot, true)
    end
    if getgenv().FishmanState.SaveConfig then
        pcall(getgenv().FishmanState.SaveConfig)
    end
    pcall(function() RunService:Set3dRenderingEnabled(true) end)
    getgenv().FishmanState.disconnectAll()
    if not isLobby then
        if getgenv().FishmanState.Model then
            if getgenv().FishmanState.Model.State then
                getgenv().FishmanState.Model.State.isFishing = false
                getgenv().FishmanState.Model.State.isDeepSeaCatcher = false
                getgenv().FishmanState.Model.State.isAutoTraveling = false
                getgenv().FishmanState.Model.State.isCraftFlying = false
                getgenv().FishmanState.Model.State.isCurrentlyCrafting = false
                if getgenv().FishmanState.Model.State.activeNavigation and getgenv().FishmanState.Model.State.activeNavigation._isNavigating then
                    pcall(function() getgenv().FishmanState.Model.State.activeNavigation:Cancel() end)
                end
            end
            if getgenv().FishmanState.Model.StopMovingToFishingSpot then
                pcall(getgenv().FishmanState.Model.StopMovingToFishingSpot)
            end
            if getgenv().FishmanState.Model.DisableFlight then
                pcall(getgenv().FishmanState.Model.DisableFlight)
            end
        end
        pcall(function()
            if activeCycleThread and coroutine.status(activeCycleThread) ~= "dead" then
                pcall(task.cancel, activeCycleThread)
            end
            activeCycleThread = nil
            activeCycleStart = nil
            local effects = workspace:FindFirstChild("Effects")
            local hookName = LocalPlayer.Name .. "'s hook"
            local activeHook = effects and effects:FindFirstChild(hookName)
            closeFishingSession(getActionRemote(), activeHook, getgenv().FishmanState._activeSessionKey, getgenv().FishmanState._activeActionKey, false)
        end)
    end
    lastCharacter = nil
    table.clear(noclipCache)
    pcall(function()
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr.Character then
                local hl = plr.Character:FindFirstChild("FishmanScriptESP_HL")
                if hl then hl:Destroy() end
                local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
                local tag = hrp and hrp:FindFirstChild("FishmanScriptESP_Tag")
                if tag then tag:Destroy() end
            end
        end
    end)
    if getgenv().DSC_SoundCache then getgenv().DSC_SoundCache = nil end
    if getgenv().StopAutofarm then
        pcall(getgenv().StopAutofarm)
    end
    getgenv().ToggleCyborgAutofarm = nil
    env.FishmanScriptServer = nil
    print("[Fishman] Successfully shut down.")
end
env.Fishman_StopPrevious = getgenv().FishmanState.ShutdownEverything

getgenv().FishmanState.MYTHICAL_FRUITS = {
    "Leopard", "Dragon", "Mochi", "Ope", "Venom", "Buddha", "Soul", "Tori", "Pteranodon"
}
getgenv().FishmanState.LEGENDARY_FRUITS_LIST = {
    "Pika", "Magu", "Gura", "Mera", "Goro", "Yuki", "Hie", "Zushi",
    "Kage", "Suna", "Yami", "Goru", "Ito", "Paw", "Biscuit", "Smoke"
}

getgenv().FishmanState.targetFruits = {}
for _, f in ipairs(getgenv().FishmanState.MYTHICAL_FRUITS) do
    table.insert(getgenv().FishmanState.targetFruits, f)
end
for _, f in ipairs(getgenv().FishmanState.LEGENDARY_FRUITS_LIST) do
    table.insert(getgenv().FishmanState.targetFruits, f)
end

-- Dynamically sync ONLY Mythical & Legendary fruits from ReplicatedStorage.Modules.ToolDesc.Fruits
task.spawn(function()
    pcall(function()
        local modules = ReplicatedStorage:WaitForChild("Modules", 15)
        local toolDesc = modules and modules:WaitForChild("ToolDesc", 15)
        local fruitsFolder = toolDesc and toolDesc:WaitForChild("Fruits", 15)
        if fruitsFolder then
            local mythFolder = fruitsFolder:FindFirstChild("Mythical")
            if mythFolder then
                for _, item in ipairs(mythFolder:GetChildren()) do
                    if not table.find(getgenv().FishmanState.MYTHICAL_FRUITS, item.Name) then
                        table.insert(getgenv().FishmanState.MYTHICAL_FRUITS, item.Name)
                    end
                    if not table.find(getgenv().FishmanState.targetFruits, item.Name) then
                        table.insert(getgenv().FishmanState.targetFruits, item.Name)
                    end
                end
            end
            local legFolder = fruitsFolder:FindFirstChild("Legendary")
            if legFolder then
                for _, item in ipairs(legFolder:GetChildren()) do
                    if not table.find(getgenv().FishmanState.LEGENDARY_FRUITS_LIST, item.Name) then
                        table.insert(getgenv().FishmanState.LEGENDARY_FRUITS_LIST, item.Name)
                    end
                    if not table.find(getgenv().FishmanState.targetFruits, item.Name) then
                        table.insert(getgenv().FishmanState.targetFruits, item.Name)
                    end
                end
            end
        end
    end)
end)

getgenv().FishmanState.trackedItems = {
    "Mythical Fruit Chest",
    "Legendary Fruit Chest",
    "Rare Fruit Chest"
}

local function matchSpecialFruit(tool, fruitList)
    if not tool:IsA("Tool") or type(fruitList) ~= "table" then return nil end
    local toolName = string.lower(tool.Name)
    if string.find(toolName, "blueprint", 1, true) or string.find(toolName, "rod", 1, true) or string.find(toolName, "bag", 1, true) then
        return nil
    end
    for _, fruitName in ipairs(fruitList) do
        if string.find(toolName, string.lower(fruitName), 1, true) then
            if tool:GetAttribute("Category") == "Special" then
                return fruitName
            end
            local attrs = tool:FindFirstChild("Attributes")
            if attrs and attrs:FindFirstChild("Category") and attrs.Category.Value == "Special" then
                return fruitName
            end
            return nil
        end
    end
    return nil
end

local function matchTrackedItem(nameLower, itemList)
    if type(nameLower) ~= "string" or type(itemList) ~= "table" then return nil end
    if string.find(nameLower, "blueprint", 1, true) then return nil end
    for _, itemName in ipairs(itemList) do
        if string.find(nameLower, string.lower(itemName), 1, true) then
            return itemName
        end
    end
    return nil
end

local function pauseForFruitAction(humanoid)
    local tempSavedState = {}
    if getgenv().FishmanState.Model and getgenv().FishmanState.Model.State then
        tempSavedState = {
            isFishing = getgenv().FishmanState.Model.State.isFishing,
            autoBuy = getgenv().FishmanState.Model.State.autoBuy,
            autoSell = getgenv().FishmanState.Model.State.autoSell,
            isAutoTraveling = getgenv().FishmanState.Model.State.isAutoTraveling,
            autoCraft = getgenv().FishmanState.Model.State.autoCraft
        }
        
        getgenv().FishmanState.Model.State.isFishing = false
        getgenv().FishmanState.Model.State.autoSell = false
        getgenv().FishmanState.Model.State.isAutoTraveling = false
        getgenv().FishmanState.Model.State.autoCraft = false
        
        if getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Options then
            if getgenv().FishmanState.Fluent.Options.T_Fish then getgenv().FishmanState.Fluent.Options.T_Fish:SetValue(false) end
            if getgenv().FishmanState.Fluent.Options.T_Sell then getgenv().FishmanState.Fluent.Options.T_Sell:SetValue(false) end
            if getgenv().FishmanState.Fluent.Options.T_Travel then getgenv().FishmanState.Fluent.Options.T_Travel:SetValue(false) end
            if getgenv().FishmanState.Fluent.Options.T_Craft then getgenv().FishmanState.Fluent.Options.T_Craft:SetValue(false) end
        end
        
        task.wait(2)
        humanoid:UnequipTools()
        task.wait(0.5)
    end
    return tempSavedState
end

local function resumeAfterFruitAction(tempSavedState)
    if getgenv().FishmanState.Model and getgenv().FishmanState.Model.State then
        getgenv().FishmanState.Model.State.isFishing = tempSavedState.isFishing or false
        getgenv().FishmanState.Model.State.autoBuy = tempSavedState.autoBuy or false
        getgenv().FishmanState.Model.State.autoSell = tempSavedState.autoSell or false
        getgenv().FishmanState.Model.State.isAutoTraveling = tempSavedState.isAutoTraveling or false
        getgenv().FishmanState.Model.State.autoCraft = tempSavedState.autoCraft or false
        
        if getgenv().FishmanState.Fluent and getgenv().FishmanState.Fluent.Options then
            if getgenv().FishmanState.Fluent.Options.T_Fish then getgenv().FishmanState.Fluent.Options.T_Fish:SetValue(getgenv().FishmanState.Model.State.isFishing) end
            if getgenv().FishmanState.Fluent.Options.T_Buy then getgenv().FishmanState.Fluent.Options.T_Buy:SetValue(getgenv().FishmanState.Model.State.autoBuy) end
            if getgenv().FishmanState.Fluent.Options.T_Sell then getgenv().FishmanState.Fluent.Options.T_Sell:SetValue(getgenv().FishmanState.Model.State.autoSell) end
            if getgenv().FishmanState.Fluent.Options.T_Travel then getgenv().FishmanState.Fluent.Options.T_Travel:SetValue(getgenv().FishmanState.Model.State.isAutoTraveling) end
            if getgenv().FishmanState.Fluent.Options.T_Craft then getgenv().FishmanState.Fluent.Options.T_Craft:SetValue(getgenv().FishmanState.Model.State.autoCraft) end
        end

        if getgenv().FishmanState.Model.State.isAutoTraveling and getgenv().FishmanState.Model.StartTraveling then
            getgenv().FishmanState.Model.StartTraveling()
        end
    end
end

local function scanBackpackFruits(fruitList, itemList)
    local inventoryCounts = {}
    local foundAny = false

    local function scanContainer(container)
        if not container then return end
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") then
                if matchSpecialFruit(tool, fruitList) or matchTrackedItem(string.lower(tool.Name), itemList) then
                    inventoryCounts[tool.Name] = (inventoryCounts[tool.Name] or 0) + 1
                    foundAny = true
                end
            end
        end
    end

    scanContainer(LocalPlayer:FindFirstChild("Backpack"))
    scanContainer(LocalPlayer.Character)

    return inventoryCounts, foundAny
end

local NON_FRUIT_KEYWORDS = {
    "blueprint", "rod", "bag", "chest", "outfit", "cape", "scarf",
    "hat", "tophat", "helmet", "armor", "gourd", "claw", "mask", "shades", "wings"
}

local function hasNonFruitKeyword(strLower)
    for _, kw in ipairs(NON_FRUIT_KEYWORDS) do
        if string.find(strLower, kw, 1, true) then
            return true
        end
    end
    return false
end

local function isStoredFruitKey(itemKeyLower, fruitLower)
    if hasNonFruitKeyword(itemKeyLower) then return false end
    if itemKeyLower == fruitLower then return true end
    if itemKeyLower == (fruitLower .. "-" .. fruitLower) then return true end
    if string.find(itemKeyLower, "^" .. fruitLower .. "%-" .. fruitLower .. "%s") then return true end
    if string.find(itemKeyLower, "^" .. fruitLower .. "%s+fruit$") then return true end
    if string.find(itemKeyLower, "model[:%s]+" .. fruitLower .. "$") then return true end
    return false
end

getgenv().FishmanState.getFruitStatus = function(fruitList, invData, itemList)
    fruitList = fruitList or getgenv().FishmanState.targetFruits or {}
    itemList = itemList or getgenv().FishmanState.trackedItems or {}
    local backpackCounts = scanBackpackFruits(fruitList, itemList)
    local stored = {}
    local seenItem = {}

    if not invData and getgenv().FishmanState.Model and getgenv().FishmanState.Model.GetInventoryData then
        invData = getgenv().FishmanState.Model.GetInventoryData()
    end

    if type(invData) == "table" then
        for itemKey, itemVal in pairs(invData) do
            local count = (type(itemVal) == "number" and itemVal) or (itemVal == true and 1) or tonumber(itemVal) or 0
            if count > 0 and type(itemKey) == "string" then
                local keyLower = string.lower(itemKey)
                local matchedName = nil
                for _, fruitName in ipairs(fruitList) do
                    if isStoredFruitKey(keyLower, string.lower(fruitName)) then
                        matchedName = fruitName
                        break
                    end
                end
                if not matchedName then
                    matchedName = matchTrackedItem(keyLower, itemList)
                end
                if matchedName then
                    seenItem[matchedName] = true
                    table.insert(stored, count > 1 and string.format("%dx %s", count, itemKey) or itemKey)
                end
            end
        end
    end

    local pGui = LocalPlayer:FindFirstChild("PlayerGui")
    local invGui = pGui and pGui:FindFirstChild("Inventory")
    local main = invGui and invGui:FindFirstChild("Main")
    local inv = main and main:FindFirstChild("Inventory")
    local list = inv and inv:FindFirstChild("List")
    if list then
        for _, child in ipairs(list:GetChildren()) do
            local childLower = string.lower(child.Name)
            for _, entries in ipairs({ fruitList, itemList }) do
                for _, entryName in ipairs(entries) do
                    if not seenItem[entryName] and string.find(childLower, string.lower(entryName), 1, true) then
                        seenItem[entryName] = true
                        table.insert(stored, entryName)
                    end
                end
            end
        end
    end

    table.sort(stored)

    return {
        backpack = backpackCounts,
        stored = stored
    }
end

getgenv().FishmanState.checkFruits = function(fruitList)
    local character = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not character or not backpack then return end

    local inventoryCounts, foundAny = scanBackpackFruits(fruitList)

    if foundAny then
        local lines = {}
        for name, count in pairs(inventoryCounts) do
            table.insert(lines, count .. "x " .. name)
        end
        local message = table.concat(lines, ", ")
        if getgenv().FishmanState.Fluent then getgenv().FishmanState.Fluent:Notify({ Title = "Fruits Found", Content = message, Duration = 5 }) end
    else
        if getgenv().FishmanState.Fluent then getgenv().FishmanState.Fluent:Notify({ Title = "Fruit Check", Content = "No target fruits found.", Duration = 3 }) end
    end
end

getgenv().FishmanState.isFruitAlreadyStored = function(fruitName)
    local fruitLower = string.lower(tostring(fruitName or ""))
    if fruitLower == "" then return false end

    local invData = getgenv().FishmanState.Model and getgenv().FishmanState.Model.GetInventoryData and getgenv().FishmanState.Model.GetInventoryData()
    if type(invData) == "table" then
        local hasPrestigeBag = (tonumber(invData["Prestige Fruitbag"]) or (invData["Prestige Fruitbag"] == true and 1) or 0) > 0
        local maxAllowed = hasPrestigeBag and 2 or 1
        local storedCount = 0
        for itemKey, itemVal in pairs(invData) do
            if type(itemKey) == "string" and isStoredFruitKey(string.lower(itemKey), fruitLower) then
                local c = (type(itemVal) == "number" and itemVal) or (itemVal == true and 1) or tonumber(itemVal) or 0
                storedCount += c
            end
        end
        return storedCount >= maxAllowed
    end

    local pGui = LocalPlayer:FindFirstChild("PlayerGui")
    local invGui = pGui and pGui:FindFirstChild("Inventory")
    local main = invGui and invGui:FindFirstChild("Main")
    local inv = main and main:FindFirstChild("Inventory")
    local list = inv and inv:FindFirstChild("List")
    if not list then return false end

    for _, child in ipairs(list:GetChildren()) do
        if string.find(string.lower(child.Name), fruitLower, 1, true) then
            return true
        end
    end
    return false
end

local isFruitActionBusy = false
local pendingStoreRescan = false

getgenv().FishmanState.storeFruits = function(fruitList)
    if isFruitActionBusy then
        pendingStoreRescan = true
        return
    end
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChild("Humanoid")
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not character or not humanoid or not backpack then return end
    
    local function hasStorableFruit(bp)
        if not bp then return false end
        for _, tool in ipairs(bp:GetChildren()) do
            if not tool:GetAttribute("StoreFailed") then
                local matchedFruitName = matchSpecialFruit(tool, fruitList)
                if matchedFruitName and not getgenv().FishmanState.isFruitAlreadyStored(matchedFruitName) then
                    return true
                end
            end
        end
        return false
    end

    if not hasStorableFruit(backpack) then return end

    isFruitActionBusy = true
    pendingStoreRescan = false
    local tempSavedState = pauseForFruitAction(humanoid)

    local ok, err = pcall(function()
        repeat
            pendingStoreRescan = false
            character = LocalPlayer.Character
            humanoid = character and character:FindFirstChild("Humanoid")
            backpack = LocalPlayer:FindFirstChild("Backpack")
            if not character or not humanoid or not backpack then break end

            for _, tool in ipairs(backpack:GetChildren()) do
                if getgenv()._cancelStoreFruits or not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused then
                    pendingStoreRescan = false
                    break
                end
                if tool.Parent == backpack and not tool:GetAttribute("StoreFailed") then
                    local matchedFruitName = matchSpecialFruit(tool, fruitList)
                    if matchedFruitName then
                        if getgenv().FishmanState.isFruitAlreadyStored(matchedFruitName) then
                            if getgenv().FishmanState.Fluent then getgenv().FishmanState.Fluent:Notify({ Title = "Already Stored", Content = tool.Name .. " is already in storage! Skipping.", Duration = 3 }) end
                        else
                            humanoid:EquipTool(tool)
                            task.wait(0.2)
                            
                            pcall(function()
                                ReplicatedStorage.Events.FruitStorage:InvokeServer(true)
                            end)
                            task.wait(0.5)
                            
                            if tool.Parent == character or tool.Parent == backpack then
                                humanoid:UnequipTools()
                                tool:SetAttribute("StoreFailed", true)
                                if getgenv().FishmanState.Fluent then getgenv().FishmanState.Fluent:Notify({ Title = "Storage Full", Content = "Couldn't store: " .. tool.Name .. " (kept in inventory)", Duration = 3 }) end
                            else
                                if getgenv().FishmanState.Fluent then getgenv().FishmanState.Fluent:Notify({ Title = "Fruit Stored", Content = "Successfully stored: " .. tool.Name, Duration = 3 }) end
                            end
                            task.wait(0.5)
                        end
                    end
                end
            end
        until not pendingStoreRescan or getgenv()._cancelStoreFruits or not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused or not hasStorableFruit(LocalPlayer:FindFirstChild("Backpack"))
    end)

    isFruitActionBusy = false
    pendingStoreRescan = false
    if not ok then
        warn("[Fishman] Error in storeFruits: " .. tostring(err))
    end
    if getgenv().FishmanState._running and not getgenv().FishmanState._isEmergencyPaused then
        resumeAfterFruitAction(tempSavedState)
    end
end

getgenv().FishmanState.dropFruits = function(fruitList)
    if isFruitActionBusy then return end
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChild("Humanoid")
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not character or not humanoid or not backpack then return end
    
    local hasFruits = false
    for _, tool in ipairs(backpack:GetChildren()) do
        if matchSpecialFruit(tool, fruitList) then
            hasFruits = true
            break
        end
    end
    
    if not hasFruits then return end

    isFruitActionBusy = true
    local tempSavedState = pauseForFruitAction(humanoid)
    
    local ok, err = pcall(function()
        for _, tool in ipairs(backpack:GetChildren()) do
            if getgenv()._cancelDropFruits or not getgenv().FishmanState._running or getgenv().FishmanState._isEmergencyPaused then break end
            if tool.Parent == backpack and matchSpecialFruit(tool, fruitList) then
                humanoid:EquipTool(tool)
                task.wait(0.2)
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Backspace, false, game)
                task.wait(0.1)
                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Backspace, false, game)
                if getgenv().FishmanState.Fluent then getgenv().FishmanState.Fluent:Notify({ Title = "Dropping Fruit", Content = "Dropped: " .. tool.Name, Duration = 3 }) end
                task.wait(0.5)
            end
        end
    end)

    isFruitActionBusy = false
    if not ok then
        warn("[Fishman] Error in dropFruits: " .. tostring(err))
    end
    if getgenv().FishmanState._running and not getgenv().FishmanState._isEmergencyPaused then
        resumeAfterFruitAction(tempSavedState)
    end
end

-- ======================================================================
-- 📦 FISHMAN FLEET & SCRIPT-PLAYER INVENTORY SOURCING ENGINE
-- ======================================================================
local FLEET_INDEX_FILE = "FishmanFleet_Index.json"
local TAGGED_ACCOUNTS_FILE = "FishmanTaggedAccounts.json"
local lastFleetWriteClock = 0

local PLACE_LABELS = {
    [1730877806] = "Lobby",
    [3978370137] = "First Sea",
    [7465136166] = "Second Sea",
    [7369873099] = "Trade Hub",
    [6811831486] = "Trade Hub"
}

local function readJsonFileSafe(fileName)
    if not (isfile and readfile) then return nil end
    local ok, res = pcall(function()
        if isfile(fileName) then
            return HttpService:JSONDecode(readfile(fileName))
        end
        return nil
    end)
    if ok and type(res) == "table" then
        return res
    end
    return nil
end

local function writeJsonFileSafe(fileName, tbl)
    if not writefile then return false end
    local ok = pcall(function()
        writefile(fileName, HttpService:JSONEncode(tbl))
    end)
    return ok
end

local function getTaggedAccountsMap()
    local list = readJsonFileSafe(TAGGED_ACCOUNTS_FILE)
    local map = {}
    if type(list) == "table" then
        for k, v in pairs(list) do
            if type(k) == "number" and type(v) == "string" and v ~= "" then
                map[string.lower(v)] = v
            elseif type(k) == "string" and v == true then
                map[string.lower(k)] = k
            end
        end
    end
    return map
end

getgenv().FishmanState.TagScriptAccount = function(username)
    local trimmed = type(username) == "string" and username:gsub("^%s*(.-)%s*$", "%1") or ""
    if trimmed == "" then return false end
    local map = getTaggedAccountsMap()
    map[string.lower(trimmed)] = trimmed
    local out = {}
    for _, orig in pairs(map) do table.insert(out, orig) end
    table.sort(out)
    writeJsonFileSafe(TAGGED_ACCOUNTS_FILE, out)
    return true
end

getgenv().FishmanState.UntagScriptAccount = function(username)
    local trimmed = type(username) == "string" and username:gsub("^%s*(.-)%s*$", "%1") or ""
    if trimmed == "" then return false end
    local map = getTaggedAccountsMap()
    map[string.lower(trimmed)] = nil
    local out = {}
    for _, orig in pairs(map) do table.insert(out, orig) end
    table.sort(out)
    writeJsonFileSafe(TAGGED_ACCOUNTS_FILE, out)
    return true
end

local function registerInFleetIndex(username)
    local idxList = readJsonFileSafe(FLEET_INDEX_FILE) or {}
    local found = false
    for _, name in ipairs(idxList) do
        if string.lower(tostring(name)) == string.lower(username) then
            found = true
            break
        end
    end
    if not found then
        table.insert(idxList, username)
        writeJsonFileSafe(FLEET_INDEX_FILE, idxList)
    end
end

local function extractStructuredInventory(rawInv, bpToolsMap)
    rawInv = type(rawInv) == "table" and rawInv or {}
    bpToolsMap = type(bpToolsMap) == "table" and bpToolsMap or {}

    local fruitList = getgenv().FishmanState.targetFruits or {}
    local itemList = getgenv().FishmanState.trackedItems or {}
    local legFishList = getgenv().FishmanState.LEGENDARY_FISHES or {}

    local baits = {
        Common = tonumber(rawInv["Common Fish Bait"]) or 0,
        Rare = tonumber(rawInv["Rare Fish Bait"]) or 0,
        Legendary = tonumber(rawInv["Legendary Fish Bait"] or rawInv["Legendary Bait"]) or 0
    }
    if baits.Legendary == 0 then
        for k, v in pairs(rawInv) do
            if type(k) == "string" and string.find(k:lower(), "legendary", 1, true) and string.find(k:lower(), "bait", 1, true) then
                baits.Legendary = tonumber(v) or 0
                break
            end
        end
    end

    local legendaryFish = {}
    local totalLegendaryFish = 0
    for _, lf in ipairs(legFishList) do
        local c = tonumber(rawInv[lf]) or 0
        if c > 0 then
            legendaryFish[lf] = c
            totalLegendaryFish += c
        end
    end

    local storedFruits = {}
    local trackedFound = {}
    local cleanInv = {}

    for itemKey, itemVal in pairs(rawInv) do
        local count = (type(itemVal) == "number" and itemVal) or (itemVal == true and 1) or tonumber(itemVal) or 0
        if count > 0 and type(itemKey) == "string" then
            local keyLower = string.lower(itemKey)
            if not string.find(keyLower, "blueprint", 1, true) then
                cleanInv[itemKey] = count

                local matchedFruit = false
                for _, fName in ipairs(fruitList) do
                    if isStoredFruitKey(keyLower, string.lower(fName)) then
                        storedFruits[itemKey] = count
                        matchedFruit = true
                        break
                    end
                end

                if not matchedFruit then
                    for _, tName in ipairs(itemList) do
                        if string.find(keyLower, string.lower(tName), 1, true) then
                            trackedFound[itemKey] = count
                            break
                        end
                    end
                end
            end
        end
    end

    return {
        baits = baits,
        legendaryFish = legendaryFish,
        totalLegendaryFish = totalLegendaryFish,
        storedFruits = storedFruits,
        backpackFruits = bpToolsMap,
        trackedItems = trackedFound,
        hasPrestigeBag = (cleanInv["Prestige Fruitbag"] or 0) > 0,
        inventory = cleanInv
    }
end

local function scanPlayerTools(plr)
    local counts = {}
    if not plr then return counts end
    local fruitList = getgenv().FishmanState.targetFruits or {}
    local itemList = getgenv().FishmanState.trackedItems or {}

    local function checkContainer(container)
        if not container then return end
        for _, child in ipairs(container:GetChildren()) do
            if child:IsA("Tool") then
                if matchSpecialFruit(child, fruitList) or matchTrackedItem(string.lower(child.Name), itemList) then
                    counts[child.Name] = (counts[child.Name] or 0) + 1
                end
            end
        end
    end

    checkContainer(plr:FindFirstChild("Backpack"))
    checkContainer(plr.Character)
    return counts
end

local function inspectLiveServerPlayer(plr)
    if not plr then return nil end
    local rawInv = nil
    local peli = 0
    local fishesCaught = 0
    local equippedTitle = ""

    local pStats = ReplicatedStorage:FindFirstChild("Stats" .. plr.Name)
    if pStats then
        local st = pStats:FindFirstChild("Stats")
        if st then
            local peliVal = st:FindFirstChild("Peli")
            local fishVal = st:FindFirstChild("FishesCaught")
            peli = (peliVal and tonumber(peliVal.Value)) or 0
            fishesCaught = (fishVal and tonumber(fishVal.Value)) or 0
        end
        local titlesFolder = pStats:FindFirstChild("Titles")
        local eqTitle = titlesFolder and titlesFolder:FindFirstChild("EquipedTitle")
        if eqTitle and type(eqTitle.Value) == "string" then
            equippedTitle = eqTitle.Value
        end
        local invFolder = pStats:FindFirstChild("Inventory")
        local invVal = invFolder and invFolder:FindFirstChild("Inventory")
        if invVal and type(invVal.Value) == "string" and invVal.Value ~= "" then
            local ok, decoded = pcall(HttpService.JSONDecode, HttpService, invVal.Value)
            if ok and type(decoded) == "table" then
                rawInv = decoded
            end
        end
    end

    -- Also merge any items publicly listed on their Trading Sign attribute if rawInv wasn't replicated
    local signRaw = plr:GetAttribute("TradingSignItems")
    if type(signRaw) == "string" and signRaw ~= "" then
        local ok, signData = pcall(HttpService.JSONDecode, HttpService, signRaw)
        if ok and type(signData) == "table" and type(signData.Offering) == "table" then
            rawInv = rawInv or {}
            for k, v in pairs(signData.Offering) do
                local num = tonumber(v) or 0
                if num > 0 and (rawInv[k] == nil or rawInv[k] < num) then
                    rawInv[k] = num
                end
            end
        end
    end

    local bpTools = scanPlayerTools(plr)
    return {
        hasStatsFolder = (pStats ~= nil),
        hasReplicatedInv = (rawInv ~= nil),
        rawInv = rawInv,
        peli = peli,
        fishesCaught = fishesCaught,
        equippedTitle = equippedTitle,
        bpTools = bpTools
    }
end

getgenv().FishmanState.BroadcastFleetSnapshot = function(forceNow)
    if not writefile then return end
    local nowClock = os.clock()
    if not forceNow and (nowClock - lastFleetWriteClock) < 2.0 then
        return
    end
    lastFleetWriteClock = nowClock

    pcall(function()
        local fileName = "FishmanFleet_" .. LocalPlayer.Name .. ".json"
        local existing = readJsonFileSafe(fileName)

        local live = inspectLiveServerPlayer(LocalPlayer)
        local rawInv = (live and live.rawInv)
            or (getgenv().FishmanState.Model and getgenv().FishmanState.Model.GetInventoryData and getgenv().FishmanState.Model.GetInventoryData())
            or (existing and existing.inventory)
            or {}

        local bpTools = (live and live.bpTools) or scanPlayerTools(LocalPlayer)
        local structured = extractStructuredInventory(rawInv, bpTools)

        local livePS = (getgenv().FishmanState.GetCurrentPSCode and getgenv().FishmanState.GetCurrentPSCode()) or ""
        local psCode = (livePS ~= "" and livePS) or GlobalMem.FishmanPSCode or ""

        local record = {
            username = LocalPlayer.Name,
            displayName = LocalPlayer.DisplayName or LocalPlayer.Name,
            userId = LocalPlayer.UserId,
            isScriptUser = true,
            placeId = game.PlaceId,
            seaName = PLACE_LABELS[game.PlaceId] or ("Place " .. tostring(game.PlaceId)),
            jobId = game.JobId,
            psCode = psCode,
            destination = GlobalMem.FishmanDestination or "",
            timestamp = os.time(),
            peli = (live and live.peli and live.peli > 0 and live.peli) or (existing and existing.peli) or 0,
            fishesCaught = (live and live.fishesCaught and live.fishesCaught > 0 and live.fishesCaught) or (existing and existing.fishesCaught) or 0,
            equippedTitle = (live and live.equippedTitle ~= "" and live.equippedTitle) or (existing and existing.equippedTitle) or "",
            hasPrestigeBag = structured.hasPrestigeBag,
            baits = structured.baits,
            legendaryFish = structured.legendaryFish,
            totalLegendaryFish = structured.totalLegendaryFish,
            storedFruits = structured.storedFruits,
            backpackFruits = structured.backpackFruits,
            trackedItems = structured.trackedItems,
            inventory = structured.inventory
        }

        registerInFleetIndex(LocalPlayer.Name)
        writeJsonFileSafe(fileName, record)
    end)
end

getgenv().FishmanState.IsKnownScriptPlayer = function(playerName)
    if type(playerName) ~= "string" or playerName == "" then return false end
    if playerName == LocalPlayer.Name then return true end
    if getgenv().FishmanState.AccountConfigs and getgenv().FishmanState.AccountConfigs[playerName] then
        return true
    end
    local tagged = getTaggedAccountsMap()
    if tagged[string.lower(playerName)] then
        return true
    end
    if isfile and pcall(function() return isfile("FishmanFleet_" .. playerName .. ".json") end) then
        local ok, exists = pcall(isfile, "FishmanFleet_" .. playerName .. ".json")
        if ok and exists then return true end
    end
    return false
end

getgenv().FishmanState.GetSourcingAccounts = function(includeAllServerPlayers)
    local byLowerName = {}
    local now = os.time()

    -- 1. Discover all Fleet JSON files (via Index + listfiles + AccountConfigs + Tagged)
    local candidateNames = { LocalPlayer.Name }
    local seenCand = { [string.lower(LocalPlayer.Name)] = true }

    local function addCandidate(name)
        if type(name) == "string" and name ~= "" then
            local low = string.lower(name)
            if not seenCand[low] then
                seenCand[low] = true
                table.insert(candidateNames, name)
            end
        end
    end

    local idxList = readJsonFileSafe(FLEET_INDEX_FILE)
    if type(idxList) == "table" then
        for _, n in ipairs(idxList) do addCandidate(n) end
    end
    if getgenv().FishmanState.AccountConfigs then
        for accName, _ in pairs(getgenv().FishmanState.AccountConfigs) do
            addCandidate(accName)
        end
    end
    for _, taggedName in pairs(getTaggedAccountsMap()) do
        addCandidate(taggedName)
    end
    if listfiles then
        pcall(function()
            for _, path in ipairs(listfiles("")) do
                local matched = tostring(path):match("FishmanFleet_([^/\\]+)%.json$")
                if matched and matched ~= "Index" then
                    addCandidate(matched)
                end
            end
        end)
    end

    for _, name in ipairs(candidateNames) do
        local saved = readJsonFileSafe("FishmanFleet_" .. name .. ".json")
        if type(saved) == "table" and saved.username then
            local age = math.max(0, now - (tonumber(saved.timestamp) or 0))
            saved.isScriptUser = true
            saved.inCurrentServer = false
            saved.isOnline = (age <= 25)
            saved.ageSeconds = age
            byLowerName[string.lower(saved.username)] = saved
        end
    end

    -- 2. Overlay live players currently in this server
    local taggedMap = getTaggedAccountsMap()
    for _, plr in ipairs(Players:GetPlayers()) do
        local low = string.lower(plr.Name)
        local fleetEntry = byLowerName[low]
        local isConfigured = (getgenv().FishmanState.AccountConfigs and getgenv().FishmanState.AccountConfigs[plr.Name] ~= nil) or false
        local isTagged = (taggedMap[low] ~= nil)
        local isScript = (plr == LocalPlayer) or (fleetEntry ~= nil) or isConfigured or isTagged

        if isScript or includeAllServerPlayers then
            local live = inspectLiveServerPlayer(plr)
            local mergedRawInv = (live and live.rawInv) or (fleetEntry and fleetEntry.inventory) or {}
            local mergedBp = {}
            if fleetEntry and type(fleetEntry.backpackFruits) == "table" and plr ~= LocalPlayer and (not live or next(live.bpTools) == nil) then
                mergedBp = fleetEntry.backpackFruits
            elseif live then
                mergedBp = live.bpTools
            end

            local structured = extractStructuredInventory(mergedRawInv, mergedBp)
            local livePS = (getgenv().FishmanState.GetCurrentPSCode and getgenv().FishmanState.GetCurrentPSCode()) or ""

            byLowerName[low] = {
                username = plr.Name,
                displayName = plr.DisplayName or plr.Name,
                userId = plr.UserId,
                isScriptUser = isScript,
                isSelf = (plr == LocalPlayer),
                inCurrentServer = true,
                isOnline = true,
                ageSeconds = 0,
                placeId = game.PlaceId,
                seaName = PLACE_LABELS[game.PlaceId] or ("Place " .. tostring(game.PlaceId)),
                jobId = game.JobId,
                psCode = (livePS ~= "" and livePS) or (fleetEntry and fleetEntry.psCode) or GlobalMem.FishmanPSCode or "",
                timestamp = now,
                peli = (live and live.peli > 0 and live.peli) or (fleetEntry and fleetEntry.peli) or 0,
                fishesCaught = (live and live.fishesCaught > 0 and live.fishesCaught) or (fleetEntry and fleetEntry.fishesCaught) or 0,
                equippedTitle = (live and live.equippedTitle ~= "" and live.equippedTitle) or (fleetEntry and fleetEntry.equippedTitle) or "",
                hasPrestigeBag = structured.hasPrestigeBag,
                hasLiveReplicatedInv = (live and live.hasReplicatedInv) or (fleetEntry ~= nil),
                baits = structured.baits,
                legendaryFish = structured.legendaryFish,
                totalLegendaryFish = structured.totalLegendaryFish,
                storedFruits = structured.storedFruits,
                backpackFruits = structured.backpackFruits,
                trackedItems = structured.trackedItems,
                inventory = structured.inventory
            }
        end
    end

    local results = {}
    for _, rec in pairs(byLowerName) do
        table.insert(results, rec)
    end

    table.sort(results, function(a, b)
        local function rank(r)
            if r.inCurrentServer and r.isScriptUser and not r.isSelf then return 1 end
            if r.isSelf then return 2 end
            if r.isOnline and r.isScriptUser then return 3 end
            if r.inCurrentServer then return 4 end
            return 5
        end
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        return string.lower(a.username) < string.lower(b.username)
    end)

    return results
end

-- Initial & periodic Fleet heartbeat sync
task.spawn(function()
    task.wait(1)
    if getgenv().FishmanState.BroadcastFleetSnapshot then
        getgenv().FishmanState.BroadcastFleetSnapshot(true)
    end
    while getgenv().FishmanSession == mySession and getgenv().FishmanState._running do
        task.wait(5)
        if getgenv().FishmanState.BroadcastFleetSnapshot then
            getgenv().FishmanState.BroadcastFleetSnapshot(true)
        end
    end
end)


