local addonName, ns = ...

-- Left half of the split pane: Blizzard's search box, the active filters and
-- the search results.
--
-- The search box itself stays Blizzard's, moved on top of this pane. Its text
-- is protected (addons cannot write it) and the client reads it on its own when
-- a search starts.

local UI, Data, Filters, Friends, Raids, RaidFilters = ns.UI, ns.Data, ns.Filters, ns.Friends, ns.Raids, ns.RaidFilters
local SearchPane = {}
ns.SearchPane = SearchPane

local SEARCH_DELAY = 0.15 -- seconds on a slot before Raider.IO is searched
local ROW_HEIGHT = 42
local MEMBER_HEIGHT = 17
local SPEC_WIDTH = 132 -- fits "Marksmanship Hunter"
local MAX_CHIPS = 12
local ICONS_PER_LINE, ICON_SPACING = 17, 20 -- players of an expanded raid group
local TEXT_WIDTH = ICONS_PER_LINE * ICON_SPACING

local pane
local results = {}
local shownResults = {} -- after filtering, in order
local problem
local expandedID

local function GetSearchPanel()
	return LFGListFrame.SearchPanel
end

-- The server gives up to 100 groups, so the selected raids and difficulties are
-- sent along. Blizzard's own search cannot do that. This does the same as
-- LFGListSearchPanel_DoSearch otherwise. If the game refuses such a search, the
-- next one is Blizzard's again.
local isNarrowed, isRefused = false, false

local function SearchRaids(panel)
	-- After Browse Groups, the panel has all filters of the listed activity
	if panel.filters ~= Enum.LFGListFilter.Recommended then
		LFGListSearchPanel_SetCategory(panel, Raids.CATEGORY, Enum.LFGListFilter.Recommended, LFGListFrame.baseFilters)
	end
	local activityIDs = not isRefused and RaidFilters.GetActivityIDs() or nil
	isNarrowed, isRefused = activityIDs ~= nil, false
	if not activityIDs then
		LFGListSearchPanel_DoSearch(panel)
		return
	end
	C_LFGList.Search(panel.categoryID, panel.filters, panel.preferredFilters, C_LFGList.GetLanguageSearchFilter(), nil, nil, activityIDs)
	panel.searching, panel.searchFailed, panel.selectedResult = true, false, nil
	LFGListSearchPanel_UpdateResultList(panel)
	SearchPane.OnSearchStarted()
end

function SearchPane.OnSearchFailed()
	if isNarrowed then
		isNarrowed, isRefused = false, true
		ns.Debug("the search for single raids failed; the next one asks for all raids")
	end
end

-- Not while listings are hidden: Blizzard's code would then read them for this
-- addon, which is an error for each search and each update after it.
function SearchPane.Search()
	if Data.IsHidden() then
		ns.Refresh()
		return
	end
	local panel = GetSearchPanel()
	expandedID = nil
	panel.SearchBox:ClearFocus()
	if Data.IsRaid() then
		SearchRaids(panel)
	else
		Filters.GetServer() -- puts back party spots that the game reset, before they are sent
		LFGListSearchPanel_DoSearch(panel)
	end
	ns.Refresh()
end

function SearchPane.IsSearching()
	return GetSearchPanel().searching
end

function SearchPane.GetResults()
	return results
end

-- Rows ----------------------------------------------------------------------

-- The bosses that a raid group has defeated and the friends in it, or nil.
local function GetRaidTexts(result)
	local bosses = #result.defeated > 0 and LFG_LIST_BOSSES_DEFEATED .. " " .. table.concat(result.defeated, ", ")
		or result.difficulty and "No boss defeated yet." or nil
	local friends = Friends.GetNames(result)
	return bosses, friends and LFG_LIST_TOOLTIP_FRIENDS_IN_GROUP .. " " .. friends
end

-- Heights in the details of a raid group: the players, and each text with a gap.
local function GetRaidHeights(result)
	local function GetTextHeight(text)
		if not text then
			return 0
		end
		pane.Measure:SetText(text)
		return math.ceil(pane.Measure:GetStringHeight()) + 5
	end
	local bosses, friends = GetRaidTexts(result)
	return math.ceil(#result.members / ICONS_PER_LINE) * ICON_SPACING, GetTextHeight(bosses), GetTextHeight(friends)
end

local function GetExtent(result)
	if result.id ~= expandedID then
		return ROW_HEIGHT
	elseif result.isRaid then
		local players, bosses, friends = GetRaidHeights(result)
		return ROW_HEIGHT + players + bosses + friends + 38
	end
	local lines = #result.members + (result.otherFriends and 1 or 0)
	return ROW_HEIGHT + lines * MEMBER_HEIGHT + 38
end

-- Text for the state of my application to a group, or nil when I can sign up.
local STATUS_TEXT = {
	applied = { "Applied", "good" },
	invited = { "Invited", "good" },
	inviteaccepted = { "Joined", "good" },
	declined = { LFG_LIST_APP_DECLINED, "warning" },
	declined_full = { "Full", "warning" },
	declined_delisted = { LFG_LIST_APP_DECLINED, "warning" },
	timedout = { LFG_LIST_APP_TIMED_OUT, "muted" },
	cancelled = { LFG_LIST_APP_CANCELLED, "muted" },
	failed = { LFG_LIST_APP_CANCELLED, "muted" },
	invitedeclined = { LFG_LIST_APP_INVITE_DECLINED, "muted" },
}

function SearchPane.GetStatusText(result)
	if result.isOwn then
		return "You", "white"
	end
	if result.isDelisted then
		return "Delisted", "muted"
	end
	local text = STATUS_TEXT[result.status]
	if text then
		return text[1], text[2]
	end
end

-- Why signing up is not possible right now, or nil. Mirrors the checks in
-- Blizzard's LFGListSearchPanel_UpdateButtonStatus.
local function GetSignUpProblem()
	local _, active = C_LFGList.GetNumApplications()
	local available, roles = Data.GetSignUpRoles()
	if C_LFGList.HasActiveEntryInfo() then
		return "Delist your own group before you sign up for another one."
	end
	local queued = LFGListUtil_GetActiveQueueMessage(true)
	if queued then
		return queued
	elseif not LFGListUtil_IsAppEmpowered() then
		return LFG_LIST_APP_UNEMPOWERED
	elseif IsInGroup(LE_PARTY_CATEGORY_HOME) and C_LFGList.IsCurrentlyApplying() then
		return LFG_LIST_APP_CURRENTLY_APPLYING
	elseif (active or 0) >= MAX_LFG_LIST_APPLICATIONS then
		return LFG_LIST_HIT_MAX_APPLICATIONS:format(MAX_LFG_LIST_APPLICATIONS)
	elseif not (available.TANK or available.HEALER or available.DAMAGER) then
		return LFG_LIST_MUST_CHOOSE_SPEC
	elseif not (roles.TANK or roles.HEALER or roles.DAMAGER) then
		return LFG_LIST_MUST_SELECT_ROLE
	elseif GroupHasOfflineMember(LE_PARTY_CATEGORY_HOME) then
		return LFG_LIST_OFFLINE_MEMBER
	end
end

-- Signs up at once, without Blizzard's dialog: the roles and the note are on the
-- first tab (ApplicantPane.lua). The game reads the note from its field.
local function SignUp(row)
	if LFGListSearchPanelUtil_CanSelectResult(row.data.id) then
		local _, roles = Data.GetSignUpRoles()
		C_LFGList.ApplyToGroup(row.data.id, roles.TANK, roles.HEALER, roles.DAMAGER)
	end
end

-- "Name-Realm" where the realm is known, else the name, or nil. The game gives
-- the leader's realm apart from the list of members, and leaves it out if it is
-- the player's own.
local function GetFullName(result, member)
	local leaderName = member.isLeader and result.leaderName
	if leaderName and not Data.IsSecret(leaderName) and leaderName ~= "" then
		return leaderName:find("-", 1, true) and leaderName or leaderName .. "-" .. GetNormalizedRealmName()
	end
	return member.fullName or member.name
end

-- Tooltip of a filled role slot or a name: who it is, and their Raider.IO lines.
local function ShowMemberTooltip(owner)
	local member, result = owner.member, owner.result
	Friends.Read(result) -- for the realms of friends, guild and community members
	local spec = strtrim((member.spec or "") .. " " .. (member.className or ""))
	local fullName = GetFullName(result, member)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if member.friend and member.friend.kind == "self" then
		GameTooltip:SetText(member.friend.tooltip)
		GameTooltip:Show()
		return
	end
	if not fullName or Data.IsSecret(fullName) then
		-- The game does not name every player.
		GameTooltip:SetText(Data.ClassColor(member.class, spec))
		GameTooltip:Show()
		return
	end
	local crown = member.isLeader and CreateAtlasMarkup("groupfinder-icon-leader", 14, 9) .. " " or ""
	GameTooltip:SetText(crown .. Data.ClassColor(member.class, fullName))
	GameTooltip:AddLine(spec, 1, 1, 1)
	local description = member.friend and Friends.GetDescription(member.friend)
	if description then
		GameTooltip:AddLine(description)
	end

	local Lookup = ns.RaiderIO
	if Lookup.IsAvailable() then
		local name, realm = fullName:match("^([^%-]+)%-(.+)$")
		name = name or fullName
		local problem
		if not realm and not Lookup.IsKnown(name) then
			-- Only when the mouse stays, not for every one it passes over
			C_Timer.After(SEARCH_DELAY, function()
				if owner.member == member and GameTooltip:IsOwned(owner) then
					ns.Time("the Raider.IO search", Lookup.FindRealm, name)
					ShowMemberTooltip(owner)
				end
			end)
		else
			if not realm then
				realm, problem = Lookup.FindRealm(name)
				if realm then
					GameTooltip:AddLine(realm .. " (only match on Raider.IO)", UI.Color("muted"))
				end
			end
			if problem == "several" then
				GameTooltip:AddLine("Several players on Raider.IO have this name.", UI.Color("muted"))
			elseif not realm or not Lookup.AddToTooltip(GameTooltip, name, realm) then
				GameTooltip:AddLine("Not found on Raider.IO.", UI.Color("muted"))
			end
		end
	end
	GameTooltip:Show()
end

-- For a frame with a member and a result. Clicks go to the row, which stays lit
-- while the mouse is on the frame.
local function AddMemberTooltip(owner, row)
	owner:SetScript("OnEnter", function(self)
		row:LockHighlight()
		ShowMemberTooltip(self)
	end)
	owner:SetScript("OnLeave", function()
		row:UnlockHighlight()
		GameTooltip:Hide()
	end)
end

-- Nobody, when member is nil: the mouse goes to the row then.
local function SetTooltipMember(owner, member, result)
	owner.member, owner.result = member, result
	owner:EnableMouse(false)
	owner:SetMouseMotionEnabled(member ~= nil)
	if GameTooltip:IsOwned(owner) then
		if member then
			ShowMemberTooltip(owner)
		else
			GameTooltip:Hide()
		end
	end
end

-- The part of an expanded row below its title, with the button to sign up.
local function CreateDetailsFrame(row)
	local details = CreateFrame("Frame", nil, row)
	details:SetPoint("TOPLEFT", 0, -ROW_HEIGHT)
	details:SetPoint("BOTTOMRIGHT")
	details.SignUp = UI.ActionButton(details, SIGN_UP, 96, function() SignUp(row) end)
	details.SignUp:SetPoint("BOTTOMLEFT", 46, 8)
	UI.Tooltip(details.SignUp, function() return details.SignUp.problem end)
	details.Requirement = UI.Text(details, "GameFontHighlightSmall", "warning")
	details.Requirement:SetPoint("LEFT", details.SignUp, "RIGHT", 10, 0)
	return details
end

-- A raid group: an icon for each player, the bosses and the friends.
local function CreateRaidDetails(row)
	local details = CreateDetailsFrame(row)
	details.Icons = {}
	for _, key in ipairs({ "Bosses", "Friends" }) do
		details[key] = UI.Text(details, "GameFontHighlightSmall", "muted")
		details[key]:SetWidth(TEXT_WIDTH)
		details[key]:SetWordWrap(true)
	end
	return details
end

local function CreateDetails(row)
	local details = CreateDetailsFrame(row)
	details.Members = {}
	for index = 1, 5 do
		local line = CreateFrame("Frame", nil, details)
		line:SetHeight(MEMBER_HEIGHT)
		line:SetPoint("TOPLEFT", 46, -(index - 1) * MEMBER_HEIGHT)
		line:SetPoint("RIGHT", -8, 0)
		line.Role = line:CreateTexture(nil, "ARTWORK")
		line.Role:SetSize(13, 13)
		line.Role:SetPoint("LEFT")
		line.Spec = UI.Text(line, "GameFontHighlightSmall")
		line.Spec:SetPoint("LEFT", 19, 0)
		line.Spec:SetWidth(SPEC_WIDTH)
		-- A column of its own, so that names line up in every group
		line.Name = UI.Text(line, "GameFontHighlightSmall")
		line.Name:SetPoint("LEFT", line.Spec, "RIGHT", 40, 0) -- room for two icons
		line.Name:SetPoint("RIGHT")
		line.NameHover = CreateFrame("Frame", nil, line)
		line.NameHover:SetHeight(MEMBER_HEIGHT)
		AddMemberTooltip(line.NameHover, row)
		-- In front of the names, and part of their tooltip area
		line.Friend = UI.FriendIcon(line)
		line.Friend:SetPoint("LEFT", line.Name, "LEFT", -19, 0)
		line.Crown = line:CreateTexture(nil, "ARTWORK")
		line.Crown:SetAtlas("groupfinder-icon-leader")
		line.Crown:SetSize(14, 9)
		details.Members[index] = line
	end
	details.OtherFriends = UI.Text(details, "GameFontHighlightSmall", "muted")
	details.OtherFriends:SetPoint("RIGHT", -8, 0)
	return details
end

-- The member whose role icon or line the mouse is on, or nil.
local function GetHoveredMember(row)
	for _, slot in ipairs(row.Slots) do
		if slot.member and slot:IsMouseMotionFocus() then
			return slot.member
		end
	end
	if row.RaidDetails and row.RaidDetails:IsShown() then
		for _, icon in ipairs(row.RaidDetails.Icons) do
			if icon:IsShown() and icon:IsMouseOver() then
				return icon.member
			end
		end
	end
	if row.Details and row.Details:IsShown() then
		for _, line in ipairs(row.Details.Members) do
			if line:IsShown() and line:IsMouseOver() then
				return line.member
			end
		end
	end
end

-- The Battle.net account to whisper to, if the member is a Battle.net friend.
local function GetAccount(member)
	return member and member.friend and member.friend.kind == "bnet" and member.friend.account or nil
end

-- "Name-Realm" and whether the realm is only the one match on Raider.IO, or nil if
-- the name or the realm is not known.
local function GetCharacter(result, member)
	local name = GetFullName(result, member)
	if not name or Data.IsSecret(name) then
		return nil
	elseif name:find("-", 1, true) then
		return name, false
	end
	local realm = ns.RaiderIO.IsAvailable() and ns.RaiderIO.FindRealm(name)
	if realm then
		return name .. "-" .. realm, true
	end
end

-- "Whisper <BattleTag>" or "Whisper <Name-Realm>" for a member who does not lead.
-- Nothing for the player, or when the member's name or realm is not known: without
-- a realm, the whisper could reach someone else on the player's own.
local function AddWhisperMember(root, index, result, member)
	local account = GetAccount(member)
	local character, isMatch = GetCharacter(result, member)
	if member.friend and member.friend.kind == "self" or not (account or character) then
		return
	end
	local button = MenuUtil.CreateButton(WHISPER .. " " .. (account and (member.friend.tag or account) or character), function()
		if account then
			ChatFrameUtil.SendBNetTell(account)
		else
			ChatFrameUtil.SendTell(character)
		end
	end)
	if isMatch and not account then
		button:SetTooltip(function(tooltip)
			GameTooltip_SetTitle(tooltip, WHISPER)
			GameTooltip_AddNormalLine(tooltip, "The game does not give this player's realm. This is the only match on Raider.IO.")
		end)
	end
	root:Insert(button, index)
end

-- Whispers to the leader go to Battle.net if they are a friend there, and the
-- member under the mouse gets a whisper of their own below.
local function AddWhispers(root, result, hovered)
	local whisperIndex, whisperLeader
	for index, item in root:EnumerateElementDescriptions() do
		if MenuUtil.GetElementText(item) == WHISPER_LEADER then
			whisperIndex, whisperLeader = index, item
		end
	end
	local leader
	for _, member in ipairs(result.members) do
		leader = leader or member.isLeader and member or nil
	end
	local account = GetAccount(leader)
	if whisperLeader and account then
		whisperLeader:SetResponder(function() ChatFrameUtil.SendBNetTell(account) end)
		-- Blizzard disables it when the game does not name the leader.
		whisperLeader:SetEnabled(true)
		whisperLeader:SetOnEnter(nil)
	end
	if hovered then
		AddWhisperMember(root, whisperIndex and whisperIndex + 1, result, hovered)
	end
end

-- Blizzard's menu for a search result. It reads resultID from its owner when an
-- item is clicked. Rows get other groups while the menu is open, so it has an
-- owner of its own, or it could report the wrong group.
local menuOwner, modify
local function OpenMenu(result, member)
	if not menuOwner then
		menuOwner = CreateFrame("Frame", nil, pane)
		Menu.ModifyMenu("MENU_LFG_FRAME_SEARCH_ENTRY", function(owner, root)
			if owner == menuOwner then
				modify(root)
			end
		end)
	end
	menuOwner.resultID = result.id
	Friends.Read(result)
	if not member or member.isLeader then
		modify = function(root) AddWhispers(root, result) end
		LFGListSearchEntry_CreateContextMenu(menuOwner)
		return
	end
	local character = GetCharacter(result, member)
	ns.MenuLinks.OpenMenu(menuOwner, character, function(logsText)
		modify = function(root)
			AddWhispers(root, result, member)
			ns.MenuLinks.Add(root, menuOwner, character, logsText)
		end
		LFGListSearchEntry_CreateContextMenu(menuOwner)
	end)
end

-- What the leader wrote about the group.
local function ShowDescription(row)
	local comment = row.data and row.data.comment
	if comment and not Data.IsSecret(comment) and comment ~= "" then
		GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
		GameTooltip:SetText(comment, 1, 1, 1, 1, true)
		GameTooltip:Show()
	elseif GameTooltip:IsOwned(row) then
		GameTooltip:Hide()
	end
end

local function CreateRow(row)
	UI.RowSkin(row, true)
	row.Art = UI.DungeonIcon(row, 34)
	row.Art:SetPoint("TOPLEFT", 5, -4)

	row.Age = UI.Text(row, "GameFontHighlightSmall", "muted", "RIGHT")
	row.Age:SetPoint("TOPRIGHT", -8, -7)
	row.Age:SetWidth(30)
	row.Rating = UI.Text(row, "GameFontHighlightSmall", nil, "RIGHT")
	row.Rating:SetPoint("TOPRIGHT", -8, -23)
	row.Rating:SetWidth(40)

	row.Slots = {}
	for index = 5, 1, -1 do
		local slot = UI.RoleSlot(row, 18)
		slot:SetPoint("TOPRIGHT", -58 - (5 - index) * 20, -12)
		AddMemberTooltip(slot, row)
		row.Slots[index] = slot
	end

	row.Counts = UI.RoleCounts(row, 16)
	row.Counts:SetPoint("TOPRIGHT", -52, -13)

	row.Title = UI.Text(row, "GameFontNormal")
	row.Title:SetPoint("TOPLEFT", 46, -6)
	row.Title:SetPoint("RIGHT", row.Slots[1], "LEFT", -8, 0)
	row.Sub = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Sub:SetPoint("TOPLEFT", 46, -23)
	row.Sub:SetPoint("RIGHT", row.Slots[1], "LEFT", -8, 0)

	row:HookScript("OnEnter", ShowDescription)
	row:HookScript("OnLeave", GameTooltip_Hide)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			OpenMenu(self.data, GetHoveredMember(self))
			return
		end
		UI.PlayClick()
		expandedID = expandedID ~= self.data.id and self.data.id or nil
		if expandedID then
			Friends.Read(self.data)
			Friends.PrintNames(self.data)
		end
		-- Nothing else changes, so there is no need to read the groups again.
		ns.Time("expanding", pane.List.SetRows, pane.List, shownResults)
	end)
end

-- Fills five role slots: members in role order, then open spots.
function SearchPane.SetSlots(slots, members)
	local queues = { TANK = {}, HEALER = {}, DAMAGER = {} }
	for _, member in ipairs(members) do
		if queues[member.role] then
			tinsert(queues[member.role], member)
		end
	end
	for index, role in ipairs(Data.SLOTS) do
		local member = table.remove(queues[role], 1)
		slots[index]:SetRole(role, member and member.class)
		slots[index].member = member
	end
end

local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }

-- The button to sign up, or why there is none, and what the leader requires.
local function UpdateSignUp(details, result)
	local status, color = SearchPane.GetStatusText(result)
	local signUpProblem = GetSignUpProblem()
	details.SignUp:SetShown(not status)
	details.SignUp:SetEnabled(not signUpProblem)
	details.SignUp.problem = signUpProblem

	-- The requirement comes after the button and only when the leader set one.
	local needs = {}
	if result.requiredRating > 0 then
		tinsert(needs, BreakUpLargeNumbers(result.requiredRating) .. " rating")
	end
	if result.requiredItemLevel > 0 then
		tinsert(needs, result.requiredItemLevel .. " item level")
	end
	details.Requirement:ClearAllPoints()
	if status then
		details.Requirement:SetPoint("BOTTOMLEFT", 46, 13)
		details.Requirement:SetText(result.isOwn and "This is your group." or status)
		details.Requirement:SetTextColor(UI.Color(color))
	else
		details.Requirement:SetPoint("LEFT", details.SignUp, "RIGHT", 10, 0)
		details.Requirement:SetText(#needs > 0 and "Needs " .. table.concat(needs, ", ") or "")
		details.Requirement:SetTextColor(UI.Color("warning"))
	end
end

-- The members by role and then by class.
local function SortMembers(result)
	local members = { unpack(result.members) } -- sorted here, so not the list itself
	table.sort(members, function(a, b)
		local orderA, orderB = ROLE_ORDER[a.role] or 4, ROLE_ORDER[b.role] or 4
		if orderA ~= orderB or not result.isRaid then
			return orderA < orderB
		end
		return (a.class or "") < (b.class or "")
	end)
	return members
end

local function UpdateRaidDetails(row, result)
	row.RaidDetails = row.RaidDetails or CreateRaidDetails(row)
	local details = row.RaidDetails
	details:Show()
	local members = SortMembers(result)
	for index = 1, math.max(#members, #details.Icons) do
		local member, icon = members[index], details.Icons[index]
		if not icon then
			icon = UI.RoleSlot(details, 18)
			icon:SetPoint("TOPLEFT", 46 + (index - 1) % ICONS_PER_LINE * ICON_SPACING,
				-math.floor((index - 1) / ICONS_PER_LINE) * ICON_SPACING)
			AddMemberTooltip(icon, row)
			details.Icons[index] = icon
		end
		icon:SetShown(member ~= nil)
		if member then
			icon:SetRole(UI.ROLE_NAME[member.role] and member.role or "DAMAGER", member.class)
		end
		SetTooltipMember(icon, member, result)
	end

	local players, bossesHeight = GetRaidHeights(result)
	local bosses, friends = GetRaidTexts(result)
	details.Bosses:SetPoint("TOPLEFT", 46, -players - 2)
	details.Bosses:SetText(bosses or "")
	details.Friends:SetPoint("TOPLEFT", 46, -players - bossesHeight - 2)
	details.Friends:SetText(friends or "")
	UpdateSignUp(details, result)
end

local function UpdateDetails(row, result)
	row.Details = row.Details or CreateDetails(row)
	local details = row.Details
	details:Show()

	local members = SortMembers(result)
	for index, line in ipairs(details.Members) do
		local member = members[index]
		line:SetShown(member ~= nil)
		line.member = member
		if member then
			line.Role:SetAtlas(GetMicroIconForRole(UI.ROLE_NAME[member.role] and member.role or "DAMAGER"))
			line.Spec:SetText(Data.ClassColor(member.class, (member.spec or "") .. " " .. (member.className or "")))
			local parts = {}
			local name = Friends.GetName(result, member)
			if name then
				tinsert(parts, name)
			end
			if member.isLeaver then
				tinsert(parts, "|A:groupfinder-icon-leaver:12:12|a")
			end
			line.Name:SetText(table.concat(parts, "  "))
			line.Friend:SetFriend(member.friend)
			line.Friend:SetMouseMotionEnabled(false)
			local iconWidth = member.friend and 19 or 0
			line.Crown:SetShown(member.isLeader == true)
			if member.isLeader then
				-- Before the friend icon, so that the names stay in line
				iconWidth = iconWidth + 18
				line.Crown:SetPoint("LEFT", line.Name, "LEFT", -iconWidth, 0)
			end
			line.NameHover:SetPoint("LEFT", line.Name, "LEFT", -iconWidth, 0)
			line.NameHover:SetWidth(math.max(1, iconWidth + math.min(line.Name:GetUnboundedStringWidth(), line.Name:GetWidth())))
			SetTooltipMember(line.NameHover, name and member or nil, result)
		end
	end

	details.OtherFriends:SetShown(result.otherFriends ~= nil)
	if result.otherFriends then
		details.OtherFriends:SetPoint("TOPLEFT", 46, -#members * MEMBER_HEIGHT - 3)
		details.OtherFriends:SetText(LFG_LIST_TOOLTIP_FRIENDS_IN_GROUP .. " " .. result.otherFriends)
	end

	UpdateSignUp(details, result)
end

local function GetPlaystyleLabel(playstyle)
	local option = playstyle and Filters.PLAYSTYLES[playstyle]
	return option and option.label
end

-- "Murder Row, Relaxed". The difficulty is named when it is not Mythic+.
function SearchPane.GetSubtitle(result)
	local dungeon = Data.GetDungeon(result.groupID)
	local activity = result.activity
	local text = activity and activity.isMythicPlusActivity and dungeon and dungeon.name
		or result.raidChoice and result.raidChoice.shortName or result.activityName
	local playstyle = GetPlaystyleLabel(result.playstyle)
	return playstyle and text .. ", " .. playstyle or text
end

local function UpdateRow(row, result)
	local expanded = result.id == expandedID
	row.Selected:SetShown(expanded)
	row.Art:SetDungeon(Data.GetPlace(result))
	row.Title:SetText(result.title)
	row.Title:SetTextColor(UI.Color(result.friends > 0 and "friend" or "gold"))
	row.Sub:SetText(SearchPane.GetSubtitle(result))
	row.Counts:SetShown(result.isRaid)
	if result.isRaid then
		row.Counts:SetCounts(result.counts)
	else
		SearchPane.SetSlots(row.Slots, result.members)
	end
	if GameTooltip:IsOwned(row) then
		ShowDescription(row)
	end
	for _, slot in ipairs(row.Slots) do
		slot:SetShown(not result.isRaid)
		SetTooltipMember(slot, not result.isRaid and slot.member or nil, result)
	end

	local status, color = SearchPane.GetStatusText(result)
	row.Age:SetWidth(status and 54 or 30)
	row.Age:SetText(status or Data.FormatAge(result.age))
	row.Age:SetTextColor(UI.Color(color or "muted"))
	if result.isRaid then
		row.Rating:SetText(Raids.GetProgress(result))
		row.Rating:SetTextColor(UI.Color(#result.defeated > 0 and "gold" or "good"))
	else
		row.Rating:SetText(Data.ColorRating(result.rating))
		row.Rating:SetTextColor(UI.Color("white"))
	end
	row:SetAlpha((Filters.IsDeclined(result.status) or result.isDelisted) and 0.5 or 1)

	if row.Details then
		row.Details:Hide()
	end
	if row.RaidDetails then
		row.RaidDetails:Hide()
	end
	if expanded then
		(result.isRaid and UpdateRaidDetails or UpdateDetails)(row, result)
	end
end

-- Pane ----------------------------------------------------------------------

local function UpdateChips()
	local active = Filters.GetActive()
	local x, y, width = 0, 0, pane.Chips:GetWidth()
	for index, chip in ipairs(pane.Chips.Buttons) do
		local filter = active[index]
		chip:SetShown(filter ~= nil)
		if filter then
			chip.clear = filter.clear
			chip.Label:SetText(filter.label)
			chip:SetWidth(math.ceil(chip.Label:GetUnboundedStringWidth()) + 32)
			if x > 0 and x + chip:GetWidth() > width then
				x, y = 0, y + 24
			end
			chip:ClearAllPoints()
			chip:SetPoint("TOPLEFT", x, -y)
			x = x + chip:GetWidth() + 4
		end
	end
	pane.Chips:SetHeight(#active > 0 and y + 26 or 1)
end

local function UpdateSummary(shown, total)
	local text
	if #results == 0 then
		text = ""
	elseif shown == total then
		text = total == 1 and "1 group" or total .. " groups"
	else
		text = shown .. " of " .. total .. " groups"
	end
	pane.Count:SetText(text)
end

local function UpdateMessage(shown)
	local panel = GetSearchPanel()
	local text, button
	if problem == "secret" then
		text = "Listings are hidden during an active key, a PvP match or a boss fight."
	elseif panel.searching then
		text = SEARCHING
	elseif panel.searchFailed then
		text, button = LFG_LIST_SEARCH_FAILED, "Search again"
	elseif #results == 0 then
		text, button = pane.hasSearched and LFG_LIST_NO_RESULTS_FOUND or "Search to see other groups next to your applicants.",
			pane.hasSearched and "Search again" or "Search groups"
	elseif shown == 0 then
		text, button = "No group in these results matches your filters.", "Search again"
	end
	pane.Message:SetShown(text ~= nil)
	pane.Message.Text:SetText(text or "")
	pane.Message.Button:SetShown(button ~= nil)
	pane.Message.Button:SetText(button or "")
	pane.List:SetShown(text == nil)
end

function SearchPane.Update()
	local read
	read, problem = Data.GetResults()
	results = read or {}
	if #results > 0 then
		pane.hasSearched = true
	end
	for _, result in ipairs(results) do
		if result.id == expandedID then
			Friends.Read(result)
		end
	end
	local shown = Filters.Apply(results)
	shownResults = shown

	UpdateChips()
	UpdateSummary(#shown, #results)
	UpdateMessage(#shown)
	pane.List:SetRows(shown)
end

-- The split pane went from dungeons to raids, or back.
function SearchPane.OnCategoryChanged()
	expandedID = nil
	pane.hasSearched = false
	pane.Sort:GenerateMenu()
end

function SearchPane.OnSearchStarted()
	pane.hasSearched = true
	expandedID = nil
	ns.Refresh()
end

function SearchPane.Create(parent)
	pane = UI.Inset(parent)
	SearchPane.frame = pane

	-- Blizzard's search box is anchored to this strip by SplitPane.lua.
	pane.BoxAnchor = CreateFrame("Frame", nil, pane)
	pane.BoxAnchor:SetPoint("TOPLEFT", 14, -8)
	pane.BoxAnchor:SetPoint("TOPRIGHT", -38, -8)
	pane.BoxAnchor:SetHeight(22)
	pane.Search = UI.RefreshButton(pane, SearchPane.Search)
	pane.Search:SetPoint("LEFT", pane.BoxAnchor, "RIGHT", 1, 0)

	pane.Chips = CreateFrame("Frame", nil, pane)
	pane.Chips:SetPoint("TOPLEFT", 8, -36)
	pane.Chips:SetPoint("TOPRIGHT", -8, -36)
	pane.Chips.Buttons = {}
	for index = 1, MAX_CHIPS do
		local chip = UI.GreyButton(pane.Chips, 60, 22, function(self) self.clear() end)
		chip.Label = UI.Text(chip, "GameFontHighlightSmall")
		chip.Label:SetPoint("LEFT", 9, 0)
		chip.Icon = chip:CreateTexture(nil, "ARTWORK")
		chip.Icon:SetAtlas("groupfinder-icon-redx")
		chip.Icon:SetSize(9, 9)
		chip.Icon:SetPoint("RIGHT", -8, 0)
		UI.Tooltip(chip, "Remove this filter")
		pane.Chips.Buttons[index] = chip
	end

	pane.Bar = CreateFrame("Frame", nil, pane)
	pane.Bar:SetHeight(26)
	pane.Bar:SetPoint("TOPLEFT", pane.Chips, "BOTTOMLEFT", 0, -2)
	pane.Bar:SetPoint("TOPRIGHT", pane.Chips, "BOTTOMRIGHT", 0, -2)
	pane.Count = UI.Text(pane.Bar, "GameFontHighlightSmall", "muted")
	pane.Count:SetPoint("LEFT", 2, 0)
	pane.Sort = CreateFrame("DropdownButton", nil, pane.Bar, "WowStyle1DropdownTemplate")
	pane.Sort:SetWidth(110)
	pane.Sort:SetPoint("RIGHT", -2, 0)
	pane.Sort:SetupMenu(function(_, root)
		for _, sort in ipairs(Filters.GetSorts()) do
			root:CreateRadio(sort.label, function(key) return Filters.GetSort() == key end, Filters.SetSort, sort.key)
		end
	end)

	pane.Footer = UI.Text(pane, "GameFontHighlightSmall", "muted", "RIGHT")
	pane.Footer:SetPoint("BOTTOMRIGHT", -10, 8)
	pane.Footer:SetText("The game returns up to 100 groups per search.")

	pane.List = UI.List(pane, { extent = GetExtent, create = CreateRow, update = UpdateRow })
	pane.List:SetPoint("TOPLEFT", pane.Bar, "BOTTOMLEFT", 0, -5)
	pane.List:SetPoint("BOTTOMRIGHT", -4, 26)

	-- Never shown: tells how high a text in the details of a raid group will be.
	pane.Measure = UI.Text(pane, "GameFontHighlightSmall")
	pane.Measure:SetWidth(TEXT_WIDTH)
	pane.Measure:SetWordWrap(true)
	pane.Measure:SetAlpha(0)
	pane.Measure:SetPoint("TOPLEFT")

	pane.Message = CreateFrame("Frame", nil, pane)
	pane.Message:SetAllPoints(pane.List)
	pane.Message.Text = UI.Text(pane.Message, "GameFontHighlight", "muted", "CENTER")
	pane.Message.Text:SetWordWrap(true)
	pane.Message.Text:SetWidth(280)
	pane.Message.Text:SetPoint("CENTER", 0, 24)
	pane.Message.Button = UI.ActionButton(pane.Message, "Search groups", 130, SearchPane.Search)
	pane.Message.Button:SetPoint("TOP", pane.Message.Text, "BOTTOM", 0, -12)
	return pane
end
