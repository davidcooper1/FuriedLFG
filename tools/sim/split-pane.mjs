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
  S.fn('FLFG_SECURE', a => { const r = S.exec(a.str(1), '=game'); if (!r.ok) throw new Error(r.error); });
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
  step(`expect ${NS}.ApplicantTab:GetText() == "Applications" and ${NS}.Applicants.ListKey:IsVisible() and not ${NS}.Applicants.Card:IsShown()`);
  // The simulator draws tiled textures unflipped, which breaks the middle of Blizzard's top tabs
  secure(`for _, tab in ipairs({ ${NS}.ApplicantTab, ${NS}.FilterTab }) do
    for _, key in ipairs({ "Middle", "MiddleActive", "MiddleHighlight" }) do tab[key]:SetHorizTile(false) end end`);
  for (const name of ['_uiframe-tab-center', '_uiframe-activetab-center']) { const atlas = S.atlas(name); if (atlas) atlas.th = 0; }
  shot('1-not-listed.png');

  // Sign up from an expanded row
  step(`click ${group(1)}`);
  step('wait 0.3');
  shot('2-expanded.png');
  // Has a friend's name, but the game reports no friends in this group
  step(`expect not ${group(1)}.Details.Members[3].Friend:IsShown()`);
  // Enter in the search box and the refresh button search
  step('secure FLFG_BEFORE = FLFG_DEMO.searches');
  step('click LFGListFrame.SearchPanel.SearchBox'); step('key ENTER'); step('wait 1');
  step('expect FLFG_DEMO.searches == FLFG_BEFORE + 1 and not LFGListFrame.SearchPanel.SearchBox:HasFocus()');
  step(`click ${NS}.Search.Search`); step('wait 1');
  step('expect FLFG_DEMO.searches == FLFG_BEFORE + 2');
  step(`click ${group(1)}`); step('wait 0.3');
  // Names start at the same place in every group, and the longest spec fits before them
  step(`secure FLFG_LEFT = ${group(1)}.Details.Members[1].Name:GetLeft()`);
  for (const id of [2, 3]) {
    step(`click ${group(id)}`); step('wait 0.3');
    step(`expect ${group(id)}.Details.Members[1].Name:GetLeft() == FLFG_LEFT`);
  }
  step('wait 0.5');
  // Group 3: friends by kind, and one without a match
  step(`secure FLFG_KINDS = "" for _, line in ipairs(${group(3)}.Details.Members) do if line:IsShown() and line.Friend:IsShown() then local r, g, b = line.Friend.Icon:GetVertexColor() FLFG_KINDS = FLFG_KINDS .. (not line.Friend.Light:IsShown() and "blue" or r > 0.9 and "yellow" or "green") .. (line.Friend.tooltip and " " .. line.Friend.tooltip or "") .. ";" end end`);
  step('expect FLFG_KINDS == "blue;blue Korr;green;yellow;"');
  step(`expect ${group(3)}.Details.OtherFriends:GetText():find("Mossy") and true`);
  // Only the leader has a crown, clear of the spec
  step(`expect ${group(3)}.Details.Members[2].Crown:IsShown() and not ${group(3)}.Details.Members[1].Crown:IsShown() and not ${group(3)}.Details.Members[3].Crown:IsShown()`);
  step(`expect ${group(3)}.Details.Members[2].Crown:GetLeft() >= ${group(3)}.Details.Members[2].Spec:GetRight()`);
  shot('2b-expanded.png');
  // Two members with the friend's name: no icon for either, and the friend is named below
  const update = `FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 3)`;
  step(`secure FLFG_DEMO.results[3].members[4].name = "Korrash" ${update}`); step('wait 0.3');
  step(`expect not ${group(3)}.Details.Members[2].Friend:IsShown() and not ${group(3)}.Details.Members[4].Friend:IsShown()`);
  step(`expect ${group(3)}.Details.OtherFriends:GetText():find("Korr#1122") and true`);
  step(`secure FLFG_DEMO.results[3].members[4].name = "Dornan" ${update}`); step('wait 0.3');
  step(`hover ${group(3)}.Details.Members[2].Friend`); step('wait 0.2');
  step('expect GameTooltip:IsShown() and GameTooltipTextLeft1:GetText():find("Korrash%-") and GameTooltipTextLeft3:GetText():find("Korr#1122") and true');
  step(`shot ${path.join(shots, '2c-friend-tooltip.png')}`);
  step('lua SlashCmdList.FURIEDLFG("debug")');
  step(`click ${group(3)}`); step('wait 0.2'); step(`click ${group(3)}`); step('wait 0.3');
  step('lua SlashCmdList.FURIEDLFG("debug")');
  step(`secure FLFG_SPEC = ${group(3)}.Details.Members[1].Spec FLFG_SPEC:SetText("Marksmanship Hunter")`);
  step('expect FLFG_SPEC:GetUnboundedStringWidth() <= FLFG_SPEC:GetWidth()');
  // Tooltips of the role icons, with Raider.IO
  const tip = 'local t = "" for i = 1, GameTooltip:NumLines() do t = t .. (_G["GameTooltipTextLeft" .. i]:GetText() or "") .. ";" end FLFG_TIP = t';
  step(`lua FuriedLFGSplitPane.Search.List.ScrollBox:ScrollToBegin()`); step('wait 0.2');
  const hover = (id, slot) => { step(`hover ${group(id)}.Slots[${slot}]`); step('wait 0.4'); step(`secure ${tip}`); };
  // The leader's realm is known, also when it is the player's own
  hover(1, 1);
  step('expect FLFG_TIP:find("Brannoch%-Illidan") and FLFG_TIP:find("^|A:groupfinder%-icon%-leader") and FLFG_TIP:find("Protection Warrior;") and FLFG_TIP:find("M%+ Score") and not FLFG_TIP:find("only match")');
  step(`shot ${path.join(shots, '2e-raiderio.png')}`);
  hover(4, 3);
  step('expect FLFG_TIP:find("Tindle%-Stormrage") and FLFG_TIP:find("M%+ Score") and not FLFG_TIP:find("only match")');
  // So are those of guild and community members, from the member lists
  hover(3, 3);
  step('expect FLFG_TIP:find("Vexley%-Stormrage") and FLFG_TIP:find("M%+ Score") and not FLFG_TIP:find("only match")');
  // and a line says how I know them
  step('expect FLFG_TIP:find("Rogue;|cff%x+Guildmate|r;") and not FLFG_TIP:find("icon%-leader")');
  step(`shot ${path.join(shots, '2f-guild-tooltip.png')}`);
  hover(3, 2);
  step('expect FLFG_TIP:find("Evoker;|cff%x+Korr#1122|r;") and true');
  step(`shot ${path.join(shots, '2g-bnet-tooltip.png')}`);
  hover(3, 1);
  step('expect FLFG_TIP:find("|cff%x+WoW friend|r;") and true');
  step('expect FLFG_TIP:find("Brakka%-Area52") and FLFG_TIP:find("M%+ Score") and not FLFG_TIP:find("only match")');
  hover(3, 4);
  step('expect FLFG_TIP:find("|cff%x+Weekend Keys|r;") and true');
  step(`shot ${path.join(shots, '2h-community-tooltip.png')}`);
  step('expect FLFG_TIP:find("Dornan%-Area52") and FLFG_TIP:find("M%+ Score") and not FLFG_TIP:find("only match")');
  step('expect FLFG_DEMO.lookups == 0');
  // Without a realm: one match, several, and no name at all
  hover(1, 3);
  step('expect not FLFG_TIP:find("friend") and not FLFG_TIP:find("#")');
  step('expect FLFG_TIP:find("Ashveil") and FLFG_TIP:find("Dalaran %(only match") and FLFG_TIP:find("M%+ Score") and true');
  step('expect next(RaiderIO_MissingCharacters) == nil');
  step('secure FLFG_BEFORE = FLFG_DEMO.lookups');
  hover(1, 2);
  step('expect FLFG_TIP:find("Restoration Shaman") and not FLFG_TIP:find("Raider")');
  step(`expect not ${group(1)}.Slots[4]:IsMouseMotionEnabled()`);
  hover(1, 3);
  step('expect FLFG_DEMO.lookups == FLFG_BEFORE');
  const rename = (name) => { step(`secure FLFG_DEMO.results[1].members[3].name = "${name}" FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 1)`); step('wait 0.3'); };
  rename('Dornan'); // not the community's Dornan, who has another class
  hover(1, 3);
  step('expect FLFG_TIP:find("Dornan") and FLFG_TIP:find("Several players") and not FLFG_TIP:find("Score")');
  rename('Ashveil');
  // A name in an expanded group has the same tooltip as its role icon, and clicks go through
  hover(3, 2); step('secure FLFG_SLOT_TIP = FLFG_TIP');
  step(`hover ${group(3)}.Details.Members[2].NameHover`); step('wait 0.4'); step(`secure ${tip}`);
  step('expect FLFG_TIP == FLFG_SLOT_TIP and FLFG_TIP:find("Korr#1122") and true');
  step(`shot ${path.join(shots, '2i-name-tooltip.png')}`);
  step(`hover ${group(3)}.Details.Members[3].NameHover`); step('wait 0.4'); step(`secure ${tip}`);
  step('expect FLFG_TIP:find("Vexley%-Stormrage") and FLFG_TIP:find("M%+ Score") and true');
  step(`click ${group(3)}.Details.Members[3].NameHover`); step('wait 0.3');
  step(`expect not ${group(3)}.Details:IsShown() and not GameTooltip:IsShown()`);
  step(`click ${group(3)}`); step('wait 0.3');
  // Clicks on an icon go to the row
  step(`click ${group(4)}.Slots[3]`); step('wait 0.3');
  step(`expect ${group(4)}.Details:IsShown()`);
  step(`click ${group(4)}.Slots[3]`); step('wait 0.3');

  // The description as the tooltip
  step(`hover ${group(2)}`); step('wait 0.2');
  step(`expect GameTooltip:IsOwned(${group(2)}) and GameTooltipTextLeft1:GetText():find("^Bring a kick") and true`);
  step(`shot ${path.join(shots, '2k-description.png')}`);
  step(`hover ${group(1)}`); step('wait 0.2');
  step('expect not GameTooltip:IsShown()');

  // Right-click: Blizzard's menu, for that group also when the rows change
  secure(`function FLFG_MENU(text)
    for _, item in ipairs({ Menu.GetManager():GetOpenMenu():GetChildren() }) do
      if item:IsVisible() and item.fontString and item.fontString:GetText() == text then return item end
    end
  end
  LFGList_ReportAdvertisement = function(id) FLFG_REPORTED = "ad " .. id end
  ChatFrameUtil.SendTell = function(name) FLFG_WHISPERED = name end
  ChatFrameUtil.SendBNetTell = function(name) FLFG_WHISPERED = "bnet " .. name end`);
  const menu = text => { step(`click ${group(4)} RightButton`); step('wait 0.2'); step(`expect not ${group(4)}.Details or not ${group(4)}.Details:IsShown()`); if (text) { step(`click FLFG_MENU(${text})`); step('wait 0.2'); } };
  menu('WHISPER_LEADER');
  step('expect FLFG_WHISPERED == FLFG_DEMO.results[4].leaderName and FLFG_WHISPERED ~= nil');
  menu('REPORT_GROUP_FINDER_ADVERTISEMENT');
  step('expect FLFG_REPORTED == "ad 4"');
  // On a member who does not lead: a whisper to them too, to Battle.net if they are a friend there
  const whisper = (frame, label, target) => {
    step('key ESCAPE'); step('wait 0.2'); step('secure FLFG_WHISPERED = nil if not PVEFrame:IsShown() then PVEFrame_ShowFrame("GroupFinderFrame", "LFGListPVEStub") end'); step('wait 0.3');
    step(`click ${frame} RightButton`); step('wait 0.2');
    if (!target) { step(`expect not FLFG_MENU("${label}")`); return; }
    step(`click FLFG_MENU("${label}")`); step('wait 0.2');
    step(`expect FLFG_WHISPERED == "${target}"`);
  };
  whisper(`${group(3)}.Slots[2]`, 'Whisper Leader', 'bnet Korr'); // the leader is a Battle.net friend
  whisper(`${group(3)}.Slots[2]`, 'Whisper Korr#1122');
  whisper(`${group(3)}.Slots[3]`, 'Whisper Leader', 'bnet Korr');
  whisper(`${group(3)}.Slots[3]`, 'Whisper Vexley-Stormrage', 'Vexley-Stormrage');
  whisper(`${group(3)}.Slots[1]`, 'Whisper Brakka-Area52', 'Brakka-Area52');
  whisper(`${group(1)}.Slots[3]`, 'Whisper Ashveil-Dalaran', 'Ashveil-Dalaran'); // only match on Raider.IO
  whisper(`${group(1)}.Slots[3]`, 'Whisper Leader', 'Brannoch-Illidan');
  // The added option must not taint a report
  step(`click ${group(3)}.Slots[3] RightButton`); step('wait 0.2');
  step('click FLFG_MENU(LFG_LIST_REPORT_GROUP_FOR)'); step('wait 0.2');
  step('expect ReportFrame:IsShown() and ReportFrame.reportInfo.groupFinderSearchResultID == 3 and issecurevariable(ReportFrame, "reportInfo") and issecurevariable(ReportFrame.reportInfo, "groupFinderSearchResultID")');
  step('secure ReportFrame:Hide()');
  // No realm, because there are several or none on Raider.IO: only the leader's option
  for (const name of ['Dornan', 'Nobody']) {
    rename(name);
    whisper(`${group(1)}.Slots[3]`, 'Whisper Leader', 'Brannoch-Illidan');
    step(`click ${group(1)}.Slots[3] RightButton`); step('wait 0.2');
    step(`secure FLFG_COUNT = 0 for _, item in ipairs({ Menu.GetManager():GetOpenMenu():GetChildren() }) do local text = item:IsVisible() and item.fontString and item.fontString:GetText() if text and text:find("^Whisper") then FLFG_COUNT = FLFG_COUNT + 1 end end`);
    step('expect FLFG_COUNT == 1');
  }
  rename('Ashveil');
  secure(`FLFG_FRIENDS = C_LFGList.GetSearchResultFriends
    C_LFGList.GetSearchResultFriends = function(id) if id == 1 then return { "Ash#1122" }, {}, {} end return FLFG_FRIENDS(id) end
    FLFG_DEMO.results[1].numBNetFriends = 1 FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 1)`);
  step('wait 0.3');
  whisper(`${group(1)}.Slots[3]`, 'Whisper Ash#1122', 'bnet Ash');
  step(`click ${group(1)}.Slots[3] RightButton`); step('wait 0.2');
  step(`shot ${path.join(shots, '2m-menu-member.png')}`);
  step('key ESCAPE'); step('wait 0.2');
  step(`click ${group(1)}`); step('wait 0.3');
  whisper(`${group(1)}.Details.Members[3].NameHover`, 'Whisper Ash#1122', 'bnet Ash');
  step(`click ${group(1)}`); step('wait 0.3');
  secure(`C_LFGList.GetSearchResultFriends = FLFG_FRIENDS FLFG_DEMO.results[1].numBNetFriends = 0 FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 1)`);
  step('wait 0.3');
  menu();
  shot('2j-menu.png');
  step(`secure ${NS}.Search.List.ScrollBox:ScrollToEnd()`); step('wait 0.2');
  step('click FLFG_MENU(LFG_LIST_REPORT_GROUP_FOR)'); step('wait 0.2');
  // Only Blizzard may send a report, so its window must not be tainted
  step('expect ReportFrame:IsShown() and ReportFrame.reportInfo.groupFinderSearchResultID == 4 and ReportFrame.playerName == FLFG_DEMO.results[4].leaderName');
  step('expect issecurevariable(ReportFrame, "reportInfo") and issecurevariable(ReportFrame.reportInfo, "groupFinderSearchResultID")');
  step('secure ReportFrame:Hide()');
  step(`secure ${NS}.Search.List.ScrollBox:ScrollToBegin()`); step('wait 0.2');

  // Quick Join: friends in groups that the game did not flag
  step(`expect ${group(4)}.data.friends == 0`);
  step('secure FLFG_DEMO.quickJoin = true FLFG_FIRE("SOCIAL_QUEUE_UPDATE", "Party-6", 1)'); step('wait 0.3');
  step('expect FuriedLFGSplitPane.Search.Count:GetText() == "12 groups"');
  step(`click ${group(4)}`); step('wait 0.3');
  step(`expect ${group(4)}.data.friends == 1 and ${group(4)}.Details.Members[1].Friend:IsShown() and ${group(4)}.Details.Members[1].Friend.Light:IsShown()`);
  step(`click ${group(6)}`); step('wait 0.3');
  step(`expect ${group(6)}.data.friends == 1 and ${group(6)}.Details.Members[1].Friend.tooltip == "Vex" and not ${group(6)}.Details.OtherFriends:IsShown()`);
  step('move 1800 700'); step('wait 0.1');
  shot('2d-quick-join.png');
  step('secure FLFG_DEMO.quickJoin = false FLFG_FIRE("SOCIAL_QUEUE_UPDATE", "Party-6")'); step('wait 0.3');
  step(`expect ${group(6)}.data.friends == 0`);

  step(`click ${group(1)}`); step('wait 0.3');
  // Roles and note at the top, my applications between them and List a key?
  const pane = `${NS}.Applicants`, roles = `${pane}.SignUp.Roles`;
  const dialog = 'LFGListApplicationDialog', note = `${dialog}.Description`;
  visible(note);
  step(`expect ${pane}.SignUp:GetBottom() > ${pane}.List:GetTop() and ${pane}.List:GetBottom() > ${pane}.ListKey:GetTop()`);
  step(`expect ${pane}.ListKey:GetBottom() - ${pane}:GetBottom() < 10`);
  step(`expect ${note}.EditBox.Instructions:GetText() == "Note (optional)" and ${note}.EditBox.Instructions:IsVisible()`);
  step(`expect ${roles}.TANK:IsShown() and ${roles}.TANK.Check:GetChecked() and not ${roles}.HEALER:IsShown() and not ${roles}.DAMAGER.Check:GetChecked()`);
  // The selection can be empty. Signing up then takes the role of my spec
  step('secure FLFG_SPEC_ROLE = "DAMAGER" GetSpecializationRole = function() return FLFG_SPEC_ROLE end');
  step(`click ${roles}.TANK`); step('wait 0.3');
  step(`expect not ${roles}.TANK.Check:GetChecked() and not ${roles}.DAMAGER.Check:GetChecked() and ${group(1)}.Details.SignUp:IsEnabled()`);
  step('secure FLFG_DEMO.applications = {}');
  step(`click ${group(1)}.Details.SignUp`); step('wait 0.3');
  step('expect FLFG_DEMO.applied == "1 false false true "');
  step(`expect not ${roles}.DAMAGER.Check:GetChecked() and not FLFG_DEMO.roles[2] and FLFG_DEMO.roles[3] and not FLFG_DEMO.roles[4]`);
  step('secure FLFG_DEMO.applications = { 6, 8 } FLFG_FIRE("LFG_LIST_APPLICATION_STATUS_UPDATED", 1, "cancelled", "applied", "")'); step('wait 0.3');
  // No spec: no sign-up. The role my class cannot play stays as it was
  step('secure FLFG_SPEC_ROLE = nil FLFG_FIRE("LFG_ROLE_UPDATE")'); step('wait 0.3');
  step(`expect not ${group(1)}.Details.SignUp:IsEnabled() and ${group(1)}.Details.SignUp.problem == LFG_LIST_MUST_SELECT_ROLE`);
  step(`click ${roles}.TANK.Check`); step('wait 0.3');
  step(`click ${roles}.DAMAGER`); step('wait 0.3');
  step('expect FLFG_DEMO.roles[2] and FLFG_DEMO.roles[3] and FLFG_DEMO.roles[4]');
  const clear = `${pane}.SignUp.ClearNote`;
  step(`expect not ${clear}:IsShown()`);
  step(`click ${note}.EditBox`); step('type Kick and stops, on voice'); step('key ESCAPE'); step('wait 0.2');
  step('secure FLFG_DEMO.applications = { 6, 8, 9, 10 }');
  step(`click ${group(1)}.Details.SignUp`); step('wait 0.3');
  step('expect FLFG_DEMO.applied == "1 true false true Kick and stops, on voice"');
  step(`expect not ${dialog}:IsShown()`);
  shot('2l-signed-up.png');
  // The x clears the note
  step(`expect ${clear}:IsVisible()`);
  step(`click ${clear}`); step('wait 0.2');
  step(`expect ${note}.EditBox:GetText() == "" and not ${clear}:IsShown() and ${note}.EditBox.Instructions:IsVisible()`);
  // Quick Join opens Blizzard's dialog: it has its note back until it closes
  const isBack = `${note}:GetParent() == ${dialog} and ${note}.EditBox.Instructions:GetText() == LFG_LIST_NOTE_TO_LEADER and math.abs(${note}:GetWidth() - 210) < 1`;
  step(`secure LFGListApplicationDialog_Show(${dialog}, 2)`); step('wait 0.2');
  step(`expect ${isBack}`);
  step(`secure StaticPopupSpecial_Hide(${dialog})`); step('wait 0.2');
  step(`expect ${note}:GetParent() == ${pane}.SignUp.NoteAnchor`);

  // LibKeystone kept the simulator's empty Ambiguate, so load it again with the one above.
  // It is not in this repository: copy it to Libs/LibKeystone first (see .pkgmeta).
  secure('LibStub.minors.LibKeystone = 0');
  secure(fs.readFileSync(path.join(here, '../../Libs/LibKeystone/LibKeystone.lua'), 'utf8'));
  step('wait 2.5');

  // Not listed, in a party: list the key of a party member
  step('secure FLFG_DEMO.applications = {}');
  step('group 3'); step('wait 0.5');
  step(`secure for index, message in ipairs({ "14,507,2874", "0,0,2210", "12,501,2455" }) do
    FLFG_FIRE("CHAT_MSG_ADDON", "LibKS", message, "PARTY", UnitName("party" .. index) .. "-" .. GetRealmName()) end`.replace(/\n\s*/g, ' '));
  step('wait 0.5');
  const key = level => `FLFG_ROW(FuriedLFGSplitPane.Applicants, function(d) return d.key and d.key.level == ${level} end)`;
  const form = `${NS}.Applicants.KeyForm`;
  const name = 'LFGListFrame.EntryCreation.Name', description = 'LFGListFrame.EntryCreation.Description.EditBox';
  secure(`function FLFG_MENU(text)
    for _, item in ipairs({ Menu.GetManager():GetOpenMenu():GetChildren() }) do
      if item:IsVisible() and item.fontString and item.fontString:GetText() == text then return item end
    end
  end`);

  secure('hooksecurefunc(UIErrorsFrame, "AddExternalErrorMessage", function(_, text) FLFG_ERROR = text end)');
  const hint = text => { step(`hover ${form}.List`); step('wait 0.2'); step(`expect GameTooltip:IsShown() and GameTooltipTextLeft1:GetText():find(${text}, 1, true) and true`); step('move 5 5'); };
  // Opens on my own key, with the title from the game
  step(`click ${NS}.Applicants.ListKey`); step('wait 0.3');
  step(`expect ${NS}.ApplicantTab:GetText() == "List a key"`);
  visible(`${form}.List`); visible(name); visible(description);
  step(`expect ${form}.key.isOwn and ${name}:GetText() == "+13" and ${form}.selectedActivity == 1002`);
  for (const level of [14, 13, 12]) visible(key(level));
  step(`expect ${key(13)}.Selected:IsShown() and not ${key(14)}.Selected:IsShown()`);
  // The playstyle is between Back and List Group
  step(`expect ${form}.Style:GetLeft() >= ${form}.Back:GetRight() and ${form}.Style:GetRight() <= ${form}.List:GetLeft()`);
  step(`expect ${form}.Dungeon:GetRight() <= ${form}.Difficulty:GetLeft() and math.abs(${form}.Dungeon:GetTop() - ${form}.Difficulty:GetTop()) < 1`);
  step(`expect ${form}.Difficulty.Text:GetText() == PLAYER_DIFFICULTY_MYTHIC_PLUS`);
  shot('8-list-own-key.png');
  step(`click ${form}.List`);
  step(`expect FLFG_ERROR == GROUP_FINDER_PLAYSTYLE_REQUIRED`);
  step(`click ${form}.Style`); step('wait 0.2');
  step('click FLFG_MENU("Relaxed")'); step('wait 0.2');

  // Another key: my title goes away, and the message asks for one
  step(`click ${key(14)}`); step('wait 0.3');
  step(`expect ${name}:GetText() == "" and ${form}.selectedActivity == 1007`);
  hint('"Type a title that includes +14."');
  step(`expect not ${name}:HasFocus()`);
  shot('9-list-party-key.png');
  step(`click ${form}.List`);
  step(`expect FLFG_ERROR == LFG_LIST_MUST_HAVE_NAME`);
  step(`click ${name}`); step('type +14 ToS, vault run');
  step(`click ${description}`); step('type Relaxed run, bring a kick');
  step('wait 0.2');
  shot('10-typed.png');

  // Changing the key keeps what was typed, and warns about the level
  step(`click ${key(12)}`); step('wait 0.3');
  step(`expect ${name}:GetText() == "+14 ToS, vault run" and ${description}:GetText() == "Relaxed run, bring a kick"`);
  hint('"Check the title"');

  // Any dungeon from the menu
  step(`click ${form}.Dungeon`); step('wait 0.2');
  step('click FLFG_MENU("Ruby Life Pools")'); step('wait 0.3');
  step(`expect ${form}.selectedActivity == 1008`);
  step(`click ${key(14)}`); step('wait 0.3');
  step(`click ${form}.List`); step('wait 0.2');
  step('expect FLFG_DEMO.created.activityIDs[1] == 1007 and FLFG_DEMO.created.generalPlaystyle == 2');

  // Other difficulties: kept when the dungeon changes, if that one has it
  const pick = (menu, text) => { step(`click ${form}.${menu}`); step('wait 0.2'); step(`click FLFG_MENU(${text})`); step('wait 0.3'); };
  const shows = (text, activity) => step(`expect ${form}.Difficulty.Text:GetText() == ${text} and ${form}.selectedActivity == ${activity}`);
  pick('Difficulty', 'PLAYER_DIFFICULTY2'); shows('PLAYER_DIFFICULTY2', 1207);
  step(`expect not ${key(14)}.Selected:IsShown()`);
  step(`click ${form}.List`); step('wait 0.2');
  step('expect FLFG_DEMO.created.activityIDs[1] == 1207');
  pick('Dungeon', '"Murder Row"'); shows('PLAYER_DIFFICULTY2', 1202);
  step(`click ${form}.Difficulty`); step('wait 0.2'); shot('10b-difficulty.png');
  step('click FLFG_MENU(PLAYER_DIFFICULTY_MYTHIC_PLUS)'); step('wait 0.3'); shows('PLAYER_DIFFICULTY_MYTHIC_PLUS', 1002);
  step(`expect ${form}.key.isOwn and ${key(13)}.Selected:IsShown()`);
  pick('Difficulty', 'PLAYER_DIFFICULTY1'); shows('PLAYER_DIFFICULTY1', 1102);
  pick('Dungeon', '"King\'s Rest"'); shows('PLAYER_DIFFICULTY_MYTHIC_PLUS', 1006);
  step(`click ${form}.Difficulty`); step('wait 0.2');
  step('expect not FLFG_MENU(PLAYER_DIFFICULTY1) and FLFG_MENU(PLAYER_DIFFICULTY6) and true');
  step(`click ${form}.Difficulty`); step('wait 0.2');

  // Back, and the fields are Blizzard's again
  step(`click ${form}.Back`); step('wait 0.3');
  step(`expect not ${form}:IsShown() and ${NS}.Applicants.ListKey:IsShown() and ${NS}.ApplicantTab:GetText() == "Applications"`);
  step(`expect ${name}:GetParent() == LFGListFrame.EntryCreation and LFGListFrame.EntryCreation.Description:GetParent() == LFGListFrame.EntryCreation`);

  step(`expect math.abs(${description}:GetWidth() - 265) < 1`);

  // Without a key of my own, nothing is selected
  step('secure FLFG_OWNED = C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel = function() end');
  step(`click ${NS}.Applicants.ListKey`); step('wait 0.3');
  step(`expect ${form}.selectedActivity == nil and ${form}.Dungeon.Text:GetText() == "Select a dungeon..." and not ${form}.Difficulty:IsEnabled()`);
  step('move 1800 700'); step('wait 0.1');
  shot('11-no-key.png');
  step(`click ${form}.List`);
  step(`expect FLFG_ERROR == "Select a dungeon first."`);
  step(`click ${form}.Back`); step('wait 0.3');
  step('secure C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel = FLFG_OWNED');

  // Start a Group opens the page on my own key, and searches. The simulator plays press, release and click at once.
  secure(`local function Reset() FLFG_DEMO.used = false end
    LFGListFrame.CategorySelection.StartGroupButton:HookScript("OnMouseDown", Reset) LFGListFrame.CategorySelection.StartGroupButton:HookScript("OnMouseUp", Reset)`);
  step('secure FLFG_DEMO.oneCall = true FLFG_DEMO.used = false');
  step('click LFGListFrame.SearchPanel.BackButton'); step('wait 0.3');
  step(`expect not ${NS}:IsVisible() and ${isBack}`);
  step('secure FLFG_BEFORE = FLFG_DEMO.searches');
  step('click LFGListFrame.CategorySelection.StartGroupButton'); step('wait 0.3');
  visible(NS); visible(`${form}.List`); visible(name); visible(description); visible(`${form}.MoreOptions`);
  step(`expect ${NS}.ApplicantTab:GetText() == "List a key" and ${form}.key.isOwn and ${name}:GetText() == "+13" and not ${name}:HasFocus()`);
  step('wait 1');
  step('expect FLFG_DEMO.searches == FLFG_BEFORE + 1 and not FLFG_DEMO.refused and not LFGListFrame.SearchPanel.searching');
  step(`expect ${NS}.Search.Count:GetText() == "12 groups"`);
  shot('12-start-group.png');
  step(`click ${form}.List`); step('wait 0.2');
  step('expect FLFG_DEMO.created.activityIDs[1] == 1002');
  step('secure FLFG_DEMO.oneCall = false');
  // Back closes the page; List a key? opens it again
  step(`click ${form}.Back`); step('wait 0.3');
  step(`expect not ${form}:IsShown()`);
  step(`click ${NS}.Applicants.ListKey`); step('wait 0.3');
  visible(`${form}.MoreOptions`);
  // Without the lead, the page says so
  step('secure FLFG_IS_LEADER = UnitIsGroupLeader UnitIsGroupLeader = function() return false end');
  step(`click ${key(13)}`); step('wait 0.2');
  hint('LFG_LIST_NOT_LEADER');
  step('secure UnitIsGroupLeader = FLFG_IS_LEADER');
  // Blizzard's form is behind the page, with its own fields back
  step(`click ${form}.MoreOptions`); step('wait 0.3');
  step(`expect not ${NS}:IsVisible() and LFGListFrame.activePanel == LFGListFrame.EntryCreation and not LFGListFrame.SearchPanel:IsShown()`);
  step(`expect ${name}:GetParent() == LFGListFrame.EntryCreation and ${name}:GetText() == ""`);
  step('expect math.abs(PVEFrame:GetWidth() - PVE_FRAME_BASE_WIDTH) < 1');
  visible(name);
  shot('13-not-a-key.png');
  step('click LFGListFrame.EntryCreation.CancelButton'); step('wait 0.2');
  // A second time: Blizzard's form keeps its data, but fills in the title again
  step('secure FLFG_DEMO.oneCall = true FLFG_DEMO.used = false');
  step('click LFGListFrame.CategorySelection.StartGroupButton'); step('wait 1');
  step(`expect ${name}:GetText() == "+13" and ${form}.key.isOwn and ${NS}.Search.Count:GetText() == "12 groups"`);
  step('secure FLFG_DEMO.oneCall = false');
  step('click LFGListFrame.SearchPanel.BackButton'); step('wait 0.3');
  // The search pane's Back button leaves it too, also from the filters
  step('click LFGListFrame.CategorySelection.StartGroupButton'); step('wait 0.3');
  step(`click ${NS}.FilterTab`); step('wait 0.2');
  step('click LFGListFrame.SearchPanel.BackButton'); step('wait 0.3');
  step(`expect not ${NS}:IsVisible() and LFGListFrame.CategorySelection:IsVisible()`);
  step('click LFGListFrame.CategorySelection.StartGroupButton'); step('wait 0.3');
  visible(`${form}.List`);
  // Listing from it shows the applicants, and delisting goes back to Blizzard's menu
  step('secure FLFG_DEMO.List()'); step('wait 0.5');
  step(`expect LFGListFrame.activePanel == LFGListFrame.ApplicationViewer and ${NS}:IsVisible() and not ${form}:IsShown()`);
  step('click LFGListFrame.ApplicationViewer.RemoveEntryButton'); step('wait 0.5');
  step(`expect not ${NS}:IsVisible() and LFGListFrame.CategorySelection:IsVisible()`);
  // Other categories keep Blizzard's form
  step('secure FLFG_CATEGORIES = C_LFGList.GetAvailableCategories C_LFGList.GetAvailableCategories = function() return { 1, 2 } end');
  step('secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, 1, 0)');
  step('click LFGListFrame.CategorySelection.StartGroupButton'); step('wait 0.3');
  step(`expect not ${NS}:IsVisible() and LFGListFrame.activePanel == LFGListFrame.EntryCreation`);
  step('click LFGListFrame.EntryCreation.CancelButton');
  step('secure C_LFGList.GetAvailableCategories = FLFG_CATEGORIES');
  step('secure LFGListCategorySelection_SelectCategory(LFGListFrame.CategorySelection, 2, 0)');
  step('click LFGListFrame.CategorySelection.FindGroupButton'); step('wait 1');
  visible(NS);

  // Listed: applicants next to the results
  step('secure FLFG_DEMO.applications = {}');
  step('group 1');
  step('secure FLFG_DEMO.List()');
  step('wait 0.5');
  step('expect LFGListFrame.activePanel == LFGListFrame.ApplicationViewer');
  visible(NS);
  visible('LFGListFrame.ApplicationViewer.EditButton');
  step(`click ${group(1)}`); step('move 1800 700'); step('wait 0.3');
  step(`secure FLFG_KINDS = "" ${NS}.Applicants.List.ScrollBox:ForEachFrame(function(row) for _, line in ipairs(row.Members) do if line:IsShown() then local f = line.Friend FLFG_KINDS = FLFG_KINDS .. line.Name:GetText() .. "=" .. (not f:IsShown() and "-" or not f.Light:IsShown() and "blue" or f.Icon:GetVertexColor() > 0.9 and "yellow" or "green") .. (f:IsShown() and f.tooltip or "") .. ";" end end end)`);
  step('expect FLFG_KINDS:find("Ashveil=blueAsh;") and FLFG_KINDS:find("Lumira=blue;") and FLFG_KINDS:find("Sable=green;") and FLFG_KINDS:find("Grenn=%-;")');
  shot('3-applicants.png');

  // My own listing: a friend leads it, and I am in it
  step(`expect not ${group(5)}.data.isOwn`);
  step('secure FLFG_DEMO.results[5].hasSelf = true FLFG_DEMO.results[5].numGuildMates = 1 FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 5)'); step('wait 0.3');
  step(`click ${group(5)}`); step('wait 0.3');
  step(`expect ${group(5)}.data.isOwn and ${group(5)}.Age:GetText() == "You" and ${group(5)}.data.friends == 1 and not ${group(5)}.Details.SignUp:IsShown()`);
  step(`expect ${group(5)}.Details.Members[1].Friend.tooltip == "Mae" and not ${group(5)}.Details.Members[1].Friend.Light:IsShown()`);
  step(`expect ${group(5)}.Details.Members[2].Friend.tooltip == "You" and select(3, ${group(5)}.Details.Members[2].Friend.Icon:GetVertexColor()) > 0.9 and not ${group(5)}.Details.OtherFriends:IsShown()`);
  step(`hover ${group(5)}.Details.Members[2].Friend`); step('wait 0.2');
  step('expect GameTooltipTextLeft1:GetText() == "You" and GameTooltip:NumLines() == 1');
  step(`shot ${path.join(shots, '3b-own-listing.png')}`);
  for (const frame of ['Details.Members[2].NameHover', 'Slots[3]']) {
    step('move 1800 700'); step('wait 0.1');
    step(`hover ${group(5)}.${frame}`); step('wait 0.4');
    step('expect GameTooltip:IsShown() and GameTooltipTextLeft1:GetText() == "You" and GameTooltip:NumLines() == 1');
  }
  step(`hover ${group(5)}.Details.Members[1].Friend`); step('wait 0.4');
  step('expect GameTooltipTextLeft1:GetText():find("Maeve%-Illidan") and GameTooltipTextLeft3:GetText():find("Mae#5566") and true');
  // Also found by its leader, when the game does not say that I am in it
  step('secure FLFG_DEMO.results[5].hasSelf = false FLFG_IS_LEADER = UnitIsGroupLeader UnitIsGroupLeader = function(unit) return unit == "party1" end FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 5)'); step('wait 0.3');
  step(`expect ${group(5)}.data.isOwn`);
  step('secure UnitIsGroupLeader = FLFG_IS_LEADER FLFG_FIRE("LFG_LIST_SEARCH_RESULT_UPDATED", 5)'); step('wait 0.3');
  step(`click ${group(1)}`); step('wait 0.3');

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
  step(`expect ${F}.Search:GetText() == "Search"`);
  shot('5-filters.png');
  // Right-click clears a party spot; the damage spots are a count
  const right = index => { step(`click ${F}.Spots[${index}] RightButton`); step('wait 0.2'); };
  const states = expected => step(`expect ${[1, 2, 3, 4, 5].map(i => `${F}.Spots[${i}].State:GetText()`).join(' .. " " .. ')} == "${expected}"`);
  states('Any Any Open Any Any');
  right(4); states('Any Any Open Any Any');
  step(`click ${F}.Spots[1]`); step('wait 0.2');
  step(`click ${F}.Spots[2]`); step('wait 0.2'); step(`click ${F}.Spots[2]`); step('wait 0.2');
  step(`click ${F}.Spots[5]`); step('wait 0.2');
  states('Open Filled Open Open Open');
  right(1); states('Any Filled Open Open Open');
  right(2); states('Any Any Open Open Open');
  right(4); states('Any Any Open Any Any');
  right(3); states('Any Any Any Any Any');
  step('expect not C_LFGList.GetAdvancedFilter().needsDamage');
  right(3); states('Any Any Any Any Any');
  // The game resets the party spots by itself: they come back while the roles in the group are the same
  const reset = 'secure for _, key in ipairs({ "needsTank", "needsHealer", "needsDamage", "hasTank", "hasHealer" }) do FLFG_FILTER[key] = false end FLFG_FIRE("GROUP_ROSTER_UPDATE")';
  step(`click ${F}.Spots[1]`); step('wait 0.2'); step(`click ${F}.Spots[4]`); step('wait 0.2');
  states('Open Any Open Open Any');
  step(reset); step('wait 0.3');
  states('Open Any Open Open Any');
  step('expect C_LFGList.GetAdvancedFilter().needsTank and C_LFGList.GetAdvancedFilter().needsDamage');
  // Also when it happens right before a search
  step(reset); step(`click ${F}.Search`);
  step('expect C_LFGList.GetAdvancedFilter().needsTank');
  step('wait 1');
  // Other roles: the reset stands. The same roles again: the spots are back
  step('secure FLFG_ROLES = UnitGroupRolesAssigned UnitGroupRolesAssigned = function() return "HEALER" end');
  step(reset); step('wait 0.3');
  states('Any Any Any Any Any');
  step('secure UnitGroupRolesAssigned = FLFG_ROLES FLFG_FIRE("GROUP_ROSTER_UPDATE")'); step('wait 0.3');
  states('Open Any Open Open Any');
  // Cleared by hand, or in Blizzard's menu: stays cleared
  right(1); right(3);
  step('secure FLFG_FIRE("GROUP_ROSTER_UPDATE")'); step('wait 0.3');
  states('Any Any Any Any Any');
  step('secure local f = C_LFGList.GetAdvancedFilter() f.hasHealer = true C_LFGList.SaveAdvancedFilter(f) FLFG_FIRE("GROUP_ROSTER_UPDATE")'); step('wait 0.3');
  states('Any Filled Any Any Any');
  right(2); states('Any Any Any Any Any');
  step(`click ${F}.Spots[3]`); step('wait 0.2');
  step(`lua FuriedLFGSplitPane.Filters.Scroll:SetVerticalScroll(FuriedLFGSplitPane.Filters.Scroll:GetVerticalScrollRange())`);
  step('wait 0.2');
  shot('6-filters-bottom.png');
  step(`lua FuriedLFGSplitPane.Filters.Scroll:SetVerticalScroll(0)`);

  // Enter in the search box searches and sends the advanced filter
  step('secure FLFG_BEFORE = FLFG_DEMO.searches');
  step('expect not LFGListFrame.SearchPanel.SearchBox:HasFocus()');
  step('click LFGListFrame.SearchPanel.SearchBox'); step('type 12-14'); step('key ENTER'); step('wait 1');
  step('expect FLFG_DEMO.searches == FLFG_BEFORE + 1');
  step('expect FLFG_DEMO.searchArgs[6] and FLFG_DEMO.searchArgs[6].minimumRating > 0');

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
