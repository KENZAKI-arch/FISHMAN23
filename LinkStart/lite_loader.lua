-- ==========================================
-- Link Start AIO LITE Remote Loader (GitHub) - Low-Spec / DDR3 PC Edition
-- Repo: https://github.com/KENZAKI-arch/FISHMAN23 (LinkStart/)
-- Waits for world, character, UI, remotes, asset queue, and FPS to fully settle BEFORE any HttpGet.
-- ==========================================
if not game:IsLoaded() then
	game.Loaded:Wait()
end
while game.PlaceId == 0 do
	task.wait(0.3)
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local lp = Players.LocalPlayer
while not lp do
	task.wait(0.3)
	lp = Players.LocalPlayer
end

-- Prevent autoexec + queue_on_teleport double-firing on slow loads
if typeof(getgenv) == "function" then
	local last = getgenv().__LINK_START_LITE_LOADER_AT
	if typeof(last) == "number" and (os.clock() - last) < 10 then
		warn("[LinkStart Lite Loader] Skipping duplicate execution (<10s).")
		return
	end
	getgenv().__LINK_START_LITE_LOADER_AT = os.clock()
end

-- 1. InWorld + Character + core folders
while lp:GetAttribute("InWorld") ~= true do
	task.wait(0.5)
end
local tStart = os.clock()
while (os.clock() - tStart) < 30 do
	local char = lp.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local pg = lp:FindFirstChild("PlayerGui")
	local ps = lp:FindFirstChild("PlayerScripts")
	local rem = ReplicatedStorage:FindFirstChild("Remotes")
	local sh = ReplicatedStorage:FindFirstChild("Shared")
	if hrp and hum and pg and ps and rem and sh then
		break
	end
	task.wait(0.35)
end

-- 2. Asset/effects streaming quiet (RequestQueueSize <= 5 for 2s, max 45s)
local qStart = os.clock()
local quietSince = nil
while (os.clock() - qStart) < 45 do
	local okQ, qSize = pcall(function() return ContentProvider.RequestQueueSize end)
	if okQ and typeof(qSize) == "number" and qSize <= 5 then
		quietSince = quietSince or os.clock()
		if (os.clock() - quietSince) >= 2.0 then
			break
		end
	else
		quietSince = nil
	end
	task.wait(0.35)
end

-- 3. Frame pacing stable (3 smooth frames, dt < 0.15s, max 10s)
local fStart = os.clock()
local smoothFrames = 0
while (os.clock() - fStart) < 10 and smoothFrames < 3 do
	local dt = RunService.RenderStepped:Wait()
	if dt < 0.15 then
		smoothFrames += 1
	else
		smoothFrames = 0
	end
end
task.wait(2.0)

local REPO = "KENZAKI-arch/FISHMAN23"
local BRANCH = "main"
local FILE_PATH = "LinkStart/link_start_aio_lite.lua"
local CACHE_FILE = "_link_start_aio_lite.lua"

-- Resolve latest commit SHA so GitHub raw CDN never serves a stale cached script
local ref = BRANCH
local okApi, apiBody = pcall(function()
	return game:HttpGet("https://api.github.com/repos/" .. REPO .. "/commits/" .. BRANCH .. "?t=" .. tostring(os.time()))
end)
if okApi and typeof(apiBody) == "string" then
	local sha = apiBody:match('"sha"%s*:%s*"([a-f0-9]+)"')
	if sha then
		ref = sha
	end
end

local rawUrl = "https://raw.githubusercontent.com/" .. REPO .. "/" .. ref .. "/" .. FILE_PATH
print("[LinkStart Lite Loader] Fetching " .. FILE_PATH .. " @ " .. ref:sub(1, 7) .. "...")

local src = nil
for attempt = 1, 3 do
	local okFetch, res = pcall(function()
		return game:HttpGet(rawUrl .. "?t=" .. tostring(os.time()) .. "_" .. tostring(attempt))
	end)
	if okFetch and typeof(res) == "string" and #res > 5000 and not res:match("^404:") and not res:match("^<!DOCTYPE") then
		src = res
		break
	end
	warn(string.format("[LinkStart Lite Loader] Attempt %d/3 failed: %s", attempt, tostring(res):sub(1, 120)))
	if attempt < 3 then
		task.wait(1.0)
	end
end

-- Slow Wi-Fi / rate-limit fallback to local cached copy
if not src and typeof(isfile) == "function" and typeof(readfile) == "function" then
	for _, f in ipairs({ CACHE_FILE, "link_start_aio_lite.lua" }) do
		local okEx, exists = pcall(isfile, f)
		if okEx and exists then
			local okR, cached = pcall(readfile, f)
			if okR and typeof(cached) == "string" and #cached > 5000 then
				warn("[LinkStart Lite Loader] Using cached local copy: " .. f)
				src = cached
				break
			end
		end
	end
end

if not src then
	warn("[LinkStart Lite Loader] Failed to download link_start_aio_lite.lua after 3 attempts.")
	return
end

-- Save local cache so teleport re-queue, Reload AIO & Admin Panel reload work offline
if typeof(writefile) == "function" then
	pcall(writefile, CACHE_FILE, src)
end

local chunk, compileErr = loadstring(src, "@link_start_aio_lite.lua")
if typeof(chunk) ~= "function" then
	warn("[LinkStart Lite Loader] Compile error: " .. tostring(compileErr))
	return
end

local okRun, runErr = pcall(chunk)
if not okRun then
	warn("[LinkStart Lite Loader] Runtime error: " .. tostring(runErr))
end
