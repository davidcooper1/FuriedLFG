-- Made-up Group Finder data for the UI simulator. Replaces the parts of
-- C_LFGList, C_ChallengeMode and C_MythicPlus that the split pane reads. Never
-- loaded by the game. Every name, group and ID here is invented.

FLFG_DEMO = { listed = false, applicants = {}, applications = {}, searched = false, roleCalls = {}, invites = {} }
local demo = FLFG_DEMO

local DUNGEONS = { -- name, best level, icon
	{ "Den of Nalorakk", 12, "INV_Achievement_Dungeon_ProveYourWorth" },
	{ "Murder Row", 13, "INV_Achievement_Dungeon_MurderRow" },
	{ "The Blinding Vale", 11, "INV_Achievement_Dungeon_Lightbloom" },
	{ "Altar of Fangs", 12, "INV_Achievement_Dungeon_AltarofFangs" },
	{ "Voidscar Arena", 11, "INV_Achievement_Dungeon_VoidscarArena" },
	{ "King's Rest", 13, "Achievement_Dungeon_KingsRest" },
	{ "Temple of Sethraliss", 12, "Achievement_Dungeon_TempleOfSethraliss" },
	{ "Ruby Life Pools", 11, "Achievement_Dungeon_LifePools" },
}
-- groupID 101..108, Mythic+ activity 1001..1008, challenge map 501..508
-- Normal, Heroic and Mythic: 1101.., 1201.., 1301..; King's Rest has only Mythic and Mythic+
local DIFFICULTIES = { [0] = "Mythic Keystone", "Normal", "Heroic", "Mythic" }
local function Activity(id)
	local index, difficulty = id % 100, math.floor(id / 100) - 10
	local dungeon = DIFFICULTIES[difficulty] and DUNGEONS[index]
	return dungeon and {
		fullName = dungeon[1] .. " (" .. DIFFICULTIES[difficulty] .. ")", shortName = difficulty == 0 and "Mythic+" or DIFFICULTIES[difficulty], categoryID = 2,
		groupFinderActivityGroupID = 100 + index, ilvlSuggestion = 0, filters = 0, minLevel = 90,
		minLevelSuggestion = 90, maxLevelSuggestion = 90, maxNumPlayers = 5, displayType = 0, orderIndex = index,
		useHonorLevel = false, showQuickJoinToast = true, isMythicPlusActivity = difficulty == 0, isRatedPvpActivity = false,
		isCurrentRaidActivity = false, isPvpActivity = false, isMythicActivity = difficulty == 3, allowCrossFaction = true,
		isHeroicActivity = difficulty == 2, isNormalActivity = difficulty == 1, mapID = 2000 + index, difficultyID = 8,
		redirectedDifficultyID = 0, useDungeonRoleExpectations = true,
	} or nil
end

local SPECS = {
	WARRIOR = { "Warrior", { T = "Protection", D = "Fury" } }, PALADIN = { "Paladin", { T = "Protection", H = "Holy", D = "Retribution" } },
	DRUID = { "Druid", { T = "Guardian", H = "Restoration", D = "Balance" } }, MONK = { "Monk", { T = "Brewmaster", H = "Mistweaver", D = "Windwalker" } },
	DEATHKNIGHT = { "Death Knight", { T = "Blood", D = "Unholy" } }, DEMONHUNTER = { "Demon Hunter", { T = "Vengeance", D = "Havoc" } },
	PRIEST = { "Priest", { H = "Discipline", D = "Shadow" } }, SHAMAN = { "Shaman", { H = "Restoration", D = "Enhancement" } },
	EVOKER = { "Evoker", { H = "Preservation", D = "Augmentation" } }, MAGE = { "Mage", { D = "Frost" } },
	ROGUE = { "Rogue", { D = "Outlaw" } }, HUNTER = { "Hunter", { D = "Marksmanship" } }, WARLOCK = { "Warlock", { D = "Destruction" } },
}
local ROLE = { T = "TANK", H = "HEALER", D = "DAMAGER" }

-- title, dungeon, rating, age, playstyle, required rating, friends, members ("T:WARRIOR"; the first one leads)
local GROUPS = {
	{ "+13 MR push, know your kicks", 2, 2874, 24, 3, 2400, 0, "T:WARRIOR H:SHAMAN D:MAGE" },
	{ "KR 12 chill vault", 6, 2410, 51, 2, 0, 1, "D:HUNTER T:PALADIN" },
	{ "+14 ToS go go", 7, 3122, 75, 3, 2700, 0, "H:EVOKER T:DEATHKNIGHT D:ROGUE D:WARLOCK" },
	{ "RLP 10 weekly", 8, 1985, 118, 2, 0, 0, "D:DRUID" },
	{ "Learning Altar 6, all welcome", 4, 1240, 160, 1, 0, 0, "H:PRIEST D:MONK" },
	{ "Voidscar 13 timer", 5, 2766, 200, 3, 2500, 0, "T:DEMONHUNTER D:MAGE D:EVOKER" },
	{ "Den 11, need heal + dps", 1, 2233, 245, 2, 0, 0, "T:MONK D:PALADIN D:SHAMAN" },
	{ "Blinding Vale 12", 3, 2598, 320, 3, 2200, 0, "D:WARLOCK H:DRUID" },
	{ "MR 15 no leavers pls", 2, 3310, 402, 3, 3000, 0, "T:DRUID H:PALADIN D:DEMONHUNTER D:PRIEST" },
	{ "KR 10 relaxed", 6, 2051, 540, 2, 0, 0, "H:MONK" },
	{ "ToS 12 last dps", 7, 2690, 610, 3, 0, 0, "T:WARRIOR H:PRIEST D:ROGUE D:HUNTER" },
	{ "Altar 13", 4, 2811, 780, 3, 2600, 0, "T:PALADIN D:DEATHKNIGHT", true },
}
local LEADERS = { "Brannoch", "Sylwen", "Korrash", "Tindle", "Maeve", "Vexira", "Oddo", "Quillon", "Harrow", "Pim", "Drosk", "Yselle" }

local results = {}
for index, group in ipairs(GROUPS) do
	local members = {}
	for role, class in group[8]:gmatch("(%a):(%a+)") do
		tinsert(members, {
			assignedRole = ROLE[role], classFilename = class, className = SPECS[class][1], specName = SPECS[class][2][role],
			isLeader = #members == 0, isLeaver = group[9] and #members == 1 or false, level = 90,
			name = #members == 0 and LEADERS[index] or nil,
		})
	end
	results[index] = {
		searchResultID = index, name = group[1], comment = index == 2 and "Bring a kick and a battle res. Voice is optional, vault run first, then maybe another one." or "", leaderName = LEADERS[index], activityIDs = { 1000 + group[2] },
		leaderOverallDungeonScore = group[3], age = group[4], generalPlaystyle = group[5], requiredDungeonScore = group[6],
		requiredItemLevel = 0, numBNetFriends = group[7], numCharFriends = 0, numGuildMates = 0, numMembers = #members,
		isDelisted = false, isWarMode = false, autoAccept = false, partyGUID = "Party-" .. index, crossFactionListing = true,
		leaderFactionGroup = index % 4 == 2 and 0 or 1,
		voiceChat = "", members = members, leaderPvpRatingInfo = {}, leaderDungeonScoreInfo = {},
	}
end

-- id, members: name, class, spec, item level, rating, best here, offers, assigned role
local function Applicant(id, status, ...)
	return { applicantID = id, applicationStatus = status, isNew = false, comment = "", displayOrderID = id, members = { ... } }
end
local function Member(name, class, specID, itemLevel, rating, best, offers, role, friend, leaver)
	return { name = name, class = class, specID = specID, itemLevel = itemLevel, rating = rating, best = best,
		offers = offers, role = ROLE[role], relationship = friend, isLeaver = leaver }
end
local function MakeApplicants()
	return {
		Applicant(1, "applied", Member("Thornwick-Stormrage", "DRUID", 105, 684.4, 2712, 13, "HTD", "H")),
		Applicant(2, "applied", Member("Ashveil-Illidan", "MAGE", 64, 681.2, 2655, 12, "D", "D")),
		Applicant(3, "applied", Member("Lumira-Area52", "PRIEST", 256, 679.9, 2490, 11, "HD", "H", "friend")),
		Applicant(4, "applied", Member("Grenn-Dalaran", "ROGUE", 260, 676.3, 2388, 12, "D", "D"),
			Member("Sable-Dalaran", "WARLOCK", 267, 678.8, 2401, 12, "D", "D", "guild")),
		Applicant(5, "applied", Member("Ironhide-Tichondrius", "WARRIOR", 73, 683.0, 2790, 14, "T", "T")),
		Applicant(6, "applied", Member("Zephra-Proudmoore", "SHAMAN", 264, 670.5, 2105, 0, "HD", "H", nil, true)),
	}
end

-- Overrides -------------------------------------------------------------------

local L = C_LFGList
function L.GetAvailableActivityGroups()
	local ids = {}
	for index = 1, #DUNGEONS do ids[index] = 100 + index end
	return ids
end
function L.GetActivityGroupInfo(groupID) return DUNGEONS[groupID - 100] and DUNGEONS[groupID - 100][1], groupID end
function L.GetAvailableActivities(_, groupID, filter)
	local index = groupID and groupID - 100
	if index and filter == Enum.LFGListFilter.PvE then
		if index == 6 then return { 1006, 1306 } end
		return { 1000 + index, 1300 + index, 1200 + index, 1100 + index }
	end
	if groupID then return { groupID + 900 } end
	local ids = {}
	for index = 1, #DUNGEONS do ids[index] = 1000 + index end
	return ids
end
function L.GetActivityInfoTable(id) return Activity(id) end
function L.GetActivityFullName(id) return Activity(id) and Activity(id).fullName or "" end
function L.GetOwnedKeystoneActivityAndGroupAndLevel() return 1002, 102, 13 end
function L.IsPlayerAuthenticatedForLFG() return true end
function L.ListingUsesEndgameEditRestrictions() return false end
function L.GetAvailableRoles() return true, false, true end

-- In game, a restricted call from an addon seems to do nothing if there was one
-- before it in the same press or release of the mouse, also one from Blizzard.
-- The test resets this for each.
-- Runs as the game, so that what one call notes down does not taint the next.
function demo.Call(code, fromGame)
	if demo.oneCall and demo.used and not fromGame then
		demo.refused = (demo.refused or 0) + 1
	else
		demo.used = true
		FLFG_SECURE(code)
	end
end
local function Call(code)
	FLFG_SECURE(("FLFG_DEMO.Call(%q, %s)"):format(code, tostring(issecure())))
end

-- The simulator refuses the real one from an addon. Another published addon
-- calls it in game, so this assumes that it works: "+13" for the own key.
function L.SetEntryTitle(activityID)
	Call(activityID == 1002 and 'LFGListFrame.EntryCreation.Name:SetText("+13")' or 'LFGListFrame.EntryCreation.Name:SetText("")')
end
function L.ClearApplicationTextFields()
	FLFG_SECURE('LFGListApplicationDialog.Description.EditBox:SetText("")')
end
function L.ClearCreationTextFields()
	FLFG_SECURE('LFGListFrame.EntryCreation.Name:SetText("") LFGListFrame.EntryCreation.Description.EditBox:SetText("")')
end

local filter
function L.GetAdvancedFilter()
	filter = filter or {
		needsTank = false, needsHealer = false, needsDamage = false, needsMyClass = false, hasTank = false, hasHealer = false,
		activities = {}, minimumRating = 0, difficultyNormal = true, difficultyHeroic = true, difficultyMythic = true,
		difficultyMythicPlus = true, generalPlaystyle1 = true, generalPlaystyle2 = true, generalPlaystyle3 = true, generalPlaystyle4 = true,
	}
	return CopyTable(filter)
end
local hookedSave = L.SaveAdvancedFilter -- with the hook of the addon, which is already loaded
function L.SaveAdvancedFilter(new) filter = CopyTable(new) end

function demo.Search()
	demo.searches = (demo.searches or 0) + 1
	C_Timer.After(0.4, function()
		demo.searched = true
		FLFG_FIRE("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	end)
end
function L.Search(...)
	demo.searchArgs = { ... }
	Call("FLFG_DEMO.Search()")
end
local function Ids()
	local ids = {}
	if demo.searched then
		for index = 1, #results do ids[index] = index end
	end
	return #ids, ids
end
L.GetSearchResults, L.GetFilteredSearchResults = Ids, Ids
function L.ClearSearchResults() demo.searched = false end
function L.ClearSearchTextFields() FLFG_SECURE('LFGListFrame.SearchPanel.SearchBox:SetText("")') end
function L.HasSearchResultInfo(id) return results[id] ~= nil end
function L.GetSearchResultInfo(id) return results[id] and CopyTable(results[id]) end
function L.GetSearchResultPlayerInfo(id, index) return results[id].members[index] end
function L.GetSearchResultMemberCounts(id)
	local counts = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0 }
	for _, member in ipairs(results[id].members) do counts[member.assignedRole] = counts[member.assignedRole] + 1 end
	counts.TANK_REMAINING, counts.HEALER_REMAINING, counts.DAMAGER_REMAINING = 1 - counts.TANK, 1 - counts.HEALER, 3 - counts.DAMAGER
	return counts
end
function L.GetSearchResultEncounterInfo() return nil end
-- Group 3: a Battle.net friend leads, one is in it without a match, and there
-- is a WoW friend who is also in the guild, a guild member and a member of a
-- community (who are matched in this order).
results[3].numBNetFriends, results[3].numCharFriends, results[3].numGuildMates = 2, 1, 2
results[3].members[2].name = "Brakka"
results[3].members[1].name = "Korrash"
results[3].members[3].name = "Vexley"
results[3].members[4].name = "Dornan"
-- Group 1 has a stranger with the name of a friend, and no friends.
results[1].members[3].name = "Ashveil"
-- Group 5 is the player's own once it is listed, led by a friend that the game does not flag.
results[5].members[2].name = "Furied"
results[5].leaderName = "Maeve-Illidan"
-- Only the leader's own field has a realm.
results[1].leaderName = "Brannoch-Illidan"
demo.results = results
function L.GetSearchResultFriends(id)
	if id == 2 then return { "Sylwen#1234" }, {}, {} end
	if id == 3 then return { "Korr#1122", "Mossy#2345" }, { "Brakka" }, { "Vexley", "Brakka" } end
	-- The game lists the player as one of the guild members in the own group.
	if id == 5 then return {}, {}, { "Furied" } end
	return {}, {}, {}
end
-- Raider.IO: Ashveil is on one realm, Brannoch and Dornan on two, Maeve on none. Notes every
-- character it does not have, like the real one.
local ON_RAIDERIO = { ["Brannoch-Illidan"] = 3011, ["Brannoch-Area52"] = 1200, ["Tindle-Stormrage"] = 1985, ["Ashveil-Dalaran"] = 2590, ["Vexley-Stormrage"] = 2222, ["Vexley-Illidan"] = 1111, ["Brakka-Area52"] = 1900, ["Dornan-Illidan"] = 2100, ["Dornan-Area52"] = 2400, ["Vexira-Zul'jin"] = 2766, ["Yselle-Stormrage"] = 2811 }
RaiderIO_MissingCharacters = {}
demo.lookups = 0
RaiderIO = {
	GetProfile = function(name, realm)
		demo.lookups = demo.lookups + 1
		local score = ON_RAIDERIO[name .. "-" .. realm]
		if not score then RaiderIO_MissingCharacters[name .. "-" .. realm] = true end
		return score and { name = name, realm = realm } or nil
	end,
	ShowProfile = function(tooltip, name, realm)
		local score = ON_RAIDERIO[name .. "-" .. realm]
		if not score then return false end
		tooltip:AddLine(" ")
		tooltip:AddDoubleLine("Raider.IO M+ Score", score, 1, 0.85, 0, 1, 0.5, 0)
		tooltip:Show()
		return true
	end,
}

-- Quick Join: group 6 (by its party) with a Battle.net friend and group 4 with a
-- guild member, neither flagged by the game, a queue for a random dungeon, and a listing that
-- the game has no data for. Empty until the test turns it on.
local SOCIAL = {
	["Party-6"] = { { "GUID-Vexira" }, { "lfglist", 98 } },
	["Party-4"] = { { "GUID-Tindle" }, { "lfglist", 4 } },
	["Party-20"] = { { "GUID-Tindle" }, { "lfg" } },
	["Party-21"] = { { "GUID-Tindle" }, { "lfglist", 99 } },
}
local PEOPLE = { [UnitGUID("player")] = { "Furied", "MONK" }, ["Player-60-0ABCDF10"] = { "Maeve", "PRIEST", "Illidan" }, ["GUID-Vexira"] = { "Vexira", "DEMONHUNTER" }, ["GUID-Tindle"] = { "Tindle", "DRUID" } }
function C_SocialQueue.GetAllGroups()
	return demo.quickJoin and { "Party-20", "Party-21", "Party-6", "Party-4" } or {}
end
function C_SocialQueue.GetGroupMembers(guid)
	local members = {}
	for index, person in ipairs(SOCIAL[guid][1]) do members[index] = { guid = person } end
	return members
end
function C_SocialQueue.GetGroupQueues(guid)
	return { { clientID = 1, eligible = true, queueData = { queueType = SOCIAL[guid][2][1], lfgListID = SOCIAL[guid][2][2] } } }
end
local GetPlayerInfo = GetPlayerInfoByGUID
function GetPlayerInfoByGUID(guid)
	local person = PEOPLE[guid]
	if person then return person[2], person[2], "Human", "Human", 2, person[1], person[3] or "" end
	return GetPlayerInfo(guid)
end
function C_BattleNet.GetAccountInfoByGUID(guid)
	return guid == "GUID-Vexira" and { accountName = "Vex", battleTag = "Vex#3344" }
		or guid == "Player-60-0ABCDF10" and { accountName = "Mae", battleTag = "Mae#5566" } or nil
end
function IsGuildMember(guid) return guid == "GUID-Tindle" end
function BNGetNumFriends() return 2, 2, 0, 0 end
function C_BattleNet.GetFriendAccountInfo(friendIndex)
	local name = friendIndex == 2 and "Ash" or "Korr"
	return { accountName = name, battleTag = name .. "#1122", gameAccountInfo = {} }
end
function C_BattleNet.GetFriendNumGameAccounts() return 1 end
function C_BattleNet.GetFriendGameAccountInfo(friendIndex)
	if friendIndex == 2 then
		return { clientProgram = BNET_CLIENT_WOW, wowProjectID = WOW_PROJECT_ID, characterName = "Ashveil", realmName = "Illidan", classFilename = "MAGE" }
	end
	return { clientProgram = BNET_CLIENT_WOW, wowProjectID = WOW_PROJECT_ID, characterName = "Korrash", realmName = "Illidan", classFilename = "EVOKER" }
end
function GetNormalizedRealmName() return "Stormrage" end
function C_Club.GetSubscribedClubs() return { { clubId = 2, name = "Guild", clubType = Enum.ClubType.Guild }, { clubId = 1, name = "Weekend Keys", clubType = Enum.ClubType.Character } } end
demo.membersReady = {}
function C_Club.AreMembersReady(clubID) return demo.membersReady[clubID] or false end
function C_Club.FocusMembers(clubID)
	C_Timer.After(0.1, function() demo.membersReady[clubID] = true FLFG_FIRE("CLUB_MEMBERS_UPDATED", clubID) end)
end
function C_Club.GetClubInfo(clubID) return { clubId = clubID, name = clubID == 1 and "Weekend Keys" or "Guild" } end
function C_Club.GetClubMembers(clubID) return demo.membersReady[clubID] and { 1, 2, 3 } or {} end
function C_Club.GetMemberInfo(clubID, id)
	if clubID == 2 then
		-- Vexley is on the player's own realm.
		return ({ { name = "Me", isSelf = true }, { name = "Vexley", classID = 4, isSelf = false }, { name = "Brakka-Area52", classID = 6, isSelf = false } })[id]
	end
	return ({ { name = "Me", isSelf = true }, { name = "Dornan-Area52", classID = 9, isSelf = false }, { name = "Ironhide-Tichondrius", classID = 1, isSelf = false } })[id]
end
function C_CreatureInfo.GetClassInfo(id) return ({ [1] = { classFile = "WARRIOR", classID = 1 }, [6] = { classFile = "DEATHKNIGHT", classID = 6 }, [4] = { classFile = "ROGUE", classID = 4 }, [9] = { classFile = "WARLOCK", classID = 9 } })[id] end

function L.GetApplications() return CopyTable(demo.applications) end
function L.GetNumApplications() return #demo.applications, #demo.applications end
function L.GetApplicationInfo(id)
	return id, tContains(demo.applications, id) and "applied" or "none", nil, 187 + id * 11, "DAMAGER"
end
function L.CancelApplication(id)
	tDeleteItem(demo.applications, id)
	FLFG_FIRE("LFG_LIST_APPLICATION_STATUS_UPDATED", id, "cancelled", "applied", "")
end
function L.IsCurrentlyApplying() return false end
function L.ApplyToGroup(id, tank, healer, damage)
	demo.applied = ("%d %s %s %s %s"):format(id, tostring(tank or false), tostring(healer or false), tostring(damage or false),
		LFGListApplicationDialog.Description.EditBox:GetText())
	tinsert(demo.applications, id)
	FLFG_FIRE("LFG_LIST_APPLICATION_STATUS_UPDATED", id, "applied", "none", "")
end
-- Healer is picked, but a warrior cannot be one
demo.roles = { false, true, true, false }
function GetLFGRoles() return unpack(demo.roles) end
function SetLFGRoles(...)
	demo.roles = { ... }
	FLFG_FIRE("LFG_ROLE_UPDATE")
end

function L.HasActiveEntryInfo() return demo.listed end
function L.GetActiveEntryInfo()
	return demo.listed and {
		activityIDs = { 1002 }, name = "+13 Murder Row, smooth run", comment = "", requiredItemLevel = 0, requiredDungeonScore = 0,
		requiredHonorLevel = 0, requiredPvpRating = 0, voiceChat = "", autoAccept = false, privateGroup = false, duration = 1700,
		isCrossFactionListing = true, generalPlaystyle = 3, playstyle = 0,
	} or nil
end
function L.IsCensoredActiveEntryUnresolved() return false end
local CreateListing = L.CreateListing -- still checks who calls it
function L.CreateListing(data)
	CreateListing(data)
	demo.created = data
	return LFGListFrame.EntryCreation.Name:GetText() ~= ""
end
function L.RemoveListing()
	demo.listed = false
	FLFG_FIRE("LFG_LIST_ACTIVE_ENTRY_UPDATE")
end
function L.RefreshApplicants() end
function L.GetApplicants()
	local ids = {}
	for _, applicant in ipairs(demo.applicants) do tinsert(ids, applicant.applicantID) end
	return ids
end
local function Find(id)
	for index, applicant in ipairs(demo.applicants) do
		if applicant.applicantID == id then return applicant, index end
	end
end
function L.GetNumApplicants() return #demo.applicants, #demo.applicants end
function L.GetNumPendingApplicantMembers() return 0 end
function L.GetNumInvitedApplicantMembers()
	local count = 0
	for _, applicant in ipairs(demo.applicants) do
		if applicant.applicationStatus == "invited" then count = count + #applicant.members end
	end
	return count
end
function L.GetApplicantInfo(id)
	local applicant = Find(id)
	if not applicant then return nil end
	return { applicantID = id, applicationStatus = applicant.applicationStatus, numMembers = #applicant.members,
		isNew = applicant.isNew, comment = "", displayOrderID = applicant.displayOrderID }
end
function L.GetApplicantMemberInfo(id, index)
	local member = Find(id).members[index]
	return member.name, member.class, SPECS[member.class][1], 90, member.itemLevel, 0,
		member.offers:find("T") ~= nil, member.offers:find("H") ~= nil, member.offers:find("D") ~= nil, member.role,
		member.relationship, member.rating, 0, "Alliance", 1, member.specID, member.isLeaver or false
end
local function Score(id, index)
	local best = Find(id).members[index].best
	return { mapScore = best * 20, bestRunLevel = best, finishedSuccess = best > 0, bestLevelIncrement = 1, mapName = "Murder Row" }
end
L.GetApplicantDungeonScoreForListing = Score
L.GetApplicantBestDungeonScore = Score
function L.GetApplicantPvpRatingInfoForListing() return nil end
function L.SetApplicantMemberRole(id, index, role)
	tinsert(demo.roleCalls, id .. ":" .. index .. ":" .. role)
	Find(id).members[index].role = role
	FLFG_FIRE("LFG_LIST_APPLICANT_UPDATED", id)
end
function L.InviteApplicant(id)
	Find(id).applicationStatus = "invited"
	tinsert(demo.invites, id)
	FLFG_FIRE("LFG_LIST_APPLICANT_UPDATED", id)
end
local function Remove(id)
	local _, index = Find(id)
	tremove(demo.applicants, index)
	FLFG_FIRE("LFG_LIST_APPLICANT_LIST_UPDATED")
end
L.DeclineApplicant, L.RemoveApplicant = Remove, Remove

function C_ChallengeMode.GetMapTable()
	local ids = {}
	for index = 1, #DUNGEONS do ids[index] = 500 + index end
	return ids
end
function C_ChallengeMode.GetMapUIInfo(id)
	local dungeon = DUNGEONS[id - 500]
	return dungeon and dungeon[1], id, 1800, dungeon and "Interface\\Icons\\" .. dungeon[3] or 0, 0, 2000 + id - 500
end
function C_ChallengeMode.GetDungeonScoreRarityColor(score)
	local r, g, b = C_Item.GetItemQualityColor(score >= 2700 and 5 or score >= 2300 and 4 or score >= 1800 and 3 or 2)
	return CreateColor(r, g, b)
end
function C_MythicPlus.GetSeasonBestForMap(id)
	return { level = DUNGEONS[id - 500][2] }, nil
end

function demo.List()
	demo.listed = true
	demo.applicants = MakeApplicants()
	FLFG_FIRE("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
	FLFG_FIRE("LFG_LIST_APPLICANT_LIST_UPDATED", true, true)
end

-- Hidden listings ------------------------------------------------------------

-- During an active key, a PvP match or a boss fight the game returns these as
-- secret values, except for the fields named here (from the 12.1.7 API documentation).
-- lockdown.mjs switches it on.
local function Lock() return C_ChatInfo.InChatMessagingLockdown() end
local function Wrap(func, never)
	return function(...)
		local info = func(...)
		if not info or not Lock() then return info end
		local out = {}
		for key, value in pairs(info) do
			out[key] = (never[key] or type(value) == "table") and value or secretwrap(value)
		end
		return out
	end
end
L.GetSearchResultInfo = Wrap(L.GetSearchResultInfo, { partyGUID = true })
L.GetSearchResultPlayerInfo = Wrap(L.GetSearchResultPlayerInfo, {})
L.GetApplicantInfo = Wrap(L.GetApplicantInfo, { applicationStatus = true, pendingApplicationStatus = true, numMembers = true })
L.GetActiveEntryInfo = Wrap(L.GetActiveEntryInfo, { activityIDs = true })
C_Club.GetMemberInfo = Wrap(C_Club.GetMemberInfo, {})
C_Club.GetClubInfo = Wrap(C_Club.GetClubInfo, {})
local clubs = C_Club.GetSubscribedClubs
C_Club.GetSubscribedClubs = function()
	local list = {}
	for i, club in ipairs(clubs()) do list[i] = Wrap(function() return club end, {})() end
	return list
end
-- The game keeps the advanced filter itself, so an addon that saves it does not taint it.
FLFG_FILTER = L.GetAdvancedFilter()
function L.GetAdvancedFilter() return CopyTable(FLFG_FILTER) end
local function Write(value)
	if type(value) ~= "table" then return type(value) == "string" and ("%q"):format(value) or tostring(value) end
	local parts = {}
	for key, item in pairs(value) do parts[#parts + 1] = "[" .. Write(key) .. "]=" .. Write(item) end
	return "{" .. table.concat(parts, ",") .. "}"
end
function L.SaveAdvancedFilter(new)
	FLFG_SECURE("FLFG_FILTER = " .. Write(new))
	hookedSave(new)
end

-- For Blizzard's own applicant list
local counts = GetGroupMemberCounts
function GetGroupMemberCounts()
	return counts() or { TANK = 1, HEALER = 0, DAMAGER = 2, NOROLE = 0 }
end
