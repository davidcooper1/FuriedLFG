local addonName, ns = ...

ns.name = addonName

-- Saved variable layout (account wide):
-- FuriedLFGDB = {
--     version = 1,
--     debug = false,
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

function ns.Debug(...)
	if ns.db and ns.db.debug then
		ns.Print(strjoin(" ", tostringall(...)))
	end
end

-- Calls a function and prints how long it took when debug output is on.
function ns.Time(label, func, ...)
	local start = debugprofilestop()
	func(...)
	ns.Debug(("%s took %.1f ms"):format(label, debugprofilestop() - start))
end

SLASH_FURIEDLFG1 = "/flfg"
SlashCmdList.FURIEDLFG = function(input)
	local command = strtrim(input or ""):lower()
	if command == "debug" then
		if not ns.db then
			return
		end
		ns.db.debug = not ns.db.debug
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
