local addonName, ns = ...

-- Colours and small widget builders shared by the split pane. Everything is
-- drawn from flat colours, Blizzard font objects and Blizzard atlases, so the
-- addon ships no art of its own.

local UI = {}
ns.UI = UI

UI.COLORS = {
	window = { 0.125, 0.114, 0.098 },
	dark = { 0.078, 0.071, 0.063 },
	darker = { 0.059, 0.051, 0.043 },
	row = { 0.165, 0.149, 0.125 },
	rowHover = { 0.216, 0.192, 0.157 },
	border = { 0.490, 0.416, 0.282 },
	borderDim = { 0.290, 0.251, 0.184 },
	gold = { 1.000, 0.835, 0.361 },
	selected = { 0.847, 0.663, 0.165 },
	muted = { 0.725, 0.682, 0.600 },
	white = { 0.95, 0.93, 0.89 },
	warning = { 1.000, 0.480, 0.400 },
	friend = { 0.510, 0.773, 1.000 },
	good = { 0.480, 0.850, 0.440 },
}

UI.ROLE_ATLAS = {
	TANK = "groupfinder-icon-role-micro-tank",
	HEALER = "groupfinder-icon-role-micro-heal",
	DAMAGER = "groupfinder-icon-role-micro-dps",
}
UI.ROLE_NAME = { TANK = TANK, HEALER = HEALER, DAMAGER = DAMAGER }

local EDGES = { "Top", "Bottom", "Left", "Right" }

function UI.Color(name)
	local color = UI.COLORS[name]
	return color[1], color[2], color[3]
end

-- A flat fill with a one pixel border on any frame.
function UI.Skin(frame, fill, border)
	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	frame.SkinFill = bg

	local edges = {}
	for _, side in ipairs(EDGES) do
		local edge = frame:CreateTexture(nil, "BORDER")
		edges[side] = edge
		if side == "Top" or side == "Bottom" then
			edge:SetPoint(side == "Top" and "TOPLEFT" or "BOTTOMLEFT")
			edge:SetPoint(side == "Top" and "TOPRIGHT" or "BOTTOMRIGHT")
			edge:SetHeight(1)
		else
			edge:SetPoint(side == "Left" and "TOPLEFT" or "TOPRIGHT")
			edge:SetPoint(side == "Left" and "BOTTOMLEFT" or "BOTTOMRIGHT")
			edge:SetWidth(1)
		end
	end
	frame.SkinEdges = edges
	UI.SetFill(frame, fill or "dark")
	UI.SetBorder(frame, border or "borderDim")
end

function UI.SetFill(frame, name, alpha)
	local r, g, b = UI.Color(name)
	frame.SkinFill:SetColorTexture(r, g, b, alpha or 1)
end

function UI.SetBorder(frame, name)
	local r, g, b = UI.Color(name)
	UI.SetBorderColor(frame, r, g, b)
end

function UI.SetBorderColor(frame, r, g, b)
	for _, edge in pairs(frame.SkinEdges) do
		edge:SetColorTexture(r, g, b, 1)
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

-- A flat toggle: chips, sort choices, playstyles, difficulties.
function UI.FlatButton(parent, text, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetHeight(20)
	UI.Skin(button, "row", "borderDim")
	button.Label = UI.Text(button, "GameFontHighlightSmall", "muted", "CENTER")
	button.Label:SetPoint("LEFT", 4, 0)
	button.Label:SetPoint("RIGHT", -4, 0)

	function button:SetLabel(label)
		self.Label:SetText(label)
	end
	function button:FitWidth(padding)
		self:SetWidth(math.ceil(self.Label:GetUnboundedStringWidth()) + (padding or 16))
	end
	function button:SetSelected(selected)
		self.selected = selected
		UI.SetBorder(self, selected and "selected" or "borderDim")
		self.Label:SetTextColor(UI.Color(selected and "gold" or "muted"))
	end

	button:SetScript("OnEnter", function(self) UI.SetFill(self, "rowHover") end)
	button:SetScript("OnLeave", function(self) UI.SetFill(self, "row") end)
	button:SetScript("OnClick", function(self)
		UI.PlayClick()
		onClick(self)
	end)
	button:SetLabel(text or "")
	return button
end

function UI.CheckRow(parent, text, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetHeight(20)
	button.Box = CreateFrame("Frame", nil, button)
	button.Box:SetSize(14, 14)
	button.Box:SetPoint("LEFT")
	UI.Skin(button.Box, "darker", "border")
	button.Mark = button.Box:CreateTexture(nil, "ARTWORK")
	button.Mark:SetPoint("CENTER")
	button.Mark:SetSize(8, 8)
	button.Mark:SetColorTexture(UI.Color("selected"))
	button.Label = UI.Text(button, "GameFontHighlightSmall", "white")
	button.Label:SetPoint("LEFT", button.Box, "RIGHT", 7, 0)
	button.Label:SetPoint("RIGHT")
	button.Label:SetText(text)
	function button:SetChecked(checked)
		self.Mark:SetShown(checked and true or false)
	end
	button:SetScript("OnClick", function(self)
		UI.PlayClick()
		onClick(self)
	end)
	return button
end

-- A square role slot. Solid in the member's class colour when filled,
-- outlined with a dim role icon when open.
function UI.RoleSlot(parent, size, clickable)
	local slot = CreateFrame(clickable and "Button" or "Frame", nil, parent)
	slot:SetSize(size, size)
	UI.Skin(slot, "darker", "borderDim")
	slot.Icon = slot:CreateTexture(nil, "ARTWORK")
	slot.Icon:SetPoint("TOPLEFT", 2, -2)
	slot.Icon:SetPoint("BOTTOMRIGHT", -2, 2)

	function slot:SetRole(role, classFilename)
		self.role = role
		self.Icon:SetAtlas(UI.ROLE_ATLAS[role])
		local color = classFilename and RAID_CLASS_COLORS[classFilename]
		if color then
			-- Darkened so that the light role icon shows on priest white too.
			self.SkinFill:SetColorTexture(color.r * 0.7, color.g * 0.7, color.b * 0.7, 1)
			UI.SetBorderColor(self, color.r, color.g, color.b)
			self.Icon:SetAlpha(1)
		else
			UI.SetFill(self, "darker")
			UI.SetBorder(self, clickable and "border" or "borderDim")
			self.Icon:SetAlpha(clickable and 0.8 or 0.35)
		end
	end
	return slot
end

-- A virtualised list with rows of varying height.
-- options: extent(data) -> height, create(row), update(row, data)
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
	view:SetElementExtentCalculator(function(_, data)
		return options.extent(data)
	end)
	view:SetElementInitializer("Button", function(row, data)
		if not row.created then
			row.created = true
			options.create(row)
		end
		row.data = data
		options.update(row, data)
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(list.ScrollBox, list.ScrollBar, view)

	function list:SetRows(rows)
		local provider = CreateDataProvider()
		for _, data in ipairs(rows) do
			provider:Insert(data)
		end
		self.ScrollBox:SetDataProvider(provider, ScrollBoxConstants.RetainScrollPosition)
	end
	return list
end
