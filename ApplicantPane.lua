local addonName, ns = ...

-- Right half of the split pane, first tab. While the group is listed it shows
-- the listing and its applicants. Otherwise it shows the groups I applied to
-- and a card to list my own key.
--
-- Edit, Delist, Auto Accept and Start a Group are Blizzard's own buttons,
-- moved here by SplitPane.lua.

local UI, Data = ns.UI, ns.Data
local ApplicantPane = {}
ns.ApplicantPane = ApplicantPane

local MEMBER_HEIGHT = 38
local HEADER_HEIGHT = 20
local TOGETHER_HEIGHT = 15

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
	elseif data.kind == "application" then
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

	line.Role = UI.RoleSlot(line, 24)
	line.Role:SetPoint("LEFT", 7, 0)

	line.Best = UI.Text(line, "GameFontHighlightSmall", "muted", "RIGHT")
	line.Best:SetPoint("BOTTOMRIGHT", -6, 6)
	line.Rating = UI.Text(line, "GameFontHighlightSmall", nil, "RIGHT")
	line.Rating:SetPoint("TOPRIGHT", -6, -6)

	-- Other roles this person offered. Click one to bring them in that role.
	line.Others = {}
	for otherIndex = 1, 2 do
		local other = UI.RoleSlot(line, 20, true)
		other:SetScript("OnClick", function(self)
			UI.PlayClick()
			Data.ChooseRole(row.applicantID, line.memberIdx, self.role)
			ns.Refresh()
		end)
		other:SetScript("OnEnter", function(self) UI.SetBorder(self, "selected") end)
		other:SetScript("OnLeave", function(self) UI.SetBorder(self, "border") end)
		UI.Tooltip(other, function(self)
			return "Switch to " .. string.lower(UI.ROLE_NAME[self.role])
		end)
		line.Others[otherIndex] = other
	end

	line.Name = UI.Text(line, "GameFontNormal")
	line.Name:SetPoint("TOPLEFT", 38, -5)
	line.Sub = UI.Text(line, "GameFontHighlightSmall", "muted")
	line.Sub:SetPoint("BOTTOMLEFT", 38, 6)
	return line
end

local function CreateRow(row)
	UI.Skin(row, "row", "borderDim")

	row.Header = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Header:SetPoint("BOTTOMLEFT", 4, 4)

	row.Together = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Together:SetPoint("TOPLEFT", 8, -4)
	row.Together:SetText("Applied together")

	row.Dismiss = CreateFrame("Button", nil, row, "UIPanelCloseButtonNoScripts")
	row.Dismiss:SetSize(22, 22)
	row.Dismiss:SetPoint("RIGHT", -4, 0)
	row.Dismiss:SetScript("OnClick", function()
		UI.PlayClick()
		if row.data.kind == "application" then
			C_LFGList.CancelApplication(row.data.application.id)
		else
			Data.DismissApplicant(row.data.applicant)
		end
		ns.Refresh()
	end)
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

	-- An application of mine
	row.Art = row:CreateTexture(nil, "ARTWORK")
	row.Art:SetSize(30, 30)
	row.Art:SetPoint("LEFT", 6, 0)
	row.Short = UI.Text(row, "GameFontNormalSmall", "gold", "CENTER")
	row.Short:SetPoint("CENTER", row.Art)
	row.Title = UI.Text(row, "GameFontNormal", "gold")
	row.Title:SetPoint("TOPLEFT", 44, -6)
	row.Title:SetPoint("RIGHT", -96, 0)
	row.Sub = UI.Text(row, "GameFontHighlightSmall", "muted")
	row.Sub:SetPoint("TOPLEFT", 44, -23)
	row.Sub:SetPoint("RIGHT", -96, 0)
end

local APPLICATION_PARTS = { "Art", "Short", "Title", "Sub" }

local function UpdateMember(line, member, buttonsWidth, canSwitch)
	line.Role:SetRole(member.role, member.class)
	line.Name:SetText(member.name and Ambiguate(member.name, "short") or member.className)
	local color = RAID_CLASS_COLORS[member.class] or NORMAL_FONT_COLOR
	line.Name:SetTextColor(color.r, color.g, color.b)
	local sub = member.spec .. ", " .. member.itemLevel
	if member.isLeaver then
		sub = "|A:groupfinder-icon-leaver:12:12|a " .. sub
	elseif member.isFriend then
		sub = sub .. "  |cff82c5ffFriend|r"
	end
	line.Sub:SetText(sub)

	line.Rating:SetText(Data.ColorRating(member.rating))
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
	local count = #applicant.members + GetNumGroupMembers(LE_PARTY_CATEGORY_HOME)
	if count > MAX_PARTY_MEMBERS + 1 then
		return LFG_LIST_GROUP_TOO_FULL
	elseif count + C_LFGList.GetNumInvitedApplicantMembers() > MAX_PARTY_MEMBERS + 1 then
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
	ns.SearchPane.SetArt(row.Art, row.Short, application.groupID)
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

local function UpdateRow(row, data)
	local isHeader = data.kind == "header"
	local isApplication = data.kind == "application"
	row:EnableMouse(false)
	row.Header:SetShown(isHeader)
	row.SkinFill:SetShown(not isHeader)
	for _, edge in pairs(row.SkinEdges) do
		edge:SetShown(not isHeader)
	end
	for _, part in ipairs(APPLICATION_PARTS) do
		row[part]:SetShown(isApplication)
	end
	row.Status:SetShown(not isHeader)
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

local function UpdateListed(listing)
	local applicants, open, problem = Data.GetApplicants(listing)
	local card = pane.Card
	ns.SearchPane.SetArt(card.Art, card.Short, listing.groupID)
	card.Title:SetText(listing.title)
	card.Sub:SetText(listing.activityName)
	ns.SearchPane.SetSlots(card.Slots, Data.GetOwnMembers())
	card.Need:SetText(GetNeedText(open))
	if problem then
		return {}, "Applicants are hidden during an active key, a PvP match or a boss fight."
	end

	local rows, count, headerShown = {}, 0, false
	for _, applicant in ipairs(applicants) do
		if applicant.status == "applied" then
			count = count + 1
			if not applicant.fits and not headerShown then
				headerShown = true
				tinsert(rows, { kind = "header", text = "No open spot for this role" })
			end
		end
		tinsert(rows, { kind = "applicant", applicant = applicant })
	end
	return rows, #rows == 0 and "No applicants yet." or nil, count
end

local function UpdateUnlisted()
	local activityID, groupID, level = C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel()
	local dungeon = groupID and Data.GetDungeon(groupID)
	local card = pane.Card
	ns.SearchPane.SetArt(card.Art, card.Short, groupID)
	if activityID and level and level > 0 then
		card.Title:SetText("List your +" .. level)
		card.Sub:SetText(dungeon and dungeon.name or C_LFGList.GetActivityFullName(activityID) or "")
	else
		card.Title:SetText("List your own group")
		card.Sub:SetText("Applicants show up here while you search.")
	end

	local applications, problem = Data.GetApplications()
	if problem then
		return {}, "Applications are hidden during an active key, a PvP match or a boss fight."
	end
	local rows, count = {}, 0
	for _, application in ipairs(applications) do
		count = count + (application.status == "applied" and 1 or 0)
		tinsert(rows, { kind = "application", application = application })
	end
	return rows, #rows == 0 and "You have not signed up for a group yet." or nil, count
end

function ApplicantPane.Update()
	local listing, listingProblem = Data.GetListing()
	local isListed = C_LFGList.HasActiveEntryInfo()
	local rows, message, count
	if listing then
		rows, message, count = UpdateListed(listing)
	elseif listingProblem or isListed then
		rows, message = {}, "Your listing is hidden during an active key, a PvP match or a boss fight."
	else
		rows, message, count = UpdateUnlisted()
	end

	local card = pane.Card
	for _, slot in ipairs(card.Slots) do
		slot:SetShown(isListed)
	end
	card.Need:SetShown(isListed)
	pane.Message:SetText(message or "")
	pane.List:SetRows(rows)
	pane.Footer:SetShown(isListed and not LFGListUtil_IsEntryEmpowered())

	pane.tabLabel = isListed and "Applicants" or "My applications"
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
	UI.Skin(card, "window", "border")
	card.Art = card:CreateTexture(nil, "ARTWORK")
	card.Art:SetSize(32, 32)
	card.Art:SetPoint("TOPLEFT", 7, -6)
	card.Short = UI.Text(card, "GameFontNormalSmall", "gold", "CENTER")
	card.Short:SetPoint("CENTER", card.Art)
	card.Slots = {}
	for index = 1, 5 do
		local slot = UI.RoleSlot(card, 18)
		slot:SetPoint("TOPRIGHT", -8 - (5 - index) * 20, -12)
		card.Slots[index] = slot
	end
	card.Title = UI.Text(card, "GameFontNormal", "gold")
	card.Title:SetPoint("TOPLEFT", 46, -7)
	card.Title:SetPoint("RIGHT", card.Slots[1], "LEFT", -8, 0)
	card.Sub = UI.Text(card, "GameFontHighlightSmall", "muted")
	card.Sub:SetPoint("TOPLEFT", 46, -24)
	card.Sub:SetPoint("RIGHT", card.Slots[1], "LEFT", -8, 0)
	card.Need = UI.Text(card, "GameFontHighlightSmall", "white")
	card.Need:SetPoint("BOTTOMLEFT", 8, 9)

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
