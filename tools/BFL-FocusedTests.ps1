[CmdletBinding()]
param(
    [string]$Repo = (Split-Path -Parent $PSScriptRoot),
    [string]$BaseRef = $env:BFL_REVIEW_BASE,
    [string]$ReferenceRoot = $env:BFL_REFERENCES_ROOT,
    [string]$Root,
    [string]$Lua = $(if ($env:BFL_LUA) { $env:BFL_LUA } else { 'lua' }),
    [ValidateRange(1, 600)]
    [int]$TimeoutSeconds = 60,
    [switch]$List,
    [switch]$Json,
    [switch]$NoReuse
)

$ErrorActionPreference = 'Stop'
$argsForRunner = @(
    '-B', (Join-Path $PSScriptRoot 'bfl_qa.py'), '--repo', $Repo,
    '--lua', $Lua, '--timeout', $TimeoutSeconds
)
if ($Root) { $argsForRunner += @('--root', $Root) }
if ($BaseRef) { $argsForRunner += @('--base-ref', $BaseRef) }
if ($ReferenceRoot) { $argsForRunner += @('--reference-root', $ReferenceRoot) }
if ($List) { $argsForRunner += '--list' }
if ($Json) { $argsForRunner += '--json' }
if ($NoReuse) { $argsForRunner += '--no-reuse' }

& python @argsForRunner
exit $LASTEXITCODE
