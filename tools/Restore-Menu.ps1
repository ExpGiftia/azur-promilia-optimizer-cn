[CmdletBinding()]
param([ValidateSet(0, 1, 2, 3)][int]$Mode, [switch]$WhatIf)

$ErrorActionPreference = 'Stop'
function Invoke-RestoreMode {
    param([int]$Mode)

    if ($Mode -in 1, 3) {
        $restoreCache = Join-Path $PSScriptRoot 'Restore-Cache-to-System-Drive.ps1'
        & $restoreCache -WhatIf
        if (!$WhatIf) {
            if ((Read-Host '输入 YES 确认所选还原操作') -cne 'YES') { return }
            & $restoreCache -ConfirmReset
        }
    }

    if ($Mode -in 1, 2) {
        $options = @{ WhatIf = $WhatIf }
        $options.AllServers = $true
        & (Join-Path $PSScriptRoot '性能恢复.ps1') @options
    }
}

if ($PSBoundParameters.ContainsKey('Mode')) {
    if ($Mode -ne 0) { Invoke-RestoreMode -Mode $Mode }
    return
}

while ($true) {
    Write-Host '[1] 全部还原（默认）'
    Write-Host '[2] 只还原性能设置'
    Write-Host '[3] 只恢复缓存位置'
    Write-Host '[0] 退出'
    $choice = Read-Host '输入编号，直接回车选择全部'
    if ($null -eq $choice) { return }
    if ($choice -eq '') { $choice = '1' }
    if ($choice -notmatch '^[0-3]$') { Write-Warning '无效选项，请重新输入。'; continue }
    $Mode = [int]$choice
    if ($Mode -eq 0) { return }
    try {
        Invoke-RestoreMode -Mode $Mode
    } catch {
        Write-Warning $_.Exception.Message
    }
}
