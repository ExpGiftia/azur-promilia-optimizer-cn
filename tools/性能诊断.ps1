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
    [int]$Seconds = 300,
    [int]$Interval = 3
)

$ErrorActionPreference = 'SilentlyContinue'
$OutCsv = Join-Path $PSScriptRoot '性能诊断.csv'

$cpuC  = '\Processor(_Total)\% Processor Time'
$memC  = '\Memory\Available MBytes'
$commC = '\Memory\% Committed Bytes In Use'
$gpuC  = '\GPU Engine(*)\Utilization Percentage'

$rows = New-Object System.Collections.Generic.List[object]
$deadline = (Get-Date).AddSeconds($Seconds)

Write-Host ("诊断开始，采样 {0} 秒，每 {1} 秒一次……" -f $Seconds, $Interval) -ForegroundColor Yellow
Write-Host "请在游戏里正常游玩（尤其触发卡顿的场景）。按 Ctrl+C 可提前结束。`n"

while ((Get-Date) -lt $deadline) {
    $ts = (Get-Date).ToString('HH:mm:ss')
    $cpu = $null; $avail = $null; $comm = $null; $gmax = $null

    $s = Get-Counter -Counter $cpuC -ErrorAction SilentlyContinue
    if ($s) { $cpu = [math]::Round($s.CounterSamples[0].CookedValue, 1) }

    $s = Get-Counter -Counter $memC -ErrorAction SilentlyContinue
    if ($s) { $avail = [math]::Round($s.CounterSamples[0].CookedValue, 0) }

    $s = Get-Counter -Counter $commC -ErrorAction SilentlyContinue
    if ($s) { $comm = [math]::Round($s.CounterSamples[0].CookedValue, 1) }

    $s = Get-Counter -Counter $gpuC -ErrorAction SilentlyContinue
    if ($s -and $s.CounterSamples) { $gmax = [math]::Round(($s.CounterSamples | Measure-Object CookedValue -Maximum).Maximum, 1) }

    $rows.Add([pscustomobject]@{
        Time          = $ts
        CPU_Pct       = $cpu
        RAMFree_MB    = $avail
        RAMCommit_Pct = $comm
        GPUbusiest_Pct = $gmax
    }) | Out-Null

    Write-Host ("{0}  CPU {1}%  可用内存 {2} MB  已提交 {3}%  GPU最忙 {4}%" -f $ts, $cpu, $avail, $comm, $gmax)
    Start-Sleep -Seconds $Interval
}

if ($rows.Count -gt 0) {
    $rows | Export-Csv -LiteralPath $OutCsv -NoTypeInformation -Encoding UTF8
    Write-Host "`n明细已保存: $OutCsv" -ForegroundColor Cyan

    $avgCpu = [math]::Round(($rows | Where-Object { $_.CPU_Pct -ne $null } | Measure-Object CPU_Pct -Average).Average, 1)
    $avgGpu = [math]::Round(($rows | Where-Object { $_.GPUbusiest_Pct -ne $null } | Measure-Object GPUbusiest_Pct -Average).Average, 1)
    $firstRam = $rows[0].RAMFree_MB
    $lastRam  = $rows[$rows.Count - 1].RAMFree_MB
    Write-Host "===== 汇总 =====" -ForegroundColor Yellow
    Write-Host ("平均 CPU {0}% / GPU(最忙引擎) {1}%" -f $avgCpu, $avgGpu)
    if ($firstRam -and $lastRam) {
        $delta = [math]::Round($firstRam - $lastRam, 0)
        Write-Host ("可用内存: 开始 {0} MB -> 结束 {1} MB (变化 {2} MB)" -f $firstRam, $lastRam, $delta)
        if ($delta -gt 800) { Write-Host "内存持续下降明显，符合「内存泄漏」特征——卡顿时大退重进最有效。" -ForegroundColor DarkYellow }
    }
    Write-Host "解读：若 GPU 长期远低于 90% 而 CPU 高、内存下降，说明瓶颈在 CPU/内存而非显卡，超频/换显卡没用，应优先：关启动器、关后台、大退清内存、关 DLSS。" -ForegroundColor Cyan
}
