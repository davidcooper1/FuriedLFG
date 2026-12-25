local addonName, ns = ...

ns.name = addonName

-- Saved variable layout (account wide):
-- FuriedLFGDB = {
--     version = 1,
--     debug = false,
--     log = { "18:26:03 ..." }, -- what debug output printed, and slow frames
-- }
local DB_VERSION = 1

local function InitDB()
	if type(FuriedLFGDB) ~= "table" then
		FuriedLFGDB = {}
	end
	local db = FuriedLFGDB
	db.version = DB_VERSION
	ns.db = db
end

function ns.Print(message)
	print("|cff33ff99Furied LFG|r: " .. tostring(message))
end

local MAX_LOG_LINES = 500

-- Keeps a line in the saved variables while debug output is on.
function ns.Log(message)
	if ns.db and ns.db.debug then
		ns.db.log = ns.db.log or {}
		tinsert(ns.db.log, date("%H:%M:%S ") .. message)
		if #ns.db.log > MAX_LOG_LINES then
			table.remove(ns.db.log, 1)
		end
	end
end

function ns.Debug(...)
	if ns.db and ns.db.debug then
		local message = strjoin(" ", tostringall(...))
		ns.Print(message)
		ns.Log(message)
	end
end

local busy = 0 -- milliseconds this addon used since the last frame

-- Calls a function and returns how many milliseconds it took.
function ns.Measure(func, ...)
	local start = debugprofilestop()
	func(...)
	local duration = debugprofilestop() - start
	busy = busy + duration
	return duration
end

-- The same, and prints it when debug output is on.
function ns.Time(label, func, ...)
	ns.Debug(("%s took %.1f ms"):format(label, ns.Measure(func, ...)))
end

-- Run every frame while the split pane is shown. Logs slow frames with this
-- addon's share, to tell its own lag from that of others.
local SLOW_FRAME = 0.1
local updates = 0
function ns.WatchFrame(elapsed)
	if ns.db and ns.db.debug and elapsed > SLOW_FRAME then
		ns.Log(("slow frame: %d ms, of which this addon %.1f ms; %d listing updates; Lua memory %d MB"):format(
			elapsed * 1000, busy, updates, collectgarbage("count") / 1024))
	end
	busy, updates = 0, 0
end

function ns.CountUpdate()
	updates = updates + 1
end

SLASH_FURIEDLFG1 = "/flfg"
SlashCmdList.FURIEDLFG = function(input)
	local command = strtrim(input or ""):lower()
	if command == "debug" then
		if not ns.db then
			return
		end
		ns.db.debug = not ns.db.debug
		if ns.db.debug then
			ns.db.log = nil
		end
		ns.Print("debug output " .. (ns.db.debug and "on" or "off") .. ".")
	else
		local version = C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
		ns.Print("v" .. version .. ". Commands: /flfg debug (toggle debug output)")
	end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, name)
	if name == addonName then
		InitDB()
		self:UnregisterEvent("ADDON_LOADED")
	end
end)
