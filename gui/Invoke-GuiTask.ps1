[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('scan','preview','clean','play','cleanPlay','foxo','tune','optimize','diagnostics','monitor','move','status','install','heal','uninstall','restoreAll','restorePower','restoreCache','setup','removeSetup')][string]$Action,
    [ValidateSet('EN','CN','All')][string]$Scope,
    [ValidateSet('en','ja','zh-TW','zh-CN')][string]$Language,
    [ValidateSet('CN','JP','TW','KR','')][string]$Server = '',
    [string]$Folder = '',
    [switch]$Manual,
    [ValidateRange(1,86400)][int]$Seconds = 300,
    [ValidatePattern('^optimizer-[0-9a-f]{32}$')][string]$Pipe
)
$ErrorActionPreference = 'Stop'
$tools = Join-Path (Split-Path -Parent $PSScriptRoot) 'tools'
$cn = Test-Path -LiteralPath (Join-Path $tools '一键启动.ps1')
$env:AZUR_OPTIMIZER_LANGUAGE = if ($Language -eq 'ja') { 'ja-JP' } else { $Language }
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
function Get-Clients {
    if ($Scope -eq 'All') {
        Import-Module (Join-Path $tools 'lib\Azur-Tools-All.psm1') -Force -DisableNameChecking
        Get-AzurClientsAll
    } else {
        Import-Module (Join-Path $tools 'lib\Azur-Tools.psm1') -Force -DisableNameChecking
        Get-AzurClients
    }
}
function Get-SelectedClient {
    if (!$Server -or !$Folder) { throw 'Select a client before starting the game.' }
    if ($Scope -eq 'CN' -and $Server -ne 'CN' -or $Scope -eq 'EN' -and $Server -eq 'CN') { throw 'Invalid server for this edition.' }
    if (!$Manual) {
        $client = @(Get-Clients) | Where-Object {
            $_.Key -eq $Server -and $_.InstallDir -eq $Folder -and $_.ExePath -and (Test-Path -LiteralPath $_.ExePath -PathType Leaf)
        } | Select-Object -First 1
        if (!$client) { throw 'Client selection expired. Scan again.' }
        if ($client.LauncherPath -and !(Test-Path -LiteralPath $client.LauncherPath -PathType Leaf)) { throw 'The selected launcher is missing. Scan again.' }
        return $client
    }
    $dir = Get-Item -LiteralPath $Folder -ErrorAction Stop
    if (!$dir.PSIsContainer -or !$dir.Parent -or $dir.FullName -notmatch '^[A-Za-z]:\\') { throw 'Select a local game directory.' }
    $names = switch ($Server) { 'JP' {'AzurPromiliaJP'} 'CN' {'AzurPromilia'} default {@("AzurPromilia$Server",'AzurPromilia')} }
    foreach ($name in $names) {
        $exe = Join-Path $dir.FullName "$name.exe"
        if ((Test-Path -LiteralPath $exe -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $dir.FullName ($name+'_Data')) -PathType Container)) {
            $launcher = $null
            if ($Server -eq 'JP') {
                $jp = Join-Path $dir.Parent.FullName 'AZUPRO_JP_Gamelauncher\AZUPRO_JP_Gamelauncher.exe'
                if (!(Test-Path -LiteralPath $jp -PathType Leaf)) { throw 'JP launcher missing. Select the AZUPRO_JP game directory beside the launcher directory.' }
                $launcher = $jp
            } elseif ($Server -eq 'CN') {
                $launcher = Get-ChildItem -LiteralPath $dir.Parent.FullName -Directory | Where-Object Name -match '^\d+(\.\d+)+$' |
                    Sort-Object { [version]$_.Name } -Descending | ForEach-Object { Join-Path $_.FullName 'launcher.exe' } |
                    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
            }
            return [pscustomobject]@{Key=$Server; Label=$Server; InstallDir=$dir.FullName; ExePath=$exe; LauncherPath=$launcher}
        }
    }
    throw 'Game executable and matching _Data folder were not found together.'
}
function Invoke-Action {
    if ($cn -eq ($Scope -eq 'EN')) { throw 'Wrong tool set for this edition.' }
    $start = if (!$cn) {'Start-Optimized'} elseif ($Scope -eq 'All') {'一键启动-全服'} else {'一键启动'}
    $files = if ($cn) {
        @('性能优化','性能诊断','缓存监控','迁移缓存到其他盘','登录自愈','性能恢复','系统设置')
    } else {
        @('Optimize-Performance','Performance-Diagnostics','Cache-Monitor','Move-Cache-to-Other-Drive','Login-Healer','Restore-Performance','System-Setup')
    }
    if ($Action -eq 'scan') {
        $seen = @{}
        foreach ($client in @(Get-Clients)) {
            $id = "$($client.Key)|$($client.InstallDir)"
            if ($client.InstallDir -and $client.ExePath -and (Test-Path -LiteralPath $client.ExePath -PathType Leaf) -and !$seen.ContainsKey($id)) {
                $seen[$id] = $true
                $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($client.InstallDir))
                "CLIENT|$($client.Key)|$encoded"
            }
        }
        return
    }
    if ($Action -in 'play','cleanPlay','foxo') {
        $global:AzurGuiSelectedClient = Get-SelectedClient
        if ($Action -eq 'foxo' -and ($Scope -ne 'All' -or $Server -ne 'JP')) { throw 'Foxo requires the JP client in all-server mode.' }
    }
    $opts = @{}
    switch ($Action) {
        { $_ -in 'preview','clean','cleanPlay','play','tune','foxo' } {
            $file = $start
            $opts.Mode = @{preview=1; clean=1; cleanPlay=2; play=3; tune=4; foxo=5}[$Action]
            if ($Action -eq 'preview') { $opts.DryRun = $true }
            if ($Action -in 'play','cleanPlay','foxo') {
                if ($Scope -ne 'CN') { $opts.ElevatedWorker = $true }
                if ($Scope -eq 'CN') { $opts.ClientKey = 'CN' }
                if ($Scope -eq 'All') { $opts.ServerKey = $Server }
            }
        }
        'optimize' { $file=$files[0] }
        'diagnostics' { $file=$files[1]; $opts.Seconds=$Seconds; $opts.Interval=[Math]::Min($Seconds,3) }
        'monitor' { $file=$files[2]; $opts.DurationMinutes=[math]::Ceiling($Seconds/60); $opts.IntervalSeconds=5 }
        { $_ -in 'move','install','heal' } {
            if (!$Folder -or $Folder -notmatch '^[A-Za-z]:\\') { throw 'Select a local destination folder.' }
            $base = [IO.Path]::GetFullPath($Folder).TrimEnd('\')
            $opts.TargetDir = Join-Path ($base + '\') 'AzurPromilia_Cache'
            if ($base -like '*\AzurPromilia_Cache') { $opts.TargetDir = $base }
            if ($Action -eq 'move') { $file=$files[3] } else { $file=$files[4]; $opts[$Action]=$true }
        }
        { $_ -in 'status','uninstall' } { $file=$files[4]; $opts[$Action]=$true }
        { $_ -in 'restoreCache','restoreAll' } {
            & (Join-Path $tools 'Restore-Cache-to-System-Drive.ps1') -ConfirmReset
            if ($Action -eq 'restoreCache') { return }
            $file=$files[5]
            if ($cn) { $opts.AllServers=$true }
        }
        'restorePower' { $file=$files[5]; if ($cn) { $opts.AllServers=$true } }
        { $_ -in 'setup','removeSetup' } { $file=$files[6]; if ($Action -eq 'removeSetup') { $opts.Remove=$true } }
    }
    & (Join-Path $tools ($file+'.ps1')) @opts
}
$writer = $null
$connection = $null
$global:AzurGuiWorker = $true
$code = 0
try {
    if ($Pipe) {
        $connection = [IO.Pipes.NamedPipeClientStream]::new('.', $Pipe, [IO.Pipes.PipeDirection]::Out, [IO.Pipes.PipeOptions]::None, [Security.Principal.TokenImpersonationLevel]::Anonymous)
        $connection.Connect(10000)
        $writer = [IO.StreamWriter]::new($connection, [Text.UTF8Encoding]::new($false))
        $writer.AutoFlush = $true
    }
    Invoke-Action *>&1 | Out-String -Stream -Width 220 | ForEach-Object {
        if ($writer) { $writer.WriteLine($_) } else { [Console]::WriteLine($_) }
    }
} catch {
    if ($writer) { $writer.WriteLine($_.Exception.Message) } else { [Console]::Error.WriteLine($_.Exception.Message) }
    $code = 1
} finally {
    if ($writer) { $writer.Dispose() }
    if ($connection) { $connection.Dispose() }
}
exit $code

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAMzcRa5xHdeH9I
# +k361AaW7ZVmc2f1r8GS2iqdrNsUB6CCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBtDnKoNAuLL8nh5yGPN4M+
# P4oIIrzAMW5phiKTops6OjANBgkqhkiG9w0BAQEFAASCAYC4xwfcD5vPQmvQTvNg
# XkUzQldKiOcc/QJfSkpcU+5sMLGI4agfk2ycFvmAaH9h5mjyF4kNy+ZULVqnmiRK
# N2uRFFpWcun81Us05f5v8wqt8+hEdlWuWkPzXFCbXWB0spkCce46wzwq4XmBpMFl
# L9KRNLXZgqTpT7QMDX3sn9P0woBxlqfGJ8D7D+UCyZAOrgmkil+7Xv8oHVpTowU1
# 240Yfw6CMAbk9go9quWfQIV1VYCQ1YKoh97oODqEzWMhztpqC17Sm7MZmW6Qj2mw
# TxJP+9ZJEwlRYZiGq6qVbQQzaU7qd+3j/weJqkF7D6k9V0HRulYxOIOxwm9bj9xl
# rrSsLlo1+CIdXapzngpMBUDg4mnUILf61Bek3dwHufhD+ew3k0egRFsb/YTe0Dh6
# ezYqw/Cyp6GjRlhI3YcOlb+Tbh3aHq9ZT9+5dT/nQPU3ZK5wU5pMlbU1XAdmBaLy
# zxlQ9oUm8B4PKeK78Lqi99LcQdl9xH4M36CcAaQpgKQtHLU=
# SIG # End signature block
