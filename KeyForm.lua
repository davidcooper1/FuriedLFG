local addonName, ns = ...

-- The page to list a key, on the first tab: a back button and the listing's
-- dungeon, title, description and playstyle. Below it, ApplicantPane.lua lists
-- the keys of the group to choose from.
--
-- Blizzard's own listing form cannot be opened on a dungeon the addon picks:
-- it then fills in the title with a function that addons may not call. So this
-- form makes the listing itself, from the click on its button. The title and
-- description fields are Blizzard's, moved here by SplitPane.lua, because the
-- game takes both texts from those fields only and addons cannot write in
-- them. Focusing them from here may make the game block typing in them, so the
-- player clicks them.
--
-- The game can write one title itself: that of the player's own key. For other
-- keys the player types it.
--
-- While the split pane shows raids, the page lists a raid instead: a "key" is then
-- a raid at one difficulty (Keys.FromRaid).

local UI, Data, Keys, Raids = ns.UI, ns.Data, ns.Keys, ns.Raids
local KeyForm = {}
ns.KeyForm = KeyForm

local PLAYSTYLES = { "Learning", "FunRelaxed", "FunSerious", "Expert" }

local form
local playstyle -- the last one picked
local titleEdited -- the player typed in the title field

local function GetFields()
	local creation = LFGListFrame.EntryCreation
	return creation.Name, creation.Description
end

local function ShowError(text)
	UIErrorsFrame:AddExternalErrorMessage(text)
end

-- What is wrong or still to do before the player presses List Group, or nil.
local function GetHint()
	local key = form.key
	if not key then
		return nil
	end
	local problem = Keys.GetProblem(key)
	local title = GetFields():GetText()
	if problem then
		return problem
	elseif not playstyle then
		return GROUP_FINDER_PLAYSTYLE_REQUIRED
	elseif title == "" then
		return key.level and ("Type a title that includes +%d."):format(key.level) or "Type a title."
	elseif key.level and not title:find("%f[%d]" .. key.level .. "%f[%D]") then
		return ("This key is +%d. Check the title."):format(key.level)
	end
end

local function CreateListing()
	local problem = Keys.GetProblem(form.key)
	if not problem and not playstyle then
		problem = GROUP_FINDER_PLAYSTYLE_REQUIRED
	end
	if problem then
		ShowError(problem)
		return
	end
	local category = C_LFGList.GetLfgCategoryInfo(Data.GetCategory())
	local activity = C_LFGList.GetActivityInfoTable(form.selectedActivity)
	local created = C_LFGList.CreateListing({
		activityIDs = { form.selectedActivity },
		generalPlaystyle = playstyle,
		isCrossFactionListing = category.allowCrossFaction and activity.allowCrossFaction,
	})
	if created then
		form.List:Disable()
	else
		ShowError(LFG_LIST_MUST_HAVE_NAME)
	end
end

-- Whether the game writes the title: for my own key, and for a raid when the text
-- fields are locked because the account has no authenticator.
local function HasGameTitle(key)
	return key.isOwn or key.isRaid and IsActivityLockedForCustomText(Data.GetCategory(), key.activityID)
end

-- Fills in the title of my own key. For another key, removes a title that was
-- filled in for mine. What the player typed stays.
local function UpdateTitle(key)
	local name, description = GetFields()
	if titleEdited and name:GetText() ~= "" then
		return
	end
	titleEdited = false
	if HasGameTitle(key) then
		C_LFGList.SetEntryTitle(key.activityID, key.groupID, nil, Enum.LFGEntryGeneralPlaystyle.None)
	elseif name:GetText() ~= "" and description.EditBox:GetText() == "" then
		C_LFGList.ClearCreationTextFields() -- clears both fields
	end
end

function KeyForm.IsOpen()
	return form.key ~= nil
end

function KeyForm.IsSelected(key)
	return form.key ~= nil and form.key.id == key.id
end

-- Changes the key of the listing. Must run from a click: the game only fills
-- in a title then.
function KeyForm.Select(key, keepTitle)
	local name, description = GetFields()
	form.key = key
	-- Blizzard's fields look these up two levels above them.
	form.selectedActivity = Keys.GetActivity(key)
	form.selectedCategory = Data.GetCategory()
	form.Dungeon:GenerateMenu()
	form.List:Enable()
	if not keepTitle then
		UpdateTitle(key)
	end
	if name:GetParent() == form.NameAnchor then
		name:UpdateEnabledState()
		description:UpdateEnabledState()
	end
	ns.Time("the key page", ns.UpdateFirstTab)
end

-- The raid that Blizzard's form has selected after Start a Group, else my first
-- lockout with bosses left.
local function GetFirstRaid()
	local choice = ns.IsStartingGroup() and Raids.GetChoice(LFGListFrame.EntryCreation.selectedActivity)
	if choice then
		return Keys.FromRaid(choice)
	end
	for _, mine in ipairs(Raids.GetMyLockouts()) do
		if mine.lockout.numDefeated < mine.lockout.numBosses then
			return Keys.FromRaid(mine.choice)
		end
	end
end

-- Opens the page on my own key or a raid. Without one, nothing is selected.
function KeyForm.Open()
	local isRaid = Data.IsRaid()
	local key = isRaid and GetFirstRaid() or not isRaid and Keys.GetOwnKey() or {}
	-- After Start a Group, Blizzard's form has just filled in the title of my
	-- key. It has to stay: the game ignores a second try in the same click.
	local hasTitle = ns.IsStartingGroup() and key.activityID and HasGameTitle(key)
		and LFGListFrame.EntryCreation.selectedActivity == key.activityID
	if not hasTitle then
		C_LFGList.ClearCreationTextFields()
	end
	titleEdited = false
	form.NotKey:SetShown(ns.IsStartingGroup())
	form.Dungeon:SetPoint("RIGHT", form, "TOPRIGHT", ns.IsStartingGroup() and -102 or -8, -46)
	form.NotKey:SetText(isRaid and "More options" or "Not a key?")
	form.Dungeon:SetDefaultText(isRaid and "Select a raid..." or "Select a dungeon...")
	form:Show()
	KeyForm.Select(key, hasTitle)
end

-- The caller redraws the tab.
function KeyForm.Close()
	if form.key then
		form.key = nil
		form:Hide()
	end
end

-- Leaves the page for Blizzard's form. A title that was filled in for my key
-- does not fit there; what the player typed stays.
local function OpenBlizzardForm()
	if not titleEdited then
		C_LFGList.ClearCreationTextFields()
	end
	ns.ShowBlizzardForm()
end

-- The game refused the listing after all.
function KeyForm.OnFailed()
	if form.key then
		form.List:Enable()
		ShowError("The game did not accept this listing.")
	end
end

local function CreateLabel(text, y)
	local label = UI.Text(form, "GameFontNormalSmall", "gold")
	label:SetPoint("TOPLEFT", 8, y)
	label:SetText(text)
end

local function AddRaids(root)
	local function IsSelected(choice)
		return form.key ~= nil and form.key.activityID == choice.activityID
	end
	local function Select(choice)
		KeyForm.Select(Keys.FromRaid(choice))
	end
	for _, raid in ipairs(Raids.GetAll()) do
		if #raid.choices == 1 then
			root:CreateRadio(raid.choices[1].fullName, IsSelected, Select, raid.choices[1])
		else
			local menu = root:CreateButton(raid.name)
			for _, choice in ipairs(raid.choices) do
				menu:CreateRadio(choice.label, IsSelected, Select, choice)
			end
		end
	end
end

function KeyForm.Create(parent)
	form = CreateFrame("Frame", nil, parent)
	KeyForm.frame = form
	form:Hide()
	form:SetHeight(168)
	UI.RowSkin(form)

	form.Back = UI.ActionButton(form, BACK, 70, function()
		KeyForm.Close()
		ns.UpdateFirstTab()
	end)
	form.Back:SetPoint("TOPLEFT", 6, -5)

	form.List = UI.ActionButton(form, LIST_GROUP, 106, CreateListing)
	form.List:SetPoint("TOPRIGHT", -6, -5)
	UI.Tooltip(form.List, GetHint)

	form.Style = CreateFrame("DropdownButton", nil, form, "WowStyle1DropdownTemplate")
	form.Style:SetPoint("LEFT", form.Back, "RIGHT", 6, 0)
	form.Style:SetPoint("RIGHT", form.List, "LEFT", -6, 0)
	form.Style:SetDefaultText("Playstyle...")
	form.Style:SetupMenu(function(_, root)
		for index, name in ipairs(PLAYSTYLES) do
			root:CreateRadio(_G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. index],
				function(value) return playstyle == value end,
				function(value) playstyle = value end,
				Enum.LFGEntryGeneralPlaystyle[name])
		end
	end)

	-- For normal, heroic and mythic dungeons, or a raid's item level. Only after Start a Group, because
	-- Blizzard's form is then already open, behind the split pane.
	form.NotKey = UI.ActionButton(form, "Not a key?", 90, OpenBlizzardForm)
	form.NotKey:SetPoint("RIGHT", form, "TOPRIGHT", -6, -46)

	form.Dungeon = CreateFrame("DropdownButton", nil, form, "WowStyle1DropdownTemplate")
	form.Dungeon:SetPoint("LEFT", form, "TOPLEFT", 8, -46)
	form.Dungeon:SetDefaultText("Select a dungeon...")
	form.Dungeon:SetSelectionText(function()
		local key = form.key
		return key and (key.isRaid and key.shortName or key.dungeon and key.dungeon.name) or nil
	end)
	form.Dungeon:SetupMenu(function(_, root)
		if Data.IsRaid() then
			AddRaids(root)
			return
		end
		for _, dungeon in ipairs(Data.GetSeasonDungeons()) do
			root:CreateRadio(dungeon.name,
				function(value) return form.key ~= nil and form.key.dungeon == value end,
				function(value)
					KeyForm.Select({ id = "dungeon", dungeon = value, dungeonName = value.name })
				end,
				dungeon)
		end
	end)

	CreateLabel(LFG_LIST_TITLE, -66)
	form.NameAnchor = CreateFrame("Frame", nil, form)
	form.NameAnchor:SetPoint("TOPLEFT", 13, -80)
	form.NameAnchor:SetPoint("TOPRIGHT", -8, -80)
	form.NameAnchor:SetHeight(22)

	-- Its border is 5 wider than the frame on every side.
	form.DescriptionAnchor = CreateFrame("Frame", nil, form)
	form.DescriptionAnchor:SetPoint("TOPLEFT", 13, -112)
	form.DescriptionAnchor:SetPoint("TOPRIGHT", -13, -112)
	form.DescriptionAnchor:SetHeight(46)

	GetFields():HookScript("OnTextChanged", function(_, userInput)
		if form.key then
			titleEdited = titleEdited or userInput
		end
	end)
	return form
end
