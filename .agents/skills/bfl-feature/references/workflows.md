# BetterFriendlist workflows

For design, diagnosis, implementation and review, use the first matching method for that activity. Reuse existing findings. If a plugin is unavailable, follow the same BFL steps directly. The active checkout's `AGENTS.md` determines the required checks and permissions.

| Situation | Method |
| --- | --- |
| Product behavior or UX is undecided | Use `superpowers:brainstorming` to compare concrete choices. Before recommending one, check how it works on Retail, Forever and each supported Classic flavor. Ask about decisions affecting scope or behavior. Use a short chat plan by default. Write a design or implementation plan only on request. |
| Root cause is unclear or a test is intermittent | Use `superpowers:systematic-debugging`. Trace the client, build, input and owning code. Check changed native contracts in the relevant local WoW sources. Use `caveman:investigate-first` as a fallback. |
| A reproducible bug needs regression coverage | Use `superpowers:test-driven-development` for the entire fix with an existing smoke or fixture. Confirm the failure on the old behavior and success after the fix. For live-only behavior give the maintainer precise steps. |
| Cause is known or the requested feature is small | Use `caveman:surgical-patch` for a narrow fix or `caveman:lean-build` for a small feature. Cover the full affected path and supported clients. |
| A focused review or incoming feedback | Use `caveman:caveman-review` for findings with location, impact and correction. For disputed feedback use `superpowers:receiving-code-review` to check the claim against the code and evidence. |

Use Caveman Lite for concise technical updates in the user's language. Keep project files, translations and external messages in their normal style. Use the existing `bfl-feature` handoff once. A plugin's stop condition applies after all required BFL steps, including the draft and test deployment when applicable. Retain full diagnostics and distinguish simulator results from live tests. Keep document compression, plugin setup, commits and publication within the user's explicit scope.

Prefer scoped Git and `rg` queries. If RTK is available, reserve filtered output for broad exploration. Use unfiltered source, diffs and command output for completeness checks, QA, localization, deployment and release evidence. An active RTK hook supports `rtk bypass <command>`.

## Independent review

For cross-module features, protected actions, migrations, deployment or release tooling and release candidates, use `superpowers:requesting-code-review` if available. Request a fresh-context, read-only reviewer. Give the reviewer the checkout, base, current changes including untracked paths, acceptance criteria and check results. Reuse an independent review covering the same scope and state. If delegation is unavailable or declined, perform a local review and identify the gap.

Focus on risks the change touches. Trace callers across Retail, Forever and Classic, protected actions, secret values, event frequency and storage migrations as applicable. For tooling, check failure propagation, stale results, affected packages and worktree isolation. Request file and line, impact and reproduction for each finding. Verify each claim, address confirmed issues and repeat affected checks. Report unresolved findings and outstanding live checks.
