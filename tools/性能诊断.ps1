<#
.SYNOPSIS
  《蓝色星原：旅谣》性能诊断：边玩边记录 CPU / 内存 / GPU 占用，判断瓶颈。

.DESCRIPTION
  在游戏运行期间执行，按固定间隔采样并写入 CSV：
    - CPU 总占用 %
    - 可用内存 MB、已提交内存 %
    - GPU 最繁忙引擎占用 %
  用于确认是否「GPU 上不去、CPU/内存才是瓶颈」，以及内存是否持续下降（内存泄漏特征）。

  powershell -ExecutionPolicy Bypass -File .\性能诊断.ps1 -Seconds 300

  -Seconds   采样总时长（默认 300 秒）
  -Interval  采样间隔秒（默认 3）
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 86400)][int]$Seconds = 300,
    [ValidateRange(1, 3600)][int]$Interval = 3,
    [string]$OutCsv
)

$ErrorActionPreference = 'Stop'
if (!$OutCsv) {
    $fileName = '性能诊断-{0}.csv' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
    $OutCsv = Join-Path (Split-Path -Parent $PSScriptRoot) $fileName
}
$OutCsv = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutCsv)
$clock = [Diagnostics.Stopwatch]::StartNew()

Write-Host ('开始采样，共 {0} 秒，间隔 {1} 秒。' -f $Seconds, $Interval) -ForegroundColor Yellow
Write-Host ('CSV 即时写入 {0}。按 Ctrl+C 可提前停止。' -f $OutCsv) -ForegroundColor Cyan

do {
    $sampleTime = Get-Date
    $cpu = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue
    $memory = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction SilentlyContinue
    $gpu = Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction SilentlyContinue
    $row = [pscustomobject]@{
        Time = $sampleTime.ToString('yyyy-MM-dd HH:mm:ss')
        CPU_Pct = $cpu.PercentProcessorTime
        RAMFree_MB = $memory.AvailableMBytes
        RAMCommit_Pct = $memory.PercentCommittedBytesInUse
        GPUbusiest_Pct = ($gpu | Measure-Object UtilizationPercentage -Maximum).Maximum
    }
    $row | Export-Csv -LiteralPath $OutCsv -NoTypeInformation -Encoding UTF8 -Append
    Write-Host ('{0}  CPU {1}%  可用内存 {2} MB  已提交 {3}%  GPU 最繁忙引擎 {4}%' -f $row.Time, $row.CPU_Pct, $row.RAMFree_MB, $row.RAMCommit_Pct, $row.GPUbusiest_Pct)
    if ($null -eq $row.CPU_Pct -and $null -eq $row.RAMFree_MB -and $null -eq $row.GPUbusiest_Pct) {
        throw '系统未返回任何性能计数器数据。'
    }

    $remaining = $Seconds - $clock.Elapsed.TotalSeconds
    if ($remaining -gt 0) { Start-Sleep -Milliseconds ([int](1000 * [Math]::Min($Interval, $remaining))) }
} while ($clock.Elapsed.TotalSeconds -lt $Seconds)

Write-Host ('采样完成。CSV 已保存到 {0}。' -f $OutCsv) -ForegroundColor Cyan

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBP66uEQVgtLCk+
# IB2skGF9NUNDNcq2N2NNFPK3l7NRvaCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCC0oaOoeJJFFH3OPlifgC7O
# QL0dhYGgWck7Yw0a1XHO8zANBgkqhkiG9w0BAQEFAASCAYCA4Ihte381zO1TLVum
# L80zLr4TVp1bVn0ybvQS+/Z0jcCrLZizkDTpGPu8PbfpPeW0MQntZYIkREeodEWE
# i6d0+N1mBFPeMJsBCuhK9PdSxRjHIQpQd5EaMN2LsrBgVKl3L6M23x7d6//bYNql
# yXl92PN14uBaRu2EwOczhrYrQJEdum6HJufqsL02snsyGZjbzFLK6rHzC+wgUDgW
# 06PrJk49EAnbSeJANRlbAGrG5pcnq6emlvQWZ+5rl1t02UVvVSyunpLmVUb/cdT0
# QRM+SDbpaJ5BcexCfSvrwPeLH5WFb0dhC1sqslNtQXyIU/8cPigyeSAkPiBc9p2q
# b5TZAhRr3JUB8/Um5Kpcm01G20wfm4msNY4r9o/cMPtJ/ObsXHG3vz5VkDdl05MB
# GKPp1tguzxriKsaapccVamzZgpI9/XR36K59cybTd6Z+zOSNxEcSttgMivx7/1n4
# llZ8ByNJ6BLopbI2hnAyYdtzk+mkC0zFkGGPIvj28sYDK88=
# SIG # End signature block
