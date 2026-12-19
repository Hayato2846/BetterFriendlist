function Get-BFLTextHash {
    param([string]$Text)

    $hasher = [System.Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString($hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))).Replace('-', '').ToLowerInvariant()
    }
    finally {
        $hasher.Dispose()
    }
}

function Get-BFLReceiptDirectory {
    param([string]$Hub, $ClientInfo)

    $targetKey = Get-BFLTextHash ($ClientInfo.ClientRoot.TrimEnd('\').ToUpperInvariant())
    return Join-Path $Hub "workflow\deployments\$($ClientInfo.Key)\$targetKey"
}

function Get-BFLDeploySourceIdentity {
    param([string]$Path, [string]$Mode)

    $identity = [ordered]@{
        sourcePath = [System.IO.Path]::GetFullPath($Path)
        branch = $null
        gitSha = $null
        dirty = $null
        sourceArchiveSha256 = $null
    }
    if ($Mode -eq 'Zip') {
        $identity.sourceArchiveSha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    elseif (Test-Path -LiteralPath $identity.sourcePath -PathType Container) {
        $revision = & git -C $identity.sourcePath rev-parse --verify HEAD 2>$null
        if ($LASTEXITCODE -eq 0) {
            $identity.gitSha = $revision
            $branch = & git -C $identity.sourcePath symbolic-ref --quiet --short HEAD 2>$null
            if ($LASTEXITCODE -eq 0) { $identity.branch = $branch }
            $status = @(& git --no-optional-locks -C $identity.sourcePath status --porcelain --untracked-files=normal 2>$null)
            if ($LASTEXITCODE -ne 0) { throw "Cannot inspect source checkout: $Path" }
            $identity.dirty = $status.Count -gt 0
        }
        $global:LASTEXITCODE = 0
    }
    return $identity
}

function Get-BFLInstalledComponent {
    param([string]$Path, [string]$TocFile, [switch]$Optional, [string[]]$ExcludeDirs = @(),
        [string[]]$ExcludeFiles = @(), [string]$GeneratedToc)

    $root = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $root -and $Optional) {
        return [ordered]@{ path = $Path; present = $false }
    }
    Assert-BFLAddonRootByToc -Path $Path -TocFile $TocFile | Out-Null
    $linkTarget = $null
    if ($root.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        $linkTarget = $root.Target -join ' | '
        if (-not $linkTarget) { throw "Cannot inspect addon link: $Path" }
    }

    $manifest = [Collections.Generic.List[string]]::new()
    $directories = [Collections.Generic.Stack[string]]::new()
    $directories.Push($Path)
    while ($directories.Count -gt 0) {
        foreach ($item in (Get-ChildItem -LiteralPath $directories.Pop() -Force -ErrorAction Stop)) {
            if ($item.Name -eq '.git') { continue }
            if ($item.PSIsContainer -and $ExcludeDirs -contains $item.Name) { continue }
            if (-not $item.PSIsContainer) {
                $excluded = $false
                foreach ($pattern in $ExcludeFiles) {
                    if ($item.Name -like $pattern) {
                        $excluded = $true
                        break
                    }
                }
                if ($excluded) { continue }
            }
            if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                throw "Cannot fingerprint nested reparse point: $($item.FullName)"
            }
            if ($item.PSIsContainer) {
                $directories.Push($item.FullName)
            }
            else {
                $relative = $item.FullName.Substring($root.FullName.TrimEnd('\', '/').Length + 1).Replace('\', '/')
                $hash = if ($GeneratedToc -and $relative -eq $TocFile) {
                    Get-BFLTextHash $GeneratedToc
                } else {
                    (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
                }
                $manifest.Add("$hash $relative")
            }
        }
    }
    $manifest.Sort([StringComparer]::Ordinal)
    return [ordered]@{
        path = $Path
        present = $true
        linkTarget = $linkTarget
        fileCount = $manifest.Count
        fingerprint = Get-BFLTextHash ($manifest -join "`n")
    }
}

function Get-BFLComponentKey {
    param([string]$Name)

    # Keep the existing key and ordering of receipts from two-component builds.
    if ($Name -eq '!BetterFriendlist_MenuBridge') { return 'menuBridge' }
    return $Name
}

function Get-BFLInstalledPayload {
    param($ClientInfo)

    $payload = [ordered]@{
        main = Get-BFLInstalledComponent -Path $ClientInfo.AddOnPath -TocFile 'BetterFriendlist.toc'
    }
    foreach ($companion in $ClientInfo.Companions) {
        $key = Get-BFLComponentKey $companion.Name
        $item = Get-BFLInstalledComponent -Path $companion.AddOnPath -TocFile $companion.TocFile -Optional
        if ($item.present -or $key -eq 'menuBridge') { $payload[$key] = $item }
    }
    return $payload
}

function Get-BFLPayloadFingerprint {
    param($Payload)

    $snapshot = [ordered]@{}
    foreach ($key in $Payload.Keys) {
        $snapshot[$key] = [ordered]@{ present = $Payload[$key].present }
        if ($Payload[$key].present) {
            $snapshot[$key].fingerprint = $Payload[$key].fingerprint
            $snapshot[$key].linkTarget = $Payload[$key].linkTarget
        }
    }
    return Get-BFLTextHash (ConvertTo-Json -InputObject $snapshot -Depth 10 -Compress)
}

function Write-BFLDeploymentReceipt {
    param([string]$Path, $Receipt)

    $tempPath = "$Path.$([Guid]::NewGuid().ToString('N')).tmp"
    $backupPath = "$tempPath.bak"
    try {
        $json = ConvertTo-Json -InputObject $Receipt -Depth 10
        [IO.File]::WriteAllText($tempPath, $json + "`n", [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) {
            [IO.File]::Replace($tempPath, $Path, $backupPath)
        }
        else {
            [IO.File]::Move($tempPath, $Path)
        }
    }
    finally {
        if ([IO.File]::Exists($tempPath)) { [IO.File]::Delete($tempPath) }
        if ([IO.File]::Exists($backupPath)) { [IO.File]::Delete($backupPath) }
    }
}

function Get-BFLDeploymentVerification {
    param([string]$Hub, $ClientInfo)

    $result = [ordered]@{ client = $ClientInfo.Key; clientRoot = $ClientInfo.ClientRoot; verification = 'unrecorded'; receipt = $null }
    $directory = Get-BFLReceiptDirectory $Hub $ClientInfo
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { return $result }
    $latest = Get-ChildItem -LiteralPath $directory -File -Filter '*.json' |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $latest) { return $result }
    try {
        $result.receipt = Get-Content -LiteralPath $latest.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($result.receipt.schemaVersion -ne 1 -or $result.receipt.clientRoot -ne $ClientInfo.ClientRoot -or
            $result.receipt.client -ne $ClientInfo.Key) {
            throw "Invalid deployment receipt: $($latest.FullName)"
        }
        if ($result.receipt.status -ne 'success') {
            $result.verification = 'unavailable'
            if ($result.receipt.PSObject.Properties['error']) {
                $result.error = $result.receipt.error
            }
        }
        elseif (-not (Test-Path -LiteralPath $ClientInfo.AddOnPath -PathType Container)) {
            $result.verification = 'missing'
        }
        else {
            $actual = Get-BFLInstalledPayload $ClientInfo
            $result.actualFingerprint = Get-BFLPayloadFingerprint $actual
            $result.verification = if ($result.actualFingerprint -eq $result.receipt.payloadFingerprint) { 'verified' } else { 'changed' }
        }
    }
    catch {
        $result.verification = 'unavailable'
        $result.error = $_.Exception.Message
    }
    return $result
}
