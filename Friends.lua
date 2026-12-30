local addonName, ns = ...

-- Finds the friends in a group of the search results.
--
-- The game gives the names of a group's Battle.net friends, character friends
-- and guild members as three lists, but not which member each name is. The
-- names mostly come without a realm. So in a group with friends the name alone
-- counts, unless two members share it. Whoever cannot be matched is named on a
-- line of its own. The lists do not cover communities, so those members are
-- looked up in the communities themselves, by name and class.
--
-- Quick Join says exactly who the player knows in a group, by GUID. It is used
-- first where it has the group, also when the game did not flag the group.

local Data = ns.Data
local Friends = {}
ns.Friends = Friends

local BNET_LIFETIME = 30 -- seconds before friends are read again
local QUICK_JOIN_LIFETIME = 10 -- names can arrive late, without an event
local BNET_DELAY = 1 -- seconds from a change to a Battle.net friend until they are read again
local BNET_RESULTS_INTERVAL = 5 -- at least this long between reading all groups again for that
local NAME_RETRY_DELAY = 1 -- seconds before missing names are read again
local MAX_NAME_RETRIES = 5 -- each time the split pane opens
local COMMUNITY_TIMEOUT = 10 -- seconds to wait for a member list
local MEMBERS_PER_FRAME = 25 -- of a community

-- Colours of the names on the line of unmatched friends
local COLORS = {
	bnet = FRIENDS_BNET_NAME_COLOR,
	character = FRIENDS_BNET_NAME_COLOR,
	guild = CreateColor(0.25, 1, 0.25),
	community = CreateColor(1, 0.82, 0),
}

-- The name without its realm, and "Name-Realm" in one spelling if the realm is
-- known. Nothing when Lua cannot read the name.
local function Split(name, realm)
	if not name or Data.IsSecret(name) or Data.IsSecret(realm) or name == "" or name:find("|K", 1, true) then
		return nil
	end
	local short, suffix = name:match("^([^%-]+)%-(.+)$")
	short, realm = short or name, suffix or realm
	if realm and realm ~= "" then
		return short, short .. "-" .. realm:gsub("[%s%-]", "")
	end
	return short
end

-- Characters are kept as short name -> list of { full, class, ... }.
local function Add(characters, short, character)
	characters[short] = characters[short] or {}
	tinsert(characters[short], character)
end

-- The character with this name, one of the same class first. With exact, the
-- realm must be known and fit as well.
local function Find(characters, short, full, class, exact)
	local found
	for _, character in ipairs(characters[short] or {}) do
		if not exact or full and character.full == full then
			if character.class == class then
				return character
			end
			found = found or character
		end
	end
	return found
end

-- Battle.net ----------------------------------------------------------------

local bnetCharacters, bnetReadAt

-- The list starts with all favorites, also those who are offline. After them come
-- the others who are online, and then the rest.
local function GetLastOnlineIndex()
	local _, online, favorites, onlineFavorites = BNGetNumFriends()
	return (favorites or 0) + (online or 0) - (onlineFavorites or 0)
end

-- Online characters of Battle.net friends, by name.
local function GetBNetCharacters()
	if bnetCharacters and GetTime() - bnetReadAt < BNET_LIFETIME then
		return bnetCharacters
	end
	bnetCharacters, bnetReadAt = {}, GetTime()
	for friendIndex = 1, GetLastOnlineIndex() do
		local account = C_BattleNet.GetFriendAccountInfo(friendIndex)
		for accountIndex = 1, account and C_BattleNet.GetFriendNumGameAccounts(friendIndex) or 0 do
			local game = C_BattleNet.GetFriendGameAccountInfo(friendIndex, accountIndex)
			if game and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID then
				local short, full = Split(game.characterName, game.realmName)
				if short then
					Add(bnetCharacters, short, { full = full, name = account.accountName, account = account.accountName, tag = account.battleTag, class = game.classFilename })
				end
			end
		end
	end
	return bnetCharacters
end

-- Quick Join ----------------------------------------------------------------

local quickJoinGroups, quickJoinReadAt
local nameRetries, isRetryWaiting = 0, false

-- How the player knows someone, in the order of Blizzard's Quick Join list. The
-- kind is nil for a stranger.
local function ReadPerson(guid, clubID)
	local _, class, _, _, _, name, realm = GetPlayerInfoByGUID(guid)
	-- No realm means the player's own.
	local short, full = Split(name, realm ~= "" and realm or GetNormalizedRealmName())
	local person = { short = short, full = full, class = class, name = name }
	local account = C_BattleNet.GetAccountInfoByGUID(guid)
	if account then
		person.kind, person.name, person.tag = "bnet", account.accountName or name, account.battleTag
		person.account = account.accountName
	elseif C_FriendList.IsFriend(guid) then
		person.kind = "character"
	elseif IsGuildMember(guid) then
		person.kind = "guild"
	elseif clubID then
		person.kind, person.clubID = "community", clubID
	end
	return person
end

function Friends.ForgetQuickJoin()
	quickJoinGroups = nil
end

-- The game looks up a player it has not seen yet when asked for the name, and
-- has no event for the answer. So this reads them again a little later.
local function RetryNames()
	if isRetryWaiting or nameRetries >= MAX_NAME_RETRIES then
		return
	end
	nameRetries, isRetryWaiting = nameRetries + 1, true
	C_Timer.After(NAME_RETRY_DELAY, function()
		isRetryWaiting = false
		if ns.IsSplitActive() then
			Friends.ForgetQuickJoin()
			ns.Refresh()
		end
	end)
end

-- The premade groups in Quick Join, joinable or not, as { id, partyGUID, people, numFriends }, and
-- whether they were read just now. Community members do not count as friends.
function Friends.GetQuickJoinGroups()
	if quickJoinGroups and GetTime() - quickJoinReadAt < QUICK_JOIN_LIFETIME then
		return quickJoinGroups, false
	end
	quickJoinGroups, quickJoinReadAt = {}, GetTime()
	for _, partyGUID in ipairs(C_SocialQueue.GetAllGroups(true) or {}) do
		local id
		for _, entry in ipairs(C_SocialQueue.GetGroupQueues(partyGUID) or {}) do
			if entry.queueData.queueType == "lfglist" then
				id = id or entry.queueData.lfgListID
			end
		end
		if id then
			local group = { id = id, partyGUID = partyGUID, people = {}, numFriends = 0 }
			for _, member in ipairs(C_SocialQueue.GetGroupMembers(partyGUID) or {}) do
				local person = member.guid ~= UnitGUID("player") and ReadPerson(member.guid, member.clubId)
				if person and person.kind then
					if not person.name or person.name == "" then
						RetryNames()
					end
					tinsert(group.people, person)
					group.numFriends = group.numFriends + (person.kind ~= "community" and 1 or 0)
				end
			end
			tinsert(quickJoinGroups, group)
		end
	end
	return quickJoinGroups, true
end

-- Friend and guild lists ----------------------------------------------------

-- Notes what the game knows before and after Blizzard's own window opens.
local watched = {}
local function WatchBlizzardList()
	for _, frame in ipairs({ FriendsFrame or false, SocialUIFrame or false }) do
		if frame and not watched[frame] then
			watched[frame] = true
			frame:HookScript("OnShow", function()
				Friends.LogState("Blizzard's list opened")
				C_Timer.After(1, function() Friends.LogState("1 second after that") end)
			end)
		end
	end
end

local isGuildAsked = false

-- The game only sends the character friends and the guild roster when asked, as
-- Blizzard's friends list does when it opens. Until then it does not know every
-- friend in a group. Called each time the split pane opens.
function Friends.Request()
	nameRetries = 0
	if C_FriendList.IsLegacyFriendSystemEnabled() then
		C_FriendList.ShowFriends()
	end
	if IsInGuild() then
		isGuildAsked = true
		C_GuildInfo.GuildRoster()
	end
	ns.Log("asked for the friend and guild lists")
	WatchBlizzardList()
	Friends.LogState("split pane opened")
	C_Timer.After(3, function() Friends.LogState("3 seconds after that") end)
end

-- Reads everything again that depends on who is a friend.
local function OnListsChanged(event)
	bnetCharacters = nil
	Friends.ForgetQuickJoin()
	Data.ForgetResults()
	if ns.IsSplitActive() then
		ns.Log("friends are read again after " .. event)
		ns.Refresh()
	end
end

-- The game sends Battle.net friends bit by bit, after login most of all, and
-- which groups have one can change with it. The event comes often, so this waits
-- a little, and reads all groups again less often than the friends.
local isBNetWaiting, areResultsOld, resultsForgottenAt = false, false, 0

local function OnBNetChanged()
	areResultsOld = true
	if not ns.IsSplitActive() then
		areResultsOld, bnetCharacters = false, nil
		Data.ForgetResults()
		return
	end
	if isBNetWaiting then
		return
	end
	isBNetWaiting = true
	C_Timer.After(BNET_DELAY, function()
		isBNetWaiting, bnetCharacters = false, nil
		Friends.ForgetQuickJoin()
		if GetTime() - resultsForgottenAt >= BNET_RESULTS_INTERVAL then
			areResultsOld, resultsForgottenAt = false, GetTime()
			Data.ForgetResults()
			Friends.LogState("Battle.net friends changed")
		end
		if ns.IsSplitActive() then
			ns.Refresh()
		end
		if areResultsOld then
			OnBNetChanged()
		end
	end)
end

-- With /flfg debug on: how much the game knows of the friends now. Only numbers.
function Friends.LogState(reason)
	if not (ns.db and ns.db.debug) then
		return
	end
	local total, online, favorites, onlineFavorites = BNGetNumFriends()
	local unnamed, untagged, inWoW, noCharacter = 0, 0, 0, 0
	for friendIndex = 1, total or 0 do
		local account = C_BattleNet.GetFriendAccountInfo(friendIndex)
		unnamed = unnamed + ((not account or (account.accountName or "") == "") and 1 or 0)
		untagged = untagged + ((not account or (account.battleTag or "") == "") and 1 or 0)
		for accountIndex = 1, C_BattleNet.GetFriendNumGameAccounts(friendIndex) or 0 do
			local game = C_BattleNet.GetFriendGameAccountInfo(friendIndex, accountIndex)
			if game and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID then
				inWoW = inWoW + 1
				noCharacter = noCharacter + (Split(game.characterName) and 0 or 1)
			end
		end
	end
	local groups, bnet, character, guild = 0, 0, 0, 0
	if not Data.IsHidden() then
		for _, resultID in ipairs(select(2, C_LFGList.GetFilteredSearchResults()) or {}) do
			local info = C_LFGList.GetSearchResultInfo(resultID)
			if info and not Data.IsSecret(info.numBNetFriends) then
				groups = groups + 1
				bnet, character, guild = bnet + (info.numBNetFriends or 0), character + (info.numCharFriends or 0), guild + (info.numGuildMates or 0)
			end
		end
	end
	ns.Log(("friends, %s: Battle.net %d, online %d, favorites %d, of them online %d; without a name %d, without a tag %d; in WoW %d, of them without a character %d; WoW friends %d; %d groups with %d Battle.net friends, %d WoW friends, %d guild members"):format(
		reason, total or 0, online or 0, favorites or 0, onlineFavorites or 0, unnamed, untagged, inWoW, noCharacter,
		C_FriendList.GetNumFriends() or 0, groups, bnet, character, guild))
end

-- Own group -----------------------------------------------------------------

-- The members of the player's own group by GUID, in the same form, and the
-- number of friends. The game does not flag friends in the own listing.
function Friends.GetOwnGroup()
	local people, numFriends = {}, 0
	for _, unit in ipairs(Data.GetOwnUnits()) do
		local guid = UnitGUID(unit)
		if guid and not Data.IsSecret(guid) then
			local person = ReadPerson(guid)
			if guid == UnitGUID("player") then
				person.kind = "self"
			elseif person.kind then
				numFriends = numFriends + 1
			end
			tinsert(people, person)
		end
	end
	return people, numFriends
end

-- "Name-Realm" of the leader of the player's group, or nil.
function Friends.GetOwnLeader()
	for _, unit in ipairs(Data.GetOwnUnits()) do
		if not IsInGroup(LE_PARTY_CATEGORY_HOME) or UnitIsGroupLeader(unit, LE_PARTY_CATEGORY_HOME) then
			local guid = UnitGUID(unit)
			return guid and not Data.IsSecret(guid) and ReadPerson(guid).full or nil
		end
	end
end

-- Whether a listing's leader is that player.
function Friends.IsSameLeader(leaderName, ownLeader)
	local short, full = Split(leaderName, GetNormalizedRealmName())
	return short ~= nil and full == ownLeader
end

-- Guild and communities -----------------------------------------------------

-- The guild is a community to the game as well. Its members are only used for
-- their realm: the game itself says who in a group is in the guild.
local guildID
local communityMembers = {} -- by community ID, then by name
local queue -- communities still to read in this session
local isStalled = false -- the game hid the communities before all were read
local waitingFor -- community whose member list was asked for

-- Reads a few members per frame, because a community can have a thousand.
local function ReadMembers(clubID)
	local members = {}
	communityMembers[clubID] = members
	local memberIDs, first = C_Club.GetClubMembers(clubID) or {}, 1
	local function ReadSome()
		if Data.IsHidden() then
			-- Read again from the start once the game shows it
			communityMembers[clubID] = nil
			tinsert(queue, clubID)
			isStalled = true
			return
		end
		for index = first, math.min(first + MEMBERS_PER_FRAME - 1, #memberIDs) do
			local info = C_Club.GetMemberInfo(clubID, memberIDs[index])
			if info and not info.isSelf then
				-- The game leaves out the realm for characters of the player's own.
				local short, full = Split(info.name)
				local class = info.classID and C_CreatureInfo.GetClassInfo(info.classID)
				if short and class then
					full = full or select(2, Split(short, GetNormalizedRealmName()))
					Add(members, short, { full = full, class = class.classFile })
				end
			end
		end
		first = first + MEMBERS_PER_FRAME
		if first <= #memberIDs then
			C_Timer.After(0, function() ns.Measure(ReadSome) end)
		else
			ns.Log(("read a community of %d members"):format(#memberIDs))
			ns.Refresh()
			Friends.ReadNextCommunity()
		end
	end
	ReadSome()
end

-- One community at a time, each once per session. The game loads a member list
-- on request, which is a lot of data for a large community.
function Friends.ReadNextCommunity()
	if Data.IsHidden() then
		isStalled = true
		return
	end
	local clubID = table.remove(queue)
	if not clubID then
		return
	end
	if C_Club.AreMembersReady(clubID) then
		ReadMembers(clubID)
		return
	end
	waitingFor = clubID
	ns.Log("asked for the members of a community")
	C_Club.FocusMembers(clubID)
	C_Timer.After(COMMUNITY_TIMEOUT, function()
		if waitingFor == clubID then
			waitingFor = nil
			Friends.ReadNextCommunity()
		end
	end)
end

-- Starts reading the player's guild and character communities, so that they are there
-- when a group is expanded. Waits while the game hides them, and goes on at the
-- next call.
function Friends.Prepare()
	if Data.IsHidden() then
		return
	end
	if queue then
		if isStalled then
			isStalled = false
			Friends.ReadNextCommunity()
		end
		return
	end
	queue = {}
	for _, club in ipairs(C_Club.GetSubscribedClubs() or {}) do
		if club.clubType == Enum.ClubType.Character then
			tinsert(queue, club.clubId)
		elseif club.clubType == Enum.ClubType.Guild then
			guildID = club.clubId
		end
	end
	if guildID then
		tinsert(queue, guildID) -- the last one is read first
	end
	Friends.ReadNextCommunity()
end

-- Matching ------------------------------------------------------------------

function Friends.GetName(result, member)
	return member.name or (member.isLeader and result.leaderName) or nil
end

local function GetLists(result)
	local bnet, character, guild = C_LFGList.GetSearchResultFriends(result.id)
	return { bnet = bnet or {}, character = character or {}, guild = guild or {} }
end

-- The names of a list, in the same form as characters.
local function GetCharacters(names)
	local characters = {}
	for _, name in ipairs(names) do
		local short, full = Split(name)
		if short then
			Add(characters, short, { full = full })
		end
	end
	return characters
end

local function GetClubName(clubID)
	local club = C_Club.GetClubInfo(clubID)
	return club and club.name or nil
end

-- The names of the communities that a player is in, or nil if none. Name and
-- class must fit, and the realm if it is known: the game does not say which
-- groups have community members, so any stranger is compared.
local function GetCommunities(short, full, class)
	local names
	for clubID, members in pairs(communityMembers) do
		for _, character in ipairs(clubID ~= guildID and members[short] or {}) do
			if character.class == class and (not full or character.full == full) then
				names = names or {}
				tinsert(names, GetClubName(clubID) or "Community")
				break
			end
		end
	end
	if names then
		table.sort(names)
		return table.concat(names, ", ")
	end
end

-- How the player knows a friend, in the colour of the icon, or nil: the
-- BattleTag, or the names of the communities.
function Friends.GetDescription(friend)
	local text
	if friend.kind == "bnet" then
		text = friend.tag or friend.tooltip
	elseif friend.kind == "character" then
		text = "WoW friend"
	elseif friend.kind == "guild" then
		text = "Guildmate"
	elseif friend.kind == "community" then
		text = friend.community
	end
	return text and COLORS[friend.kind]:WrapTextInColorCode(text)
end

-- "Name-Realm" of a guild or else a community member with this name and class.
-- Nothing if there are several, on different realms.
local function FindFullName(short, class, isInGuild)
	local found
	for clubID, members in pairs(communityMembers) do
		if (clubID == guildID) == isInGuild then
			for _, character in ipairs(members[short] or {}) do
				if character.class == class and character.full ~= found then
					if found then
						return nil
					end
					found = character.full
				end
			end
		end
	end
	return found
end

-- Sets member.friend for the friends among a result's members, and
-- result.otherFriends to the coloured names of those without a match, or nil.
-- A Battle.net friend has the account's name to whisper to in friend.account.
-- Also sets member.fullName, "Name-Realm", where a friend's realm is known.
-- The first match counts: Battle.net, character friend, guild, community. Only
-- a Battle.net friend has a tooltip, with the account's name.
function Friends.Read(result)
	Data.LoadMembers(result)
	-- Only groups that the game says have friends are searched for them. The own
	-- group is read from the party, and the game's list of guild members in it has
	-- the player too.
	local lists = result.flaggedFriends > 0 and not result.isOwn and GetLists(result) or { bnet = {}, character = {}, guild = {} }
	local bnet = #lists.bnet > 0 and GetBNetCharacters() or {}
	local character, guild = GetCharacters(lists.character), GetCharacters(lists.guild)

	local people, numAccountsKnown = {}, 0
	for _, person in ipairs(result.quickJoin or {}) do
		if person.short then
			Add(people, person.short, person)
		end
		numAccountsKnown = numAccountsKnown + (person.kind == "bnet" and 1 or 0)
	end

	local timesUsed = {}
	for _, member in ipairs(result.members) do
		local short = Split(Friends.GetName(result, member))
		if short then
			timesUsed[short] = (timesUsed[short] or 0) + 1
		end
	end

	local matchedNames, matchedAccounts, numAccounts = {}, {}, 0
	for _, member in ipairs(result.members) do
		member.friend, member.fullName = nil, nil
		local short, full = Split(Friends.GetName(result, member))
		if short then
			local exact = timesUsed[short] > 1
			local person = Find(people, short, full, member.class, exact)
			local account = not person and Find(bnet, short, full, member.class, exact)
			if person and not person.kind then
				-- A stranger in the own group, unless a community has them
				member.fullName = person.full
				local community = GetCommunities(short, person.full, member.class)
				member.friend = community and { kind = "community", community = community }
			elseif person and person.kind == "self" then
				member.fullName = person.full
				member.friend = { kind = "self", tooltip = "You" }
			elseif person then
				person.isMatched = true
				member.fullName = person.full
				member.friend = { kind = person.kind, tag = person.tag, account = person.account, tooltip = person.kind == "bnet" and person.name or nil,
					community = person.clubID and GetClubName(person.clubID) }
				if person.kind == "bnet" then
					numAccounts = numAccounts + 1
					matchedAccounts[person.name or ""] = true
					matchedAccounts[person.tag or ""] = true
				end
			elseif account then
				member.friend = { kind = "bnet", tooltip = account.name, tag = account.tag, account = account.account }
				member.fullName = account.full
				numAccounts = numAccounts + 1
				matchedAccounts[account.name or ""] = true
				matchedAccounts[account.tag or ""] = true
			elseif Find(character, short, full, nil, exact) then
				member.friend = { kind = "character" }
			elseif Find(guild, short, full, nil, exact) then
				member.friend = { kind = "guild" }
			else
				local community = GetCommunities(short, full, member.class)
				member.friend = community and { kind = "community", community = community }
			end
			if member.friend and not member.fullName then
				local listed = Find(character, short, full, nil, exact) or Find(guild, short, full, nil, exact)
				local isInGuild = member.friend.kind == "guild" or guild[short] ~= nil
				member.fullName = full or listed and listed.full
					or isInGuild and FindFullName(short, member.class, true)
					or FindFullName(short, member.class, false)
			end
			if member.friend and member.friend.kind ~= "community" and member.friend.kind ~= "self" then
				matchedNames[short] = true
			end
		end
	end

	local others = {}
	for _, kind in ipairs({ "bnet", "character", "guild" }) do
		-- The game may write a Battle.net name in a way that is not recognised
		-- here, so also go by the number of them.
		if kind ~= "bnet" or numAccounts < #lists.bnet then
			for _, name in ipairs(lists[kind]) do
				local short = Split(name)
				if not (short and matchedNames[short]) and not matchedAccounts[name] then
					tinsert(others, COLORS[kind]:WrapTextInColorCode(name))
				end
			end
		end
	end
	-- Whom only Quick Join knows, and who could not be matched either.
	for _, person in ipairs(result.quickJoin or {}) do
		local isListed
		if person.kind == "bnet" then
			isListed = #lists.bnet >= numAccountsKnown
		else
			isListed = person.short and (character[person.short] or guild[person.short])
		end
		if COLORS[person.kind or ""] and not person.isMatched and not isListed and person.name then
			tinsert(others, COLORS[person.kind]:WrapTextInColorCode(person.name))
		end
		person.isMatched = nil
	end
	result.otherFriends = #others > 0 and table.concat(others, ", ") or nil
end

-- The names of all friends in a group that was read, for raids, where the players
-- have no line of their own. Community members are not among them. Nil if none.
function Friends.GetNames(result)
	local names = {}
	for _, member in ipairs(result.members) do
		local friend = member.friend
		if friend and COLORS[friend.kind] and friend.kind ~= "community" then
			local name = Friends.GetName(result, member)
			tinsert(names, COLORS[friend.kind]:WrapTextInColorCode(friend.tag and name .. " (" .. friend.tag .. ")" or name))
		end
	end
	if result.otherFriends then
		tinsert(names, result.otherFriends)
	end
	return #names > 0 and table.concat(names, ", ") or nil
end

-- The same for an applicant. Here the game does say who is a friend or a guild
-- member, but not whether the friend is a Battle.net friend.
function Friends.GetApplicantFriend(member)
	local short, full = Split(member.name)
	local account = short and Find(GetBNetCharacters(), short, full, member.class, member.relationship ~= "friend")
	if account then
		return { kind = "bnet", tooltip = account.name }
	elseif member.relationship == "friend" then
		return { kind = "character" }
	elseif member.relationship == "guild" then
		return { kind = "guild" }
	elseif short and GetCommunities(short, full, member.class) then
		return { kind = "community" }
	end
end

-- With /flfg debug on: the names of a group exactly as the game returns them.
-- Escape codes are shown as text, so a protected name shows as "|Kq1|k".
function Friends.PrintNames(result)
	if not (ns.db and ns.db.debug) then
		return
	end
	local function Quote(name)
		if name == nil then
			return "none"
		elseif Data.IsSecret(name) then
			return "secret"
		end
		return '"' .. name:gsub("|", "||") .. '"'
	end
	local function QuoteAll(names)
		local quoted = {}
		for index, name in ipairs(names) do
			quoted[index] = Quote(name)
		end
		return #quoted > 0 and table.concat(quoted, ", ") or "none"
	end
	ns.Debug("leader:", Quote(result.leaderName))
	for index, member in ipairs(result.members) do
		ns.Debug(("member %d (%s):"):format(index, member.class or "?"), Quote(member.name),
			member.friend and "matched as " .. member.friend.kind or "")
	end
	local lists = GetLists(result)
	ns.Debug("Battle.net friends:", QuoteAll(lists.bnet))
	ns.Debug("character friends:", QuoteAll(lists.character))
	ns.Debug("guild members:", QuoteAll(lists.guild))
	for _, person in ipairs(result.quickJoin or {}) do
		ns.Debug(result.isOwn and "own group:" or "Quick Join knows:", Quote(person.full or person.short), "as", person.kind or "no friend")
	end
end

local eventFrame = CreateFrame("Frame")
for _, event in ipairs({ "CLUB_MEMBERS_UPDATED", "FRIENDLIST_UPDATE", "GUILD_ROSTER_UPDATE",
	"BN_FRIEND_INFO_CHANGED", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_CONNECTED" }) do
	eventFrame:RegisterEvent(event)
end
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "CLUB_MEMBERS_UPDATED" then
		local clubID = ...
		if clubID == waitingFor then
			waitingFor = nil
			ReadMembers(clubID)
		end
	elseif event == "FRIENDLIST_UPDATE" then
		OnListsChanged(event)
	elseif event == "GUILD_ROSTER_UPDATE" then
		-- Comes often in a large guild, so only the first answer counts.
		local canRequest = ...
		if isGuildAsked and canRequest then
			C_GuildInfo.GuildRoster() -- the game wants to be asked again
		elseif isGuildAsked then
			isGuildAsked = false
			OnListsChanged(event)
		end
	else
		OnBNetChanged()
	end
end)
