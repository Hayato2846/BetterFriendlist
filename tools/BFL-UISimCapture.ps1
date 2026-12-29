#requires -Version 7.2
[CmdletBinding()]
param(
    [ValidatePattern('^[a-z0-9_]+$')]
    [string]$Profile = 'friends_headers_i18n',
    [ValidateSet('friends', 'nickname_hint', 'tag_editor', 'settings_feedback', 'classic_settings')]
    [string]$Scenario = 'friends',
[ValidateSet('normal', 'narrow', 'modern-collapsed', 'modern-expanded', 'legacy-collapsed', 'legacy-expanded', 'settings', 'settings-dark-de', 'narrow-dark-de', 'stacked', 'tag-picker', 'custom', 'custom-picker', 'groups', 'groups-narrow', 'group-headers', 'group-headers-narrow', 'theme', 'format', 'format-presets', 'format-presets-narrow', 'help', 'performance', 'popup', 'input', 'window-fonts', 'resize', 'docking', 'scale', 'scale-narrow', 'scroll', 'scroll-narrow', 'skin-tabs', 'skin-hover', 'skin-footer', 'input-layer', 'format-narrow', 'scrollbars', 'scrollbars-narrow', 'filters', 'filters-narrow', 'diagnostics', 'diagnostics-narrow', 'diagnostics-warning', 'diagnostics-warning-narrow', 'behavior', 'behavior-narrow', 'notifications', 'notifications-narrow', 'eui-title', 'eui-title-narrow')]
    [string]$Variant,
    [ValidateSet(0,500,550,599,600)]
    [int]$StressCount = 0,
    [switch]$StressInteractions,
    [ValidateSet('enUS','deDE','frFR','itIT','esES','esMX','ptBR','ruRU','koKR','zhCN','zhTW')]
    [string]$StressLocale = 'enUS',
    [ValidateRange(75,115)][int]$StressScale = 100,
    [ValidateRange(0,100)][int]$StressScroll = 0,
    [string]$SimulatorHome,
    [string]$WowRoot,
    [string]$AddonSource,
    [string]$OutputDirectory,
    [string[]]$ExtraAddonPath = @(),
    [switch]$CheckRuntime,
    [switch]$RawTextAlignment,
    [ValidateSet('left', 'right')]
    [string]$SideTabPosition,
    [ValidateSet('modern', 'legacy', 'table')]
    [string]$InterfaceStyle,
    [ValidateSet('blizzard', 'dark', 'custom')]
    [string]$SideTabTheme,
    [switch]$ShowFriendTabSettings,
    [switch]$ShowTableSettings,
    [switch]$ShowSelfAndColumnFonts,
    [switch]$ShowFriendDrag,
    [switch]$ShowBorrowedSearchSkin,
    [ValidateSet('blizzard', 'dark', 'custom', 'ellesmereui', 'elvui')]
    [string]$FriendDragTheme = 'blizzard',
    [switch]$Fade,
    [ValidateNotNullOrEmpty()]
    [ValidateScript({
        [void][regex]::new($_)
        $true
    })]
    [string[]]$LogPattern
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/BFL-Paths.ps1"

function Copy-CaptureTree {
    param([string]$Source, [string]$Destination)

    $copyLog = & robocopy $Source $Destination /E /XJ /R:0 /W:0 /NFL /NDL /NJH /NJS /NP 2>&1
    if ($LASTEXITCODE -ge 8) {
        throw "Could not stage '$Source' in '$Destination'. $($copyLog -join ' ')"
    }
}

if (-not $AddonSource) { $AddonSource = Split-Path -Parent $PSScriptRoot }
$source = Assert-BFLAddonRoot $AddonSource
$bflRoot = Resolve-BFLRoot
$wowRoot = Resolve-BFLWowRoot $WowRoot
$variants = @('normal', 'narrow')
if ($ShowSelfAndColumnFonts -and -not $InterfaceStyle) {
    throw '-ShowSelfAndColumnFonts requires an interface style.'
}
$crop = '600x850+30+20'
if ($Fade -and $Scenario -ne 'nickname_hint') {
    throw '-Fade requires the nickname_hint scenario.'
}
if ($ShowFriendTabSettings -or $ShowTableSettings -or $Scenario -eq 'classic_settings') { $crop = '1600x900+0+0' }
if ($InterfaceStyle -eq 'table' -and -not $ShowTableSettings) { $crop = '1000x850+30+20' }
if ($Scenario -eq 'nickname_hint') {
    $variants = @('modern-collapsed', 'modern-expanded', 'legacy-collapsed', 'legacy-expanded')
    $crop = '850x850+30+20'
}
if ($Scenario -eq 'tag_editor') {
    $variants = @('normal', 'stacked', 'narrow', 'narrow-dark-de', 'tag-picker', 'custom', 'custom-picker', 'settings', 'settings-dark-de')
    $crop = '1600x900+0+0'
}
if ($Scenario -eq 'settings_feedback') {
    $variants = @('groups', 'groups-narrow', 'group-headers', 'group-headers-narrow', 'theme', 'format', 'format-presets', 'format-presets-narrow', 'help', 'performance', 'narrow', 'popup', 'input', 'window-fonts', 'resize', 'docking', 'scale', 'scale-narrow', 'scroll', 'scroll-narrow', 'skin-tabs', 'skin-hover', 'skin-footer', 'input-layer', 'format-narrow', 'scrollbars', 'scrollbars-narrow', 'filters', 'filters-narrow', 'diagnostics', 'diagnostics-narrow', 'diagnostics-warning', 'diagnostics-warning-narrow', 'behavior', 'behavior-narrow', 'notifications', 'notifications-narrow', 'eui-title', 'eui-title-narrow')
    $crop = '1600x900+0+0'
}
if ($Variant) {
    if ($Variant -notin $variants) {
        throw "Variant '$Variant' does not belong to scenario '$Scenario'. Available variants: $($variants -join ', ')."
    }
    $variants = @($Variant)
}
if (-not $SimulatorHome) {
    $SimulatorHome = Join-Path $bflRoot 'references/wow-ui-sim-v0.1.40'
}
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $bflRoot 'diagnostics/bfl-ui-tests'
}
$simulator = Join-Path ([IO.Path]::GetFullPath($SimulatorHome)) 'wow-sim.exe'
$SimulatorHome = Split-Path -Parent $simulator
$seed = Join-Path $SimulatorHome 'blizzard-cache/AddOns'
$provenanceFile = '.wow-ui-sim-blizzard-ui-provenance'
$completeFile = '.wow-ui-sim-blizzard-ui-complete'
foreach ($required in @($simulator, (Join-Path $seed $provenanceFile), (Join-Path $seed $completeFile))) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
        throw "Missing simulator kit file '$required'. Use the prepared Windows Retail v0.1.40 kit with -SimulatorHome."
    }
}
if (-not (Test-Path -LiteralPath (Join-Path $wowRoot 'Data/data') -PathType Container)) {
    throw "WoW game data is missing under '$wowRoot'. Specify the install root with -WowRoot."
}

$localCache = Join-Path $env:LOCALAPPDATA 'wow-ui-sim/blizzard-ui/retail/AddOns'
$localProvenance = Join-Path $localCache $provenanceFile
if ((Test-Path -LiteralPath $localProvenance) -and
    ([IO.File]::ReadAllText($localProvenance) -cne [IO.File]::ReadAllText((Join-Path $seed $provenanceFile)))) {
    throw "The Windows Retail simulator cache already belongs to a different build at '$localCache'. Run in the Codex sandbox with a fresh local cache."
}
Copy-CaptureTree $seed $localCache

$runLabel = if ($Scenario -eq 'friends') { $Profile } else { $Scenario }
$runName = "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$runLabel-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$run = Join-Path ([IO.Path]::GetFullPath($OutputDirectory)) $runName
$addons = Join-Path $run 'AddOns'
$staging = Join-Path $addons 'BetterFriendlist'
$emptyImport = Join-Path $run 'empty-import'
Ensure-BFLDirectory $staging
Ensure-BFLDirectory $emptyImport
Write-Host "[BFL UI] Capturing $runLabel in $run"

Get-ChildItem -LiteralPath $source -File | Where-Object Extension -in '.lua', '.xml', '.toc' |
    Copy-Item -Destination $staging
foreach ($folder in 'Data', 'Icons', 'Libs', 'Locales', 'Modules', 'Textures', 'UI', 'Utils') {
    Copy-CaptureTree (Join-Path $source $folder) (Join-Path $staging $folder)
}
$companionAddons = @(Get-BFLCompanionAddonNames | Where-Object { $_ -ne '!BetterFriendlist_MenuBridge' })
foreach ($companion in $companionAddons) {
    Copy-CaptureTree (Join-Path $source $companion) (Join-Path $addons $companion)
}

# Only enable the simulator override for fields the current template declares as left-aligned.
$leftAlignedFields = @()
if (-not $RawTextAlignment) {
    $templatePath = Join-Path $addons 'BetterFriendlist_DeferredViews/MainWindowModern.xml'
    if (-not (Test-Path -LiteralPath $templatePath)) { $templatePath = Join-Path $staging 'BetterFriendlist_Modern.xml' }
    [xml]$templates = Get-Content -LiteralPath $templatePath -Raw
    $card = $templates.SelectSingleNode("//*[@name='BFLModernFriendCardTemplate']")
    if ($card) {
        foreach ($field in 'Name', 'Info') {
            if ($card.SelectSingleNode(".//*[local-name()='FontString' and @parentKey='$field' and @justifyH='LEFT']")) {
                $leftAlignedFields += "'$field'"
            }
        }
    }
}

$enableFile = Join-Path $run 'AddOns.txt'
Set-Content -LiteralPath $enableFile -Value 'BetterFriendlist: enabled' -Encoding utf8NoBOM
foreach ($companion in $companionAddons) {
    Add-Content -LiteralPath $enableFile -Value "${companion}: enabled" -Encoding utf8NoBOM
}
foreach ($extraPath in $ExtraAddonPath) {
    $extra = Get-Item -LiteralPath $extraPath
    Copy-CaptureTree $extra.FullName (Join-Path $addons $extra.Name)
    Add-Content -LiteralPath $enableFile -Value "$($extra.Name): enabled" -Encoding utf8NoBOM
}
$scene = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'BFL-UISimCapture.lua') -Raw
if ($CheckRuntime) {
    # Compile every staged Lua file, including the optional QA modules and the
    # bridge (normally omitted from screenshots). Never execute their source here.
    $files = @(Get-ChildItem -LiteralPath $addons, (Join-Path $source '!BetterFriendlist_MenuBridge') -Recurse -File -Filter '*.lua')
    if (-not $files.Count) { throw 'Empty BFL runtime check.' }
    $checks = [Text.StringBuilder]::new()
    foreach ($file in $files) {
        $code = [IO.File]::ReadAllText($file.FullName)
        $delimiter = '===='
        while ($code.Contains("]$delimiter]")) { $delimiter += '=' }
        $name = $file.FullName.Replace('\', '/').Replace("'", "\'")
        [void]$checks.AppendLine("assert(loadstring([${delimiter}[$code]${delimiter}], '@$name'))")
    }
    [void]$checks.AppendLine('BetterFriendlistDB.brokerEnabled = false')
    [void]$checks.AppendLine('assert(BFL:LoadInteractions(true) and BFL.InteractionsReady, "Missing interaction providers")')
    [void]$checks.AppendLine("local bflCheckedFiles = $($files.Count)")
    $scene += "`nassert(bflCheckedFiles == $($files.Count))`nCreateFrame('Frame', 'BFLRuntimeCheckOK$($files.Count)', frame):Hide()"
    $scene = $checks.ToString() + $scene
}
if ($StressCount) {
    if (-not $scene.Contains('local smartFilter, smartID') -or -not $scene.Contains('assert(not narrow or frame:GetWidth()')) {
        throw 'Missing stress fixture insertion point in BFL-UISimCapture.lua.'
    }
    $fixture = Get-Content -LiteralPath "$PSScriptRoot/BFL-StressScene.lua" -Raw
    $post = Get-Content -LiteralPath "$PSScriptRoot/BFL-StressScroll.lua" -Raw
    if ($StressInteractions) {
        $post += "`n" + (Get-Content -LiteralPath "$PSScriptRoot/BFL-StressInteractions.lua" -Raw)
    }
    $scene = $scene.Replace('local smartFilter, smartID', "do`n$fixture`nend`nlocal smartFilter, smartID")
    $scene = $scene.Replace('assert(not narrow or frame:GetWidth()', "$post`nassert(not narrow or frame:GetWidth()")
    $scene = "local stressCount,stressScale,stressScroll = $StressCount,$StressScale/100,$StressScroll/100`n$scene"
    if ($StressLocale -ne 'enUS') {
        $localeText = Get-Content -LiteralPath "$source/Locales/$StressLocale.lua" -Raw
        $scene = "BFL_LOCALE={}; BFL.ConfiguredLocale='$StressLocale'; BFL.Locales={}; assert(loadstring([==[$localeText]==]))('BetterFriendlist',BFL)`n$scene"
    }
}
$germanLocale = Get-Content -LiteralPath (Join-Path $source 'Locales\deDE.lua') -Raw
foreach ($captureVariant in $variants) {
    $narrow = ($captureVariant -eq 'skin-hover' -or $captureVariant -eq 'narrow' -or $captureVariant.EndsWith('-narrow')).ToString().ToLowerInvariant()
    $hintStyle = if ($Scenario -eq 'nickname_hint') { "'$($captureVariant.Split('-')[0])'" } else { 'nil' }
    $hintExpanded = $captureVariant.EndsWith('-expanded').ToString().ToLowerInvariant()
    $hintFade = $Fade.IsPresent.ToString().ToLowerInvariant()
    $targetFrame = if ($ShowTableSettings) { 'UIParent' } else { 'BetterFriendsFrame' }
    $tagScene = 'nil'
    $feedbackScene = 'nil'
    if ($Scenario -eq 'settings_feedback') {
        $feedbackScene = if ($captureVariant -eq 'narrow') { "'performance'" } else { "'$captureVariant'" }
        if ($captureVariant -eq 'scale-narrow') { $feedbackScene = "'scale'" }
        if ($captureVariant -eq 'scroll-narrow') { $feedbackScene = "'scroll'" }
        if ($captureVariant -eq 'scrollbars-narrow') { $feedbackScene = "'scrollbars'" }
        if ($captureVariant -eq 'filters-narrow') { $feedbackScene = "'filters'" }
        if ($captureVariant -eq 'groups-narrow') { $feedbackScene = "'groups'" }
        if ($captureVariant -eq 'group-headers-narrow') { $feedbackScene = "'group-headers'" }
        $targetFrame = if ($captureVariant -eq 'popup') { 'StaticPopup1' } else { 'BetterFriendlistSettingsFrame' }
        if ($captureVariant -eq 'input') { $targetFrame = 'BFLInputDialog' }
        if ($captureVariant -eq 'input-layer') { $targetFrame = 'UIParent' }
        if ($captureVariant -eq 'skin-footer') { $targetFrame = 'BetterFriendsFrame' }
        if ($captureVariant -eq 'format-narrow') { $feedbackScene = "'format'" }
        if ($captureVariant -eq 'format-presets-narrow') { $feedbackScene = "'format-presets'" }
        if ($captureVariant -match '^(diagnostics(?:-warning)?|behavior|notifications|eui-title)(?:-narrow)?$') {
            $feedbackScene = "'$($Matches[1])'"
            if ($Matches[1] -in @('diagnostics-warning', 'notifications')) { $targetFrame = 'UIParent' }
        }
    }
    if ($Scenario -eq 'tag_editor') {
        $tagScene = "'$captureVariant'"
        $targetFrame = switch ($captureVariant) {
            'settings' { 'BetterFriendlistSettingsFrame' }
            'settings-dark-de' { 'BetterFriendlistSettingsFrame' }
            'tag-picker' { 'BetterFriendlistIconSelectorFrame' }
            'custom-picker' { 'BetterFriendlistIconSelectorFrame' }
            default { 'BetterFriendlistFriendTagEditorFrame' }
        }
    }
    $withFrameColor = (@($ExtraAddonPath | Where-Object { (Split-Path $_ -Leaf) -eq 'FrameColor' }).Count -gt 0).ToString().ToLowerInvariant()
    if ($ShowFriendTabSettings) { $targetFrame = 'BetterFriendlistSettingsFrame' }
    if ($Scenario -eq 'classic_settings') { $targetFrame = 'UIParent' }
    if ($ShowFriendDrag) { $targetFrame = 'UIParent' }
    $configuration = "local profile, narrow, leftAlignedFields, hintStyle, hintExpanded, hintFade, tagScene, feedbackScene, withFrameColor = '$Profile', $narrow, {$($leftAlignedFields -join ', ')}, $hintStyle, $hintExpanded, $hintFade, $tagScene, $feedbackScene, $withFrameColor"
    $lua = Join-Path $run "$captureVariant.lua"
    $png = Join-Path $run "$captureVariant.png"
    $log = Join-Path $run "$captureVariant.log"
    $configuration += "`nlocal interfaceStyle = " + $(if ($InterfaceStyle) { "'$InterfaceStyle'" } else { 'nil' })
    $configuration += "`nlocal showTableSettings = $($ShowTableSettings.IsPresent.ToString().ToLowerInvariant())"
    $configuration += "`nlocal showSelfAndColumnFonts = $($ShowSelfAndColumnFonts.IsPresent.ToString().ToLowerInvariant())"
    $configuration += "`nlocal germanLocaleSource = [==[`n$germanLocale]==]"
    $configuration += "`nlocal classicSettings = $(($Scenario -eq 'classic_settings').ToString().ToLowerInvariant())"
    $tabConfiguration = "local sideTabPosition, sideTabTheme, showFriendTabSettings, showFriendDrag, friendDragTheme, showBorrowedSearchSkin = '$SideTabPosition', '$SideTabTheme', $($ShowFriendTabSettings.IsPresent.ToString().ToLowerInvariant()), $($ShowFriendDrag.IsPresent.ToString().ToLowerInvariant()), '$FriendDragTheme', $($ShowBorrowedSearchSkin.IsPresent.ToString().ToLowerInvariant())"
    [IO.File]::WriteAllText($lua, "$configuration`n$tabConfiguration`n$scene")

    $process = [Diagnostics.ProcessStartInfo]::new($simulator)
    $process.UseShellExecute = $false
    $process.CreateNoWindow = $true
    $process.RedirectStandardOutput = $true
    $process.RedirectStandardError = $true
    $process.StandardOutputEncoding = [Text.Encoding]::UTF8
    $process.StandardErrorEncoding = [Text.Encoding]::UTF8
    $process.Environment['WOW_SIM_NO_ERROR_DIALOG'] = '1'
    $process.Environment['WOW_SIM_NO_SOUND'] = '1'
    $process.Environment['WOW_INSTALL_PATH'] = $wowRoot
    $process.Environment['APPDATA'] = Join-Path $run 'appdata'
    $process.Environment['ASSET_RESOLVER_CACHE_DIR'] = Join-Path $SimulatorHome 'asset-cache'
    $process.Environment['WOW_SIM_WTF_PATH'] = $emptyImport
    $process.Environment['WOW_SIM_ADDONS_TXT'] = $enableFile
    $arguments = @('--no-saved-vars', '--addons-path', $addons, '--session-wtf-path',
        (Join-Path $run "session-$captureVariant"), '--exec-lua', "@$lua", 'screenshot', '--png',
        '--width', '1600', '--height', '900', '-f', $targetFrame,
        '--dump-tree', $targetFrame, '--crop', $crop, '-o', $png)
    foreach ($argument in $arguments) {
        $process.ArgumentList.Add($argument)
    }

    $captureLock = [Threading.Mutex]::new($false, 'Local\BFLWoWUISimulator')
    $hasCaptureLock = $false
    $capture = $null
    try {
        try {
            $hasCaptureLock = $captureLock.WaitOne(0)
        } catch [Threading.AbandonedMutexException] {
            $hasCaptureLock = $true
        }
        if (-not $hasCaptureLock) {
            throw 'A BFL simulator capture is already running in this Windows session.'
        }

        # A manually started simulator or a survivor of an interrupted run may
        # not own the capture lock. Leave it alone and skip this capture.
        $running = @(Get-Process -Name 'wow-sim', 'wow-ui-sim' -ErrorAction SilentlyContinue)
        if ($running.Count) {
            throw "A WoW UI Simulator is already running (PID $($running.Id -join ', '))."
        }

        Write-Host "[BFL UI] Rendering $captureVariant"
        $capture = [Diagnostics.Process]::Start($process)
        $stdout = $capture.StandardOutput.ReadToEndAsync()
        $stderr = $capture.StandardError.ReadToEndAsync()
        $finished = $capture.WaitForExit(180000)
        if (-not $finished) {
            $capture.Kill($true)
            $capture.WaitForExit()
        }
        [IO.File]::WriteAllText($log, "$($stderr.GetAwaiter().GetResult())`n$($stdout.GetAwaiter().GetResult())")
        if (-not $finished) {
            throw "The $captureVariant capture timed out after three minutes. See '$log'."
        }
        $failure = Select-String -LiteralPath $log -Pattern '^Lua error:|^\[exec-lua\] error:' | Select-Object -First 1
        if ($failure) { throw "Simulator Lua error in '$log'. $($failure.Line)" }
        if ($CheckRuntime) {
            $result = "BFLRuntimeCheckOK$($files.Count)"
            if (-not (Select-String -LiteralPath $log -SimpleMatch $result -Quiet)) {
                throw "Runtime check did not complete. See '$log'."
            }
            Write-Host "[BFL UI] $result"
        }
        $frame = Select-String -LiteralPath $log -Pattern "^$targetFrame \[Frame\] .* visible " | Select-Object -First 1
        if ($capture.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $png) -or -not $frame -or
            -not (Select-String -LiteralPath $log -SimpleMatch 'BFLUISimCaptureComplete' -Quiet)) {
            throw "The $captureVariant capture did not finish the BFL scene. See '$log'."
        }
        Write-Host "[BFL UI] $($frame.Line.Trim())"
        Write-Host "[BFL UI] $png"
        $imageHash = (Get-FileHash -LiteralPath $png -Algorithm SHA256).Hash
        Write-Host "[BFL UI] $captureVariant PNG SHA256 $imageHash"

        if ($LogPattern) {
            $logMatches = @(Select-String -LiteralPath $log -Pattern $LogPattern -CaseSensitive |
                Select-Object -First 12)
            if ($logMatches.Count -eq 0) {
                Write-Host "[BFL UI] ${captureVariant}: no log matches"
            }
            foreach ($match in $logMatches) {
                Write-Host "[BFL UI] ${captureVariant}:$($match.LineNumber) $($match.Line.Trim())"
            }
        }
    } finally {
        try {
            if ($capture) {
                try {
                    if (-not $capture.HasExited) {
                        $capture.Kill($true)
                        $capture.WaitForExit()
                    }
                } finally {
                    $capture.Dispose()
                }
            }
        } finally {
            if ($hasCaptureLock) { $captureLock.ReleaseMutex() }
            $captureLock.Dispose()
        }
    }
}

# Successful robocopy staging can return 1; only capture failures should fail callers.
$global:LASTEXITCODE = 0
