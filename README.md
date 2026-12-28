# Furied LFG

A retail World of Warcraft addon that adds improvements to the Group Finder (LFG) system.

## Current state (v0.7.26)

- The addon loads, keeps an account-wide `FuriedLFGDB` saved variable and adds the `/flfg` slash command.
- Group members who are not the leader can browse groups while their group is listed: the listing panel shows **Browse Groups** and the search panel shows **Back to Group**, as they do for the leader. Sign Up stays disabled for non-leaders. The group list stays open while browsing, instead of being swapped back to the applicant list when the listing updates. With `/flfg debug` on, failed searches and results received while listed as a non-leader are printed to chat.
- **Split pane for Dungeons.** The Group Finder window is widened, and search results and applicants are shown side by side where Blizzard shows either the search panel or the applicant list. Other categories keep Blizzard's panels.
  - Left: Blizzard's own search box, the active filters as removable chips, sorting (Newest, Rating, Fullest) and the results. Each result shows its five role spots in class colours, the leader's rating and its age. Hovering a result shows the description that the leader wrote, if there is one. Click a result to see its members, sign up, and see the required rating or item level if the leader set one. Right-click it for Blizzard's own menu: whisper the leader (on Battle.net if they are a friend there; greyed out if the game does not give the name), report the group or report it as an advertisement. With the mouse on the role icon or name of another member, it also has **Whisper** with that player's BattleTag if they are a Battle.net friend, else their name. If the realm is not known from the game, friends, guild or communities, it is that of the only match on Raider.IO, and the option's tooltip says so. Without a match there is no such option.
  - Friends in an expanded group and among the applicants have Blizzard's friend icon in front of their name: blue for Battle.net friends (among the applicants, the tooltip shows their Battle.net name) and WoW friends, green for guild members, yellow for members of your communities. The first of these that fits counts. In groups that the game says have friends, players are matched on their name, because it mostly comes without a realm; if two players in the group share a name, the realm must fit too. Community members are matched on name and class. Friends the game reports without a match are named on a line under the players. With `/flfg debug` on, expanding a group prints its names as the game returns them, and how long the redraw took.
  - Hovering a filled role icon of a group, or a name or friend icon in an expanded group, shows the player's name, if the game gives it, with class and spec. The leader has a crown in front of the name, here and in the expanded group. For friends, a line says how you know them: the BattleTag in blue, "WoW friend" in blue, "Guildmate" in green, or the community's name in yellow. With the Raider.IO addon installed, the tooltip also has the player's Raider.IO lines, through its public API. The leader's realm is always known, that of guild and community members comes from their member lists, and a friend's is often known. For other players the game mostly leaves it out. The addon then tries the name on every realm of the region, and shows the data only if exactly one player on Raider.IO has it, and says so in the tooltip.
  - The game does not flag every group that has a friend. The addon also checks the game's Quick Join list, which knows exactly who the player knows in a group, and marks those groups and players the same way.
  - The listing the player is in says **You** instead of its age, has no Sign Up button, and has a white icon in front of the player's own name, whose tooltip only says "You". Friends in it are found through the party itself, because the game does not flag them there.
  - Right, first tab: the listing with its open roles, **Edit** and **Delist**, and the applicants. The class-coloured icon is the role they would join as; the small role buttons are other roles they offered, and clicking one switches the role. People who applied together are one entry. People without an open spot are last.
  - While not listed, the first tab is called **Applications**. At the top are the roles and the note to sign up with. **Sign Up** in a group uses them at once, without Blizzard's dialog. The roles are the ones the game remembers. With none selected, you sign up with the role of your current spec, and the note stays for the next group, until the **x** in it clears it. Your sign-ups are below them, and the row at the bottom, **List a key?**, shows your own key and opens the page to list one. Blizzard's **Start a Group** opens the same page when Dungeons is selected, with your own key filled in, and searches for groups on the left. To list something other than a Mythic+ key, click **Not a key?** there for Blizzard's own form.
  - **List a key**, which is also what the tab is called while the page is open: **Back** and **List Group**, then dungeon, playstyle, title and description, and below them the keys of the group with yours, highest first. It opens on your own key, or with no dungeon selected if you have none; click another key, or pick any season dungeon from the menu. You need to lead the group. Title and description are Blizzard's own fields, because the game does not let addons write in them. The game fills in the title for your own key. For another key you type it. What you typed stays when you change the key. The tooltip of **List Group** says what is still missing, and warns if the title does not have the key's level; clicking it with something missing shows the game's red error text.
  - Party members' keys come from [LibKeystone](https://github.com/BigWigsMods/LibKeystone): a key is known if they run an addon that includes it, such as BigWigs. Without an authenticator on the account, the game only lets you list your own key.
  - Right, second tab: the filters. Dungeons, party spots, leader rating, playstyle, difficulty and "no other of my class" are Blizzard's own advanced filter, saved with the game and sent with each search. "2 or 3 DPS spots open", "hide flagged leavers", "friends first" and sorting are local. Right-clicking a party spot clears it. Filters apply to the current results at once; **Search**, the refresh button next to the search box, or Enter in the box asks the server for new ones.
  - While listing data is secret (an active key, a PvP match or a boss fight) the panes say that groups and applicants are hidden, and searching from the pane does nothing. They come back by themselves afterwards. Until then Blizzard's own result list does not get updates of single groups, because it would raise a Lua error for each one after a search from the split pane.

## Commands

- `/flfg`: show the version and the list of commands.
- `/flfg debug`: toggle debug output in chat (saved). While it is on, the output and frames slower than 0.1 seconds are also kept in `FuriedLFGDB.log`, which the game writes on `/reload`. Turning it on starts a new log.

## Files

- `FuriedLFG.toc`: addon metadata and load order.
- `Core.lua`: saved variables, chat helpers and slash commands.
- `ListedSearch.lua`: shows the Browse Groups / Back to Group buttons to non-leaders in a listed group.
- `Theme.lua`: widget builders for the split pane, made from Blizzard's own templates, atlases and font colours.
- `Data.lua`: reads results, applications, applicants and season dungeons from the game.
- `Keys.lua`: asks the party for their keystones through LibKeystone.
- `KeyForm.lua`: the page that lists your own or a party member's key.
- `Libs/LibStub`: library loader (public domain).
- `Libs/LibKeystone`: not in this repository. The packager fetches it (`.pkgmeta`). For a copy without the packager, use `tools/build-install.sh`.
- `Filters.lua`: filter state, local filtering and sorting.
- `Friends.lua`: matches friends, guild and community members to the players in a group.
- `RaiderIO.lua`: looks up players in the Raider.IO addon. `Realms.lua` has the realm names of each region, from LibRealmInfo (zlib license).
- `SearchPane.lua`, `ApplicantPane.lua`, `FilterPane.lua`: the left pane and the two tabs on the right.
- `SplitPane.lua`: shows the split pane, sizes the window and moves Blizzard's search box and buttons into it.
- `Media/Icon.tga`: the icon shown in the AddOn list. `tools/icon/make_icon.py` draws it, and the larger PNGs for CurseForge (needs numpy and Pillow; not packaged).
- `tools/sim`: made-up groups and a click-through test for the UI simulator, and `lag.mjs`, which counts the game calls each click makes with 100 groups, and `lockdown.mjs`, which plays an active key with secret listings and fails on any error. Not packaged.
- `tools/build-install.sh <folder>`: builds a complete copy for a local install, with the libraries from `.pkgmeta`, and fails if a file in the TOC is missing. Copy the contents of that folder into `Interface\AddOns\FuriedLFG`. Not packaged.
- `.github/workflows/draft-release.yml`: drafts a GitHub release for the TOC version on every push to `main`.
- `.pkgmeta`: CurseForge packaging.
