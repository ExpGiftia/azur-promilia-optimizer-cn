[CmdletBinding(SupportsShouldProcess)]
param([switch]$ConfirmReset)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1') -ErrorAction Stop

$links = @(Get-AzurCachePathsAll | ForEach-Object {
    Get-Item -LiteralPath $_ -Force -ErrorAction SilentlyContinue
} | Where-Object { $_.LinkType -eq 'Junction' })

$taskNames = @('AzurPromilia-CacheJunctionHeal', 'AzurPromilia-CN-CacheJunctionHeal', 'AzurPromilia-EN-CacheJunctionHeal')
$tasks = @(Get-ScheduledTask | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -in $taskNames })

if (!$links.Count -and !$tasks.Count) {
    Write-Host 'No cache junctions or logon repair tasks found.'
    return
}

Write-Host 'Cache junctions to remove:'
$links | ForEach-Object { Write-Host "  $($_.FullName)" }
Write-Host 'Logon repair tasks to remove:'
$tasks | ForEach-Object { Write-Host "  $($_.TaskName)" }
Write-Host 'Existing files on the destination drive will be kept.'
if (!$PSCmdlet.ShouldProcess('Azur Promilia', 'Restore local cache paths')) { return }
if (!$ConfirmReset -and (Read-Host 'Type YES to continue') -cne 'YES') { return }

if (@(Get-RunningGameProcessesAll).Count) {
    throw 'Close Azur Promilia and its launchers before restoring cache paths.'
}

foreach ($task in $tasks) {
    Disable-ScheduledTask -InputObject $task | Out-Null
    if ($task.State -eq 'Running') { Stop-ScheduledTask -InputObject $task }
    Unregister-ScheduledTask -InputObject $task -Confirm:$false
}

foreach ($link in $links) {
    $current = Get-Item -LiteralPath $link.FullName -Force
    if ($current.LinkType -ne 'Junction') {
        throw "Expected a junction at $($link.FullName)."
    }
    [IO.Directory]::Delete($current.FullName, $false)
    Write-Host "Removed junction: $($current.FullName)"
}

Write-Host 'The game will recreate its cache under %TEMP% on the next launch.'

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCC7BRoThO1jhOWI
# U+esi9rVgOtuzTSz2zJT8vbdHuPn3aCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBC1d9u/TP9TOEz0JXJ06o6
# LLoXKIZgIT1Cv3b17mDPZzANBgkqhkiG9w0BAQEFAASCAYAnDj3Zsn5ouM7tcAL2
# vFj/51wbRr4F3Efd58Nz6CD1BBkBbxMUY1G15KWKqa67BfrjsAoMV1yCVKRSJDCj
# vKG3RZAEMSNj9W06/NeI9mJuTO2FeOvFyaAlYAvDVXr+bflkz/uVxNcWR4ihXFOf
# 5RYuf5QPbbRQYwvQP/hkA62rTcUOd+WrkYOD+vqpRrPXt85yJsUo+AiYFcMeJwg1
# 2WvRBcAB+UoTgJuacWCXV8l2CRiyJTgzgazr1TkRLJQuh04xtjJifgZbDbnrVrAk
# 1wljeB4sx15DNFe5CkXCQrXeFuf+1ymeEbU6KLkA6s8QDb0keYuo3tM0EY5+o/18
# T5lkk3e8vMvMQRsSKweFSJDvgEg5QyXWMoQ1PMMCTtO4mq92ZLxApdHVTHSgaD1z
# T1zf3stOSqDg7UwcA/MzglKz5GQ4CFFRw3+0bz6CUAb874iT8/zlILtLeWe3NCCv
# i0VlRh3cLmHPEgAdboE3meYagvj0lX5UG/jGFk7MeVsWegU=
# SIG # End signature block
