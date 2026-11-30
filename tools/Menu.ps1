$tools = @('一键启动', '性能优化', '性能恢复', '性能诊断', '清理缓存', '登录自愈', '系统设置', '缓存监控', '迁移缓存到其他盘')

function Start-Tool($name, $options) {
    $file = Join-Path $PSScriptRoot ($name + '.ps1')
    & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $file @options
}

if ($args.Count -and $args[0] -eq '-RestorePerformance') {
    $options = @($args | Select-Object -Skip 1)
    Start-Tool '性能恢复' (@('-AllServers') + $options)
    exit $LASTEXITCODE
}

if ($args.Count -and $args[0] -eq '-PerformanceMonitor') {
    $options = @($args | Select-Object -Skip 1)
    Start-Tool '性能诊断' $options
    exit $LASTEXITCODE
}

if ($args.Count) {
    $name = $tools[0]
    $options = @($args)
    if ($args[0] -in $tools) {
        $name = $args[0]
        $options = @($args | Select-Object -Skip 1)
    } elseif ($args[0] -notlike '-*') {
        Write-Error "Unknown tool: $($args[0])"
        exit 2
    }
    Start-Tool $name $options
    exit $LASTEXITCODE
}

while ($true) {
    for ($i = 0; $i -lt $tools.Count; $i++) {
        Write-Host ("[{0}] {1}" -f ($i + 1), $tools[$i])
    }
    Write-Host '[0] 退出'
    $pick = Read-Host '输入编号'
    if ($null -eq $pick -or $pick -eq '0') { return }
    $index = 0
    if (![int]::TryParse($pick,[ref]$index) -or $index -lt 1 -or $index -gt $tools.Count) { continue }
    $name = $tools[$index - 1]
    $options = @()
    if ($name -eq '登录自愈') {
        Write-Host '[1] -Status  [2] -Install  [3] -Heal  [4] -Uninstall  [0] 返回'
        $pick = Read-Host '输入编号'
        if ($pick -notmatch '^[1-4]$') { continue }
        $options = @(@('-Status','-Install','-Heal','-Uninstall')[[int]$pick - 1])
    }
    Start-Tool $name $options
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCA79IJJxzF6PTIB
# TbPsiZY1ddvMli6tIU5Ab9xtzK9svaCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCdk4LXKgq5mHo0rPt2Sxnj
# plC3wHzOV/PAbi3oSEABGDANBgkqhkiG9w0BAQEFAASCAYDFh1yE7kXeglekrhTE
# 9BGnRNRIuyPNfSbjQDUZkbYUacxK1ew0/UAGoHWKPuN+IxA/+6bV98yoxtm8AZ3M
# Pg3ZgqWzL0DQOBjjMwAXkLV3PV02rDfdkIgmtfgUachxg29kaVwhYiUDjazHNaeC
# RF3sLQS0TvJHQWhFJZ6He2MEX/0y8sidbm0Mg/KwZfgDBjzoLtqaONYSpfkxJw+z
# vXIM9bR5LGNjtR8ylP/ckFZOLCLMTkFuFEtYc0ZAceQY1x4BZ8AMk0rKwGTfoCMS
# mploXy5iJFUg38hTYLlvWw5rUlupZhCflefVb59blxlS+ECmfv3/1BM1hEQR4/GC
# PVD98xpRcUvmL8HOqZ3mT0cKYAzmZSZKAv4c2seKolET1vgKZhr9JFGtWr7PIGH9
# Xftt65B8zKz5vC2Cb6W5Izl1/XijsixmJx/3Nry0HEWfJGgrDxR1Uq6CBYNYXpbu
# 7aOJ25DTuTANDMXyf5rIiOPShHpHzwcolaF5cTfjqgll7WI=
# SIG # End signature block
