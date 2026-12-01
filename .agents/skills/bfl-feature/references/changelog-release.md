# Changelog and release

## Player-facing notes

- Keep approved player-visible changes under `## [DRAFT]`. Before handoff, check the whole draft against the last published release and the current implementation, and combine overlapping entries. Read recent releases for established names and client headings. Use this guide for the voice and level of detail.
- Spell the addon name **BetterFriendlist** in changelogs, release notes, and project documentation. Use one word with this capitalization.
- Use the maintainer's first-person singular when addressing players directly. Write "I" or "me" and avoid "we" and "us".
- Start directly below the release heading with a short lead about what players get. For a big update, call out the headline features and invite bug reports, suggestions, and feedback from playing. Then use `###` WoW-version sections and `#### Added`, `Improved`, `Fixed`, or `Compatibility`. Omit empty sections.
- Shared changes go under `### All WoW Versions`. Use `### WoW Retail`, `### WoW Forever` and `### WoW Classic`, combining names when appropriate, e.g. `### WoW Retail & WoW Forever`. Use Added for capabilities, Improved for existing behavior or defaults, Fixed for published bugs, and Compatibility for client support. Check each item's client scope against the implementation. Preserve dated release history.
- Give each new feature one entry that describes how it works in the upcoming release. Keep the options that help players find, use, or understand it. Mention defaults, requirements, and privacy details when they matter in play. Drop partial implementations, abandoned behavior, and bugs introduced and fixed during the same release cycle. Before listing a fix, confirm the bug was present in a published version.
- Write in short, conversational English that a WoW player can read at a glance. Start each bullet with **the name players see**, a hyphen, and one or two plain sentences. Say what players can do, what they'll see, or how they can find it. Use familiar terms like Who, right-click menu, and BattleTag. Skip stock phrases, hype, and claims like "a smoother experience" that leave the actual change unclear.
- Keep test, debug, diagnostic, and internal recovery commands out of public notes, including drafts. Use slash commands only as useful player entry points. Keep storage, IDs, function/API/file names, interface numbers, rendering details, and line numbers in technical docs.

For example, "Pick Table under Interface Style to put Friends and Recent Allies in sortable tables. Choose which columns each tab shows, move or resize them, or add your own."

## Promotion and publication

- Do not promote `[DRAFT]` or increment either TOC version until release work is explicitly requested. At promotion use `## [X.Y.Z]        - YYYY-MM-DD` with the current local date, update both TOCs, preserve retained published text and the existing history limit, then run `tools/BFL-PackageCheck.ps1` to sync `Modules/Changelog.lua`.
- Before publishing, read the complete version entry line by line, including old and final bullets, and inspect the synchronized in-game changelog. Every command must be player-facing; the same entry reaches packages and Discord.
- Changelog edits, promotion, commits, merges, and local deployment do not themselves authorize publication, issue comments, or issue closure. Follow the active `AGENTS.md` authorization and release-tag rules. Never use auto-closing issue keywords; reference issues as `(#42)`, `(see #42)`, or `(ref #42)`.
- Follow `docs/DEPLOYMENT_TESTING.md#release-candidate-flow`, including correction procedures. Use only `tools/BFL-CreateReleaseTag.ps1 -Version X.Y.Z`, adding `-Push` only for explicitly requested publication. Require full localization, translation freshness, and Lua locale-switching smoke before tag creation; do not bypass or move the gate to CI.
- Keep the authorized version during corrections; replacing a tag or selecting another version requires its own explicit authorization. Keep `codex/*` branches local; merge locally and push only authorized `main` commits with an explicit refspec and the authorized tag. Verify GitHub Actions and each destination separately after corrections.
- Integrate the reviewed release-candidate commit into local `main` before publishing. Confirm that the reviewed candidate, local `main`, pushed `origin/main`, and release tag identify the same intended commit; a push of an unrelated `main` is not candidate integration. Shared release/package QA uses `-Client all`, including Forever, rather than an older Retail/Classic-only checklist.

Use the GitHub connector for current issue/PR/CI/release/remote-state facts relevant to this operation. Fetch the particular resource and linked discussion needed; do not scan unrelated issues. Commit format: `{type}: {description} ({context})`, using existing `feat`, `fix`, `refactor`, `chore`, `docs`, `test`, or `perf` conventions.
