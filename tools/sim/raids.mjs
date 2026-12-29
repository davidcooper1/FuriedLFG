// The split pane for raids in the UI simulator, with made-up groups: search,
// filters, listing, applicants, switching to dungeons and back, and hidden listings.
//   node <wow-ui-simulator>/wowsim.mjs run FuriedLFG --script tools/sim/raids.mjs --class WARRIOR
// Screenshots go to $SHOTS, if set.
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';

const here = path.dirname(fileURLToPath(import.meta.url));

export default async (S, run) => {
  if (process.env.NO_PLACEHOLDERS) S.opt.placeholders = false;
  const step = s => run.run(s);
  const secure = code => { const r = S.exec(code, '=dummy-data'); if (!r.ok) throw new Error(r.error); };
  S.fn('FLFG_FIRE', a => { const event = a.str(1), args = [2, 3, 4, 5].map(i => a.js(i)); S.later(() => S.fire(event, ...args)); });
  S.fn('FLFG_SECURE', a => { const r = S.exec(a.str(1), '=game'); if (!r.ok) throw new Error(r.error); });
  for (const file of ['dummy-data.lua', 'raid-data.lua']) secure(fs.readFileSync(path.join(here, file), 'utf8'));
  const shot = name => { step('move 5 5'); step('wait 0.1'); if (process.env.SHOTS) step(`shot ${path.join(process.env.SHOTS, name)}`); };
  secure(`
    function FLFG_ROW(pane, test)
      local found
      pane.List.ScrollBox:ForEachFrame(function(row) if not found and row:IsVisible() and test(row.data) then found = row end end)
      return found
    end
    function FLFG_MENU(text)
      for _, menu in ipairs({ Menu.GetManager():GetOpenMenu(), FLFG_SUBMENU }) do
        for _, item in ipairs({ menu:GetChildren() }) do
          if item:IsVisible() and item.fontString and item.fontString:GetText() == text then return item end
        end
      end
    end
    HelpTip:HideAllSystem() HelpTip.Show = function() return false end
    Ambiguate = function(name) return (name:gsub("%-.*", "")) end
    UnitGroupRolesAssigned = function(unit) return unit == "player" and "TANK" or "DAMAGER" end
    GetCVarBitfield = function() return true end
    hooksecurefunc(UIErrorsFrame, "AddExternalErrorMessage", function(_, text) FLFG_ERROR = text end)`);
  const NS = 'FuriedLFGSplitPane', F = `${NS}.Filters.RaidPage`, form = `${NS}.Applicants.KeyForm`;
  const name = 'LFGListFrame.EntryCreation.Name';
  const group = id => `FLFG_ROW(${NS}.Search, function(d) return d.id == ${id} end)`;
  const applicant = id => `FLFG_ROW(${NS}.Applicants, function(d) return d.applicant and d.applicant.id == ${id} end)`;
  const click = (what, button = '') => { step(`click ${what} ${button}`.trim()); step('wait 0.3'); };
  const count = text => step(`expect ${NS}.Search.Count:GetText() == "${text}"`);
  const select = (category, filters) => step(`secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, ${category}, ${filters})`);
  const find = () => { step('click LFGListFrame.CategorySelection.FindGroupButton'); step('wait 1'); };

  step('secure PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub")'); step('wait 0.5');

  // Legacy raids keep Blizzard's panels, for searching and listing
  select(3, 2); find();
  step(`expect not ${NS}:IsVisible() and LFGListFrame.SearchPanel:IsVisible()`);
  click('LFGListFrame.SearchPanel.BackButton');
  click('LFGListFrame.CategorySelection.StartGroupButton');
  step(`expect not ${NS}:IsVisible() and LFGListFrame.activePanel == LFGListFrame.EntryCreation`);
  click('LFGListFrame.EntryCreation.CancelButton');

  // Search
  select(3, 1); find();
  step(`expect ${NS}:IsVisible() and FLFG_DEMO.searchArgs[1] == 3 and FLFG_DEMO.searchArgs[6] == nil and FLFG_DEMO.raidInfo == 1`);
  count('8 groups');
  step('expect FLFG_DEMO.playerReads == 0');
  step(`expect ${group(202)}.Counts:IsShown() and not ${group(202)}.Slots[1]:IsShown()`);
  step(`expect ${group(202)}.Counts.Numbers.TANK:GetText() == "1" and ${group(202)}.Counts.Numbers.HEALER:GetText() == "3" and ${group(202)}.Counts.Numbers.DAMAGER:GetText() == "9"`);
  step(`expect ${group(202)}.Rating:GetText() == "3/8" and ${group(201)}.Rating:GetText() == "0/8"`);
  step(`expect ${group(202)}.Sub:GetText() == "Heroic Venomous Abyss, Relaxed"`);
  shot('raid-1-search.png');

  // An expanded group: players, bosses, friends
  click(group(203));
  const details = id => `${group(id)}.RaidDetails`;
  step(`expect ${details(203)}.Icons[26]:IsShown() and #${details(203)}.Icons == 26 and FLFG_DEMO.playerReads == 26`);
  step(`expect ${details(203)}.Bosses:GetText():find("Coil of the Deep") and not ${details(203)}.Bosses:GetText():find("Aspis")`);
  step(`expect ${details(203)}.Bosses:GetTop() < ${details(203)}.Icons[26]:GetBottom() and ${details(203)}.Bosses:GetBottom() > ${details(203)}.SignUp:GetTop()`);
  shot('raid-2-expanded.png');
  click(group(202));
  step(`expect ${details(202)}.Friends:GetText():find("Ashveil %(Ash#1122%)") and true`);
  step(`expect ${details(202)}.Friends:GetTop() < ${details(202)}.Bosses:GetBottom() and ${details(202)}.Friends:GetBottom() > ${details(202)}.SignUp:GetTop()`);
  step(`expect ${details(202)}.Requirement:GetText() == "Needs 268 item level"`);
  step(`hover ${details(202)}.Icons[1]`); step('wait 0.4');
  step('expect GameTooltipTextLeft1:GetText():find("Raidlead2") and GameTooltipTextLeft2:GetText() == "Protection Warrior"');
  shot('raid-3-friend.png');
  // Right-click on a player: whisper
  secure('function FLFG_ICON(details, name) for _, icon in ipairs(details.Icons) do if icon.member.name == name then return icon end end end');
  click(`FLFG_ICON(${details(202)}, "Ashveil")`, 'RightButton');
  step('expect FLFG_MENU("Whisper Ash#1122") and true');
  step('key ESCAPE'); step('wait 0.2');
  step('secure if not PVEFrame:IsShown() then PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub") end'); step('wait 0.3');
  click(`${details(202)}.SignUp`);
  step('expect FLFG_DEMO.applied:find("^202 true false") and true');
  step('secure C_LFGList.CancelApplication(202)'); step('wait 0.3');

  // Filters
  click(`${NS}.FilterTab`);
  step(`expect ${F}:IsVisible() and not ${NS}.Filters.DungeonPage:IsShown() and #${F}.Tiles == 7`);
  step(`expect ${F}.Tiles[1].Short:GetText() == "VA" and ${F}.Tiles[1].Best:GetText() == "3/8" and ${F}.Tiles[3].Short:GetText() == "MoQ" and ${F}.Tiles[5].Short:GetText() == "Spore"`);
  step(`expect ${F}.Tiles[6].Short:GetText() == "WB"`);
  const skull = (tile, name) => step(`expect ${F}.Tiles[${tile}].Icon.Symbol:IsShown() and ${F}.Tiles[${tile}].Icon.Symbol:GetAtlas():lower() == "ui-hud-minimap-guildbanner-${name}-large"`);
  skull(6, 'normal'); skull(7, 'heroic');
  step(`expect ${F}.Tiles[6].Icon.Texture:GetTexture() == 7654321 and ${F}.Tiles[7].Icon.Texture:GetTexture() == 7654321 and EJ_GetCurrentTier() == 13`);
  step(`expect not ${F}.Tiles[1].Icon.Symbol:IsShown() and ${F}.Tiles[1].Icon.Texture:GetTexture() ~= 1234567`);
  step(`hover ${F}.Tiles[1]`); step('wait 0.2');
  step('expect GameTooltipTextLeft1:GetText():find("Normal: 8/8 defeated\\nHeroic: 3/8 defeated") and true');
  click(`${F}.Tiles[1]`); count('5 of 8 groups');
  const lit = (key, alpha, checked) => step(`expect math.abs(${F}.Difficulties.${key}.Icon:GetAlpha() - ${alpha}) < 0.01 and ${F}.Difficulties.${key}.Check:IsShown() == ${checked}`);
  for (const [key, label] of [['normal', 'PLAYER_DIFFICULTY1'], ['heroic', 'PLAYER_DIFFICULTY2'], ['mythic', 'PLAYER_DIFFICULTY6']]) {
    lit(key, 1, false);
    step(`expect ${F}.Difficulties.${key}.Icon.Symbol:GetAtlas():lower() == "ui-hud-minimap-guildbanner-${key}-large"`);
    step(`hover ${F}.Difficulties.${key}`); step('wait 0.2'); step(`expect GameTooltip:IsShown() and GameTooltipTextLeft1:GetText() == ${label}`);
  }
  click(`${F}.Difficulties.heroic`); count('3 of 8 groups');
  lit('heroic', 1, true); lit('normal', 0.6, false);
  click(`${F}.Checks.needed`); count('2 of 8 groups'); // 5/8 has two that I need
  step(`expect ${group(201)} and ${group(202)} and not ${group(203)}`);
  click(`${F}.Checks.fresh`); count('1 of 8 groups');
  step(`expect not ${F}.Checks.needed:GetChecked() and ${F}.Checks.fresh:GetChecked()`);
  // A second click clears it
  click(`${F}.Checks.fresh`); count('3 of 8 groups');
  step(`expect not ${F}.Checks.needed:GetChecked() and not ${F}.Checks.fresh:GetChecked()`);
  click(`${F}.Checks.needsTank`); count('1 of 8 groups');
  shot('raid-4-filters.png');
  click(`${F}.Checks.needsTank`);
  click(`${F}.Checks.needsHealer`); count('1 of 8 groups');
  click(`${F}.Checks.needsHealer`);
  step('group 4'); click(`${F}.Checks.fitsGroup`); count('2 of 8 groups'); // 26 + 5 do not fit in 30
  step('group 0'); click(`${F}.Checks.fitsGroup`); count('3 of 8 groups');
  // The search asks for these activities only, in one call
  const search = `${NS}.Filters.Search`;
  step('secure FLFG_BEFORE = FLFG_DEMO.searches');
  click(search); step('wait 0.7');
  step('expect FLFG_DEMO.searches == FLFG_BEFORE + 1 and #FLFG_DEMO.searchArgs[7] == 1 and FLFG_DEMO.searchArgs[7][1] == 3012 and FLFG_DEMO.searchArgs[2] == 1');
  count('3 groups');
  // Refused: the next search is for all raids, the one after that not
  click(search); step('event LFG_LIST_SEARCH_FAILED "x"'); step('wait 0.7');
  click(search); step('wait 0.7'); step('expect FLFG_DEMO.searchArgs[1] == 3 and FLFG_DEMO.searchArgs[7] == nil'); count('3 of 8 groups');
  click(search); step('wait 0.7'); step('expect #FLFG_DEMO.searchArgs[7] == 1');
  // Chips remove a filter
  step(`expect ${NS}.Search.Chips.Buttons[1].Label:GetText() == "VA" and ${NS}.Search.Chips.Buttons[2].Label:GetText() == "Heroic" and not ${NS}.Search.Chips.Buttons[3]:IsShown()`);
  click(`${NS}.Search.Chips.Buttons[1]`);
  step(`expect ${NS}.Search.Chips.Buttons[1].Label:GetText() == "Heroic"`);
  // Sorting
  click(`${NS}.Filters.Search`); step('wait 0.7'); count('4 groups');
  click(`${NS}.Search.Sort`); click('FLFG_MENU("Fullest")');
  step(`expect ${group(203)}:GetTop() > ${group(201)}:GetTop() and ${group(202)}:GetTop() > ${group(203)}:GetTop()`); // 202 has a friend
  click(`${NS}.Search.Sort`); click('FLFG_MENU("Least cleared")');
  step(`expect ${group(201)}:GetTop() > ${group(203)}:GetTop()`);
  click(`${NS}.Search.Sort`); click('FLFG_MENU("Newest")');
  step(`secure ${NS}.Filters.Scroll:SetVerticalScroll(${NS}.Filters.Scroll:GetVerticalScrollRange())`); step('wait 0.2');
  shot('raid-5-filters-bottom.png');
  step(`secure ${NS}.Filters.Scroll:SetVerticalScroll(0)`);

  // Dungeons: their own filters and sorting, and no raids
  click('LFGListFrame.SearchPanel.BackButton');
  select(2, 0); find();
  step(`expect ${NS}.Filters.DungeonPage:IsVisible() and not ${F}:IsShown() and not ${NS}.Search.Chips.Buttons[1]:IsShown()`);
  step('expect FLFG_DEMO.searchArgs[1] == 2 and FLFG_DEMO.searchArgs[6] and FLFG_DEMO.searchArgs[7] == nil');
  count('12 groups');
  step(`expect ${group(1)}.Slots[1]:IsShown() and not ${group(1)}.Counts:IsShown()`);
  click(`${NS}.ApplicantTab`);
  step(`expect ${NS}.Applicants.ListKey.Title:GetText() == "List a key?"`);
  click('LFGListFrame.SearchPanel.BackButton');
  select(3, 1); find();
  step(`expect ${NS}.Search.Chips.Buttons[1].Label:GetText() == "Heroic"`);
  click(`${NS}.FilterTab`); click(`${NS}.Search.Chips.Buttons[1]`); click(search); step('wait 0.7'); count('8 groups');
  click(`${NS}.ApplicantTab`);

  // List a raid: opens on my lockout with bosses left
  step(`expect ${NS}.Applicants.ListKey.Title:GetText() == "List a raid?" and ${NS}.Applicants.ListKey.Sub:GetText() == "The Venomous Abyss (Heroic): 3/8 defeated"`);
  shot('raid-6-applications.png');
  click(`${NS}.Applicants.ListKey`);
  step(`expect ${NS}.ApplicantTab:GetText() == "List a raid" and ${form}.selectedActivity == 3012 and ${form}.selectedCategory == 3 and ${name}:GetText() == ""`);
  step(`expect ${form}.Dungeon.Text:GetText() == "The Venomous Abyss" and ${form}.Difficulty.Text:GetText() == PLAYER_DIFFICULTY2 and not ${form}.MoreOptions:IsShown()`);
  // The playstyle is between Back and List Group
  step(`expect ${form}.Style:GetLeft() >= ${form}.Back:GetRight() and ${form}.Style:GetRight() <= ${form}.List:GetLeft()`);
  step(`expect ${form}.Dungeon:GetRight() <= ${form}.Difficulty:GetLeft() and math.abs(${form}.Dungeon:GetTop() - ${form}.Difficulty:GetTop()) < 1`);
  shot('raid-7-list.png');
  const row = activity => `FLFG_ROW(${NS}.Applicants, function(d) return d.key and d.key.activityID == ${activity} end)`;
  step(`expect ${row(3012)}.Selected:IsShown() and not ${row(3011)}.Selected:IsShown()`);
  click(`${form}.List`); step('expect FLFG_ERROR == GROUP_FINDER_PLAYSTYLE_REQUIRED');
  click(`${form}.Style`); click('FLFG_MENU("Relaxed")');
  click(`${form}.List`); step('expect FLFG_ERROR == LFG_LIST_MUST_HAVE_NAME');
  click(name); step('type VA HC from boss 4'); step('wait 0.2');
  click(row(3011)); step(`expect ${form}.selectedActivity == 3011 and ${name}:GetText() == "VA HC from boss 4"`);
  // Any raid from the menu, at the same difficulty if it has that
  const shows = (text, activity) => step(`expect ${form}.Difficulty.Text:GetText() == ${text} and ${form}.selectedActivity == ${activity}`);
  click(`${form}.Difficulty`); click('FLFG_MENU(PLAYER_DIFFICULTY6)'); shows('PLAYER_DIFFICULTY6', 3013);
  click(`${form}.Dungeon`); click('FLFG_MENU("The Voidspire")'); shows('PLAYER_DIFFICULTY6', 3023);
  click(`${form}.Dungeon`);
  step('expect FLFG_MENU("The Voidspire") and FLFG_MENU("World Bosses (Midnight)") and true');
  shot('raid-8-menu.png');
  click('FLFG_MENU("World Bosses (Midnight)")'); step(`expect ${form}.selectedActivity == 3900 and not ${form}.Difficulty:IsEnabled()`);
  click(row(3012)); click(`${form}.List`);
  step('expect FLFG_DEMO.created.activityIDs[1] == 3012 and FLFG_DEMO.created.generalPlaystyle == 2 and FLFG_DEMO.created.isCrossFactionListing == true');
  click(`${form}.Back`); step(`expect ${name}:GetParent() == LFGListFrame.EntryCreation`);
  // No lockout
  step('secure FLFG_DEMO.noLockouts = true FLFG_FIRE("UPDATE_INSTANCE_INFO")'); step('wait 0.3');
  click(`${NS}.Applicants.ListKey`);
  step(`expect ${form}.selectedActivity == nil and ${form}.Dungeon.Text:GetText() == "Select a raid..."`);
  click(`${form}.List`); step('expect FLFG_ERROR == "Select a raid first."');
  click(`${form}.Back`);
  step('secure FLFG_DEMO.noLockouts = false FLFG_FIRE("UPDATE_INSTANCE_INFO")'); step('wait 0.3');

  // Start a Group opens the page on Blizzard's choice, and searches
  click('LFGListFrame.SearchPanel.BackButton');
  step('secure FLFG_BEFORE = FLFG_DEMO.searches');
  click('LFGListFrame.CategorySelection.StartGroupButton'); step('wait 1');
  step(`expect ${NS}:IsVisible() and ${form}.selectedActivity == LFGListFrame.EntryCreation.selectedActivity and ${form}.MoreOptions:GetText() == "More options" and FLFG_DEMO.searches == FLFG_BEFORE + 1`);
  count('8 groups');
  click(`${form}.MoreOptions`);
  step(`expect not ${NS}:IsVisible() and LFGListFrame.EntryCreation:IsVisible() and ${name}:GetParent() == LFGListFrame.EntryCreation`);
  click('LFGListFrame.EntryCreation.CancelButton');
  // Without an authenticator the game writes the title, and other raids get theirs
  step('secure FLFG_DEMO.locked = true');
  click('LFGListFrame.CategorySelection.StartGroupButton'); step('wait 1');
  click(row(3012)); step(`expect ${name}:GetText() == "The Venomous Abyss (Heroic)"`);
  step('secure FLFG_DEMO.locked = false');
  click('LFGListFrame.SearchPanel.BackButton');

  // Listed, in a party of 4: applicants from oldest to newest, and any role has room
  step('group 3'); select(3, 1); find();
  step('secure FLFG_DEMO.applications = {} FLFG_DEMO.ListRaid(3012)'); step('wait 0.5');
  const card = `${NS}.Applicants.Card`;
  step(`expect ${NS}:IsVisible() and ${card}.Counts:IsShown() and not ${card}.Slots[1]:IsShown() and ${card}.Need:GetText() == "4 of 30 players"`);
  step(`expect ${applicant(1)}.data.applicant.fits and ${applicant(5)}.data.applicant.fits`);
  step(`expect ${applicant(1)}:GetTop() > ${applicant(5)}:GetTop() and ${applicant(1)}.Members[1].Rating:GetText() == "684"`);
  // Blizzard moves Delist on every change of the group; it must be back in the same frame
  const viewer = 'LFGListFrame.ApplicationViewer';
  step(`secure FLFG_DELIST = { ${viewer}.RemoveEntryButton:GetLeft(), ${viewer}.RemoveEntryButton:GetBottom() }`);
  step(`secure LFGListApplicationViewer_UpdateInfo(${viewer}) FLFG_DELIST_MOVED = ${viewer}.RemoveEntryButton:GetLeft() ~= FLFG_DELIST[1] or ${viewer}.RemoveEntryButton:GetBottom() ~= FLFG_DELIST[2]`);
  step(`expect not FLFG_DELIST_MOVED and select(2, ${viewer}.RemoveEntryButton:GetPoint(1)) == ${card}`);
  // The game's order counts, not the item level or the ID, and new ones are last
  const order = () => [1, 2, 3, 4, 5, 6].map(id => `{ ${id}, ${applicant(id)}:GetTop() }`).join(', ');
  const expectOrder = ids => { step(`secure local rows = { ${order()} } table.sort(rows, function(a, b) return a[2] > b[2] end) FLFG_ORDER = "" for _, row in ipairs(rows) do FLFG_ORDER = FLFG_ORDER .. row[1] end`); step(`expect FLFG_ORDER == "${ids}"`); };
  expectOrder('123456');
  step('secure for id, order in ipairs({ 4, 6, 1, 5, 2, 3 }) do FLFG_DEMO.applicants[id].displayOrderID = order end FLFG_DEMO.applicants[3].isNew = true FLFG_FIRE("LFG_LIST_APPLICANT_LIST_UPDATED")'); step('wait 0.3');
  expectOrder('561423');
  step('secure for id, applicant in ipairs(FLFG_DEMO.applicants) do applicant.displayOrderID, applicant.isNew = id, false end FLFG_FIRE("LFG_LIST_APPLICANT_LIST_UPDATED")'); step('wait 0.3');
  shot('raid-9-applicants.png');
  // The sixth player: first to a raid, as Blizzard asks
  click(`${applicant(4)}.Invite`);
  step('expect StaticPopup_Visible("LFG_LIST_INVITING_CONVERT_TO_RAID") and #FLFG_DEMO.invites == 0');
  step('click _G[StaticPopup_Visible("LFG_LIST_INVITING_CONVERT_TO_RAID")]:GetButton1()'); step('wait 0.3');
  step('expect FLFG_DEMO.converted and FLFG_DEMO.invites[1] == 4');
  // A raid of 30 is full; a mythic one with 20
  step('group 11'); step('wait 0.3');
  step(`expect IsInRaid() and ${card}.Need:GetText() == "12 of 30 players"`);
  click(`${applicant(1)}.Invite`); step('expect FLFG_DEMO.invites[2] == 1');
  step('group 29'); step('wait 0.3');
  step(`expect not ${applicant(5)}.Invite:IsEnabled() and not ${applicant(5)}.data.applicant.fits`);
  step('group 3'); step('wait 0.3');

  // Hidden during a boss fight, and back afterwards
  const lock = on => {
    step(`secure FLFG_FIRE("ADDON_RESTRICTION_STATE_CHANGED", 2, ${on ? 1 : 0})`); step('wait 0.02');
    S.world.lockdown = S.world.restricted = on;
    step(`secure FLFG_FIRE("ADDON_RESTRICTION_STATE_CHANGED", 2, ${on ? 2 : 0})`); step('wait 0.4');
  };
  lock(true);
  step(`expect ${NS}:IsVisible() and ${NS}.Search.Message.Text:GetText():find("hidden") and true`);
  for (const event of ['LFG_LIST_SEARCH_RESULT_UPDATED", 201', 'LFG_LIST_APPLICANT_LIST_UPDATED"', 'UPDATE_INSTANCE_INFO"', 'GROUP_ROSTER_UPDATE"']) step(`secure FLFG_FIRE("${event})`);
  step('wait 0.4'); click(`${NS}.Search.Search`);
  lock(false);
  step(`expect not ${NS}.Search.Message:IsShown()`); count('8 groups');

  // Delisted: back to the menu. A listed legacy raid has Blizzard's list
  click('LFGListFrame.ApplicationViewer.RemoveEntryButton');
  step(`expect not ${NS}:IsVisible() and math.abs(PVEFrame:GetWidth() - PVE_FRAME_BASE_WIDTH) < 1`);
  step('secure FLFG_DEMO.ListRaid(3951)'); step('wait 0.5');
  step(`expect not ${NS}:IsVisible() and LFGListFrame.ApplicationViewer:IsVisible()`);
};
