// Counts what the split pane asks the game for on each click, with a full set
// of 100 groups, 60 online friends and a community of 1000 members.
//   node <wow-ui-simulator>/wowsim.mjs run FuriedLFG --script tools/sim/lag.mjs --class WARRIOR
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));
const NS = 'FuriedLFGSplitPane';

export default async (S, run) => {
  const step = s => run.run(s);
  const secure = code => { const r = S.exec(code, '=lag'); if (!r.ok) throw new Error(r.error); };
  S.fn('FLFG_FIRE', a => { const event = a.str(1), args = [2, 3, 4, 5].map(i => a.js ? a.js(i) : undefined); S.later(() => S.fire(event, ...args)); });
  S.fn('FLFG_SECURE', a => { const r = S.exec(a.str(1), '=game'); if (!r.ok) throw new Error(r.error); });
  S.fn('FLFG_REPORT', a => { console.log(a.str(1)); });
  secure(fs.readFileSync(path.join(here, 'dummy-data.lua'), 'utf8'));
  secure(`
    HelpTip:HideAllSystem() HelpTip.Show = function() return false end
    Ambiguate = function(name) return (name:gsub("%-.*", "")) end
    GetCVarBitfield = function() return true end
    local L = C_LFGList
    -- 100 groups: the made-up ones over and over
    local function Base(id) return id == 1 and 2 or id == 2 and 3 or ({ 1, 4, 5, 6, 7, 8, 9, 10, 11, 12 })[id % 10 + 1] end
    local function Ids()
      local ids = {}
      if FLFG_DEMO.searched then for index = 1, 100 do ids[index] = index end end
      return #ids, ids
    end
    L.GetSearchResults, L.GetFilteredSearchResults = Ids, Ids
    for _, name in ipairs({ "GetSearchResultInfo", "GetSearchResultPlayerInfo", "GetSearchResultMemberCounts", "GetSearchResultFriends" }) do
      local original = L[name]
      L[name] = function(id, ...) return original(Base(id), ...) end
    end
    local account = C_BattleNet.GetFriendAccountInfo
    BNGetNumFriends = function() return 60, 60, 0, 0 end
    C_BattleNet.GetFriendAccountInfo = function() return account(1) end
    C_Club.GetClubMembers = function()
      local ids = {}
      if FLFG_DEMO.membersReady then for index = 1, 1000 do ids[index] = index end end
      return ids
    end
    C_Club.GetMemberInfo = function(_, id) return { name = "Member" .. id .. "-Illidan", classID = 1, isSelf = false } end

    -- Counting. FLFG_PEAK is the most calls in one frame.
    FLFG_CALLS, FLFG_TOTAL, FLFG_PEAK = 0, 0, 0
    local function Count(space, names)
      for _, name in ipairs(names) do
        local original = space[name]
        space[name] = function(...) FLFG_CALLS = FLFG_CALLS + 1 return original(...) end
      end
    end
    Count(L, { "GetSearchResultInfo", "GetSearchResultPlayerInfo", "GetActivityInfoTable", "GetActivityFullName", "GetApplicationInfo", "GetSearchResultFriends", "GetAdvancedFilter" })
    Count(C_BattleNet, { "GetFriendAccountInfo", "GetFriendNumGameAccounts", "GetFriendGameAccountInfo" })
    Count(C_Club, { "GetMemberInfo" })
    Count(C_MythicPlus, { "GetSeasonBestForMap" })
    CreateFrame("Frame"):SetScript("OnUpdate", function()
      FLFG_TOTAL, FLFG_PEAK, FLFG_CALLS = FLFG_TOTAL + FLFG_CALLS, math.max(FLFG_PEAK, FLFG_CALLS), 0
    end)
    function FLFG_ROW(base)
      local found
      ${NS}.Search.List.ScrollBox:ForEachFrame(function(row) if not found and row:IsVisible() and Base(row.data.id) == base then found = row end end)
      return found
    end`);
  step('secure PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub")'); step('wait 0.5');
  step('secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, 2, 0)');
  step('click LFGListFrame.CategorySelection.FindGroupButton'); step('wait 6');

  const reset = () => secure('FLFG_CALLS, FLFG_TOTAL, FLFG_PEAK = 0, 0, 0');
  const measure = (name, action, limit) => {
    reset();
    const start = performance.now();
    action(); step('wait 0.5');
    secure(`FLFG_REPORT(("%-28s %5d calls, %5d in one frame, ${Math.round(performance.now() - start)} ms in the simulator"):format("${name}", FLFG_TOTAL, FLFG_PEAK))`);
    if (limit) step(`expect FLFG_TOTAL <= ${limit}`);
  };
  // Up to three calls for each online friend
  measure('expand a group', () => step('click FLFG_ROW(2)'), 200);
  step('wait 31'); // friends are read again
  measure('expand one with friends', () => step('click FLFG_ROW(3)'), 200);
  measure('collapse it', () => step('click FLFG_ROW(3)'), 60);
  // Many clicks on one group: the row frames stay, none are set up again
  secure(`FLFG_ACQUIRED = 0 ${NS}.Search.List.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnAcquiredFrame, function() FLFG_ACQUIRED = FLFG_ACQUIRED + 1 end, {})`);
  measure('30 clicks on a group', () => { for (let i = 0; i < 30; i++) step('click FLFG_ROW(3)'); }, 60);
  secure('FLFG_REPORT(FLFG_ACQUIRED .. " rows came into view")');
  measure('open List a key', () => step(`click ${NS}.Applicants.ListKey`), 60);
  measure('back', () => step(`click ${NS}.Applicants.KeyForm.Back`), 60);
  measure('one group changes', () => secure('FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 5)'), 60);
  measure('a new search', () => step(`click ${NS}.Search.Search`));
};
