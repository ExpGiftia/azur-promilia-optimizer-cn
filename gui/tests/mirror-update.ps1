param(
    [Parameter(Mandatory)][string]$Archive,
    [ValidateSet('cn','en')][string]$Edition = 'cn'
)
$ErrorActionPreference = 'Stop'
$source = (Resolve-Path -LiteralPath $Archive).Path
. (Join-Path $PSScriptRoot '../native/MirrorUpdate.ps1')
$Package = $Edition

# Supply an actual signed release ZIP without a CDN credential or an Explorer window.
function Invoke-WebRequest {
    param([switch]$UseBasicParsing, $Uri, $OutFile, $TimeoutSec)
    [IO.File]::Copy($source, $OutFile)
}
function Start-Process {
    param($FilePath, $ArgumentList)
    if ($FilePath -ne 'explorer.exe') { throw 'Unexpected program' }
}
function ExpectFailure($Action, $Expected) {
    try { & $Action } catch {
        if ($_.Exception.Message -eq $Expected) { return }
        throw
    }
    throw "Expected failure: $Expected"
}

$parent = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$name = 'AzurMirrorTest-' + [guid]::NewGuid().ToString('N')
$testDir = [IO.Directory]::CreateDirectory((Join-Path $parent $name))
try {
    $data = @{
        url = 'https://example.invalid/test'
        sha256 = (Get-FileHash -LiteralPath $source).Hash
        version_name = 'v2.0.0-beta.1'
        update_type = 'full'
    }
    $ordered = @('v1.9.9','v2.0.0-alpha.1','v2.0.0-beta.2','v2.0.0-beta.10','v2.0.0-rc.1','v2.0.0','v2.0.1')
    for ($i = 1; $i -lt $ordered.Count; $i++) {
        if ([string]::CompareOrdinal((VersionKey $ordered[$i-1]), (VersionKey $ordered[$i])) -ge 0) {
            throw 'Unexpected version ordering'
        }
    }
    InstallFull $data $testDir.FullName
    $installed = Join-Path $testDir.FullName "AzurPromilia-$Package-$($data.version_name)"
    VerifyPackage $installed
    ExpectFailure { InstallFull $data $testDir.FullName } 'destination exists'
    $data.version_name = 'v2.0.0-beta.2'
    $data.sha256 = '0' * 64
    ExpectFailure { InstallFull $data $testDir.FullName } 'download digest'
    if (@(Get-ChildItem -Force -LiteralPath $testDir.FullName).Count -ne 1) { throw 'Partial installation left behind' }
    [IO.File]::AppendAllText((Join-Path $installed 'README.md'), 'test')
    ExpectFailure { VerifyPackage $installed } 'checksum'
    "PASS $Package version ordering, full installation, collision, bad download and modified file"
} finally {
    if ($testDir.Parent.FullName.TrimEnd('\') -eq $parent.TrimEnd('\') -and $testDir.Name -eq $name) {
        $testDir.Delete($true)
    }
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCA6YOq64bzle1jE
# ujKgW19OmOW5QSuV3eaSE62QPAeLiaCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCAf6WLv2LK3IZs5hX4Sw/5C
# K3XegHbmFpg5T0i8H9kSNzANBgkqhkiG9w0BAQEFAASCAYDlZ6hoRqus7hMh7ef4
# AaMhXjEWPlvDNQUYwlqprTBH5MIy1ZK04dfPWKi8CYXmxN7ZSvyPv6EymtgrH0wF
# cXbLOTCla/Mv4yq5vwchuIhRq+FvN6iKerlH4pClgyHm/ru/XT/19JupQO9dgIBt
# v98zR4njMyPZ0R2qdTVysxRkt19NPx4wHkE5JMLI/hGJv5lMX0cMkGiHCuXjfgfe
# M4I/RUVZ207EUnymSSN0La1q0FxuopfwQ/Cuc9wV+zBDfORyRHRDcT8tdVm6cmBZ
# k3Ju4kD+qcZyvfXap/Sdns7MH9M+/PzPYX7x9U35cxDqxZt97lP8HS3X9d3Cyu+O
# ZoQbnJzIrecuWzK7vMUgPyF+1PcOBrcITQDVr9yxItaRxPW4fJitvbUjmGXuMuRh
# PD4oR/ij6J6uJq2knJmYPvCrTGK+5DJUQj9r6SEriQLM+cLwsClMPKjO/gAU3OxR
# BIFdcod/cbGKDTZmxLFjAQRaACdT9HLfCu1IRbSTlv2pB+0=
# SIG # End signature block
