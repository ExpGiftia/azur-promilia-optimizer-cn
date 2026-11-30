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

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCZQ5HaWPOm5KZs
# nd1G9htlyhTALGYFVyOHYx7YzJH5dqCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCu4xc8/eVs09MNDZFK8uhN
# bJ6y4PyIYf74Q2rFNy1FQjANBgkqhkiG9w0BAQEFAASCAYC9dXW2w/KEN5QWMU1L
# 0DgFO+fJg+xSovak4U1nJrsZN1w1Al6vFEd1qAn9itOSaGBbG4LhphDojm4uzDLo
# q9Ms+PCHarc4vuKwBxdE94EABGMzhlLxyWHqxtNVFy1+2dczl+CQKUvY8txwALYE
# OC0fHNifwY2nIA5GnDnLrbGJ6Qq0FAgjAH0d40W6Gfj/gtgo4P+vNFyMCndGMUfZ
# 072leGVkwzGk2soIeEvMrs7mM6pyzotNKQP8bogPmYdld5176/ve+yirGkR2ttO5
# yNi9QSGYFat9ctV2ZaoyN3E7jy8N3b82286YCgtUUQjXXfrB1sLbUq35LzfTtZmU
# dpn5DIfTiO4QhsvpkElYNg2u/SJorFP0ung19ADmdit9FfFMvYVdpshekSZMDao4
# cfY8tgAJi0/OejFb3sce9xuWeMBP8Zsfck5bfKlW0rG0Nw6EfPNRf/bQp3Ip1zwd
# dEiADDknBjDAboVjBAdCFaRJI2HfUpEYxFp3AUkN8znUFd8=
# SIG # End signature block
