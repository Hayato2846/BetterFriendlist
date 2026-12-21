#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Prepare', 'Install', 'Archive', 'RestorePerfy')][string]$Action,
    [Parameter(Mandatory)][string]$RunDirectory,
    [string]$BuildRoot,
    [ValidatePattern('^[a-zA-Z0-9._-]+$')][string]$BuildKey = '3.2.1',
    [ValidateSet('Clean', 'GC', 'Peak', 'Startup', 'StartupClean', 'StartupTiming', 'StartupRetained', 'StartupCombined', 'StartupViews', 'StartupWindow', 'First', 'Warm')][string]$Mode = 'Clean',
    [ValidateSet('Friends', 'Settings')][string]$Scenario = 'Friends',
    [ValidateRange(1, 10)][int]$StartupRepeats = 1,
    [ValidateRange(1, 30)][int]$StartupSettleSeconds = 30,
    [switch]$TocBreakdown,
    [switch]$SocialTabs,
    [switch]$LodComparison,
    [string]$WowRoot,
    [string]$LuaLsExe = $env:LUA_LS_EXE
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/BFL-Paths.ps1"
$runDirectory = [IO.Path]::GetFullPath($RunDirectory)
$runFile = Join-Path $runDirectory 'run.json'
$installFile = Join-Path $runDirectory 'installed-utc.txt'
$payload = Join-Path $runDirectory 'AddOns'
$probe = '!!!!!BFLMemoryProbe'
$skill = Join-Path $env:USERPROFILE '.codex/skills/perfy-wow-profiling'
$client = Get-BFLClientInfo -Client retail -WowRoot $WowRoot
$perfyBackup = Join-Path (Split-Path -Parent $runDirectory) 'perfy-before-measurement'

function Set-LuaMarker {
    param([string]$Path, [string]$Anchor, [string]$Mark, [switch]$Before, [string]$Indent = "`t", [string]$ValueExpression)
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $source = [IO.File]::ReadAllText($resolved)
    $anchorPosition = $source.IndexOf($Anchor, [StringComparison]::Ordinal)
    if ($anchorPosition -lt 0 -or $source.LastIndexOf($Anchor, [StringComparison]::Ordinal) -ne $anchorPosition) {
        throw "Expected one measurement anchor '$Anchor' in $Path"
    }
    if ($Before) {
        $position = $source.LastIndexOf([char]10, $anchorPosition) + 1
    } else {
        $position = $source.IndexOf([char]10, $anchorPosition) + 1
        if ($position -eq 0) { throw "Measurement entry point has no body in $Path" }
    }
    $lineBreak = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
    $value = if ($ValueExpression) { ", $ValueExpression" } else { '' }
    $marker = "${Indent}if BFLMemoryProbeMark then BFLMemoryProbeMark('$Mark'$value) end" + $lineBreak
    [IO.File]::WriteAllText($resolved, $source.Insert($position, $marker))
}

function Set-StartupPhaseMarkers {
    param([string]$Main, [string]$Manifest, [switch]$Retained, [switch]$Detailed, [switch]$AllowColdWindow)

    $tocText = [IO.File]::ReadAllText($Manifest)
    $lineBreak = if ($tocText.Contains("`r`n")) { "`r`n" } else { "`n" }
    $anchors = [ordered]@{ 'toc-start' = 'Core.lua' }
    if ($Retained -or $Detailed) {
        $anchors['toc-libraries-end'] = 'Locales\Locales.lua'
        $anchors['toc-locales-end'] = 'Data\ClassColors.lua'
        if ($Detailed) {
            # Keep the original file order and bracket contiguous ranges.
            $anchors['toc-utilities-data-end'] = 'Modules\StreamerMode.lua'
            $anchors['toc-model-end'] = 'Modules\FriendsUI.lua [AllowLoadGameType mainline]'
            $anchors['toc-friends-ui-end'] = 'Modules\NativeFriendsSearch.lua [AllowLoadGameType mainline]'
            $anchors['toc-roster-helpers-end'] = 'Modules\FriendsList.lua'
            $anchors['toc-friends-list-end'] = 'Modules\ClassIconPacks.lua [AllowLoadGameType mainline]'
            $anchors['toc-table-end'] = 'Modules\WhoSearches.lua'
            $anchors['toc-who-end'] = 'Modules\IgnoreList.lua'
            $anchors['toc-social-menus-end'] = 'Modules\GuildRosterData.lua'
            $anchors['toc-guild-end'] = 'Modules\SettingsComponents.lua'
            $anchors['toc-settings-sync-end'] = 'Modules\RaidFrame.lua'
            $anchors['toc-raid-end'] = 'BetterFriendlist_QuickJoin.xml [AllowLoadGameType mainline]'
            if (-not $tocText.Contains($anchors['toc-raid-end'])) {
                $anchors['toc-raid-end'] = 'Modules\QuickJoin.lua [AllowLoadGameType mainline]'
            }
            $anchors['toc-quick-join-end'] = 'Modules\AtrocitySkin.lua'
            $anchors['toc-integrations-end'] = 'BetterFriendlist.lua'
        }
        $anchors['toc-main-xml-start'] = 'BetterFriendlist.xml [AllowLoadGameType mainline]'
        $anchors['toc-main-xml-end'] = 'BetterFriendlist_InviteTemplates.xml'
    }
    $priorPosition = -1
    foreach ($phase in $anchors.Keys) {
        $anchor = [regex]::Matches($tocText, ('(?m)^' + [regex]::Escape($anchors[$phase]) + '(?=\r?$)'))
        if ($anchor.Count -ne 1 -or $anchor[0].Index -le $priorPosition) {
            throw "Expected one TOC anchor in load order for $phase"
        }
        $priorPosition = $anchor[0].Index
        $markerFile = "BFLStartup-$phase.lua"
        [IO.File]::WriteAllText((Join-Path $Main $markerFile), "if BFLMemoryProbeMark then BFLMemoryProbeMark('$phase') end")
        $tocText = $tocText.Insert($anchor[0].Index, "$markerFile$lineBreak")
    }
    [IO.File]::WriteAllText((Join-Path $Main 'BFLStartup-toc-end.lua'), "if BFLMemoryProbeMark then BFLMemoryProbeMark('toc-end') end")
    [IO.File]::WriteAllText($Manifest, ($tocText.TrimEnd("`r", "`n") + $lineBreak + "BFLStartup-toc-end.lua$lineBreak"))

    $core = Join-Path $Main 'Core.lua'
    Set-LuaMarker $core 'if addonName == ADDON_NAME then' 'core-init-start' -Indent "`t`t`t"
    Set-LuaMarker $core 'elseif addonName == "Blizzard_FriendsFrame" then' 'core-init-end' -Before -Indent "`t`t`t"
    $friendsUI = Join-Path $Main 'Modules/FriendsUI.lua'
    if (-not $AllowColdWindow -or (Select-String -Quiet -SimpleMatch -LiteralPath $friendsUI -Pattern 'self:ApplyEffectiveStyle("initialize")')) {
        Set-LuaMarker $friendsUI 'self:ApplyEffectiveStyle("initialize")' 'style-init-start' -Before -Indent "`t`t"
        Set-LuaMarker $friendsUI 'self:ApplyEffectiveStyle("initialize")' 'style-init-end' -Indent "`t`t"
    }
    if (-not $Retained) {
        Set-LuaMarker $core '-- Initialize all modules' 'modules-init-start' -Before -Indent "`t`t`t"
        Set-LuaMarker $core 'BFL.modulesInitialized = true' 'modules-init-end' -Indent "`t`t`t"
        Set-LuaMarker $core '-- Check for native event callbacks (12.0.0+)' 'core-login-start' -Before -Indent "`t`t"
        Set-LuaMarker $core 'elseif event == "PLAYER_ENTERING_WORLD" then' 'core-login-end' -Before -Indent "`t`t"
        $raid = Join-Path $Main 'Modules/RaidFrame.lua'
        Set-LuaMarker $raid 'self:InitializeMemberButtons()' 'raid-buttons-start' -Before
        Set-LuaMarker $raid 'self:InitializeMemberButtons()' 'raid-buttons-end'
    }
    return @($anchors.Keys) + 'toc-end'
}

function Copy-Addon {
    param([string]$From, [string]$To)
    if ((Test-Path -LiteralPath $To) -and ((Get-Item -LiteralPath $To -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Cannot mirror onto an AddOn link: $To"
    }
    # Staged run markers can have different IDs with identical timestamps and sizes.
    $output = & robocopy $From $To /MIR /IS /IT /XJ /R:1 /W:0 /NFL /NDL /NJH /NJS /NP 2>&1
    if ($LASTEXITCODE -ge 8) { throw ('Could not mirror {0} to {1}: {2}' -f $From, $To, ($output -join ' ')) }
    $global:LASTEXITCODE = 0
}

if ($Action -eq 'RestorePerfy') {
    if (-not (Test-Path -LiteralPath (Join-Path $perfyBackup '!!!Perfy.toc') -PathType Leaf)) {
        throw "Perfy backup is missing: $perfyBackup"
    }
    Copy-Addon $perfyBackup (Join-Path $client.AddOnsRoot '!!!Perfy')
    return
}

if ($Action -eq 'Prepare') {
    if (-not $BuildRoot) { throw '-BuildRoot is required for Prepare.' }
    if ($LodComparison) { $SocialTabs = $true }
    if ($SocialTabs -and ($Mode -ne 'StartupWindow' -or $Scenario -ne 'Friends')) {
        throw '-SocialTabs requires the combined Friends window mode.'
    }
    if ($StartupSettleSeconds -ne 30 -and $Mode -notin 'StartupRetained', 'StartupCombined', 'StartupViews', 'StartupWindow') {
        throw '-StartupSettleSeconds applies to StartupRetained, StartupCombined and StartupViews runs.'
    }
    if (Test-Path -LiteralPath $runDirectory) { throw "Run already exists: $runDirectory" }
    $cleanAddOns = Join-Path ([IO.Path]::GetFullPath($BuildRoot)) '_retail_/Interface/AddOns'
    if (-not (Test-Path -LiteralPath (Join-Path $cleanAddOns 'BetterFriendlist/BetterFriendlist.toc') -PathType Leaf)) {
        throw "Expected a staged Retail CleanCopy in $cleanAddOns"
    }
    $id = [guid]::NewGuid().ToString('N')
    $traceMode = $Mode -in 'Startup', 'First', 'Warm'
    [void](New-Item -ItemType Directory -Path $payload)
    $addonFolders = @(Get-ChildItem -LiteralPath $cleanAddOns -Directory | Where-Object {
        ($_.Name -eq 'BetterFriendlist' -or $_.Name -eq '!BetterFriendlist_MenuBridge' -or $_.Name -like 'BetterFriendlist_*') -and
        $_.Name -ne 'BetterFriendlist_DevTools'
    })
    foreach ($addon in $addonFolders) { Copy-Addon $addon.FullName (Join-Path $payload $addon.Name) }
    $main = Join-Path $payload 'BetterFriendlist'
    $toc = Join-Path $main 'BetterFriendlist.toc'
    $header = Get-Content -LiteralPath $toc -TotalCount 1
    $familyCount = $addonFolders.Count
    $brokerLayout = if (Test-Path -LiteralPath (Join-Path $payload 'BetterFriendlist_Brokers') -PathType Container) {
        'companion'
    } else { 'integrated' }
    $brokerRoot = if ($brokerLayout -eq 'companion') { Join-Path $payload 'BetterFriendlist_Brokers' } else { $main }
    $brokerToc = Get-Content -LiteralPath (Join-Path $brokerRoot "$(Split-Path -Leaf $brokerRoot).toc")
    foreach ($module in 'Modules\Broker.lua', 'Modules\GuildBroker.lua') {
        if ($module -notin $brokerToc -or -not (Test-Path -LiteralPath (Join-Path $brokerRoot $module) -PathType Leaf)) {
            throw "Missing $brokerLayout broker module in measurement payload: $module"
        }
        if ($brokerLayout -eq 'companion' -and $module -in (Get-Content -LiteralPath $toc)) {
            throw "Both integrated and separate broker modules are installed: $module"
        }
    }
    $probePath = Join-Path $payload $probe
    [void](New-Item -ItemType Directory -Path $probePath)
    Copy-Item -LiteralPath "$PSScriptRoot/BFL-MemoryProbe/Probe.lua" -Destination $probePath
    $probeFiles = @($header, '## Title: BFL Memory Probe', '## SavedVariables: BFLMemoryProbeExport', 'Config.lua')
    if ($Mode -eq 'StartupViews') {
        Copy-Item -LiteralPath "$PSScriptRoot/BFL-MemoryProbe/Views.lua" -Destination $probePath
        $probeFiles += 'Views.lua'
    }
    $splitTabs = $false
    $sharedTabs = $false
    if ($SocialTabs) {
        $splitCount = @('BetterFriendlist_RAFView', 'BetterFriendlist_RaidView', 'BetterFriendlist_QuickJoinView' |
            Where-Object { Test-Path -LiteralPath (Join-Path $payload $_) -PathType Container }).Count
        if ($splitCount -ne 0 -and $splitCount -ne 3) { throw 'The social tab payload has missing companions.' }
        $splitTabs = $splitCount -eq 3
        $sharedTabs = Test-Path -LiteralPath (Join-Path $payload 'BetterFriendlist_SocialViews/BetterFriendlist_SocialViews.toc') -PathType Leaf
        if ($sharedTabs -and $splitTabs) { throw 'Both shared and separate social tabs are installed.' }
        if ($LodComparison -and -not ($sharedTabs -or $splitTabs)) { throw 'Unknown social companion layout.' }
        if ($LodComparison) {
            $expected = if ($splitTabs) { 20 } elseif ($brokerLayout -eq 'companion') { 12 } else { 11 }
            if ($familyCount -ne $expected) { throw "Expected $expected BetterFriendlist folders, found $familyCount." }
        }
        Copy-Item -LiteralPath "$PSScriptRoot/BFL-MemoryProbe/SocialTabs.lua" -Destination $probePath
        $probeFiles += 'SocialTabs.lua'
    }
    if ($LodComparison) {
        Copy-Item -LiteralPath "$PSScriptRoot/BFL-MemoryProbe/LodComparison.lua" -Destination $probePath
        $probeFiles += 'LodComparison.lua'
    }
    Set-Content -LiteralPath (Join-Path $probePath "$probe.toc") -Encoding utf8NoBOM -Value ($probeFiles + 'Probe.lua')
    $tocText = [IO.File]::ReadAllText($toc) -creplace '(?m)^## OptionalDeps: ', "## OptionalDeps: $probe, "
    [IO.File]::WriteAllText($toc, $tocText)
    $frameSource = Join-Path $main 'BetterFriendlist.lua'
    $bundleMarker = "if BFLMemoryProbeMark then BFLMemoryProbeMark('bundle-loaded', '$id') end"
    [IO.File]::WriteAllText($frameSource, $bundleMarker + [Environment]::NewLine + [IO.File]::ReadAllText($frameSource))
    $tocMarks = @()
    if ($Mode -in 'StartupTiming', 'StartupRetained', 'StartupCombined', 'StartupViews', 'StartupWindow') {
        $tocMarks = @(Set-StartupPhaseMarkers $main $toc -Retained:($Mode -eq 'StartupRetained') -Detailed:$TocBreakdown -AllowColdWindow:($Mode -eq 'StartupWindow'))
        if ($Mode -eq 'StartupViews') {
            Set-LuaMarker (Join-Path $main 'Modules/FriendsUI.lua') 'function FriendsUI:SelectSection(sectionID)' 'view-selected' -ValueExpression 'sectionID'
        }
    }
    if ($Mode -eq 'StartupWindow' -or $Mode -notin 'Startup', 'StartupClean', 'StartupTiming', 'StartupRetained', 'StartupCombined', 'StartupViews') {
        Set-LuaMarker $frameSource 'function ShowBetterFriendsFrame(tabIndex, topTabIndex)' 'friends-open'
        $rosterSource = Join-Path $main 'Modules/FriendsList.lua'
        Set-LuaMarker $rosterSource 'function FriendsList:FinishRosterRefresh(ignoreVisibility)' 'roster-complete'
        if (Select-String -Quiet -SimpleMatch -LiteralPath $rosterSource -Pattern 'function FriendsList:RenderReusedRoster()') {
            Set-LuaMarker $rosterSource 'function FriendsList:RenderReusedRoster()' 'roster-reused'
        }
        if ($Mode -ne 'StartupWindow') {
            Set-LuaMarker (Join-Path $main 'Modules/Settings.lua') 'function Settings:ShowLegacy(categoryID, focusSection)' 'settings-open'
        }
    }
    $luaTocMarks = ($tocMarks | ForEach-Object { "'$_'" }) -join ', '
    Set-Content -LiteralPath (Join-Path $probePath Config.lua) -Encoding utf8NoBOM -Value @(
        'local _, ns = ...', "ns.run = { id = '$id', buildKey = '$BuildKey', mode = '$Mode', scenario = '$Scenario', startupRepeats = $StartupRepeats, startupSettleSeconds = $StartupSettleSeconds, socialTabs = $($SocialTabs.IsPresent.ToString().ToLowerInvariant()), socialTabsSeparated = $($splitTabs.ToString().ToLowerInvariant()), sharedTabs = $($sharedTabs.ToString().ToLowerInvariant()), lodComparison = $($LodComparison.IsPresent.ToString().ToLowerInvariant()), tocMarks = { $luaTocMarks } }"
        "ns.run.brokerLayout = '$brokerLayout'"
        "ns.run.familyCount = $familyCount"
    )
    if ($traceMode) {
        $perfyPath = Join-Path $payload '!!!Perfy'
        Copy-Addon (Join-Path $skill 'assets/!!!Perfy') $perfyPath
        $perfyToc = Join-Path $perfyPath '!!!Perfy.toc'
        $perfyTocText = [IO.File]::ReadAllText($perfyToc) -creplace '(?m)^## Interface:[^\r\n]*', $header
        [IO.File]::WriteAllText($perfyToc, $perfyTocText)
        if ($Mode -eq 'Startup') {
            $startup = Join-Path $perfyPath 'TraceLoadingScreen.lua'
            $startupText = [IO.File]::ReadAllText($startup) -creplace '(?m)^--Perfy_Start\(\)', 'Perfy_Start()'
            # Startup recording begins before WoW restores Perfy's SavedVariables.
            # Discard the restored export at the first stop so old function IDs cannot collide.
            $startupStop = [regex]'(?m)^(\t+)Perfy_Stop\(\)(?=\r?$)'
            if (-not $startupStop.IsMatch($startupText)) { throw 'Perfy startup stop hook is missing' }
            $lineBreak = if ($startupText.Contains("`r`n")) { "`r`n" } else { "`n" }
            $startupText = $startupStop.Replace($startupText, ('${1}Perfy_Export = {}' + $lineBreak + '$0'), 1)
            [IO.File]::WriteAllText($startup, $startupText)
        }
        $perfySource = Join-Path $runDirectory 'perfy-source'
        Copy-Addon (Join-Path $skill 'assets/perfy-main') $perfySource
        $manifestPaths = @($addonFolders | ForEach-Object { Join-Path $payload "$($_.Name)/$($_.Name).toc" })
        & "$skill/scripts/Invoke-PerfyInstrumentation.ps1" -TocFiles $manifestPaths -PerfyRoot $perfySource -LuaLsExe $LuaLsExe
        if ($LASTEXITCODE -ne 0) { throw 'Perfy instrumentation failed' }
        foreach ($addon in $addonFolders) {
            & python "$skill/scripts/remove_perfy_local_cache.py" (Join-Path $payload $addon.Name)
            if ($LASTEXITCODE -ne 0) { throw "Perfy alias cleanup failed for $($addon.Name)" }
        }
        foreach ($manifest in $manifestPaths) {
            if (-not (Select-String -LiteralPath $manifest -SimpleMatch 'X-Perfy-Instrumented: true' -Quiet)) {
                throw "Perfy did not instrument $manifest"
            }
        }
    }
    [pscustomobject]@{ id=$id; buildKey=$BuildKey; mode=$Mode; scenario=$Scenario; trace=$traceMode; socialTabs=$SocialTabs.IsPresent; socialTabsSeparated=$splitTabs; sharedTabs=$sharedTabs; lodComparison=$LodComparison.IsPresent; brokerLayout=$brokerLayout; familyCount=$familyCount; startupRepeats=$StartupRepeats; startupSettleSeconds=$StartupSettleSeconds; tocMarks=$tocMarks } |
        ConvertTo-Json | Set-Content -LiteralPath $runFile -Encoding utf8NoBOM
    Write-Host "[BFL Memory] Prepared $BuildKey $Scenario $Mode at $runDirectory"
    return
}

$run = Get-Content -LiteralPath $runFile -Raw | ConvertFrom-Json
if ($Action -eq 'Install') {
    if (-not (Test-Path -LiteralPath $client.AddOnsRoot -PathType Container)) {
        throw "Retail AddOns folder is missing: $($client.AddOnsRoot)"
    }
    $perfyTarget = Join-Path $client.AddOnsRoot '!!!Perfy'
    if ($run.trace -and (Test-Path -LiteralPath (Join-Path $perfyTarget '!!!Perfy.toc')) -and
        -not (Test-Path -LiteralPath $perfyBackup)) {
        Copy-Addon $perfyTarget $perfyBackup
    }
    if (-not $run.trace -and (Test-Path -LiteralPath $perfyBackup)) { Copy-Addon $perfyBackup $perfyTarget }
    $stagedAddons = @(Get-ChildItem -LiteralPath $payload -Directory)
    foreach ($addon in $stagedAddons) {
        if ($addon.Name -ne $probe -and $addon.Name -ne '!!!Perfy' -and
            $addon.Name -ne '!BetterFriendlist_MenuBridge' -and $addon.Name -notmatch '^BetterFriendlist(?:_[a-zA-Z0-9]+)?$') {
            throw "Unexpected folder in the measurement payload: $($addon.Name)"
        }
        Copy-Addon $addon.FullName (Join-Path $client.AddOnsRoot $addon.Name)
    }
    # Keep the measured folder inventory identical to a CleanCopy upgrade.
    Move-BFLRetiredCompanions -ClientInfo $client -InstalledCompanions $stagedAddons.Name
    if ($run.mode -eq 'StartupViews' -and -not (Test-Path -LiteralPath (Join-Path $payload 'BetterFriendlist_DeferredViews'))) {
        $deferredManifest = Join-Path $client.AddOnsRoot 'BetterFriendlist_DeferredViews/BetterFriendlist_DeferredViews.toc'
        if (Test-Path -LiteralPath $deferredManifest -PathType Leaf) {
            Rename-Item -LiteralPath $deferredManifest -NewName 'BetterFriendlist_DeferredViews.toc.disabled'
        }
    }
    [DateTime]::UtcNow.ToString('o') | Set-Content -LiteralPath $installFile
    Write-Host '[BFL Memory] Installed. Restart Retail after folder changes. Use /reload for the measurement.'
    return
}

$installedUtc = [DateTime]::Parse((Get-Content -LiteralPath $installFile -Raw).Trim()).ToUniversalTime()
$fileName = "$probe.lua"
$exports = @(Get-ChildItem -LiteralPath $client.SavedVariablesRoot -Directory | ForEach-Object {
    $path = Join-Path $_.FullName "SavedVariables/$fileName"
    if (Test-Path -LiteralPath $path -PathType Leaf) { Get-Item -LiteralPath $path }
} | Where-Object { $_.LastWriteTimeUtc -ge $installedUtc -and (Select-String -LiteralPath $_.FullName -SimpleMatch $run.id -Quiet) })
if ($exports.Count -ne 1) { throw "Expected one fresh export after /reload, found $($exports.Count)." }
$summary = & lua "$PSScriptRoot/BFL-MemoryProbe/Read.lua" $exports[0].FullName $run.id
if ($LASTEXITCODE -ne 0) { throw 'The exported run is incomplete or invalid' }
$summary | Set-Content -LiteralPath (Join-Path $runDirectory 'summary.tsv') -Encoding utf8NoBOM
Copy-Item -LiteralPath $exports[0].FullName -Destination (Join-Path $runDirectory 'probe.lua')
if ($run.trace) {
    $traceFile = @('!!!Perfy.lua', 'Perfy.lua' | ForEach-Object {
        $path = Join-Path $exports[0].DirectoryName $_
        if (Test-Path -LiteralPath $path -PathType Leaf) { Get-Item -LiteralPath $path }
    } | Where-Object LastWriteTimeUtc -ge $installedUtc | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1)
    if ($traceFile.Count -ne 1) { throw 'No fresh Perfy export in the account that ran the probe' }
    $rawTrace = Join-Path $runDirectory 'Perfy.lua'
    Copy-Item -LiteralPath $traceFile[0].FullName -Destination $rawTrace
    & "$skill/scripts/Invoke-PerfyAnalysis.ps1" -SavedVariables $rawTrace -OutDir $runDirectory -PerfyRoot (Join-Path $runDirectory 'perfy-source')
    if ($LASTEXITCODE -ne 0) { throw 'Perfy analysis failed' }
}
$summary
