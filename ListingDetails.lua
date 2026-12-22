local addonName, ns = ...

-- A panel inside the Group Finder, right of the search results, that shows the selected
-- Dungeons listing: its name, the dungeon, and who fills the Tank, Healer and
-- three DPS slots.
--
-- The panel only reads data and is not protected. It hooks
-- LFGListSearchPanel_UpdateResults with hooksecurefunc, which every
-- selection change goes through (select, clear, delist, new search).

local PANEL_WIDTH = 250 -- extra width added to the Group Finder window
local ICON_SIZE = 32
local EMPTY_ATLAS = "communities-icon-addgroupplus"
local NOT_FILLED_TEXT = "Not filled"
local HIDDEN_TEXT = "Group details are hidden right now (Mythic+ key, PvP match or boss fight)."
local NO_SELECTION_TEXT = "Select a listing to see its group."
local DPS_SLOTS = 3

local panel

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- classFilename -> classID, built once.
local classIDs
local function GetClassID(classFilename)
	if not classIDs then
		classIDs = {}
		for classID = 1, GetNumClasses() do
			local _, classFile = GetClassInfo(classID)
			if classFile then
				classIDs[classFile] = classID
			end
		end
	end
	return classIDs[classFilename]
end

local GetNumSpecs = (C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID)
	or GetNumSpecializationsForClassID

-- GetSearchResultPlayerInfo gives the localized spec name but no spec ID, so
-- match the name against the class's specs to find the icon.
local function GetSpecIcon(classFilename, specName)
	local classID = classFilename and GetClassID(classFilename)
	if not classID or not specName then
		return nil
	end
	for index = 1, GetNumSpecs(classID) or 0 do
		local _, name, _, icon = GetSpecializationInfoForClassID(classID, index)
		if name == specName then
			return icon
		end
	end
	return nil
end

local function CreateSlot(parent)
	local slot = CreateFrame("Frame", nil, parent)
	slot:SetSize(PANEL_WIDTH - 40, ICON_SIZE)

	slot.Icon = slot:CreateTexture(nil, "ARTWORK")
	slot.Icon:SetSize(ICON_SIZE, ICON_SIZE)
	slot.Icon:SetPoint("LEFT")

	slot.Name = slot:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	slot.Name:SetPoint("LEFT", slot.Icon, "RIGHT", 8, 0)
	slot.Name:SetPoint("RIGHT")
	slot.Name:SetJustifyH("LEFT")
	slot.Name:SetWordWrap(false)
	return slot
end

local function SetSlotEmpty(slot)
	slot.Icon:SetTexCoord(0, 1, 0, 1)
	slot.Icon:SetAtlas(EMPTY_ATLAS)
	slot.Name:SetText(NOT_FILLED_TEXT)
	slot.Name:SetTextColor(GRAY_FONT_COLOR:GetRGB())
end

local function SetSlotMember(slot, member, leaderName)
	local icon = GetSpecIcon(member.classFilename, member.specName)
	if icon then
		slot.Icon:SetTexture(icon)
		slot.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	else
		slot.Icon:SetTexCoord(0, 1, 0, 1)
		slot.Icon:SetAtlas("groupfinder-icon-class-" .. string.lower(member.classFilename or ""))
	end

	-- name is optional in GetSearchResultPlayerInfo. Fall back to the
	-- leader's name for the leader, else to the spec and class.
	local name = member.name
	if not name and member.isLeader then
		name = leaderName
	end
	if not name then
		if member.specName then
			name = LFG_LIST_TOOLTIP_CLASS_ROLE:format(member.className, member.specName)
		else
			name = member.className
		end
	end
	slot.Name:SetText(name)

	local color = RAID_CLASS_COLORS[member.classFilename] or NORMAL_FONT_COLOR
	slot.Name:SetTextColor(color.r, color.g, color.b)
end

local function CreateSection(parent, title, numSlots)
	local section = CreateFrame("Frame", nil, parent)
	section:SetSize(PANEL_WIDTH - 40, 20 + numSlots * (ICON_SIZE + 4))

	section.Title = section:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	section.Title:SetPoint("TOPLEFT")
	section.Title:SetText(title)

	section.Slots = {}
	local previous = section.Title
	for index = 1, numSlots do
		local slot = CreateSlot(section)
		slot:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -4)
		section.Slots[index] = slot
		previous = slot
	end
	return section
end

-- The Group Finder window is widened by PANEL_WIDTH while the panel is shown
-- and set back to Blizzard's base width when it hides. Blizzard itself sets
-- PVEFrame's width per tab in PVEFrame_ShowFrame, before the tab's panels are
-- shown, so our OnShow runs after it and wins.
local function GetWideWidth()
	return PVE_FRAME_BASE_WIDTH + PANEL_WIDTH
end

local function WidenGroupFinder()
	if PVEFrame:GetWidth() ~= GetWideWidth() then
		PVEFrame:SetWidth(GetWideWidth())
	end
end

local function RestoreGroupFinder()
	if PVEFrame:GetWidth() == GetWideWidth() then
		PVEFrame:SetWidth(PVE_FRAME_BASE_WIDTH)
	end
end

local function CreatePanel()
	-- An inset in the space the wider window adds, right of the search
	-- results, matching the Group Finder's own left inset.
	local frame = CreateFrame("Frame", "FuriedLFGListingDetails", LFGListFrame.SearchPanel, "InsetFrameTemplate")
	frame:SetPoint("TOPLEFT", PVEFrame, "TOPLEFT", PVE_FRAME_BASE_WIDTH + 2, -24)
	frame:SetPoint("BOTTOMRIGHT", PVEFrame, "BOTTOMRIGHT", -6, 4)

	local inset = frame
	local width = PANEL_WIDTH - 40

	frame.Header = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	frame.Header:SetPoint("TOPLEFT", inset, "TOPLEFT", 12, -12)
	frame.Header:SetWidth(width)
	frame.Header:SetJustifyH("LEFT")
	frame.Header:SetMaxLines(2)

	frame.SubHeader = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	frame.SubHeader:SetPoint("TOPLEFT", frame.Header, "BOTTOMLEFT", 0, -4)
	frame.SubHeader:SetWidth(width)
	frame.SubHeader:SetJustifyH("LEFT")
	frame.SubHeader:SetMaxLines(2)

	frame.Tank = CreateSection(frame, TANK, 1)
	frame.Tank:SetPoint("TOPLEFT", frame.SubHeader, "BOTTOMLEFT", 0, -16)

	frame.Healer = CreateSection(frame, HEALER, 1)
	frame.Healer:SetPoint("TOPLEFT", frame.Tank, "BOTTOMLEFT", 0, -12)

	frame.DPS = CreateSection(frame, "DPS", DPS_SLOTS)
	frame.DPS:SetPoint("TOPLEFT", frame.Healer, "BOTTOMLEFT", 0, -12)

	frame.Message = frame:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	frame.Message:SetPoint("TOPLEFT", inset, "TOPLEFT", 12, -12)
	frame.Message:SetWidth(width)
	frame.Message:SetJustifyH("LEFT")

	frame:SetScript("OnShow", function()
		WidenGroupFinder()
		ns.UpdateListingDetails()
	end)
	frame:SetScript("OnHide", RestoreGroupFinder)
	return frame
end

local function ShowMessage(text)
	panel.Header:Hide()
	panel.SubHeader:Hide()
	panel.Tank:Hide()
	panel.Healer:Hide()
	panel.DPS:Hide()
	panel.Message:SetText(text)
	panel.Message:Show()
end

local function ShowListing(resultID)
	local info = C_LFGList.GetSearchResultInfo(resultID)
	if not info then
		return false
	end
	if IsSecret(info.activityIDs) or IsSecret(info.numMembers) then
		ShowMessage(HIDDEN_TEXT)
		return true
	end

	panel.Header:SetText(info.name)
	local activityID = info.activityIDs and info.activityIDs[1]
	panel.SubHeader:SetText(activityID and C_LFGList.GetActivityFullName(activityID, nil, info.isWarMode) or "")

	local tanks, healers, dps = {}, {}, {}
	for index = 1, info.numMembers do
		local member = C_LFGList.GetSearchResultPlayerInfo(resultID, index)
		if member then
			if IsSecret(member.assignedRole) then
				ShowMessage(HIDDEN_TEXT)
				return true
			end
			if member.assignedRole == "TANK" then
				tinsert(tanks, member)
			elseif member.assignedRole == "HEALER" then
				tinsert(healers, member)
			elseif member.assignedRole == "DAMAGER" then
				tinsert(dps, member)
			end
		end
	end

	local leaderName = info.leaderName
	local function Fill(section, members)
		for index, slot in ipairs(section.Slots) do
			local member = members[index]
			if member then
				SetSlotMember(slot, member, leaderName)
			else
				SetSlotEmpty(slot)
			end
		end
		section:Show()
	end
	Fill(panel.Tank, tanks)
	Fill(panel.Healer, healers)
	Fill(panel.DPS, dps)

	panel.Message:Hide()
	panel.Header:Show()
	panel.SubHeader:Show()
	return true
end

function ns.UpdateListingDetails()
	if not panel then
		return
	end
	-- SearchPanel.categoryID, not CategorySelection.selectedCategory: Browse Groups
	-- from a listed group sets only the search panel's category.
	if LFGListFrame.SearchPanel.categoryID ~= GROUP_FINDER_CATEGORY_ID_DUNGEONS then
		panel:Hide()
		return
	end
	panel:Show()
	WidenGroupFinder()

	local resultID = LFGListFrame.SearchPanel.selectedResult
	if not resultID then
		ShowMessage(NO_SELECTION_TEXT)
		return
	end

	-- Any value we did not expect to be secret would raise an error on
	-- comparison; show the hidden message instead of an error popup.
	local ok, shown = pcall(ShowListing, resultID)
	if not ok then
		ns.Debug("listing details failed:", shown)
		ShowMessage(HIDDEN_TEXT)
	elseif not shown then
		ShowMessage(NO_SELECTION_TEXT)
	end
end

local installed = false
local function Install()
	if installed or not LFGListFrame then
		return
	end
	installed = true
	panel = CreatePanel()
	hooksecurefunc("LFGListSearchPanel_UpdateResults", function(searchPanel)
		if searchPanel == LFGListFrame.SearchPanel and searchPanel:IsVisible() then
			ns.UpdateListingDetails()
		end
	end)
	ns.Debug("listing details panel installed")
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
frame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local name = ...
		if name == "Blizzard_GroupFinder" or name == addonName then
			Install()
		end
	elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
		-- Members joining or leaving the selected listing.
		local resultID = ...
		if panel and panel:IsVisible() and resultID == LFGListFrame.SearchPanel.selectedResult then
			ns.UpdateListingDetails()
		end
	end
end)

if C_AddOns.IsAddOnLoaded("Blizzard_GroupFinder") then
	Install()
end
