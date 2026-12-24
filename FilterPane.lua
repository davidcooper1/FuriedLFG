local addonName, ns = ...

-- Right half of the split pane, second tab: the filters. State and rules are
-- in Filters.lua; this file only draws them.

local UI, Data, Filters = ns.UI, ns.Data, ns.Filters
local FilterPane = {}
ns.FilterPane = FilterPane

local WEEKLY_RANGE = "10-14"
local CONTENT_WIDTH = 318
local TILES_PER_ROW = 4
local MAX_RATING = 4000
local RATING_STEP = 100
local BUCKETS = 20

local pane, content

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

-- Presets -------------------------------------------------------------------

local function CreatePresets()
	local label = Section("Presets")
	local block = Block(label, 36)
	local width = (CONTENT_WIDTH - 6) / 2
	local function Preset(name, onClick)
		local button = UI.FlatButton(block, name, onClick)
		button:SetSize(width, 36)
		button.Label:ClearAllPoints()
		button.Label:SetPoint("TOP", 0, -6)
		button.Label:SetTextColor(UI.Color("gold"))
		button.Sub = UI.Text(button, "GameFontHighlightSmall", "muted", "CENTER")
		button.Sub:SetPoint("BOTTOM", 0, 6)
		return button
	end

	pane.Weekly = Preset("Weekly vault", function() ns.SearchPane.SearchForKeys(WEEKLY_RANGE) end)
	pane.Weekly:SetPoint("LEFT")
	pane.Weekly.Sub:SetText("Keys " .. WEEKLY_RANGE)
	pane.Push = Preset("Push keys", function(self) ns.SearchPane.SearchForKeys(self.range) end)
	pane.Push:SetPoint("RIGHT")
	return block
end

local function UpdatePresets()
	local from, to = Data.GetPushRange()
	pane.Push.range = from and from .. "-" .. to
	pane.Push.Sub:SetText(from and "Keys " .. pane.Push.range or "No completed key yet")
	pane.Push:SetEnabled(from ~= nil)
	pane.Push:SetAlpha(from and 1 or 0.5)
end

-- Dungeons ------------------------------------------------------------------

local function CreateTile(parent, index)
	local width = (CONTENT_WIDTH - (TILES_PER_ROW - 1) * 5) / TILES_PER_ROW
	local tile = CreateFrame("Button", nil, parent)
	tile:SetSize(width, 46)
	local column, row = (index - 1) % TILES_PER_ROW, math.floor((index - 1) / TILES_PER_ROW)
	tile:SetPoint("TOPLEFT", column * (width + 5), -row * 51)
	UI.Skin(tile, "darker", "borderDim")
	tile.Art = tile:CreateTexture(nil, "BORDER", nil, -1)
	tile.Art:SetPoint("TOPLEFT", 1, -1)
	tile.Art:SetPoint("BOTTOMRIGHT", -1, 1)
	tile.Art:SetTexCoord(0, 1, 0.2, 0.8)
	tile.Shade = tile:CreateTexture(nil, "ARTWORK", nil, -1)
	tile.Shade:SetPoint("BOTTOMLEFT", 1, 1)
	tile.Shade:SetPoint("BOTTOMRIGHT", -1, 1)
	tile.Shade:SetHeight(17)
	tile.Shade:SetColorTexture(0, 0, 0, 0.7)
	tile.Short = UI.Text(tile, "GameFontNormalSmall", "white")
	tile.Short:SetPoint("BOTTOMLEFT", 5, 4)
	tile.Best = UI.Text(tile, "GameFontHighlightSmall", "gold", "RIGHT")
	tile.Best:SetPoint("BOTTOMRIGHT", -5, 4)
	tile:SetScript("OnClick", function(self)
		UI.PlayClick()
		Filters.ToggleDungeon(self.dungeon.groupID)
	end)
	UI.Tooltip(tile, function(self)
		local best = self.dungeon.best
		return self.dungeon.name .. "\n" .. (best > 0 and "Your best: +" .. best or "Not completed this season")
	end)
	return tile
end

local function CreateDungeons(anchor)
	local label = Section("Dungeons", anchor)
	pane.Tiles = {}
	pane.Tiles.Block = Block(label, 97)
	return pane.Tiles.Block
end

local function UpdateDungeons()
	local dungeons = Data.GetSeasonDungeons()
	local set = Filters.GetDungeonSet()
	for index, dungeon in ipairs(dungeons) do
		local tile = pane.Tiles[index]
		if not tile then
			tile = CreateTile(pane.Tiles.Block, index)
			pane.Tiles[index] = tile
		end
		tile.dungeon = dungeon
		local selected = set and set[dungeon.groupID]
		if dungeon.texture and dungeon.texture ~= 0 then
			tile.Art:SetTexture(dungeon.texture)
		end
		tile.Short:SetText(dungeon.short)
		tile.Best:SetText(dungeon.best > 0 and "+" .. dungeon.best or "")
		tile:SetAlpha(set and not selected and 0.45 or 1)
		UI.SetBorder(tile, selected and "selected" or "borderDim")
	end
	local rows = math.max(1, math.ceil(#dungeons / TILES_PER_ROW))
	pane.Tiles.Block:SetHeight(rows * 51 - 5)
end

-- Party shape ---------------------------------------------------------------

local SPOT_TEXT = { any = "Any", open = "Open", filled = "Filled" }

local function CreateParty(anchor)
	local label = Section("Party", anchor)
	local block = Block(label, 48)
	pane.Spots = {}
	for index, role in ipairs(Data.SLOTS) do
		local spot = CreateFrame("Button", nil, block)
		spot:SetSize(40, 48)
		spot:SetPoint("LEFT", (index - 1) * 45, 0)
		UI.Skin(spot, "darker", "borderDim")
		spot.role = role
		spot.damageIndex = role == "DAMAGER" and index - 2 or nil
		spot.Icon = spot:CreateTexture(nil, "ARTWORK")
		spot.Icon:SetSize(20, 20)
		spot.Icon:SetPoint("TOP", 0, -7)
		spot.Icon:SetAtlas(UI.ROLE_ATLAS[role])
		spot.Text = UI.Text(spot, "GameFontHighlightSmall", "muted", "CENTER")
		spot.Text:SetPoint("BOTTOM", 0, 5)
		spot:SetScript("OnClick", function(self)
			UI.PlayClick()
			if self.damageIndex then
				-- Clicking the last open spot takes it back.
				local count = Filters.GetOpenDamage()
				Filters.SetOpenDamage(count == self.damageIndex and count - 1 or self.damageIndex)
			else
				Filters.CycleSpot(self.role)
			end
		end)
		UI.Tooltip(spot, function(self)
			if self.damageIndex then
				return self.damageIndex == 1 and "At least one DPS spot open"
					or "At least " .. self.damageIndex .. " DPS spots open"
			end
			return UI.ROLE_NAME[self.role] .. ": click to switch between any, open and filled"
		end)
		pane.Spots[index] = spot
	end
	local fit = UI.FlatButton(block, "Fit my group", Filters.FitMyGroup)
	fit:SetSize(86, 24)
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
		spot.Text:SetText(SPOT_TEXT[state])
		spot.Text:SetTextColor(UI.Color(state == "any" and "muted" or "gold"))
		spot.Icon:SetAlpha(state == "any" and 0.45 or 1)
		UI.SetFill(spot, state == "filled" and "rowHover" or "darker")
		UI.SetBorder(spot, state == "any" and "borderDim" or "selected")
	end
end

-- Leader rating -------------------------------------------------------------

local function CreateRating(anchor)
	local label = Section("Leader rating", anchor)
	pane.RatingValue = UI.Text(content, "GameFontHighlightSmall", "white", "RIGHT")
	pane.RatingValue:SetPoint("TOP", label, "TOP")
	pane.RatingValue:SetPoint("RIGHT", content, "LEFT", CONTENT_WIDTH, 0)

	local block = Block(label, 44)
	pane.Bars = {}
	local width = CONTENT_WIDTH / BUCKETS
	for index = 1, BUCKETS do
		local bar = block:CreateTexture(nil, "ARTWORK")
		bar:SetPoint("BOTTOMLEFT", (index - 1) * width, 14)
		bar:SetSize(width - 1, 1)
		pane.Bars[index] = bar
	end

	local slider = CreateFrame("Slider", nil, block)
	pane.Slider = slider
	slider:SetPoint("BOTTOMLEFT")
	slider:SetPoint("BOTTOMRIGHT")
	slider:SetHeight(14)
	slider:SetOrientation("HORIZONTAL")
	slider:SetMinMaxValues(0, MAX_RATING)
	slider:SetValueStep(RATING_STEP)
	slider:SetObeyStepOnDrag(true)
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	track:SetHeight(3)
	track:SetColorTexture(UI.Color("borderDim"))
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(8, 14)
	thumb:SetColorTexture(UI.Color("selected"))
	slider:SetThumbTexture(thumb)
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
		bar:SetColorTexture(UI.Color(inside and "border" or "borderDim"))
	end
end

-- Playstyle, difficulty, more -----------------------------------------------

local function CreateOptions(title, options, anchor, buttons)
	local label = Section(title, anchor)
	local block = Block(label, 20)
	local width = (CONTENT_WIDTH - (#options - 1) * 4) / #options
	for index, option in ipairs(options) do
		local button = UI.FlatButton(block, option.label, function() Filters.ToggleOption(options, option.key) end)
		button:SetWidth(width)
		button:SetPoint("LEFT", (index - 1) * (width + 4), 0)
		button.option, button.options = option, options
		tinsert(buttons, button)
	end
	return block
end

local function CreateMore(anchor)
	local label = Section("More", anchor)
	local block = Block(label, 62)
	pane.MyClass = UI.CheckRow(block, "No other " .. (UnitClass("player")) .. " in the group", Filters.ToggleMyClass)
	pane.Leavers = UI.CheckRow(block, "Hide groups with a flagged leaver", function()
		Filters.SetLocal("hideLeavers", not Filters.GetLocal("hideLeavers"))
	end)
	pane.Friends = UI.CheckRow(block, "Friends and guild first", function()
		Filters.SetLocal("friendsMixed", not Filters.GetLocal("friendsMixed"))
	end)
	for index, check in ipairs({ pane.MyClass, pane.Leavers, pane.Friends }) do
		check:SetPoint("TOPLEFT", 0, -(index - 1) * 21)
		check:SetWidth(CONTENT_WIDTH)
	end
	return block
end

-- Pane ----------------------------------------------------------------------

function FilterPane.Update()
	UpdatePresets()
	UpdateDungeons()
	UpdateParty()
	UpdateRating()
	for _, button in ipairs(pane.OptionButtons) do
		button:SetSelected(Filters.IsOptionSelected(button.options, button.option.key))
	end
	pane.MyClass:SetChecked(Filters.GetServer().needsMyClass)
	pane.Leavers:SetChecked(Filters.GetLocal("hideLeavers"))
	pane.Friends:SetChecked(not Filters.GetLocal("friendsMixed"))
	content:SetHeight(math.max(1, content:GetTop() and pane.Last:GetBottom()
		and content:GetTop() - pane.Last:GetBottom() + 4 or 500))
end

function FilterPane.Create(parent)
	pane = CreateFrame("Frame", nil, parent)
	FilterPane.frame = pane

	local scroll = CreateFrame("ScrollFrame", nil, pane, "ScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 8, -8)
	scroll:SetPoint("BOTTOMRIGHT", -20, 34)
	content = CreateFrame("Frame", nil, scroll)
	content:SetSize(CONTENT_WIDTH, 500)
	scroll:SetScrollChild(content)
	pane.Scroll = scroll

	pane.OptionButtons = {}
	local last = CreatePresets()
	last = CreateDungeons(last)
	last = CreateParty(last)
	last = CreateRating(last)
	last = CreateOptions("Playstyle", Filters.PLAYSTYLES, last, pane.OptionButtons)
	last = CreateOptions("Difficulty", Filters.DIFFICULTIES, last, pane.OptionButtons)
	pane.Last = CreateMore(last)

	local clear = UI.ActionButton(pane, "Clear all", 90, Filters.ClearAll)
	clear:SetPoint("BOTTOMLEFT", 8, 6)
	pane.Search = UI.ActionButton(pane, "Search again", 110, ns.SearchPane.Search)
	pane.Search:SetPoint("BOTTOMRIGHT", -8, 6)
	return pane
end
