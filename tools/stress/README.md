# BFL offline stress tests

Run from the worktree root on Windows with Python 3.11+, Lua 5.4 and PowerShell 7. Use a fresh output directory for each run. Keep simulator staging outside the checkout because the pre-commit scanner walks every Lua file.

```powershell
python tools/bfl_stress.py docs/perf330/test-a 2330
python tools/bfl_stress.py docs/perf330/test-b 3330
python tools/bfl_stress_verify.py docs/perf330/test-a docs/perf330/test-b
python tools/bfl_performance.py run --contacts 600 --scans 10 --blocks 5 --baseline-ref HEAD --output docs/perf330/paired
python -B -m unittest discover -s tools/tests
```

The two seeds change only job order. Run serially on an idle machine. Each full run covers 222 fresh processes plus three discarded warm-ups. Never compare wall time between unrelated hardware or mix in background QA. The verifier checks the current 3.3.0 behavior, including the observed redundant refresh. When testing an optimization, review intentional counter changes against correctness requirements. Keep the original raw data and use the same test harness on both versions. HEAD omits local edits. To compare a later candidate with the exact current worktree use an extracted frozen copy and the paired runner's --baseline option.

## Coverage

- Empty, 50, 100, 200, 300, 400, 500, 550, 599, 600 and synthetic 601 Battle.net records in Retail, Forever and Classic profiles. Eight additional character friends on nonempty lists, plus a separate retail case without them. Alternate online ratios at 600. Mixed titles, alternate logins, favorites first, guild API absent, long notes, tags and local nicknames.
- The smoke fixture loads selected production Lua and uses fake APIs, time, providers and font metrics. The data generator runs before the initial heap checkpoint. Fixture services, assertions and scheduler work can still contribute to timings. Do not infer frame rates, taint safety or actual client memory from these tests.
- raw.csv holds action-level clock milliseconds, account, indexed game and character reads, timer registrations, sorts, filter predicates, render calls, update entries, provider assignments and queue length including cancelled timers. stats.csv shows medians and nearest-rank percentiles. heap.csv records KiB above the initial fixture baseline before and after explicit collection. manifest.json pins the workload, environment and source files.
- The five soak operations in execution order are cycle1 search, cycle2 clear, cycle3 collapse and expand, cycle4 close and reopen following a settings revision, cycle0 note change. Each hundredth step includes a separate idle checkpoint. The plain warm and quiet_reopen checks guard cache reuse.
- retry waits for the scheduled refresh. recovery also requests a refresh immediately. Do not assume both happen on every client. switch_* forces a full data update before sort_* reuses prepared keys. typing explicitly renders ten states, bypassing input debounce.

## Simulator

Use the prepared Retail simulator kit. All data is local preview data and the runner disables SavedVariables. Run serially and inspect the printed images and logs.

```powershell
./tools/BFL-StressVisual.ps1
./tools/BFL-StressSettings.ps1
./tools/BFL-UISimCapture.ps1 -Profile smart_groups -InterfaceStyle modern -StressCount 600 -StressInteractions -Variant normal -LogPattern StressTooltips
./tools/BFL-UISimCapture.ps1 -Profile smart_groups -InterfaceStyle legacy -StressCount 600 -StressLocale enUS -StressScale 110 -RawTextAlignment -Variant normal
./tools/BFL-UISimCapture.ps1 -Profile smart_groups -InterfaceStyle legacy -StressCount 600 -StressLocale zhTW -StressScale 110 -RawTextAlignment -Variant normal
./tools/BFL-UISimCapture.ps1 -Scenario classic_settings -Variant narrow
```

The 11-language matrix selects one width, style and scale per locale. Localization applies to addon-provided strings. The native kit remains Retail. Do not run simulator Lua inside the game. The hover and menu fixture verifies routing only and never selects a menu action.
