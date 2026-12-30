-- Made-up raids for the UI simulator, on top of dummy-data.lua. Never loaded by
-- the game. The raids are those of Midnight; IDs, groups and names are invented.

local demo = FLFG_DEMO
local L = C_LFGList
local RAIDS = { -- name, bosses
	{ "The Venomous Abyss", 8 }, { "The Voidspire", 6 }, { "March on Quel'Danas", 2 }, { "The Dreamrift", 1 }, { "Sporefall", 1 },
}
local DIFFICULTIES = { { "Normal", 14 }, { "Heroic", 15 }, { "Mythic", 16 } }
-- groupID 301.., activity 3011 (raid 1, normal).., map 3101.., journal 3201..; 3900 and 3901 (heroic) are world bosses, 3951 an old raid
local function Activity(id)
	local index, difficulty = math.floor(id / 10) - 300, DIFFICULTIES[id % 10]
	local raid = RAIDS[index]
	local isLegacy, isWorldBoss = id == 3951, id == 3900 or id == 3901
	if not (raid and difficulty or isLegacy or isWorldBoss) then return nil end
	difficulty = difficulty or { "World Boss", 0 }
	return {
		fullName = isLegacy and "Old Raid (Heroic)" or isWorldBoss and (id == 3901 and "World Bosses (Heroic)" or "World Bosses (Midnight)") or raid[1] .. " (" .. difficulty[1] .. ")",
		shortName = difficulty[1], categoryID = 3,
		groupFinderActivityGroupID = isLegacy and 395 or isWorldBoss and 0 or 300 + index, ilvlSuggestion = 250, filters = isLegacy and 6 or 5, minLevel = 90,
		minLevelSuggestion = 90, maxLevelSuggestion = 90, maxNumPlayers = isWorldBoss and 40 or id % 10 == 3 and 20 or 30, displayType = 0, orderIndex = index,
		useHonorLevel = false, showQuickJoinToast = true, isMythicPlusActivity = false, isRatedPvpActivity = false,
		isCurrentRaidActivity = true, isPvpActivity = false, isMythicActivity = false, allowCrossFaction = true,
		isHeroicActivity = false, isNormalActivity = false, mapID = isWorldBoss and 2999 or 3100 + index, difficultyID = difficulty[2],
		redirectedDifficultyID = 0, useDungeonRoleExpectations = false,
	}
end

local function Replace(name, func)
	local old = L[name]
	L[name] = function(...)
		return func(old, ...)
	end
end
Replace("GetAvailableActivityGroups", function(old, category, filter)
	if category ~= 3 then return old(category, filter) end
	if bit.band(filter or 0, 2) ~= 0 then return { 395 } end
	return { 301, 302, 303, 304, 305 }
end)
Replace("GetActivityGroupInfo", function(old, groupID)
	if groupID == 395 then return "Old Raid", 99 end
	if RAIDS[groupID - 300] then return RAIDS[groupID - 300][1], groupID end
	return old(groupID)
end)
Replace("GetAvailableActivities", function(old, category, groupID, filter)
	if category ~= 3 then return old(category, groupID, filter) end
	if bit.band(filter or 0, 2) ~= 0 then return { 3951 } end
	if groupID == 0 then return { 3900, 3901 } end
	if groupID then local first = 3000 + (groupID - 300) * 10 return { first + 1, first + 2, first + 3 } end
	return { 3011, 3012, 3013, 3900, 3901 }
end)
Replace("GetActivityInfoTable", function(old, id) return id and Activity(id) or old(id) end)
Replace("GetActivityFullName", function(old, id) return Activity(id) and Activity(id).fullName or old(id) end)
Replace("GetLfgCategoryInfo", function(old, id)
	local info = id == 3 and {} or old(id)
	if id == 3 then
		info.name, info.separateRecommended, info.autoChooseActivity, info.preferCurrentArea, info.showPlaystyleDropdown, info.allowCrossFaction =
			"Raids", true, false, false, true, true
	end
	return info
end)
function L.GetActivityInfoExpensive() return false end

-- Adventure Guide
function C_EncounterJournal.GetInstanceForGameMap(mapID) return RAIDS[mapID - 3100] and mapID + 100 or nil end
function EJ_GetInstanceInfo(id)
	return RAIDS[id - 3200][1], "", 0, "Interface\\EncounterJournal\\UI-EJ-DUNGEONBUTTON-Midnight" .. id, 0, 1234567
end
-- Midnight is tier 12 there; its world bosses are the raid without difficulties
local tier = 13
function EJ_GetCurrentTier() return tier end
function EJ_SelectTier(new) tier = new end
function EJ_GetInstanceByIndex(index, isRaid)
	if tier ~= 12 or not isRaid or index > #RAIDS + 1 then return nil end
	if index == 1 and not demo.noWorldBossPicture then return 3300, "Midnight", "", 1, 7654321, 1, 1, 0, "", false end
	return 3200 + index, "Raid", "", 1, 1, 1, 1, 1, "", true
end
local BOSSES = { "Sszara", "The Hollow Fang", "Venomweaver Ixil", "Zul'thek", "Coil of the Deep", "Mother Aspis", "Kezzik", "Ula'tek" }
function EJ_GetEncounterInfoByIndex(index, id) return RAIDS[id - 3200][2] >= index and "Journal " .. index or nil end

-- My lockouts: 3 of 8 on heroic, 8 of 8 on normal
function GetNumSavedInstances() return demo.noLockouts and 0 or 3 end
function GetSavedInstanceInfo(index)
	if index == 1 then return "Some Dungeon", 1, 5000, 2, true, false, 0, false, 5, "Heroic", 4, 4, false, 2001 end
	if index == 2 then return "The Venomous Abyss", 2, 5000, 14, true, false, 0, true, 30, "Normal", 8, 8, false, 3101 end
	return "The Venomous Abyss", 3, 5000, 15, true, false, 0, true, 30, "Heroic", 8, 3, false, 3101
end
function GetSavedInstanceEncounterInfo(index, boss) return BOSSES[boss], 0, index == 2 or boss <= 3, false end
function RequestRaidInfo()
	demo.raidInfo = (demo.raidInfo or 0) + 1
	FLFG_FIRE("UPDATE_INSTANCE_INFO")
end

-- title, activity, age, playstyle, item level, bosses defeated, tanks, healers, damage
local GROUPS = {
	{ "VA HC fresh, link curve", 3012, 20, 3, 272, 0, 2, 4, 14 },
	{ "VA HC 3/8 onwards", 3012, 65, 2, 268, 3, 1, 3, 9 },
	{ "VA HC 5/8 last bosses", 3012, 90, 3, 0, 5, 2, 5, 19 },
	{ "Normal VA, all welcome", 3011, 130, 1, 0, 0, 1, 1, 4 },
	{ "Mythic VA first two", 3013, 260, 4, 280, 1, 2, 4, 12 },
	{ "Voidspire HC achievement", 3022, 340, 2, 0, 0, 1, 2, 5 },
	{ "World boss, quick", 3900, 400, 2, 0, 0, 1, 1, 30 },
	{ "Sporefall mythic", 3053, 800, 3, 270, 0, 2, 3, 10 },
}
local CLASSES = {
	TANK = { { "Warrior", "WARRIOR", "Protection" }, { "Druid", "DRUID", "Guardian" } },
	HEALER = { { "Priest", "PRIEST", "Holy" }, { "Shaman", "SHAMAN", "Restoration" }, { "Monk", "MONK", "Mistweaver" } },
	DAMAGER = { { "Mage", "MAGE", "Frost" }, { "Hunter", "HUNTER", "Marksmanship" }, { "Rogue", "ROGUE", "Outlaw" }, { "Warlock", "WARLOCK", "Destruction" }, { "Paladin", "PALADIN", "Retribution" } },
}
local raids = {}
for index, group in ipairs(GROUPS) do
	local members = {}
	for offset, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
		for number = 1, group[6 + offset] do
			local class = CLASSES[role][(number - 1) % #CLASSES[role] + 1]
			tinsert(members, { assignedRole = role, className = class[1], classFilename = class[2], specName = class[3], level = 90,
				isLeader = #members == 0, isLeaver = false, name = #members == 0 and "Raidlead" .. index or "Raider" .. #members })
		end
	end
	raids[200 + index] = {
		searchResultID = 200 + index, name = group[1], comment = index == 1 and "Discord required." or "", leaderName = "Raidlead" .. index,
		activityIDs = { group[2] }, leaderOverallDungeonScore = 2500, age = group[3], generalPlaystyle = group[4], requiredDungeonScore = 0,
		requiredItemLevel = group[5], numBNetFriends = index == 2 and 1 or 0, numCharFriends = 0, numGuildMates = 0, numMembers = #members, isDelisted = false,
		isWarMode = false, autoAccept = false, partyGUID = "Raid-" .. index, crossFactionListing = true, leaderFactionGroup = 1, voiceChat = "",
		members = members, leaderPvpRatingInfo = {}, leaderDungeonScoreInfo = {}, defeated = group[6],
	}
end
-- A Battle.net friend (see dummy-data.lua) in group 202
raids[202].members[5].name, raids[202].members[5].classFilename = "Ashveil", "MAGE"
demo.raids = raids

local function Lock(info)
	if not C_ChatInfo.InChatMessagingLockdown() then return info end
	for key, value in pairs(info) do
		if key ~= "partyGUID" and type(value) ~= "table" then info[key] = secretwrap(value) end
	end
	return info
end
Replace("HasSearchResultInfo", function(old, id) return raids[id] ~= nil or old(id) end)
Replace("GetSearchResultInfo", function(old, id) return raids[id] and Lock(CopyTable(raids[id])) or old(id) end)
demo.playerReads = 0
Replace("GetSearchResultPlayerInfo", function(old, id, index)
	if not raids[id] then return old(id, index) end
	demo.playerReads = demo.playerReads + 1
	return Lock(CopyTable(raids[id].members[index]))
end)
Replace("GetSearchResultMemberCounts", function(old, id)
	if not raids[id] then return old(id) end
	local counts = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0 }
	for _, member in ipairs(raids[id].members) do counts[member.assignedRole] = counts[member.assignedRole] + 1 end
	return counts
end)
Replace("GetSearchResultEncounterInfo", function(old, id)
	if not raids[id] then return old(id) end
	return raids[id].defeated > 0 and { unpack(BOSSES, 1, raids[id].defeated) } or nil
end)
Replace("GetSearchResultFriends", function(old, id)
	if id == 202 then return { "Ash#1122" }, {}, {} end
	if raids[id] then return {}, {}, {} end
	return old(id)
end)

-- The server: only the groups for the category and the activities it is asked for
local function Ids(old)
	local args = demo.searchArgs
	if not args or args[1] ~= 3 then return old() end
	local ids = {}
	for id = 201, 200 + #GROUPS do
		if demo.searched and (not args[7] or tContains(args[7], raids[id].activityIDs[1])) then tinsert(ids, id) end
	end
	return #ids, ids
end
Replace("GetSearchResults", Ids)
Replace("GetFilteredSearchResults", Ids)

-- Lists a raid instead of a key
function demo.ListRaid(activityID)
	demo.raidListing = activityID
	demo.List()
end
Replace("GetActiveEntryInfo", function(old)
	local info = old()
	if info and demo.raidListing then
		info.activityIDs, info.name = { demo.raidListing }, "VA HC fresh run"
	end
	return info
end)
-- Blizzard's form fills in this title when the text fields are locked
function L.IsPlayerAuthenticatedForLFG() return not demo.locked end
Replace("SetEntryTitle", function(old, activityID, ...)
	if not Activity(activityID) then return old(activityID, ...) end
	FLFG_SECURE(('LFGListFrame.EntryCreation.Name:SetText(%q)'):format(Activity(activityID).fullName))
end)
function C_PartyInfo.ConfirmConvertToRaid() demo.converted = true end
