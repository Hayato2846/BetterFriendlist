# Compatibility entry point. Keep selection and all update logic in one place.
param(
    [string]$Root,
    [switch]$Both,
    [switch]$AllConfigured,
    [string]$RepoUrl = 'https://github.com/BigWigsMods/WoWUI.git',
    [string]$LiveRoot, [string]$PtrRoot, [string]$Ptr2Root, [string]$ForeverRoot, [string]$ForeverPtrRoot,
    [string]$ClassicAnniversaryRoot, [string]$ClassicPtrRoot, [string]$ClassicEraRoot, [string]$ClassicRoot,
    [switch]$AllClassic, [switch]$ClassicOnly,
    [string]$ReferenceRoot, [string]$Repo, [switch]$Json,
    [switch]$ForceRefresh, [switch]$StatusOnly, [int]$MaxAgeHours = 72
)
$ErrorActionPreference = 'Stop'
if ($args.Count) { throw "Unknown arguments: $args" }
if ($RepoUrl.TrimEnd('/') -notin @('https://github.com/BigWigsMods/WoWUI.git', 'https://github.com/BigWigsMods/WoWUI')) {
    throw 'Only the configured BigWigsMods remote is supported.'
}
$mainline = @('live', 'ptr', 'ptr2', 'forever', 'forever-ptr')
$classic = @('classic_anniversary', 'classic_ptr', 'classic_era', 'classic')
$roots = @{
    live = $LiveRoot; ptr = $PtrRoot; ptr2 = $Ptr2Root; forever = $ForeverRoot
    'forever-ptr' = $ForeverPtrRoot
    classic_anniversary = $ClassicAnniversaryRoot; classic_ptr = $ClassicPtrRoot
    classic_era = $ClassicEraRoot; classic = $ClassicRoot
}
$selected = if ($AllConfigured) { $mainline + $classic }
    elseif ($AllClassic) { $classic }
    elseif ($Both) { $mainline }
    elseif ($Root) {
        $key = (Split-Path -Leaf $Root) -replace '^wow-ui-source-', ''
        if (-not $roots.ContainsKey($key)) { throw "Expected a configured wow-ui-source-<branch> path: $Root" }
        $roots[$key] = $Root
        $key
    } elseif ($ClassicOnly) { 'classic' } else { 'live' }
if ($ClassicOnly -and @($selected | Where-Object { $_ -notin $classic }).Count) { throw 'Expected a Classic source.' }
$options = @{
    Action = if ($StatusOnly) { 'Status' } else { 'Update' }
    Branch = $selected
    ForceRefresh = $ForceRefresh
    Json = $Json
    MaxAgeHours = $MaxAgeHours
    RootOverride = @(foreach ($name in $selected) { if ($roots[$name]) { "$name=$($roots[$name])" } })
}
if ($ReferenceRoot) { $options.ReferenceRoot = $ReferenceRoot }
if ($Repo) { $options.Repo = $Repo }
& "$PSScriptRoot\BFL-WowUI.ps1" @options
exit $LASTEXITCODE
