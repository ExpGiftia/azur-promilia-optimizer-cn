<#
.SYNOPSIS
  《蓝色星原：旅谣》全服版一键优化：国服 + 国际服（日/韩/台）通用。
  选择服务器 → 选择模式 → 清理缓存 + 性能优化 + 启动游戏 一次完成。

.DESCRIPTION
  与其他脚本同样只做系统级、可逆操作（与 ACE 反作弊无关，详见 README）：
    1) 清理：清除 %TEMP% 下所有服的重复写入缓存（YostarJP / manjuu / manju / nexon 自动发现）；
    2) 优化：高性能电源计划、关 Game DVR、关闭后台启动器、游戏进程高优先级；
    3) 启动：自动检测国服/日服/韩服/台服客户端并拉起游戏。

  交互流程：先选服务器，再选模式：
    [1] 仅清理缓存（不优化、不启动游戏）
    [2] 清理 + 性能优化 + 启动游戏（一键全套，推荐）
    [3] 性能优化 + 启动游戏（不清理）
    [4] 仅应用性能优化（切电源计划，不启动游戏）
    [0] 退出

  非交互示例：
    powershell -ExecutionPolicy Bypass -File .\一键启动-全服.ps1 -ServerKey CN -Mode 2
    powershell -ExecutionPolicy Bypass -File .\一键启动-全服.ps1 -DetectOnly
    powershell -ExecutionPolicy Bypass -File .\一键启动-全服.ps1 -Mode 1 -DryRun

  -ServerKey    CN=国服 JP=日服 KR=韩服 TW=台服；缺省交互选择
  -Mode        1/2/3/4/0；缺省 -1 进入交互菜单
  -DetectOnly  只打印检测结果后退出
  -DryRun      模式 1/2 中的清理只预览不删除
  -WaitSeconds 等待游戏进程出现的秒数（默认 180）
  -Priority    游戏进程优先级 Normal/AboveNormal/High（默认 High）
  -KeepLauncher 不关闭启动器
  -ShutdownWsl  顺带关闭 WSL2 释放内存
#>
[CmdletBinding()]
param(
    [ValidateSet('', 'CN', 'JP', 'KR', 'TW')]
    [string]$ServerKey = '',
    [ValidateSet(-1, 0, 1, 2, 3, 4)]
    [int]$Mode = -1,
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
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1') -Force
$StateFile = Join-Path (Split-Path -Parent $PSScriptRoot) '状态-电源方案.txt'

function Write-Banner {
    Write-Host ""
    Write-Host "==================================================" -ForegroundColor Cyan
    Write-Host "  蓝色星原：旅谣 · 一键优化（全服版：国服 + 国际服）" -ForegroundColor Cyan
    Write-Host "==================================================" -ForegroundColor Cyan
}

function Select-AzurClientAll {
    param($Clients, [string]$Key)
    $Clients = @($Clients)
    if ($Clients.Count -eq 0) { return $null }
    if ($Key) {
        $m = $Clients | Where-Object { $_.Key -ieq $Key } | Select-Object -First 1
        if ($m) { return $m }
        Write-Host "未找到服务器 '$Key'，改用交互选择。" -ForegroundColor DarkYellow
    }
    if ($Clients.Count -eq 1) { return $Clients[0] }
    Write-Host "`n检测到以下客户端:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $Clients.Count; $i++) {
        Write-Host ("  [{0}] {1}  ({2})" -f ($i + 1), $Clients[$i].Label, $Clients[$i].InstallDir)
    }
    $pick = Read-Host "请选择服务器编号"
    $idx = 0
    if ([int]::TryParse([string]$pick, [ref]$idx) -and $idx -ge 1 -and $idx -le $Clients.Count) {
        return $Clients[$idx - 1]
    }
    return $Clients[0]
}

# ---------- 检测 ----------
$clients = @(Get-AzurClientsAll)

if ($DetectOnly) {
    Write-Banner
    Write-Host "`n[1] 客户端检测（全服）:" -ForegroundColor Cyan
    if ($clients.Count -eq 0) {
        Write-Host "  未检测到。请确认已安装客户端（注册表 + 各盘 AzurPromilia / YostarGames / Nexon 扫描）。" -ForegroundColor DarkYellow
    } else {
        foreach ($c in $clients) {
            Write-Host ("  [{0}] {1}" -f $c.Key, $c.InstallDir)
            if ($c.ExePath)      { Write-Host ("       游戏:   {0}" -f $c.ExePath) }
            if ($c.LauncherPath) { Write-Host ("       启动器: {0}" -f $c.LauncherPath) }
        }
    }
    Write-Host "`n[2] 缓存目录检测（全部）:" -ForegroundColor Cyan
    foreach ($p in (Get-AzurCachePathsAll)) {
        if (-not (Test-Path -LiteralPath $p)) { Write-Host ("  [不存在] {0}" -f $p) -ForegroundColor DarkGray; continue }
        $isLink = Test-IsJunction $p
        $files = @(Get-ChildItem -LiteralPath $p -File -Recurse -Force -ErrorAction SilentlyContinue)
        $mb = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1)
        if ($isLink) {
            Write-Host ("  [联接] {0} -> {1}（{2} 个文件 / {3} MB）" -f $p, (Get-JunctionTarget $p), $files.Count, $mb) -ForegroundColor Green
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
    $rp = @(Get-RunningGameProcessesAll)
    if ($rp.Count -eq 0) { Write-Host "  无" } else { $rp | Select-Object -First 5 Id, ProcessName | Format-Table -AutoSize | Out-Host }
    return
}

# ---------- 菜单 ----------
function Invoke-SelectedMode {
    param([int]$Mode)

    # ---------- 模式 1：仅清理（所有服缓存目录） ----------
    if ($Mode -eq 1) {
        Write-Host "`n模式 1：仅清理缓存（覆盖全部服务器的缓存目录）" -ForegroundColor Yellow
        $rows = @(Invoke-AzurCacheCleanupAll -DryRun:$DryRun -Force:$false)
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
            if ($ServerKey) { $arguments += @('-ServerKey', $ServerKey) }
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

    $doClean  = ($Mode -eq 2)
    $doLaunch = ($Mode -eq 2 -or $Mode -eq 3)

    if ($doClean) {
        Write-Host "`n[1/3] 清理重复写入的缓存（全部服务器目录）……" -ForegroundColor Yellow
        $rows = @(Invoke-AzurCacheCleanupAll -DryRun:$DryRun -Force:$false)
        foreach ($r in $rows) {
            if ($r.Path -eq '(合计)') { continue }
            $mb = [math]::Round($r.Bytes / 1MB, 1)
            if ($r.Exists) { Write-Host ("  [{0}] {1} -> {2} 个文件 / {3} MB" -f $r.Action, $r.Path, $r.Files, $mb) -ForegroundColor Green }
        }
        $total = $rows | Where-Object { $_.Path -eq '(合计)' } | Select-Object -First 1
        Write-Host ("  清理完成: {0} 个文件 / {1:N1} MB{2}" -f $total.Files, ($total.Bytes / 1MB), $(if ($DryRun) { '（DryRun 预览）' } else { '' })) -ForegroundColor Green
    }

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
        if (Get-Command wsl.exe -ErrorAction SilentlyContinue) { wsl --shutdown; Write-Host "  已关闭 WSL2，释放 vmmem 内存。" -ForegroundColor Green }
        else { Write-Host "  未找到 WSL，跳过。" -ForegroundColor DarkGray }
    }

    if ($Mode -eq 4) {
        Write-Host "`n性能优化已应用（未启动游戏）。玩完运行 .\性能恢复.ps1 恢复电源计划。" -ForegroundColor Cyan
        return
    }

    # ---------- 启动 ----------
    if (-not $doLaunch) { return }

    $client = Select-AzurClientAll $clients $ServerKey
    if (-not $client) {
        Write-Host "`n[3/3] 未自动检测到客户端。" -ForegroundColor Red
        Write-Host "  请手动启动游戏，然后运行 .\性能优化.ps1 完成优先级设置。" -ForegroundColor Yellow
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
    if ($client.Key -eq 'JP') {
        Write-Host '日服启动器将保留，以免游戏一同退出。' -ForegroundColor DarkYellow
    } elseif (-not $KeepLauncher -and $client.LauncherPath) {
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAFzZBk1WEN6ZYN
# GmS5nEFg+68MvvYYyE0HxIpz525zlqCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDMza1UNBu+4VDy+FmFQXNz
# zHUc+p00Ip0nrcGLV0Yg/jANBgkqhkiG9w0BAQEFAASCAYCdZVdfVsZzwwmqw6TE
# uO3P7pmh0XomL0wIhX7g0AHSw+YNcmfyqZ6lsF6+OrXOkcPbRcc2p55QwZwcaAhF
# dSX8zJ3SkMCUWPNTBGUWTZDtlJcbvMx1hWRaI3QBwC3uVZXWuhTpumKJp6fxSduw
# l6+K60dy0AuNBaAlqICf7pjRUP/5A/2PvuHz/gOkDKXgVGdQkNV1RrLyJLwGvgcV
# 4HuInoB9IZgMyWEomSyPgQKCOgd7sqoKL0jshJZ2gJUmt1ThHtZA56WtpIUFZs0t
# ga8H9FN+mt270OIejP7U2zP51Zgh3bEoDHot0N0zoRg4PQ7pGqZ4nIev+wMGYmaB
# Ss6T+YkYQa2nH6dCBsaTlcd3iSkRHZI1sWDSyyjytbejy0Gx449Ix/PaD3UsVryE
# ZFpktNp7JCK7xsjwQdpf4Ilg+gEIug/qb1t3RJ30dqrsWmK+23PFYqKE4qkVjbDY
# pxvM+0ZlygPG3mL9pd2l6YkL0eU4F5ctuscwnDWosMQBN6o=
# SIG # End signature block
