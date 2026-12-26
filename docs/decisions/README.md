# BetterFriendlist decisions

Keep one entry per enduring choice. Include date, scope, decision, reason, alternatives already investigated, evidence and when to revisit. Link to active implementation or tests. Leave short-lived task state in local workflow handoffs.

For Discord release corrections see [announcement recovery](discord-release.md).

## 2026-12-26 · Native player links and whisper

Retain Blizzard's player-link route for right-click menus and Whisper on every supported
client, including combat. Redirecting through an addon menu changes the player interaction
and can affect protected calls. Do not introduce such a fallback without explicit maintainer
approval. Revisit when the native contracts change and run the [manual scenarios](../DEPLOYMENT_TESTING.md#native-friend-menu)
with the maintainer. Record the client build and lockdown state.

## 2026-12-15 · Development versions

**Decision.** Choose the intended target before editing a new addon feature or fix. Align owned TOCs in its attached worktree and keep the changelog under [DRAFT]. Only designated release work promotes that heading. A release tag or publication still requires its own authorization.

**Reason.** Testers need the intended build number as soon as a testable copy exists. The main branch can lag behind a published hotfix. A verified release tag and commit anchor the default base. Check reviewed descendants and existing targets before starting a parallel branch.

**Evidence.** See [development start](../../.agents/skills/bfl-feature/references/development.md) and [fixture tests](../../tools/tests/test_bfl_start.py). Revisit when the release branching model or the companion layout changes.

## 2026-12-15 · Test evidence

**Decision.** Use focused smoke results during iteration only for the same verified inputs. Full QA and release checks always evaluate the current candidate. Local deployment records identify the actual target payload. Keep them outside addon and release folders.

**Reason.** Concurrent work often shares a commit with different local content. A branch, commit or version alone cannot identify the files tested. The pinned CI references remain separate from moving local Blizzard checkouts.

**Evidence.** See [validation and deployment](../DEPLOYMENT_TESTING.md). Revisit when check inputs, package structure or test environments change.
