# BetterFriendlist memory and performance

## Choose the smallest useful check

Start with the user action, who pays the cost, one primary metric and a check for work shifted to another phase. Use the existing QA and release checks. Routine edits do not require a live benchmark.

- **Optional features.** Inspect the disabled path for file loading, retained functions, tables, events and timers. Keep supported previews and later activation working. Check the first real consumer, including hover or Settings, and the next use.
- **Loading boundaries.** Before adding a load-on-demand (LoD) package, consider deferring construction or using an existing boundary. Before merging packages, compare each feature alone and both in sequence. Report installed folders, loaded packages and memory separately. Avoid a fixed LoD target.
- **Repeated work.** Prefer deterministic smoke tests for scan and API-read counts, renders, row reuse, disabled registrations and unintended companion loads. Check unchanged data and then one real change, including an event arriving after a scan starts. Record why a reuse check failed before changing it.
- **Retention.** Compare equivalent idle checkpoints across repeated cycles. Trace objects still reachable through cached data, inactive display lists, pooled rows or callbacks. Distinguish a stable pool from continued growth. After freeing a reserve, check the cost and correctness of rebuilding it.

Look for relevant tests in the active checkout, such as `tools/BFL-FriendsListStartupSmoke.lua`, `tools/BFL-WindowCompanionSmoke.lua` or `tools/BFL-TableLoadingSmoke.lua`. Use offline fixtures to verify behavior. Measure WoW memory and elapsed time in the client when those values matter to the decision.

## Select comparable checkpoints

- **Startup.** Define the start marker and report TOC time, initialization and time to first frame separately. Never add nested or cumulative intervals. The first frame includes client and other addon work.
- **First use and reopen.** Distinguish first visible row, stable content, longest frame and active work. For a slow sample, correlate event order with scans, reuse decisions and buffer occupancy.
- **Memory.** Record KiB before opening, while open, after closing and after a defined idle interval as relevant. Compare absolute levels and growth from each run's own baseline. Separate ordinary collection, forced collection, sampled peaks and allocation traces. Keep forced collection outside timed intervals.
- **Attribution.** Compare the same scope in both builds. Show the main addon and loaded companions separately and total comparable components once. Isolate the probe and its host. If the host's normal cost cannot be separated, exclude it from both totals and say so. Use Perfy for targeted attribution, then verify the effect on a clean build.

## Plan a short in-game comparison

Follow the active `AGENTS.md` and [deployment guide](deployment.md). Confirm the installed client before preparing a build. The maintainer performs all live steps. Where present, consult the Retail memory comparison in `docs/DEPLOYMENT_TESTING.md`. Check the selected helper's supported client and modes first.

1. Match the client build, character, profile, view, skin, broker state, enabled addons, actions and wait intervals. Record contact and online counts without identities or notes. Pin each variant to its source and installed file hashes, including uncommitted changes.
2. Prefer one temporary build for a faithful toggle that does not retain both variants or change the load path. For TOC, file layout or loading changes, compare actual matched installations. Keep probes out of normal source.
3. For a quick directional check, use A1, B1, B2, A2 with `/reload` when appropriate. Keep save-only reloads separate. A cold start or addon discovery needs its own test. Verify the run ID, variant, order and fresh export. Flag interruptions and session changes. Preserve raw samples and repeat affected comparisons when needed.
4. Calculate B1 minus A1 and B2 minus A2 before rounding. Give absolute deltas and name the percentage baseline. Two pairs give limited evidence. Report uncertainty when directions disagree or deltas fit normal variation. Explain outliers only when supported by the trace.
5. Restore and verify the agreed clean installation on the confirmed client after testing. Check for remaining test instrumentation. If files changed during the run, identify which results still apply.

## Handoff and release baselines

For a relevant change, briefly state the affected phases, expected or measured impact, checks performed and remaining uncertainty. A short statement is enough for a deterministic check.

For larger release comparisons, retain a small baseline per comparable scenario alongside the raw results outside the addon package. Include revision, installed payload identity, conditions, units, sample count, spread and exclusions. Reuse matching evidence. If the client, workload or relevant code changed, obtain a comparable baseline before claiming a regression or gain.
