local addonName, ns = ...

-- Finds the friends in a group of the search results.
--
-- The game gives the names of a group's Battle.net friends, character friends
-- and guild members as three lists, but not which member each name is. Members
-- are matched on name, realm and class. Whoever cannot be matched is named on
-- a line of its own. The lists do not cover communities, so those members are
-- looked up in the communities themselves.

local Data = ns.Data
local Friends = {}
ns.Friends = Friends

local BNET_LIFETIME = 30 -- seconds before friends are read again
local COMMUNITY_LIFETIME = 1800
local MEMBERS_PER_FRAME = 25 -- of a community

-- Colours of the names on the line of unmatched friends
local COLORS = {
	bnet = FRIENDS_BNET_NAME_COLOR,
	character = FRIENDS_BNET_NAME_COLOR,
	guild = CreateColor(0.25, 1, 0.25),
}

-- "Name-Realm" in one spelling, or nil when Lua cannot read the name. The game
-- leaves out the realm for characters of the player's own.
local function GetKey(name, realm)
	if not name or Data.IsSecret(name) or Data.IsSecret(realm) or name == "" or name:find("|K", 1, true) then
		return nil
	end
	local short, suffix = name:match("^([^%-]+)%-(.+)$")
	realm = suffix or realm
	if not realm or realm == "" then
		realm = GetNormalizedRealmName() or ""
	end
	return (short or name) .. "-" .. realm:gsub("[%s%-]", "")
end

local function IsSameClass(member, class)
	return not class or class == member.class
end

-- Battle.net ----------------------------------------------------------------

local bnetCharacters, bnetReadAt

-- Online characters of Battle.net friends, by name and realm.
local function GetBNetCharacters()
	if bnetCharacters and GetTime() - bnetReadAt < BNET_LIFETIME then
		return bnetCharacters
	end
	bnetCharacters, bnetReadAt = {}, GetTime()
	local _, online = BNGetNumFriends()
	for friendIndex = 1, online or 0 do
		local account = C_BattleNet.GetFriendAccountInfo(friendIndex)
		for accountIndex = 1, account and C_BattleNet.GetFriendNumGameAccounts(friendIndex) or 0 do
			local game = C_BattleNet.GetFriendGameAccountInfo(friendIndex, accountIndex)
			if game and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID then
				-- Without a realm it is not certain who this is.
				local key = game.realmName and game.realmName ~= "" and GetKey(game.characterName, game.realmName)
				if key then
					bnetCharacters[key] = { name = account.accountName, tag = account.battleTag, class = game.classFilename }
				end
			end
		end
	end
	return bnetCharacters
end

-- Communities ---------------------------------------------------------------

local communityMembers, communitiesReadAt = {}, nil
local readNumber = 0
local requested = {} -- communities whose member list was asked for

-- Adds some of a community's members, those from position first on.
local function ReadMembers(club, first, members)
	for index = first, math.min(first + MEMBERS_PER_FRAME - 1, #club.memberIDs) do
		local info = C_Club.GetMemberInfo(club.clubId, club.memberIDs[index])
		local key = info and not info.isSelf and GetKey(info.name)
		if key and not members[key] then
			local class = info.classID and C_CreatureInfo.GetClassInfo(info.classID)
			members[key] = { class = class and class.classFile }
		end
	end
end

-- Members of the player's character communities, by name and realm. Reads a
-- few members per frame, because a community can have a thousand. The last
-- complete list is used until then. The game loads a member list on request.
local function GetCommunityMembers()
	if communitiesReadAt and GetTime() - communitiesReadAt < COMMUNITY_LIFETIME then
		return communityMembers
	end
	communitiesReadAt = GetTime()
	local clubs, members = {}, {}
	for _, club in ipairs(C_Club.GetSubscribedClubs() or {}) do
		if club.clubType == Enum.ClubType.Character then
			tinsert(clubs, club)
			if not C_Club.AreMembersReady(club.clubId) then
				requested[club.clubId] = true
				C_Club.FocusMembers(club.clubId)
			end
		end
	end
	readNumber = readNumber + 1
	local number = readNumber
	local club, first
	local function ReadNext()
		if number ~= readNumber then
			return -- a newer read has started
		end
		if not club or first > #club.memberIDs then
			club, first = table.remove(clubs), 1
			if club then
				club.memberIDs = C_Club.GetClubMembers(club.clubId) or {}
			end
		end
		if club then
			ReadMembers(club, first, members)
			first = first + MEMBERS_PER_FRAME
			C_Timer.After(0, ReadNext)
		else
			communityMembers = members
			ns.Refresh()
		end
	end
	if #clubs > 0 then
		C_Timer.After(0, ReadNext)
	end
	return communityMembers
end

-- Starts reading the communities, so that they are there when a group is
-- expanded.
function Friends.Prepare()
	GetCommunityMembers()
end

-- Matching ------------------------------------------------------------------

function Friends.GetName(result, member)
	return member.name or (member.isLeader and result.leaderName) or nil
end

local function GetLists(result)
	local bnet, character, guild = C_LFGList.GetSearchResultFriends(result.id)
	return { bnet = bnet or {}, character = character or {}, guild = guild or {} }
end

local function GetKeys(names)
	local keys = {}
	for _, name in ipairs(names) do
		local key = GetKey(name)
		if key then
			keys[key] = true
		end
	end
	return keys
end

-- The first match counts: Battle.net, character friend, guild, community. Only a
-- Battle.net friend has a tooltip, with the account's name.
local function Match(member, key, lists, keys)
	local friend = #lists.bnet > 0 and GetBNetCharacters()[key]
	if friend and IsSameClass(member, friend.class) then
		return { kind = "bnet", tooltip = friend.name, tag = friend.tag }
	elseif keys.character[key] then
		return { kind = "character" }
	elseif keys.guild[key] then
		return { kind = "guild" }
	end
	friend = GetCommunityMembers()[key]
	if friend and IsSameClass(member, friend.class) then
		return { kind = "community" }
	end
end

-- Sets member.friend for the friends among a result's members, and
-- result.otherFriends to the coloured names of those without a match, or nil.
function Friends.Read(result)
	local lists = GetLists(result)
	local keys = { character = GetKeys(lists.character), guild = GetKeys(lists.guild) }
	local matchedKeys, matchedAccounts, numAccounts = {}, {}, 0
	for _, member in ipairs(result.members) do
		local key = GetKey(Friends.GetName(result, member))
		member.friend = key and Match(member, key, lists, keys)
		if member.friend then
			matchedKeys[key] = true
			if member.friend.kind == "bnet" then
				numAccounts = numAccounts + 1
				matchedAccounts[member.friend.tooltip or ""] = true
				matchedAccounts[member.friend.tag or ""] = true
			end
		end
	end

	local others = {}
	for _, kind in ipairs({ "bnet", "character", "guild" }) do
		-- The game may write a Battle.net name in a way that is not recognised
		-- here, so also go by the number of them.
		if kind ~= "bnet" or numAccounts < #lists.bnet then
			for _, name in ipairs(lists[kind]) do
				local key = GetKey(name)
				if not (key and matchedKeys[key]) and not matchedAccounts[name] then
					tinsert(others, COLORS[kind]:WrapTextInColorCode(name))
				end
			end
		end
	end
	result.otherFriends = #others > 0 and table.concat(others, ", ") or nil
end

-- The same for an applicant. Here the game does say who is a friend or a guild
-- member, but not whether the friend is a Battle.net friend.
function Friends.GetApplicantFriend(member)
	local key = GetKey(member.name)
	local friend = key and GetBNetCharacters()[key]
	if friend and IsSameClass(member, friend.class) then
		return { kind = "bnet", tooltip = friend.name }
	elseif member.relationship == "friend" then
		return { kind = "character" }
	elseif member.relationship == "guild" then
		return { kind = "guild" }
	end
	friend = key and GetCommunityMembers()[key]
	if friend and IsSameClass(member, friend.class) then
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
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("CLUB_MEMBERS_UPDATED")
eventFrame:SetScript("OnEvent", function(_, _, clubID)
	if requested[clubID] then
		requested[clubID] = nil
		communitiesReadAt = nil
		if ns.IsSplitActive() then
			Friends.Prepare() -- redraws when it is done
		end
	end
end)
