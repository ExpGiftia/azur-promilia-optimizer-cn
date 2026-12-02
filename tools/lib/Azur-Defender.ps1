# The native dashboard uses the same 64-bit machine ledger and edition bits.
function Get-AzurExclusionState([string]$Path) {
    $policy = Get-MpPreference -ErrorAction Stop
    if (!$policy -or !$policy.PSObject.Properties['ExclusionPath'] -or
        ($policy.ExclusionPath -match '^N/A')) { throw 'Cannot read Defender exclusions.' }
    return $policy.ExclusionPath -contains $Path
}

function Set-AzurOwnedExclusion($Ledger,[int]$Bit,[bool]$Remove,[string]$Path) {
    $owners = $Ledger.GetValue($Path,0)
    if ($owners -isnot [int] -or ($owners -band (-bnot 3))) { throw "Invalid ownership entry: $Path" }
    if ($Remove -and !($owners -band $Bit)) { return }
    $exists = Get-AzurExclusionState $Path
    if (!$Remove -and $exists -and !$owners) { return }
    $next = if ($Remove) { $owners -band (-bnot $Bit) } else { $owners -bor $Bit }
    $added = $false
    try {
        if ($Remove -and !$next -and $exists) {
            Remove-MpPreference -ExclusionPath $Path -ErrorAction Stop
            if (Get-AzurExclusionState $Path) { throw "Removal was not applied: $Path" }
        } elseif (!$Remove -and !$exists) {
            Add-MpPreference -ExclusionPath $Path -ErrorAction Stop
            $added = $true
            if (!(Get-AzurExclusionState $Path)) { throw "Addition was not applied: $Path" }
        }
        if ($next -eq $owners) { return }
        if ($next) { $Ledger.SetValue($Path,$next,[Microsoft.Win32.RegistryValueKind]::DWord) }
        else { $Ledger.DeleteValue($Path) }
    } catch {
        if ($added) { Remove-MpPreference -ExclusionPath $Path -ErrorAction Stop }
        throw
    }
}

function Update-AzurExclusions($Paths,[bool]$Remove,[int]$Bit) {
    $gate = [Threading.Mutex]::new($false,'Global\ExpGiftia.Optimizer.DefenderOwnership')
    $held = $false
    $base = $null
    $ledger = $null
    try {
        try { $held = $gate.WaitOne(30000) } catch [Threading.AbandonedMutexException] { $held = $true }
        if (!$held) { throw 'Another Defender operation is running.' }
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine','Registry64')
        $key = 'SOFTWARE\ExpGiftia\AzurPromiliaOptimizer\DefenderOwnership'
        if ($Remove) {
            $ledger = $base.OpenSubKey($key,$true)
            if (!$ledger) { return }
            $Paths = $ledger.GetValueNames()
        } else {
            $ledger = $base.CreateSubKey($key)
        }
        foreach ($path in $Paths) { Set-AzurOwnedExclusion $ledger $Bit $Remove $path }
    } finally {
        if ($ledger) { $ledger.Dispose() }
        if ($base) { $base.Dispose() }
        if ($held) { $gate.ReleaseMutex() }
        $gate.Dispose()
    }
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCfmCRK/AaFaggq
# 1keMgADwBfRHswbZNTI0WSmHsK5eoqCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCApagbHvVR2gcz+cpiBzrV8
# fd64Aw1erNtpB1q+opjeeDANBgkqhkiG9w0BAQEFAASCAYAJCm1WgAEZShV9Cwez
# RZNvE+QZNC6WNgJ51kfcE57+FX+IyBxTwce7CvgEOepwVNAZjmxIlyA80cN11X78
# aauSC6QRgjV7hXEVdE6Z5PS7Sc22+M8xXbusCQocVhP0xeXbYThL5o1hgniJefSi
# BeB90ZFi5I2ZLb3dk89Ax47ttDzpOFdVIiXuLQH/VcXs/oc3rKXZqb5BoBpQx+KW
# KEm7z3saE4N2IZkWQmqfuLENsn6G4CP/U6LFZBYWs8hIsQ3El67gDbeWsIT/19rk
# i7tHiG8ZY2X+6aYG3BXR3GguP64VdEb9hMBSVXiDc8KUl0NhuzXz+jDWfHOpYKAU
# wJTK3tG4Zdz4sw6YXeU1zYQ8QU7ylRBoex6/PzPL3raRegcrEsZ2nfIVu/nT7Xoh
# N974jMl+kVf25z/P8sU9ubOB32f+iWK5QRhXvSRXTuSpGTPkoW/CKsDw19DGKHBs
# IMibl52i0S33Gm/k51QqMeCpNsM574l1qS+WKosEMga20wE=
# SIG # End signature block
