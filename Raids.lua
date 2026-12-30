local addonName, ns = ...

-- Raids of the current expansion, and the player's lockouts for them.
--
-- Which raids there are comes from the game: the ones behind the button
-- "Raids - <current expansion>" in the Group Finder. A new raid needs no change
-- here. Older raids have a button of their own ("Raids - Legacy") and keep
-- Blizzard's panels.

local Data = ns.Data
local Raids = {}
ns.Raids = Raids

Raids.CATEGORY = 3 -- Blizzard has no constant for it, see LFG_LIST_CATEGORY_TEXTURES
local FILTER = bit.bor(Enum.LFGListFilter.Recommended, Enum.LFGListFilter.PvE)

-- atlas: the skull that the minimap shows in such a raid
Raids.DIFFICULTIES = {
	{ key = "normal", label = PLAYER_DIFFICULTY1, atlas = "ui-hud-minimap-guildbanner-normal-large" },
	{ key = "heroic", label = PLAYER_DIFFICULTY2, atlas = "ui-hud-minimap-guildbanner-heroic-large" },
	{ key = "mythic", label = PLAYER_DIFFICULTY6, atlas = "ui-hud-minimap-guildbanner-mythic-large" },
}

local DIFFICULTY_KEYS = {
	[DifficultyUtil.ID.PrimaryRaidNormal] = "normal",
	[DifficultyUtil.ID.PrimaryRaidHeroic] = "heroic",
	[DifficultyUtil.ID.PrimaryRaidMythic] = "mythic",
	[DifficultyUtil.ID.RaidMythicFlexible or 233] = "mythic",
}

-- "normal", "heroic", "mythic", or nil for the rest, such as world bosses.
function Raids.GetDifficulty(activity)
	return DIFFICULTY_KEYS[activity.difficultyID]
		or activity.isMythicActivity and "mythic"
		or activity.isHeroicActivity and "heroic"
		or activity.isNormalActivity and "normal"
		or nil
end

-- Whether a category with these filters, or an activity, is for current raids.
function Raids.IsCurrent(categoryID, filters)
	return categoryID == Raids.CATEGORY and bit.band(filters or 0, Enum.LFGListFilter.NotRecommended) == 0
end

-- Raids ---------------------------------------------------------------------

local raids, byKey = {}, {}

-- Activities without a group, such as world bosses, count as a raid each.
function Raids.GetKey(activityID, activity)
	local groupID = activity.groupFinderActivityGroupID or 0
	return groupID ~= 0 and groupID or -activityID
end

-- "The Venomous Abyss" -> "VA", "Sporefall" -> "Spore".
local LETTER = "[%z\1-\127\194-\244][\128-\191]*"
local function Abbreviate(name)
	local words, short = {}, ""
	for word in name:gsub("^The ", ""):gsub("%b()", ""):gmatch("[^%s%-]+") do
		tinsert(words, word)
		short = short .. (word:match(LETTER) or "")
	end
	if #words == 1 then
		return words[1]:match("^" .. LETTER:rep(5)) or words[1]
	end
	return short
end

-- The picture of the raid's button in the Adventure Guide, cut to a square of its full
-- height. In the file of 256 x 128, the picture is at 4 to 170 and 4 to 92; around it,
-- the file is transparent.
local BUTTON_COORDS = { 43 / 256, 131 / 256, 4 / 128, 92 / 128 }

local function ReadJournal(raid)
	raid.journalID = raid.mapID and C_EncounterJournal.GetInstanceForGameMap(raid.mapID) or nil
	if raid.journalID then
		raid.texture = select(4, EJ_GetInstanceInfo(raid.journalID))
		raid.coords = BUTTON_COORDS
	end
end

-- On their picture, world bosses get the skull of a normal or heroic raid.
-- The game may only say in the name that one is heroic.
local function GetWorldBossIcon(activity)
	local isHeroic = Raids.GetDifficulty(activity) == "heroic"
		or activity.fullName:lower():find(PLAYER_DIFFICULTY2:lower(), 1, true)
	return Raids.DIFFICULTIES[isHeroic and 2 or 1].atlas
end

-- The Adventure Guide lists an expansion's world bosses as one of its raids, the one
-- without difficulties. The selected expansion there has to be changed to find it.
local function GetWorldBossPicture()
	local previous = EJ_GetCurrentTier()
	EJ_SelectTier(LFGListUtil_GetCurrentExpansion() + 1)
	local picture
	local index = 1
	repeat
		local instanceID, _, _, _, buttonImage, _, _, _, _, hasDifficulty = EJ_GetInstanceByIndex(index, true)
		if instanceID and not hasDifficulty then
			picture = buttonImage
		end
		index = index + 1
	until picture or not instanceID
	if previous and previous > 0 then
		EJ_SelectTier(previous)
	end
	if picture and picture ~= 0 then
		return picture, BUTTON_COORDS
	end
	-- Otherwise the middle of the picture behind the Group Finder's raid button
	local textures = LFG_LIST_PER_EXPANSION_TEXTURES
	local info = textures and C_Texture.GetAtlasInfo("groupfinder-background-raids-" .. (textures[LFGListUtil_GetCurrentExpansion()] or ""))
	if info then
		local width = (info.rightTexCoord - info.leftTexCoord) * info.height / info.width
		local left = (info.leftTexCoord + info.rightTexCoord - width) / 2
		return info.file, { left, left + width, info.topTexCoord, info.bottomTexCoord }
	end
end

local function AddRaid(key, name, activityIDs)
	local raid = { key = key, name = name, short = Abbreviate(name), choices = {} }
	for _, activityID in ipairs(activityIDs) do
		local activity = C_LFGList.GetActivityInfoTable(activityID)
		if activity then
			raid.mapID = raid.mapID or activity.mapID
			tinsert(raid.choices, {
				activityID = activityID,
				groupID = activity.groupFinderActivityGroupID,
				difficulty = Raids.GetDifficulty(activity),
				label = activity.shortName,
				fullName = activity.fullName,
				maxMembers = Data.GetMaxMembers(activity),
				raid = raid,
			})
		end
	end
	for _, choice in ipairs(raid.choices) do
		-- "Heroic Venomous Abyss", for narrow places: the difficulty must not be cut off
		choice.shortName = choice.difficulty and choice.label .. " " .. name:gsub("^The ", "") or choice.fullName
	end
	if #raid.choices > 0 then
		if key > 0 then
			ReadJournal(raid)
		end
		if not raid.texture then
			raid.texture, raid.coords = GetWorldBossPicture()
			raid.atlas = GetWorldBossIcon(C_LFGList.GetActivityInfoTable(raid.choices[1].activityID))
		end
		tinsert(raids, raid)
		byKey[key] = raid
	end
end

function Raids.GetAll()
	if #raids == 0 then
		for _, groupID in ipairs(C_LFGList.GetAvailableActivityGroups(Raids.CATEGORY, FILTER) or {}) do
			local name = C_LFGList.GetActivityGroupInfo(groupID)
			if name then
				AddRaid(groupID, name, C_LFGList.GetAvailableActivities(Raids.CATEGORY, groupID, FILTER) or {})
			end
		end
		for _, activityID in ipairs(C_LFGList.GetAvailableActivities(Raids.CATEGORY, 0, FILTER) or {}) do
			local activity = C_LFGList.GetActivityInfoTable(activityID)
			if activity and (activity.groupFinderActivityGroupID or 0) == 0 then
				AddRaid(-activityID, activity.fullName, { activityID })
			end
		end
	end
	return raids
end

function Raids.Get(key)
	Raids.GetAll()
	return key and byKey[key]
end

-- A raid at one difficulty, by its activity.
function Raids.GetChoice(activityID)
	for _, raid in ipairs(Raids.GetAll()) do
		for _, choice in ipairs(raid.choices) do
			if choice.activityID == activityID then
				return choice
			end
		end
	end
end

-- Lockouts ------------------------------------------------------------------

local lockouts -- by map and difficulty

local function LockoutKey(mapID, difficulty)
	return mapID .. ":" .. difficulty
end

function Raids.ForgetLockouts()
	lockouts = nil
end

local function ReadLockouts()
	lockouts = {}
	for index = 1, GetNumSavedInstances() do
		local _, _, reset, difficultyID, locked, extended, _, isRaid, _, _, numBosses, numDefeated, _, mapID = GetSavedInstanceInfo(index)
		local difficulty = DIFFICULTY_KEYS[difficultyID]
		if isRaid and difficulty and mapID and (locked or extended) and (reset or 0) > 0 then
			local lockout = { numBosses = numBosses, numDefeated = numDefeated, defeated = {} }
			for boss = 1, numBosses do
				local name, _, isDefeated = GetSavedInstanceEncounterInfo(index, boss)
				if name and isDefeated then
					lockout.defeated[name] = true
				end
			end
			lockouts[LockoutKey(mapID, difficulty)] = lockout
		end
	end
end

-- This week's { numBosses, numDefeated, defeated (set of names) }, or nil.
function Raids.GetLockout(raid, difficulty)
	if not lockouts then
		ReadLockouts()
	end
	return raid and raid.mapID and difficulty and lockouts[LockoutKey(raid.mapID, difficulty)] or nil
end

-- My lockouts as { choice, lockout }, the hardest difficulty of a raid first.
function Raids.GetMyLockouts()
	local mine = {}
	for _, raid in ipairs(Raids.GetAll()) do
		for index = #Raids.DIFFICULTIES, 1, -1 do
			for _, choice in ipairs(raid.choices) do
				if choice.difficulty == Raids.DIFFICULTIES[index].key then
					local lockout = Raids.GetLockout(raid, choice.difficulty)
					if lockout then
						tinsert(mine, { choice = choice, lockout = lockout })
					end
				end
			end
		end
	end
	return mine
end

-- Bosses --------------------------------------------------------------------

-- The number of bosses in a raid, or nil if the Adventure Guide does not say.
function Raids.GetNumBosses(raid)
	if raid and not raid.numBosses and raid.journalID then
		local count = 0
		while EJ_GetEncounterInfoByIndex(count + 1, raid.journalID) do
			count = count + 1
		end
		raid.numBosses = count > 0 and count or nil
	end
	return raid and raid.numBosses
end

-- "3/8" for a group in the search results, or "3" without the total.
function Raids.GetProgress(result)
	local total = Raids.GetNumBosses(Raids.Get(result.raidKey))
	local count = #result.defeated
	if total and total >= count then
		return count .. "/" .. total
	end
	return count > 0 and tostring(count) or ""
end
