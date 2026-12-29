local addonName, ns = ...

-- Keystones of the party, through LibKeystone (by the BigWigs team). The
-- library asks the party over the hidden addon channel; everyone whose addons
-- include it answers (BigWigs, this addon and others). It is packaged with
-- this addon, but a copy loaded by another addon works as well.

local Data = ns.Data
local Keys = {}
ns.Keys = Keys

local lib
local known = {} -- by name, with the realm if it is not mine

local function OnKey(level, challengeID, rating, name, channel)
	if channel == "PARTY" then
		known[name] = { level = level, challengeID = challengeID, rating = rating }
		if ns.IsSplitActive() then
			ns.Refresh()
		end
	end
end

-- Asks the party for their keys. The library limits this to once in 3 seconds.
function Keys.Request()
	if lib and IsInGroup(LE_PARTY_CATEGORY_HOME) then
		lib.Request("PARTY")
	end
end

-- Names can be secret in combat; the last known one is used.
local memberNames = {}

local function GetMemberName(unit)
	local name, realm = UnitNameUnmodified(unit)
	if not Data.IsSecret(name) and not Data.IsSecret(realm) then
		memberNames[unit] = name and realm and realm ~= "" and (name .. "-" .. realm) or name
	end
	return memberNames[unit]
end

-- My own keystone, or nil.
function Keys.GetOwnKey()
	local activityID, groupID, level = C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel()
	if not activityID or not level or level <= 0 then
		return nil
	end
	local dungeon = Data.GetDungeon(groupID)
	local _, class = Data.GetUnitClass("player")
	return {
		id = "player",
		isOwn = true,
		owner = Data.ClassColor(class, UnitNameUnmodified("player")),
		level = level,
		rating = 0,
		activityID = activityID,
		groupID = groupID,
		dungeon = dungeon,
		dungeonName = dungeon and dungeon.name or C_LFGList.GetActivityFullName(activityID) or UNKNOWN,
	}
end

-- A raid at one difficulty (Raids.lua) in the form of a key, for the page that
-- lists one.
function Keys.FromRaid(choice)
	return {
		id = "raid:" .. choice.activityID,
		isRaid = true,
		activityID = choice.activityID,
		groupID = choice.groupID,
		dungeon = choice.raid,
		dungeonName = choice.fullName,
		difficulty = choice.difficulty,
		maxMembers = choice.maxMembers,
	}
end

-- A season dungeon at one difficulty (Data.GetDungeonChoices). For Mythic+ that is
-- my own key if it is for this dungeon.
function Keys.FromDungeon(dungeon, choice)
	local isKey = choice.difficulty == Data.MYTHIC_PLUS
	local own = isKey and Keys.GetOwnKey()
	if own and own.groupID == dungeon.groupID then
		return own
	end
	return {
		id = "dungeon",
		notKey = not isKey,
		activityID = choice.activityID,
		groupID = dungeon.groupID,
		dungeon = dungeon,
		dungeonName = dungeon.name,
		difficulty = choice.difficulty,
	}
end

-- Keys of the group with mine, highest first, and the names of those who did
-- not answer or have no key.
function Keys.GetGroupKeys()
	local keys, without = { Keys.GetOwnKey() }, {}
	for index = 1, GetNumSubgroupMembers(LE_PARTY_CATEGORY_HOME) do
		local unit = "party" .. index
		local name = GetMemberName(unit)
		if name then
			local key = known[name]
			local _, class = Data.GetUnitClass(unit)
			local shortName = Data.ClassColor(class, Ambiguate(name, "short"))
			if key and key.level > 0 then
				local dungeon = Data.GetDungeonByChallenge(key.challengeID)
				tinsert(keys, {
					id = name,
					owner = shortName,
					level = key.level,
					rating = key.rating,
					dungeon = dungeon,
					dungeonName = dungeon and dungeon.name or C_ChallengeMode.GetMapUIInfo(key.challengeID) or UNKNOWN,
				})
			else
				tinsert(without, shortName)
			end
		end
	end
	table.sort(keys, function(a, b)
		if a.level ~= b.level then
			return a.level > b.level
		end
		return a.owner < b.owner
	end)
	return keys, without
end

-- The Mythic+ activity to list a key under, or nil.
function Keys.GetActivity(key)
	return key.activityID or key.dungeon and Data.GetKeystoneActivity(key.dungeon)
end

-- Why the key cannot be listed now, or nil. The rules for starting a group are
-- those of Blizzard's own button.
function Keys.GetProblem(key)
	if not key.dungeonName then
		return Data.IsRaid() and "Select a raid first." or "Select a dungeon first."
	end
	local activityID = Keys.GetActivity(key)
	if not activityID then
		return "This dungeon cannot be listed as a Mythic+ group."
	end
	-- Without an authenticator the text fields are locked, and of the keys the
	-- game lists only my own.
	if key.isRaid then
		if GetNumGroupMembers(LE_PARTY_CATEGORY_HOME) >= key.maxMembers then
			return LFG_LIST_TOO_MANY_FOR_ACTIVITY:format(key.maxMembers)
		end
	elseif not key.isOwn and not key.notKey and IsActivityLockedForCustomText(GROUP_FINDER_CATEGORY_ID_DUNGEONS, activityID) then
		return LFG_AUTHENTICATOR_BUTTON_MYTHIC_PLUS_TOOLTIP
	end
	-- Blizzard only keeps this button up to date while its search panel is the
	-- active one.
	LFGListSearchPanel_UpdateButtonStatus(LFGListFrame.SearchPanel)
	local start = LFGListFrame.SearchPanel.ScrollBox.StartGroupButton
	if not start:IsEnabled() then
		return start.tooltip or "You cannot start a group now."
	end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
	lib = LibStub and LibStub("LibKeystone", true)
	if lib then
		lib.Register(Keys, OnKey)
	end
	ns.Debug("LibKeystone", lib and "found" or "missing")
end)
