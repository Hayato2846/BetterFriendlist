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
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\BFL-Paths.ps1"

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
if ($QABuild) {
    if ($Mode -ne 'CleanCopy') {
        throw '-QABuild is available with -Mode CleanCopy.'
    }
    $qaSource = Assert-BFLAddonRootByToc -Path $Source -TocFile 'BetterFriendlist.toc'
    $qaToc = Get-BFLQAToc -SourceRoot $qaSource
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

    $excludeDirs = @(
        '.git', '.github', '.vscode', '.codex-worktrees', '.ai-context',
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

    Remove-BFLExcludedArtifacts -DestinationRoot $DestinationRoot -ExcludeDirs $excludeDirs -ExcludeFiles $excludeFiles

    $args = @(
        $SourceRoot, $DestinationRoot,
        '/MIR',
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
        Copy-BFLAddon -From $candidateRoot -To $To -BFLRoot $BFLRoot -ExtraExcludeDirs @($Companions | ForEach-Object Name)

        $deployedCompanions = @()
        foreach ($companion in $Companions) {
            $companionRoot = Find-BFLAddonRootInExpandedZip -TempRoot $tempRoot -TocFile $companion.TocFile
            if ($companionRoot) {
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

$clients = Resolve-BFLClients $Client
$rootPath = Resolve-BFLRoot $Root
$sourceRoot = [System.IO.Path]::GetFullPath($Source)
foreach ($clientName in $clients) {
    $info = Get-BFLClientInfo -Client $clientName -Root $rootPath -WowRoot $WowRoot -IncludeRetiredCompanions

    if (-not (Test-Path -LiteralPath $info.ClientRoot)) {
        Write-Host "Skipping missing client $($info.Key): $($info.ClientRoot)"
        continue
    }

    $companionNames = @($info.Companions | ForEach-Object Name)
    $availableCompanions = @($info.Companions | Where-Object {
        ($qaToc -or $_.Name -ne 'BetterFriendlist_DevTools') -and
        (Test-Path -LiteralPath (Join-Path (Join-Path $sourceRoot $_.Name) $_.TocFile) -PathType Leaf)
    })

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
        }
    }
}
