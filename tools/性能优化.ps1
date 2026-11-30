<#
.SYNOPSIS
  《蓝色星原：旅谣》游戏前性能优化（安全、系统级、可逆）。
  依据 B 站视频 BV1xv1Nz9Ewf（技术分析）与 BV1js11zXEBd（关掉启动器更流畅）。

.DESCRIPTION
  只做与反作弊(ACE)无关的系统级操作，不注入、不改游戏文件/内存：
    1) 电源计划切「高性能」，避免 CPU 降频造成帧时间抖动；
    2) 等待游戏进程启动后关闭启动器（启动器会抢 CPU/内存）；
    3) 游戏进程优先级设为 High（可选）；
    4) 可选：关闭 WSL2 释放 vmmem 内存。

  用法（推荐先启动游戏进到游戏里，再运行本脚本）：
    powershell -ExecutionPolicy Bypass -File .\性能优化.ps1
    powershell -ExecutionPolicy Bypass -File .\性能优化.ps1 -NoWait      # 只切电源计划
    powershell -ExecutionPolicy Bypass -File .\性能恢复.ps1              # 玩完恢复

  -WaitSeconds   等待游戏进程出现的秒数（默认 180）
  -NoWait        只切电源计划
  -KeepLauncher  不关闭启动器
  -Priority      游戏进程优先级 Normal/AboveNormal/High（默认 High）
  -ShutdownWsl   同时关闭 WSL2（默认不关）
#>
[CmdletBinding()]
param(
    [int]$WaitSeconds = 180,
    [switch]$NoWait,
    [switch]$KeepLauncher,
    [ValidateSet('Normal', 'AboveNormal', 'High')]
    [string]$Priority = 'High',
    [switch]$ShutdownWsl
)

$script:OptimizerEntryPath = $PSCommandPath
if (!$NoWait) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host '性能优化需要管理员权限，请在 UAC 窗口确认。' -ForegroundColor Yellow
        $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $script:OptimizerEntryPath),
            '-WaitSeconds', $WaitSeconds, '-Priority', $Priority)
        if ($KeepLauncher) { $arguments += '-KeepLauncher' }
        if ($ShutdownWsl) { $arguments += '-ShutdownWsl' }
        $processOptions = @{
            FilePath = Join-Path $PSHOME 'powershell.exe'
            Verb = 'RunAs'
            ArgumentList = $arguments
            PassThru = $true
            ErrorAction = 'Stop'
        }
        try {
            $child = Start-Process @processOptions
            $child.WaitForExit()
            if ($child.ExitCode -ne 0) { throw "PowerShell exit code: $($child.ExitCode)" }
        } catch {
            throw ('管理员启动失败或已取消: {0}' -f $_.Exception.Message)
        }
        return
    }
}

$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force
$StateFile = Join-Path (Split-Path -Parent $PSScriptRoot) '状态-电源方案.txt'

# 1) 电源计划
if (Set-AzurHighPerformancePowerPlan -StateFile $StateFile) {
    Write-Host "电源计划已切换为「高性能」。" -ForegroundColor Green
} else {
    Write-Host "电源计划切换失败。" -ForegroundColor DarkYellow
    Write-Host "Windows 11 提示：现代待机（S0）笔记本可能没有「高性能」方案——请在 设置>系统>电源 里把电源模式设为「最佳性能」，或以管理员运行本脚本（会自动补建该方案）。" -ForegroundColor DarkYellow
}

# 2) 可选：关闭 WSL2
if ($ShutdownWsl) {
    if (Get-Command wsl.exe -ErrorAction SilentlyContinue) { wsl --shutdown; Write-Host "已关闭 WSL2（释放 vmmem 内存）。" -ForegroundColor Green }
    else { Write-Host "未找到 wsl，跳过。" -ForegroundColor DarkGray }
}

if ($NoWait) {
    Write-Host "仅切换电源计划，任务完成。玩完运行 .\性能恢复.ps1 恢复默认。" -ForegroundColor Yellow
    return
}

# 3) 等待游戏进程
Write-Host ("等待游戏进程出现（最多 {0} 秒）……" -f $WaitSeconds) -ForegroundColor Yellow
$deadline = (Get-Date).AddSeconds($WaitSeconds)
$game = @()
while ((Get-Date) -lt $deadline) {
    $game = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^AzurPromilia$' })
    if ($game.Count -gt 0) { break }
    Start-Sleep -Seconds 2
}

if ($game.Count -eq 0) {
    Write-Host "等待超时，未检测到游戏进程。请先启动游戏再运行本脚本（或加 -NoWait 只切电源）。" -ForegroundColor Red
    return
}
Write-Host ("检测到游戏进程: {0} (PID {1})" -f $game[0].ProcessName, $game[0].Id) -ForegroundColor Green

# 4) 关闭启动器（路径自动检测，不写死）
if (-not $KeepLauncher) {
    $readyGame = $null
    do {
        foreach ($process in $game) {
            $process.Refresh()
            if (!$process.HasExited -and $process.MainWindowHandle -ne [IntPtr]::Zero) {
                $readyGame = $process
                break
            }
        }
        if ($readyGame -or (Get-Date) -ge $deadline) { break }
        Start-Sleep -Milliseconds 500
    } while ($true)

    if ($readyGame) {
        Start-Sleep -Seconds 5
        $readyGame.Refresh()
    }
    if (!$readyGame -or $readyGame.HasExited -or $readyGame.MainWindowHandle -eq [IntPtr]::Zero) {
        Write-Warning '游戏主窗口尚未就绪，保留启动器。'
        return
    }

    $clients = @(Get-AzurClients | Where-Object {
        $client = $_
        if (!$client.ExePath -or !$client.LauncherPath) { return $false }
        $name = [IO.Path]::GetFileNameWithoutExtension($client.ExePath)
        @($game | Where-Object {
            $_.ProcessName -ieq $name -and (!$_.Path -or $_.Path -ieq $client.ExePath)
        }).Count -gt 0
    })
    $launcherPaths = @($clients | ForEach-Object { $_.LauncherPath })
    $launchers = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        ($_.Path -and $_.Path -in $launcherPaths)
    })
    foreach ($l in $launchers) {
        try {
            Stop-Process -InputObject $l -Force -ErrorAction Stop
            if ($l.WaitForExit(5000)) {
                Write-Host ("已关闭启动器: {0} (PID {1})" -f $l.ProcessName, $l.Id) -ForegroundColor Green
            } else { Write-Warning ("PID {0}: timeout" -f $l.Id) }
        } catch { Write-Warning $_.Exception.Message }
    }
    if ($launchers.Count -eq 0) { Write-Host "未匹配到可确认身份的启动器，请检查启动器是否仍在运行。" -ForegroundColor DarkGray }
}

# 5) 游戏进程优先级
$pc = [System.Diagnostics.ProcessPriorityClass]::High
try { $pc = [System.Diagnostics.ProcessPriorityClass]$Priority } catch {}
foreach ($p in $game) {
    try { $p.PriorityClass = $pc; Write-Host ("已设置 {0} 优先级为 {1}" -f $p.ProcessName, $Priority) -ForegroundColor Green }
    catch { Write-Host ("设置优先级失败({0}): {1}" -f $p.ProcessName, $_.Exception.Message) -ForegroundColor DarkYellow }
}

Write-Host ""
Write-Host "性能优化已应用。玩完运行 .\性能恢复.ps1 恢复电源计划。" -ForegroundColor Cyan
Write-Host "（越玩越卡多半是游戏内存泄漏——大退重进即可，这是游戏自身问题。）" -ForegroundColor DarkGray
