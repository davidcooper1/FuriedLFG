// Opens the split pane in the UI simulator with made-up groups and applicants,
// clicks through it and takes screenshots into $SHOTS (default: this folder).
//   node <wow-ui-simulator>/wowsim.mjs run FuriedLFG --script tools/sim/split-pane.mjs --class WARRIOR
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));
const shots = process.env.SHOTS || here;

export default async (S, run) => {
  if (process.env.NO_PLACEHOLDERS) S.opt.placeholders = false; // hide the outlines of missing art
  const step = s => run.run(s);
  const secure = code => { const r = S.exec(code, '=dummy-data'); if (!r.ok) throw new Error(r.error); };
  S.fn('FLFG_FIRE', a => { const event = a.str(1), args = [2, 3, 4, 5].map(i => a.js ? a.js(i) : undefined); S.later(() => S.fire(event, ...args)); });
  secure(fs.readFileSync(path.join(here, 'dummy-data.lua'), 'utf8'));
  // Park the mouse first, so that no tooltip covers the pane
  const shot = name => { step('move 5 5'); step('wait 0.1'); step(`shot ${path.join(shots, name)}`); };

  const visible = name => step(`expect ${name}:IsVisible()`);
  const helper = `
    function FLFG_ROW(pane, test)
      local found
      pane.List.ScrollBox:ForEachFrame(function(row) if not found and row:IsVisible() and test(row.data) then found = row end end)
      return found
    end
    HelpTip:HideAllSystem() HelpTip.Show = function() return false end
    Ambiguate = function(name) return (name:gsub("%-.*", "")) end
    UnitGroupRolesAssigned = function(unit) return unit == "player" and "TANK" or "DAMAGER" end
    GetCVarBitfield = function() return true end`;
  secure(helper);
  secure(`for _, name in ipairs({ "PlayerFrame", "ChatFrame1", "MainActionBar", "MinimapCluster", "PartyFrame", "GeneralDockManager", "MainStatusTrackingBarContainer", "MicroMenuContainer", "BagsBar", "CompactRaidFrameManager" }) do
    if _G[name] then _G[name]:SetAlpha(0) end end`);
  const NS = 'FuriedLFGSplitPane';
  const applicant = id => `FLFG_ROW(FuriedLFGSplitPane.Applicants, function(d) return d.applicant and d.applicant.id == ${id} end)`;
  const group = id => `FLFG_ROW(FuriedLFGSplitPane.Search, function(d) return d.id == ${id} end)`;

  // Not listed: search, sign-ups on the right
  step('secure PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub")');
  step('wait 0.5');
  step(`expect not ${NS}:IsShown()`);
  step('expect math.abs(PVEFrame:GetWidth() - PVE_FRAME_BASE_WIDTH) < 1');
  step('secure FLFG_DEMO.applications = { 6, 8 }');
  step('secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, 2, 0)');
  step('click LFGListFrame.CategorySelection.FindGroupButton');
  step('wait 1');
  visible(NS);
  // The simulator draws tiled textures unflipped, which breaks the middle of Blizzard's top tabs
  secure(`for _, tab in ipairs({ ${NS}.ApplicantTab, ${NS}.FilterTab }) do
    for _, key in ipairs({ "Middle", "MiddleActive", "MiddleHighlight" }) do tab[key]:SetHorizTile(false) end end`);
  for (const name of ['_uiframe-tab-center', '_uiframe-activetab-center']) { const atlas = S.atlas(name); if (atlas) atlas.th = 0; }
  shot('1-not-listed.png');

  // Sign up from an expanded row
  step(`click ${group(1)}`);
  step('wait 0.3');
  shot('2-expanded.png');
  step(`click ${group(1)}.Details.SignUp`);
  step('wait 0.2');
  visible('LFGListApplicationDialog');
  step('expect LFGListApplicationDialog.resultID == 1');
  step('secure StaticPopupSpecial_Hide(LFGListApplicationDialog)');

  // Listed: applicants next to the results
  step('secure FLFG_DEMO.applications = {}');
  step('group 1');
  step('secure FLFG_DEMO.List()');
  step('wait 0.5');
  step('expect LFGListFrame.activePanel == LFGListFrame.ApplicationViewer');
  visible(NS);
  visible('LFGListFrame.ApplicationViewer.EditButton');
  step(`click ${group(1)}`); step('move 1800 700'); step('wait 0.3');
  shot('3-applicants.png');

  // Bring the druid as DPS, then invite
  step(`click ${applicant(1)}.Members[1].Others[2]`);
  step('wait 0.3');
  step('expect FLFG_DEMO.roleCalls[1] == "1:1:DAMAGER"');
  step(`click ${applicant(3)}.Invite`);
  step('wait 0.3');
  step('expect FLFG_DEMO.invites[1] == 3');
  step('move 1800 700'); step('wait 0.1');
  shot('4-invited.png');

  // Filters
  step(`click ${NS}.FilterTab`);
  step('wait 0.3');
  const F = 'FuriedLFGSplitPane.Filters';
  step(`click ${F}.Tiles[2]`); step('wait 0.2');
  step(`click ${F}.Tiles[6]`); step('wait 0.2');
  step(`click ${F}.Tiles[7]`); step('wait 0.2');
  step(`click ${F}.Spots[3]`); step('wait 0.2');
  step(`click ${F}.Slider`); step('wait 0.3');
  step('expect #C_LFGList.GetAdvancedFilter().activities == 3');
  step('expect C_LFGList.GetAdvancedFilter().needsDamage');
  shot('5-filters.png');
  step(`lua FuriedLFGSplitPane.Filters.Scroll:SetVerticalScroll(FuriedLFGSplitPane.Filters.Scroll:GetVerticalScrollRange())`);
  step('wait 0.2');
  shot('6-filters-bottom.png');
  step(`lua FuriedLFGSplitPane.Filters.Scroll:SetVerticalScroll(0)`);

  // Presets: type the range, Enter searches and sends the advanced filter
  step(`click ${F}.Push`);
  step('wait 0.3');
  visible(`${NS}.Search.Hint`);
  step(`expect ${F}.Push.range == "12-14"`);
  shot('7-preset.png');
  step('secure FLFG_BEFORE = FLFG_DEMO.searches');
  step('type 12-14'); step('key ENTER'); step('wait 1');
  step('expect FLFG_DEMO.searches == FLFG_BEFORE + 1');
  step('expect FLFG_DEMO.searchArgs[6] and FLFG_DEMO.searchArgs[6].minimumRating > 0');
  step(`expect not ${NS}.Search.Hint:IsShown()`);

  // Combat, tab change, delist, leaving
  step(`click ${NS}.ApplicantTab`);
  step('combat on'); step('wait 0.5');
  step('event LFG_LIST_APPLICANT_LIST_UPDATED'); step('wait 0.5');
  step('secure PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub")'); step('wait 0.3');
  visible(NS);
  step('combat off');
  step('click LFGListFrame.ApplicationViewer.RemoveEntryButton'); step('wait 0.5');
  step(`expect not ${NS}:IsVisible()`);
  step('expect math.abs(PVEFrame:GetWidth() - PVE_FRAME_BASE_WIDTH) < 1');
  step('expect LFGListFrame.CategorySelection:IsVisible()');
};
