local addonName, ns = ...

-- Right half of the split pane, second tab: the filters. State and rules are
-- in Filters.lua and RaidFilters.lua; this file only draws them, on a page for
-- dungeons and one for raids.

local UI, Data, Filters, Raids, RaidFilters = ns.UI, ns.Data, ns.Filters, ns.Raids, ns.RaidFilters
local FilterPane = {}
ns.FilterPane = FilterPane

local CONTENT_WIDTH = 318
local TILES_PER_ROW = 8
local TILE_HEIGHT = 52
local DIFFICULTY_SIZE = 32
local MAX_RATING = 4000
local RATING_STEP = 100
local BUCKETS = 20

local pane
local content -- the page that is being built or shown

local function Section(text, anchor, gap)
	local label = UI.Text(content, "GameFontNormalSmall", "gold")
	if anchor then
		label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or 12))
	else
		label:SetPoint("TOPLEFT", 0, -2)
	end
	label:SetText(text)
	return label
end

-- A frame below a section label that the next section can hang from.
local function Block(label, height)
	local block = CreateFrame("Frame", nil, content)
	block:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -5)
	block:SetSize(CONTENT_WIDTH, height)
	return block
end

-- Dungeons ------------------------------------------------------------------

-- The icon of a button that selects something, with a check mark.
local function AddIcon(button, size)
	button.Icon = UI.DungeonIcon(button, size)
	button.Icon:SetPoint("TOP")
	button.Hover = button:CreateTexture(nil, "HIGHLIGHT")
	button.Hover:SetAllPoints(button.Icon)
	button.Hover:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	button.Hover:SetBlendMode("ADD")
	button.Check = button.Icon:CreateTexture(nil, "OVERLAY", nil, 1)
	button.Check:SetAtlas("checkmark-minimal")
	button.Check:SetSize(16, 16)
	button.Check:SetPoint("BOTTOMRIGHT", 3, -3)
end

-- Lit when it is selected or when nothing is.
local function UpdateIcon(button, selected, isAny)
	local on = isAny or selected
	button.Icon.Texture:SetDesaturated(not on)
	button.Icon.Symbol:SetDesaturated(not on)
	button.Icon:SetAlpha(on and 1 or 0.6)
	button.Check:SetShown(selected or false)
end

local function CreateTile(parent, index, onClick, getTooltip)
	local width = CONTENT_WIDTH / TILES_PER_ROW
	local tile = CreateFrame("Button", nil, parent)
	tile:SetSize(width, TILE_HEIGHT)
	local column, row = (index - 1) % TILES_PER_ROW, math.floor((index - 1) / TILES_PER_ROW)
	tile:SetPoint("TOPLEFT", column * width, -row * TILE_HEIGHT)
	AddIcon(tile, 37)
	tile.Best = tile.Icon:CreateFontString(nil, "OVERLAY", "SystemFont_Shadow_Large_Outline")
	tile.Best:SetPoint("CENTER")
	tile.Short = UI.Text(tile, "GameFontHighlightSmall", nil, "CENTER")
	tile.Short:SetPoint("TOP", tile.Icon, "BOTTOM", 0, -3)
	tile:SetScript("OnClick", function(self)
		UI.PlayClick()
		onClick(self.dungeon)
	end)
	UI.Tooltip(tile, function(self) return getTooltip(self.dungeon) end)
	return tile
end

-- place: a dungeon or raid.
local function UpdateTile(tile, place, selected, isAny, text)
	local on = isAny or selected
	tile.dungeon = place
	tile.Icon:SetDungeon(place)
	tile.Icon.Short:SetText("")
	UpdateIcon(tile, selected, isAny)
	tile.Best:SetText(text)
	tile.Short:SetText(place.short)
	tile.Short:SetTextColor(UI.Color(selected and "gold" or on and "white" or "muted"))
end

local function ToggleDungeon(dungeon)
	Filters.ToggleDungeon(dungeon.groupID)
end

local function GetDungeonTooltip(dungeon)
	return dungeon.name .. "\n" .. (dungeon.best > 0 and "Your best: +" .. dungeon.best or "Not completed this season")
end

local function CreateDungeons()
	local label = Section("Dungeons")
	pane.Tiles = {}
	pane.Tiles.Block = Block(label, TILE_HEIGHT)
	return pane.Tiles.Block
end

local function UpdateDungeons()
	local dungeons = Data.GetSeasonDungeons()
	local set = Filters.GetDungeonSet()
	for index, dungeon in ipairs(dungeons) do
		local tile = pane.Tiles[index]
		if not tile then
			tile = CreateTile(pane.Tiles.Block, index, ToggleDungeon, GetDungeonTooltip)
			pane.Tiles[index] = tile
		end
		UpdateTile(tile, dungeon, set and set[dungeon.groupID], not set, dungeon.best > 0 and dungeon.best or "")
	end
	local rows = math.max(1, math.ceil(#dungeons / TILES_PER_ROW))
	pane.Tiles.Block:SetHeight(rows * TILE_HEIGHT)
end

-- Party shape ---------------------------------------------------------------

local SPOT_TEXT = { any = "Any", open = "Open", filled = "Filled" }

local function CreateParty(anchor)
	local label = Section("Party", anchor)
	local block = Block(label, 48)
	pane.Spots = {}
	for index, role in ipairs(Data.SLOTS) do
		local spot = UI.GreyButton(block, 40, 46, function(self, mouseButton)
			if mouseButton == "RightButton" then
				Filters.ClearSpot(self.role, self.damageIndex)
			elseif self.damageIndex then
				-- Clicking the last open spot takes it back.
				local count = Filters.GetOpenDamage()
				Filters.SetOpenDamage(count == self.damageIndex and count - 1 or self.damageIndex)
			else
				Filters.CycleSpot(self.role)
			end
		end)
		spot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		spot:SetPoint("LEFT", (index - 1) * 43, 0)
		spot.role = role
		spot.damageIndex = role == "DAMAGER" and index - 2 or nil
		spot.Icon = spot:CreateTexture(nil, "ARTWORK")
		spot.Icon:SetSize(20, 20)
		spot.Icon:SetPoint("TOP", 0, -6)
		spot.Icon:SetAtlas(GetMicroIconForRole(role))
		spot.State = UI.Text(spot, "GameFontHighlightSmall", "muted", "CENTER")
		spot.State:SetPoint("BOTTOM", 0, 5)
		UI.Tooltip(spot, function(self)
			if self.damageIndex then
				return (self.damageIndex == 1 and "At least one DPS spot open"
					or "At least " .. self.damageIndex .. " DPS spots open") .. "\nRight-click to clear"
			end
			return UI.ROLE_NAME[self.role] .. ": click to switch between any, open and filled\nRight-click to clear"
		end)
		pane.Spots[index] = spot
	end
	local fit = UI.ActionButton(block, "Fit my group", 98, Filters.FitMyGroup)
	fit:SetPoint("RIGHT")
	UI.Tooltip(fit, "Only groups with room for everyone in your group")
	return block
end

local function UpdateParty()
	local damage = Filters.GetOpenDamage()
	for _, spot in ipairs(pane.Spots) do
		local state
		if spot.damageIndex then
			state = spot.damageIndex <= damage and "open" or "any"
		else
			state = Filters.GetSpot(spot.role)
		end
		spot.State:SetText(SPOT_TEXT[state])
		spot.State:SetTextColor(UI.Color(state == "any" and "muted" or "gold"))
		spot.Icon:SetDesaturated(state == "any")
		spot.Icon:SetAlpha(state == "any" and 0.6 or 1)
	end
end

-- Leader rating -------------------------------------------------------------

local function CreateRating(anchor)
	local label = Section("Leader rating", anchor)
	pane.RatingValue = UI.Text(content, "GameFontHighlightSmall", "white", "RIGHT")
	pane.RatingValue:SetPoint("TOP", label, "TOP")
	pane.RatingValue:SetPoint("RIGHT", content, "LEFT", CONTENT_WIDTH, 0)

	local block = Block(label, 48)
	pane.Bars = {}
	local width = CONTENT_WIDTH / BUCKETS
	for index = 1, BUCKETS do
		local bar = block:CreateTexture(nil, "ARTWORK")
		bar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
		bar:SetPoint("BOTTOMLEFT", (index - 1) * width, 18)
		bar:SetSize(width - 1, 1)
		pane.Bars[index] = bar
	end

	local slider = CreateFrame("Slider", nil, block, "MinimalSliderTemplate")
	pane.Slider = slider
	slider:SetPoint("BOTTOMLEFT")
	slider:SetPoint("BOTTOMRIGHT")
	slider:SetMinMaxValues(0, MAX_RATING)
	slider:SetValueStep(RATING_STEP)
	slider:SetObeyStepOnDrag(true)
	slider:SetScript("OnValueChanged", function(_, value, userInput)
		if userInput then
			Filters.SetMinimumRating(math.floor(value / RATING_STEP + 0.5) * RATING_STEP)
		end
	end)
	return block
end

local function UpdateRating()
	local minimum = Filters.GetServer().minimumRating or 0
	pane.RatingValue:SetText(minimum > 0 and BreakUpLargeNumbers(minimum) .. " or higher" or "Any")
	pane.Slider:SetValue(minimum)

	local counts, highest = {}, 1
	for _, result in ipairs(ns.SearchPane.GetResults()) do
		local bucket = math.min(BUCKETS, math.floor(result.rating / MAX_RATING * BUCKETS) + 1)
		counts[bucket] = (counts[bucket] or 0) + 1
		highest = math.max(highest, counts[bucket])
	end
	for index, bar in ipairs(pane.Bars) do
		bar:SetHeight(1 + (counts[index] or 0) / highest * 28)
		local inside = index * MAX_RATING / BUCKETS > minimum
		bar:SetVertexColor(UI.Color(inside and "gold" or "muted"))
		bar:SetAlpha(inside and 0.8 or 0.4)
	end
end

-- Playstyle, difficulty, more -----------------------------------------------

local function CreateOptions(title, options, anchor, buttons)
	local label = Section(title, anchor)
	local block = Block(label, 40)
	for index, option in ipairs(options) do
		local button = UI.CheckButton(block, option.label, function() Filters.ToggleOption(options, option.key) end)
		button:SetPoint("TOPLEFT", (index - 1) % 2 * CONTENT_WIDTH / 2 - 3, -math.floor((index - 1) / 2) * 20)
		button.option, button.options = option, options
		tinsert(buttons, button)
	end
	return block
end

local function CreateMore(anchor)
	local label = Section("More", anchor)
	local block = Block(label, 62)
	pane.MyClass = UI.CheckButton(block, "No other " .. (UnitClass("player")) .. " in the group", Filters.ToggleMyClass)
	pane.Leavers = UI.CheckButton(block, "Hide groups with a flagged leaver", function()
		Filters.SetLocal("hideLeavers", not Filters.GetLocal("hideLeavers"))
	end)
	pane.Friends = UI.CheckButton(block, "Friends and guild first", function()
		Filters.SetLocal("friendsMixed", not Filters.GetLocal("friendsMixed"))
	end)
	for index, check in ipairs({ pane.MyClass, pane.Leavers, pane.Friends }) do
		check:SetPoint("TOPLEFT", -3, -(index - 1) * 20)
	end
	return block
end

-- Raids ---------------------------------------------------------------------

local raidPage

local function ToggleRaid(raid)
	RaidFilters.Toggle("raids", raid.key)
end

-- The name, and my lockout at each difficulty.
local function GetRaidTooltip(raid)
	local lines = { raid.name }
	for _, difficulty in ipairs(Raids.DIFFICULTIES) do
		local lockout = Raids.GetLockout(raid, difficulty.key)
		if lockout then
			tinsert(lines, ("%s: %d/%d defeated"):format(difficulty.label, lockout.numDefeated, lockout.numBosses))
		end
	end
	if #lines == 1 then
		tinsert(lines, "No lockout this week")
	end
	return table.concat(lines, "\n")
end

-- My lockout at the hardest difficulty, "4/8".
local function GetLockoutText(raid)
	for index = #Raids.DIFFICULTIES, 1, -1 do
		local lockout = Raids.GetLockout(raid, Raids.DIFFICULTIES[index].key)
		if lockout then
			return lockout.numDefeated .. "/" .. lockout.numBosses
		end
	end
	return ""
end

-- Check buttons for a list of options. isChecked and onClick get the option's key.
local function CreateChecks(title, options, anchor, columns, isChecked, onClick)
	local label = Section(title, anchor)
	local block = Block(label, math.ceil(#options / columns) * 20)
	for index, option in ipairs(options) do
		local button = UI.CheckButton(block, option.label, function() onClick(option.key) end)
		button:SetPoint("TOPLEFT", (index - 1) % columns * CONTENT_WIDTH / columns - 3, -math.floor((index - 1) / columns) * 20)
		button.IsOn = function() return isChecked(option.key) end
		raidPage.Checks[option.key] = button
	end
	return block
end

-- For a set of options, where none selected means any.
local function CreateSet(title, set, options, anchor, columns)
	return CreateChecks(title, options, anchor, columns,
		function(key) return RaidFilters.IsSelected(set, key) end,
		function(key) RaidFilters.Toggle(set, key) end)
end

-- A skull for each difficulty, in the columns of the raids above.
local function CreateDifficulties(anchor)
	local block = Block(Section("Difficulty", anchor), DIFFICULTY_SIZE)
	raidPage.Difficulties = {}
	for index, difficulty in ipairs(Raids.DIFFICULTIES) do
		local button = CreateFrame("Button", nil, block)
		button:SetSize(CONTENT_WIDTH / TILES_PER_ROW, DIFFICULTY_SIZE)
		button:SetPoint("TOPLEFT", (index - 1) * CONTENT_WIDTH / TILES_PER_ROW, 0)
		AddIcon(button, DIFFICULTY_SIZE)
		button.Icon:SetDungeon(difficulty)
		button:SetScript("OnClick", function()
			UI.PlayClick()
			RaidFilters.Toggle("difficulties", difficulty.key)
		end)
		UI.Tooltip(button, difficulty.label)
		raidPage.Difficulties[difficulty.key] = button
	end
	return block
end

local function CreateRaidPage()
	raidPage = content
	raidPage.Checks, raidPage.Tiles = {}, {}
	raidPage.Tiles.Block = Block(Section("Raids"), TILE_HEIGHT)
	local last = CreateDifficulties(raidPage.Tiles.Block)
	last = CreateChecks("Bosses", RaidFilters.PROGRESS, last, 1,
		function(key) return RaidFilters.GetProgress() == key end, RaidFilters.ToggleProgress)
	last = CreateChecks("Group", RaidFilters.GROUP, last, 1, RaidFilters.GetOption, RaidFilters.ToggleOption)
	last = CreateSet("Playstyle", "playstyles", RaidFilters.PLAYSTYLES, last, 2)
	return CreateChecks("More", { { key = "friends", label = "Friends and guild first" } }, last, 1,
		function() return not Filters.GetLocal("friendsMixed") end,
		function() Filters.SetLocal("friendsMixed", not Filters.GetLocal("friendsMixed")) end)
end

local function UpdateRaidPage()
	local raids = Raids.GetAll()
	for index, raid in ipairs(raids) do
		local tile = raidPage.Tiles[index]
		if not tile then
			tile = CreateTile(raidPage.Tiles.Block, index, ToggleRaid, GetRaidTooltip)
			raidPage.Tiles[index] = tile
		end
		UpdateTile(tile, raid, RaidFilters.IsSelected("raids", raid.key), RaidFilters.IsAny("raids"), GetLockoutText(raid))
	end
	raidPage.Tiles.Block:SetHeight(math.max(1, math.ceil(#raids / TILES_PER_ROW)) * TILE_HEIGHT)
	for key, button in pairs(raidPage.Difficulties) do
		UpdateIcon(button, RaidFilters.IsSelected("difficulties", key), RaidFilters.IsAny("difficulties"))
	end
	for _, button in pairs(raidPage.Checks) do
		button:SetChecked(button.IsOn())
	end
end

-- Pane ----------------------------------------------------------------------

local function UpdateDungeonPage()
	UpdateDungeons()
	UpdateParty()
	UpdateRating()
	for _, button in ipairs(pane.OptionButtons) do
		button:SetChecked(Filters.IsOptionSelected(button.options, button.option.key))
	end
	pane.MyClass:SetChecked(Filters.GetServer().needsMyClass)
	pane.Leavers:SetChecked(Filters.GetLocal("hideLeavers"))
	pane.Friends:SetChecked(not Filters.GetLocal("friendsMixed"))
end

function FilterPane.Update()
	local page = Data.IsRaid() and pane.RaidPage or pane.DungeonPage
	if content ~= page then
		content:Hide()
		content = page
		pane.Scroll:SetScrollChild(page)
		pane.Scroll:SetVerticalScroll(0)
		page:Show()
	end
	if Data.IsRaid() then
		UpdateRaidPage()
	else
		UpdateDungeonPage()
	end
	content:SetHeight(math.max(1, content:GetTop() and content.Last:GetBottom()
		and content:GetTop() - content.Last:GetBottom() + 4 or 500))
end

function FilterPane.Create(parent)
	pane = CreateFrame("Frame", nil, parent)
	FilterPane.frame = pane

	local scroll = CreateFrame("ScrollFrame", nil, pane, "ScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 8, -8)
	scroll:SetPoint("BOTTOMRIGHT", -20, 34)
	pane.Scroll = scroll
	local function CreatePage()
		content = CreateFrame("Frame", nil, scroll)
		content:SetSize(CONTENT_WIDTH, 500)
		return content
	end

	pane.RaidPage = CreatePage()
	content.Last = CreateRaidPage()
	content:Hide()

	pane.DungeonPage = CreatePage()
	scroll:SetScrollChild(content)

	pane.OptionButtons = {}
	local last = CreateDungeons()
	last = CreateParty(last)
	last = CreateRating(last)
	last = CreateOptions("Playstyle", Filters.PLAYSTYLES, last, pane.OptionButtons)
	last = CreateOptions("Difficulty", Filters.DIFFICULTIES, last, pane.OptionButtons)
	content.Last = CreateMore(last)

	local clear = UI.ActionButton(pane, "Clear all", 90, Filters.ClearAll)
	clear:SetPoint("BOTTOMLEFT", 8, 6)
	pane.Search = UI.ActionButton(pane, SEARCH, 110, ns.SearchPane.Search)
	pane.Search:SetPoint("BOTTOMRIGHT", -8, 6)
	return pane
end
