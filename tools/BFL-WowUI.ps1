# Only Update fetches. RetryImpact records local results for pending comparisons.
[CmdletBinding()]
param(
    [ValidateSet('Status', 'API', 'Compare', 'Usage', 'Impact', 'RetryImpact', 'Update')]
    [string]$Action = 'Status',
    [string]$Symbol,
    [string[]]$Branch,
    [string]$ReferenceRoot = $env:BFL_REFERENCES_ROOT,
    [string]$Repo,
    [string]$PublishedCommit,
    [string]$From,
    [switch]$Json,
    [switch]$ForceRefresh,
    [ValidateRange(1, 8760)][int]$MaxAgeHours = 72,
    [ValidateRange(1, 200)][int]$Limit = 5,
    [string[]]$RootOverride
)

$ErrorActionPreference = 'Stop'
if ($Action -eq 'RetryImpact' -and (-not $Repo -or -not $PublishedCommit)) {
    throw 'RetryImpact needs -Repo for the active checkout and a verified -PublishedCommit.'
}
if (-not $Repo) {
    $parent = Split-Path -Parent $PSScriptRoot
    $Repo = if (Test-Path -LiteralPath (Join-Path $parent 'BetterFriendlist.toc')) {
        $parent
    } elseif (Test-Path -LiteralPath '.\BetterFriendlist.toc') {
        (Get-Location).Path
    } else {
        Join-Path $env:USERPROFILE 'Documents\BFL\repos\BetterFriendlist'
    }
}
$cli = @((Join-Path $PSScriptRoot 'bfl_wow_ui.py'), $Action, '--repo', $Repo,
         '--max-age-hours', $MaxAgeHours, '--limit', $Limit)
if ($Symbol) { $cli += @('--symbol', $Symbol) }
if ($From) { $cli += @('--from', $From) }
if ($PublishedCommit) { $cli += @('--published-commit', $PublishedCommit) }
if ($ReferenceRoot) { $cli += @('--references', $ReferenceRoot) }
foreach ($name in $Branch) { $cli += @('--branch', $name) }
foreach ($entry in $RootOverride) { $cli += @('--root', $entry) }
if ($Json) { $cli += '--json' }
if ($ForceRefresh) { $cli += '--force-refresh' }
& python -B @cli
exit $LASTEXITCODE
