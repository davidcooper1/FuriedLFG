local addonName, ns = ...

-- The raid filters. Blizzard's own advanced filter is for dungeons only, so
-- these are saved with this addon. Raids and difficulties are sent with a search
-- as a list of activities; the rest hides results after they arrive.
--
-- Filters.lua calls this while the split pane shows raids.

local Data, Raids = ns.Data, ns.Raids
local RaidFilters = {}
ns.RaidFilters = RaidFilters

RaidFilters.SORTS = {
	{ key = "age", label = "Newest" },
	{ key = "size", label = "Fullest" },
	{ key = "bosses", label = "Least cleared" },
}

-- At most one of these; none means any progress
RaidFilters.PROGRESS = {
	{ key = "fresh", label = "Fresh, no boss defeated" },
	{ key = "needed", label = "Every boss I still need is alive" },
}

-- Raids have no fixed number of tanks and healers, so these are what most groups
-- bring.
local MAX_TANKS, MAX_HEALERS = 2, 4

RaidFilters.GROUP = {
	{ key = "needsTank", label = ("Fewer than %d tanks"):format(MAX_TANKS), chip = "Tank open" },
	{ key = "needsHealer", label = ("Fewer than %d healers"):format(MAX_HEALERS), chip = "Healer open" },
	{ key = "fitsGroup", label = "Room for my whole group", chip = "Room for my group" },
}

local PLAYSTYLES = {}
for _, name in ipairs({ "Learning", "FunRelaxed", "FunSerious", "Expert" }) do
	tinsert(PLAYSTYLES, { key = Enum.LFGEntryGeneralPlaystyle[name], label = _G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. #PLAYSTYLES + 1] })
end
RaidFilters.PLAYSTYLES = PLAYSTYLES

-- db.raidFilters = { raids, difficulties, playstyles (sets, empty means any),
-- progress, needsTank, needsHealer, fitsGroup }
local function Get()
	local db = ns.db
	db.raidFilters = db.raidFilters or {}
	local filters = db.raidFilters
	filters.raids = filters.raids or {}
	filters.difficulties = filters.difficulties or {}
	filters.playstyles = filters.playstyles or {}
	return filters
end

-- Sets: "raids", "difficulties" and "playstyles" ----------------------------

function RaidFilters.IsAny(set)
	return next(Get()[set]) == nil
end

function RaidFilters.IsSelected(set, key)
	return Get()[set][key] == true
end

function RaidFilters.Toggle(set, key)
	local selected = Get()[set]
	selected[key] = not selected[key] or nil
	ns.Refresh()
end

function RaidFilters.Clear(set)
	Get()[set] = {}
	ns.Refresh()
end

-- Single options ------------------------------------------------------------

function RaidFilters.GetProgress()
	return Get().progress or "any"
end

-- Selecting the selected one again clears it
function RaidFilters.ToggleProgress(key)
	Get().progress = Get().progress ~= key and key or nil
	ns.Refresh()
end

function RaidFilters.GetOption(key)
	return Get()[key] == true
end

function RaidFilters.ToggleOption(key)
	Get()[key] = not Get()[key] or nil
	ns.Refresh()
end

function RaidFilters.ClearAll()
	ns.db.raidFilters = nil
	ns.Refresh()
end

-- Search --------------------------------------------------------------------

-- The activities to ask the server for, or nil for every raid.
function RaidFilters.GetActivityIDs()
	if RaidFilters.IsAny("raids") and RaidFilters.IsAny("difficulties") then
		return nil
	end
	local filters, ids = Get(), {}
	for _, raid in ipairs(Raids.GetAll()) do
		for _, choice in ipairs(raid.choices) do
			if (RaidFilters.IsAny("raids") or filters.raids[raid.key])
				and (RaidFilters.IsAny("difficulties") or filters.difficulties[choice.difficulty or ""]) then
				tinsert(ids, choice.activityID)
			end
		end
	end
	return #ids > 0 and ids or nil
end

-- Summary -------------------------------------------------------------------

-- The active filters as { label, clear } for the chips above the results.
function RaidFilters.GetActive()
	local active, filters = {}, Get()
	local function AddSet(set, options, label)
		local labels = {}
		for _, option in ipairs(options) do
			if filters[set][option.key] then
				tinsert(labels, option[label])
			end
		end
		if not RaidFilters.IsAny(set) then
			-- A raid from a former expansion can still be selected
			tinsert(active, {
				label = #labels > 0 and #labels <= 4 and table.concat(labels, ", ") or #labels .. " raids",
				clear = function() RaidFilters.Clear(set) end,
			})
		end
	end
	AddSet("raids", Raids.GetAll(), "short")
	AddSet("difficulties", Raids.DIFFICULTIES, "label")
	local progress = RaidFilters.GetProgress()
	if progress ~= "any" then
		tinsert(active, {
			label = progress == "fresh" and "Fresh" or "Bosses I need",
			clear = function() RaidFilters.ToggleProgress(progress) end,
		})
	end
	for _, option in ipairs(RaidFilters.GROUP) do
		if filters[option.key] then
			tinsert(active, { label = option.chip, clear = function() RaidFilters.ToggleOption(option.key) end })
		end
	end
	AddSet("playstyles", PLAYSTYLES, "label")
	return active
end

-- Applying to results -------------------------------------------------------

-- Whether a boss is defeated there that is not in my own lockout.
local function IsMissingNeededBoss(result)
	local lockout = Raids.GetLockout(Raids.Get(result.raidKey), result.difficulty)
	for _, name in ipairs(result.defeated) do
		if not lockout or not lockout.defeated[name] then
			return true
		end
	end
	return false
end

function RaidFilters.BuildCheck()
	local filters, progress = Get(), RaidFilters.GetProgress()
	local anyRaid, anyDifficulty = RaidFilters.IsAny("raids"), RaidFilters.IsAny("difficulties")
	local anyPlaystyle = RaidFilters.IsAny("playstyles")
	local ownSize = math.max(1, GetNumGroupMembers(LE_PARTY_CATEGORY_HOME))
	return function(result)
		if not anyRaid and not filters.raids[result.raidKey or 0]
			or not anyDifficulty and not filters.difficulties[result.difficulty or ""]
			or not anyPlaystyle and not filters.playstyles[result.playstyle or 0]
			or filters.needsTank and result.counts.TANK >= MAX_TANKS
			or filters.needsHealer and result.counts.HEALER >= MAX_HEALERS
			or filters.fitsGroup and result.numMembers + ownSize > result.maxMembers
			or progress == "fresh" and #result.defeated > 0
			or progress == "needed" and IsMissingNeededBoss(result) then
			return false
		end
		return true
	end
end
