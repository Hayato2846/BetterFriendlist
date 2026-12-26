<#
.SYNOPSIS
Plan a BetterFriendlist development worktree without writing anything by default.
.DESCRIPTION
Supply verified -PublishedVersion and full -PublishedCommit before writing.
Beta continues a beta series. Stable selects its final version. Pass -BetaCommit
for an existing beta series. A blocked plan returns nonzero and includes conflicts.
Worktrees default to <Root>\worktrees\BetterFriendlist. Use -WorktreeRoot to override.
-Create creates an isolated checkout. Add -Reuse to accept an exact existing match.
After chat attachment, use -Initialize -Repo <target> with the same version inputs.
For an explicit -BaseRef, pass the full baseCommit from the reviewed plan when initializing.
No network, publication, commits, workspace edits or deployment.
#>
[CmdletBinding(DefaultParameterSetName = 'Plan')]
param(
    [string]$Repo = (Get-Location).Path,
    [string]$Root,
    [string]$WorktreeRoot,
    [Alias('Type')][ValidateSet('Patch', 'Minor', 'Hotfix', 'Beta', 'Stable')][string]$Kind = 'Patch',
    [string]$BetaCommit,
    [string]$Version,
    [ValidateRange(1, 2147483647)][int]$Issue,
    [string]$BaseRef,
    [string]$PublishedVersion,
    [string]$PublishedCommit,
    [Parameter(ParameterSetName = 'Create')][switch]$Create,
    [Parameter(ParameterSetName = 'Create')][switch]$Reuse,
    [Parameter(ParameterSetName = 'Initialize')][switch]$Initialize,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Join-Path $HOME 'Documents\BFL' }
if (-not $WorktreeRoot) { $WorktreeRoot = Join-Path $Root 'worktrees\BetterFriendlist' }
$arguments = @('--repo', $Repo, '--root', $Root, '--worktree-root', $WorktreeRoot, '--kind', $Kind)
if ($Version) { $arguments += "--version=$Version" }
if ($Issue) { $arguments += "--issue=$Issue" }
if ($BaseRef) { $arguments += "--base-ref=$BaseRef" }
if ($PublishedVersion) { $arguments += "--published-version=$PublishedVersion" }
if ($PublishedCommit) { $arguments += "--published-commit=$PublishedCommit" }
if ($BetaCommit) { $arguments += "--beta-commit=$BetaCommit" }
if ($Create) { $arguments += '--create' }
if ($Reuse) { $arguments += '--reuse' }
if ($Initialize) { $arguments += '--initialize' }
if ($Json) { $arguments += '--json' }

& python -B -X utf8 (Join-Path $PSScriptRoot 'bfl_start.py') @arguments
exit $LASTEXITCODE
