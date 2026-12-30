local addonName, ns = ...

-- Shared widget builders for the split pane. The look is Blizzard's: their
-- templates, atlases and font objects, mostly the ones the Group Finder itself
-- uses. The addon ships no art of its own.

local UI = {}
ns.UI = UI

local function FromBlizzard(color)
	return { color.r, color.g, color.b }
end

UI.COLORS = {
	gold = FromBlizzard(NORMAL_FONT_COLOR),
	white = FromBlizzard(HIGHLIGHT_FONT_COLOR),
	muted = { 0.65, 0.65, 0.65 },
	warning = FromBlizzard(RED_FONT_COLOR),
	good = FromBlizzard(GREEN_FONT_COLOR),
	friend = FromBlizzard(BATTLENET_FONT_COLOR),
}

-- Plain white role symbols, for on top of a class coloured circle.
UI.ROLE_ATLAS = {
	TANK = "groupfinder-icon-role-micro-tank",
	HEALER = "groupfinder-icon-role-micro-heal",
	DAMAGER = "groupfinder-icon-role-micro-dps",
}
-- Colours of the friend icon other than its own blue
UI.FRIEND_TINT = {
	guild = { 0.25, 1, 0.25 },
	community = { 1, 0.85, 0.1 },
	self = { 1, 1, 1 },
}
UI.ROLE_NAME = { TANK = TANK, HEALER = HEALER, DAMAGER = DAMAGER }

function UI.Color(name)
	local color = UI.COLORS[name]
	return color[1], color[2], color[3]
end

-- The dark marble box that Blizzard puts lists in.
function UI.Inset(parent)
	local inset = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	return inset
end

-- Background of a list row, as in Blizzard's search results: a faint fill, a
-- blue bar under the mouse and a yellow one when selected.
function UI.RowSkin(row, interactive)
	row.Fill = row:CreateTexture(nil, "BACKGROUND")
	row.Fill:SetAllPoints()
	row.Fill:SetColorTexture(1, 1, 1, 0.06)
	row.Selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.Selected:SetAllPoints()
	row.Selected:SetAtlas("groupfinder-highlightbar-yellow")
	row.Selected:SetBlendMode("ADD")
	row.Selected:SetAlpha(0.25) -- expanded rows carry text over the whole bar
	row.Selected:Hide()
	if interactive then
		row.Hover = row:CreateTexture(nil, "HIGHLIGHT")
		row.Hover:SetAllPoints()
		row.Hover:SetAtlas("groupfinder-highlightbar-blue")
		row.Hover:SetBlendMode("ADD")
	end
end

function UI.Text(parent, font, color, justify)
	local text = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
	text:SetJustifyH(justify or "LEFT")
	text:SetWordWrap(false)
	if color then
		text:SetTextColor(UI.Color(color))
	end
	return text
end

-- text may be a string or a function that returns the string (or nil for no
-- tooltip) when the mouse enters.
function UI.Tooltip(frame, text)
	frame:HookScript("OnEnter", function(self)
		local shown = text
		if type(shown) == "function" then
			shown = shown(self)
		end
		if shown then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(shown, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	frame:HookScript("OnLeave", GameTooltip_Hide)
end

function UI.PlayClick()
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end

-- Blizzard's red button, for real actions (search, sign up, invite).
function UI.ActionButton(parent, text, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 22)
	button:SetText(text)
	button:SetMotionScriptsWhileDisabled(true)
	button:SetScript("OnClick", function(self)
		UI.PlayClick()
		onClick(self)
	end)
	return button
end

-- The refresh button that Blizzard has next to its search box.
function UI.RefreshButton(parent, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(32, 32)
	button:SetNormalTexture("Interface\\Buttons\\UI-SquareButton-Up")
	button:SetPushedTexture("Interface\\Buttons\\UI-SquareButton-Down")
	button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	button.Icon = button:CreateTexture(nil, "ARTWORK", nil, 5)
	button.Icon:SetTexture("Interface\\Buttons\\UI-RefreshButton")
	button.Icon:SetSize(16, 16)
	button.Icon:SetPoint("CENTER", -1, 0)
	button:SetScript("OnMouseDown", function(self) self.Icon:SetPoint("CENTER", -2, -1) end)
	button:SetScript("OnMouseUp", function(self) self.Icon:SetPoint("CENTER", -1, 0) end)
	button:SetScript("OnClick", function(self)
		UI.PlayClick()
		onClick(self)
	end)
	UI.Tooltip(button, LFG_LIST_SEARCH_AGAIN)
	return button
end

-- The x that Blizzard has in its search boxes, to clear the text.
function UI.ClearButton(parent, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(17, 17)
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	button.Icon:SetAtlas("common-search-clearbutton")
	button.Icon:SetSize(10, 10)
	button.Icon:SetPoint("CENTER")
	button.Icon:SetAlpha(0.5)
	button:SetScript("OnClick", function(self)
		UI.PlayClick()
		onClick(self)
	end)
	button:SetScript("OnEnter", function(self) self.Icon:SetAlpha(1) end)
	button:SetScript("OnLeave", function(self) self.Icon:SetAlpha(0.5) end)
	return button
end

-- Blizzard's grey button, for toggles and small actions.
function UI.GreyButton(parent, width, height, onClick)
	local button = CreateFrame("Button", nil, parent, "UIMenuButtonStretchTemplate")
	button:SetSize(width, height)
	button:SetScript("OnClick", function(self, mouseButton)
		UI.PlayClick()
		onClick(self, mouseButton)
	end)
	return button
end

-- The red x that Blizzard uses to decline an applicant or cancel a sign-up.
function UI.CancelButton(parent, onClick)
	local button = UI.GreyButton(parent, 24, 22, onClick)
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	button.Icon:SetAtlas("groupfinder-icon-redx", true)
	button.Icon:SetPoint("CENTER")
	return button
end

function UI.CheckButton(parent, text, onClick)
	local button = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	button:SetSize(22, 22)
	button.Text:SetFontObject("GameFontHighlightSmall")
	button.Text:SetText(text)
	button.Text:ClearAllPoints()
	button.Text:SetPoint("LEFT", button, "RIGHT", 1, 0)
	button:SetHitRectInsets(0, -math.ceil(button.Text:GetStringWidth()) - 4, 0, 0)
	button:SetScript("OnClick", function(self)
		UI.PlayClick()
		onClick(self)
	end)
	return button
end

-- One spot in a party. Filled: Blizzard's class coloured circle with the role
-- on it. Open: the role icon, grey and dim.
function UI.RoleSlot(parent, size)
	local slot = CreateFrame("Frame", nil, parent)
	slot:SetSize(size, size)
	slot.Circle = slot:CreateTexture(nil, "ARTWORK")
	slot.Circle:SetAllPoints()
	slot.Icon = slot:CreateTexture(nil, "ARTWORK", nil, 1)
	slot.Icon:SetPoint("CENTER")

	function slot:SetRole(role, classFilename)
		self.role = role
		if classFilename then
			self.Circle:SetAtlas("groupfinder-icon-class-color-" .. string.lower(classFilename))
			self.Circle:SetDesaturated(false)
			self.Circle:SetAlpha(1)
			self.Icon:SetAtlas(UI.ROLE_ATLAS[role])
			self.Icon:SetSize(size * 0.72, size * 0.72)
			self.Icon:Show()
		else
			self.Circle:SetAtlas(GetMicroIconForRole(role))
			self.Circle:SetDesaturated(true)
			self.Circle:SetAlpha(0.4)
			self.Icon:Hide()
		end
	end
	return slot
end

-- Another role an applicant offered: a grey button with only the role icon.
function UI.RoleButton(parent, onClick)
	local button = UI.GreyButton(parent, 24, 22, onClick)
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	button.Icon:SetSize(16, 16)
	button.Icon:SetPoint("CENTER")
	function button:SetRole(role)
		self.role = role
		self.Icon:SetAtlas(GetMicroIconForRole(role))
	end
	return button
end

-- A role to pick, as in Blizzard's sign-up dialog: the role icon with a check box
-- on its corner. Both can be clicked.
function UI.RoleCheck(parent, role, size, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(size, size)
	button:SetNormalAtlas(GetIconForRole(role, false), TextureKitConstants.IgnoreAtlasSize)
	local check = CreateFrame("CheckButton", nil, button)
	button.Check = check
	check:SetSize(20, 19)
	check:SetPoint("BOTTOMLEFT", -5, -3)
	check:SetNormalAtlas("checkbox-minimal")
	check:SetPushedAtlas("checkbox-minimal")
	check:SetCheckedTexture("checkmark-minimal")
	check:GetCheckedTexture():SetAtlas("checkmark-minimal")
	check:SetScript("OnClick", function(self)
		PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		onClick()
	end)
	button:SetScript("OnClick", function() check:Click() end)
	UI.Tooltip(button, UI.ROLE_NAME[role])
	UI.Tooltip(check, UI.ROLE_NAME[role])
	return button
end

-- Blizzard's friend icon, with the account's name as the tooltip of Battle.net
-- friends. The art is blue. For other colours it is tinted and drawn twice,
-- because the tint alone is too dark to tell the colours apart.
function UI.FriendIcon(parent)
	local icon = CreateFrame("Frame", nil, parent)
	icon:SetSize(16, 15)
	local function CreatePart(layer)
		local part = icon:CreateTexture(nil, "ARTWORK", nil, layer)
		part:SetAtlas("groupfinder-icon-friend")
		part:SetSize(16, 15)
		part:SetPoint("LEFT")
		return part
	end
	icon.Icon = CreatePart(0)
	icon.Light = CreatePart(1)
	icon.Light:SetDesaturated(true)
	icon.Light:SetBlendMode("ADD")
	UI.Tooltip(icon, function(self) return self.tooltip end)

	-- friend: { kind, tooltip } from Friends.lua, or nil. Clicks always go to
	-- the frame below, and so does the mouse when there is no tooltip.
	function icon:SetFriend(friend)
		self:SetShown(friend ~= nil)
		self.tooltip = friend and friend.tooltip
		self:EnableMouse(false)
		self:SetMouseMotionEnabled(self.tooltip ~= nil)
		if friend then
			local color = UI.FRIEND_TINT[friend.kind]
			self.Icon:SetDesaturated(color ~= nil)
			self.Light:SetShown(color ~= nil)
			local r, g, b = 1, 1, 1
			if color then
				r, g, b = unpack(color)
			end
			self.Icon:SetVertexColor(r, g, b)
			self.Light:SetVertexColor(r, g, b)
		end
	end
	return icon
end

-- How many players of each role a raid group has: icon and number, three times.
function UI.RoleCounts(parent, size)
	local counts = CreateFrame("Frame", nil, parent)
	local width = size + 18
	counts:SetSize(3 * width, size)
	counts.Numbers = {}
	for index, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
		local icon = counts:CreateTexture(nil, "ARTWORK")
		icon:SetAtlas(GetMicroIconForRole(role))
		icon:SetSize(size, size)
		icon:SetPoint("LEFT", index * width - size, 0)
		local number = UI.Text(counts, "GameFontHighlightSmall", nil, "RIGHT")
		number:SetPoint("RIGHT", icon, "LEFT", -2, 0)
		counts.Numbers[role] = number
	end
	function counts:SetCounts(numbers)
		for role, text in pairs(self.Numbers) do
			local number = numbers[role] or 0
			text:SetText(number)
			text:SetTextColor(UI.Color(number > 0 and "white" or "muted"))
		end
	end
	return counts
end

local FULL_TEXTURE = { 0, 1, 0, 1 }

-- A dungeon's or raid's icon in the frame of the Mythic+ window. Shows initials when the
-- game has no icon for it.
function UI.DungeonIcon(parent, size)
	local icon = CreateFrame("Frame", nil, parent)
	icon:SetSize(size, size)
	icon.Texture = icon:CreateTexture(nil, "BACKGROUND")
	icon.Texture:SetPoint("TOPLEFT", 1, -1)
	icon.Texture:SetPoint("BOTTOMRIGHT", -1, 1)
	icon.Frame = icon:CreateTexture(nil, "BORDER")
	icon.Frame:SetAllPoints()
	icon.Frame:SetAtlas("ChallengeMode-DungeonIconFrame")
	icon.Symbol = icon:CreateTexture(nil, "ARTWORK") -- on top of the picture
	icon.Symbol:SetPoint("CENTER")
	icon.Symbol:SetSize(size * 0.65, size * 0.65)
	icon.Short = icon:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	icon.Short:SetPoint("CENTER")
	function icon:SetDungeon(dungeon)
		local texture, atlas = dungeon and dungeon.texture, dungeon and dungeon.atlas
		local hasPicture = texture and texture ~= 0
		if hasPicture then
			self.Texture:SetTexture(texture)
			self.Texture:SetTexCoord(unpack(dungeon.coords or FULL_TEXTURE))
		else
			self.Texture:SetColorTexture(0, 0, 0, 0.6)
		end
		-- Darker behind a symbol, so that it stands out
		local shade = hasPicture and atlas and 0.6 or 1
		self.Texture:SetVertexColor(shade, shade, shade)
		self.Symbol:SetShown(atlas ~= nil)
		if atlas then
			self.Symbol:SetAtlas(atlas)
		end
		self.Short:SetText(not hasPicture and not atlas and dungeon and dungeon.short or "")
	end
	return icon
end

-- A virtualised list with rows of varying height.
-- options: extent(data) -> height, create(row), update(row, data)
--
-- The elements of the list are places, whose data changes. So a redraw keeps
-- the row frames that are there, where a new data provider would make
-- the scroll box take down and set up all of them.
function UI.List(parent, options)
	local list = CreateFrame("Frame", nil, parent)
	list.ScrollBox = CreateFrame("Frame", nil, list, "WowScrollBoxList")
	list.ScrollBox:SetPoint("TOPLEFT")
	list.ScrollBox:SetPoint("BOTTOMRIGHT", -14, 0)
	list.ScrollBar = CreateFrame("EventFrame", nil, list, "MinimalScrollBar")
	list.ScrollBar:SetPoint("TOPLEFT", list.ScrollBox, "TOPRIGHT", 5, -4)
	list.ScrollBar:SetPoint("BOTTOMLEFT", list.ScrollBox, "BOTTOMRIGHT", 5, 4)
	list.ScrollBar:SetHideIfUnscrollable(true)

	local view = CreateScrollBoxListLinearView()
	view:SetPadding(0, 0, 0, 0, 3)
	view:SetElementExtentCalculator(function(_, place)
		return options.extent(place.data)
	end)
	view:SetElementInitializer("Button", function(row, place)
		if not row.created then
			row.created = true
			options.create(row)
		end
		row.data = place.data
		options.update(row, place.data)
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(list.ScrollBox, list.ScrollBar, view)

	local provider = CreateDataProvider()
	list.ScrollBox:SetDataProvider(provider)
	local shown = {}

	function list:SetRows(rows)
		local size = provider:GetSize()
		-- Rows for places that are new or come into view are set up by the scroll
		-- box; the ones already there are updated here.
		for _, row in ipairs(self.ScrollBox:GetFrames()) do
			shown[row] = true
		end
		provider:RemoveIndexRange(#rows + 1, size)
		for index = 1, math.min(size, #rows) do
			provider:Find(index).data = rows[index]
		end
		self.ScrollBox:ForEachFrame(function(row, place)
			if shown[row] then
				row.data = place.data
				options.update(row, place.data)
				row:SetHeight(options.extent(place.data))
			end
		end)
		wipe(shown)
		local added = {}
		for index = size + 1, #rows do
			tinsert(added, { data = rows[index] })
		end
		if #added > 0 then
			provider:InsertTable(added) -- lays out the list
		else
			self.ScrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately)
		end
	end
	return list
end
