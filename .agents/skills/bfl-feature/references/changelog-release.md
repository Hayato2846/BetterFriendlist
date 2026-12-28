# Changelog and release

## Player-facing notes

- Keep approved player-visible changes under `## [DRAFT]`. Before handoff, check the whole draft against the last published release and the current implementation, and combine overlapping entries. Read recent releases for established names and client headings. Use this guide for the voice and level of detail.
- Spell the addon name **BetterFriendlist** in changelogs, release notes, and project documentation. Use one word with this capitalization.
- Use the maintainer's first-person singular when addressing players directly. Write "I" or "me" and avoid "we" and "us".
- Start directly below the release heading with a short lead about what players get. For a big update, call out the headline features and invite bug reports, suggestions, and feedback from playing. Then use `###` WoW-version sections and `#### Added`, `Improved`, `Fixed`, or `Compatibility`. Omit empty sections.
- Shared changes go under `### All WoW Versions`. Use `### WoW Retail`, `### WoW Forever` and `### WoW Classic`, combining names when appropriate, e.g. `### WoW Retail & WoW Forever`. Use Added for capabilities, Improved for existing behavior or defaults, Fixed for published bugs, and Compatibility for client support. Check each item's client scope against the implementation. Preserve dated release history.
- Give each new feature one entry that describes how it works in the upcoming release. Keep the options that help players find, use, or understand it. Mention defaults, requirements, and privacy details when they matter in play. Drop partial implementations, abandoned behavior, and bugs introduced and fixed during the same release cycle. Before listing a fix, confirm the bug was present in a published version.
- Write in short, conversational English that a WoW player can read at a glance. Start each bullet with **the name players see**, a hyphen, and one or two plain sentences. Say what players can do, what they'll see, or how they can find it. Use familiar terms like Who, right-click menu, and BattleTag. Avoid vague claims like "a smoother experience" that leave the actual change unclear.
- Under `#### Fixed`, keep the bold feature name and hyphen. Start the first sentence with "Fixed a bug that ..." or "Fixed a bug where ...". Describe the symptom players saw and what triggered it. Use "could" when it happened only sometimes. Add a second sentence only if it clarifies the result, a condition or something players need to do.
- Group related symptoms of the same bug. Give unrelated fixes separate bullets, even when they share a feature name. Keep new safeguards and changes to defaults under `#### Improved` when they do not correct a confirmed bug in a published version.
- Leave GitHub issue numbers out of player-facing text, including drafts, the game, download sites and Discord. Keep the issue-to-test mapping in the internal handoff.
- Keep test, debug, diagnostic, and internal recovery commands out of public notes, including drafts. Use slash commands only as useful player entry points. Keep storage, IDs, function/API/file names, interface numbers, rendering details, and line numbers in technical docs.

Examples

- **Table** - Pick Table under Interface Style to put Friends and Recent Allies in sortable tables. Choose which columns each tab shows, move or resize them, or add your own.
- **Name Formatting** - Fixed a bug where pressing Escape could undo a change you had already saved with Enter.
- **Raid Shortcuts** - Fixed a bug that could cause an error if you changed a shortcut before opening the Raid tab.

## Promotion and publication

- Align every owned TOC at [development start](development.md). Keep `[DRAFT]` undated until explicit release work. At promotion verify the approved version against all owned TOCs without an additional bump. Use `## [X.Y.Z]        - YYYY-MM-DD` with the current local date, preserve retained published text and the existing history limit, then run `python Utils/pre-commit-check.py --sync-changelog`. Review the generated files and run `tools/BFL-PackageCheck.ps1` to verify them.
- Before publishing, read the complete version entry line by line, including old and final bullets, and inspect the synchronized in-game changelog. Every command must be player-facing; the same entry reaches packages and Discord.
- Changelog edits, promotion, commits, merges, and local deployment do not themselves authorize publication, issue comments, or issue closure. Follow the active `AGENTS.md` authorization and release-tag rules. For commit messages and internal handoffs, use references such as `(ref #42)` and avoid auto-closing keywords.
- Follow `docs/DEPLOYMENT_TESTING.md#release-candidate-flow`, including correction procedures. Use only `tools/BFL-CreateReleaseTag.ps1 -Version X.Y.Z`, adding `-CandidateCommit <reviewed-full-SHA> -Push` only for explicitly requested publication. Require full localization, translation freshness, and Lua locale-switching smoke before tag creation; do not bypass or move the gate to CI.
- Keep the authorized version during corrections; replacing a tag or selecting another version requires its own explicit authorization. Keep `codex/*` branches local; merge locally and push only authorized `main` commits with an explicit refspec and the authorized tag. Verify GitHub Actions and each destination separately after corrections.
- Integrate the reviewed release-candidate commit into local `main` before publishing. Confirm that the reviewed candidate, local `main`, pushed `origin/main`, and release tag identify the same intended commit; a push of an unrelated `main` is not candidate integration. Cover Retail, Forever and supported Classic clients in the test plan. Follow [client authorization](../../../../AGENTS.md#in-game-qa-deployment) for actual installations.

Use the GitHub connector for current issue/PR/CI/release/remote-state facts relevant to this operation. Fetch the particular resource and linked discussion needed; do not scan unrelated issues. Commit format: `{type}: {description} ({context})`, using existing `feat`, `fix`, `refactor`, `chore`, `docs`, `test`, or `perf` conventions.
