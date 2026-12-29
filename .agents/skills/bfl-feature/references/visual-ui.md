# Visual UI verification

Before visual Lua/XML or skin/theme edits, read the relevant sections of `docs/BFL_UI_CONVENTIONS.md`. Older branches can use their local UI_CONVENTIONS.md if present.

For the unified Settings and editors matching it, follow `bfl-settings` and [Settings window principles](settings-windows.md). Reuse the current BFL controls and style owners identified there.

Define the target state and geometry to inspect. Use supplied screenshots/references; if a low-risk request lacks them, state a narrow visual assumption and proceed. For ambiguous substantial redesigns, clarify the direction with a small annotated plan or throwaway mockup when useful.

Only explicitly approved, anonymized captures qualify as reusable design references. Store them outside the package under `<hub>/workflow/visual-references/<surface>/` with the approval date, client/build, theme, scenario, width, scale, PNG SHA-256 and approved details. Revisit when those assumptions change. Still capture the actual checkout for every visual change.

## Required captures

1. Run `./tools/BFL-UISimCapture.ps1` from the active checkout before editing and after editing with the same fixture. Default: `/bfl preview friends_headers_i18n`. Select the changed surface with `-Profile`, e.g. `guild` or `friend_requests`.
2. Compare before and after at both widths. For each capture, record its width, phase, PNG SHA-256, and observations about clipping, overlap, anchoring, and readable text. Open each distinct image hash once for the review. Reuse the visual observations when a hash repeats across captures or retries. For older captures, get the hash with `Get-FileHash -LiteralPath <png>`. Fix problems and recapture before handoff.
3. Start with the frame geometry printed by the runner. For specific widgets or diagnostics, use `-LogPattern` with a selector for the affected frame, assertion, or error. This prints up to 12 matching lines per variant. After capture, search the saved logs with bounded, specific queries such as `rg -n -m 12 -A 1 '^\s+\.HeaderText \[FontString\].* visible ' <run>/normal.log <run>/narrow.log`. Expand around a relevant match only when more context is needed.
4. For unsupported surfaces, use a focused simulator scene or record why maintainer in-client capture is required. Give exact live-test steps; never automate the WoW client.

The prepared Windows Retail kit is in `references/wow-ui-sim-v0.1.40` under the BFL hub. Use `-SimulatorHome` for another location of that kit. Outputs default to `diagnostics/bfl-ui-tests` in the hub.

The runner restores template-declared left alignment of Modern card text only inside the simulator. Pass `-RawTextAlignment` when editing alignment so this cannot hide the result. Separate CJK placeholder glyphs, atlas differences, and simulator artifacts from in-game regressions.

## Relevant states

Review affected combinations of long names, `deDE`/CJK strings, empty/large lists, hover/selected/disabled/offline states and Blizzard/Dark/Custom/ElvUI themes.

Check the loaded templates, assets and scrolling behavior for Retail, Forever and each affected Classic flavor. The Retail simulator covers the rendered Retail scenario. Check Forever's Mainline and Camelot paths against its own sources and list any remaining live checks by client and state. A simulator screenshot does not establish in-game, taint, or controller correctness.
