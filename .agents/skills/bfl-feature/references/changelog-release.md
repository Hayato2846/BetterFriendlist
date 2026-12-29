# Changelog and release

## Player-facing notes

- Keep approved player-visible changes under `## [DRAFT]`. Before handoff, check the whole draft against the last published release and the current implementation, and combine overlapping entries. Read recent releases for established names and client headings. Use this guide for the voice and level of detail.
- Spell the addon name **BetterFriendlist** in changelogs, release notes, and project documentation. Use one word with this capitalization.
- Start directly below the release heading with a short lead about what players get. For a big update, call out the headline features and invite bug reports, suggestions, and feedback from playing. Then use `###` WoW-version sections and `#### Added`, `Improved`, `Fixed`, or `Compatibility`. Omit empty sections.
- Shared changes go under `### All WoW Versions`. Use `### WoW Retail`, `### WoW Forever` and `### WoW Classic`, combining names when appropriate, e.g. `### WoW Retail & WoW Forever`. Use Added for capabilities, Improved for existing behavior or defaults, Fixed for published bugs, and Compatibility for client support. Check each item's client scope against the implementation. Preserve dated release history.
- Drop partial implementations, abandoned behavior and bugs introduced and fixed during the same release cycle. Before listing a fix, confirm the bug was present in a published version.
- Group related symptoms of the same bug. Give unrelated fixes separate bullets, even when they share a feature name. Keep new safeguards and changes to defaults under `#### Improved` when they do not correct a confirmed bug in a published version.
- Leave GitHub issue numbers out of player-facing text, including drafts, the game, download sites and Discord. Keep the issue-to-test mapping in the internal handoff.
- Keep test, debug, diagnostic, and internal recovery commands out of public notes, including drafts. Use slash commands only as useful player entry points. Keep storage, IDs, function/API/file names, interface numbers, rendering details, and line numbers in technical docs.

### Keep new features concise

- Describe the feature as players will use it in the finished release. Combine related additions and refinements into one entry whenever practical.
- When extending an existing feature, check the last published version and focus on what's new. Avoid repeating how the feature already works.
- Mention the options that help players find or use the feature. Skip the full list of customization options, individual icons, default colors and fallback behavior unless they affect how players use it.
- Keep separate entries for independently useful capabilities and meaningful client differences. Preserve important defaults, requirements, restrictions and privacy implications.
- Before handoff, check whether each entry tells players something useful they haven't already learned elsewhere in the same changelog.

## Writing style

- Write as if you're explaining the update to another WoW player. Keep it friendly and factual. Address players as "you" and use "I" or "me" for the maintainer. Avoid "we" and "us". Use contractions naturally. Skip slang, hype and vague promises like "a smoother experience".
- Start each bullet with **the name players see** and a hyphen. Aim for one or two short sentences. Use familiar terms like Who, right-click menu and BattleTag. Keep names and settings paths consistent with the English UI.
- Lead with what players can do or what changed on screen. Include a setup step when it helps them find or use a feature. Leave detailed walkthroughs to the help text.
- Under `#### Fixed`, describe the symptom and its trigger or show what now works. Keep the original problem clear. Use "could" for intermittent problems and preserve conditions such as combat, client or settings.
- Choose a natural opening for each fix. "Fixed a bug that..." works well for some cases. For others, start with the action or result and use "now" or "no longer".
- Vary sentence structure across the entire changelog. Avoid repetitive use of "could", "now", "no longer" and "Fixed a bug", even when individual sentences are grammatically correct.
- Prefer describing the corrected behavior when it makes the change easier to understand.
- Avoid vague descriptions such as "could affect your friends". Explain what actually went wrong.
- Read the whole entry in order. Check that the lead still covers the main changes, nearby bullets are easy to tell apart and shorter wording keeps important exceptions.

### Examples

- **Table** - Pick Table under Interface Style to put Friends and Recent Allies in sortable tables. Choose which columns each tab shows, move or resize them, or add your own.
- **Name Formatting** - Pressing Escape no longer undoes a change you saved with Enter.
- **Raid Shortcuts** - Changing a shortcut before opening the Raid tab could cause an error.
- **Guild Broker** - You can now whisper a guildmate even if they're not on your friends list.

"Fixed an issue with sorting" and "Sorting now works as expected" both leave players guessing. A specific fix reads better.

- **Sorting** - Reversing the Favorite sort now puts favorites at the bottom of the list.

## Promotion and publication

- Align every owned TOC at [development start](development.md). Keep `[DRAFT]` undated until explicit release work. At promotion verify the approved version against all owned TOCs without an additional bump. Use `## [X.Y.Z]        - YYYY-MM-DD` with the current local date, preserve retained published text and the existing history limit, then run `python Utils/pre-commit-check.py --sync-changelog`. Review the generated files and run `tools/BFL-PackageCheck.ps1` to verify them.
- Before publishing, read the complete version entry line by line, including old and final bullets, and inspect the synchronized in-game changelog. Every command must be player-facing; the same entry reaches packages and Discord.
- Changelog edits, promotion, commits, merges, and local deployment do not themselves authorize publication, issue comments, or issue closure. Follow the active `AGENTS.md` authorization and release-tag rules. For commit messages and internal handoffs, use references such as `(ref #42)` and avoid auto-closing keywords.
- Follow `docs/DEPLOYMENT_TESTING.md#release-candidate-flow`, including correction procedures. Use only `tools/BFL-CreateReleaseTag.ps1 -Version X.Y.Z`, adding `-CandidateCommit <reviewed-full-SHA> -Push` only for explicitly requested publication. Require full localization, translation freshness, and Lua locale-switching smoke before tag creation; do not bypass or move the gate to CI.
- Keep the authorized version during corrections; replacing a tag or selecting another version requires its own explicit authorization. Keep `codex/*` branches local; merge locally and push only authorized `main` commits with an explicit refspec and the authorized tag. Verify GitHub Actions and each destination separately after corrections.
- Integrate the reviewed release-candidate commit into local `main` before publishing. Confirm that the reviewed candidate, local `main`, pushed `origin/main`, and release tag identify the same intended commit; a push of an unrelated `main` is not candidate integration. Cover Retail, Forever and supported Classic clients in the test plan. Follow [client authorization](../../../../AGENTS.md#in-game-qa-deployment) for actual installations.

Use the GitHub connector for current issue/PR/CI/release/remote-state facts relevant to this operation. Fetch the particular resource and linked discussion needed; do not scan unrelated issues. Commit format: `{type}: {description} ({context})`, using existing `feat`, `fix`, `refactor`, `chore`, `docs`, `test`, or `perf` conventions.
