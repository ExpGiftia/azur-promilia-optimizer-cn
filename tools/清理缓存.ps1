<#
.SYNOPSIS
  《蓝色星原：旅谣》着色器缓存独立清理脚本（自动检测路径，无写死路径）。

.DESCRIPTION
  游戏每次启动都会把约 450 MB 的 ShaderProgramCodeCache 重写到系统盘 %TEMP% 下
  （日服 %TEMP%\YostarJP，国服/台服 %TEMP%\manjuu 或 %TEMP%\manju），且不清理旧文件。

  本脚本：
    - 自动检测所有可能的缓存目录（只按目录名，不依赖安装盘符/用户）；
    - 自动检测游戏是否在运行（按进程名和路径特征）；
    - 若缓存目录是「目录联接」（已迁移到其他盘），只清空内容、保留联接；
    - 清理前打印检测到的游戏客户端路径，方便确认。

  用法：
    powershell -ExecutionPolicy Bypass -File .\清理缓存.ps1          # 直接清理
    powershell -ExecutionPolicy Bypass -File .\清理缓存.ps1 -DryRun  # 预览，不删除
    powershell -ExecutionPolicy Bypass -File .\清理缓存.ps1 -Force   # 游戏运行中仍强制清理（不推荐）

  缓存删除是安全的：游戏下次启动会重新生成，不影响账号和存档。
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Force
)

$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force

Write-Host "===== 蓝色星原：旅谣 · 缓存清理 =====" -ForegroundColor Cyan

# ---------- 检测游戏 ----------
$clients = @(Get-AzurClients)
if ($clients.Count -gt 0) {
    Write-Host "`n检测到的游戏客户端:" -ForegroundColor Cyan
    foreach ($c in $clients) {
        Write-Host ("  [{0}] {1}" -f $c.Label, $c.InstallDir)
        if ($c.ExePath)      { Write-Host ("       游戏:   {0}" -f $c.ExePath) }
        if ($c.LauncherPath) { Write-Host ("       启动器: {0}" -f $c.LauncherPath) }
    }
} else {
    Write-Host "`n未在注册表/常见位置检测到游戏客户端（不影响清理，清理只针对 %TEMP% 缓存目录）。" -ForegroundColor DarkYellow
}

# ---------- 运行中检查 ----------
$running = @(Get-RunningGameProcesses)
if ($running.Count -gt 0) {
    $running | Select-Object -First 3 Id, ProcessName, Path | Format-Table -AutoSize | Out-Host
    if (-not $Force -and -not $DryRun) {
        Write-Host "游戏/启动器仍在运行，请先完全退出游戏再清理（或加 -Force 强制）。" -ForegroundColor Red
        exit 1
    }
    if (-not $Force) {
        Write-Host "游戏运行中，仅做预览统计（不删除）。" -ForegroundColor Yellow
    } else {
        Write-Host "检测到游戏运行中，-Force 已指定，继续尝试清理……" -ForegroundColor Yellow
    }
}

# ---------- 清理 ----------
Write-Host "`n缓存目录（自动检测）:" -ForegroundColor Cyan
$rows = @(Invoke-AzurCacheCleanup -DryRun:$DryRun -Force:$Force)
$total = $rows | Where-Object { $_.Path -eq '(合计)' } | Select-Object -First 1

foreach ($r in $rows) {
    if ($r.Path -eq '(合计)') { continue }
    $mb = [math]::Round($r.Bytes / 1MB, 1)
    if (-not $r.Exists) {
        Write-Host ("  [跳过] {0}（不存在）" -f $r.Path) -ForegroundColor DarkGray
    } else {
        $color = if ($r.Action -like '*联接保留*') { 'Green' } else { 'Yellow' }
        Write-Host ("  [{0}] {1} -> {2} 个文件 / {3} MB" -f $r.Action, $r.Path, $r.Files, $mb) -ForegroundColor $color
    }
}

Write-Host ""
if ($DryRun) {
    Write-Host ("预览合计可释放: {0} 个文件 / {1:N1} MB（未删除任何文件）" -f $total.Files, ($total.Bytes / 1MB)) -ForegroundColor Yellow
} else {
    Write-Host ("清理完成，共处理 {0} 个文件 / {1:N1} MB。" -f $total.Files, ($total.Bytes / 1MB)) -ForegroundColor Green
}

# ---------- 相关盘剩余空间 ----------
$drives = New-Object System.Collections.Generic.List[string]
$sysDrive = Get-PSDrive -Name ($env:SystemDrive -replace ':', '') -ErrorAction SilentlyContinue
if ($sysDrive) { $drives.Add($sysDrive.Name + ':') }
foreach ($p in (Get-AzurCachePaths)) {
    if (Test-IsJunction $p) {
        $t = Get-JunctionTarget $p
        if ($t) {
            $root = [System.IO.Path]::GetPathRoot($t).TrimEnd('\')   # 如 H:
            if ($root -and $drives -notcontains $root) { $drives.Add($root) }
        }
    }
}
foreach ($d in $drives | Select-Object -Unique) {
    $ps = Get-PSDrive -Name ($d -replace ':', '') -ErrorAction SilentlyContinue
    if ($ps) { Write-Host ("{0} 盘当前可用空间: {1:N1} GB" -f $d, ($ps.Free / 1GB)) -ForegroundColor DarkGray }
}
