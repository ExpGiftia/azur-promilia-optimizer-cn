[CmdletBinding()]
param([ValidateSet('en','ja','zh-TW','zh-CN')][string]$Language, [string]$OutputDir = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$cn = Test-Path -LiteralPath (Join-Path $root 'tools\一键启动.ps1')
if (!$Language) { $Language = if ($cn) { 'zh-CN' } else { 'en' } }
if (($cn -and $Language -notin 'zh-CN','en') -or (!$cn -and $Language -eq 'zh-CN')) { throw 'Unsupported package language.' }
if (!$OutputDir) { $OutputDir = $root }
[IO.Directory]::CreateDirectory($OutputDir) | Out-Null
$defines = if ($cn) { 'CN' } else { 'INT' }
$defines += ';' + @{ 'en'='EN'; 'ja'='JA'; 'zh-TW'='TW'; 'zh-CN'='ZH' }[$Language]
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (!(Test-Path -LiteralPath $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$sources = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.cs' -File | ForEach-Object FullName)
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 "/define:$defines" /reference:System.Windows.Forms.dll /reference:System.Drawing.dll /reference:System.Web.Extensions.dll "/resource:$PSScriptRoot\Strings.tsv,Strings" "/win32manifest:$PSScriptRoot\app.manifest" "/out:$OutputDir\Optimizer.exe" @sources
if ($LASTEXITCODE -ne 0) { throw "C# compiler exited with $LASTEXITCODE." }

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAFVHg/7229kLIR
# P2MN7q5rRlrVK+8VDuJAz8HWPG5PJ6CCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCzcC7015tznPtV9UQtP5J7
# OaIGAVzIyvTNEgZfxUGRjjANBgkqhkiG9w0BAQEFAASCAYDqUl1erTRLkViDiQDl
# k+X1UaZMx7jIvvVd58iO4O+1w2BFXPBBtGDOmYnu0CaBVv7CcokPzRZbNMEAOje6
# xduRoUB0LGFmxfiLqxcoD4F/fos0LmU1lBImlN7G0yV7mW22sE3FQ7tRahCy+rKQ
# agq9yuduFl+ueOc0Npy9gmJ+iDgx3U5+/eDVXAu6jZfdB68GA/cVzwVxbZVPhZ1Z
# O8cLBjz7aJ0pX5x37vT0O9609qpqcBR587+5iWgTmBBEC1i1IbhUpn+ylHriy+Gb
# tZdW8eC22NHAdtbvluE8hfQyDbxMS9ka2yqtRhuIeMZEjN7VynkW2F0lsfcYivcp
# QBZAIOb+v36d/bTbfbVmEIzpAkOu4JqWOIApgiJdFRLqZV1wZV7m77l1k1/AsI5S
# o99zR87JAS1+YRt69KqT7STwazPJlGl0haO1A/NJReVAURPtn8Y5Jm9bNif4nCr0
# LVTMQRfZuf1AQwFdYA4JGkzTkl3K/3JsBmWFjZQVmtZgtoY=
# SIG # End signature block
