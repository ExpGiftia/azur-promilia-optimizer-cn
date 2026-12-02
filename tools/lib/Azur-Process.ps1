function Get-AzurProcessAtPath {
    param([string[]]$Path)
    $paths = @($Path | Where-Object { $_ })
    if (!$paths.Count) { return }
    $names = foreach ($exe in $paths) {
        [Management.Automation.WildcardPattern]::Escape([IO.Path]::GetFileNameWithoutExtension($exe))
    }
    Get-Process -Name @($names | Select-Object -Unique) -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path -in $paths }
}

function Wait-AzurGameWindow {
    param([object[]]$Processes, [datetime]$Deadline)
    function Get-WindowProcess($Candidates) {
        foreach ($process in $Candidates) {
            try {
                $process.Refresh()
                if (!$process.HasExited -and $process.MainWindowHandle -ne [IntPtr]::Zero) { $process }
            } catch {
                # A process can exit between enumeration and the window check.
            }
        }
    }

    do {
        $ready = @(Get-WindowProcess $Processes)
        if ($ready.Count) {
            Start-Sleep -Seconds 5
            Get-WindowProcess $ready
            return
        }
        if ((Get-Date) -ge $Deadline) { return }
        Start-Sleep -Milliseconds 500
    } while ($true)
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBg9uBqPRSsmc5O
# fQUkShXYW/ZZkyD4Xyuhkw2zpRx30qCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCABUPuTN0+z+1QVbj3TKs+9
# 1SwkUr+tcpKXC+JVVu/ZRjANBgkqhkiG9w0BAQEFAASCAYC8wf+WAeHkYVhzMISS
# qtdu3dltPfbrDFTkyFUS1x9v6zsD4YsoT4v0ZWODhYA77BuRb4BbPIGgnkjE9W3q
# TTegQpRomd6KnPQ6Rivhp9RE7B0YfX7Ws0pvKvFPh4tmtW7QYEqpag0QH2G7ilH5
# GNmrzoQnSLBwj2sphcoAgTYc4XM6nvvGUzf8UsINKOl/7GitPOPD5hf5nc9gTktI
# eDMLYCXRb4pFwk+69smoT9wVr7EZhQ2E1eETkwwW/PlAh7E/j7aJ8xIwJ8OrGIxI
# eV1Nr7SAWBiAfkaOnh8tk0G2xt7SSmfs/RtBlAzm/+pBJNsWZHFEGB5Wvh0gufy/
# F4+IsUW7X3YbZ8NeSr7xxyq2B5rb9OxnypgmqTsnO4Qz0zshhkm4Jn3UXXETLHga
# 4TDNw2xnhcUJrF1u6czQiak6nx7pm6n9wMI2N0mFmExOWB0hVambqBjwctpyB5V5
# r+JZEcWe2BlyDqD0PJavnLpnAZogu0xi5jfc8s2mKGRYJw4=
# SIG # End signature block
