Set-StrictMode -Version Latest

$script:BFLDefaultRoot = Join-Path $env:USERPROFILE 'Documents\BFL'
$script:BFLDefaultWowRoot = 'C:\Program Files (x86)\World of Warcraft'

function Get-BFLClientMap {
    [ordered]@{
        retail = '_retail_'
        ptr = '_ptr_'
        xptr = '_xptr_'
        beta = '_beta_'
        forever = '_forever_'
        classic_beta = '_classic_beta_'
        classic = '_classic_'
        classic_ptr = '_classic_ptr_'
        classic_era = '_classic_era_'
        anniversary = '_anniversary_'
    }
}

function Resolve-BFLRoot {
    param([string]$Root)

    if ([string]::IsNullOrWhiteSpace($Root)) {
        return $script:BFLDefaultRoot
    }
    return [System.IO.Path]::GetFullPath($Root)
}

function Resolve-BFLWowRoot {
    param([string]$WowRoot)

    if ([string]::IsNullOrWhiteSpace($WowRoot)) {
        return $script:BFLDefaultWowRoot
    }
    return [System.IO.Path]::GetFullPath($WowRoot)
}

function Resolve-BFLClients {
    param([string[]]$Client)

    $map = Get-BFLClientMap
    if (-not $Client -or $Client.Count -eq 0 -or $Client -contains 'all') {
        return @($map.Keys)
    }

    foreach ($name in $Client) {
        if (-not $map.Contains($name)) {
            throw "Unknown client '$name'. Valid values: $($map.Keys -join ', '), all"
        }
    }
    return $Client
}

# Companion AddOns live in repository subfolders and deploy as sibling AddOn folders.
function Get-BFLCompanionAddonNames {
    return @(
        '!BetterFriendlist_MenuBridge', 'BetterFriendlist_DevTools',
        'BetterFriendlist_Settings', 'BetterFriendlist_BuiltinSkin',
        'BetterFriendlist_Interactions', 'BetterFriendlist_DeferredViews', 'BetterFriendlist_DirectoryViews',
        'BetterFriendlist_TableView', 'BetterFriendlist_SocialViews', 'BetterFriendlist_Tools',
        'BetterFriendlist_ExternalSkins'
    )
}

# Keep old package layouts installable. Archive a superseded folder only when
# its replacement actually ships the corresponding entry point.
function Get-BFLRetiredCompanions {
    return @(
        [PSCustomObject]@{ Name = 'BetterFriendlist_Brokers'; Replacement = 'BetterFriendlist'; Entry = @('Modules\Broker.lua', 'Modules\GuildBroker.lua') }
        [PSCustomObject]@{ Name = 'BetterFriendlist_NoteCleanup'; Replacement = 'BetterFriendlist_Settings'; Entry = 'Modules\NoteCleanupWizard.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_RaidTools'; Replacement = 'BetterFriendlist_SocialViews'; Entry = 'Modules\RaidTools.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_Help'; Replacement = 'BetterFriendlist_DeferredViews'; Entry = 'Modules\HelpFrame.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_TimeZones'; Replacement = 'BetterFriendlist_Interactions'; Entry = 'Modules\TimeZones.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_RAFView'; Replacement = 'BetterFriendlist_SocialViews'; Entry = 'RAF.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_RaidView'; Replacement = 'BetterFriendlist_SocialViews'; Entry = 'RaidFrameRenderer.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_QuickJoinView'; Replacement = 'BetterFriendlist_SocialViews'; Entry = 'QuickJoinRenderer.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_ElvUI'; Replacement = 'BetterFriendlist_ExternalSkins'; Entry = 'Modules\ElvUISkin.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_EllesmereUI'; Replacement = 'BetterFriendlist_ExternalSkins'; Entry = 'Modules\EllesmereUISkin.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_MSUF'; Replacement = 'BetterFriendlist_ExternalSkins'; Entry = 'Modules\MSUFSkin.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_IconSelector'; Replacement = 'BetterFriendlist_Tools'; Entry = 'Modules\IconSelector.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_TagEditor'; Replacement = 'BetterFriendlist_Tools'; Entry = 'Modules\FriendTagEditor.lua' }
        [PSCustomObject]@{ Name = 'BetterFriendlist_Onboarding'; Replacement = 'BetterFriendlist_Tools'; Entry = 'Modules\AppearanceOnboardingDialog.lua' }
    )
}

function Get-BFLClientInfo {
    param(
        [Parameter(Mandatory = $true)][string]$Client,
        [string]$Root,
        [string]$WowRoot,
        [switch]$IncludeRetiredCompanions
    )

    $map = Get-BFLClientMap
    if (-not $map.Contains($Client)) {
        throw "Unknown client '$Client'."
    }

    $rootPath = Resolve-BFLRoot $Root
    $wowRootPath = Resolve-BFLWowRoot $WowRoot
    $folderName = $map[$Client]
    $clientRoot = Join-Path $wowRootPath $folderName
    $addOnsRoot = Join-Path $clientRoot 'Interface\AddOns'
    $deployRoot = Join-Path $rootPath "deploy\$Client"
    $deployPath = Join-Path $deployRoot 'BetterFriendlist'
    $companionNames = @(Get-BFLCompanionAddonNames)
    if ($IncludeRetiredCompanions) {
        $companionNames += @(Get-BFLRetiredCompanions | ForEach-Object Name)
    }
    $companions = @(foreach ($name in $companionNames) {
        [PSCustomObject]@{
            Name = $name
            TocFile = "$name.toc"
            AddOnPath = Join-Path $addOnsRoot $name
            DeployPath = Join-Path $deployRoot $name
        }
    })

    [PSCustomObject]@{
        Key = $Client
        FolderName = $folderName
        ClientRoot = $clientRoot
        AddOnsRoot = $addOnsRoot
        AddOnPath = Join-Path $addOnsRoot 'BetterFriendlist'
        DeployPath = $deployPath
        Companions = $companions
        SavedVariablesRoot = Join-Path $clientRoot 'WTF\Account'
    }
}

function Assert-BFLAddonRootByToc {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$TocFile,
        [string]$Label = 'addon root'
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $tocPath = Join-Path $fullPath $TocFile
    if (-not (Test-Path -LiteralPath $tocPath -PathType Leaf)) {
        throw "Not a $Label ($TocFile missing): $fullPath"
    }
    return $fullPath
}

function Assert-BFLAddonRoot {
    param([Parameter(Mandatory = $true)][string]$Path)

    return Assert-BFLAddonRootByToc -Path $Path -TocFile 'BetterFriendlist.toc' -Label 'BetterFriendlist addon root'
}

function Assert-BFLMenuBridgeAddonRoot {
    param([Parameter(Mandatory = $true)][string]$Path)

    return Assert-BFLAddonRootByToc -Path $Path -TocFile '!BetterFriendlist_MenuBridge.toc' -Label 'BetterFriendlist menu bridge addon root'
}

function Ensure-BFLDirectory {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Test-BFLPathUnder {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Root
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
    $fullRoot = [System.IO.Path]::GetFullPath($Root).TrimEnd('\')
    return $fullPath.Equals($fullRoot, [System.StringComparison]::OrdinalIgnoreCase) -or
        $fullPath.StartsWith($fullRoot + '\', [System.StringComparison]::OrdinalIgnoreCase)
}

function Move-BFLRetiredCompanions {
    param([object]$ClientInfo, [string[]]$InstalledCompanions)

    $addOnsRoot = [IO.Path]::GetFullPath($ClientInfo.AddOnsRoot)
    foreach ($retired in Get-BFLRetiredCompanions) {
        if ($retired.Name -in $InstalledCompanions -or
            ($retired.Replacement -ne 'BetterFriendlist' -and $retired.Replacement -notin $InstalledCompanions)) {
            continue
        }

        $oldPath = Join-Path $addOnsRoot $retired.Name
        if (-not (Test-Path -LiteralPath $oldPath)) { continue }
        $replacement = Join-Path $addOnsRoot $retired.Replacement
        $toc = Join-Path $replacement "$($retired.Replacement).toc"
        $entries = (Get-Content -LiteralPath $toc) -replace '\s+\[AllowLoad[^\]]+\]\s*$', ''
        $complete = $true
        foreach ($entry in $retired.Entry) {
            if ($entries -notcontains $entry -or
                -not (Test-Path -LiteralPath (Join-Path $replacement $entry) -PathType Leaf)) {
                $complete = $false
                break
            }
        }
        if (-not $complete) { continue }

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
