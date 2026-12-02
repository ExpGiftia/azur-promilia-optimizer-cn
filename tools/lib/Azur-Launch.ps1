# Shared by the GUI settings menu and the script launch entries for this edition.
$script:AzurLaunchSettingsKey = 'HKEY_CURRENT_USER\Software\ExpGiftia\AzurPromiliaOptimizer\CN'

function Get-AzurLauncherCompatibility {
    $value = [Microsoft.Win32.Registry]::GetValue($script:AzurLaunchSettingsKey, 'LauncherCompatibility', 0)
    return ($value -is [int] -and $value -eq 1)
}

function Set-AzurLauncherCompatibility([bool]$Enabled) {
    [Microsoft.Win32.Registry]::SetValue($script:AzurLaunchSettingsKey, 'LauncherCompatibility', [int]$Enabled,
        [Microsoft.Win32.RegistryValueKind]::DWord)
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
        if ($hasGame -and $hasLauncher) { return $client }
        if ($hasGame -and !$gameOnly) { $gameOnly = $client }
        if ($hasLauncher -and !$launcherOnly) { $launcherOnly = $client }
    }
    if ($gameOnly) { return $gameOnly }
    return $launcherOnly
}

function Get-AzurGameStartInfo($Client, [bool]$CompatibilityMode) {
    $useLauncher = $CompatibilityMode -and $Client.LauncherPath
    $path = if ($useLauncher) { $Client.LauncherPath } else { $Client.ExePath }
    if (!$path) { return }
    # Windows PowerShell 5.1 Start-Process adds a trailing space to the raw argument string.
    $launch = New-Object System.Diagnostics.ProcessStartInfo
    $launch.FileName = $path
    $launch.WorkingDirectory = [IO.Path]::GetDirectoryName($path)
    $launch.UseShellExecute = $true
    if (!$CompatibilityMode) {
        $launch.Arguments = '-start=azurpromilia_launcher'
    } elseif ($useLauncher -and $Client.Key -eq 'CN' -and [IO.Path]::GetFileName($path) -ieq 'launcher.exe') {
        $launch.Arguments = 'source=2'
    }
    return $launch
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAXx5CNGjeyoggq
# cky1AeQ8AEb4rzgn8yLI5KF/93fUqKCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDPQ5kwaVf7xeZwu+ZJVOS2
# WBdvGubGe8oE+wZxxoINfzANBgkqhkiG9w0BAQEFAASCAYCuRV42Z1JZir23wLuB
# 0dKqHrmCjEIuLwebLfi1NLutj1hHrExBALUssljBIo3DBzQurPfU0w9VZRPt3fbE
# AJb2TN8+PeU8cLMS/6ydtZKM0xS+r5ZoFlUCa9Fw1zX6OIrHYC+K3nL7DEjvP/cp
# IfpEJLqYuF1VM3P5ODe8JGwp9pC6h97GnIHqvaBEzJqNg/0d9rz+CMHd+YdhGteP
# YcLQG/l96cXPtcA3ukAbsaZd3LgUIo/kYzeS0jDf3BwxPDAdDoS5RorC+AdKdl6r
# UQ5ulFlug8Rcqhq22w2m6Wb21QsEbjtwkQzW1f74BhoOJj/WXh6gWdz5eCkDfeTr
# tW7ub9EBhoaPi9hNVkeATG2nLRm3w2fTSq79FYosRE86IxVn3mRAaKjSBJ9eAvBx
# BdNjCG/3IijgC+K/JrFm4Yjtu3gm7JVsg4ROVsGHTk9PQe9Hg8kU1ECSqyyUcGJt
# TCbFFAakIN/Ahg13iYbrRdK12ZBXjQ7K+QGa35rygDU7pNs=
# SIG # End signature block
