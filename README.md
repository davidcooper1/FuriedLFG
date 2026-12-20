# Furied LFG

A retail World of Warcraft addon that adds improvements to the Group Finder (LFG) system.

## Current state (v0.1.0)

- Bootstrap only: the addon loads, keeps an account-wide `FuriedLFGDB` saved variable and adds the `/flfg` slash command. No Group Finder changes yet.

## Commands

- `/flfg`: show the version and the list of commands.
- `/flfg debug`: toggle debug output in chat (saved).

## Files

- `FuriedLFG.toc`: addon metadata and load order.
- `Core.lua`: saved variables, chat helpers and slash commands.
- `.github/workflows/draft-release.yml`: drafts a GitHub release for the TOC version on every push to `main`.
- `.pkgmeta`: CurseForge packaging.
