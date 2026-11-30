<#
.SYNOPSIS
  《蓝色星原：旅谣》缓存写入监控：量化每次启动/游玩期间写了多少 MB。

.DESCRIPTION
  每隔 N 秒扫描自动检测到的缓存目录（%TEMP%\YostarJP / manjuu / manju），
  记录文件数 / 总大小 / 新增文件，输出 CSV 与屏幕。
  在启动游戏前运行，即可看到「本次启动又写了多少」。
  若缓存目录是目录联接（已迁到其他盘），统计的是联接背后的实际文件。

  powershell -ExecutionPolicy Bypass -File .\缓存监控.ps1 -DurationMinutes 30

  -DurationMinutes  监控时长（默认 15 分钟）
  -IntervalSeconds  采样间隔（默认 5 秒）
  -OutCsv           输出 CSV（默认脚本目录 缓存写入记录.csv）
#>
[CmdletBinding()]
param(
    [int]$DurationMinutes = 15,
    [int]$IntervalSeconds = 5,
    [string]$OutCsv = ''
)

$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force
if (-not $OutCsv) { $OutCsv = Join-Path $PSScriptRoot '缓存写入记录.csv' }

$roots = @(Get-AzurCachePaths) | Where-Object { Test-Path -LiteralPath $_ }

function Get-DirStats {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Exists = $false; Count = 0; Bytes = [long]0; Newest = $null }
    }
    $files = @(Get-ChildItem -LiteralPath $Path -File -Recurse -Force -ErrorAction SilentlyContinue)
    [pscustomobject]@{
        Exists = $true
        Count  = $files.Count
        Bytes  = [long](($files | Measure-Object -Property Length -Sum).Sum)
        Newest = if ($files) { ($files | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime } else { $null }
    }
}

function Format-MB([long]$Bytes) { '{0:N1} MB' -f ($Bytes / 1MB) }

$start = Get-Date
$end = $start.AddMinutes($DurationMinutes)
$baseline = @{}
$seen = @{}
$rows = New-Object System.Collections.Generic.List[object]

Write-Host "监控开始：$($start.ToString('HH:mm:ss'))，持续 $DurationMinutes 分钟，每 $IntervalSeconds 秒采样。" -ForegroundColor Yellow
Write-Host "现在启动一次游戏，观察新增写入量。Ctrl+C 提前结束。`n"

foreach ($p in $roots) {
    $key = Split-Path -Leaf $p
    $baseline[$key] = Get-DirStats $p
    $seen[$key] = @{}
    Get-ChildItem -LiteralPath $p -File -Recurse -Force -ErrorAction SilentlyContinue |
        ForEach-Object { $seen[$key][$_.FullName] = $true }
    if (Test-IsJunction $p) {
        Write-Host ("[{0}] {1}  ->  {2}（联接） {3} 个文件, {4}" -f $key, $p, (Get-JunctionTarget $p), $baseline[$key].Count, (Format-MB $baseline[$key].Bytes)) -ForegroundColor Cyan
    } else {
        Write-Host ("[{0}] {1} : {2} 个文件, {3}" -f $key, $p, $baseline[$key].Count, (Format-MB $baseline[$key].Bytes)) -ForegroundColor Cyan
    }
}

while ((Get-Date) -lt $end) {
    Start-Sleep -Seconds $IntervalSeconds
    foreach ($p in $roots) {
        $key = Split-Path -Leaf $p
        $s = Get-DirStats $p
        if (-not $s.Exists) { continue }

        $new = @(Get-ChildItem -LiteralPath $p -File -Recurse -Force -ErrorAction SilentlyContinue |
                 Where-Object { -not $seen[$key].ContainsKey($_.FullName) })
        foreach ($n in $new) { $seen[$key][$n.FullName] = $true }

        $row = [pscustomobject]@{
            Time            = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
            Dir             = $key
            Path            = $p
            FileCount       = $s.Count
            TotalMB         = [math]::Round($s.Bytes / 1MB, 2)
            NewFiles        = $new.Count
            NewMB           = if ($new.Count) { [math]::Round((($new | Measure-Object -Property Length -Sum).Sum) / 1MB, 2) } else { 0 }
            DeltaFromStartMB = [math]::Round(($s.Bytes - $baseline[$key].Bytes) / 1MB, 2)
        }
        $rows.Add($row) | Out-Null

        if ($new.Count -gt 0) {
            Write-Host ("{0}  [{1}] 共 {2} 文件 / {3} MB，新增 {4} 个 / {5} MB" -f `
                $row.Time, $key, $row.FileCount, $row.TotalMB, $row.NewFiles, $row.NewMB) -ForegroundColor Green
            $new | Sort-Object Length -Descending | Select-Object -First 3 |
                ForEach-Object { Write-Host ("        + {0}  {1:N2} MB" -f $_.Name, ($_.Length / 1MB)) -ForegroundColor DarkGray }
        }
    }
}

if ($rows.Count -gt 0) {
    $rows | Export-Csv -LiteralPath $OutCsv -NoTypeInformation -Encoding UTF8
    Write-Host "`n明细已保存: $OutCsv" -ForegroundColor Cyan
}

Write-Host "`n===== 汇总 =====" -ForegroundColor Yellow
foreach ($p in $roots) {
    $key = Split-Path -Leaf $p
    $s = Get-DirStats $p
    $d = $s.Bytes - $baseline[$key].Bytes
    Write-Host ("[{0}] 起点 {1} -> 终点 {2}，期间新增写入 {3}，当前 {4} 个文件" -f `
        $key, (Format-MB $baseline[$key].Bytes), (Format-MB $s.Bytes), (Format-MB $d), $s.Count)
}
