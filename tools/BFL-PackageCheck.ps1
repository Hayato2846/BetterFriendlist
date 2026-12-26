$ErrorActionPreference = 'Stop'

Write-Host '[BFL] Git status'
& git --no-optional-locks status --short --branch
if ($LASTEXITCODE -ne 0) { throw "Git status failed with exit code $LASTEXITCODE." }

Write-Host ''
Write-Host '[BFL] Whitespace check'
& git --no-optional-locks diff --check
if ($LASTEXITCODE -ne 0) { throw 'Whitespace check failed in the working tree.' }
& git --no-optional-locks diff --cached --check
if ($LASTEXITCODE -ne 0) { throw 'Whitespace check failed in the index.' }

Write-Host ''
Write-Host '[BFL] Compatibility guard'

$compatApiPattern = 'UIDropDownMenu_|EasyMenu\s*\(|ToggleDropDownMenu\s*\(|MenuUtil\.|UnitPopup_OpenMenu|UnitPopup_ShowMenu'
$compatAllowedPathPatterns = @(
    '^Utils/ClassicCompat\.lua$',
    '^BetterFriendlist_DevTools/Modules/TestSuite\.lua$',
    '^Modules/MenuBridge\.lua$',
    # This standalone test runs Blizzard's native queue helpers in a mocked
    # environment. tools/ is excluded from deployment and release packages.
    '^tools/BFL-ContextMenuSectionsSmoke\.lua$',
    # These smoke tests mock native menu calls within their own Lua environments.
    '^tools/BFL-RaidMenuSmoke\.lua$',
    '^tools/BFL-RulesetLocationSmoke\.lua$'
)

$compatViolations = @()
$luaFiles = & git ls-files --cached --others --exclude-standard '*.lua' | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
if ($LASTEXITCODE -ne 0) { throw 'Failed to enumerate tracked Lua files.' }

Write-Host ''
Write-Host '[BFL] Blizzard global ownership guard'

$blizzardOwnedDataGlobals = @(
    'RAF_NEXT_REWARD_HELP_TEXT',
    'WHO_LIST_SEARCH_INSTRUCTIONS',
    'WHO_LIST_LEVEL_TOOLTIP',
    'FRIENDS_WOW_BACKGROUND_COLOR',
    'FRIENDS_OFFLINE_BACKGROUND_COLOR'
)
$blizzardGlobalWriteViolations = @()
foreach ($file in $luaFiles) {
    $normalizedFile = ($file -replace '\\', '/')
    foreach ($globalName in $blizzardOwnedDataGlobals) {
        $escapedName = [regex]::Escape($globalName)
        $writePatterns = @(
            "\b_G\.$escapedName\s*=",
            "\b_G\[`"$escapedName`"\]\s*=",
            "^\s*$escapedName\s*="
        )
        $matches = Select-String -LiteralPath $file -Pattern $writePatterns -CaseSensitive
        foreach ($match in $matches) {
            $blizzardGlobalWriteViolations += "${normalizedFile}:$($match.LineNumber): $($match.Line.Trim())"
        }
    }
}

if ($blizzardGlobalWriteViolations.Count -gt 0) {
    throw "BFL must not create or overwrite Blizzard-owned data globals. Use BFL namespaced values or direct widget assignment instead. Violations:`n$($blizzardGlobalWriteViolations -join "`n")"
}

Write-Host '[OK] Blizzard-owned data globals are read-only.'

foreach ($file in $luaFiles) {
    $normalizedFile = ($file -replace '\\', '/')
    $isAllowed = $false
    foreach ($allowedPattern in $compatAllowedPathPatterns) {
        if ($normalizedFile -match $allowedPattern) {
            $isAllowed = $true
            break
        }
    }
    if ($isAllowed) {
        continue
    }

    $matches = Select-String -LiteralPath $file -Pattern $compatApiPattern -CaseSensitive
    foreach ($match in $matches) {
        $compatViolations += "${normalizedFile}:$($match.LineNumber): $($match.Line.Trim())"
    }
}

if ($compatViolations.Count -gt 0) {
    throw "Direct Blizzard menu/dropdown API usage must go through Utils\ClassicCompat.lua. Violations:`n$($compatViolations -join "`n")"
}

Write-Host '[OK] Menu and dropdown compatibility APIs are centralized.'

Write-Host ''
Write-Host '[BFL] Atlas compatibility guard'

$atlasApiPattern = 'SetAtlas\s*\(|C_Texture\.GetAtlasInfo|CreateAtlasMarkup|\|A:'
$atlasAllowedPathPatterns = @(
    '^Core\.lua$',
    '^Utils/ClassicCompat\.lua$',
    '^BetterFriendlist_DevTools/Modules/TestSuite\.lua$'
)

$atlasViolations = @()
foreach ($file in $luaFiles) {
    $normalizedFile = ($file -replace '\\', '/')
    $isAllowed = $false
    foreach ($allowedPattern in $atlasAllowedPathPatterns) {
        if ($normalizedFile -match $allowedPattern) {
            $isAllowed = $true
            break
        }
    }
    if ($isAllowed) {
        continue
    }

    $matches = Select-String -LiteralPath $file -Pattern $atlasApiPattern -CaseSensitive
    foreach ($match in $matches) {
        $atlasViolations += "${normalizedFile}:$($match.LineNumber): $($match.Line.Trim())"
    }
}

if ($atlasViolations.Count -gt 0) {
    throw "Direct Blizzard atlas API usage must go through Utils\ClassicCompat.lua. Violations:`n$($atlasViolations -join "`n")"
}

Write-Host '[OK] Atlas compatibility APIs are centralized.'

$classicXmlAtlasFiles = @(
    'BetterFriendlist_Classic.xml',
    'BetterFriendlist_DirectoryViews/Views_Classic.xml',
    'BetterFriendlist_SocialViews/Raid_Classic.xml',
    'BetterFriendlist_InviteTemplates.xml',
    'BetterFriendlist_Settings/BetterFriendlist_Settings_Classic.xml'
)

$classicXmlAtlasViolations = @()
foreach ($file in $classicXmlAtlasFiles) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        continue
    }

    $matches = Select-String -LiteralPath $file -Pattern '\batlas\s*=|\|A:' -CaseSensitive
    foreach ($match in $matches) {
        $normalizedFile = ($file -replace '\\', '/')
        $classicXmlAtlasViolations += "${normalizedFile}:$($match.LineNumber): $($match.Line.Trim())"
    }
}

if ($classicXmlAtlasViolations.Count -gt 0) {
    throw "Classic-loaded XML must not directly reference atlas entries; use runtime texture fallbacks instead. Violations:`n$($classicXmlAtlasViolations -join "`n")"
}

Write-Host '[OK] Classic-loaded XML has no direct atlas dependencies.'

Write-Host ''
Write-Host '[BFL] Project pre-commit check (working tree, read-only)'
$checkerOutput = @(& python Utils/pre-commit-check.py 2>&1)
if ($LASTEXITCODE -ne 0) {
    $checkerOutput | ForEach-Object { Write-Host $_ }
    throw "Project pre-commit check failed with exit code $LASTEXITCODE."
}
$checkerOutput | Select-String -Pattern '\[ERROR\]|\[OK\]|\[WARN\] WARN|All checks'

Write-Host ''
Write-Host '[BFL] Release package metadata'

$pkgmetaPath = Join-Path (Get-Location) '.pkgmeta'
if (-not (Test-Path -LiteralPath $pkgmetaPath -PathType Leaf)) {
    throw '.pkgmeta is missing.'
}

$pkgmetaText = Get-Content -LiteralPath $pkgmetaPath -Raw
$pkgmetaLines = Get-Content -LiteralPath $pkgmetaPath
$ignorePatterns = @()
$inIgnoreBlock = $false

foreach ($line in $pkgmetaLines) {
    if ($line -match '^ignore:\s*$') {
        $inIgnoreBlock = $true
        continue
    }

    if ($inIgnoreBlock -and $line -match '^\S') {
        break
    }

    if ($inIgnoreBlock -and $line -match '^\s*-\s+(.+?)\s*$') {
        $pattern = $Matches[1].Trim()
        if (($pattern.StartsWith('"') -and $pattern.EndsWith('"')) -or
            ($pattern.StartsWith("'") -and $pattern.EndsWith("'"))) {
            $pattern = $pattern.Substring(1, $pattern.Length - 2)
        }
        $ignorePatterns += ($pattern -replace '\\', '/')
    }
}

function Test-PackageIgnoreMatch {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Pattern
    )

    $normalizedPath = ($Path -replace '\\', '/').TrimStart('/')
    $normalizedPattern = ($Pattern -replace '\\', '/').Trim().TrimStart('/')
    if ([string]::IsNullOrWhiteSpace($normalizedPattern)) {
        return $false
    }

    $leafName = [System.IO.Path]::GetFileName($normalizedPath)

    if ($normalizedPath -like $normalizedPattern -or $leafName -like $normalizedPattern) {
        return $true
    }

    if ($normalizedPath.Equals($normalizedPattern, [System.StringComparison]::OrdinalIgnoreCase) -or
        $normalizedPath.StartsWith($normalizedPattern + '/', [System.StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }

    return ($normalizedPath -like "*/$normalizedPattern" -or
        $normalizedPath -like "*/$normalizedPattern/*")
}

$requiredIgnores = @(
    '.git', '.github', '.gitignore', '.pkgmeta', '.agents', '.codex', '.rtk', '.vscode', '.codex-worktrees',
    '.ai-context', 'docs', 'memory-bank', 'old_version', 'plans', 'predecessor',
    'reference', 'tools', '*.md', '*.ps1', '*.py', '*.txt', '*.zip', '*.log',
    '*.bak', '*.lua.bak'
)

$missingRequiredIgnores = @(
    foreach ($required in $requiredIgnores) {
        if (-not ($ignorePatterns | Where-Object {
                    $_.Equals($required, [System.StringComparison]::OrdinalIgnoreCase)
                })) {
            $required
        }
    }
)

if ($missingRequiredIgnores.Count -gt 0) {
    throw "Missing .pkgmeta ignore entries: $($missingRequiredIgnores -join ', ')"
}

$quotedMenuBridgeMoveFolderSourcePattern = '(?m)^\s*["'']BetterFriendlist/!BetterFriendlist_MenuBridge["'']\s*:'
if ($pkgmetaText -match $quotedMenuBridgeMoveFolderSourcePattern) {
    throw '.pkgmeta move-folders source key must not be quoted; BigWigs packager does not strip quotes from keys.'
}

$menuBridgeMoveFolderPattern = '(?m)^\s*BetterFriendlist/!BetterFriendlist_MenuBridge\s*:\s*["'']?!BetterFriendlist_MenuBridge["'']?\s*$'
if ($pkgmetaText -notmatch '(?m)^move-folders:\s*$' -or $pkgmetaText -notmatch $menuBridgeMoveFolderPattern) {
    throw '.pkgmeta must move BetterFriendlist/!BetterFriendlist_MenuBridge to a sibling !BetterFriendlist_MenuBridge addon folder.'
}

$trackedFiles = & git ls-files
if ($LASTEXITCODE -ne 0) { throw 'Failed to enumerate tracked package files.' }
$internalFiles = @(
    foreach ($file in $trackedFiles) {
        $normalizedFile = ($file -replace '\\', '/')
        if ($normalizedFile -match '^(\.github/|\.agents/|\.codex/|\.rtk/|\.vscode/|\.codex-worktrees/|\.ai-context/|docs/|memory-bank/|old_version/|plans/|predecessor/|reference/|tools/|TestData/|BetterFriendlist_DevTools/|Utils/QA\.lua$|Modules/(?:TestSuite|FriendLevelDiagnostics)\.lua$)' -or
            $normalizedFile -match '\.(md|ps1|py|txt|zip|log|bak)$' -or
            $normalizedFile -match '\.lua\.bak$' -or
            $normalizedFile -in @('.gitignore', '.pkgmeta')) {
            $normalizedFile
        }
    }
)

$leakingFiles = @(
    foreach ($file in $internalFiles) {
        $matched = $false
        foreach ($pattern in $ignorePatterns) {
            if (Test-PackageIgnoreMatch -Path $file -Pattern $pattern) {
                $matched = $true
                break
            }
        }

        if (-not $matched) {
            $file
        }
    }
)

if ($leakingFiles.Count -gt 0) {
    throw "Tracked internal files are not ignored by .pkgmeta: $($leakingFiles -join ', ')"
}

Write-Host '[OK] Package metadata excludes tracked internal files.'

Write-Host ''
Write-Host '[BFL] Companion addon metadata'

. "$PSScriptRoot/BFL-ReleaseMetadata.ps1"
Assert-BFLSourceMetadata -Root (Get-Location).Path

$mainTocPath = Join-Path (Get-Location) 'BetterFriendlist.toc'
if (-not (Test-Path -LiteralPath $mainTocPath -PathType Leaf)) {
    throw 'BetterFriendlist.toc is missing.'
}

$mainTocText = Get-Content -LiteralPath $mainTocPath -Raw
if ($mainTocText -match '(?im)^[^#\S]*(?:TestData[\\/]|Utils[\\/]QA\.lua|Modules[\\/](?:TestSuite|FriendLevelDiagnostics)\.lua)') {
    throw 'BetterFriendlist.toc must keep QA tools out of the release load list.'
}
if ($mainTocText -cnotmatch '(?m)^Locales\\enUS\.lua[^\S\r\n]*\r?$') {
    throw 'BetterFriendlist.toc must load the enUS fallback unconditionally.'
}
foreach ($localeFile in Get-ChildItem -LiteralPath 'Locales' -File -Filter '*.lua') {
    if ($localeFile.BaseName -ceq 'enUS' -or $localeFile.BaseName -ceq 'Locales') {
        continue
    }
    $expectedLocaleEntry = [regex]::Escape("Locales\$($localeFile.Name) [AllowLoadTextLocale $($localeFile.BaseName)]")
    $localeEntries = [regex]::Matches($mainTocText, ('(?im)^Locales\\' + [regex]::Escape($localeFile.Name) + '[^\r\n]*'))
    if ($localeEntries.Count -ne 1 -or $localeEntries[0].Value -cnotmatch "^$expectedLocaleEntry\s*$") {
        throw "BetterFriendlist.toc must load $($localeFile.Name) only for $($localeFile.BaseName)."
    }
}
Write-Host '[OK] Release TOC loads the English fallback and the client locale without QA tools.'

if ($mainTocText -notmatch '(?m)^## OptionalDeps:.*!BetterFriendlist_MenuBridge') {
    throw 'BetterFriendlist.toc must list !BetterFriendlist_MenuBridge in OptionalDeps.'
}
if ($mainTocText -notmatch '(?m)^Modules\\MenuBridge\.lua\s*$') {
    throw 'BetterFriendlist.toc must load Modules\MenuBridge.lua.'
}
foreach ($broker in 'Broker', 'GuildBroker') {
    $entry = "Modules\$broker.lua"
    if (-not (Test-Path -LiteralPath $entry -PathType Leaf) -or
        [regex]::Matches($mainTocText, ('(?m)^' + [regex]::Escape($entry) + '\r?$')).Count -ne 1) {
        throw "BetterFriendlist.toc must load $entry exactly once on all clients."
    }
}

$menuBridgeRoot = Join-Path (Get-Location) '!BetterFriendlist_MenuBridge'
$menuBridgeTocPath = Join-Path $menuBridgeRoot '!BetterFriendlist_MenuBridge.toc'
$menuBridgeLuaPath = Join-Path $menuBridgeRoot '!BetterFriendlist_MenuBridge.lua'
if (-not (Test-Path -LiteralPath $menuBridgeTocPath -PathType Leaf)) {
    throw 'Companion TOC is missing: !BetterFriendlist_MenuBridge\!BetterFriendlist_MenuBridge.toc'
}
if (-not (Test-Path -LiteralPath $menuBridgeLuaPath -PathType Leaf)) {
    throw 'Companion Lua is missing: !BetterFriendlist_MenuBridge\!BetterFriendlist_MenuBridge.lua'
}

$menuBridgeTocText = Get-Content -LiteralPath $menuBridgeTocPath -Raw
if ($menuBridgeTocText -match '(?m)^##\s*SavedVariables') {
    throw 'Companion addon must not define SavedVariables.'
}
if ($menuBridgeTocText -notmatch '(?m)^!BetterFriendlist_MenuBridge\.lua\s*$') {
    throw 'Companion TOC must load !BetterFriendlist_MenuBridge.lua.'
}

$menuBridgeLuaText = Get-Content -LiteralPath $menuBridgeLuaPath -Raw
if ($menuBridgeLuaText -notmatch 'BetterFriendlist_MenuBridgeCaptures') {
    throw 'Companion Lua must publish BetterFriendlist_MenuBridgeCaptures for BetterFriendlist import.'
}

$onDemandCompanions = @(Get-BFLCompanionAddonNames | Where-Object { $_ -ne '!BetterFriendlist_MenuBridge' })
$shipped = @($onDemandCompanions | Where-Object { $_ -ne 'BetterFriendlist_DevTools' })
$moved = @([regex]::Matches($pkgmetaText, '(?m)^\s*BetterFriendlist/(BetterFriendlist_\w+):') | ForEach-Object { $_.Groups[1].Value })
if (Compare-Object $shipped $moved) { throw 'Release companion inventory differs from the deployment manifest.' }
foreach ($retired in Get-BFLRetiredCompanions) {
    if (Test-Path -LiteralPath "$($retired.Name)/$($retired.Name).toc") {
        throw "Retired companion TOC still present: $($retired.Name)"
    }
}
foreach ($companion in $onDemandCompanions) {
    $companionTocPath = Join-Path (Join-Path (Get-Location) $companion) "$companion.toc"
    if (-not (Test-Path -LiteralPath $companionTocPath -PathType Leaf)) {
        throw "Companion TOC is missing: $companion\$companion.toc"
    }
    $companionTocText = Get-Content -LiteralPath $companionTocPath -Raw
    if ($companionTocText -notmatch '(?m)^## LoadOnDemand:\s*1\s*$') {
        throw "$companion must be LoadOnDemand."
    }
    if ($companionTocText -notmatch '(?m)^## Dependencies:[ \t]*BetterFriendlist[ \t]*(?:,|\r?$)') {
        throw "$companion must depend on BetterFriendlist."
    }
    if ($companionTocText -match '(?m)^##\s*SavedVariables') {
        throw "$companion must not define SavedVariables."
    }
    $entries = @(Get-Content -LiteralPath $companionTocPath | Where-Object { $_ -match '^\s*[^#\s]' })
    foreach ($line in $entries) {
        $entry = $line.Trim() -replace '\s+\[AllowLoad[^\]]+\]$', ''
        if (-not (Test-Path -LiteralPath (Join-Path $companion $entry) -PathType Leaf)) {
            throw "Missing companion file: $companion/$entry"
        }
    }
    if ($entries.Count -eq 0 -or $entries[0].Trim() -ne 'Namespace.lua') {
        throw "$companion must load Namespace.lua first to share the BetterFriendlist namespace."
    }
    if ($mainTocText -match "(?m)^$([regex]::Escape($companion))\\") {
        throw "BetterFriendlist.toc must not load files from $companion."
    }
    $moveFolderPattern = "(?m)^\s*BetterFriendlist/$([regex]::Escape($companion))\s*:\s*[""']?$([regex]::Escape($companion))[""']?\s*$"
    if ($companion -eq 'BetterFriendlist_DevTools') {
        if ($pkgmetaText -match $moveFolderPattern) { throw 'DevTools is QA-only.' }
    } elseif ($pkgmetaText -notmatch $moveFolderPattern) {
        throw ".pkgmeta must move BetterFriendlist/$companion to a sibling $companion addon folder."
    }
}

Write-Host '[OK] Companion addon metadata is release-ready.'

$settingsAddonPath = Join-Path (Get-Location) 'BetterFriendlist_Settings'
$settingsTocPath = Join-Path $settingsAddonPath 'BetterFriendlist_Settings.toc'
$settingsTocText = Get-Content -LiteralPath $settingsTocPath -Raw
if ($settingsTocText -notmatch '(?m)^## LoadOnDemand: 1\r?$' -or
    $settingsTocText -notmatch '(?m)^## Dependencies: BetterFriendlist\r?$') {
    throw 'The settings addon must load on demand and depend on BetterFriendlist.'
}
if ([regex]::Match($settingsTocText, '(?m)^## Interface:[^\r\n]*').Value -ne
    [regex]::Match($mainTocText, '(?m)^## Interface:[^\r\n]*').Value) {
    throw 'The settings addon must support the same Interface versions as BetterFriendlist.'
}
if ($pkgmetaText -notmatch '(?m)^\s*BetterFriendlist/BetterFriendlist_Settings\s*:\s*BetterFriendlist_Settings\s*$') {
    throw '.pkgmeta must move BetterFriendlist_Settings to a sibling addon folder.'
}
if ($mainTocText -match '(?m)^## (OptionalDeps|Dependencies):[^\r\n]*\bBetterFriendlist_Settings\b') {
    throw 'BetterFriendlist must not pull the settings addon into its startup dependencies.'
}
foreach ($line in Get-Content -LiteralPath $settingsTocPath | Where-Object { $_ -and -not $_.StartsWith('#') }) {
    $settingsEntry = $line.Trim() -replace '\s+\[AllowLoad[^\]]+\]$', ''
    if (-not (Test-Path -LiteralPath (Join-Path $settingsAddonPath $settingsEntry) -PathType Leaf)) {
        throw "The settings TOC references a missing file: $settingsEntry"
    }
    if ($mainTocText -match ('(?m)^' + [regex]::Escape($settingsEntry) + '(?:\s|$)')) {
        throw "The release TOC must leave $settingsEntry for the on-demand settings addon."
    }
}
Write-Host '[OK] Settings addon is packaged as a load-on-demand sibling.'
