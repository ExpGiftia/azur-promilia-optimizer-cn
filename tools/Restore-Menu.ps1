[CmdletBinding()]
param([ValidateSet(0, 1, 2, 3)][int]$Mode, [switch]$WhatIf)

$ErrorActionPreference = 'Stop'
function Invoke-RestoreMode {
    param([int]$Mode)

    if ($Mode -in 1, 3) {
        $restoreCache = Join-Path $PSScriptRoot 'Restore-Cache-to-System-Drive.ps1'
        & $restoreCache -WhatIf
        if (!$WhatIf) {
            if ((Read-Host '输入 YES 确认所选还原操作') -cne 'YES') { return }
            & $restoreCache -ConfirmReset
        }
    }

    if ($Mode -in 1, 2) {
        $options = @{ WhatIf = $WhatIf }
        $options.AllServers = $true
        & (Join-Path $PSScriptRoot '性能恢复.ps1') @options
    }
}

if ($PSBoundParameters.ContainsKey('Mode')) {
    if ($Mode -ne 0) { Invoke-RestoreMode -Mode $Mode }
    return
}

while ($true) {
    Write-Host '[1] 全部还原（默认）'
    Write-Host '[2] 只还原性能设置'
    Write-Host '[3] 只恢复缓存位置'
    Write-Host '[0] 退出'
    $choice = Read-Host '输入编号，直接回车选择全部'
    if ($null -eq $choice) { return }
    if ($choice -eq '') { $choice = '1' }
    if ($choice -notmatch '^[0-3]$') { Write-Warning '无效选项，请重新输入。'; continue }
    $Mode = [int]$choice
    if ($Mode -eq 0) { return }
    try {
        Invoke-RestoreMode -Mode $Mode
    } catch {
        Write-Warning $_.Exception.Message
    }
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAW3TqpfiGrRsa4
# OHfC8m/3/o/EoW1H37cfuUAMLMCulqCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBNOxxX2hOBq0QidL3Gwifl
# uzg0OSPDCJTBy0JbL4cDHzANBgkqhkiG9w0BAQEFAASCAYDBS9DOphEk2jr2K4Gp
# bft402PbgZNJ3kXV+cDFji0po2x04KFPyIS0QIFIuTuc0qdIfoLZ0wf/GzVT9hIz
# Ms5vWIPbNFHkd9gSdA8JwNB3eEt6UqHH8mLQSd5s/7i8e7Timx0RP+K7rz3F+3fL
# ua5SH85sbb/hyKhH6Y/nTTHQ3AuZd1JpmFQ/TuLnd6Rhox3pLaSBgnij5/7+/mCQ
# i+l5yu48Cg8/X8900kP4JgRwyXL4CAsFvtJ8uRsmO94CJ+EAZPtqGsRJvwUfkekJ
# BRBvoF2jZlEWElcJgkcE9SjWMjQn+3fxvtMbzoNYiepTZMJwEzXRTIaxeiWP5JhW
# nfcucysliBE9AfYqHVeZ+Hi+6hXmS8BpoQRDgkJ4ZdeytEIpg3PA6HhiGl6dRlYC
# saBmP00nY+weqzFSpH5tjTSm1yUFY07vKPAJgw0kLivngV68m3MmdtvGQK9It2Qg
# dx/f4ggrQVPdYUDwFoRTMAp/+D74quYbY8sr3TmwVFUstyc=
# SIG # End signature block
