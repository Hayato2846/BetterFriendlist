# Starting and coordinating BetterFriendlist development

## Choose the task

- A request to implement an addon change for the next update includes choosing the version, preparing or reusing its worktree and setting its development metadata. Respect explicit targets. Continue in an already established checkout for that task. Do not start a version for advice, audits, maintenance of developer tools, translations for an existing target, or routine follow-ups.
- Check chat attachments, Git root and status. From the intended checkout use `tools/BFL-Context.ps1 -Files <affected paths>` for conflicts, handoffs, QA, deployments and source status. Add `-Json` for details. For checkouts without these tools or without beta planning support, use the Context and StartDevelopment commands under `$HOME/.codex/skills/betterfriendlist/scripts/v2` with `-Repo <absolute checkout> -Root <hub>`. Use the same `scripts/v2` folder for focused tests with the same explicit paths. These tools support PowerShell 7, Python 3.10+ and Git.
- Choose Patch for fixes and small improvements, Minor for substantial new capabilities or larger architecture work, Hotfix for urgent fixes based on the published release. A new major version needs an explicit target. Honor an explicit version or issue number. For GitHub tasks read the issue and relevant discussion first. Never send messages or write GitHub state without the user's authorization.

## Resolve the release and target

1. Via the GitHub connector read `repos/Hayato2846/BetterFriendlist/releases/latest`, check published stable X.Y.Z and resolve its `git/ref/tags/vX.Y.Z`. For an annotated tag follow `git/tags/<object-sha>` to the commit. Compare the full commit to the local tag. If the connector cannot provide the release, use a verified GitHub release and resolved commit from the task. Local tags alone support an offline plan. Report any mismatch before writes.
2. Plan from a BetterFriendlist checkout. The default base is the verified tag. Inspect main and development ancestry. Prefer a reviewed descendant via `-BaseRef` if it contains intended changes missing from the release. Preserve hotfix isolation.

For an existing beta use `-Type Beta` for the next numbered beta, or `-Type Stable`
for the final version of that series. The plan reports `betaLines`, `betaTag` and
`betaCommit`. Select an explicit `-Version` if multiple lines exist. To start a new
beta series, supply its intended `X.Y.Z-beta1`. Resolve the last published beta via
GitHub releases and its annotated tag, verify the full local commit and supply it
as `-BetaCommit` for both creation and initialization. Keep the stable published
version and commit as separate inputs. Check the reviewed base contains both.
An urgent stable hotfix stays on the stable tag. A blocked plan returns nonzero.
Inspect its conflicts and current files before taking any action.

```powershell
$start = (Resolve-Path .\tools\BFL-StartDevelopment.ps1).Path
$options = @{ Type = 'Patch'; PublishedVersion = $releaseTag; PublishedCommit = $releaseCommit }
# Add Version, Issue or BaseRef when applicable.
$plan = & $start @options -Json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or $plan.status -eq 'blocked' -or -not $plan.baseCommit) { throw "Check the development plan and conflicts: $($plan.conflicts)" }
```

3. Inspect status and conflicts even when a plan exits successfully. When a matching target already contains work, verify its scope, owner, branch, ancestry and actual TOCs. Continue in place if intended and coordinated. Never initialize over edits, reset a target, or consume another version to bypass a collision. For an exact, unused or already initialized match, -Create -Reuse verifies its registration. If competing tasks genuinely require a maintainer decision, show the alternatives.
4. For a clear target, pin `$options.BaseRef = $plan.baseCommit` before creation or reuse. Pass that same full commit ID through initialization so a moving branch or `HEAD` cannot change the approved base. Run `$created = & $start @options -Create -Json | ConvertFrom-Json`. Stop on nonzero exit, unexpected target or a different `$created.baseCommit`. Attach `$created.path` via `attach_worktree`, confirm the attachment, and verify Git root, branch and status there. Then run `& $start @options -Initialize -Repo $created.path` from the original helper. Inspect the diff and refresh the workspace with the main checkout's `tools/BFL-Worktree.ps1 -Action Workspace`.
5. Initialization aligns the addon, Menu Bridge and tracked BetterFriendlist companion TOCs and opens an undated [DRAFT]. Add the actual player-facing notes there following the changelog guide. Check all affected package and localization requirements. The already selected version stays in place at promotion. Keep release approval, tag validation and publishing separate. Generate derived changelog files explicitly with `python Utils/pre-commit-check.py --sync-changelog` when this checkout supports it.

## Coordinate and resume

The context report is read-only. For shared or long-running implementation tasks record a short task ID, scope and paths with `BFL-Context.ps1 -Action Claim -TaskId <id> -Scope <summary> -Files <paths> -NextStep <next>`. Paths are repo-relative. A trailing slash denotes a directory. Update the record with `-Action Update -TaskId <id> -Status paused -NextStep <next>`. States are active, paused, blocked and done. Use done at completion. Record the remaining test or decision. Keep private data, credentials and chat transcripts out of records.

Check overlaps again before writes, before combined QA and before deployment. Git changes and actual file contents are authoritative. A record becomes stale after 24 hours, a branch or HEAD change, or loss of the checkout. Use Update with the same task ID after your own commit. Check the real state and ownership before using Claim with -ReplaceTaskId for a stale task in that checkout. A missing record does not imply a free checkout. For a shared file, preserve the other changes and verify the combined diff. Ask before contacting another chat unless already authorized.

During iteration, use `BFL-FocusedTests.ps1 -Repo <checkout> -BaseRef <base> -List` to inspect the scope. Omit -List to run. Use -NoReuse to repeat a selection. Use the checkout's `BFL-Deploy.ps1 -Verify -Client <client> -Json` to verify recorded test builds when supported. Treat older deployments with no matching record as unverified.

For a handoff, report target, worktree/branch, retained decisions, changed files, checks with scope, installed client/build, blockers and next action. Use docs/decisions for confirmed durable decisions. Keep historical QA and deployment records separate from current proof. A successful focused-test cache entry never waives QA, localization or release gates.
