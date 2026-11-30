<#
.SYNOPSIS
  《蓝色星原：旅谣》一键优化启动器：清理重复写入的缓存 + 性能优化 + 启动游戏，一次完成。

.DESCRIPTION
  整合三大功能（全部系统级、可逆，与反作弊 ACE 无关，详见 README.md）：
    1) 清理：清除 %TEMP% 下每次启动重复写入的着色器缓存（约 450 MB/次）；
    2) 优化：切「高性能」电源计划、关闭后台启动器、游戏进程高优先级、关 Game DVR；
    3) 启动：自动检测日服/国服客户端路径（注册表 + 磁盘扫描，不写死路径），拉起游戏。

  交互菜单：
    [1] 仅清理缓存（不优化、不启动游戏）
    [2] 清理 + 性能优化 + 启动游戏（一键全套，推荐）
    [3] 性能优化 + 启动游戏（不清理）
    [4] 仅应用性能优化（切电源计划，不启动游戏）
    [0] 退出

  非交互参数（示例）：
    powershell -ExecutionPolicy Bypass -File .\一键启动.ps1 -Mode 2 -ClientKey CN
    powershell -ExecutionPolicy Bypass -File .\一键启动.ps1 -Mode 1 -DryRun
    powershell -ExecutionPolicy Bypass -File .\一键启动.ps1 -DetectOnly

  -Mode        1/2/3/4/0，缺省 -1 进入交互菜单
  -ClientKey   CN=国服；多个客户端时指定，缺省交互选择
  -DetectOnly  只打印检测结果（客户端/缓存/电源状态）后退出
  -DryRun      模式 1/2 中的清理只预览不删除
  -WaitSeconds 等待游戏进程出现的秒数（默认 180）
  -Priority    游戏进程优先级 Normal/AboveNormal/High（默认 High）
  -KeepLauncher 游戏启动后不关闭启动器
  -ShutdownWsl 优化时同时关闭 WSL2 释放内存（默认不关）
#>
[CmdletBinding()]
param(
    [ValidateSet(-1, 0, 1, 2, 3, 4)]
    [int]$Mode = -1,
    [ValidateSet('', 'CN')]
    [string]$ClientKey = '',
    [switch]$DetectOnly,
    [switch]$DryRun,
    [int]$WaitSeconds = 180,
    [ValidateSet('Normal', 'AboveNormal', 'High')]
    [string]$Priority = 'High',
    [switch]$KeepLauncher,
    [switch]$ShutdownWsl
)

$script:OptimizerEntryPath = $PSCommandPath
$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force
$StateFile = Join-Path (Split-Path -Parent $PSScriptRoot) '状态-电源方案.txt'

function Write-Banner {
    Write-Host ""
    Write-Host "==================================================" -ForegroundColor Cyan
    Write-Host "  蓝色星原：旅谣 · 一键优化（国服 · 清理缓存 + 性能优化 + 启动）" -ForegroundColor Cyan
    Write-Host "==================================================" -ForegroundColor Cyan
}

function Select-AzurClient {
    param($Clients, [string]$Key)
    $Clients = @($Clients)
    if ($Clients.Count -eq 0) { return $null }
    if ($Key) {
        $m = $Clients | Where-Object { $_.Key -ieq $Key } | Select-Object -First 1
        if ($m) { return $m }
        Write-Host "未找到客户端 '$Key'，改用交互选择。" -ForegroundColor DarkYellow
    }
    if ($Clients.Count -eq 1) { return $Clients[0] }
    Write-Host "检测到多个客户端:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $Clients.Count; $i++) {
        Write-Host ("  [{0}] {1}  ({2})" -f ($i + 1), $Clients[$i].Label, $Clients[$i].InstallDir)
    }
    $pick = Read-Host "请选择编号"
    $idx = 0
    if ([int]::TryParse([string]$pick, [ref]$idx) -and $idx -ge 1 -and $idx -le $Clients.Count) {
        return $Clients[$idx - 1]
    }
    return $Clients[0]
}

# ---------- 检测 ----------
$clients = @(Get-AzurClients)

if ($DetectOnly) {
    Write-Banner
    Write-Host "`n[1] 游戏客户端检测:" -ForegroundColor Cyan
    if ($clients.Count -eq 0) {
        Write-Host "  未检测到。请确认已安装，或在 README 查看手动指定方法。" -ForegroundColor DarkYellow
    } else {
        foreach ($c in $clients) {
            Write-Host ("  [{0}] {1}" -f $c.Label, $c.InstallDir)
            if ($c.ExePath)      { Write-Host ("       游戏:   {0}" -f $c.ExePath) }
            if ($c.LauncherPath) { Write-Host ("       启动器: {0}" -f $c.LauncherPath) }
        }
    }
    Write-Host "`n[2] 缓存目录检测:" -ForegroundColor Cyan
    foreach ($p in (Get-AzurCachePaths)) {
        if (-not (Test-Path -LiteralPath $p)) { Write-Host ("  [不存在] {0}" -f $p) -ForegroundColor DarkGray; continue }
        $isLink = Test-IsJunction $p
        $files = @(Get-ChildItem -LiteralPath $p -File -Recurse -Force -ErrorAction SilentlyContinue)
        $mb = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1)
        if ($isLink) {
            $t = Get-JunctionTarget $p
            Write-Host ("  [联接] {0} -> {1}（{2} 个文件 / {3} MB）" -f $p, $t, $files.Count, $mb) -ForegroundColor Green
        } else {
            Write-Host ("  [普通目录] {0}（{1} 个文件 / {2} MB，缓存仍在本盘）" -f $p, $files.Count, $mb) -ForegroundColor Yellow
        }
    }
    Write-Host "`n[3] 当前电源计划:" -ForegroundColor Cyan
    $active = Get-AzurActiveScheme
    $label = switch ($active) {
        '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' { '高性能' }
        '381b4222-f694-41f0-9685-ff5bb260df2e' { '平衡' }
        'e9a42b02-d5df-448d-aa00-03f14749eb61' { '卓越性能(若有)' }
        default { $active }
    }
    Write-Host ("  {0}  ({1})" -f $label, $active)
    Write-Host "`n[4] 运行中的游戏/启动器进程:" -ForegroundColor Cyan
    $rp = @(Get-RunningGameProcesses)
    if ($rp.Count -eq 0) { Write-Host "  无" } else { $rp | Select-Object -First 5 Id, ProcessName | Format-Table -AutoSize | Out-Host }
    return
}

# ---------- 菜单 ----------
function Invoke-SelectedMode {
    param([int]$Mode)

    # ---------- 模式 1：仅清理 ----------
    if ($Mode -eq 1) {
        Write-Host "`n模式 1：仅清理缓存" -ForegroundColor Yellow
        $rows = @(Invoke-AzurCacheCleanup -DryRun:$DryRun -Force:$false)
        foreach ($r in $rows) {
            if ($r.Path -eq '(合计)') { continue }
            $mb = [math]::Round($r.Bytes / 1MB, 1)
            if (-not $r.Exists) { Write-Host ("  [跳过] {0}（不存在）" -f $r.Path) -ForegroundColor DarkGray }
            else { Write-Host ("  [{0}] {1} -> {2} 个文件 / {3} MB" -f $r.Action, $r.Path, $r.Files, $mb) -ForegroundColor Green }
        }
        $total = $rows | Where-Object { $_.Path -eq '(合计)' } | Select-Object -First 1
        Write-Host ("  合计: {0} 个文件 / {1:N1} MB{2}" -f $total.Files, ($total.Bytes / 1MB), $(if ($DryRun) { '（预览，未删除）' } else { '' })) -ForegroundColor Yellow
        Write-Host "`n提示: 需要连优化+启动一起做，请用模式 2。" -ForegroundColor DarkGray
        return
    }

    # ---------- 模式 2/3/4 ----------
    if ($Mode -in 2, 3) {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = [Security.Principal.WindowsPrincipal]::new($identity)
        if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            Write-Host '启动优化需要管理员权限，请在 UAC 窗口确认。' -ForegroundColor Yellow
            $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $script:OptimizerEntryPath),
                '-Mode', $Mode, '-WaitSeconds', $WaitSeconds, '-Priority', $Priority)
            if ($ClientKey) { $arguments += @('-ClientKey', $ClientKey) }
            if ($DryRun) { $arguments += '-DryRun' }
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

    $doClean = ($Mode -eq 2)
    $doLaunch = ($Mode -eq 2 -or $Mode -eq 3)

    # 1) 清理（模式 2）
    if ($doClean) {
        Write-Host "`n[1/3] 清理重复写入的缓存……" -ForegroundColor Yellow
        $rows = @(Invoke-AzurCacheCleanup -DryRun:$DryRun -Force:$false)
        foreach ($r in $rows) {
            if ($r.Path -eq '(合计)') { continue }
            $mb = [math]::Round($r.Bytes / 1MB, 1)
            if ($r.Exists) { Write-Host ("  [{0}] {1} -> {2} 个文件 / {3} MB" -f $r.Action, $r.Path, $r.Files, $mb) -ForegroundColor Green }
        }
        $total = $rows | Where-Object { $_.Path -eq '(合计)' } | Select-Object -First 1
        Write-Host ("  清理完成: {0} 个文件 / {1:N1} MB{2}" -f $total.Files, ($total.Bytes / 1MB), $(if ($DryRun) { '（DryRun 预览）' } else { '' })) -ForegroundColor Green
    }

    # 2) 性能优化
    Write-Host "`n[2/3] 应用性能优化……" -ForegroundColor Yellow

    if (Set-AzurHighPerformancePowerPlan -StateFile $StateFile) {
        Write-Host "  电源计划已切换为「高性能」。" -ForegroundColor Green
    } else {
        Write-Host "  电源计划切换失败。" -ForegroundColor DarkYellow
        Write-Host "  Windows 11 提示：现代待机（S0）笔记本可能没有「高性能」方案——请在 设置>系统>电源 里把电源模式设为「最佳性能」，或以管理员运行本脚本（会自动补建该方案）。" -ForegroundColor DarkYellow
    }

    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name AppCaptureEnabled -Value 0 -ErrorAction SilentlyContinue
    Write-Host "  Game DVR 后台录屏已关闭（游戏帧时间更稳）。" -ForegroundColor Green

    if ($ShutdownWsl) {
        if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
            wsl --shutdown
            Write-Host "  已关闭 WSL2，释放 vmmem 内存。" -ForegroundColor Green
        } else {
            Write-Host "  未找到 WSL，跳过。" -ForegroundColor DarkGray
        }
    }

    if ($Mode -eq 4) {
        Write-Host "`n性能优化已应用（未启动游戏）。玩完运行 .\性能恢复.ps1 恢复电源计划。" -ForegroundColor Cyan
        return
    }

    # 3) 启动游戏
    if (-not $doLaunch) { return }

    $client = Select-AzurClient $clients $ClientKey
    if (-not $client) {
        Write-Host "`n[3/3] 未自动检测到客户端。" -ForegroundColor Red
        Write-Host "  请手动启动游戏，然后运行 .\性能优化.ps1 完成优先级设置；" -ForegroundColor Yellow
        Write-Host "  或把游戏目录放到常见位置（如 D:\AzurPromilia）后重试。" -ForegroundColor Yellow
        return
    }

    Write-Host ("`n[3/3] 启动游戏: {0} ({1})" -f $client.Label, $client.InstallDir) -ForegroundColor Yellow

    $startPath = $client.LauncherPath
    if (-not $startPath) { $startPath = $client.ExePath }


    if (-not $startPath -or -not (Test-Path -LiteralPath $startPath)) {
        Write-Host "  找不到可启动的程序，请手动启动游戏。" -ForegroundColor Red
        return
    }
    $launch = @{ FilePath = $startPath; ErrorAction = 'Stop' }
    if ($client.Key -eq 'CN' -and [IO.Path]::GetFileName($startPath) -ieq 'launcher.exe') { $launch.ArgumentList = 'source=2' }
    $startedProcess = Start-Process @launch -PassThru
    Write-Host ("  已启动: {0}" -f $startPath) -ForegroundColor Green

    # 等待游戏进程
    $procName = ''
    if ($client.ExePath) { $procName = [System.IO.Path]::GetFileNameWithoutExtension($client.ExePath) }
    if (-not $procName) { $procName = 'AzurPromilia' }

    Write-Host ("  等待游戏进程 {0} 出现（最多 {1} 秒）……" -f $procName, $WaitSeconds) -ForegroundColor DarkGray
    $deadline = (Get-Date).AddSeconds($WaitSeconds)
    $game = $null
    while ((Get-Date) -lt $deadline) {
        $game = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -ieq $procName })
        if ($game.Count -gt 0) { break }
        Start-Sleep -Seconds 2
    }

    if ($game.Count -eq 0) {
        Write-Host "  等待超时（游戏可能启动较慢）。游戏起来后运行 .\性能优化.ps1 补做优先级设置。" -ForegroundColor DarkYellow
        return
    }
    Write-Host ("  检测到游戏进程: {0} (PID {1})" -f $game[0].ProcessName, $game[0].Id) -ForegroundColor Green

    # 关闭启动器（核心优化：启动器抢 CPU/内存）
    if (-not $KeepLauncher -and $client.LauncherPath) {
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

        $launchers = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
            ($_.Path -and $_.Path -ieq $client.LauncherPath) -or
            ($startPath -ieq $client.LauncherPath -and $_.Id -eq $startedProcess.Id)
        })
        foreach ($l in $launchers) {
            try {
                Stop-Process -InputObject $l -Force -ErrorAction Stop
                if ($l.WaitForExit(5000)) {
                    Write-Host ("  已关闭启动器: {0} (PID {1})" -f $l.ProcessName, $l.Id) -ForegroundColor Green
                } else { Write-Warning ("PID {0}: timeout" -f $l.Id) }
            } catch { Write-Warning $_.Exception.Message }
        }
        if ($launchers.Count -eq 0) { Write-Host "  未匹配到可确认身份的启动器，请检查启动器是否仍在运行。" -ForegroundColor DarkGray }
    }

    # 游戏进程高优先级
    $pc = [System.Diagnostics.ProcessPriorityClass]::High
    try { $pc = [System.Diagnostics.ProcessPriorityClass]$Priority } catch {}
    foreach ($p in $game) {
        try { $p.PriorityClass = $pc; Write-Host ("  已设置 {0} (PID {1}) 优先级为 {2}" -f $p.ProcessName, $p.Id, $Priority) -ForegroundColor Green } catch {}
    }

    Write-Host ""
    Write-Host "==================================================" -ForegroundColor Cyan
    Write-Host " 游戏已启动。游戏内建议：" -ForegroundColor Cyan
    Write-Host "   - 关掉 DLSS（该游戏 DLSS 有降帧 bug），用 FSR/原生+TAA" -ForegroundColor Yellow
    Write-Host "   - 关闭动态分辨率；帧率上限锁到显示器刷新率" -ForegroundColor Yellow
    Write-Host "   - 玩久了越玩越卡 = 内存泄漏，大退重进即可" -ForegroundColor Yellow
    Write-Host "   - 玩完运行 .\性能恢复.ps1 恢复电源计划" -ForegroundColor Yellow
    Write-Host "==================================================" -ForegroundColor Cyan
}

Write-Banner
if ($Mode -ne -1) {
    if ($Mode -eq 0) { Write-Host "已退出。" -ForegroundColor DarkGray; return }
    Invoke-SelectedMode -Mode $Mode
    return
}

while ($true) {
    Write-Host "`n请选择模式:" -ForegroundColor Yellow
    Write-Host "  [1] 仅清理缓存（不优化、不启动游戏）"
    Write-Host "  [2] 清理 + 性能优化 + 启动游戏（一键全套，推荐）"
    Write-Host "  [3] 性能优化 + 启动游戏（不清理）"
    Write-Host "  [4] 仅应用性能优化（切电源计划，不启动游戏）"
    Write-Host "  [0] 退出"
    $pick = Read-Host "输入编号"
    if ($null -eq $pick) { return }
    $choice = 0
    if (-not [int]::TryParse([string]$pick, [ref]$choice)) { $choice = -1 }
    if ($choice -lt 0 -or $choice -gt 4) { Write-Host "无效选择，请重新输入。" -ForegroundColor Red; continue }
    if ($choice -eq 0) { Write-Host "已退出。" -ForegroundColor DarkGray; return }
    try {
        Invoke-SelectedMode -Mode $choice
    } catch {
        Write-Warning $_.Exception.Message
    }
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBNn705fKbkDXA7
# if8tinYPoqlV+jXrCFcjJaK+McQFVaCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
# uEf6P6t3S1+IMA0GCSqGSIb3DQEBCwUAMDkxNzA1BgNVBAMMLkV4cEdpZnRpYSBB
# enVyIFByb21pbGlhIE9wdGltaXplciBDb2RlIFNpZ25pbmcwHhcNMjYxMTMwMjMz
# ODEzWhcNMjkxMTMwMjM0ODEzWjA5MTcwNQYDVQQDDC5FeHBHaWZ0aWEgQXp1ciBQ
# cm9taWxpYSBPcHRpbWl6ZXIgQ29kZSBTaWduaW5nMIIBojANBgkqhkiG9w0BAQEF
# AAOCAY8AMIIBigKCAYEA8KT4NVMMBUB4gkhxtI8ANkk+rB+Mqce56xdTORHpXMp8
# W5rybaCwA3BFHfd1WIDEQ46jEO8bcMM2hgF8uZEl0+VZ7+VN0SqVHstR7aXvv6s5
# EfUO8yWiQloyCHKHhJtimB2liB+3IysWu16K8pF+Ohz8kN3ZuiVNjQkX2myeTHgN
# ZmuMNNV+68B5hojJsoHNP9bVBq1u4+QPzjFAwLySgPMXPJwmntRCnwrmts48/rJA
# vSKbrtHeASYCGlyUv9WyoJRHH66LDOelkTmIZaMDaKKbCyaEMIQd/y4C5GlDMTbW
# QqRhtTrNLYmeW2iIh1/LZWsOLW45XOsiFVtUet7jdhXXdXP6wYu2FxAsgPZW7xqi
# tLz2kRgDnv+PE+xxAwVl4IUWr3NBZ04Xg3PQFSud9V3dpz50poDgePi900gqw7XV
# W290/5MU2QVoOdFPHrdtL2fIHYOzDb3KvaJOWvyNiXRCqKG2jbVAbu/n+pbHRJYk
# b6xj6msie+4fFfOFsaOdAgMBAAGjRjBEMA4GA1UdDwEB/wQEAwIHgDATBgNVHSUE
# DDAKBggrBgEFBQcDAzAdBgNVHQ4EFgQUJoTZ/dN4TbIHYBhPpxJNQPWFEi0wDQYJ
# KoZIhvcNAQELBQADggGBAHm8UJcyZYj0+El8ZYFsgXQAAMJa/UBXPmoV54AzYZ49
# i6KqfzcJ7lv/VnLgBK2QI1V+6d1MG/dF/Aopx3m4VSl7HObPToko9GXstu/4vTe7
# v2NB+LoteijYUqZ4QpnZaFwt7XOsCTHacXkv1VV2mjhO1IIbMq4W5i2gO3I4PRDb
# aSj04B4dgbVtwoQ/XCU4KEO+L9L/wbzReg5I3XhBU10ZKt+/zStQK78Fb+7nkQxk
# Cp1Zpmr+g19qAeEX3kuHwdRib0MJ7cgfzTMn3WV+ebW0tV4sVJCljA5uy674rVUj
# SkGJDrwSl/rmiGjRzhmABkL4L6xDIJAgixMk0+t/tb8EddjmN3xBCy2LV7XdugDm
# OIL+Yzmq+KaWIxq2gxgjBhkhMHe0j0KMTKOOywtcXPZ0y4XYNicKbqoxouLFuiX0
# 7qsJ30BmyfidG2uhhFb7Chn7mMWkq7Iel96b1fo2PTO7Asei9sqqb787QJzqkL7l
# MwhWJMCeOup41EXo1TV7eDGCAn8wggJ7AgEBME0wOTE3MDUGA1UEAwwuRXhwR2lm
# dGlhIEF6dXIgUHJvbWlsaWEgT3B0aW1pemVyIENvZGUgU2lnbmluZwIQJK6WGtDK
# x7hH+j+rd0tfiDANBglghkgBZQMEAgEFAKCBhDAYBgorBgEEAYI3AgEMMQowCKAC
# gAChAoAAMBkGCSqGSIb3DQEJAzEMBgorBgEEAYI3AgEEMBwGCisGAQQBgjcCAQsx
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCD4FjCtZe/1VdVIPObzqnDt
# pLzt1ZLJVWJkv1myRQ1WDjANBgkqhkiG9w0BAQEFAASCAYCAq4IAdN/F2Pr6bT8c
# lp6qxJvLSx+gDeiC2/IGKzJw++HTBOYwG0r6nnM+5QMLL1DQ638t71k7KXyxEjV/
# fZYFYTkbkPsyxpP1nnYGUf4guocUWRZgXmSN0ILdQGTaFI69E6a/53eBAk7TDPhU
# Pq83M9Ubrx+k9OMeaBQpcSJ5o8SnHMausS6xGseQFFIz0fzE6OQ/ni8twZP4p2i0
# pHGgSRKBZV4Dm6bqsVa50xvjUkfbVWAL9y3ERwpy8SW0Z16T3BJKwx66For++PF/
# jZiC+MNVZrH/pf0Aq9x0RcXP4qpprJWrtjhHPh6plyg0JqWscdZF5aaOkpRWBILf
# UVQc1V7CjCZXisBS+UR182/UjwFRHB8lPOejprjQnujbfSRUT/j+UxjUttQxO0sM
# dB3+d9djBUsi4eISi6rdCkIP0PKd4exKdMRrLQgn93RjPN3e8ai6FXm8uHdUjg0B
# fborE0Jrz7R6RsL49M1eBdela3+Rw/UcOGwUlOXq0t9OFok=
# SIG # End signature block
