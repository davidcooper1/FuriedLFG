local addonName, ns = ...

-- The split pane: search results on the left, applicants and filters on the
-- right, in the place where the Group Finder shows either its search panel or
-- its applicant list. Only for Dungeons and the raids of the current expansion;
-- other categories keep Blizzard's panels.
--
-- Blizzard shows one panel at a time, so this is a frame of our own on top of
-- both. The two Blizzard panels stay shown underneath, because their search
-- box and their Back, Edit, Delist and Auto Accept buttons are moved into the split pane and keep working as Blizzard wrote them.

local UI, Data, Filters, Keys, Friends, Raids = ns.UI, ns.Data, ns.Filters, ns.Keys, ns.Friends, ns.Raids
local SearchPane, ApplicantPane, FilterPane, KeyForm = ns.SearchPane, ns.ApplicantPane, ns.FilterPane, ns.KeyForm

local LEFT_WIDTH, RIGHT_WIDTH, GAP = 420, 354, 6
local PANE_LEFT = 226 -- right edge of the Group Finder's own menu
local WINDOW_WIDTH = PANE_LEFT + LEFT_WIDTH + GAP + RIGHT_WIDTH + 8
local EDGE = 5
local TAB_HEIGHT = 27
local LEVEL = 100 -- above every child of Blizzard's panels
local REFRESH_DELAY = 0.1

local split
local active = false
-- The category that Start a Group was clicked for, if it has a split pane, else
-- nil. Blizzard's listing form is the active
-- panel then, and the split pane covers it. Changing the active panel from here
-- instead would taint it, and with it Blizzard's form the next time.
local startingGroup

-- Blizzard widgets on the split pane ----------------------------------------

local borrowed = {}

local function Borrow(widget, level, place)
	local entry = borrowed[widget]
	if not entry then
		entry = { points = {}, width = widget:GetWidth(), level = widget:GetFrameLevel(), parent = widget:GetParent() }
		if widget.EditBox then -- a multi-line field
			entry.editBoxWidth = widget.EditBox:GetWidth()
			entry.instructions = widget.EditBox.Instructions:GetText()
		end
		for index = 1, widget:GetNumPoints() do
			entry.points[index] = { widget:GetPoint(index) }
		end
		borrowed[widget] = entry
	end
	widget:ClearAllPoints()
	place(widget)
	widget:SetFrameLevel(split:GetFrameLevel() + level)
end

local function Return(widget)
	local entry = borrowed[widget]
	if not entry then
		return
	end
	if widget:GetParent() ~= entry.parent then
		widget:SetParent(entry.parent)
	end
	widget:ClearAllPoints()
	for _, point in ipairs(entry.points) do
		widget:SetPoint(unpack(point))
	end
	widget:SetWidth(entry.width)
	if entry.editBoxWidth then
		widget.EditBox:SetWidth(entry.editBoxWidth)
		widget.EditBox.Instructions:SetText(entry.instructions)
	end
	widget:SetFrameLevel(entry.level)
	borrowed[widget] = nil
end

local function ReturnBorrowed()
	for widget in pairs(borrowed) do
		Return(widget)
	end
end

local function BorrowWidgets()
	local searchPanel, viewer = LFGListFrame.SearchPanel, LFGListFrame.ApplicationViewer
	local left, right = SearchPane.frame, ApplicantPane.frame
	Borrow(searchPanel.SearchBox, 20, function(box)
		box:SetPoint("LEFT", left.BoxAnchor, "LEFT")
		box:SetPoint("RIGHT", left.BoxAnchor, "RIGHT")
	end)
	Borrow(searchPanel.AutoCompleteFrame, 60, function(list)
		list:SetPoint("TOPLEFT", searchPanel.SearchBox, "BOTTOMLEFT", -2, 0)
		list:SetPoint("TOPRIGHT", searchPanel.SearchBox, "BOTTOMRIGHT", -4, 0)
	end)
	Borrow(searchPanel.BackButton, 20, function(button)
		button:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 8, 4)
		button:SetWidth(80)
	end)

	-- Buttons that belong to the first tab are on level 0, below everything,
	-- while the filters are open.
	local level = ApplicantPane.frame:IsShown() and 20 or -90
	Borrow(viewer.EditButton, level, function(button)
		button:SetPoint("BOTTOMRIGHT", right.Card, "BOTTOMRIGHT", -78, 6)
		button:SetWidth(66)
	end)
	Borrow(viewer.RemoveEntryButton, level, function(button)
		button:SetPoint("BOTTOMRIGHT", right.Card, "BOTTOMRIGHT", -8, 6)
		button:SetWidth(66)
	end)
	Borrow(viewer.AutoAcceptButton, level, function(button)
		button:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 8, 4)
	end)

	-- The text fields of a listing. They go on an anchor frame inside the form,
	-- not on the form itself: Blizzard's title field runs the checks of
	-- Blizzard's own form on its parent if that has a selected activity.
	local creation = LFGListFrame.EntryCreation
	if KeyForm.IsOpen() then
		local form = KeyForm.frame
		Borrow(creation.Name, 20, function(box)
			if box:GetParent() ~= form.NameAnchor then
				box:SetParent(form.NameAnchor)
			end
			box:SetPoint("LEFT")
			box:SetPoint("RIGHT")
		end)
		Borrow(creation.Description, 20, function(box)
			if box:GetParent() ~= form.DescriptionAnchor then
				box:SetParent(form.DescriptionAnchor)
			end
			box:SetPoint("TOPLEFT")
			box:SetWidth(form.DescriptionAnchor:GetWidth())
			box.EditBox:SetWidth(form.DescriptionAnchor:GetWidth() - 18) -- as Blizzard does
		end)
	else
		Return(creation.Name)
		Return(creation.Description)
	end

	-- The note to sign up with. Blizzard's dialog has it back while it is open,
	-- which Quick Join can do at any time.
	local dialog = LFGListApplicationDialog
	if right.SignUp:IsShown() and not dialog:IsShown() then
		local anchor = right.SignUp.NoteAnchor
		Borrow(dialog.Description, 20, function(box)
			if box:GetParent() ~= anchor then
				box:SetParent(anchor)
			end
			box:SetPoint("TOPLEFT")
			box:SetWidth(anchor:GetWidth())
			box.EditBox:SetWidth(anchor:GetWidth() - 18) -- as Blizzard does
			box.EditBox.Instructions:SetText("Note (optional)")
		end)
		right.SignUp.ClearNote:SetFrameLevel(split:GetFrameLevel() + 30) -- above the note
	else
		Return(dialog.Description)
	end
end

-- Hidden listings ----------------------------------------------------------

-- During an active key, a PvP match or a boss fight the game gives listings as
-- secret values. Blizzard's own code can read those, but not when this addon
-- called it or left its mark on the frames, which a search from the split pane
-- does. Blizzard's result list would then raise an error for every group that
-- changes, several times a second. So Blizzard's frame does not get that event
-- while listings are hidden.
local CHANGED_RESULT = "LFG_LIST_SEARCH_RESULT_UPDATED"
local isPaused = false
local wasActive = false -- the split pane was open in this session

local function SetPaused(paused)
	paused = paused and wasActive
	if paused ~= isPaused then
		isPaused = paused
		if paused then
			LFGListFrame:UnregisterEvent(CHANGED_RESULT)
		else
			LFGListFrame:RegisterEvent(CHANGED_RESULT)
		end
	end
end

-- Window size ---------------------------------------------------------------

local function CanResize()
	return not (InCombatLockdown() and PVEFrame:IsProtected())
end

local function SetWindowWidth(width)
	if CanResize() and math.abs(PVEFrame:GetWidth() - width) > 0.5 then
		PVEFrame:SetWidth(width)
	end
end

-- Showing and hiding --------------------------------------------------------

-- The category if it has a split pane, else nil.
local function GetSplitCategory(categoryID, filters)
	if categoryID == GROUP_FINDER_CATEGORY_ID_DUNGEONS or Raids.IsCurrent(categoryID, filters) then
		return categoryID
	end
end

local function GetSelectedCategory()
	local selection = LFGListFrame.CategorySelection
	return GetSplitCategory(selection.selectedCategory, selection.selectedFilters)
end

-- The category the split pane should show now, or nil for Blizzard's panels.
local function GetWantedCategory()
	local lfg = LFGListFrame
	if lfg.activePanel == lfg.SearchPanel then
		return GetSplitCategory(lfg.SearchPanel.categoryID, lfg.SearchPanel.filters)
	elseif lfg.activePanel == lfg.EntryCreation then
		return startingGroup
	elseif lfg.activePanel == lfg.ApplicationViewer then
		local listing, problem = Data.GetListing()
		if listing then
			return listing.activity and GetSplitCategory(listing.activity.categoryID, listing.activity.filters)
		elseif problem and active then
			return Data.GetCategory()
		end
	end
end

-- Switches everything between dungeons and raids.
local function SetCategory(category)
	if Data.GetCategory() ~= category then
		Data.SetCategory(category)
		KeyForm.Close()
		SearchPane.OnCategoryChanged()
	end
end

local function PrepareSearchPanel()
	local lfg = LFGListFrame
	local panel, selection = lfg.SearchPanel, lfg.CategorySelection
	local category, isRaid = Data.GetCategory(), Data.IsRaid()
	if GetSplitCategory(panel.categoryID, panel.filters) ~= category then
		local listing = Data.GetListing()
		local filters = isRaid and Enum.LFGListFilter.Recommended
			or listing and listing.activity and listing.activity.filters or 0
		LFGListSearchPanel_SetCategory(panel, category, filters, lfg.baseFilters)
	end
	-- Blizzard only sends the advanced filter while this is Dungeons. It is
	-- empty after a reload with a listed group.
	if GetSelectedCategory() ~= category then
		selection.selectedCategory = category
		selection.selectedFilters = isRaid and Enum.LFGListFilter.Recommended or 0
	end
end

local function UpdateTabs()
	local onFilters = FilterPane.frame:IsShown()
	local label, count = ApplicantPane.GetTab()
	split.ApplicantTab:SetText(count > 0 and ("%s (%d)"):format(label, count) or label)
	local filters = #Filters.GetActive()
	split.FilterTab:SetText(filters > 0 and ("Filters (%d)"):format(filters) or "Filters")
	PanelTemplates_SetTab(split, onFilters and 2 or 1)
	for _, tab in ipairs({ split.ApplicantTab, split.FilterTab }) do
		PanelTemplates_TabResize(tab, 10, nil, 110)
	end
end

local function Update()
	SearchPane.Update()
	ApplicantPane.Update()
	if FilterPane.frame:IsShown() then
		FilterPane.Update()
	end
	UpdateTabs()
	BorrowWidgets()
end

-- Redraws only the first tab, at once.
function ns.UpdateFirstTab()
	if active then
		ApplicantPane.Update()
		UpdateTabs()
		BorrowWidgets()
	end
end

local function Deactivate()
	if not active then
		return
	end
	active = false
	split:Hide()
	KeyForm.Close()
	ReturnBorrowed()
	for _, panel in ipairs({ LFGListFrame.SearchPanel, LFGListFrame.ApplicationViewer }) do
		if panel ~= LFGListFrame.activePanel then
			panel:Hide()
		end
	end
	SetWindowWidth(PVE_FRAME_BASE_WIDTH)
end

local function Evaluate()
	if not split then
		return
	end
	local category = LFGListFrame:IsVisible() and GetWantedCategory()
	if not category then
		Deactivate()
		return
	end
	local isChanged = Data.GetCategory() ~= category
	SetCategory(category)
	local isHidden = Data.IsHidden()
	wasActive = true
	SetPaused(isHidden)
	if not isHidden then
		PrepareSearchPanel()
	end
	Friends.Prepare()
	if Data.IsRaid() and (isChanged or not active) then
		RequestRaidInfo() -- answered with UPDATE_INSTANCE_INFO
	end
	if not active then
		active = true
		Keys.Request()
		Friends.Request()
		-- The suggestion list starts out shown until the search text first changes.
		LFGListSearchPanel_UpdateAutoComplete(LFGListFrame.SearchPanel)
	end
	split:SetFrameLevel(LFGListFrame:GetFrameLevel() + LEVEL)
	split:Show()
	-- A panel reads its listings when it is shown.
	if not isHidden then
		LFGListFrame.SearchPanel:Show()
		LFGListFrame.ApplicationViewer:SetShown(C_LFGList.HasActiveEntryInfo())
	end
	SetWindowWidth(WINDOW_WIDTH)
	Update()
end

-- Redraws soon, once for any number of calls. Listing updates arrive many
-- times a second.
local waiting, waitingForAll = false, false
local function RefreshSoon(all)
	waitingForAll = waitingForAll or all
	if not waiting then
		waiting = true
		C_Timer.After(REFRESH_DELAY, function()
			local everything = waitingForAll
			waiting, waitingForAll = false, false
			if everything then
				ns.Measure(Evaluate)
			elseif active then
				ns.Measure(SearchPane.Update)
				if FilterPane.frame:IsShown() then
					ns.Measure(FilterPane.Update)
				end
			end
		end)
	end
end

function ns.Refresh()
	RefreshSoon(true)
end

function ns.IsSplitActive()
	return active
end

local function ShowTab(filters)
	ApplicantPane.frame:SetShown(not filters)
	FilterPane.frame:SetShown(filters)
	Evaluate()
end

-- Start a Group -------------------------------------------------------------

function ns.IsStartingGroup()
	return startingGroup ~= nil
end

-- The game appears to allow an addon one restricted call per press or release
-- of the mouse, and the click already fills in the title. So the search starts
-- when the button is pressed, the title is filled in when it is released.
local searchedOnPress = false

local function StartSearch()
	if Data.IsHidden() then
		return
	end
	PrepareSearchPanel()
	LFGListSearchPanel_Clear(LFGListFrame.SearchPanel) -- as Find a Group does
	SearchPane.Search()
end

local function OnStartGroupPress(button, mouseButton)
	local category = GetSelectedCategory()
	if mouseButton == "LeftButton" and button:IsEnabled() and category then
		searchedOnPress = true
		SetCategory(category)
		StartSearch()
	end
end

-- Runs after Blizzard's own click handler, in the same click.
local function OnStartGroupClick()
	local searched = searchedOnPress
	searchedOnPress = false
	local lfg = LFGListFrame
	local category = GetSelectedCategory()
	if lfg.activePanel ~= lfg.EntryCreation or not category then
		return
	end
	SetCategory(category)
	if not searched then -- clicked without the mouse
		StartSearch()
	end
	startingGroup = category
	lfg.EntryCreation.Name:ClearFocus()
	ShowTab(false)
	KeyForm.Open()
end

local function OnSetActivePanel()
	startingGroup = nil
	Evaluate()
end

-- Uncovers Blizzard's listing form, for groups that are not for a key.
function ns.ShowBlizzardForm()
	startingGroup = nil
	Evaluate()
	LFGListEntryCreation_UpdateValidState(LFGListFrame.EntryCreation)
end

-- Setup ---------------------------------------------------------------------

local function CreateSplit()
	split = CreateFrame("Frame", "FuriedLFGSplitPane", LFGListFrame)
	split:Hide()
	split:SetScript("OnUpdate", function(_, elapsed) ns.WatchFrame(elapsed) end)
	split:EnableMouse(true)
	-- A little larger than the panes, to cover the buttons that Blizzard's
	-- panels have on their outer edge.
	split:SetPoint("TOPLEFT", PVEFrame, "TOPLEFT", PANE_LEFT - EDGE, -22)
	split:SetPoint("BOTTOMRIGHT", PVEFrame, "BOTTOMRIGHT", -4, 3)
	split:SetFrameLevel(LFGListFrame:GetFrameLevel() + LEVEL)
	-- The insets draw at this frame's own level, so this has to go below their marble.
	local bg = split:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg:SetAllPoints()
	bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
	bg:SetHorizTile(true)
	bg:SetVertTile(true)

	local left = SearchPane.Create(split)
	left:SetPoint("TOPLEFT", EDGE, -2)
	left:SetPoint("BOTTOMLEFT", EDGE, 2)
	left:SetWidth(LEFT_WIDTH)

	local right = UI.Inset(split)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP, -TAB_HEIGHT)
	right:SetPoint("BOTTOMRIGHT", -2, 2)

	local function CreateTab(id, filters)
		local tab = CreateFrame("Button", nil, split, "PanelTopTabButtonTemplate")
		tab:SetID(id)
		tab:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			ShowTab(filters)
		end)
		return tab
	end
	split.ApplicantTab = CreateTab(1, false)
	split.FilterTab = CreateTab(2, true)
	split.ApplicantTab:SetPoint("BOTTOMLEFT", right, "TOPLEFT", 8, -2)
	split.FilterTab:SetPoint("LEFT", split.ApplicantTab, "RIGHT", 4, 0)
	PanelTemplates_SetNumTabs(split, 2)

	ApplicantPane.Create(right):SetAllPoints()
	FilterPane.Create(right):SetAllPoints()
	FilterPane.frame:Hide()
	split.Search, split.Applicants, split.Filters = left, ApplicantPane.frame, FilterPane.frame
end

local EVENTS = {
	"LFG_LIST_SEARCH_RESULTS_RECEIVED",
	"LFG_LIST_SEARCH_FAILED",
	"LFG_LIST_SEARCH_RESULT_UPDATED",
	"LFG_LIST_UPDATE_SEARCH_RESULTS",
	"SOCIAL_QUEUE_UPDATE",
	"LFG_LIST_APPLICATION_STATUS_UPDATED",
	"LFG_LIST_APPLICANT_LIST_UPDATED",
	"LFG_LIST_APPLICANT_UPDATED",
	"LFG_LIST_ACTIVE_ENTRY_UPDATE",
	"LFG_LIST_ENTRY_CREATION_FAILED",
	"LFG_ROLE_UPDATE",
	"GROUP_ROSTER_UPDATE",
	"PARTY_LEADER_CHANGED",
	"PLAYER_ROLES_ASSIGNED",
	"PLAYER_SPECIALIZATION_CHANGED",
	"PLAYER_REGEN_ENABLED",
	"UPDATE_INSTANCE_INFO",
	"ADDON_RESTRICTION_STATE_CHANGED",
}

local eventFrame = CreateFrame("Frame")

-- The event comes before a restriction starts and after it ends, and the game
-- does not give the new state until the event is over.
local function OnRestrictionChanged(restriction, state)
	if state ~= Enum.AddOnRestrictionState.Inactive and restriction ~= Enum.AddOnRestrictionType.Combat then
		SetPaused(true)
	end
	C_Timer.After(0, function()
		SetPaused(Data.IsHidden())
		if active then
			Evaluate()
		end
	end)
end

local function Install()
	if split or not LFGListFrame then
		return
	end
	CreateSplit()
	hooksecurefunc("LFGListFrame_SetActivePanel", OnSetActivePanel)
	LFGListFrame.CategorySelection.StartGroupButton:HookScript("OnMouseDown", OnStartGroupPress)
	LFGListFrame.CategorySelection.StartGroupButton:HookScript("OnClick", OnStartGroupClick)
	hooksecurefunc("LFGListSearchPanel_DoSearch", SearchPane.OnSearchStarted)
	-- Puts Delist back at its place on Blizzard's panel each time the group or the
	-- listing changes. Waiting for the next redraw would show it jump there and back.
	hooksecurefunc("LFGListApplicationViewer_UpdateInfo", function()
		if active then
			BorrowWidgets()
		end
	end)
	-- Sets the window back to the base width on every tab change.
	hooksecurefunc("PVEFrame_ShowFrame", Evaluate)
	LFGListFrame:HookScript("OnShow", Evaluate)
	LFGListFrame:HookScript("OnHide", Deactivate)
	for _, script in ipairs({ "OnShow", "OnHide" }) do
		LFGListApplicationDialog:HookScript(script, function()
			if active then
				BorrowWidgets()
			end
		end)
	end
	for _, event in ipairs(EVENTS) do
		eventFrame:RegisterEvent(event)
	end
	ns.Debug("split pane installed")
end

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local name = ...
		if name == "Blizzard_GroupFinder" or name == addonName then
			Install()
		end
		return
	end
	if event == "ADDON_RESTRICTION_STATE_CHANGED" then
		OnRestrictionChanged(...)
		return
	end
	if event == "UPDATE_INSTANCE_INFO" then
		Raids.ForgetLockouts()
		if not Data.IsRaid() then
			return
		end
	elseif event == "LFG_LIST_SEARCH_FAILED" then
		SearchPane.OnSearchFailed()
	end
	if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" and not C_LFGList.HasActiveEntryInfo() then
		Data.ClearChosenRoles()
	end
	if event == "LFG_LIST_SEARCH_RESULT_UPDATED" or event == "LFG_LIST_APPLICATION_STATUS_UPDATED" then
		Data.ForgetResult((...))
	elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" or event == "LFG_LIST_UPDATE_SEARCH_RESULTS" then
		Data.ForgetResults()
		Friends.ForgetQuickJoin()
	elseif event == "SOCIAL_QUEUE_UPDATE" then
		Friends.ForgetQuickJoin()
	end
	-- Blizzard only passes search results to its search panel while that is the
	-- active panel. With a listed group the applicant list is, and after Start a
	-- Group the menu or the listing form.
	local panel = LFGListFrame.SearchPanel
	if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" and panel ~= LFGListFrame.activePanel
		and (active or panel.searching) then
		if Data.IsHidden() then
			panel.searching = false -- the panel reads the results when it is shown again
		else
			panel:GetScript("OnEvent")(panel, event, ...)
		end
	end
	if not active then
		return
	end
	ns.CountUpdate()
	if event == "LFG_LIST_ENTRY_CREATION_FAILED" then
		KeyForm.OnFailed()
	end
	if event == "GROUP_ROSTER_UPDATE" then
		Keys.Request()
	end
	-- Another group changed: the first tab stays as it is.
	RefreshSoon(event ~= "LFG_LIST_SEARCH_RESULT_UPDATED" and event ~= "SOCIAL_QUEUE_UPDATE")
end)
