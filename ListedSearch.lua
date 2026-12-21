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

local hooked = false
local function InstallHooks()
	if hooked or not LFGListFrame then
		return
	end
	hooked = true
	hooksecurefunc("LFGListApplicationViewer_UpdateInfo", OnApplicationViewerUpdateInfo)
	hooksecurefunc("LFGListSearchPanel_UpdateButtonStatus", OnSearchPanelUpdateButtonStatus)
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
