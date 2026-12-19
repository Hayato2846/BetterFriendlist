param(
    [ValidateSet('CleanCopy', 'Link', 'Zip')]
    [string]$Mode = 'CleanCopy',

    [ValidateSet('retail', 'ptr', 'xptr', 'beta', 'forever', 'classic_beta', 'classic', 'classic_ptr', 'classic_era', 'anniversary', 'all')]
    [string[]]$Client = @('retail'),

    [string]$Source = (Get-Location).Path,
    [string]$Zip,
    [string]$Root,
    [string]$WowRoot,
    [ValidateSet('Junction', 'SymbolicLink')]
    [string]$LinkType = 'Junction',
    [ValidateRange(0, 10)]
    [int]$MirrorRetries = 1,
    [ValidateRange(0, 30)]
    [int]$MirrorWaitSeconds = 1,
    [switch]$QABuild,
    [switch]$Force,
    [switch]$Verify,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\BFL-Paths.ps1"

. "$PSScriptRoot\BFL-DeploymentReceipts.ps1"

# .NET's current directory can differ after PowerShell Set-Location.
foreach ($argument in @('Source', 'Zip', 'Root', 'WowRoot')) {
    $value = Get-Variable -Name $argument -ValueOnly
    if (-not [string]::IsNullOrWhiteSpace($value)) {
        Set-Variable -Name $argument -Value $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($value)
    }
}

function Get-BFLQAToc {
    param([Parameter(Mandatory = $true)][string]$SourceRoot)

    $qaFragment = Join-Path $PSScriptRoot 'BFL-QA.toc'
    $qaLines = [System.IO.File]::ReadAllLines($qaFragment)
    foreach ($entry in $qaLines | Where-Object { $_ -and -not $_.StartsWith('#') }) {
        if (-not (Test-Path -LiteralPath (Join-Path $SourceRoot $entry) -PathType Leaf)) {
            throw "QA build source is missing: $entry"
        }
    }

    $toc = [System.IO.File]::ReadAllText((Join-Path $SourceRoot 'BetterFriendlist.toc'))
    $anchor = '# Skins and integrations'
    if (-not $toc.Contains($anchor)) {
        throw "QA build requires the BetterFriendlist.toc section '$anchor'."
    }

    $lineBreak = if ($toc.Contains("`r`n")) { "`r`n" } else { "`n" }
    $toc = $toc -creplace '(?m)^(Locales\\[a-z]{2}[A-Z]{2}\.lua) \[AllowLoadTextLocale [a-z]{2}[A-Z]{2}\](?=\r?$)', '$1'
    return $toc.Replace($anchor, (($qaLines + '', $anchor) -join $lineBreak))
}

$qaToc = $null
if ($QABuild -and $Mode -ne 'CleanCopy') {
    throw '-QABuild is available with -Mode CleanCopy.'
}

function Get-BFLMirrorExclusions {
    param([string]$SourceRoot, [string]$TocFile, [string[]]$ExtraExcludeDirs = @())

    $excludeDirs = @(
        '.git', '.github', '.agents', '.codex', '.rtk', '.vscode', '.codex-worktrees', '.ai-context',
        'docs', 'memory-bank', 'old_version', 'plans', 'predecessor',
        'reference', 'tools', 'WoW UI Source'
    )
    if ($ExtraExcludeDirs.Count -gt 0) {
        $excludeDirs += $ExtraExcludeDirs
    }
    $excludeDirs = @($excludeDirs | Select-Object -Unique)

    $excludeFiles = @(
        '.git', '.gitignore', '.pkgmeta', '*.bak', '*.html', '*.log', '*.lua.bak',
        '*.md', '*.png', '*.ps1', '*.py', '*.txt', '*.zip'
    )

    if ($TocFile -eq 'BetterFriendlist.toc' -and -not $qaToc) {
        $excludeFiles += 'QA.lua'
        $sourceToc = Join-Path $SourceRoot $TocFile
        if (-not (Select-String -LiteralPath $sourceToc -Pattern '^Modules\\TestSuite\.lua\s*$' -Quiet)) {
            $excludeDirs += 'TestData'
            $excludeFiles += 'TestSuite.lua'
        }
        if (-not (Select-String -LiteralPath $sourceToc -Pattern '^Modules\\FriendLevelDiagnostics\.lua\s*$' -Quiet)) {
            $excludeFiles += 'FriendLevelDiagnostics.lua'
        }
    }

    return @{ ExcludeDirs = $excludeDirs; ExcludeFiles = $excludeFiles }
}

function Get-BFLSourceComponent {
    param([string]$Path, [string]$TocFile, [string[]]$ExtraExcludeDirs = @())

    $root = Assert-BFLAddonRootByToc -Path $Path -TocFile $TocFile
    $options = @{}
    if ($Mode -ne 'Link') {
        $options = Get-BFLMirrorExclusions -SourceRoot $root -TocFile $TocFile -ExtraExcludeDirs $ExtraExcludeDirs
        if ($qaToc -and $TocFile -eq 'BetterFriendlist.toc') {
            # Mirror writes the generated UTF-8 QA manifest in place of the source TOC.
            $options.GeneratedToc = Get-BFLQAToc -SourceRoot $root
        }
    }
    return Get-BFLInstalledComponent -Path $root -TocFile $TocFile @options
}

function Invoke-BFLAddonMirror {
    param(
        [Parameter(Mandatory = $true)][string]$SourceRoot,
        [Parameter(Mandatory = $true)][string]$DestinationRoot,
        [string]$TocFile = 'BetterFriendlist.toc',
        [string[]]$ExtraExcludeDirs = @()
    )

    Ensure-BFLDirectory (Split-Path -Parent $DestinationRoot)

    if ((Test-Path -LiteralPath $DestinationRoot) -and
        ((Get-Item -LiteralPath $DestinationRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
        throw "Deployment destination is a link. Remove it before mirroring: $DestinationRoot"
    }

    $exclusions = Get-BFLMirrorExclusions -SourceRoot $SourceRoot -TocFile $TocFile -ExtraExcludeDirs $ExtraExcludeDirs
    $excludeDirs = $exclusions.ExcludeDirs
    $excludeFiles = $exclusions.ExcludeFiles

    Remove-BFLExcludedArtifacts -DestinationRoot $DestinationRoot -ExcludeDirs $excludeDirs -ExcludeFiles $excludeFiles

    $args = @(
        $SourceRoot, $DestinationRoot,
        '/MIR', '/IS', '/IT',
        "/R:$MirrorRetries",
        "/W:$MirrorWaitSeconds",
        '/NFL', '/NDL', '/NJH', '/NJS', '/NP',
        '/XD'
    ) +
        $excludeDirs + @('/XF') + $excludeFiles

    $robocopyOutput = & robocopy @args 2>&1
    $robocopyExitCode = $LASTEXITCODE
    if ($robocopyExitCode -ge 8) {
        $details = @($robocopyOutput | Select-String -Pattern 'ERROR|FEHLER|Access denied|Zugriff verweigert' |
            Select-Object -First 8)
        if ($details.Count -eq 0) {
            $details = @($robocopyOutput | Select-Object -Last 12)
        }

        $detailText = ($details | ForEach-Object { $_.ToString() }) -join [Environment]::NewLine
        throw "robocopy failed with exit code $robocopyExitCode while mirroring '$SourceRoot' to '$DestinationRoot'. $detailText"
    }

    # Robocopy uses 1-7 for successful copy states. Do not leak those codes to
    # callers such as ReadyForQA, which correctly treats non-zero as failure.
    $global:LASTEXITCODE = 0

    if ($qaToc -and $TocFile -eq 'BetterFriendlist.toc') {
        [System.IO.File]::WriteAllText((Join-Path $DestinationRoot $TocFile), $qaToc)
    }
    Assert-BFLAddonRootByToc -Path $DestinationRoot -TocFile $TocFile | Out-Null
}

function Remove-BFLExcludedArtifacts {
    param(
        [Parameter(Mandatory = $true)][string]$DestinationRoot,
        [Parameter(Mandatory = $true)][string[]]$ExcludeDirs,
        [Parameter(Mandatory = $true)][string[]]$ExcludeFiles
    )

    $resolvedDestination = [System.IO.Path]::GetFullPath($DestinationRoot).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $resolvedDestination)) {
        return
    }

    foreach ($dir in $ExcludeDirs) {
        $target = Join-Path $resolvedDestination $dir
        if (-not (Test-Path -LiteralPath $target)) {
            continue
        }

        $resolvedTarget = [System.IO.Path]::GetFullPath($target)
        if (-not (Test-BFLPathUnder -Path $resolvedTarget -Root $resolvedDestination)) {
            throw "Refusing to remove excluded directory outside destination: $resolvedTarget"
        }

        Remove-Item -LiteralPath $resolvedTarget -Recurse -Force
    }

    $existingFiles = Get-ChildItem -LiteralPath $resolvedDestination -Recurse -Force -File -ErrorAction SilentlyContinue
    foreach ($file in $existingFiles) {
        $shouldRemove = $false
        foreach ($pattern in $ExcludeFiles) {
            if ($file.Name -like $pattern) {
                $shouldRemove = $true
                break
            }
        }

        if (-not $shouldRemove) {
            continue
        }

        $resolvedFile = [System.IO.Path]::GetFullPath($file.FullName)
        if (-not (Test-BFLPathUnder -Path $resolvedFile -Root $resolvedDestination)) {
            throw "Refusing to remove excluded file outside destination: $resolvedFile"
        }

        Remove-Item -LiteralPath $resolvedFile -Force
    }
}

function Copy-BFLAddon {
    param(
        [Parameter(Mandatory = $true)][string]$From,
        [Parameter(Mandatory = $true)][string]$To,
        [Parameter(Mandatory = $true)][string]$BFLRoot,
        [string]$TocFile = 'BetterFriendlist.toc',
        [string[]]$ExtraExcludeDirs = @()
    )

    $sourceRoot = Assert-BFLAddonRootByToc -Path $From -TocFile $TocFile
    $destinationRoot = [System.IO.Path]::GetFullPath($To)
    $deployRoot = Join-Path (Resolve-BFLRoot $BFLRoot) 'deploy'

    if (-not (Test-BFLPathUnder -Path $destinationRoot -Root $deployRoot)) {
        throw "Refusing to mirror outside deploy root: $destinationRoot"
    }

    Ensure-BFLDirectory (Split-Path -Parent $destinationRoot)

    if ((Test-Path -LiteralPath $destinationRoot) -and
        ((Get-Item -LiteralPath $destinationRoot -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
        throw "Deployment slot is a link. Remove it before CleanCopy: $destinationRoot"
    }

    Invoke-BFLAddonMirror -SourceRoot $sourceRoot -DestinationRoot $destinationRoot -TocFile $TocFile -ExtraExcludeDirs $ExtraExcludeDirs
}

function Copy-BFLAddonToClientPath {
    param(
        [Parameter(Mandatory = $true)][string]$From,
        [Parameter(Mandatory = $true)][string]$To,
        [Parameter(Mandatory = $true)][string]$ExpectedPath,
        [string]$TocFile = 'BetterFriendlist.toc',
        [string[]]$ExtraExcludeDirs = @()
    )

    $sourceRoot = Assert-BFLAddonRootByToc -Path $From -TocFile $TocFile
    $destinationRoot = [System.IO.Path]::GetFullPath($To)
    $expectedRoot = [System.IO.Path]::GetFullPath($ExpectedPath)

    if (-not $destinationRoot.Equals($expectedRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing direct client mirror to unexpected path: $destinationRoot"
    }

    if (Test-Path -LiteralPath $destinationRoot) {
        $existing = Get-Item -LiteralPath $destinationRoot -Force
        if ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            throw "Refusing direct client mirror into a link: $destinationRoot"
        }

        $gitPath = Join-Path $existing.FullName '.git'
        if (Test-Path -LiteralPath $gitPath) {
            throw "Refusing direct client mirror into a repository root: $destinationRoot"
        }
    }

    Invoke-BFLAddonMirror -SourceRoot $sourceRoot -DestinationRoot $destinationRoot -TocFile $TocFile -ExtraExcludeDirs $ExtraExcludeDirs
}

function Test-BFLDirectClientMirrorTarget {
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $false
    }

    $existing = Get-Item -LiteralPath $Path -Force
    if ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        return $false
    }

    $gitPath = Join-Path $existing.FullName '.git'
    return -not (Test-Path -LiteralPath $gitPath)
}

function Find-BFLAddonRootInExpandedZip {
    param(
        [Parameter(Mandatory = $true)][string]$TempRoot,
        [Parameter(Mandatory = $true)][string]$TocFile,
        [switch]$Required
    )

    $candidate = Get-ChildItem -LiteralPath $TempRoot -Recurse -Filter $TocFile |
        Select-Object -First 1
    if (-not $candidate) {
        if ($Required) {
            throw "ZIP does not contain $TocFile"
        }
        return $null
    }

    return Split-Path -Parent $candidate.FullName
}

function Expand-BFLReleaseZip {
    param(
        [Parameter(Mandatory = $true)][string]$ZipPath,
        [Parameter(Mandatory = $true)][string]$To,
        [object[]]$Companions = @(),
        [Parameter(Mandatory = $true)][string]$BFLRoot
    )

    if (-not (Test-Path -LiteralPath $ZipPath -PathType Leaf)) {
        throw "Release ZIP not found: $ZipPath"
    }

    $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('BFLRelease_' + [System.Guid]::NewGuid().ToString('N'))
    Ensure-BFLDirectory $tempRoot
    try {
        Expand-Archive -LiteralPath $ZipPath -DestinationPath $tempRoot -Force
        $candidateRoot = Find-BFLAddonRootInExpandedZip -TempRoot $tempRoot -TocFile 'BetterFriendlist.toc' -Required
        $excludeDirs = @($Companions | ForEach-Object Name)
        $payload = [ordered]@{
            main = Get-BFLSourceComponent -Path $candidateRoot -TocFile 'BetterFriendlist.toc' -ExtraExcludeDirs $excludeDirs
        }
        Copy-BFLAddon -From $candidateRoot -To $To -BFLRoot $BFLRoot -ExtraExcludeDirs $excludeDirs

        $deployedCompanions = @()
        foreach ($companion in $Companions) {
            $companionRoot = Find-BFLAddonRootInExpandedZip -TempRoot $tempRoot -TocFile $companion.TocFile
            if ($companionRoot) {
                $key = Get-BFLComponentKey $companion.Name
                $payload[$key] = Get-BFLSourceComponent -Path $companionRoot -TocFile $companion.TocFile
                Copy-BFLAddon `
                    -From $companionRoot `
                    -To $companion.DeployPath `
                    -BFLRoot $BFLRoot `
                    -TocFile $companion.TocFile
                $deployedCompanions += $companion.Name
            }
        }

        return [PSCustomObject]@{
            DeployedCompanions = $deployedCompanions
            Payload = $payload
        }
    }
    finally {
        if (Test-Path -LiteralPath $tempRoot) {
            Remove-Item -LiteralPath $tempRoot -Recurse -Force
        }
    }
}
function Set-BFLAddonLink {
    param(
        [Parameter(Mandatory = $true)][string]$LinkPath,
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$Type,
        [string]$TocFile = 'BetterFriendlist.toc',
        [switch]$Force
    )

    $resolvedTarget = Assert-BFLAddonRootByToc -Path $TargetPath -TocFile $TocFile
    Ensure-BFLDirectory (Split-Path -Parent $LinkPath)

    if (Test-Path -LiteralPath $LinkPath) {
        $existing = Get-Item -LiteralPath $LinkPath -Force
        $existingTarget = $existing.Target -join '; '
        if (($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -and
            $existingTarget.Equals($resolvedTarget, [System.StringComparison]::OrdinalIgnoreCase)) {
            Write-Host "Link already correct: $LinkPath -> $resolvedTarget"
            return
        }

        if (-not $Force) {
            throw "Refusing to replace existing addon path without -Force: $LinkPath"
        }

        if (-not ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            $gitPath = Join-Path $existing.FullName '.git'
            if (Test-Path -LiteralPath $gitPath) {
                throw "Refusing to remove a repository root from the WoW folder: $LinkPath"
            }
        }

        if ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            [System.IO.Directory]::Delete($LinkPath)
        } else {
            Remove-Item -LiteralPath $LinkPath -Recurse -Force
        }

        if (Test-Path -LiteralPath $LinkPath) {
            throw "Failed to remove existing addon path: $LinkPath"
        }
    }

    New-Item -ItemType $Type -Path $LinkPath -Target $resolvedTarget -ErrorAction Stop | Out-Null
    Write-Host "Linked $LinkPath -> $resolvedTarget"
}

function Install-BFLCleanCopy {
    param(
        [string]$From,
        [string]$ClientPath,
        [string]$DeployPath,
        [string]$TocFile,
        [bool]$Direct,
        [string[]]$ExtraExcludeDirs = @()
    )

    if ($Direct) {
        Write-Host "Mirroring CleanCopy directly to AddOn folder: $ClientPath"
        Copy-BFLAddonToClientPath -From $From -To $ClientPath -ExpectedPath $ClientPath -TocFile $TocFile -ExtraExcludeDirs $ExtraExcludeDirs
    } else {
        Copy-BFLAddon -From $From -To $DeployPath -BFLRoot $rootPath -TocFile $TocFile -ExtraExcludeDirs $ExtraExcludeDirs
        Set-BFLAddonLink -LinkPath $ClientPath -TargetPath $DeployPath -Type $LinkType -TocFile $TocFile -Force:$Force
    }
}

function Archive-BFLRetiredCompanions {
    param([object]$ClientInfo, [string[]]$InstalledCompanions)

    $addOnsRoot = [IO.Path]::GetFullPath($ClientInfo.AddOnsRoot)
    foreach ($retired in Get-BFLRetiredCompanions) {
        if ($retired.Name -in $InstalledCompanions -or $retired.Replacement -notin $InstalledCompanions) {
            continue
        }

        $oldPath = Join-Path $addOnsRoot $retired.Name
        if (-not (Test-Path -LiteralPath $oldPath)) { continue }
        $replacement = Join-Path $addOnsRoot $retired.Replacement
        $toc = Join-Path $replacement "$($retired.Replacement).toc"
        if ((Get-Content -LiteralPath $toc) -notcontains $retired.Entry -or
            -not (Test-Path -LiteralPath (Join-Path $replacement $retired.Entry) -PathType Leaf)) {
            continue
        }

        $old = Get-Item -LiteralPath $oldPath -Force
        if (-not $old.PSIsContainer -or $old.FullName -ne $oldPath -or
            $old.Parent.FullName -ne $addOnsRoot -or
            (Test-Path -LiteralPath (Join-Path $oldPath '.git')) -or
            -not (Test-Path -LiteralPath (Join-Path $oldPath "$($retired.Name).toc") -PathType Leaf)) {
            throw "Unexpected retired companion: $oldPath"
        }

        $interfaceRoot = Split-Path -Parent $addOnsRoot
        foreach ($path in @($interfaceRoot, $addOnsRoot)) {
            if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Cannot archive a retired companion through a linked parent: $path"
            }
        }
        $archiveRoot = Join-Path $interfaceRoot 'BetterFriendlist-RetiredAddOns'
        Ensure-BFLDirectory $archiveRoot
        if ((Get-Item -LiteralPath $archiveRoot -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Retired companion archive is a link: $archiveRoot"
        }
        $archive = Join-Path $archiveRoot ("$($retired.Name)-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
        Move-Item -LiteralPath $oldPath -Destination $archive
        Write-Host "Archived $($retired.Name) outside AddOns: $archive"
    }
}

function Get-BFLAvailableCompanions {
    param($ClientInfo)

    $ClientInfo.Companions | Where-Object {
        ($qaToc -or $_.Name -ne 'BetterFriendlist_DevTools') -and
        (Test-Path -LiteralPath (Join-Path (Join-Path $sourceRoot $_.Name) $_.TocFile) -PathType Leaf)
    }
}

function Get-BFLCheckoutPayload {
    param($ClientInfo)

    $companionNames = @($ClientInfo.Companions | ForEach-Object Name)
    $payload = [ordered]@{
        main = Get-BFLSourceComponent -Path $sourceRoot -TocFile 'BetterFriendlist.toc' -ExtraExcludeDirs $companionNames
    }
    foreach ($companion in Get-BFLAvailableCompanions $ClientInfo) {
        $key = Get-BFLComponentKey $companion.Name
        $payload[$key] = Get-BFLSourceComponent -Path (Join-Path $sourceRoot $companion.Name) -TocFile $companion.TocFile
    }
    return $payload
}

function Invoke-BFLClientDeployment {
    param($info)

    $companionNames = @($info.Companions | ForEach-Object Name)
    $availableCompanions = @(Get-BFLAvailableCompanions $info)

    switch ($Mode) {
        'CleanCopy' {
            $direct = Test-BFLDirectClientMirrorTarget -Path $info.AddOnPath
            foreach ($companion in $availableCompanions) {
                Install-BFLCleanCopy -From (Join-Path $sourceRoot $companion.Name) -ClientPath $companion.AddOnPath -DeployPath $companion.DeployPath -TocFile $companion.TocFile -Direct $direct
            }
            Install-BFLCleanCopy -From $sourceRoot -ClientPath $info.AddOnPath -DeployPath $info.DeployPath -TocFile 'BetterFriendlist.toc' -Direct $direct -ExtraExcludeDirs $companionNames

            if (-not $qaToc) {
                $qaPath = Join-Path $info.AddOnsRoot 'BetterFriendlist_DevTools'
                if (Test-Path -LiteralPath $qaPath) {
                    $qaItem = Get-Item -LiteralPath $qaPath -Force
                    if ($qaItem.FullName -ne [System.IO.Path]::GetFullPath($qaPath) -or
                        -not (Test-Path -LiteralPath (Join-Path $qaPath 'BetterFriendlist_DevTools.toc') -PathType Leaf)) {
                        throw "Unexpected QA companion at $qaPath"
                    }
                    if ($qaItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                        Remove-Item -LiteralPath $qaPath -Force
                    } else {
                        Remove-Item -LiteralPath $qaPath -Recurse -Force
                    }
                }
            }
            Archive-BFLRetiredCompanions -ClientInfo $info -InstalledCompanions @($availableCompanions | ForEach-Object Name)
        }
        'Link' {
            Set-BFLAddonLink -LinkPath $info.AddOnPath -TargetPath $sourceRoot -Type $LinkType -Force:$Force
            foreach ($companion in $availableCompanions) {
                Set-BFLAddonLink -LinkPath $companion.AddOnPath -TargetPath (Join-Path $sourceRoot $companion.Name) -Type $LinkType -TocFile $companion.TocFile -Force:$Force
            }
            Archive-BFLRetiredCompanions -ClientInfo $info -InstalledCompanions @($availableCompanions | ForEach-Object Name)
        }
        'Zip' {
            if ([string]::IsNullOrWhiteSpace($Zip)) {
                throw '-Zip is required for Zip mode.'
            }
            $zipDeploy = Expand-BFLReleaseZip `
                -ZipPath $Zip `
                -To $info.DeployPath `
                -Companions @($info.Companions | Where-Object Name -ne 'BetterFriendlist_DevTools') `
                -BFLRoot $rootPath
            Set-BFLAddonLink -LinkPath $info.AddOnPath -TargetPath $info.DeployPath -Type $LinkType -Force:$Force
            foreach ($companion in $info.Companions) {
                if ($zipDeploy.DeployedCompanions -contains $companion.Name) {
                    Set-BFLAddonLink `
                        -LinkPath $companion.AddOnPath `
                        -TargetPath $companion.DeployPath `
                        -Type $LinkType `
                        -TocFile $companion.TocFile `
                        -Force:$Force
                } elseif ($companion.Name -notin (Get-BFLRetiredCompanions | ForEach-Object Name)) {
                    Write-Warning "ZIP does not contain $($companion.Name); companion deployment skipped for $($info.Key)."
                }
            }
            Archive-BFLRetiredCompanions -ClientInfo $info -InstalledCompanions $zipDeploy.DeployedCompanions
            return $zipDeploy.Payload
        }
    }
}

if ($Json -and -not $Verify) { throw '-Json is available with -Verify.' }
$clients = @(Resolve-BFLClients $Client | Select-Object -Unique)
$rootPath = Resolve-BFLRoot $Root
$sourceRoot = [System.IO.Path]::GetFullPath($Source)

# Installations and shared deploy slots can overlap even when -Root or -WowRoot differs.
$mutex = [System.Threading.Mutex]::new($false, 'Global\BetterFriendlistDeployment')
$locked = $false
try {
    try { $locked = $mutex.WaitOne([TimeSpan]::FromMinutes(2)) }
    catch [System.Threading.AbandonedMutexException] { $locked = $true }
    if (-not $locked) { throw 'Another BetterFriendlist deployment is still running.' }

    if ($Verify) {
        $results = @(
            foreach ($clientName in $clients) {
                $info = Get-BFLClientInfo -Client $clientName -Root $rootPath -WowRoot $WowRoot -IncludeRetiredCompanions
                Get-BFLDeploymentVerification -Hub $rootPath -ClientInfo $info
            }
        )
        if ($Json) {
            ConvertTo-Json -InputObject $results -Depth 12
        }
        else {
            foreach ($result in $results) {
                $detail = if ($result.Contains('error')) { " ($($result.error))" } else { '' }
                Write-Host "$($result.client): $($result.verification)$detail"
                if ($result.receipt) {
                    Write-Host "  $($result.receipt.mode) from $($result.receipt.sourcePath) at $($result.receipt.timestampUtc)"
                }
            }
        }
        return
    }

    $sourcePath = $Source
    if ($Mode -eq 'Zip') {
        if ([string]::IsNullOrWhiteSpace($Zip)) { throw '-Zip is required for Zip mode.' }
        $sourcePath = $Zip
    }
    $available = @(
        foreach ($clientName in $clients) {
            $info = Get-BFLClientInfo -Client $clientName -Root $rootPath -WowRoot $WowRoot -IncludeRetiredCompanions
            if (Test-Path -LiteralPath $info.ClientRoot -PathType Container) {
                $info
            }
            elseif ($Client -contains 'all') {
                Write-Host "Skipping missing client $($info.Key): $($info.ClientRoot)"
            }
            else {
                throw "Requested client $($info.Key) is missing: $($info.ClientRoot)"
            }
        }
    )
    if ($available.Count -eq 0) { throw 'No requested BetterFriendlist clients are installed.' }
    $sourceIdentity = $null
    $sourceSnapshot = $null
    foreach ($info in $available) {
        $directory = Get-BFLReceiptDirectory $rootPath $info
        Ensure-BFLDirectory $directory
        $started = [DateTime]::UtcNow
        $receiptPath = Join-Path $directory ($started.ToString("yyyyMMdd'T'HHmmss.fffffff'Z'") + "-$([Guid]::NewGuid().ToString('N')).json")
        $receipt = [ordered]@{
            schemaVersion = 1
            client = $info.Key
            clientRoot = $info.ClientRoot
            sourcePath = $sourcePath
            mode = $Mode
            qaBuild = [bool]$QABuild
            status = 'started'
            startedUtc = $started.ToString('o')
            timestampUtc = $started.ToString('o')
        }
        Write-BFLDeploymentReceipt -Path $receiptPath -Receipt $receipt
        try {
            # Record an attempted build even when the archive or QA inputs are missing.
            if ($null -eq $sourceIdentity) {
                $sourceIdentity = Get-BFLDeploySourceIdentity -Path $sourcePath -Mode $Mode
                if ($QABuild) { $qaToc = Get-BFLQAToc -SourceRoot $sourceRoot }
            }
            foreach ($key in $sourceIdentity.Keys) { $receipt[$key] = $sourceIdentity[$key] }
            if ($Mode -ne 'Zip' -and $null -eq $sourceSnapshot) {
                $sourceSnapshot = Get-BFLCheckoutPayload $info
            }
            $zipSnapshot = Invoke-BFLClientDeployment $info
            if ($Mode -eq 'Zip') { $sourceSnapshot = $zipSnapshot }
            $receipt.companionPackageIncluded = $sourceSnapshot.Contains('menuBridge')
            $receipt.components = Get-BFLInstalledPayload $info
            $currentIdentity = Get-BFLDeploySourceIdentity -Path $sourcePath -Mode $Mode
            if ((ConvertTo-Json -InputObject $sourceIdentity -Compress) -ne (ConvertTo-Json -InputObject $currentIdentity -Compress)) {
                throw 'Deployment source identity changed during deployment.'
            }
            $receipt.sourcePayloadFingerprint = Get-BFLPayloadFingerprint $sourceSnapshot
            if ($Mode -ne 'Zip') {
                $currentSnapshot = Get-BFLCheckoutPayload $info
                if ($receipt.sourcePayloadFingerprint -ne (Get-BFLPayloadFingerprint $currentSnapshot)) {
                    throw 'Deployment source files changed during deployment.'
                }
            }
            foreach ($component in $sourceSnapshot.Keys) {
                if (-not $receipt.components.Contains($component) -or -not $receipt.components[$component].present -or
                    $sourceSnapshot[$component].fingerprint -ne $receipt.components[$component].fingerprint) {
                    throw "Deployed $component files differ from the source snapshot."
                }
            }
            $unexpected = @(
                foreach ($companion in $info.Companions) {
                    $key = Get-BFLComponentKey $companion.Name
                    if ($receipt.components.Contains($key) -and $receipt.components[$key].present -and
                        -not $sourceSnapshot.Contains($key)) {
                        $companion.Name
                    }
                }
            )
            if ($unexpected.Count) {
                throw "Installed companions outside the requested build for $($info.Key): $($unexpected -join ', ')"
            }
            $receipt.payloadFingerprint = Get-BFLPayloadFingerprint $receipt.components
            $receipt.status = 'success'
            $receipt.timestampUtc = [DateTime]::UtcNow.ToString('o')
            Write-BFLDeploymentReceipt -Path $receiptPath -Receipt $receipt
            Write-Host "Deployment receipt: $receiptPath"
        }
        catch {
            $receipt.status = 'failed'
            $receipt.error = $_.Exception.Message
            $receipt.timestampUtc = [DateTime]::UtcNow.ToString('o')
            Write-BFLDeploymentReceipt -Path $receiptPath -Receipt $receipt
            throw
        }
    }
}
finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
