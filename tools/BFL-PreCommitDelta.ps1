param(
    [string]$BaselinePath,
    [switch]$UpdateBaseline
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Read-BFLWarnings {
    param([Parameter(Mandatory = $true)][string]$Json)

    $report = $Json | ConvertFrom-Json
    if (!$report.PSObject.Properties['schemaVersion'] -or $report.schemaVersion -ne 2) {
        throw 'Expected warning schema 2 with relative paths and code context. Review legacy entries before migration.'
    }
    $unique = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($row in $report.warnings) {
        if (!$row.Signature.StartsWith("$($row.Type)|$($row.Path)|", [StringComparison]::Ordinal) -or
            $row.Signature -cnotmatch '\|[0-9a-f]{64}\|[1-9]\d*$' -or
            !$unique.Add($row.Signature)) {
            throw "Malformed or duplicate warning signature: $($row.Signature)"
        }
    }
    if ($unique.Count -ne $report.warningCount) { throw 'Incorrect warning count.' }
    return $report.warnings
}

$repoRootOutput = @(& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or $repoRootOutput.Count -eq 0) {
    throw 'This script must run inside the BetterFriendlist git repository.'
}

$repoRoot = ($repoRootOutput | Select-Object -First 1).Trim()
Set-Location -LiteralPath $repoRoot

if ([string]::IsNullOrWhiteSpace($BaselinePath)) {
    $BaselinePath = Join-Path $repoRoot 'tools\BFL-PreCommitWarningsBaseline.json'
} else {
    $BaselinePath = [System.IO.Path]::GetFullPath($BaselinePath)
}

Write-Host '[BFL] Pre-commit warning delta'
$output = @(& python (Join-Path $repoRoot 'Utils\pre-commit-check.py') --warnings-json 2>&1)
$exitCode = $LASTEXITCODE
if ($exitCode -ne 0) {
    $output | ForEach-Object { Write-Host $_ }
    exit $exitCode
}
$warnings = @(Read-BFLWarnings -Json ($output -join [Environment]::NewLine))

if ($UpdateBaseline) {
    $baseline = [ordered]@{
        schemaVersion = 2
        generatedAt = (Get-Date).ToString('o')
        source = 'Utils/pre-commit-check.py'
        warningCount = $warnings.Count
        warnings = $warnings
    }
    $baseline | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $BaselinePath -Encoding UTF8
    Write-Host "Updated baseline: $BaselinePath"
    Write-Host "Baseline warnings: $($warnings.Count)"
    exit 0
}

$baselineWarnings = @(Read-BFLWarnings -Json (Get-Content -Raw -LiteralPath $BaselinePath))
$baselineSignatures = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($warning in $baselineWarnings) {
    [void]$baselineSignatures.Add([string]$warning.Signature)
}

$currentSignatures = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($warning in $warnings) {
    [void]$currentSignatures.Add([string]$warning.Signature)
}

$newWarnings = @($warnings | Where-Object { -not $baselineSignatures.Contains([string]$_.Signature) })
$resolvedWarnings = @($baselineWarnings | Where-Object { -not $currentSignatures.Contains([string]$_.Signature) })

Write-Host "Baseline warnings: $($baselineWarnings.Count)"
Write-Host "Current warnings:  $($warnings.Count)"
Write-Host "New warnings:      $($newWarnings.Count)"
Write-Host "Resolved warnings: $($resolvedWarnings.Count)"

if ($newWarnings.Count -gt 0) {
    Write-Host ''
    Write-Host '[BFL] New warning signatures'
    foreach ($warning in $newWarnings) {
        Write-Host ("- {0} {1}:{2}" -f $warning.Type, $warning.Path, $warning.Line)
    }
}

if ($resolvedWarnings.Count -gt 0) {
    Write-Host ''
    Write-Host '[BFL] Resolved baseline signatures'
    foreach ($warning in ($resolvedWarnings | Select-Object -First 20)) {
        Write-Host ("- {0} {1}:{2}" -f $warning.Type, $warning.Path, $warning.Line)
    }
    if ($resolvedWarnings.Count -gt 20) {
        Write-Host "- ...and $($resolvedWarnings.Count - 20) more"
    }
}

if ($newWarnings.Count -gt 0) {
    exit 1
}

exit 0
