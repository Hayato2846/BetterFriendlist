# BetterFriendlist pre-commit hook

Run these commands from the checkout you intend to use. The first command checks the effective hook and exits nonzero when it is missing. The second explicitly selects this checkout's versioned hooks.

~~~powershell
./tools/BFL-GitHooks.ps1
./tools/BFL-GitHooks.ps1 -Install
~~~

Installation requires Git's existing worktree configuration extension. The helper leaves shared configuration and hook files untouched. It refuses to replace a custom hooks directory. Selecting this directory overrides the shared pre-commit hook for this checkout, so use it only on branches containing these tools. To return to the inherited setting, verify the current setting with the helper and run `git config --worktree --unset core.hooksPath` in that checkout.

The hook runs `python Utils/pre-commit-check.py --staged` from the active Git checkout. It reads the exact index selected by Git, including a temporary index for a partial commit. Use `python Utils/pre-commit-check.py` to check working files. Both commands leave the working tree and index untouched.

After editing release notes, run `python Utils/pre-commit-check.py --sync-changelog`. This explicitly trims history in `CHANGELOG.md` to the ten most recent stable versions, retaining newer drafts and prereleases. It refreshes `Modules/Changelog.lua` and `BetterFriendlist_Settings/Modules/ReleaseNotes.lua` in the working tree. Review the diff and stage only matching changes. Run the staged check before committing, especially when another task also edited the changelog.

`tools/BFL-PreCommitDelta.ps1` checks working files against the warning baseline. Schema 2 uses the rule, relative path, source context and occurrence number. The line number is for locating a warning. Review changes in context before intentionally updating the baseline with `-UpdateBaseline`. Checker failures prevent the update.
