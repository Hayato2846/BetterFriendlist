# Read-only unless Claim or Update is explicitly requested.
[CmdletBinding()]
param(
    [ValidateSet('Read', 'Claim', 'Update')][string]$Action = 'Read',
    [string]$Repo,
    [string]$Root,
    [string[]]$Files,
    [string]$TaskId,
    [string]$Scope,
    [ValidateSet('active', 'paused', 'blocked', 'done')][string]$Status,
    [string]$NextStep,
    [string]$ReplaceTaskId,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Join-Path $HOME 'Documents/BFL' }
if (-not $Repo) {
    $current = Get-Item -LiteralPath .
    while ($current -and -not (Test-Path -LiteralPath (Join-Path $current.FullName 'BetterFriendlist.toc'))) {
        $current = $current.Parent
    }
    $Repo = if ($current) { $current.FullName } else { Split-Path -Parent $PSScriptRoot }
}
$cli = @('-B', '-X', 'utf8', (Join-Path $PSScriptRoot 'bfl_context.py'), $Action,
         '--repo', $Repo, '--root', $Root)
foreach ($file in $Files) { $cli += "--file=$file" }
if ($TaskId) { $cli += "--task=$TaskId" }
if ($Scope) { $cli += "--scope=$Scope" }
if ($Status) { $cli += "--status=$Status" }
if ($NextStep) { $cli += "--next=$NextStep" }
if ($ReplaceTaskId) { $cli += "--replace=$ReplaceTaskId" }
if ($Json) { $cli += '--json' }
& python @cli
exit $LASTEXITCODE
