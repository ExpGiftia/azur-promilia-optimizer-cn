<#
.SYNOPSIS
  恢复由「性能优化.ps1 / 一键启动.ps1」改动的系统设置。

.DESCRIPTION
  - 把电源计划恢复为运行优化脚本前的值（记录在 状态-电源方案.txt）；
  - 若状态文件不存在则恢复到「平衡」；
  - 把仍在运行的游戏进程优先级恢复为 Normal。

  powershell -ExecutionPolicy Bypass -File .\性能恢复.ps1
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$AllServers)

$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force
$StateFile = Join-Path (Split-Path -Parent $PSScriptRoot) '状态-电源方案.txt'

if (!$PSCmdlet.ShouldProcess('Windows', 'Restore power plan and game process priority')) { return }
$active = Restore-AzurPowerPlan -StateFile $StateFile
Write-Host ("电源计划已恢复: {0}" -f $active) -ForegroundColor Green

Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessName -eq 'AzurPromilia' -or ($AllServers -and $_.ProcessName -eq 'AzurPromiliaJP') } |
    ForEach-Object {
        try {
            $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal
            Write-Host ("已将 {0} (PID {1}) 优先级恢复为 Normal" -f $_.ProcessName, $_.Id) -ForegroundColor DarkGray
        } catch { Write-Warning $_.Exception.Message }
    }

Write-Host "完成。"

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCA/KG5kXadGs6QY
# J/P/wo7H40jonBWBzP/YZuIz2TT93aCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBun+XDhcf4QzLuwgtU+AV5
# p2aOj+V03X6RGGrnk7Lw/DANBgkqhkiG9w0BAQEFAASCAYDXi7i+Jyk44MN0Fyn/
# t9o4mcHHiZ7xsv9FZPKYQDhG9qd7H833CCZbpk5gKmdbOrcFC0KsdGO6odOregvA
# cLZ4k7g/zFoLKX/btZsoX8TiGbOnMVgoO0Aq6IPlGfgOgymK4iuTFKQBNC8xb27h
# X9Pk4SqQ6pdGf7E9xAvg0sTcmMtnfSayaGcX6Otot6ufR9BX0EJSnVF6tr9hrRZY
# RdWGxx1rVACCNP7BTo8HTP6phXbKOcudnBtXaSDIehBDjrxXsoGkcauOrSeKKcCn
# pBZG222D3nYzDHwbcHN8ON1E7J4B7l+6hVh1ZKtDTgB+/a5fTqq7sTXswwdO9EC0
# 6O/PYjb0G44ZQjDn+u/PdBKd7oXmk//s3cG37FpG9/N47ksPf8etgVchidQgLd0V
# Gyzaoz5C8YzAUCpnn07VPQvNaSYeSRvOCn8APgcJDi9cKtfWRQS2vNMEf7ojwno+
# 5MGERkmueVq5WDqizaQ1/y+Kzj4pJlMcjndN9bepp5ihu6w=
# SIG # End signature block
