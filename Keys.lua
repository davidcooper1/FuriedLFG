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

-- Keys of the other party members, highest first, and the names of those who
-- did not answer or have no key.
function Keys.GetPartyKeys()
	local keys, without = {}, {}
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

-- Why the key cannot be listed now, or nil. The rules for starting a group are
-- those of Blizzard's own button.
function Keys.GetProblem(key)
	local activityID = key.dungeon and Data.GetKeystoneActivity(key.dungeon)
	if not activityID then
		return "This dungeon cannot be listed as a Mythic+ group."
	end
	-- Without this the title field is locked, and Blizzard lists own keys only.
	if IsActivityLockedForCustomText(GROUP_FINDER_CATEGORY_ID_DUNGEONS, activityID) then
		return LFG_AUTHENTICATOR_BUTTON_MYTHIC_PLUS_TOOLTIP
	end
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
