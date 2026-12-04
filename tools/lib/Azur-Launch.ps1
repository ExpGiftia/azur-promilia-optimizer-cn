# Shared by the GUI settings menu and the script launch entries for this edition.
$script:AzurLaunchSettingsKey = 'HKEY_CURRENT_USER\Software\ExpGiftia\AzurPromiliaOptimizer\CN'

function Get-AzurLauncherCompatibility {
    $value = [Microsoft.Win32.Registry]::GetValue($script:AzurLaunchSettingsKey, 'LauncherCompatibility', 1)
    return ($null -eq $value -or $value -ne 0)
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
        $hasLauncher = $client.LauncherPath -and (Test-Path -LiteralPath $client.LauncherPath -PathType Leaf)
        if ($hasGame -and $hasLauncher) { return $client }
        if ($hasGame -and !$gameOnly) { $gameOnly = $client }
        if ($hasLauncher -and !$launcherOnly) { $launcherOnly = $client }
    }
    if ($launcherOnly) { return $launcherOnly }
    return $gameOnly
}

function Get-AzurGameStartInfo($Client, [bool]$CompatibilityMode) {
    $path = $Client.LauncherPath
    if (!$path -or $path -ieq $Client.ExePath) { return }
    # Windows PowerShell 5.1 Start-Process adds a trailing space to the raw argument string.
    $launch = New-Object System.Diagnostics.ProcessStartInfo
    $launch.FileName = $path
    $launch.WorkingDirectory = [IO.Path]::GetDirectoryName($path)
    $launch.UseShellExecute = $true
    if ($CompatibilityMode -and $Client.Key -eq 'CN' -and [IO.Path]::GetFileName($path) -ieq 'launcher.exe') {
        $launch.Arguments = 'source=2'
    }
    return $launch
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAc281ahuj3PDu2
# //Qg78CKPIF9DU561mddV2c6Z0XA3aCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCU2HxnC2MnU+VsRqJKdF8W
# WyY3JiyRdyOkgd1CsxDWRTANBgkqhkiG9w0BAQEFAASCAYCNHq6ynH1gVi9WzdKu
# 7iNSvX6rnGN4qfvVF6OS0PrCHaMd6XLnpMgiOpxuDZDkhPp24F/KXyfP0r6e51Mq
# Nef/0EOc5ZQMTrAW8985HwgTyq5zl/lj+c1lyuYIgCi7LHbDAmS6Ppjtf7JkB874
# fK4DmCsOWGPFyoufssYtKvyHqEUJS+FHXEIb7llY9W1/wKWFBqXvt4HFklUOoqkt
# v3AfyDG53speI/Gw52prDj6fSVm5Dpqgq2yAsA1QMM8Z6QlxomOO0e/e317cKraN
# lLYeQdNto4HcKlI6LknvdjnI+iYVar/wBkOb/sNmCRRAkkZt2UoJbmh6XKhE4OfR
# 91/VIotPihE9iZ2WsWM9bcwSJmRLR2HlNB9mbDIme1/Jrs3c3re8ACwHFccybp1V
# fuQfvv2veyZa0dISt+aL93gBPkUy6GV4GcHZeZMgpqyvyQwTqFNEe8UUKgxFZXpc
# z99IksbQ6XQ63MJF0Ivsipmy0bzbN37m0592n9Z2FC/1ZJg=
# SIG # End signature block
