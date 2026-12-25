# Native source lookup

Run the helper from the active checkout in PowerShell 7 with Git, Python 3.10+ and ripgrep. It uses the hub's `references/bigwigs` directory or -ReferenceRoot / BFL_REFERENCES_ROOT. Queries are local. Each includes the selected source status, so a separate preflight is usually redundant.

```powershell
./tools/BFL-WowUI.ps1 -Action Status
./tools/BFL-WowUI.ps1 -Action API -Symbol C_BattleNet.GetFriendAccountInfo -Branch forever
./tools/BFL-WowUI.ps1 -Action Compare -Symbol FRIENDLIST_UPDATE -Limit 2
./tools/BFL-WowUI.ps1 -Action Usage -Symbol FriendsFrame_GetInviteRestriction -Branch live,forever
./tools/BFL-WowUI.ps1 -Action Impact -Branch forever -From 4cd0ab752a77164f654ccbca9d0c1fe8dafceebe -Json
```

API and Usage default to live. Compare and Status cover all nine sources including `forever-ptr` by default. Select the affected branches. Verify returned locations against active TOCs, XML and native callers, especially Forever's Camelot-specific loads. A text match is a candidate. Missing generated documentation cannot establish absence. Recheck actual addon restrictions separately.

Use the affected WoW skills for authorized refreshes only. Update compares changed sources against each previous HEAD. Impact can repeat a comparison offline for one earlier commit. The static inventory includes BFL and companion code and may miss indirect references or include inactive code. Review removals, permission changes and new social capabilities. Keep CI pins and local moving sources separate.

When reviewing a source update, resolve the stable BetterFriendlist commit and identify the active worktree using [development start](development.md). Run `./tools/BFL-WowUI.ps1 -Action Impact -Branch $branch -From $previousHead -Repo $activeCheckout -PublishedCommit $releaseCommit -Json`. Results label usage in the published tree with `release:` and current files including local edits with `checkout:`. If a baseline cannot be verified, identify the available scope explicitly.

The installed WoW skills use copies of tools/BFL-WowUI.ps1, tools/bfl_wow_ui.py and tools/bfl_wow_source.py under wow-ui-retail/scripts for older checkouts and automation. Keep all three files together when updating that installation. Use `./tools/BFL-WorkflowCheck.ps1` to detect missing or divergent copies. Run `python -m unittest discover -s tools/tests -p test_bigwigs_sources.py` for offline regression tests.
