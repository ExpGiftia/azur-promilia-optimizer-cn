<#
.SYNOPSIS
  《蓝色星原：旅谣》国服优化工具集共享函数库（仅国服范围）。
  所有脚本通过: Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') 使用。
  不包含任何写死的用户路径，全部自适应检测。
#>
Set-StrictMode -Off
$ErrorActionPreference = 'SilentlyContinue'

# ---------- 通用工具 ----------

function Find-ExeUnder {
    <# 在目录下（限深度）查找指定 exe，排除反作弊/卸载器 #>
    param([string]$Root, [string]$Name, [int]$MaxDepth = 4)
    if (-not $Root -or -not (Test-Path -LiteralPath $Root)) { return $null }
    $f = Get-ChildItem -LiteralPath $Root -Recurse -Depth $MaxDepth -Filter $Name -File -ErrorAction SilentlyContinue |
         Where-Object { $_.FullName -notmatch 'AntiCheatExpert|uninstall' } |
         Select-Object -First 1
    if ($f) { return $f.FullName }
    return $null
}

function Get-FixedDriveRoots {
    <# 返回本机固定磁盘盘符列表，如 C:\ D:\ H:\ #>
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue |
        ForEach-Object { $_.DeviceID } | Where-Object { $_ -match '^[A-Za-z]:\\?$' } |
        ForEach-Object { if ($_ -match '\\$') { $_ } else { $_ + '\' } }
}

function Get-AzurClients {
    <#
      自动检测已安装的国服客户端（蓝色星原：旅谣，Manjuu 直营）。
      日服/韩服/台服不属于本项目范围（请用国际版工具）。
      返回 PSCustomObject 数组: Key(CN), Label, InstallDir, ExePath, LauncherPath
    #>
    if ($global:AzurGuiSelectedClient) { return $global:AzurGuiSelectedClient }
    $clients = New-Object System.Collections.Generic.List[object]
    $seen = @{}

    function Add-Client {
        param([string]$Key, [string]$Label, [string]$Dir, [string]$Exe, [string]$Launcher)
        if (-not $Exe -and -not $Launcher) { return }
        $id = "$Key|$Exe|$Launcher"
        if ($seen.ContainsKey($id)) { return }
        $seen[$id] = $true
        $clients.Add([pscustomobject]@{
            Key          = $Key
            Label        = $Label
            InstallDir   = $Dir
            ExePath      = $Exe
            LauncherPath = $Launcher
        })
    }

    # 1) 注册表卸载信息（仅简体国服名）
    $uninstallKeys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    Get-ItemProperty -Path $uninstallKeys -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and $_.DisplayName -match '蓝色星原' } |
        ForEach-Object {
            $dir = [string]$_.InstallLocation
            Add-Client 'CN' '国服（蓝色星原：旅谣）' $dir `
                (Find-ExeUnder $dir 'AzurPromilia.exe') `
                (Find-ExeUnder $dir 'launcher.exe')
        }

    # 2) 固定盘根目录扫描兜底
    foreach ($r in (Get-FixedDriveRoots)) {
        $cnDir = Join-Path $r 'AzurPromilia'
        if (Test-Path -LiteralPath $cnDir) {
            Add-Client 'CN' '国服（蓝色星原：旅谣）' $cnDir `
                (Find-ExeUnder $cnDir 'AzurPromilia.exe') `
                (Find-ExeUnder $cnDir 'launcher.exe')
        }
    }
    if ($clients.Count -gt 0) { return $clients.ToArray() }
    return @()
}

function Get-AzurCachePaths {
    <# 返回国服写着色器缓存的所有 %TEMP% 路径（manjuu 为主，manju 为旧版/兼容变体） #>
    $names = @('manjuu', 'manju')
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($n in $names) {
        $out.Add((Join-Path $env:TEMP $n))
    }
    return $out.ToArray()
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

function Get-RunningGameProcesses {
    <# 返回正在运行的国服游戏/启动器进程（按进程名 + 路径特征，路径不写死） #>
    $guiPath = Join-Path (Split-Path (Split-Path $PSScriptRoot)) 'Optimizer.exe'
    Get-Process -ErrorAction SilentlyContinue | Where-Object {
        if ($_.ProcessName -eq 'Optimizer' -and $_.Path -eq $guiPath) { return $false }
        $_.ProcessName -eq 'AzurPromilia' -or
        ($_.ProcessName -eq 'launcher' -and $_.Path -and $_.Path -match 'AzurPromilia') -or
        ($_.Path -and $_.Path -match 'AzurPromilia')
    }
}

function Get-AzurSuggestionTarget {
    <# 迁移缓存目录的推荐目标：已有联接就用原目标；否则用剩余空间最大的固定盘 #>
    foreach ($p in (Get-AzurCachePaths)) {
        if (Test-IsJunction $p) {
            $t = Get-JunctionTarget $p
            if ($t) {
                $parent = Split-Path -Parent $t
                if ($parent) { return $parent }
            }
        }
    }
    $best = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue |
            Sort-Object FreeSpace -Descending | Select-Object -First 1
    if ($best) { return (Join-Path $best.DeviceID 'AzurPromilia_Cache') }
    return $null
}

# ---------- 缓存清理（核心逻辑，各脚本共用） ----------

function Invoke-AzurCacheCleanup {
    <#
      清理 %TEMP% 下游戏写的着色器缓存。
      目录是 junction 时只清内容、保留联接（缓存才不会退回系统盘）。
      返回结果对象数组；-DryRun 只统计不删。
    #>
    param([switch]$DryRun, [switch]$Force)

    $running = @(Get-RunningGameProcesses)
    if ($running.Count -gt 0 -and -not $Force -and -not $DryRun) {
        throw "游戏/启动器仍在运行（$($running[0].ProcessName)），请先完全退出再清理，或加 -Force 强制。"
    }

    $results = New-Object System.Collections.Generic.List[object]
    $totalBytes = [long]0
    $totalFiles = 0

    foreach ($p in (Get-AzurCachePaths)) {
        if (-not (Test-Path -LiteralPath $p)) {
            $results.Add([pscustomobject]@{ Path = $p; Exists = $false; IsJunction = $false; Files = 0; Bytes = [long]0; Action = '不存在' })
            continue
        }
        $files = @(Get-ChildItem -LiteralPath $p -File -Recurse -Force -ErrorAction SilentlyContinue)
        $bytes = [long](($files | Measure-Object -Property Length -Sum).Sum)
        $isLink = Test-IsJunction $p
        $totalFiles += $files.Count
        $totalBytes += $bytes

        $action = ''
        if ($DryRun) {
            $action = if ($isLink) { '预览（保留联接）' } else { '预览（将删除）' }
        } elseif ($isLink) {
            Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            $action = '已清空（联接保留）'
        } else {
            Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue
            $action = '已删除'
        }
        $results.Add([pscustomobject]@{
            Path = $p; Exists = $true; IsJunction = $isLink
            Files = $files.Count; Bytes = $bytes; Action = $action
        })
    }

    $results.Add([pscustomobject]@{
        Path = '(合计)'; Exists = $true; IsJunction = $false
        Files = $totalFiles; Bytes = $totalBytes; Action = ''
    })
    return $results.ToArray()
}

# ---------- 缓存迁移到其他盘（目录联接方案） ----------

function Invoke-AzurJunctionMigrate {
    <#
      把 %TEMP% 下的缓存目录搬到 $TargetDir（幂等）。
      已有正确联接→跳过；联接丢失/损坏→重新搬家重建；游戏运行中→跳过。
    #>
    param([string]$TargetDir, [switch]$Force)

    if (-not $TargetDir) { $TargetDir = Get-AzurSuggestionTarget }
    if (-not $TargetDir) { throw '无法确定迁移目标目录，请用 -TargetDir 指定。' }
    $TargetDir = [System.IO.Path]::GetFullPath($TargetDir)
    $tempRoot = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') + '\'
    if (($TargetDir.TrimEnd('\') + '\').StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Choose a destination outside TEMP.'
    }

    $running = @(Get-RunningGameProcesses)
    $results = New-Object System.Collections.Generic.List[object]

    # A destination below another junction can point back into the cache tree.
    $ancestor = [IO.DirectoryInfo]::new($TargetDir)
    while ($ancestor) {
        if ($ancestor.Exists -and ($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Choose a physical destination: $ancestor" }
        $ancestor = $ancestor.Parent
    }
    [IO.Directory]::CreateDirectory($TargetDir) | Out-Null

    foreach ($cachePath in (Get-AzurCachePaths)) {
        $name = Split-Path -Leaf $cachePath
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

        if (Test-IsJunction $cachePath) { throw "Restore the existing junction before changing its destination: $cachePath" }
        $movedMB = 0
        if (Test-IsJunction $target) { throw "Destination is a link: $target" }
        [IO.Directory]::CreateDirectory($target) | Out-Null
        if (Test-Path -LiteralPath $cachePath) {
            $files = @(Get-ChildItem -LiteralPath $cachePath -File -Recurse -Force -ErrorAction SilentlyContinue)
            $movedMB = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1)
            Get-ChildItem -LiteralPath $cachePath -Force -ErrorAction SilentlyContinue |
                ForEach-Object {
                    if (Test-Path -LiteralPath (Join-Path $target $_.Name)) { throw "Destination already contains $($_.Name)" }
                    Move-Item -LiteralPath $_.FullName -Destination $target -ErrorAction Stop
                }
            [IO.Directory]::Delete($cachePath, $false)
        }
        New-Item -ItemType Junction -Path $cachePath -Target $target -ErrorAction Stop | Out-Null
        if (Test-IsJunction $cachePath) {
            $state = if ($movedMB -gt 0) { "已搬迁 $movedMB MB 并建立联接" } else { '新建联接' }
        } else {
            $state = '创建联接失败'
        }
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
    <#
      切到「高性能」；把当前方案 GUID 记到 $StateFile 供恢复。
      Windows 11 兼容：现代待机（S0）设备可能没有「高性能」方案——
      依次回退：卓越性能（若存在）→ 复制高性能方案（需管理员）。
      与系统语言无关：以读回当前方案 GUID 判断成功。返回是否成功。
    #>
    param([string]$StateFile)
    $hp  = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    $ult = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
    $cur = Get-AzurActiveScheme
    if ($cur -and $StateFile -and !(Test-Path -LiteralPath $StateFile)) {
        Set-Content -LiteralPath $StateFile -Value $cur -Encoding UTF8
    }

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
    <# 恢复电源计划：优先用状态文件，否则回「平衡」 #>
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
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCBJpn5Fx8Tgg5S
# 4/DZiL26sJKwir8D7pGP8Jhgn3IF96CCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCAKXoqj2fI2DpBm+9FZ0CI9
# lw1pKHW1RGXEwmtT+U9IpDANBgkqhkiG9w0BAQEFAASCAYCAwWR3h/sxCPdFgcB7
# ZwX1Bm9R6uQy4G5F3hY60j+FjjA1cjL8+KwU70c2X0i56RlXi72GefxRdiDClLVz
# NEgyKNM09MqF/bwohSvon8Du/blVugrDtskRP3i83iRqZiIEydD1tzdfz2bI1RU+
# jTfeoQpEgIo2QYFfFMysCLkEHqPRWdXqshsnh+FgYUEaoClHHLFIgeuL5/OgXs33
# A1s2sfvZo5ZT2qbQ9iofv4B5Q7YwX3d/qN4F6Uc2tG0JZigRw1z8LG0uUR3djDVp
# PebDG6xkQ0WFAExhDKz9jDffG8w8+sv22HA9CS0M4b1+guSbBR13o80O6z+EzxGm
# kL7sE0If7IhsFCIodPn5rCrbCp37XB6wxgWK3/0eEGIIBkG4LKkIUak3rNNdtKvt
# IRyD94gGUeaNSndwwHucwaQ3tJPqOtnwb8tz0bc41CnfohbCf7oLYf+LfzynorUN
# K7lBAdOmtsWaeCxTFVgzDlbDzzDVN1Mpu8apa4ieE4xkGes=
# SIG # End signature block
