# BetterFriendlist Agent Guide

## Workspace and scope

- Work in `C:\Users\hofer\Documents\BFL\repos\BetterFriendlist` or the intended worktree, never a deployment folder. Before coding/workflow changes run `git rev-parse --show-toplevel` and `git status --short --branch`.
- Use [development start](.agents/skills/bfl-feature/references/development.md) for a new addon change. Determine its version, find the intended checkout or prepare and attach a new one, then align owned TOCs and open `[DRAFT]`. Continue existing work in place. Tooling, analysis and documentation alone need no version bump.
- One worktree per feature, issue or parallel chat unless the maintainer requests shared work. Follow [worktree setup](.agents/skills/bfl-feature/references/worktree.md). Keep `codex/*` local. Preserve unrelated changes and recheck overlapping diffs.
- Start substantial, parallel or resumed work with `tools/BFL-Context.ps1 -Files <affected paths>`. Verify the reported checkout and helper, check guidance drift against `main` and review `-Json` for overlap details. See [workflow](docs/WORKFLOW.md) for staging, checks and handoff. Resolve conflicts against current files and verify installed builds with `tools/BFL-Deploy.ps1 -Verify -Client <client> -Json` before relying on them.
- For the BetterFriendlist Inbox (“unsere Inbox”, “BFL-Inbox”), follow `BetterFriendlist Inbox` in `$HOME/Documents/BFL/AGENTS.md` in the local workspace. If unavailable, report the gap. Keep private chat IDs out of Git.
- GitHub writes require explicit instructions; issue/PR implementation alone does not authorize comments, reactions, metadata or state changes. Use the connector for current remote facts; read the issue/PR body, state and relevant discussion before planning its edits.
- The maintainer performs live WoW tests. Never use Computer Use, desktop automation or remote input for BFL, or request test contacts/account access. Prepare builds, exact live steps, and analyze supplied results.

## Implementation contracts

- The addon name is BetterFriendlist, one word with this capitalization. Use that spelling in UI text, translations, changelogs, documentation, and responses.
- Logic in `Modules/`, helpers in `Utils/`, data in `Data/`; keep UI wiring thin.
- No emojis in project files. Commits use `{type}: {description} ({context})` with existing BFL types.
- Load `bfl-feature` for design, implementation, releases and deployment, `betterfriendlist` for runtime work, and `bfl-settings` for the unified Settings or editors matching its behavior. Load relevant conditional references before their work, especially visual edits and changelog/releases.
- New strings and changed `enUS` values need real translations in all 10 non-English locales in the same change. Preserve printf placeholders, WoW markup, links and escaped newlines. Require `tools/BFL-LocalizationCheck.ps1 -Mode Changed -BaseRef <branch-base>`. Allowlist only justified exact locale/key or locale/value exceptions for product names, client keys or established UI terms; no substring/whole-locale exceptions.
- For changes affecting startup, first use, repeated work or retained data, identify who pays the cost, when it occurs and what releases it. Check the next use and distinguish measurements from estimates. See [Memory and performance](.agents/skills/bfl-feature/references/performance.md) for focused comparisons.
- Keep Perfy instrumentation out of normal source; inspect cleanup with `tools/BFL-PerfyCleanup.ps1`, never `git restore .`.

## Client coverage

- Assess Retail, WoW Forever and every supported Classic flavor from the first proposal through review. Name Forever explicitly even in design-only replies. State the expected behavior, fallback or reason for exclusion. Group clients with the same outcome. A QA target only selects where to deploy.
- Forever belongs to the Mainline family. In `Core.lua`, `BFL.IsRetail` aliases `BFL.IsMainline` and includes Forever. Prefer `BFL.Has*`, `BFL.Compat` and applicable `BFL.Is*` helpers over raw version checks.
- Verify native contracts and loaded Blizzard callers with the relevant WoW skills and [local source lookup](tools/BFL-WowUI.ps1). Compare `live` and `forever` for shared Mainline paths. Check every affected client even for a single-client report. Flag missing evidence and resolve affected regressions in the same task.

## Validation

Run applicable checks directly. Reuse successful results only for the same relevant state, including checks inside QA wrappers; repeat after invalidating changes or to resolve failures. Never skip required checks to save tokens.

| Changed surface | Required validation |
| --- | --- |
| Docs/guidance/comments/narrow tooling text | `git status`, `git diff --stat`, smallest relevant check |
| Lua/XML/locales/settings; tooling behavior/ignore/package/release metadata | `tools/BFL-PackageCheck.ps1` |
| Code that can add warning signatures | `tools/BFL-PreCommitDelta.ps1`; baseline updates only when intentional |
| User-facing locale keys/values | Localization check above, in addition to runtime checks |
| Visual layout/themes/fonts/scrolling | Visual reference: before/after simulator captures and image review |
| Implemented runtime features/fixes for QA | Fresh `CleanCopy` to the confirmed in-game client |
| PR readiness, explicit QA, release-near, broad/risky or substantial runtime handoff | `tools/BFL-ReadyForQA.ps1 -Compact`; set `-DeployClient` only for a confirmed target |

Use `tools/BFL-ReviewCheck.ps1` for focused diagnostics when full QA is unwarranted. Keep `.pkgmeta` excluding internal files (`.agents`, docs, tools, logs, backups, workspace metadata). Report blocked checks/deploys with exact command/reason; distinguish static/simulator evidence from live in-game, taint and controller results.

For substantial or risky changes and release candidates, request an [independent review](.agents/skills/bfl-feature/references/workflows.md#independent-review) of the actual diff before handoff or integration. Include untracked files. Respect the user's delegation preferences.

### In-game QA deployment

- The maintainer tests in the installed WoW client. If the current request lacks a clear deployment target, ask which installed WoW client or clients to use before preparing a QA build or deployment. An explicitly named deployment target in the current request is sufficient. Verify each selected installation and its actual `Interface/AddOns` destination. If a target is missing, invalid, or in use for a conflicting test, ask the maintainer which valid client to use.
- Deploy the validated `CleanCopy` to the confirmed client's actual `Interface/AddOns` installation and verify the installed payload. Use `all` only when the maintainer requests it. This rule takes precedence over default clients in deployment examples or skills. A separate QA directory, staging-only copy, or ZIP-only QA handoff requires an explicit request.

## Releases

- For writing or reviewing player-facing notes, including wording-only reviews, load `bfl-feature` and follow its [changelog and release guide](.agents/skills/bfl-feature/references/changelog-release.md). No test/debug/recovery commands in public notes.
- A development version authorizes no release. Keep notes under `[DRAFT]` until authorized promotion. Generate changed release text explicitly with `python Utils/pre-commit-check.py --sync-changelog`. Checks must leave tracked files and the index unchanged.
- Never create/push release tags with raw Git. Use `tools/BFL-CreateReleaseTag.ps1 -Version X.Y.Z`; `-CandidateCommit <reviewed-full-SHA> -Push` only for explicitly requested publication. Full localization, translation-freshness and Lua locale-switching smoke must pass before a tag exists; never bypass/weaken these gates or move them to CI.
- Corrections retain the authorized version; tag replacement or a different version needs explicit authorization. Follow the release reference and `docs/DEPLOYMENT_TESTING.md#release-candidate-flow`, including integration and per-destination verification.

## Context efficiency

- Use Caveman Lite for concise technical updates in the user's language. Preserve exact commands, decisive errors and uncertainty. Write normal project prose in files and external messages.
- For feature design, fixes and reviews, select the [matching workflow](.agents/skills/bfl-feature/references/workflows.md) when Superpowers or Caveman is available. BFL rules own worktrees, validation, handoff and release authorization. Keep routine planning in chat.
- Start with specific symbols/scoped `rg` and bounded excerpts; expand to necessary callers/contracts. Avoid whole-file/log/locale/tool-catalog dumps when focused output suffices.
- Reuse current instructions/findings/checks; re-read after relevant edits, drift or lost context. Preserve unresolved risks across compaction. Load docs by task, not as a startup bundle.
- Batch independent reads/checks; summarize success and retain full failure diagnostics. Never truncate evidence needed for diagnosis.
- Small tasks need a short action/validation statement; broad work needs a concise plan. Create persistent Goals only on explicit request.
