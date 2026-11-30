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
    $out = & fsutil reparsepoint query $Path 2>$null
    $line = $out | Where-Object { $_ -match '\\\?\?\\' } | Select-Object -First 1
    if (-not $line) { return $null }
    $m = [regex]::Match($line, '\\\?\?\\(.+)$')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return $null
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
    $running = @(Get-RunningGameProcessesAll)
    $results = New-Object System.Collections.Generic.List[object]
    New-Item -ItemType Directory -Path $TargetDir -Force -ErrorAction SilentlyContinue | Out-Null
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
        $movedMB = 0
        New-Item -ItemType Directory -Path $target -Force -ErrorAction SilentlyContinue | Out-Null
        if (Test-Path -LiteralPath $cachePath) {
            $files = @(Get-ChildItem -LiteralPath $cachePath -File -Recurse -Force -ErrorAction SilentlyContinue)
            $movedMB = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1)
            Get-ChildItem -LiteralPath $cachePath -Force -ErrorAction SilentlyContinue |
                ForEach-Object { Move-Item -LiteralPath $_.FullName -Destination $target -Force -ErrorAction SilentlyContinue }
            Remove-Item -LiteralPath $cachePath -Recurse -Force -ErrorAction SilentlyContinue
        }
        $null = cmd.exe /c "mklink /J `"$cachePath`" `"$target`" 2>&1"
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
