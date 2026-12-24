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
-- keys the title is put in the field's history, so the up arrow may fill it
-- in; whether the game allows that is not known until it is tried there.

local UI, Data, Keys = ns.UI, ns.Data, ns.Keys
local KeyForm = {}
ns.KeyForm = KeyForm

local MAX_TITLE_LETTERS = 31 -- of Blizzard's title field
local PLAYSTYLES = { "Learning", "FunRelaxed", "FunSerious", "Expert" }

local form
local playstyle -- the last one picked
local titleEdited -- the player typed in the title field

local function GetFields()
	local creation = LFGListFrame.EntryCreation
	return creation.Name, creation.Description
end

local function SetMessage(text, color)
	form.Message:SetText(text)
	form.Message:SetTextColor(UI.Color(color or "muted"))
end

-- "+14 Temple of Sethraliss", or "+14 ToS" if the full name does not fit. A
-- dungeon picked from the menu has no level.
local function GetTitle(key)
	local prefix = key.level and ("+%d "):format(key.level) or ""
	local title = prefix .. key.dungeonName
	if strlenutf8(title) > MAX_TITLE_LETTERS and key.dungeon then
		title = prefix .. key.dungeon.short
	end
	return title
end

-- What is wrong or still to do, before the player presses List Group.
local function UpdateMessage()
	local key = form.key
	local problem = Keys.GetProblem(key)
	local title = GetFields():GetText()
	if problem then
		SetMessage(problem, "warning")
	elseif title == "" then
		SetMessage("Click the title and press the up arrow to fill it in, or type it.")
	elseif key.level and not title:find("%f[%d]" .. key.level .. "%f[%D]") then
		SetMessage(("This key is +%d. Check the title."):format(key.level), "warning")
	else
		SetMessage("Edit sets the other requirements later.")
	end
end

local function CreateListing()
	local problem = Keys.GetProblem(form.key)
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

-- Fills in the title of my own key. For another key, removes a title that was
-- filled in for mine. What the player typed stays.
local function UpdateTitle(key)
	local name, description = GetFields()
	if titleEdited and name:GetText() ~= "" then
		return
	end
	titleEdited = false
	if key.isOwn then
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
function KeyForm.Select(key)
	local name, description = GetFields()
	form.key = key
	-- Blizzard's fields look these up two levels above them.
	form.selectedActivity = Keys.GetActivity(key)
	form.selectedCategory = GROUP_FINDER_CATEGORY_ID_DUNGEONS
	form.Level:SetText(key.level and "+" .. key.level or "")
	form.Dungeon:GenerateMenu()
	form.List:Enable()
	UpdateTitle(key)
	if key.dungeonName then
		form.title = GetTitle(key)
		name:SetHistoryLines(1)
		name:AddHistoryLine(form.title)
		name.Instructions:SetText(("Click, press Up for %s"):format(form.title))
	end
	if name:GetParent() == form.NameAnchor then
		name:UpdateEnabledState()
		description:UpdateEnabledState()
	end
	UpdateMessage()
	ns.Refresh()
end

-- Opens the page on my own key, or else on the highest one of the group.
function KeyForm.Open()
	C_LFGList.ClearCreationTextFields()
	titleEdited = false
	form:Show()
	KeyForm.Select(Keys.GetOwnKey() or Keys.GetGroupKeys()[1] or {})
end

function KeyForm.Close()
	if form.key then
		form.key = nil
		local name = GetFields()
		name:SetHistoryLines(0)
		name.Instructions:SetText(LFG_LIST_ENTER_NAME)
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

local function CreateLabel(text, y)
	local label = UI.Text(form, "GameFontNormalSmall", "gold")
	label:SetPoint("TOPLEFT", 8, y)
	label:SetText(text)
end

function KeyForm.Create(parent)
	form = CreateFrame("Frame", nil, parent)
	KeyForm.frame = form
	form:Hide()
	form:SetHeight(200)
	UI.RowSkin(form)

	form.Back = UI.ActionButton(form, BACK, 70, KeyForm.Close)
	form.Back:SetPoint("TOPLEFT", 6, -5)
	form.Title = UI.Text(form, "GameFontNormal", "gold")
	form.Title:SetPoint("LEFT", form.Back, "RIGHT", 10, 0)
	form.Title:SetText("List a key")

	CreateLabel("Dungeon", -41)
	form.Dungeon = CreateFrame("DropdownButton", nil, form, "WowStyle1DropdownTemplate")
	form.Dungeon:SetWidth(200)
	form.Dungeon:SetPoint("TOPLEFT", 74, -34)
	form.Dungeon:SetDefaultText("Choose one")
	form.Dungeon:SetupMenu(function(_, root)
		for _, dungeon in ipairs(Data.GetSeasonDungeons()) do
			root:CreateRadio(dungeon.name,
				function(value) return form.key ~= nil and form.key.dungeon == value end,
				function(value)
					KeyForm.Select({ id = "dungeon", dungeon = value, dungeonName = value.name })
				end,
				dungeon)
		end
	end)
	form.Level = UI.Text(form, "GameFontNormal", "white")
	form.Level:SetPoint("LEFT", form.Dungeon, "RIGHT", 8, 0)

	CreateLabel(LFG_LIST_TITLE, -69)
	form.NameAnchor = CreateFrame("Frame", nil, form)
	form.NameAnchor:SetPoint("TOPLEFT", 80, -64)
	form.NameAnchor:SetPoint("TOPRIGHT", -10, -64)
	form.NameAnchor:SetHeight(22)

	-- Blizzard's description field, at its own size
	form.DescriptionAnchor = CreateFrame("Frame", nil, form)
	form.DescriptionAnchor:SetPoint("TOP", 0, -96)
	form.DescriptionAnchor:SetSize(283, 46)

	CreateLabel("Playstyle", -157)
	form.Style = CreateFrame("DropdownButton", nil, form, "WowStyle1DropdownTemplate")
	form.Style:SetWidth(138)
	form.Style:SetPoint("TOPLEFT", 74, -150)
	form.Style:SetDefaultText("Choose one")
	form.Style:SetupMenu(function(_, root)
		for index, name in ipairs(PLAYSTYLES) do
			root:CreateRadio(_G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. index],
				function(value) return playstyle == value end,
				function(value) playstyle = value end,
				Enum.LFGEntryGeneralPlaystyle[name])
		end
	end)

	form.List = UI.ActionButton(form, LIST_GROUP, 106, CreateListing)
	form.List:SetPoint("TOPRIGHT", -8, -152)
	form.Message = UI.Text(form, "GameFontHighlightSmall", "muted")
	form.Message:SetPoint("BOTTOMLEFT", 8, 7)
	form.Message:SetPoint("RIGHT", -8, 0)

	GetFields():HookScript("OnTextChanged", function(_, userInput)
		if form.key then
			titleEdited = titleEdited or userInput
			UpdateMessage()
		end
	end)
	return form
end
