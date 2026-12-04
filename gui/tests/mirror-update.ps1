param(
    [Parameter(Mandatory)][string]$Archive,
    [Parameter(Mandatory)][string]$PreviousArchive,
    [ValidateSet('cn','en')][string]$Edition = 'cn'
)
$ErrorActionPreference = 'Stop'
$source = (Resolve-Path -LiteralPath $Archive).Path
. (Join-Path $PSScriptRoot '../native/MirrorUpdate.ps1')
$Package = $Edition

# Supply an actual signed release ZIP without a CDN credential or an Explorer window.
function Invoke-WebRequest {
    param([switch]$UseBasicParsing, $Uri, $OutFile, $TimeoutSec, $MaximumRedirection)
    if (!$OutFile) {
        $offer=@{version_name=$offerVersion;channel='stable';os='win';arch='x64';release_note=$example}
        if($Uri -match '[?&]cdk=') {
            if(!$Uri.EndsWith('&cdk='+$fixtureKey)){throw 'Incorrect test credential'}
            $offer.url='https://example.invalid/test'; $offer.sha256=$fixtureZipHash; $offer.update_type='full'
        }
        $json=@{code=0;data=$offer} | ConvertTo-Json -Depth 3 -Compress
        return [pscustomobject]@{RawContentStream=[IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($json))}
    }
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
    $channel='stable'
    $offerVersion='v2.2.2'
    $example="## 更新内容" + [char]10 + '> **日本語／繁體中文** [说明](https://example.invalid/release)'
    $latest=Latest ''
    if ($latest.release_note -cne $example -or (Format-OfferNotes $example) -cne
        ('更新内容'+[Environment]::NewLine+'日本語／繁體中文 说明')) { throw 'Incorrect UTF-8 or plain-text offer' }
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
    $install=[IO.Directory]::CreateDirectory((Join-Path $testDir.FullName 'test installation')).FullName
    [IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path -LiteralPath $PreviousArchive).Path,$install)
    $targetExe=Join-Path $install 'Optimizer.exe'
    $oldHash=(Get-FileHash -LiteralPath $targetExe).Hash
    $newPath=Join-Path $testDir.FullName 'reference'
    [IO.Compression.ZipFile]::ExtractToDirectory($source,$newPath)
    $data.version_name=[Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $newPath 'Optimizer.exe')).ProductVersion
    $newHash=(Get-FileHash -LiteralPath (Join-Path $newPath 'Optimizer.exe')).Hash
    $userFile=Join-Path $install 'private-test.log'
    [IO.File]::WriteAllText($userFile,'user log')
    $unchanged=Join-Path $install 'LICENSE'
    $date=([datetime]'2001-01-01T00:00:00Z').ToUniversalTime()
    [IO.File]::SetLastWriteTimeUtc($unchanged,$date)
    $readme=Join-Path $install 'README.md'
    $original=[IO.File]::ReadAllBytes($readme)
    [IO.File]::AppendAllText($readme,'local edit')
    ExpectFailure { InstallFull $data $install } 'local conflict'
    if (![IO.File]::ReadAllText($readme).EndsWith('local edit')) { throw 'lost local edit' }
    [IO.File]::WriteAllBytes($readme,$original)
    $installedFiles=ReadManifest $install
    $replace=(Get-Item Function:InstallFile).ScriptBlock
    $script:calls=0
    function InstallFile($source,$target) {
        $script:calls++
        if($script:calls -eq 3) { throw 'simulated interruption' }
        & $replace $source $target
    }
    ExpectFailure { InstallFull $data $install } 'simulated interruption'
    foreach($name in $installedFiles.Keys) { if((FileDigest (Join-Path $install $name)) -ne $installedFiles[$name]) {throw "failed rollback: $name"} }
    Set-Item Function:InstallFile $replace
    $lock=PackageLock $install
    try { ExpectFailure { InstallFull $data $install } 'update busy' } finally { $lock.Dispose() }
    $digest=$data.sha256
    $data.sha256='0'*64
    ExpectFailure { InstallFull $data $install } 'download digest'
    $data.sha256=$digest
    $Current=[Diagnostics.FileVersionInfo]::GetVersionInfo($targetExe).ProductVersion
    $offerVersion=$TargetVersion='v'+$data.version_name.TrimStart('v')
    $InstallRoot=$Destination=$install
    $fixtureZipHash=$digest
    $fixtureKey='fixture-key-for-update-tests'
    $encrypted=[Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::Unicode.GetBytes($fixtureKey),
        $null,[Security.Cryptography.DataProtectionScope]::CurrentUser)
    $beforeKey=[Convert]::ToBase64String($encrypted)
    function Get-ItemPropertyValue($LiteralPath,$Name,$ErrorAction) {
        if($LiteralPath -ne 'HKCU:\Software\ExpGiftia\AzurPromiliaOptimizer\CN' -or $Name -ne 'MirrorCDK'){throw 'Wrong settings location'}
        return ,$encrypted
    }
    if ((RunUpdate) -ne 0 -or (ReadDownloadKey) -cne $fixtureKey -or
        [Convert]::ToBase64String($encrypted) -cne $beforeKey) {throw 'CDK retention or installation failed'}
    if ((RunUpdate) -ne 3) {throw 'Already updated installation was offered again'}
    foreach($name in (ReadManifest $newPath).Keys) {
        if((FileDigest (Join-Path $install $name)) -ne (FileDigest (Join-Path $newPath $name))) {throw "wrong installed file: $name"}
    }
    if((Get-FileHash -LiteralPath $targetExe).Hash -ne $newHash -or $oldHash -eq $newHash -or
       [IO.File]::ReadAllText($userFile) -ne 'user log' -or [IO.File]::GetLastWriteTimeUtc($unchanged) -ne $date) {throw 'incorrect differential update'}
    ExpectFailure { InstallFull $data $install } 'already installed'
    if(@(Get-ChildItem -LiteralPath $install -Force -Filter '.azur-*').Count) {throw 'unexpected staging files'}
    [IO.File]::AppendAllText((Join-Path $newPath 'README.md'),'test')
    ExpectFailure { VerifyPackage $newPath } 'checksum'
    "PASS $Package in-place upgrade, unchanged timestamps, user files, atomic rollback, lock, damaged package and repeat install"
} finally {
    if ($testDir.Parent.FullName.TrimEnd('\') -eq $parent.TrimEnd('\') -and $testDir.Name -eq $name) {
        $testDir.Delete($true)
    }
}

# SIG # Begin signature block
# MIId0wYJKoZIhvcNAQcCoIIdxDCCHcACAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDoVWBglZINN+Bd
# Z3XmJvWx/1066yk8Lz8gBpi1tICr46CCF4AwggRCMIICqqADAgECAhAkrpYa0MrH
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
# MwhWJMCeOup41EXo1TV7eDCCBY0wggR1oAMCAQICEA6bGI750C3n79tQ4ghAGFow
# DQYJKoZIhvcNAQEMBQAwZTELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lDZXJ0
# IEluYzEZMBcGA1UECxMQd3d3LmRpZ2ljZXJ0LmNvbTEkMCIGA1UEAxMbRGlnaUNl
# cnQgQXNzdXJlZCBJRCBSb290IENBMB4XDTIyMDgwMTAwMDAwMFoXDTMxMTEwOTIz
# NTk1OVowYjELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lDZXJ0IEluYzEZMBcG
# A1UECxMQd3d3LmRpZ2ljZXJ0LmNvbTEhMB8GA1UEAxMYRGlnaUNlcnQgVHJ1c3Rl
# ZCBSb290IEc0MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAv+aQc2je
# u+RdSjwwIjBpM+zCpyUuySE98orYWcLhKac9WKt2ms2uexuEDcQwH/MbpDgW61bG
# l20dq7J58soR0uRf1gU8Ug9SH8aeFaV+vp+pVxZZVXKvaJNwwrK6dZlqczKU0RBE
# EC7fgvMHhOZ0O21x4i0MG+4g1ckgHWMpLc7sXk7Ik/ghYZs06wXGXuxbGrzryc/N
# rDRAX7F6Zu53yEioZldXn1RYjgwrt0+nMNlW7sp7XeOtyU9e5TXnMcvak17cjo+A
# 2raRmECQecN4x7axxLVqGDgDEI3Y1DekLgV9iPWCPhCRcKtVgkEy19sEcypukQF8
# IUzUvK4bA3VdeGbZOjFEmjNAvwjXWkmkwuapoGfdpCe8oU85tRFYF/ckXEaPZPfB
# aYh2mHY9WV1CdoeJl2l6SPDgohIbZpp0yt5LHucOY67m1O+SkjqePdwA5EUlibaa
# RBkrfsCUtNJhbesz2cXfSwQAzH0clcOP9yGyshG3u3/y1YxwLEFgqrFjGESVGnZi
# fvaAsPvoZKYz0YkH4b235kOkGLimdwHhD5QMIR2yVCkliWzlDlJRR3S+Jqy2QXXe
# eqxfjT/JvNNBERJb5RBQ6zHFynIWIgnffEx1P2PsIV/EIFFrb7GrhotPwtZFX50g
# /KEexcCPorF+CiaZ9eRpL5gdLfXZqbId5RsCAwEAAaOCATowggE2MA8GA1UdEwEB
# /wQFMAMBAf8wHQYDVR0OBBYEFOzX44LScV1kTN8uZz/nupiuHA9PMB8GA1UdIwQY
# MBaAFEXroq/0ksuCMS1Ri6enIZ3zbcgPMA4GA1UdDwEB/wQEAwIBhjB5BggrBgEF
# BQcBAQRtMGswJAYIKwYBBQUHMAGGGGh0dHA6Ly9vY3NwLmRpZ2ljZXJ0LmNvbTBD
# BggrBgEFBQcwAoY3aHR0cDovL2NhY2VydHMuZGlnaWNlcnQuY29tL0RpZ2lDZXJ0
# QXNzdXJlZElEUm9vdENBLmNydDBFBgNVHR8EPjA8MDqgOKA2hjRodHRwOi8vY3Js
# My5kaWdpY2VydC5jb20vRGlnaUNlcnRBc3N1cmVkSURSb290Q0EuY3JsMBEGA1Ud
# IAQKMAgwBgYEVR0gADANBgkqhkiG9w0BAQwFAAOCAQEAcKC/Q1xV5zhfoKN0Gz22
# Ftf3v1cHvZqsoYcs7IVeqRq7IviHGmlUIu2kiHdtvRoU9BNKei8ttzjv9P+Aufih
# 9/Jy3iS8UgPITtAq3votVs/59PesMHqai7Je1M/RQ0SbQyHrlnKhSLSZy51PpwYD
# E3cnRNTnf+hZqPC/Lwum6fI0POz3A8eHqNJMQBk1RmppVLC4oVaO7KTVPeix3P0c
# 2PR3WlxUjG/voVA9/HYJaISfb8rbII01YBwCA8sgsKxYoA5AY8WYIsGyWfVVa88n
# q2x2zm8jLfR+cWojayL/ErhULSd+2DrZ8LaHlv1b0VysGMNNn3O3AamfV6peKOK5
# lDCCBrQwggScoAMCAQICEA3HrFcF/yGZLkBDIgw6SYYwDQYJKoZIhvcNAQELBQAw
# YjELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lDZXJ0IEluYzEZMBcGA1UECxMQ
# d3d3LmRpZ2ljZXJ0LmNvbTEhMB8GA1UEAxMYRGlnaUNlcnQgVHJ1c3RlZCBSb290
# IEc0MB4XDTI1MDUwNzAwMDAwMFoXDTM4MDExNDIzNTk1OVowaTELMAkGA1UEBhMC
# VVMxFzAVBgNVBAoTDkRpZ2lDZXJ0LCBJbmMuMUEwPwYDVQQDEzhEaWdpQ2VydCBU
# cnVzdGVkIEc0IFRpbWVTdGFtcGluZyBSU0E0MDk2IFNIQTI1NiAyMDI1IENBMTCC
# AiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBALR4MdMKmEFyvjxGwBysdduj
# Rmh0tFEXnU2tjQ2UtZmWgyxU7UNqEY81FzJsQqr5G7A6c+Gh/qm8Xi4aPCOo2N8S
# 9SLrC6Kbltqn7SWCWgzbNfiR+2fkHUiljNOqnIVD/gG3SYDEAd4dg2dDGpeZGKe+
# 42DFUF0mR/vtLa4+gKPsYfwEu7EEbkC9+0F2w4QJLVSTEG8yAR2CQWIM1iI5PHg6
# 2IVwxKSpO0XaF9DPfNBKS7Zazch8NF5vp7eaZ2CVNxpqumzTCNSOxm+SAWSuIr21
# Qomb+zzQWKhxKTVVgtmUPAW35xUUFREmDrMxSNlr/NsJyUXzdtFUUt4aS4CEeIY8
# y9IaaGBpPNXKFifinT7zL2gdFpBP9qh8SdLnEut/GcalNeJQ55IuwnKCgs+nrpuQ
# NfVmUB5KlCX3ZA4x5HHKS+rqBvKWxdCyQEEGcbLe1b8Aw4wJkhU1JrPsFfxW1gao
# u30yZ46t4Y9F20HHfIY4/6vHespYMQmUiote8ladjS/nJ0+k6MvqzfpzPDOy5y6g
# qztiT96Fv/9bH7mQyogxG9QEPHrPV6/7umw052AkyiLA6tQbZl1KhBtTasySkuJD
# psZGKdlsjg4u70EwgWbVRSX1Wd4+zoFpp4Ra+MlKM2baoD6x0VR4RjSpWM8o5a6D
# 8bpfm4CLKczsG7ZrIGNTAgMBAAGjggFdMIIBWTASBgNVHRMBAf8ECDAGAQH/AgEA
# MB0GA1UdDgQWBBTvb1NK6eQGfHrK4pBW9i/USezLTjAfBgNVHSMEGDAWgBTs1+OC
# 0nFdZEzfLmc/57qYrhwPTzAOBgNVHQ8BAf8EBAMCAYYwEwYDVR0lBAwwCgYIKwYB
# BQUHAwgwdwYIKwYBBQUHAQEEazBpMCQGCCsGAQUFBzABhhhodHRwOi8vb2NzcC5k
# aWdpY2VydC5jb20wQQYIKwYBBQUHMAKGNWh0dHA6Ly9jYWNlcnRzLmRpZ2ljZXJ0
# LmNvbS9EaWdpQ2VydFRydXN0ZWRSb290RzQuY3J0MEMGA1UdHwQ8MDowOKA2oDSG
# Mmh0dHA6Ly9jcmwzLmRpZ2ljZXJ0LmNvbS9EaWdpQ2VydFRydXN0ZWRSb290RzQu
# Y3JsMCAGA1UdIAQZMBcwCAYGZ4EMAQQCMAsGCWCGSAGG/WwHATANBgkqhkiG9w0B
# AQsFAAOCAgEAF877FoAc/gc9EXZxML2+C8i1NKZ/zdCHxYgaMH9Pw5tcBnPw6O6F
# TGNpoV2V4wzSUGvI9NAzaoQk97frPBtIj+ZLzdp+yXdhOP4hCFATuNT+ReOPK0mC
# efSG+tXqGpYZ3essBS3q8nL2UwM+NMvEuBd/2vmdYxDCvwzJv2sRUoKEfJ+nN57m
# QfQXwcAEGCvRR2qKtntujB71WPYAgwPyWLKu6RnaID/B0ba2H3LUiwDRAXx1Neq9
# ydOal95CHfmTnM4I+ZI2rVQfjXQA1WSjjf4J2a7jLzWGNqNX+DF0SQzHU0pTi4dB
# wp9nEC8EAqoxW6q17r0z0noDjs6+BFo+z7bKSBwZXTRNivYuve3L2oiKNqetRHdq
# fMTCW/NmKLJ9M+MtucVGyOxiDf06VXxyKkOirv6o02OoXN4bFzK0vlNMsvhlqgF2
# puE6FndlENSmE+9JGYxOGLS/D284NHNboDGcmWXfwXRy4kbu4QFhOm0xJuF2EZAO
# k5eCkhSxZON3rGlHqhpB/8MluDezooIs8CVnrpHMiD2wL40mm53+/j7tFaxYKIqL
# 0Q4ssd8xHZnIn/7GELH3IdvG2XlM9q7WP/UwgOkw/HQtyRN62JK4S1C8uw3PdBun
# vAZapsiI5YKdvlarEvf8EA+8hcpSM9LHJmyrxaFtoza2zNaQ9k+5t1wwggbtMIIE
# 1aADAgECAhAIT9wzT35FTtvDD4/5khg1MA0GCSqGSIb3DQEBCwUAMGkxCzAJBgNV
# BAYTAlVTMRcwFQYDVQQKEw5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4RGlnaUNl
# cnQgVHJ1c3RlZCBHNCBUaW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYgMjAyNSBD
# QTEwHhcNMjYwODA1MDAwMDAwWhcNMzcxMTA0MjM1OTU5WjBjMQswCQYDVQQGEwJV
# UzEXMBUGA1UEChMORGlnaUNlcnQsIEluYy4xOzA5BgNVBAMTMkRpZ2lDZXJ0IFNI
# QTI1NiBSU0E0MDk2IFRpbWVzdGFtcCBSZXNwb25kZXIgMjAyNiAxMIICIjANBgkq
# hkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAtnum8sn+zUr41JtMZbP9OMYw+HwJDpG5
# xkIu/lqcfNYmMX81YmsUiHLbh9ykpeWBGKTLhYBrAN9Tdg/QEzG32XcObmgIblnr
# 0CoQ3WSAeDZ6nH6X6VkFyYkJw3QBJREwvm4UhLzSxmwPA7cFKRTEOMsmEEj6qJk/
# dqLEAL+oQYuOwE2UuiX1Vnul8YReIyWd4kgLn9gq6LNXM0UplkR6jL/QHxmb6fMo
# GBJYbnaUI7XD6cKDpekK2SVMld4iDbzeHDtOaaxldH5IxuNusQ69nd8/ZXEiB5Hb
# xj3RlK13cX1W4DlFXKdv/CEhM8Cj1vvlmvhNroyPdRGbbpBlgyf8Wdu5N6ByhFwU
# Rn0U6ozlPoxN22v+fviUhP+6DR547OZnpBMWDfei1f5sVGwiiW/KQTWOK97g+4RJ
# pPzPNV4VYMAwO2jM2Aty2QYPVmOQTJm0msuXnJrSbl2gf9JylpkJlWXqk1Q4LJsx
# z+TELoQCZIljbgvTJgoPU2R12ydv8i1UqL/adelA0y7U9Pmmtbze9Xx3rtajC5Sz
# Qd1jgfwAwsa90v9YcSPdmeoyoBBA/27cCL237l5DTYYPDLQ4ON3OLTGWnvRb6jDr
# f/T75gMRfUzSLCBQfBusm9+mSWRlC/Df6S/e9Q8i13CuhzOT2Jx+V/nlbXM4QoBw
# lUAhelwwJT0CAwEAAaOCAZUwggGRMAwGA1UdEwEB/wQCMAAwHQYDVR0OBBYEFBTJ
# Y4owLtRK+26U8+bjQH717M3iMB8GA1UdIwQYMBaAFO9vU0rp5AZ8esrikFb2L9RJ
# 7MtOMA4GA1UdDwEB/wQEAwIHgDAWBgNVHSUBAf8EDDAKBggrBgEFBQcDCDCBlQYI
# KwYBBQUHAQEEgYgwgYUwJAYIKwYBBQUHMAGGGGh0dHA6Ly9vY3NwLmRpZ2ljZXJ0
# LmNvbTBdBggrBgEFBQcwAoZRaHR0cDovL2NhY2VydHMuZGlnaWNlcnQuY29tL0Rp
# Z2lDZXJ0VHJ1c3RlZEc0VGltZVN0YW1waW5nUlNBNDA5NlNIQTI1NjIwMjVDQTEu
# Y3J0MF8GA1UdHwRYMFYwVKBSoFCGTmh0dHA6Ly9jcmwzLmRpZ2ljZXJ0LmNvbS9E
# aWdpQ2VydFRydXN0ZWRHNFRpbWVTdGFtcGluZ1JTQTQwOTZTSEEyNTYyMDI1Q0Ex
# LmNybDAgBgNVHSAEGTAXMAgGBmeBDAEEAjALBglghkgBhv1sBwEwDQYJKoZIhvcN
# AQELBQADggIBAI3FOmEenVIK35msCYB+fShAsWvSYvLBItoNdAgQ2jIqrGsVsluX
# MJU/+mRebBc52s6lbKAvOVPXaizmKkMLLflEEKDZQx4CkS2t8aHPjkXha3hYZ010
# htFa3dhNgmalH5vuWvh3tTCf4frTS7gPtGc4Z/xaPhQ2AB1mR8eEe/WbH0RWHvVI
# l6VwQ3+g5FKNfN2N/DWJkf13w2H+2GfqEfbd35Ww8CvoYBjLNIDTadcPWdgsjsiO
# aK/7EsKJgLjUNIVgvcaFOLLQ/GlrA+0ZHJoFUbOr5SJN8zykPspXIXlpDJY/gqFU
# ZRROeab9GVgmhbdOJcD/63RhxPahFUGbckRONqMe6DYAv6/mOG0pWd3cPStsdcS7
# buj5DyniwRY8yooMH6ptx5vpP/pZzBPBeZD2U4IsthyxB5Jaa8qrOkB5z160TXiM
# 5ADMspZ0TfD9MJoq0tFpFPssKRFhWeEDYPvcUuN7U7lvcdHl4ezQ3NT/7Ffs1sR1
# yh/LRbdZ3B3Vc6q2WmD8mDC0p9kzl2o73iVtS946IkEj7FkRsZGww1teYxERROC7
# 45xrtjvcw9ZyyUjHZWGRIpJeMNsPquCDf0fkyHtB+J4AiNZqCQk23rxh+KbpyMTN
# VKItJ5l92Svl20U9NbqMBOVYl1h54NEYLJq1/xHWFKPNK903zJZA9P2DMYIFqTCC
# BaUCAQEwTTA5MTcwNQYDVQQDDC5FeHBHaWZ0aWEgQXp1ciBQcm9taWxpYSBPcHRp
# bWl6ZXIgQ29kZSBTaWduaW5nAhAkrpYa0MrHuEf6P6t3S1+IMA0GCWCGSAFlAwQC
# AQUAoIGEMBgGCisGAQQBgjcCAQwxCjAIoAKAAKECgAAwGQYJKoZIhvcNAQkDMQwG
# CisGAQQBgjcCAQQwHAYKKwYBBAGCNwIBCzEOMAwGCisGAQQBgjcCARUwLwYJKoZI
# hvcNAQkEMSIEIAeXi4+jCBWSImZYDlh3GnsxeKajoSdVUx9zcFF25fIhMA0GCSqG
# SIb3DQEBAQUABIIBgBF11zLjfJJN+f9qYGuaIBzCuOBaKiEBGDbTBp1Cx+QEikm8
# B7hIt/XvBVDsAj74m9NSwBLgfZ0OB8CxCQqMApeVqe/45vnYzr+l0mRI4CnmODUz
# ilssNtCpUSLkuxPvqHEmjyje73A8YFmTk91+q2h8nX6uuyqDimH7Otu7BFgeSjRn
# h2iWHuvrTWEp6oi7aBvxGZ2AYvpfV1w5q7cj7cxpG9clCgD95+mClPtLHL4APKS7
# C0ktY4tCAyVBkNvC4V58zxjRByJWa2aJe/gCWc2ELuf6BcQ1fv0YE3Sks/EgXHt3
# TKYcwsfbreHxYzkRXexrnZ0E8ziDsZ0YWIVUwhjIgvm6RfGNK13LFimzHcfFbbad
# Cugl5BwgBpq6D3VCPXIzchsqAxL+zSAsMeEraNeHFssNP3lZe49+ampwVk95GpKh
# kIhnRsId3rBb7niIbod5DITSB+x1PeO3Z0u8DwLPlcyRxDNx/j4UtVayGCOMUA5T
# 0X1wMFV9dx7lrJGpUqGCAyYwggMiBgkqhkiG9w0BCQYxggMTMIIDDwIBATB9MGkx
# CzAJBgNVBAYTAlVTMRcwFQYDVQQKEw5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4
# RGlnaUNlcnQgVHJ1c3RlZCBHNCBUaW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYg
# MjAyNSBDQTECEAhP3DNPfkVO28MPj/mSGDUwDQYJYIZIAWUDBAIBBQCgaTAYBgkq
# hkiG9w0BCQMxCwYJKoZIhvcNAQcBMBwGCSqGSIb3DQEJBTEPFw0yNjEyMDQwNzQ3
# MjBaMC8GCSqGSIb3DQEJBDEiBCAhavJGnP4+d83eO0XW9465yUCCIr5y82LH9zAL
# yAS+KTANBgkqhkiG9w0BAQEFAASCAgAHPlRvNjB19mlR30Glj7wGLKmrMAKsMb4N
# SFELKZ0h9l2uinUpdloGZS66RsP50k7BPm7aC7ZBjJUY7WXAPKUWXx8R9c5YSY8u
# zHVj8Wi7kVksA23fi0ZdYQbR8pC5cD2wHcm0JzJvi1LKjGdLR7MfLRGKgmJeZ2q9
# vm+XyMduzGJ+k4+/B8H/j3qfggRUyYKy3etYKj2p1SKDlIClJMgbv3TkIJ04CWeu
# 9bpXKk0N2uehGK/B9Jl90MsjPczmSbK+SnsMCQeLDy3rsr2jfPR+yRW0LtivgkrQ
# FalzlGpBNf/jSMSiFlMabnCIgrhV4F5Mmfncu19tiZ9kgidfFPSBl9FzIfVtkvPD
# R1ZMijFHpWHMylNasbYiN26Q18dlOpMkZVIroZ4vMqec0Vg8MDTku49CcbeI1EAp
# od2KL074gKcuTsXoxum8+ECByYtItA6MpoSK0LWxMPVyGnfBfcKPHrAhM14WJbwj
# tHmbbyun3euMIu2rUl9Qy9dlwlwWYPTskM/fSuqSrHCBTqixo0ngToxF5Zfz8AFW
# UiwguEqnacGooaDTmLn222JgNYCfAkNuQxq6sfMrosjkRRxAc4XuK2udkfa0m+Aj
# OGUomscuv61rmchj+NsgcJd6T16xXfGMqjy36QQ/JuFem/2gVMcCn4Ve9TT0eXaL
# +2BEsn5CBw==
# SIG # End signature block
