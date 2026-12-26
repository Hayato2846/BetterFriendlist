[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [string]$Version,

    [switch]$Push,
    [switch]$ValidateOnly,
    [string]$Remote = 'origin',
    [ValidatePattern('^[a-f0-9]{40}$')]
    [string]$CandidateCommit,
    [ValidatePattern('^[a-f0-9]{40}$')]
    [string]$ResumeLocalTag,
    [ValidatePattern('^[a-f0-9]{40}$')]
    [string]$ReplaceTagObject
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-BFLReleaseStep {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][scriptblock]$Script
    )

    Write-Host ''
    Write-Host "== $Name =="
    $timer = [Diagnostics.Stopwatch]::StartNew()
    try {
        & $Script
        if ($LASTEXITCODE -ne 0) {
            throw "$Name failed with exit code $LASTEXITCODE. No release tag was created."
        }
    } finally {
        Write-Host ('[TIME] {0}: {1:N3}s' -f $Name, $timer.Elapsed.TotalSeconds)
    }
}

function Get-BFLReleaseLocalizationInputs {
    # ReadyForQA also checks the whole tree. Bind reuse to the files and
    # interpreter that directly affect these two checks, including arguments.
    $files = @(
        $luaCommand.Source
        (Get-ChildItem -LiteralPath (Join-Path $repoRoot 'Locales') -File -Filter '*.lua' | Sort-Object Name).FullName
        foreach ($script in 'BFL-LocalizationCheck.ps1', 'BFL-LocalizationAllowlist.json',
                 'BFL-LocalizationRuntimeSmoke.lua', 'BFL-SmokeTests.json', 'BFL-SmokeCheck.ps1', 'bfl_smoke.py') {
            Join-Path $repoRoot "tools/$script"
        }
    )
    return ((Get-FileHash -LiteralPath $files -Algorithm SHA256).Hash -join ',')
}

function Assert-BFLCleanWorktree {
    param([Parameter(Mandatory = $true)][string]$Root)

    $status = @(& git --no-optional-locks -C $Root status --porcelain --untracked-files=all)
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not inspect the git worktree.'
    }
    if ($status.Count -gt 0) {
        throw "Release tagging requires a clean worktree. Commit or remove these changes first:`n$($status -join "`n")"
    }
}

function Get-BFLReleaseRef {
    param([string]$Ref)

    $object = & git -C $repoRoot rev-parse --verify --end-of-options $Ref
    if ($LASTEXITCODE -ne 0 -or -not $object) { throw "Cannot resolve $Ref." }
    return $object
}

function Assert-BFLPublicationRefs {
    param([string]$ExpectedRemoteTag)

    $head = Get-BFLReleaseRef 'HEAD'
    if ($head -cne $CandidateCommit) { throw "HEAD is $head, expected reviewed candidate $CandidateCommit." }
    if (-not $Push) { return }

    $main = Get-BFLReleaseRef 'refs/heads/main'
    if ($main -cne $CandidateCommit) { throw "Local main is $main, expected reviewed candidate $CandidateCommit." }

    # Inspect the live destination, including a configured pushurl. Never
    # infer publication from a possibly stale refs/remotes/origin/main.
    $urls = @(& git -C $repoRoot remote get-url --push --all -- $Remote)
    if ($LASTEXITCODE -ne 0 -or $urls.Count -ne 1) { throw "Expected one push URL for remote '$Remote'." }
    $refs = @(& git -C $repoRoot ls-remote --refs -- $urls[0] refs/heads/main $tagRef)
    if ($LASTEXITCODE -ne 0) { throw "Cannot verify published refs on $Remote." }
    $published = @{}
    foreach ($line in $refs) {
        $object, $ref = $line -split '\s+', 2
        $published[$ref] = $object
    }
    if ($published['refs/heads/main'] -cne $CandidateCommit) {
        throw "$Remote/main is '$($published['refs/heads/main'])', expected reviewed candidate $CandidateCommit."
    }
    if ([string]$published[$tagRef] -cne $ExpectedRemoteTag) {
        throw "$Remote/$tagName expected '$ExpectedRemoteTag', found '$($published[$tagRef])'."
    }
}

function Assert-BFLAnnotatedTag {
    param([string]$ExpectedObject)

    $actual = Get-BFLReleaseRef $tagRef
    if ($actual -cne $ExpectedObject) { throw "Local $tagName is $actual, expected $ExpectedObject." }
    $header = @(& git -C $repoRoot cat-file tag $actual)
    if ($LASTEXITCODE -ne 0 -or $header.Count -lt 3 -or $header[0] -cne "object $CandidateCommit" -or
        $header[1] -cne 'type commit' -or $header[2] -cne "tag $tagName") {
        throw "Expected annotated $tagName pointing to $CandidateCommit."
    }
}

$repoRootOutput = @(& git rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or $repoRootOutput.Count -eq 0) {
    throw 'This script must run inside the BetterFriendlist git repository.'
}

$repoRoot = [System.IO.Path]::GetFullPath(($repoRootOutput | Select-Object -First 1).Trim())
Set-Location -LiteralPath $repoRoot

$cleanVersion = $Version.Trim()
if ($cleanVersion.StartsWith('v', [System.StringComparison]::OrdinalIgnoreCase)) {
    $cleanVersion = $cleanVersion.Substring(1)
}
if ($cleanVersion -notmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z][0-9A-Za-z.-]*)?$') {
    throw "Version must be a semantic version such as 2.7.0 or 2.7.0-beta1: $Version"
}
$tagName = "v$cleanVersion"
$tagRef = "refs/tags/$tagName"
if ($Push -and -not $CandidateCommit) { throw '-Push requires -CandidateCommit with the full reviewed commit ID.' }
if ($ResumeLocalTag -and (-not $Push -or $ResumeLocalTag -ceq $ReplaceTagObject)) {
    throw '-ResumeLocalTag requires -Push and a different object from any authorized replacement target.'
}
if (-not $CandidateCommit) { $CandidateCommit = Get-BFLReleaseRef 'HEAD' }

Write-Host '# BetterFriendlist Local Release Tag Gate'
Write-Host "Repository: $repoRoot"
Write-Host "Version: $cleanVersion"
Write-Host "Tag: $tagName"
Write-Host "Candidate: $CandidateCommit"
Write-Host "Push: $Push"
Write-Host "Validate only: $ValidateOnly"

Assert-BFLCleanWorktree -Root $repoRoot
Assert-BFLPublicationRefs -ExpectedRemoteTag $ReplaceTagObject

if ($ResumeLocalTag) {
    Assert-BFLAnnotatedTag $ResumeLocalTag
}
if ($ReplaceTagObject) {
    if (-not $ResumeLocalTag -and (Get-BFLReleaseRef $tagRef) -cne $ReplaceTagObject) {
        throw "Local tag object mismatch for $tagName."
    }
    # On a resumed correction the old tag only exists remotely. Check the
    # original object's ancestry locally, then lease that exact remote ref.
    & git -C $repoRoot merge-base --is-ancestor "$ReplaceTagObject^{commit}" $CandidateCommit
    if ($LASTEXITCODE -ne 0) {
        throw "Replacement must descend from the existing release: $tagName"
    }
} elseif (-not $ResumeLocalTag) {
    & git -C $repoRoot show-ref --verify --quiet $tagRef
    if ($LASTEXITCODE -eq 0) { throw "Tag already exists locally: $tagName. Verify its object before using -ResumeLocalTag." }
    if ($LASTEXITCODE -ne 1) { throw "Could not inspect existing tags (git exit code $LASTEXITCODE)." }
}

. "$PSScriptRoot/BFL-ReleaseMetadata.ps1"
Assert-BFLSourceMetadata -Root $repoRoot -Version $cleanVersion

$previousTagOutput = @(& git -C $repoRoot describe --tags --abbrev=0 --match 'v*' --exclude $tagName HEAD 2>$null)
if ($LASTEXITCODE -ne 0 -or $previousTagOutput.Count -eq 0) {
    throw 'No previous v* release tag is reachable from HEAD; cannot verify translation freshness.'
}
$previousTag = ($previousTagOutput | Select-Object -First 1).Trim()
$previousCommit = Get-BFLReleaseRef "refs/tags/$previousTag^{commit}"
Write-Host "Previous release tag: $previousTag ($previousCommit)"

$luaExecutable = if ($env:BFL_LUA) { $env:BFL_LUA } else { 'lua' }
$luaCommand = Get-Command $luaExecutable -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($null -eq $luaCommand) {
    throw 'The local release tag gate requires a Lua interpreter on PATH for localization runtime validation.'
}
$evidence = @{}
$inputs = $null
try {
    $inputs = Get-BFLReleaseLocalizationInputs
} catch {
    Write-Host 'Could not identify all localization inputs. Direct checks required.'
}

Invoke-BFLReleaseStep 'Full localization contract' {
    & (Join-Path $repoRoot 'tools/BFL-LocalizationCheck.ps1') -Mode Full
}

Invoke-BFLReleaseStep 'Ready for QA (including all Lua smoke tests)' {
    & (Join-Path $repoRoot 'tools/BFL-ReadyForQA.ps1') -BaseRef $previousCommit -SkipBranchTriage -ReleaseEvidence $evidence
}

if ($inputs -and $inputs -cne (Get-BFLReleaseLocalizationInputs)) {
    throw 'Localization inputs changed during release validation. Re-run the gate on the reviewed candidate.'
}
# The empty table was created above, never loaded from a receipt or the
# environment. Unknown or incomplete evidence always runs direct checks.
$verified = $inputs -and $evidence['Root'] -ceq $repoRoot -and $evidence['FreshnessBase'] -ceq $previousCommit
if ($verified) {
    Write-Host ('[OK] Localization freshness since {0} passed in this QA run ({1:N3}s).' -f $previousTag, $evidence.FreshnessSeconds)
} else {
    Invoke-BFLReleaseStep "Localization freshness since $previousTag" {
        & (Join-Path $repoRoot 'tools/BFL-LocalizationCheck.ps1') -Mode Changed -BaseRef $previousCommit
    }
}

$runtimeVerified = $false
if ($verified -and $evidence['RuntimeLua'] -ceq $luaCommand.Source) {
    $manifest = Get-Content -LiteralPath (Join-Path $repoRoot 'tools/BFL-SmokeTests.json') -Raw | ConvertFrom-Json
    $test = @($manifest.tests | Where-Object { $_.file -ceq 'BFL-LocalizationRuntimeSmoke.lua' })
    $runtimeVerified = $test.Count -eq 1 -and $test[0].arguments.Count -eq 1 -and $test[0].arguments[0] -ceq '{repo}'
}
if ($runtimeVerified) {
    Write-Host ('[OK] Localization runtime smoke passed in this QA run ({0:N3}s).' -f $evidence.RuntimeSeconds)
} else {
    Invoke-BFLReleaseStep 'Localization runtime smoke' {
        & $luaCommand.Source (Join-Path $repoRoot 'tools/BFL-LocalizationRuntimeSmoke.lua') $repoRoot
    }
}

Assert-BFLCleanWorktree -Root $repoRoot
if ((Get-BFLReleaseRef "refs/tags/$previousTag^{commit}") -cne $previousCommit) {
    throw "Previous release tag changed during validation: $previousTag."
}
Assert-BFLPublicationRefs -ExpectedRemoteTag $ReplaceTagObject
if ($ResumeLocalTag) { Assert-BFLAnnotatedTag $ResumeLocalTag }

if ($ValidateOnly) {
    Write-Host ''
    Write-Host "[OK] Validated $tagName at $CandidateCommit. ValidateOnly left all refs unchanged." -ForegroundColor Green
    exit 0
}

$tagObject = $ResumeLocalTag
if (-not $ResumeLocalTag) {
    if (-not $PSCmdlet.ShouldProcess($tagName, 'Create annotated release tag')) { return }
    $tagArgs = @('-a', $tagName, '-m', "BetterFriendlist $cleanVersion", $CandidateCommit)
    if ($ReplaceTagObject) {
        if ((Get-BFLReleaseRef $tagRef) -cne $ReplaceTagObject) {
            throw "Local tag changed during validation: $tagName"
        }
        $tagArgs = @('-f') + $tagArgs
    }
    & git -C $repoRoot tag @tagArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Could not create release tag $tagName."
    }
    $tagObject = Get-BFLReleaseRef $tagRef
    Assert-BFLAnnotatedTag $tagObject
    Write-Host "[OK] Created local release tag $tagName ($tagObject)." -ForegroundColor Green
}

$resumeArgs = "-Push -CandidateCommit $CandidateCommit -ResumeLocalTag $tagObject"
if ($ReplaceTagObject) { $resumeArgs += " -ReplaceTagObject $ReplaceTagObject" }
if ($Remote -cne 'origin') { $resumeArgs += " -Remote $Remote" }
if ($Push) {
    if ($PSCmdlet.ShouldProcess("$Remote/$tagName", 'Push release tag and start release automation')) {
        Assert-BFLPublicationRefs -ExpectedRemoteTag $ReplaceTagObject
        Assert-BFLAnnotatedTag $tagObject
        # Empty lease requires the remote tag to be absent, even on resume.
        & git -C $repoRoot push --no-follow-tags "--force-with-lease=$($tagRef):$ReplaceTagObject" -- $Remote "$($tagObject):$tagRef"
        if ($LASTEXITCODE -ne 0) {
            throw "Push failed. Check $Remote/$tagName before any authorized retry with $resumeArgs."
        }
        Assert-BFLPublicationRefs -ExpectedRemoteTag $tagObject
        Write-Host "[OK] Pushed $tagName at $CandidateCommit to $Remote." -ForegroundColor Green
    }
} else {
    Write-Host "Tag was not pushed. Once authorized, re-run with $resumeArgs"
}
