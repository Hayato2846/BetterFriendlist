param(
    [ValidateSet('none', 'retail', 'ptr', 'xptr', 'beta', 'forever', 'classic_beta', 'classic', 'classic_ptr', 'classic_era', 'anniversary', 'all')]
    [string]$DeployClient = 'none',

    [string]$BaseRef = $env:BFL_REVIEW_BASE,
    [string]$ReferenceRoot = $env:BFL_REFERENCES_ROOT,
    [string]$ReportRoot,
    [switch]$SkipPackageCheck,
    [switch]$SkipPreCommitDelta,
    [switch]$SkipBranchTriage,
    [string]$PerformanceOutput,
    [string]$PerformanceBaselineRef,
    [switch]$Compact
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($PerformanceBaselineRef -and -not $PerformanceOutput) {
    throw '-PerformanceBaselineRef requires -PerformanceOutput.'
}
if ($PerformanceOutput) {
    $PerformanceOutput = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PerformanceOutput)
    if (Test-Path -LiteralPath $PerformanceOutput) { throw "Performance output already exists: $PerformanceOutput" }
}

$repoRootOutput = @(& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or $repoRootOutput.Count -eq 0) {
    throw 'This script must run inside the BetterFriendlist git repository.'
}

$repoRoot = ($repoRootOutput | Select-Object -First 1).Trim()
Set-Location -LiteralPath $repoRoot

function Invoke-BFLStep {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Script
    )

    if (-not $Compact) {
        Write-Host ''
        Write-Host "== $Name =="
        & $Script
        if ($LASTEXITCODE -ne 0) {
            throw "$Name failed with exit code $LASTEXITCODE."
        }
        return
    }

    $log.WriteLine("== $Name ==")
    $details = [Collections.Generic.List[string]]::new()
    $summary = [Collections.Generic.List[string]]::new()
    try {
        & $Script *>&1 | ForEach-Object {
            $line = [string]$_
            $log.WriteLine($line)
            $details.Add($line)
            if ($_ -is [Management.Automation.WarningRecord] -or
                $_ -is [Management.Automation.ErrorRecord] -or
                $line -match '^\s*(\[WARN(?:ING)?\]|\[FAIL\]|\[OK\] Smoke tests:|Checked locales:|New warnings:|Warnings:|Deployment receipt:)') {
                $summary.Add($line)
            }
        }
        if ($LASTEXITCODE -ne 0) {
            throw "$Name failed with exit code $LASTEXITCODE."
        }
    } catch {
        $log.WriteLine("[FAIL] $Name - $_")
        Write-Host "[FAIL] $Name"
        foreach ($line in $details) { Write-Host $line }
        throw
    }
    $log.WriteLine("[OK] $Name")
    Write-Host "[OK] $Name"
    foreach ($line in $summary) { Write-Host "  $line" }
}

Write-Host '# BetterFriendlist Ready For QA'
Write-Host "Repository: $repoRoot"
if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
    Write-Host "Base ref: $BaseRef"
}
Write-Host "Deploy client: $DeployClient"

# Diagnostic history only. A receipt can never replace a validation step.
function Save-BFLQAResult {
    param([string]$Status)
    if (-not $ReportRoot) { return }
    $priorExit = $LASTEXITCODE
    try {
        $folder = Join-Path $ReportRoot 'workflow\checks'
        [void][IO.Directory]::CreateDirectory($folder)
        $hash = [Security.Cryptography.SHA256]::Create()
        try {
            $id = [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($repoRoot))).Replace('-', '')
        } finally { $hash.Dispose() }
        $path = Join-Path $folder "$id.json"
        $temp = "$path.$([Guid]::NewGuid().ToString('N')).tmp"
        $record = [ordered]@{
            schemaVersion = 1
            operation = 'ReadyForQA'
            repository = $repoRoot
            branch = (& git branch --show-current)
            gitSha = (& git rev-parse HEAD)
            dirty = [bool](& git --no-optional-locks status --porcelain)
            timestampUtc = [DateTime]::UtcNow.ToString('o')
            status = $Status
            baseRef = $BaseRef
            deployClient = $DeployClient
            packageCheck = -not $SkipPackageCheck
            preCommitDelta = -not $SkipPreCommitDelta
            branchTriage = -not $SkipBranchTriage
            referenceRoot = $ReferenceRoot
            logPath = $logPath
        }
        [IO.File]::WriteAllText($temp, ($record | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($path)) {
            [IO.File]::Replace($temp, $path, "$temp.bak")
            [IO.File]::Delete("$temp.bak")
        } else { [IO.File]::Move($temp, $path) }
    } catch { Write-Warning "Could not record local QA history: $($_.Exception.Message)" }
    finally { $global:LASTEXITCODE = $priorExit }
}

if ($ReportRoot) {
    $ReportRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportRoot)
} else {
    $hub = Join-Path $HOME 'Documents\BFL'
    if ([IO.Path]::GetFullPath($repoRoot).StartsWith("$hub\", [StringComparison]::OrdinalIgnoreCase)) {
        $ReportRoot = $hub
    }
}
$logPath = $null
$log = $null
if ($Compact) {
    $directory = if ($ReportRoot) { Join-Path $ReportRoot 'workflow\qa-logs' } else { [IO.Path]::GetTempPath() }
    [void][IO.Directory]::CreateDirectory($directory)
    $logPath = Join-Path $directory "bfl-qa-$([guid]::NewGuid().ToString('N')).log"
    Write-Host "Full QA log: $logPath"
    $log = [IO.StreamWriter]::new($logPath, $false, [Text.UTF8Encoding]::new($false))
    $log.AutoFlush = $true
    $log.WriteLine("Repository: $repoRoot | Base: $BaseRef | Client: $DeployClient")
    foreach ($option in 'SkipBranchTriage', 'SkipPackageCheck', 'SkipPreCommitDelta') {
        if (Get-Variable -Name $option -ValueOnly) {
            Write-Host "[SKIP] $option"
            $log.WriteLine("[SKIP] $option")
        }
    }
}
$outcome = 'failed'
Save-BFLQAResult 'running'
try {
    Invoke-BFLStep 'Git status' {
        & git status --short --branch
    }

    if (-not $SkipBranchTriage) {
        Invoke-BFLStep 'Branch triage' {
            $triage = Join-Path $repoRoot 'tools\BFL-BranchTriage.ps1'
            if ($Compact) {
                # Render Format-Table records before the log converts them to strings.
                & $triage | Out-String -Stream -Width 4096
            } else {
                & $triage
            }
        }
    }

    if (-not $SkipPackageCheck) {
        Invoke-BFLStep 'Package check' {
            & (Join-Path $repoRoot 'tools\BFL-PackageCheck.ps1')
        }
    }

    if (-not $SkipPreCommitDelta) {
        Invoke-BFLStep 'Pre-commit warning delta' {
            & (Join-Path $repoRoot 'tools\BFL-PreCommitDelta.ps1')
        }
    }

    Invoke-BFLStep 'Review check' {
        $reviewScript = Join-Path $repoRoot 'tools\BFL-ReviewCheck.ps1'
        if (-not [string]::IsNullOrWhiteSpace($BaseRef) -and -not $BaseRef.StartsWith('-', [System.StringComparison]::Ordinal)) {
            & $reviewScript -BaseRef $BaseRef -SkipPackageCheck -SmokeMode Full -ReferenceRoot $ReferenceRoot
        } else {
            & $reviewScript -SkipPackageCheck -SmokeMode Full -ReferenceRoot $ReferenceRoot
        }
    }

    if ($PerformanceOutput) {
        Invoke-BFLStep 'Offline performance' {
            $benchmarkArgs = @('tools/bfl_performance.py', 'run', '--output', $PerformanceOutput)
            if ($PerformanceBaselineRef) { $benchmarkArgs += @('--baseline-ref', $PerformanceBaselineRef) }
            & python @benchmarkArgs
        }
    }

    if ($DeployClient -ne 'none') {
        Invoke-BFLStep "Deploy $DeployClient" {
            & (Join-Path $repoRoot 'tools\BFL-Deploy.ps1') -Mode CleanCopy -Client $DeployClient -Source $repoRoot
        }
    }

    $outcome = 'passed'
} finally {
    if ($log) { $log.Dispose() }
    Save-BFLQAResult $outcome
}
Write-Host ''
Write-Host '[OK] Ready-for-QA flow completed.'
