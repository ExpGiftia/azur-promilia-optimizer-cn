<#
.SYNOPSIS
  全服版共享函数库（国服 + 国际服：日/韩/台）。
  供「一键启动-全服.ps1」使用: Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1')
  不包含任何写死的用户路径，全部自适应检测。
#>
Set-StrictMode -Off
$ErrorActionPreference = 'SilentlyContinue'

# ---------- 通用工具 ----------

function Find-ExeUnder {
    param([string]$Root, [string]$Name, [int]$MaxDepth = 4)
    if (-not $Root -or -not (Test-Path -LiteralPath $Root)) { return $null }
    $f = Get-ChildItem -LiteralPath $Root -Recurse -Depth $MaxDepth -Filter $Name -File -ErrorAction SilentlyContinue |
         Where-Object { $_.FullName -notmatch 'AntiCheatExpert|uninstall' } |
         Select-Object -First 1
    if ($f) { return $f.FullName }
    return $null
}

function Find-ExePatternUnder {
    param([string]$Root, [string]$Pattern, [int]$MaxDepth = 4)
    if (-not $Root -or -not (Test-Path -LiteralPath $Root)) { return $null }
    $f = Get-ChildItem -LiteralPath $Root -Recurse -Depth $MaxDepth -Filter $Pattern -File -ErrorAction SilentlyContinue |
         Where-Object { $_.FullName -notmatch 'AntiCheatExpert|uninstall' } |
         Select-Object -First 1
    if ($f) { return $f.FullName }
    return $null
}

function Get-FixedDriveRoots {
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue |
        ForEach-Object { $_.DeviceID } | Where-Object { $_ -match '^[A-Za-z]:\\?$' } |
        ForEach-Object { if ($_ -match '\\$') { $_ } else { $_ + '\' } }
}

function Get-AzurClientsAll {
    <#
      检测已安装的所有《蓝色星原：旅谣》客户端：国服(CN) + 国际服(JP/KR/TW)。
      返回: Key(CN/JP/KR/TW), Label, InstallDir, ExePath, LauncherPath
    #>
    if ($global:AzurGuiSelectedClient) { return $global:AzurGuiSelectedClient }
    $clients = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    $cnInstallDirs = @()

    function Add-Client {
        param([string]$Key, [string]$Label, [string]$Dir, [string]$Exe, [string]$Launcher)
        if (-not $Exe -and -not $Launcher) { return }
        $id = "$Key|$Exe|$Launcher"
        if ($seen.ContainsKey($id)) { return }
        $seen[$id] = $true
        $clients.Add([pscustomobject]@{
            Key = $Key; Label = $Label; InstallDir = $Dir
            ExePath = $Exe; LauncherPath = $Launcher
        })
    }

    $uninstallKeys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $entries = Get-ItemProperty -Path $uninstallKeys -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName }
    $cnInstallDirs = @($entries | Where-Object { $_.DisplayName -match '蓝色星原' } | ForEach-Object { [string]$_.InstallLocation } | Where-Object { $_ })

    $entries | ForEach-Object {
        $dir = [string]$_.InstallLocation
        if ($_.DisplayName -match '蓝色星原') {
            Add-Client 'CN' '国服（蓝色星原：旅谣）' $dir (Find-ExeUnder $dir 'AzurPromilia.exe') (Find-ExeUnder $dir 'launcher.exe')
        } elseif ($_.DisplayName -match 'アズールプロミリア|AZUPRO' -or $dir -match 'Yostar') {
            Add-Client 'JP' '日服（Yostar）' $dir (Find-ExeUnder $dir 'AzurPromiliaJP.exe') (Find-ExeUnder $dir 'AZUPRO_JP_Gamelauncher.exe')
        } elseif ($_.DisplayName -match '아주르 프로밀리아' -or $dir -match 'Nexon') {
            Add-Client 'KR' '韩服（Nexon）' $dir (Find-ExePatternUnder $dir 'AzurPromilia*.exe') (Find-ExePatternUnder $dir 'nexon*.exe')
        } elseif ($_.DisplayName -match '藍色星原|AzurPromilia|Azur Promilia') {
            Add-Client 'TW' '台服（JIMI）' $dir (Find-ExePatternUnder $dir 'AzurPromilia*.exe') (Find-ExePatternUnder $dir 'launcher*.exe')
        }
    }

    foreach ($r in (Get-FixedDriveRoots)) {
        $cnDir = Join-Path $r 'AzurPromilia'
        if (Test-Path -LiteralPath $cnDir) {
            if ($cnInstallDirs -contains $cnDir) {
                Add-Client 'CN' '国服（蓝色星原：旅谣）' $cnDir (Find-ExeUnder $cnDir 'AzurPromilia.exe') (Find-ExeUnder $cnDir 'launcher.exe')
            } else {
                Add-Client 'TW' '台服/其他（非国服）' $cnDir (Find-ExePatternUnder $cnDir 'AzurPromilia*.exe') (Find-ExePatternUnder $cnDir 'launcher*.exe')
            }
        }
        $ygDir = Join-Path $r 'YostarGames'
        if (Test-Path -LiteralPath $ygDir) {
            Add-Client 'JP' '日服（Yostar）' $ygDir (Find-ExeUnder $ygDir 'AzurPromiliaJP.exe') (Find-ExeUnder $ygDir 'AZUPRO_JP_Gamelauncher.exe')
        }
        $nxDir = Join-Path $r 'Nexon'
        if (Test-Path -LiteralPath $nxDir) {
            Add-Client 'KR' '韩服（Nexon）' $nxDir (Find-ExePatternUnder $nxDir 'AzurPromilia*.exe') $null
        }
    }
    if ($clients.Count -gt 0) { return $clients.ToArray() }
    return @()
}

. (Join-Path $PSScriptRoot 'Azur-Cache.ps1')

function Get-AzurCachePathsAll {
    Get-AzurGameRoots $true
}

function Test-IsJunction {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    return [bool]((Get-Item -LiteralPath $Path -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint)
}

function Get-JunctionTarget {
    param([string]$Path)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType -eq 'Junction') { return @($item.Target)[0] }
}

function Get-RunningGameProcessesAll {
    $guiPath = Join-Path (Split-Path (Split-Path $PSScriptRoot)) 'Optimizer.exe'
    Get-Process -ErrorAction SilentlyContinue | Where-Object {
        if ($_.ProcessName -eq 'Optimizer' -and $_.Path -eq $guiPath) { return $false }
        $_.ProcessName -match 'AzurPromilia|AZUPRO_JP' -or
        ($_.ProcessName -eq 'launcher' -and $_.Path -and $_.Path -match 'AzurPromilia') -or
        ($_.Path -and $_.Path -match 'AzurPromilia|YostarGames')
    }
}

function Get-AzurSuggestionTarget {
    $existing = Get-AzurExistingBase @(Get-AzurCachePathsAll)
    if ($existing) { return $existing }
    $best = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue |
            Sort-Object FreeSpace -Descending | Select-Object -First 1
    if ($best) { return (Join-Path $best.DeviceID 'AzurPromilia_Cache') }
    return $null
}

# ---------- 缓存清理 ----------

function Invoke-AzurCacheCleanupAll {
    param([switch]$DryRun, [switch]$Force)
    Invoke-AzurCacheLocked {
        if (!$DryRun -and !$Force -and @(Get-RunningGameProcessesAll).Count) { throw '请先退出游戏和启动器。' }
        Invoke-AzurCleanFiles @(Get-AzurCachePathsAll) ([bool]$DryRun) $true
    }
}

# ---------- 缓存迁移 ----------

function Invoke-AzurJunctionMigrateAll {
    param([string]$TargetDir, [switch]$Force)
    if (!$TargetDir) { $TargetDir = Get-AzurSuggestionTarget }
    if (!$TargetDir) { throw 'Specify -TargetDir.' }
    Invoke-AzurCacheLocked {
        if (!$Force -and @(Get-RunningGameProcessesAll).Count) { throw '请先退出游戏和启动器。' }
        Invoke-AzurMoveGameRoots @(Get-AzurCachePathsAll) $TargetDir
    }
}

# ---------- 电源计划 ----------

function Get-AzurActiveScheme {
    $out = powercfg /getactivescheme 2>$null
    $line = $out | Where-Object { $_ -match 'GUID' } | Select-Object -First 1
    $m = [regex]::Match([string]$line, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}

function Set-AzurHighPerformancePowerPlan {
    param([string]$StateFile)
    $hp  = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    $ult = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
    $cur = Get-AzurActiveScheme
    if ($cur -and $StateFile -and !(Test-Path -LiteralPath $StateFile)) { Set-Content -LiteralPath $StateFile -Value $cur -Encoding UTF8 }
    $null = powercfg /setactive $hp 2>&1
    if ((Get-AzurActiveScheme) -ieq $hp) { return $true }
    $list = powercfg /list 2>$null | Out-String
    if ($list -match $ult) {
        $null = powercfg /setactive $ult 2>&1
        if ((Get-AzurActiveScheme) -ieq $ult) { return $true }
    }
    $res = powercfg /duplicatescheme $hp 2>&1 | Out-String
    $m = [regex]::Match($res, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})')
    if ($m.Success) {
        $null = powercfg /setactive $m.Groups[1].Value 2>&1
        if ((Get-AzurActiveScheme) -ieq $m.Groups[1].Value) { return $true }
    }
    return $false
}

function Restore-AzurPowerPlan {
    param([string]$StateFile)
    $target = $null
    if ($StateFile -and (Test-Path -LiteralPath $StateFile)) {
        $raw = (Get-Content -LiteralPath $StateFile -Raw -ErrorAction SilentlyContinue).Trim()
        $target = ([regex]::Match($raw, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})')).Groups[1].Value
    }
    if (-not $target) { $target = '381b4222-f694-41f0-9685-ff5bb260df2e' }
    $null = powercfg /setactive $target 2>&1
    $active = Get-AzurActiveScheme
    if ($LASTEXITCODE -ne 0 -or $active -ine $target) { throw "Unable to restore power plan $target" }
    if ($StateFile -and (Test-Path -LiteralPath $StateFile)) { Remove-Item -LiteralPath $StateFile -ErrorAction Stop }
    return $active
}

Export-ModuleMember -Function *

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCD/FqNvpLQwOJ2p
# yRSzL18jd8V6mnMcKG6kJ8OnEQ585qCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCA9PGnNL8iaSMxixg4hS1Yp
# K+nzZXSSFrp0WslIQj5X3jANBgkqhkiG9w0BAQEFAASCAYAfB+jbivWDvG+uEn88
# VaZpesD2B0nzC5MO1Lg2bjQA4DqtMr12U7LXDDdc/74Xo2o/fE+muwdmbyUcHsH4
# cE8e7rHjJiDGlOOtTWqYBi+Sw8ZtDsZ91Id9N8QDf7ZQ6wk4Px8pvacpHcjGW9TS
# 3JwFdJN+ZbzyHd+UpzKSnjl0nslT6ektYELhry0rigA5dDwkTKTHjCAp3t7pFN5U
# OOwnnIGOxGuD9zloBralS+K7S2Bd+26c+YOE74WBhWx+A3kcCRaBqLgyWF1ddsP/
# vqcj2E1uX+j44DOybPQTsO6LW1hLPiwHiduL8tzCiJ0c7Pmb5b4e5q8pK/zFh2NX
# QJJZeBmnzoGm9BxowpAwmmEu6ExFnmT5LCr/FNIZcTc5u4XX8tN/NslWnooy9XP5
# scf4lj7JdV58q13ic2/61dd4odk/tYJS/D9PjG4REIuidRGvplIkGOllJXuxVjBZ
# 2mP7X8opRttlKYEM96FXQmahqDCSpkD/OYEkbHn8aeCGoOU=
# SIG # End signature block
