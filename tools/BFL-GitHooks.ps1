<#
.SYNOPSIS
Check the versioned BetterFriendlist pre-commit hook in this checkout.
.DESCRIPTION
Use -Install to select tools/hooks for this worktree only. Never enable the
shared Git extension or overwrite a custom hooks directory on the user's behalf.
#>
param([switch]$Install)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = & git rev-parse --show-toplevel
if ($LASTEXITCODE -ne 0 -or (Resolve-Path -LiteralPath $root).Path -ne (Split-Path -Parent $PSScriptRoot)) {
    throw 'Run this helper from its own BetterFriendlist checkout.'
}
$enabled = & git config --local --type=bool --get extensions.worktreeConfig
if ($LASTEXITCODE -ne 0 -or $enabled -ne 'true') {
    throw 'This checkout requires extensions.worktreeConfig=true. No shared configuration changed.'
}
$hooks = 'tools/hooks'
$hook = Join-Path $root "$hooks/pre-commit"
if (!(Test-Path -LiteralPath (Join-Path $root 'Utils/pre-commit-check.py') -PathType Leaf) -or
    !(Test-Path -LiteralPath $hook -PathType Leaf) -or
    !(Get-Content -Raw -LiteralPath $hook).StartsWith("#!/bin/sh" + [char]10)) {
    throw 'Missing BetterFriendlist checker or invalid pre-commit hook. Check LF line endings.'
}
if (!$IsWindows) {
    & test -x $hook
    if ($LASTEXITCODE -ne 0) { throw 'The pre-commit hook needs executable file mode.' }
}
if ($Install) {
    $current = & git config --get core.hooksPath
    if ($LASTEXITCODE -gt 1 -or ($LASTEXITCODE -eq 0 -and $current -cne $hooks)) {
        throw "Refusing to replace an existing core.hooksPath setting ($current)."
    }
    $active = & git rev-parse --path-format=absolute --git-path hooks
    if ($LASTEXITCODE -ne 0) { throw 'Could not resolve current hooks.' }
    if (!$current -and (Test-Path -LiteralPath $active)) {
        $other = Get-ChildItem -LiteralPath $active -File |
            Where-Object { $_.Name -ne 'pre-commit' -and $_.Extension -ne '.sample' }
        if ($other) { throw "Selecting $hooks would also disable hooks in $active. Review them first." }
    }
    & git config --worktree core.hooksPath $hooks
    if ($LASTEXITCODE -ne 0) { throw 'Failed to set the worktree hooks path.' }
}
$selected = & git config --worktree --get core.hooksPath
if ($LASTEXITCODE -ne 0 -or $selected -cne $hooks) {
    throw 'Worktree hook is not configured. Run tools/BFL-GitHooks.ps1 -Install to opt in.'
}
$actual = & git rev-parse --path-format=absolute --git-path hooks/pre-commit
if ($LASTEXITCODE -ne 0 -or (Resolve-Path -LiteralPath $actual).Path -ne (Resolve-Path -LiteralPath $hook).Path) {
    throw "Git is using a different pre-commit hook in $root."
}
Write-Host "[OK] Worktree pre-commit hook $actual"
