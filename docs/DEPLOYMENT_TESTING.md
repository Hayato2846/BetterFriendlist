# BetterFriendlist Deployment and Testing

This repository is the development workspace. The WoW `Interface\AddOns\BetterFriendlist`
folders are deployment targets only.

For the Who fixes based on 3.1.3, see the German [Who regression test guide](WHO_REGRESSION_TESTING.md), including normal UI test steps, reachability findings, and the limits of simulated evidence.

## Layout

Recommended local layout:

```text
C:\Users\hofer\Documents\BFL\
  repos\BetterFriendlist\
  worktrees\BetterFriendlist\
  deploy\
    retail\BetterFriendlist\
    classic\BetterFriendlist\
    classic_era\BetterFriendlist\
    classic_ptr\BetterFriendlist\
    anniversary\BetterFriendlist\
    ptr\BetterFriendlist\
    xptr\BetterFriendlist\
    beta\BetterFriendlist\
    classic_beta\BetterFriendlist\
    forever\BetterFriendlist\
  releases\BetterFriendlist\
  savedvariables\BetterFriendlist\
```

Each WoW client uses either a managed `Interface\AddOns\BetterFriendlist` folder or a link
to the matching deployment slot. Existing non-linked client folders are normal on Windows
because WoW, VSCode, antivirus, or file watchers can keep the AddOn directory locked.

## Worktrees

Follow [development start](../.agents/skills/bfl-feature/references/development.md)
for new addon changes. Confirm the published release and choose the intended base before
creating a worktree. Attach it to the chat before initializing owned TOCs and the draft.
For tooling and documentation follow [worktree setup](../.agents/skills/bfl-feature/references/worktree.md).
Keep independent work isolated. Use `-Issue 89` for issue work to prefix both names with `issue-89-`.

## Offline UI captures

Run the capture script from the checkout you want to inspect. It uses the prepared
Retail simulator kit under `references/wow-ui-sim-v0.1.40` in the BetterFriendlist hub and reads
installed game assets while WoW is closed.

```powershell
.\tools\BFL-UISimCapture.ps1
.\tools\BFL-UISimCapture.ps1 -LogPattern '^\s+\.HeaderText \[FontString\].* visible '
.\tools\BFL-UISimCapture.ps1 -Scenario nickname_hint
```

The default capture renders the friend list at normal and narrow widths. The
nickname scenario renders four states, from `modern-collapsed` and
`modern-expanded` through `legacy-collapsed` and `legacy-expanded`. Add
`-Variant modern-expanded` to capture just that state. Add `-Fade` to capture
the hint halfway through its fade-out. Each run writes PNGs and
frame logs under `diagnostics/bfl-ui-tests`. Use the same scenario before and
after a change to compare screenshots and geometry at both widths. Match the
reported SHA-256 hashes to reuse visual observations for identical PNGs.
`-LogPattern` prints up to 12 case-sensitive regex matches per variant with
line numbers in the saved log. The Retail simulator uses Retail artwork for
both interface styles.

## Native friend menu

Run this check on Retail, Forever, Classic progression, Classic Era, and Anniversary. Include both interface styles on clients that offer them.

Client selection and API availability are checked separately. The native
route requires Blizzard's link handler, mouse routing and menu extension
APIs. The client test below checks whether the route keeps Whisper taint-free.

- Right-click directly on a friend row and choose Whisper in Blizzard's menu.
- Check that BetterFriendlist's groups, nickname, tags, private note, known characters and
  account controls appear for eligible friends. Check that standard friend
  actions and Menu Bridge entries appear once.
- On Forever, with a friend on another ruleset, check that Invite or Request to
  Join shows the ruleset restriction. For a friend with multiple accounts,
  verify that only the blocked character is disabled in the account submenu.
- Left-click a row, then move the pointer away. The selection should stay
  highlighted after the tooltip disappears. A second click clears it.
  Check that dragging a row still works.
- Enable Click to Whisper with Single Click and check that one click opens
  the Blizzard edit box. In Double Click mode, check that the first click
  selects and a quick second click opens the edit box once. A late second
  click or moving to another row should start a new sequence.
- In Legacy, select a friend and click Send Message. Select a different
  friend and verify the next click targets the new selection. Deselecting
  should disable the button.
- In the Friends Broker tooltip, left-click a friend, then right-click and
  choose Whisper. Check both a Battle.net friend and a character friend.
  Check that Alt- and Shift-click still run their broker actions and that
  collapsing and reopening a group routes clicks to the current row.
- In Who, click a result to select it, then repeat with a quick double-click
  to open a whisper. Verify that changing the double-click action to Invite
  still invites. Check Ctrl-click column search, Alt-click in the Search
  Builder, and Whisper from the right-click menu.
- On Retail and Forever, right-click eight Who results in succession and
  choose Whisper. Include a result you already clicked earlier. The menu
  should close and the chat field should target the current player every
  time. Try both leaving the field open and pressing Escape between
  players. No message needs to be sent.
- In the guild window, right-click an online guild member and choose Whisper.
  In Guild Broker, test a left-click and Whisper from the right-click menu.
  Verify the recipient after selecting a different member, including one on
  another realm if available. Check that Alt-click and Shift-click retain
  their broker actions.
- In Recent Allies, choose Whisper from a character's right-click menu.
- Check that the Blizzard chat field opens and inspect the taint log. Opening
  the field is sufficient for this test. No message needs to be sent.
- On Forever and Retail, enter combat with Click to Whisper set to Single Click.
  Test a Battle.net and character friend, including after scrolling to new rows.
  Repeat with Double-click and verify that the first click selects the row.
  Repeat with Streamer Mode active. Check that changing rows or pressing the
  chat-link modifier cancels the pending second click.
- In the same combat, test Send Message in Legacy, left-click in both brokers,
  and double-click in Who. Repeat with Streamer Mode enabled and verify the
  recipient each time. Check that broker Alt- and Shift-click and Who's
  Invite option still take their own paths.
- With Streamer Mode active, test both double-click and right-click followed
  by Whisper on a Who result. Open the Guild Broker's right-click menu and
  choose Whisper. Check the recipient and inspect the taint log.
- With Streamer Mode active, test the BattleTag, Nickname, and Note formats on
  the menu title. For a Real ID friend without a nickname or note, verify the
  short BattleTag appears in both the native and BetterFriendlist fallback menus. Check the
  character-name fallback on a character friend. Choose Whisper and confirm
  the chat edit box still targets that friend. Inspect the taint log for both steps.
- While chat lockdown is active, test native right-click and Whisper on a
  character and a Battle.net friend. Check whether the client opens the menu
  and chat edit box, and inspect the taint log.
- When a link cannot be built, check that right-click opens the BetterFriendlist menu and
  that group actions are available. With the Menu Bridge
  enabled, supported third-party actions should appear once.
- With Total RP 3 enabled and its profile action allowed, disable the Menu
  Bridge companion and reload. Verify that the profile action appears once.
  Re-enable the companion to verify captured third-party actions in BetterFriendlist-owned
  menus such as Who and Recent Allies.

The offline smoke test checks that the row's hyperlink layer passes
right-clicks to Blizzard's native handler and delegates other supported row
interactions to BetterFriendlist. In the client, choose Whisper from the resulting menu and
inspect the taint log for the right-click and Whisper path.

## Native raid member menu

- Join a raid and open BetterFriendlist's Raid tab. Right-click two members in different
  groups before opening Blizzard's Raid tab. Verify that the native raid
  management menu targets the clicked member.
- Try an available raid management action. Repeat after a roster or subgroup
  change and in both BetterFriendlist layouts on clients that offer them.
- Enter combat while hovering a member and verify the old click target is
  cleared. Check the native menu again after combat.

## Native friend search

- In Retail and Forever, start in BetterFriendlist and type the name of an offline Title Friend.
  Check that the BetterFriendlist field stays visible before focusing, while typing, and
  after clearing it. Try a BetterFriendlist nickname, note and tag as well.
- Enter combat with both windows closed, then open BetterFriendlist for the first time
  and look up a friend whose name matches only through Blizzard's search.
  Repeat with Social UI already loaded and with it still unloaded, and in
  Modern and Legacy. Also enter combat while the native field is active.
- Open Blizzard Social UI while the native field is embedded in BetterFriendlist.
  Verify the native field and list return to Blizzard and BetterFriendlist's local
  search remains usable. Close Blizzard Social UI and reopen BetterFriendlist in combat.
- Clear the search with its X, apply a BetterFriendlist Quick Filter, then switch to
  Recent Allies and back. Repeat in both BetterFriendlist interface styles and Simple Mode.
- Verify that both lists keep their own search field visible and editable.
  In a context that restricts friend results, verify the local search remains
  usable and previous native matches disappear. Check the taint log and
  `ADDON_ACTION_BLOCKED` for the search and layout paths.

## Modes

- `CleanCopy`: mirrors a repo or worktree into the active client AddOn folder when that folder already exists as a normal non-git directory. If the client path is missing or already linked, it uses the deployment slot/link layout.
- `Link`: links a WoW client directly to a repo, worktree, or deployment slot for live development.
- `Zip`: installs a release ZIP into a deployment slot for user-equivalent testing.

Prefer `CleanCopy` for normal QA because it deploys a filtered runtime copy without internal
repo, docs, or tooling files. Use `Link` only when fast edit/reload iteration matters or when
you explicitly want to convert the client folder to a link after closing programs that hold
the folder open.

For existing non-linked client AddOn folders, direct mirroring is the expected `CleanCopy`
path, not a warning fallback. The deploy script refuses direct mirroring into links, unexpected
paths, or repository roots.

## Codex Workflow

Follow [the current deployment policy](../AGENTS.md#in-game-qa-deployment). Check the intended
client, the actual AddOns folder and overlapping work first. Examples assume the
maintainer has already selected the named client. For ordinary tests use a clean
copy without developer tools. Both deployment commands require an explicit
`-Client` for writes. ZIP validation with `-ValidateOnly` needs no target.
Tooling-only changes use isolated tests.

For example, after Retail was confirmed:

```powershell
.\tools\BFL-Deploy.ps1 -Mode CleanCopy -Client retail -Source .
```

For in-game developer tests and language switching, build a QA copy with
`-QABuild`. It installs the load-on-demand DevTools companion and loads all translations, so
`/bfl test`, `/bfl locale deDE` and `/bfllvldiag` are available. Run another CleanCopy
without `-QABuild` to return to the release configuration.

```powershell
.\tools\BFL-Deploy.ps1 -Mode CleanCopy -Client retail -Source . -QABuild
```

### Automated offline performance checks

Portable and Full smoke runs include `BFL-PerformanceSmoke.lua` and
`BFL-WindowCompanionSmoke.lua`. These tests fail on unnecessary roster work at startup,
duplicate publications, missed changes, broken warm reuse, retained presentation data
after idle, or unexpected broker work. They also exercise event bursts, tooltip reuse
and guild roster invalidation. The checks use production Lua with mocked APIs.
No client, SavedVariables, addon installation or contact data is needed.

Use Python 3.10+ and Lua 5.4 from the repository root. Choose a new output directory
outside the checkout for each run. Only use trusted checkouts and revisions, since
the benchmark executes their Lua code.

```powershell
python -m unittest discover -s tools/tests -p "test_*.py" -v
python tools/bfl_performance.py run --output ../perf-before
python tools/bfl_performance.py run --baseline-ref HEAD --output ../perf-paired
python tools/bfl_performance.py compare ../perf-before ../perf-paired
```

By default, each simulated Modern scenario (Retail and Forever) uses 100 contacts,
25 unchanged scans per sample and three blocks. Tune with `--scenario`, `--contacts`,
`--scans` and `--blocks`. Each sample starts a fresh Lua process. Standalone runs
record the working files as B. Supplying `--baseline-ref` or `--baseline <checkout>`
adds A and runs A1, B1, B2, A2 in each block using the same fixture and frozen input
files. Both sources must support that fixture and its module layout.

- `results.json` stores the run ID, workload, interpreter, platform, revisions,
  normalized file hashes and raw samples. Check hashes for uncommitted changes.
- `summary.md` shows medians and ranges. Paired runs include B1 minus A1 and
  B2 minus A2. Percentages use the A median. Mixed signs or small changes within
  the spread are inconclusive. The `compare` command compares only B from two
  distinct compatible archives without pairing. Use the same hardware and load.
- KiB measure retained Lua heap relative to the fixture before setup, after forced
  collection outside timed intervals. Checkpoints cover startup, first open, warm
  reopen after one simulated second and 16 simulated seconds after closing.
  `os.clock` timings include fixture work and module loading. `scan_ms` is the mean
  per sweep. After the final idle checkpoint and an untimed rebuild, `warm_cycle_ms`
  averages 100 close and reopen cycles spaced 100 simulated milliseconds apart.
  Cycle counts cover all 100 cycles and exclude clearing the provider on close.
  Read counts cover `GetFriendAccountInfo` only, summed across sweeps
  for `scan_reads`. Paints count data provider publications. Zero clock intervals
  are below resolution. Use a client run for actual addon memory and frame times.

Review CI saves a standalone archive as `bfl-performance-<sha>`. Timings and heap
sizes are advisory. Deterministic regressions fail the smoke run. To include a
local benchmark in a full QA run, add `-PerformanceOutput ../perf-qa` and optionally
`-PerformanceBaselineRef HEAD` to `BFL-ReadyForQA.ps1`. Both options leave deployment
disabled by default.

### Retail memory comparison

Use the same character, profile, client build and enabled addons for both builds.
Stage each build with CleanCopy under a separate WoW root containing a real
`_retail_/Interface/AddOns/BetterFriendlist` directory. Keep that clean copy as
the source for every run. Prepare a new run directory for each repetition.

```powershell
./tools/BFL-MemoryBenchmark.ps1 -Action Prepare -BuildRoot $cleanCopy -RunDirectory $run -BuildKey $revision -Mode Clean
./tools/BFL-MemoryBenchmark.ps1 -Action Install -RunDirectory $run
./tools/BFL-MemoryBenchmark.ps1 -Action Archive -RunDirectory $run
```

After installation use `/reload`, then follow the probe's in-game prompts to
open, close and reopen the same window. The first message identifies the build
and run. An interrupted reload saves the current checkpoint for diagnosis.
For `-Scenario Settings`, visit the same
categories in the same order during each round. Reload again when the probe
reports completion. The archive command reads only the fresh SavedVariables
export for that run and writes `summary.tsv` beside the raw measurement.

Compare runs of the same mode in paired order with
`python tools/BFL-MemoryReport.py --baseline <run dirs> --candidate <run dirs>`.

To reanalyze existing Memory Probe archives without accessing the client, pass
one directory per export containing the standard `summary.tsv`. Use four distinct
run IDs in acquisition order for a mirrored comparison. The optional JSON output
must be a new file.

```powershell
python tools/BFL-MemoryReport.py --single $a1
python tools/BFL-MemoryReport.py --abba $a1 $b1 $b2 $a2 --json ../probe-comparison.json
```

Treat two paired blocks as preliminary. Check population and event warnings,
confirm the client and profile were unchanged, and verify run order against the
original session. `StartupTiming` reports elapsed intervals and `StartupRetained`
uses the settled post-GC checkpoint. Historical sample-only probes include a
warning about their limited scope. Analyze custom window traces and Perfy
startup traces with their original tools. Offline JSON uses a separate format.

`Clean` measures at startup and after closing with 30 seconds for ordinary
garbage collection. It samples the open window five seconds after it is ready.
`GC` is a separate two-round run using forced collection. It waits two seconds
at startup and one second at each open or closed checkpoint. A roster worker
must finish before a closed-window sample. Compare GC runs with other GC runs.
The second round fills both roster buffers even when only one scan ran on the
first opening. `Peak` samples during opening and provides a lower bound for
the observed peak. `Startup`, `First` and `Warm` prepare instrumented Perfy
copies. First-use and warm traces advance as soon as the relevant open or close
transition completes. Use `-LuaLsExe` if LuaLS is outside PATH. Finish the Perfy export before
reloading. The archive keeps CPU and allocation stacks for that exact run.

`StartupRetained -TocBreakdown -StartupRepeats 3` records the resident addon
memory and the Lua heap after garbage collection at TOC boundaries.
`StartupTiming -TocBreakdown -StartupRepeats 3` measures elapsed time at the
same boundaries without forced collection. Prepare each mode in its own run
directory from the same CleanCopy. Keep BetterFriendlist windows closed and
reload at each prompt. The archive stores ordered `retained` or `timing`
rows. Compare group deltas within a round and use the median across rounds.
Check the retained end point against `StartupClean` before using phase deltas.

Keep the run directories beside each other so they share the original Perfy
backup. Use `-Action RestorePerfy` and a fresh CleanCopy when returning Retail to
ordinary use. The probe belongs to the measurement install and can be disabled
in the addon list when the comparison is over.

Plan cross-flavor coverage for shared changes. Use `-Client all` only on an explicit
request for all clients. Confirm skipped installations separately. The `forever`
key maps to `_forever_`. The separate `classic_beta` key maps to `_classic_beta_`.

## CleanCopy Troubleshooting

When a 3.3.0 build includes Note Cleanup in Help and Raid Tools in Raid View,
the deployment scripts move the old standalone folders to
`Interface/BetterFriendlist-RetiredAddOns` after installing the replacements.
Older source trees and ZIPs that still ship the standalone addons keep them.
If you install a ZIP by copying files manually over an older 3.3.0 folder,
move the old standalone Note Cleanup and Raid Tools folders out of AddOns.

`BFL-Deploy.ps1` uses `robocopy` for `CleanCopy` mirrors. Keep robocopy retries bounded:
the script passes `/R:1 /W:1` by default so access, permission, or lock failures surface
within seconds. Do not remove those options; robocopy's default retry behavior can make a
simple `Access denied` look like a long-running deploy.

If a direct client deploy appears to hang after this line:

```text
Mirroring CleanCopy directly to existing client AddOn folder: C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns\BetterFriendlist
```

the first suspect is the client AddOn destination, not package generation. Common causes are:

- Missing elevation for `C:\Program Files (x86)\World of Warcraft`.
- WoW, WowUp, antivirus, VSCode, or another watcher holding files in `Interface\AddOns\BetterFriendlist`.
- A previous timed-out PowerShell/robocopy deploy process still running.

The useful diagnostic is the robocopy error line, for example
`FEHLER 5 (0x00000005) Zugriff verweigert` or `Access denied`. When that happens, rerun the
official deploy command with elevated permissions. If elevated deploy still fails, close WoW,
WowUp, and other watchers for the target client, then retry. After any timeout, verify the
client copy instead of assuming it succeeded; compare hashes for the changed runtime files or
check the target `LastWriteTime`.

## Common Commands

Deploy the current checkout to Retail:

```powershell
.\tools\BFL-Deploy.ps1 -Mode CleanCopy -Client retail -Source .
```

Deploy to every detected client only on explicit request:

```powershell
.\tools\BFL-Deploy.ps1 -Mode CleanCopy -Client all -Source .
```

Deploy specifically to WoW Forever:

```powershell
.\tools\BFL-Deploy.ps1 -Mode CleanCopy -Client forever -Source .
```

Install a release ZIP for exact package testing:

```powershell
.\tools\BFL-InstallRelease.ps1 -Client retail -Zip C:\Users\hofer\Documents\BFL\releases\BetterFriendlist\BetterFriendlist-2.6.0.zip
```

Inspect context, an offline development plan and the iterative smoke selection.
Set `$baseRef` to the branch base. These commands read local state.

```powershell
.\tools\BFL-Context.ps1 -Files Modules/FriendsList.lua
.\tools\BFL-StartDevelopment.ps1 -Type Patch -Json
.\tools\BFL-FocusedTests.ps1 -BaseRef $baseRef -List
.\tools\BFL-Deploy.ps1 -Client retail -Verify -Json
.\tools\BFL-WorkflowCheck.ps1
```

Omit `-List` to run the selected tests. A coordinated version-only increase across all
owned TOCs selects the TOC consumers plus tests for other affected files. Mixed edits to
the same TOC, load changes, unmapped files or an unknown base select the full suite.
Focused results are reusable only for matching inputs. Use `-NoReuse` to
force a fresh run. All required QA and release checks still apply.

The hub stores handoffs, QA history, focused results and deployment receipts under
`workflow/`. Check the latest attempt for the actual client, source and payload fingerprint
before attributing a result to a checkout. A later deployment can replace the same version.
Keep long-term decisions in [decisions](decisions/README.md).

Back up Retail SavedVariables:

```powershell
.\tools\BFL-SavedVariables.ps1 -Action Backup -Client retail -ProfileName before-contact-memory
```

## Release Candidate Flow

1. Identify the authorized version and the refs to publish. Merge the intended changes into
   `main` locally. Keep `codex/*` branches local.
2. Create a release-candidate worktree from `main`.
3. Check every owned TOC, the release channel in `.pkgmeta` and the dated entry
   in `CHANGELOG.md`. Run `python Utils/pre-commit-check.py --sync-changelog`,
   review the generated files, then use `./tools/BFL-PackageCheck.ps1` to verify the result.
4. **Review the exact public copy.** Read the entire version entry through its last line and
   compare it with the in-game entry. Inspect every slash command, including text carried forward
   from the draft. Remove test, debug, diagnostic, and internal recovery commands. Describe the
   player-visible result and leave storage and implementation details in technical documentation.
   Review the entry as it will appear on download sites and Discord.
5. Plan tests for Retail, Forever and supported Classic clients with clean and migrated
   SavedVariables. Deploy a CleanCopy only to confirmed test clients. Verify the installed
   payload and document live results and remaining gaps.
6. Commit the reviewed candidate and run
   `.\tools\BFL-CreateReleaseTag.ps1 -Version X.Y.Z -ValidateOnly`. The gate checks locale
   coverage, English leakage, placeholder and markup parity, translation freshness, runtime
   locale switching, and package readiness.
7. Fast-forward local `main` to the reviewed candidate after its final commit, with
   explicit integration approval. If that is impossible, review and revalidate the
   actual integration commit. Push the approved commit using
   `git push --no-follow-tags origin refs/heads/main:refs/heads/main`. Check the
   remote commit. Only after publication approval run
   `./tools/BFL-CreateReleaseTag.ps1 -Version X.Y.Z -CandidateCommit <full-sha> -Push`.
   To resume a local annotated tag that was never published, add
   `-ResumeLocalTag <existing-tag-object-sha>` after verifying remote absence.
8. Check the release run against the tag and commit. Verify the version and embedded changelog
   in the published ZIP, check the upload result for each download site, and check the Discord
   step separately. Use `BFL-InstallRelease.ps1` for an exact-package smoke test.

### Correcting a published release

- Establish whether the correction affects the package, public release text, Discord, or several
  of them. Keep the requested version. Get explicit authorization before publishing a different
  version or replacing a published tag.
- For an authorized same-version rebuild, fix and review the release entry on `main`, retain all
  owned TOC versions, and rerun the release checks. Compare the existing annotated tag object from
  `git rev-parse refs/tags/vX.Y.Z` with
  `git ls-remote --refs origin refs/tags/vX.Y.Z`. Use the tag object's SHA, which is the
  unpeeled ref. After pushing the corrected `main`, run the guarded replacement.

  ```powershell
  .\tools\BFL-CreateReleaseTag.ps1 -Version X.Y.Z -ReplaceTagObject <existing-tag-object-sha> -CandidateCommit <full-sha> -Push
  ```

  For an interrupted replacement with the authorized old object still on the remote,
  add `-ResumeLocalTag <new-local-object-sha>` to that command. Check both unpeeled
  objects and the candidate before resuming. Keep the remote lease on the old object.
  If the ref changed or the release gate fails, stop and recheck the target. Verify the updated
  tag, published ZIP, and each upload separately.
- Tag replacements skip automatic announcements. For corrections or a partial
  announcement use the [Discord recovery procedure](decisions/discord-release.md).
  Verify the complete ordered set of messages before approving a write. Never
  repeat the package upload to retry a Discord message.
- If an unintended tag starts a run, check its status and cancel it while possible. Record which
  destinations already received files or messages. GitHub refs, the GitHub release, download sites,
  and Discord are separate destinations. Verify cleanup at each affected destination before
  reporting it complete.

### Lessons from 3.1.0

- A broad push published a local `codex/*` branch. Release pushes now use an explicit destination
  for `main` and the release helper for the authorized tag.
- The final changelog bullet exposed an internal command and a storage detail. The pre-tag review
  now covers the full public entry, including its final line and any commands inherited from drafts.
- The correction first went out under a new version. That run reached download sites and
  Discord before it could be canceled. The approved correction replaced `v3.1.0` and the existing
  Discord announcement was edited in a separate manual run.
  [Unintended release run](https://github.com/Hayato2846/BetterFriendlist/actions/runs/42845500061) ·
  [Same-tag rebuild](https://github.com/Hayato2846/BetterFriendlist/actions/runs/42846120617) ·
  [Discord edit](https://github.com/Hayato2846/BetterFriendlist/actions/runs/42847559252)

## Review Automation

Run the local review gate before opening or updating a PR:

```powershell
.\tools\BFL-ReviewCheck.ps1
```

The review check runs package validation, verifies TOC file references, enforces genuine and
current translations for changed `enUS` keys, scans changed Lua files for common bug patterns,
prints diff-based review risk buckets, and runs the portable Lua smoke tests.
`BFL-PackageCheck.ps1` remains the quick package/static check without executing the smoke suite.

### Lua smoke tests

Install Python 3 and Lua 5.4 on PATH. LuaJIT and Lua 5.1 cannot run these offline harnesses.
Use `-Lua <executable>` or `BFL_LUA` if the interpreter is named `lua5.4` instead of `lua`.

```powershell
.\tools\BFL-SmokeCheck.ps1 -Mode Portable
.\tools\BFL-SmokeCheck.ps1 -Mode Full
.\tools\BFL-SmokeCheck.ps1 -Mode Full -List
.\tools\BFL-SmokeCheck.ps1 -Mode Full -Test BFL-RulesetInviteSmoke.lua
.\tools\BFL-SmokeCheck.ps1 -Mode Full -ReportPath C:\Temp\bfl-smoke-results.json
```

`tools/BFL-SmokeTests.json` registers every `tools/*Smoke.lua` file and its arguments.
Portable mode selects tests that need only BetterFriendlist. Full mode includes every test and supplies
the Retail (`live`), Forever, and Classic UI sources, including optional native-parity paths.
Adding or removing a smoke file without updating the manifest fails either mode.

Each test runs in a fresh Lua process from the repository root. The runner prints results,
captures stdout/stderr, continues after failures, and returns nonzero if any test fails or
exceeds its time limit (60 seconds per test by default; override with `-TimeoutSeconds`).
Missing Lua, missing source folders, and unknown test selections are errors, not successful skips.
Portable mode explicitly reports the source-dependent tests it excludes.

Full mode uses the BetterFriendlist hub's `references/bigwigs` directory. Override it with
`-ReferenceRoot <directory>` or `BFL_REFERENCES_ROOT`. Checkouts use `wow-ui-source-<flavor>` for
`live`, `forever`, `classic`, `classic_ptr`, `classic_era`, and `classic_anniversary`.
Local checks report the actual revisions and builds and use the native `AddOns` or `Interface/AddOns` tree.

`tools/BFL-WowUI.ps1 -Action Status` inspects all nine BigWigsMods source branches, including
`forever-ptr`. The local `classic`, `classic_ptr`, `classic_era`, and `classic_anniversary` checkouts
track `mists`, `mists-ptr`, `vanilla`, and `tbc`, respectively. The other checkouts match their upstream names.
To refresh the local sources, run `tools/Update-WowUiSources.ps1 -ForceRefresh -Json` in PowerShell 7.

Each fast-forward records the two WoW commits under `<hub>/workflow/wow-ui-impact/<flavor>/`
before moving HEAD. Custom source directories use a sibling `.bfl-impact` directory. Check
`pending_impacts` in the Status JSON on every run, including unchanged and partially failed updates.
The immediate checkout-only analysis and read-only `Impact` queries leave pending work intact.

After verifying the latest stable BetterFriendlist commit against GitHub and its local tag,
select the active development checkout and run the following offline command.

```powershell
.\tools\BFL-WowUI.ps1 -Action RetryImpact -Repo $activeCheckout -PublishedCommit $releaseCommit -Json
```

Inspect `comparisons` for `release:` and `checkout:` matches, then verify Status again.
Successful comparisons store a JSON result and retire just that pending interval. An unavailable
release or failed comparison leaves it for the next run. Several updates of the same flavor
are compared separately. To recover a missed interval from before this tracking existed, add
`-Branch <flavor> -From <full previous WoW SHA>` after verifying the current WoW HEAD.
Run `python -m unittest discover -s tools/tests -p test_bigwigs_sources.py -v` for local regression tests.

`BFL-ReviewCheck.ps1` defaults to Portable; `-SmokeMode Full` opts into all tests.
`BFL-ReadyForQA.ps1` always requests Full through the review check, so it runs the suite once.
Use `.\tools\BFL-ReadyForQA.ps1 -Compact -BaseRef main` for a short per-step report.
The same gates run. Warnings and failed steps remain visible. The full log is saved in
`workflow/qa-logs/` under the hub or the selected `-ReportRoot`, with a temporary log
for checkouts outside the hub. `BFL-Context.ps1` shows the most recent log for the checkout.
Omit `-Compact` for the normal verbose output.
The local release-tag gate verifies the full run, translation freshness and language
switching before creating a tag. See [QA evidence](WORKFLOW.md#qa-evidence) for
same-run verification and fallback checks. No release-tag checks move into GitHub.

On pushes to `main`, pull requests and manual review runs, GitHub installs Lua 5.4 and ripgrep, tests the runner's failure
handling, prepares cached Blizzard sources at the exact revisions/builds in the manifest,
and runs `BFL-ReviewCheck.ps1 -SmokeMode Full`. Results appear in the job summary and in the
`smoke-results` JSON artifact. No live WoW client, credentials, or player contacts are used.

For a dedicated CI source directory, preparation is also available directly:

```powershell
python tools/bfl_smoke.py prepare-references --reference-root C:\Temp\bfl-smoke-references
```

Preparation fetches the six pinned commits from BigWigsMods/WoWUI and verifies their build numbers
from commit subjects. It rejects cached checkouts with a different origin, revision, or local changes.
To update the pins, validate Full against the intended sources, update the affected manifest entries,
and validate preparation in a fresh directory. The changed manifest produces a new CI cache key.

Use the risk buckets as a review guide, not as a substitute for in-game QA. Anything touching
TOC/XML, compatibility helpers, secure buttons, context menus, tooltips, SavedVariables, or
locale files still needs a [client coverage review](../AGENTS.md#client-coverage)
for Retail, Forever and the supported Classic flavors.

## VSCode

Open VSCode on `C:\Users\hofer\Documents\BFL\repos\BetterFriendlist` or a specific worktree.
Do not use the WoW `Interface\AddOns\BetterFriendlist` path as the main editing workspace
after migration; that path is a deployment target and may be replaced by scripts.
The `.vscode` folder is intentionally ignored by Git and excluded from release packaging.
`tools\BFL-Worktree.ps1 -Action Create` copies the local `.vscode` folder from the source
repo into each new worktree by default; pass `-SkipVSCodeCopy` when a worktree should start
without local editor settings.

For a persistent Source Control view across reboots, open the generated
`BetterFriendlist.code-workspace` from the main repo. It lists the main checkout and all
current worktrees as real VSCode workspace folders, which is more reliable than depending
only on repository auto-detection. Regenerate it after manual worktree changes with:

```powershell
.\tools\BFL-Worktree.ps1 -Action Workspace
```

To migrate convenience folders from an older workspace, import it once and exclude broad
parent folders that would nest the repo and worktree roots:

```powershell
.\tools\BFL-Worktree.ps1 -Action Workspace -ImportWorkspacePath C:\Users\hofer\Documents\BetterFriendlist.code-workspace -ExcludeImportedFolderName BFL
```

Recommended daily setup:

- Prefer VSCode Insiders on this machine; it currently has the newer WoW API, Lua, GitLens,
  Todo Tree, StyLua, Error Lens, spell checker, and Codex/ChatGPT extensions installed.
- Use Project Manager entries for the main repo and active feature worktrees so each Codex
  chat or feature starts in the correct checkout.
- Treat editor diagnostics as the first pass only. WoW Lua LS, Ketho WoW API, LuaLS, and
  Error Lens help catch missing globals, nil/arity issues, and flavor-only APIs, but API
  decisions still need the relevant local Retail, Forever and Classic `wow-ui-source` clones.
- Check the VSCode task's source and target against the [deployment policy](../AGENTS.md#in-game-qa-deployment).
  Use the CLI if no task matches the confirmed clients. Assess compatibility for every
  affected flavor independently of installation.
- Use the VSCode task `Review Check` before opening or refreshing a pull request.
- Keep XML auto-close/rename support available, but do not format WoW XML on save.
- Use GitLens and GitHub Actions after pushing branches to review history and CI without
  leaving the editor.
- Use Todo Tree for intentional short-lived tags such as `TODO`, `FIXME`, `PERF`, `TAINT`,
  `MIGRATION`, or `REVIEW`; do not use source comments as a long-term backlog.
- Keep StyLua as a manual formatting tool until the project adopts a checked-in formatter
  configuration, to avoid broad formatting churn.
