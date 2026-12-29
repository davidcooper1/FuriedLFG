local addonName, ns = ...

-- Right half of the split pane, first tab. While the group is listed it shows
-- the listing and its applicants. Otherwise it is called "Applications" and shows
-- the roles and the note to sign up with, the groups I applied to, and at the
-- bottom a row that opens the page to list a key (KeyForm.lua). On that page the
-- list holds the keys of the group.
--
-- Edit, Delist, Auto Accept and the note are Blizzard's own, moved here by
-- SplitPane.lua. The game takes the note from Blizzard's field only.

local UI, Data, Keys, KeyForm, Friends, Raids = ns.UI, ns.Data, ns.Keys, ns.KeyForm, ns.Friends, ns.Raids
local ApplicantPane = {}
ns.ApplicantPane = ApplicantPane

local MEMBER_HEIGHT = 38
local HEADER_HEIGHT = 20
local TOGETHER_HEIGHT = 15
local LIST_KEY_HEIGHT = 48
local ROLE_SIZE, ROLE_GAP = 40, 18

local KEYSTONE_ICON = "Interface\\Icons\\INV_Relics_Hourglass"

local pane

local STATUS_TEXT = {
	invited = { LFG_LIST_APP_INVITED, "good" },
	inviteaccepted = { LFG_LIST_APP_INVITE_ACCEPTED, "good" },
	invitedeclined = { LFG_LIST_APP_INVITE_DECLINED, "muted" },
	failed = { LFG_LIST_APP_CANCELLED, "muted" },
	cancelled = { LFG_LIST_APP_CANCELLED, "muted" },
	declined = { LFG_LIST_APP_DECLINED, "muted" },
	declined_full = { LFG_LIST_APP_DECLINED, "muted" },
	declined_delisted = { LFG_LIST_APP_DECLINED, "muted" },
	timedout = { LFG_LIST_APP_TIMED_OUT, "muted" },
}

-- Rows ----------------------------------------------------------------------

local function GetExtent(data)
	if data.kind == "header" then
		return HEADER_HEIGHT
	elseif data.kind == "application" or data.kind == "key" then
		return MEMBER_HEIGHT + 4
	end
	local count = #data.applicant.members
	return count * MEMBER_HEIGHT + 4 + (count > 1 and TOGETHER_HEIGHT or 0)
end

local function CreateMember(row, index)
	-- applicantID on the row and memberIdx here let Blizzard's own tooltip and
	-- right-click menu for applicants work on this line.
	local line = CreateFrame("Button", nil, row)
	line.memberIdx = index
	line:SetHeight(MEMBER_HEIGHT)
	line:RegisterForClicks("RightButtonUp")
	line:SetScript("OnEnter", LFGListApplicantMember_OnEnter)
	line:SetScript("OnLeave", GameTooltip_Hide)
	line:SetScript("OnClick", LFGListApplicantMember_OnMouseDown)

	line.Role = UI.RoleSlot(line, 26)
	line.Role:SetPoint("LEFT", 7, 0)

	line.Best = UI.Text(line, "GameFontHighlightSmall", "muted", "RIGHT")
	line.Best:SetPoint("BOTTOMRIGHT", -6, 6)
	line.Rating = UI.Text(line, "GameFontHighlightSmall", nil, "RIGHT")
	line.Rating:SetPoint("TOPRIGHT", -6, -6)

	-- Other roles this person offered. Click one to bring them in that role.
	line.Others = {}
	for otherIndex = 1, 2 do
		local other = UI.RoleButton(line, function(self)
			Data.ChooseRole(row.applicantID, line.memberIdx, self.role)
			ns.Refresh()
		end)
		UI.Tooltip(other, function(self)
			return "Switch to " .. string.lower(UI.ROLE_NAME[self.role])
		end)
		line.Others[otherIndex] = other
	end

	line.Name = UI.Text(line, "GameFontNormal")
	line.Friend = UI.FriendIcon(line)
	line.Friend:SetPoint("TOPLEFT", 37, -4)
	line.Sub = UI.Text(line, "GameFontHighlightSmall", "muted")
	line.Sub:SetPoint("BOTTOMLEFT", 38, 6)
	return line
end

local function CreateRow(row)
	UI.RowSkin(row, true)
	-- Only keys take the mouse.
	row:SetScript("OnClick", function(self)
		UI.PlayClick()
		KeyForm.Select(self.data.key)
	end)

	row.Header = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Header:SetPoint("BOTTOMLEFT", 4, 4)

	row.Together = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Together:SetPoint("TOPLEFT", 8, -4)
	row.Together:SetText("Applied together")

	row.Dismiss = UI.CancelButton(row, function()
		if row.data.kind == "application" then
			C_LFGList.CancelApplication(row.data.application.id)
		else
			Data.DismissApplicant(row.data.applicant)
		end
		ns.Refresh()
	end)
	row.Dismiss:SetPoint("RIGHT", -4, 0)
	UI.Tooltip(row.Dismiss, function()
		if row.data.kind == "application" then
			return "Cancel application"
		end
		return row.data.applicant.status == "applied" and DECLINE or "Remove"
	end)

	row.Invite = UI.ActionButton(row, INVITE, 58, function()
		Data.InviteApplicant(row.data.applicant)
		ns.Refresh()
	end)
	row.Invite:SetPoint("RIGHT", row.Dismiss, "LEFT", -2, 0)
	UI.Tooltip(row.Invite, function() return row.Invite.problem end)

	row.Status = UI.Text(row, "GameFontHighlightSmall", "good", "CENTER")
	row.Status:SetWidth(62)
	row.Status:SetWordWrap(true)
	row.Members = {}

	-- An application of mine, or a key of the group
	row.Art = UI.DungeonIcon(row, 34)
	row.Art:SetPoint("LEFT", 5, 0)
	row.Title = UI.Text(row, "GameFontNormal", "gold")
	row.Title:SetPoint("TOPLEFT", 44, -6)
	row.Title:SetPoint("RIGHT", -96, 0)
	row.Sub = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Sub:SetPoint("TOPLEFT", 44, -23)
	row.Sub:SetPoint("RIGHT", -96, 0)
end

local DUNGEON_PARTS = { "Art", "Title", "Sub" }

local function UpdateMember(line, member, buttonsWidth, canSwitch)
	line.Role:SetRole(member.role, member.class)
	line.Name:SetText(member.name and Ambiguate(member.name, "short") or member.className)
	local color = RAID_CLASS_COLORS[member.class] or NORMAL_FONT_COLOR
	line.Name:SetTextColor(color.r, color.g, color.b)
	local isRaid = Data.IsRaid()
	local sub = isRaid and member.spec or member.spec .. ", " .. member.itemLevel
	if member.isLeaver then
		sub = "|A:groupfinder-icon-leaver:12:12|a " .. sub
	end
	line.Sub:SetText(sub)
	local friend = Friends.GetApplicantFriend(member)
	line.Friend:SetFriend(friend)
	line.Name:SetPoint("TOPLEFT", friend and 56 or 38, -5)

	line.Rating:SetText(isRaid and member.itemLevel or Data.ColorRating(member.rating))
	line.Best:SetText(member.bestRun > 0 and ("+%d here"):format(member.bestRun) or "")

	local shown = 0
	for _, role in ipairs(Data.ROLES) do
		if member.offers[role] and role ~= member.role and shown < 2 then
			shown = shown + 1
			line.Others[shown]:SetRole(role)
		end
	end
	for index, other in ipairs(line.Others) do
		other:SetShown(index <= shown and canSwitch)
		other:SetPoint("RIGHT", -58 - (shown - index) * 23, 0)
	end
	local right = -58 - (canSwitch and shown or 0) * 23
	line.Name:SetPoint("RIGHT", line, "RIGHT", right, 0)
	line.Sub:SetPoint("RIGHT", line, "RIGHT", right, 0)
	line:SetPoint("RIGHT", -buttonsWidth, 0)
end

local function GetInviteProblem(applicant)
	local listing = Data.GetListing()
	local limit = listing and listing.isRaid and listing.maxMembers or MAX_PARTY_MEMBERS + 1
	local count = #applicant.members + GetNumGroupMembers(LE_PARTY_CATEGORY_HOME)
	if count > limit then
		return LFG_LIST_GROUP_TOO_FULL
	elseif count + C_LFGList.GetNumInvitedApplicantMembers() > limit then
		return LFG_LIST_INVITED_APP_FILLS_GROUP
	end
end

local function UpdateApplicant(row, applicant)
	local count = #applicant.members
	local empowered = LFGListUtil_IsEntryEmpowered()
	local applied = applicant.status == "applied"
	local problem = GetInviteProblem(applicant)
	row.applicantID = applicant.id
	row.Together:SetShown(count > 1)
	row.Invite:SetShown(applied and empowered)
	row.Invite:SetEnabled(not problem)
	row.Invite.problem = problem
	row.Dismiss:SetShown(empowered and applicant.status ~= "invited")

	local text = STATUS_TEXT[applicant.status]
	row.Status:SetText(text and text[1] or "")
	row.Status:SetTextColor(UI.Color(text and text[2] or "muted"))
	row.Status:ClearAllPoints()
	row.Status:SetPoint("RIGHT", row.Dismiss:IsShown() and -28 or -14, 0)

	local top = count > 1 and TOGETHER_HEIGHT or 0
	for index = 1, math.max(count, #row.Members) do
		local member = applicant.members[index]
		if member and not row.Members[index] then
			row.Members[index] = CreateMember(row, index)
		end
		local line = row.Members[index]
		line:SetShown(member ~= nil)
		if member then
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", 0, -2 - top - (index - 1) * MEMBER_HEIGHT)
			UpdateMember(line, member, (empowered or not applied) and 90 or 4, empowered and applied)
		end
	end
	row:SetAlpha((not applied and applicant.status ~= "invited" or not applicant.fits) and 0.6 or 1)
end

local function UpdateApplication(row, application)
	row.Art:SetDungeon(Data.GetPlace(application))
	row.Title:SetText(application.title)
	row.Sub:SetText(ns.SearchPane.GetSubtitle(application))
	row.Invite:Hide()
	local pending = application.status == "applied"
	row.Dismiss:SetShown(pending)
	row.Status:ClearAllPoints()
	row.Status:SetPoint("RIGHT", pending and -30 or -14, 0)
	local text, color = ns.SearchPane.GetStatusText(application)
	if pending then
		text = SecondsToClock(math.max(0, application.expires - GetTime()))
		color = "muted"
	end
	row.Status:SetText(text or "")
	row.Status:SetTextColor(UI.Color(color or "muted"))
	row:SetAlpha(1)
end

local function UpdateKey(row, key)
	row.Art:SetDungeon(key.dungeon)
	if key.isRaid then
		row.Title:SetText(key.dungeonName)
		row.Sub:SetText(key.progress)
	else
		row.Title:SetText(("+%d %s"):format(key.level, key.dungeonName))
		row.Sub:SetText(key.owner .. (key.rating > 0 and "  " .. Data.ColorRating(key.rating) or ""))
	end
	row.Dismiss:Hide()
	row:SetAlpha(1)
end

local function UpdateRow(row, data)
	local isHeader = data.kind == "header"
	local isApplication = data.kind == "application"
	local isKey = data.kind == "key"
	row:EnableMouse(isKey)
	row.Selected:SetShown(isKey and KeyForm.IsSelected(data.key))
	row.Header:SetShown(isHeader)
	row.Fill:SetShown(not isHeader)
	for _, part in ipairs(DUNGEON_PARTS) do
		row[part]:SetShown(isApplication or isKey)
	end
	row.Status:SetShown(not isHeader and not isKey)
	if data.kind ~= "applicant" then
		row.Together:Hide()
		row.Invite:Hide()
		for _, line in ipairs(row.Members) do
			line:Hide()
		end
	end

	if isHeader then
		row.Dismiss:Hide()
		row.Header:SetText(data.text)
		row:SetAlpha(1)
	elseif isApplication then
		UpdateApplication(row, data.application)
	elseif isKey then
		UpdateKey(row, data.key)
	else
		UpdateApplicant(row, data.applicant)
	end
end

-- Pane ----------------------------------------------------------------------

local function GetNeedText(open)
	local parts = {}
	if open.TANK > 0 then
		tinsert(parts, "tank")
	end
	if open.HEALER > 0 then
		tinsert(parts, "healer")
	end
	if open.DAMAGER > 0 then
		tinsert(parts, open.DAMAGER .. " DPS")
	end
	if #parts == 0 then
		return "Every role is covered"
	end
	return "Still need " .. table.concat(parts, ", ")
end

local DUNGEON_BANNER = "groupfinder-background-dungeons"

-- The one that Blizzard has for raids of this expansion.
local function GetRaidBanner()
	local banner = "groupfinder-background-raids-" .. (LFG_LIST_PER_EXPANSION_TEXTURES[LFGListUtil_GetCurrentExpansion()] or "classic")
	return C_Texture.GetAtlasInfo(banner) and banner or DUNGEON_BANNER
end

local function UpdateListed(listing)
	local applicants, open, problem = Data.GetApplicants(listing)
	local card = pane.Card
	card.Art:SetDungeon(Data.GetPlace(listing))
	card.Title:SetText(listing.title)
	card.Sub:SetText(listing.activityName)
	local members = Data.GetOwnMembers()
	card.Counts:SetShown(listing.isRaid)
	for _, slot in ipairs(card.Slots) do
		slot:SetShown(not listing.isRaid)
	end
	if listing.isRaid then
		card.Counts:SetCounts(Data.CountRoles(members))
		card.Need:SetText(("%d of %d players"):format(#members, listing.maxMembers))
	else
		ns.SearchPane.SetSlots(card.Slots, members)
		card.Need:SetText(GetNeedText(open))
	end
	card.Banner.Texture:SetAtlas(listing.isRaid and GetRaidBanner() or DUNGEON_BANNER)
	if problem then
		return {}, "Applicants are hidden during an active key, a PvP match or a boss fight."
	end

	local rows, count, headerShown = {}, 0, false
	for _, applicant in ipairs(applicants) do
		if applicant.status == "applied" then
			count = count + 1
			if not applicant.fits and not headerShown then
				headerShown = true
				tinsert(rows, { kind = "header", text = listing.isRaid and "No room in the raid" or "No open spot for this role" })
			end
		end
		tinsert(rows, { kind = "applicant", applicant = applicant })
	end
	return rows, #rows == 0 and "No applicants yet." or nil, count
end

local function GetProgressText(lockout)
	return ("Your lockout: %d/%d defeated"):format(lockout.numDefeated, lockout.numBosses)
end

-- The page to list a raid: my lockouts, to go on with one.
local function UpdateRaidPage()
	local rows = {}
	for _, mine in ipairs(Raids.GetMyLockouts()) do
		local key = Keys.FromRaid(mine.choice)
		key.progress = GetProgressText(mine.lockout)
		tinsert(rows, { kind = "key", key = key })
	end
	return rows, #rows == 0 and "You have no raid lockout this week. Choose any raid above." or nil
end

-- The page to list a key: the keys of the group, to choose from.
local function UpdateKeyPage()
	if Data.IsRaid() then
		return UpdateRaidPage()
	end
	local rows = {}
	local keys, without = Keys.GetGroupKeys()
	for _, key in ipairs(keys) do
		tinsert(rows, { kind = "key", key = key })
	end
	if #without > 0 then
		tinsert(rows, { kind = "header", text = "No key known for " .. table.concat(without, ", ") })
	end
	return rows, #rows == 0 and "You have no key. Choose any dungeon above." or nil
end

-- Only the roles my class can play, centred.
local function UpdateRoles()
	local available, picked = Data.GetPickedRoles()
	local shown = {}
	for _, role in ipairs(Data.ROLES) do
		local button = pane.SignUp.Roles[role]
		button:SetShown(available[role])
		button.Check:SetChecked(picked[role])
		if available[role] then
			tinsert(shown, button)
		end
	end
	local width = #shown * (ROLE_SIZE + ROLE_GAP) - ROLE_GAP
	for index, button in ipairs(shown) do
		button:SetPoint("TOPLEFT", pane.SignUp, "TOP", (index - 1) * (ROLE_SIZE + ROLE_GAP) - width / 2, -6)
	end
end

-- Roles my class cannot play keep what the game has for them.
local function SaveRoles()
	local available = Data.GetPickedRoles()
	local leader, tank, healer, damage = GetLFGRoles()
	local function Get(role, saved)
		if available[role] then
			return pane.SignUp.Roles[role].Check:GetChecked()
		end
		return saved
	end
	SetLFGRoles(leader, Get("TANK", tank), Get("HEALER", healer), Get("DAMAGER", damage))
	ns.Refresh()
end

local function UpdateListRaid(row)
	local mine = Raids.GetMyLockouts()[1]
	local raid = mine and mine.choice.raid or Raids.GetAll()[1]
	row.Art:SetDungeon(raid)
	row.Sub:SetText(mine and ("%s: %d/%d defeated"):format(mine.choice.fullName, mine.lockout.numDefeated, mine.lockout.numBosses)
		or "You have no raid lockout this week.")
end

local function UpdateUnlisted()
	UpdateRoles()
	local isRaid = Data.IsRaid()
	local key = not isRaid and Keys.GetOwnKey()
	local row = pane.ListKey
	row.Title:SetText(isRaid and "List a raid?" or "List a key?")
	if isRaid then
		UpdateListRaid(row)
	elseif key then
		row.Art:SetDungeon(key.dungeon)
		row.Sub:SetText(("Your key: +%d %s"):format(key.level, key.dungeonName))
	else
		row.Art:SetDungeon({ texture = KEYSTONE_ICON })
		row.Sub:SetText("You have no key, but you can list another one.")
	end

	local rows, count = {}, 0 -- count: still waiting for an answer
	local applications, problem = Data.GetApplications()
	if problem then
		return rows, "Applications are hidden during an active key, a PvP match or a boss fight."
	end
	for _, application in ipairs(applications) do
		count = count + (application.status == "applied" and 1 or 0)
		tinsert(rows, { kind = "application", application = application })
	end
	if #rows > 0 then
		tinsert(rows, 1, { kind = "header", text = count > 0 and ("My applications (%d pending)"):format(count) or "My applications" })
	end
	return rows, #rows == 0 and "You have not signed up for a group yet." or nil
end

function ApplicantPane.Update()
	local listing, listingProblem = Data.GetListing()
	local isListed = C_LFGList.HasActiveEntryInfo()
	if isListed then
		KeyForm.Close()
	end
	local rows, message, count
	local top = pane.Card
	if listing then
		rows, message, count = UpdateListed(listing)
	elseif listingProblem or isListed then
		rows, message = {}, "Your listing is hidden during an active key, a PvP match or a boss fight."
	elseif KeyForm.IsOpen() then
		top = KeyForm.frame
		rows, message = UpdateKeyPage()
	else
		top = pane.SignUp
		rows, message = UpdateUnlisted()
	end

	pane.Card:SetShown(isListed)
	pane.SignUp:SetShown(top == pane.SignUp)
	pane.ListKey:SetShown(top == pane.SignUp)
	pane.Message:SetText(message or "")
	pane.List:SetRows(rows)
	local showFooter = isListed and not LFGListUtil_IsEntryEmpowered()
	pane.Footer:SetShown(showFooter)
	pane.List:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -6)
	pane.List:SetPoint("BOTTOMRIGHT", -4, top == pane.SignUp and LIST_KEY_HEIGHT + 14 or showFooter and 28 or 8)

	pane.tabLabel = isListed and "Applicants" or KeyForm.IsOpen() and (Data.IsRaid() and "List a raid" or "List a key") or "Applications"
	pane.tabCount = count or 0
end

-- Label and count for the tab.
function ApplicantPane.GetTab()
	return pane.tabLabel or "Applicants", pane.tabCount or 0
end

function ApplicantPane.Create(parent)
	pane = CreateFrame("Frame", nil, parent)
	ApplicantPane.frame = pane

	local card = CreateFrame("Frame", nil, pane)
	pane.Card = card
	card:SetHeight(70)
	card:SetPoint("TOPLEFT", 8, -8)
	card:SetPoint("TOPRIGHT", -8, -8)
	-- The banner of Blizzard's applicant list, cut to the height of the card.
	card:SetClipsChildren(true)
	card.Banner = CreateFrame("Frame", nil, card)
	card.Banner:SetAllPoints()
	card.Banner:SetFrameLevel(card:GetFrameLevel())
	card.Banner.Texture = card.Banner:CreateTexture(nil, "BACKGROUND")
	card.Banner.Texture:SetAtlas(DUNGEON_BANNER)
	card.Banner.Texture:SetPoint("LEFT")
	card.Banner.Texture:SetPoint("RIGHT")
	card.Banner.Texture:SetHeight(98)
	card.Art = UI.DungeonIcon(card, 34)
	card.Art:SetPoint("TOPLEFT", 7, -6)
	card.Slots = {}
	for index = 1, 5 do
		local slot = UI.RoleSlot(card, 18)
		slot:SetPoint("TOPRIGHT", -8 - (5 - index) * 20, -12)
		card.Slots[index] = slot
	end
	card.Counts = UI.RoleCounts(card, 16)
	card.Counts:SetPoint("TOPRIGHT", -8, -13)
	card.Title = UI.Text(card, "GameFontNormal", "gold")
	card.Title:SetPoint("TOPLEFT", 46, -7)
	card.Title:SetPoint("RIGHT", card.Slots[1], "LEFT", -8, 0)
	card.Sub = UI.Text(card, "GameFontHighlightSmall", "muted")
	card.Sub:SetPoint("TOPLEFT", 46, -24)
	card.Sub:SetPoint("RIGHT", card.Slots[1], "LEFT", -8, 0)
	card.Need = UI.Text(card, "GameFontHighlightSmall", "white")
	card.Need:SetPoint("BOTTOMLEFT", 8, 9)

	local signUp = CreateFrame("Frame", nil, pane)
	pane.SignUp = signUp
	signUp:SetHeight(94)
	signUp:SetPoint("TOPLEFT", 8, -8)
	signUp:SetPoint("TOPRIGHT", -8, -8)
	UI.RowSkin(signUp)
	signUp.Roles = {}
	for _, role in ipairs(Data.ROLES) do
		signUp.Roles[role] = UI.RoleCheck(signUp, role, ROLE_SIZE, SaveRoles)
	end
	-- The border of the note is 5 wider than the frame on every side.
	signUp.NoteAnchor = CreateFrame("Frame", nil, signUp)
	signUp.NoteAnchor:SetPoint("BOTTOMLEFT", 13, 11)
	signUp.NoteAnchor:SetPoint("BOTTOMRIGHT", -13, 11)
	signUp.NoteAnchor:SetHeight(28)
	-- In the margin that Blizzard leaves for a scroll bar. Addons cannot write in
	-- the note, but they can have the game clear it.
	signUp.ClearNote = UI.ClearButton(signUp, function()
		C_LFGList.ClearApplicationTextFields()
	end)
	signUp.ClearNote:SetPoint("RIGHT", signUp.NoteAnchor, "RIGHT", 1, 0)
	UI.Tooltip(signUp.ClearNote, "Clear the note")
	local note = LFGListApplicationDialog.Description.EditBox
	local function UpdateClearNote()
		signUp.ClearNote:SetShown(note:GetText() ~= "")
	end
	note:HookScript("OnTextChanged", UpdateClearNote)
	UpdateClearNote()

	local row = CreateFrame("Button", nil, pane)
	pane.ListKey = row
	row:SetHeight(LIST_KEY_HEIGHT)
	row:SetPoint("BOTTOMLEFT", 8, 8)
	row:SetPoint("BOTTOMRIGHT", -8, 8)
	UI.RowSkin(row, true)
	row:SetScript("OnClick", function()
		UI.PlayClick()
		KeyForm.Open()
	end)
	row.Art = UI.DungeonIcon(row, 36)
	row.Art:SetPoint("LEFT", 6, 0)
	row.Title = UI.Text(row, "GameFontNormal", "gold")
	row.Title:SetPoint("TOPLEFT", 50, -9)
	row.Sub = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Sub:SetPoint("TOPLEFT", 50, -27)
	row.Sub:SetPoint("RIGHT", -24, 0)
	row.Arrow = row:CreateTexture(nil, "ARTWORK")
	row.Arrow:SetAtlas("common-icon-forwardarrow")
	row.Arrow:SetSize(14, 14)
	row.Arrow:SetPoint("RIGHT", -8, 0)

	local form = KeyForm.Create(pane)
	form:SetPoint("TOPLEFT", 8, -8)
	form:SetPoint("TOPRIGHT", -8, -8)
	pane.KeyForm = form

	pane.List = UI.List(pane, { extent = GetExtent, create = CreateRow, update = UpdateRow })
	pane.List:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -6)
	pane.List:SetPoint("BOTTOMRIGHT", -4, 28)

	pane.Message = UI.Text(pane, "GameFontHighlight", "muted", "CENTER")
	pane.Message:SetWordWrap(true)
	pane.Message:SetWidth(260)
	pane.Message:SetPoint("TOP", pane.List, "TOP", 0, -50)

	pane.Footer = UI.Text(pane, "GameFontHighlightSmall", "muted")
	pane.Footer:SetPoint("BOTTOMLEFT", 10, 8)
	pane.Footer:SetText("Only the leader or an assistant can invite.")

	-- Countdown on my applications
	pane:SetScript("OnShow", function(self)
		self.ticker = self.ticker or C_Timer.NewTicker(1, function()
			if not C_LFGList.HasActiveEntryInfo() then
				self.List.ScrollBox:ForEachFrame(function(row)
					if row.data and row.data.kind == "application" then
						UpdateApplication(row, row.data.application)
					end
				end)
			end
		end)
	end)
	pane:SetScript("OnHide", function(self)
		if self.ticker then
			self.ticker:Cancel()
			self.ticker = nil
		end
	end)
	return pane
end
