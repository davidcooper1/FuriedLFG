local addonName, ns = ...

-- The form to list a party member's key, in place of the card on the first tab.
--
-- Blizzard's own listing form cannot be opened on a dungeon the addon picks:
-- it then fills in the title with a function that addons may not call. So this
-- form makes the listing itself, from the click on its button. The title field
-- is Blizzard's, moved here by SplitPane.lua, because the game takes the title
-- from that field only and addons cannot write in it.

local UI, Data, Keys = ns.UI, ns.Data, ns.Keys
local KeyForm = {}
ns.KeyForm = KeyForm

local PLAYSTYLES = { "Learning", "FunRelaxed", "FunSerious", "Expert" }

local form
local playstyle -- the last one picked

local function SetMessage(text, color)
	form.Message:SetText(text)
	form.Message:SetTextColor(UI.Color(color or "muted"))
end

local function CreateListing()
	local key = form.key
	local problem = Keys.GetProblem(key)
	if not problem and not playstyle then
		problem = GROUP_FINDER_PLAYSTYLE_REQUIRED
	end
	if problem then
		SetMessage(problem, "warning")
		return
	end
	local category = C_LFGList.GetLfgCategoryInfo(GROUP_FINDER_CATEGORY_ID_DUNGEONS)
	local activity = C_LFGList.GetActivityInfoTable(form.selectedActivity)
	local created = C_LFGList.CreateListing({
		activityIDs = { form.selectedActivity },
		generalPlaystyle = playstyle,
		isCrossFactionListing = category.allowCrossFaction and activity.allowCrossFaction,
	})
	if created then
		form.List:Disable()
		SetMessage(LFG_LIST_CREATING_ENTRY)
	else
		SetMessage(LFG_LIST_MUST_HAVE_NAME, "warning")
	end
end

function KeyForm.IsOpen()
	return form.key ~= nil
end

function KeyForm.Open(key)
	C_LFGList.ClearCreationTextFields()
	form.key = key
	-- Blizzard's title field looks these up on its parent.
	form.selectedActivity = Data.GetKeystoneActivity(key.dungeon)
	form.selectedCategory = GROUP_FINDER_CATEGORY_ID_DUNGEONS
	form.Art:SetDungeon(key.dungeon)
	form.Title:SetText(("+%d %s"):format(key.level, key.dungeonName))
	form.Sub:SetText(key.owner)
	form.List:Enable()
	SetMessage(("Put +%d in the title. Edit sets the other requirements later."):format(key.level))
	form:Show()
	ns.Refresh()
end

function KeyForm.Close()
	if form.key then
		form.key = nil
		form:Hide()
		ns.Refresh()
	end
end

-- The game refused the listing after all.
function KeyForm.OnFailed()
	if form.key then
		form.List:Enable()
		SetMessage("The game did not accept this listing.", "warning")
	end
end

function KeyForm.Create(parent)
	form = CreateFrame("Frame", nil, parent)
	KeyForm.frame = form
	form:Hide()
	form:SetHeight(146)
	UI.RowSkin(form)

	form.Art = UI.DungeonIcon(form, 34)
	form.Art:SetPoint("TOPLEFT", 7, -6)
	form.Title = UI.Text(form, "GameFontNormal", "gold")
	form.Title:SetPoint("TOPLEFT", 46, -7)
	form.Title:SetPoint("RIGHT", -8, 0)
	form.Sub = UI.Text(form, "GameFontHighlightSmall", "muted")
	form.Sub:SetPoint("TOPLEFT", 46, -24)

	form.NameLabel = UI.Text(form, "GameFontNormalSmall", "gold")
	form.NameLabel:SetPoint("TOPLEFT", 8, -53)
	form.NameLabel:SetText(LFG_LIST_TITLE)
	form.NameAnchor = CreateFrame("Frame", nil, form)
	form.NameAnchor:SetPoint("TOPLEFT", 80, -48)
	form.NameAnchor:SetPoint("TOPRIGHT", -10, -48)
	form.NameAnchor:SetHeight(22)

	form.StyleLabel = UI.Text(form, "GameFontNormalSmall", "gold")
	form.StyleLabel:SetPoint("TOPLEFT", 8, -79)
	form.StyleLabel:SetText("Playstyle")
	form.Style = CreateFrame("DropdownButton", nil, form, "WowStyle1DropdownTemplate")
	form.Style:SetWidth(150)
	form.Style:SetPoint("TOPLEFT", 74, -73)
	form.Style:SetDefaultText("Choose one")
	form.Style:SetupMenu(function(_, root)
		for index, name in ipairs(PLAYSTYLES) do
			root:CreateRadio(_G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. index],
				function(value) return playstyle == value end,
				function(value) playstyle = value end,
				Enum.LFGEntryGeneralPlaystyle[name])
		end
	end)

	form.Message = UI.Text(form, "GameFontHighlightSmall", "muted")
	form.Message:SetPoint("TOPLEFT", 8, -102)
	form.Message:SetPoint("RIGHT", -8, 0)

	form.List = UI.ActionButton(form, LIST_GROUP, 110, CreateListing)
	form.List:SetPoint("BOTTOMRIGHT", -8, 5)
	form.Cancel = UI.ActionButton(form, CANCEL, 80, KeyForm.Close)
	form.Cancel:SetPoint("RIGHT", form.List, "LEFT", -4, 0)
	return form
end
