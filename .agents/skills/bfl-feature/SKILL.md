---
name: bfl-feature
description: Use when designing BetterFriendlist features, starting or coordinating development, implementing or handing off fixes and features, writing or reviewing changelogs, or preparing deployments and releases.
---

# BFL Feature

Follow the active checkout's `AGENTS.md` for workspace, authorization, localization, cross-flavor, validation, and release gates. Do not duplicate its checklist or reload it if already in context.

For features and fixes, apply [client coverage](../../../AGENTS.md#client-coverage) before choosing an approach. In the proposal or short plan, describe what players can see or do on Retail, Forever and the supported Classic flavors and how to check it. For Battle.net features, consider the friend's game separately from the local client. A Retail player can have a Forever friend.

Resolve routine choices from the code and session. Apply the [workflow selection](references/workflows.md) from the agent guide once per relevant phase. Ask only for missing information that changes the result.

Load `betterfriendlist` for runtime design and implementation and `bfl-settings` for the unified Settings or editors matching its behavior. Select other companions by the affected surface.

## Conditional procedures

Read the matching reference before performing its work; skip unrelated references.

| Task | Required reference |
| --- | --- |
| Start a new change, select a development version, coordinate work or resume a handoff | [Development start](references/development.md) |
| A design or change depends on a native API, event or template | Affected WoW source skills and [local lookup](references/wow-ui.md) |
| Create/attach/name a worktree or resolve its setup | [Worktree setup](references/worktree.md) |
| Investigate a performance regression, change loading or cache lifetimes, or compare builds for memory or responsiveness | [Memory and performance](references/performance.md) |
| Change visual layout, templates, textures, fonts, colors, scrolling, strata, skins/themes | [Visual UI](references/visual-ui.md) and the relevant `docs/BFL_UI_CONVENTIONS.md` sections, before editing |
| Change BFL settings windows/editors, including the unified Settings and Friend Tag Editor | [Settings window principles](references/settings-windows.md), in addition to the visual procedure |
| Write or review public changelogs and release notes, promote a version, tag/publish/correct a release | [Changelog and release](references/changelog-release.md) |
| Deploy runtime implementation/fixes for QA, install a release ZIP, or test SavedVariables migrations | [Deployment](references/deployment.md) |

For approved user-visible implementations, update `CHANGELOG.md` under `[DRAFT]` using the changelog reference. Keep runtime code and user-visible behavior changes within the authorized scope. After editing the draft, run `python Utils/pre-commit-check.py --sync-changelog` and review the generated changes before validation.

## Validation and handoff

For behavior-preserving refactors, read the current owner and its callers. Prefer clear names and fewer places to maintain the same contract. Check outputs, callback order, and load boundaries. For changed hot paths or initialization, compare the affected scenario before and after under the same conditions. Use the existing tests and benchmarks for the final state.

Apply the `AGENTS.md` validation matrix to the final change. For iteration use `tools/BFL-FocusedTests.ps1 -BaseRef <base> -List` to see the selected smoke tests, then omit `-List` to run them. Reuse requires matching inputs. Always run required full QA and release gates. Inspect failures and fix causes.

For user-requested runtime implementations/fixes, prepare a fresh `CleanCopy` for testing before handoff using the deployment reference, unless the user opts out or deployment is blocked. No deployment for documentation or read-only review alone.

Check the result against the planned client behavior. For shared paths, say what was verified for Forever. Finish concisely with changed behavior, validation results, remaining live-test gaps or blockers, and the worktree/branch when needed for the next action. Never present simulator/mocks as proof of live taint safety.
