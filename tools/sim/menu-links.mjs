// Checks whom the links of the RaiderIO and ArchonTooltip addons in a group's menu
// are for. Without these addons it has stand-ins that work the same way. To test the
// real ones, name their folders too.
//   node <wow-ui-simulator>/wowsim.mjs run FuriedLFG --script tools/sim/menu-links.mjs --class WARRIOR
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));

export default async (S, run) => {
  const step = s => run.run(s);
  const load = (code, name) => { const r = S.exec(code, name); if (!r.ok) throw new Error(r.error); };
  S.fn('FLFG_FIRE', a => { const event = a.str(1), args = [2, 3, 4, 5].map(i => a.js ? a.js(i) : undefined); S.later(() => S.fire(event, ...args)); });
  S.fn('FLFG_SECURE', a => load(a.str(1), '=game'));
  load(fs.readFileSync(path.join(here, 'dummy-data.lua'), 'utf8'), '=dummy-data');
  load(`HelpTip:HideAllSystem() HelpTip.Show = function() return false end
    function FLFG_ROW(id)
      local found
      FuriedLFGSplitPane.Search.List.ScrollBox:ForEachFrame(function(row) if row:IsVisible() and row.data.id == id then found = row end end)
      return found
    end
    function FLFG_ITEMS()
      local items = {}
      for _, item in ipairs({ Menu.GetManager():GetOpenMenu():GetChildren() }) do
        local text = item:IsVisible() and item.fontString and item.fontString:GetText()
        if text then items[text] = item end
      end
      return items
    end
    function FLFG_LINK()
      for index = 1, 4 do
        local popup = _G["StaticPopup" .. index]
        if popup and popup:IsShown() and popup.which == "WARCRAFTLOGS_COPY_URL" then return popup:GetEditBox():GetText() end
      end
    end
    local first = StaticPopup1
    if first and not first.GetEditBox then StaticPopup1.GetEditBox = function(self) return self.EditBox end end`, '=helper');

  // Stand-ins, as addon code
  const lua = code => step('lua ' + code.replace(/\n\s*/g, ' '));
  lua(`if not ArchonTooltip then
      ArchonTooltipSaved = { Settings = { MenuDropdownIntegration = true } }
      local player = {}
      local function Add(root)
        root:CreateDivider()
        root:CreateTitle("Warcraft Logs")
        root:CreateButton("Copy WCL URL", function()
          if not player.name then return end
          StaticPopupDialogs.WARCRAFTLOGS_COPY_URL = StaticPopupDialogs.WARCRAFTLOGS_COPY_URL or { text = "%s", button2 = CLOSE, hasEditBox = true, timeout = 0,
            OnShow = function(self) self:GetEditBox():SetText(self.Text.text_arg2) end }
          StaticPopup_Show("WARCRAFTLOGS_COPY_URL", player.name, ("/character/us/%s/%s?"):format(player.realm or "stormrage", player.name):lower())
          player.name, player.realm = nil, nil
        end)
      end
      Menu.ModifyMenu("MENU_LFG_FRAME_SEARCH_ENTRY", function(owner, root)
        if not ArchonTooltipSaved.Settings.MenuDropdownIntegration then return end
        player.name, player.realm = strsplit("-", C_LFGList.GetSearchResultInfo(owner.resultID).leaderName)
        Add(root)
      end)
      Menu.ModifyMenu("MENU_UNIT_FRIEND", function(_, root, context)
        if not ArchonTooltipSaved.Settings.MenuDropdownIntegration then return end
        if not player.name and context.chatTarget then player.name, player.realm = strsplit("-", context.chatTarget) end
        if player.name then Add(root) end
      end)
    end`);
  lua(`if not FLFG_REAL_RAIDERIO then
      hooksecurefunc(Menu.GetManager(), "OpenContextMenu", function(_, owner, root)
        FLFG_RAIDERIO = nil
        if root.tag == "MENU_UNIT_FRIEND" then FLFG_RAIDERIO = root.contextData.name .. "-" .. root.contextData.server
        elseif root.tag == "MENU_LFG_FRAME_SEARCH_ENTRY" then FLFG_RAIDERIO = C_LFGList.GetSearchResultInfo(owner.resultID).leaderName end
      end)
    end`);

  step('secure PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub")'); step('wait 0.5');
  step('secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, 2, 0)');
  step('click LFGListFrame.CategorySelection.FindGroupButton'); step('wait 1');

  const slot = (id, index) => `FLFG_ROW(${id}).Slots[${index}]`;
  // The player that both links are for, or null for no links
  const check = (frame, player) => {
    step('secure StaticPopup_Hide("WARCRAFTLOGS_COPY_URL")');
    step(`click ${frame} RightButton`); step('wait 0.2');
    step(`expect FLFG_ITEMS()[WHISPER_LEADER] and FLFG_ITEMS()[LFG_LIST_REPORT_GROUP_FOR] and ArchonTooltipSaved.Settings.MenuDropdownIntegration`);
    if (!player) {
      step('expect not FLFG_ITEMS()["Copy WCL URL"] and not FLFG_ITEMS()["Warcraft Logs"] and FLFG_RAIDERIO == nil');
    } else {
      const [name, realm] = player.toLowerCase().split('-');
      step(`expect FLFG_RAIDERIO and FLFG_RAIDERIO:lower():find("${name}", 1, true) == 1`);
      if (realm !== 'stormrage') step(`expect FLFG_RAIDERIO:lower() == "${name}-${realm}"`);
      step('click FLFG_ITEMS()["Copy WCL URL"]'); step('wait 0.2');
      step('print FLFG_LINK()');
      step(`expect FLFG_LINK():find("/${realm}/${name}?", 1, true) and true`);
    }
    step('key ESCAPE'); step('wait 0.2');
    step('secure if not PVEFrame:IsShown() then PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub") end'); step('wait 0.3');
  };
  // In turns, because ArchonTooltip keeps the last player when a link was not used
  const open = frame => { step(`click ${frame} RightButton`); step('wait 0.2'); step('secure Menu.GetManager():CloseMenus()'); step('wait 0.1'); };
  check('FLFG_ROW(1)', 'Brannoch-Illidan'); // the leader, for the group itself
  open('FLFG_ROW(1)');
  check(slot(3, 1), 'Brakka-Area52');
  check(slot(3, 3), 'Vexley-Stormrage'); // guild member
  open(slot(3, 3));
  check(slot(1, 3), 'Ashveil-Dalaran'); // only match on Raider.IO
  check(slot(1, 1), 'Brannoch-Illidan'); // the leader's own icon
  open('FLFG_ROW(1)');
  check(slot(1, 2), null); // not named
  step('secure FLFG_DEMO.results[1].members[3].name = "Dornan" FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 1)'); step('wait 0.3');
  check(slot(1, 3), null); // no realm
  // The lines of an expanded group, also where there is no name
  step('click FLFG_ROW(1)'); step('wait 0.3');
  check('FLFG_ROW(1).Details.Members[1]', 'Brannoch-Illidan');
  check('FLFG_ROW(1).Details.Members[2]', null);
  step('click FLFG_ROW(3)'); step('wait 0.3');
  check('FLFG_ROW(3).Details.Members[1].Spec', 'Brakka-Area52');
  // The addon's own setting stays off
  step('lua ArchonTooltipSaved.Settings.MenuDropdownIntegration = false');
  step(`click ${slot(3, 1)} RightButton`); step('wait 0.2');
  step('expect not FLFG_ITEMS()["Copy WCL URL"] and FLFG_RAIDERIO == "Brakka-Area52" and ArchonTooltipSaved.Settings.MenuDropdownIntegration == false');
  // A report is still Blizzard's own, so it must not be tainted
  step('click FLFG_ITEMS()[LFG_LIST_REPORT_GROUP_FOR]'); step('wait 0.2');
  step('expect ReportFrame:IsShown() and ReportFrame.reportInfo.groupFinderSearchResultID == 3 and issecurevariable(ReportFrame, "reportInfo") and issecurevariable(ReportFrame.reportInfo, "groupFinderSearchResultID")');
};
