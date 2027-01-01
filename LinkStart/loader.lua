-- ==========================================
-- Link Start AIO Remote Loader (GitHub)
-- Repo: https://github.com/KENZAKI-arch/FISHMAN23 (LinkStart/)
-- ==========================================
if not game:IsLoaded() then
	game.Loaded:Wait()
end
while game.PlaceId == 0 do
	task.wait(0.2)
end

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait(0.25)
	LocalPlayer = Players.LocalPlayer
end

-- Prevent autoexec + queue_on_teleport double-firing within 5s
if typeof(getgenv) == "function" then
	local lastExec = getgenv().__LINK_START_LOADER_AT
	if typeof(lastExec) == "number" and (os.clock() - lastExec) < 5 then
		warn("[LinkStart Loader] Skipping duplicate execution (<5s).")
		return
	end
	getgenv().__LINK_START_LOADER_AT = os.clock()
end

local REPO = "KENZAKI-arch/FISHMAN23"
local BRANCH = "main"
local FILE_PATH = "LinkStart/link_start_aio.lua"
local CACHE_FILE = "_link_start_aio.lua"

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
print("[LinkStart Loader] Fetching " .. FILE_PATH .. " @ " .. ref:sub(1, 7) .. "...")

local src = nil
for attempt = 1, 3 do
	local okFetch, res = pcall(function()
		return game:HttpGet(rawUrl .. "?t=" .. tostring(os.time()) .. "_" .. tostring(attempt))
	end)
	if okFetch and typeof(res) == "string" and #res > 5000 and not res:match("^404:") and not res:match("^<!DOCTYPE") then
		src = res
		break
	end
	warn(string.format("[LinkStart Loader] Attempt %d/3 failed: %s", attempt, tostring(res):sub(1, 120)))
	if attempt < 3 then
		task.wait(0.6)
	end
end

-- Offline/rate-limit fallback to local cached copy if available
if not src and typeof(isfile) == "function" and typeof(readfile) == "function" then
	local okEx, exists = pcall(isfile, CACHE_FILE)
	if okEx and exists then
		local okR, cached = pcall(readfile, CACHE_FILE)
		if okR and typeof(cached) == "string" and #cached > 5000 then
			warn("[LinkStart Loader] Using cached local copy: " .. CACHE_FILE)
			src = cached
		end
	end
end

if not src then
	warn("[LinkStart Loader] Failed to download link_start_aio.lua after 3 attempts.")
	return
end

-- Save local cache so Reload AIO & Admin Panel reload work on this PC too
if typeof(writefile) == "function" then
	pcall(writefile, CACHE_FILE, src)
end

local chunk, compileErr = loadstring(src, "@link_start_aio.lua")
if typeof(chunk) ~= "function" then
	warn("[LinkStart Loader] Compile error: " .. tostring(compileErr))
	return
end

local okRun, runErr = pcall(chunk)
if not okRun then
	warn("[LinkStart Loader] Runtime error: " .. tostring(runErr))
end
