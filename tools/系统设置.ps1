<#
.SYNOPSIS
  《蓝色星原：旅谣》系统级优化（一次性，需要管理员权限）。

.DESCRIPTION
  纯系统设置，与反作弊(ACE)无关：
    1) 把自动检测到的游戏目录和着色器缓存目录加入 Windows Defender 排除项，
       避免实时扫描在游戏每次重写约 450 MB 着色器缓存时拖慢 I/O；
    2) 关闭 Game DVR 后台录屏。

  需要管理员：右键「使用 PowerShell 运行」会触发 UAC 提权，或：
    powershell -ExecutionPolicy Bypass -File .\系统设置.ps1

  -Remove  移除已添加的排除项（还原）
#>
[CmdletBinding()]
param([switch]$Remove)

$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force

# 不是管理员则自提权重跑
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "需要管理员权限，正在请求提权（会弹出 UAC）……" -ForegroundColor Yellow
    $arg = '-NoProfile -ExecutionPolicy Bypass -File "' + $MyInvocation.MyCommand.Path + '"'
    if ($Remove) { $arg += ' -Remove' }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $arg
    exit
}

# ---------- 自动收集路径（不写死） ----------
$paths = New-Object System.Collections.Generic.List[string]

foreach ($c in @(Get-AzurClients)) {
    if ($c.InstallDir)   { $paths.Add($c.InstallDir) }
    if ($c.ExePath)      { $paths.Add((Split-Path -Parent $c.ExePath)) }
    if ($c.LauncherPath) { $paths.Add((Split-Path -Parent $c.LauncherPath)) }
}
foreach ($p in (Get-AzurCachePaths)) {
    $paths.Add($p)
    if (Test-IsJunction $p) {
        $t = Get-JunctionTarget $p
        if ($t) { $paths.Add($t) }
    }
}
$paths = $paths | Select-Object -Unique | Where-Object { $_ -and (Test-Path -LiteralPath $_ -ErrorAction SilentlyContinue) }

Write-Host "将处理以下路径的 Defender 排除项:" -ForegroundColor Cyan
$paths | ForEach-Object { Write-Host ("  {0}" -f $_) }

foreach ($p in $paths) {
    if ($Remove) {
        Remove-MpPreference -ExclusionPath $p -ErrorAction SilentlyContinue
        Write-Host "已移除排除项: $p" -ForegroundColor DarkGray
    } else {
        Add-MpPreference -ExclusionPath $p -ErrorAction SilentlyContinue
        Write-Host "已添加排除项: $p" -ForegroundColor Green
    }
}

if (-not $Remove) {
    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name AppCaptureEnabled -Value 0 -ErrorAction SilentlyContinue
    Write-Host "Game DVR 后台录屏已关闭。" -ForegroundColor Green
}

Write-Host ""
if (-not $Remove) {
    Write-Host "完成。当前 Defender 排除路径:" -ForegroundColor Cyan
    (Get-MpPreference -ErrorAction SilentlyContinue).ExclusionPath
} else {
    Write-Host "已还原。" -ForegroundColor Cyan
}
