local addonName, ns = ...

-- Lets group members who are not the leader browse other groups while their
-- own group is listed. Blizzard only shows the Browse Groups button (and the
-- Back to Group button on the search panel) to the leader; this shows them to
-- everyone in a listed group. Sign Up stays disabled for non-leaders because
-- Blizzard's own LFGListSearchPanel_UpdateButtonStatus checks
-- LFGListUtil_IsAppEmpowered().
--
-- Only Show/Hide is called on Blizzard's buttons. Their OnClick handlers stay
-- Blizzard's, so the search started from a click is not tainted by this file.

local function IsListedNonLeader()
	return C_LFGList.HasActiveEntryInfo()
		and IsInGroup(LE_PARTY_CATEGORY_HOME)
		and not UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME)
end

local function OnApplicationViewerUpdateInfo(viewer)
	if not IsListedNonLeader() then
		return
	end
	-- RemoveEntryButton is hidden for non-leaders, so the button's default
	-- BOTTOMLEFT anchor from LFGList.xml is free.
	viewer.BrowseGroupsButton:Show()
end

local function OnSearchPanelUpdateButtonStatus(panel)
	if not IsListedNonLeader() then
		return
	end
	panel.BackButton:Hide()
	panel.BackToGroupButton:Show()
end

-- Blizzard's LFGListFrame_IsPanelValid treats every panel except the
-- applicant list as invalid while the group is listed, and
-- LFGListFrame_FixPanelValid runs on LFG_LIST_ACTIVE_ENTRY_UPDATE and
-- LFG_LIST_AVAILABILITY_UPDATE. Those fire while a non-leader is browsing, so
-- the search panel gets swapped back to the applicant list. Remember that the
-- player chose to browse, and put the search panel back after such a swap.
--
-- Restoring calls LFGListFrame_SetActivePanel from addon code, which taints
-- LFGListFrame.activePanel until the next panel change made by a click.
local browsing = false

local function OnSearchPanelShow()
	-- The split pane also shows this panel underneath itself while the applicant
	-- list is the active one. That is not browsing.
	browsing = IsListedNonLeader() and LFGListFrame.activePanel == LFGListFrame.SearchPanel
end

local function StopBrowsing()
	browsing = false
end

local function OnFixPanelValid(lfgFrame)
	if not browsing then
		return
	end
	local searchPanel = lfgFrame.SearchPanel
	if not IsListedNonLeader()
		-- A tab switch (PvE/PvP) changes baseFilters; let Blizzard handle it.
		or lfgFrame.baseFilters ~= searchPanel.preferredFilters then
		browsing = false
		return
	end
	if ns.Data.IsHidden() then
		-- Showing the search panel from here would make it read secret listings.
		browsing = false
		return
	end
	if lfgFrame.activePanel == lfgFrame.ApplicationViewer then
		ns.Debug("kept the search panel open after a panel reset")
		LFGListFrame_SetActivePanel(lfgFrame, searchPanel)
	end
end

local hooked = false
local function InstallHooks()
	if hooked or not LFGListFrame then
		return
	end
	hooked = true
	hooksecurefunc("LFGListApplicationViewer_UpdateInfo", OnApplicationViewerUpdateInfo)
	hooksecurefunc("LFGListSearchPanel_UpdateButtonStatus", OnSearchPanelUpdateButtonStatus)
	hooksecurefunc("LFGListFrame_FixPanelValid", OnFixPanelValid)
	LFGListFrame.SearchPanel:HookScript("OnShow", OnSearchPanelShow)
	LFGListFrame.SearchPanel.BackToGroupButton:HookScript("OnClick", StopBrowsing)
	LFGListFrame:HookScript("OnHide", StopBrowsing)
	ns.Debug("listed search hooks installed")
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("LFG_LIST_SEARCH_FAILED")
frame:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
frame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local name = ...
		if name == "Blizzard_GroupFinder" or name == addonName then
			InstallHooks()
		end
	elseif event == "LFG_LIST_SEARCH_FAILED" then
		ns.Debug("search failed, reason=" .. tostring((...)),
			IsListedNonLeader() and "(listed, not leader)" or "")
	elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
		if IsListedNonLeader() then
			local total = C_LFGList.GetFilteredSearchResults()
			ns.Debug("search results received while listed and not leader:", total)
		end
	end
end)

if C_AddOns.IsAddOnLoaded("Blizzard_GroupFinder") then
	InstallHooks()
end
