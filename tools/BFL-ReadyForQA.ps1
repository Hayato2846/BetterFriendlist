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
    [switch]$Compact,
    [hashtable]$ReleaseEvidence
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

    $timer = [Diagnostics.Stopwatch]::StartNew()
    $step = [ordered]@{ name = $Name; status = 'failed'; seconds = $null }
    $details = [Collections.Generic.List[string]]::new()
    $summary = [Collections.Generic.List[string]]::new()
    try {
        if ($Compact) {
            $log.WriteLine("== $Name ==")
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
        } else {
            Write-Host ''
            Write-Host "== $Name =="
            & $Script
        }
        if ($LASTEXITCODE -ne 0) {
            throw "$Name failed with exit code $LASTEXITCODE."
        }
        $step.status = 'passed'
    } catch {
        if ($log) {
            $log.WriteLine("[FAIL] $Name - $_")
            Write-Host "[FAIL] $Name"
            foreach ($line in $details) { Write-Host $line }
        }
        throw
    } finally {
        $step.seconds = [Math]::Round($timer.Elapsed.TotalSeconds, 3)
        $record.steps.Add($step)
        if ($log) { $log.WriteLine("[$($step.status)] $Name ($($step.seconds)s)") }
    }
    Write-Host "[OK] $Name ($($step.seconds)s)"
    foreach ($line in $summary) { Write-Host "  $line" }
}

$runId = [guid]::NewGuid().ToString('N')
Write-Host '# BetterFriendlist Ready For QA'
Write-Host "QA run: $runId"
Write-Host "Repository: $repoRoot"
if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
    Write-Host "Base ref: $BaseRef"
}
Write-Host "Deploy client: $DeployClient"

# Diagnostic history only. A receipt can never replace a validation step.
function Save-BFLQAResult {
    param([string]$Status)
    $record.status = $Status
    $record.timestampUtc = [DateTime]::UtcNow.ToString('o')
    try {
        [void][IO.Directory]::CreateDirectory((Join-Path $folder 'runs'))
        $temp = Join-Path $folder "runs/$runId.tmp"
        $json = ConvertTo-Json -InputObject $record -Depth 10
        [IO.File]::WriteAllText($temp, $json, [Text.UTF8Encoding]::new($false))
        if ($Status -ne 'running') {
            # Keep each completed attempt even after the per-worktree pointer moves.
            [IO.File]::Copy($temp, (Join-Path $folder "runs/$runId.json"))
        }
        [IO.File]::Move($temp, $latest, $true)
    } catch {
        $message = "Could not record local QA history: $($_.Exception.Message)"
        if ($Status -ne 'failed') { throw $message }
        Write-Warning $message
    }
}

function Get-BFLQAInputs {
    $data = & python @inputArgs
    if ($LASTEXITCODE -ne 0) { throw 'Failed to capture QA inputs.' }
    return ($data | ConvertFrom-Json -AsHashtable)
}

function Assert-BFLQAInputs {
    $current = Get-BFLQAInputs
    $record.observedInputFingerprint = $current.inputFingerprint
    $record.inputsChanged = $current.inputFingerprint -ne $record.inputFingerprint
    if ($record.inputsChanged) {
        $record.observedInputs = $current.inputs
        throw "QA inputs changed during run $runId. Check the working tree, index, base and WoW references, then rerun QA."
    }
}

if ($ReportRoot) {
    $ReportRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportRoot)
} else {
    $hub = Join-Path $HOME 'Documents\BFL'
    if ([IO.Path]::GetFullPath($repoRoot).StartsWith("$hub\", [StringComparison]::OrdinalIgnoreCase)) {
        $ReportRoot = $hub
    } else {
        $ReportRoot = Join-Path ([IO.Path]::GetTempPath()) 'BetterFriendlist'
    }
}
$folder = Join-Path $ReportRoot 'workflow/checks'
$id = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($repoRoot)))
$latest = Join-Path $folder "$id.json"
$logPath = $null
$log = $null
if ($Compact) {
    $directory = Join-Path $ReportRoot 'workflow\qa-logs'
    [void][IO.Directory]::CreateDirectory($directory)
    $logPath = Join-Path $directory "bfl-qa-$runId.log"
    Write-Host "Full QA log: $logPath"
    $log = [IO.StreamWriter]::new($logPath, $false, [Text.UTF8Encoding]::new($false))
    $log.AutoFlush = $true
    $log.WriteLine("Run: $runId | Repository: $repoRoot | Base: $BaseRef | Client: $DeployClient")
    foreach ($option in 'SkipBranchTriage', 'SkipPackageCheck', 'SkipPreCommitDelta') {
        if (Get-Variable -Name $option -ValueOnly) {
            Write-Host "[SKIP] $option"
            $log.WriteLine("[SKIP] $option")
        }
    }
}
$record = [ordered]@{
    schemaVersion = 1
    operation = 'ReadyForQA'
    runId = $runId
    repository = $repoRoot
    startedUtc = [DateTime]::UtcNow.ToString('o')
    baseRef = $BaseRef
    deployClient = $DeployClient
    packageCheck = -not $SkipPackageCheck
    preCommitDelta = -not $SkipPreCommitDelta
    branchTriage = -not $SkipBranchTriage
    referenceRoot = $ReferenceRoot
    logPath = $logPath
    inputsChanged = $null
    steps = [Collections.Generic.List[object]]::new()
}
$scope = "package=$($record.packageCheck),delta=$($record.preCommitDelta),triage=$($record.branchTriage),deploy=$DeployClient,performance=$([bool]$PerformanceOutput)"
$inputArgs = @('-B', '-X', 'utf8', "$PSScriptRoot/bfl_qa_inputs.py", "--powershell=$($PSVersionTable.PSVersion)", "--scope=$scope")
if (-not [string]::IsNullOrWhiteSpace($BaseRef)) { $inputArgs += "--base-ref=$BaseRef" }
if ($PerformanceBaselineRef) { $inputArgs += "--performance-base=$PerformanceBaselineRef" }
if ($ReferenceRoot) { $inputArgs += "--reference-root=$ReferenceRoot" }
foreach ($output in $latest, $logPath, $PerformanceOutput) {
    if ($output) { $inputArgs += "--output=$output" }
}
$outcome = 'failed'
try {
    $initial = Get-BFLQAInputs
    $record.inputs = $initial.inputs
    $record.inputFingerprint = $initial.inputFingerprint
    foreach ($key in 'gitSha', 'branch', 'dirty', 'baseCommit', 'mergeBase', 'referenceRoot') {
        $record[$key] = $initial.inputs.$key
    }
    Save-BFLQAResult 'running'
    Invoke-BFLStep 'Git status' {
        & git --no-optional-locks status --short --branch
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
        $reviewArgs = @{ SkipPackageCheck = $true; SmokeMode = 'Full'; ReferenceRoot = $ReferenceRoot }
        if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
            $reviewArgs.BaseRef = $record.baseCommit
            if ($null -ne $ReleaseEvidence) { $reviewArgs.ReleaseEvidence = $ReleaseEvidence }
        }
        & $reviewScript @reviewArgs
    }

    if ($PerformanceOutput) {
        Invoke-BFLStep 'Offline performance' {
            $benchmarkArgs = @('tools/bfl_performance.py', 'run', '--output', $PerformanceOutput)
            if ($PerformanceBaselineRef) { $benchmarkArgs += @('--baseline-ref', $record.inputs.performanceBaseCommit) }
            & python @benchmarkArgs
        }
    }

    Assert-BFLQAInputs
    if ($DeployClient -ne 'none') {
        Save-BFLQAResult 'running'
        Invoke-BFLStep "Deploy $DeployClient" {
            & (Join-Path $repoRoot 'tools\BFL-Deploy.ps1') -Mode CleanCopy -Client $DeployClient -Source $repoRoot `
                -QARunId $runId -QAInputCheck { Assert-BFLQAInputs }
        }
        Assert-BFLQAInputs
    }

    $outcome = 'passed'
} catch {
    $record.error = $_.Exception.Message
    if ($log) { $log.WriteLine("[FAIL] $($record.error)") }
    throw
} finally {
    if ($record.Contains('inputFingerprint') -and $null -eq $record.inputsChanged) {
        try { Assert-BFLQAInputs } catch { Write-Warning $_.Exception.Message }
    }
    if ($log) { $log.Dispose() }
    Save-BFLQAResult $outcome
}
Write-Host ''
Write-Host '[OK] Ready-for-QA flow completed.'
