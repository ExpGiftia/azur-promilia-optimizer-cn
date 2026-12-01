# 仅设置当前用户的捕获偏好；运行中的录制会话由 Windows 管理。
$path = 'Software\Microsoft\Windows\CurrentVersion\GameDVR'
$name = 'AppCaptureEnabled'
try {
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($path)
    try {
        $key.SetValue($name, 0, [Microsoft.Win32.RegistryValueKind]::DWord)
    } finally {
        if ($key) { $key.Dispose() }
    }
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($path)
    try {
        if (-not $key -or $key.GetValueKind($name) -ne [Microsoft.Win32.RegistryValueKind]::DWord -or
            $key.GetValue($name) -ne 0) {
            throw '读回的设置与预期 DWORD 0 不一致。'
        }
    } finally {
        if ($key) { $key.Dispose() }
    }
    Write-Host '已核实当前用户的 Game DVR 捕获设置：AppCaptureEnabled = 0。' -ForegroundColor Green
} catch {
    Write-Warning ("无法确认当前用户的 Game DVR 捕获设置：{0}" -f $_.Exception.Message)
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAFRTHyCt5tys9T
# db1HXwMagler/g/oWjwZUZoMBwD1daCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBfkb+aYshj2BhQOl0YkH+E
# 9ugiUvW10FzJgVNO73aZjTANBgkqhkiG9w0BAQEFAASCAYCXsf6gxDQ6micJVVJd
# c0+QvU++wAPapFzNdtGs9lwNDzkOfL/VIOtQUTB+tiwUJN2btTX/Y/qS6Vo7eQZH
# BxdPbRJw7+YOScbVLBODQHTU8r+/3kfEJqO9iNcThFhpOrynnx4fRBSkueUHiEqU
# lwQ2YslqUgH+i6qzczi0OV/jGngyMnjGx8Su/tjsDMpbMOGJokbWUJEiJi0Y+JKN
# xNZl7cI+ZgHid3OhIWnYTx8tD+zzpGJ30i9dpWBdupzb0UVjPnPZtpI0ANHScF2H
# CFV/DTJnuvhDC0dMHoUFezoyepOeZoaZFv3poKVBeAb9VNXIaIncfDhgUMnis+QM
# NsHJZRMuSJjDfV+gBZ+Ho5Oa9kRZcdXM2evDynGFqlG8zg9uMNwEe1O6/gRUIQgW
# 6FZJm+JaXrmcRhsW/enu0Fw3f/gpiMWVOExsGxNSD2RxWETN0sXrK6k+N33tw5Uj
# O5i6na188pALSzajMkGcbP/kRlgVJpw7EOTKxBmHE27DjSs=
# SIG # End signature block
