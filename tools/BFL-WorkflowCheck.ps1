# Read-only check of the local fallback skills against this checkout.
[CmdletBinding()]
param(
    [string]$SkillsRoot = (Join-Path $HOME '.codex/skills'),
    [switch]$RepositoryOnly,
    [switch]$IncludeCompanions,
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent $PSScriptRoot
$SkillsRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SkillsRoot)
$copies = [ordered]@{
    # Keep old checkouts' installed entrypoints intact during parallel development.
    'tools/BFL-Context.ps1' = 'betterfriendlist/scripts/v2/BFL-Context.ps1'
    'tools/bfl_context.py' = 'betterfriendlist/scripts/v2/bfl_context.py'
    'tools/BFL-StartDevelopment.ps1' = 'betterfriendlist/scripts/v2/BFL-StartDevelopment.ps1'
    'tools/bfl_start.py' = 'betterfriendlist/scripts/v2/bfl_start.py'
    'tools/BFL-FocusedTests.ps1' = 'betterfriendlist/scripts/v2/BFL-FocusedTests.ps1'
    'tools/bfl_qa.py' = 'betterfriendlist/scripts/v2/bfl_qa.py'
    '.agents/skills/bfl-feature/references/development.md' = 'betterfriendlist/references/development-v2.md'
    '.agents/skills/bfl-feature/references/workflows.md' = 'betterfriendlist/references/workflows.md'
    'tools/BFL-WowUI.ps1' = 'wow-ui-retail/scripts/BFL-WowUI.ps1'
    'tools/bfl_wow_ui.py' = 'wow-ui-retail/scripts/bfl_wow_ui.py'
    'tools/bfl_wow_source.py' = 'wow-ui-retail/scripts/bfl_wow_source.py'
}

function Get-BFLTextHash([string]$Path) {
    if (-not [IO.File]::Exists($Path)) { return $null }
    $content = [IO.File]::ReadAllText($Path).Replace("`r`n", "`n")
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($content))).Replace('-', '')
    } finally { $hash.Dispose() }
}

if ($RepositoryOnly -and $IncludeCompanions) { throw 'Choose repository-only or installed companion checks.' }
$guideArgs = @('-B', '-X', 'utf8', "$PSScriptRoot/bfl_guidance.py")
if ($IncludeCompanions) { $guideArgs += @('--skills', $SkillsRoot) }
$report = & python @guideArgs
if ($LASTEXITCODE -ne 0) { throw 'Unable to inspect workflow guidance.' }
$problems = @(($report | ConvertFrom-Json).problems)
if ($RepositoryOnly) { $copies.Clear() }
$checks = @(foreach ($item in $copies.GetEnumerator()) {
    $source = Join-Path $repository $item.Key
    $installed = Join-Path $SkillsRoot $item.Value
    $expected = Get-BFLTextHash $source
    $actual = Get-BFLTextHash $installed
    $status = if (-not $expected) { 'missing-source' } elseif (-not $actual) { 'missing-skill' }
              elseif ($expected -ne $actual) { 'different' } else { 'ok' }
    [pscustomobject]@{ source = $source; installed = $installed; status = $status }
})
$failed = @($checks | Where-Object { $_.status -ne 'ok' })
if ($Json) {
    [pscustomobject]@{ checked = $checks.Count; failed = $failed.Count + $problems.Count; files = $checks; guidanceErrors = $problems } | ConvertTo-Json -Depth 4
} else {
    foreach ($problem in $problems) { Write-Output $problem }
    $failed | ForEach-Object { Write-Output "$($_.status)  $($_.source) -> $($_.installed)" }
    Write-Output "$($checks.Count) skill copies checked, $($failed.Count) discrepancies, $($problems.Count) guidance errors."
}
if ($failed.Count -or $problems.Count) { exit 1 }
exit 0
