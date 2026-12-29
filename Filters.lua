local addonName, ns = ...

-- The dungeon filters. Most of them are Blizzard's own advanced filter, saved
-- with C_LFGList.SaveAdvancedFilter and sent with every search, so they also
-- show in Blizzard's filter menu. The rest only exist here and hide results
-- after they arrive. Every filter is applied to the current results at once;
-- a new search is what makes the server pick a different set of groups.
-- While the split pane shows raids, RaidFilters.lua answers instead.

local Data = ns.Data
local Filters = {}
ns.Filters = Filters

Filters.SORTS = {
	{ key = "age", label = "Newest" },
	{ key = "rating", label = "Rating" },
	{ key = "size", label = "Fullest" },
}

Filters.PLAYSTYLES = {
	{ key = "generalPlaystyle1", label = GROUP_FINDER_GENERAL_PLAYSTYLE1 },
	{ key = "generalPlaystyle2", label = GROUP_FINDER_GENERAL_PLAYSTYLE2 },
	{ key = "generalPlaystyle3", label = GROUP_FINDER_GENERAL_PLAYSTYLE3 },
	{ key = "generalPlaystyle4", label = GROUP_FINDER_GENERAL_PLAYSTYLE4 },
}

Filters.DIFFICULTIES = {
	{ key = "difficultyNormal", label = PLAYER_DIFFICULTY1, field = "isNormalActivity" },
	{ key = "difficultyHeroic", label = PLAYER_DIFFICULTY2, field = "isHeroicActivity" },
	{ key = "difficultyMythic", label = PLAYER_DIFFICULTY6, field = "isMythicActivity" },
	{ key = "difficultyMythicPlus", label = PLAYER_DIFFICULTY_MYTHIC_PLUS, field = "isMythicPlusActivity" },
}

-- Tank and healer spots cycle through these.
local ROLE_FIELDS = {
	TANK = { open = "needsTank", filled = "hasTank" },
	HEALER = { open = "needsHealer", filled = "hasHealer" },
}

local function Local()
	local db = ns.db
	db.filters = db.filters or {}
	return db.filters
end

-- The party spots in the game's filter can go back to "any" without a click.
-- Nothing in Blizzard's Lua code or this addon does that, so the last spots that
-- were saved are kept here and put back. Every save from Lua is seen by the hook,
-- also one from Blizzard's menu, so a difference is the game's own reset. That
-- stands while the roles in the group are not the ones the spots were saved with.
local SPOT_FIELDS = { "needsTank", "needsHealer", "needsDamage", "hasTank", "hasHealer" }
local savedSpots, savedRoles
local isRefused = false -- the game did not take the spots back

local function GetOwnRoles()
	local own = Data.CountRoles(Data.GetOwnMembers())
	return ("%d-%d-%d"):format(own.TANK, own.HEALER, own.DAMAGER)
end

local function RememberSpots(server)
	savedSpots, savedRoles, isRefused = {}, GetOwnRoles(), false
	for _, field in ipairs(SPOT_FIELDS) do
		savedSpots[field] = server[field] or false
	end
end
hooksecurefunc(C_LFGList, "SaveAdvancedFilter", RememberSpots)

local function HasSavedSpots(server)
	for _, field in ipairs(SPOT_FIELDS) do
		if (server[field] or false) ~= savedSpots[field] then
			return false
		end
	end
	return true
end

function Filters.GetServer()
	local server = C_LFGList.GetAdvancedFilter()
	if not savedSpots then
		-- Spots from an earlier session. Without any there is nothing to keep, and
		-- the game may not have loaded its filter yet.
		for _, field in ipairs(SPOT_FIELDS) do
			if server[field] then
				RememberSpots(server)
				break
			end
		end
		return server
	end
	if HasSavedSpots(server) or GetOwnRoles() ~= savedRoles then
		return server
	end
	for _, field in ipairs(SPOT_FIELDS) do
		server[field] = savedSpots[field]
	end
	if not isRefused then
		C_LFGList.SaveAdvancedFilter(server)
		isRefused = not HasSavedSpots(C_LFGList.GetAdvancedFilter())
		ns.Debug("the game reset the party filter, roles " .. savedRoles .. ";",
			isRefused and "it did not take it back" or "put it back")
	end
	return server
end

local function SaveServer(server)
	C_LFGList.SaveAdvancedFilter(server)
	ns.Refresh()
end

-- Local options -------------------------------------------------------------

function Filters.GetSorts()
	return Data.IsRaid() and ns.RaidFilters.SORTS or Filters.SORTS
end

function Filters.GetSort()
	return Local()[Data.IsRaid() and "raidSort" or "sort"] or "age"
end

function Filters.SetSort(key)
	Local()[Data.IsRaid() and "raidSort" or "sort"] = key
	ns.Refresh()
end

function Filters.GetLocal(key)
	return Local()[key]
end

function Filters.SetLocal(key, value)
	Local()[key] = value or nil
	ns.Refresh()
end

-- Party shape ---------------------------------------------------------------

-- "any", "open" or "filled"
function Filters.GetSpot(role)
	local server, fields = Filters.GetServer(), ROLE_FIELDS[role]
	return server[fields.open] and "open" or server[fields.filled] and "filled" or "any"
end

function Filters.SetSpot(role, state)
	local server, fields = Filters.GetServer(), ROLE_FIELDS[role]
	server[fields.open] = state == "open"
	server[fields.filled] = state == "filled"
	SaveServer(server)
end

local NEXT_SPOT = { any = "open", open = "filled", filled = "any" }
function Filters.CycleSpot(role)
	Filters.SetSpot(role, NEXT_SPOT[Filters.GetSpot(role)])
end

-- The server only knows "at least one damage spot open"; two or three is
-- checked here.
function Filters.GetOpenDamage()
	if not Filters.GetServer().needsDamage then
		return 0
	end
	return math.max(1, Local().openDamage or 1)
end

function Filters.SetOpenDamage(count)
	Local().openDamage = count > 1 and count or nil
	local server = Filters.GetServer()
	server.needsDamage = count > 0
	SaveServer(server)
end

-- Sets a tank or healer spot back to "any". The damage spots are a count, so
-- clearing one also clears those after it.
function Filters.ClearSpot(role, damageIndex)
	if not damageIndex then
		Filters.SetSpot(role, "any")
	elseif damageIndex <= Filters.GetOpenDamage() then
		Filters.SetOpenDamage(damageIndex - 1)
	end
end

function Filters.FitMyGroup()
	local own = Data.CountRoles(Data.GetOwnMembers())
	Local().openDamage = own.DAMAGER > 1 and math.min(own.DAMAGER, 3) or nil
	local server = Filters.GetServer()
	server.needsTank, server.hasTank = own.TANK > 0, false
	server.needsHealer, server.hasHealer = own.HEALER > 0, false
	server.needsDamage = own.DAMAGER > 0
	SaveServer(server)
end

-- Dungeons ------------------------------------------------------------------

-- Set of selected activity group IDs, or nil when every dungeon is allowed.
-- Blizzard's menu stores "all" as the full list, so that counts as nil too.
function Filters.GetDungeonSet()
	local activities = Filters.GetServer().activities or {}
	if #activities == 0 then
		return nil
	end
	local set = {}
	for _, groupID in ipairs(activities) do
		set[groupID] = true
	end
	local all = true
	for _, dungeon in ipairs(Data.GetSeasonDungeons()) do
		all = all and set[dungeon.groupID]
	end
	return not all and set or nil
end

function Filters.ToggleDungeon(groupID)
	local set = Filters.GetDungeonSet() or {}
	set[groupID] = not set[groupID] or nil
	local server = Filters.GetServer()
	server.activities = {}
	for id in pairs(set) do
		tinsert(server.activities, id)
	end
	table.sort(server.activities)
	SaveServer(server)
end

function Filters.ClearDungeons()
	local server = Filters.GetServer()
	server.activities = {}
	SaveServer(server)
end

-- Playstyle and difficulty --------------------------------------------------

-- All on and all off both mean "any".
function Filters.IsAny(options, server)
	server = server or Filters.GetServer()
	local on = 0
	for _, option in ipairs(options) do
		on = on + (server[option.key] and 1 or 0)
	end
	return on == 0 or on == #options
end

function Filters.IsOptionSelected(options, key)
	local server = Filters.GetServer()
	return Filters.IsAny(options, server) or server[key]
end

function Filters.ToggleOption(options, key)
	local selected = not Filters.IsOptionSelected(options, key)
	local server = Filters.GetServer()
	if Filters.IsAny(options, server) then
		for _, option in ipairs(options) do
			server[option.key] = true
		end
	end
	server[key] = selected
	if Filters.IsAny(options, server) then
		for _, option in ipairs(options) do
			server[option.key] = true
		end
	end
	SaveServer(server)
end

function Filters.ClearOptions(options)
	local server = Filters.GetServer()
	for _, option in ipairs(options) do
		server[option.key] = true
	end
	SaveServer(server)
end

-- Rating and class ----------------------------------------------------------

function Filters.SetMinimumRating(rating)
	local server = Filters.GetServer()
	if server.minimumRating ~= rating then
		server.minimumRating = rating
		SaveServer(server)
	end
end

function Filters.ToggleMyClass()
	local server = Filters.GetServer()
	server.needsMyClass = not server.needsMyClass
	SaveServer(server)
end

-- Clear and summary ---------------------------------------------------------

function Filters.ClearAll()
	if Data.IsRaid() then
		ns.RaidFilters.ClearAll()
		return
	end
	Local().openDamage = nil
	Local().hideLeavers = nil
	local server = Filters.GetServer()
	for _, key in ipairs({ "needsTank", "needsHealer", "needsDamage", "needsMyClass", "hasTank", "hasHealer" }) do
		server[key] = false
	end
	for _, options in ipairs({ Filters.PLAYSTYLES, Filters.DIFFICULTIES }) do
		for _, option in ipairs(options) do
			server[option.key] = true
		end
	end
	server.activities = {}
	server.minimumRating = 0
	SaveServer(server)
end

local function JoinSelected(options, server)
	local labels = {}
	for _, option in ipairs(options) do
		if server[option.key] then
			tinsert(labels, option.label)
		end
	end
	return table.concat(labels, ", ")
end

-- The active filters as { label, clear } for the chips above the results.
function Filters.GetActive()
	if Data.IsRaid() then
		return ns.RaidFilters.GetActive()
	end
	local server = Filters.GetServer()
	local active = {}
	local function Add(label, clear)
		tinsert(active, { label = label, clear = clear })
	end

	local set = Filters.GetDungeonSet()
	if set then
		local names, count = {}, 0
		for _, dungeon in ipairs(Data.GetSeasonDungeons()) do
			if set[dungeon.groupID] then
				tinsert(names, dungeon.short)
			end
		end
		for _ in pairs(set) do
			count = count + 1
		end
		local label = #names > 0 and #names <= 4 and #names == count and table.concat(names, ", ")
			or (count .. " dungeons")
		Add(label, Filters.ClearDungeons)
	end
	for _, role in ipairs({ "TANK", "HEALER" }) do
		local spot = Filters.GetSpot(role)
		if spot ~= "any" then
			local name = role == "TANK" and "Tank" or "Healer"
			Add(name .. " " .. spot, function() Filters.SetSpot(role, "any") end)
		end
	end
	local damage = Filters.GetOpenDamage()
	if damage > 0 then
		Add(damage == 1 and "DPS open" or damage .. " DPS open", function() Filters.SetOpenDamage(0) end)
	end
	if (server.minimumRating or 0) > 0 then
		Add(BreakUpLargeNumbers(server.minimumRating) .. "+", function() Filters.SetMinimumRating(0) end)
	end
	if not Filters.IsAny(Filters.PLAYSTYLES, server) then
		Add(JoinSelected(Filters.PLAYSTYLES, server), function() Filters.ClearOptions(Filters.PLAYSTYLES) end)
	end
	if not Filters.IsAny(Filters.DIFFICULTIES, server) then
		Add(JoinSelected(Filters.DIFFICULTIES, server), function() Filters.ClearOptions(Filters.DIFFICULTIES) end)
	end
	if server.needsMyClass then
		Add("No " .. (UnitClass("player")), Filters.ToggleMyClass)
	end
	if Local().hideLeavers then
		Add("No leavers", function() Filters.SetLocal("hideLeavers", false) end)
	end
	return active
end

-- Applying to results -------------------------------------------------------

local PLAYSTYLE_KEYS = {
	[Enum.LFGEntryGeneralPlaystyle.Learning] = "generalPlaystyle1",
	[Enum.LFGEntryGeneralPlaystyle.FunRelaxed] = "generalPlaystyle2",
	[Enum.LFGEntryGeneralPlaystyle.FunSerious] = "generalPlaystyle3",
	[Enum.LFGEntryGeneralPlaystyle.Expert] = "generalPlaystyle4",
}

local function BuildCheck()
	local server = Filters.GetServer()
	local set = Filters.GetDungeonSet()
	local openDamage = Filters.GetOpenDamage()
	local anyStyle = Filters.IsAny(Filters.PLAYSTYLES, server)
	local anyDifficulty = Filters.IsAny(Filters.DIFFICULTIES, server)
	local minimumRating = server.minimumRating or 0
	local hideLeavers = Local().hideLeavers
	local _, myClass = UnitClass("player")

	return function(result)
		local counts = result.counts
		if server.needsTank and counts.TANK > 0
			or server.hasTank and counts.TANK == 0
			or server.needsHealer and counts.HEALER > 0
			or server.hasHealer and counts.HEALER == 0
			or Data.PARTY.DAMAGER - counts.DAMAGER < openDamage
			or result.rating < minimumRating
			or set and not set[result.groupID]
			or hideLeavers and result.hasLeaver then
			return false
		end
		if not anyStyle then
			local key = PLAYSTYLE_KEYS[result.playstyle]
			if not key or not server[key] then
				return false
			end
		end
		if not anyDifficulty then
			local allowed = false
			for _, option in ipairs(Filters.DIFFICULTIES) do
				allowed = allowed or (server[option.key] and result.activity and result.activity[option.field])
			end
			if not allowed then
				return false
			end
		end
		if server.needsMyClass then
			for _, member in ipairs(result.members) do
				if member.class == myClass then
					return false
				end
			end
		end
		return true
	end
end

function Filters.IsDeclined(status)
	return status == "declined" or status == "declined_full" or status == "declined_delisted"
end

-- Returns the visible results in order.
function Filters.Apply(results)
	local passes, shown = Data.IsRaid() and ns.RaidFilters.BuildCheck() or BuildCheck(), {}
	for _, result in ipairs(results) do
		if passes(result) then
			tinsert(shown, result)
		end
	end

	local sort = Filters.GetSort()
	local friendsFirst = not Local().friendsMixed
	table.sort(shown, function(a, b)
		local lastA = Filters.IsDeclined(a.status) or a.isDelisted or false
		local lastB = Filters.IsDeclined(b.status) or b.isDelisted or false
		if lastA ~= lastB then
			return lastB
		end
		if friendsFirst and (a.friends > 0) ~= (b.friends > 0) then
			return a.friends > 0
		end
		if sort == "rating" and a.rating ~= b.rating then
			return a.rating > b.rating
		elseif sort == "size" and a.numMembers ~= b.numMembers then
			return a.numMembers > b.numMembers
		elseif sort == "bosses" and #a.defeated ~= #b.defeated then
			return #a.defeated < #b.defeated
		elseif a.age ~= b.age then
			return a.age < b.age
		end
		return a.id < b.id
	end)
	return shown
end
