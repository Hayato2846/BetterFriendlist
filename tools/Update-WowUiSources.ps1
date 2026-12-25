$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -lt 7) {
    & pwsh -NoProfile -File $PSCommandPath @args
    exit $LASTEXITCODE
}
& "$PSScriptRoot\Update-WowUiSource.ps1" -AllConfigured @args
exit $LASTEXITCODE
