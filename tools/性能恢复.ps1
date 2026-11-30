<#
.SYNOPSIS
  恢复由「性能优化.ps1 / 一键启动.ps1」改动的系统设置。

.DESCRIPTION
  - 把电源计划恢复为运行优化脚本前的值（记录在 状态-电源方案.txt）；
  - 若状态文件不存在则恢复到「平衡」；
  - 把仍在运行的游戏进程优先级恢复为 Normal。

  powershell -ExecutionPolicy Bypass -File .\性能恢复.ps1
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$AllServers)

$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force
$StateFile = Join-Path (Split-Path -Parent $PSScriptRoot) '状态-电源方案.txt'

if (!$PSCmdlet.ShouldProcess('Windows', 'Restore power plan and game process priority')) { return }
$active = Restore-AzurPowerPlan -StateFile $StateFile
Write-Host ("电源计划已恢复: {0}" -f $active) -ForegroundColor Green

Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessName -eq 'AzurPromilia' -or ($AllServers -and $_.ProcessName -eq 'AzurPromiliaJP') } |
    ForEach-Object {
        try {
            $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal
            Write-Host ("已将 {0} (PID {1}) 优先级恢复为 Normal" -f $_.ProcessName, $_.Id) -ForegroundColor DarkGray
        } catch { Write-Warning $_.Exception.Message }
    }

Write-Host "完成。"
