local addonName, ns = ...

-- Reads the Group Finder API and turns it into plain tables for the panes.
-- Nothing here touches a frame.
--
-- Titles and comments are kstrings: a font string can show them, but Lua
-- cannot read them, so there is no filter on the key level in a title.
-- During an active key, a PvP match or an encounter the listing data is secret;
-- the readers then return nil and "secret" and the panes say so.

local Data = {}
ns.Data = Data

Data.ROLES = { "TANK", "HEALER", "DAMAGER" }
Data.PARTY = { TANK = 1, HEALER = 1, DAMAGER = 3 }
Data.SLOTS = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" }

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end
Data.IsSecret = IsSecret

-- True while the game hides listings from addons.
local function IsHidden()
	return C_ChatInfo.InChatMessagingLockdown() == true
end
Data.IsHidden = IsHidden

local function GetDungeonCategory()
	return GROUP_FINDER_CATEGORY_ID_DUNGEONS
end

-- The category that the split pane shows: dungeons or current raids.
local category = GROUP_FINDER_CATEGORY_ID_DUNGEONS

function Data.GetCategory()
	return category
end

function Data.SetCategory(categoryID)
	category = categoryID
end

function Data.IsRaid()
	return category == ns.Raids.CATEGORY
end

-- How many players fit in a group for an activity. 0 means no limit of its own.
function Data.GetMaxMembers(activity)
	local count = activity and activity.maxNumPlayers or 0
	return count > 0 and count or MAX_RAID_MEMBERS
end

-- Season dungeons -----------------------------------------------------------

local BEST_LIFETIME = 5 -- seconds before the best runs are read again

local seasonDungeons, bestReadAt
local byGroup = {}

-- "Temple of Sethraliss" -> "ToS", "Murder Row" -> "MR".
local function Abbreviate(name)
	local short = ""
	for word in name:gmatch("[^%s%-]+") do
		short = short .. word:sub(1, 1)
	end
	return short
end

local function FindChallengeMap(name, mapID)
	for _, challengeID in ipairs(C_ChallengeMode.GetMapTable() or {}) do
		local mapName, _, _, texture, background, instanceID = C_ChallengeMode.GetMapUIInfo(challengeID)
		if mapName and (instanceID == mapID or mapName == name) then
			return challengeID, texture, background
		end
	end
end

-- The level that counts for vault and rating planning: the best run of the
-- season, in time or not.
local function GetBestLevel(challengeID)
	local inTime, overTime = C_MythicPlus.GetSeasonBestForMap(challengeID)
	return math.max(inTime and inTime.level or 0, overTime and overTime.level or 0)
end

function Data.GetSeasonDungeons()
	if not seasonDungeons or #seasonDungeons == 0 then
		seasonDungeons, bestReadAt = {}, nil
		wipe(byGroup)
		local category = GetDungeonCategory()
		local filter = bit.bor(Enum.LFGListFilter.CurrentSeason, Enum.LFGListFilter.PvE)
		for _, groupID in ipairs(C_LFGList.GetAvailableActivityGroups(category, filter) or {}) do
			local name = C_LFGList.GetActivityGroupInfo(groupID)
			local activityID = (C_LFGList.GetAvailableActivities(category, groupID, filter) or {})[1]
			local activity = activityID and C_LFGList.GetActivityInfoTable(activityID)
			if name then
				local challengeID, texture, background = FindChallengeMap(name, activity and activity.mapID)
				local dungeon = {
					groupID = groupID,
					name = name,
					short = Abbreviate(name),
					challengeID = challengeID,
					texture = texture,
					background = background,
				}
				tinsert(seasonDungeons, dungeon)
				byGroup[groupID] = dungeon
			end
		end
	end
	if not bestReadAt or GetTime() - bestReadAt >= BEST_LIFETIME then
		bestReadAt = GetTime()
		for _, dungeon in ipairs(seasonDungeons) do
			dungeon.best = dungeon.challengeID and GetBestLevel(dungeon.challengeID) or 0
		end
	end
	return seasonDungeons
end

function Data.GetDungeon(groupID)
	if not seasonDungeons or #seasonDungeons == 0 then
		Data.GetSeasonDungeons()
	end
	return byGroup[groupID]
end

function Data.GetDungeonByChallenge(challengeID)
	for _, dungeon in ipairs(Data.GetSeasonDungeons()) do
		if dungeon.challengeID == challengeID then
			return dungeon
		end
	end
end

-- The Mythic+ activity of a season dungeon, to list a key for it.
function Data.GetKeystoneActivity(dungeon)
	if not dungeon.keystoneActivity then
		local filter = bit.bor(Enum.LFGListFilter.CurrentSeason, Enum.LFGListFilter.PvE)
		for _, activityID in ipairs(C_LFGList.GetAvailableActivities(GetDungeonCategory(), dungeon.groupID, filter) or {}) do
			local activity = C_LFGList.GetActivityInfoTable(activityID)
			if activity and activity.isMythicPlusActivity then
				dungeon.keystoneActivity = activityID
				break
			end
		end
	end
	return dungeon.keystoneActivity
end

Data.MYTHIC_PLUS = "mythicplus"
local DUNGEON_DIFFICULTIES = {
	{ key = "normal", label = PLAYER_DIFFICULTY1, field = "isNormalActivity" },
	{ key = "heroic", label = PLAYER_DIFFICULTY2, field = "isHeroicActivity" },
	{ key = "mythic", label = PLAYER_DIFFICULTY6, field = "isMythicActivity" },
}

-- The difficulties to list a season dungeon at, as { activityID, difficulty, label }.
-- Dungeons from older expansions may not have all of them.
function Data.GetDungeonChoices(dungeon)
	if not dungeon.choices then
		local byDifficulty, choices = {}, {}
		for _, activityID in ipairs(C_LFGList.GetAvailableActivities(GetDungeonCategory(), dungeon.groupID, Enum.LFGListFilter.PvE) or {}) do
			local activity = C_LFGList.GetActivityInfoTable(activityID)
			for _, difficulty in ipairs(DUNGEON_DIFFICULTIES) do
				if activity and not activity.isMythicPlusActivity and activity[difficulty.field] then
					byDifficulty[difficulty.key] = byDifficulty[difficulty.key] or activityID
				end
			end
		end
		for _, difficulty in ipairs(DUNGEON_DIFFICULTIES) do
			if byDifficulty[difficulty.key] then
				tinsert(choices, { activityID = byDifficulty[difficulty.key], difficulty = difficulty.key, label = difficulty.label })
			end
		end
		local keystone = Data.GetKeystoneActivity(dungeon)
		if keystone then
			tinsert(choices, { activityID = keystone, difficulty = Data.MYTHIC_PLUS, label = PLAYER_DIFFICULTY_MYTHIC_PLUS })
		end
		if #choices == 0 then
			return choices -- the game may not have the list yet
		end
		dungeon.choices = choices
	end
	return dungeon.choices
end

-- Search results ------------------------------------------------------------

local activities = {} -- by ID; these do not change

local function GetActivity(activityID)
	local activity = activities[activityID] or C_LFGList.GetActivityInfoTable(activityID)
	activities[activityID] = activity
	return activity
end

local function ReadMembers(resultID, numMembers)
	local members = {}
	for index = 1, numMembers do
		local info = C_LFGList.GetSearchResultPlayerInfo(resultID, index)
		if info then
			if IsSecret(info.assignedRole) then
				return nil
			end
			tinsert(members, {
				role = info.assignedRole,
				class = info.classFilename,
				className = info.className,
				spec = info.specName,
				name = info.name,
				isLeader = info.isLeader,
				isLeaver = info.isLeaver,
			})
		end
	end
	return members
end

local function ReadResult(resultID)
	local info = C_LFGList.GetSearchResultInfo(resultID)
	if not info then
		return nil
	end
	if IsSecret(info.numMembers) or IsSecret(info.activityIDs) or IsSecret(info.age) then
		return nil, "secret"
	end
	local activityID = info.activityIDs and info.activityIDs[1]
	local activity = activityID and GetActivity(activityID)
	local isRaid = activity ~= nil and activity.categoryID == ns.Raids.CATEGORY
	local members, counts, hasLeaver = {}, { TANK = 0, HEALER = 0, DAMAGER = 0 }, false
	if isRaid then
		-- Up to 40 players: only counted here, and read when they are shown.
		local numbers = C_LFGList.GetSearchResultMemberCounts(resultID)
		if numbers then
			if IsSecret(numbers.TANK) then
				return nil, "secret"
			end
			counts.TANK, counts.HEALER = numbers.TANK or 0, numbers.HEALER or 0
			counts.DAMAGER = (numbers.DAMAGER or 0) + (numbers.NOROLE or 0)
		end
	else
		members = ReadMembers(resultID, info.numMembers)
		if not members then
			return nil, "secret"
		end
		for _, member in ipairs(members) do
			if counts[member.role] then
				counts[member.role] = counts[member.role] + 1
			end
			hasLeaver = hasLeaver or member.isLeaver
		end
	end

	local _, appStatus, pendingStatus = C_LFGList.GetApplicationInfo(resultID)
	local declines = LFGListFrame.declines
	return {
		id = resultID,
		title = info.name,
		comment = info.censored and CENSORED_LFG_COMMENT or info.comment,
		leaderName = info.leaderName,
		activity = activity,
		activityName = activityID and C_LFGList.GetActivityFullName(activityID, nil, info.isWarMode) or "",
		groupID = activity and activity.groupFinderActivityGroupID,
		isRaid = isRaid,
		raidKey = isRaid and ns.Raids.GetKey(activityID, activity) or nil,
		raidChoice = isRaid and ns.Raids.GetChoice(activityID) or nil,
		difficulty = isRaid and ns.Raids.GetDifficulty(activity) or nil,
		defeated = isRaid and C_LFGList.GetSearchResultEncounterInfo(resultID) or {}, -- names of bosses
		maxMembers = Data.GetMaxMembers(activity),
		playstyle = info.generalPlaystyle,
		rating = info.leaderOverallDungeonScore or 0,
		requiredRating = info.requiredDungeonScore or 0,
		requiredItemLevel = info.requiredItemLevel or 0,
		partyGUID = info.partyGUID,
		hasSelf = info.hasSelf,
		age = info.age or 0,
		listedAt = GetTime() - (info.age or 0),
		numMembers = info.numMembers,
		members = members,
		counts = counts,
		hasLeaver = hasLeaver,
		flaggedFriends = (info.numBNetFriends or 0) + (info.numCharFriends or 0) + (info.numGuildMates or 0),
		friends = 0, -- the flagged ones, or those that Quick Join knows if that is more
		isDelisted = info.isDelisted,
		status = declines and declines[info.partyGUID] or pendingStatus or appStatus or "none",
	}
end
Data.ReadResult = ReadResult

-- Reads the players of a raid group, once the game has all of them.
function Data.LoadMembers(result)
	if result.isRaid and not result.hasMembers and not IsHidden() then
		local members = ReadMembers(result.id, result.numMembers)
		if members then
			result.members = members
			result.hasMembers = #members == result.numMembers
		end
	end
end

-- The dungeon or raid of a group or listing, for its icon.
function Data.GetPlace(group)
	if group.isRaid then
		return ns.Raids.Get(group.raidKey)
	end
	return Data.GetDungeon(group.groupID)
end

-- Reading 100 groups takes several hundred calls, too many to repeat on every
-- redraw. A group is read again when the game says that it changed.
local knownResults = {}

function Data.ForgetResult(resultID)
	knownResults[resultID] = nil
end

function Data.ForgetResults()
	wipe(knownResults)
end

local function GetResult(resultID)
	local result, problem = knownResults[resultID], nil
	if not result then
		result, problem = ReadResult(resultID)
		knownResults[resultID] = result
	end
	if result then
		result.friends = result.flaggedFriends
		result.quickJoin = nil -- people the player knows in it, by GUID
		result.isOwn = false
		result.age = GetTime() - result.listedAt
	end
	return result, problem
end

-- The game does not flag every group that has a friend. Quick Join knows more of
-- them, so this ties its groups to the search results.
local function AddQuickJoin(results)
	local groups, isNew = ns.Friends.GetQuickJoinGroups()
	local byID, byParty = {}, {}
	for _, group in ipairs(groups) do
		byID[group.id] = group
		byParty[group.partyGUID] = group
	end
	local found, unflagged = 0, 0
	for _, result in ipairs(results) do
		local group = byID[result.id] or byParty[result.partyGUID or ""]
		if group and not result.isOwn then
			found = found + 1
			unflagged = unflagged + (result.friends == 0 and group.numFriends > 0 and 1 or 0)
			result.quickJoin = group.people
			result.friends = math.max(result.friends, group.numFriends)
		end
	end
	if isNew then
		ns.Log(("Quick Join: %d premade groups, %d in the results, %d of them not flagged by the game"):format(#groups, found, unflagged))
	end
end

-- Marks the listing that the player is in.
local function MarkOwnGroup(results)
	if not C_LFGList.HasActiveEntryInfo() then
		return
	end
	local ownLeader = ns.Friends.GetOwnLeader()
	for _, result in ipairs(results) do
		if result.hasSelf or ownLeader and ns.Friends.IsSameLeader(result.leaderName, ownLeader) then
			local people, numFriends = ns.Friends.GetOwnGroup()
			result.isOwn = true
			result.quickJoin = people
			result.friends = numFriends -- the game counts the player as a guild member
			return
		end
	end
end

function Data.GetResults()
	if IsHidden() then
		return nil, "secret"
	end
	-- The state of my own applications can change without an event.
	for _, resultID in ipairs(C_LFGList.GetApplications() or {}) do
		Data.ForgetResult(resultID)
	end
	local _, ids = C_LFGList.GetFilteredSearchResults()
	local results = {}
	for _, resultID in ipairs(ids or {}) do
		local result, problem = GetResult(resultID)
		if problem then
			return nil, problem
		elseif result and (not result.activity or result.activity.categoryID == category) then
			-- Others are left from a search in another category
			tinsert(results, result)
		end
	end
	MarkOwnGroup(results)
	AddQuickJoin(results)
	return results
end

function Data.GetApplications()
	if IsHidden() then
		return nil, "secret"
	end
	local applications = {}
	for _, resultID in ipairs(C_LFGList.GetApplications() or {}) do
		local _, status, pending, duration = C_LFGList.GetApplicationInfo(resultID)
		local result, problem = ReadResult(resultID)
		if problem then
			return nil, problem
		elseif result and status ~= "none" then
			result.status = pending or status
			result.expires = GetTime() + (duration or 0)
			tinsert(applications, result)
		end
	end
	return applications
end

-- Own group -----------------------------------------------------------------

-- Party members' classes are secret in combat; the last known ones are used.
local knownClasses = {}

local function GetUnitClass(unit)
	local className, class = UnitClass(unit)
	if IsSecret(class) or IsSecret(className) then
		local known = knownClasses[unit] or {}
		return known.className, known.class
	end
	knownClasses[unit] = { className = className, class = class }
	return className, class
end
Data.GetUnitClass = GetUnitClass

local function GetUnitRole(unit)
	local role = UnitGroupRolesAssigned(unit)
	if IsSecret(role) then
		return "DAMAGER"
	elseif role and role ~= "NONE" then
		return role
	end
	if unit == "player" then
		local spec = C_SpecializationInfo.GetSpecialization()
		return spec and GetSpecializationRole(spec) or "DAMAGER"
	end
	return "DAMAGER"
end

-- The roles my class can play, and of these the ones picked, which can be none.
-- The game keeps the picked roles.
function Data.GetPickedRoles()
	local canTank, canHeal, canDamage = C_LFGList.GetAvailableRoles()
	local _, tank, healer, damage = GetLFGRoles()
	local available = { TANK = canTank, HEALER = canHeal, DAMAGER = canDamage }
	return available, { TANK = canTank and tank, HEALER = canHeal and healer, DAMAGER = canDamage and damage }
end

-- The roles to sign up with: the ones picked, or the role of my spec if there
-- are none.
function Data.GetSignUpRoles()
	local available, picked = Data.GetPickedRoles()
	if not (picked.TANK or picked.HEALER or picked.DAMAGER) then
		local spec = C_SpecializationInfo.GetSpecialization()
		local role = spec and GetSpecializationRole(spec)
		if role and available[role] then
			picked[role] = true
		end
	end
	return available, picked
end

-- The units of the player's group, with the player.
function Data.GetOwnUnits()
	local units = {}
	if IsInRaid(LE_PARTY_CATEGORY_HOME) then
		for index = 1, GetNumGroupMembers(LE_PARTY_CATEGORY_HOME) do
			tinsert(units, "raid" .. index)
		end
	else
		tinsert(units, "player")
		for index = 1, GetNumSubgroupMembers(LE_PARTY_CATEGORY_HOME) do
			tinsert(units, "party" .. index)
		end
	end
	return units
end

function Data.GetOwnMembers()
	local members = {}
	for _, unit in ipairs(Data.GetOwnUnits()) do
		if UnitExists(unit) then
			local className, class = GetUnitClass(unit)
			tinsert(members, { role = GetUnitRole(unit), class = class, className = className })
		end
	end
	return members
end

function Data.CountRoles(members)
	local counts = { TANK = 0, HEALER = 0, DAMAGER = 0 }
	for _, member in ipairs(members) do
		counts[member.role] = (counts[member.role] or 0) + 1
	end
	return counts
end

function Data.GetListing()
	if not C_LFGList.HasActiveEntryInfo() then
		return nil
	end
	local info = C_LFGList.GetActiveEntryInfo()
	if not info then
		return nil
	end
	if IsSecret(info.activityIDs) then
		return nil, "secret"
	end
	local activityID = info.activityIDs[1]
	local activity = C_LFGList.GetActivityInfoTable(activityID)
	local isRaid = activity ~= nil and activity.categoryID == ns.Raids.CATEGORY
	return {
		title = info.name,
		activityID = activityID,
		activity = activity,
		activityName = activity and activity.fullName or "",
		groupID = activity and activity.groupFinderActivityGroupID,
		isRaid = isRaid,
		raidKey = isRaid and ns.Raids.GetKey(activityID, activity) or nil,
		maxMembers = Data.GetMaxMembers(activity),
	}
end

-- Applicants ----------------------------------------------------------------

-- The role the leader picked for an applicant who offers several. Sent to the
-- game when the role icon is clicked, and again right before an invite.
local chosenRoles = {}

local function RoleKey(applicantID, memberIndex)
	return applicantID .. ":" .. memberIndex
end

function Data.ChooseRole(applicantID, memberIndex, role)
	chosenRoles[RoleKey(applicantID, memberIndex)] = role
	C_LFGList.SetApplicantMemberRole(applicantID, memberIndex, role)
end

function Data.ClearChosenRoles()
	wipe(chosenRoles)
end

local function ReadApplicantMember(applicantID, index, activityID)
	local name, class, className, _, itemLevel, _, tank, healer, damage, assignedRole, relationship,
		score, _, _, _, specID, isLeaver = C_LFGList.GetApplicantMemberInfo(applicantID, index)
	if not class or IsSecret(class) then
		return nil
	end
	local specName = specID and select(2, GetSpecializationInfoByID(specID))
	-- Of a dungeon only; a raid has no best run.
	local best = activityID and C_LFGList.GetApplicantDungeonScoreForListing(applicantID, index, activityID)
	return {
		index = index,
		name = name,
		class = class,
		className = className,
		itemLevel = math.floor(itemLevel or 0),
		offers = { TANK = tank, HEALER = healer, DAMAGER = damage },
		assignedRole = assignedRole,
		relationship = relationship, -- "friend", "guild" or nil
		rating = score or 0,
		spec = specName or className,
		isLeaver = isLeaver,
		bestRun = best and best.bestRunLevel or 0,
		bestRunTimed = best and best.finishedSuccess,
	}
end

-- The role to show: the leader's own pick, else the assigned role when it is
-- open, else another offered role that is open, else the assigned role.
local function PickRole(member, applicantID, open)
	local chosen = chosenRoles[RoleKey(applicantID, member.index)]
	if chosen and member.offers[chosen] then
		return chosen
	end
	local assigned = member.assignedRole
	if assigned and member.offers[assigned] and (open[assigned] or 0) > 0 then
		return assigned
	end
	for _, role in ipairs(Data.ROLES) do
		if member.offers[role] and (open[role] or 0) > 0 then
			return role
		end
	end
	return assigned or "DAMAGER"
end

-- Returns the applicants, best fit first, and the open spots per role after
-- the current group and everyone already invited. In a raid any role is open as
-- long as there is room.
function Data.GetApplicants(listing)
	local isRaid = listing and listing.isRaid
	local open, room = {}, math.huge
	local ownMembers = Data.GetOwnMembers()
	local own = Data.CountRoles(ownMembers)
	for _, role in ipairs(Data.ROLES) do
		open[role] = isRaid and math.huge or Data.PARTY[role] - (own[role] or 0)
	end

	if IsHidden() then
		return nil, open, "secret"
	end
	if isRaid then
		room = listing.maxMembers - #ownMembers - C_LFGList.GetNumInvitedApplicantMembers()
	end
	local applicants = {}
	for _, applicantID in ipairs(C_LFGList.GetApplicants() or {}) do
		local info = C_LFGList.GetApplicantInfo(applicantID)
		if info then
			local applicant = {
				id = applicantID,
				status = info.pendingApplicationStatus or info.applicationStatus,
				isNew = info.isNew,
				comment = info.comment,
				order = info.displayOrderID or applicantID,
				members = {},
				rating = 0,
				itemLevel = 0,
			}
			for index = 1, info.numMembers do
				local member = ReadApplicantMember(applicantID, index, not isRaid and listing and listing.activityID)
				if not member then
					return nil, open, "secret"
				end
				applicant.rating = math.max(applicant.rating, member.rating)
				applicant.itemLevel = math.max(applicant.itemLevel, member.itemLevel)
				tinsert(applicant.members, member)
			end
			if applicant.status == "invited" then
				for _, member in ipairs(applicant.members) do
					member.role = PickRole(member, applicantID, {})
					open[member.role] = open[member.role] - 1
				end
			end
			tinsert(applicants, applicant)
		end
	end

	for _, applicant in ipairs(applicants) do
		if applicant.status ~= "invited" then
			local left = CopyTable(open)
			applicant.fits = #applicant.members <= room
			for _, member in ipairs(applicant.members) do
				member.role = PickRole(member, applicant.id, left)
				left[member.role] = left[member.role] - 1
				applicant.fits = applicant.fits and left[member.role] >= 0
			end
		else
			applicant.fits = true
		end
	end

	local function Rank(applicant)
		if applicant.status == "invited" then
			return 1
		elseif applicant.status ~= "applied" then
			return 4
		end
		return applicant.fits and 2 or 3
	end
	table.sort(applicants, function(a, b)
		local rankA, rankB = Rank(a), Rank(b)
		if rankA ~= rankB then
			return rankA < rankB
		elseif isRaid and a.itemLevel ~= b.itemLevel then
			return a.itemLevel > b.itemLevel
		elseif not isRaid and a.rating ~= b.rating then
			return a.rating > b.rating
		end
		return a.id < b.id
	end)
	return applicants, open
end

function Data.InviteApplicant(applicant)
	for _, member in ipairs(applicant.members) do
		if member.role ~= member.assignedRole then
			C_LFGList.SetApplicantMemberRole(applicant.id, member.index, member.role)
		end
	end
	-- As Blizzard's button: a party of more than 5 has to become a raid first.
	local count = GetNumGroupMembers(LE_PARTY_CATEGORY_HOME) + #applicant.members + C_LFGList.GetNumInvitedApplicantMembers()
	if not IsInRaid(LE_PARTY_CATEGORY_HOME) and count > MAX_PARTY_MEMBERS + 1 then
		StaticPopup_Show("LFG_LIST_INVITING_CONVERT_TO_RAID", nil, nil, applicant.id)
	else
		C_LFGList.InviteApplicant(applicant.id)
	end
end

function Data.DismissApplicant(applicant)
	if applicant.status == "applied" then
		C_LFGList.DeclineApplicant(applicant.id)
	else
		C_LFGList.RemoveApplicant(applicant.id)
	end
end

-- Formatting ----------------------------------------------------------------

function Data.FormatAge(seconds)
	if seconds < 60 then
		return "now"
	elseif seconds < 3600 then
		return ("%dm"):format(seconds / 60)
	end
	return ("%dh"):format(seconds / 3600)
end

function Data.ColorRating(rating)
	if rating <= 0 then
		return GRAY_FONT_COLOR:WrapTextInColorCode("-")
	end
	local color = C_ChallengeMode.GetDungeonScoreRarityColor(rating) or HIGHLIGHT_FONT_COLOR
	return color:WrapTextInColorCode(BreakUpLargeNumbers(rating))
end

function Data.ClassColor(class, text)
	local color = RAID_CLASS_COLORS[class]
	return color and color:WrapTextInColorCode(text) or text
end
