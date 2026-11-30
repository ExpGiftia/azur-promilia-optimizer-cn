[CmdletBinding(SupportsShouldProcess)]
param([switch]$ConfirmReset)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1') -ErrorAction Stop

$links = @(Get-AzurCachePathsAll | ForEach-Object {
    Get-Item -LiteralPath $_ -Force -ErrorAction SilentlyContinue
} | Where-Object { $_.LinkType -eq 'Junction' })

$taskNames = @('AzurPromilia-CacheJunctionHeal', 'AzurPromilia-CN-CacheJunctionHeal', 'AzurPromilia-EN-CacheJunctionHeal')
$tasks = @(Get-ScheduledTask | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -in $taskNames })

if (!$links.Count -and !$tasks.Count) {
    Write-Host 'No cache junctions or logon repair tasks found.'
    return
}

Write-Host 'Cache junctions to remove:'
$links | ForEach-Object { Write-Host "  $($_.FullName)" }
Write-Host 'Logon repair tasks to remove:'
$tasks | ForEach-Object { Write-Host "  $($_.TaskName)" }
Write-Host 'Existing files on the destination drive will be kept.'
if (!$PSCmdlet.ShouldProcess('Azur Promilia', 'Restore local cache paths')) { return }
if (!$ConfirmReset -and (Read-Host 'Type YES to continue') -cne 'YES') { return }

if (@(Get-RunningGameProcessesAll).Count) {
    throw 'Close Azur Promilia and its launchers before restoring cache paths.'
}

foreach ($task in $tasks) {
    Disable-ScheduledTask -InputObject $task | Out-Null
    if ($task.State -eq 'Running') { Stop-ScheduledTask -InputObject $task }
    Unregister-ScheduledTask -InputObject $task -Confirm:$false
}

foreach ($link in $links) {
    $current = Get-Item -LiteralPath $link.FullName -Force
    if ($current.LinkType -ne 'Junction') {
        throw "Expected a junction at $($link.FullName)."
    }
    [IO.Directory]::Delete($current.FullName, $false)
    Write-Host "Removed junction: $($current.FullName)"
}

Write-Host 'The game will recreate its cache under %TEMP% on the next launch.'
