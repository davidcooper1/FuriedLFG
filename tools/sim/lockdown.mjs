// Plays an active key: listings are secret while the split pane is open, closed
// and opened again. Fails on any error that the addon has a part in.
//   CASE=search|listed|fresh|freshlisted node <wow-ui-simulator>/wowsim.mjs run FuriedLFG --script tools/sim/lockdown.mjs --class WARRIOR
// search: the pane was open with results before the key; listed: with a listing
// as well; fresh and freshlisted: the pane is opened during the key.
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));
const scenario = process.env.CASE || 'listed';

export default async (S, run) => {
  const step = s => run.run(s);
  const secure = code => { const r = S.exec(code, '=dummy-data'); if (!r.ok) throw new Error(r.error); };
  S.fn('FLFG_FIRE', a => { const event = a.str(1), args = [2, 3, 4, 5].map(i => a.js(i)); S.later(() => S.fire(event, ...args)); });
  S.fn('FLFG_SECURE', a => { const r = S.exec(a.str(1), '=game'); if (!r.ok) throw new Error(r.error); });
  secure(fs.readFileSync(path.join(here, 'dummy-data.lua'), 'utf8'));
  secure(`HelpTip:HideAllSystem() HelpTip.Show = function() return false end
    Ambiguate = function(name) return (name:gsub("%-.*", "")) end
    GetCVarBitfield = function() return true end
    UnitGroupRolesAssigned = function(unit) return unit == "player" and "TANK" or "DAMAGER" end`);

  // The simulator counts repeats of an error on the first one
  const known = new Map(S.errors.map(e => [e, e.count]));
  let failures = 0;
  const check = label => {
    for (const e of S.errors) {
      const times = e.count - (known.get(e) || 0);
      if (times) { known.set(e, e.count); failures += times; console.log(`${label}: ${times}x ${e.msg}`); }
    }
  };
  const act = (label, ...steps) => { steps.forEach(step); step('wait 0.4'); check(label); };
  const fire = (event, args = '') => act(event, `secure FLFG_FIRE("${event}"${args})`);
  const isListed = scenario === 'listed' || scenario === 'freshlisted';
  const SPLIT = 'FuriedLFGSplitPane';

  const lock = on => {
    const event = state => step(`secure FLFG_FIRE("ADDON_RESTRICTION_STATE_CHANGED", 2, ${state})`);
    if (on) { event(1); step('wait 0.02'); }
    S.world.lockdown = S.world.restricted = on;
    event(on ? 2 : 0);
    step('wait 0.4');
    check(on ? 'key starts' : 'key ends');
  };
  const events = () => {
    for (const id of [1, 2, 3]) fire('LFG_LIST_SEARCH_RESULT_UPDATED', `, ${id}`);
    fire('LFG_LIST_UPDATE_SEARCH_RESULTS');
    fire('LFG_LIST_SEARCH_RESULTS_RECEIVED');
    fire('LFG_LIST_APPLICATION_STATUS_UPDATED', ', 6, "timedout", "applied", "x"');
    if (isListed) {
      fire('LFG_LIST_APPLICANT_LIST_UPDATED', ', true, true');
      fire('LFG_LIST_APPLICANT_UPDATED', ', 2');
      fire('LFG_LIST_ACTIVE_ENTRY_UPDATE', ', false');
    }
    fire('GROUP_ROSTER_UPDATE');
    fire('PARTY_LEADER_CHANGED');
    fire('LFG_ROLE_CHECK_UPDATE');
    for (const id of [1, 2, 3]) fire('LFG_LIST_SEARCH_RESULT_UPDATED', `, ${id}`);
  };
  const open = () => act('open', 'secure PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub")');
  const start = () => {
    open();
    act('find a group', 'secure FLFG_DEMO.applications = { 6, 8 }',
      'secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, 2, 0)',
      'click LFGListFrame.CategorySelection.FindGroupButton', 'wait 0.6');
    if (isListed) act('list', 'secure FLFG_DEMO.List()');
  };
  const isHidden = hidden => {
    step(`expect ${SPLIT}:IsVisible() and ${hidden ? '' : 'not '}${SPLIT}.Search.Message:IsShown()`);
    if (hidden) step(`expect ${SPLIT}.Search.Message.Text:GetText():find("hidden") and ${SPLIT}.Applicants.Message:GetText():find("hidden") and true`);
  };

  step('group 2');
  if (scenario.startsWith('fresh')) {
    lock(true);
    start();
  } else {
    start();
    act('search', `click ${SPLIT}.Search.Search`, 'wait 0.6');
    events();
    isHidden(false);
    lock(true);
  }
  isHidden(true);
  events();
  act('search', `click ${SPLIT}.Search.Search`, 'wait 0.6');
  if (scenario !== 'freshlisted') act('search box', 'click LFGListFrame.SearchPanel.SearchBox', 'key ENTER', 'wait 0.6');
  act('filters', `click ${SPLIT}.FilterTab`);
  act('toggle a filter', `click ${SPLIT}.Filters.Tiles[2]`);
  act('toggle a filter', `click ${SPLIT}.Filters.Tiles[2]`);
  act('first tab', `click ${SPLIT}.ApplicantTab`);
  act('close', 'secure HideUIPanel(PVEFrame)');
  events();
  open();
  isHidden(true);
  events();
  if (process.env.SHOTS) step(`shot ${path.join(process.env.SHOTS, `${scenario}-hidden.png`)}`);

  // Everything is back by itself afterwards, also Blizzard's own updates
  step('secure FLFG_DEMO.searched = true');
  lock(false);
  isHidden(false);
  step('expect LFGListFrame:IsEventRegistered("LFG_LIST_SEARCH_RESULT_UPDATED")');
  step('expect LFGListFrame.SearchPanel:IsShown()');
  if (isListed) step(`expect #C_LFGList.GetApplicants() > 0 and not (${SPLIT}.Applicants.Message:GetText() or ""):find("hidden")`);
  events();
  if (process.env.SHOTS) step(`shot ${path.join(process.env.SHOTS, `${scenario}-after.png`)}`);
  if (failures) step(`expect "${failures} errors" == "none"`);
};
