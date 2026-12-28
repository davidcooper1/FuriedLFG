local addonName, ns = ...

-- Links to a player's page on Raider.IO and Warcraft Logs in the menu of a group.
--
-- The addons of these sites (RaiderIO, ArchonTooltip) add them, and in this menu
-- always for the group's leader. For another member, the menu says that it is for a
-- friend with the member's name and realm instead, and the addons go by that.

local MenuLinks = {}
ns.MenuLinks = MenuLinks

local GROUP_TAG = "MENU_FURIEDLFG_MEMBER" -- not known to any addon
local FRIEND_TAG = "MENU_UNIT_FRIEND"
local LOGS_TITLE = "Warcraft Logs"
local LOGS_POPUP = "WARCRAFTLOGS_COPY_URL"

local function GetContext(fullName)
	local name, realm = fullName:match("^([^%-]+)%-(.+)$")
	return { which = "FRIEND", name = name, server = realm, chatTarget = fullName }
end

-- The option that ArchonTooltip adds to the menu of a friend, or nil. The menu
-- itself is never shown.
local function GetLogsOption(owner, fullName)
	local root = MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultContextMenuMixin())
	Menu.PopulateDescription(function(_, description)
		description:SetTag(FRIEND_TAG, GetContext(fullName))
	end, owner, root)
	local isNext = false
	for _, item in root:EnumerateElementDescriptions() do
		if isNext then
			return item
		end
		isNext = MenuUtil.GetElementText(item) == LOGS_TITLE
	end
end

-- ArchonTooltip keeps the player of the last menu, and opens the link for them,
-- until a link was used. So this uses up the old one first.
local function OpenLogs(owner, fullName)
	for _ = 1, 2 do
		local option = GetLogsOption(owner, fullName)
		if option then
			StaticPopup_Hide(LOGS_POPUP)
			option:Pick(MenuInputContext.MouseButton, "LeftButton")
		end
	end
end

-- Runs open, which opens a group's menu, for a member other than the leader.
-- ArchonTooltip would add its link to the leader, and its own setting is the only
-- way to leave that out. open gets the text of the link for the member, or nil,
-- and must call Add while the menu is made.
function MenuLinks.OpenMenu(owner, fullName, open)
	local settings = ArchonTooltipSaved and ArchonTooltipSaved.Settings
	if not settings or not settings.MenuDropdownIntegration then
		open()
		return
	end
	local option = fullName and GetLogsOption(owner, fullName)
	local before = settings.MenuDropdownIntegration
	settings.MenuDropdownIntegration = false
	local ok, problem = pcall(open, option and MenuUtil.GetElementText(option))
	settings.MenuDropdownIntegration = before
	if not ok then
		geterrorhandler()(problem)
	end
end

-- Adds the links for "Name-Realm" to the menu, or keeps all out if that is nil.
function MenuLinks.Add(root, owner, fullName, logsText)
	if not fullName then
		root:SetTag(GROUP_TAG)
		return
	end
	-- RaiderIO adds its links by the tag once the menu is open.
	root:SetTag(FRIEND_TAG, GetContext(fullName))
	if logsText then
		root:CreateDivider()
		root:CreateTitle(LOGS_TITLE)
		root:CreateButton(logsText, function() OpenLogs(owner, fullName) end)
	end
end
