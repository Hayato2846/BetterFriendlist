param(
    [Parameter(Mandatory = $true)][string]$Zip,

    [ValidateSet('retail', 'ptr', 'xptr', 'beta', 'forever', 'classic_beta', 'classic', 'classic_ptr', 'classic_era', 'anniversary', 'all')]
    [string[]]$Client = @(),

    [string]$Root,
    [string]$WowRoot,
    [string]$Version,
    [switch]$ValidateOnly,
    [switch]$Force
)

if ($ValidateOnly) {
    $ErrorActionPreference = 'Stop'
    . "$PSScriptRoot/BFL-ReleaseMetadata.ps1"
    Assert-BFLReleaseZip -Zip $Zip -Version $Version
    return
}
& "$PSScriptRoot\BFL-Deploy.ps1" -Mode Zip -Zip $Zip -Client $Client -Root $Root -WowRoot $WowRoot -ReleaseVersion $Version -Force:$Force
