<#
.SYNOPSIS
  《蓝色星原：旅谣》全服版一键优化：国服 + 国际服（日/韩/台）通用。
  选择服务器和模式，可单独清理缓存、优化性能或优化并启动游戏。

.DESCRIPTION
  与其他脚本同样只做系统级、可逆操作（与 ACE 反作弊无关，详见 README）：
    1) 清理：清除 %TEMP% 下所有服的重复写入缓存（YostarJP / manjuu / manju / nexon 自动发现）；
    2) 优化：高性能电源计划、关 Game DVR、关闭后台启动器、游戏进程高优先级；
    3) 启动：自动检测国服/日服/韩服/台服客户端并拉起游戏。

  交互流程：先选模式，启动游戏时按需选择服务器。
    [1] 仅清理缓存（不优化、不启动游戏）
    [3] 性能优化 + 启动游戏（不清理）
    [4] 仅应用性能优化（切电源计划，不启动游戏）
    [5] 性能优化 + 启动日服与 Foxo 翻译
    [0] 退出

  非交互示例：
    powershell -ExecutionPolicy Bypass -File .\一键启动-全服.ps1 -ServerKey CN -Mode 3
    powershell -ExecutionPolicy Bypass -File .\一键启动-全服.ps1 -DetectOnly
    powershell -ExecutionPolicy Bypass -File .\一键启动-全服.ps1 -Mode 1 -DryRun

  -ServerKey    CN=国服 JP=日服 KR=韩服 TW=台服；缺省交互选择
  -Mode        1/3/4/5/0；缺省 -1 进入交互菜单
  -DetectOnly  只打印检测结果后退出
  -DryRun      模式 1 中的清理只预览不删除
  -WaitSeconds 等待游戏进程出现的秒数（默认 180）
  -Priority    游戏进程优先级 Normal/AboveNormal/High（默认 High）
  -KeepLauncher 不关闭启动器
  -ShutdownWsl  顺带关闭 WSL2 释放内存
#>
[CmdletBinding()]
param(
    [ValidateSet('', 'CN', 'JP', 'KR', 'TW')]
    [string]$ServerKey = '',
    [ValidateSet(-1, 0, 1, 3, 4, 5)]
    [int]$Mode = -1,
    [switch]$DetectOnly,
    [switch]$DryRun,
    [int]$WaitSeconds = 180,
    [ValidateSet('Normal', 'AboveNormal', 'High')]
    [string]$Priority = 'High',
    [switch]$KeepLauncher,
    [switch]$ShutdownWsl,
    [switch]$ElevatedWorker
)

$script:OptimizerEntryPath = $PSCommandPath
$ErrorActionPreference = 'Continue'
$StateFile = Join-Path (Split-Path -Parent $PSScriptRoot) '状态-电源方案.txt'

function Write-Banner {
    Write-Host ""
    Write-Host "==================================================" -ForegroundColor Cyan
    Write-Host "  蓝色星原：旅谣 · 一键优化（全服版：国服 + 国际服）" -ForegroundColor Cyan
    Write-Host "==================================================" -ForegroundColor Cyan
}

function Read-MenuChoice {
    param([string]$Prompt)
    if ([Console]::IsInputRedirected) {
        Write-Host $Prompt
        return [Console]::ReadLine()
    }
    Read-Host $Prompt
}

function Select-AzurClientAll {
    param($Clients, [string]$Key)
    $Clients = @($Clients)
    if ($Clients.Count -eq 0) { throw '未检测到客户端，请检查安装路径后重试。' }
    if ($Key) {
        $m = $Clients | Where-Object { $_.Key -ieq $Key } | Select-Object -First 1
        if ($m) { return $m }
        throw "未找到指定服务器 $Key，请重新选择。"
    }
    if ($Clients.Count -eq 1) { return $Clients[0] }
    Write-Host "`n检测到以下客户端:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $Clients.Count; $i++) {
        Write-Host ("  [{0}] {1}  ({2})" -f ($i + 1), $Clients[$i].Label, $Clients[$i].InstallDir)
    }
    while ($true) {
        $pick = Read-MenuChoice "请选择服务器编号（0 返回主菜单）"
        if ($null -eq $pick -or $pick -eq '0') { return }
        $idx = 0
        if ([int]::TryParse($pick, [ref]$idx) -and $idx -ge 1 -and $idx -le $Clients.Count) {
            return $Clients[$idx - 1]
        }
        Write-Warning '服务器编号无效，请重新输入。'
    }
}

# ---------- 检测 ----------
if ($DetectOnly) {
    Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1') -Force -ErrorAction Stop
    $clients = @(Get-AzurClientsAll)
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
        $files = @(Get-AzurShaderFiles $p)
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
function Get-JapaneseFoxoRoot {
    $root = $env:AZUR_FOXO_HOME
    if (-not $root) {
        $root = [IO.Path]::Combine((Split-Path (Split-Path $PSScriptRoot)), 'work', 'Foxo')
    }
    foreach ($file in 'foxo\__main__.py', 'requirements.txt', '.venv312\pyvenv.cfg', '.venv312\Scripts\python.exe', '.venv312\Scripts\pythonw.exe') {
        if (-not (Test-Path -LiteralPath ([IO.Path]::Combine($root, $file)) -PathType Leaf -ErrorAction SilentlyContinue)) {
            Write-Warning "Foxo 环境不完整：在 $root 中找不到 $file。"
            Write-Host '安装指南：https://github.com/miaoyu2233/Foxo#readme'
            Write-Host '请下载 Foxo，在根目录运行 py -3.12 -m venv .venv312，再运行 .venv312\Scripts\python.exe -m pip install -r requirements.txt。'
            Write-Host '安装在其他位置时，请将 AZUR_FOXO_HOME 指向 Foxo 根目录。'
            return
        }
    }
    $root = (Resolve-Path -LiteralPath $root -ErrorAction Stop).Path
    $python = Join-Path $root '.venv312\Scripts\python.exe'
    $check = 'import sys; from PySide6 import QtWidgets; import requests, mss, numpy, PIL; sys.exit(0 if sys.version_info[:2] == (3, 12) else 1)'
    try {
        Push-Location -LiteralPath $root -ErrorAction Stop
        try {
            $output = & $python -c $check 2>&1
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "Foxo Python 3.12 环境或核心依赖检查失败。请按安装指南安装 requirements.txt。"
                if ($output) { Write-Host ($output | Out-String) }
                return
            }
        } finally {
            Pop-Location
        }
    } catch {
        Write-Warning ("无法检查 Foxo 环境：{0}" -f $_.Exception.Message)
        return
    }
    return $root
}

function Start-JapaneseFoxo {
    param([string]$Root)
    try {
        $python = Join-Path $Root '.venv312\Scripts\pythonw.exe'
        $session = (Get-Process -Id $PID).SessionId
        function Get-FoxoProcess {
            Get-CimInstance Win32_Process -Filter "Name='pythonw.exe' OR Name='python.exe'" -ErrorAction Stop |
            Where-Object { $_.SessionId -eq $session -and $_.CommandLine -match '(?:^|\s)-m\s+foxo(?:\s|$)' }
        }
        $running = Get-FoxoProcess
        if ($running) {
            Write-Host '已检测到现有 Foxo 进程，跳过重复启动。请在 Foxo 中确认翻译窗口已绑定 AzurPromiliaJP。'
            return
        }
        # 通过交互桌面启动，避免 Foxo 继承优化器的管理员权限。
        $desktop = New-Object -ComObject Shell.Application -ErrorAction Stop
        $desktop.ShellExecute($python, '-m foxo', (Resolve-Path -LiteralPath $root).Path, 'open', 1)
        $deadline = (Get-Date).AddSeconds(6)
        do {
            Start-Sleep -Milliseconds 750
            $running = Get-FoxoProcess
        } until ($running -or (Get-Date) -ge $deadline)
        if ($running) {
            Write-Host '已检测到 Foxo 进程。请在「应用窗口翻译」中选择 AzurPromiliaJP，并在游戏中确认译文是否显示。'
        } else {
            Write-Warning "未检测到 Foxo 进程。请从 $Root 运行 run_foxo.bat 检查环境；优化器将继续处理游戏进程。"
        }
    } catch {
        Write-Warning ("Foxo 启动检查失败：{0}" -f $_.Exception.Message)
    }
}

function Invoke-SelectedMode {
    param([int]$Mode)
    Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1') -Force -ErrorAction Stop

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
        return
    }

    # ---------- 模式 3/4 ----------
    $doLaunch = $Mode -in 3, 5
    if ($doLaunch) {
        $clients = @(Get-AzurClientsAll -ErrorAction Stop)
        if ($Mode -eq 5) {
            $client = $clients | Where-Object Key -eq 'JP' | Select-Object -First 1
            if (-not $client -or ($ServerKey -and $ServerKey -ne 'JP')) {
                throw '选项 5 需要已安装的日服客户端。其他服务器请使用选项 3。'

            }
        } else {
            $client = Select-AzurClientAll $clients $ServerKey
        }
        if (-not $client) {
            throw '已返回模式选择菜单。'
        }
        if ($Mode -eq 5) {
            $foxoRoot = Get-JapaneseFoxoRoot
            if (-not $foxoRoot) {
                throw 'Foxo 环境缺失，日服启动已取消。'
            }
        }
        $startPath = $client.LauncherPath
        if (-not $startPath) { $startPath = $client.ExePath }
        if (-not $startPath -or -not (Test-Path -LiteralPath $startPath -PathType Leaf)) {
            throw '启动文件不存在，请检查安装目录后重试。'
        }
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = [Security.Principal.WindowsPrincipal]::new($identity)
        if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
            if ($ElevatedWorker) { throw '未取得管理员权限。' }
            Write-Host '启动优化需要管理员权限，请在 UAC 窗口确认。' -ForegroundColor Yellow
            $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $script:OptimizerEntryPath),
                '-ElevatedWorker', '-Mode', $Mode, '-WaitSeconds', $WaitSeconds, '-Priority', $Priority)
            $arguments += @('-ServerKey', $client.Key)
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
                if ($child.ExitCode -eq 2) { throw '管理员窗口已结束本次操作。' }
                if ($child.ExitCode -ne 0) { throw "PowerShell exit code: $($child.ExitCode)" }
            } catch {
                throw ('管理员操作未完成： {0}' -f $_.Exception.Message)
            }
            return
        }
    }

    Write-Host "`n[系统] 应用性能设置……" -ForegroundColor Yellow

    if (Set-AzurHighPerformancePowerPlan -StateFile $StateFile) {
        Write-Host "  已确认性能电源方案生效。" -ForegroundColor Green
    } else {
        Write-Host "  电源计划切换失败。" -ForegroundColor DarkYellow
        Write-Host "  Windows 11 提示：现代待机（S0）笔记本可能没有「高性能」方案——请在 设置>系统>电源 里把电源模式设为「最佳性能」，或以管理员运行本脚本（会自动补建该方案）。" -ForegroundColor DarkYellow
    }

    & (Join-Path $PSScriptRoot 'lib\Set-AzurGameCapture.ps1')

    if ($ShutdownWsl) {
        if (Get-Command wsl.exe -ErrorAction SilentlyContinue) { wsl --shutdown; if ($LASTEXITCODE -eq 0) { Write-Host "  WSL 关闭命令执行成功。" } else { Write-Warning "WSL 关闭命令失败，退出码 $LASTEXITCODE。" } }
        else { Write-Host "  未找到 WSL，跳过。" -ForegroundColor DarkGray }
    }

    if ($Mode -eq 4) {
        Write-Host "`n系统设置步骤已结束，请查看上方各项结果。玩完运行 .\性能恢复.ps1 恢复电源计划。" -ForegroundColor Cyan
        return
    }

    # ---------- 启动 ----------
    if (-not $doLaunch) { return }

    Write-Host ("`n[启动] 目标客户端: {0} ({1})" -f $client.Label, $client.InstallDir) -ForegroundColor Yellow

    $launch = @{ FilePath = $startPath; ErrorAction = 'Stop' }
    if ($client.Key -eq 'CN' -and [IO.Path]::GetFileName($startPath) -ieq 'launcher.exe') { $launch.ArgumentList = 'source=2' }
    $programLabel = if ($client.LauncherPath) { '官方启动器' } else { '游戏程序' }
    $startedProcess = Start-Process @launch -PassThru
    Write-Host ("  已启动{0}进程：{1}" -f $programLabel, $startPath) -ForegroundColor Green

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
        throw '等待游戏进程超时。请检查客户端是否在更新或等待登录。'
    }
    Write-Host ("  检测到游戏进程: {0} (PID {1})" -f $game[0].ProcessName, $game[0].Id) -ForegroundColor Green

    # 关闭启动器（核心优化：启动器抢 CPU/内存）
    if ($client.Key -eq 'JP') {
        if ($Mode -eq 5) { Start-JapaneseFoxo -Root $foxoRoot }
        Write-Host '日服流程会跳过关闭启动器操作。' -ForegroundColor DarkYellow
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
        try { $p.PriorityClass = $pc; Write-Host ("  已设置 {0} (PID {1}) 优先级为 {2}" -f $p.ProcessName, $p.Id, $Priority) -ForegroundColor Green } catch { Write-Warning ("无法设置进程优先级：{0}" -f $_.Exception.Message) }
    }

    Write-Host ""
    Write-Host "==================================================" -ForegroundColor Cyan
    Write-Host " 启动流程结束。进入游戏后可参考以下设置：" -ForegroundColor Cyan
    Write-Host "   - 关掉 DLSS（该游戏 DLSS 有降帧 bug），用 FSR/原生+TAA" -ForegroundColor Yellow
    Write-Host "   - 关闭动态分辨率；帧率上限锁到显示器刷新率" -ForegroundColor Yellow
    Write-Host "   - 玩久了越玩越卡 = 内存泄漏，大退重进即可" -ForegroundColor Yellow
    Write-Host "   - 玩完运行 .\性能恢复.ps1 恢复电源计划" -ForegroundColor Yellow
    Write-Host "==================================================" -ForegroundColor Cyan
}

Write-Banner
if ($Mode -ne -1) {
    if ($Mode -eq 0) { Write-Host "已退出。" -ForegroundColor DarkGray; return }
    try {
        Invoke-SelectedMode -Mode $Mode
        return
    } catch {
        if ($global:AzurGuiWorker) { throw }
        Write-Warning $_.Exception.Message
        if ($ElevatedWorker) {
            # 在临时管理员窗口保留具体错误，确认后返回原窗口。
            Read-Host '按回车返回原窗口' | Out-Null
            exit 2
        }
        $ServerKey = ''
    }
}

while ($true) {
    Write-Host "`n请选择模式:" -ForegroundColor Yellow
    Write-Host "  [1] 仅清理缓存（不优化、不启动游戏）"
    Write-Host "  [3] 性能优化 + 启动游戏（不清理）"
    Write-Host "  [4] 仅应用性能优化（切电源计划，不启动游戏）"
    Write-Host "  [5] 性能优化 + 启动日服与 Foxo 翻译"
    Write-Host "  [0] 退出"
    $pick = Read-MenuChoice "输入编号"
    if ($null -eq $pick) { return }
    $choice = 0
    if (-not [int]::TryParse([string]$pick, [ref]$choice)) { $choice = -1 }
    if ($choice -notin 0, 1, 3, 4, 5) { Write-Host "无效选择，请重新输入。" -ForegroundColor Red; continue }
    if ($choice -eq 0) { Write-Host "已退出。" -ForegroundColor DarkGray; return }
    try {
        Invoke-SelectedMode -Mode $choice
    } catch {
        Write-Warning $_.Exception.Message
        $ServerKey = ''
    }
}

# SIG # Begin signature block
# MIId0wYJKoZIhvcNAQcCoIIdxDCCHcACAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCA9CTlPjVnmUkC1
# CN7b1z5DfVTXN3lEsa7TVw8qO/fTRKCCF4AwggRCMIICqqADAgECAhAkrpYa0MrH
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
# MwhWJMCeOup41EXo1TV7eDCCBY0wggR1oAMCAQICEA6bGI750C3n79tQ4ghAGFow
# DQYJKoZIhvcNAQEMBQAwZTELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lDZXJ0
# IEluYzEZMBcGA1UECxMQd3d3LmRpZ2ljZXJ0LmNvbTEkMCIGA1UEAxMbRGlnaUNl
# cnQgQXNzdXJlZCBJRCBSb290IENBMB4XDTIyMDgwMTAwMDAwMFoXDTMxMTEwOTIz
# NTk1OVowYjELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lDZXJ0IEluYzEZMBcG
# A1UECxMQd3d3LmRpZ2ljZXJ0LmNvbTEhMB8GA1UEAxMYRGlnaUNlcnQgVHJ1c3Rl
# ZCBSb290IEc0MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAv+aQc2je
# u+RdSjwwIjBpM+zCpyUuySE98orYWcLhKac9WKt2ms2uexuEDcQwH/MbpDgW61bG
# l20dq7J58soR0uRf1gU8Ug9SH8aeFaV+vp+pVxZZVXKvaJNwwrK6dZlqczKU0RBE
# EC7fgvMHhOZ0O21x4i0MG+4g1ckgHWMpLc7sXk7Ik/ghYZs06wXGXuxbGrzryc/N
# rDRAX7F6Zu53yEioZldXn1RYjgwrt0+nMNlW7sp7XeOtyU9e5TXnMcvak17cjo+A
# 2raRmECQecN4x7axxLVqGDgDEI3Y1DekLgV9iPWCPhCRcKtVgkEy19sEcypukQF8
# IUzUvK4bA3VdeGbZOjFEmjNAvwjXWkmkwuapoGfdpCe8oU85tRFYF/ckXEaPZPfB
# aYh2mHY9WV1CdoeJl2l6SPDgohIbZpp0yt5LHucOY67m1O+SkjqePdwA5EUlibaa
# RBkrfsCUtNJhbesz2cXfSwQAzH0clcOP9yGyshG3u3/y1YxwLEFgqrFjGESVGnZi
# fvaAsPvoZKYz0YkH4b235kOkGLimdwHhD5QMIR2yVCkliWzlDlJRR3S+Jqy2QXXe
# eqxfjT/JvNNBERJb5RBQ6zHFynIWIgnffEx1P2PsIV/EIFFrb7GrhotPwtZFX50g
# /KEexcCPorF+CiaZ9eRpL5gdLfXZqbId5RsCAwEAAaOCATowggE2MA8GA1UdEwEB
# /wQFMAMBAf8wHQYDVR0OBBYEFOzX44LScV1kTN8uZz/nupiuHA9PMB8GA1UdIwQY
# MBaAFEXroq/0ksuCMS1Ri6enIZ3zbcgPMA4GA1UdDwEB/wQEAwIBhjB5BggrBgEF
# BQcBAQRtMGswJAYIKwYBBQUHMAGGGGh0dHA6Ly9vY3NwLmRpZ2ljZXJ0LmNvbTBD
# BggrBgEFBQcwAoY3aHR0cDovL2NhY2VydHMuZGlnaWNlcnQuY29tL0RpZ2lDZXJ0
# QXNzdXJlZElEUm9vdENBLmNydDBFBgNVHR8EPjA8MDqgOKA2hjRodHRwOi8vY3Js
# My5kaWdpY2VydC5jb20vRGlnaUNlcnRBc3N1cmVkSURSb290Q0EuY3JsMBEGA1Ud
# IAQKMAgwBgYEVR0gADANBgkqhkiG9w0BAQwFAAOCAQEAcKC/Q1xV5zhfoKN0Gz22
# Ftf3v1cHvZqsoYcs7IVeqRq7IviHGmlUIu2kiHdtvRoU9BNKei8ttzjv9P+Aufih
# 9/Jy3iS8UgPITtAq3votVs/59PesMHqai7Je1M/RQ0SbQyHrlnKhSLSZy51PpwYD
# E3cnRNTnf+hZqPC/Lwum6fI0POz3A8eHqNJMQBk1RmppVLC4oVaO7KTVPeix3P0c
# 2PR3WlxUjG/voVA9/HYJaISfb8rbII01YBwCA8sgsKxYoA5AY8WYIsGyWfVVa88n
# q2x2zm8jLfR+cWojayL/ErhULSd+2DrZ8LaHlv1b0VysGMNNn3O3AamfV6peKOK5
# lDCCBrQwggScoAMCAQICEA3HrFcF/yGZLkBDIgw6SYYwDQYJKoZIhvcNAQELBQAw
# YjELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lDZXJ0IEluYzEZMBcGA1UECxMQ
# d3d3LmRpZ2ljZXJ0LmNvbTEhMB8GA1UEAxMYRGlnaUNlcnQgVHJ1c3RlZCBSb290
# IEc0MB4XDTI1MDUwNzAwMDAwMFoXDTM4MDExNDIzNTk1OVowaTELMAkGA1UEBhMC
# VVMxFzAVBgNVBAoTDkRpZ2lDZXJ0LCBJbmMuMUEwPwYDVQQDEzhEaWdpQ2VydCBU
# cnVzdGVkIEc0IFRpbWVTdGFtcGluZyBSU0E0MDk2IFNIQTI1NiAyMDI1IENBMTCC
# AiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBALR4MdMKmEFyvjxGwBysdduj
# Rmh0tFEXnU2tjQ2UtZmWgyxU7UNqEY81FzJsQqr5G7A6c+Gh/qm8Xi4aPCOo2N8S
# 9SLrC6Kbltqn7SWCWgzbNfiR+2fkHUiljNOqnIVD/gG3SYDEAd4dg2dDGpeZGKe+
# 42DFUF0mR/vtLa4+gKPsYfwEu7EEbkC9+0F2w4QJLVSTEG8yAR2CQWIM1iI5PHg6
# 2IVwxKSpO0XaF9DPfNBKS7Zazch8NF5vp7eaZ2CVNxpqumzTCNSOxm+SAWSuIr21
# Qomb+zzQWKhxKTVVgtmUPAW35xUUFREmDrMxSNlr/NsJyUXzdtFUUt4aS4CEeIY8
# y9IaaGBpPNXKFifinT7zL2gdFpBP9qh8SdLnEut/GcalNeJQ55IuwnKCgs+nrpuQ
# NfVmUB5KlCX3ZA4x5HHKS+rqBvKWxdCyQEEGcbLe1b8Aw4wJkhU1JrPsFfxW1gao
# u30yZ46t4Y9F20HHfIY4/6vHespYMQmUiote8ladjS/nJ0+k6MvqzfpzPDOy5y6g
# qztiT96Fv/9bH7mQyogxG9QEPHrPV6/7umw052AkyiLA6tQbZl1KhBtTasySkuJD
# psZGKdlsjg4u70EwgWbVRSX1Wd4+zoFpp4Ra+MlKM2baoD6x0VR4RjSpWM8o5a6D
# 8bpfm4CLKczsG7ZrIGNTAgMBAAGjggFdMIIBWTASBgNVHRMBAf8ECDAGAQH/AgEA
# MB0GA1UdDgQWBBTvb1NK6eQGfHrK4pBW9i/USezLTjAfBgNVHSMEGDAWgBTs1+OC
# 0nFdZEzfLmc/57qYrhwPTzAOBgNVHQ8BAf8EBAMCAYYwEwYDVR0lBAwwCgYIKwYB
# BQUHAwgwdwYIKwYBBQUHAQEEazBpMCQGCCsGAQUFBzABhhhodHRwOi8vb2NzcC5k
# aWdpY2VydC5jb20wQQYIKwYBBQUHMAKGNWh0dHA6Ly9jYWNlcnRzLmRpZ2ljZXJ0
# LmNvbS9EaWdpQ2VydFRydXN0ZWRSb290RzQuY3J0MEMGA1UdHwQ8MDowOKA2oDSG
# Mmh0dHA6Ly9jcmwzLmRpZ2ljZXJ0LmNvbS9EaWdpQ2VydFRydXN0ZWRSb290RzQu
# Y3JsMCAGA1UdIAQZMBcwCAYGZ4EMAQQCMAsGCWCGSAGG/WwHATANBgkqhkiG9w0B
# AQsFAAOCAgEAF877FoAc/gc9EXZxML2+C8i1NKZ/zdCHxYgaMH9Pw5tcBnPw6O6F
# TGNpoV2V4wzSUGvI9NAzaoQk97frPBtIj+ZLzdp+yXdhOP4hCFATuNT+ReOPK0mC
# efSG+tXqGpYZ3essBS3q8nL2UwM+NMvEuBd/2vmdYxDCvwzJv2sRUoKEfJ+nN57m
# QfQXwcAEGCvRR2qKtntujB71WPYAgwPyWLKu6RnaID/B0ba2H3LUiwDRAXx1Neq9
# ydOal95CHfmTnM4I+ZI2rVQfjXQA1WSjjf4J2a7jLzWGNqNX+DF0SQzHU0pTi4dB
# wp9nEC8EAqoxW6q17r0z0noDjs6+BFo+z7bKSBwZXTRNivYuve3L2oiKNqetRHdq
# fMTCW/NmKLJ9M+MtucVGyOxiDf06VXxyKkOirv6o02OoXN4bFzK0vlNMsvhlqgF2
# puE6FndlENSmE+9JGYxOGLS/D284NHNboDGcmWXfwXRy4kbu4QFhOm0xJuF2EZAO
# k5eCkhSxZON3rGlHqhpB/8MluDezooIs8CVnrpHMiD2wL40mm53+/j7tFaxYKIqL
# 0Q4ssd8xHZnIn/7GELH3IdvG2XlM9q7WP/UwgOkw/HQtyRN62JK4S1C8uw3PdBun
# vAZapsiI5YKdvlarEvf8EA+8hcpSM9LHJmyrxaFtoza2zNaQ9k+5t1wwggbtMIIE
# 1aADAgECAhAIT9wzT35FTtvDD4/5khg1MA0GCSqGSIb3DQEBCwUAMGkxCzAJBgNV
# BAYTAlVTMRcwFQYDVQQKEw5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4RGlnaUNl
# cnQgVHJ1c3RlZCBHNCBUaW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYgMjAyNSBD
# QTEwHhcNMjYwODA1MDAwMDAwWhcNMzcxMTA0MjM1OTU5WjBjMQswCQYDVQQGEwJV
# UzEXMBUGA1UEChMORGlnaUNlcnQsIEluYy4xOzA5BgNVBAMTMkRpZ2lDZXJ0IFNI
# QTI1NiBSU0E0MDk2IFRpbWVzdGFtcCBSZXNwb25kZXIgMjAyNiAxMIICIjANBgkq
# hkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAtnum8sn+zUr41JtMZbP9OMYw+HwJDpG5
# xkIu/lqcfNYmMX81YmsUiHLbh9ykpeWBGKTLhYBrAN9Tdg/QEzG32XcObmgIblnr
# 0CoQ3WSAeDZ6nH6X6VkFyYkJw3QBJREwvm4UhLzSxmwPA7cFKRTEOMsmEEj6qJk/
# dqLEAL+oQYuOwE2UuiX1Vnul8YReIyWd4kgLn9gq6LNXM0UplkR6jL/QHxmb6fMo
# GBJYbnaUI7XD6cKDpekK2SVMld4iDbzeHDtOaaxldH5IxuNusQ69nd8/ZXEiB5Hb
# xj3RlK13cX1W4DlFXKdv/CEhM8Cj1vvlmvhNroyPdRGbbpBlgyf8Wdu5N6ByhFwU
# Rn0U6ozlPoxN22v+fviUhP+6DR547OZnpBMWDfei1f5sVGwiiW/KQTWOK97g+4RJ
# pPzPNV4VYMAwO2jM2Aty2QYPVmOQTJm0msuXnJrSbl2gf9JylpkJlWXqk1Q4LJsx
# z+TELoQCZIljbgvTJgoPU2R12ydv8i1UqL/adelA0y7U9Pmmtbze9Xx3rtajC5Sz
# Qd1jgfwAwsa90v9YcSPdmeoyoBBA/27cCL237l5DTYYPDLQ4ON3OLTGWnvRb6jDr
# f/T75gMRfUzSLCBQfBusm9+mSWRlC/Df6S/e9Q8i13CuhzOT2Jx+V/nlbXM4QoBw
# lUAhelwwJT0CAwEAAaOCAZUwggGRMAwGA1UdEwEB/wQCMAAwHQYDVR0OBBYEFBTJ
# Y4owLtRK+26U8+bjQH717M3iMB8GA1UdIwQYMBaAFO9vU0rp5AZ8esrikFb2L9RJ
# 7MtOMA4GA1UdDwEB/wQEAwIHgDAWBgNVHSUBAf8EDDAKBggrBgEFBQcDCDCBlQYI
# KwYBBQUHAQEEgYgwgYUwJAYIKwYBBQUHMAGGGGh0dHA6Ly9vY3NwLmRpZ2ljZXJ0
# LmNvbTBdBggrBgEFBQcwAoZRaHR0cDovL2NhY2VydHMuZGlnaWNlcnQuY29tL0Rp
# Z2lDZXJ0VHJ1c3RlZEc0VGltZVN0YW1waW5nUlNBNDA5NlNIQTI1NjIwMjVDQTEu
# Y3J0MF8GA1UdHwRYMFYwVKBSoFCGTmh0dHA6Ly9jcmwzLmRpZ2ljZXJ0LmNvbS9E
# aWdpQ2VydFRydXN0ZWRHNFRpbWVTdGFtcGluZ1JTQTQwOTZTSEEyNTYyMDI1Q0Ex
# LmNybDAgBgNVHSAEGTAXMAgGBmeBDAEEAjALBglghkgBhv1sBwEwDQYJKoZIhvcN
# AQELBQADggIBAI3FOmEenVIK35msCYB+fShAsWvSYvLBItoNdAgQ2jIqrGsVsluX
# MJU/+mRebBc52s6lbKAvOVPXaizmKkMLLflEEKDZQx4CkS2t8aHPjkXha3hYZ010
# htFa3dhNgmalH5vuWvh3tTCf4frTS7gPtGc4Z/xaPhQ2AB1mR8eEe/WbH0RWHvVI
# l6VwQ3+g5FKNfN2N/DWJkf13w2H+2GfqEfbd35Ww8CvoYBjLNIDTadcPWdgsjsiO
# aK/7EsKJgLjUNIVgvcaFOLLQ/GlrA+0ZHJoFUbOr5SJN8zykPspXIXlpDJY/gqFU
# ZRROeab9GVgmhbdOJcD/63RhxPahFUGbckRONqMe6DYAv6/mOG0pWd3cPStsdcS7
# buj5DyniwRY8yooMH6ptx5vpP/pZzBPBeZD2U4IsthyxB5Jaa8qrOkB5z160TXiM
# 5ADMspZ0TfD9MJoq0tFpFPssKRFhWeEDYPvcUuN7U7lvcdHl4ezQ3NT/7Ffs1sR1
# yh/LRbdZ3B3Vc6q2WmD8mDC0p9kzl2o73iVtS946IkEj7FkRsZGww1teYxERROC7
# 45xrtjvcw9ZyyUjHZWGRIpJeMNsPquCDf0fkyHtB+J4AiNZqCQk23rxh+KbpyMTN
# VKItJ5l92Svl20U9NbqMBOVYl1h54NEYLJq1/xHWFKPNK903zJZA9P2DMYIFqTCC
# BaUCAQEwTTA5MTcwNQYDVQQDDC5FeHBHaWZ0aWEgQXp1ciBQcm9taWxpYSBPcHRp
# bWl6ZXIgQ29kZSBTaWduaW5nAhAkrpYa0MrHuEf6P6t3S1+IMA0GCWCGSAFlAwQC
# AQUAoIGEMBgGCisGAQQBgjcCAQwxCjAIoAKAAKECgAAwGQYJKoZIhvcNAQkDMQwG
# CisGAQQBgjcCAQQwHAYKKwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZI
# hvcNAQkEMSIEIM5Oi4CiLhGfMID7HZAI33GMw7RARVYZRxN0stTuH1iEMA0GCSqG
# SIb3DQEBAQUABIIBgKfscpBktwYPeksD0RNJXECDVM8WYQTKaeyj88rsYVR/47jb
# iR7/ebnnwHNJuyltjvvjziqmnn9dSK/ng4GOepQ3G1UFcH0jeX6Er7qn4dCtDEqS
# JJtp3kdwWxMRxYeUdovHJEAZsGeydtfLiAIn1rR+RE+cUnjfJNOrX7jPWLzbdPue
# Dk2t/Shyx+GvNys2N3GxEZb1PVLWUf4yELl54VDdWKynmt3VN2TVvbX2VrV2WZdD
# k2D9/C0N7K+HKyz8AGpXn5bdMMIkhJBCH+Yy8HrDvdONwy9EM4iJ/MI+OTrPpODU
# jJmwh3KEMXJLhMZEXD+GOQoQQ8IvbSdv/MpU29Ifw4GGKHR9k8HBkQbUTJjzqMSl
# 4PLJ6s4l0T3XHTr5zKDt8NdoWid6hj7TYmtskmULnTXjIOrjpJkqrJxSCgJVNhs7
# ZEgAEjhWaJxsLfdK2uQHDiUGwlFhbM95ZVOzTk2J5l8+vM9+dJfYwlu3bheztmqB
# 2h+08mOnnSb7HciAW6GCAyYwggMiBgkqhkiG9w0BCQYxggMTMIIDDwIBATB9MGkx
# CzAJBgNVBAYTAlVTMRcwFQYDVQQKEw5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4
# RGlnaUNlcnQgVHJ1c3RlZCBHNCBUaW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYg
# MjAyNSBDQTECEAhP3DNPfkVO28MPj/mSGDUwDQYJYIZIAWUDBAIBBQCgaTAYBgkq
# hkiG9w0BCQMxCwYJKoZIhvcNAQcBMBwGCSqGSIb3DQEJBTEPFw0yNjEyMDIwNzMx
# MTFaMC8GCSqGSIb3DQEJBDEiBCCX4FoSPd3asmNlDT7lAYVModpHrQ7gcledGYZU
# kIsa4TANBgkqhkiG9w0BAQEFAASCAgChkaod6XS40BI7PRosu5YAQAPXcG8puJFv
# Sgam/TS0HU/Gw5mjP6bLWz04tNs7HTxp3if5iulkdEo/hCzIBl3KulYzO3JuqVYi
# kIMqjilkujKsBfQSXZPezJ/YXb+/T4roIT846hLOB/JlvWfaLoo2m1mhGJxhjPnu
# UULgQalui1R8y6rd8BVFTY7qqyhvkcNlhonamuL7a5Rqw8nFzJNMNhpRqPnSYlET
# KsliDzzE93i43BYpx+AWYWP2CutVtyOuDt7ocejV2ZtjcmRuJ1shMAoav6Gau8El
# ZW5aFr5ufOZkmi39LlwjtjBTVhIkLqBwunL4/AWxXCX2WHmWic9fgz8hbVRu0+kN
# jvXeg3DdAG7AEE88VX4mzrcvatYAg2hTsbfSKSlzXYkcIVajrQvHLfi5NIr2agwo
# qHXyULFxtoIxaN3DPrGTSNnKKT6S/BShSrYu6B9FULQSUuG4pSXOQZNz9CfrknBL
# DiTuO6Z9WYc9yKOTOY6Y/HzLVrAJUCAvPgUta6iv0TvD5rswAOZG9gM9OL+8yADV
# yRosNxu/6TxgpVwu0cUBBWvQEldr99D8S1yVV+gAw/aODvBbW670ENtLyFEbt/pR
# MMnwydqCPne98DPbZT4E+wA//Bvm7fY9dZRslC0iEtl2LsY+Ekx3AznYK4i/Xhi2
# jHG8iO/H/Q==
# SIG # End signature block
