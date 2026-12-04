<#
  国服模式 1 清理缓存，模式 4 仅优化，模式 0 退出。
  国服所有游戏启动功能已暂时禁用。旧参数 -Mode 3 会提示后退出。
#>
[CmdletBinding()]
param(
    [ValidateSet(-1, 0, 1, 3, 4)]
    [int]$Mode = -1,
    [ValidateSet('', 'CN')]
    [string]$ClientKey = '',
    [string]$SelectedClientPath,
    [switch]$DetectOnly,
    [switch]$DryRun,
    [int]$WaitSeconds = 180,
    [ValidateSet('Normal', 'AboveNormal', 'High')]
    [string]$Priority = 'High',
    [switch]$ElevatedWorker,
    [switch]$CompatibilityMode,
    [switch]$KeepLauncher,
    [switch]$ShutdownWsl
)

. (Join-Path $PSScriptRoot 'lib\Azur-Launch.ps1')
if ($Mode -eq 3) { throw [NotSupportedException]::new($script:AzurCnLaunchNotice) }
$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force
$StateFile = Join-Path (Split-Path -Parent $PSScriptRoot) '状态-电源方案.txt'

function Write-Banner {
    Write-Host ""
    Write-Host "==================================================" -ForegroundColor Cyan
    Write-Host "  蓝色星原：旅谣 · 一键优化（国服 · 缓存管理与性能优化）" -ForegroundColor Cyan
    Write-Host "==================================================" -ForegroundColor Cyan
}

# ---------- 检测 ----------
if ($DetectOnly) {
    $clients = @(Get-AzurClients)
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
        $files = @(Get-AzurShaderFiles $p)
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
        return
    }

    # 性能优化
    Write-Host "`n应用性能优化……" -ForegroundColor Yellow

    if (Set-AzurHighPerformancePowerPlan -StateFile $StateFile) {
        Write-Host "  电源计划已切换为「高性能」。" -ForegroundColor Green
    } else {
        Write-Host "  电源计划切换失败。" -ForegroundColor DarkYellow
        Write-Host "  Windows 11 提示：现代待机（S0）笔记本可能没有「高性能」方案——请在 设置>系统>电源 里把电源模式设为「最佳性能」，或以管理员运行本脚本（会自动补建该方案）。" -ForegroundColor DarkYellow
    }

    & (Join-Path $PSScriptRoot 'lib\Set-AzurGameCapture.ps1')

    if ($ShutdownWsl) {
        if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
            wsl --shutdown
            Write-Host "  已关闭 WSL2，释放 vmmem 内存。" -ForegroundColor Green
        } else {
            Write-Host "  未找到 WSL，跳过。" -ForegroundColor DarkGray
        }
    }

    Write-Host "性能设置已应用。玩完后可运行「性能恢复」还原电源计划。" -ForegroundColor Cyan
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
    Write-Warning $script:AzurCnLaunchNotice
    Write-Host "  [4] 仅应用性能优化（切电源计划，不启动游戏）"
    Write-Host "  [0] 退出"
    $pick = Read-Host "输入编号"
    if ($null -eq $pick) { return }
    $choice = 0
    if (-not [int]::TryParse([string]$pick, [ref]$choice)) { $choice = -1 }
    if ($choice -notin 0, 1, 4) { Write-Host "无效选择，请重新输入。" -ForegroundColor Red; continue }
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAjkmarYP0wvA9g
# s5G8cZBRwPswOY4pbiN/tzqB5Aj7maCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBXGFAYblMcyi0qc5J+lLSS
# uDTsVZBrUzBN1fl4kEf/YTANBgkqhkiG9w0BAQEFAASCAYBSomdOGOlAlTVmxKLg
# jLj0uM7Aa73QWfL5ENGgfDFPZ86ZIOrUpmysTj0RKKrEYa1Dmw6QS59Iw0rG5TAz
# UF5SIGzV5JkLqAKyQxjgv6Nlj4qmjRtt2pPciP6Tai611R0MQxYWE/Tmd/dzkB/6
# Fz0UbA3yYyVxIm1kUlnZMrpnIeLPS0YLsoOczLDmbSl8kWpkdZKV09RmBtAFTwfo
# uUjCsKYTitun7FwiPL2xKp7Ng72IN3X1ZISsICgwyUT9M+1QHuHmeOjz/7xkYsO/
# 22IUlH/PFTRTAiAnsxNX8xyHwCNr3D/AZtfhMrCbSjHJci1cvHDYyE3A3B8JEoR8
# okikhksvw06r1fzDbmiglgQDVbiOxVoyXKIa5AOm7xO0JTIvWqmRcHTVLUDjqPCk
# RWTDm0FjgDAahfBoBJ3r47apv2u4R6CPly+9eDYF7XvfV21c8sBlWrP7vRgPDoVI
# hupeZPgUdNXu90QUyOTad5J6e2b+yMf2rEqE1v2WO3dseQc=
# SIG # End signature block
