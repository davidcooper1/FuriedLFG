# Furied LFG

A retail World of Warcraft addon that adds improvements to the Group Finder (LFG) system.

## Current state (v0.2.3)

- The addon loads, keeps an account-wide `FuriedLFGDB` saved variable and adds the `/flfg` slash command.
- Group members who are not the leader can browse groups while their group is listed: the listing panel shows **Browse Groups** and the search panel shows **Back to Group**, as they do for the leader. Sign Up stays disabled for non-leaders. The group list stays open while browsing, instead of being swapped back to the applicant list when the listing updates. With `/flfg debug` on, failed searches and results received while listed as a non-leader are printed to chat.
- While searching Dungeons (including Browse Groups from a listed group), the Group Finder window is widened and a **Listing Details** panel sits right of the search results. It shows the selected listing's name, the dungeon, and the Tank, Healer and three DPS slots. A filled slot shows the member's spec icon and name (or the leader's name, or spec and class when the game gives no name); an empty slot shows a circled + and "Not filled". The panel follows the listing you click. While member info is secret (an active key, a PvP match or a boss fight) it says the details are hidden.

## Commands

- `/flfg`: show the version and the list of commands.
- `/flfg debug`: toggle debug output in chat (saved).

## Files

- `FuriedLFG.toc`: addon metadata and load order.
- `Core.lua`: saved variables, chat helpers and slash commands.
- `ListedSearch.lua`: shows the Browse Groups / Back to Group buttons to non-leaders in a listed group.
- `ListingDetails.lua`: the Listing Details side panel for the selected Dungeons listing.
- `.github/workflows/draft-release.yml`: drafts a GitHub release for the TOC version on every push to `main`.
- `.pkgmeta`: CurseForge packaging.
