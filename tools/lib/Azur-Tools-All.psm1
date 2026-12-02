<#
.SYNOPSIS
  全服版共享函数库（国服 + 国际服：日/韩/台）。
  供「一键启动-全服.ps1」使用: Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1')
  不包含任何写死的用户路径，全部自适应检测。
#>
. (Join-Path $PSScriptRoot 'Cache-Files.ps1')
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

function Get-AzurCachePathsAll {
    <# 所有服的 %TEMP% 缓存目录（日服 YostarJP；国服/台服 manjuu、manju；韩服 nexon 自动发现） #>
    $paths = New-Object System.Collections.Generic.List[string]
    foreach ($n in @('YostarJP', 'manjuu', 'manju')) {
        $paths.Add((Join-Path $env:TEMP $n))
    }
    $nexon = Join-Path $env:TEMP 'nexon'
    if (Test-Path -LiteralPath $nexon) {
        Get-ChildItem -LiteralPath $nexon -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match 'AzurPromilia' } |
            ForEach-Object { $paths.Add($_.FullName) }
    }
    return $paths.ToArray()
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
    Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match 'AzurPromilia|AZUPRO_JP' -or
        ($_.ProcessName -eq 'launcher' -and $_.Path -and $_.Path -match 'AzurPromilia') -or
        ($_.Path -and $_.Path -match 'AzurPromilia|YostarGames')
    }
}

function Get-AzurSuggestionTarget {
    foreach ($p in (Get-AzurCachePathsAll)) {
        if (Test-IsJunction $p) {
            $t = Get-JunctionTarget $p
            if ($t) { $parent = Split-Path -Parent $t; if ($parent) { return $parent } }
        }
    }
    $best = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue |
            Sort-Object FreeSpace -Descending | Select-Object -First 1
    if ($best) { return (Join-Path $best.DeviceID 'AzurPromilia_Cache') }
    return $null
}

# ---------- 缓存清理 ----------

function Invoke-AzurCacheCleanupAll {
    param([switch]$DryRun, [switch]$Force)
    $running = @(Get-RunningGameProcessesAll)
    if ($running.Count -gt 0 -and -not $Force -and -not $DryRun) {
        throw "游戏/启动器仍在运行（$($running[0].ProcessName)），请先完全退出再清理，或加 -Force 强制。"
    }
    $results = New-Object System.Collections.Generic.List[object]
    $totalBytes = [long]0
    $totalFiles = 0
    foreach ($p in (Get-AzurCachePathsAll)) {
        if (-not (Test-Path -LiteralPath $p)) {
            $results.Add([pscustomobject]@{ Path = $p; Exists = $false; IsJunction = $false; Files = 0; Bytes = [long]0; Action = '不存在' })
            continue
        }
        $files = @(Get-AzurShaderFiles -Root $p)
        $bytes = [long](($files | Measure-Object -Property Length -Sum).Sum)
        $isLink = Test-IsJunction $p
        $totalFiles += $files.Count
        $totalBytes += $bytes
        if ($DryRun) {
            $action = '预览着色器文件'
        } else {
            foreach ($f in $files) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop }
            $action = if ($isLink) { '已清理着色器（联接保留）' } else { '已清理着色器' }
        }
        $results.Add([pscustomobject]@{ Path = $p; Exists = $true; IsJunction = $isLink; Files = $files.Count; Bytes = $bytes; Action = $action })
    }
    $results.Add([pscustomobject]@{ Path = '(合计)'; Exists = $true; IsJunction = $false; Files = $totalFiles; Bytes = $totalBytes; Action = '' })
    return $results.ToArray()
}

# ---------- 缓存迁移 ----------

function Invoke-AzurJunctionMigrateAll {
    param([string]$TargetDir, [switch]$Force)
    if (-not $TargetDir) { $TargetDir = Get-AzurSuggestionTarget }
    if (-not $TargetDir) { throw '无法确定迁移目标目录，请用 -TargetDir 指定。' }
    $TargetDir = [System.IO.Path]::GetFullPath($TargetDir)
    $tempRoot = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') + '\'
    if (($TargetDir.TrimEnd('\') + '\').StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase)) {
        throw '请选择临时目录以外的迁移目标。'
    }
    $running = @(Get-RunningGameProcessesAll)
    $results = New-Object System.Collections.Generic.List[object]
    # A destination below another junction can point back into the cache tree.
    $ancestor = [IO.DirectoryInfo]::new($TargetDir)
    while ($ancestor) {
        if ($ancestor.Exists -and ($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "迁移目标路径含有联接： $ancestor" }
        $ancestor = $ancestor.Parent
    }
    [IO.Directory]::CreateDirectory($TargetDir) | Out-Null
    foreach ($cachePath in (Get-AzurCachePathsAll)) {
        $rel = $cachePath.Substring($env:TEMP.TrimEnd('\').Length).TrimStart('\')
        $name = $rel -replace '\\', '-'
        if (-not $name) { $name = Split-Path -Leaf $cachePath }
        $target = Join-Path $TargetDir $name
        if (Test-IsJunction $cachePath) {
            $cur = Get-JunctionTarget $cachePath
            if ($cur -and $cur.TrimEnd('\') -ieq $target.TrimEnd('\')) {
                $results.Add([pscustomobject]@{ Path = $cachePath; Target = $target; State = '已就绪（联接正常）' })
                continue
            }
        }
        if ($running.Count -gt 0 -and -not $Force) {
            $results.Add([pscustomobject]@{ Path = $cachePath; Target = $target; State = '游戏运行中，跳过（退出后再运行一次）' })
            continue
        }
        if (Test-IsJunction $cachePath) { throw "请先还原已有联接，再更改迁移目标： $cachePath" }
        if (Test-IsJunction $target) { throw "迁移目标不能是联接：$target" }
        $movedMB = Move-AzurCacheToJunction -Source $cachePath -Target $target
        if (Test-IsJunction $cachePath) {
            $state = if ($movedMB -gt 0) { "已搬迁 $movedMB MB 并建立联接" } else { '新建联接' }
        } else { $state = '创建联接失败' }
        $results.Add([pscustomobject]@{ Path = $cachePath; Target = $target; State = $state })
    }
    return $results.ToArray()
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCD054IUZbEpoUui
# 0csOHHzo9fd6zuBZQryM5N9T1Mb2j6CCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDJ+C6avSYjmNoKotjeXKuq
# bC/IKt/t5xxdiymBk5xvXTANBgkqhkiG9w0BAQEFAASCAYCgh9+sLXotClDGV9/G
# bTXzusInU/FdR+Ys4g7G3LQ3g11YQFyvRojMY8ghS5qyV1BhTwGNXK1GXHkmRp+6
# bPaGYqfyjE0dB0BKVHdeaTh2nfF3JR7Z+KyM7KHxJI45WCCnKsMIjZmUOqjiF5DZ
# aenZ44r30lAaFaGesoT0NbVa7kvpHl68zqkj6ANrzYBYKBJWPM5GsYTVFDu/Xy4d
# EM4ryCetDZcq/y38vksAZD8f3ZCgdMD+BUaj7ivHm+VIfdLHoDLYOeWTUJW7c/Dk
# 9QOPLToUE4V5Q7+GcZOfb9DstJ8P2F8LYrldJWvbWfP73sZ29gHmluWY3W1Z8cTW
# fGwycirl8PMBMj1VGJfX6fj+eNckHLo9tDwoSCf0y+RyNMdNGCpir0uF2xBnd6T2
# 6J5B9cAHskKcXZ9KdNWF/vDYEfph/Isr4UbLV+aYH4Mm26d1Oyj7qtCJmLVX5hSj
# T40bF3hXhh+g/nb+epaeuKe6sAHuAyy2PltsLFx/HV2xVsw=
# SIG # End signature block
