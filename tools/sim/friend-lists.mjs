// Friends must show without opening Blizzard's friends list: the game sends the
// lists only when asked, and here the answers come after the search results.
//   node <wow-ui-simulator>/wowsim.mjs run FuriedLFG --script tools/sim/friend-lists.mjs --class WARRIOR
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));

export default async (S, run) => {
  const step = s => run.run(s);
  const secure = code => { const r = S.exec(code, '=game'); if (!r.ok) throw new Error(r.error); };
  S.fn('FLFG_FIRE', a => { const event = a.str(1), args = [2, 3, 4, 5].map(i => a.js ? a.js(i) : undefined); S.later(() => S.fire(event, ...args)); });
  S.fn('FLFG_SECURE', a => secure(a.str(1)));
  secure(fs.readFileSync(path.join(here, 'dummy-data.lua'), 'utf8'));
  secure(`
    HelpTip:HideAllSystem() HelpTip.Show = function() return false end
    Ambiguate = function(name) return (name:gsub("%-.*", "")) end
    GetCVarBitfield = function() return true end
    FLFG_ASKED = { friends = 0, guild = 0 }
    local hasFriends, hasGuild, hasBNet, namesAsked = false, false, false, 0
    IsInGuild = function() return true end
    C_FriendList.IsLegacyFriendSystemEnabled = function() return true end
    C_FriendList.ShowFriends = function() FLFG_ASKED.friends = FLFG_ASKED.friends + 1 end
    C_GuildInfo.GuildRoster = function() FLFG_ASKED.guild = FLFG_ASKED.guild + 1 end
    function FLFG_ANSWER(kind)
      if kind == "friends" then hasFriends = true FLFG_FIRE("FRIENDLIST_UPDATE") end
      if kind == "guild" then hasGuild = true FLFG_FIRE("GUILD_ROSTER_UPDATE", false) end
      if kind == "bnet" then hasBNet = true FLFG_FIRE("BN_FRIEND_INFO_CHANGED", 1) end
    end
    local info, friends = C_LFGList.GetSearchResultInfo, C_LFGList.GetSearchResultFriends
    C_LFGList.GetSearchResultInfo = function(id)
      local result = info(id)
      if result and id == 3 then
        result = CopyTable(result)
        if not hasFriends then result.numCharFriends = 0 end
        if not hasGuild then result.numGuildMates = 0 end
        if not hasBNet then result.numBNetFriends = 0 end
      end
      return result
    end
    C_LFGList.GetSearchResultFriends = function(id)
      local bnet, character, guild = friends(id)
      return hasBNet and bnet or {}, hasFriends and character or {}, hasGuild and guild or {}
    end
    local game = C_BattleNet.GetFriendGameAccountInfo
    C_BattleNet.GetFriendGameAccountInfo = function(...)
      local account = game(...)
      if not hasBNet then account.characterName, account.clientProgram = nil, "" end
      return account
    end
    -- An offline favorite comes before the friends who are online
    local accountInfo, isAsked = C_BattleNet.GetFriendAccountInfo, C_BattleNet.GetFriendGameAccountInfo
    BNGetNumFriends = function() return 3, 2, 1, 0 end
    C_BattleNet.GetFriendAccountInfo = function(index) return index > 1 and accountInfo(4 - index) or { accountName = "Off", battleTag = "Off#1", gameAccountInfo = {} } end
    C_BattleNet.GetFriendNumGameAccounts = function(index) return index > 1 and 1 or 0 end
    C_BattleNet.GetFriendGameAccountInfo = function(index, account) return isAsked(4 - index, account) end
    local isGuildMember, player = IsGuildMember, GetPlayerInfoByGUID
    IsGuildMember = function(guid) return hasGuild and isGuildMember(guid) end
    GetPlayerInfoByGUID = function(guid)
      if guid == "GUID-Vexira" then
        namesAsked = namesAsked + 1
        if namesAsked < 3 then return end
      end
      return player(guid)
    end
    function FLFG_ROW(id)
      local found
      FuriedLFGSplitPane.Search.List.ScrollBox:ForEachFrame(function(row) if row:IsVisible() and row.data.id == id then found = row end end)
      return found
    end
    function FLFG_KIND(id, name)
      for _, member in ipairs(FLFG_ROW(id).data.members) do
        if member.name == name then return member.friend and member.friend.kind or "none" end
      end
    end`);

  step('slash /flfg debug');
  step('secure FLFG_DEMO.quickJoin = true');
  step('secure PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub")'); step('wait 0.5');
  step('secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, GROUP_FINDER_CATEGORY_ID_DUNGEONS, 0)');
  step('click LFGListFrame.CategorySelection.FindGroupButton'); step('wait 0.6');

  // Asked once, not on every redraw
  step('expect FLFG_ASKED.friends == 1 and FLFG_ASKED.guild == 1');
  step('click FLFG_ROW(3)'); step('wait 0.2');
  step('expect FLFG_KIND(3, "Brakka") == "none" and FLFG_KIND(3, "Korrash") == "none"');

  // Each answer shows up by itself in the group that is already expanded
  step('secure FLFG_ANSWER("bnet")'); step('wait 1.3');
  step('expect FLFG_KIND(3, "Korrash") == "bnet"');
  step('secure FLFG_ANSWER("friends")'); step('wait 0.3');
  step('expect FLFG_KIND(3, "Brakka") == "character" and FLFG_KIND(3, "Vexley") ~= "guild"');
  step('secure FLFG_ANSWER("guild")'); step('wait 0.3');
  step('expect FLFG_KIND(3, "Vexley") == "guild"');

  step('expect FLFG_ASKED.friends == 1 and FLFG_ASKED.guild == 1');

  // The log has what the game knew when the pane and Blizzard's list opened
  step('secure FriendsFrame:Hide() FriendsFrame:Show() FriendsFrame:Hide()'); step('wait 1.2');
  step('secure FLFG_LOG = table.concat(FuriedLFGDB.log, "\\n")');
  step('expect FLFG_LOG:find("split pane opened: Battle.net 3, online 2", 1, true) and FLFG_LOG:find("list opened: Battle.net 3", 1, true) and true');

  // A Quick Join name that the game had to look up first
  step('wait 3');
  step('click FLFG_ROW(6)'); step('wait 0.3');
  step('expect FLFG_KIND(6, "Vexira") == "bnet"');
};
