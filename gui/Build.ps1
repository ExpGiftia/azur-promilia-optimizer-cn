[CmdletBinding()]
param([ValidateSet('en','ja','zh-TW','zh-CN')][string]$Language, [string]$OutputDir)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$cn=Test-Path -LiteralPath (Join-Path $root 'tools\一键启动.ps1')
if (!$Language) { $Language=if ($cn) {'zh-CN'} else {'en'} }
if (($cn -and $Language -notin 'en','zh-CN') -or (!$cn -and $Language -eq 'zh-CN')) { throw 'Unsupported package language' }
if (!$OutputDir) { $OutputDir=$root }
$outputFile=Join-Path ([IO.Directory]::CreateDirectory($OutputDir).FullName) 'Optimizer.exe'
$locator=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs=& $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$vs) { throw 'Install the Visual Studio Desktop development with C++ workload and Windows SDK.' }
& (Join-Path $vs 'Common7\Tools\Launch-VsDevShell.ps1') -Arch amd64 -HostArch amd64 -SkipAutomaticLocation | Out-Null
$dir=Join-Path $PSScriptRoot 'native'
$tempDir=[IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ('optimizer-build-'+[guid]::NewGuid().ToString('N')))).FullName
$languageId=@{'en'=0;'ja'=1;'zh-TW'=2;'zh-CN'=3}[$Language]
Push-Location -LiteralPath $dir
try {
    & rc.exe /nologo /fo "$tempDir\ui.res" resources.rc
    if ($LASTEXITCODE) { throw 'Resource build failed' }
    $source=@(Get-ChildItem -LiteralPath $dir -Filter '*.c' -File | ForEach-Object FullName)
    & cl.exe /nologo /TC /utf-8 /std:c17 /O2 /MT /W3 /DUNICODE /D_UNICODE "/DMAINLAND=$([int]$cn)" "/DDEFAULT_LANGUAGE=$languageId" "/Fo$tempDir\\" "/Fe$tempDir\Optimizer.exe" @source /link "$tempDir\ui.res" /SUBSYSTEM:WINDOWS /MANIFEST:NO user32.lib gdi32.lib advapi32.lib shell32.lib shlwapi.lib ole32.lib oleaut32.lib uuid.lib dwmapi.lib powrprof.lib pdh.lib psapi.lib wbemuuid.lib taskschd.lib winhttp.lib
    if ($LASTEXITCODE) { throw 'Native C build failed' }
    [IO.File]::Copy("$tempDir\Optimizer.exe",$outputFile,$true)
} finally {
    Pop-Location
    Get-ChildItem -LiteralPath $tempDir -File | Remove-Item -Force
    [IO.Directory]::Delete($tempDir)
}


# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAgSDxJSqegwjD/
# cP31vAk+xeFOhRP60Vf67m2BQ/LHbKCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBOwb1tG2/9xq7RaGWiNF3m
# FARWmETiesrWLjq++Mz1SzANBgkqhkiG9w0BAQEFAASCAYDV7cyiB0o7+xtnNjf2
# 3lBwRhb7k1EU3OqZHYHloWFR4RFQo5DkywVOIlzidjEDNreJyGBNOCPOJLJwos5d
# 0upRarEX15NPpkn8nQ5p6exyCdWZqYSEGSrgnUkBXto9WdKe9NRGB7A4Ypuwpm/u
# 7aYQdubJ3sL2ipSfHjzdcXRiZLpvcLj+qEoqiVVwE9YZWlJBP0B7MpXCsUKOf1yb
# 0o/ybuRwrfGcjdVwFmDPocr2hQ7w7GTPQ266qxANDg29VPl7f/2Y0+wzAtcbJZZ8
# O+2CDYFICSma5zLdDjILlHQZhxrFhMs2OzGMo6LGgrE7C1J9OKUOM1hNOhAF/QpT
# HB3RZbFEBF24Q3wpBBSMsHJZ4lZXvU83KBEfibltlJec2w1VSs4j8W/YgkygiCmw
# 1cOlvHnjTbZAs7xSe9qAcHv81UzpX4ySzPndB4BNfSZZqLIxknmkoqOd6gp8zTwB
# xzahz4rKib4D1n/lI8ImnutpPdLD7jnmNonfJ+ncOoRxIvU=
# SIG # End signature block
