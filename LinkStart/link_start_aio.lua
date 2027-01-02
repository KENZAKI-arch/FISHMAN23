-- Link Start [RELEASE!] All-in-One Hub V3.7 (Combat Predictor + Progression + Minimap + Staff Watch)
-- Hot-reload safe: tears down previous AIO and standalone Link Start scripts cleanly.

local MY_AIO_GEN = (tonumber(getgenv().__LINK_START_AIO_GEN) or 0) + 1
getgenv().__LINK_START_AIO_GEN = MY_AIO_GEN

for _, key in ipairs({
	"__LINK_START_AIO_CLEANUP",
	"__LINK_START_PREDICTOR_CLEANUP",
	"__LINK_START_PROG_CLEANUP",
	"__LINK_START_MINIMAP_CLEANUP",
	"__LINK_START_STAFF_CLEANUP",
	"__LINK_START_HUB_CLEANUP",
	"__LINK_START_DEFENSE_CLEANUP",
	"__LINK_START_CLEANUP",
}) do
	if getgenv()[key] then
		pcall(getgenv()[key])
		getgenv()[key] = nil
	end
end
if cleardrawcache then
	pcall(cleardrawcache)
end
local __hui = (typeof(gethui) == "function" and select(2, pcall(gethui))) or nil
for _, parent in ipairs({ __hui, game:GetService("CoreGui") }) do
	if typeof(parent) == "Instance" then
		for _, c in ipairs(parent:GetChildren()) do
			local isOld = c.Name:find("LinkStart") or (c:GetAttribute("__LinkStartAIO") == true)
			if not isOld and c:IsA("ScreenGui") then
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("TextLabel") and typeof(d.Text) == "string" and d.Text:sub(1, 14) == "Link Start AIO" then
						isOld = true
						break
					end
				end
			end
			if isOld then
				pcall(function() c:Destroy() end)
			end
		end
	end
end

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Workspace = game:GetService("Workspace")

local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local CombatEvent = Remotes:WaitForChild("CombatEvent")
local CombatRequest = Remotes:WaitForChild("CombatRequest")
local LifeSkillRequest = Remotes:WaitForChild("LifeSkillRequest")
local LifeSkillEvent = Remotes:WaitForChild("LifeSkillEvent")
local RangedEvent = Remotes:FindFirstChild("RangedEvent")
local DailyRequest = Remotes:FindFirstChild("DailyRequest")
local DevHideEvent = Remotes:FindFirstChild("DevHideEvent")

local Shared = ReplicatedStorage:FindFirstChild("Shared")
local CombatConfig, SkillData, LifeSkillData, Admins, WorldMaps, MobData, MoveSpeed = nil, nil, nil, nil, nil, nil, nil
if Shared then
	local function safeReq(name)
		local inst = Shared:FindFirstChild(name)
		if inst then
			local ok, mod = pcall(require, inst)
			if ok then
				return mod
			end
		end
		return nil
	end
	CombatConfig = safeReq("CombatConfig")
	SkillData = safeReq("SkillData")
	LifeSkillData = safeReq("LifeSkillData")
	Admins = safeReq("Admins")
	WorldMaps = safeReq("WorldMaps")
	MobData = safeReq("MobData")
	MoveSpeed = safeReq("MoveSpeed")
end

local MobState, HotbarState, DodgeFX, AreaState, CombatHUD = nil, nil, nil, nil, nil
do
	local function loadClientModules()
		local ps = LocalPlayer:FindFirstChild("PlayerScripts")
		local rps = ps and ps:FindFirstChild("RuntimePlayerScripts") or ps
		local function safeReqChild(parent, name)
			local inst = parent and parent:FindFirstChild(name)
			if inst then
				local ok, mod = pcall(require, inst)
				if ok then
					return mod
				end
			end
			return nil
		end
		MobState = safeReqChild(rps, "MobState")
		HotbarState = safeReqChild(rps, "HotbarState")
		AreaState = safeReqChild(rps, "AreaState")
		local cc = rps and rps:FindFirstChild("CombatClient")
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		DodgeFX = safeReqChild(shared, "DodgeFX") or safeReqChild(cc, "DodgeFX") or safeReqChild(rps, "DodgeFX")
		-- CombatHUD yields inside require() if called on the Title Screen before InWorld; load asynchronously
		task.spawn(function()
			while LocalPlayer:GetAttribute("InWorld") ~= true and not (getgenv and getgenv().__LINK_START_AIO_GEN ~= MY_AIO_GEN) do
				task.wait(0.5)
			end
			if getgenv and getgenv().__LINK_START_AIO_GEN ~= MY_AIO_GEN then return end
			CombatHUD = safeReqChild(cc, "CombatHUD")
		end)
	end
	-- Never block script startup on Title Screen if any client module yields on WaitForChild
	task.spawn(loadClientModules)
end

local CONFIG = {
	-- Combat
	MaxRange = 220,
	DefaultRange = 11,
	DefaultWidth = 8,
	DefaultHeight = 7,
	BlockWindow = 0.16,
	BlockHoldTime = 0.22,
	ParryCooldown = 1.2,
	PerfectDodgeWindow = 0.18,
	DodgeCooldown = 1.8,
	ClashSkillSlot = 2,
	ClashSkillLead = 0.65,
	ClashSkillRange = 12,
	ClashSkillCooldown = 3.1,
	ClashCooldown = 8.2,
	HitboxPad = 3.0,
	ZoneColor = Color3.fromRGB(255, 40, 40),
	HeavyColor = Color3.fromRGB(255, 110, 30),
	SkillColor = Color3.fromRGB(255, 25, 95),
	-- Progression
	OreESPRange = 1000,
	MobESPRange = 250,
	GatherTriggerRange = 16,
	KillAuraRange = 13,
	KillAuraInterval = 0.28,
	FishLandDelay = 0.15,
	-- Minimap
	MapSize = 190,
	ZoomLevels = { 300, 600, 1000, 1600 },
	MaxBlips = 45,
	ESPUpdateInterval = 0.35,
	-- Keybinds
	UIToggleKey = Enum.KeyCode.RightShift,
	NoclipKey = Enum.KeyCode.F5,
	ZonesKey = Enum.KeyCode.F6,
	AutoBlockKey = Enum.KeyCode.F7,
	AutoClashKey = Enum.KeyCode.F8,
	AutoClashSkillKey = Enum.KeyCode.F9,
	LabyrinthRunKey = Enum.KeyCode.F10,
	MinimapKey = Enum.KeyCode.Home,
	IdlePauseSeconds = 180,
}

-- Auto-detect Azure Cleave slot
do
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local hud = pg and pg:FindFirstChild("HUD")
	local hotbar = hud and hud:FindFirstChild("Hotbar")
	if hotbar then
		for i = 1, 12 do
			local sf = hotbar:FindFirstChild(tostring(i))
			local btn = sf and sf:FindFirstChild("Button")
			local lbl = btn and btn:FindFirstChild("ToolName")
			if lbl and lbl:IsA("TextLabel") and lbl.Text:lower():find("azure") then
				CONFIG.ClashSkillSlot = i
				break
			end
		end
	end
end

local State = {
	-- Combat toggles
	ShowZones = true,
	AutoBlock = true,
	IgnorePlayerParry = false,
	AutoAttack = false,
	AutoSkillParry = false,
	AutoDodgeUnblockable = true,
	AutoDodgeFallback = false,
	AutoClash = true,
	AutoClashSkill = false,
	VulnerableESP = true,
	PostureESP = true,
	NaturalSafeguards = false,
	-- Progression toggles
	OreESP = false,
	AllNodesESP = false,
	MobESP = false,
	MerchantESP = false,
	BagESP = true,
	PlayerESP = false,
	Fullbright = true,
	FullbrightBackup = nil,
	AutoGather = false,
	AutoStartGather = false,
	AutoFish = false,
	AutoSellFish = true,
	AutoBuyColDrops = true,
	FishReelMode = "Auto",
	KillAura = false,
	AntiAFK = true,
	SafeNoclip = true,
	FishPanic = false,
	FishPanicHop = false,
	FishPanicRange = 220,
	FishPanicActive = false,
	FishPanicWantHop = false,
	FishPanicClearSince = 0,
	FishPanicLastHopAt = 0,
	SafeSpeedMult = 1.5,
	OreFilter = "",
	-- Minimap & Staff toggles
	ShowMinimap = true,
	MapZoomIdx = 2,
	MapRotate = false,
	MapLandmarks = true,
	MapPlayers = true,
	MapMobs = false,
	MapOres = false,
	StaffAutoLeave = true,
	AutoHop4H = true,
	FishHopBudgetSec = math.random(2100, 2880), -- 35m..48m randomized per server
	AutoStatus3H = true,
	LastAutoStatusUnix = 0,
	DisableRendering = false,
	UIMinimized = false,
	DiscordBotToken = "", -- FILL: paste Discord Bot Token here or in the Map tab
	DiscordChannelId = "", -- FILL: paste Discord Channel ID here or in the Map tab
	SessionFishCaught = 0,
	IdlePowerSave = false,
	-- Runtime state
	ServerJoinedAt = os.clock(),
	StaffWantHop = false,
	LastStaffHopAt = 0,
	LastTimedHopAt = 0,
	LastUserInputAt = os.clock(),
	LastManualKeyAt = 0,
	HoldingSkillKeys = {},
	OwnSwingStartAt = 0,
	OwnSwingWindup = 0,
	OwnSwingMotionEndAt = 0,
	OwnSwingKind = nil,
	LastSheathed = nil,
	LastSheathedChar = nil,
	UnexpectedUnsheatheUntil = 0,
	LastPhantomLogAt = 0,
	IdleSleeping = false,
	InClash = false,
	ClashArcs = nil,
	BlockingUntil = 0,
	M1Paused = false,
	LastParryAt = 0,
	AutoParryUntil = 0,
	LastM1FeintAt = 0,
	LastDodgeAt = 0,
	LastClashSkillAt = 0,
	LastClashEndAt = 0,
	LastAuraAt = 0,
	LastGatherAt = 0,
	LastOverlayAt = 0,
	ComboIdx = 0,
	SkillSeq = 40000,
	AuraSeq = 9000,
	ServerBlocking = false,
	SimulatingBlock = false,
	HoldingBlockKey = false,
	Active = {},
	Vulnerable = {},
	Nodes = {},
	Landmarks = {}, -- { { name = string, pos = Vector3 }, ... }
	StaffDetected = {},
	PendingTimers = {},
	Connections = {},
	Drawings = {},
	Billboards = {}, -- [instance] = { gui = BillboardGui, lbl = TextLabel }
	PostureHighlights = {}, -- [model] = Highlight
	MerchantHighlights = {}, -- [model] = Highlight
	BagHighlights = {}, -- [model] = Highlight
	RedPlayerHighlights = {}, -- [model] = Highlight
	OreMemory = {}, -- [cellKey] = { x, y, z, id, name, skill, isOre, yields, r, g, b }
	OreMemAnchors = {}, -- [cellKey] = Part
	OreMemDirty = false,
	OreMemSaveAt = 0,
	BagAnchors = {}, -- [Vector3Value] = Attachment
	MobLastPosture = {}, -- [handle] = number
	LastChargeMeta = {}, -- [mob] = { speed, width, reach }
	NoclippedWorldParts = {}, -- [BasePart] = true
	EstPosturePerHit = 16,
	Blips = {},
	LastSettingsSaveAt = 0,
	InWorldSince = 0,
	AutoFishResumeAt = 0,
	FishCastConfirmed = false,
	FishAutoRatio = 0.70,
	FishHookedAt = 0,
	FishLandSentAt = 0,
	FishBreakUntil = 0,
	FishBestRodName = nil,
	FishWaterCache = nil,
	SpawnShieldAttempts = 0,
	AutoFishStatus = nil,
	Destroyed = false,
}

local function randomTag()
	local chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	local out = {}
	for i = 1, 12 do
		local idx = math.random(1, #chars)
		out[i] = chars:sub(idx, idx)
	end
	return table.concat(out)
end

local GuiHost = (typeof(gethui) == "function" and select(2, pcall(gethui))) or nil
if typeof(GuiHost) ~= "Instance" then
	GuiHost = CoreGui
end

local RenderHost = Workspace:FindFirstChild("ClientFX") or Workspace
local PreviewFolder = Instance.new("Folder")
PreviewFolder.Name = randomTag()
pcall(function() PreviewFolder.Parent = RenderHost end)

local function track(conn)
	table.insert(State.Connections, conn)
	return conn
end

-- Persistent settings save/load (per-account so multiple clients never overwrite each other)
local LEGACY_SETTINGS_FILE = "link_start_aio_settings.json"
local SETTINGS_FILE = "link_start_aio_settings_" .. tostring(LocalPlayer.UserId) .. ".json"
local SAVED_STATE_KEYS = {
	"ShowZones", "AutoBlock", "IgnorePlayerParry", "AutoAttack", "AutoSkillParry",
	"AutoDodgeUnblockable", "AutoDodgeFallback", "AutoClash", "AutoClashSkill",
	"VulnerableESP", "PostureESP", "NaturalSafeguards",
	"OreESP", "AllNodesESP", "MobESP", "MerchantESP", "BagESP", "PlayerESP",
	"Fullbright", "AutoGather", "AutoStartGather", "AutoFish", "AutoSellFish", "AutoBuyColDrops", "FishReelMode",
	"KillAura", "AntiAFK", "SafeNoclip", "FishPanic", "FishPanicHop",
	"FishPanicRange", "SafeSpeedMult", "OreFilter",
	"ShowMinimap", "MapZoomIdx", "MapRotate", "MapLandmarks",
	"MapPlayers", "MapMobs", "MapOres", "StaffAutoLeave", "AutoHop4H", "AutoStatus3H", "LastAutoStatusUnix",
	"DisableRendering", "DiscordBotToken", "DiscordChannelId", "IdlePowerSave",
}

local function loadSavedSettings()
	if typeof(isfile) ~= "function" or typeof(readfile) ~= "function" then
		return
	end
	local targetFile = SETTINGS_FILE
	local okEx, exists = pcall(isfile, targetFile)
	if not okEx or not exists then
		local okLeg, legEx = pcall(isfile, LEGACY_SETTINGS_FILE)
		if okLeg and legEx then
			targetFile = LEGACY_SETTINGS_FILE
		else
			return
		end
	end
	local okR, raw = pcall(readfile, targetFile)
	if not okR or typeof(raw) ~= "string" or raw == "" then
		return
	end
	local okD, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if not okD or typeof(data) ~= "table" then
		return
	end
	for _, k in ipairs(SAVED_STATE_KEYS) do
		local v = data[k]
		if v ~= nil and typeof(v) == typeof(State[k]) then
			State[k] = v
		end
	end
	if typeof(data.OreESPRange) == "number" then
		CONFIG.OreESPRange = math.clamp(math.round(data.OreESPRange / 50) * 50, 100, 2500)
	end
	if (State.DiscordBotToken == "" or State.DiscordChannelId == "") and targetFile ~= LEGACY_SETTINGS_FILE then
		local okLegEx, legEx = pcall(isfile, LEGACY_SETTINGS_FILE)
		if okLegEx and legEx then
			local okLR, legRaw = pcall(readfile, LEGACY_SETTINGS_FILE)
			local okLD, legData = false, nil
			if okLR and typeof(legRaw) == "string" and legRaw ~= "" then
				okLD, legData = pcall(function() return HttpService:JSONDecode(legRaw) end)
			end
			if okLD and typeof(legData) == "table" then
				if State.DiscordBotToken == "" and typeof(legData.DiscordBotToken) == "string" and legData.DiscordBotToken ~= "" then
					State.DiscordBotToken = legData.DiscordBotToken
				end
				if State.DiscordChannelId == "" and typeof(legData.DiscordChannelId) == "string" and legData.DiscordChannelId ~= "" then
					State.DiscordChannelId = legData.DiscordChannelId
				end
			end
		end
	end
end

local function saveSettings(force)
	if typeof(writefile) ~= "function" then
		return
	end
	local now = os.clock()
	if not force and (now - (State.LastSettingsSaveAt or 0)) < 0.35 then
		return
	end
	State.LastSettingsSaveAt = now
	local out = { OreESPRange = CONFIG.OreESPRange }
	for _, k in ipairs(SAVED_STATE_KEYS) do
		out[k] = State[k]
	end
	pcall(function()
		writefile(SETTINGS_FILE, HttpService:JSONEncode(out))
	end)
end

local __teleportQueued = false
local function queueSelfOnTeleport()
	-- Skip queue_on_teleport when Potassium autoexec loader is already active (prevents duplicate UI copies)
	if __teleportQueued or (getgenv and getgenv().__LINK_START_AUTOEXEC_ACTIVE) then
		return
	end
	local qot = (typeof(queue_on_teleport) == "function" and queue_on_teleport)
		or (typeof(queueonteleport) == "function" and queueonteleport)
		or (typeof(syn) == "table" and typeof(syn.queue_on_teleport) == "function" and syn.queue_on_teleport)
		or (typeof(fluxus) == "table" and typeof(fluxus.queue_on_teleport) == "function" and fluxus.queue_on_teleport)
	if not qot then
		return
	end
	__teleportQueued = true
	pcall(qot, [[
if not game:IsLoaded() then game.Loaded:Wait() end
task.wait(1.5)
if typeof(isfile) == "function" and isfile("_link_start_aio.lua") and typeof(readfile) == "function" then
	local fn = loadstring(readfile("_link_start_aio.lua"))
	if fn then fn() end
end
]])
end

loadSavedSettings()

track(LocalPlayer.OnTeleport:Connect(function(tpState)
	if tpState == Enum.TeleportState.Started then
		saveSettings(true)
		queueSelfOnTeleport()
	end
end))

local function cancelPending(key)
	local t = State.PendingTimers[key]
	if t then
		State.PendingTimers[key] = nil
		pcall(task.cancel, t)
	end
end

local function getHRP()
	local c = LocalPlayer.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function restoreCap()
	if typeof(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
end

local function resolveModel(target)
	if not target then
		return nil
	end
	if MobState and typeof(MobState.resolve) == "function" then
		local ok, res = pcall(MobState.resolve, target)
		restoreCap()
		if ok and res then
			return res
		end
	end
	return target
end

local function resolveCFrame(target)
	local m = resolveModel(target)
	if typeof(m) == "Instance" then
		if m:IsA("CFrameValue") then
			return m.Value
		elseif m:IsA("Model") then
			local hrp = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
			return hrp and hrp.CFrame or m:GetPivot()
		elseif m:IsA("BasePart") then
			return m.CFrame
		end
	end
	if MobState and typeof(MobState.cframeOf) == "function" then
		local ok, cf = pcall(MobState.cframeOf, target)
		restoreCap()
		if ok and typeof(cf) == "CFrame" then
			return cf
		end
	end
	return nil
end

-- Persistent ore spawn memory (memorizes pre-spawned node coordinates per PlaceId)
local ORE_MEM_FILE = "link_start_ore_mem_" .. tostring(game.PlaceId) .. ".json"
local ORE_STREAM_CHECK_RANGE = 320

local function oreMemKey(pos)
	return string.format("%d,%d,%d", math.floor(pos.X / 4 + 0.5), math.floor(pos.Y / 4 + 0.5), math.floor(pos.Z / 4 + 0.5))
end

local function loadOreMemory()
	if typeof(isfile) ~= "function" or typeof(readfile) ~= "function" then
		return
	end
	local okExists, exists = pcall(isfile, ORE_MEM_FILE)
	if not okExists or not exists then
		return
	end
	local okRead, raw = pcall(readfile, ORE_MEM_FILE)
	if not okRead or typeof(raw) ~= "string" or raw == "" then
		return
	end
	local okDec, tbl = pcall(function() return HttpService:JSONDecode(raw) end)
	if okDec and typeof(tbl) == "table" then
		State.OreMemory = tbl
	end
end

local function saveOreMemory(force)
	if not State.OreMemDirty and not force then
		return
	end
	if typeof(writefile) ~= "function" then
		return
	end
	local now = os.clock()
	if not force and (now - (State.OreMemSaveAt or 0)) < 5 then
		return
	end
	State.OreMemDirty = false
	State.OreMemSaveAt = now
	pcall(function()
		writefile(ORE_MEM_FILE, HttpService:JSONEncode(State.OreMemory))
	end)
end

local function clearOreMemAnchors()
	for k, att in pairs(State.OreMemAnchors) do
		State.OreMemAnchors[k] = nil
		pcall(function() att:Destroy() end)
	end
end

loadOreMemory()

-- GatherNode registry (shared by Progression ESP + Minimap)
local function registerNode(model)
	if not (typeof(model) == "Instance" and model:IsA("Model")) or State.Nodes[model] then
		return
	end
	local nodeId = model:GetAttribute("Node")
	if typeof(nodeId) ~= "string" then
		return
	end
	local info = (LifeSkillData and typeof(LifeSkillData.node) == "function") and LifeSkillData.node(nodeId) or nil
	local skill = info and info.skill or "Mining"
	local yieldParts = {}
	if info and typeof(info.yields) == "table" then
		for _, y in ipairs(info.yields) do
			if typeof(y) == "table" and typeof(y.item) == "string" then
				table.insert(yieldParts, y.item:lower())
			end
		end
	end
	local pos = model:GetPivot().Position
	local col = (info and typeof(info.color) == "Color3") and info.color or Color3.fromRGB(100, 215, 255)
	local nodeRec = {
		model = model,
		id = nodeId,
		name = (info and info.name) or nodeId,
		skill = skill,
		isOre = (skill == "Mining"),
		yields = table.concat(yieldParts, " "),
		pos = pos,
		color = col,
	}
	State.Nodes[model] = nodeRec
	local mkey = oreMemKey(pos)
	if not State.OreMemory[mkey] then
		State.OreMemory[mkey] = {
			x = math.floor(pos.X * 10 + 0.5) / 10,
			y = math.floor(pos.Y * 10 + 0.5) / 10,
			z = math.floor(pos.Z * 10 + 0.5) / 10,
			id = nodeRec.id,
			name = nodeRec.name,
			skill = nodeRec.skill,
			isOre = nodeRec.isOre,
			yields = nodeRec.yields,
			r = math.floor(col.R * 255 + 0.5),
			g = math.floor(col.G * 255 + 0.5),
			b = math.floor(col.B * 255 + 0.5),
		}
		State.OreMemDirty = true
	end
end

for _, v in ipairs(CollectionService:GetTagged("GatherNode")) do
	registerNode(v)
end
track(CollectionService:GetInstanceAddedSignal("GatherNode"):Connect(registerNode))
track(CollectionService:GetInstanceRemovedSignal("GatherNode"):Connect(function(v)
	State.Nodes[v] = nil
end))

-- Scan AreaName landmarks once on load for zero-lag navigation minimap
do
	local seen = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("BasePart") then
			local area = d:GetAttribute("AreaName")
			if typeof(area) == "string" and area ~= "" and not area:match("^Floor %d+$") and not seen[area] then
				seen[area] = true
				table.insert(State.Landmarks, { name = area, pos = d.Position })
			end
		end
	end
end

local function matchesOreFilter(node)
	local q = State.OreFilter
	if not q or q == "" then
		return true
	end
	local nameLow = tostring(node.name or ""):lower()
	local idLow = tostring(node.id or ""):lower()
	local skillLow = tostring(node.skill or ""):lower()
	local yieldsLow = tostring(node.yields or "")
	for term in string.gmatch(q:lower(), "[^,]+") do
		local trimmed = term:match("^%s*(.-)%s*$")
		if trimmed ~= "" and (nameLow:find(trimmed, 1, true) or idLow:find(trimmed, 1, true) or skillLow:find(trimmed, 1, true) or yieldsLow:find(trimmed, 1, true)) then
			return true
		end
	end
	return false
end

-- Combat helpers
local function isTrackingActive()
	return State.ShowZones or State.AutoBlock or State.AutoSkillParry or State.AutoDodgeUnblockable or State.AutoDodgeFallback or State.AutoClashSkill
end

local function isSkillZoneLabel(label)
	if typeof(label) ~= "string" then
		return false
	end
	local up = label:upper()
	return up:find("SKILL") ~= nil
		or up:find("DEATHBLOW") ~= nil
		or up == "LUNGE"
		or up == "CHAIN"
		or up == "HEAVY"
end

local function isDeathblowLabel(label)
	if typeof(label) ~= "string" then
		return false
	end
	local up = label:upper()
	return up == "DEATHBLOW" or up:find("DEATHBLOW") ~= nil
end

local function isUnblockableLabel(label)
	if typeof(label) ~= "string" then
		return false
	end
	local up = label:upper()
	return up == "UNBLOCKABLE"
		or up:find("UNBLOCK") ~= nil
		or up:find("HEAVY") ~= nil
		or up:find("CHARG") ~= nil
		or up:find("AOE") ~= nil
		or up:find("LEAP") ~= nil
		or up:find("SLAM") ~= nil
		or up:find("GRAB") ~= nil
		or up:find("PIN") ~= nil
		or up:find("PERILOUS") ~= nil
end

local function removeVulnerable(key)
	local v = State.Vulnerable[key]
	if not v then
		return
	end
	State.Vulnerable[key] = nil
	if v.text then
		pcall(function() v.text:Remove() end)
	end
	if v.highlight then
		pcall(function() v.highlight:Destroy() end)
	end
end

local function markVulnerable(target, reason, duration)
	if State.Destroyed or not State.VulnerableESP or not target then
		return
	end
	local model = resolveModel(target)
	if not (typeof(model) == "Instance" and model:IsA("Model")) or model == LocalPlayer.Character then
		return
	end
	local now = os.clock()
	local dur = math.max(0.35, duration or 1.2)
	local existing = State.Vulnerable[model]
	if existing then
		existing.reason = reason or existing.reason
		existing.expireAt = math.max(existing.expireAt, now + dur)
		return
	end
	local hl = Instance.new("Highlight")
	hl.Name = "VulnerableHighlight"
	hl.Adornee = model
	hl.FillColor = Color3.fromRGB(45, 255, 110)
	hl.OutlineColor = Color3.fromRGB(130, 255, 170)
	hl.FillTransparency = 0.55
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	pcall(function() hl.Parent = PreviewFolder end)

	local txt = Drawing.new("Text")
	txt.Size = 14
	txt.Center = true
	txt.Outline = true
	txt.Font = 2
	txt.Color = Color3.fromRGB(85, 255, 140)
	txt.Visible = false

	State.Vulnerable[model] = {
		model = model,
		highlight = hl,
		text = txt,
		reason = reason or "OPEN",
		expireAt = now + dur,
	}
end

local function removeZone(key)
	local z = State.Active[key]
	if not z then
		return
	end
	State.Active[key] = nil
	if z.text then
		pcall(function() z.text:Remove() end)
	end
	if z.part then
		pcall(function() z.part:Destroy() end)
	end
	if z.xBar1 then
		pcall(function() z.xBar1:Destroy() end)
	end
	if z.xBar2 then
		pcall(function() z.xBar2:Destroy() end)
	end
end

local function createZone(key, attacker, moveLabel, windupSec, aimDir, range, width, color)
	if not isTrackingActive() or State.Destroyed then
		return
	end
	local cf = resolveCFrame(attacker)
	if not cf then
		return
	end
	local myHRP = getHRP()
	if myHRP and (cf.Position - myHRP.Position).Magnitude > CONFIG.MaxRange then
		return
	end
	removeZone(key)

	local dir = (typeof(aimDir) == "Vector3" and aimDir.Magnitude > 0.05) and aimDir.Unit or cf.LookVector
	local flatDir = Vector3.new(dir.X, 0, dir.Z)
	if flatDir.Magnitude > 0.05 then
		dir = flatDir.Unit
	end

	local r = range or CONFIG.DefaultRange
	local w = width or CONFIG.DefaultWidth
	local h = (CombatConfig and CombatConfig.HitboxHeight) or CONFIG.DefaultHeight
	local c = color or CONFIG.ZoneColor

	local part, box, txt = nil, nil, nil
	if State.ShowZones then
		part = Instance.new("Part")
		part.Name = "AttackZone"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = c
		part.Transparency = 0.30
		part.Size = Vector3.new(w, 0.35, r)
		part.CFrame = CFrame.lookAt(cf.Position, cf.Position + dir) * CFrame.new(0, -2.5, -r / 2)
		part.Parent = PreviewFolder

		box = Instance.new("SelectionBox")
		box.Adornee = part
		box.Color3 = c
		box.SurfaceColor3 = c
		box.SurfaceTransparency = 0.45
		box.Transparency = 0.0
		box.LineThickness = 0.12
		box.Parent = part

		local okTxt, dt = pcall(function()
			local t = Drawing.new("Text")
			t.Size = 15
			t.Center = true
			t.Outline = true
			t.Font = 2
			t.Color = c
			t.Visible = false
			return t
		end)
		txt = okTxt and dt or nil
	end

	local now = os.clock()
	local dur = math.max(0.08, windupSec or 0.45)
	State.Active[key] = {
		attacker = attacker,
		dir = dir,
		range = r,
		width = w,
		height = h,
		label = moveLabel or "ATTACK",
		color = c,
		startAt = now,
		impactAt = now + dur,
		expireAt = now + dur + 0.25,
		part = part,
		box = box,
		text = txt,
	}
end

local function extractHitDims(entry, weaponType, moveOrIdx)
	if typeof(entry) ~= "table" then
		return nil, nil, nil
	end
	local range, width = entry.range, entry.width
	if typeof(entry.hits) == "table" then
		for _, h in ipairs(entry.hits) do
			if typeof(h) == "table" then
				if typeof(h.range) == "number" then
					range = math.max(range or 0, h.range)
				end
				if typeof(h.width) == "number" then
					width = math.max(width or 0, h.width)
				end
			end
		end
	end
	if typeof(entry.step) == "number" and typeof(range) == "number" then
		range = range + entry.step
	end
	if typeof(entry.lunge) == "table" and typeof(entry.lunge.distance) == "number" then
		range = (range or CONFIG.DefaultRange) + entry.lunge.distance
	elseif typeof(entry.lunge) == "number" then
		range = (range or CONFIG.DefaultRange) + entry.lunge
	end
	if typeof(entry.dash) == "table" and typeof(entry.dash.speed) == "number" and typeof(entry.dash.duration) == "number" then
		range = (range or CONFIG.DefaultRange) + (entry.dash.speed * entry.dash.duration)
	end
	if CombatConfig and typeof(CombatConfig.M2Perks) == "table" and typeof(weaponType) == "string" then
		local perk = CombatConfig.M2Perks[weaponType]
		if perk and typeof(perk.lunge) == "table" and typeof(perk.lunge.distance) == "number" and (moveOrIdx == "Heavy" or moveOrIdx == "Charged") then
			range = (range or CONFIG.DefaultRange) + perk.lunge.distance
		end
	end
	if weaponType == "Spear" then
		range = math.max(range or CONFIG.DefaultRange, 14)
	end
	return range, width, entry.windup
end

local function lookupMobDims(attacker)
	local model = resolveModel(attacker)
	local extraRange = 0
	if typeof(model) == "Instance" then
		local wt = model:GetAttribute("WeaponType")
		if wt == "Spear" then
			extraRange = 6
		elseif wt == "Rapier" or wt == "Greatsword" or wt == "Greathammer" then
			extraRange = 4
		end
		local sz = model:GetAttribute("Size")
		if typeof(sz) == "Vector3" then
			return math.max(9.5, sz.Z * 0.5 + 7.5) + extraRange, math.max(7, sz.X + 3)
		end
	end
	return CONFIG.DefaultRange + extraRange, CONFIG.DefaultWidth
end

local function isZoneUnblockable(z)
	if not z or z.forceBlockable == true then
		return false
	end
	return z.unblockable == true or z.color == CONFIG.HeavyColor or isUnblockableLabel(z.label)
end

local function isInThreatZone(cf, myHRP, z, zoneCenterCF)
	if z.isAoE and z.aoePos and z.aoeRadius then
		local d = myHRP.Position - z.aoePos
		if math.abs(d.Y) > 28 then
			return false
		end
		return Vector3.new(d.X, 0, d.Z).Magnitude <= (z.aoeRadius + CONFIG.HitboxPad)
	end
	local yTol = isZoneUnblockable(z) and math.max(z.height * 0.5 + CONFIG.HitboxPad, 30) or math.max(z.height * 0.5 + CONFIG.HitboxPad, 22)
	local rel = zoneCenterCF:PointToObjectSpace(myHRP.Position)
	if math.abs(rel.X) <= (z.width * 0.5 + CONFIG.HitboxPad)
		and math.abs(rel.Z) <= (z.range * 0.5 + CONFIG.HitboxPad)
		and math.abs(rel.Y) <= yTol then
		return true
	end
	local delta = myHRP.Position - cf.Position
	if math.abs(delta.Y) > yTol then
		return false
	end
	local flat = Vector3.new(delta.X, 0, delta.Z)
	local dist = flat.Magnitude
	if dist <= 9.5 then
		return true
	end
	if dist <= (z.range + CONFIG.HitboxPad) and flat.Unit:Dot(z.dir) >= 0.25 then
		return true
	end
	return false
end

local function entryIsUnblockable(entry)
	if typeof(entry) ~= "table" then
		return false
	end
	local dashLeap = typeof(entry.dash) == "table" and (entry.dash.dive == true or (typeof(entry.dash.arc) == "number" and entry.dash.arc > 0))
	return entry.unblockable == true
		or entry.unparryable == true
		or entry.parryable == false
		or entry.blockable == false
		or entry.kind == "aoe"
		or entry.kind == "leap"
		or entry.tell == "unblockable"
		or entry.tell == "deathblow"
		or entry.deathblow ~= nil
		or dashLeap
end

local function lookupMoveDims(attacker, kind, moveOrIdx, weaponType)
	if not CombatConfig then
		return CONFIG.DefaultRange, CONFIG.DefaultWidth, nil, nil, false
	end
	local model = resolveModel(attacker)
	local plr = (typeof(model) == "Instance" and model:IsA("Model")) and Players:GetPlayerFromCharacter(model) or nil
	local weaponId = (plr and plr:GetAttribute("WeaponId")) or ((typeof(model) == "Instance") and model:GetAttribute("WeaponId") or nil)
	local haste = (plr and typeof(CombatConfig.hasteOf) == "function") and (select(2, pcall(CombatConfig.hasteOf, plr)) or 1) or 1
	local shield = (plr and typeof(CombatConfig.shieldOf) == "function") and (select(2, pcall(CombatConfig.shieldOf, plr)) == true) or false
	if kind == "Combo" and typeof(CombatConfig.comboFor) == "function" then
		local ok, combo = pcall(CombatConfig.comboFor, weaponType, weaponId, haste, shield)
		if ok and typeof(combo) == "table" and combo[moveOrIdx] then
			local entry = combo[moveOrIdx]
			local r, w, windup = extractHitDims(entry, weaponType, moveOrIdx)
			local firstHitAt = (typeof(entry.hits) == "table" and typeof(entry.hits[1]) == "table" and typeof(entry.hits[1].at) == "number") and entry.hits[1].at or 0
			local totalWindup = windup and (windup + firstHitAt) or nil
			return r or CONFIG.DefaultRange, w or CONFIG.DefaultWidth, totalWindup, nil, entryIsUnblockable(entry)
		end
	elseif kind == "Move" and typeof(CombatConfig.movesFor) == "function" then
		local ok, moves = pcall(CombatConfig.movesFor, weaponType, weaponId, false, shield)
		if ok and typeof(moves) == "table" and moves[moveOrIdx] then
			local entry = moves[moveOrIdx]
			local r, w, windup = extractHitDims(entry, weaponType, moveOrIdx)
			local firstHitAt = (typeof(entry.hits) == "table" and typeof(entry.hits[1]) == "table" and typeof(entry.hits[1].at) == "number") and entry.hits[1].at or 0
			local totalWindup = windup and (windup + firstHitAt) or nil
			return r or CONFIG.DefaultRange, w or CONFIG.DefaultWidth, totalWindup, nil, entryIsUnblockable(entry)
		end
	elseif kind == "Skill" and SkillData and SkillData[moveOrIdx] then
		local sk = SkillData[moveOrIdx]
		local r, w, windup = extractHitDims(sk, weaponType or sk.weapon, moveOrIdx)
		local firstHitAt = (typeof(sk.hits) == "table" and typeof(sk.hits[1]) == "table" and typeof(sk.hits[1].at) == "number") and sk.hits[1].at or 0
		local lastHitAt = (typeof(sk.hits) == "table" and #sk.hits > 1 and typeof(sk.hits[#sk.hits]) == "table" and typeof(sk.hits[#sk.hits].at) == "number") and sk.hits[#sk.hits].at or firstHitAt
		local holdTime = (lastHitAt > firstHitAt) and math.max(CONFIG.BlockHoldTime, (lastHitAt - firstHitAt) + CONFIG.BlockWindow + 0.22) or nil
		return r or CONFIG.DefaultRange, w or CONFIG.DefaultWidth, (windup or 0.25) + firstHitAt, holdTime, entryIsUnblockable(sk)
	end
	return (weaponType == "Spear") and 15 or CONFIG.DefaultRange, CONFIG.DefaultWidth, nil, nil, false
end

local function getNetPing()
	local ok, p = pcall(function()
		return LocalPlayer:GetNetworkPing()
	end)
	if ok and typeof(p) == "number" and p > 0 then
		return math.clamp(p, 0.01, 0.16)
	end
	return 0.04
end

local function setM1Paused(paused)
	if paused == State.M1Paused then
		return
	end
	State.M1Paused = paused
	if paused then
		pcall(function()
			ContextActionService:BindActionAtPriority("LinkStart_PauseM1", function()
				return Enum.ContextActionResult.Sink
			end, false, 99999, Enum.UserInputType.MouseButton1)
		end)
		if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
			State.SimulatingBlock = true
			pcall(function()
				VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 1)
			end)
			State.SimulatingBlock = false
		end
	else
		pcall(function()
			ContextActionService:UnbindAction("LinkStart_PauseM1")
		end)
	end
end

local ROD_FALLBACK_RANKS = {
	WorldboughRod = 1,
	MoonwakeRod = 2,
	MistwoodRod = 3,
	OxhornRod = 4,
	SteelReelRod = 5,
	OakRod = 6,
	FishingRod = 7,
}
local _rodRanks = nil
local function getRodRank(itemId)
	if typeof(itemId) ~= "string" then
		return nil
	end
	if not _rodRanks then
		_rodRanks = {}
		local rods = typeof(LifeSkillData) == "table" and LifeSkillData.Rods or nil
		if typeof(rods) == "table" and #rods > 0 then
			for idx, entry in ipairs(rods) do
				if typeof(entry) == "table" and typeof(entry.item) == "string" then
					_rodRanks[entry.item] = idx
				end
			end
		end
		for k, v in pairs(ROD_FALLBACK_RANKS) do
			if _rodRanks[k] == nil then
				_rodRanks[k] = v + 20
			end
		end
	end
	local r = _rodRanks[itemId]
	if r then
		return r
	end
	if itemId:lower():find("rod") then
		return 99
	end
	return nil
end

local function getHeldRodInfo()
	local char = LocalPlayer.Character
	local held = char and char:GetAttribute("HeldItem")
	local rank = getRodRank(held)
	if rank then
		return held, rank
	end
	return nil, math.huge
end

local function hasRodHeld()
	local heldId = getHeldRodInfo()
	return heldId ~= nil
end

local _invStateMod = nil
local _lastRodEquipAt = 0
local function ensureInvStateMod()
	if _invStateMod then
		return _invStateMod
	end
	local ps = LocalPlayer:FindFirstChild("PlayerScripts")
	local rps = ps and ps:FindFirstChild("RuntimePlayerScripts") or ps
	local mod = (ps and ps:FindFirstChild("InventoryState")) or (rps and rps:FindFirstChild("InventoryState"))
	if mod and mod:IsA("ModuleScript") then
		local ok, res = pcall(require, mod)
		restoreCap()
		if ok and typeof(res) == "table" then
			_invStateMod = res
		end
	end
	return _invStateMod
end

local function getBestInventoryRod()
	local inv = ensureInvStateMod()
	local items = inv and inv.items
	if typeof(items) ~= "table" then
		return nil, nil, math.huge
	end
	local bestUid, bestId, bestRank = nil, nil, math.huge
	for _, it in ipairs(items) do
		if typeof(it) == "table" and typeof(it.uid) == "string" and typeof(it.id) == "string" then
			local r = getRodRank(it.id)
			if r and r < bestRank then
				bestRank = r
				bestUid = it.uid
				bestId = it.id
				if r == 1 then
					break
				end
			end
		end
	end
	return bestUid, bestId, bestRank
end

local function hasBestRodHeld()
	local heldId, heldRank = getHeldRodInfo()
	local _, bestId, bestRank = getBestInventoryRod()
	State.FishBestRodName = bestId or heldId
	if not heldId then
		return false
	end
	if bestId and bestRank < heldRank then
		return false
	end
	return true
end

State._ensureSwordSheathed = function(force)
	if LocalPlayer:GetAttribute("InWorld") ~= true then
		return false
	end
	local char = LocalPlayer.Character
	if not char then
		return false
	end
	-- Match CombatClient line 314: freshly spawned characters have Sheathed == nil (not false) when WeaponId is set
	local isUnsheathed = (char:GetAttribute("Sheathed") ~= true)
		and (typeof(LocalPlayer:GetAttribute("WeaponId")) == "string" and LocalPlayer:GetAttribute("WeaponId") ~= "")
	if not isUnsheathed then
		return false
	end
	local now = os.clock()
	if not force and (now - (State.LastAutoSheatheAt or 0)) < 1.2 then
		return false
	end
	State.LastAutoSheatheAt = now
	State.LastManualKeyAt = now
	pcall(function()
		CombatRequest:FireServer("Sheathe", true)
	end)
	return true
end

local function tryEquipFishingRod(force)
	State._ensureSwordSheathed(force)
	local heldId, heldRank = getHeldRodInfo()
	local targetUid, bestId, bestRank = getBestInventoryRod()
	State.FishBestRodName = bestId or heldId
	if heldId and (not targetUid or heldRank <= bestRank) then
		return true
	end
	if LocalPlayer:GetAttribute("InWorld") ~= true then
		return false
	end
	local now = os.clock()
	if not force and (now - _lastRodEquipAt) < 1.0 then
		return heldId ~= nil
	end
	if not targetUid then
		return heldId ~= nil
	end
	local invReq = Remotes and Remotes:FindFirstChild("InventoryRequest")
	if not (invReq and invReq:IsA("RemoteEvent")) then
		return heldId ~= nil
	end
	_lastRodEquipAt = now
	pcall(function()
		invReq:FireServer("Hold", targetUid)
	end)
	return true
end

-- Event-driven Water part cache + memoized cast target projection
local _waterPartsList = {}
local _waterPartsIndex = {}
local function addWaterPart(inst)
	if typeof(inst) == "Instance" and inst:IsA("BasePart") and not _waterPartsIndex[inst] then
		_waterPartsList[#_waterPartsList + 1] = inst
		_waterPartsIndex[inst] = #_waterPartsList
		State.FishWaterCache = nil
	end
end
local function removeWaterPart(inst)
	local idx = _waterPartsIndex[inst]
	if idx then
		local lastIdx = #_waterPartsList
		local lastInst = _waterPartsList[lastIdx]
		_waterPartsList[idx] = lastInst
		_waterPartsList[lastIdx] = nil
		_waterPartsIndex[inst] = nil
		if lastInst and lastInst ~= inst then
			_waterPartsIndex[lastInst] = idx
		end
		State.FishWaterCache = nil
	end
end
for _, inst in ipairs(CollectionService:GetTagged("Water")) do
	addWaterPart(inst)
end
track(CollectionService:GetInstanceAddedSignal("Water"):Connect(addWaterPart))
track(CollectionService:GetInstanceRemovedSignal("Water"):Connect(removeWaterPart))

local function findBestWaterTarget(hrpPos, now)
	local cache = State.FishWaterCache
	if cache and (now - cache.at) <= 2.0 and (hrpPos - cache.origin).Magnitude <= 0.45 then
		if cache.part == nil or (typeof(cache.part) == "Instance" and cache.part.Parent) then
			return cache.bestPt, cache.bestDist, cache.nearWater, #_waterPartsList
		end
	end
	local bestPt, bestDist, bestPart = nil, math.huge, nil
	local nearWater = false
	for i = 1, #_waterPartsList do
		local inst = _waterPartsList[i]
		if inst and inst.Parent then
			local wcf, half = inst.CFrame, inst.Size * 0.5
			local isCyl = inst:IsA("Part") and inst.Shape == Enum.PartType.Cylinder
			local loc = wcf:PointToObjectSpace(hrpPos)
			local edgeDist
			if isCyl then
				edgeDist = math.max(0, Vector2.new(loc.Y, loc.Z).Magnitude - half.Y)
			else
				local dx = math.max(0, math.abs(loc.X) - half.X)
				local dz = math.max(0, math.abs(loc.Z) - half.Z)
				edgeDist = math.sqrt(dx * dx + dz * dz)
			end
			if edgeDist <= 34 then
				nearWater = true
				local pt
				if isCyl then
					local r = math.max(0.5, half.Y - 1.0)
					local v2 = Vector2.new(loc.Y, loc.Z)
					if v2.Magnitude > r then
						v2 = v2.Unit * r
					end
					local topSign = wcf.XVector.Y >= 0 and 1 or -1
					pt = wcf:PointToWorldSpace(Vector3.new(topSign * half.X, v2.X, v2.Y))
					local flat = Vector3.new(pt.X - hrpPos.X, 0, pt.Z - hrpPos.Z)
					if flat.Magnitude < 6 then
						local toC = Vector2.new(-v2.X, -v2.Y)
						local d2 = toC.Magnitude > 0.05 and toC.Unit or Vector2.new(1, 0)
						local v2b = v2 + d2 * 10
						if v2b.Magnitude > r then v2b = v2b.Unit * r end
						pt = wcf:PointToWorldSpace(Vector3.new(topSign * half.X, v2b.X, v2b.Y))
					end
				else
					local cx = math.clamp(loc.X, -half.X + 0.5, half.X - 0.5)
					local cz = math.clamp(loc.Z, -half.Z + 0.5, half.Z - 0.5)
					local topSign = wcf.YVector.Y >= 0 and 1 or -1
					pt = wcf:PointToWorldSpace(Vector3.new(cx, topSign * half.Y, cz))
					local flat = Vector3.new(pt.X - hrpPos.X, 0, pt.Z - hrpPos.Z)
					if flat.Magnitude < 6 then
						local d = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(1, 0, 0)
						local loc2 = wcf:PointToObjectSpace(hrpPos + d * 10)
						pt = wcf:PointToWorldSpace(Vector3.new(math.clamp(loc2.X, -half.X + 0.5, half.X - 0.5), topSign * half.Y, math.clamp(loc2.Z, -half.Z + 0.5, half.Z - 0.5)))
					end
				end
				if pt then
					local flatDist = Vector3.new(pt.X - hrpPos.X, 0, pt.Z - hrpPos.Z).Magnitude
					if flatDist >= 5 and flatDist <= 30 and pt.Y <= (hrpPos.Y + 2) and (hrpPos.Y - pt.Y) < 25 and flatDist < bestDist then
						bestDist = flatDist
						bestPt = pt
						bestPart = inst
					end
				end
			end
		end
	end
	State.FishWaterCache = {
		origin = hrpPos,
		at = now,
		bestPt = bestPt,
		bestDist = bestDist,
		nearWater = nearWater,
		part = bestPart,
	}
	return bestPt, bestDist, nearWater, #_waterPartsList
end

local function isFishReelTable(v)
	return typeof(v) == "table"
		and rawget(v, "dartStart") ~= nil
		and rawget(v, "perfect") ~= nil
		and rawget(v, "fight") ~= nil
		and rawget(v, "tension") ~= nil
end

local _triedGcFallback = false
local function resolveFishStateTbl(allowGcFallback)
	if State.FishStateTbl then
		return State.FishStateTbl
	end
	local getUpvals = (typeof(debug) == "table" and typeof(debug.getupvalues) == "function" and debug.getupvalues)
		or (typeof(getupvalues) == "function" and getupvalues)
		or nil
	if typeof(getconnections) == "function" and getUpvals then
		local okConns, conns = pcall(getconnections, LifeSkillEvent.OnClientEvent)
		if okConns and typeof(conns) == "table" then
			for _, conn in ipairs(conns) do
				local fn = typeof(conn) == "table" and conn.Function or (typeof(conn) == "userdata" and conn.Function) or nil
				if typeof(fn) == "function" then
					local okU1, ups1 = pcall(getUpvals, fn)
					if okU1 and typeof(ups1) == "table" then
						for _, u1 in pairs(ups1) do
							if isFishReelTable(u1) then
								State.FishStateTbl = u1
								return u1
							elseif typeof(u1) == "function" then
								local okU2, ups2 = pcall(getUpvals, u1)
								if okU2 and typeof(ups2) == "table" then
									for _, u2 in pairs(ups2) do
										if isFishReelTable(u2) then
											State.FishStateTbl = u2
											return u2
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end
	if allowGcFallback and not _triedGcFallback and typeof(getgc) == "function" then
		_triedGcFallback = true
		local okGc, gcList = pcall(getgc, true)
		if okGc and typeof(gcList) == "table" then
			for _, v in ipairs(gcList) do
				if isFishReelTable(v) then
					State.FishStateTbl = v
					return v
				end
			end
		end
	end
	return State.FishStateTbl
end
task.defer(function()
	if not State.Destroyed then
		resolveFishStateTbl(false)
	end
end)

local function getFishAttackBtn()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local hud = pg and pg:FindFirstChild("HUD")
	local tb = hud and hud:FindFirstChild("TouchButtons")
	return tb and tb:FindFirstChild("AttackButton") or nil
end

local function setReelMouse(down)
	local want = (down == true)
	if State.ReelingMouseDown == want then
		return
	end
	State.ReelingMouseDown = want
	local btn = getFishAttackBtn()
	if btn and typeof(firesignal) == "function" then
		pcall(firesignal, want and btn.MouseButton1Down or btn.MouseButton1Up)
	else
		pcall(function()
			VirtualInputManager:SendKeyEvent(want, Enum.KeyCode.ButtonR2, false, game)
		end)
	end
end

local FISH_SAFE_REEL_RATIO = 0.70

local function computeTargetReelSec(origFight)
	local baseFight = math.max(tonumber(origFight) or 4, 1)
	return baseFight * FISH_SAFE_REEL_RATIO, FISH_SAFE_REEL_RATIO
end

local function tryCastFishNow(now, allowFallbackPress)
	if State.Destroyed or not State.AutoFish or State.FishPanicActive then
		return false
	end
	if LocalPlayer:GetAttribute("InWorld") ~= true then
		return false
	end
	if ((State.AutoFishResumeAt or 0) - now) > 0 then
		return false
	end
	if State.FishPhase ~= "idle" or (State.NoWaterSince or 0) > 0 then
		return false
	end
	local char = LocalPlayer.Character
	if char and char:GetAttribute("SpawnShield") == true and char:GetAttribute("ShieldHidden") ~= true then
		return false
	end
	if not hasBestRodHeld() then
		if not tryEquipFishingRod(false) or not hasRodHeld() then
			return false
		end
	end
	local myHRP = getHRP()
	if not myHRP then
		return false
	end
	local hrpPos = myHRP.Position
	local bestPt, bestDist = findBestWaterTarget(hrpPos, now)
	State.FishPhase = "casting"
	State.FishCastConfirmed = false
	State.LastFishCastAt = now
	if bestPt then
		State.AutoFishStatus = string.format("Casting (%.0fm)...", bestDist)
		local flatVec = Vector3.new(bestPt.X - hrpPos.X, 0, bestPt.Z - hrpPos.Z)
		if flatVec.Magnitude > 0.05 then
			local dir = flatVec.Unit
			local curLook = myHRP.CFrame.LookVector
			local flatLook = Vector3.new(curLook.X, 0, curLook.Z)
			if flatLook.Magnitude < 0.05 or flatLook.Unit:Dot(dir) < 0.985 then
				pcall(function()
					myHRP.CFrame = CFrame.lookAt(hrpPos, Vector3.new(bestPt.X, hrpPos.Y, bestPt.Z))
				end)
			end
		end
		-- Subtle spatial jitter (+-1.6 studs) so casts don't hit the exact same Vector3 every time
		local castPt = bestPt
		local jx = (math.random() * 2 - 1) * 1.6
		local jz = (math.random() * 2 - 1) * 1.6
		local cand = Vector3.new(bestPt.X + jx, bestPt.Y, bestPt.Z + jz)
		local candDist = Vector2.new(cand.X - hrpPos.X, cand.Z - hrpPos.Z).Magnitude
		if candDist >= 5.5 and candDist <= 28.5 then
			castPt = cand
		end
		pcall(function()
			LifeSkillRequest:FireServer("Cast", castPt)
		end)
		State.FishPhase = "wait"
		State.LastFishEventAt = now
		return true
	elseif allowFallbackPress then
		State.AutoFishStatus = "No water in 5-30m (fallback)"
		setReelMouse(true)
		task.delay(0.21, function()
			if not State.Destroyed and State.AutoFish then
				setReelMouse(false)
				if State.FishPhase == "casting" then
					State.FishPhase = "wait"
					State.LastFishEventAt = os.clock()
				end
			end
		end)
		return true
	else
		State.FishPhase = "idle"
		return false
	end
end

local function isPhantomAttacker(attacker)
	local model = resolveModel(attacker)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	if model == LocalPlayer.Character then
		return false
	end
	if Players:GetPlayerFromCharacter(model) ~= nil or typeof(model:GetAttribute("DevHideOwner")) == "number" then
		return false
	end
	local torso = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
	local head = model:FindFirstChild("Head")
	if torso and head and torso:IsA("BasePart") and head:IsA("BasePart") then
		if torso.Transparency >= 0.95 and head.Transparency >= 0.95 then
			return true
		end
	end
	return false
end

local function notePhantomTrap(evName, attacker)
	local now = os.clock()
	if (now - (State.LastPhantomLogAt or 0)) < 1.5 then
		return
	end
	State.LastPhantomLogAt = now
	local name = (typeof(attacker) == "Instance") and attacker.Name or tostring(attacker)
	local cb = getgenv().__LINK_START_BANWATCH_CB
	if cb then
		cb("PHANTOM_TRAP", string.format("Ignored invisible CombatService Phantom swing (%s | %s)", tostring(evName), tostring(name)))
	end
end

local function bindSheatheWatcher(char)
	if not char then
		return
	end
	State.LastSheathedChar = char
	State.LastSheathed = (char:GetAttribute("Sheathed") == true)
	track(char:GetAttributeChangedSignal("Sheathed"):Connect(function()
		if State.Destroyed or LocalPlayer.Character ~= char then
			return
		end
		local nowSheathed = (char:GetAttribute("Sheathed") == true)
		local wasSheathed = State.LastSheathed
		State.LastSheathed = nowSheathed
		if wasSheathed == true and nowSheathed == false then
			if (os.clock() - (State.LastManualKeyAt or 0)) > 1.0 then
				State.UnexpectedUnsheatheUntil = os.clock() + 3.0
				local cb = getgenv().__LINK_START_BANWATCH_CB
				if cb then
					cb("PHANTOM_DRAW", "Suppressed auto-combat for 3.0s after server-forced weapon draw")
				end
			end
		elseif nowSheathed == true then
			State.UnexpectedUnsheatheUntil = 0
		end
	end))
end

if LocalPlayer.Character then
	bindSheatheWatcher(LocalPlayer.Character)
end
track(LocalPlayer.CharacterAdded:Connect(bindSheatheWatcher))

local function canCombatAction(requireUnsheathed)
	if os.clock() < (State.UnexpectedUnsheatheUntil or 0) then
		return false
	end
	if hasRodHeld() then
		return false
	end
	if LocalPlayer:GetAttribute("InWorld") ~= true then
		return false
	end
	if LocalPlayer:GetAttribute("Creating") == true or LocalPlayer:GetAttribute("Forging") == true or LocalPlayer:GetAttribute("Riding") ~= nil or LocalPlayer:GetAttribute("Flying") == true or LocalPlayer:GetAttribute("MemoryArt") ~= nil then
		return false
	end
	local char = LocalPlayer.Character
	if not char then
		return false
	end
	if char:GetAttribute("Ragdolled") == true or char:GetAttribute("CutsceneHold") == true or char:GetAttribute("Flying") == true then
		return false
	end
	local tpUntil = char:GetAttribute("TeleportChargeUntil")
	if typeof(tpUntil) == "number" and Workspace:GetServerTimeNow() < tpUntil then
		return false
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.PlatformStand or hum.Sit then
		return false
	end
	local st = hum:GetState()
	if st == Enum.HumanoidStateType.Dead or st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.Physics or st == Enum.HumanoidStateType.FallingDown then
		return false
	end
	if requireUnsheathed then
		if char:GetAttribute("Sheathed") == true or typeof(LocalPlayer:GetAttribute("WeaponId")) ~= "string" then
			return false
		end
	end
	return true
end

local function isCastingHeavy()
	return UserInputService:IsKeyDown(Enum.KeyCode.R)
		or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		or os.clock() < (State.CastingHeavyUntil or 0)
end

local function isHoldingSkill()
	if not State.HoldingSkillKeys then
		return false
	end
	for keyCode in pairs(State.HoldingSkillKeys) do
		if UserInputService:IsKeyDown(keyCode) then
			return true
		else
			State.HoldingSkillKeys[keyCode] = nil
		end
	end
	return false
end

local function isSlowWeapon()
	local wt = LocalPlayer:GetAttribute("WeaponType")
	return wt == "Greatsword" or wt == "Greathammer"
end

local function lookupOwnSwingTimes(kind, moveOrIdx, weaponType)
	local defaultW = isSlowWeapon() and 0.48 or 0.24
	local defaultM = isSlowWeapon() and 0.30 or 0.22
	if not CombatConfig then
		return defaultW, defaultM
	end
	local weaponId = LocalPlayer:GetAttribute("WeaponId")
	local haste = (typeof(CombatConfig.hasteOf) == "function") and (select(2, pcall(CombatConfig.hasteOf, LocalPlayer)) or 1) or 1
	local shield = (typeof(CombatConfig.shieldOf) == "function") and (select(2, pcall(CombatConfig.shieldOf, LocalPlayer)) == true) or false
	local entry = nil
	if kind == "Combo" and typeof(CombatConfig.comboFor) == "function" then
		local ok, combo = pcall(CombatConfig.comboFor, weaponType, weaponId, haste, shield)
		if ok and typeof(combo) == "table" then
			entry = combo[moveOrIdx]
		end
	elseif kind == "Move" and typeof(CombatConfig.movesFor) == "function" then
		local ok, moves = pcall(CombatConfig.movesFor, weaponType, weaponId, false, shield)
		if ok and typeof(moves) == "table" then
			entry = moves[moveOrIdx]
		end
	elseif kind == "Skill" and SkillData then
		entry = SkillData[moveOrIdx]
	end
	if typeof(entry) == "table" then
		local w = (typeof(entry.windup) == "number" and entry.windup > 0) and entry.windup or defaultW
		local m = (typeof(entry.motion) == "number" and entry.motion > 0) and entry.motion or defaultM
		local pd = (typeof(entry.postDelay) == "number" and entry.postDelay > 0) and entry.postDelay or 0
		local e = (typeof(entry.endlag) == "number" and entry.endlag > 0) and entry.endlag or 0.08
		return w, (m + pd + e)
	end
	return defaultW, defaultM
end

local function cancelActiveAttack(_)
	local now = os.clock()
	if isCastingHeavy() then
		State.CastingHeavyUntil = 0
		State.LastPlayerAttackAt = 0
		CombatRequest:FireServer("Feint")
		CombatRequest:FireServer("Charge", false)
		return
	end
	if isHoldingSkill() or (State.LastPlayerAttackKind == "skill" and (now - (State.LastPlayerAttackAt or 0)) <= 1.2) then
		State.LastPlayerAttackAt = 0
		CombatRequest:FireServer("Feint")
		return
	end
	-- Only M1-feint while still inside valid server windup (avoids 0.20s sword feint recovery & wasted 1s CD)
	if (now - (State.LastM1FeintAt or 0)) < 1.02 then
		return
	end
	local swingStart = State.OwnSwingStartAt or 0
	local windup = State.OwnSwingWindup or (isSlowWeapon() and 0.48 or 0.18)
	local windupEnd = swingStart + windup - getNetPing() - 0.015
	if swingStart <= 0 or now >= windupEnd then
		return
	end
	State.LastM1FeintAt = now
	State.LastPlayerAttackAt = 0
	State.OwnSwingMotionEndAt = 0
	CombatRequest:FireServer("Feint", "m1")
end

local function sendNativeBlock(down)
	State.SimulatingBlock = true
	local ok = pcall(function()
		VirtualInputManager:SendKeyEvent(down, Enum.KeyCode.F, false, game)
	end)
	State.SimulatingBlock = false
	State.HoldingBlockKey = down and ok or false
	return ok
end

local function sendNativeDodge()
	State.SimulatingBlock = true
	local ok = pcall(function()
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Q, false, game)
	end)
	State.SimulatingBlock = false
	if ok then
		task.delay(0.04, function()
			State.SimulatingBlock = true
			pcall(function()
				VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Q, false, game)
			end)
			State.SimulatingBlock = false
		end)
	end
	return ok
end

local function triggerDodge(myHRP, attackerPos, directional, lateralDir)
	if not canCombatAction(false) then
		return false
	end
	local now = os.clock()
	if (now - State.LastDodgeAt) < CONFIG.DodgeCooldown then
		return false
	end
	State.LastDodgeAt = now
	if State.BlockingUntil > 0 or State.ServerBlocking or State.HoldingBlockKey then
		State.BlockingUntil = 0
		if State.HoldingBlockKey then
			sendNativeBlock(false)
		elseif State.ServerBlocking then
			CombatRequest:FireServer("Block", false)
		end
	end
	cancelActiveAttack(myHRP)
	local dir
	if typeof(lateralDir) == "Vector3" and lateralDir.Magnitude > 0.05 then
		local flatLat = Vector3.new(lateralDir.X, 0, lateralDir.Z)
		if flatLat.Magnitude > 0.05 then
			dir = flatLat.Unit
		end
	end
	if not dir then
		local away = attackerPos and (myHRP.Position - attackerPos) or -myHRP.CFrame.LookVector
		local flat = Vector3.new(away.X, 0, away.Z)
		dir = flat.Magnitude > 0.05 and flat.Unit or -myHRP.CFrame.LookVector
	end
	if DodgeFX and typeof(DodgeFX.play) == "function" then
		pcall(DodgeFX.play, LocalPlayer.Character, dir, 0.25)
	end
	CombatRequest:FireServer("Dodge", dir)
	local dirSign = (myHRP.CFrame:VectorToObjectSpace(dir).X > 0) and 1 or -1
	task.delay(0.18, function()
		if not State.Destroyed and canCombatAction(false) then
			pcall(function()
				CombatRequest:FireServer("DodgeCancel", dirSign)
			end)
		end
	end)
	return true
end

local function forceCancelAndBlock(myHRP, now, zLabel, attackerPos, holdTime, noDodge)
	if not canCombatAction(true) then
		return
	end
	if not noDodge and isUnblockableLabel(zLabel) then
		if triggerDodge(myHRP, attackerPos, true) then
			return
		end
	end
	local isDeathblow = isDeathblowLabel(zLabel)
	local onParryCd = (now - State.LastParryAt) < CONFIG.ParryCooldown
	local inAutoParry = now < (State.AutoParryUntil or 0)
	if onParryCd and not inAutoParry and not isDeathblow and State.AutoDodgeFallback then
		if triggerDodge(myHRP, attackerPos, false) then
			return
		end
	end
	local holdDur = holdTime or CONFIG.BlockHoldTime
	if State.NaturalSafeguards then
		holdDur = math.max(0.16, holdDur + (math.random() * 0.11 - 0.03))
	end
	State.BlockingUntil = math.max(State.BlockingUntil, now + holdDur)
	if inAutoParry and (State.ServerBlocking or State.HoldingBlockKey) then
		return
	end
	if not onParryCd then
		State.LastParryAt = now
	end
	if myHRP and typeof(attackerPos) == "Vector3" then
		local toAtk = Vector3.new(attackerPos.X - myHRP.Position.X, 0, attackerPos.Z - myHRP.Position.Z)
		if toAtk.Magnitude > 0.25 then
			local atkUnit = toAtk.Unit
			local look = myHRP.CFrame.LookVector
			local lookFlat = Vector3.new(look.X, 0, look.Z)
			if lookFlat.Magnitude < 0.05 or lookFlat.Unit:Dot(atkUnit) < 0.75 then
				pcall(function()
					myHRP.CFrame = CFrame.lookAt(myHRP.Position, myHRP.Position + atkUnit)
				end)
			end
			local cam = Workspace.CurrentCamera
			if cam then
				local camLook = cam.CFrame.LookVector
				local camFlat = Vector3.new(camLook.X, 0, camLook.Z)
				if camFlat.Magnitude < 0.05 or camFlat.Unit:Dot(atkUnit) < 0.75 then
					pcall(function()
						local camDist = math.clamp((cam.CFrame.Position - myHRP.Position).Magnitude, 6, 32)
						local yOff = math.clamp(cam.CFrame.Position.Y - myHRP.Position.Y, 1.5, 14)
						local focus = myHRP.Position + Vector3.new(0, 1.5, 0)
						local newCamPos = focus - atkUnit * camDist + Vector3.new(0, yOff, 0)
						cam.CFrame = CFrame.lookAt(newCamPos, focus + atkUnit * 8)
					end)
				end
			end
		end
	end
	cancelActiveAttack(myHRP)
	if not State.ServerBlocking then
		CombatRequest:FireServer("Block", true)
	end
end

-- CombatEvent Listener
track(CombatEvent.OnClientEvent:Connect(function(ev, a1, a2, a3, a4, a5, a6)
	local ok, err = pcall(function()
	if State.Destroyed then
		return
	end

	if ev == "ClashStart" and State.AutoClash then
		local char = LocalPlayer.Character
		if not char or (a1 ~= char and a2 ~= char) or a5 == true then
			return
		end
		State.InClash = true
		State.ClashArcs = nil
		if typeof(a6) == "table" and typeof(a6.arcs) == "table" and #a6.arcs > 0 then
			local isInit = (a1 == char)
			local startTime = (typeof(a6.start) == "number") and a6.start or Workspace:GetServerTimeNow()
			local fromIdx = (isInit and typeof(a6.from) == "number") and a6.from or 1
			local queue = {}
			for idx, arc in ipairs(a6.arcs) do
				if idx >= fromIdx and typeof(arc) == "table" and typeof(arc[1]) == "number" then
					local pass = arc[1]
					local half = (typeof(arc[2]) == "number") and arc[2] or 0.1
					local hitTime = (pass > 1e8) and pass or (startTime + pass)
					local arcLead = State.NaturalSafeguards and math.min(half * 0.45, 0.012 + math.random() * 0.032) or math.min(half * 0.2, 0.015)
					table.insert(queue, { hitTime = hitTime, half = half, lead = arcLead, fired = false })
				end
			end
			State.ClashArcs = queue
		else
			task.spawn(function()
				while not State.Destroyed and State.AutoClash and State.InClash do
					CombatRequest:FireServer("ClashPress")
					task.wait(State.NaturalSafeguards and (0.095 + math.random() * 0.06) or 0.04)
				end
			end)
		end
		return
	elseif ev == "PinStart" and State.AutoClash then
		if a1 == LocalPlayer.Character then
			State.InClash = true
			State.ClashArcs = nil
			task.spawn(function()
				while not State.Destroyed and State.AutoClash and State.InClash do
					CombatRequest:FireServer("ClashPress")
					task.wait(State.NaturalSafeguards and (0.095 + math.random() * 0.06) or 0.04)
				end
			end)
		end
		return
	elseif ev == "ClashEnd" or ev == "PinEnd" then
		State.InClash = false
		State.ClashArcs = nil
		if ev == "ClashEnd" then
			State.LastClashEndAt = os.clock()
		end
		return
	elseif ev == "Block" then
		if a1 == LocalPlayer.Character then
			State.ServerBlocking = (a2 == true)
			if a2 == true and a3 == true then
				State.AutoParryUntil = os.clock() + ((CombatConfig and CombatConfig.Block and CombatConfig.Block.autoParry) or 0.45)
			end
		end
		return
	end

	if not isTrackingActive() and not State.VulnerableESP then
		return
	end
	if State.IdleSleeping then
		return
	end

	if ev == "Telegraph" then
		local mob = a1
		if isPhantomAttacker(mob) then
			notePhantomTrap(ev, mob)
			return
		end
		local windup = typeof(a2) == "number" and a2 or 0.45
		local tellKind = typeof(a3) == "string" and string.upper(a3) or "SWING"
		local hold = typeof(a4) == "number" and a4 or 0
		local aimDir = typeof(a5) == "Vector3" and a5 or nil
		local attackId = (typeof(a5) == "string" and a5) or (typeof(a6) == "string" and a6) or nil
		local isDeathblow = isDeathblowLabel(tellKind)
		local col = isDeathblow and Color3.fromRGB(165, 95, 255)
			or ((tellKind == "HEAVY" or tellKind == "SLAM" or tellKind == "UNBLOCKABLE") and CONFIG.HeavyColor or CONFIG.ZoneColor)
		local r, w = lookupMobDims(mob)
		local leapDur = 0
		local isParalyseTelegraph = false
		local isThrowTelegraph = false
		local throwMeta = nil
		local mobHoldTime = nil
		local mobHitCount = nil
		local singleHoldOverride = nil
		local isCenteredAoE = false
		local aoeRadius = nil
		local aoeAt = nil
		local forceUnblockable = false
		local forceBlockable = false
		local isBehindAttack = false
		local mobModel = resolveModel(mob)
		local mobId = (typeof(mob) == "Instance" and mob:GetAttribute("MobId"))
			or (typeof(mobModel) == "Instance" and mobModel:GetAttribute("MobId"))
			or nil
		local isFinalPhase = (typeof(mob) == "Instance" and mob:GetAttribute("FinalPhase") == true)
			or (typeof(mobModel) == "Instance" and mobModel:GetAttribute("FinalPhase") == true)
		local isTargetLocked = false
		if MobData and typeof(mobId) == "string" and typeof(MobData[mobId]) == "table" then
			local mobEntry = MobData[mobId]
			local atkLists = {}
			if isFinalPhase and typeof(mobEntry.boss) == "table" and typeof(mobEntry.boss.finalPhase) == "table" and typeof(mobEntry.boss.finalPhase.attacks) == "table" then
				table.insert(atkLists, mobEntry.boss.finalPhase.attacks)
			end
			if isFinalPhase and typeof(mobEntry.phase) == "table" and typeof(mobEntry.phase.attacks) == "table" then
				table.insert(atkLists, mobEntry.phase.attacks)
			end
			if typeof(mobEntry.attacks) == "table" then table.insert(atkLists, mobEntry.attacks) end
			if not isFinalPhase and typeof(mobEntry.boss) == "table" and typeof(mobEntry.boss.finalPhase) == "table" and typeof(mobEntry.boss.finalPhase.attacks) == "table" then
				table.insert(atkLists, mobEntry.boss.finalPhase.attacks)
			end
			if not isFinalPhase and typeof(mobEntry.phase) == "table" and typeof(mobEntry.phase.attacks) == "table" then
				table.insert(atkLists, mobEntry.phase.attacks)
			end
			local matchedAtk = nil
			local fallbackMelee = nil
			local fallbackSpecial = nil
			local wantUnblock = (tellKind == "UNBLOCKABLE")
			if attackId then
				for _, list in ipairs(atkLists) do
					for _, atk in ipairs(list) do
						if typeof(atk) == "table" and atk.id == attackId then
							if atk.feint then
								local feintTarget = nil
								if typeof(atk.feint) == "string" then
									for _, flist in ipairs(atkLists) do
										for _, fatk in ipairs(flist) do
											if typeof(fatk) == "table" and fatk.id == atk.feint and not fatk.feint then
												feintTarget = fatk
												break
											end
										end
										if feintTarget then break end
									end
								end
								if feintTarget then
									matchedAtk = feintTarget
									if feintTarget.unblockable == true or feintTarget.kind == "leap" or feintTarget.kind == "hammerThrow" then
										forceUnblockable = true
										col = CONFIG.HeavyColor
									else
										forceBlockable = true
										col = CONFIG.ZoneColor
									end
								else
									matchedAtk = atk
								end
								break
							end
							matchedAtk = atk
							break
						end
					end
					if matchedAtk then break end
				end
			end
			if not matchedAtk then
				for _, list in ipairs(atkLists) do
					for _, atk in ipairs(list) do
						if typeof(atk) == "table" and not atk.feint then
							if (typeof(atk.telegraph) == "number" and math.abs(atk.telegraph - windup) < 0.08) or (typeof(atk.quick) == "number" and math.abs(atk.quick - windup) < 0.08) then
							local isLeapOrAoE = (atk.kind == "leap" or atk.kind == "aoe")
							local isRicochetOrCharge = (atk.kind == "ricochet" or atk.kind == "charge")
							local atkIsDeathblow = (atk.deathblow ~= nil)
							local atkIsUnblock = (atk.unblockable == true or atk.tell == "unblockable")
							if isDeathblow == atkIsDeathblow then
								if wantUnblock then
									if atkIsUnblock or isLeapOrAoE or isRicochetOrCharge then
										matchedAtk = atk
										break
									elseif not fallbackMelee then
										fallbackMelee = atk
									end
								else
									if not isLeapOrAoE then
										if typeof(atk.hits) == "number" and atk.hits > 1 then
											matchedAtk = atk
											break
										elseif isRicochetOrCharge and hold > 0 and typeof(atk.hold) == "number" and math.abs(atk.hold - hold) < 0.08 then
											matchedAtk = atk
											break
										elseif not isRicochetOrCharge and not fallbackMelee then
											fallbackMelee = atk
										elseif isRicochetOrCharge and not fallbackSpecial then
											fallbackSpecial = atk
										end
									end
								end
							end
						end
					end
				end
					if matchedAtk then break end
				end
			end
			matchedAtk = matchedAtk or fallbackMelee or fallbackSpecial
			if matchedAtk then
				if matchedAtk.kind == "call" or matchedAtk.damage == 0 then
					return
				end
				local isParalyseMove = (matchedAtk.paralyse ~= nil)
					or matchedAtk.id == "NumbingImpact"
					or matchedAtk.id == "NumbingDetonation"
					or matchedAtk.id == "FeintNumbingImpact"
				local isMultiMove = (typeof(matchedAtk.hits) == "number" and matchedAtk.hits > 1)
				local tempestBlows = nil
				if matchedAtk.kind == "tempest" and typeof(matchedAtk.tempest) == "table" then
					tempestBlows = {}
					local tp = matchedAtk.tempest
					if typeof(tp.crash) == "table" and typeof(tp.crash.at) == "number" then
						table.insert(tempestBlows, tp.crash.at)
					end
					if typeof(tp.steps) == "table" then
						for _, st in ipairs(tp.steps) do
							if typeof(st) == "table" and typeof(st.at) == "number" and typeof(st.blows) == "table" then
								for _, bl in ipairs(st.blows) do
									if typeof(bl) == "table" and typeof(bl.t) == "number" then
										table.insert(tempestBlows, st.at + bl.t)
									end
								end
							end
						end
					end
					table.sort(tempestBlows)
					if #tempestBlows == 0 then tempestBlows = nil end
				end
				local isHazardMove = (matchedAtk.kind == "whirl" or matchedAtk.kind == "logroll" or matchedAtk.kind == "snore" or matchedAtk.kind == "tempest")
				if matchedAtk.tell == "unblockable" or matchedAtk.unblockable == true or matchedAtk.parryable == false then
					forceUnblockable = true
					forceBlockable = false
					col = CONFIG.HeavyColor
				end
				if isParalyseMove or isHazardMove or (isMultiMove and forceUnblockable) then
					isParalyseTelegraph = true
				end
				if (isParalyseMove or isHazardMove or isMultiMove) and typeof(State.ParalyseWarnFn) == "function" then
					local myHRP = getHRP()
					local mobCF = resolveCFrame(mob)
					if not myHRP or not mobCF or (mobCF.Position - myHRP.Position).Magnitude <= 140 then
						local rad = (typeof(matchedAtk.radius) == "number") and matchedAtk.radius or 0
						local labelTxt
						local extraDur = 0
						if isParalyseMove then
							labelTxt = (matchedAtk.id == "NumbingDetonation") and "PARALYSIS SLAM — LEAVE 24m!"
								or (rad > 0 and string.format("PARALYSIS (%s) — LEAVE %dm!", tostring(matchedAtk.id), math.ceil(rad)))
								or ("PARALYSIS — DODGE " .. tostring(matchedAtk.id) .. "!")
						elseif tempestBlows then
							labelTxt = string.format("RAPID MULTI-HIT (%s x%d) — PARRY / STEP BACK!", tostring(matchedAtk.id or "TEMPEST"), #tempestBlows)
							extraDur = tempestBlows[#tempestBlows]
						elseif isHazardMove then
							labelTxt = string.format("BOSS HAZARD (%s) — %s!", tostring(matchedAtk.id or matchedAtk.kind), forceUnblockable and "DODGE / OUTRANGE" or "STEP BACK / PARRY")
						else
							labelTxt = string.format("RAPID MULTI-HIT (%s x%d) — %s!", tostring(matchedAtk.id or "MOVE"), matchedAtk.hits, forceUnblockable and "STEP BACK" or "PARRY / STEP BACK")
							extraDur = (typeof(matchedAtk.interval) == "number") and (matchedAtk.interval * (matchedAtk.hits - 1)) or 0
						end
						restoreCap()
						pcall(State.ParalyseWarnFn, labelTxt, windup + hold + extraDur + 0.35)
					end
				end
				if matchedAtk.behind == true then
					isBehindAttack = true
				end
				if matchedAtk.kind == "leap" and typeof(matchedAtk.duration) == "number" then
					leapDur = matchedAtk.duration
					col = CONFIG.HeavyColor
					forceUnblockable = true
				elseif matchedAtk.kind == "ricochet" then
					leapDur = (matchedAtk.first or 0) + (matchedAtk.hop or 0) + (matchedAtk.perch or 0) + (matchedAtk.diveTime or 0)
					if isDeathblow or matchedAtk.unblockable == true then
						col = CONFIG.HeavyColor
						forceUnblockable = true
					else
						singleHoldOverride = 0.38
					end
					if matchedAtk.atTarget == true then
						isTargetLocked = true
						aimDir = nil
					end
				elseif matchedAtk.kind == "charge" then
					forceBlockable = true
					col = CONFIG.ZoneColor
					local chgDur = (typeof(matchedAtk.duration) == "number" and matchedAtk.duration > 0) and matchedAtk.duration or 0.65
					singleHoldOverride = math.max(0.55, chgDur + 0.25)
					leapDur = chgDur * 0.65
					if matchedAtk.steer then
						aimDir = nil
					end
					local swingR = (typeof(matchedAtk.swing) == "table" and typeof(matchedAtk.swing.range) == "number") and matchedAtk.swing.range or nil
					local swingW = (typeof(matchedAtk.swing) == "table" and typeof(matchedAtk.swing.width) == "number") and matchedAtk.swing.width or nil
					State.LastChargeMeta[mob] = {
						speed = (typeof(matchedAtk.speed) == "number" and matchedAtk.speed > 15) and matchedAtk.speed or 60,
						width = math.max(w, matchedAtk.width or 14, swingW or 22),
						reach = swingR and math.max(22, swingR * 0.82) or 16,
						maxRange = (typeof(matchedAtk.maxRange) == "number" and matchedAtk.maxRange > 10) and matchedAtk.maxRange or 68,
					}
				elseif matchedAtk.kind == "aoe" then
					if not forceUnblockable then
						col = CONFIG.ZoneColor
						forceBlockable = true
					else
						col = CONFIG.HeavyColor
					end
					if typeof(matchedAtk.radius) == "number" then
						isCenteredAoE = (matchedAtk.centered == true or typeof(matchedAtk.at) == "table")
						aoeRadius = matchedAtk.radius
						aoeAt = (typeof(matchedAtk.at) == "table") and matchedAtk.at or nil
					end
				elseif matchedAtk.kind == "volley" or matchedAtk.kind == "logroll" or matchedAtk.kind == "snore" then
					col = CONFIG.HeavyColor
					forceUnblockable = true
					forceBlockable = false
					if typeof(matchedAtk.maxRange) == "number" then
						r = math.max(r, matchedAtk.maxRange)
					end
					w = math.max(w, matchedAtk.kind == "logroll" and 18 or 14)
				elseif matchedAtk.kind == "whirl" or matchedAtk.kind == "tempest" then
					if not forceUnblockable then
						col = CONFIG.ZoneColor
						forceBlockable = true
					end
					singleHoldOverride = 0.55
					r = math.max(r, 28)
					w = math.max(w, 32)
					if tempestBlows then
						State.LastTempestBlows = tempestBlows
					end
				elseif matchedAtk.kind == "hammerThrow" then
					leapDur = (typeof(matchedAtk.duration) == "number") and matchedAtk.duration or 0.35
					isThrowTelegraph = true
					throwMeta = { dur = leapDur, range = 95 }
					col = CONFIG.HeavyColor
					forceUnblockable = true
					forceBlockable = false
					r = math.max(r, 95)
					w = math.max(w, 22)
				elseif matchedAtk.kind == "throw" then
					-- Boomerang/curved projectile (e.g. TaurusRinghurler RingThrow / TwinThrow)
					local throwRange = (typeof(matchedAtk.range) == "number") and matchedAtk.range or 26
					local throwDur = (typeof(matchedAtk.duration) == "number") and matchedAtk.duration or 0.6
					local throwBend = (typeof(matchedAtk.bend) == "number") and matchedAtk.bend or 4
					local throwRad = (typeof(matchedAtk.radius) == "number") and matchedAtk.radius or 1.6
					local myHRP = getHRP()
					local mobCF = resolveCFrame(mob)
					local flightScale = 0.75
					if myHRP and mobCF then
						local d = Vector3.new(myHRP.Position.X - mobCF.Position.X, 0, myHRP.Position.Z - mobCF.Position.Z).Magnitude
						flightScale = math.clamp(d / math.max(throwRange, 1), 0.25, 1.0)
					end
					leapDur = throwDur * flightScale
					isThrowTelegraph = true
					throwMeta = { dur = throwDur, range = throwRange }
					r = math.max(r, throwRange + 4)
					w = math.max(w, throwBend * 2 + throwRad * 2 + 4)
					if typeof(matchedAtk.rings) == "number" and matchedAtk.rings > 1 then
						singleHoldOverride = 0.44
					else
						singleHoldOverride = 0.34
					end
					forceUnblockable = true
					forceBlockable = false
					col = CONFIG.HeavyColor
				elseif matchedAtk.kind == "melee" and typeof(matchedAtk.skill) == "table" then
					singleHoldOverride = 0.36
				end
				if typeof(matchedAtk.hits) == "number" and matchedAtk.hits > 1 and typeof(matchedAtk.interval) == "number" then
					mobHoldTime = matchedAtk.interval
					mobHitCount = matchedAtk.hits
				end
				if typeof(matchedAtk.range) == "number" then
					r = math.max(r, matchedAtk.range)
				elseif typeof(matchedAtk.maxRange) == "number" and matchedAtk.maxRange <= 60 then
					r = math.max(r, matchedAtk.maxRange)
				end
				if typeof(matchedAtk.width) == "number" then w = math.max(w, matchedAtk.width) end
				if typeof(matchedAtk.swing) == "table" then
					if typeof(matchedAtk.swing.range) == "number" then r = math.max(r, matchedAtk.swing.range) end
					if typeof(matchedAtk.swing.width) == "number" then w = math.max(w, matchedAtk.swing.width) end
				end
				if typeof(matchedAtk.radius) == "number" then
					r = math.max(r, matchedAtk.radius * 2)
					w = math.max(w, matchedAtk.radius * 2)
				end
			end
		end
		if isTargetLocked then
			r, w = math.max(r, 120), math.max(w, 120)
		end
		if isDeathblow and not forceUnblockable then
			if windup >= 2.0 then
				r, w = math.max(r, 95), math.max(w, 95)
			else
				r, w = math.max(r, 34), math.max(w, 54)
			end
		end
		local totalDur = windup + hold + leapDur
		createZone(mob, mob, forceBlockable and "CHARGE" or tellKind, totalDur, aimDir, r, w, col)
		if State.Active[mob] then
			if isParalyseTelegraph then
				local z = State.Active[mob]
				z.isParalyse = true
				if State.ShowZones then
					local diag = math.max(6, math.sqrt((r * r) + (w * w)) * 0.9)
					local barThick = math.clamp(math.min(r, w) * 0.12, 1.0, 2.5)
					local initCF = nil
					local mobCF = resolveCFrame(mob)
					if mobCF and State.Active[mob].dir then
						local d = State.Active[mob].dir
						initCF = CFrame.lookAt(mobCF.Position, mobCF.Position + d) * CFrame.new(0, -2.35, -r / 2)
					end
					local function makeXBar(angleDeg)
						local p = Instance.new("Part")
						p.Name = randomTag()
						p.Anchored = true
						p.CanCollide = false
						p.CanTouch = false
						p.CanQuery = false
						p.CastShadow = false
						p.Material = Enum.Material.Neon
						p.Color = Color3.fromRGB(255, 25, 25)
						p.Transparency = 0.1
						p.Size = Vector3.new(diag, 0.25, barThick)
						if initCF then
							p.CFrame = initCF * CFrame.Angles(0, math.rad(angleDeg), 0)
						end
						pcall(function() p.Parent = PreviewFolder end)
						return p
					end
					z.xBar1 = makeXBar(45)
					z.xBar2 = makeXBar(-45)
				end
			end
			if isBehindAttack then
				State.Active[mob].isBehind = true
			end
			if isThrowTelegraph and throwMeta then
				State.Active[mob].isThrow = true
				State.Active[mob].throwDur = throwMeta.dur
				State.Active[mob].throwRange = throwMeta.range
				State.Active[mob].expireAt = math.max(State.Active[mob].expireAt, os.clock() + totalDur + 0.55)
			end
			if singleHoldOverride then
				State.Active[mob].holdTime = singleHoldOverride
			end
			if State.LastTempestBlows then
				local blows = State.LastTempestBlows
				State.LastTempestBlows = nil
				local firstHitAt = os.clock() + windup + blows[1]
				State.Active[mob].impactAt = firstHitAt
				State.Active[mob].holdTime = 0.24
				State.Active[mob].expireAt = firstHitAt + 0.55
			end
			if mobHoldTime then
				local hitsN = mobHitCount or 2
				State.Active[mob].multiHitInterval = mobHoldTime
				State.Active[mob].multiHitCount = hitsN
				State.Active[mob].expireAt = math.max(State.Active[mob].expireAt, os.clock() + totalDur + mobHoldTime * math.max(1, hitsN - 1) + 0.65)
			end
			if isCenteredAoE and aoeRadius then
				local mobCF = resolveCFrame(mob)
				if mobCF then
					local aoePos = mobCF.Position
					if aoeAt then
						aoePos = (mobCF * CFrame.new(-(aoeAt.left or 0), 0, -(aoeAt.ahead or 0))).Position
					end
					State.Active[mob].isAoE = true
					State.Active[mob].aoePos = aoePos
					State.Active[mob].aoeRadius = aoeRadius
				end
			end
			if forceBlockable then
				State.Active[mob].forceBlockable = true
				State.Active[mob].unblockable = false
			elseif forceUnblockable or col == CONFIG.HeavyColor or isUnblockableLabel(tellKind) then
				State.Active[mob].unblockable = true
				State.Active[mob].expireAt = os.clock() + totalDur + 0.85
			end
		end
		if isDeathblow or isUnblockableLabel(tellKind) or totalDur >= 0.65 then
			markVulnerable(mob, "CASTING " .. tellKind, totalDur + 0.35)
		end
	elseif ev == "Action" then
		local attacker, kind, moveOrIdx, weaponType = a1, a2, a3, a4
		if isPhantomAttacker(attacker) then
			notePhantomTrap(ev, attacker)
			return
		end
		if attacker == LocalPlayer.Character and (kind == "Combo" or kind == "Move" or kind == "Skill") then
			local now = os.clock()
			local ownWindup, ownMotion = lookupOwnSwingTimes(kind, moveOrIdx, weaponType)
			local startAt = ((now - (State.OwnSwingStartAt or 0)) <= 0.25) and State.OwnSwingStartAt or (now - getNetPing())
			State.OwnSwingStartAt = startAt
			State.OwnSwingWindup = ownWindup
			State.OwnSwingMotionEndAt = startAt + ownWindup + ownMotion
			State.OwnSwingKind = (kind == "Combo") and "m1" or ((kind == "Skill") and "skill" or "heavy")
			State.LastPlayerAttackAt = startAt
			State.LastPlayerAttackKind = State.OwnSwingKind
			return
		end
		if attacker ~= LocalPlayer.Character and (kind == "Combo" or kind == "Move" or kind == "Skill") then
			local existing = State.Active[attacker]
			if existing and os.clock() < existing.impactAt and (isDeathblowLabel(existing.label) or isUnblockableLabel(existing.label) or existing.label == "NORMAL") then
				return
			end
			local r, w, windup, holdTime, unblockable = lookupMoveDims(attacker, kind, moveOrIdx, weaponType)
			local isRealPlayer = (typeof(attacker) == "Instance" and attacker:IsA("Model")) and (Players:GetPlayerFromCharacter(attacker) ~= nil)
			if isRealPlayer then
				r = (r or CONFIG.DefaultRange) + 4
				w = math.max(w or CONFIG.DefaultWidth, 10)
				if typeof(windup) == "number" then
					windup = math.max(0.10, windup - 0.05)
				end
			end
			local isHeavyMove = (moveOrIdx == "Heavy" or moveOrIdx == "Charged" or moveOrIdx == "ChargedAlt")
			unblockable = unblockable or isHeavyMove
			local label = (kind == "Combo") and ("COMBO " .. tostring(moveOrIdx)) or ((kind == "Skill") and ("SKILL: " .. tostring(moveOrIdx or "MOVE"):upper()) or tostring(moveOrIdx or kind):upper())
			local col = unblockable and CONFIG.HeavyColor or ((kind == "Skill") and CONFIG.SkillColor or CONFIG.ZoneColor)
			createZone(attacker, attacker, label, windup or (isRealPlayer and 0.24 or 0.35), nil, r, w, col)
			if State.Active[attacker] then
				if isRealPlayer then
					State.Active[attacker].isRealPlayer = true
				end
				if holdTime then
					State.Active[attacker].holdTime = holdTime
				end
				if unblockable then
					State.Active[attacker].unblockable = true
				end
			end
			if kind == "Skill" then
				markVulnerable(attacker, "CASTING " .. tostring(moveOrIdx or "SKILL"):upper(), (windup or 0.5) + 0.45)
			end
		end
	elseif ev == "SkillStance" then
		if a1 ~= nil and a1 ~= LocalPlayer.Character and typeof(a2) == "number" and a2 > 0 then
			markVulnerable(a1, "CASTING SKILL", 1.2)
		end
	elseif ev == "SkillFinish" then
		if a1 ~= nil and a1 ~= LocalPlayer.Character then
			markVulnerable(a1, "CASTING SKILL", 0.75)
		end
	elseif ev == "SkillMotion" then
		local attacker, skillId, leapDist = a1, a2, a3
		if isPhantomAttacker(attacker) then
			notePhantomTrap(ev, attacker)
			return
		end
		if attacker ~= nil and attacker ~= LocalPlayer.Character and typeof(skillId) == "string" then
			local sk = SkillData and SkillData[skillId]
			local r, w = extractHitDims(sk, sk and sk.weapon, skillId)
			if typeof(leapDist) == "number" and leapDist > 0 then
				r = (r or CONFIG.DefaultRange) + leapDist
			end
			local firstHitAt = 0.14
			local lastHitAt = 0.14
			local rawHitOffsets = {}
			if sk and typeof(sk.hits) == "table" and #sk.hits > 0 then
				for _, h in ipairs(sk.hits) do
					if typeof(h) == "table" and typeof(h.at) == "number" then
						table.insert(rawHitOffsets, h.at)
					end
				end
				if #rawHitOffsets > 0 then
					table.sort(rawHitOffsets)
					firstHitAt = rawHitOffsets[1]
					lastHitAt = rawHitOffsets[#rawHitOffsets]
				end
			end
			local skillMotionDur = (sk and typeof(sk.motion) == "number" and sk.motion > 0) and sk.motion or lastHitAt
			local totalSkillDur = math.max(lastHitAt, skillMotionDur)
			local holdTime = (lastHitAt > firstHitAt) and math.max(CONFIG.BlockHoldTime, (lastHitAt - firstHitAt) + CONFIG.BlockWindow + 0.25) or nil
			local unblockable = entryIsUnblockable(sk)
			local finalR = r or ((sk and sk.weapon == "Spear") and 22 or 16)
			local finalW = w or CONFIG.DefaultWidth
			local now = os.clock()
			local extraHits = nil
			if #rawHitOffsets > 1 then
				extraHits = {}
				for i = 2, #rawHitOffsets do
					table.insert(extraHits, now + rawHitOffsets[i])
				end
			end
			local existing = State.Active[attacker]
			local targetKey = attacker
			if existing and existing.blocked and existing.skillId ~= skillId then
				-- Keep overlapping skills from overwriting each other
				targetKey = "SKILL_" .. tostring(attacker) .. "_" .. skillId
				existing = State.Active[targetKey]
			end
			if existing and not existing.blocked then
				existing.skillId = skillId
				existing.impactAt = now + firstHitAt
				existing.expireAt = math.max(existing.expireAt, now + totalSkillDur + 0.45)
				existing.range = math.max(existing.range, finalR)
				existing.width = math.max(existing.width, finalW)
				if extraHits then
					existing.skillHitTimes = extraHits
					existing.skillHitIdx = 1
				end
				if holdTime then
					existing.holdTime = math.max(existing.holdTime or 0, holdTime)
				end
				if unblockable then
					existing.unblockable = true
				end
				if existing.part then
					existing.part.Size = Vector3.new(existing.width, 0.35, existing.range)
				end
			else
				createZone(targetKey, attacker, "SKILL: " .. skillId:upper(), firstHitAt, nil, finalR, finalW, unblockable and CONFIG.HeavyColor or CONFIG.SkillColor)
				local zNew = State.Active[targetKey]
				if zNew then
					zNew.skillId = skillId
					zNew.expireAt = math.max(zNew.expireAt, now + totalSkillDur + 0.45)
					if extraHits then
						zNew.skillHitTimes = extraHits
						zNew.skillHitIdx = 1
					end
					if holdTime then
						zNew.holdTime = holdTime
					end
					if unblockable then
						zNew.unblockable = true
					end
				end
			end
			markVulnerable(attacker, "SKILL", totalSkillDur + 0.45)
		end
	elseif ev == "SkillLunge" or ev == "SkillChain" then
		if isPhantomAttacker(a1) then
			notePhantomTrap(ev, a1)
			return
		end
		if a1 ~= nil and a1 ~= LocalPlayer.Character then
			createZone(a1, a1, ev:upper(), 0.28, nil, 16, 8, CONFIG.SkillColor)
			markVulnerable(a1, "SKILL", 0.75)
		end
	elseif ev == "Charge" then
		if isPhantomAttacker(a1) then
			notePhantomTrap(ev, a1)
			return
		end
		if a1 ~= nil and a1 ~= LocalPlayer.Character and a2 == true then
			local label = typeof(a3) == "string" and a3:upper() or "HEAVY"
			createZone(a1, a1, label, 0.55, nil, 16, 8, CONFIG.HeavyColor)
			markVulnerable(a1, "CHARGING", 0.9)
		end
	elseif ev == "AoE" then
		local pos, radius, dur, _, mob, mode = a1, a2, a3, a4, a5, a6
		if mob and isPhantomAttacker(mob) then
			notePhantomTrap(ev, mob)
			return
		end
		if typeof(pos) == "Vector3" and typeof(radius) == "number" and typeof(dur) == "number" and dur > 0 and mode ~= "linger" then
			local key = mob and ("AOE_" .. tostring(mob) .. "_" .. tostring(math.floor(pos.X)) .. "_" .. tostring(math.floor(pos.Z))) or pos
			createZone(key, mob or pos, "AOE", dur, nil, radius * 2, radius * 2, CONFIG.ZoneColor)
			if State.Active[key] then
				State.Active[key].isAoE = true
				State.Active[key].aoePos = pos
				State.Active[key].aoeRadius = radius
				State.Active[key].forceBlockable = true
				State.Active[key].unblockable = false
			end
			if mob then
				markVulnerable(mob, "CASTING AOE", dur + 0.3)
			end
		end
	elseif ev == "LungeDash" then
		local mob, _, _, serverStart, dur = a1, a2, a3, a4, a5
		if mob ~= nil and typeof(dur) == "number" and dur > 0 then
			local z = State.Active[mob]
			if z and not z.blocked then
				local startOffset = (typeof(serverStart) == "number") and math.max(0, serverStart - Workspace:GetServerTimeNow()) or 0
				local now = os.clock()
				z.impactAt = now + startOffset + dur
				z.expireAt = math.max(z.expireAt, z.impactAt + 0.35)
				if not z.forceBlockable and not z.isCharge then
					z.unblockable = true
				end
			end
		end
	elseif ev == "NPCCharge" then
		if isPhantomAttacker(a1) then
			notePhantomTrap(ev, a1)
			return
		end
		if a1 ~= nil then
			local dur = (typeof(a2) == "number" and a2 > 0) and a2 or 0.8
			local _, w = lookupMobDims(a1)
			local meta = State.LastChargeMeta[a1]
			local chgRange = (meta and meta.maxRange) or 70
			local chgWidth = math.max(w, (meta and meta.width) or 22, 18)
			createZone(a1, a1, "NPC CHARGE", dur, nil, chgRange, chgWidth, CONFIG.ZoneColor)
			if State.Active[a1] then
				local z = State.Active[a1]
				local nowClk = os.clock()
				z.isCharge = true
				z.forceBlockable = true
				z.unblockable = false
				z.holdTime = math.max(0.55, dur + 0.35)
				z.chargeSpeed = (meta and meta.speed) or 60
				z.chargeReach = (meta and meta.reach) or 16
				z.chargeEndAt = nowClk + dur + 0.25
				z.expireAt = math.max(z.expireAt, z.chargeEndAt + 0.25)
				-- Instant guaranteed defense if bull launches close to us
				local myHRP = getHRP()
				local cf = resolveCFrame(a1)
				if myHRP and cf and (State.AutoBlock or State.AutoDodgeFallback) then
					local toMe = myHRP.Position - cf.Position
					local flatDist = Vector3.new(toMe.X, 0, toMe.Z).Magnitude
					if math.abs(toMe.Y) <= 18 and flatDist <= (z.chargeReach + 12) then
						z.blocked = true
						z.blockSentAt = nowClk
						z.blockRetries = 0
						forceCancelAndBlock(myHRP, nowClk, "NPC CHARGE", cf.Position, z.holdTime, false)
					end
				end
			end
			markVulnerable(a1, "CHARGING", dur + 0.3)
		end
	elseif ev == "NPCThrow" then
		-- Exact projectile release from TaurusRinghurler (origin, target, sidesTbl, bend, dur)
		local mob, origin, targetPos, sides, bend, dur = a1, a2, a3, a4, a5, a6
		if mob and isPhantomAttacker(mob) then
			notePhantomTrap(ev, mob)
			return
		end
		if typeof(origin) == "Vector3" and typeof(targetPos) == "Vector3" and typeof(dur) == "number" and dur > 0 then
			local now = os.clock()
			local myHRP = getHRP()
			local chord = Vector3.new(targetPos.X - origin.X, 0, targetPos.Z - origin.Z)
			local chordLen = chord.Magnitude
			local chordUnit = chordLen > 0.1 and (chord / chordLen) or Vector3.new(0, 0, -1)
			local bendVal = (typeof(bend) == "number") and bend or 6
			local isTwin = (typeof(sides) == "table" and #sides > 1)
			local eta = dur * 0.8
			local returnEta = dur * 1.4
			local inPath = false
			if myHRP then
				local toMe = Vector3.new(myHRP.Position.X - origin.X, 0, myHRP.Position.Z - origin.Z)
				local proj = toMe:Dot(chordUnit)
				local perp = (toMe - chordUnit * proj).Magnitude
				if proj >= -3 and proj <= (chordLen + 6) and perp <= (bendVal + 5.5) and math.abs(myHRP.Position.Y - origin.Y) <= 18 then
					inPath = true
					local frac = math.clamp(proj / math.max(chordLen, 1), 0.12, 1.0)
					eta = dur * frac
					returnEta = dur + dur * (1 - frac)
				end
			end
			local key = mob or ("THROW_" .. tostring(math.floor(now * 100)))
			createZone(key, mob or origin, isTwin and "TWIN RING" or "RING THROW", eta, chordUnit, chordLen + 6, bendVal * 2 + 10, CONFIG.HeavyColor)
			local z = State.Active[key]
			if z then
				z.isThrow = true
				z.forceBlockable = false
				z.unblockable = true
				z.blocked = false
				z.holdTime = isTwin and 0.44 or 0.36
				z.impactAt = now + eta
				z.returnAt = now + returnEta
				z.returnFrom = targetPos
				z.expireAt = now + dur * 2 + 0.55
			end
			if inPath and myHRP and (State.AutoDodgeUnblockable or State.AutoBlock or State.AutoDodgeFallback) then
				local pingLead = getNetPing()
				if eta <= (math.max(CONFIG.PerfectDodgeWindow, 0.21) + pingLead + 0.04) then
					local right = Vector3.new(-chordUnit.Z, 0, chordUnit.X)
					local toMeFlat = Vector3.new(myHRP.Position.X - origin.X, 0, myHRP.Position.Z - origin.Z)
					local sideDir = (toMeFlat:Dot(right) >= 0) and right or -right
					if triggerDodge(myHRP, origin, true, sideDir) then
						if z then z.blocked = true end
					end
				end
			end
		end
	elseif ev == "NPCSwing" then
		if a1 ~= nil then
			local z = State.Active[a1]
			if z and z.isThrow and not z.blocked then
				-- Projectile released: keep zone alive and sync impactAt to exact distance-scaled flight time
				local myHRP = getHRP()
				local cf = resolveCFrame(a1)
				local flightScale = 0.75
				if myHRP and cf then
					local d = Vector3.new(myHRP.Position.X - cf.Position.X, 0, myHRP.Position.Z - cf.Position.Z).Magnitude
					flightScale = math.clamp(d / math.max(z.throwRange or 26, 1), 0.25, 1.0)
				end
				local eta = (z.throwDur or 0.6) * flightScale
				local now = os.clock()
				z.impactAt = now + eta
				z.expireAt = math.max(z.expireAt, z.impactAt + 0.45)
				return
			end
			local skipPlrRel = State.IgnorePlayerParry and z and (z.isRealPlayer == true or (typeof(a1) == "Instance" and a1:IsA("Model") and Players:GetPlayerFromCharacter(a1) ~= nil))
			if z and not z.blocked and not skipPlrRel and (State.AutoBlock or State.AutoDodgeUnblockable or State.AutoDodgeFallback or (State.AutoSkillParry and isSkillZoneLabel(z.label))) then
				local myHRP = getHRP()
				local cf = resolveCFrame(a1)
				if myHRP and cf then
					local zoneCenterCF = CFrame.lookAt(cf.Position, cf.Position + z.dir) * CFrame.new(0, 0, -z.range / 2)
					if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
						if isZoneUnblockable(z) then
							if triggerDodge(myHRP, cf.Position, true) then
								z.blocked = true
							end
						elseif State.AutoBlock or (State.AutoSkillParry and isSkillZoneLabel(z.label)) then
							z.blocked = true
							forceCancelAndBlock(myHRP, os.clock(), z.label, cf.Position, z.holdTime)
						elseif State.AutoDodgeFallback then
							if triggerDodge(myHRP, cf.Position, false) then
								z.blocked = true
							end
						end
					end
				end
			end
			removeZone(a1)
		end
	elseif ev == "Feint" then
		if a1 ~= nil and a1 ~= LocalPlayer.Character then
			removeZone(a1)
		end
	elseif ev == "NPCFeint" or ev == "NPCSkid" or ev == "Stagger" or ev == "Break" or ev == "Cancel" or ev == "Countered" then
		if a1 == LocalPlayer.Character and (ev == "Break" or ev == "Stagger") and State.AutoBlock then
			State.ServerBlocking = false
			local myHRP = getHRP()
			if myHRP and State.AutoDodgeFallback then
				triggerDodge(myHRP, nil)
			end
		elseif a1 ~= nil then
			removeZone(a1)
			if ev == "NPCFeint" and State.AutoBlock then
				local myHRP = getHRP()
				local cf = resolveCFrame(a1)
				if myHRP and cf and (cf.Position - myHRP.Position).Magnitude <= 35 then
					-- Keep guard briefly buffered after feint so the immediate follow-up attack is blocked
					local nowF = os.clock()
					State.BlockingUntil = math.max(State.BlockingUntil, nowF + 0.35)
					if not State.ServerBlocking then
						forceCancelAndBlock(myHRP, nowF, "FEINT_FOLLOWUP", cf.Position, 0.35, false)
					end
				end
			end
			if ev == "Stagger" or ev == "Break" or ev == "Countered" then
				local dur = typeof(a2) == "number" and a2 or (ev == "Break" and 1.6 or 1.1)
				markVulnerable(a1, ev == "Break" and "GUARD BREAK" or "STUNNED", dur)
				-- Release block immediately for instant punish if no other active threat is imminent
				local nowClk = os.clock()
				if State.BlockingUntil > nowClk or State.HoldingBlockKey then
					local otherImminent = false
					for _, zOther in pairs(State.Active) do
						if (zOther.impactAt - nowClk) <= 0.35 and (zOther.impactAt - nowClk) >= -0.05 then
							otherImminent = true
							break
						end
					end
					if not otherImminent then
						State.BlockingUntil = 0
						if State.HoldingBlockKey then
							sendNativeBlock(false)
						end
						if State.ServerBlocking then
							CombatRequest:FireServer("Block", false)
						end
					end
				end
			end
		end
	end
	end)
	if not ok and getgenv().__SAFE_CONSOLE_LOG then
		getgenv().__SAFE_CONSOLE_LOG("ERR", "[AIO CombatEvent] " .. tostring(err))
	end
end))

-- Ranged Projectile Hook
if RangedEvent and RangedEvent:IsA("RemoteEvent") then
	track(RangedEvent.OnClientEvent:Connect(function(ev, shooter, origin, vel)
		if State.Destroyed or ev ~= "Shot" or not (State.AutoBlock or State.AutoDodgeFallback) then
			return
		end
		if State.IgnorePlayerParry and typeof(shooter) == "Instance" and shooter:IsA("Model") and Players:GetPlayerFromCharacter(shooter) ~= nil then
			return
		end
		if typeof(origin) ~= "Vector3" or typeof(vel) ~= "Vector3" or vel.Magnitude < 1 then
			return
		end
		local myHRP = getHRP()
		if not myHRP then
			return
		end
		local toMe = myHRP.Position - origin
		local dist = toMe.Magnitude
		if dist >= 4 and dist <= 160 and toMe.Unit:Dot(vel.Unit) >= 0.94 then
			local waitSec = math.max(0, (dist / vel.Magnitude) - CONFIG.BlockWindow)
			task.delay(waitSec, function()
				if not State.Destroyed and (State.AutoBlock or State.AutoDodgeFallback) and myHRP and myHRP.Parent then
					forceCancelAndBlock(myHRP, os.clock(), "RANGED", origin)
				end
			end)
		end
	end))
end

-- LifeSkillEvent Listener (Auto-Gather + Auto-Fish)
local function scheduleInstantRecast(delaySec)
	cancelPending("AutoFishRecast")
	if not State.AutoFish or State.Destroyed then
		return
	end
	State.PendingTimers["AutoFishRecast"] = task.delay(delaySec or 0.03, function()
		State.PendingTimers["AutoFishRecast"] = nil
		if not State.Destroyed and State.AutoFish and State.FishPhase == "idle" then
			tryCastFishNow(os.clock(), false)
		end
	end)
end

track(LifeSkillEvent.OnClientEvent:Connect(function(ev, arg1, ...)
	if State.Destroyed or getgenv().__LINK_START_AIO_GEN ~= MY_AIO_GEN then
		return
	end
	if ev == "Refused" then
		local nowEv = os.clock()
		State.FishPhase = "idle"
		State.FishCastConfirmed = false
		State.LastFishDoneAt = nowEv
		if State.ReelingMouseDown then
			setReelMouse(false)
		end
		if State.AutoFish then
			scheduleInstantRecast(0.12)
		end
		return
	end
	local char = LocalPlayer.Character
	if not char or arg1 ~= char then
		return
	end
	if ev == "Cast" or ev == "Wait" or ev == "Nibble" then
		cancelPending("AutoFishRecast")
		local nowEv = os.clock()
		if ev == "Cast" and nowEv < (State.FishBreakUntil or 0) then
			State.FishBreakUntil = 0
			local pg = LocalPlayer:FindFirstChild("PlayerGui")
			local fishGui = pg and pg:FindFirstChild("Fishing")
			local reelBar = fishGui and fishGui:FindFirstChild("ReelBar")
			if reelBar then
				reelBar.Visible = false
			end
			local reelSnd = SoundService:FindFirstChild("FishReel")
			if reelSnd and reelSnd:IsA("Sound") then
				pcall(function() reelSnd.Volume = 0 end)
			end
		end
		State.FishPhase = "wait"
		State.FishCastConfirmed = true
		State.LastFishEventAt = nowEv
	elseif ev == "Bite" then
		cancelPending("AutoFishRecast")
		cancelPending("AutoFishHook")
		State.FishBreakUntil = 0
		State.FishPhase = "bite"
		State.LastFishEventAt = os.clock()
		if State.AutoFish then
			-- Randomized human reaction delay (180-390ms) to avoid 0ms server-side Bite->Hook bot detection
			local hookDelay = 0.18 + math.random() * 0.21
			State.PendingTimers["AutoFishHook"] = task.delay(hookDelay, function()
				State.PendingTimers["AutoFishHook"] = nil
				if not State.Destroyed and State.AutoFish and State.FishPhase == "bite" then
					pcall(function() LifeSkillRequest:FireServer("Hook") end)
				end
			end)
		end
	elseif ev == "Hooked" then
		cancelPending("AutoFishRecast")
		cancelPending("AutoFishHook")
		State.FishBreakUntil = 0
		local nowEv = os.clock()
		State.FishPhase = "hooked"
		State.FishHookedAt = nowEv
		State.LastFishEventAt = nowEv
		State.LastReelT = nil
		State.FishBoostApplied = false
		local payload = ...
		local origFight = (typeof(payload) == "table" and tonumber(payload.fight)) or 4
		State.FishOrigFight = origFight
		if State.AutoFish and (State.FishReelMode or "Auto") ~= "Safe 1x" then
			local ft = resolveFishStateTbl(true)
			if ft then
				ft.perfect = true
				ft.tension = 0
				ft.at = 0.5
				ft.fish = 0.5
			end
		end
	elseif ev == "Caught" or ev == "Stop" or ev == "Land" or ev == "Lost" or ev == "Cancel" then
		local nowEv = os.clock()
		if ev == "Stop" then
			State.FishBreakUntil = nowEv + 1.0
		else
			State.FishBreakUntil = 0
		end
		State.FishPhase = "idle"
		State.FishCastConfirmed = false
		State.LastFishDoneAt = nowEv
		State.LastReelT = nil
		State.FishBoostApplied = false
		State.FishOrigFight = nil
		if ev == "Caught" then
			State.SessionFishCaught = (State.SessionFishCaught or 0) + 1
		end
		if State.AutoFish then
			cancelPending("AutoFishHook")
			setReelMouse(false)
			if ev == "Caught" then
				scheduleInstantRecast(0.38 + math.random() * 0.54)
			elseif ev == "Stop" or ev == "Lost" or ev == "Cancel" then
				scheduleInstantRecast(0.45 + math.random() * 0.55)
			end
		end
	end
	if State.AutoGather and ev == "Beat" then
		local _, beatAt = ...
		if typeof(beatAt) == "number" then
			local waitSec = math.max(0, beatAt - Workspace:GetServerTimeNow())
			cancelPending("GatherBeat")
			State.PendingTimers["GatherBeat"] = task.delay(waitSec, function()
				State.PendingTimers["GatherBeat"] = nil
				if not State.Destroyed and State.AutoGather then
					LifeSkillRequest:FireServer("Strike", beatAt)
				end
			end)
		end
	end
end))

-- Unified UI (Menu + Floating Minimap) — built off-tree, then mounted atomically into gethui()
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = randomTag()
ScreenGui:SetAttribute("__LinkStartAIO", true)
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = false
if typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then
	pcall(syn.protect_gui, ScreenGui)
end

-- Main Tabbed Window
local Menu = Instance.new("Frame")
Menu.Size = UDim2.fromOffset(248, 405)
Menu.Position = UDim2.new(0, 18, 0.5, -202)
Menu.BackgroundColor3 = Color3.fromRGB(15, 17, 23)
Menu.BorderSizePixel = 0
Menu.ClipsDescendants = true
Menu.Active = true
Menu.Draggable = true
Menu.Parent = ScreenGui

local MenuCorner = Instance.new("UICorner")
MenuCorner.CornerRadius = UDim.new(0, 8)
MenuCorner.Parent = Menu

local MenuStroke = Instance.new("UIStroke")
MenuStroke.Color = Color3.fromRGB(70, 140, 225)
MenuStroke.Thickness = 1.2
MenuStroke.Parent = Menu

local MenuTitle = Instance.new("TextLabel")
MenuTitle.Size = UDim2.new(1, -64, 0, 24)
MenuTitle.Position = UDim2.fromOffset(8, 4)
MenuTitle.BackgroundTransparency = 1
MenuTitle.Font = Enum.Font.GothamBold
MenuTitle.TextSize = 13
MenuTitle.TextColor3 = Color3.fromRGB(238, 244, 255)
MenuTitle.TextXAlignment = Enum.TextXAlignment.Left
MenuTitle.Text = "Link Start AIO V3.7 [RShift]"
MenuTitle.Parent = Menu

do
	local MinBtn = Instance.new("TextButton")
	MinBtn.Size = UDim2.fromOffset(22, 20)
	MinBtn.Position = UDim2.new(1, -52, 0, 6)
	MinBtn.BackgroundColor3 = Color3.fromRGB(38, 44, 58)
	MinBtn.BorderSizePixel = 0
	MinBtn.Font = Enum.Font.GothamBold
	MinBtn.TextSize = 14
	MinBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
	MinBtn.Text = "-"
	MinBtn.Parent = Menu
	local MBC = Instance.new("UICorner")
	MBC.CornerRadius = UDim.new(0, 4)
	MBC.Parent = MinBtn

	local CloseBtn = Instance.new("TextButton")
	CloseBtn.Size = UDim2.fromOffset(22, 20)
	CloseBtn.Position = UDim2.new(1, -27, 0, 6)
	CloseBtn.BackgroundColor3 = Color3.fromRGB(185, 48, 55)
	CloseBtn.BorderSizePixel = 0
	CloseBtn.Font = Enum.Font.GothamBold
	CloseBtn.TextSize = 12
	CloseBtn.TextColor3 = Color3.fromRGB(255, 245, 245)
	CloseBtn.Text = "X"
	CloseBtn.Parent = Menu
	local CBC = Instance.new("UICorner")
	CBC.CornerRadius = UDim.new(0, 4)
	CBC.Parent = CloseBtn

	track(MinBtn.MouseButton1Click:Connect(function()
		State.UIMinimized = not State.UIMinimized
		if State.UIMinimized then
			Menu.Size = UDim2.fromOffset(248, 32)
			MinBtn.Text = "+"
		else
			Menu.Size = UDim2.fromOffset(248, 405)
			MinBtn.Text = "-"
		end
	end))
	track(CloseBtn.MouseButton1Click:Connect(function()
		if State._markCleanClose then pcall(State._markCleanClose) end
		if getgenv and typeof(getgenv().__LINK_START_AIO_CLEANUP) == "function" then
			getgenv().__LINK_START_AIO_CLEANUP()
		else
			pcall(function() ScreenGui:Destroy() end)
		end
	end))
end

-- Tabs
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -16, 0, 24)
TabBar.Position = UDim2.fromOffset(8, 30)
TabBar.BackgroundTransparency = 1
TabBar.Parent = Menu

local Pages = {}
local TabBtns = {}
local TAB_NAMES = { "Combat", "Progress", "Map", "Run", "Col" }

local function showTab(name)
	for n, p in pairs(Pages) do
		p.Visible = (n == name)
	end
	for n, b in pairs(TabBtns) do
		b.BackgroundColor3 = (n == name) and Color3.fromRGB(48, 125, 205) or Color3.fromRGB(32, 36, 48)
	end
end

for idx, name in ipairs(TAB_NAMES) do
	local tb = Instance.new("TextButton")
	tb.Size = UDim2.new(1 / #TAB_NAMES, -3, 1, 0)
	tb.Position = UDim2.new((idx - 1) / #TAB_NAMES, (idx - 1) * 2, 0, 0)
	tb.BorderSizePixel = 0
	tb.Font = Enum.Font.GothamBold
	tb.TextSize = 11
	tb.TextColor3 = Color3.fromRGB(240, 246, 255)
	tb.Text = name
	tb.Parent = TabBar
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 5)
	c.Parent = tb
	TabBtns[name] = tb

	local page = Instance.new("ScrollingFrame")
	page.Size = UDim2.new(1, -16, 1, -86)
	page.Position = UDim2.fromOffset(8, 60)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.ScrollBarThickness = 3
	page.Visible = (idx == 1)
	page.Parent = Menu
	Pages[name] = page

	track(tb.MouseButton1Click:Connect(function()
		showTab(name)
	end))
end
showTab("Combat")

local refreshFns = {}
local function refreshAllButtons()
	for _, fn in ipairs(refreshFns) do
		fn()
	end
end

local function addToggleBtn(parent, y, key, label, activeColor, onChange)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 25)
	btn.Position = UDim2.fromOffset(0, y)
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 11
	btn.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 5)
	c.Parent = btn

	local onCol = activeColor or Color3.fromRGB(46, 125, 195)
	local function refresh()
		local on = State[key]
		btn.BackgroundColor3 = on and onCol or Color3.fromRGB(34, 38, 50)
		btn.TextColor3 = Color3.fromRGB(242, 246, 255)
		btn.Text = string.format("%s: %s", label, on and "ON" or "OFF")
	end
	table.insert(refreshFns, refresh)
	refresh()
	track(btn.MouseButton1Click:Connect(function()
		State[key] = not State[key]
		if onChange then
			onChange(State[key])
		end
		refresh()
		saveSettings(true)
	end))
	return btn
end

-- PAGE 1: COMBAT
local redOn = Color3.fromRGB(185, 48, 48)
addToggleBtn(Pages.Combat, 0, "ShowZones", "Hitbox Zones [F6]", redOn)
addToggleBtn(Pages.Combat, 29, "AutoBlock", "Auto Parry [F7]", redOn, function(on)
	if on then
		State.AutoDodgeUnblockable = true
	end
end)
addToggleBtn(Pages.Combat, 58, "AutoDodgeFallback", "Dodge Fallback", redOn)
addToggleBtn(Pages.Combat, 87, "AutoClash", "Auto Clash QTE [F8]", redOn, function(on)
	if not on then State.ClashArcs = nil end
end)
addToggleBtn(Pages.Combat, 116, "AutoClashSkill", "Skill Clash [F9]", redOn)
addToggleBtn(Pages.Combat, 145, "VulnerableESP", "Vulnerable ESP", Color3.fromRGB(42, 155, 86))
addToggleBtn(Pages.Combat, 174, "PostureESP", "Posture Break ESP", Color3.fromRGB(210, 150, 35))

local SlotBtn = Instance.new("TextButton")
SlotBtn.Size = UDim2.new(1, 0, 0, 25)
SlotBtn.Position = UDim2.fromOffset(0, 203)
SlotBtn.BackgroundColor3 = Color3.fromRGB(46, 54, 76)
SlotBtn.BorderSizePixel = 0
SlotBtn.Font = Enum.Font.GothamSemibold
SlotBtn.TextSize = 11
SlotBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
SlotBtn.Text = "Clash Skill Slot: " .. tostring(CONFIG.ClashSkillSlot)
SlotBtn.Parent = Pages.Combat
local SlotC = Instance.new("UICorner")
SlotC.CornerRadius = UDim.new(0, 5)
SlotC.Parent = SlotBtn
track(SlotBtn.MouseButton1Click:Connect(function()
	CONFIG.ClashSkillSlot = CONFIG.ClashSkillSlot >= 6 and 2 or (CONFIG.ClashSkillSlot + 1)
	SlotBtn.Text = "Clash Skill Slot: " .. tostring(CONFIG.ClashSkillSlot)
end))
addToggleBtn(Pages.Combat, 232, "AutoSkillParry", "Auto Skill Parry", Color3.fromRGB(165, 75, 215))
addToggleBtn(Pages.Combat, 261, "AutoDodgeUnblockable", "Auto Dodge Unblockable", Color3.fromRGB(210, 125, 40))
addToggleBtn(Pages.Combat, 290, "IdlePowerSave", "Idle Power Save (3m)", Color3.fromRGB(70, 125, 175), function(on)
	State.LastUserInputAt = os.clock()
	if not on and State.IdleSleeping then
		State.IdleSleeping = false
		State.LastOverlayAt = 0
	end
end)
local restoreNoclippedWorldParts
addToggleBtn(Pages.Combat, 319, "NaturalSafeguards", "Natural Safeguards (Safe)", Color3.fromRGB(42, 155, 105))
addToggleBtn(Pages.Combat, 348, "SafeNoclip", "Safe Noclip [F5]", Color3.fromRGB(65, 145, 225), function(on)
	if not on and restoreNoclippedWorldParts then
		restoreNoclippedWorldParts()
	end
	refreshAllButtons()
end)
addToggleBtn(Pages.Combat, 377, "AutoAttack", "Smart Auto M1 (Pauses on Threat)", Color3.fromRGB(220, 95, 45))
addToggleBtn(Pages.Combat, 406, "IgnorePlayerParry", "Disable Player Parry", Color3.fromRGB(165, 90, 50))

-- PAGE 2: PROGRESSION
local SearchBox = Instance.new("TextBox")
SearchBox.Size = UDim2.new(1, -30, 0, 24)
SearchBox.Position = UDim2.fromOffset(0, 0)
SearchBox.BackgroundColor3 = Color3.fromRGB(26, 30, 40)
SearchBox.BorderSizePixel = 0
SearchBox.Font = Enum.Font.Gotham
SearchBox.TextSize = 11
SearchBox.TextColor3 = Color3.fromRGB(240, 246, 255)
SearchBox.PlaceholderColor3 = Color3.fromRGB(130, 140, 160)
SearchBox.PlaceholderText = "Filter ores (e.g. iron, gold)..."
SearchBox.Text = ""
SearchBox.ClearTextOnFocus = false
SearchBox.TextXAlignment = Enum.TextXAlignment.Left
SearchBox.Parent = Pages.Progress
local SC = Instance.new("UICorner")
SC.CornerRadius = UDim.new(0, 5)
SC.Parent = SearchBox
local SP = Instance.new("UIPadding")
SP.PaddingLeft = UDim.new(0, 6)
SP.Parent = SearchBox

local ClearBtn = Instance.new("TextButton")
ClearBtn.Size = UDim2.fromOffset(26, 24)
ClearBtn.Position = UDim2.new(1, -26, 0, 0)
ClearBtn.BackgroundColor3 = Color3.fromRGB(54, 40, 46)
ClearBtn.BorderSizePixel = 0
ClearBtn.Font = Enum.Font.GothamBold
ClearBtn.TextSize = 11
ClearBtn.TextColor3 = Color3.fromRGB(255, 190, 190)
ClearBtn.Text = "X"
ClearBtn.Parent = Pages.Progress
local CC = Instance.new("UICorner")
CC.CornerRadius = UDim.new(0, 5)
CC.Parent = ClearBtn
track(SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
	State.OreFilter = SearchBox.Text or ""
	State.LastOverlayAt = 0
end))
track(SearchBox.FocusLost:Connect(function()
	State.OreFilter = SearchBox.Text or ""
	State.LastOverlayAt = 0
end))
track(ClearBtn.MouseButton1Click:Connect(function()
	SearchBox.Text = ""
	State.OreFilter = ""
	State.LastOverlayAt = 0
end))

local clearBillboardsByKind
addToggleBtn(Pages.Progress, 29, "OreESP", "Ore ESP", nil, function(on)
	State.LastOverlayAt = 0
	if not on and not State.AllNodesESP then
		clearBillboardsByKind("Node")
	end
end)
addToggleBtn(Pages.Progress, 58, "AllNodesESP", "All Gather Nodes ESP", nil, function(on)
	State.LastOverlayAt = 0
	if not on and not State.OreESP then
		clearBillboardsByKind("Node")
	end
end)
local clearMerchantHighlights
addToggleBtn(Pages.Progress, 87, "MobESP", "Mob / Boss ESP", nil, function(on)
	State.LastOverlayAt = 0
	if not on and not State.PostureESP then
		clearBillboardsByKind("Mob")
	end
end)
addToggleBtn(Pages.Progress, 116, "MerchantESP", "Merchant ESP", Color3.fromRGB(35, 165, 185), function(on)
	State.LastOverlayAt = 0
	if not on then
		clearBillboardsByKind("Merchant")
		clearMerchantHighlights()
	end
end)
addToggleBtn(Pages.Progress, 145, "AutoGather", "Auto Gather Strike")
addToggleBtn(Pages.Progress, 174, "AutoStartGather", "Auto Start Nearby Ore")
State._setAutoFish = function(on)
	State.AutoFish = on == true
	cancelPending("AutoFishRecast")
	cancelPending("AutoFishLandGuard")
	cancelPending("AutoFishLandRetry")
	State.FishPhase = "idle"
	State.FishCastConfirmed = false
	State.LastFishCastAt = 0
	State.LastFishDoneAt = 0
	State.LastReelT = nil
	if State.AutoFish then
		State.FishPanic = true
		State.FishPanicHop = true
		State.AutoHop4H = true
		if not State.FishHopBudgetSec or State.FishHopBudgetSec < 1800 then
			State.FishHopBudgetSec = math.random(2100, 2880)
		end
		State.AutoFishResumeAt = 0
		refreshAllButtons()
		resolveFishStateTbl(false)
		State._ensureSwordSheathed(true)
		tryEquipFishingRod(true)
	else
		State.FishPanic = false
		State.FishPanicHop = false
		State.FishPanicActive = false
		State.FishPanicWantHop = false
		State.FishPanicClearSince = 0
		setReelMouse(false)
		refreshAllButtons()
	end
	saveSettings(true)
end

addToggleBtn(Pages.Progress, 203, "AutoFish", "Auto Fish (Perfect) [F]", nil, function(on)
	State._setAutoFish(on)
end)
addToggleBtn(Pages.Progress, 232, "KillAura", "Kill Aura (PvE Combo)")

local DailyBtn = Instance.new("TextButton")
DailyBtn.Size = UDim2.new(1, 0, 0, 25)
DailyBtn.Position = UDim2.fromOffset(0, 261)
DailyBtn.BackgroundColor3 = Color3.fromRGB(50, 138, 84)
DailyBtn.BorderSizePixel = 0
DailyBtn.Font = Enum.Font.GothamBold
DailyBtn.TextSize = 11
DailyBtn.TextColor3 = Color3.fromRGB(245, 250, 255)
DailyBtn.Text = "Claim Daily Rewards"
DailyBtn.Parent = Pages.Progress
local DC = Instance.new("UICorner")
DC.CornerRadius = UDim.new(0, 5)
DC.Parent = DailyBtn
track(DailyBtn.MouseButton1Click:Connect(function()
	if not DailyRequest then return end
	DailyRequest:FireServer("Streak")
	for i = 1, 7 do
		DailyRequest:FireServer("Take", i)
		DailyRequest:FireServer("Claim", i)
	end
end))

restoreNoclippedWorldParts = function()
	for part in pairs(State.NoclippedWorldParts) do
		if typeof(part) == "Instance" and part.Parent then
			pcall(function()
				part.CanCollide = true
			end)
		end
		State.NoclippedWorldParts[part] = nil
	end
end

addToggleBtn(Pages.Progress, 290, "AntiAFK", "Safe Anti-AFK", Color3.fromRGB(45, 145, 95))
local clearBagHighlights
addToggleBtn(Pages.Progress, 319, "BagESP", "Player Bag ESP", Color3.fromRGB(220, 170, 45), function(on)
	State.LastOverlayAt = 0
	if not on then
		clearBillboardsByKind("Bag")
		clearBagHighlights()
	end
end)
addToggleBtn(Pages.Progress, 348, "SafeNoclip", "Safe Noclip [F5]", Color3.fromRGB(65, 145, 225), function(on)
	if not on then
		restoreNoclippedWorldParts()
	end
	refreshAllButtons()
end)

local SpeedBtn = Instance.new("TextButton")
SpeedBtn.Size = UDim2.new(1, 0, 0, 24)
SpeedBtn.Position = UDim2.fromOffset(0, 377)
SpeedBtn.BorderSizePixel = 0
SpeedBtn.Font = Enum.Font.GothamSemibold
SpeedBtn.TextSize = 11
SpeedBtn.TextColor3 = Color3.fromRGB(232, 238, 248)
SpeedBtn.Parent = Pages.Progress
local SpC = Instance.new("UICorner")
SpC.CornerRadius = UDim.new(0, 5)
SpC.Parent = SpeedBtn
local function refreshSpeedBtn()
	local m = State.SafeSpeedMult or 1.0
	if m <= 1.01 then
		SpeedBtn.BackgroundColor3 = Color3.fromRGB(40, 44, 56)
		SpeedBtn.Text = "Safe Speed: 1.0x (OFF)"
	else
		SpeedBtn.BackgroundColor3 = Color3.fromRGB(45, 150, 125)
		SpeedBtn.Text = string.format("Safe Speed: %.1fx", m)
	end
end
refreshSpeedBtn()
table.insert(refreshFns, refreshSpeedBtn)
track(SpeedBtn.MouseButton1Click:Connect(function()
	local cur = State.SafeSpeedMult or 1.0
	local nxt = math.round((cur + 0.1) * 10) / 10
	if nxt > 1.5 then
		nxt = 1.0
	end
	State.SafeSpeedMult = nxt
	refreshSpeedBtn()
	saveSettings()
end))

-- Ore ESP Range Slider (100 - 2500 studs, step 50)
local OreRangeFrame = Instance.new("Frame")
OreRangeFrame.Size = UDim2.new(1, 0, 0, 34)
OreRangeFrame.Position = UDim2.fromOffset(0, 407)
OreRangeFrame.BackgroundColor3 = Color3.fromRGB(28, 32, 42)
OreRangeFrame.BorderSizePixel = 0
OreRangeFrame.Parent = Pages.Progress
local ORFCorner = Instance.new("UICorner")
ORFCorner.CornerRadius = UDim.new(0, 5)
ORFCorner.Parent = OreRangeFrame

local OreRangeLbl = Instance.new("TextLabel")
OreRangeLbl.Size = UDim2.new(1, -12, 0, 14)
OreRangeLbl.Position = UDim2.fromOffset(6, 2)
OreRangeLbl.BackgroundTransparency = 1
OreRangeLbl.Font = Enum.Font.GothamSemibold
OreRangeLbl.TextSize = 11
OreRangeLbl.TextColor3 = Color3.fromRGB(232, 238, 248)
OreRangeLbl.TextXAlignment = Enum.TextXAlignment.Left
OreRangeLbl.Parent = OreRangeFrame

local OreSliderTrack = Instance.new("Frame")
OreSliderTrack.Size = UDim2.new(1, -14, 0, 8)
OreSliderTrack.Position = UDim2.fromOffset(7, 20)
OreSliderTrack.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
OreSliderTrack.BorderSizePixel = 0
OreSliderTrack.Parent = OreRangeFrame
local OSTCorner = Instance.new("UICorner")
OSTCorner.CornerRadius = UDim.new(0, 4)
OSTCorner.Parent = OreSliderTrack

local OreSliderFill = Instance.new("Frame")
OreSliderFill.Size = UDim2.fromScale(0, 1)
OreSliderFill.BackgroundColor3 = Color3.fromRGB(55, 145, 225)
OreSliderFill.BorderSizePixel = 0
OreSliderFill.Parent = OreSliderTrack
local OSFCorner = Instance.new("UICorner")
OSFCorner.CornerRadius = UDim.new(0, 4)
OSFCorner.Parent = OreSliderFill

local OreSliderKnob = Instance.new("Frame")
OreSliderKnob.Size = UDim2.fromOffset(12, 12)
OreSliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
OreSliderKnob.Position = UDim2.fromScale(0, 0.5)
OreSliderKnob.BackgroundColor3 = Color3.fromRGB(235, 242, 255)
OreSliderKnob.BorderSizePixel = 0
OreSliderKnob.Parent = OreSliderTrack
local OSKCorner = Instance.new("UICorner")
OSKCorner.CornerRadius = UDim.new(1, 0)
OSKCorner.Parent = OreSliderKnob

local ORE_MIN_RANGE, ORE_MAX_RANGE, ORE_STEP_RANGE = 100, 2500, 50
local function applyOreRange(val)
	local clamped = math.clamp(math.round(val / ORE_STEP_RANGE) * ORE_STEP_RANGE, ORE_MIN_RANGE, ORE_MAX_RANGE)
	CONFIG.OreESPRange = clamped
	local alpha = (clamped - ORE_MIN_RANGE) / (ORE_MAX_RANGE - ORE_MIN_RANGE)
	OreSliderFill.Size = UDim2.fromScale(alpha, 1)
	OreSliderKnob.Position = UDim2.fromScale(alpha, 0.5)
	OreRangeLbl.Text = string.format("Ore ESP Range: %d studs", clamped)
	for _, b in pairs(State.Billboards) do
		if b.kind == "Node" and b.gui then
			b.gui.MaxDistance = clamped
		end
	end
	State.LastOverlayAt = 0
	saveSettings()
end
applyOreRange(CONFIG.OreESPRange)
table.insert(refreshFns, function()
	applyOreRange(CONFIG.OreESPRange)
end)

local draggingOreSlider = false
local function updateOreSliderFromX(absX)
	local width = OreSliderTrack.AbsoluteSize.X
	if width <= 0 then return end
	local alpha = math.clamp((absX - OreSliderTrack.AbsolutePosition.X) / width, 0, 1)
	applyOreRange(ORE_MIN_RANGE + alpha * (ORE_MAX_RANGE - ORE_MIN_RANGE))
end

track(OreSliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		draggingOreSlider = true
		Menu.Draggable = false
		updateOreSliderFromX(input.Position.X)
	end
end))
track(UserInputService.InputChanged:Connect(function(input)
	if draggingOreSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		updateOreSliderFromX(input.Position.X)
	end
end))
track(UserInputService.InputEnded:Connect(function(input)
	if draggingOreSlider and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		draggingOreSlider = false
		Menu.Draggable = true
	end
end))

local function clearRedPlayerHighlights()
	for m, hl in pairs(State.RedPlayerHighlights) do
		State.RedPlayerHighlights[m] = nil
		pcall(function() hl:Destroy() end)
	end
end

local function setRedPlayerHighlight(model)
	local hl = State.RedPlayerHighlights[model]
	if hl and hl.Parent then
		if hl.Adornee ~= model then hl.Adornee = model end
		return
	end
	hl = Instance.new("Highlight")
	hl.Name = randomTag()
	hl.Adornee = model
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.FillColor = Color3.fromRGB(255, 45, 45)
	hl.FillTransparency = 0.65
	hl.OutlineColor = Color3.fromRGB(255, 110, 110)
	hl.OutlineTransparency = 0.05
	pcall(function() hl.Parent = PreviewFolder end)
	State.RedPlayerHighlights[model] = hl
end

addToggleBtn(Pages.Progress, 447, "PlayerESP", "Player ESP", Color3.fromRGB(145, 95, 225), function(on)
	State.LastOverlayAt = 0
	if not on then
		clearBillboardsByKind("Player")
		clearRedPlayerHighlights()
	end
end)
local function applyFullbright(on)
	if on then
		if not State.FullbrightBackup then
			State.FullbrightBackup = {
				Brightness = Lighting.Brightness,
				ClockTime = Lighting.ClockTime,
				GlobalShadows = Lighting.GlobalShadows,
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
			}
		end
		if Lighting.Brightness ~= 2 then
			pcall(function() Lighting.Brightness = 2 end)
		end
		if Lighting.ClockTime ~= 14 then
			pcall(function() Lighting.ClockTime = 14 end)
		end
		if Lighting.GlobalShadows ~= false then
			pcall(function() Lighting.GlobalShadows = false end)
		end
		if Lighting.Ambient ~= Color3.fromRGB(200, 200, 200) then
			pcall(function() Lighting.Ambient = Color3.fromRGB(200, 200, 200) end)
		end
		if Lighting.OutdoorAmbient ~= Color3.fromRGB(200, 200, 200) then
			pcall(function() Lighting.OutdoorAmbient = Color3.fromRGB(200, 200, 200) end)
		end
	elseif State.FullbrightBackup then
		local bk = State.FullbrightBackup
		State.FullbrightBackup = nil
		pcall(function()
			Lighting.Brightness = bk.Brightness
			Lighting.ClockTime = bk.ClockTime
			Lighting.GlobalShadows = bk.GlobalShadows
			Lighting.Ambient = bk.Ambient
			Lighting.OutdoorAmbient = bk.OutdoorAmbient
		end)
	end
end

addToggleBtn(Pages.Progress, 476, "Fullbright", "Fullbright", Color3.fromRGB(235, 195, 70), function(on)
	applyFullbright(on)
end)

addToggleBtn(Pages.Progress, 534, "FishPanic", "Auto-Panic (On Player)", Color3.fromRGB(220, 75, 75), function(on)
	if not on then
		State.FishPanicActive = false
		State.FishPanicWantHop = false
		State.FishPanicClearSince = 0
	end
end)
addToggleBtn(Pages.Progress, 563, "FishPanicHop", "Panic: Auto Server Hop", Color3.fromRGB(205, 110, 55))
do
	local panicRanges = { 80, 100, 120, 140, 180, 220, 300 }
	local PanicRangeBtn = Instance.new("TextButton")
	PanicRangeBtn.Size = UDim2.new(1, 0, 0, 25)
	PanicRangeBtn.Position = UDim2.fromOffset(0, 592)
	PanicRangeBtn.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
	PanicRangeBtn.Font = Enum.Font.GothamSemibold
	PanicRangeBtn.TextSize = 11
	PanicRangeBtn.TextColor3 = Color3.fromRGB(235, 240, 248)
	PanicRangeBtn.AutoButtonColor = false
	PanicRangeBtn.BorderSizePixel = 0
	PanicRangeBtn.Parent = Pages.Progress
	local PRC = Instance.new("UICorner")
	PRC.CornerRadius = UDim.new(0, 5)
	PRC.Parent = PanicRangeBtn
	local function refreshPanicRangeBtn()
		PanicRangeBtn.Text = string.format("Panic Range: %dm", State.FishPanicRange or 220)
	end
	refreshPanicRangeBtn()
	table.insert(refreshFns, refreshPanicRangeBtn)
	track(PanicRangeBtn.MouseButton1Click:Connect(function()
		local cur = State.FishPanicRange or 220
		local nxt = panicRanges[1]
		for i, v in ipairs(panicRanges) do
			if v == cur then
				nxt = panicRanges[(i % #panicRanges) + 1]
				break
			end
		end
		State.FishPanicRange = nxt
		refreshPanicRangeBtn()
		saveSettings()
	end))
end
local _runServerHopFn = nil
local TestHopBtn = Instance.new("TextButton")
TestHopBtn.Size = UDim2.new(1, 0, 0, 25)
TestHopBtn.Position = UDim2.fromOffset(0, 621)
TestHopBtn.BackgroundColor3 = Color3.fromRGB(45, 135, 175)
TestHopBtn.Font = Enum.Font.GothamBold
TestHopBtn.TextSize = 11
TestHopBtn.TextColor3 = Color3.fromRGB(245, 250, 255)
TestHopBtn.Text = "Test Server Hop (Random)"
TestHopBtn.AutoButtonColor = false
TestHopBtn.BorderSizePixel = 0
TestHopBtn.Parent = Pages.Progress
local THC = Instance.new("UICorner")
THC.CornerRadius = UDim.new(0, 5)
THC.Parent = TestHopBtn
track(TestHopBtn.MouseButton1Click:Connect(function()
	if _runServerHopFn then
		_runServerHopFn("random", TestHopBtn, "Test Server Hop (Random)")
	end
end))
do
	local ReelModeBtn = Instance.new("TextButton")
	ReelModeBtn.Size = UDim2.new(1, 0, 0, 25)
	ReelModeBtn.Position = UDim2.fromOffset(0, 650)
	ReelModeBtn.BackgroundColor3 = Color3.fromRGB(42, 128, 165)
	ReelModeBtn.Font = Enum.Font.GothamSemibold
	ReelModeBtn.TextSize = 11
	ReelModeBtn.TextColor3 = Color3.fromRGB(242, 246, 255)
	ReelModeBtn.AutoButtonColor = false
	ReelModeBtn.BorderSizePixel = 0
	ReelModeBtn.Parent = Pages.Progress
	local RMC = Instance.new("UICorner")
	RMC.CornerRadius = UDim.new(0, 5)
	RMC.Parent = ReelModeBtn
	local function refreshReelModeBtn()
		if State.FishReelMode ~= "Auto" and State.FishReelMode ~= "Safe 1x" then
			State.FishReelMode = "Auto"
		end
		if State.FishReelMode == "Safe 1x" then
			ReelModeBtn.BackgroundColor3 = Color3.fromRGB(52, 58, 74)
			ReelModeBtn.Text = "Fish Reel: Safe 1x (Vanilla)"
		else
			ReelModeBtn.BackgroundColor3 = Color3.fromRGB(42, 128, 165)
			ReelModeBtn.Text = "Fish Reel: Auto (70% fight)"
		end
	end
	refreshReelModeBtn()
	table.insert(refreshFns, refreshReelModeBtn)
	track(ReelModeBtn.MouseButton1Click:Connect(function()
		State.FishReelMode = (State.FishReelMode == "Safe 1x") and "Auto" or "Safe 1x"
		refreshReelModeBtn()
		saveSettings(true)
	end))
end

local function applyDisableRendering(on)
	pcall(function()
		RunService:Set3dRenderingEnabled(not on)
	end)
end

addToggleBtn(Pages.Progress, 679, "DisableRendering", "Disable 3D Rendering (Save GPU)", Color3.fromRGB(130, 85, 200), function(on)
	applyDisableRendering(on)
end)
if State.DisableRendering then
	applyDisableRendering(true)
end
if State.Fullbright then applyFullbright(true) end

do
	local speedRayParams = RaycastParams.new()
	speedRayParams.FilterType = Enum.RaycastFilterType.Exclude
	speedRayParams.IgnoreWater = true
	track(RunService.Heartbeat:Connect(function(dt)
		if State.Destroyed then
			return
		end
		local mult = State.SafeSpeedMult or 1.0
		if mult <= 1.01 then
			return
		end
		if LocalPlayer:GetAttribute("InWorld") ~= true or LocalPlayer:GetAttribute("Riding") ~= nil or LocalPlayer:GetAttribute("Flying") == true or LocalPlayer:GetAttribute("Creating") == true or LocalPlayer:GetAttribute("Forging") == true then
			return
		end
		local char = LocalPlayer.Character
		local myHRP = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not myHRP or not hum or hum.Health <= 0 or hum.PlatformStand or hum.Sit then
			return
		end
		if char:GetAttribute("Ragdolled") == true or char:GetAttribute("CutsceneHold") == true or char:GetAttribute("Flying") == true then
			return
		end
		local tpUntil = char:GetAttribute("TeleportChargeUntil")
		if typeof(tpUntil) == "number" and Workspace:GetServerTimeNow() < tpUntil then
			return
		end
		local moveDir = hum.MoveDirection
		local flatDir = Vector3.new(moveDir.X, 0, moveDir.Z)
		if flatDir.Magnitude < 0.05 then
			return
		end
		flatDir = flatDir.Unit
		local legalTop = 24.5
		if MoveSpeed and typeof(MoveSpeed.top) == "function" then
			local wsOverride = LocalPlayer:GetAttribute("WalkSpeedOverride")
			local spSvc = game:GetService("StarterPlayer")
			local baseWS = (typeof(wsOverride) == "number" and wsOverride > 0) and wsOverride or spSvc.CharacterWalkSpeed
			local gearSpd = LocalPlayer:GetAttribute("GearSpeed")
			local memSpd = LocalPlayer:GetAttribute("MemTravelSpeed")
			local rebSpd = LocalPlayer:GetAttribute("ReboundSpeed")
			local bonus = (typeof(gearSpd) == "number" and gearSpd or 0) + (typeof(memSpd) == "number" and memSpd or 0) + (typeof(rebSpd) == "number" and rebSpd or 0)
			local okTop, topVal = pcall(MoveSpeed.top, baseWS, bonus, LocalPlayer:GetAttribute("Race"), false)
			if okTop and typeof(topVal) == "number" and topVal > 0 then
				legalTop = topVal * 0.96
			end
		end
		local desiredTotal = math.min(hum.WalkSpeed * mult, legalTop)
		local extraSpeed = math.max(0, desiredTotal - hum.WalkSpeed)
		if extraSpeed <= 0.1 then
			return
		end
		local extra = math.clamp(extraSpeed * math.min(dt, 0.05), 0, 1.0)
		if extra <= 0.001 then
			return
		end
		if not State.SafeNoclip then
			speedRayParams.FilterDescendantsInstances = { char, RenderHost }
			local hit = Workspace:Raycast(myHRP.Position, flatDir * (extra + 1.4), speedRayParams)
			if hit and hit.Instance and hit.Instance.CanCollide then
				return
			end
		end
		myHRP.CFrame = myHRP.CFrame + (flatDir * extra)
	end))
end

do
	local noclipOverlap = OverlapParams.new()
	noclipOverlap.FilterType = Enum.RaycastFilterType.Exclude
	local floorRayParams = RaycastParams.new()
	floorRayParams.FilterType = Enum.RaycastFilterType.Exclude
	floorRayParams.IgnoreWater = true

	local function isEntityPart(part)
		local cur = part.Parent
		while cur and cur ~= Workspace do
			if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then
				return true
			end
			local n = cur.Name
			if n == "ClientMobs" or n == "ClientVillagers" or n == "ClientFamiliars" or n == "Mobs" or n == "Fighters" or n == "NPCs" then
				return true
			end
			cur = cur.Parent
		end
		return false
	end

	track(RunService.Stepped:Connect(function()
		if State.Destroyed then
			return
		end
		if not State.SafeNoclip then
			if next(State.NoclippedWorldParts) ~= nil then
				restoreNoclippedWorldParts()
			end
			return
		end
		local char = LocalPlayer.Character
		local myHRP = char and char:FindFirstChild("HumanoidRootPart")
		if not myHRP then
			restoreNoclippedWorldParts()
			return
		end
		local excl = { char, RenderHost }
		noclipOverlap.FilterDescendantsInstances = excl
		floorRayParams.FilterDescendantsInstances = excl

		local floorHit = Workspace:Raycast(myHRP.Position, Vector3.new(0, -6.5, 0), floorRayParams)
		local floorHit2 = Workspace:Raycast(myHRP.Position + myHRP.CFrame.LookVector * 1.4, Vector3.new(0, -6.5, 0), floorRayParams)
		local floorPart1 = floorHit and floorHit.Instance or nil
		local floorPart2 = floorHit2 and floorHit2.Instance or nil
		local minObstacleTopY = myHRP.Position.Y - 1.35

		local boxCF = myHRP.CFrame * CFrame.new(0, 0.75, 0)
		local boxSz = Vector3.new(5.4, 3.9, 5.4)
		local parts = Workspace:GetPartBoundsInBox(boxCF, boxSz, noclipOverlap)
		local keepThisFrame = {}
		for _, part in ipairs(parts) do
			if part ~= floorPart1 and part ~= floorPart2 and part:IsA("BasePart") and not part:IsA("Terrain") then
				if (part.CanCollide or State.NoclippedWorldParts[part]) and not isEntityPart(part) then
					local halfExtentY = (math.abs(part.CFrame.RightVector.Y) * part.Size.X + math.abs(part.CFrame.UpVector.Y) * part.Size.Y + math.abs(part.CFrame.LookVector.Y) * part.Size.Z) * 0.5
					local worldTopY = part.Position.Y + halfExtentY
					if worldTopY > minObstacleTopY then
						keepThisFrame[part] = true
						if part.CanCollide then
							State.NoclippedWorldParts[part] = true
							part.CanCollide = false
						end
					end
				end
			end
		end
		for part in pairs(State.NoclippedWorldParts) do
			if not keepThisFrame[part] then
				if typeof(part) == "Instance" and part.Parent then
					pcall(function()
						part.CanCollide = true
					end)
				end
				State.NoclippedWorldParts[part] = nil
			end
		end
	end))
end

do
	local VirtualUser = game:GetService("VirtualUser")
	track(LocalPlayer.Idled:Connect(function()
		if State.Destroyed or not State.AntiAFK then return end
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
	end))
	task.spawn(function()
		while not State.Destroyed do
			task.wait(540)
			if State.Destroyed then break end
			if State.AntiAFK then
				pcall(function()
					VirtualUser:CaptureController()
					VirtualUser:ClickButton2(Vector2.new())
				end)
			end
		end
	end)
end

-- PAGE 3: MAP & STAFF WATCH
local MinimapFrame = Instance.new("Frame")
MinimapFrame.Size = UDim2.fromOffset(CONFIG.MapSize + 14, CONFIG.MapSize + 44)
MinimapFrame.Position = UDim2.new(1, -(CONFIG.MapSize + 28), 0, 14)
MinimapFrame.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
MinimapFrame.BorderSizePixel = 0
MinimapFrame.Active = true
MinimapFrame.Draggable = true
MinimapFrame.Visible = State.ShowMinimap
MinimapFrame.Parent = ScreenGui
local MFC = Instance.new("UICorner")
MFC.CornerRadius = UDim.new(0, 8)
MFC.Parent = MinimapFrame
local MFS = Instance.new("UIStroke")
MFS.Color = Color3.fromRGB(65, 130, 210)
MFS.Thickness = 1.2
MFS.Parent = MinimapFrame

local MapHeader = Instance.new("TextLabel")
MapHeader.Size = UDim2.new(1, -14, 0, 20)
MapHeader.Position = UDim2.fromOffset(7, 3)
MapHeader.BackgroundTransparency = 1
MapHeader.Font = Enum.Font.GothamBold
MapHeader.TextSize = 11
MapHeader.TextColor3 = Color3.fromRGB(235, 242, 255)
MapHeader.TextXAlignment = Enum.TextXAlignment.Left
MapHeader.TextTruncate = Enum.TextTruncate.AtEnd
MapHeader.Text = "Minimap [Home]"
MapHeader.Parent = MinimapFrame

local Canvas = Instance.new("Frame")
Canvas.Size = UDim2.fromOffset(CONFIG.MapSize, CONFIG.MapSize)
Canvas.Position = UDim2.fromOffset(7, 23)
Canvas.BackgroundColor3 = Color3.fromRGB(16, 22, 30)
Canvas.BorderSizePixel = 0
Canvas.ClipsDescendants = true
Canvas.Parent = MinimapFrame
local CanvasC = Instance.new("UICorner")
CanvasC.CornerRadius = UDim.new(0, 6)
CanvasC.Parent = Canvas

-- Real live-scrolling WorldMaps floor image
local CurrentWorldMap = nil
if WorldMaps and typeof(WorldMaps.list) == "table" then
	local floorAttr = LocalPlayer:GetAttribute("Floor")
	local targetFloor = (typeof(floorAttr) == "number") and floorAttr or 1
	for _, entry in ipairs(WorldMaps.list) do
		if entry.floor == targetFloor then
			CurrentWorldMap = entry
			break
		end
	end
	CurrentWorldMap = CurrentWorldMap or WorldMaps.list[1]
end

local MapImage = Instance.new("ImageLabel")
MapImage.Name = "WorldMapImage"
MapImage.Size = UDim2.fromScale(1, 1)
MapImage.Position = UDim2.fromScale(0, 0)
MapImage.BackgroundTransparency = 1
MapImage.ScaleType = Enum.ScaleType.Stretch
MapImage.ZIndex = 1
MapImage.Visible = (CurrentWorldMap ~= nil)
if CurrentWorldMap then
	MapImage.Image = CurrentWorldMap.image or ""
	if CurrentWorldMap.flip then
		MapImage.Rotation = 180
	end
end
MapImage.Parent = Canvas

-- Center player marker (pure Frame, zero TextLabel glyph re-rasterization on camera turn)
local SelfDot = Instance.new("Frame")
SelfDot.Size = UDim2.fromOffset(8, 8)
SelfDot.Position = UDim2.fromScale(0.5, 0.5)
SelfDot.AnchorPoint = Vector2.new(0.5, 0.5)
SelfDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
SelfDot.BorderSizePixel = 0
SelfDot.ZIndex = 10
SelfDot.Parent = Canvas
local SDC = Instance.new("UICorner")
SDC.CornerRadius = UDim.new(1, 0)
SDC.Parent = SelfDot

local SelfHeading = Instance.new("Frame")
SelfHeading.Size = UDim2.fromOffset(3, 10)
SelfHeading.Position = UDim2.fromScale(0.5, 0.5)
SelfHeading.AnchorPoint = Vector2.new(0.5, 1)
SelfHeading.BackgroundColor3 = Color3.fromRGB(255, 235, 95)
SelfHeading.BorderSizePixel = 0
SelfHeading.ZIndex = 9
SelfHeading.Parent = SelfDot

local CARDINALS = {}
for _, info in ipairs({
	{ label = "N", dx = 0, dz = -1, color = Color3.fromRGB(255, 95, 95) },
	{ label = "E", dx = 1, dz = 0, color = Color3.fromRGB(165, 175, 195) },
	{ label = "S", dx = 0, dz = 1, color = Color3.fromRGB(165, 175, 195) },
	{ label = "W", dx = -1, dz = 0, color = Color3.fromRGB(165, 175, 195) },
}) do
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromOffset(14, 14)
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 10
	lbl.TextColor3 = info.color
	lbl.Text = info.label
	lbl.ZIndex = 9
	lbl.Parent = Canvas
	table.insert(CARDINALS, { lbl = lbl, dx = info.dx, dz = info.dz })
end

local MapCoords = Instance.new("TextLabel")
MapCoords.Size = UDim2.new(1, -14, 0, 16)
MapCoords.Position = UDim2.fromOffset(7, CONFIG.MapSize + 25)
MapCoords.BackgroundTransparency = 1
MapCoords.Font = Enum.Font.Code
MapCoords.TextSize = 10
MapCoords.TextColor3 = Color3.fromRGB(175, 185, 205)
MapCoords.TextXAlignment = Enum.TextXAlignment.Left
MapCoords.Text = "X:0 Z:0 (240m)"
MapCoords.Parent = MinimapFrame

addToggleBtn(Pages.Map, 0, "ShowMinimap", "Show Minimap [Home]", nil, function(on)
	MinimapFrame.Visible = on
end)
addToggleBtn(Pages.Map, 29, "MapLandmarks", "Map: Area Landmarks", Color3.fromRGB(48, 145, 92))
addToggleBtn(Pages.Map, 58, "MapPlayers", "Map: Players")
addToggleBtn(Pages.Map, 87, "MapMobs", "Map: Mobs / Bosses")
addToggleBtn(Pages.Map, 116, "MapRotate", "Map: Rotate w/ Camera")

local ZoomBtn = Instance.new("TextButton")
ZoomBtn.Size = UDim2.new(1, 0, 0, 25)
ZoomBtn.Position = UDim2.fromOffset(0, 145)
ZoomBtn.BackgroundColor3 = Color3.fromRGB(46, 54, 76)
ZoomBtn.BorderSizePixel = 0
ZoomBtn.Font = Enum.Font.GothamSemibold
ZoomBtn.TextSize = 11
ZoomBtn.TextColor3 = Color3.fromRGB(235, 242, 255)
ZoomBtn.Text = "Map Zoom: " .. tostring(CONFIG.ZoomLevels[State.MapZoomIdx]) .. "m"
ZoomBtn.Parent = Pages.Map
local ZC = Instance.new("UICorner")
ZC.CornerRadius = UDim.new(0, 5)
ZC.Parent = ZoomBtn
track(ZoomBtn.MouseButton1Click:Connect(function()
	State.MapZoomIdx = (State.MapZoomIdx % #CONFIG.ZoomLevels) + 1
	ZoomBtn.Text = "Map Zoom: " .. tostring(CONFIG.ZoomLevels[State.MapZoomIdx]) .. "m"
end))

addToggleBtn(Pages.Map, 174, "StaffAutoLeave", "Auto-Hop on Staff", Color3.fromRGB(190, 95, 35))

local ScanStaffBtn = Instance.new("TextButton")
ScanStaffBtn.Size = UDim2.new(1, 0, 0, 25)
ScanStaffBtn.Position = UDim2.fromOffset(0, 203)
ScanStaffBtn.BackgroundColor3 = Color3.fromRGB(52, 138, 86)
ScanStaffBtn.BorderSizePixel = 0
ScanStaffBtn.Font = Enum.Font.GothamBold
ScanStaffBtn.TextSize = 11
ScanStaffBtn.TextColor3 = Color3.fromRGB(245, 252, 248)
ScanStaffBtn.Text = "Check Admins / Mods Now"
ScanStaffBtn.Parent = Pages.Map
local SSC = Instance.new("UICorner")
SSC.CornerRadius = UDim.new(0, 5)
SSC.Parent = ScanStaffBtn

local StaffLbl = Instance.new("TextLabel")
StaffLbl.Size = UDim2.new(1, 0, 0, 28)
StaffLbl.Position = UDim2.fromOffset(0, 232)
StaffLbl.BackgroundTransparency = 1
StaffLbl.Font = Enum.Font.GothamSemibold
StaffLbl.TextSize = 11
StaffLbl.TextColor3 = Color3.fromRGB(95, 225, 145)
StaffLbl.TextXAlignment = Enum.TextXAlignment.Left
StaffLbl.TextYAlignment = Enum.TextYAlignment.Top
StaffLbl.TextWrapped = true
StaffLbl.Text = "Staff Watch: CLEAR"
StaffLbl.Parent = Pages.Map

local BanWatchLbl = Instance.new("TextLabel")
BanWatchLbl.Size = UDim2.new(1, 0, 0, 34)
BanWatchLbl.Position = UDim2.fromOffset(0, 262)
BanWatchLbl.BackgroundTransparency = 1
BanWatchLbl.Font = Enum.Font.GothamSemibold
BanWatchLbl.TextSize = 11
BanWatchLbl.TextColor3 = Color3.fromRGB(95, 225, 145)
BanWatchLbl.TextXAlignment = Enum.TextXAlignment.Left
BanWatchLbl.TextYAlignment = Enum.TextYAlignment.Top
BanWatchLbl.TextWrapped = true
BanWatchLbl.Text = "BanWatch: 0 flags (link_start_banwatch.log)"
BanWatchLbl.Parent = Pages.Map

-- Server Hopper (Lowest Pop + Random on current floor via ServerListRequest)
local HopLowBtn = Instance.new("TextButton")
HopLowBtn.Size = UDim2.new(1, 0, 0, 25)
HopLowBtn.Position = UDim2.fromOffset(0, 300)
HopLowBtn.BackgroundColor3 = Color3.fromRGB(48, 118, 195)
HopLowBtn.BorderSizePixel = 0
HopLowBtn.Font = Enum.Font.GothamBold
HopLowBtn.TextSize = 11
HopLowBtn.TextColor3 = Color3.fromRGB(245, 250, 255)
HopLowBtn.Text = "Server Hop (Lowest Pop)"
HopLowBtn.Parent = Pages.Map
local HLC = Instance.new("UICorner")
HLC.CornerRadius = UDim.new(0, 5)
HLC.Parent = HopLowBtn

local HopRandBtn = Instance.new("TextButton")
HopRandBtn.Size = UDim2.new(1, 0, 0, 25)
HopRandBtn.Position = UDim2.fromOffset(0, 329)
HopRandBtn.BackgroundColor3 = Color3.fromRGB(95, 78, 175)
HopRandBtn.BorderSizePixel = 0
HopRandBtn.Font = Enum.Font.GothamBold
HopRandBtn.TextSize = 11
HopRandBtn.TextColor3 = Color3.fromRGB(245, 250, 255)
HopRandBtn.Text = "Server Hop (Random)"
HopRandBtn.Parent = Pages.Map
local HRC = Instance.new("UICorner")
HRC.CornerRadius = UDim.new(0, 5)
HRC.Parent = HopRandBtn

addToggleBtn(Pages.Map, 358, "AutoHop4H", "Auto-Hop 35-48m (Fishing)", Color3.fromRGB(55, 145, 185))

-- Discord Webhook Alert + Bot Command Listener (!status / !bag / !hop / !fish)
do
local function getHttpRequestFn()
	return (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (typeof(syn) == "table" and typeof(syn.request) == "function" and syn.request)
		or (typeof(fluxus) == "table" and typeof(fluxus.request) == "function" and fluxus.request)
		or (typeof(http) == "table" and typeof(http.request) == "function" and http.request)
		or nil
end

local function collectNearbyPlayersSummary(maxDist)
	local myHRP = getHRP()
	if not myHRP then return "None (no HRP)" end
	local myPos = myHRP.Position
	local found = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer then
			local c = pl.Character
			local pHRP = c and c:FindFirstChild("HumanoidRootPart")
			if pHRP then
				local d = (pHRP.Position - myPos).Magnitude
				if d <= (maxDist or 140) then
					local karma = pl:GetAttribute("Karma") or (c and c:GetAttribute("Karma"))
					local kTag = (karma == "red" and " [RED]") or (karma == "orange" and " [ORG]") or ""
					table.insert(found, { d = d, txt = string.format("%s%s (%.0fm)", pl.Name, kTag, d) })
				end
			end
		end
	end
	if #found == 0 then return "None within " .. tostring(maxDist or 140) .. "m" end
	table.sort(found, function(a, b) return a.d < b.d end)
	local out = {}
	for i = 1, math.min(#found, 5) do
		table.insert(out, found[i].txt)
	end
	return table.concat(out, ", ")
end

local function getCleanBotAuth()
	local raw = typeof(State.DiscordBotToken) == "string" and State.DiscordBotToken:gsub("^%s+", ""):gsub("%s+$", "") or ""
	if raw == "" then return nil end
	if raw:lower():sub(1, 4) == "bot " then
		raw = raw:sub(5):gsub("^%s+", "")
	end
	return raw ~= "" and ("Bot " .. raw) or nil
end

local function getCleanChannelId()
	local cid = typeof(State.DiscordChannelId) == "string" and State.DiscordChannelId:match("(%d+)") or nil
	return (cid and #cid >= 15) and cid or nil
end

local function postDiscordEmbed(embedTbl)
	local reqFn = getHttpRequestFn()
	if not reqFn then return false end
	local auth = getCleanBotAuth()
	local cid = getCleanChannelId()
	if not (auth and cid) then
		return false
	end
	task.spawn(function()
		pcall(reqFn, {
			Url = "https://discord.com/api/v10/channels/" .. cid .. "/messages",
			Method = "POST",
			Headers = {
				["Authorization"] = auth,
				["Content-Type"] = "application/json",
			},
			Body = HttpService:JSONEncode({ embeds = { embedTbl } }),
		})
	end)
	return true
end

local function getServerDisplayInfo()
	local sName = Workspace:GetAttribute("ServerName")
	local sReg = Workspace:GetAttribute("ServerRegion")
	local nameStr = (typeof(sName) == "string" and sName ~= "") and sName or "Aincrad"
	local regStr = (typeof(sReg) == "string" and sReg ~= "") and (" (" .. sReg .. ")") or ""
	local others = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer then
			local c = pl.Character
			local karma = pl:GetAttribute("Karma") or (c and c:GetAttribute("Karma"))
			local kTag = (karma == "red" and " [RED]") or (karma == "orange" and " [ORG]") or ""
			table.insert(others, pl.Name .. kTag)
		end
	end
	local othersStr = (#others == 0) and "None (Solo)"
		or ((#others <= 10) and table.concat(others, ", ") or (table.concat({ unpack(others, 1, 10) }, ", ") .. string.format(" +%d more", #others - 10)))
	return nameStr .. regStr, othersStr
end

local function sendDiscordWebhook(title, desc, colorInt)
	local myHRP = getHRP()
	local posStr = myHRP and string.format("(%.0f, %.0f, %.0f)", myHRP.Position.X, myHRP.Position.Y, myHRP.Position.Z) or "Unknown"
	local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	local hpStr = hum and string.format("%.0f / %.0f", hum.Health, hum.MaxHealth) or "Unknown"
	local srvLabel, othersStr = getServerDisplayInfo()
	return postDiscordEmbed({
		title = title,
		description = desc,
		color = colorInt or 15158332,
		fields = {
			{ name = "Account", value = LocalPlayer.Name, inline = true },
			{ name = "HP", value = hpStr, inline = true },
			{ name = "Position", value = posStr, inline = true },
			{ name = "Server", value = string.format("**%s** — %d Players\nOthers: %s\nJobId: `%s`", srvLabel, #Players:GetPlayers(), othersStr, tostring(game.JobId)), inline = false },
			{ name = "Nearby Players", value = collectNearbyPlayersSummary(140), inline = false },
		},
		timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	})
end

local BotTokenBox = Instance.new("TextBox")
BotTokenBox.Size = UDim2.new(1, 0, 0, 24)
BotTokenBox.Position = UDim2.fromOffset(0, 387)
BotTokenBox.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
BotTokenBox.BorderSizePixel = 0
BotTokenBox.Font = Enum.Font.Code
BotTokenBox.TextSize = 10
BotTokenBox.TextColor3 = Color3.fromRGB(220, 232, 250)
BotTokenBox.PlaceholderText = "Discord Bot Token (for !status & alerts)"
BotTokenBox.PlaceholderColor3 = Color3.fromRGB(125, 135, 155)
BotTokenBox.ClearTextOnFocus = false
BotTokenBox.TextTruncate = Enum.TextTruncate.AtEnd
BotTokenBox.Text = typeof(State.DiscordBotToken) == "string" and State.DiscordBotToken or ""
BotTokenBox.Parent = Pages.Map
local BTC = Instance.new("UICorner")
BTC.CornerRadius = UDim.new(0, 5)
BTC.Parent = BotTokenBox
track(BotTokenBox.FocusLost:Connect(function()
	State.DiscordBotToken = BotTokenBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
	BotTokenBox.Text = State.DiscordBotToken
	saveSettings(true)
end))

local ChannelIdBox = Instance.new("TextBox")
ChannelIdBox.Size = UDim2.new(1, 0, 0, 24)
ChannelIdBox.Position = UDim2.fromOffset(0, 415)
ChannelIdBox.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
ChannelIdBox.BorderSizePixel = 0
ChannelIdBox.Font = Enum.Font.Code
ChannelIdBox.TextSize = 10
ChannelIdBox.TextColor3 = Color3.fromRGB(220, 232, 250)
ChannelIdBox.PlaceholderText = "Discord Channel ID (for !status cmd)"
ChannelIdBox.PlaceholderColor3 = Color3.fromRGB(125, 135, 155)
ChannelIdBox.ClearTextOnFocus = false
ChannelIdBox.TextTruncate = Enum.TextTruncate.AtEnd
ChannelIdBox.Text = typeof(State.DiscordChannelId) == "string" and State.DiscordChannelId or ""
ChannelIdBox.Parent = Pages.Map
local CIC = Instance.new("UICorner")
CIC.CornerRadius = UDim.new(0, 5)
CIC.Parent = ChannelIdBox
track(ChannelIdBox.FocusLost:Connect(function()
	State.DiscordChannelId = ChannelIdBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
	ChannelIdBox.Text = State.DiscordChannelId
	saveSettings(true)
end))

local function formatCommaInt(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	return s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

local _cachedItemData = nil
local function ensureItemDataLoaded()
	if not _cachedItemData and Shared then
		local inst = Shared:FindFirstChild("ItemData")
		if inst and inst:IsA("ModuleScript") then
			local ok, mod = pcall(require, inst)
			restoreCap()
			if ok and typeof(mod) == "table" and typeof(mod.Items) == "table" then
				_cachedItemData = mod.Items
			end
		end
	end
	return _cachedItemData
end

local function getItemDisplayName(id)
	local items = ensureItemDataLoaded()
	local entry = items and items[id]
	return (typeof(entry) == "table" and typeof(entry.name) == "string" and entry.name) or tostring(id)
end

local function getAllFishableIds()
	local ordered = {}
	local seen = {}
	local function add(id)
		if typeof(id) == "string" and id ~= "" and not seen[id] then
			seen[id] = true
			table.insert(ordered, id)
		end
	end
	-- Rare / universal fishing drops first
	add("FishedHeart")
	add("LifeCrystal")
	add("ColPouch")
	if not LifeSkillData and Shared then
		local inst = Shared:FindFirstChild("LifeSkillData")
		if inst and inst:IsA("ModuleScript") then
			local ok, mod = pcall(require, inst)
			restoreCap()
			if ok and typeof(mod) == "table" then
				LifeSkillData = mod
			end
		end
	end
	-- Pull EVERY fish, junk, and bonus find across ALL floors using pairs() (v4.1 Library.rows compatibility)
	if LifeSkillData then
		if typeof(LifeSkillData.FishHeart) == "table" then
			add(LifeSkillData.FishHeart.item)
		end
		if typeof(LifeSkillData.Fish) == "table" then
			local fishArr = {}
			for _, f in pairs(LifeSkillData.Fish) do
				if typeof(f) == "table" and typeof(f.item) == "string" then
					table.insert(fishArr, f)
				end
			end
			table.sort(fishArr, function(a, b)
				local fa, fb = tonumber(a.floor) or 0, tonumber(b.floor) or 0
				if fa ~= fb then return fa > fb end
				local pa, pb = tonumber(a.proficiency) or 0, tonumber(b.proficiency) or 0
				if pa ~= pb then return pa > pb end
				return tostring(a.item) < tostring(b.item)
			end)
			for _, f in ipairs(fishArr) do
				add(f.item)
			end
		end
		if typeof(LifeSkillData.FishFinds) == "table" and typeof(LifeSkillData.FishFinds.floors) == "table" then
			for _, fl in pairs(LifeSkillData.FishFinds.floors) do
				if typeof(fl) == "table" then
					for _, entry in pairs(fl) do
						if typeof(entry) == "table" then
							add(entry.item)
						end
					end
				end
			end
		end
	end
	-- Also scan ItemData.Items for any item with icon == "fish" (catches event/Floor 35/other-floor fish)
	local allItems = ensureItemDataLoaded()
	if typeof(allItems) == "table" then
		local extraFish = {}
		for id, info in pairs(allItems) do
			if typeof(id) == "string" and typeof(info) == "table" and not seen[id] then
				if info.icon == "fish" then
					table.insert(extraFish, { id = id, sell = tonumber(info.sell) or 0 })
				end
			end
		end
		table.sort(extraFish, function(a, b)
			if a.sell ~= b.sell then return a.sell > b.sell end
			return a.id < b.id
		end)
		for _, ef in ipairs(extraFish) do
			add(ef.id)
		end
	end
	-- Static fallbacks across all floors
	for _, id in ipairs({
		"MistfallSturgeon", "MossPike", "SilverscaleSalmon", "Mistfin",
		"StormEel", "SandCatfish", "GrottoBlindfish",
		"LakePike", "BlueCarp", "BronzeBream", "PineBream", "GreenTench", "RiverTrout", "LakePerch", "StoneLoach", "Crayfish", "SilverfinMinnow", "Mudskipper", "WaterloggedBoot",
		"SilverOre", "RedIronOre", "IronOre", "Thunderstone", "LesserCrystalFragment",
	}) do
		add(id)
	end
	return ordered
end

local STATIC_SELL_PRICES = {
	WaterloggedBoot = 1, SilverfinMinnow = 2, Crayfish = 3, StoneLoach = 4, IronOre = 4,
	LakePerch = 5, RiverTrout = 6, GreenTench = 8, Mudskipper = 8, BronzeBream = 10, RedIronOre = 10,
	SandCatfish = 14, Mistfin = 14, SilverOre = 14, GrottoBlindfish = 16, LesserCrystalFragment = 16,
	BlueCarp = 18, SilverscaleSalmon = 20, LakePike = 24, MossPike = 28, Thunderstone = 28,
	StormEel = 40, ColPouch = 45, MistfallSturgeon = 70, LifeCrystal = 800, FishedHeart = 800,
}

local _cachedRaceData = nil
local function getNpcSellPrice(id)
	local items = ensureItemDataLoaded()
	local entry = items and items[id]
	local base = (typeof(entry) == "table" and tonumber(entry.sell)) or STATIC_SELL_PRICES[id] or 0
	if base <= 0 then return 0 end
	if not _cachedRaceData and Shared then
		local rInst = Shared:FindFirstChild("RaceData")
		if rInst and rInst:IsA("ModuleScript") then
			local ok, mod = pcall(require, rInst)
			restoreCap()
			if ok and typeof(mod) == "table" then
				_cachedRaceData = mod
			end
		end
	end
	if _cachedRaceData and typeof(_cachedRaceData.sellPrice) == "function" then
		local okS, adjusted = pcall(_cachedRaceData.sellPrice, base, LocalPlayer:GetAttribute("Race"))
		restoreCap()
		if okS and typeof(adjusted) == "number" then
			return adjusted
		end
	end
	return base
end

local ACCT_SNAP_FILE = "link_start_aio_acct_" .. tostring(LocalPlayer.UserId) .. ".json"
local ACCT_INDEX_FILE = "link_start_aio_acct_index.json"
local STATUS_LOCK_FILE = "link_start_aio_status_lock.json"
local AUTOSTATUS_LOCK_FILE = "link_start_aio_autostatus_lock.json"
local DISCORD_POLL_CACHE_FILE = "link_start_aio_discord_poll.json"

local function readJsonFileSafe(path)
	if typeof(isfile) ~= "function" or typeof(readfile) ~= "function" then return nil end
	local okE, ex = pcall(isfile, path)
	if not okE or not ex then return nil end
	local okR, raw = pcall(readfile, path)
	if not okR or typeof(raw) ~= "string" or raw == "" then return nil end
	local okJ, tbl = pcall(function() return HttpService:JSONDecode(raw) end)
	return (okJ and typeof(tbl) == "table") and tbl or nil
end

local function writeJsonFileSafe(path, tbl)
	if typeof(writefile) ~= "function" then return false end
	local ok, _ = pcall(function()
		writefile(path, HttpService:JSONEncode(tbl))
	end)
	return ok
end

local function registerInAccountIndex()
	local idx = readJsonFileSafe(ACCT_INDEX_FILE) or {}
	local uidStr = tostring(LocalPlayer.UserId)
	if idx[uidStr] ~= true then
		idx[uidStr] = true
		writeJsonFileSafe(ACCT_INDEX_FILE, idx)
	end
end

local function collectLocalAccountData()
	if not _invStateMod then
		local ps = LocalPlayer:FindFirstChild("PlayerScripts")
		local mod = ps and ps:FindFirstChild("InventoryState")
		if mod and mod:IsA("ModuleScript") then
			local ok, res = pcall(require, mod)
			restoreCap()
			if ok and typeof(res) == "table" then
				_invStateMod = res
			end
		end
	end
	local counts = {}
	local totalSlots = 0
	if _invStateMod then
		if typeof(_invStateMod.items) == "table" then
			totalSlots = #_invStateMod.items
			for _, it in ipairs(_invStateMod.items) do
				if typeof(it) == "table" and typeof(it.id) == "string" then
					local c = tonumber(it.count) or 1
					counts[it.id] = (counts[it.id] or 0) + c
				end
			end
		end
		if typeof(_invStateMod.materials) == "table" then
			for k, v in pairs(_invStateMod.materials) do
				if typeof(k) == "string" and typeof(v) == "number" and v > 0 then
					if counts[k] == nil then
						counts[k] = v
						totalSlots += 1
					end
				end
			end
		end
	end
	local weightStr = (_invStateMod and tonumber(_invStateMod.limit) and _invStateMod.limit > 0)
		and string.format("%d slots (%.1f / %.0f wt)", totalSlots, tonumber(_invStateMod.weight) or 0, _invStateMod.limit)
		or string.format("%d / 500 slots", totalSlots)

	local heartId = (LifeSkillData and typeof(LifeSkillData.FishHeart) == "table" and typeof(LifeSkillData.FishHeart.item) == "string")
		and LifeSkillData.FishHeart.item or "LifeCrystal"
	local cardinalHeartCount = (counts["FishedHeart"] or 0) + (counts["LifeCrystal"] or 0)
	if heartId ~= "FishedHeart" and heartId ~= "LifeCrystal" then
		cardinalHeartCount += (counts[heartId] or 0)
	end
	local fishLines = {}
	local shown = {}
	local totalFishingWorth = 0
	local totalFishDropCount = 0
	for _, pid in ipairs(getAllFishableIds()) do
		local cnt = counts[pid] or 0
		if cnt > 0 then
			shown[pid] = true
			local unitSell = getNpcSellPrice(pid)
			local stackWorth = cnt * unitSell
			totalFishingWorth += stackWorth
			totalFishDropCount += cnt
			table.insert(fishLines, string.format("**%s:** `%s` *(%s Col ea → `%s Col`)*",
				getItemDisplayName(pid), formatCommaInt(cnt), formatCommaInt(unitSell), formatCommaInt(stackWorth)))
		end
	end

	local otherList = {}
	for id, cnt in pairs(counts) do
		if not shown[id] and cnt > 0 then
			table.insert(otherList, { name = getItemDisplayName(id), count = cnt })
		end
	end
	table.sort(otherList, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		return a.name < b.name
	end)

	local colVal = tonumber(LocalPlayer:GetAttribute("Col")) or 0
	local lvlVal = tonumber(LocalPlayer:GetAttribute("Level")) or 1
	local fishSkill = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
	local fishProg = tonumber(LocalPlayer:GetAttribute("FishingSkillProgress")) or 0
	local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	local hpStr = hum and string.format("%.0f / %.0f", hum.Health, hum.MaxHealth) or "Unknown"
	local upSec = math.max(0, math.floor(os.clock() - (State.ServerJoinedAt or os.clock())))
	local upStr = string.format("%dh %02dm", math.floor(upSec / 3600), math.floor((upSec % 3600) / 60))
	local fishStateStr = State.AutoFish and ("ON — " .. tostring(State.AutoFishStatus or State.FishPhase or "Active")) or "OFF"
	local heldStr = tostring((LocalPlayer.Character and LocalPlayer.Character:GetAttribute("HeldItem")) or "None")

	local floorNum = 1
	local fdInst = Shared and Shared:FindFirstChild("FloorData")
	if fdInst then
		local okF, fd = pcall(require, fdInst)
		restoreCap()
		if okF and typeof(fd) == "table" and typeof(fd.here) == "function" then
			local okH, h = pcall(fd.here)
			restoreCap()
			if okH and typeof(h) == "number" then floorNum = h end
		end
	end

	local srvLabel, othersStr = getServerDisplayInfo()
	local nearbyStr = collectNearbyPlayersSummary(140)
	local staffCnt = 0
	for _ in pairs(State.StaffDetected) do staffCnt += 1 end
	local inWorldNow = (LocalPlayer:GetAttribute("InWorld") == true)
	local runStat = (typeof(State._getRunStatus) == "function" and select(2, pcall(State._getRunStatus))) or ""
	if not inWorldNow and runStat == "" then
		runStat = "IN LOBBY"
	end
	local snap = {
		userId = LocalPlayer.UserId,
		name = LocalPlayer.Name,
		updatedUnix = os.time(),
		placeId = game.PlaceId,
		inWorld = inWorldNow,
		level = lvlVal,
		floor = floorNum,
		col = colVal,
		fishWorth = totalFishingWorth,
		totalWorth = colVal + totalFishingWorth,
		fishDropsCount = totalFishDropCount,
		cardinalHearts = cardinalHeartCount,
		fishSkill = fishSkill,
		fishProgPct = math.floor(math.clamp(fishProg, 0, 0.99) * 100),
		autoFish = State.AutoFish == true,
		fishStateStr = fishStateStr,
		heldItem = heldStr,
		sessionCatches = State.SessionFishCaught or 0,
		uptimeStr = upStr,
		serverAgeSec = math.max(0, math.floor(os.clock() - (State.ServerJoinedAt or os.clock()))),
		hopBudgetSec = math.floor(State.FishHopBudgetSec or 2400),
		autoHopOn = State.AutoHop4H == true,
		staffCount = staffCnt,
		kickReason = State.LastKickReason or "",
		kickAt = State.LastKickAt or 0,
		bagStr = weightStr,
		hpStr = hpStr,
		renderOff = State.DisableRendering == true,
		serverName = srvLabel,
		othersStr = othersStr,
		serverPlayers = #Players:GetPlayers(),
		panicOn = State.FishPanic == true,
		panicHop = State.FishPanicHop == true,
		panicRange = State.FishPanicRange or 220,
		nearbyStr = nearbyStr,
		jobId = tostring(game.JobId),
		autoBuyDrops = State.AutoBuyColDrops == true,
		runStatus = runStat,
		droppableItems = (typeof(State._getDroppableSummary) == "function" and select(2, pcall(State._getDroppableSummary))) or {},
	}
	return {
		snap = snap,
		fishLines = fishLines,
		otherList = otherList,
	}
end

local function writeMyAccountSnapshot(precomputed)
	local data = precomputed or collectLocalAccountData()
	writeJsonFileSafe(ACCT_SNAP_FILE, data.snap)
	return data
end

local function gatherActiveAccounts(maxAgeSec)
	local localData = collectLocalAccountData()
	if LocalPlayer:GetAttribute("InWorld") == true then
		writeJsonFileSafe(ACCT_SNAP_FILE, localData.snap)
	end
	local uidSet = { [tostring(LocalPlayer.UserId)] = true }
	local idx = readJsonFileSafe(ACCT_INDEX_FILE)
	if typeof(idx) == "table" then
		for k, v in pairs(idx) do
			if v == true and tostring(k):match("^%d+$") then
				uidSet[tostring(k)] = true
			end
		end
	end
	if typeof(listfiles) == "function" then
		local okL, files = pcall(listfiles, "")
		if okL and typeof(files) == "table" then
			for _, f in ipairs(files) do
				if typeof(f) == "string" then
					local uid = f:match("link_start_aio_acct_(%d+)%.json$")
					if uid then uidSet[uid] = true end
				end
			end
		end
	end
	local nowUnix = os.time()
	local maxAge = maxAgeSec or 180
	local accts = {}
	for uid in pairs(uidSet) do
		local entry = readJsonFileSafe("link_start_aio_acct_" .. uid .. ".json")
		if typeof(entry) == "table" and typeof(entry.name) == "string" then
			local age = nowUnix - (tonumber(entry.updatedUnix) or 0)
			if age <= maxAge then
				table.insert(accts, entry)
			end
		end
	end
	if #accts == 0 then
		table.insert(accts, localData.snap)
	end
	return accts
end

local function getMyLeaderRank(maxAgeSec)
	local live = gatherActiveAccounts(maxAgeSec or 45)
	table.sort(live, function(a, b)
		return (tonumber(a.userId) or 0) < (tonumber(b.userId) or 0)
	end)
	for i, a in ipairs(live) do
		if tonumber(a.userId) == LocalPlayer.UserId then
			return i
		end
	end
	return 1
end

local function buildLeaderboardEmbed(reportTag)
	local accts = gatherActiveAccounts(180)
	table.sort(accts, function(a, b)
		local twA, twB = tonumber(a.totalWorth) or 0, tonumber(b.totalWorth) or 0
		if twA ~= twB then return twA > twB end
		local hA, hB = tonumber(a.cardinalHearts) or 0, tonumber(b.cardinalHearts) or 0
		if hA ~= hB then return hA > hB end
		return tostring(a.name or "") < tostring(b.name or "")
	end)

	local grandTotalWorth, grandCol, grandFishWorth = 0, 0, 0
	local grandFishCount, grandHearts, grandCatches, fishingActiveCount = 0, 0, 0, 0
	for _, a in ipairs(accts) do
		grandCol += (tonumber(a.col) or 0)
		grandFishWorth += (tonumber(a.fishWorth) or 0)
		grandTotalWorth += (tonumber(a.totalWorth) or 0)
		grandFishCount += (tonumber(a.fishDropsCount) or 0)
		grandHearts += (tonumber(a.cardinalHearts) or 0)
		grandCatches += (tonumber(a.sessionCatches) or 0)
		if a.autoFish == true then fishingActiveCount += 1 end
	end

	local embedFields = {
		{ name = "Combined Total Worth", value = "`" .. formatCommaInt(grandTotalWorth) .. " Col`", inline = true },
		{ name = "Combined Wallet Col", value = "`" .. formatCommaInt(grandCol) .. " Col`", inline = true },
		{ name = "Combined Fish Drops", value = string.format("`%s Col` *(%s drops)*", formatCommaInt(grandFishWorth), formatCommaInt(grandFishCount)), inline = true },
		{ name = "AutoFish Active", value = string.format("`%d / %d Accounts`", fishingActiveCount, #accts), inline = true },
		{ name = "Session Catches", value = "`" .. formatCommaInt(grandCatches) .. "`", inline = true },
	}

	local rankEntries = {}
	for rank, a in ipairs(accts) do
		local medal = (rank == 1 and "🥇") or (rank == 2 and "🥈") or (rank == 3 and "🥉") or ("#" .. tostring(rank))
		local rankPrefix = (rank <= 3) and string.format("%s **#%d %s**", medal, rank, tostring(a.name or "?"))
			or string.format("**%s %s**", medal, tostring(a.name or "?"))
		local nearWarn = (typeof(a.nearbyStr) == "string" and not a.nearbyStr:find("^None")) and (" • ⚠️ " .. a.nearbyStr) or ""
		local panicTxt = a.panicOn and string.format("ON (%dm%s)", tonumber(a.panicRange) or 220, a.panicHop and ", Hop" or "")
			or string.format("OFF (%dm)", tonumber(a.panicRange) or 220)
		local entryTxt = string.format(
			"%s *(Lv.%d F%d)* — **`%s Col`** *(Col: `%s` | Fish: `%s`)*\n┗ 🎣 `%s` (`%d/1000` | `%s` catches, %s) • 🛡️ `%s` • Render:`%s` • 🌐 %s (%dp)%s",
			rankPrefix,
			tonumber(a.level) or 1,
			tonumber(a.floor) or 1,
			formatCommaInt(a.totalWorth or 0),
			formatCommaInt(a.col or 0),
			formatCommaInt(a.fishWorth or 0),
			a.autoFish and "ON" or "OFF",
			tonumber(a.fishSkill) or 0,
			formatCommaInt(a.sessionCatches or 0),
			tostring(a.uptimeStr or "0h 00m"),
			panicTxt,
			a.renderOff and "OFF" or "ON",
			tostring(a.serverName or "Aincrad"),
			tonumber(a.serverPlayers) or 1,
			nearWarn
		)
		table.insert(rankEntries, entryTxt)
	end

	local chunks = {}
	local cur = ""
	for _, ent in ipairs(rankEntries) do
		local cand = (cur == "") and ent or (cur .. "\n\n" .. ent)
		if #cand > 980 then
			if cur ~= "" then table.insert(chunks, cur) end
			cur = ent:sub(1, 980)
		else
			cur = cand
		end
	end
	if cur ~= "" then table.insert(chunks, cur) end
	if #chunks == 0 then table.insert(chunks, "*No active accounts*") end

	for idx, ch in ipairs(chunks) do
		table.insert(embedFields, {
			name = (idx == 1) and "Leaderboard Standings (Ranked by Total Col + Fish Worth)"
				or ("Leaderboard Standings (" .. tostring(idx) .. ")"),
			value = ch,
			inline = false,
		})
	end

	local titleSuffix = (typeof(reportTag) == "string" and reportTag ~= "") and (" [" .. reportTag .. "]") or ""
	return {
		title = string.format("🏆 Link Start Leaderboard (%d Active Account%s)%s", #accts, #accts == 1 and "" or "s", titleSuffix),
		color = (fishingActiveCount > 0) and 3447003 or 9807270,
		fields = embedFields,
		footer = { text = "Commands: !status (!lb) | !status <name> | !bag <name> | !hop | !fish on/off | !render on/off" },
		timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	}
end

local function buildInventoryAndFishingEmbed(fullBag, reportTag)
	local data = collectLocalAccountData()
	if LocalPlayer:GetAttribute("InWorld") == true then
		writeJsonFileSafe(ACCT_SNAP_FILE, data.snap)
	end
	local s = data.snap
	local fishLines = data.fishLines
	local otherList = data.otherList

	local embedFields = {
		{ name = "Total Col + Fish Worth", value = "`" .. formatCommaInt(s.totalWorth) .. " Col`", inline = true },
		{ name = "Wallet Col", value = "`" .. formatCommaInt(s.col) .. " Col`", inline = true },
		{ name = "Fishing Drops Worth", value = string.format("`%s Col` *(%s drops)*", formatCommaInt(s.fishWorth), formatCommaInt(s.fishDropsCount)), inline = true },
		{ name = "HP / Bag", value = s.hpStr .. " • " .. s.bagStr, inline = true },
		{ name = "Fishing Skill", value = string.format("`%d / 1000` (%d%%)", s.fishSkill, s.fishProgPct), inline = true },
		{ name = "AutoFish", value = s.fishStateStr .. " | Held: `" .. s.heldItem .. "`", inline = true },
		{ name = "Session Catches", value = string.format("`%d` (Uptime: %s)", s.sessionCatches, s.uptimeStr), inline = true },
		{ name = "3D Render", value = s.renderOff and "`OFF (GPU Save)`" or "`ON`", inline = true },
	}
	if fullBag then
		local fishChunks = {}
		if #fishLines == 0 then
			table.insert(fishChunks, "*None in bag*")
		else
			local cur = ""
			for _, ln in ipairs(fishLines) do
				local candidate = (cur == "") and ln or (cur .. "\n" .. ln)
				if #candidate > 1000 then
					table.insert(fishChunks, cur)
					cur = ln
				else
					cur = candidate
				end
			end
			if cur ~= "" then
				table.insert(fishChunks, cur)
			end
		end
		for idx, chunk in ipairs(fishChunks) do
			table.insert(embedFields, {
				name = (idx == 1) and string.format("Fishing Drops Breakdown — %s Col (incl. Hearts)", formatCommaInt(s.fishWorth))
					or ("Fishing Drops Breakdown (" .. tostring(idx) .. ")"),
				value = chunk,
				inline = false,
			})
		end
		local otherChunks = {}
		if #otherList == 0 then
			table.insert(otherChunks, "*No non-fishing items*")
		else
			local cur = ""
			for _, o in ipairs(otherList) do
				local ln = string.format("**%s:** `%s`", o.name, formatCommaInt(o.count))
				local cand = (cur == "") and ln or (cur .. "\n" .. ln)
				if #cand > 1000 then
					table.insert(otherChunks, cur)
					cur = ln
				else
					cur = cand
				end
			end
			if cur ~= "" then table.insert(otherChunks, cur) end
		end
		for idx, chunk in ipairs(otherChunks) do
			table.insert(embedFields, {
				name = (idx == 1) and "Non-Fishing Bag Items" or ("Non-Fishing Bag Items (" .. tostring(idx) .. ")"),
				value = chunk,
				inline = false,
			})
		end
	end
	table.insert(embedFields, {
		name = string.format("Server: %s (%d Players)", s.serverName, s.serverPlayers),
		value = string.format("Panic: **%s** (Hop: **%s**, %dm)\nPlayers in Server: %s\nNearby (<=140m): %s\nJobId: `%s`",
			s.panicOn and "ON" or "OFF",
			s.panicHop and "ON" or "OFF",
			s.panicRange or State.FishPanicRange or 220,
			s.othersStr, s.nearbyStr, s.jobId):sub(1, 1020),
		inline = false,
	})

	local titleSuffix = (typeof(reportTag) == "string" and reportTag ~= "") and (" [" .. reportTag .. "]") or ""
	return {
		title = string.format("Link Start Status — %s (Lv. %d | Floor %d)%s", LocalPlayer.Name, s.level, s.floor, titleSuffix),
		color = State.AutoFish and 3447003 or 9807270,
		fields = embedFields,
		footer = { text = "Commands: !status (!lb) | !bag | !hop | !fish on/off | !render on/off" },
		timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	}
end

local function tryPostCoordinatedSingleEmbed(msgId, buildEmbedFn)
	writeMyAccountSnapshot()
	local leaderRank = getMyLeaderRank(45)
	task.wait(0.75 + math.min(leaderRank - 1, 6) * 1.45)
	if State.Destroyed or getgenv().__LINK_START_AIO_GEN ~= MY_AIO_GEN then return end
	local lock = readJsonFileSafe(STATUS_LOCK_FILE)
	if typeof(lock) == "table" and lock.lastMsgId == msgId then
		return
	end
	writeJsonFileSafe(STATUS_LOCK_FILE, {
		lastMsgId = msgId,
		claimedBy = LocalPlayer.UserId,
		unix = os.time(),
	})
	task.wait(0.18)
	local verifyLock = readJsonFileSafe(STATUS_LOCK_FILE)
	if typeof(verifyLock) == "table" and verifyLock.lastMsgId == msgId and tonumber(verifyLock.claimedBy) == LocalPlayer.UserId then
		postDiscordEmbed(buildEmbedFn())
	end
end

-- Background 8s Account Snapshot Sync + Live Own-Account UserId Cache (so Auto-Panic ignores your own bots!)
local function refreshOwnActiveUserIds()
	local map = { [LocalPlayer.UserId] = true }
	local uidSet = {}
	local idx = readJsonFileSafe(ACCT_INDEX_FILE)
	if typeof(idx) == "table" then
		for k, v in pairs(idx) do
			if v == true and tostring(k):match("^%d+$") then
				uidSet[tostring(k)] = true
			end
		end
	end
	if typeof(listfiles) == "function" then
		local okL, files = pcall(listfiles, "")
		if okL and typeof(files) == "table" then
			for _, f in ipairs(files) do
				if typeof(f) == "string" then
					local uid = f:match("link_start_aio_acct_(%d+)%.json$")
					if uid then uidSet[uid] = true end
				end
			end
		end
	end
	local nowUnix = os.time()
	for uidStr in pairs(uidSet) do
		local entry = readJsonFileSafe("link_start_aio_acct_" .. uidStr .. ".json")
		if typeof(entry) == "table" then
			local age = nowUnix - (tonumber(entry.updatedUnix) or 0)
			if age <= 90 then
				local nUid = tonumber(uidStr)
				if nUid then map[nUid] = true end
			end
		end
	end
	State.OwnActiveUserIds = map
end
State.OwnActiveUserIds = { [LocalPlayer.UserId] = true }

track(Players.PlayerAdded:Connect(function(plr)
	if State.Destroyed or plr == LocalPlayer then return end
	task.spawn(function()
		pcall(refreshOwnActiveUserIds)
	end)
end))

task.spawn(function()
	registerInAccountIndex()
	pcall(refreshOwnActiveUserIds)
	-- Auto-Enter World from Title Screen on fresh rejoin when AutoFish is ON (hands-free overnight restart)
	task.spawn(function()
		task.wait(3.0)
		local tries = 0
		while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN and State.AutoFish and tries < 12 do
			local pg = LocalPlayer:FindFirstChild("PlayerGui")
			local titleMenu = pg and pg:FindFirstChild("TitleMenu")
			local titleVisible = (titleMenu ~= nil and titleMenu:IsA("ScreenGui") and titleMenu.Enabled == true)
			local inWorldWithChar = (LocalPlayer:GetAttribute("InWorld") == true) and (LocalPlayer.Character ~= nil) and not titleVisible
			if inWorldWithChar then
				break
			end
			if LocalPlayer:GetAttribute("Created") == false or LocalPlayer:GetAttribute("Creating") == true then
				break
			end
			tries += 1
			local clicked = false
			pcall(function()
				local playBtn = titleMenu
					and titleMenu:FindFirstChild("Corner")
					and titleMenu.Corner:FindFirstChild("PlayPanel")
					and titleMenu.Corner.PlayPanel:FindFirstChild("Play")
				if not playBtn and pg then
					for _, gui in ipairs(pg:GetChildren()) do
						if gui:IsA("ScreenGui") and gui.Enabled and (gui.Name:lower():find("title") or gui.Name:lower():find("menu")) then
							for _, d in ipairs(gui:GetDescendants()) do
								if (d:IsA("TextButton") or d:IsA("ImageButton")) and d.Visible then
									local nameLow = d.Name:lower()
									local txt = d:IsA("TextButton") and d.Text or ""
									if txt == "" then
										local lbl = d:FindFirstChildWhichIsA("TextLabel", true)
										if lbl then txt = lbl.Text end
									end
									local low = txt:lower():gsub("^%s+", ""):gsub("%s+$", "")
									if nameLow == "play" or low == "play" or low == "link start" or low == "continue" then
										playBtn = d
										break
									end
								end
							end
						end
						if playBtn then break end
					end
				end
				if playBtn and playBtn.Visible then
					if typeof(firesignal) == "function" then
						pcall(firesignal, playBtn.Activated)
						clicked = true
					elseif typeof(getconnections) == "function" then
						local okC, conns = pcall(getconnections, playBtn.Activated)
						if okC and typeof(conns) == "table" and #conns > 0 then
							for _, c in ipairs(conns) do
								pcall(function() c:Fire() end)
							end
							clicked = true
						end
					end
				end
			end)
			if not clicked and tries >= 3 then
				local titleReq = Remotes and Remotes:FindFirstChild("TitleRequest")
				if titleReq and titleReq:IsA("RemoteEvent") then
					pcall(function() titleReq:FireServer("Play") end)
				end
			end
			task.wait(3.0)
		end
	end)
	task.wait(2 + math.random() * 1.5)
	while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
		pcall(writeMyAccountSnapshot)
		pcall(refreshOwnActiveUserIds)
		task.wait(8)
	end
end)

local SendStatusBtn = Instance.new("TextButton")
SendStatusBtn.Size = UDim2.new(1, 0, 0, 24)
SendStatusBtn.Position = UDim2.fromOffset(0, 443)
SendStatusBtn.BackgroundColor3 = Color3.fromRGB(46, 148, 105)
SendStatusBtn.BorderSizePixel = 0
SendStatusBtn.Font = Enum.Font.GothamBold
SendStatusBtn.TextSize = 11
SendStatusBtn.TextColor3 = Color3.fromRGB(245, 252, 248)
SendStatusBtn.Text = "Send Leaderboard Status Now"
SendStatusBtn.Parent = Pages.Map
local SSBC = Instance.new("UICorner")
SSBC.CornerRadius = UDim.new(0, 5)
SSBC.Parent = SendStatusBtn
track(SendStatusBtn.MouseButton1Click:Connect(function()
	local ok = postDiscordEmbed(buildLeaderboardEmbed())
	SendStatusBtn.Text = ok and "Leaderboard Sent via Bot!" or "Set Bot Token + Channel ID"
	task.delay(2.5, function()
		if not State.Destroyed and SendStatusBtn and SendStatusBtn.Parent then
			SendStatusBtn.Text = "Send Leaderboard Status Now"
		end
	end)
end))

addToggleBtn(Pages.Map, 471, "AutoStatus3H", "Auto-Status to Bot Every 3h", Color3.fromRGB(72, 132, 215))

-- Auto-Run Tab (Home, Waterfall Grotto, Labyrinth Front, and all Floor Landmarks)
;(function()
local PathfindingService = game:GetService("PathfindingService")

local FLOOR_DESTINATIONS = {
	[126607615038559] = { -- Floor 1
		{ name = "Home (Town of Beginnings)", pos = Vector3.new(0, 20, 70), tag = "TOWN" },
		{ name = "Labyrinth (Front)", pos = Vector3.new(0, 47, -1495), tag = "LAB" },
		{ name = "Horunka", pos = Vector3.new(-380, 20, -420), tag = "TOWN" },
		{ name = "Medai", pos = Vector3.new(-180, 20, -950), tag = "TOWN" },
		{ name = "Base Camp", pos = Vector3.new(130, 30, -1395) },
		{ name = "The Lake", pos = Vector3.new(480, 20, -760) },
		{ name = "Herbalist's Hut", pos = Vector3.new(-319, 20, 22) },
		{ name = "North Fields", pos = Vector3.new(110, 20, -590) },
		{ name = "West Fields", pos = Vector3.new(-581, 20, 80) },
		{ name = "Wolf Plains", pos = Vector3.new(520, 20, 165) },
		{ name = "Boar Fields", pos = Vector3.new(530, 20, -240) },
		{ name = "Kobold Ruins", pos = Vector3.new(-560, 20, -60) },
		{ name = "Kobold Camp", pos = Vector3.new(-700, 20, -200) },
		{ name = "The Forest", pos = Vector3.new(-500, 20, -620) },
		{ name = "Nepent Forest", pos = Vector3.new(-390, 20, -690) },
		{ name = "Forest Shrine", pos = Vector3.new(-650, 20, -800) },
		{ name = "Outlaw Camp", pos = Vector3.new(-1007, 20, -563) },
		{ name = "Howling Crag", pos = Vector3.new(1008, 30, -646) },
		{ name = "The Mountains", pos = Vector3.new(0, 40, -1220) },
		{ name = "Lookout", pos = Vector3.new(600, 40, -1190) },
		{ name = "Sentinel Ruins", pos = Vector3.new(340, 40, -1610) },
		{ name = "Kobold Watch Camp", pos = Vector3.new(-330, 40, -1610) },
		{ name = "Withered Grove", pos = Vector3.new(-440, 40, -1700) },
	},
	[79696697291467] = { -- Floor 2
		{ name = "Home (Urbus)", pos = Vector3.new(0, 20, 0), tag = "TOWN" },
		{
			name = "Waterfall Grotto",
			pos = Vector3.new(-583.1, 3.2, -458.6),
			route = {
				{ label = "Waterfall Grotto (Entrance)", pos = Vector3.new(-635.1, 3.5, -322.9), reach = 8 },
				{ label = "Waterfall Grotto", pos = Vector3.new(-583.1, 3.2, -458.6), reach = 10, insideCave = true },
			},
			tag = "FISH",
		},
		{ name = "Labyrinth (Front)", pos = Vector3.new(124, 2, 2078), tag = "LAB" },
		{ name = "Streamside Cave", pos = Vector3.new(55, 20, 700), tag = "FISH" },
		{ name = "Marome", pos = Vector3.new(510, 20, 500), tag = "TOWN" },
		{ name = "Taran", pos = Vector3.new(-330, 20, 1100), tag = "TOWN" },
		{ name = "Windwasp Bluffs", pos = Vector3.new(-540, 20, -310) },
		{ name = "Stairhead", pos = Vector3.new(-230, 20, -360) },
		{ name = "The Waterhole", pos = Vector3.new(300, 20, 300) },
		{ name = "Ox Plains", pos = Vector3.new(-560, 20, 80) },
		{ name = "West Grassland", pos = Vector3.new(640, 20, -40) },
		{ name = "Cow Meadow", pos = Vector3.new(780, 20, 180) },
		{ name = "Red Wastes", pos = Vector3.new(-820, 20, 470) },
		{ name = "Outlaw Camp", pos = Vector3.new(-900, 20, 600) },
		{ name = "Bullbous Bow's Den", pos = Vector3.new(0, 20, 620) },
		{ name = "Old Mine", pos = Vector3.new(650, 20, 750) },
		{ name = "Highland Lookout", pos = Vector3.new(-420, 20, 800) },
		{ name = "Sandstone Canyon", pos = Vector3.new(-155, 20, 860) },
		{ name = "Beetle Hollow", pos = Vector3.new(450, 20, 1240) },
		{ name = "Taurus Outpost", pos = Vector3.new(-650, 20, 1350) },
		{ name = "The Jungle", pos = Vector3.new(0, 20, 1490) },
		{ name = "Martial Arts Peak", pos = Vector3.new(680, 20, 1480) },
		{ name = "Overgrown Shrine", pos = Vector3.new(-480, 20, 1640) },
	},
	[95274786237968] = { -- Floor 3
		{ name = "Home (Teleport Gate)", pos = Vector3.new(0, 20, 0), tag = "TOWN" },
		{ name = "Labyrinth (Front)", pos = Vector3.new(0, 14, -1250), tag = "LAB", isF3Lab = true },
		{ name = "Kales'Oh", pos = Vector3.new(-830, 20, -580), tag = "TOWN" },
		{ name = "Lyusula", pos = Vector3.new(830, 20, -580), tag = "TOWN" },
		{ name = "Dessel", pos = Vector3.new(-170, 20, -530), tag = "TOWN" },
		{ name = "Lakeside Village", pos = Vector3.new(-560, 20, -1560), tag = "TOWN" },
		{ name = "The Lake", pos = Vector3.new(-728, 20, -1531), tag = "FISH" },
		{ name = "Mistfall", pos = Vector3.new(-850, 20, -1630), tag = "FISH" },
		{ name = "Stair Pavilion", pos = Vector3.new(-100, 20, 50) },
		{ name = "Misty Monument", pos = Vector3.new(250, 20, -300) },
		{ name = "Meeting Ground", pos = Vector3.new(0, 20, -560) },
		{ name = "Queen Spider's Nest", pos = Vector3.new(-1030, 20, -1205) },
		{ name = "The Hollow Road", pos = Vector3.new(-260, 20, -160) },
		{ name = "The Webway", pos = Vector3.new(260, 20, -160) },
		{ name = "Deep Mists", pos = Vector3.new(900, 20, -860) },
		{ name = "Forest of Wavering Mists", pos = Vector3.new(-900, 20, -860) },
		{ name = "Western Spirit Tree", pos = Vector3.new(-560, 20, -1820) },
		{ name = "Eastern Spirit Tree", pos = Vector3.new(560, 20, -1800) },
		{ name = "The Pass", pos = Vector3.new(0, 20, -1580) },
		{ name = "Outlaw Camp", pos = Vector3.new(250, 20, -1820) },
		{ name = "Northern Woods", pos = Vector3.new(-300, 20, -1780) },
	},
}

local function getFloorDestinations()
	local list = FLOOR_DESTINATIONS[game.PlaceId]
	if list then return list end
	local fallback = { { name = "Home (Origin)", pos = Vector3.new(0, 20, 0), tag = "TOWN" } }
	for _, lm in ipairs(State.Landmarks or {}) do
		if typeof(lm.name) == "string" and typeof(lm.pos) == "Vector3" then
			table.insert(fallback, { name = lm.name, pos = lm.pos })
		end
	end
	return fallback
end

local floorDests = getFloorDestinations()
local LabRunState = {
	Running = false,
	WantSprint = false,
	SpamJump = false,
	StartFishOnArrive = false,
	SellFishOnArrive = false,
	MoveDir = nil,
	Token = 0,
	Status = "Ready",
	Selected = floorDests[1],
	TargetLabel = floorDests[1] and floorDests[1].name or "None",
	TargetPos = floorDests[1] and floorDests[1].pos or nil,
}

local RunPage = Pages.Run

local LabRunBtn = Instance.new("TextButton")
LabRunBtn.Size = UDim2.new(0.36, -2, 0, 28)
LabRunBtn.Position = UDim2.fromOffset(0, 0)
LabRunBtn.BackgroundColor3 = Color3.fromRGB(40, 118, 72)
LabRunBtn.BorderSizePixel = 0
LabRunBtn.Font = Enum.Font.GothamBold
LabRunBtn.TextSize = 10
LabRunBtn.TextColor3 = Color3.fromRGB(245, 252, 248)
LabRunBtn.Text = "Start [F10]"
LabRunBtn.Parent = RunPage
local LRC = Instance.new("UICorner")
LRC.CornerRadius = UDim.new(0, 5)
LRC.Parent = LabRunBtn

local GoFishBtn = Instance.new("TextButton")
GoFishBtn.Size = UDim2.new(0.32, -2, 0, 28)
GoFishBtn.Position = UDim2.new(0.36, 1, 0, 0)
GoFishBtn.BackgroundColor3 = Color3.fromRGB(28, 138, 135)
GoFishBtn.BorderSizePixel = 0
GoFishBtn.Font = Enum.Font.GothamBold
GoFishBtn.TextSize = 10
GoFishBtn.TextColor3 = Color3.fromRGB(245, 255, 255)
GoFishBtn.Text = "GO FISH"
GoFishBtn.Parent = RunPage
local GFC = Instance.new("UICorner")
GFC.CornerRadius = UDim.new(0, 5)
GFC.Parent = GoFishBtn

local SellFishBtn = Instance.new("TextButton")
SellFishBtn.Size = UDim2.new(0.32, -2, 0, 28)
SellFishBtn.Position = UDim2.new(0.68, 2, 0, 0)
SellFishBtn.BackgroundColor3 = Color3.fromRGB(165, 118, 32)
SellFishBtn.BorderSizePixel = 0
SellFishBtn.Font = Enum.Font.GothamBold
SellFishBtn.TextSize = 10
SellFishBtn.TextColor3 = Color3.fromRGB(255, 252, 240)
SellFishBtn.Text = "SELL FISH"
SellFishBtn.Parent = RunPage
local SFC = Instance.new("UICorner")
SFC.CornerRadius = UDim.new(0, 5)
SFC.Parent = SellFishBtn

local LabRunLbl = Instance.new("TextLabel")
LabRunLbl.Size = UDim2.new(1, 0, 0, 30)
LabRunLbl.Position = UDim2.fromOffset(0, 31)
LabRunLbl.BackgroundTransparency = 1
LabRunLbl.Font = Enum.Font.Gotham
LabRunLbl.TextSize = 10
LabRunLbl.TextColor3 = Color3.fromRGB(175, 195, 220)
LabRunLbl.TextXAlignment = Enum.TextXAlignment.Left
LabRunLbl.TextYAlignment = Enum.TextYAlignment.Top
LabRunLbl.TextWrapped = true
LabRunLbl.Text = "Select a destination below to auto-run"
LabRunLbl.Parent = RunPage

local CopyPosBtn = Instance.new("TextButton")
CopyPosBtn.Size = UDim2.new(1, 0, 0, 24)
CopyPosBtn.Position = UDim2.fromOffset(0, 64)
CopyPosBtn.BackgroundColor3 = Color3.fromRGB(46, 62, 92)
CopyPosBtn.BorderSizePixel = 0
CopyPosBtn.Font = Enum.Font.GothamSemibold
CopyPosBtn.TextSize = 11
CopyPosBtn.TextColor3 = Color3.fromRGB(235, 244, 255)
CopyPosBtn.Text = "Copy Pos: (0.0, 0.0, 0.0)"
CopyPosBtn.Parent = RunPage
local CPC = Instance.new("UICorner")
CPC.CornerRadius = UDim.new(0, 5)
CPC.Parent = CopyPosBtn

addToggleBtn(RunPage, 92, "AutoSellFish", "Auto-Sell Fish Drops Near NPC", Color3.fromRGB(45, 155, 95))

local SearchBox = Instance.new("TextBox")
SearchBox.Size = UDim2.new(1, 0, 0, 24)
SearchBox.Position = UDim2.fromOffset(0, 121)
SearchBox.BackgroundColor3 = Color3.fromRGB(28, 32, 44)
SearchBox.BorderSizePixel = 0
SearchBox.Font = Enum.Font.Gotham
SearchBox.TextSize = 11
SearchBox.TextColor3 = Color3.fromRGB(235, 242, 255)
SearchBox.PlaceholderColor3 = Color3.fromRGB(120, 130, 150)
SearchBox.PlaceholderText = "Filter places (home, grotto, labyrinth...)"
SearchBox.Text = ""
SearchBox.ClearTextOnFocus = false
SearchBox.Parent = RunPage
local SBC = Instance.new("UICorner")
SBC.CornerRadius = UDim.new(0, 5)
SBC.Parent = SearchBox

local DestButtons = {}

local function labHorizontalDist(a, b)
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function labGetCharParts()
	local char = LocalPlayer.Character
	if not char then return nil, nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then return nil, nil, nil end
	return char, hum, hrp
end

local function labResolveF3GateOut()
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local ttdMod = shared and shared:FindFirstChild("TreeTrialData")
	if ttdMod and ttdMod:IsA("ModuleScript") then
		local ok, ttd = pcall(require, ttdMod)
		if ok and typeof(ttd) == "table" and typeof(ttd.gateOut) == "function" then
			local okG, cf = pcall(ttd.gateOut)
			if okG and typeof(cf) == "CFrame" then return cf.Position end
		end
	end
	local f3 = Workspace:FindFirstChild("Floor3Parts")
	local lab = f3 and f3:FindFirstChild("Labyrinth")
	local frame = lab and lab:FindFirstChild("WorldTreeFrame")
	if frame and frame:IsA("BasePart") then
		return (frame.CFrame * CFrame.new(0, 3.45, -290)).Position
	end
	return nil
end

local function labResolveSelected()
	local sel = LabRunState.Selected
	if not sel then return nil, nil end
	if sel.isF3Lab and game.PlaceId == 95274786237968 then
		local liveGate = labResolveF3GateOut()
		if liveGate then return "Labyrinth (Gate Front)", liveGate end
	end
	return sel.name, sel.pos
end

local function labSnapToGround(pos, ignoreChar)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoreChar and { ignoreChar } or {}
	-- Short ray first so cave/overhang targets (e.g. Waterfall Grotto) don't snap up onto the cliff roof
	local nearHit = Workspace:Raycast(Vector3.new(pos.X, pos.Y + 10, pos.Z), Vector3.new(0, -35, 0), params)
	if nearHit then return nearHit.Position + Vector3.new(0, 2, 0) end
	local hit = Workspace:Raycast(Vector3.new(pos.X, pos.Y + 180, pos.Z), Vector3.new(0, -400, 0), params)
	return hit and (hit.Position + Vector3.new(0, 2, 0)) or pos
end

-- Dedicated executor-thread sprint controller: UI click / InputBegan callbacks run at lower thread
-- identity where getconnections/firesignal fail silently inside pcall. Spawning this worker at
-- script init preserves executor identity so CombatClient's toggleSprint (v71 + animation) always fires.
local labCachedSprintBtn = nil
local labCachedToggleFn = nil
local labCachedDodgeBtn = nil
local labCachedDodgeFn = nil

local function labFireToggleSprint()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local btn = pg and pg:FindFirstChild("SprintButton", true)
	if btn ~= labCachedSprintBtn then
		labCachedSprintBtn = btn
		labCachedToggleFn = nil
		if btn and btn:IsA("GuiButton") and typeof(getconnections) == "function" then
			local okC, conns = pcall(getconnections, btn.Activated)
			if okC and typeof(conns) == "table" then
				for _, c in ipairs(conns) do
					if c and typeof(c.Function) == "function" then
						labCachedToggleFn = c.Function
						break
					end
				end
			end
		end
	end
	if typeof(labCachedToggleFn) == "function" then
		task.spawn(labCachedToggleFn)
		return true
	end
	if btn and btn:IsA("GuiButton") and typeof(firesignal) == "function" then
		local okF = pcall(firesignal, btn.Activated)
		if okF then return true end
	end
	return false
end

local function labFireDash()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local btn = pg and pg:FindFirstChild("DodgeButton", true)
	if btn ~= labCachedDodgeBtn then
		labCachedDodgeBtn = btn
		labCachedDodgeFn = nil
		if btn and btn:IsA("GuiButton") and typeof(getconnections) == "function" then
			local okC, conns = pcall(getconnections, btn.Activated)
			if okC and typeof(conns) == "table" then
				for _, c in ipairs(conns) do
					if c and typeof(c.Function) == "function" then
						labCachedDodgeFn = c.Function
						break
					end
				end
			end
		end
	end
	if typeof(labCachedDodgeFn) == "function" then
		State.LastDodgeAt = os.clock()
		task.spawn(labCachedDodgeFn)
		return true
	end
	if btn and btn:IsA("GuiButton") and typeof(firesignal) == "function" then
		State.LastDodgeAt = os.clock()
		local okF = pcall(firesignal, btn.Activated)
		if okF then return true end
	end
	return false
end

task.spawn(function()
	while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
		if LabRunState.Running and LabRunState.WantSprint then
			local char, hum, hrp = labGetCharParts()
			-- Clear stale desynced Sprinting attribute if WalkSpeed is still base walk speed while actively moving
			if char and hum and LocalPlayer:GetAttribute("Sprinting") == true and hum.MoveDirection.Magnitude > 0.25 and hum.WalkSpeed <= 18 then
				pcall(function() LocalPlayer:SetAttribute("Sprinting", nil) end)
			end
			if LocalPlayer:GetAttribute("Sprinting") ~= true then
				labFireToggleSprint()
			end
			-- Spam forward dash / air-dash along MoveDirection (skip within 18m of target to avoid overshooting)
			if char and hum and hrp and LabRunState.MoveDir and hum.MoveDirection.Magnitude > 0.25 then
				local rem = LabRunState.TargetPos and labHorizontalDist(hrp.Position, LabRunState.TargetPos) or 999
				if rem > 18 then
					labFireDash()
				end
			end
		elseif LabRunState.WantSprintOff then
			LabRunState.WantSprintOff = false
			if LocalPlayer:GetAttribute("Sprinting") == true then
				labFireToggleSprint()
			end
		end
		task.wait(0.15)
	end
end)

local function labSetSprint(wantSprint)
	if wantSprint then
		LabRunState.WantSprint = true
		LabRunState.WantSprintOff = false
	else
		LabRunState.WantSprint = false
		LabRunState.WantSprintOff = true
	end
end

local LAB_RENDER_BIND = "LS_AIO_AutoRunMove_" .. tostring(MY_AIO_GEN)

local function labDriveToward(goalPos, hrp)
	local flat = Vector3.new(goalPos.X - hrp.Position.X, 0, goalPos.Z - hrp.Position.Z)
	if flat.Magnitude > 0.05 then
		LabRunState.MoveDir = flat.Unit
	else
		LabRunState.MoveDir = nil
	end
end

-- Run AFTER Roblox's ControlModule (RenderPriority.Input = 200) so ControlModule's zero MoveVector
-- doesn't wipe Humanoid.MoveDirection (CombatClient requires MoveDirection.Magnitude > 0.1 for sprint anim).
pcall(function()
	RunService:BindToRenderStep(LAB_RENDER_BIND, Enum.RenderPriority.Character.Value + 5, function()
		if State.Destroyed or getgenv().__LINK_START_AIO_GEN ~= MY_AIO_GEN then
			pcall(function() RunService:UnbindFromRenderStep(LAB_RENDER_BIND) end)
			return
		end
		if LabRunState.Running and LabRunState.MoveDir then
			local _, hum, _ = labGetCharParts()
			if hum then
				hum:Move(LabRunState.MoveDir, false)
				if LabRunState.SpamJump then
					hum.Jump = true
				end
			end
		end
	end)
end)
track(RunService.Heartbeat:Connect(function()
	if not State.Destroyed and LabRunState.Running and LabRunState.MoveDir then
		local _, hum, _ = labGetCharParts()
		if hum then
			hum:Move(LabRunState.MoveDir, false)
			if LabRunState.SpamJump and hum.FloorMaterial ~= Enum.Material.Air then
				hum.Jump = true
			end
		end
	end
end))

local function labStopMove()
	LabRunState.MoveDir = nil
	LabRunState.SpamJump = false
	if State.Destroyed then
		pcall(function() RunService:UnbindFromRenderStep(LAB_RENDER_BIND) end)
	end
	local _, hum, hrp = labGetCharParts()
	if hum and hrp then
		pcall(function()
			hum:Move(Vector3.zero, false)
			hum:MoveTo(hrp.Position)
		end)
	end
end

local function labUpdateUI()
	if State.Destroyed then return end
	local _, _, hrp = labGetCharParts()
	local distStr = (hrp and LabRunState.TargetPos) and string.format("%dm", math.floor(labHorizontalDist(hrp.Position, LabRunState.TargetPos) + 0.5)) or "--"
	if LabRunBtn and LabRunBtn.Parent then
		if LabRunState.Running then
			LabRunBtn.BackgroundColor3 = Color3.fromRGB(185, 118, 36)
			LabRunBtn.Text = string.format("Stop [F10] (%s)", distStr)
		else
			LabRunBtn.BackgroundColor3 = Color3.fromRGB(40, 118, 72)
			LabRunBtn.Text = "Start [F10]"
		end
	end
	if GoFishBtn and GoFishBtn.Parent then
		if LabRunState.Running and LabRunState.StartFishOnArrive then
			GoFishBtn.BackgroundColor3 = Color3.fromRGB(185, 118, 36)
			GoFishBtn.Text = "GO FISH..."
		else
			GoFishBtn.BackgroundColor3 = Color3.fromRGB(28, 138, 135)
			GoFishBtn.Text = "GO FISH"
		end
	end
	if SellFishBtn and SellFishBtn.Parent then
		if LabRunState.Running and LabRunState.SellFishOnArrive then
			SellFishBtn.BackgroundColor3 = Color3.fromRGB(205, 138, 36)
			SellFishBtn.Text = "SELLING..."
		else
			SellFishBtn.BackgroundColor3 = Color3.fromRGB(165, 118, 32)
			SellFishBtn.Text = "SELL FISH"
		end
	end
	if LabRunLbl and LabRunLbl.Parent then
		LabRunLbl.Text = string.format("Target: %s (%s)\nStatus: %s", LabRunState.TargetLabel ~= "" and LabRunState.TargetLabel or "None", distStr, LabRunState.Status)
	end
	for _, entry in ipairs(DestButtons) do
		local isSel = (LabRunState.Selected == entry.dest)
		if isSel and LabRunState.Running then
			entry.btn.BackgroundColor3 = Color3.fromRGB(185, 118, 36)
		elseif isSel then
			entry.btn.BackgroundColor3 = Color3.fromRGB(46, 112, 185)
		elseif entry.dest.tag == "LAB" then
			entry.btn.BackgroundColor3 = Color3.fromRGB(78, 48, 112)
		elseif entry.dest.tag == "FISH" then
			entry.btn.BackgroundColor3 = Color3.fromRGB(34, 88, 108)
		elseif entry.dest.tag == "TOWN" then
			entry.btn.BackgroundColor3 = Color3.fromRGB(36, 78, 56)
		else
			entry.btn.BackgroundColor3 = Color3.fromRGB(34, 38, 50)
		end
	end
end

local function labStopAutoRun(reason, arrivedFinal)
	local wantFish = arrivedFinal == true and LabRunState.StartFishOnArrive == true and not State.Destroyed
	local wantSell = arrivedFinal == true and LabRunState.SellFishOnArrive == true and not State.Destroyed
	LabRunState.Token += 1
	LabRunState.Running = false
	LabRunState.StartFishOnArrive = false
	LabRunState.SellFishOnArrive = false
	LabRunState.Status = wantFish and "Arrived — AutoFish ON!"
		or (wantSell and "Arrived — Selling all fish..." or (reason or "Stopped"))
	labSetSprint(false)
	labStopMove()
	if wantFish then
		if State._setAutoFish then
			pcall(State._setAutoFish, true)
		end
	elseif wantSell then
		if State._sellAllFishNow then
			task.spawn(function()
				local ok, soldCount = pcall(State._sellAllFishNow)
				if not State.Destroyed and not LabRunState.Running then
					LabRunState.Status = (ok and typeof(soldCount) == "number" and soldCount > 0)
						and ("Sold " .. tostring(soldCount) .. " fish drop type(s)!")
						or "At Shop (no fish drops left)"
					labUpdateUI()
				end
			end)
		end
	end
	labUpdateUI()
end

local function labComputeChunk(startPos, goalPos)
	local path = PathfindingService:CreatePath({
		AgentRadius = 3.0,
		AgentHeight = 5.5,
		AgentCanJump = true,
		AgentCanClimb = true,
		WaypointSpacing = 10,
	})
	local ok = pcall(function() path:ComputeAsync(startPos, goalPos) end)
	if ok and path.Status == Enum.PathStatus.Success then
		local wps = path:GetWaypoints()
		if #wps >= 2 then return wps end
	end
	return nil
end

local function labPathLength(wps)
	local total = 0
	for i = 2, #wps do
		total += (wps[i].Position - wps[i - 1].Position).Magnitude
	end
	return total
end

-- Classifies terrain/obstacles ahead with zero hesitation:
--   * ANY slight uphill slope (>= ~10 deg / Normal.Y < 0.985 or >= 0.45 stud rise) -> jump immediately & spam jump!
--   * ANY short/jumpable wall, fence, rock, or terrace (clear or sloped at jump crest Y+5.2) -> jump immediately!
--   * ONLY unjumpable solid tall walls (sheer Normal.Y < 0.12 at chest Y+1.0, crest Y+5.2, AND tall Y+8.2) -> steer around!
local function labAvoidSteer(hrp, desiredDir, char)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = char and { char } or {}
	params.IgnoreWater = true

	local function rayProbe(origin, dir, dist)
		local hit = Workspace:Raycast(origin, dir * dist, params)
		if not hit or not hit.Instance or not hit.Instance.CanCollide then
			return dist, "none", 1, nil
		end
		local ny = hit.Normal.Y
		if ny >= 0.985 then
			return dist, "flat", ny, hit
		elseif ny >= 0.12 then
			return hit.Distance, "slope", ny, hit
		else
			return hit.Distance, "wall", ny, hit
		end
	end

	local feetY = hrp.Position.Y - 3.0
	local ankle = hrp.Position + Vector3.new(0, -2.2, 0)
	local shin = hrp.Position + Vector3.new(0, -1.1, 0)
	local chest = hrp.Position + Vector3.new(0, 1.0, 0)
	local jumpCrest = hrp.Position + Vector3.new(0, 5.2, 0) -- ~8.2 studs above feet (jumpable wall cutoff)
	local tallWall = hrp.Position + Vector3.new(0, 8.2, 0)  -- ~11.2 studs above feet (true solid tall wall)

	local ankleDist, ankleKind = rayProbe(ankle, desiredDir, 9.5)
	local shinDist, shinKind = rayProbe(shin, desiredDir, 10.5)
	local chestDist, chestKind = rayProbe(chest, desiredDir, 13.5)
	local crestDist, crestKind = rayProbe(jumpCrest, desiredDir, 11.5)
	local tallDist, tallKind = rayProbe(tallWall, desiredDir, 11.5)

	-- Ground slope probes right underfoot, 3.5 studs ahead, and 7.5 studs ahead
	local anySlope = false
	for _, lookDist in ipairs({ 0, 3.5, 7.5 }) do
		local gOrigin = hrp.Position + desiredDir * lookDist + Vector3.new(0, 6.5, 0)
		local gHit = Workspace:Raycast(gOrigin, Vector3.new(0, -12, 0), params)
		if gHit and gHit.Instance and gHit.Instance.CanCollide then
			local rise = gHit.Position.Y - feetY
			-- Even a slight uphill tilt (Normal.Y < 0.985 tilting against desiredDir) or >= 0.45 stud rise -> jump immediately!
			if (gHit.Normal.Y < 0.985 and gHit.Normal.Y >= 0.12 and gHit.Normal:Dot(desiredDir) < -0.03) or (lookDist > 0 and rise >= 0.45) then
				anySlope = true
				break
			end
		end
	end

	local isSolidUnjumpableWall = (chestKind == "wall" and chestDist < 12.5)
		and (crestKind == "wall" and crestDist < 11.5)
		and (tallKind == "wall" and tallDist < 11.5)

	-- 1. Not a tall solid wall: jump immediately on ANY slope OR ANY jumpable wall/ledge/rock/fence!
	if not isSolidUnjumpableWall then
		local hitAnySlope = anySlope or ankleKind == "slope" or shinKind == "slope" or (chestKind == "slope" and chestDist < 12)
		local hitJumpableWall = (ankleKind == "wall" and ankleDist < 9.5)
			or (shinKind == "wall" and shinDist < 10.0)
			or (chestKind == "wall" and chestDist < 10.0)
		if hitAnySlope or hitJumpableWall then
			return desiredDir, true, true
		end
		return desiredDir, false, false
	end

	-- 2. True tall unjumpable solid wall ahead -> steer around via left/right whiskers
	local bestDir = desiredDir
	local bestScore = -1
	local bestClimb = false
	local angles = { 28, -28, 55, -55, 82, -82 }
	for _, deg in ipairs(angles) do
		local rad = math.rad(deg)
		local c, s = math.cos(rad), math.sin(rad)
		local testDir = Vector3.new(desiredDir.X * c - desiredDir.Z * s, 0, desiredDir.X * s + desiredDir.Z * c).Unit
		local cDist, cKind = rayProbe(chest, testDir, 22)
		local crDist, crKind = rayProbe(jumpCrest, testDir, 16)
		local tDist, tKind = rayProbe(tallWall, testDir, 16)
		local whiskerTallWall = (cKind == "wall") and (crKind == "wall" and crDist < cDist + 4) and (tKind == "wall" and tDist < cDist + 4)
		local effClear = whiskerTallWall and cDist or 22
		local score = effClear - math.abs(deg) * 0.08
		if score > bestScore then
			bestScore = score
			bestDir = testDir
			bestClimb = (not whiskerTallWall) and ((cKind == "slope" and cDist < 11) or (cKind == "wall" and cDist < 10))
		end
	end
	return bestDir, bestClimb, false
end

local function labComputeBestPath(startPos, targetPos, distToGoal, char, hrp, forcePathfind)
	local flat = Vector3.new(targetPos.X - startPos.X, 0, targetPos.Z - startPos.Z)
	if flat.Magnitude < 0.01 then return nil end
	local flatDir = flat.Unit
	local rightDir = Vector3.new(-flatDir.Z, 0, flatDir.X)

	-- Outside caves: if a climbable mountain slope is right in front of us, skip long pathfinder detours and climb straight up
	if hrp and not forcePathfind then
		local _, _, isSlopeClimb = labAvoidSteer(hrp, flatDir, char)
		if isSlopeClimb then return nil end
	end

	local ranges = distToGoal <= 180 and { distToGoal } or { 180, 110, 65 }
	local offsets = { 0, 22, -22 }
	for _, r in ipairs(ranges) do
		local d = math.min(r, distToGoal)
		for _, off in ipairs(offsets) do
			if d == distToGoal and off ~= 0 then break end
			local goal = forcePathfind and targetPos or labSnapToGround(startPos + flatDir * d + rightDir * off, char)
			local wps = labComputeChunk(startPos, goal)
			if wps then
				if forcePathfind then return wps end
				-- Reject huge detours (>1.6x straight distance) so we climb over hills instead of looping miles around
				local direct = (Vector3.new(goal.X, 0, goal.Z) - Vector3.new(startPos.X, 0, startPos.Z)).Magnitude
				if direct < 20 or labPathLength(wps) <= direct * 1.6 then
					return wps
				end
			end
		end
	end
	return nil
end

local GROTTO_MOUTH_POS = Vector3.new(-635.1, 3.5, -322.9)
local GROTTO_INSIDE_POS = Vector3.new(-583.1, 3.2, -458.6)

local function labBuildStages(hrpPos)
	local sel = LabRunState.Selected
	if not sel then return {} end
	local stages = {}

	-- If currently inside Waterfall Grotto and running to any outside destination on Floor 2, exit via cave mouth first
	local inGrottoNow = (game.PlaceId == 79696697291467)
		and hrpPos
		and hrpPos.Z < -332
		and labHorizontalDist(hrpPos, GROTTO_INSIDE_POS) < 135
	if inGrottoNow and sel.name ~= "Waterfall Grotto" then
		table.insert(stages, { label = "Exiting Grotto Entrance", pos = GROTTO_MOUTH_POS, reach = 8, insideCave = true })
	end

	if typeof(sel.route) == "table" and #sel.route > 0 then
		-- If already inside past the mouth, skip Stage 1 entrance and go straight to the inner spot
		local startIdx = (inGrottoNow and #sel.route >= 2) and 2 or 1
		for i = startIdx, #sel.route do
			local st = sel.route[i]
			table.insert(stages, {
				label = st.label or sel.name,
				pos = st.pos,
				reach = st.reach or 12,
				insideCave = st.insideCave == true,
			})
		end
	else
		local label, pos = labResolveSelected()
		if pos then
			table.insert(stages, { label = label, pos = pos, reach = 14, isF3Lab = sel.isF3Lab })
		end
	end
	return stages
end

local function labRunLoop(myToken)
	local wpReach = 6.5
	local lastProgressPos = nil
	local lastProgressTime = os.clock()
	local stuckCount = 0

	local _, _, initHrp = labGetCharParts()
	local stages = labBuildStages(initHrp and initHrp.Position or nil)
	if #stages == 0 then
		labStopAutoRun("No target selected")
		return
	end
	local stageIdx = 1

	while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN and LabRunState.Running and LabRunState.Token == myToken do
		if State.SafeNoclip then
			State.SafeNoclip = false
			if restoreNoclippedWorldParts then pcall(restoreNoclippedWorldParts) end
			pcall(refreshAllButtons)
		end
		local stage = stages[stageIdx]
		if not stage then
			labStopAutoRun("Arrived")
			return
		end
		local label = stage.label
		local targetPos = stage.pos
		local stopDist = stage.reach or 14
		local forcePathfind = stage.insideCave == true
		if stage.isF3Lab and game.PlaceId == 95274786237968 then
			local liveGate = labResolveF3GateOut()
			if liveGate then
				targetPos = liveGate
				label = "Labyrinth (Gate Front)"
			end
		elseif LabRunState.SellFishOnArrive and stageIdx == #stages and State._findNearestShopNpc then
			local liveNpc, _, livePos, liveName = State._findNearestShopNpc(600)
			if liveNpc and typeof(livePos) == "Vector3" then
				targetPos = livePos
				label = "Shop: " .. tostring(liveName or liveNpc.Name)
				stopDist = 9
			end
		end
		LabRunState.TargetLabel = label
		LabRunState.TargetPos = targetPos

		local char, hum, hrp = labGetCharParts()
		if not char or not hum or not hrp then
			LabRunState.Status = "Waiting for character..."
			labUpdateUI()
			task.wait(0.5)
			continue
		end

		local distToGoal = labHorizontalDist(hrp.Position, targetPos)
		if distToGoal <= stopDist then
			if stageIdx < #stages then
				stageIdx += 1
				stuckCount = 0
				lastProgressPos = hrp.Position
				lastProgressTime = os.clock()
				continue
			end
			labStopAutoRun("Arrived at " .. label, true)
			return
		end

		labSetSprint(true)
		local wps = labComputeBestPath(hrp.Position, targetPos, distToGoal, char, hrp, forcePathfind)
		if wps then
			LabRunState.Status = "Running (Pathfind)"
			labUpdateUI()
			local advancedStage = false
			for i = 2, #wps do
				if State.Destroyed or getgenv().__LINK_START_AIO_GEN ~= MY_AIO_GEN or not LabRunState.Running or LabRunState.Token ~= myToken then
					labSetSprint(false)
					labStopMove()
					return
				end
				char, hum, hrp = labGetCharParts()
				if not char or not hum or not hrp then break end
				if stage.isF3Lab and game.PlaceId == 95274786237968 then
					local liveGate = labResolveF3GateOut()
					if liveGate then
						targetPos = liveGate
						LabRunState.TargetPos = liveGate
						LabRunState.TargetLabel = "Labyrinth (Gate Front)"
					end
				end
				if labHorizontalDist(hrp.Position, targetPos) <= stopDist then
					if stageIdx < #stages then
						stageIdx += 1
						advancedStage = true
						break
					end
					labStopAutoRun("Arrived at " .. label, true)
					return
				end
				labSetSprint(true)
				local wp = wps[i]
				if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
				labDriveToward(wp.Position, hrp)
				local wpStart = os.clock()
				while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN and LabRunState.Running and LabRunState.Token == myToken do
					char, hum, hrp = labGetCharParts()
					if not char or not hum or not hrp then break end
					if labHorizontalDist(hrp.Position, targetPos) <= stopDist then
						if stageIdx < #stages then
							stageIdx += 1
							advancedStage = true
							break
						end
						labStopAutoRun("Arrived at " .. label, true)
						return
					end
					if labHorizontalDist(hrp.Position, wp.Position) <= wpReach then
						stuckCount = 0
						break
					end
					local toWp = Vector3.new(wp.Position.X - hrp.Position.X, 0, wp.Position.Z - hrp.Position.Z)
					if toWp.Magnitude > 2 and not forcePathfind then
						local steerDir, shouldJump, isClimbing = labAvoidSteer(hrp, toWp.Unit, char)
						LabRunState.SpamJump = shouldJump
						if shouldJump then
							hum.Jump = true
						end
						if isClimbing then
							LabRunState.Status = "Jumping slope/ledge..."
						end
						LabRunState.MoveDir = steerDir
					else
						LabRunState.SpamJump = false
						labDriveToward(wp.Position, hrp)
					end
					if os.clock() - wpStart > 3.5 then
						hum.Jump = true
						break
					end
					if os.clock() - lastProgressTime >= 1.25 then
						-- Check full 3D progress so vertical mountain climbing isn't mistaken for being stuck
						if lastProgressPos and (hrp.Position - lastProgressPos).Magnitude < 2.5 then
							stuckCount += 1
							LabRunState.Status = "Avoiding solid wall..."
							LabRunState.SpamJump = false
							hum.Jump = true
							if stuckCount >= 2 then
								local side = hrp.CFrame.RightVector * ((stuckCount % 2 == 0) and 1 or -1)
								LabRunState.MoveDir = Vector3.new(side.X, 0, side.Z).Unit
								task.wait(0.45)
								stuckCount = 0
								break
							end
						else
							stuckCount = 0
						end
						lastProgressPos = hrp.Position
						lastProgressTime = os.clock()
						labUpdateUI()
					end
					task.wait(0.04)
				end
				if advancedStage then break end
			end
		else
			-- Direct mountain-climber & solid-wall avoidance mode
			local segStart = os.clock()
			while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN and LabRunState.Running and LabRunState.Token == myToken and (os.clock() - segStart) < 2.0 do
				char, hum, hrp = labGetCharParts()
				if not char or not hum or not hrp then break end
				if labHorizontalDist(hrp.Position, targetPos) <= stopDist then
					if stageIdx < #stages then
						stageIdx += 1
						break
					end
					labStopAutoRun("Arrived at " .. label, true)
					return
				end
				labSetSprint(true)
				local flat = Vector3.new(targetPos.X - hrp.Position.X, 0, targetPos.Z - hrp.Position.Z)
				local flatDir = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
				local steerDir, shouldJump, isClimbing = labAvoidSteer(hrp, flatDir, char)
				LabRunState.SpamJump = shouldJump
				if shouldJump then
					hum.Jump = true
				end
				LabRunState.Status = isClimbing and "Jumping slope/ledge..." or "Running (Avoid)"
				LabRunState.MoveDir = steerDir
				if os.clock() - lastProgressTime >= 1.25 then
					if lastProgressPos and (hrp.Position - lastProgressPos).Magnitude < 2.5 then
						stuckCount += 1
						LabRunState.Status = "Avoiding solid wall..."
						LabRunState.SpamJump = false
						local side = hrp.CFrame.RightVector * ((stuckCount % 2 == 0) and 1 or -1)
						LabRunState.MoveDir = Vector3.new(side.X, 0, side.Z).Unit
						task.wait(0.5)
						break
					end
					lastProgressPos = hrp.Position
					lastProgressTime = os.clock()
					labUpdateUI()
				end
				task.wait(0.04)
			end
		end
		task.wait(0.03)
	end
end

local function labStartTo(dest, startFishOnArrive, sellFishOnArrive)
	if State.Destroyed or not dest then return end
	if State.SafeNoclip then
		State.SafeNoclip = false
		if restoreNoclippedWorldParts then pcall(restoreNoclippedWorldParts) end
		pcall(refreshAllButtons)
		pcall(saveSettings)
	end
	if (startFishOnArrive or sellFishOnArrive) and State.AutoFish then
		if State._setAutoFish then
			pcall(State._setAutoFish, false)
		else
			State.AutoFish = false
			setReelMouse(false)
			pcall(refreshAllButtons)
		end
	end
	LabRunState.StartFishOnArrive = startFishOnArrive == true
	LabRunState.SellFishOnArrive = sellFishOnArrive == true
	LabRunState.Selected = dest
	LabRunState.TargetLabel = dest.name
	LabRunState.TargetPos = dest.pos
	LabRunState.Token += 1
	LabRunState.Running = true
	LabRunState.Status = startFishOnArrive and "Going to fish..."
		or (sellFishOnArrive and "Going to nearest shop..." or "Starting...")
	labUpdateUI()
	task.spawn(labRunLoop, LabRunState.Token)
end

local function labFindFishDest()
	for _, d in ipairs(floorDests) do
		if d.name == "Waterfall Grotto" then return d end
	end
	for _, d in ipairs(floorDests) do
		if d.tag == "FISH" or d.name == "The Lake" then return d end
	end
	return floorDests[1]
end

local function labFindNearestShopDest()
	local _, _, hrp = labGetCharParts()
	if State._findNearestShopNpc then
		local npc, _, pos, dispName = State._findNearestShopNpc(2500)
		if npc and typeof(pos) == "Vector3" then
			return { name = "Shop: " .. tostring(dispName or npc.Name), pos = pos }
		end
	end
	-- Fallback when town shopkeepers are streamed out: head to nearest town, then snap live as shop NPC streams in
	local bestTown, bestDist = nil, math.huge
	for _, d in ipairs(floorDests) do
		if d.tag == "TOWN" and typeof(d.pos) == "Vector3" then
			local dist = hrp and labHorizontalDist(hrp.Position, d.pos) or 0
			if dist < bestDist then
				bestDist = dist
				bestTown = d
			end
		end
	end
	return bestTown or floorDests[1]
end

track(GoFishBtn.MouseButton1Click:Connect(function()
	if LabRunState.Running and LabRunState.StartFishOnArrive then
		labStopAutoRun("Paused")
		return
	end
	local fishDest = labFindFishDest()
	if fishDest then
		labStartTo(fishDest, true, false)
	end
end))

track(SellFishBtn.MouseButton1Click:Connect(function()
	if LabRunState.Running and LabRunState.SellFishOnArrive then
		labStopAutoRun("Paused")
		return
	end
	-- Turn off AutoFish and Disable 3D Rendering when starting SELL FISH
	if State.AutoFish then
		if State._setAutoFish then
			pcall(State._setAutoFish, false)
		else
			State.AutoFish = false
		end
	end
	if State.DisableRendering then
		State.DisableRendering = false
		applyDisableRendering(false)
		refreshAllButtons()
		saveSettings(true)
	end
	-- Put away fishing rod (if held) and draw sword to defend on the way
	task.spawn(function()
		local char = LocalPlayer.Character
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		if char and char:GetAttribute("HeldItem") ~= nil then
			local invReq = rem and rem:FindFirstChild("InventoryRequest")
			if invReq and invReq:IsA("RemoteEvent") then
				pcall(function() invReq:FireServer("Hold", nil) end)
				task.wait(0.12)
			end
		end
		local wepId = LocalPlayer:GetAttribute("WeaponId")
		if typeof(wepId) == "string" and wepId ~= "" and char and char:GetAttribute("Sheathed") == true then
			if CombatRequest and CombatRequest:IsA("RemoteEvent") then
				pcall(function() CombatRequest:FireServer("Sheathe", false) end)
			end
		end
	end)
	-- If already right next to a shop NPC, sell immediately without moving
	if State._findNearestShopNpc and State._sellAllFishNow then
		local nearNpc = State._findNearestShopNpc(14.5)
		if nearNpc then
			LabRunState.Status = "Selling all fish..."
			labUpdateUI()
			task.spawn(function()
				local ok, soldCount = pcall(State._sellAllFishNow)
				if not State.Destroyed then
					LabRunState.Status = (ok and typeof(soldCount) == "number" and soldCount > 0)
						and ("Sold " .. tostring(soldCount) .. " fish drop type(s)!")
						or "No fish drops to sell"
					labUpdateUI()
				end
			end)
			return
		end
	end
	local shopDest = labFindNearestShopDest()
	if shopDest then
		labStartTo(shopDest, false, true)
	end
end))

-- Expose Auto-Run / Go Fish / Sell Fish hooks for Admin Panel command inbox
State._getRunStatus = function()
	if LabRunState.Running then
		return tostring(LabRunState.Status or "Running")
	end
	return ""
end

State._goFishNow = function()
	if State.Destroyed then return false, "Destroyed" end
	local fishDest = labFindFishDest()
	if not fishDest then return false, "No fishing spot on this floor" end
	labStartTo(fishDest, true, false)
	return true, "Running to " .. tostring(fishDest.name or "fishing spot")
end

State._sellFishRunNow = function()
	if State.Destroyed then return false, "Destroyed" end
	if State.AutoFish then
		if State._setAutoFish then
			pcall(State._setAutoFish, false)
		else
			State.AutoFish = false
		end
	end
	if State.DisableRendering then
		State.DisableRendering = false
		applyDisableRendering(false)
		refreshAllButtons()
		saveSettings(true)
	end
	task.spawn(function()
		local char = LocalPlayer.Character
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		if char and char:GetAttribute("HeldItem") ~= nil then
			local invReq = rem and rem:FindFirstChild("InventoryRequest")
			if invReq and invReq:IsA("RemoteEvent") then
				pcall(function() invReq:FireServer("Hold", nil) end)
				task.wait(0.12)
			end
		end
		local wepId = LocalPlayer:GetAttribute("WeaponId")
		if typeof(wepId) == "string" and wepId ~= "" and char and char:GetAttribute("Sheathed") == true then
			if CombatRequest and CombatRequest:IsA("RemoteEvent") then
				pcall(function() CombatRequest:FireServer("Sheathe", false) end)
			end
		end
	end)
	if State._findNearestShopNpc and State._sellAllFishNow then
		local nearNpc = State._findNearestShopNpc(14.5)
		if nearNpc then
			LabRunState.Status = "Selling all fish..."
			labUpdateUI()
			task.spawn(function()
				local ok, soldCount = pcall(State._sellAllFishNow)
				if not State.Destroyed then
					LabRunState.Status = (ok and typeof(soldCount) == "number" and soldCount > 0)
						and ("Sold " .. tostring(soldCount) .. " fish drop type(s)!")
						or "No fish drops to sell"
					labUpdateUI()
				end
			end)
			return true, "Selling at nearby NPC"
		end
	end
	local shopDest = labFindNearestShopDest()
	if not shopDest then return false, "No shop found" end
	labStartTo(shopDest, false, true)
	return true, "Running to " .. tostring(shopDest.name or "shop")
end

State._stopRunNow = function()
	labStopAutoRun("Stopped (Panel)")
	return true, "Stopped auto-run"
end

local function labToggleAutoRun()
	if State.Destroyed then return end
	if LabRunState.Running then
		labStopAutoRun("Paused")
	else
		labStartTo(LabRunState.Selected or floorDests[1])
	end
end

local copyFlashUntil = 0
local function copyToClipboardSafe(str)
	if typeof(setclipboard) == "function" then
		local ok = pcall(setclipboard, str)
		if ok then return true end
	end
	if typeof(toclipboard) == "function" then
		local ok = pcall(toclipboard, str)
		if ok then return true end
	end
	if typeof(Clipboard) == "table" and typeof(Clipboard.set) == "function" then
		local ok = pcall(Clipboard.set, str)
		if ok then return true end
	end
	return false
end

track(CopyPosBtn.MouseButton1Click:Connect(function()
	local _, _, hrp = labGetCharParts()
	if not hrp then
		CopyPosBtn.Text = "Copy Pos: No Character"
		return
	end
	local p = hrp.Position
	local vecStr = string.format("Vector3.new(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
	local ok = copyToClipboardSafe(vecStr)
	copyFlashUntil = os.clock() + 1.8
	CopyPosBtn.BackgroundColor3 = ok and Color3.fromRGB(38, 128, 76) or Color3.fromRGB(145, 85, 35)
	CopyPosBtn.Text = (ok and "Copied: " or "Pos: ") .. vecStr
end))

local lastPosTick = 0
track(RunService.Heartbeat:Connect(function()
	if State.Destroyed then return end
	local now = os.clock()
	if now - lastPosTick < 0.25 or now < copyFlashUntil then return end
	lastPosTick = now
	if CopyPosBtn and CopyPosBtn.Parent then
		CopyPosBtn.BackgroundColor3 = Color3.fromRGB(46, 62, 92)
		local _, _, hrp = labGetCharParts()
		if hrp then
			local p = hrp.Position
			CopyPosBtn.Text = string.format("Copy Pos: (%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
		else
			CopyPosBtn.Text = "Copy Pos: (--, --, --)"
		end
	end
end))

local function layoutDestButtons()
	local q = (SearchBox.Text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	local y = 151
	for _, entry in ipairs(DestButtons) do
		local show = (q == "") or entry.dest.name:lower():find(q, 1, true) ~= nil
		entry.btn.Visible = show
		if show then
			entry.btn.Position = UDim2.fromOffset(0, y)
			y += 28
		end
	end
end

for _, dest in ipairs(floorDests) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 24)
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 11
	btn.TextColor3 = Color3.fromRGB(240, 246, 255)
	btn.TextXAlignment = Enum.TextXAlignment.Left
	local prefix = dest.tag and ("[" .. dest.tag .. "] ") or ""
	btn.Text = "  " .. prefix .. dest.name
	btn.Parent = RunPage
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 5)
	bc.Parent = btn

	table.insert(DestButtons, { dest = dest, btn = btn })
	track(btn.MouseButton1Click:Connect(function()
		if LabRunState.Running and LabRunState.Selected == dest then
			labStopAutoRun("Paused")
		else
			labStartTo(dest)
		end
	end))
end

layoutDestButtons()
labUpdateUI()

track(SearchBox:GetPropertyChangedSignal("Text"):Connect(layoutDestButtons))
State._labToggleAutoRun = labToggleAutoRun
State._labStopAutoRun = labStopAutoRun
track(LabRunBtn.MouseButton1Click:Connect(labToggleAutoRun))
end)()

-- Auto-Sell Every Fishing Drop When Near Shop NPC (protects Cardinal Hearts / LifeCrystal, equipped, & locked items)
;(function()
	local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local InvReq = Remotes and Remotes:FindFirstChild("InventoryRequest")
	local InvEvt = Remotes and Remotes:FindFirstChild("InventoryEvent")
	local QuestReq = Remotes and Remotes:FindFirstChild("QuestRequest")
	local QuestEvt = Remotes and Remotes:FindFirstChild("QuestEvent")
	if not (InvReq and InvReq:IsA("RemoteEvent")) then
		return
	end

	local npcDataTbl, shopDataTbl = nil, nil
	local fishDropSet = nil
	local activeOpenShopId = nil
	local lastDialogue = nil

	if InvEvt and InvEvt:IsA("RemoteEvent") then
		track(InvEvt.OnClientEvent:Connect(function(ev, arg)
			if ev == "OpenShop" and typeof(arg) == "string" then
				activeOpenShopId = arg
			end
		end))
	end

	if QuestEvt and QuestEvt:IsA("RemoteEvent") then
		track(QuestEvt.OnClientEvent:Connect(function(ev, npcId, nodeId, _, questList)
			if ev == "Dialogue" and typeof(npcId) == "string" and typeof(nodeId) == "string" then
				if nodeId == "End" then
					lastDialogue = nil
				else
					lastDialogue = {
						npc = npcId,
						node = nodeId,
						questCount = (typeof(questList) == "table") and #questList or 0,
						at = os.clock(),
					}
				end
			end
		end))
	end

	local NON_SELL_KINDS = {
		Tool = true,
		Weapon = true,
		Armor = true,
		Accessory = true,
		Cape = true,
		Familiar = true,
		Mount = true,
	}

	local function ensureSellTables()
		if not npcDataTbl and Shared then
			local m = Shared:FindFirstChild("NPCData")
			if m and m:IsA("ModuleScript") then
				local ok, mod = pcall(require, m)
				restoreCap()
				if ok and typeof(mod) == "table" then npcDataTbl = mod end
			end
		end
		if not shopDataTbl and Shared then
			local m = Shared:FindFirstChild("ShopData")
			if m and m:IsA("ModuleScript") then
				local ok, mod = pcall(require, m)
				restoreCap()
				if ok and typeof(mod) == "table" then shopDataTbl = mod end
			end
		end
		if not _invStateMod then
			local ps = LocalPlayer:FindFirstChild("PlayerScripts")
			local mod = ps and ps:FindFirstChild("InventoryState")
			if mod and mod:IsA("ModuleScript") then
				local ok, res = pcall(require, mod)
				restoreCap()
				if ok and typeof(res) == "table" then _invStateMod = res end
			end
		end
		if not fishDropSet then
			local ids = getAllFishableIds()
			if typeof(ids) == "table" and #ids > 0 then
				fishDropSet = {}
				for _, id in ipairs(ids) do
					fishDropSet[id] = true
				end
			end
		end
	end

	local function collectSellableFishPlan(keepCount)
		ensureSellTables()
		if not (_invStateMod and typeof(_invStateMod.items) == "table" and fishDropSet) then
			return {}
		end
		local itemsTbl = ensureItemDataLoaded()
		local isEqFn = typeof(_invStateMod.isEquipped) == "function" and _invStateMod.isEquipped or nil
		local seenId = {}
		local entries = {}
		for _, it in ipairs(_invStateMod.items) do
			if typeof(it) == "table" and typeof(it.id) == "string" and typeof(it.uid) == "string" then
				if fishDropSet[it.id] and not seenId[it.id] and not it.locked then
					local equipped = false
					if isEqFn then
						local okE, eq = pcall(isEqFn, it.uid)
						equipped = okE and eq == true
					end
					if not equipped then
						local info = itemsTbl and itemsTbl[it.id]
						local canSell = true
						local sellPrice = 0
						local tradeable = true
						if typeof(info) == "table" then
							local blockedByBound = (info.bound == true) and (info.shopSale ~= true)
							sellPrice = tonumber(info.sell) or 0
							tradeable = (info.bound ~= true)
							if NON_SELL_KINDS[info.kind] or blockedByBound or info.commandOnly or sellPrice <= 0 then
								canSell = false
							end
						end
						if canSell then
							seenId[it.id] = true
							local cnt = math.max(1, math.floor(tonumber(it.count) or 1))
							table.insert(entries, {
								uid = it.uid,
								id = it.id,
								count = cnt,
								sell = sellPrice,
								tradeable = tradeable,
							})
						end
					end
				end
			end
		end

		local reserved = {}
		local needKeep = math.max(0, math.floor(tonumber(keepCount) or 0))
		if needKeep > 0 then
			local tradeList = {}
			for _, e in ipairs(entries) do
				if e.tradeable then
					table.insert(tradeList, e)
				end
			end
			table.sort(tradeList, function(a, b)
				if a.sell ~= b.sell then return a.sell < b.sell end
				return a.count < b.count
			end)
			for _, e in ipairs(tradeList) do
				if needKeep <= 0 then break end
				local take = math.min(e.count, needKeep)
				if take > 0 then
					reserved[e.uid] = take
					needKeep -= take
				end
			end
		end

		local plan = {}
		for _, e in ipairs(entries) do
			local res = reserved[e.uid] or 0
			local toSell = e.count - res
			if res == 0 then
				table.insert(plan, { uid = e.uid, qty = "All" })
			elseif toSell > 0 then
				table.insert(plan, { uid = e.uid, qty = toSell })
			end
		end
		return plan
	end

	local function findNearbyShopNpc(maxDist)
		ensureSellTables()
		local char = LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local villagers = Workspace:FindFirstChild("ClientVillagers")
		if not (hrp and villagers and npcDataTbl and shopDataTbl) then
			return nil, nil, nil
		end
		local bestNpc, bestShopId, bestPrompt = nil, nil, nil
		local bestDist = maxDist or 14.5
		for _, npc in ipairs(villagers:GetChildren()) do
			if npc:IsA("Model") then
				local entry = npcDataTbl[npc.Name]
				local sId = (typeof(entry) == "table" and typeof(entry.shop) == "string") and entry.shop or nil
				if sId and shopDataTbl[sId] ~= nil then
					local okP, piv = pcall(function() return npc:GetPivot().Position end)
					if okP and typeof(piv) == "Vector3" then
						local d = (piv - hrp.Position).Magnitude
						if d <= bestDist then
							bestDist = d
							bestNpc = npc
							bestShopId = sId
							bestPrompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
						end
					end
				end
			end
		end
		return bestNpc, bestShopId, bestPrompt
	end

	local function findOpenShopResponseIndex(npcName, nodeName, questCount)
		if not npcDataTbl then return nil end
		local entry = npcDataTbl[npcName]
		local nodes = typeof(entry) == "table" and entry.nodes
		local node = typeof(nodes) == "table" and (nodes[nodeName] or nodes.Start)
		local resps = typeof(node) == "table" and node.responses
		if typeof(resps) ~= "table" then return nil end
		for idx, r in ipairs(resps) do
			if typeof(r) == "table" and r.action == "OpenShop" then
				return (questCount or 0) + idx
			end
		end
		return nil
	end

	local lastSellAttemptAt = 0
	local function executeSellNearNpc(ignoreToggle)
		if State.Destroyed or LocalPlayer:GetAttribute("InWorld") ~= true then return 0 end
		if not ignoreToggle and not State.AutoSellFish then return 0 end
		local keepCount = tonumber(State.KeepFishReserve) or 0
		local plan = collectSellableFishPlan(keepCount)
		if #plan == 0 then return 0 end
		local npc, shopId, prompt = findNearbyShopNpc(15.0)
		if not (npc and shopId) then return 0 end
		lastSellAttemptAt = os.clock()
		local initialCount = #plan
		local function runSellPlan(itemsToSell, targetShopId)
			for _, item in ipairs(itemsToSell) do
				if State.Destroyed or (not ignoreToggle and not State.AutoSellFish) then break end
				if item.qty == "All" then
					pcall(function() InvReq:FireServer("Sell", targetShopId, item.uid, "All") end)
					task.wait(0.06)
				elseif typeof(item.qty) == "number" and item.qty > 0 then
					for _ = 1, item.qty do
						if State.Destroyed or (not ignoreToggle and not State.AutoSellFish) then break end
						pcall(function() InvReq:FireServer("Sell", targetShopId, item.uid) end)
						task.wait(0.06)
					end
				end
			end
		end
		runSellPlan(plan, shopId)
		task.wait(0.45)

		local remaining = collectSellableFishPlan(keepCount)
		if #remaining > 0 and not State.Destroyed and (ignoreToggle or State.AutoSellFish) then
			local npc2, shopId2, prompt2 = findNearbyShopNpc(15.5)
			if npc2 == npc and shopId2 == shopId then
				if activeOpenShopId ~= shopId and prompt2 and typeof(fireproximityprompt) == "function" then
					lastDialogue = nil
					pcall(fireproximityprompt, prompt2)
					local t0 = os.clock()
					while (os.clock() - t0) < 0.6 and not lastDialogue and activeOpenShopId ~= shopId do
						task.wait(0.05)
					end
					if activeOpenShopId ~= shopId and QuestReq and QuestReq:IsA("RemoteEvent") then
						local dNode = (lastDialogue and lastDialogue.npc == npc.Name and lastDialogue.node) or "Start"
						local qCnt = (lastDialogue and lastDialogue.npc == npc.Name and lastDialogue.questCount) or 0
						local choiceIdx = findOpenShopResponseIndex(npc.Name, dNode, qCnt)
						if choiceIdx then
							pcall(function() QuestReq:FireServer("Choose", npc.Name, dNode, choiceIdx) end)
							local t1 = os.clock()
							while (os.clock() - t1) < 0.5 and activeOpenShopId ~= shopId do
								task.wait(0.05)
							end
						end
					end
				end
				remaining = collectSellableFishPlan(keepCount)
				runSellPlan(remaining, shopId)
			end
		end
		return initialCount
	end

	State._findNearestShopNpc = function(maxDist)
		local npc, shopId = findNearbyShopNpc(maxDist or 2000)
		if not (npc and shopId) then return nil, nil, nil, nil end
		local okP, piv = pcall(function() return npc:GetPivot().Position end)
		local entry = npcDataTbl and npcDataTbl[npc.Name]
		local dispName = (typeof(entry) == "table" and typeof(entry.name) == "string" and entry.name) or npc.Name
		return npc, shopId, (okP and piv or nil), dispName
	end

	State._sellAllFishNow = function()
		return executeSellNearNpc(true)
	end

	task.spawn(function()
		task.wait(2.0)
		while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
			if State.AutoSellFish and LocalPlayer:GetAttribute("InWorld") == true and (os.clock() - lastSellAttemptAt) >= 1.5 then
				executeSellNearNpc(false)
			end
			task.wait(0.6)
		end
	end)
end)()

-- Col Transfer Tab (Ground Drop-Sell by Buyer's Scanned Col + Fish Worth + Buyer Auto-Buy)
;(function()
	local ColPage = Pages.Col
	if not ColPage then return end

	local COL_DROP_PREFIX = "link_start_col_drop_"
	local MY_COL_DROP_FILE = COL_DROP_PREFIX .. tostring(LocalPlayer.UserId) .. ".json"
	local CS = game:GetService("CollectionService")

	local function countMyForSaleListings()
		local cnt = 0
		local okT, tagged = pcall(function() return CS:GetTagged("ForSale") end)
		if okT and typeof(tagged) == "table" then
			for _, a in ipairs(tagged) do
				if typeof(a) == "Instance" and a.Parent and tonumber(a:GetAttribute("SellerId")) == LocalPlayer.UserId then
					cnt += 1
				end
			end
		end
		return cnt
	end
	local priceMode = "Total" -- "Total" (Col + Fish Worth) or "Col" (Liquid Col only)
	local selectedBuyer = nil -- { userId, name, col, fishWorth, totalWorth, fishCount, inServer }
	local selectedItem = nil  -- { uid, id, name, count, sell }
	local cachedBuyers = {}
	local cachedItems = {}
	local lastDropAt = 0
	local lastBoughtToken = nil

	local function ensureInvState()
		if _invStateMod then return _invStateMod end
		local ps = LocalPlayer:FindFirstChild("PlayerScripts")
		local mod = ps and ps:FindFirstChild("InventoryState")
		if mod and mod:IsA("ModuleScript") then
			local ok, res = pcall(require, mod)
			restoreCap()
			if ok and typeof(res) == "table" then
				_invStateMod = res
			end
		end
		return _invStateMod
	end

	local function scanBuyerAccounts()
		-- Only include OUR currently running AIO accounts (fresh snapshot <= 45s old), never strangers or closed accounts
		local active = gatherActiveAccounts(45)
		local list = {}
		for _, entry in ipairs(active) do
			local uidNum = tonumber(entry.userId)
			if uidNum and uidNum ~= LocalPlayer.UserId then
				local col = math.floor(tonumber(entry.col) or 0)
				local fishW = math.floor(tonumber(entry.fishWorth) or 0)
				local plr = Players:GetPlayerByUserId(uidNum)
				local inSrv = plr ~= nil
				if plr then
					local liveCol = tonumber(plr:GetAttribute("Col"))
					if liveCol then
						col = math.floor(liveCol)
					end
				end
				table.insert(list, {
					userId = uidNum,
					name = (plr and plr.Name) or tostring(entry.name or uidNum),
					col = col,
					fishWorth = fishW,
					totalWorth = col + fishW,
					fishCount = math.floor(tonumber(entry.fishDropsCount) or 0),
					inServer = inSrv,
					placeId = tonumber(entry.placeId) or 0,
					jobId = tostring(entry.jobId or ""),
					floor = tonumber(entry.floor) or 0,
					serverName = tostring(entry.serverName or ""),
					updatedUnix = tonumber(entry.updatedUnix) or 0,
				})
			end
		end

		table.sort(list, function(a, b)
			if a.inServer ~= b.inServer then return a.inServer end
			if a.totalWorth ~= b.totalWorth then return a.totalWorth > b.totalWorth end
			return a.name:lower() < b.name:lower()
		end)
		cachedBuyers = list
		return list
	end

	local function scanDroppableItems()
		local inv = ensureInvState()
		if not (inv and typeof(inv.items) == "table") then
			cachedItems = {}
			return cachedItems
		end
		local itemsTbl = ensureItemDataLoaded()
		local isEqFn = typeof(inv.isEquipped) == "function" and inv.isEquipped or nil
		local list = {}
		for _, it in ipairs(inv.items) do
			if typeof(it) == "table" and typeof(it.id) == "string" and typeof(it.uid) == "string" and not it.locked then
				local equipped = false
				if isEqFn then
					local okE, eq = pcall(isEqFn, it.uid)
					equipped = okE and eq == true
				end
				if not equipped then
					local info = itemsTbl and itemsTbl[it.id]
					local blocked = false
					local sellVal = 0
					if typeof(info) == "table" then
						if info.bound == true or info.commandOnly == true then
							blocked = true
						end
						sellVal = tonumber(info.sell) or 0
					end
					if not blocked then
						table.insert(list, {
							uid = it.uid,
							id = it.id,
							name = getItemDisplayName(it.id),
							count = math.max(1, math.floor(tonumber(it.count) or 1)),
							sell = sellVal,
						})
					end
				end
			end
		end
		table.sort(list, function(a, b)
			if a.sell ~= b.sell then return a.sell < b.sell end
			if a.count ~= b.count then return a.count > b.count end
			return a.name:lower() < b.name:lower()
		end)
		cachedItems = list
		return list
	end

	-- UI Layout on Pages.Col
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = ColPage

	local colLayout = Instance.new("UIListLayout")
	colLayout.Padding = UDim.new(0, 5)
	colLayout.SortOrder = Enum.SortOrder.LayoutOrder
	colLayout.Parent = ColPage

	local function makeColBtn(parent, txt, bg, h, order)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, h or 24)
		b.BackgroundColor3 = bg or Color3.fromRGB(36, 42, 56)
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamBold
		b.TextSize = 11
		b.TextColor3 = Color3.fromRGB(240, 246, 255)
		b.Text = txt
		b.LayoutOrder = order or 1
		b.Parent = parent
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 5)
		c.Parent = b
		return b
	end

	-- Status / Summary Box
	local infoLbl = Instance.new("TextLabel")
	infoLbl.Size = UDim2.new(1, 0, 0, 34)
	infoLbl.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
	infoLbl.BorderSizePixel = 0
	infoLbl.Font = Enum.Font.GothamSemibold
	infoLbl.TextSize = 11
	infoLbl.TextColor3 = Color3.fromRGB(215, 232, 255)
	infoLbl.TextWrapped = true
	infoLbl.Text = "Select a buyer & item below.\nPrice auto-fills from buyer's Col + Fish worth."
	infoLbl.LayoutOrder = 1
	infoLbl.Parent = ColPage
	local infoCorner = Instance.new("UICorner")
	infoCorner.CornerRadius = UDim.new(0, 5)
	infoCorner.Parent = infoLbl

	-- Row: Price Mode + Price Input
	local priceRow = Instance.new("Frame")
	priceRow.Size = UDim2.new(1, 0, 0, 26)
	priceRow.BackgroundTransparency = 1
	priceRow.LayoutOrder = 2
	priceRow.Parent = ColPage

	local modeBtn = Instance.new("TextButton")
	modeBtn.Size = UDim2.new(0.54, -2, 1, 0)
	modeBtn.Position = UDim2.new(0, 0, 0, 0)
	modeBtn.BackgroundColor3 = Color3.fromRGB(48, 92, 155)
	modeBtn.BorderSizePixel = 0
	modeBtn.Font = Enum.Font.GothamBold
	modeBtn.TextSize = 10
	modeBtn.TextColor3 = Color3.fromRGB(240, 246, 255)
	modeBtn.Text = "Price: Total (Col+Fish)"
	modeBtn.Parent = priceRow
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(0, 5)
	mc.Parent = modeBtn

	local priceBox = Instance.new("TextBox")
	priceBox.Size = UDim2.new(0.46, -2, 1, 0)
	priceBox.Position = UDim2.new(0.54, 2, 0, 0)
	priceBox.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
	priceBox.BorderSizePixel = 0
	priceBox.Font = Enum.Font.GothamBold
	priceBox.TextSize = 11
	priceBox.TextColor3 = Color3.fromRGB(255, 224, 110)
	priceBox.PlaceholderText = "Col price..."
	priceBox.PlaceholderColor3 = Color3.fromRGB(130, 140, 160)
	priceBox.ClearTextOnFocus = false
	priceBox.Text = ""
	priceBox.Parent = priceRow
	local pbc = Instance.new("UICorner")
	pbc.CornerRadius = UDim.new(0, 5)
	pbc.Parent = priceBox

	-- Row: DROP SELL + Reclaim + Refresh
	local actRow = Instance.new("Frame")
	actRow.Size = UDim2.new(1, 0, 0, 28)
	actRow.BackgroundTransparency = 1
	actRow.LayoutOrder = 3
	actRow.Parent = ColPage

	local dropBtn = Instance.new("TextButton")
	dropBtn.Size = UDim2.new(0.52, -2, 1, 0)
	dropBtn.Position = UDim2.new(0, 0, 0, 0)
	dropBtn.BackgroundColor3 = Color3.fromRGB(36, 138, 82)
	dropBtn.BorderSizePixel = 0
	dropBtn.Font = Enum.Font.GothamBold
	dropBtn.TextSize = 11
	dropBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	dropBtn.Text = "DROP SELL"
	dropBtn.Parent = actRow
	local dbc = Instance.new("UICorner")
	dbc.CornerRadius = UDim.new(0, 5)
	dbc.Parent = dropBtn

	local reclaimBtn = Instance.new("TextButton")
	reclaimBtn.Size = UDim2.new(0.24, -2, 1, 0)
	reclaimBtn.Position = UDim2.new(0.52, 2, 0, 0)
	reclaimBtn.BackgroundColor3 = Color3.fromRGB(150, 92, 34)
	reclaimBtn.BorderSizePixel = 0
	reclaimBtn.Font = Enum.Font.GothamBold
	reclaimBtn.TextSize = 10
	reclaimBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	reclaimBtn.Text = "Reclaim"
	reclaimBtn.Parent = actRow
	local rbc = Instance.new("UICorner")
	rbc.CornerRadius = UDim.new(0, 5)
	rbc.Parent = reclaimBtn

	local refreshBtn = Instance.new("TextButton")
	refreshBtn.Size = UDim2.new(0.24, -2, 1, 0)
	refreshBtn.Position = UDim2.new(0.76, 2, 0, 0)
	refreshBtn.BackgroundColor3 = Color3.fromRGB(48, 56, 74)
	refreshBtn.BorderSizePixel = 0
	refreshBtn.Font = Enum.Font.GothamBold
	refreshBtn.TextSize = 10
	refreshBtn.TextColor3 = Color3.fromRGB(240, 246, 255)
	refreshBtn.Text = "Scan"
	refreshBtn.Parent = actRow
	local rfc = Instance.new("UICorner")
	rfc.CornerRadius = UDim.new(0, 5)
	rfc.Parent = refreshBtn

	local function shortServerName(raw)
		local s = tostring(raw or "")
		-- Strip region suffix like " (Hesse, Germany)" or " | ..." for compact display
		local base = s:match("^([^%(%|]+)") or s
		base = base:gsub("^%s+", ""):gsub("%s+$", "")
		return base
	end

	-- Join Selected Account's Server button (via Link Start's ServerListRequest)
	local joinSrvBtn = makeColBtn(ColPage, "Join Account Server (Select Below)", Color3.fromRGB(44, 52, 70), 25, 4)
	local function updateJoinSrvBtn()
		if not selectedBuyer then
			joinSrvBtn.Text = "Join Account Server (Select Below)"
			joinSrvBtn.BackgroundColor3 = Color3.fromRGB(44, 52, 70)
		elseif selectedBuyer.inServer or (selectedBuyer.jobId ~= "" and selectedBuyer.jobId == game.JobId) then
			joinSrvBtn.Text = "In Same Server as " .. selectedBuyer.name
			joinSrvBtn.BackgroundColor3 = Color3.fromRGB(36, 92, 68)
		else
			local sShort = shortServerName(selectedBuyer.serverName)
			local fTag = (selectedBuyer.floor and selectedBuyer.floor > 0) and ("F" .. tostring(selectedBuyer.floor)) or ""
			local locTag = (sShort ~= "") and (fTag ~= "" and (fTag .. " · " .. sShort) or sShort) or fTag
			joinSrvBtn.Text = "Join " .. selectedBuyer.name .. (locTag ~= "" and (" [" .. locTag .. "]") or "")
			joinSrvBtn.BackgroundColor3 = Color3.fromRGB(45, 118, 196)
		end
	end

	-- Auto-Buy My Drops toggle (for buyer accounts)
	local autoBuyBtn = makeColBtn(ColPage, "", Color3.fromRGB(36, 118, 72), 24, 5)
	local function updateAutoBuyBtn()
		local on = State.AutoBuyColDrops == true
		autoBuyBtn.Text = "Auto-Buy Targeted Drops: " .. (on and "ON" or "OFF")
		autoBuyBtn.BackgroundColor3 = on and Color3.fromRGB(36, 118, 72) or Color3.fromRGB(40, 44, 58)
	end
	updateAutoBuyBtn()
	track(autoBuyBtn.MouseButton1Click:Connect(function()
		State.AutoBuyColDrops = not State.AutoBuyColDrops
		updateAutoBuyBtn()
		saveSettings(true)
	end))

	-- Buyer Selector Header + Scroll List
	local buyerHdr = Instance.new("TextLabel")
	buyerHdr.Size = UDim2.new(1, 0, 0, 16)
	buyerHdr.BackgroundTransparency = 1
	buyerHdr.Font = Enum.Font.GothamBold
	buyerHdr.TextSize = 11
	buyerHdr.TextColor3 = Color3.fromRGB(165, 200, 255)
	buyerHdr.TextXAlignment = Enum.TextXAlignment.Left
	buyerHdr.Text = "1. Select Account (Col + Fish / Server TP)"
	buyerHdr.LayoutOrder = 6
	buyerHdr.Parent = ColPage

	local buyerList = Instance.new("ScrollingFrame")
	buyerList.Size = UDim2.new(1, 0, 0, 108)
	buyerList.BackgroundColor3 = Color3.fromRGB(20, 23, 32)
	buyerList.BorderSizePixel = 0
	buyerList.CanvasSize = UDim2.new(0, 0, 0, 0)
	buyerList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	buyerList.ScrollBarThickness = 3
	buyerList.LayoutOrder = 7
	buyerList.Parent = ColPage
	local blc = Instance.new("UICorner")
	blc.CornerRadius = UDim.new(0, 5)
	blc.Parent = buyerList
	local blLayout = Instance.new("UIListLayout")
	blLayout.Padding = UDim.new(0, 3)
	blLayout.SortOrder = Enum.SortOrder.LayoutOrder
	blLayout.Parent = buyerList

	-- Item Selector Header + Scroll List
	local itemHdr = Instance.new("TextLabel")
	itemHdr.Size = UDim2.new(1, 0, 0, 16)
	itemHdr.BackgroundTransparency = 1
	itemHdr.Font = Enum.Font.GothamBold
	itemHdr.TextSize = 11
	itemHdr.TextColor3 = Color3.fromRGB(165, 235, 190)
	itemHdr.TextXAlignment = Enum.TextXAlignment.Left
	itemHdr.Text = "2. Select Item to Drop-Sell"
	itemHdr.LayoutOrder = 8
	itemHdr.Parent = ColPage

	local itemList = Instance.new("ScrollingFrame")
	itemList.Size = UDim2.new(1, 0, 0, 108)
	itemList.BackgroundColor3 = Color3.fromRGB(20, 23, 32)
	itemList.BorderSizePixel = 0
	itemList.CanvasSize = UDim2.new(0, 0, 0, 0)
	itemList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	itemList.ScrollBarThickness = 3
	itemList.LayoutOrder = 9
	itemList.Parent = ColPage
	local ilc = Instance.new("UICorner")
	ilc.CornerRadius = UDim.new(0, 5)
	ilc.Parent = itemList
	local ilLayout = Instance.new("UIListLayout")
	ilLayout.Padding = UDim.new(0, 3)
	ilLayout.SortOrder = Enum.SortOrder.LayoutOrder
	ilLayout.Parent = itemList

	local function getComputedBuyerPrice(buyer)
		if not buyer then return 0 end
		if priceMode == "Col" then
			return math.max(0, math.floor(tonumber(buyer.col) or 0))
		end
		return math.max(0, math.floor(tonumber(buyer.totalWorth) or 0))
	end

	local function updateSummaryText(overrideStatus)
		if overrideStatus then
			infoLbl.Text = overrideStatus
			return
		end
		local bLine = selectedBuyer
			and string.format("Buyer: %s | Col: %s | Fish: %s | Tot: %s",
				selectedBuyer.name,
				formatCommaInt(selectedBuyer.col),
				formatCommaInt(selectedBuyer.fishWorth),
				formatCommaInt(selectedBuyer.totalWorth))
			or "Buyer: (none selected)"
		local iLine = selectedItem
			and string.format("Item: %s (x%d)", selectedItem.name, selectedItem.count)
			or "Item: (none selected)"
		infoLbl.Text = bLine .. "\n" .. iLine
		updateJoinSrvBtn()
	end

	local function rebuildLists(keepPriceText)
		local buyers = scanBuyerAccounts()
		local items = scanDroppableItems()

		-- Keep selectedBuyer synced with fresh scan
		if selectedBuyer then
			local matched = nil
			for _, b in ipairs(buyers) do
				if b.userId == selectedBuyer.userId then
					matched = b
					break
				end
			end
			selectedBuyer = matched
			if selectedBuyer and not keepPriceText then
				local amt = getComputedBuyerPrice(selectedBuyer)
				priceBox.Text = amt > 0 and tostring(amt) or ""
			end
		end

		-- Keep selectedItem synced with fresh bag
		if selectedItem then
			local matched = nil
			for _, it in ipairs(items) do
				if it.uid == selectedItem.uid then
					matched = it
					break
				end
			end
			if not matched then
				for _, it in ipairs(items) do
					if it.id == selectedItem.id then
						matched = it
						break
					end
				end
			end
			selectedItem = matched
		elseif #items > 0 then
			selectedItem = items[1]
		end

		for _, ch in ipairs(buyerList:GetChildren()) do
			if ch:IsA("TextButton") or ch:IsA("TextLabel") then ch:Destroy() end
		end
		if #buyers == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 22)
			empty.BackgroundTransparency = 1
			empty.Font = Enum.Font.Gotham
			empty.TextSize = 10
			empty.TextColor3 = Color3.fromRGB(160, 170, 190)
			empty.Text = "No other running AIO accounts found."
			empty.Parent = buyerList
		else
			for idx, b in ipairs(buyers) do
				local isSel = selectedBuyer and selectedBuyer.userId == b.userId
				local tag = b.inServer and "[Same] " or ((b.floor and b.floor > 0) and ("[F" .. tostring(b.floor) .. "] ") or "")
				local label = string.format("%s%s  |  Tot:%s (Col:%s + Fish:%s)",
					tag, b.name, formatCommaInt(b.totalWorth), formatCommaInt(b.col), formatCommaInt(b.fishWorth))
				local btn = makeColBtn(
					buyerList,
					label,
					isSel and Color3.fromRGB(45, 118, 196) or (b.inServer and Color3.fromRGB(32, 38, 52) or Color3.fromRGB(28, 30, 40)),
					22,
					idx
				)
				btn.TextSize = 10
				btn.TextXAlignment = Enum.TextXAlignment.Left
				local bp = Instance.new("UIPadding")
				bp.PaddingLeft = UDim.new(0, 6)
				bp.Parent = btn
				track(btn.MouseButton1Click:Connect(function()
					selectedBuyer = b
					local amt = getComputedBuyerPrice(b)
					priceBox.Text = amt > 0 and tostring(amt) or ""
					rebuildLists(true)
					updateSummaryText()
				end))
			end
		end

		for _, ch in ipairs(itemList:GetChildren()) do
			if ch:IsA("TextButton") or ch:IsA("TextLabel") then ch:Destroy() end
		end
		if #items == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 22)
			empty.BackgroundTransparency = 1
			empty.Font = Enum.Font.Gotham
			empty.TextSize = 10
			empty.TextColor3 = Color3.fromRGB(160, 170, 190)
			empty.Text = "No droppable items in bag."
			empty.Parent = itemList
		else
			for idx, it in ipairs(items) do
				local isSel = selectedItem and selectedItem.uid == it.uid
				local label = string.format("%s (x%d)  [%d Col base]", it.name, it.count, it.sell)
				local btn = makeColBtn(
					itemList,
					label,
					isSel and Color3.fromRGB(36, 132, 82) or Color3.fromRGB(32, 38, 52),
					22,
					idx
				)
				btn.TextSize = 10
				btn.TextXAlignment = Enum.TextXAlignment.Left
				local ip = Instance.new("UIPadding")
				ip.PaddingLeft = UDim.new(0, 6)
				ip.Parent = btn
				track(btn.MouseButton1Click:Connect(function()
					selectedItem = it
					rebuildLists(true)
					updateSummaryText()
				end))
			end
		end

		updateSummaryText()
	end

	track(modeBtn.MouseButton1Click:Connect(function()
		priceMode = (priceMode == "Total") and "Col" or "Total"
		modeBtn.Text = (priceMode == "Total") and "Price: Total (Col+Fish)" or "Price: Liquid Col Only"
		if selectedBuyer then
			local amt = getComputedBuyerPrice(selectedBuyer)
			priceBox.Text = amt > 0 and tostring(amt) or ""
		end
		updateSummaryText()
	end))

	track(refreshBtn.MouseButton1Click:Connect(function()
		rebuildLists(false)
	end))

	track(joinSrvBtn.MouseButton1Click:Connect(function()
		if not selectedBuyer then
			updateSummaryText("Select one of your running accounts first.")
			return
		end
		-- Re-read fresh snapshot for up-to-date placeId / jobId / serverName
		local fresh = readJsonFileSafe("link_start_aio_acct_" .. tostring(selectedBuyer.userId) .. ".json")
		local targetPlace = (typeof(fresh) == "table" and tonumber(fresh.placeId)) or selectedBuyer.placeId or 0
		local targetJob = (typeof(fresh) == "table" and tostring(fresh.jobId or "")) or selectedBuyer.jobId or ""
		local targetFloor = (typeof(fresh) == "table" and tonumber(fresh.floor)) or selectedBuyer.floor or 0
		local targetSrvRaw = (typeof(fresh) == "table" and tostring(fresh.serverName or "")) or selectedBuyer.serverName or ""
		local targetSrvShort = shortServerName(targetSrvRaw)

		if targetJob == "" and targetSrvShort == "" then
			updateSummaryText("No server info found for " .. selectedBuyer.name .. ".")
			return
		end
		if targetJob ~= "" and targetJob == game.JobId and targetPlace == game.PlaceId then
			updateSummaryText("Already in " .. selectedBuyer.name .. "'s server!")
			return
		end
		if targetPlace > 0 and targetPlace ~= game.PlaceId then
			updateSummaryText(string.format("%s is on F%d (%s).\nGo to F%d first, then click Join.",
				selectedBuyer.name, targetFloor, targetSrvShort ~= "" and targetSrvShort or "other floor", targetFloor))
			return
		end

		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local req = rem and rem:FindFirstChild("ServerListRequest")
		if not (req and req:IsA("RemoteFunction")) then
			updateSummaryText("ServerListRequest remote not found.")
			return
		end

		local targetName = selectedBuyer.name
		updateSummaryText("Scanning Server List for " .. targetName .. (targetSrvShort ~= "" and (" (" .. targetSrvShort .. ")") or "") .. "...")
		task.spawn(function()
			local matchedId = nil
			local matchedName = targetSrvShort
			local matchedFull = false
			local matchedPop = nil

			local okList, listRes = pcall(function()
				return req:InvokeServer("List", {})
			end)
			restoreCap()
			if okList and typeof(listRes) == "table" and typeof(listRes.servers) == "table" then
				local wantLow = targetSrvShort:lower()
				for _, s in ipairs(listRes.servers) do
					if typeof(s) == "table" and s.id ~= nil then
						local sid = tostring(s.id)
						local sname = tostring(s.name or "")
						if (targetJob ~= "" and sid == targetJob)
							or (wantLow ~= "" and sname:lower() == wantLow) then
							matchedId = sid
							matchedName = (sname ~= "" and sname) or matchedName
							matchedFull = (s.full == true)
							if tonumber(s.players) and tonumber(s.max) then
								matchedPop = string.format("%d/%d", tonumber(s.players), tonumber(s.max))
							end
							break
						end
					end
				end
			end

			if matchedFull then
				updateSummaryText(string.format("%s's server (%s) is full (%s).",
					targetName, matchedName ~= "" and matchedName or "server", matchedPop or "full"))
				return
			end

			local joinId = matchedId or (targetJob ~= "" and targetJob or nil)
			if not joinId then
				updateSummaryText("Could not find " .. targetName .. "'s server in Server List.")
				return
			end

			updateSummaryText(string.format("Joining %s's server: %s%s...",
				targetName,
				matchedName ~= "" and matchedName or joinId:sub(1, 8),
				matchedPop and (" (" .. matchedPop .. ")") or ""))

			local okCall, okJoin, msgJoin = pcall(function()
				return req:InvokeServer("Join", joinId)
			end)
			restoreCap()
			if not okCall then
				updateSummaryText("Join error: " .. tostring(okJoin))
			elseif okJoin == true then
				updateSummaryText(string.format("Joining %s (%s)...",
					matchedName ~= "" and matchedName or targetName,
					typeof(msgJoin) == "string" and msgJoin ~= "" and msgJoin or "Teleporting"))
			else
				updateSummaryText("Server List refused: " .. tostring(msgJoin or "Could not join"))
			end
		end)
	end))

	track(reclaimBtn.MouseButton1Click:Connect(function()
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local invReq = rem and rem:FindFirstChild("InventoryRequest")
		if invReq and invReq:IsA("RemoteEvent") then
			pcall(function() invReq:FireServer("TakeAllDropped") end)
			updateSummaryText("Reclaimed your dropped items.")
			task.delay(0.5, function()
				if not State.Destroyed then rebuildLists(true) end
			end)
		end
	end))

	track(dropBtn.MouseButton1Click:Connect(function()
		if (os.clock() - lastDropAt) < 0.8 then return end
		if LocalPlayer:GetAttribute("InWorld") ~= true then
			updateSummaryText("Cannot drop: not in world.")
			return
		end
		if countMyForSaleListings() >= 10 then
			updateSummaryText("Max 10 ground-sell listings active! Click Reclaim or wait.")
			return
		end
		rebuildLists(true)
		if not selectedItem then
			updateSummaryText("Pick a droppable item first.")
			return
		end
		local rawDigits = tostring(priceBox.Text or ""):gsub("%D", "")
		local price = math.floor(tonumber(rawDigits) or 0)
		if price <= 0 and selectedBuyer then
			price = getComputedBuyerPrice(selectedBuyer)
			if price > 0 then priceBox.Text = tostring(price) end
		end
		if price <= 0 then
			updateSummaryText("Price must be > 0 Col.")
			return
		end
		if price > 999999999 then price = 999999999 end

		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local invReq = rem and rem:FindFirstChild("InventoryRequest")
		if not (invReq and invReq:IsA("RemoteEvent")) then
			updateSummaryText("InventoryRequest remote not found.")
			return
		end

		lastDropAt = os.clock()
		local dropCount = (selectedItem.count > 1) and 1 or nil
		local okDrop = pcall(function()
			invReq:FireServer("Drop", selectedItem.uid, dropCount, price)
		end)
		if not okDrop then
			updateSummaryText("Drop failed (remote error).")
			return
		end

		local myHrpNow = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		local sPos = myHrpNow and myHrpNow.Position or nil
		local token = tostring(LocalPlayer.UserId) .. "_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))
		local targetFile = (selectedBuyer and selectedBuyer.userId and selectedBuyer.userId > 0)
			and (COL_DROP_PREFIX .. tostring(selectedBuyer.userId) .. ".json")
			or "link_start_col_drop.json"
		writeJsonFileSafe(targetFile, {
			sellerUserId = LocalPlayer.UserId,
			sellerName = LocalPlayer.Name,
			sellerPos = sPos and { x = sPos.X, y = sPos.Y, z = sPos.Z } or nil,
			jobId = game.JobId,
			buyerUserId = selectedBuyer and selectedBuyer.userId or 0,
			buyerName = selectedBuyer and selectedBuyer.name or "",
			itemId = selectedItem.id,
			itemName = selectedItem.name,
			price = price,
			createdUnix = os.time(),
			token = token,
		})

		updateSummaryText(string.format("Dropped %s for %s Col\nTarget: %s",
			selectedItem.name,
			formatCommaInt(price),
			selectedBuyer and selectedBuyer.name or "Anyone"))

		task.delay(0.6, function()
			if not State.Destroyed then rebuildLists(true) end
		end)
	end))

	-- Auto-refresh lists when switching to Col tab
	if TabBtns.Col then
		track(TabBtns.Col.MouseButton1Click:Connect(function()
			rebuildLists(true)
		end))
	end

	-- Buyer-side Auto-Buy Worker (verified from SaleClient: CollectionService "ForSale" + InventoryRequest "BuyListing")

	local function findMatchingForSaleAnchor(dropData)
		local myChar = LocalPlayer.Character
		local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
		if not myHrp then return nil end

		-- Must be in the exact same server instance
		if typeof(dropData.jobId) == "string" and dropData.jobId ~= "" and dropData.jobId ~= game.JobId then
			return nil
		end

		local sellerUid = tonumber(dropData.sellerUserId)
		local needPrice = math.floor(tonumber(dropData.price) or 0)
		if not sellerUid or sellerUid <= 0 or needPrice <= 0 then
			return nil
		end

		-- Require our specific seller to be present in this server
		if not Players:GetPlayerByUserId(sellerUid) then
			return nil
		end

		local wantId = tostring(dropData.itemId or "")
		local bestAnchor = nil
		local bestDist = math.huge
		local okTag, tagged = pcall(function() return CS:GetTagged("ForSale") end)
		if not okTag or typeof(tagged) ~= "table" then return nil end

		for _, anchor in ipairs(tagged) do
			if typeof(anchor) == "Instance" and anchor:IsA("BasePart") and anchor.Parent then
				local aSellerId = tonumber(anchor:GetAttribute("SellerId"))
				local aPrice = tonumber(anchor:GetAttribute("Price"))
				if aSellerId and math.floor(aSellerId) == sellerUid and aPrice and math.floor(aPrice) == needPrice then
					local dMe = (anchor.Position - myHrp.Position).Magnitude
					if dMe <= 16 then
						local idOk = true
						if wantId ~= "" then
							local entryRaw = anchor:GetAttribute("Entry")
							if typeof(entryRaw) == "string" and entryRaw ~= "" then
								local okDec, decoded = pcall(function() return HttpService:JSONDecode(entryRaw) end)
								if okDec and typeof(decoded) == "table" and typeof(decoded.id) == "string" and decoded.id ~= wantId then
									idOk = false
								end
							end
						end
						if idOk and dMe < bestDist then
							bestDist = dMe
							bestAnchor = anchor
						end
					end
				end
			end
		end
		return bestAnchor
	end

	task.spawn(function()
		task.wait(2.5)
		rebuildLists(true)
		while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
			if State.AutoBuyColDrops and LocalPlayer:GetAttribute("InWorld") == true then
				local drop = readJsonFileSafe(MY_COL_DROP_FILE)
				if typeof(drop) ~= "table" then
					drop = readJsonFileSafe("link_start_col_drop.json")
				end
				if typeof(drop) == "table" and typeof(drop.token) == "string" and drop.token ~= lastBoughtToken then
					local nowU = os.time()
					local createdU = tonumber(drop.createdUnix) or 0
					local isForMe = (tonumber(drop.buyerUserId) == LocalPlayer.UserId)
						or (typeof(drop.buyerName) == "string" and drop.buyerName ~= "" and drop.buyerName == LocalPlayer.Name)
					local notMe = tonumber(drop.sellerUserId) ~= LocalPlayer.UserId
					if isForMe and notMe and createdU > 0 and (nowU - createdU) <= 45 then
						local needPrice = math.floor(tonumber(drop.price) or 0)
						local myCol = math.floor(tonumber(LocalPlayer:GetAttribute("Col")) or 0)
						if needPrice > 0 and myCol >= needPrice then
							local anchor = findMatchingForSaleAnchor(drop)
							if anchor then
								local rem = ReplicatedStorage:FindFirstChild("Remotes")
								local invReq = rem and rem:FindFirstChild("InventoryRequest")
								if invReq and invReq:IsA("RemoteEvent") then
									pcall(function() invReq:FireServer("BuyListing", anchor) end)
									lastBoughtToken = drop.token
									updateSummaryText(string.format("Auto-Bought %s for %s Col!",
										tostring(drop.itemName or "item"),
										formatCommaInt(needPrice)))
								end
							end
						elseif needPrice > 0 then
							updateSummaryText(string.format("Targeted drop (%s Col)\nNeed %s more Col (sell fish first).",
								formatCommaInt(needPrice),
								formatCommaInt(needPrice - myCol)))
						end
					end
				end
			end
			task.wait(0.45)
		end
	end)

	-- Expose Col / Server-Join / Drop-Sell hooks for Admin Panel command inbox
	State._getDroppableSummary = function()
		local items = scanDroppableItems()
		local out = {}
		for i = 1, math.min(#items, 20) do
			local it = items[i]
			table.insert(out, { id = it.id, name = it.name, count = it.count, sell = it.sell })
		end
		return out
	end

	State._reclaimDrops = function()
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local invReq = rem and rem:FindFirstChild("InventoryRequest")
		if invReq and invReq:IsA("RemoteEvent") then
			pcall(function() invReq:FireServer("TakeAllDropped") end)
			updateSummaryText("Reclaimed your dropped items.")
			return true, "Reclaimed drops"
		end
		return false, "InventoryRequest not found"
	end

	State._joinAccountServer = function(targetUid)
		targetUid = tonumber(targetUid)
		if not targetUid or targetUid == LocalPlayer.UserId then
			return false, "Invalid target account"
		end
		local fresh = readJsonFileSafe("link_start_aio_acct_" .. tostring(targetUid) .. ".json")
		if typeof(fresh) ~= "table" then
			return false, "Target snapshot not found"
		end
		local targetPlace = tonumber(fresh.placeId) or 0
		local targetJob = tostring(fresh.jobId or "")
		local targetFloor = tonumber(fresh.floor) or 0
		local targetName = tostring(fresh.name or targetUid)
		local targetSrvShort = shortServerName(fresh.serverName)
		if targetJob ~= "" and targetJob == game.JobId and targetPlace == game.PlaceId then
			return true, "Already in " .. targetName .. "'s server"
		end
		if targetPlace > 0 and targetPlace ~= game.PlaceId then
			return false, string.format("%s is on F%d (different floor)", targetName, targetFloor)
		end
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local req = rem and rem:FindFirstChild("ServerListRequest")
		if not (req and req:IsA("RemoteFunction")) then
			return false, "ServerListRequest not found"
		end
		local matchedId = nil
		local matchedName = targetSrvShort
		local okList, listRes = pcall(function() return req:InvokeServer("List", {}) end)
		restoreCap()
		if okList and typeof(listRes) == "table" and typeof(listRes.servers) == "table" then
			local wantLow = targetSrvShort:lower()
			for _, s in ipairs(listRes.servers) do
				if typeof(s) == "table" and s.id ~= nil then
					local sid = tostring(s.id)
					local sname = tostring(s.name or "")
					if (targetJob ~= "" and sid == targetJob) or (wantLow ~= "" and sname:lower() == wantLow) then
						if s.full == true then
							return false, (sname ~= "" and sname or "Server") .. " is full"
						end
						matchedId = sid
						matchedName = (sname ~= "" and sname) or matchedName
						break
					end
				end
			end
		end
		local joinId = matchedId or (targetJob ~= "" and targetJob or nil)
		if not joinId then
			return false, "Server not found in list"
		end
		local okCall, okJoin, msgJoin = pcall(function() return req:InvokeServer("Join", joinId) end)
		restoreCap()
		if okCall and okJoin == true then
			return true, "Joining " .. (matchedName ~= "" and matchedName or targetName)
		end
		return false, tostring(msgJoin or (not okCall and okJoin) or "Join refused")
	end

	State._dropSellForBuyer = function(buyerUid, wantItemId, priceOverride, mode)
		if LocalPlayer:GetAttribute("InWorld") ~= true then
			return false, "Not in world"
		end
		if countMyForSaleListings() >= 10 then
			return false, "Max 10 ground-sell listings active"
		end
		local items = scanDroppableItems()
		if #items == 0 then
			return false, "No droppable items in bag"
		end
		local pick = items[1]
		if typeof(wantItemId) == "string" and wantItemId ~= "" then
			for _, it in ipairs(items) do
				if it.id == wantItemId then
					pick = it
					break
				end
			end
		end
		buyerUid = tonumber(buyerUid) or 0
		local buyers = scanBuyerAccounts()
		local buyerObj = nil
		for _, b in ipairs(buyers) do
			if b.userId == buyerUid then
				buyerObj = b
				break
			end
		end
		local price = math.floor(tonumber(priceOverride) or 0)
		if price <= 0 and buyerObj then
			price = (mode == "Col") and buyerObj.col or buyerObj.totalWorth
		end
		if price <= 0 then
			return false, "Computed price is 0 Col"
		end
		if price > 999999999 then price = 999999999 end

		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local invReq = rem and rem:FindFirstChild("InventoryRequest")
		if not (invReq and invReq:IsA("RemoteEvent")) then
			return false, "InventoryRequest not found"
		end
		local dropCount = (pick.count > 1) and 1 or nil
		local okDrop = pcall(function()
			invReq:FireServer("Drop", pick.uid, dropCount, price)
		end)
		if not okDrop then
			return false, "Drop remote failed"
		end
		local myHrpNow = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
		local sPos = myHrpNow and myHrpNow.Position or nil
		local token = tostring(LocalPlayer.UserId) .. "_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))
		local targetUidForFile = (buyerObj and buyerObj.userId) or buyerUid
		local targetFile = (targetUidForFile and targetUidForFile > 0)
			and (COL_DROP_PREFIX .. tostring(targetUidForFile) .. ".json")
			or "link_start_col_drop.json"
		writeJsonFileSafe(targetFile, {
			sellerUserId = LocalPlayer.UserId,
			sellerName = LocalPlayer.Name,
			sellerPos = sPos and { x = sPos.X, y = sPos.Y, z = sPos.Z } or nil,
			jobId = game.JobId,
			buyerUserId = buyerObj and buyerObj.userId or buyerUid,
			buyerName = buyerObj and buyerObj.name or "",
			itemId = pick.id,
			itemName = pick.name,
			price = price,
			createdUnix = os.time(),
			token = token,
		})
		updateSummaryText(string.format("Panel Drop: %s for %s Col\nTarget: %s",
			pick.name, formatCommaInt(price), buyerObj and buyerObj.name or tostring(buyerUid)))
		return true, string.format("Dropped %s for %s Col -> %s", pick.name, formatCommaInt(price), buyerObj and buyerObj.name or tostring(buyerUid))
	end

	State._dropSellBatch = function(buyerUids, wantItemId, mode)
		if typeof(buyerUids) ~= "table" or #buyerUids == 0 then
			return false, "No buyers selected"
		end
		local dropped = 0
		local skipped = 0
		local maxN = math.min(#buyerUids, 10)
		for i = 1, maxN do
			if State.Destroyed then break end
			local buid = tonumber(buyerUids[i])
			if buid and buid ~= LocalPlayer.UserId then
				if countMyForSaleListings() >= 10 then
					skipped += (maxN - i + 1)
					break
				end
				local okOne = State._dropSellForBuyer(buid, wantItemId, 0, mode)
				if okOne then
					dropped += 1
					task.wait(0.35)
				else
					skipped += 1
				end
			end
		end
		return dropped > 0, string.format("Batch dropped %d/%d (%d skipped)", dropped, maxN, skipped)
	end
end)()

-- Local Admin Panel Command Inbox (polls link_start_aio_cmd_<userId>.json & link_start_aio_cmd_all.json)
;(function()
	local MY_CMD_FILE = "link_start_aio_cmd_" .. tostring(LocalPlayer.UserId) .. ".json"
	local ALL_CMD_FILE = "link_start_aio_cmd_all.json"
	local MY_ACK_FILE = "link_start_aio_ack_" .. tostring(LocalPlayer.UserId) .. ".json"
	local lastMyToken = nil
	local lastAllToken = nil

	-- Seed tokens on startup so stale commands from before launch never replay
	local initMy = readJsonFileSafe(MY_CMD_FILE)
	if typeof(initMy) == "table" and typeof(initMy.token) == "string" then
		lastMyToken = initMy.token
	end
	local initAll = readJsonFileSafe(ALL_CMD_FILE)
	if typeof(initAll) == "table" and typeof(initAll.token) == "string" then
		lastAllToken = initAll.token
	end

	local function executePanelCommand(cmdObj)
		local cmd = tostring(cmdObj.cmd or "")
		local args = typeof(cmdObj.args) == "table" and cmdObj.args or {}
		local ok, msg = false, "Unknown command: " .. cmd

		if cmd == "go_fish" then
			if State._goFishNow then ok, msg = State._goFishNow() else msg = "No _goFishNow hook" end
		elseif cmd == "start_autofarm" then
			ok, msg = true, "Starting autofarm (Lobby Play -> GO FISH)..."
			task.spawn(function()
				restoreCap()
				local tries = 0
				while not State.Destroyed and tries < 14 do
					local pg = LocalPlayer:FindFirstChild("PlayerGui")
					local titleMenu = pg and pg:FindFirstChild("TitleMenu")
					local titleVisible = (titleMenu ~= nil and titleMenu:IsA("ScreenGui") and titleMenu.Enabled == true)
					if LocalPlayer:GetAttribute("InWorld") == true and LocalPlayer.Character ~= nil and not titleVisible then
						break
					end
					tries += 1
					local clicked = false
					pcall(function()
						local playBtn = titleMenu
							and titleMenu:FindFirstChild("Corner")
							and titleMenu.Corner:FindFirstChild("PlayPanel")
							and titleMenu.Corner.PlayPanel:FindFirstChild("Play")
						if not playBtn and pg then
							for _, gui in ipairs(pg:GetChildren()) do
								if gui:IsA("ScreenGui") and gui.Enabled and (gui.Name:lower():find("title") or gui.Name:lower():find("menu")) then
									for _, d in ipairs(gui:GetDescendants()) do
										if (d:IsA("TextButton") or d:IsA("ImageButton")) and d.Visible then
											local nameLow = d.Name:lower()
											local txt = d:IsA("TextButton") and d.Text or ""
											if txt == "" then
												local lbl = d:FindFirstChildWhichIsA("TextLabel", true)
												if lbl then txt = lbl.Text end
											end
											local low = txt:lower():gsub("^%s+", ""):gsub("%s+$", "")
											if nameLow == "play" or low == "play" or low == "link start" or low == "continue" then
												playBtn = d
												break
											end
										end
									end
								end
								if playBtn then break end
							end
						end
						if playBtn and playBtn.Visible then
							if typeof(firesignal) == "function" then
								pcall(firesignal, playBtn.Activated)
								clicked = true
							elseif typeof(getconnections) == "function" then
								local okC, conns = pcall(getconnections, playBtn.Activated)
								if okC and typeof(conns) == "table" and #conns > 0 then
									for _, c in ipairs(conns) do pcall(function() c:Fire() end) end
									clicked = true
								end
							end
						end
					end)
					if not clicked then
						local titleReq = Remotes and Remotes:FindFirstChild("TitleRequest")
						if titleReq and titleReq:IsA("RemoteEvent") then
							pcall(function() titleReq:FireServer("Play") end)
						end
					end
					task.wait(2.2)
				end
				if State.Destroyed then return end
				if LocalPlayer:GetAttribute("InWorld") == true then
					task.wait(1.5)
					State.AutoHop4H = true
					if State._goFishNow then pcall(State._goFishNow) end
				end
			end)
		elseif cmd == "sell_fish" then
			local rUid = tonumber(args.receiverUserId) or 0
			local kFish = tonumber(args.keepFish) or 15
			State.KeepFishReserve = (rUid > 0 and rUid == LocalPlayer.UserId) and math.max(0, math.floor(kFish)) or 0
			if State._sellFishRunNow then ok, msg = State._sellFishRunNow() else msg = "No _sellFishRunNow hook" end
			if ok and State.KeepFishReserve > 0 then
				msg = tostring(msg) .. string.format(" (keeping %d cheapest tradeable fish)", State.KeepFishReserve)
			end
		elseif cmd == "stop_run" then
			if State._stopRunNow then ok, msg = State._stopRunNow() else msg = "No _stopRunNow hook" end
		elseif cmd == "set_autofish" then
			local val = (args.value == true)
			if State._setAutoFish then
				pcall(State._setAutoFish, val)
			else
				State.AutoFish = val
			end
			ok, msg = true, "AutoFish " .. (val and "ON" or "OFF")
		elseif cmd == "set_render_off" then
			local val = (args.value == true)
			State.DisableRendering = val
			applyDisableRendering(val)
			refreshAllButtons()
			saveSettings(true)
			ok, msg = true, "3D Render " .. (val and "OFF" or "ON")
		elseif cmd == "set_panic" then
			local val = (args.value == true)
			State.FishPanic = val
			State.FishPanicHop = val
			refreshAllButtons()
			saveSettings(true)
			ok, msg = true, "Panic Hop " .. (val and "ON" or "OFF")
		elseif cmd == "set_autobuy" then
			local val = (args.value == true)
			State.AutoBuyColDrops = val
			saveSettings(true)
			ok, msg = true, "Auto-Buy Drops " .. (val and "ON" or "OFF")
		elseif cmd == "join_account" then
			if State._joinAccountServer then
				ok, msg = State._joinAccountServer(args.targetUserId)
			else
				msg = "No _joinAccountServer hook"
			end
		elseif cmd == "drop_sell" then
			if State._dropSellForBuyer then
				ok, msg = State._dropSellForBuyer(args.buyerUserId, args.itemId, args.price, args.priceMode)
			else
				msg = "No _dropSellForBuyer hook"
			end
		elseif cmd == "drop_sell_batch" then
			if State._dropSellBatch then
				ok, msg = State._dropSellBatch(args.buyerUserIds, args.itemId, args.priceMode)
			else
				msg = "No _dropSellBatch hook"
			end
		elseif cmd == "reclaim_drops" then
			if State._reclaimDrops then ok, msg = State._reclaimDrops() else msg = "No _reclaimDrops hook" end
		elseif cmd == "server_hop" then
			if State._serverHopNow then
				ok, msg = State._serverHopNow(args.mode)
			else
				msg = "No _serverHopNow hook"
			end
		elseif cmd == "reload_aio" then
			writeJsonFileSafe(MY_ACK_FILE, {
				token = cmdObj.token,
				userId = LocalPlayer.UserId,
				name = LocalPlayer.Name,
				cmd = cmd,
				ok = true,
				msg = "Reloading AIO...",
				ts = os.time(),
			})
			task.spawn(function()
				if typeof(readfile) == "function" and typeof(loadstring) == "function" then
					local okR, src = pcall(readfile, "_link_start_aio.lua")
					if okR and typeof(src) == "string" and #src > 100 then
						local fn = loadstring(src)
						if typeof(fn) == "function" then pcall(fn) end
					end
				end
			end)
			return
		end

		writeJsonFileSafe(MY_ACK_FILE, {
			token = cmdObj.token,
			userId = LocalPlayer.UserId,
			name = LocalPlayer.Name,
			cmd = cmd,
			ok = ok == true,
			msg = tostring(msg or ""),
			ts = os.time(),
		})
		pcall(writeMyAccountSnapshot)
	end

	task.spawn(function()
		task.wait(1.5)
		while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
			local nowU = os.time()
			local myCmd = readJsonFileSafe(MY_CMD_FILE)
			if typeof(myCmd) == "table" and typeof(myCmd.token) == "string" and myCmd.token ~= lastMyToken then
				local created = tonumber(myCmd.createdUnix) or 0
				lastMyToken = myCmd.token
				if created > 0 and (nowU - created) <= 25 then
					task.spawn(executePanelCommand, myCmd)
				end
			end
			local allCmd = readJsonFileSafe(ALL_CMD_FILE)
			if typeof(allCmd) == "table" and typeof(allCmd.token) == "string" and allCmd.token ~= lastAllToken then
				local created = tonumber(allCmd.createdUnix) or 0
				lastAllToken = allCmd.token
				if created > 0 and (nowU - created) <= 25 then
					task.spawn(executePanelCommand, allCmd)
				end
			end
			task.wait(0.45)
		end
	end)
end)()

-- 3-Hour Coordinated Auto-Leaderboard Reporter (1 combined leaderboard every 3h across all active accounts)
task.spawn(function()
	local initLock = readJsonFileSafe(AUTOSTATUS_LOCK_FILE)
	if not initLock or (tonumber(initLock.lastAutoUnix) or 0) <= 0 then
		local seedUnix = (tonumber(State.LastAutoStatusUnix) or 0) > 0 and tonumber(State.LastAutoStatusUnix) or os.time()
		writeJsonFileSafe(AUTOSTATUS_LOCK_FILE, { lastAutoUnix = seedUnix, claimedBy = LocalPlayer.UserId })
		State.LastAutoStatusUnix = seedUnix
		saveSettings(true)
	end
	task.wait(12 + math.random() * 4)
	while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
		if State.AutoStatus3H and LocalPlayer:GetAttribute("InWorld") == true then
			local lock = readJsonFileSafe(AUTOSTATUS_LOCK_FILE)
			local lastUnix = (typeof(lock) == "table" and tonumber(lock.lastAutoUnix)) or tonumber(State.LastAutoStatusUnix) or 0
			local nowUnix = os.time()
			if lastUnix <= 0 then
				lastUnix = nowUnix
				writeJsonFileSafe(AUTOSTATUS_LOCK_FILE, { lastAutoUnix = lastUnix, claimedBy = LocalPlayer.UserId })
			elseif (nowUnix - lastUnix) >= 10800 then
				local leaderRank = getMyLeaderRank(45)
				task.wait(math.min(leaderRank - 1, 6) * 3.0)
				local recheck = readJsonFileSafe(AUTOSTATUS_LOCK_FILE)
				local reLast = (typeof(recheck) == "table" and tonumber(recheck.lastAutoUnix)) or lastUnix
				if (os.time() - reLast) >= 10800 then
					local claimUnix = os.time()
					writeJsonFileSafe(AUTOSTATUS_LOCK_FILE, { lastAutoUnix = claimUnix, claimedBy = LocalPlayer.UserId })
					task.wait(0.2)
					local verify = readJsonFileSafe(AUTOSTATUS_LOCK_FILE)
					if typeof(verify) == "table" and tonumber(verify.claimedBy) == LocalPlayer.UserId then
						State.LastAutoStatusUnix = claimUnix
						saveSettings(true)
						postDiscordEmbed(buildLeaderboardEmbed("3h Auto-Report"))
					end
				end
			end
		end
		task.wait(30)
	end
end)

-- Live Discord !status / !lb / !bag / !hop / !fish / !render Command Poller
-- Uses shared 4s local workspace cache so 12+ clients never hit Discord HTTP rate limits!
task.spawn(function()
	local lastUserMsgId = nil
	local initializedChannel = nil
	local function isSnowflakeNewer(a, b)
		if not b then return true end
		if #a ~= #b then return #a > #b end
		return a > b
	end
	local function fetchMessagesCached(auth, cid, reqFn)
		local cached = readJsonFileSafe(DISCORD_POLL_CACHE_FILE)
		local nowU = os.time()
		if typeof(cached) == "table" and cached.cid == cid and typeof(cached.body) == "string" and (nowU - (tonumber(cached.unix) or 0)) < 4 then
			local okC, arrC = pcall(function() return HttpService:JSONDecode(cached.body) end)
			if okC and typeof(arrC) == "table" then
				return arrC
			end
		end
		local ok, resp = pcall(reqFn, {
			Url = "https://discord.com/api/v10/channels/" .. cid .. "/messages?limit=10",
			Method = "GET",
			Headers = { ["Authorization"] = auth },
		})
		if ok and typeof(resp) == "table" and tonumber(resp.StatusCode) == 200 and typeof(resp.Body) == "string" then
			local okJ, arr = pcall(function() return HttpService:JSONDecode(resp.Body) end)
			if okJ and typeof(arr) == "table" then
				writeJsonFileSafe(DISCORD_POLL_CACHE_FILE, { cid = cid, unix = os.time(), body = resp.Body })
				return arr
			end
		end
		return nil
	end
	while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
		local auth = getCleanBotAuth()
		local cid = getCleanChannelId()
		local reqFn = getHttpRequestFn()
		if auth and cid and reqFn then
			if initializedChannel ~= cid then
				initializedChannel = cid
				lastUserMsgId = nil
			end
			local arr = fetchMessagesCached(auth, cid, reqFn)
			if typeof(arr) == "table" and #arr > 0 then
				local newestUserMsg = nil
				for _, m in ipairs(arr) do
					if typeof(m) == "table" and typeof(m.id) == "string" then
						local isBot = typeof(m.author) == "table" and m.author.bot == true
						if not isBot then
							if not newestUserMsg or isSnowflakeNewer(m.id, newestUserMsg.id) then
								newestUserMsg = m
							end
						end
					end
				end
				if lastUserMsgId == nil then
					lastUserMsgId = (newestUserMsg and newestUserMsg.id) or (typeof(arr[1]) == "table" and arr[1].id) or "0"
				elseif newestUserMsg and isSnowflakeNewer(newestUserMsg.id, lastUserMsgId) then
					lastUserMsgId = newestUserMsg.id
					local msgId = newestUserMsg.id
					local content = typeof(newestUserMsg.content) == "string" and newestUserMsg.content:gsub("^%s+", ""):gsub("%s+$", "") or ""
					local lower = content:lower()
					if lower:sub(1, 1) == "!" then
						local cmd, arg = lower:match("^!(%S+)%s*(.*)$")
						arg = arg or ""
						local myNameLower = LocalPlayer.Name:lower()
						local targetMatches = (arg == "" or arg == "all" or arg == "on" or arg == "off" or myNameLower:find(arg, 1, true) == 1)
						if (cmd == "status" or cmd == "lb" or cmd == "leaderboard") then
							if arg == "" or arg == "all" then
								task.spawn(function()
									tryPostCoordinatedSingleEmbed(msgId, function()
										return buildLeaderboardEmbed()
									end)
								end)
							elseif myNameLower:find(arg, 1, true) == 1 then
								task.wait(0.15 + math.random() * 0.5)
								postDiscordEmbed(buildInventoryAndFishingEmbed(false))
							end
						elseif (cmd == "bag" or cmd == "inv" or cmd == "inventory") and targetMatches then
							task.wait(0.15 + math.random() * 0.9)
							postDiscordEmbed(buildInventoryAndFishingEmbed(true))
						elseif cmd == "hop" and targetMatches then
							task.wait(0.15 + math.random() * 0.9)
							postDiscordEmbed({
								title = "Remote Server Hop — " .. LocalPlayer.Name,
								description = "Hopping to a random open server now...",
								color = 5763719,
								timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
							})
							if _runServerHopFn then
								_runServerHopFn("random", HopRandBtn, "Server Hop (Random)")
							end
						elseif cmd == "fish" then
							local subCmd, nameFilter = arg:match("^(%S+)%s*(.*)$")
							subCmd = subCmd or ""
							nameFilter = nameFilter or ""
							local fishTargetOk = (nameFilter == "" or nameFilter == "all" or myNameLower:find(nameFilter, 1, true) == 1)
							if (subCmd == "on" or subCmd == "start") and fishTargetOk then
								State.AutoFish = true
								State.FishPanic = true
								State.FishPanicHop = true
								State.AutoFishResumeAt = 0
								refreshAllButtons()
								saveSettings(true)
								tryEquipFishingRod(true)
								writeMyAccountSnapshot()
								task.wait(0.15 + math.random() * 0.9)
								postDiscordEmbed({ title = "Remote AutoFish: ON (" .. LocalPlayer.Name .. ")", color = 5763719 })
							elseif (subCmd == "off" or subCmd == "stop") and fishTargetOk then
								State.AutoFish = false
								State.FishPanic = false
								State.FishPanicHop = false
								State.FishPanicActive = false
								State.FishPanicWantHop = false
								State.FishPanicClearSince = 0
								State.FishPhase = "idle"
								State.AutoFishStatus = nil
								setReelMouse(false)
								refreshAllButtons()
								saveSettings(true)
								writeMyAccountSnapshot()
								task.wait(0.15 + math.random() * 0.9)
								postDiscordEmbed({ title = "Remote AutoFish: OFF (" .. LocalPlayer.Name .. ")", color = 15158332 })
							elseif subCmd == "" then
								task.spawn(function()
									tryPostCoordinatedSingleEmbed(msgId, function()
										return buildLeaderboardEmbed()
									end)
								end)
							end
						elseif cmd == "render" then
							local subCmd, nameFilter = arg:match("^(%S+)%s*(.*)$")
							subCmd = subCmd or ""
							nameFilter = nameFilter or ""
							local renderTargetOk = (nameFilter == "" or nameFilter == "all" or myNameLower:find(nameFilter, 1, true) == 1)
							if subCmd == "off" and renderTargetOk then
								State.DisableRendering = true
								applyDisableRendering(true)
								refreshAllButtons()
								saveSettings(true)
								writeMyAccountSnapshot()
								task.wait(0.15 + math.random() * 0.9)
								postDiscordEmbed({ title = "3D Rendering: DISABLED (" .. LocalPlayer.Name .. ")", color = 5763719 })
							elseif subCmd == "on" and renderTargetOk then
								State.DisableRendering = false
								applyDisableRendering(false)
								refreshAllButtons()
								saveSettings(true)
								writeMyAccountSnapshot()
								task.wait(0.15 + math.random() * 0.9)
								postDiscordEmbed({ title = "3D Rendering: ENABLED (" .. LocalPlayer.Name .. ")", color = 3447003 })
							end
						elseif cmd == "help" then
							task.spawn(function()
								tryPostCoordinatedSingleEmbed(msgId, function()
									return {
										title = "Link Start AIO — Discord Commands",
										description = "`!status` (or `!lb`) — Combined Multi-Account Leaderboard (Total Col + Fish Worth & Cardinal Hearts)\n`!status <name>` — Single-Account Summary\n`!bag <name>` — Full Itemized Backpack (Fishing Drops + Non-Fishing Items)\n`!hop [name]` — Force Random Server Hop\n`!fish on/off [name]` — Toggle AutoFish remotely\n`!render off/on [name]` — Toggle 3D GPU Rendering remotely",
										color = 5793266,
									}
								end)
							end)
						end
					end
				end
			end
		end
		task.wait(4 + math.random() * 1.5)
	end
end)

local _lastPvpAlertAt = 0
local _lastLeaveAlertAt = 0
local _lastDeathAlertAt = 0
local _lastDisconnectAlertAt = 0
local OFFLINE_ALERT_FILE = "link_start_aio_offline_alerts.json"

local function markSelfOfflineAlerted()
	local uidStr = tostring(LocalPlayer.UserId)
	local tbl = readJsonFileSafe(OFFLINE_ALERT_FILE) or {}
	local snap = readJsonFileSafe(ACCT_SNAP_FILE)
	tbl[uidStr] = math.max(os.time(), (typeof(snap) == "table" and tonumber(snap.updatedUnix)) or 0)
	writeJsonFileSafe(OFFLINE_ALERT_FILE, tbl)
end

State._markIntentionalHop = function()
	State.ServerHoppingUntil = os.clock() + 35
	local snap = readJsonFileSafe(ACCT_SNAP_FILE)
	if typeof(snap) == "table" then
		snap.hoppingUntil = os.time() + 50
		writeJsonFileSafe(ACCT_SNAP_FILE, snap)
	end
end

State._markCleanClose = function()
	local snap = readJsonFileSafe(ACCT_SNAP_FILE)
	if typeof(snap) == "table" then
		snap.closedCleanly = true
		writeJsonFileSafe(ACCT_SNAP_FILE, snap)
	end
end

track(LocalPlayer.OnTeleport:Connect(function(tpState)
	if State.Destroyed then return end
	if tpState == Enum.TeleportState.Started or tpState == Enum.TeleportState.InProgress or tpState == Enum.TeleportState.RequestedFromServer then
		if State._markIntentionalHop then pcall(State._markIntentionalHop) end
	end
end))

local function fireDisconnectAlert(reasonText)
	local nowD = os.clock()
	local rStr = tostring(reasonText or "Lost connection to game server")
	-- Prevent 60s duplicate webhook spam while sitting on a fatal Error Code 267 / kick popup
	if State._lastDisconnectReason == rStr and (nowD - _lastDisconnectAlertAt) < 1800 then
		return
	end
	if (nowD - _lastDisconnectAlertAt) < 45 then return end
	_lastDisconnectAlertAt = nowD
	State._lastDisconnectReason = rStr
	State.LastKickReason = rStr
	State.LastKickAt = os.time()
	pcall(function()
		local snap = readJsonFileSafe(ACCT_SNAP_FILE)
		if typeof(snap) == "table" then
			snap.kickReason = rStr
			snap.kickAt = State.LastKickAt
			writeJsonFileSafe(ACCT_SNAP_FILE, snap)
		end
	end)
	markSelfOfflineAlerted()
	sendDiscordWebhook(
		"ALERT: DISCONNECTED / LOST CONNECTION!",
		string.format("Reason: **%s**\nAutoFish was: **%s**", rStr, tostring(State.AutoFish)),
		15158332
	)
end

local function isTeleportRetryPrompt(msg)
	local l = typeof(msg) == "string" and msg:lower() or ""
	if os.clock() < (State.ServerHoppingUntil or 0) then
		if l:find("teleport") or l:find("full") or l:find("restricted") or l:find("unauthorized") or l == "" then
			return true
		end
	end
	return false
end

local _guiSvc = game:GetService("GuiService")
track(_guiSvc.ErrorMessageChanged:Connect(function()
	if State.Destroyed then return end
	local okM, errMsg = pcall(function() return _guiSvc:GetErrorMessage() end)
	local okC, errCode = pcall(function() return _guiSvc:GetErrorCode() end)
	errMsg = (okM and typeof(errMsg) == "string") and errMsg or ""
	if errMsg ~= "" and not isTeleportRetryPrompt(errMsg) then
		local codeStr = (okC and errCode and errCode ~= Enum.ConnectionError.OK) and (" [" .. tostring(errCode.Name) .. "]") or ""
		fireDisconnectAlert(errMsg .. codeStr)
	end
end))

-- Watch CoreGui.RobloxPromptGui ErrorPrompt + Sibling Crash/Vanish Watchdog
task.spawn(function()
	task.wait(10 + math.random() * 4)
	while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
		-- 1) Check visible Roblox disconnect prompt on this client
		pcall(function()
			local pg = CoreGui:FindFirstChild("RobloxPromptGui")
			local ov = pg and pg:FindFirstChild("promptOverlay")
			local ep = ov and ov:FindFirstChild("ErrorPrompt")
			if ep and ep.Visible then
				local msgLbl = ep:FindFirstChild("ErrorMessage", true)
				local txt = (msgLbl and msgLbl:IsA("TextLabel") and msgLbl.Text) or "Disconnected (ErrorPrompt visible)"
				if not isTeleportRetryPrompt(txt) then
					fireDisconnectAlert(txt)
				end
			end
		end)

		-- 2) Sibling Crash / Disappear Watchdog (only active Leader #1 alerts, once per vanished account)
		pcall(function()
			if getMyLeaderRank(45) ~= 1 then return end
			local uidSet = {}
			local idx = readJsonFileSafe(ACCT_INDEX_FILE)
			if typeof(idx) == "table" then
				for k, v in pairs(idx) do
					if v == true and tostring(k):match("^%d+$") then uidSet[tostring(k)] = true end
				end
			end
			if typeof(listfiles) == "function" then
				local okL, files = pcall(listfiles, "")
				if okL and typeof(files) == "table" then
					for _, f in ipairs(files) do
						if typeof(f) == "string" then
							local uid = f:match("link_start_aio_acct_(%d+)%.json$")
							if uid then uidSet[uid] = true end
						end
					end
				end
			end
			local nowU = os.time()
			local myUidStr = tostring(LocalPlayer.UserId)
			local alerted = readJsonFileSafe(OFFLINE_ALERT_FILE) or {}
			local changed = false
			for uidStr in pairs(uidSet) do
				if uidStr ~= myUidStr then
					local entry = readJsonFileSafe("link_start_aio_acct_" .. uidStr .. ".json")
					if typeof(entry) == "table" and typeof(entry.name) == "string" and entry.closedCleanly ~= true then
						local lastU = tonumber(entry.updatedUnix) or 0
						local hopUntil = tonumber(entry.hoppingUntil) or 0
						local age = nowU - lastU
						if lastU > 0 and nowU > hopUntil and age >= 95 and age <= 900 then
							if (tonumber(alerted[uidStr]) or 0) < lastU then
								alerted[uidStr] = lastU
								changed = true
								writeJsonFileSafe(OFFLINE_ALERT_FILE, alerted)
								postDiscordEmbed({
									title = "ALERT: ACCOUNT GONE / CRASHED / OFFLINE!",
									description = string.format("**%s** disappeared / stopped responding (**%ds** since last heartbeat)!\nPossible Roblox crash, silent disconnect, or closed client.", entry.name, age),
									color = 10038562,
									fields = {
										{ name = "Account", value = entry.name, inline = true },
										{ name = "Last Floor / AutoFish", value = string.format("Floor %d | AutoFish: **%s**", tonumber(entry.floor) or 1, entry.autoFish and "ON" or "OFF"), inline = true },
										{ name = "Last Total Worth", value = "`" .. formatCommaInt(entry.totalWorth or 0) .. " Col`", inline = true },
										{ name = "Last Server", value = string.format("%s (%dp)\nJobId: `%s`", tostring(entry.serverName or "Unknown"), tonumber(entry.serverPlayers) or 0, tostring(entry.jobId or "?")), inline = false },
									},
									timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
								})
							end
						end
					end
				end
			end
			if changed then
				writeJsonFileSafe(OFFLINE_ALERT_FILE, alerted)
			end
		end)
		task.wait(20)
	end
end)

local function alertIfAttacked(reason)
	local nowA = os.clock()
	if (nowA - _lastPvpAlertAt) < 30 then return end
	_lastPvpAlertAt = nowA
	sendDiscordWebhook("ALERT: Attacked / PvP Tagged!", reason or "PlayerCombatUntil became active.", 15105570)
end

local function watchCharacterForWebhook(char)
	if not char then return end
	task.spawn(function()
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum or State.Destroyed then return end
		local lastHp = hum.Health
		track(hum.HealthChanged:Connect(function(newHp)
			if State.Destroyed then return end
			if newHp < lastHp - 1 then
				local srvNow = Workspace:GetServerTimeNow()
				local pvpU = LocalPlayer:GetAttribute("PlayerCombatUntil")
				if typeof(pvpU) == "number" and srvNow < pvpU then
					alertIfAttacked(string.format("Took %.0f damage in PvP combat!", lastHp - newHp))
				end
			end
			lastHp = newHp
		end))
		track(hum.Died:Connect(function()
			if State.Destroyed then return end
			local nowD = os.clock()
			if (nowD - _lastDeathAlertAt) < 5 then return end
			_lastDeathAlertAt = nowD
			local srvNow = Workspace:GetServerTimeNow()
			local pvpU = LocalPlayer:GetAttribute("PlayerCombatUntil")
			local mobU = LocalPlayer:GetAttribute("EnemyCombatUntil")
			local tagInfo = (typeof(pvpU) == "number" and srvNow < pvpU) and "PvP Combat (Player)"
				or ((typeof(mobU) == "number" and srvNow < mobU) and "Mob Combat" or "Unknown / Environmental")
			sendDiscordWebhook("ALERT: YOU WERE KILLED!", "Death cause: **" .. tagInfo .. "**\nAutoFish was: **" .. tostring(State.AutoFish) .. "**", 15548997)
		end))
	end)
end

if LocalPlayer.Character then
	watchCharacterForWebhook(LocalPlayer.Character)
end
track(LocalPlayer.CharacterAdded:Connect(function(char)
	if not State.Destroyed then
		watchCharacterForWebhook(char)
	end
end))
track(LocalPlayer:GetAttributeChangedSignal("PlayerCombatUntil"):Connect(function()
	if State.Destroyed then return end
	local pvpU = LocalPlayer:GetAttribute("PlayerCombatUntil")
	if typeof(pvpU) == "number" and Workspace:GetServerTimeNow() < pvpU then
		alertIfAttacked("Player hit you — 60s PvP combat tag active!")
	end
end))
track(Players.PlayerRemoving:Connect(function(plr)
	if plr ~= LocalPlayer or State.Destroyed then return end
	local nowL = os.clock()
	if (nowL - _lastLeaveAlertAt) < 5 then return end
	local srvNow = Workspace:GetServerTimeNow()
	local pvpU = LocalPlayer:GetAttribute("PlayerCombatUntil")
	local mobU = LocalPlayer:GetAttribute("EnemyCombatUntil")
	local inPvp = (typeof(pvpU) == "number" and srvNow < pvpU) or (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
	local inMob = (typeof(mobU) == "number" and srvNow < mobU)
	if inPvp or inMob then
		_lastLeaveAlertAt = nowL
		markSelfOfflineAlerted()
		sendDiscordWebhook(
			"ALERT: LEFT / DISCONNECTED WHILE ATTACKED!",
			inPvp and "Disconnected while **PvP combat-tagged** (possible combat-log death / 25% bag drop)!"
				or "Disconnected while **mob combat-tagged**!",
			10038562
		)
	elseif os.clock() >= (State.ServerHoppingUntil or 0) then
		_lastLeaveAlertAt = nowL
		fireDisconnectAlert("Disconnected / left server (not an intentional server hop)")
	end
end))
end

local TeleportService = game:GetService("TeleportService")
local hoppingServer = false
local _cachedServers = nil
local _cachedServersAt = 0
local _cachedFloorNum = 1
local _failedServerIds = {} -- [jobId] = expireClock (180s blacklist)
local _activeHop = nil -- { mode, btn, label, targetId, token }
local _hopToken = 0
local _hopRetryCount = 0

local function isServerBlacklisted(id)
	local exp = _failedServerIds[id]
	if not exp then return false end
	if os.clock() >= exp then
		_failedServerIds[id] = nil
		return false
	end
	return true
end

local function blacklistServer(id)
	if typeof(id) == "string" and id ~= "" then
		_failedServerIds[id] = os.clock() + 180
	end
end

local function filterAvailableServers(list)
	if not list or #list == 0 then return nil end
	local clean = {}
	for _, s in ipairs(list) do
		if not isServerBlacklisted(s.id) then
			table.insert(clean, s)
		end
	end
	return #clean > 0 and clean or list
end

local function isPlayerInCombatNow()
	local srvNow = Workspace:GetServerTimeNow()
	local pvpU = LocalPlayer:GetAttribute("PlayerCombatUntil")
	local mobU = LocalPlayer:GetAttribute("EnemyCombatUntil")
	return (typeof(pvpU) == "number" and srvNow < pvpU)
		or (typeof(mobU) == "number" and srvNow < mobU)
		or (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
end

local function getCurrentFloorNum()
	local floorNum = 1
	local fdInst = Shared and Shared:FindFirstChild("FloorData")
	if fdInst then
		local okF, fd = pcall(require, fdInst)
		restoreCap()
		if okF and typeof(fd) == "table" and typeof(fd.here) == "function" then
			local okH, h = pcall(fd.here)
			restoreCap()
			if okH and typeof(h) == "number" then floorNum = h end
		end
	end
	return floorNum
end

local function matchesLevelBracket(bracketStr)
	if typeof(bracketStr) ~= "string" or bracketStr == "" then
		return true
	end
	local myLvl = tonumber(LocalPlayer:GetAttribute("Level"))
	if not myLvl then
		return true
	end
	local lo, hi = bracketStr:match("(%d+)%s*-%s*(%d+)")
	lo, hi = tonumber(lo), tonumber(hi)
	if lo and hi then
		return myLvl >= lo and myLvl <= hi
	end
	return true
end

local function refreshServerCache()
	if State.Destroyed then return nil end
	local req = Remotes and Remotes:FindFirstChild("ServerListRequest")
	if not (req and req:IsA("RemoteFunction")) then return nil end
	local floorNum = getCurrentFloorNum()
	local okList, res = pcall(function()
		return req:InvokeServer("List", {})
	end)
	restoreCap()
	local list = (okList and typeof(res) == "table" and typeof(res.servers) == "table") and res.servers or nil
	if list and #list > 0 then
		local healthy, anyOpen = {}, {}
		for _, s in ipairs(list) do
			if typeof(s) == "table" and s.id ~= nil and s.here ~= true and s.full ~= true and matchesLevelBracket(s.bracket) then
				local sid = tostring(s.id)
				if sid ~= "" and sid ~= game.JobId then
					local pCount = tonumber(s.players) or 0
					local pMax = tonumber(s.max) or tonumber(s.maxPlayers) or 20
					-- Skip 0-player dead/closing servers completely; prefer >=2 players with >=2 free slots
					if pCount >= 1 and pCount < pMax then
						local entry = { id = sid, players = pCount, max = pMax }
						table.insert(anyOpen, entry)
						if pCount >= 2 and pCount <= math.max(2, pMax - 2) then
							table.insert(healthy, entry)
						end
					end
				end
			end
		end
		local cands = (#healthy > 0) and healthy or anyOpen
		_cachedServers = cands
		_cachedServersAt = os.clock()
		_cachedFloorNum = floorNum
		return cands
	end
	return nil
end

-- Background server list pre-cache (every 60s) so Panic/Staff hop fires Join immediately with 0 List delay
task.spawn(function()
	task.wait(4)
	while not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN do
		if (State.FishPanicHop or State.StaffAutoLeave or State.AutoHop4H) and LocalPlayer:GetAttribute("InWorld") == true then
			pcall(refreshServerCache)
		end
		task.wait(60)
	end
end)

local function dismissTeleportErrorPrompt()
	pcall(function()
		local promptGui = CoreGui:FindFirstChild("RobloxPromptGui")
		local overlay = promptGui and promptGui:FindFirstChild("promptOverlay")
		local errPrompt = overlay and overlay:FindFirstChild("ErrorPrompt")
		if errPrompt then
			errPrompt.Visible = false
		end
		TeleportService:TeleportCancel()
	end)
end

local runServerHop
local function retryFailedHop(reasonText)
	if State.Destroyed or not _activeHop then return end
	local info = _activeHop
	blacklistServer(info.targetId)
	_activeHop = nil
	hoppingServer = false
	dismissTeleportErrorPrompt()
	if isPlayerInCombatNow() then
		if info.btn and info.btn.Parent then info.btn.Text = "Blocked (in combat)" end
		return
	end
	if _hopRetryCount >= 5 then
		_hopRetryCount = 0
		if info.btn and info.btn.Parent then
			info.btn.Text = "Hop failed (5 tries)"
			task.delay(3, function() if not State.Destroyed and info.btn and info.btn.Parent then info.btn.Text = info.label end end)
		end
		return
	end
	_hopRetryCount += 1
	if info.btn and info.btn.Parent then
		info.btn.Text = string.format("TP failed -> Instant retry %d/5...", _hopRetryCount)
	end
	task.defer(function()
		if not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN and not isPlayerInCombatNow() then
			runServerHop("random", info.btn, info.label, true)
		end
	end)
end

track(TeleportService.TeleportInitFailed:Connect(function(plr, tpResult, errMsg)
	if plr == LocalPlayer and _activeHop then
		retryFailedHop(tostring(errMsg or tpResult))
	end
end))
track(LocalPlayer.OnTeleport:Connect(function(tpState)
	if tpState == Enum.TeleportState.Failed and _activeHop then
		retryFailedHop("TeleportState.Failed")
	end
end))

runServerHop = function(mode, btn, defaultLabel, isRetry)
	if hoppingServer or State.Destroyed then return end
	hoppingServer = true
	if not isRetry then
		_hopRetryCount = 0
	end
	_hopToken += 1
	local myToken = _hopToken
	if btn and btn.Parent then btn.Text = isRetry and string.format("Retrying (%d/5)...", _hopRetryCount) or "Hopping..." end
	task.spawn(function()
		local req = Remotes:FindFirstChild("ServerListRequest")
		if not (req and req:IsA("RemoteFunction")) then
			if btn and btn.Parent then btn.Text = "No ServerListRequest!" end
			task.delay(2, function() if not State.Destroyed and btn and btn.Parent then btn.Text = defaultLabel end hoppingServer = false end)
			return
		end
		local candidates = nil
		local floorNum = _cachedFloorNum
		if _cachedServers and #_cachedServers > 0 and (os.clock() - _cachedServersAt) <= 90 then
			local unblacklisted = {}
			for _, s in ipairs(_cachedServers) do
				if not isServerBlacklisted(s.id) then
					table.insert(unblacklisted, s)
				end
			end
			if #unblacklisted > 0 then
				candidates = unblacklisted
			end
		end
		if not candidates or #candidates == 0 then
			if btn and btn.Parent then btn.Text = "Fetching servers..." end
			candidates = filterAvailableServers(refreshServerCache())
			floorNum = _cachedFloorNum
		end
		if not candidates or #candidates == 0 then
			if btn and btn.Parent then btn.Text = "No other open servers" end
			task.delay(2, function() if not State.Destroyed and btn and btn.Parent then btn.Text = defaultLabel end hoppingServer = false end)
			return
		end
		local pick
		if mode == "random" or isRetry then
			pick = candidates[math.random(1, #candidates)]
		else
			table.sort(candidates, function(a, b) return a.players < b.players end)
			pick = candidates[1]
		end
		_activeHop = { mode = mode, btn = btn, label = defaultLabel, targetId = pick.id, token = myToken }
		if State._markIntentionalHop then pcall(State._markIntentionalHop) end
		if btn and btn.Parent then btn.Text = string.format("Joining F%d (%d plrs)...", floorNum, pick.players) end
		saveSettings(true)
		queueSelfOnTeleport()
		local okJoin, j1, j2 = pcall(function()
			return req:InvokeServer("Join", pick.id)
		end)
		restoreCap()
		local isCombatBlock = typeof(j2) == "string" and j2:lower():find("combat") ~= nil
		if (not okJoin or j1 == false) and not isCombatBlock then
			retryFailedHop(tostring(j2 or "Join refused"))
			return
		end
		if isCombatBlock then
			_activeHop = nil
			if btn and btn.Parent then btn.Text = "Blocked: " .. j2:sub(1, 22) end
			task.delay(3, function() if not State.Destroyed and btn and btn.Parent then btn.Text = defaultLabel end hoppingServer = false end)
			return
		end
		-- 5s stuck-teleport watchdog: if we're still in the same server after 5s, blacklist & immediately try another server
		task.delay(5, function()
			if not State.Destroyed and getgenv().__LINK_START_AIO_GEN == MY_AIO_GEN and _activeHop and _activeHop.token == myToken then
				retryFailedHop("Teleport timed out (5s)")
			end
		end)
	end)
end

track(HopLowBtn.MouseButton1Click:Connect(function()
	runServerHop("lowest", HopLowBtn, "Server Hop (Lowest Pop)")
end))
_runServerHopFn = runServerHop
State._serverHopNow = function(mode)
	if State.Destroyed then return false, "Destroyed" end
	if hoppingServer then return false, "Already hopping" end
	local m = (mode == "lowest") and "lowest" or "random"
	runServerHop(m, m == "lowest" and HopLowBtn or HopRandBtn, m == "lowest" and "Server Hop (Lowest Pop)" or "Server Hop (Random)")
	return true, "Server hopping (" .. m .. ")..."
end
track(HopRandBtn.MouseButton1Click:Connect(function()
	runServerHop("random", HopRandBtn, "Server Hop (Random)")
end))

State.BanWatchCount = 0
local function logBanWatch(kind, msg)
	local ts = os.date("%Y-%m-%d %H:%M:%S")
	local line = string.format("[%s] [%s] %s\n", ts, tostring(kind), tostring(msg))
	if appendfile then
		pcall(appendfile, "link_start_banwatch.log", line)
	elseif writefile then
		local prev = (isfile and isfile("link_start_banwatch.log") and readfile) and select(2, pcall(readfile, "link_start_banwatch.log")) or ""
		pcall(writefile, "link_start_banwatch.log", tostring(prev or "") .. line)
	end
	local tagMsg = string.format("[BANWATCH][%s] %s", tostring(kind), tostring(msg))
	if getgenv().__SAFE_CONSOLE_LOG then
		getgenv().__SAFE_CONSOLE_LOG("ERR", tagMsg)
	else
		warn(tagMsg)
	end
	if not State.Destroyed then
		State.BanWatchCount = (State.BanWatchCount or 0) + 1
		restoreCap()
		pcall(function()
			BanWatchLbl.TextColor3 = Color3.fromRGB(255, 95, 95)
			BanWatchLbl.Text = string.format("BanWatch: %d FLAG(S) | %s: %s", State.BanWatchCount, tostring(kind), tostring(msg):sub(1, 70))
		end)
	end
end

getgenv().__LINK_START_BANWATCH_CB = logBanWatch
do
	local ScriptContext = game:GetService("ScriptContext")
	local GuiService = game:GetService("GuiService")
	track(ScriptContext.Error:Connect(function(msg, trace, scriptInst)
		if State.Destroyed then return end
		local src = scriptInst and pcall(function() return scriptInst:GetFullName() end) and scriptInst:GetFullName() or "Executor/Unknown"
		logBanWatch("LUA_ERR", string.format("%s | src=%s", tostring(msg), tostring(src)))
	end))
	track(GuiService.ErrorMessageChanged:Connect(function()
		if State.Destroyed then return end
		local ok, errMsg = pcall(function() return GuiService:GetErrorMessage() end)
		if ok and typeof(errMsg) == "string" and errMsg ~= "" then
			logBanWatch("KICK/ERR", errMsg)
		end
	end))
	-- No __namecall / metamethod hooking (NamecallWatch.client.luau actively probes __namecall every 5s).
	task.spawn(function()
		while not State.Destroyed do
			task.wait(15)
			if State.Destroyed then break end
			if getconnections then
				local ok, conns = pcall(getconnections, LocalPlayer.Idled)
				if ok and typeof(conns) == "table" then
					local active = 0
					for _, c in ipairs(conns) do
						if c.Enabled ~= false then active += 1 end
					end
					if active == 0 then
						logBanWatch("IDLED_TAMPER", "Player.Idled has 0 active connections (TamperWatch will flag!)")
					end
				end
			end
		end
	end)
end

-- Global Status Footer
local StatusLbl = Instance.new("TextLabel")
StatusLbl.Size = UDim2.new(1, -16, 0, 20)
StatusLbl.Position = UDim2.new(0, 8, 1, -22)
StatusLbl.BackgroundTransparency = 1
StatusLbl.Font = Enum.Font.Gotham
StatusLbl.TextSize = 11
StatusLbl.TextColor3 = Color3.fromRGB(185, 192, 210)
StatusLbl.TextXAlignment = Enum.TextXAlignment.Left
StatusLbl.Text = "Status: Ready"
StatusLbl.Parent = Menu

-- Staff Watch logic (includes full DevHide / PlayerOf / DevHideCharacter / Unlisted / GameMaster detection)
local function refreshStaffUI()
	restoreCap()
	pcall(function()
		local names = {}
		for _, info in pairs(State.StaffDetected) do
			table.insert(names, string.format("%s [%s]", info.name, info.rank:upper()))
		end
		if #names > 0 then
			StaffLbl.TextColor3 = Color3.fromRGB(255, 85, 85)
			StaffLbl.Text = "STAFF: " .. table.concat(names, ", ")
			MenuStroke.Color = Color3.fromRGB(245, 55, 55)
		else
			StaffLbl.TextColor3 = Color3.fromRGB(95, 225, 145)
			StaffLbl.Text = "Staff Watch: CLEAR"
			MenuStroke.Color = Color3.fromRGB(70, 140, 225)
		end
	end)
end

local function flagStaff(uid, name, rank)
	if State.Destroyed then return end
	restoreCap()
	local key = uid or tostring(name or "HiddenAdmin")
	local isNew = State.StaffDetected[key] == nil
	State.StaffDetected[key] = { name = tostring(name or "HiddenAdmin"), rank = tostring(rank or "staff") }
	-- Trigger emergency server hop FIRST so UI/sound can never delay or block evacuation
	if isNew and State.StaffAutoLeave then
		State.StaffWantHop = true
		local srvNow = Workspace:GetServerTimeNow()
		local pvpU = LocalPlayer:GetAttribute("PlayerCombatUntil")
		local mobU = LocalPlayer:GetAttribute("EnemyCombatUntil")
		local inCbt = (typeof(pvpU) == "number" and srvNow < pvpU)
			or (typeof(mobU) == "number" and srvNow < mobU)
			or (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
		if not inCbt then
			State.LastStaffHopAt = os.clock()
			task.spawn(function()
				restoreCap()
				runServerHop("random", HopRandBtn, "Server Hop (Random)")
			end)
		end
	end
	refreshStaffUI()
	if isNew then
		logBanWatch("STAFF", string.format("%s (%s) -> %s", tostring(name), tostring(uid), tostring(rank)))
		warn(string.format("[LinkStartAIO] STAFF DETECTED: %s (%s) -> %s", tostring(name), tostring(uid), tostring(rank)))
		pcall(function()
			local s = Instance.new("Sound")
			s.SoundId = "rbxassetid://9114222045"
			s.Volume = 1.5
			s.Parent = SoundService
			s:Play()
			task.delay(2, function() pcall(function() s:Destroy() end) end)
		end)
	end
end

local checkPlayerStaff
do
	local watchedStaffPlrs = setmetatable({}, { __mode = "k" })
	local playerOfMod = nil
	pcall(function()
		local sh = ReplicatedStorage:FindFirstChild("Shared")
		local po = sh and sh:FindFirstChild("PlayerOf")
		if po and po:IsA("ModuleScript") then
			playerOfMod = require(po)
			restoreCap()
		end
	end)

	local function getFastAttrStaffRank(plr)
		if not plr or plr == LocalPlayer then return nil end
		if plr:GetAttribute("DevHidden") == true then return "DEVHIDE" end
		if plr:GetAttribute("GameMaster") == true or plr:GetAttribute("GMHidden") == true then return "GAMEMASTER" end
		if plr:GetAttribute("Unlisted") == true then return "UNLISTED_STAFF" end
		if Admins then
			if typeof(Admins.allowedAttribute) == "string" and plr:GetAttribute(Admins.allowedAttribute) == true then return "ADMIN" end
			if typeof(Admins.otherAdminAttribute) == "string" and plr:GetAttribute(Admins.otherAdminAttribute) == true then return "OTHERADMIN" end
			if typeof(Admins.moderatorAttribute) == "string" and plr:GetAttribute(Admins.moderatorAttribute) == true then return "MODERATOR" end
		end
		return nil
	end

	checkPlayerStaff = function(plr)
		if State.Destroyed or not plr or plr == LocalPlayer then return end
		if not watchedStaffPlrs[plr] then
			watchedStaffPlrs[plr] = true
			track(plr.AttributeChanged:Connect(function()
				if State.Destroyed then return end
				local fastR = getFastAttrStaffRank(plr)
				if fastR then
					flagStaff(plr.UserId, plr.Name, fastR)
				end
			end))
		end
		local fastRank = getFastAttrStaffRank(plr)
		if fastRank then
			flagStaff(plr.UserId, plr.Name, fastRank)
			return
		end
		task.spawn(function()
			restoreCap()
			if State.Destroyed then return end
			local rank = getFastAttrStaffRank(plr)
			if not rank and Admins then
				if typeof(Admins.rankOf) == "function" then
					local ok, r = pcall(Admins.rankOf, plr)
					if ok and typeof(r) == "string" then rank = r end
				end
				if not rank and typeof(Admins.staffId) == "function" then
					local ok, st = pcall(Admins.staffId, plr.UserId)
					if ok and st == true then rank = "staff" end
				end
			end
			if not rank and game.CreatorType == Enum.CreatorType.User and plr.UserId == game.CreatorId then
				rank = "owner"
			end
			-- Never gate on plr.Parent: DevHideClient sets plr.Parent = nil to hide moderators from Players:GetPlayers()!
			if rank then
				flagStaff(plr.UserId, plr.Name, rank)
			end
		end)
	end

	local function resolveHiddenName(uid)
		if typeof(uid) == "number" then
			if playerOfMod and typeof(playerOfMod.byUserId) == "function" then
				local okP, p = pcall(playerOfMod.byUserId, uid)
				if okP and typeof(p) == "Instance" then
					return p.Name, p
				end
			end
			local p2 = Players:GetPlayerByUserId(uid)
			if p2 then return p2.Name, p2 end
		end
		return "HiddenStaff_" .. tostring(uid), nil
	end

	local function inspectDevHideChar(inst)
		if State.Destroyed or typeof(inst) ~= "Instance" then return end
		local ownerUid = inst:GetAttribute("DevHideOwner")
		if typeof(ownerUid) == "number" and ownerUid ~= LocalPlayer.UserId then
			local nm, pObj = resolveHiddenName(ownerUid)
			flagStaff(ownerUid, nm, "DEVHIDE_CHAR")
			if pObj then checkPlayerStaff(pObj) end
		elseif inst ~= LocalPlayer.Character then
			flagStaff(inst.Name, inst.Name, "DEVHIDE_CHAR")
		end
	end

	local function scanHiddenStaffSources()
		if State.Destroyed then return end
		-- 1. Scan CollectionService "DevHideCharacter" tagged models
		local okTag, tagged = pcall(function() return CollectionService:GetTagged("DevHideCharacter") end)
		if okTag and typeof(tagged) == "table" then
			for _, m in ipairs(tagged) do
				inspectDevHideChar(m)
			end
		end
		-- 2. Scan PlayerOf internal held table (catches DevHidden moderators with plr.Parent == nil even without a character)
		if playerOfMod and typeof(playerOfMod.held) == "function" then
			local getUpvals = (typeof(debug) == "table" and typeof(debug.getupvalues) == "function" and debug.getupvalues)
				or (typeof(getupvalues) == "function" and getupvalues)
				or nil
			if getUpvals then
				local okU, ups = pcall(getUpvals, playerOfMod.held)
				if okU and typeof(ups) == "table" then
					for _, uv in pairs(ups) do
						if typeof(uv) == "table" then
							for uidKey, heldPlr in pairs(uv) do
								if typeof(heldPlr) == "Instance" and heldPlr:IsA("Player") and heldPlr ~= LocalPlayer then
									flagStaff(heldPlr.UserId, heldPlr.Name, "DEVHIDE_HELD")
									checkPlayerStaff(heldPlr)
								elseif typeof(uidKey) == "number" and uidKey ~= LocalPlayer.UserId then
									local nm = resolveHiddenName(uidKey)
									flagStaff(uidKey, nm, "DEVHIDE_HELD")
								end
							end
						end
					end
				end
			end
		end
	end

	for _, p in ipairs(Players:GetPlayers()) do checkPlayerStaff(p) end
	scanHiddenStaffSources()
	track(CollectionService:GetInstanceAddedSignal("DevHideCharacter"):Connect(inspectDevHideChar))

	track(ScanStaffBtn.MouseButton1Click:Connect(function()
		local list = Players:GetPlayers()
		StaffLbl.TextColor3 = Color3.fromRGB(255, 220, 110)
		StaffLbl.Text = string.format("Scanning %d players + DevHide...", #list)
		for _, p in ipairs(list) do
			checkPlayerStaff(p)
		end
		scanHiddenStaffSources()
		task.delay(0.8, function()
			if State.Destroyed then return end
			refreshStaffUI()
			local count = 0
			for _ in pairs(State.StaffDetected) do count += 1 end
			if count == 0 then
				StaffLbl.Text = string.format("Staff Watch: CLEAR (%d + DevHide)", #list)
			end
		end)
	end))

	track(Players.PlayerAdded:Connect(checkPlayerStaff))
	track(Players.PlayerRemoving:Connect(function(plr)
		-- Do NOT clear StaffDetected on PlayerRemoving if DevHideClient just set plr.Parent = nil!
		if plr:GetAttribute("DevHidden") == true then
			flagStaff(plr.UserId, plr.Name, "DEVHIDE")
			return
		end
		if playerOfMod and typeof(playerOfMod.isHeld) == "function" then
			local okH, held = pcall(playerOfMod.isHeld, plr)
			if okH and held == true then
				flagStaff(plr.UserId, plr.Name, "DEVHIDE")
				return
			end
		end
		if State.StaffDetected[plr.UserId] then
			State.StaffDetected[plr.UserId] = nil
			refreshStaffUI()
		end
	end))

	if DevHideEvent and DevHideEvent:IsA("RemoteEvent") then
		track(DevHideEvent.OnClientEvent:Connect(function(a1, a2)
			if State.Destroyed then return end
			-- Actual game signature: DevHideEvent("Hide" | "Show" | "Left", userId)
			if typeof(a1) == "string" and typeof(a2) == "number" then
				if a2 == LocalPlayer.UserId then return end
				if a1 == "Left" then
					if State.StaffDetected[a2] then
						State.StaffDetected[a2] = nil
						refreshStaffUI()
					end
				else
					local nm, pObj = resolveHiddenName(a2)
					flagStaff(a2, nm, "DEVHIDE_" .. a1:upper())
					if pObj then checkPlayerStaff(pObj) end
				end
			elseif typeof(a1) == "Instance" and a1:IsA("Player") and a2 ~= false then
				flagStaff(a1.UserId, a1.Name, "DEVHIDE")
			end
		end))
	end

	task.spawn(function()
		while not State.Destroyed do
			task.wait(2.0)
			if State.Destroyed then break end
			pcall(scanHiddenStaffSources)
		end
	end)
end

-- Native BillboardGui ESP pool (engine-projected at full FPS, zero camera lag, zero stuck Drawing text)
local ESPFolder = Instance.new("Folder")
ESPFolder.Name = randomTag()
pcall(function() ESPFolder.Parent = RenderHost end)

local guiOk = pcall(function() ScreenGui.Parent = GuiHost end)
if not guiOk then
	pcall(function() ScreenGui.Parent = CoreGui end)
end

local function removeBillboard(target)
	local b = State.Billboards[target]
	if b then
		State.Billboards[target] = nil
		pcall(function() b.gui:Destroy() end)
	end
end

local function setBillboard(target, adornee, text, color, offsetY, kind)
	local b = State.Billboards[target]
	if not b then
		local gui = Instance.new("BillboardGui")
		gui.Name = "ESPTag"
		gui.AlwaysOnTop = true
		gui.Size = UDim2.fromOffset(180, 22)
		gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY or 3, 0)
		gui.MaxDistance = CONFIG.OreESPRange
		gui.Adornee = adornee
		gui:SetAttribute("Kind", kind or "Node")
		pcall(function() gui.Parent = ESPFolder end)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 13
		lbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		lbl.TextStrokeTransparency = 0.25
		lbl.Parent = gui

		b = { gui = gui, lbl = lbl, lastText = "", lastColor = nil, kind = kind or "Node" }
		State.Billboards[target] = b
	end
	if b.gui.Adornee ~= adornee then
		b.gui.Adornee = adornee
	end
	if b.kind == "Node" and b.gui.MaxDistance ~= CONFIG.OreESPRange then
		b.gui.MaxDistance = CONFIG.OreESPRange
	end
	if b.lastText ~= text then
		b.lbl.Text = text
		b.lastText = text
	end
	if b.lastColor ~= color then
		b.lbl.TextColor3 = color
		b.lastColor = color
	end
	b.gui.Enabled = true
end

clearBillboardsByKind = function(kind)
	local toRemove = {}
	for target, b in pairs(State.Billboards) do
		if b.kind == kind then
			table.insert(toRemove, target)
		end
	end
	for _, target in ipairs(toRemove) do
		removeBillboard(target)
	end
	for _, child in ipairs(ESPFolder:GetChildren()) do
		if child:GetAttribute("Kind") == kind then
			pcall(function() child:Destroy() end)
		end
	end
end

local function clearAllBillboards()
	for target in pairs(State.Billboards) do
		removeBillboard(target)
	end
	for m, hl in pairs(State.PostureHighlights) do
		State.PostureHighlights[m] = nil
		pcall(function() hl:Destroy() end)
	end
	for m, hl in pairs(State.MerchantHighlights) do
		State.MerchantHighlights[m] = nil
		pcall(function() hl:Destroy() end)
	end
	for m, hl in pairs(State.BagHighlights) do
		State.BagHighlights[m] = nil
		pcall(function() hl:Destroy() end)
	end
	for mark, att in pairs(State.BagAnchors) do
		State.BagAnchors[mark] = nil
		pcall(function() att:Destroy() end)
	end
end

clearMerchantHighlights = function()
	for m, hl in pairs(State.MerchantHighlights) do
		State.MerchantHighlights[m] = nil
		pcall(function() hl:Destroy() end)
	end
end

local function setMerchantHighlight(model)
	if not (typeof(model) == "Instance" and model:IsA("Model")) then
		return
	end
	if not State.MerchantHighlights[model] then
		local hl = Instance.new("Highlight")
		hl.Name = "MerchantHighlight"
		hl.Adornee = model
		hl.FillColor = Color3.fromRGB(50, 225, 245)
		hl.OutlineColor = Color3.fromRGB(190, 252, 255)
		hl.FillTransparency = 0.55
		hl.OutlineTransparency = 0.05
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = PreviewFolder
		State.MerchantHighlights[model] = hl
	end
end

clearBagHighlights = function()
	for m, hl in pairs(State.BagHighlights) do
		State.BagHighlights[m] = nil
		pcall(function() hl:Destroy() end)
	end
	for mark, att in pairs(State.BagAnchors) do
		State.BagAnchors[mark] = nil
		pcall(function() att:Destroy() end)
	end
end

local function setBagHighlight(model, isOwn)
	if not (typeof(model) == "Instance" and model:IsA("Model")) then
		return
	end
	local hl = State.BagHighlights[model]
	if not hl or not hl.Parent then
		hl = Instance.new("Highlight")
		hl.Name = "BagHighlight"
		hl.Adornee = model
		hl.FillTransparency = 0.45
		hl.OutlineTransparency = 0
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = PreviewFolder
		State.BagHighlights[model] = hl
	end
	if isOwn then
		hl.FillColor = Color3.fromRGB(95, 225, 255)
		hl.OutlineColor = Color3.fromRGB(205, 248, 255)
	else
		hl.FillColor = Color3.fromRGB(255, 195, 55)
		hl.OutlineColor = Color3.fromRGB(255, 242, 150)
	end
end

local function setPostureHighlight(model, isOneHit)
	if not (typeof(model) == "Instance" and model:IsA("Model")) then
		return
	end
	local hl = State.PostureHighlights[model]
	if not hl then
		hl = Instance.new("Highlight")
		hl.Name = "PostureBreakHighlight"
		hl.Adornee = model
		hl.FillTransparency = 0.62
		hl.OutlineTransparency = 0.05
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = PreviewFolder
		State.PostureHighlights[model] = hl
	end
	if isOneHit then
		hl.FillColor = Color3.fromRGB(255, 105, 30)
		hl.OutlineColor = Color3.fromRGB(255, 225, 80)
	else
		hl.FillColor = Color3.fromRGB(255, 200, 45)
		hl.OutlineColor = Color3.fromRGB(255, 240, 140)
	end
end

local function getBlip(idx)
	local b = State.Blips[idx]
	if not b then
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.BorderSizePixel = 0
		dot.Visible = false
		dot.ZIndex = 5
		dot.Parent = Canvas
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = dot
		local tag = Instance.new("TextLabel")
		tag.Size = UDim2.fromOffset(70, 12)
		tag.Position = UDim2.new(0.5, 0, 0, -11)
		tag.AnchorPoint = Vector2.new(0.5, 0)
		tag.BackgroundTransparency = 1
		tag.Font = Enum.Font.GothamBold
		tag.TextSize = 9
		tag.TextColor3 = Color3.fromRGB(255, 220, 220)
		tag.TextStrokeTransparency = 0.4
		tag.Visible = false
		tag.ZIndex = 6
		tag.Parent = dot
		b = { dot = dot, tag = tag }
		State.Blips[idx] = b
	end
	return b
end

local function hideBlipsFrom(startIdx)
	for i = startIdx, #State.Blips do
		if State.Blips[i] then
			pcall(function()
				State.Blips[i].dot.Visible = false
			end)
		end
	end
end

local halfMap = CONFIG.MapSize * 0.5

-- Unified RenderStepped Loop
track(RunService.RenderStepped:Connect(function()
	local ok, err = pcall(function()
	if State.Destroyed then
		return
	end

	local now = os.clock()
	if State.IdlePowerSave and (now - (State.LastUserInputAt or now)) >= CONFIG.IdlePauseSeconds then
		if not State.IdleSleeping then
			State.IdleSleeping = true
			setM1Paused(false)
			if State.BlockingUntil > 0 or State.HoldingBlockKey then
				State.BlockingUntil = 0
				if State.HoldingBlockKey then sendNativeBlock(false) end
				pcall(function() CombatRequest:FireServer("Block", false) end)
			end
			for k in pairs(State.Active) do removeZone(k) end
			for m in pairs(State.Vulnerable) do removeVulnerable(m) end
			clearAllBillboards()
			hideBlipsFrom(1)
			StatusLbl.Text = "Status: Power Save (Idle 3m+)"
			StatusLbl.TextColor3 = Color3.fromRGB(160, 170, 190)
		end
		return
	elseif State.IdleSleeping then
		State.IdleSleeping = false
		State.LastOverlayAt = 0
	end
	local cam = Workspace.CurrentCamera
	local myHRP = getHRP()
	if myHRP and (now - (State.LastMoveWatchCheck or 0)) >= 1.0 and (now - State.LastDodgeAt) > 0.5 then
		local v = myHRP.AssemblyLinearVelocity
		local horizSpd = Vector3.new(v.X, 0, v.Z).Magnitude
		if horizSpd > 110 then
			State.LastMoveWatchCheck = now
			logBanWatch("MOVE_SPIKE", string.format("Horizontal speed %.1f studs/s (MoveWatch risk)", horizSpd))
		end
	end

	-- 1. Proven Ring Clash QTE
	if State.InClash and State.AutoClash and State.ClashArcs then
		local nowServer = Workspace:GetServerTimeNow()
		local remaining = 0
		for _, item in ipairs(State.ClashArcs) do
			if not item.fired then
				remaining += 1
				local arcLead = item.lead or math.min(item.half * 0.2, 0.015)
				if nowServer >= (item.hitTime - arcLead) then
					item.fired = true
					pcall(function() CombatRequest:FireServer("ClashPress", nowServer) end)
				end
			end
		end
		if remaining == 0 then
			State.ClashArcs = nil
		end
	end

	-- 2. Block Release
	if State.Fullbright then
		applyFullbright(true)
	end
	if State.BlockingUntil > 0 and now >= State.BlockingUntil then
		State.BlockingUntil = 0
		if State.HoldingBlockKey then
			sendNativeBlock(false)
		end
		CombatRequest:FireServer("Block", false)
	end

	-- 2a-0. Auto-Hop on Staff (retry / post-combat) + Auto-Hop every 4 hours
	if LocalPlayer:GetAttribute("InWorld") == true then
		local srvNowH = Workspace:GetServerTimeNow()
		local pvpUH = LocalPlayer:GetAttribute("PlayerCombatUntil")
		local mobUH = LocalPlayer:GetAttribute("EnemyCombatUntil")
		local inCbtH = (typeof(pvpUH) == "number" and srvNowH < pvpUH)
			or (typeof(mobUH) == "number" and srvNowH < mobUH)
			or (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
		local inBossH = (LocalPlayer:GetAttribute("BossFight") ~= nil) or (LocalPlayer:GetAttribute("BossRoom") ~= nil)
		if State.StaffAutoLeave and State.StaffWantHop and not inCbtH and not inBossH then
			if (now - (State.LastStaffHopAt or 0)) >= 15 then
				State.LastStaffHopAt = now
				runServerHop("random", HopRandBtn, "Server Hop (Random)")
			end
		elseif State.AutoHop4H and State.AutoFish and State.FishPhase ~= "hooked" and State.FishPhase ~= "landing" and (now - (State.ServerJoinedAt or now)) >= (State.FishHopBudgetSec or 2400) and not inCbtH and not inBossH then
			if (now - (State.LastTimedHopAt or 0)) >= 20 then
				State.LastTimedHopAt = now
				runServerHop("random", HopRandBtn, "Server Hop (Random)")
			end
		end
	end

	-- 2a. Auto-Panic on Nearby Player or PvP Combat Tag (Sink underground -> wait out combat tag -> safe server hop / auto-rise)
	if State.FishPanic and myHRP and LocalPlayer:GetAttribute("InWorld") == true then
		local myPos = myHRP.Position
		local panicRange = State.FishPanicRange or 220
		local closestDist = math.huge
		local ownIds = State.OwnActiveUserIds
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer and not (ownIds and ownIds[pl.UserId]) then
				local pChar = pl.Character
				local pHRP = pChar and pChar:FindFirstChild("HumanoidRootPart")
				local pHum = pChar and pChar:FindFirstChildOfClass("Humanoid")
				if pHRP and pHum and pHum.Health > 0 then
					local pPos = pHRP.Position
					if math.abs(pPos.Y - myPos.Y) < 85 then
						local flatDist = Vector2.new(pPos.X - myPos.X, pPos.Z - myPos.Z).Magnitude
						if flatDist < closestDist then
							closestDist = flatDist
						end
					end
				end
			end
		end
		-- Also check DevHideCharacter tagged models (moderators removed from Players:GetPlayers() via plr.Parent = nil)
		local okDh, dhChars = pcall(function() return CollectionService:GetTagged("DevHideCharacter") end)
		if okDh and typeof(dhChars) == "table" then
			for _, dhModel in ipairs(dhChars) do
				if dhModel ~= LocalPlayer.Character and typeof(dhModel) == "Instance" then
					local dhHRP = dhModel:FindFirstChild("HumanoidRootPart") or dhModel.PrimaryPart
					if dhHRP and dhHRP:IsA("BasePart") then
						local pPos = dhHRP.Position
						if math.abs(pPos.Y - myPos.Y) < 85 then
							local flatDist = Vector2.new(pPos.X - myPos.X, pPos.Z - myPos.Z).Magnitude
							if flatDist < closestDist then
								closestDist = flatDist
							end
						end
					end
				end
			end
		end
		local srvNow = Workspace:GetServerTimeNow()
		local pvpUntil = LocalPlayer:GetAttribute("PlayerCombatUntil")
		local mobUntil = LocalPlayer:GetAttribute("EnemyCombatUntil")
		local inPvpCombat = (typeof(pvpUntil) == "number" and srvNow < pvpUntil) or (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
		local inAnyCombat = inPvpCombat or (typeof(mobUntil) == "number" and srvNow < mobUntil)

		if closestDist <= panicRange or inPvpCombat then
			State.FishPanicActive = true
			State.FishPanicClearSince = 0
			if State.ReelingMouseDown then
				setReelMouse(false)
			end
			State.FishPhase = "idle"
			if State.FishPanicHop then
				State.FishPanicWantHop = true
			end
		elseif State.FishPanicActive and not inPvpCombat then
			if closestDist > (panicRange + 25) then
				if (State.FishPanicClearSince or 0) == 0 then
					State.FishPanicClearSince = now
				elseif (now - State.FishPanicClearSince) >= 4.0 then
					State.FishPanicActive = false
					State.FishPanicWantHop = false
					State.FishPanicClearSince = 0
				end
			else
				State.FishPanicClearSince = 0
			end
		end

		if State.FishPanicHop and State.FishPanicWantHop and not inAnyCombat then
			if (now - (State.FishPanicLastHopAt or 0)) >= 15 then
				State.FishPanicLastHopAt = now
				State.FishPanicWantHop = false
				runServerHop("random", HopRandBtn, "Server Hop (Random)")
			end
		end
	end

	-- 2b. Full Auto-Fish (Auto-Cast + Auto-Hook + Frozen Center Bar / PD Fallback)
	if getgenv().__LINK_START_AIO_GEN ~= MY_AIO_GEN then
		State.Destroyed = true
		setReelMouse(false)
		return
	end
	if LocalPlayer:GetAttribute("InWorld") ~= true or not myHRP then
		State.InWorldSince = 0
		if State.AutoFish then
			State.FishPhase = "idle"
			State.FishCastConfirmed = false
			State.SpawnShieldAttempts = 0
			State.AutoFishStatus = "Waiting for InWorld..."
		end
	elseif (State.InWorldSince or 0) == 0 then
		State.InWorldSince = now
		State.AutoFishResumeAt = now + 3.0
		State.FishPhase = "idle"
		State.FishCastConfirmed = false
		State.SpawnShieldAttempts = 0
	end

	if State.AutoFish then
		local inWorldReady = (LocalPlayer:GetAttribute("InWorld") == true) and (myHRP ~= nil)
		local resumeRem = (State.AutoFishResumeAt or 0) - now
		if not inWorldReady then
			State.AutoFishStatus = "Waiting for InWorld..."
			if State.ReelingMouseDown then setReelMouse(false) end
		elseif resumeRem > 0 then
			State.AutoFishStatus = string.format("Starting in %.1fs...", resumeRem)
			if State.ReelingMouseDown then setReelMouse(false) end
		else
			local pg = LocalPlayer:FindFirstChild("PlayerGui")
			local fishGui = pg and pg:FindFirstChild("Fishing")
			local reelBar = fishGui and fishGui:FindFirstChild("ReelBar")
			if reelBar and reelBar.Visible and now >= (State.FishBreakUntil or 0) then
				if State.FishPhase ~= "hooked" then
					State.FishPhase = "hooked"
					if (State.FishHookedAt or 0) == 0 then
						State.FishHookedAt = now
					end
				end
				State.FishCastConfirmed = true
				local ft = ((State.FishReelMode or "Auto") ~= "Safe 1x") and resolveFishStateTbl(true) or nil
				if ft then
					local origFight = State.FishOrigFight or ft.fight or 4
					if not State.FishOrigFight then
						State.FishOrigFight = origFight
					end
					local targetSec = computeTargetReelSec(origFight)
					ft.from = 0.5
					ft.to = 0.5
					ft.fish = 0.5
					ft.at = 0.5
					ft.speed = 0
					ft.still = 1
					ft.run = false
					ft.tension = 0
					ft.perfect = true
					State.AutoFishStatus = string.format("Reeling (%.1fs)...", targetSec)
					setReelMouse(false)
				else
					State.AutoFishStatus = "Reeling!"
					local trackBar = reelBar:FindFirstChild("Track")
					local box = trackBar and trackBar:FindFirstChild("Box")
					local marker = trackBar and trackBar:FindFirstChild("Marker")
					local icon = marker and marker:FindFirstChild("Icon")
					if box and marker then
						local boxX = box.Position.X.Scale
						local fishX = marker.Position.X.Scale
						local dt = State.LastReelT and math.clamp(now - State.LastReelT, 0.004, 0.05) or 0.016
						local boxVel = State.LastBoxX and ((boxX - State.LastBoxX) / dt) or 0
						local fishVel = State.LastFishX and ((fishX - State.LastFishX) / dt) or 0
						State.LastReelT = now
						State.LastBoxX = boxX
						State.LastFishX = fishX
						local isRunning = icon and math.abs(icon.Rotation) > 0.5 or false
						local boxLead = boxX + boxVel * 0.085
						local fishLead = fishX + fishVel * 0.04
						if isRunning or boxLead > (fishLead + 0.004) then
							setReelMouse(false)
						elseif boxLead < (fishLead - 0.004) then
							setReelMouse(true)
						end
					end
				end
			else
				if State.FishPhase == "hooked" then
					State.FishPhase = "landing"
					State.FishLandSentAt = now
					State.LastReelT = nil
					setReelMouse(false)
				elseif State.FishPhase == "landing" then
					State.AutoFishStatus = "Confirming catch..."
					if (now - (State.FishLandSentAt or now)) > 1.8 then
						State.FishPhase = "idle"
						State.FishCastConfirmed = false
					end
				elseif State.FishPhase == "bite" and (now - (State.LastFishEventAt or 0)) > 1.4 then
					State.FishPhase = "idle"
					State.FishCastConfirmed = false
				elseif State.FishPhase == "wait" and not State.FishCastConfirmed and (now - (State.LastFishCastAt or 0)) > 0.95 then
					-- Safeguard: server never confirmed Cast within 0.95s -> retry immediately
					State.FishPhase = "idle"
				elseif State.FishPhase == "wait" and (now - (State.LastFishEventAt or 0)) > 19 then
					State.FishPhase = "idle"
					State.FishCastConfirmed = false
				elseif State.FishPhase == "casting" and (now - (State.LastFishCastAt or 0)) > 1.5 then
					State.FishPhase = "idle"
					State.FishCastConfirmed = false
				end
				if not State.FishPanicActive then
					local char = LocalPlayer.Character
					if char and char:GetAttribute("SpawnShield") == true and char:GetAttribute("ShieldHidden") ~= true then
						if (now - (State.LastSpawnShieldDropAt or 0)) >= 1.5 and (State.SpawnShieldAttempts or 0) < 3 then
							State.LastSpawnShieldDropAt = now
							State.SpawnShieldAttempts = (State.SpawnShieldAttempts or 0) + 1
							local ssReq = Remotes and Remotes:FindFirstChild("SpawnShieldRequest")
							if ssReq and ssReq:IsA("RemoteEvent") then
								pcall(function()
									ssReq:FireServer("Input")
									ssReq:FireServer("Stir")
								end)
							end
						end
					else
						State.SpawnShieldAttempts = 0
					end
					-- Auto-disable AutoFish if player walks away from all fishable water for 3s (uses cached water parts + memoized projection)
					if myHRP and State.FishPhase == "idle" then
						local _, _, nearWater, waterCount = findBestWaterTarget(myHRP.Position, now)
						if waterCount > 0 and not nearWater then
							if (State.NoWaterSince or 0) == 0 then
								State.NoWaterSince = now
							elseif (now - State.NoWaterSince) >= 3.0 then
								State.NoWaterSince = 0
								State.AutoFish = false
								State.FishPanic = false
								State.FishPanicHop = false
								State.FishPanicActive = false
								State.FishPanicWantHop = false
								State.FishPanicClearSince = 0
								State.FishPhase = "idle"
								State.AutoFishStatus = nil
								setReelMouse(false)
								refreshAllButtons()
								saveSettings(true)
								return
							end
							State.AutoFishStatus = string.format("No water — stopping in %.1fs", math.max(0, 3.0 - (now - State.NoWaterSince)))
						else
							State.NoWaterSince = 0
						end
					else
						State.NoWaterSince = 0
					end
					if State.FishPhase == "idle" and (State.NoWaterSince or 0) > 0 then
						-- Waiting out 3s no-water grace timer; don't equip rod or cast
					elseif State.FishPhase == "idle" and not hasBestRodHeld() then
						tryEquipFishingRod(false)
						if not hasRodHeld() then
							State.AutoFishStatus = string.format("Equipping %s...", State.FishBestRodName or "Fishing Rod")
						elseif (now - (State.LastFishDoneAt or 0)) >= 0.04 and (now - (State.LastFishCastAt or 0)) >= 0.35 then
							tryCastFishNow(now, true)
						end
					elseif State.FishPhase == "idle" and hasRodHeld() and (now - (State.LastFishDoneAt or 0)) >= 0.04 and (now - (State.LastFishCastAt or 0)) >= 0.35 then
						State._ensureSwordSheathed(false)
						tryCastFishNow(now, true)
					elseif State.FishPhase == "wait" then
						State.AutoFishStatus = State.FishCastConfirmed and "Waiting for bite..." or "Confirming cast..."
						if State.ReelingMouseDown then setReelMouse(false) end
					elseif State.FishPhase ~= "casting" and State.ReelingMouseDown then
						setReelMouse(false)
					end
				end
			end
		end
	else
		State.AutoFishStatus = nil
		if State.ReelingMouseDown then
			setReelMouse(false)
		end
	end

	-- 3. Active Combat Zones + Skill Clash + AutoBlock + Perfect Dodge
	local incomingCount = 0
	local pauseM1Now = (State.AutoBlock or State.AutoSkillParry) and (now < State.BlockingUntil)
	for key, z in pairs(State.Active) do
		if now >= z.expireAt or not isTrackingActive() then
			removeZone(key)
		else
			incomingCount += 1
			local cf = z.isAoE and CFrame.new(z.aoePos) or resolveCFrame(z.attacker)
			if cf then
				local look = cf.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				local dir = flat.Magnitude > 0.05 and flat.Unit or z.dir
				if z.isBehind then
					dir = -dir
				end
				z.dir = dir
				local zoneCenterCF = z.isAoE and CFrame.new(z.aoePos) or (CFrame.lookAt(cf.Position, cf.Position + dir) * CFrame.new(0, 0, -z.range / 2))
				local rem = z.impactAt - now
				if z.isCharge and myHRP then
					local toMe = myHRP.Position - cf.Position
					local flatVec = Vector3.new(toMe.X, 0, toMe.Z)
					local flatDist = flatVec.Magnitude
					local toMeUnit = flatDist > 0.05 and (flatVec / flatDist) or dir
					local baseSpd = z.chargeSpeed or 88
					local mobVel = Vector3.zero
					if MobState and typeof(MobState.velocityOf) == "function" then
						local okV, vel = pcall(MobState.velocityOf, z.attacker)
						if okV and typeof(vel) == "Vector3" then
							local f = Vector3.new(vel.X, 0, vel.Z)
							if f.Magnitude > mobVel.Magnitude then
								mobVel = f
							end
						end
					end
					local mobModel = resolveModel(z.attacker)
					local mobRoot = mobModel and (mobModel:FindFirstChild("HumanoidRootPart") or mobModel.PrimaryPart)
					if mobRoot and mobRoot:IsA("BasePart") then
						local rv = mobRoot.AssemblyLinearVelocity
						local f = Vector3.new(rv.X, 0, rv.Z)
						if f.Magnitude > mobVel.Magnitude then
							mobVel = f
						end
					end
					local myVelRaw = myHRP.AssemblyLinearVelocity
					local myVel = Vector3.new(myVelRaw.X, 0, myVelRaw.Z)
					local closingSpd
					if mobVel.Magnitude > 15 then
						-- Bull is moving: combine bull velocity toward us minus our velocity away
						closingSpd = mobVel:Dot(toMeUnit) - myVel:Dot(toMeUnit)
						if closingSpd < 1 then
							closingSpd = math.max(baseSpd * 0.5, 1)
						end
					else
						-- Still winding up: account for our movement against base charge speed
						closingSpd = math.max(baseSpd - myVel:Dot(toMeUnit), baseSpd * 0.5)
					end
					local reach = z.chargeReach or 16
					local eta = math.max(0, (flatDist - reach) / closingSpd)
					rem = math.min(rem, eta)
					-- Continuous front-lock + plant during active charge impact so movement never turns you sideways
					if (State.AutoBlock or State.AutoDodgeFallback) and z.chargeEndAt and now < z.chargeEndAt and flatDist <= (reach + 16) and math.abs(toMe.Y) <= 18 then
						local toBull = -toMeUnit
						pcall(function()
							myHRP.CFrame = CFrame.lookAt(myHRP.Position, myHRP.Position + toBull)
							local v = myHRP.AssemblyLinearVelocity
							myHRP.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0)
						end)
						if cam then
							pcall(function()
								local camDist = math.clamp((cam.CFrame.Position - myHRP.Position).Magnitude, 6, 32)
								local yOff = math.clamp(cam.CFrame.Position.Y - myHRP.Position.Y, 1.5, 14)
								local focus = myHRP.Position + Vector3.new(0, 1.5, 0)
								cam.CFrame = CFrame.lookAt(focus - toBull * camDist + Vector3.new(0, yOff, 0), focus + toBull * 8)
							end)
						end
						if z.blocked and not z.dodgedFollowUp then
							State.BlockingUntil = math.max(State.BlockingUntil, now + 0.18)
							if not State.ServerBlocking and (now - (z.blockSentAt or 0)) >= 0.08 then
								z.blockSentAt = now
								CombatRequest:FireServer("Block", true)
							end
						end
					end
				end
				local remClamped = math.max(0, rem)

				if z.part then
					if State.ShowZones then
						z.part.CFrame = zoneCenterCF * CFrame.new(0, -2.5, 0)
						z.part.Transparency = remClamped <= 0.12 and 0.08 or (0.28 + 0.10 * math.sin(now * 24))
					else
						pcall(function() z.part:Destroy() end)
						z.part, z.box = nil, nil
					end
				end
				if z.xBar1 or z.xBar2 then
					if State.ShowZones then
						local xBase = zoneCenterCF * CFrame.new(0, -2.35, 0)
						local xAlpha = remClamped <= 0.12 and 0.0 or (0.08 + 0.18 * math.abs(math.sin(now * 16)))
						if z.xBar1 then
							z.xBar1.CFrame = xBase * CFrame.Angles(0, math.rad(45), 0)
							z.xBar1.Transparency = xAlpha
						end
						if z.xBar2 then
							z.xBar2.CFrame = xBase * CFrame.Angles(0, math.rad(-45), 0)
							z.xBar2.Transparency = xAlpha
						end
					else
						if z.xBar1 then pcall(function() z.xBar1:Destroy() end) z.xBar1 = nil end
						if z.xBar2 then pcall(function() z.xBar2:Destroy() end) z.xBar2 = nil end
					end
				end

				local isUnblock = isZoneUnblockable(z)
				local combatReady = canCombatAction(false)
				if State.AutoClashSkill and canCombatAction(true) and myHRP and not z.clashed and not z.blocked and not State.InClash and not isUnblock and not isDeathblowLabel(z.label) then
					local lead = CONFIG.ClashSkillLead
					if HotbarState and typeof(HotbarState.skillAt) == "function" then
						local ok, sk = pcall(HotbarState.skillAt, CONFIG.ClashSkillSlot)
						if ok and typeof(sk) == "table" and typeof(sk.windup) == "number" then
							local hitAt = (typeof(sk.hits) == "table" and typeof(sk.hits[1]) == "table" and typeof(sk.hits[1].at) == "number") and sk.hits[1].at or 0.12
							lead = sk.windup + hitAt
						end
					end
					if rem <= (lead + 0.10) and rem >= (lead - 0.25) then
						if (cf.Position - myHRP.Position).Magnitude <= CONFIG.ClashSkillRange and (now - State.LastClashSkillAt) >= CONFIG.ClashSkillCooldown and (now - State.LastClashEndAt) >= CONFIG.ClashCooldown then
							z.clashed, z.blocked = true, true
							State.LastClashSkillAt = now
							local toEnemy = Vector3.new(cf.Position.X - myHRP.Position.X, 0, cf.Position.Z - myHRP.Position.Z)
							if toEnemy.Magnitude > 0.05 then
								myHRP.CFrame = CFrame.lookAt(myHRP.Position, myHRP.Position + toEnemy.Unit)
							end
							if HotbarState and typeof(HotbarState.press) == "function" then
								pcall(HotbarState.press, CONFIG.ClashSkillSlot)
								task.delay(0.05, function()
									if HotbarState and typeof(HotbarState.release) == "function" then
										pcall(HotbarState.release, CONFIG.ClashSkillSlot)
									end
								end)
							else
								State.SkillSeq += 1
								local aimDir = toEnemy.Magnitude > 0.05 and toEnemy.Unit or myHRP.CFrame.LookVector
								CombatRequest:FireServer("Skill", CONFIG.ClashSkillSlot, aimDir, State.SkillSeq)
							end
						end
					end
				end

				local onParryCd = (now - State.LastParryAt) < CONFIG.ParryCooldown
				local dodgeReady = (now - State.LastDodgeAt) >= CONFIG.DodgeCooldown
				local wantsDodgeAlt = State.AutoDodgeFallback and onParryCd and (now >= (State.AutoParryUntil or 0)) and dodgeReady
				if not z.timingJitter then
					if State.NaturalSafeguards then
						z.timingJitter = (math.random() - 0.5) * 0.05
						if not isUnblock and not z.isCharge and not isDeathblowLabel(z.label) and not z.multiHitInterval and math.random() < 0.08 then
							z.earlyBlock = 0.07 + math.random() * 0.06 -- 8% early regular block (0 damage, breaks 100% parry streak)
						end
					else
						z.timingJitter = 0
					end
				end
				local pingLead = getNetPing()
				local skipPlrZone = State.IgnorePlayerParry and (z.isRealPlayer == true or (typeof(z.attacker) == "Instance" and z.attacker:IsA("Model") and Players:GetPlayerFromCharacter(z.attacker) ~= nil))
				local blockWin = math.min((z.isCharge and 0.24 or CONFIG.BlockWindow) + pingLead + z.timingJitter + (z.earlyBlock or 0), z.isCharge and 0.40 or 0.34)
				local dodgeWin = ((z.isCharge or z.isAoE or isUnblock) and math.max(CONFIG.PerfectDodgeWindow, 0.21) or CONFIG.PerfectDodgeWindow) + pingLead + z.timingJitter

				if not skipPlrZone and not z.isCharge and combatReady and (State.AutoDodgeUnblockable or State.AutoDodgeFallback or State.AutoBlock or State.AutoSkillParry) and myHRP and not z.blocked and not z.dodgedFirst and not z.clashed and rem <= dodgeWin and rem >= -0.04 then
					if not (z.multiHitInterval and not isUnblock) and ((isUnblock and (State.AutoDodgeUnblockable or State.AutoBlock or State.AutoSkillParry or State.AutoDodgeFallback)) or (State.AutoDodgeFallback and ((not State.AutoBlock) or onParryCd))) then
						local hasActiveAoEForAttacker = false
						if not z.isAoE and z.attacker then
							for _, z2 in pairs(State.Active) do
								if z2.isAoE and z2.attacker == z.attacker and not z2.blocked then
									hasActiveAoEForAttacker = true
									break
								end
							end
						end
						if not hasActiveAoEForAttacker and isInThreatZone(cf, myHRP, z, zoneCenterCF) then
							local sideDir = nil
							if z.isCharge then
								local right = Vector3.new(-dir.Z, 0, dir.X)
								local toMeFlat = Vector3.new(myHRP.Position.X - cf.Position.X, 0, myHRP.Position.Z - cf.Position.Z)
								sideDir = (toMeFlat:Dot(right) >= 0) and right or -right
							end
							if triggerDodge(myHRP, cf.Position, isUnblock, sideDir) then
								z.blocked = true
								z.dodgedFollowUp = true
							elseif isUnblock and State.AutoBlock and rem <= blockWin then
								z.blocked = true
								forceCancelAndBlock(myHRP, now, "GUARD_FALLBACK", cf.Position, 0.42)
							end
						end
					end
				end

				local wantsParry = (not skipPlrZone) and combatReady and (State.AutoBlock or (State.AutoSkillParry and (isSkillZoneLabel(z.label) or (z.impactAt - z.startAt) >= 0.85))) and not isUnblock
				local ownLockStart = (State.OwnSwingStartAt or 0) + (State.OwnSwingWindup or 0)
				local ownLockEnd = State.OwnSwingMotionEndAt or 0
				if (wantsParry or ((not skipPlrZone) and isUnblock and State.AutoDodgeUnblockable)) and myHRP and not z.blocked and not z.windupFeinted and ownLockEnd > now and now < (ownLockStart - 0.02) and now >= (ownLockStart - 0.16) then
					if z.impactAt >= (ownLockStart - 0.04) and z.impactAt <= (ownLockEnd + 0.06) then
						if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
							z.windupFeinted = true
							pauseM1Now = true
							State.OwnSwingMotionEndAt = 0
							cancelActiveAttack(myHRP)
						end
					end
				end
				local swingCommitLead = (isSlowWeapon() and 0.85 or 0.55) + pingLead
				if (wantsParry or (isUnblock and State.AutoDodgeUnblockable)) and myHRP and not z.blocked and (z.windupFeinted or rem <= math.max(blockWin + 0.10, swingCommitLead)) and rem >= -0.05 then
					if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
						pauseM1Now = true
					end
				end
				if wantsParry and not z.dodgedFirst and (z.isCharge or not (wantsDodgeAlt and not isDeathblowLabel(z.label))) and myHRP and rem <= blockWin and rem >= -0.05 then
					if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
						pauseM1Now = true
						if not z.blocked then
							z.blocked = true
							z.blockSentAt = now
							z.blockRetries = 0
							local holdArg = z.holdTime or ((z.earlyBlock and 0.34) or nil)
							if z.isCharge then
								holdArg = math.max(holdArg or 0, 0.44)
							end
							if z.multiHitInterval then
								-- Parry only the first hit of rapid multi-hits cleanly
								holdArg = 0.24
							end
							forceCancelAndBlock(myHRP, now, z.label, cf.Position, holdArg, z.isCharge or (z.multiHitInterval ~= nil))
						elseif not State.ServerBlocking and rem >= -0.02 and (now - (z.blockSentAt or 0)) >= 0.065 then
							if State.AutoDodgeFallback and dodgeReady and not z.dodgedFollowUp then
								local sideDir = nil
								if z.isCharge then
									local right = Vector3.new(-dir.Z, 0, dir.X)
									local toMeFlat = Vector3.new(myHRP.Position.X - cf.Position.X, 0, myHRP.Position.Z - cf.Position.Z)
									sideDir = (toMeFlat:Dot(right) >= 0) and right or -right
								end
								if triggerDodge(myHRP, cf.Position, false, sideDir) then
									z.dodgedFollowUp = true
								elseif (z.blockRetries or 0) < 2 and rem >= 0.0 then
									z.blockRetries = (z.blockRetries or 0) + 1
									z.blockSentAt = now
									CombatRequest:FireServer("Block", true)
								end
							elseif (z.blockRetries or 0) < 2 and rem >= 0.0 then
								z.blockRetries = (z.blockRetries or 0) + 1
								z.blockSentAt = now
								CombatRequest:FireServer("Block", true)
							end
						end
					end
				end

				if not skipPlrZone and z.skillHitTimes and myHRP and (State.AutoBlock or State.AutoSkillParry or State.AutoDodgeFallback) then
					local idx = z.skillHitIdx or 1
					local nextHitAt = z.skillHitTimes[idx]
					if nextHitAt then
						local remS = nextHitAt - now
						if remS < -0.08 then
							z.skillHitIdx = idx + 1
						elseif remS <= blockWin and remS >= -0.06 then
							if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
								pauseM1Now = true
								z.skillHitIdx = idx + 1
								if isUnblock then
									triggerDodge(myHRP, cf.Position, true)
								else
									forceCancelAndBlock(myHRP, now, z.label, cf.Position, 0.28, false)
								end
							end
						end
					end
				end

				if not skipPlrZone and z.returnAt and not z.parriedReturn and myHRP and (State.AutoBlock or State.AutoDodgeFallback) then
					local remRet = z.returnAt - now
					if remRet <= (blockWin + 0.04) and remRet >= -0.06 then
						if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
							pauseM1Now = true
							z.parriedReturn = true
							forceCancelAndBlock(myHRP, now, "RING RETURN", z.returnFrom or cf.Position, z.holdTime or 0.38, true)
						end
					end
				end

				if not skipPlrZone and z.guardSecondAt and not z.blocked and myHRP then
					local rem2 = z.guardSecondAt - now
					if rem2 <= (blockWin + 0.03) and rem2 >= -0.06 then
						if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
							pauseM1Now = true
							z.blocked = true
							z.blockSentAt = now
							z.blockRetries = 0
							forceCancelAndBlock(myHRP, now, z.label, cf.Position, 0.36)
						end
					end
				end

				if z.nextMultiParryAt and (z.multiHitsLeft or 0) > 0 and myHRP then
					local rem2 = z.nextMultiParryAt - now
					if rem2 <= blockWin and rem2 >= -0.06 then
						if isInThreatZone(cf, myHRP, z, zoneCenterCF) then
							pauseM1Now = true
							z.multiHitsLeft -= 1
							z.nextMultiParryAt = (z.multiHitsLeft > 0) and (z.nextMultiParryAt + z.multiHitInterval) or nil
							State.LastParryAt = 0
							local nextHold = (z.multiHitInterval and z.multiHitInterval < 0.50) and math.max(0.28, z.multiHitInterval + 0.12) or 0.28
							forceCancelAndBlock(myHRP, now, z.label, cf.Position, nextHold, true)
						end
					end
				end

				if cam and z.text then
					if State.ShowZones then
						local sp, onScreen = cam:WorldToViewportPoint(cf.Position + Vector3.new(0, 4.2, 0))
						if onScreen and sp.Z > 0 then
							z.text.Position = Vector2.new(sp.X, sp.Y)
							z.text.Text = remClamped > 0.04 and string.format("%s [%.2fs]", z.label, remClamped) or (z.label .. " [HIT!]")
							z.text.Visible = true
						else
							z.text.Visible = false
						end
					else
						z.text.Visible = false
					end
				end
			end
		end
	end
	setM1Paused(pauseM1Now)

	-- 3b. Smart Auto M1 (attacks nearest mob, pauses automatically before any incoming parry/dodge window)
	if State.AutoAttack and myHRP and not pauseM1Now and not State.InClash and now >= (State.BlockingUntil or 0) and not State.ServerBlocking and not State.HoldingBlockKey and (now - State.LastDodgeAt) >= 0.35 and canCombatAction(true) then
		local atkInterval = isSlowWeapon() and 0.55 or 0.30
		if (now - State.LastAuraAt) >= atkInterval and now >= ((State.OwnSwingMotionEndAt or 0) - 0.08) then
			local pingLead = getNetPing()
			local swingSafeLead = (isSlowWeapon() and 0.90 or 0.62) + pingLead
			local threatSoon = false
			for _, z in pairs(State.Active) do
				local remZ = z.impactAt - now
				local remRet = z.returnAt and (z.returnAt - now) or 999
				if (remZ <= swingSafeLead and remZ >= -0.08) or (remRet <= swingSafeLead and remRet >= -0.08) then
					local zCF = z.isAoE and CFrame.new(z.aoePos) or resolveCFrame(z.attacker)
					if zCF then
						local d = Vector3.new(myHRP.Position.X - zCF.Position.X, 0, myHRP.Position.Z - zCF.Position.Z).Magnitude
						local maxCheck = z.isAoE and ((z.aoeRadius or 18) + 8) or ((z.range or 14) + 8)
						if d <= maxCheck and math.abs(myHRP.Position.Y - zCF.Position.Y) <= 24 then
							threatSoon = true
							break
						end
					end
				end
			end
			if not threatSoon then
				local bestPos, bestScore = nil, math.huge
				local myP = myHRP.Position
				local rsm = ReplicatedStorage:FindFirstChild("Mobs")
				if rsm then
					for _, h in ipairs(rsm:GetChildren()) do
						if h:GetAttribute("Dead") ~= true then
							local hp = h:GetAttribute("Health")
							if typeof(hp) == "number" and hp > 0 then
								local cf = resolveCFrame(h)
								if cf then
									local dY = math.abs(cf.Position.Y - myP.Y)
									local dXZ = Vector3.new(cf.Position.X - myP.X, 0, cf.Position.Z - myP.Z).Magnitude
									if dY <= 12 and dXZ <= CONFIG.KillAuraRange then
										local score = dXZ - (State.Vulnerable[h] and 4 or 0)
										if score < bestScore then
											bestScore = score
											bestPos = cf.Position
										end
									end
								end
							end
						end
					end
				end
				if bestPos then
					local flat = Vector3.new(bestPos.X - myP.X, 0, bestPos.Z - myP.Z)
					local dir = flat.Magnitude > 0.05 and flat.Unit or myHRP.CFrame.LookVector
					State.LastAuraAt = now
					State.OwnSwingStartAt = now
					State.OwnSwingWindup = isSlowWeapon() and 0.48 or 0.18
					State.OwnSwingMotionEndAt = now + (isSlowWeapon() and 0.85 or 0.52)
					State.LastPlayerAttackAt = now
					State.LastPlayerAttackKind = "m1"
					State.ComboIdx = (State.ComboIdx % 4) + 1
					State.AuraSeq += 1
					CombatRequest:FireServer("Attack", "Combo" .. State.ComboIdx, dir, State.AuraSeq)
				end
			end
		end
	end

	-- 4. Vulnerable ESP
	for model, v in pairs(State.Vulnerable) do
		if now >= v.expireAt or not State.VulnerableESP or not model.Parent then
			removeVulnerable(model)
		elseif cam and v.text then
			local cf = resolveCFrame(model)
			if cf then
				local sp, onScreen = cam:WorldToViewportPoint(cf.Position + Vector3.new(0, 5.2, 0))
				if onScreen and sp.Z > 0 then
					v.text.Position = Vector2.new(sp.X, sp.Y)
					v.text.Text = string.format("VULNERABLE [%s] %.1fs", v.reason, math.max(0, v.expireAt - now))
					v.text.Visible = true
				else
					v.text.Visible = false
				end
			else
				v.text.Visible = false
			end
		end
	end

	-- 5. Smooth 60 FPS Minimap (Landmarks + Players + optional Mobs; zero ore spam, zero delay)
	restoreCap()
	local blipUsed = 0
	local mapRadius = CONFIG.ZoomLevels[State.MapZoomIdx]
	local mapActive = State.ShowMinimap and MinimapFrame.Visible and myHRP ~= nil and cam ~= nil

	if mapActive then
		local mapScale = halfMap / mapRadius
		local look = cam.CFrame.LookVector
		local yaw = math.atan2(look.X, -look.Z)
		local cosA, sinA = 1, 0
		if State.MapRotate then
			cosA, sinA = math.cos(yaw), math.sin(yaw)
			SelfDot.Rotation = 0
		else
			SelfDot.Rotation = math.deg(yaw)
		end

		-- Pure GPU UV crop (ImageRectOffset/ImageRectSize) — zero UI layout/clipping overhead
		if CurrentWorldMap and MapImage.Visible then
			local imgW = CurrentWorldMap.width or 865
			local imgH = CurrentWorldMap.height or 1024
			local u = (myHRP.Position.X - CurrentWorldMap.x0) / CurrentWorldMap.sizeX
			local v = (myHRP.Position.Z - CurrentWorldMap.z0) / CurrentWorldMap.sizeZ
			if CurrentWorldMap.flip then
				u = 1 - u
				v = 1 - v
			end
			local viewW = (mapRadius * 2 / CurrentWorldMap.sizeX) * imgW
			local viewH = (mapRadius * 2 / CurrentWorldMap.sizeZ) * imgH
			local offX = u * imgW - viewW * 0.5
			local offY = v * imgH - viewH * 0.5
			MapImage.ImageRectSize = Vector2.new(viewW, viewH)
			MapImage.ImageRectOffset = Vector2.new(offX, offY)
		end

		if State.MapRotate or not State.CardinalsPlaced then
			State.CardinalsPlaced = true
			local cardR = halfMap - 10
			for _, c in ipairs(CARDINALS) do
				local rx = c.dx * cosA + c.dz * sinA
				local rz = -c.dx * sinA + c.dz * cosA
				c.lbl.Position = UDim2.fromOffset(halfMap + rx * cardR, halfMap + rz * cardR)
			end
		end

		local areaName = nil
		if AreaState and AreaState.current then
			local cur = AreaState.current
			local attr = typeof(cur) == "Instance" and cur:GetAttribute("AreaName")
			areaName = typeof(attr) == "string" and attr or (typeof(cur) == "Instance" and cur.Name or nil)
		end
		local newHeader = areaName and (areaName .. " [Home]") or "Minimap [Home]"
		if State.LastMapHeader ~= newHeader then
			State.LastMapHeader = newHeader
			MapHeader.Text = newHeader
		end
		local cx, cz = math.floor(myHRP.Position.X), math.floor(myHRP.Position.Z)
		if State.LastMapX ~= cx or State.LastMapZ ~= cz or State.LastMapR ~= mapRadius then
			State.LastMapX, State.LastMapZ, State.LastMapR = cx, cz, mapRadius
			MapCoords.Text = string.format("X:%d Z:%d (%dm)", cx, cz, mapRadius)
		end

		local function plotBlip(worldPos, color, sizePx, labelText, tagColor)
			if blipUsed >= CONFIG.MaxBlips then return end
			local dx = worldPos.X - myHRP.Position.X
			local dz = worldPos.Z - myHRP.Position.Z
			if math.abs(dx) > mapRadius or math.abs(dz) > mapRadius then return end
			local rx = (dx * cosA + dz * sinA) * mapScale
			local rz = (-dx * sinA + dz * cosA) * mapScale
			local lim = halfMap - 6
			if math.abs(rx) > lim or math.abs(rz) > lim then return end
			blipUsed += 1
			local b = getBlip(blipUsed)
			if b.lastSize ~= sizePx then
				b.dot.Size = UDim2.fromOffset(sizePx, sizePx)
				b.lastSize = sizePx
			end
			b.dot.BackgroundColor3 = color
			b.dot.Position = UDim2.fromOffset(halfMap + rx, halfMap + rz)
			b.dot.Visible = true
			if labelText then
				if b.lastTag ~= labelText then
					b.tag.Text = labelText
					b.lastTag = labelText
				end
				b.tag.TextColor3 = tagColor or Color3.fromRGB(255, 225, 225)
				b.tag.Visible = true
			else
				b.tag.Visible = false
			end
		end

		if State.MapLandmarks then
			for _, lm in ipairs(State.Landmarks) do
				plotBlip(lm.pos, Color3.fromRGB(110, 240, 150), 5, lm.name, Color3.fromRGB(175, 255, 200))
			end
		end

		if State.MapPlayers then
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= LocalPlayer and p.Character then
					local hrp = p.Character:FindFirstChild("HumanoidRootPart")
					if hrp then
						plotBlip(hrp.Position, Color3.fromRGB(80, 235, 255), 6, p.Name, Color3.fromRGB(165, 245, 255))
					end
				end
			end
		end

		if State.MapMobs and MobState and typeof(MobState.handles) == "function" then
			local ok, handles = pcall(MobState.handles)
			if ok and typeof(handles) == "table" then
				for _, h in ipairs(handles) do
					if typeof(h) == "Instance" and h:GetAttribute("Dead") ~= true then
						local hp = h:GetAttribute("Health")
						if typeof(hp) == "number" and hp > 0 then
							local cf = resolveCFrame(h)
							if cf then
								local isBoss = h:GetAttribute("Boss") == true
								plotBlip(cf.Position, isBoss and Color3.fromRGB(255, 55, 55) or Color3.fromRGB(255, 185, 70), isBoss and 8 or 4, isBoss and h.Name or nil)
							end
						end
					end
				end
			end
		end
	end
	hideBlipsFrom(blipUsed + 1)

	-- Footer Status
	if State.InClash or (CombatHUD and typeof(CombatHUD.ringOn) == "function" and CombatHUD.ringOn()) then
		StatusLbl.Text = "Status: CLASHING"
		StatusLbl.TextColor3 = Color3.fromRGB(255, 210, 75)
	elseif State.ServerBlocking or now < State.BlockingUntil then
		StatusLbl.Text = "Status: BLOCKING"
		StatusLbl.TextColor3 = Color3.fromRGB(95, 220, 145)
	elseif State.AutoFish and State.AutoFishStatus and incomingCount == 0 then
		StatusLbl.Text = "Fish: " .. State.AutoFishStatus
		StatusLbl.TextColor3 = Color3.fromRGB(115, 205, 255)
	else
		StatusLbl.Text = incomingCount > 0 and ("Status: " .. incomingCount .. " Incoming") or "Status: Ready"
		StatusLbl.TextColor3 = incomingCount > 0 and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(185, 192, 210)
	end

	-- 6. Throttled Native BillboardGui ESP + KillAura + AutoStartGather (engine handles smooth camera tracking)
	if (now - State.LastOverlayAt) < CONFIG.ESPUpdateInterval then
		return
	end
	State.LastOverlayAt = now

	local seenTargets = {}
	if myHRP then
		local myP = myHRP.Position
		local maxOreR = CONFIG.OreESPRange
		local maxOreR2 = maxOreR * maxOreR
		local nearestNode, nearestNodeDist = nil, CONFIG.GatherTriggerRange
		local shownCount = 0

		local seenMemKeys = {}
		if State.OreESP or State.AllNodesESP or State.AutoStartGather then
			saveOreMemory(false)
			local matchedNodes = {}
			local liveKeys = {}
			for model, node in pairs(State.Nodes) do
				if not model.Parent then
					State.Nodes[model] = nil
					removeBillboard(model)
				else
					local pos = node.pos
					local mkey = oreMemKey(pos)
					local isDepleted = (model:GetAttribute("Depleted") == true)
					if not isDepleted then
						liveKeys[mkey] = true
					end
					local dx = pos.X - myP.X
					local dz = pos.Z - myP.Z
					if (dx * dx + dz * dz) <= maxOreR2 and (State.AllNodesESP or node.isOre) and matchesOreFilter(node) and not isDepleted then
						local dist = math.sqrt(dx * dx + dz * dz)
						if dist < nearestNodeDist and node.isOre then
							nearestNodeDist = dist
							nearestNode = model
						end
						if State.OreESP or State.AllNodesESP then
							table.insert(matchedNodes, { model = model, node = node, dist = dist })
						end
					end
				end
			end
			if (State.OreESP or State.AllNodesESP) then
				-- Include memorized spawns only when outside streaming-check range (if within 320 studs and missing live, do NOT show)
				for mkey, mem in pairs(State.OreMemory) do
					if not liveKeys[mkey] and (State.AllNodesESP or mem.isOre) and matchesOreFilter(mem) then
						local dx = (mem.x or 0) - myP.X
						local dz = (mem.z or 0) - myP.Z
						local d2 = dx * dx + dz * dz
						if d2 <= maxOreR2 and d2 > (ORE_STREAM_CHECK_RANGE * ORE_STREAM_CHECK_RANGE) then
							table.insert(matchedNodes, { memKey = mkey, mem = mem, dist = math.sqrt(d2) })
						end
					end
				end
			end
			if (State.OreESP or State.AllNodesESP) and #matchedNodes > 0 then
				table.sort(matchedNodes, function(a, b) return a.dist < b.dist end)
				for _, item in ipairs(matchedNodes) do
					if shownCount >= 45 then break end
					if item.model then
						local model, node, dist = item.model, item.node, item.dist
						local adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
						if adornee then
							shownCount += 1
							seenTargets[model] = true
							setBillboard(
								model,
								adornee,
								string.format("[%s] %s %.0fm", node.isOre and "ORE" or node.skill:upper(), node.name, dist),
								node.isOre and node.color or Color3.fromRGB(140, 235, 140),
								3,
								"Node"
							)
						end
					else
						local mkey, mem, dist = item.memKey, item.mem, item.dist
						local att = State.OreMemAnchors[mkey]
						if not att or not att.Parent then
							att = Instance.new("Part")
							att.Name = randomTag()
							att.Size = Vector3.new(0.2, 0.2, 0.2)
							att.Transparency = 1
							att.Anchored = true
							att.CanCollide = false
							att.CanTouch = false
							att.CanQuery = false
							pcall(function() att.Parent = PreviewFolder end)
							State.OreMemAnchors[mkey] = att
						end
						att.Position = Vector3.new(mem.x, mem.y, mem.z)
						shownCount += 1
						seenMemKeys[mkey] = true
						seenTargets[att] = true
						local col = mem.isOre and Color3.fromRGB(math.floor((mem.r or 100) * 0.75), math.floor((mem.g or 215) * 0.75), math.floor((mem.b or 255) * 0.75)) or Color3.fromRGB(115, 190, 115)
						setBillboard(
							att,
							att,
							string.format("[MEM %s] %s %.0fm", mem.isOre and "ORE" or tostring(mem.skill or "NODE"):upper(), mem.name or mem.id, dist),
							col,
							3,
							"Node"
						)
					end
				end
			end
		end
		for mkey, att in pairs(State.OreMemAnchors) do
			if not seenMemKeys[mkey] or not att.Parent then
				State.OreMemAnchors[mkey] = nil
				removeBillboard(att)
				pcall(function() att:Destroy() end)
			end
		end
		if State.AutoStartGather and nearestNode and (now - State.LastGatherAt) >= 1.5 then
			State.LastGatherAt = now
			LifeSkillRequest:FireServer("Gather", nearestNode)
		end

		-- Mobs & Bosses BillboardGui ESP + Posture Hits-to-Break ESP + KillAura
		local seenPosture = {}
		local nearestMobPos, nearestMobDist = nil, CONFIG.KillAuraRange
		local wt = LocalPlayer:GetAttribute("WeaponType")
		local baseHitPosture = (wt == "Greathammer" and 26) or (wt == "Greatsword" and 24) or (wt == "OneHandedSword" and 16) or (wt == "Katana" and 15) or (wt == "Spear" and 15) or (wt == "Rapier" and 13) or (wt == "Dagger" and 11) or 16
		local hitPosture = math.max(6, State.EstPosturePerHit or baseHitPosture)

		local function processPostureTarget(key, model, h, pos, dist, hp, isBoss, displayName)
			local postRaw = (typeof(h) == "Instance" and h:GetAttribute("Posture")) or (typeof(model) == "Instance" and model:GetAttribute("Posture"))
			local post = (typeof(postRaw) == "number") and postRaw or 0
			local postMax = (typeof(h) == "Instance" and h:GetAttribute("PostureMax")) or (typeof(model) == "Instance" and model:GetAttribute("PostureMax"))
			local hasPosture = (typeof(postMax) == "number" and postMax > 0)

			if hasPosture and dist <= 45 then
				local prev = State.MobLastPosture[key]
				if typeof(prev) == "number" and post > prev then
					local delta = post - prev
					if delta >= 4 and delta <= 120 then
						State.EstPosturePerHit = State.EstPosturePerHit * 0.6 + delta * 0.4
						hitPosture = State.EstPosturePerHit
					end
				end
				State.MobLastPosture[key] = post
			end

			local postRatio = hasPosture and (post / postMax) or 0
			local postLeft = hasPosture and math.max(0, postMax - post) or 0
			local hitsToBreak = hasPosture and math.max(1, math.ceil(postLeft / hitPosture)) or 0
			local showPosture = State.PostureESP and hasPosture and dist <= 120
			local isOneHit = showPosture and post > 0 and hitsToBreak <= 1
			local isCloseBreak = showPosture and post > 0 and hitsToBreak <= 2

			if isCloseBreak and typeof(model) == "Instance" and model:IsA("Model") then
				seenPosture[model] = true
				setPostureHighlight(model, isOneHit)
			end

			if (showPosture or (State.MobESP and dist <= CONFIG.MobESPRange)) and shownCount < 65 then
				local adornee = (typeof(model) == "Instance" and model:IsA("Model")) and (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)) or nil
				if adornee then
					shownCount += 1
					seenTargets[key] = true
					local txt, col
					if showPosture then
						if isOneHit then
							txt = string.format("1 HIT TO BREAK! [%d%%] %s", math.floor(postRatio * 100), displayName)
							col = Color3.fromRGB(255, 105, 30)
						elseif isCloseBreak then
							txt = string.format("~%d HITS TO BREAK [%d%%] %s", hitsToBreak, math.floor(postRatio * 100), displayName)
							col = Color3.fromRGB(255, 220, 60)
						else
							txt = string.format("~%d hits [%d%%] %s", hitsToBreak, math.floor(postRatio * 100), displayName)
							col = Color3.fromRGB(220, 235, 255)
						end
					else
						txt = string.format("%s%s [HP:%d] %.0fm", isBoss and "[BOSS] " or "", displayName, math.floor(hp), dist)
						col = isBoss and Color3.fromRGB(255, 80, 80) or Color3.fromRGB(255, 220, 110)
					end
					setBillboard(key, adornee, txt, col, 4, "Mob")
				end
			end
		end

		if (State.MobESP or State.PostureESP or State.KillAura) and MobState and typeof(MobState.handles) == "function" then
			local ok, handles = pcall(MobState.handles)
			if ok and typeof(handles) == "table" then
				for _, h in ipairs(handles) do
					if typeof(h) == "Instance" and h:GetAttribute("Dead") ~= true then
						local hp = h:GetAttribute("Health")
						if typeof(hp) == "number" and hp > 0 then
							local cf = resolveCFrame(h)
							if cf then
								local pos = cf.Position
								local dist = (pos - myP).Magnitude
								local isBoss = h:GetAttribute("Boss") == true
								if dist < nearestMobDist then
									nearestMobDist = dist
									nearestMobPos = pos
								end
								local model = resolveModel(h)
								local displayName = h:GetAttribute("DisplayName") or h:GetAttribute("MobId") or h.Name
								processPostureTarget(h, model, h, pos, dist, hp, isBoss, displayName)
							end
						end
					end
				end
			end
		end

		-- Also scan Workspace Model combatants (Fighters, Kobolds, Sparring Dummy, Players with PostureMax)
		if State.PostureESP then
			for _, child in ipairs(Workspace:GetChildren()) do
				if child:IsA("Model") and child ~= LocalPlayer.Character and not CollectionService:HasTag(child, "TownNPC") then
					local pm = child:GetAttribute("PostureMax")
					if typeof(pm) == "number" and pm > 0 then
						local hrp = child:FindFirstChild("HumanoidRootPart") or child.PrimaryPart
						local hum = child:FindFirstChildOfClass("Humanoid")
						if hrp and (not hum or hum.Health > 0) then
							local dist = (hrp.Position - myP).Magnitude
							if dist <= 120 then
								local dn = child:GetAttribute("DisplayName") or child.Name
								processPostureTarget(child, child, child, hrp.Position, dist, hum and hum.Health or 100, child:GetAttribute("Boss") == true, dn)
							end
						end
					end
				end
			end
		end

		for m, hl in pairs(State.PostureHighlights) do
			if not seenPosture[m] or not m.Parent then
				State.PostureHighlights[m] = nil
				pcall(function() hl:Destroy() end)
			end
		end

		-- Merchant / Shop NPC Highlight + BillboardGui ESP
		local seenMerchants = {}
		if State.MerchantESP then
			local villagers = Workspace:FindFirstChild("ClientVillagers")
			if villagers then
				for _, npc in ipairs(villagers:GetChildren()) do
					if npc:IsA("Model") then
						local hrp = npc:FindFirstChild("HumanoidRootPart") or npc.PrimaryPart or npc:FindFirstChildWhichIsA("BasePart", true)
						local prompt = hrp and hrp:FindFirstChildOfClass("ProximityPrompt") or npc:FindFirstChildWhichIsA("ProximityPrompt", true)
						local objText = prompt and prompt.ObjectText or ""
						local nLower = (npc.Name .. " " .. objText):lower()
						local isShop = nLower:find("merchant") or nLower:find("bram") or nLower:find("broker") or nLower:find("cook") or nLower:find("blacksmith") or nLower:find("tailor") or nLower:find("apothecary") or nLower:find("quartermaster") or nLower:find("item seller") or nLower:find("healer") or nLower:find("herbalist") or nLower:find("inn") or nLower:find("shop") or nLower:find("stall")
						if hrp and isShop then
							local dist = (hrp.Position - myP).Magnitude
							if dist <= 1200 then
								seenMerchants[npc] = true
								seenTargets[npc] = true
								setMerchantHighlight(npc)
								local label = (objText ~= "" and objText) or npc.Name
								local isPot = nLower:find("merchant") or nLower:find("bram") or nLower:find("cook") or nLower:find("apothecary") or nLower:find("quartermaster") or nLower:find("healer")
								local col = isPot and Color3.fromRGB(90, 245, 255) or Color3.fromRGB(165, 235, 190)
								setBillboard(npc, hrp, string.format("[SHOP] %s (%.0fm)", label, dist), col, 4.5, "Merchant")
								local b = State.Billboards[npc]
								if b and b.gui then
									b.gui.MaxDistance = 1200
								end
							end
						end
					end
				end
			end
		end
		for m, hl in pairs(State.MerchantHighlights) do
			if not seenMerchants[m] or not m.Parent then
				State.MerchantHighlights[m] = nil
				pcall(function() hl:Destroy() end)
			end
		end

		-- Player DeathBag / Loot Bag ESP (physical DeathBag models + map-wide DeathBagMarks)
		local seenBags = {}
		local seenBagMarks = {}
		if State.BagESP then
			local marksFolder = ReplicatedStorage:FindFirstChild("DeathBagMarks")
			local markEntries = {}
			if marksFolder then
				for _, mark in ipairs(marksFolder:GetChildren()) do
					if mark:IsA("Vector3Value") then
						table.insert(markEntries, mark)
					end
				end
			end

			local function resolveBagOwner(ownerId)
				if typeof(ownerId) == "number" then
					if ownerId == LocalPlayer.UserId then
						return true, LocalPlayer.Name
					end
					local plr = Players:GetPlayerByUserId(ownerId)
					return false, plr and plr.Name or ("ID:" .. tostring(ownerId))
				end
				return false, "Player"
			end

			local physicalPositions = {}
			for _, bag in ipairs(CollectionService:GetTagged("DeathBag")) do
				if bag:IsA("Model") and bag.Parent then
					local adornee = bag:FindFirstChild("Cloth") or bag.PrimaryPart or bag:FindFirstChildWhichIsA("BasePart", true)
					if adornee and adornee:IsA("BasePart") then
						local pos = adornee.Position
						local dist = (pos - myP).Magnitude
						local ownerId = bag:GetAttribute("OwnerId")
						if typeof(ownerId) ~= "number" then
							for _, mark in ipairs(markEntries) do
								if (mark.Value - pos).Magnitude <= 8 then
									ownerId = mark:GetAttribute("OwnerId")
									break
								end
							end
						end
						local isOwn, ownerName = resolveBagOwner(ownerId)
						seenBags[bag] = true
						seenTargets[bag] = true
						table.insert(physicalPositions, pos)
						setBagHighlight(bag, isOwn)
						local tag = isOwn and "[YOUR BAG]" or "[LOOT BAG]"
						local col = isOwn and Color3.fromRGB(110, 235, 255) or Color3.fromRGB(255, 205, 65)
						setBillboard(bag, adornee, string.format("%s %s (%.0fm)", tag, ownerName, dist), col, 3.5, "Bag")
						local b = State.Billboards[bag]
						if b and b.gui then
							b.gui.MaxDistance = 2500
						end
					end
				end
			end

			for _, mark in ipairs(markEntries) do
				local pos = mark.Value
				local nearPhysical = false
				for _, pPos in ipairs(physicalPositions) do
					if (pos - pPos).Magnitude <= 8 then
						nearPhysical = true
						break
					end
				end
				if not nearPhysical then
					local att = State.BagAnchors[mark]
					if not att or not att.Parent then
						att = Instance.new("Part")
						att.Name = randomTag()
						att.Size = Vector3.new(0.2, 0.2, 0.2)
						att.Transparency = 1
						att.Anchored = true
						att.CanCollide = false
						att.CanTouch = false
						att.CanQuery = false
						pcall(function() att.Parent = PreviewFolder end)
						State.BagAnchors[mark] = att
					end
					att.Position = pos
					local dist = (pos - myP).Magnitude
					local isOwn, ownerName = resolveBagOwner(mark:GetAttribute("OwnerId"))
					seenBagMarks[mark] = true
					seenTargets[mark] = true
					local tag = isOwn and "[YOUR BAG]" or "[LOOT BAG]"
					local col = isOwn and Color3.fromRGB(110, 235, 255) or Color3.fromRGB(255, 205, 65)
					setBillboard(mark, att, string.format("%s %s (%.0fm)", tag, ownerName, dist), col, 3.5, "Bag")
					local b = State.Billboards[mark]
					if b and b.gui then
						b.gui.MaxDistance = 8000
					end
				end
			end
		end
		for m, hl in pairs(State.BagHighlights) do
			if not seenBags[m] or not m.Parent then
				State.BagHighlights[m] = nil
				pcall(function() hl:Destroy() end)
			end
		end
		for mark, att in pairs(State.BagAnchors) do
			if not seenBagMarks[mark] or not mark.Parent then
				State.BagAnchors[mark] = nil
				pcall(function() att:Destroy() end)
			end
		end

		if State.PlayerESP then
			local seenRedPlayers = {}
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= LocalPlayer then
					local char = plr.Character
					local root = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					if root and root:IsA("BasePart") and (not hum or hum.Health > 0) then
						local dist = (root.Position - myP).Magnitude
						local karma = plr:GetAttribute("Karma")
						if karma == "red" and char then
							seenRedPlayers[char] = true
							setRedPlayerHighlight(char)
						end
						local col = (karma == "red" and Color3.fromRGB(255, 75, 75))
							or (karma == "orange" and Color3.fromRGB(255, 165, 65))
							or Color3.fromRGB(115, 220, 255)
						local hpTxt = hum and string.format("%d/%d", math.floor(hum.Health + 0.5), math.floor(hum.MaxHealth + 0.5)) or "?"
						local tag = (karma == "red" and "[RED] ") or (karma == "orange" and "[ORG] ") or ""
						seenTargets[plr] = true
						setBillboard(plr, root, string.format("%s%s [%s] (%.0fm)", tag, plr.Name, hpTxt, dist), col, 2.5, "Player")
						local b = State.Billboards[plr]
						if b and b.gui then
							b.gui.MaxDistance = 4000
						end
					end
				end
			end
			for m, hl in pairs(State.RedPlayerHighlights) do
				if not seenRedPlayers[m] or not m.Parent then
					State.RedPlayerHighlights[m] = nil
					pcall(function() hl:Destroy() end)
				end
			end
		elseif next(State.RedPlayerHighlights) ~= nil then
			clearRedPlayerHighlights()
		end

		if State.KillAura and nearestMobPos and not pauseM1Now and now >= (State.BlockingUntil or 0) and not State.ServerBlocking and not State.HoldingBlockKey and canCombatAction(true) and (now - State.LastAuraAt) >= CONFIG.KillAuraInterval then
			State.LastAuraAt = now
			State.OwnSwingStartAt = now
			State.OwnSwingWindup = isSlowWeapon() and 0.48 or 0.18
			State.OwnSwingMotionEndAt = now + (isSlowWeapon() and 0.85 or 0.52)
			State.LastPlayerAttackAt = now
			State.LastPlayerAttackKind = "m1"
			State.ComboIdx = (State.ComboIdx % 4) + 1
			State.AuraSeq += 1
			local flat = Vector3.new(nearestMobPos.X - myP.X, 0, nearestMobPos.Z - myP.Z)
			local dir = flat.Magnitude > 0.05 and flat.Unit or myHRP.CFrame.LookVector
			CombatRequest:FireServer("Attack", "Combo" .. State.ComboIdx, dir, State.AuraSeq)
		end
	end

	-- Remove any billboard that is out of range, filtered out, depleted, or toggled off
	local toRemove = {}
	for target, b in pairs(State.Billboards) do
		if not seenTargets[target] or (b.kind == "Node" and not State.OreESP and not State.AllNodesESP) or (b.kind == "Merchant" and not State.MerchantESP) or (b.kind == "Bag" and not State.BagESP) or (b.kind == "Player" and not State.PlayerESP) then
			table.insert(toRemove, target)
		end
	end
	for _, target in ipairs(toRemove) do
		removeBillboard(target)
	end
	if not State.OreESP and not State.AllNodesESP then
		for _, child in ipairs(ESPFolder:GetChildren()) do
			if child:GetAttribute("Kind") == "Node" then
				pcall(function() child:Destroy() end)
			end
		end
	end
	end)
	if not ok and getgenv().__SAFE_CONSOLE_LOG then
		getgenv().__SAFE_CONSOLE_LOG("ERR", "[AIO RenderStepped] " .. tostring(err))
	end
end))

-- Keybinds + Manual F/Q Attack Cancel + Idle Activity Wakeup
local function markUserActive()
	State.LastUserInputAt = os.clock()
	if State.IdleSleeping then
		State.IdleSleeping = false
		State.LastOverlayAt = 0
	end
end

track(UserInputService.InputChanged:Connect(function(input)
	if State.Destroyed or State.SimulatingBlock then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.MouseWheel then
		markUserActive()
	end
end))
track(UserInputService.WindowFocused:Connect(function()
	if not State.Destroyed then markUserActive() end
end))

track(UserInputService.InputBegan:Connect(function(input, gp)
	if not State.SimulatingBlock then
		markUserActive()
	end
	if gp then return end
	if not State.SimulatingBlock then
		State.LastManualKeyAt = os.clock()
		if State.UnexpectedUnsheatheUntil and State.UnexpectedUnsheatheUntil > 0 then
			State.UnexpectedUnsheatheUntil = 0
		end
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		local nowIn = os.clock()
		State.LastPlayerAttackAt = nowIn
		State.LastPlayerAttackKind = "m1"
		State.OwnSwingStartAt = nowIn
		State.OwnSwingWindup = isSlowWeapon() and 0.48 or 0.18
		State.OwnSwingMotionEndAt = nowIn + (isSlowWeapon() and 0.85 or 0.52)
	elseif input.KeyCode.Value >= Enum.KeyCode.One.Value and input.KeyCode.Value <= Enum.KeyCode.Nine.Value then
		State.HoldingSkillKeys[input.KeyCode] = true
		State.LastPlayerAttackAt = os.clock()
		State.LastPlayerAttackKind = "skill"
	elseif input.KeyCode == Enum.KeyCode.R or input.UserInputType == Enum.UserInputType.MouseButton2 then
		State.CastingHeavyUntil = os.clock() + 1.4
		State.LastPlayerAttackAt = os.clock()
		State.LastPlayerAttackKind = "heavy"
	elseif (input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.Q) and not State.SimulatingBlock then
		local myHRP = getHRP()
		if myHRP then cancelActiveAttack(myHRP) end
		if input.KeyCode == Enum.KeyCode.F and State._setAutoFish then
			State._setAutoFish(not State.AutoFish)
		end
	elseif input.KeyCode == CONFIG.UIToggleKey or input.KeyCode == Enum.KeyCode.Insert then
		Menu.Visible = not Menu.Visible
	elseif input.KeyCode == CONFIG.MinimapKey then
		State.ShowMinimap = not State.ShowMinimap
		MinimapFrame.Visible = State.ShowMinimap
		refreshAllButtons()
	elseif input.KeyCode == CONFIG.NoclipKey then
		State.SafeNoclip = not State.SafeNoclip
		if not State.SafeNoclip then
			restoreNoclippedWorldParts()
		end
		refreshAllButtons()
	elseif input.KeyCode == CONFIG.ZonesKey then
		State.ShowZones = not State.ShowZones
		refreshAllButtons()
	elseif input.KeyCode == CONFIG.AutoBlockKey then
		State.AutoBlock = not State.AutoBlock
		if State.AutoBlock then
			State.AutoDodgeUnblockable = true
		end
		refreshAllButtons()
	elseif input.KeyCode == CONFIG.AutoClashKey then
		State.AutoClash = not State.AutoClash
		if not State.AutoClash then State.ClashArcs = nil end
		refreshAllButtons()
	elseif input.KeyCode == CONFIG.AutoClashSkillKey then
		State.AutoClashSkill = not State.AutoClashSkill
		refreshAllButtons()
	elseif input.KeyCode == CONFIG.LabyrinthRunKey then
		if State._labToggleAutoRun then State._labToggleAutoRun() end
	end
end))
track(UserInputService.InputEnded:Connect(function(input, gp)
	if State.Destroyed then return end
	if input.KeyCode.Value >= Enum.KeyCode.One.Value and input.KeyCode.Value <= Enum.KeyCode.Nine.Value then
		if State.HoldingSkillKeys[input.KeyCode] then
			State.HoldingSkillKeys[input.KeyCode] = nil
			State.LastPlayerAttackAt = os.clock()
			State.LastPlayerAttackKind = "skill"
		end
	end
	if gp then return end
	if input.KeyCode == Enum.KeyCode.R or input.UserInputType == Enum.UserInputType.MouseButton2 then
		State.CastingHeavyUntil = os.clock() + 0.85
		State.LastPlayerAttackAt = os.clock()
		State.LastPlayerAttackKind = "heavy"
	end
end))

getgenv().__LINK_START_AIO_CLEANUP = function()
	State.Destroyed = true
	if State._labStopAutoRun then pcall(State._labStopAutoRun, "Unloaded") end
	saveOreMemory(true)
	applyDisableRendering(false)
	applyFullbright(false)
	restoreNoclippedWorldParts()
	setM1Paused(false)
	setReelMouse(false)
	if State.FishStateTbl and typeof(State.FishOrigFight) == "number" then
		pcall(function() State.FishStateTbl.fight = math.max(State.FishOrigFight, 1) end)
	end
	State.InClash = false
	State.ClashArcs = nil
	if State.BlockingUntil > 0 or State.HoldingBlockKey then
		State.BlockingUntil = 0
		if State.HoldingBlockKey then sendNativeBlock(false) end
		pcall(function() CombatRequest:FireServer("Block", false) end)
	end
	for k in pairs(State.PendingTimers) do cancelPending(k) end
	for k in pairs(State.Active) do removeZone(k) end
	for m in pairs(State.Vulnerable) do removeVulnerable(m) end
	clearAllBillboards()
	clearOreMemAnchors()
	clearRedPlayerHighlights()
	for _, conn in ipairs(State.Connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(State.Connections)
	for _, d in ipairs(State.Drawings) do
		pcall(function() d:Remove() end)
	end
	table.clear(State.Drawings)
	pcall(function() ESPFolder:Destroy() end)
	pcall(function() PreviewFolder:Destroy() end)
	pcall(function() ScreenGui:Destroy() end)
end

-- Paralysis Slam Warning Banner (NumbingImpact / NumbingDetonation / any move with matchedAtk.paralyse)
local WarnBanner = Instance.new("Frame")
WarnBanner.Size = UDim2.fromOffset(360, 42)
WarnBanner.AnchorPoint = Vector2.new(0.5, 0)
WarnBanner.Position = UDim2.new(0.5, 0, 0.16, 0)
WarnBanner.BackgroundColor3 = Color3.fromRGB(48, 28, 6)
WarnBanner.BackgroundTransparency = 0.12
WarnBanner.BorderSizePixel = 0
WarnBanner.Visible = false
WarnBanner.ZIndex = 20
WarnBanner.Parent = ScreenGui
local WBCorner = Instance.new("UICorner")
WBCorner.CornerRadius = UDim.new(0, 8)
WBCorner.Parent = WarnBanner
local WBStroke = Instance.new("UIStroke")
WBStroke.Color = Color3.fromRGB(255, 210, 55)
WBStroke.Thickness = 2
WBStroke.Parent = WarnBanner
local WBLbl = Instance.new("TextLabel")
WBLbl.Size = UDim2.new(1, -16, 1, 0)
WBLbl.Position = UDim2.fromOffset(8, 0)
WBLbl.BackgroundTransparency = 1
WBLbl.Font = Enum.Font.GothamBlack
WBLbl.TextSize = 15
WBLbl.TextColor3 = Color3.fromRGB(255, 232, 95)
WBLbl.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
WBLbl.TextStrokeTransparency = 0.25
WBLbl.Text = ""
WBLbl.ZIndex = 21
WBLbl.Parent = WarnBanner

local warnHideToken = 0
State.ParalyseWarnFn = function(msg, dur)
	if State.Destroyed then return end
	restoreCap()
	warnHideToken += 1
	local myTok = warnHideToken
	WBLbl.Text = "⚠ " .. tostring(msg)
	WarnBanner.Visible = true
	pcall(function()
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://9114222045"
		s.Volume = 0.9
		s.PlaybackSpeed = 1.25
		s.Parent = SoundService
		s:Play()
		task.delay(1.2, function() pcall(function() s:Destroy() end) end)
	end)
	task.delay(math.clamp(tonumber(dur) or 1.4, 0.8, 3.0), function()
		if not State.Destroyed and warnHideToken == myTok then
			WarnBanner.Visible = false
		end
	end)
end

local loadedMsg = "[LinkStartAIO] Loaded (Insert: Menu | Home: Minimap | F5: Safe Noclip | F6-F9: Combat)"
if getgenv().__SAFE_CONSOLE_LOG then
	getgenv().__SAFE_CONSOLE_LOG("INFO", loadedMsg)
end
print(loadedMsg)
