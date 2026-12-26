# One inventory for development, promotion and packaged release checks.
. "$PSScriptRoot/BFL-Paths.ps1"

function Get-BFLTocVersion {
    param([string]$Path, [string]$Text, [string]$Expected)

    $values = @([regex]::Matches($Text, '(?im)^[ \t]*##[ \t]*Version[ \t]*:[ \t]*([^\r\n]*)') |
        ForEach-Object { $_.Groups[1].Value.Trim() })
    if ($values.Count -ne 1 -or $values[0] -cnotmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z][0-9A-Za-z.-]*)?$' -or
        ($Expected -and $values[0] -cne $Expected)) {
        $wanted = if ($Expected) { $Expected } else { 'X.Y.Z or X.Y.Z-prerelease' }
        $actual = if ($values.Count) { "'$($values -join "', '")'" } else { 'none' }
        throw "$Path expected exactly one ## Version: $wanted, found $actual."
    }
    return $values[0]
}

function Assert-BFLSourceMetadata {
    param([Parameter(Mandatory)][string]$Root, [string]$Version)

    $changelog = Get-Content -LiteralPath (Join-Path $Root 'CHANGELOG.md') -Raw -Encoding UTF8
    $heading = [regex]::Match($changelog, '(?m)^## \[([^\]]+)\]([^\r\n]*)')
    $top = $heading.Groups[1].Value
    $draft = $top -ceq 'DRAFT'
    if ($Version -and $changelog -match '(?m)^## \[DRAFT\]') {
        throw 'CHANGELOG.md still contains a [DRAFT] section. Promote it before tagging.'
    }
    if (-not $draft) {
        if (-not $Version) { $Version = $top }
        if (-not $Version -or $top -cne $Version -or $heading.Groups[2].Value -notmatch '^\s+-\s+\d{4}-\d{2}-\d{2}\s*$') {
            throw "CHANGELOG.md expected a dated first release heading for '$Version', found '$($heading.Value)'."
        }
    }

    $paths = @('BetterFriendlist.toc') + @(Get-BFLCompanionAddonNames | ForEach-Object { "$_/$_.toc" })
    foreach ($path in $paths) {
        $file = Join-Path $Root $path
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "$path expected a TOC with version '$Version', found no file."
        }
        $Version = Get-BFLTocVersion -Path $path -Text (Get-Content -LiteralPath $file -Raw -Encoding UTF8) -Expected $Version
    }
    Write-Host "[OK] All $($paths.Count) owned TOCs have version $Version."

    # Development can switch channels while its entry is still a draft.
    if ($draft) { return }
    $channel = switch -CaseSensitive -Regex ($Version) {
        '^[0-9]+\.[0-9]+\.[0-9]+-(alpha|beta)[0-9]*$' { $Matches[1]; break }
        '-' { throw "Unsupported release-type for '$Version'. Use -alpha or -beta with optional digits." }
        default { 'release' }
    }
    $pkgmeta = Get-Content -LiteralPath (Join-Path $Root '.pkgmeta') -Raw -Encoding UTF8
    $channels = @([regex]::Matches($pkgmeta, '(?m)^release-type:[ \t]*([^\r\n]*)') |
        ForEach-Object { ($_.Groups[1].Value -replace '\s+#.*$', '').Trim() -replace '^([''"])(.*)\1$', '$2' })
    if ($channels.Count -ne 1 -or $channels[0] -cne $channel) {
        throw ".pkgmeta expected one release-type: $channel for $Version, found '$($channels -join "', '")'."
    }
}

function Assert-BFLReleaseZip {
    param([Parameter(Mandatory)][string]$Zip, [string]$Version)

    $zipPath = (Resolve-Path -LiteralPath $Zip -ErrorAction Stop).ProviderPath
    $archive = [IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        $tocs = @{}
        foreach ($entry in $archive.Entries) {
            $path = $entry.FullName.Replace('\', '/')
            if ($path -match '(^|/)BetterFriendlist_DevTools(/|\.toc$)') {
                throw "Release ZIP contains QA-only DevTools: $path"
            }
            if ($path -notmatch '(?:^|/)(!?BetterFriendlist(?:_\w+)?)\.toc$') { continue }
            $name = $Matches[1]
            if ($tocs.ContainsKey($name)) { throw "Release ZIP contains duplicate TOCs for $name." }
            $reader = [IO.StreamReader]::new($entry.Open())
            try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
            $tocs[$name] = @{
                Path = $path
                Version = Get-BFLTocVersion -Path $path -Text $text -Expected $Version
            }
        }
        if (-not $tocs.ContainsKey('BetterFriendlist')) { throw 'Release ZIP is missing BetterFriendlist.toc.' }
        $Version = $tocs.BetterFriendlist.Version
        $number = [version]($Version -split '-', 2)[0]
        # Older packages predate the on-demand companions and, before 2.6.1, the bridge.
        $required = @('BetterFriendlist')
        if ($number -ge [version]'3.3.0') {
            $required += @(Get-BFLCompanionAddonNames | Where-Object { $_ -ne 'BetterFriendlist_DevTools' })
            foreach ($name in $tocs.Keys) {
                if ($name -cnotin $required) { throw "Unexpected release TOC: $name.toc" }
                if ($tocs[$name].Path -cne "$name/$name.toc") {
                    throw "Release ZIP expected $name/$name.toc, found '$($tocs[$name].Path)'."
                }
            }
        } elseif ($number -ge [version]'2.6.1') {
            $required += '!BetterFriendlist_MenuBridge'
        }
        foreach ($name in $required) {
            if (-not $tocs.ContainsKey($name)) { throw "$name.toc expected version $Version, found no file in ZIP." }
        }
        foreach ($name in $tocs.Keys) {
            if ($tocs[$name].Version -cne $Version) { throw "$name.toc expected version $Version, found '$($tocs[$name].Version)'." }
        }
        Write-Host "[OK] Release ZIP contains $($tocs.Count) matching TOCs for $Version."
    } finally { $archive.Dispose() }
}
