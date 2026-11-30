<#
.SYNOPSIS
  《蓝色星原：旅谣》性能诊断：边玩边记录 CPU / 内存 / GPU 占用，判断瓶颈。

.DESCRIPTION
  在游戏运行期间执行，按固定间隔采样并写入 CSV：
    - CPU 总占用 %
    - 可用内存 MB、已提交内存 %
    - GPU 最繁忙引擎占用 %
  用于确认是否「GPU 上不去、CPU/内存才是瓶颈」，以及内存是否持续下降（内存泄漏特征）。

  powershell -ExecutionPolicy Bypass -File .\性能诊断.ps1 -Seconds 300

  -Seconds   采样总时长（默认 300 秒）
  -Interval  采样间隔秒（默认 3）
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 86400)][int]$Seconds = 300,
    [ValidateRange(1, 3600)][int]$Interval = 3,
    [string]$OutCsv
)

$ErrorActionPreference = 'Stop'
if (!$OutCsv) {
    $fileName = '性能诊断-{0}.csv' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    $OutCsv = Join-Path (Split-Path -Parent $PSScriptRoot) $fileName
}
$OutCsv = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutCsv)
$clock = [Diagnostics.Stopwatch]::StartNew()

Write-Host ('开始采样，共 {0} 秒，间隔 {1} 秒。' -f $Seconds, $Interval) -ForegroundColor Yellow
Write-Host ('CSV 即时写入 {0}。按 Ctrl+C 可提前停止。' -f $OutCsv) -ForegroundColor Cyan

do {
    $sampleTime = Get-Date
    $cpu = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue
    $memory = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction SilentlyContinue
    $gpu = Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction SilentlyContinue
    $row = [pscustomobject]@{
        Time = $sampleTime.ToString('yyyy-MM-dd HH:mm:ss')
        CPU_Pct = $cpu.PercentProcessorTime
        RAMFree_MB = $memory.AvailableMBytes
        RAMCommit_Pct = $memory.PercentCommittedBytesInUse
        GPUbusiest_Pct = ($gpu | Measure-Object UtilizationPercentage -Maximum).Maximum
    }
    $row | Export-Csv -LiteralPath $OutCsv -NoTypeInformation -Encoding UTF8 -Append
    Write-Host ('{0}  CPU {1}%  可用内存 {2} MB  已提交 {3}%  GPU 最繁忙引擎 {4}%' -f $row.Time, $row.CPU_Pct, $row.RAMFree_MB, $row.RAMCommit_Pct, $row.GPUbusiest_Pct)
    if ($null -eq $row.CPU_Pct -and $null -eq $row.RAMFree_MB -and $null -eq $row.GPUbusiest_Pct) {
        throw '系统未返回任何性能计数器数据。'
    }

    $remaining = $Seconds - $clock.Elapsed.TotalSeconds
    if ($remaining -gt 0) { Start-Sleep -Milliseconds ([int](1000 * [Math]::Min($Interval, $remaining))) }
} while ($clock.Elapsed.TotalSeconds -lt $Seconds)

Write-Host ('采样完成。CSV 已保存到 {0}。' -f $OutCsv) -ForegroundColor Cyan
