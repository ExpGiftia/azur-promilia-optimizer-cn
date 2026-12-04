# Shared by the GUI settings menu and the script launch entries for this edition.
$script:AzurLaunchSettingsKey = 'HKEY_CURRENT_USER\Software\ExpGiftia\AzurPromiliaOptimizer\CN'

$script:AzurCnLaunchNotice = '国服所有游戏启动功能已暂时禁用。请手动打开对应渠道的官方启动器，进入游戏，在画面设置中将材质质量调至「高」或以上，关闭 DLSS 和垂直同步，然后回到优化器点击「仅优化」。收到足够反馈并验证渠道服启动正常后，再恢复启动选项。'

function Get-AzurLauncherCompatibility {
    $value = [Microsoft.Win32.Registry]::GetValue($script:AzurLaunchSettingsKey, 'LauncherCompatibility', 1)
    return ($null -eq $value -or $value -ne 0)
}

function Set-AzurLauncherCompatibility([bool]$Enabled) {
    [Microsoft.Win32.Registry]::SetValue($script:AzurLaunchSettingsKey, 'LauncherCompatibility', [int]$Enabled,
        [Microsoft.Win32.RegistryValueKind]::DWord)
}


function Get-AzurRegisteredJpGameDir([string]$DisplayIcon) {
    if (!$DisplayIcon) { return }
    $path = ($DisplayIcon -replace ',\s*-?\d+\s*$','').Trim().Trim('"')
    if ($path -notmatch '^[A-Za-z]:[\\/]' -or [IO.Path]::GetFileName($path) -ine 'AZUPRO_JP_Gamelauncher.exe' -or
        !(Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $launcherDir = [IO.Path]::GetDirectoryName($path)
    if ([IO.Path]::GetFileName($launcherDir) -ine 'AZUPRO_JP_Gamelauncher') { return }
    $gameDir = Join-Path ([IO.Path]::GetDirectoryName($launcherDir)) 'AZUPRO_JP'
    if ((Test-Path -LiteralPath (Join-Path $gameDir 'AzurPromiliaJP.exe') -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $gameDir 'AzurPromiliaJP_Data') -PathType Container)) { return $gameDir }
}

function Get-AzurCnSiblingLauncher([string]$GameExe) {
    if (!$GameExe) { return }
    $gameDir = [IO.Path]::GetDirectoryName($GameExe)
    $base = $gameDir
    if ([IO.Path]::GetFileName($gameDir) -ieq 'AzurPromilia_Game') { $base = [IO.Path]::GetDirectoryName($gameDir) }
    if ([IO.Path]::GetFileName($base) -notin 'AzurPromilia','AzurPromilia bilibili') { return }
    foreach ($dir in @($gameDir,$base)) {
        $candidate = Join-Path $dir 'launcher.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
    $versions = Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -match '^\d+\.\d+\.\d+\.\d+$' -and ($_.Name -as [version]) -and
        !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
    } | Sort-Object { [version]$_.Name } -Descending
    foreach ($dir in $versions) {
        $candidate = Join-Path $dir.FullName 'launcher.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }
}

function Select-AzurLaunchClient {
    param($Clients, [string]$Key, [bool]$CompatibilityMode)
    if (!$Key -and $Clients.Count) { $Key = $Clients[0].Key }
    $candidates = @($Clients | Where-Object Key -eq $Key)
    $gameOnly = $null
    $launcherOnly = $null
    foreach ($client in $candidates) {
        $hasGame = $client.ExePath -and (Test-Path -LiteralPath $client.ExePath -PathType Leaf)
        if (!$CompatibilityMode) {
            if ($hasGame) { return $client }
            continue
        }
        $hasLauncher = $client.LauncherPath -and (Test-Path -LiteralPath $client.LauncherPath -PathType Leaf)
        $hasLauncher = $hasLauncher -and $client.LauncherPath -ine $client.ExePath
        if ($hasGame -and $hasLauncher) { return $client }
        if ($hasGame -and !$gameOnly) { $gameOnly = $client }
        if ($hasLauncher -and !$launcherOnly) { $launcherOnly = $client }
    }
    if ($launcherOnly) { return $launcherOnly }
    return $gameOnly
}

function Get-AzurGameStartInfo($Client, [bool]$CompatibilityMode) {
    if ($Client.Key -eq 'CN') { throw [NotSupportedException]::new($script:AzurCnLaunchNotice) }
    $path = if ($CompatibilityMode) { $Client.LauncherPath } else { $Client.ExePath }
    if (!$path -or ($CompatibilityMode -and $path -ieq $Client.ExePath)) { return }
    # Windows PowerShell 5.1 Start-Process adds a trailing space to the raw argument string.
    $launch = New-Object System.Diagnostics.ProcessStartInfo
    $launch.FileName = $path
    $launch.WorkingDirectory = [IO.Path]::GetDirectoryName($path)
    $launch.UseShellExecute = $true
    if (!$CompatibilityMode) {
        $launch.Arguments = '-start=azurpromilia_launcher'
    }
    return $launch
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBrm2dTRYteo9Yz
# AuoMDGEQtQ9wzmGbJtZiqirf841YjaCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCAnf5rGqjQRbTIbTNvF+xET
# CUj2k4HcmqiaObqbCQCY5DANBgkqhkiG9w0BAQEFAASCAYB8J0VeRuQlDEqavlYS
# 8hIyo03ynRCVm7fZKXr1PDqagBpZ3UAKrRi0xdqUwgvHFvPxMqVneka3ZIgoOaeP
# /i4kEUbjUAAilofjAolP1r8gM1Z74gUZVJKhNV5mJbouUD9O3KcAu4Uiiie139mv
# hlKNiPKBLh4IpUYPsZLRgEHGinWc91OUdO3yV8OPeFOOBbm5Wo7kxzWCWiNocxvn
# Ck8tmLzXoXXVAmNpQ3CpCOk76EHN9xzo8VrXiWGpifzmrOiDQHFVDNIWJ5hHmjF+
# EBuRz2jjbXjnaNQ6qo10bmmvx2y7w0r/Bz7MkQwiuDqIwV/RieOZxRdq0pBw0Lns
# 0i/N03/I0zDrAJIsZoy+4kXHwxFYojjm6ENs7bP4eJ/6MIkm2jt2TKpp2ik5GEPG
# 3g0RFFK+kVKTtzjL9ug3ENXcZH6Ge2Q7+IwctWegJUaw5vtfXT8kvjfijHq5lMSa
# UvcAs3+nE2IXdljzfGH3q2ofvS7jNqOXMp4bqZfcBrzuKWg=
# SIG # End signature block
