<#
.SYNOPSIS
  《蓝色星原：旅谣》缓存联接登录自愈：每次登录自动检查并重建目录联接。

.DESCRIPTION
  清理软件/系统清理可能删掉 %TEMP% 下的目录联接，导致缓存退回系统盘。
  本脚本注册一个「登录时」计划任务，自动重建联接（幂等，调用迁移逻辑）。

  powershell -ExecutionPolicy Bypass -File .\登录自愈.ps1 -Install              # 安装登录自愈任务
  powershell -ExecutionPolicy Bypass -File .\登录自愈.ps1 -Install -TargetDir D:\AzurPromilia_Cache
  powershell -ExecutionPolicy Bypass -File .\登录自愈.ps1 -Status               # 查看状态
  powershell -ExecutionPolicy Bypass -File .\登录自愈.ps1 -Heal                 # 立即检查并修复一次
  powershell -ExecutionPolicy Bypass -File .\登录自愈.ps1 -Uninstall            # 卸载任务

  任务名: AzurPromilia-CacheJunctionHeal
  触发:   当前用户登录后 20 秒
  日志:   脚本目录 自愈日志.txt
#>
[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Uninstall,
    [switch]$Status,
    [switch]$Heal,
    [string]$TargetDir = ''
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force
$TaskName = 'AzurPromilia-CN-CacheJunctionHeal'
$Log = Join-Path $PSScriptRoot '自愈日志.txt'

function Write-Log {
    param([string]$Text)
    ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text) | Out-File -LiteralPath $Log -Append -Encoding utf8
}

function Do-Heal {
    param([string]$Dir)
    if (-not $Dir) { $Dir = Get-AzurSuggestionTarget }
    if (-not $Dir) { Write-Log 'ERROR 无法确定目标目录'; return $false }

    $before = @()
    $after = @()
    foreach ($p in (Get-AzurCachePaths)) {
        $n = Split-Path -Leaf $p
        $s = if (-not (Test-Path -LiteralPath $p)) { '缺失' }
             elseif (Get-AzurRedirect $p) { '联接' }
             else { '普通目录' }
        $before += "$n=$s"
    }

    $rows = @(Invoke-AzurJunctionMigrate -TargetDir $Dir)

    foreach ($p in (Get-AzurCachePaths)) {
        $n = Split-Path -Leaf $p
        $s = if (-not (Test-Path -LiteralPath $p)) { '缺失' }
             elseif (Get-AzurRedirect $p) { '联接' }
             else { '普通目录' }
        $after += "$n=$s"
    }

    $b = $before -join '; '; $a = $after -join '; '
    if ($a -match '普通目录|缺失') {
        Write-Log "修复失败 | 检查前: $b | 检查后: $a"
        return $false
    }
    $action = if ($b -eq $a) { '无变化' } else { '已修复' }
    Write-Log "$action | 检查前: $b | 检查后: $a"
    return $true
}

# ---------- 状态 ----------
if ($Status) {
    "计划任务 '$TaskName':"
    $t = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($t) {
        $info = Get-ScheduledTaskInfo -TaskName $TaskName -ErrorAction SilentlyContinue
        [pscustomobject]@{ State = $t.State; LastRun = $info.LastRunTime; LastResult = $info.LastTaskResult } | Format-List | Out-Host
        $t.Triggers | Select-Object -First 1 | Format-List | Out-Host
    } else { '  未安装（运行 -Install 安装）' }
    "`n当前联接状态:"
    foreach ($p in (Get-AzurCachePaths)) {
        if (-not (Test-Path -LiteralPath $p)) { "  [缺失]    $p"; continue }
        if (Get-AzurRedirect $p) { "  [联接]    $p -> $(@((Get-AzurRedirect $p).Target)[0])" }
        else { "  [普通目录] $p" }
    }
    return
}

# ---------- 卸载 ----------
if ($Uninstall) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        '卸载失败（可能需要管理员）。'
    } else {
        "已卸载任务 '$TaskName'。"
    }
    return
}

# ---------- 立即修复一次 ----------
if ($Heal) {
    if (!(Do-Heal -Dir $TargetDir)) { throw "Cache repair failed. $Log" }
    '执行结果见日志: ' + $Log
    Get-Content -LiteralPath $Log -Tail 2 -ErrorAction SilentlyContinue
    return
}

# ---------- 安装 ----------
if ($Install) {
    if (-not $TargetDir) { $TargetDir = Get-AzurSuggestionTarget }
    if (-not $TargetDir) { '无法确定目标目录，请用 -TargetDir 指定。'; return }

    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    }

    $scriptPath = $MyInvocation.MyCommand.Path
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Heal -TargetDir "{1}"' -f $scriptPath, $TargetDir)
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $trigger.Delay = 'PT20S'
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 15)

    try {
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings `
            -Description '登录时检查并重建《蓝色星原：旅谣》缓存目录联接，防止缓存退回系统盘' -ErrorAction Stop | Out-Null
        "已安装任务 '$TaskName'：登录后 20 秒自动检查/重建联接，目标 $TargetDir"
        '立即测试执行一次……'
        Start-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 10
        $info = Get-ScheduledTaskInfo -TaskName $TaskName -ErrorAction SilentlyContinue
        "测试执行返回码: $($info.LastTaskResult)（0 = 成功）"
        Get-Content -LiteralPath $Log -Tail 1 -ErrorAction SilentlyContinue
    } catch {
        "安装失败: $($_.Exception.Message)"
    }
    return
}

'无操作。用法见脚本头部注释：-Install / -Uninstall / -Status / -Heal'

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDLKyJayq+RGWo8
# zjXZrdwM5BcCYCmpronFnbbq+EqGB6CCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCAEW/ncgNUp1TihtcRdXcoK
# SmO6p+PFEYTIGS6AffB51TANBgkqhkiG9w0BAQEFAASCAYAQI5R4QvN7iKKt9caZ
# v+cx8+e+uGwk0Hjsjde/wt1ifF16q6gGuJUiH4CpTxLq5HSYiOko6k316de1uUqs
# w+bVGDFGdLxfGOPVf13i/qJDPVxYLDL+QzKJJ9wx5bCEuEZ2GDX6vH4WUaQwTzac
# gCpaVQMcB0JjJZKwj37WnRH/222p9BkKJoDAINwPj5XfxUYPIOgUa4O9bp3VlGGu
# zxq4lLIsGJ1XW3ImzFs76se7e2jhjP+MBD7JTqfNwl9rMwbJiUWPPl1mMq1nOAnN
# sg8eG4/vY5NxZwPNCgQKdn74cbFsRe4+fmQoXqS052X+skHfQxn543csP9uOFHXk
# CTf2P+nig4nLXk9EIR9Ux4cxkMysdSOnI04+kvMJTvytT+YvWkm9eWzKwbyt9Yki
# 0bVRXB1UgLOo0yy598sLL1dM3hZC5V2nLNVnyIoB3XEV3lhjawdomPP1OBx0rUR6
# mWmNXx0ZCT6qwaaIlnsGOxL1AKRbShF1zdK/EIOzzxIJ7FQ=
# SIG # End signature block
