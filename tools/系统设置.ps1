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
param([switch]$Remove, [switch]$ElevatedWorker)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force

# 不是管理员则自提权重跑；提权后仍不是管理员就报错退出，避免反复拉起自身。
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    if ($ElevatedWorker) { throw '未取得管理员权限。' }
    Write-Host "需要管理员权限，正在请求提权（会弹出 UAC）……" -ForegroundColor Yellow
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $MyInvocation.MyCommand.Path), '-ElevatedWorker')
    if ($Remove) { $arguments += '-Remove' }
    try {
        $child = Start-Process powershell.exe -Verb RunAs -ArgumentList $arguments -PassThru -ErrorAction Stop
        $child.WaitForExit()
    } catch {
        throw ('管理员启动失败或已取消: {0}' -f $_.Exception.Message)
    }
    exit $child.ExitCode
}

# ---------- 自动收集路径（不写死） ----------
$paths = New-Object System.Collections.Generic.List[string]

foreach ($c in @(Get-AzurClients)) {
    if ($c.ExePath)      { $paths.Add((Split-Path -Parent $c.ExePath)) }
    if ($c.LauncherPath) { $paths.Add((Split-Path -Parent $c.LauncherPath)) }
}
foreach ($p in (Get-AzurCachePaths)) {
    $paths.Add((Join-Path $p 'ShaderProgramCodeCache'))
}
$paths = $paths | Select-Object -Unique | Where-Object { $_ -and (Test-Path -LiteralPath $_ -ErrorAction SilentlyContinue) }

Write-Host "将处理以下路径的 Defender 排除项:" -ForegroundColor Cyan
$paths | ForEach-Object { Write-Host ("  {0}" -f $_) }

. (Join-Path $PSScriptRoot 'lib\Azur-Defender.ps1')
Update-AzurExclusions $paths ([bool]$Remove) 1

if (-not $Remove) {
    & (Join-Path $PSScriptRoot 'lib\Set-AzurGameCapture.ps1')
}

Write-Host ""
if (-not $Remove) {
    Write-Host "完成。当前 Defender 排除路径:" -ForegroundColor Cyan
    (Get-MpPreference -ErrorAction SilentlyContinue).ExclusionPath
} else {
    Write-Host "已还原。" -ForegroundColor Cyan
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCB+Mh21SJnhQTwH
# +PMkqDYClxpDzx+5B4wx2hujuRwX+qCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBXo/SnXHWt/ANTyXYmk6W8
# X7DDKqUouF7uUmabnPl2/zANBgkqhkiG9w0BAQEFAASCAYB68nRN4DKvyuk/lUE5
# A6k958/YVbTYt7OhL8dWIWAQtpSGEJqIHpo7QbmvOPnli9100sfcxACGYVt8/Kp3
# tUeypTNjlcFNmst0BH6xo7jB4ekWvUkmVsCjM3l+Wr3zm44ASvtmRYlWrqFe/Ge8
# DSnAFfW5KAnwzydKSgz5bHnLTzuxVcBWuta9diIcphi+fQUD66EP5GICKn5VWRMA
# 6Ac14NW/oh8rFwQVc1Ol1r74lOeDvQqF4LUcrYu/YabmDZQUPwYKwPPlF2Vw2SX6
# kZt/999ScLkOQJldWNIR5BpAbDPSTe/b6guSGwlE1lazNiHbijBdvBB2i23Hew+S
# 9QEDJVjLmz9nCnnoRfS86s4QZDTmbp37+KlPqgGJ44OokB4FbJidjZH/qaZj935X
# T7PrOVAdnMWAXRz5WpGVb7neQudkSP4W5OBkQfoxSo90g45FGH1+B2QSzkd817Lf
# bUaxo4Vcmb979tXQQFYSUGqUFXmrX3Z+JRRE8Vs3Nv3p+KE=
# SIG # End signature block
