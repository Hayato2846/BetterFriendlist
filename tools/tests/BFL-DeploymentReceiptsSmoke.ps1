$ErrorActionPreference = 'Stop'
foreach ($key in @('GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY')) {
    if ([Environment]::GetEnvironmentVariable($key)) { throw "Clear $key before using the Git fixture." }
}
$Tools = Split-Path -Parent $PSScriptRoot
$Fixture = Join-Path ([IO.Path]::GetTempPath()) ('BFL-receipt-tests-' + [guid]::NewGuid().ToString('N'))
$Hub = Join-Path $Fixture 'hub'
$Wow = Join-Path $Fixture 'wow'
$Source = Join-Path $Fixture 'source'
$Bridge = Join-Path $Source '!BetterFriendlist_MenuBridge'
$Settings = Join-Path $Source 'BetterFriendlist_Settings'
$DevTools = Join-Path $Source 'BetterFriendlist_DevTools'
$AddOns = Join-Path $Wow '_retail_\Interface\AddOns'
New-Item -ItemType Directory -Path $Bridge, $Settings, $DevTools, (Join-Path $AddOns 'BetterFriendlist') -Force | Out-Null
try {
    # Keep the real deployment and verification code. The miniature addon
    # has no UI, so supply a controllable simulator in this fixture only.
    $fixtureTools = New-Item -ItemType Directory -Path (Join-Path $Fixture 'tools')
    foreach ($file in 'BFL-Deploy.ps1', 'BFL-Paths.ps1', 'BFL-ReleaseMetadata.ps1', 'BFL-DeploymentReceipts.ps1', 'BFL-QA.toc') {
        Copy-Item -LiteralPath (Join-Path $Tools $file) -Destination $fixtureTools.FullName
    }
    $Deploy = Join-Path $fixtureTools.FullName 'BFL-Deploy.ps1'
    Set-Content -LiteralPath (Join-Path $fixtureTools.FullName 'BFL-UISimCapture.ps1') @'
param($AddonSource, $WowRoot, [switch]$CheckRuntime, $Profile, $Variant)
if (-not $CheckRuntime) { throw 'Missing runtime check' }
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'fail-runtime')) { throw 'Runtime fixture failed' }
'@
    Set-Content -LiteralPath (Join-Path $Source 'BetterFriendlist.toc') @('## Version: 1.0.0', '# Skins and integrations')
    Set-Content -LiteralPath (Join-Path $Source 'main.lua') 'return 1'
    Set-Content -LiteralPath (Join-Path $Bridge '!BetterFriendlist_MenuBridge.toc') '## Version: 1.0.0'
    Set-Content -LiteralPath (Join-Path $Bridge 'bridge.lua') 'return 2'
    Set-Content -LiteralPath (Join-Path $Settings 'BetterFriendlist_Settings.toc') '## Version: 1.0.0'
    Set-Content -LiteralPath (Join-Path $Settings 'view.lua') 'return 4'
    Set-Content -LiteralPath (Join-Path $DevTools 'BetterFriendlist_DevTools.toc') '## Version: 1.0.0'
    $retired = Join-Path $AddOns 'BetterFriendlist_NoteCleanup'
    New-Item -ItemType Directory -Path $retired, (Join-Path $Settings 'Modules') | Out-Null
    Set-Content -LiteralPath (Join-Path $retired 'BetterFriendlist_NoteCleanup.toc') '## Version: 0.9.0'
    Add-Content -LiteralPath (Join-Path $Settings 'BetterFriendlist_Settings.toc') 'Modules\NoteCleanupWizard.lua'
    Set-Content -LiteralPath (Join-Path $Settings 'Modules\NoteCleanupWizard.lua') 'return 5'
    foreach ($entry in Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\BFL-QA.toc')) {
        if ($entry -and -not $entry.StartsWith('#')) {
            New-Item -ItemType File -Path (Join-Path $Source $entry) -Force | Out-Null
        }
    }
    & git -C $Source init -b main
    & git -C $Source add .
    & git -C $Source -c user.name=Fixture -c user.email=fixture@example.invalid commit -m Fixture
    if ($LASTEXITCODE -ne 0) { throw 'Fixture Git commit failed.' }
    Set-Content -LiteralPath (Join-Path $Source 'main.lua') 'return 3'
    foreach ($name in '.agents', '.codex', '.rtk') {
        New-Item -ItemType File -Path (Join-Path $Source "$name\fixture.json") -Force | Out-Null
    }
    $runId = [guid]::NewGuid().ToString('N')
    $guard = { if (-not (Test-Path -LiteralPath 'main.lua')) { throw 'Wrong deployment source.' } }
    Push-Location -LiteralPath $Source
    try { & $Deploy -Mode CleanCopy -Client all -Root $Hub -WowRoot $Wow -Source . -QARunId $runId -QAInputCheck $guard }
    finally { Pop-Location }
    foreach ($name in '.agents', '.codex', '.rtk', 'BetterFriendlist_DevTools', 'BetterFriendlist_Settings', 'Utils\QA.lua') {
        if (Test-Path -LiteralPath (Join-Path $AddOns "BetterFriendlist\$name")) {
            throw "Excluded file or directory reached the main target: $name"
        }
    }
    $verified = @((& $Deploy -Verify -Client retail -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($verified.verification -ne 'verified' -or -not $verified.receipt.dirty -or $verified.receipt.qaRunId -ne $runId -or
        $verified.receipt.branch -ne 'main' -or $verified.receipt.components.menuBridge.fileCount -ne 2 -or
        $verified.receipt.components.BetterFriendlist_Settings.fileCount -ne 3) {
        throw "Unexpected deployment receipt: $(ConvertTo-Json $verified -Depth 10 -Compress)"
    }

    $archive = Join-Path (Split-Path -Parent $AddOns) 'BetterFriendlist-RetiredAddOns'
    if ((Test-Path -LiteralPath $retired) -or
        -not (Get-ChildItem -LiteralPath $archive -Directory -Filter 'BetterFriendlist_NoteCleanup-*')) {
        throw 'Retired companion was not archived outside AddOns.'
    }
    $failureFlag = Join-Path $fixtureTools.FullName 'fail-runtime'
    New-Item -ItemType File -Path $failureFlag | Out-Null
    try {
        & $Deploy -Mode CleanCopy -Client retail -Root $Hub -WowRoot $Wow -Source $Source
        throw 'Preflight unexpectedly succeeded.'
    } catch {
        if ($_.Exception.Message -ne 'Runtime fixture failed') { throw }
    }
    $failedCheck = @((& $Deploy -Verify -Client retail -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($failedCheck.receipt.status -ne 'failed') { throw 'Preflight left a stale receipt.' }
    Remove-Item -LiteralPath $failureFlag
    Set-Content -LiteralPath (Join-Path $Source 'main.lua') 'return 99'
    try {
        & $Deploy -Mode CleanCopy -Client retail -Root $Hub -WowRoot $Wow -Source $Source -QARunId $runId -QAInputCheck { throw 'Changed QA inputs.' }
        throw 'Changed QA inputs were deployed.'
    } catch {
        if ($_.Exception.Message -ne 'Changed QA inputs.') { throw }
    }
    $blocked = @((& $Deploy -Verify -Client retail -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($blocked.receipt.status -ne 'failed' -or $blocked.receipt.qaRunId -ne $runId -or
        (Get-Content -LiteralPath (Join-Path $AddOns 'BetterFriendlist/main.lua')) -ne 'return 3') {
        throw 'QA input guard ran too late or lost the QA run ID.'
    }
    Set-Content -LiteralPath (Join-Path $Source 'main.lua') 'return 3'
    & $Deploy -Mode CleanCopy -Client retail -Root $Hub -WowRoot $Wow -Source $Source
    Set-Content -LiteralPath (Join-Path $AddOns 'BetterFriendlist_Settings\view.lua') 'return 9'
    $changed = @((& $Deploy -Verify -Client retail -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($changed.verification -ne 'changed') { throw 'Companion overwrite was not detected.' }
    $skipped = @((& $Deploy -Verify -Client forever -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($skipped.verification -ne 'unrecorded') { throw 'Skipped target was recorded.' }

    try {
        & $Deploy -Mode CleanCopy -Client retail -Root $Hub -WowRoot $Wow -Source (Join-Path $Fixture 'missing')
        throw 'Deployment unexpectedly succeeded.'
    }
    catch {
        if ($_.Exception.Message -notlike '*BetterFriendlist.toc missing*') { throw }
    }
    $failed = @((& $Deploy -Verify -Client retail -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($failed.verification -ne 'unavailable' -or $failed.receipt.status -ne 'failed') {
        throw 'Failed attempt appears successful.'
    }
    & $Deploy -Mode CleanCopy -Client retail -Root $Hub -WowRoot $Wow -Source $Source -QABuild
    $qa = @((& $Deploy -Verify -Client retail -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($qa.verification -ne 'verified' -or -not $qa.receipt.qaBuild -or
        -not $qa.receipt.components.BetterFriendlist_DevTools.present -or
        (Get-Content -LiteralPath (Join-Path $AddOns 'BetterFriendlist\BetterFriendlist.toc')) -notcontains 'Utils\QA.lua') {
        throw 'QA-specific TOC or companion was omitted.'
    }
    & $Deploy -Mode CleanCopy -Client retail -Root $Hub -WowRoot $Wow -Source $Source
    $normal = @((& $Deploy -Verify -Client retail -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($normal.verification -ne 'verified' -or $normal.receipt.qaBuild -or
        (Test-Path -LiteralPath (Join-Path $AddOns 'BetterFriendlist_DevTools'))) {
        throw 'Normal build failed to restore the checkout TOC and retire the QA companion.'
    }

    New-Item -ItemType Directory -Path (Join-Path $Wow '_forever_'), (Join-Path $Wow '_ptr_') | Out-Null
    & $Deploy -Mode Link -Client forever -Root $Hub -WowRoot $Wow -Source $Source
    $linked = @((& $Deploy -Verify -Client forever -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($linked.verification -ne 'verified' -or $linked.receipt.components.main.linkTarget -ne $Source) {
        throw 'Linked checkout was not verified.'
    }
    Set-Content -LiteralPath (Join-Path $Bridge 'bridge.lua') 'return 8'
    $changedLink = @((& $Deploy -Verify -Client forever -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($changedLink.verification -ne 'changed') { throw 'Edit in linked checkout was not detected.' }

    $zip = Join-Path $Fixture 'fixture.zip'
    Compress-Archive -LiteralPath (Join-Path $Source 'BetterFriendlist.toc'), (Join-Path $Source 'main.lua'), $Bridge -DestinationPath $zip
    & $Deploy -Mode Zip -Client ptr -Root $Hub -WowRoot $Wow -Zip $zip 3>$null
    $zipped = @((& $Deploy -Verify -Client ptr -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($zipped.verification -ne 'verified' -or $zipped.receipt.sourceArchiveSha256 -ne (Get-FileHash $zip).Hash -or
        $zipped.receipt.components.main.fileCount -ne 2 -or $zipped.receipt.components.menuBridge.fileCount -ne 2) {
        throw 'Two-component archive failed to verify.'
    }
    try {
        & $Deploy -Mode Zip -Client ptr -Root $Hub -WowRoot $Wow -Zip (Join-Path $Fixture 'missing.zip')
        throw 'Missing archive unexpectedly installed.'
    }
    catch {
        if ($_.Exception.Message -notlike '*missing.zip*') { throw }
    }
    $failedZip = @((& $Deploy -Verify -Client ptr -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($failedZip.verification -ne 'unavailable' -or $failedZip.receipt.status -ne 'failed') {
        throw 'Missing archive left the preceding receipt current.'
    }
    & $Deploy -Mode CleanCopy -Client ptr -Root $Hub -WowRoot $Wow -Source $Source -QABuild
    try {
        & $Deploy -Mode Zip -Client ptr -Root $Hub -WowRoot $Wow -Zip $zip 3>$null
        throw 'A smaller ZIP was accepted with leftover QA companions.'
    }
    catch {
        if ($_.Exception.Message -notlike '*BetterFriendlist_DevTools*' -or
            $_.Exception.Message -notlike '*BetterFriendlist_Settings*') { throw }
    }
    $mixed = @((& $Deploy -Verify -Client ptr -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($mixed.verification -ne 'unavailable' -or $mixed.receipt.status -ne 'failed' -or
        $mixed.error -notlike '*BetterFriendlist_DevTools*' -or
        -not (Test-Path -LiteralPath (Join-Path $Wow '_ptr_\Interface\AddOns\BetterFriendlist_DevTools\BetterFriendlist_DevTools.toc'))) {
        throw 'Mixed deployment must report leftover companions and preserve their files.'
    }

    $legacyZip = Join-Path $Fixture 'main-only.zip'
    Compress-Archive -LiteralPath (Join-Path $Source 'BetterFriendlist.toc') -DestinationPath $legacyZip
    New-Item -ItemType Directory -Path (Join-Path $Wow '_xptr_') | Out-Null
    & $Deploy -Mode Zip -Client xptr -Root $Hub -WowRoot $Wow -Zip $legacyZip 3>$null
    $legacy = @((& $Deploy -Verify -Client xptr -Root $Hub -WowRoot $Wow -Json) | ConvertFrom-Json)[0]
    if ($legacy.verification -ne 'verified' -or $legacy.receipt.components.menuBridge.present -ne $false) {
        throw 'Legacy ZIP without a Menu Bridge must verify when the component is absent.'
    }
    Write-Host '[OK] Isolated CleanCopy, QA, Link, Zip, mixed builds, legacy ZIP, overwrite, retirement, skip and failure.'
}
finally {
    $resolvedFixture = [IO.Path]::GetFullPath($Fixture)
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if ($resolvedFixture.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path -Leaf $resolvedFixture) -match '^BFL-receipt-tests-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolvedFixture -Recurse -Force
    }
}
