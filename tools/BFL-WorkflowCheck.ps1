# Read-only check of the local fallback skills against this checkout.
[CmdletBinding()]
param(
    [string]$SkillsRoot = (Join-Path $HOME '.codex/skills'),
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent $PSScriptRoot
$SkillsRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SkillsRoot)
$copies = [ordered]@{
    'tools/BFL-Context.ps1' = 'betterfriendlist/scripts/BFL-Context.ps1'
    'tools/bfl_context.py' = 'betterfriendlist/scripts/bfl_context.py'
    'tools/BFL-StartDevelopment.ps1' = 'betterfriendlist/scripts/BFL-StartDevelopment.ps1'
    'tools/bfl_start.py' = 'betterfriendlist/scripts/bfl_start.py'
    'tools/BFL-FocusedTests.ps1' = 'betterfriendlist/scripts/BFL-FocusedTests.ps1'
    'tools/bfl_qa.py' = 'betterfriendlist/scripts/bfl_qa.py'
    '.agents/skills/bfl-feature/references/development.md' = 'betterfriendlist/references/development.md'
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

$checks = foreach ($item in $copies.GetEnumerator()) {
    $source = Join-Path $repository $item.Key
    $installed = Join-Path $SkillsRoot $item.Value
    $expected = Get-BFLTextHash $source
    $actual = Get-BFLTextHash $installed
    $status = if (-not $expected) { 'missing-source' } elseif (-not $actual) { 'missing-skill' }
              elseif ($expected -ne $actual) { 'different' } else { 'ok' }
    [pscustomobject]@{ source = $source; installed = $installed; status = $status }
}
$failed = @($checks | Where-Object { $_.status -ne 'ok' })
if ($Json) {
    [pscustomobject]@{ checked = $checks.Count; failed = $failed.Count; files = $checks } | ConvertTo-Json -Depth 4
} else {
    $failed | ForEach-Object { Write-Output "$($_.status)  $($_.source) -> $($_.installed)" }
    Write-Output "$($checks.Count) skill files checked, $($failed.Count) discrepancies."
}
if ($failed.Count) { exit 1 }
exit 0
