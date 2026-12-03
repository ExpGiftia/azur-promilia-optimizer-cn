param([string]$Current,[ValidateSet('cn','en')]$Package,[int]$Manual,[int]$Ui,[string]$TargetVersion,[string]$Destination)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$ProgressPreference='SilentlyContinue'
Add-Type -AssemblyName System.IO.Compression.FileSystem,System.Security
function VersionKey([string]$v){
    if($v -cnotmatch '^v?(\d{1,7})\.(\d{1,7})\.(\d{1,7})(?:-(alpha|beta|rc)\.(\d{1,7}))?$'){throw 'version'}
    $rank=@{'alpha'=1;'beta'=2;'rc'=3;'stable'=4}
    $kind=if($Matches[4]){$Matches[4]}else{'stable'}
    '{0:D7}.{1:D7}.{2:D7}.{3}.{4:D7}' -f [int]$Matches[1],[int]$Matches[2],[int]$Matches[3],$rank[$kind],[int]$Matches[5]
}
function Latest([string]$cdk){
    $uri="https://mirrorchyan.com/api/resources/azur-promilia-optimizer-$Package/latest?os=win&arch=x64&channel=$channel"
    if($cdk){$uri+='&cdk='+[Uri]::EscapeDataString($cdk)}
    $reply=Invoke-RestMethod -Uri $uri -TimeoutSec 12 -MaximumRedirection 0
    if($reply.code -ne 0 -or !$reply.data.version_name -or $reply.data.channel -ne $channel -or
       $reply.data.os -notin 'win','windows' -or $reply.data.arch -notin 'x64','amd64'){throw 'metadata'}
    return $reply.data
}
function VerifyPackage($folder){
    $list=Join-Path $folder 'SHA256SUMS.txt'
    $cms=[Security.Cryptography.Pkcs.SignedCms]::new([Security.Cryptography.Pkcs.ContentInfo]::new([IO.File]::ReadAllBytes($list)),$true)
    $cms.Decode([IO.File]::ReadAllBytes("$list.p7s"))
    $cms.CheckSignature($true)
    if($cms.SignerInfos.Count -ne 1 -or $cms.SignerInfos[0].Certificate.Thumbprint -ne '5363DEB7FEFA6A34F4354A020887521F16FCDF34'){throw 'publisher'}
    $actual=@{}
    foreach($f in Get-ChildItem -LiteralPath $folder -File -Force -Recurse){
        $relative=$f.FullName.Substring($folder.Length+1).Replace('\','/')
        if($relative -notin 'SHA256SUMS.txt','SHA256SUMS.txt.p7s'){$actual[$relative]=$f.FullName}
    }
    if(!$actual.ContainsKey('Optimizer.exe')){throw 'executable'}
    foreach($line in [IO.File]::ReadAllLines($list)){
        if($line -notmatch '^([a-f0-9]{64})  (.+)$'){throw 'manifest'}
        $name=$Matches[2].Replace('\','/');$hash=$Matches[1]
        if(!$actual.ContainsKey($name) -or (Get-FileHash -LiteralPath $actual[$name]).Hash -ne $hash){throw 'checksum'}
        $actual.Remove($name)
    }
    if($actual.Count){throw 'extra files'}
}
function InstallFull($data,$parent){
    if(($data.update_type -and $data.update_type -ne 'full') -or $data.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or ([uri]$data.url).Scheme -ne 'https'){throw 'full package'}
    $null=VersionKey $data.version_name
    $dest=Join-Path $parent ("AzurPromilia-$Package-"+$data.version_name)
    if(Test-Path -LiteralPath $dest){throw 'destination exists'}
    $tmp=Join-Path $parent ('.azur-update-'+[guid]::NewGuid().ToString('N'))
    $zip="$tmp.zip"
    try{
        Invoke-WebRequest -UseBasicParsing -Uri $data.url -OutFile $zip -TimeoutSec 180
        if((Get-FileHash -LiteralPath $zip).Hash -ne $data.sha256){throw 'download digest'}
        $archive=[IO.Compression.ZipFile]::OpenRead($zip)
        try{
            [long]$total = 0
            foreach($e in $archive.Entries){
                $total += $e.Length
                if($total -gt 2GB -or $archive.Entries.Count -gt 10000){throw 'archive size'}
                $parts=$e.FullName.TrimEnd('/','\') -split '[/\\]'
                $badParts=@($parts | Where-Object {$_ -in '.','..','' -or $_ -match '[:*?"<>|]|[. ]$|^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)'})
                if($badParts.Count -or ($e.ExternalAttributes -band 1024) -or (($e.ExternalAttributes -shr 16 -band 61440) -eq 40960)){throw 'archive entry'}
            }
        }finally{$archive.Dispose()}
        [IO.Compression.ZipFile]::ExtractToDirectory($zip,$tmp)
        VerifyPackage $tmp
        [IO.Directory]::Move($tmp,$dest)
        Start-Process explorer.exe -ArgumentList ('"{0}"' -f $dest)
    }finally{
        if([IO.File]::Exists($zip)){[IO.File]::Delete($zip)}
        if([IO.Directory]::Exists($tmp)){
            $created=[IO.DirectoryInfo]::new($tmp)
            if($created.Parent.FullName.TrimEnd('\') -eq [IO.Path]::GetFullPath($parent).TrimEnd('\')){
                $created.Delete($true)
            }
        }
    }
}
function ReadDownloadKey {
    $bytes = Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\ExpGiftia\AzurPromiliaOptimizer\CN' -Name MirrorCDK -ErrorAction SilentlyContinue
    if (!$bytes) { return '' }
    $plain = [Security.Cryptography.ProtectedData]::Unprotect($bytes,$null,[Security.Cryptography.DataProtectionScope]::CurrentUser)
    try { return [Text.Encoding]::Unicode.GetString($plain).Trim() }
    finally { [Array]::Clear($plain,0,$plain.Length) }
}
function RunUpdate {
    $channel=if($Current -match '-(beta|rc)\.'){'beta'}elseif($Current -match '-alpha\.'){'alpha'}else{'stable'}
    $data=Latest ''
    if([string]::CompareOrdinal((VersionKey $data.version_name),(VersionKey $Current)) -le 0){
        if($TargetVersion){throw 'offer changed'}
        if($Manual){return 3}
        return 0
    }
    if (!$TargetVersion) {
        $notes=[string]$data.release_note
        $summary=$data.version_name + [char]10 + $notes.Substring(0,[Math]::Min(1600,$notes.Length))
        [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'offer.txt'),$summary,[Text.UnicodeEncoding]::new($false,$false))
        return 5
    }
    if ($data.version_name -cne $TargetVersion -or !$Destination) {throw 'offer changed'}
    $cdk=ReadDownloadKey
    if(!$cdk){return 4}
    $download=Latest $cdk
    if(!$download.url -or $download.version_name -cne $TargetVersion){throw 'download unavailable'}
    InstallFull $download ([IO.Path]::GetFullPath($Destination))
    return 0
}
if($MyInvocation.InvocationName -ne '.'){
    try {exit (RunUpdate)} catch {exit 1}
}

# SIG # Begin signature block
# MIId0wYJKoZIhvcNAQcCoIIdxDCCHcACAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCHrF6mJtAsbV9t
# 9e/GeV3kfr4HYr+r4zyZBWb4tbFYNqCCF4AwggRCMIICqqADAgECAhAkrpYa0MrH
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
# hvcNAQkEMSIEIBu1UBVn4g6nkq+sr8GmG/tj7Nasp9zZCiPIKqmKggFWMA0GCSqG
# SIb3DQEBAQUABIIBgF8cD8cDR8cYs41rgCwx/XDuqE0lW8yvMWYl8tgpGou7E5bF
# 720hGOtIIi9M2IAPWOvgKH8e4/l+9kVf3cddr1sZ/9U0Iw5EvvM+E8IBbhL9oIkF
# OzaboAY6zBJUKEgT2U/o2VDBs20l6Acuz3Y+QbgcClRN9/IYmPN7VqDUrEmSChD3
# 8S9hBZwp/uw/cyt1OH9SJnCZ/S9WTBq9Yt4snljCjRRgRwV3hlS7A5RrFsf2lpS0
# eVY1JRk1j17+0eCS/PE7THK8aDjpL/NlskrO4NvEYFG8abPRdIhWQp9f2NliiAVT
# VQzFYHdvqP0gaD9rDB5+aDRkEClv/2ZcLdj+m2F/q33Kr1ee56u/HYiibrStR21R
# hrNJBStevGtckF1p2fTjF3TsntHFkc/G9tPZZf8+I/aA+GEQF1CDiMaPclSagW+l
# sNck3d9k2aamy+cQ/J0K0/tLJW93y/P1jyPGL/X03gz7BkoefqVAAbORhubABNQb
# 8dgBjvaCtrPLb/ajzaGCAyYwggMiBgkqhkiG9w0BCQYxggMTMIIDDwIBATB9MGkx
# CzAJBgNVBAYTAlVTMRcwFQYDVQQKEw5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4
# RGlnaUNlcnQgVHJ1c3RlZCBHNCBUaW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYg
# MjAyNSBDQTECEAhP3DNPfkVO28MPj/mSGDUwDQYJYIZIAWUDBAIBBQCgaTAYBgkq
# hkiG9w0BCQMxCwYJKoZIhvcNAQcBMBwGCSqGSIb3DQEJBTEPFw0yNjEyMDMxNTQw
# NDRaMC8GCSqGSIb3DQEJBDEiBCC9ikbdtw9jsWfLOhUGoVXp37EoVmKPB0e00i4V
# BB3y8jANBgkqhkiG9w0BAQEFAASCAgCrD0P1bNKQ0CIQVzht172QrE559nrLY0+x
# N7o5i6laLN+gn5sycxhk70AMFd3lN9H3r6+BzfrLdOWnUwl+IvaHS8PLi3NztPsW
# fAQ0xVVR/O6mWiLN+Wg7s7dX55tLcwcn7/rN5qwNw+r6MdBsJJa8REuPhxkxYs+3
# N23bGYelMcdR9GbiMT4Cczzgw1KcgzzqR+JumP+PVbTl3kSJqY8Z0cz08bjgxK9f
# M4CLFiWr32hne84VPeRrdpt22O+tzB1qjHjb1f5+ezZuyeYZcYUUP5qkJs8ycbM0
# v7OT05LrnijHyG89CWh1iUSyqHNFYkukVshblgxtgnlrcdNu+0h9GHA362kn1S9m
# Lzoq0nP93Zdqxau2FGLaI9/CeI47jY9yJRVBaPfLW7pc8oX3KtwShxqKz5TbFOO7
# AQiE7f8VJ2LrBInlCOgg/nuTGVzOh7A246w/i5JbyFciVbkIf+CQ1A3EcBrOVYTd
# eXl9TxL3OKwi9XY1VwHb1tuy34sKRXNjm0r0MXl/Ep2rpXlkEFc0xSxdHmDyygzQ
# vx89tDP5OLMponRnuR2QN2HrllZUOM/iW/eCV9CephmoZJMgRccKi7CYoO0OpVn3
# q17SlWsxGnrxtSkhY+qC5ykZxu9viXlCkfq5xi7TNl4vqI4ClJp1BDQ2qw9/Ngze
# g9fZvH1WQg==
# SIG # End signature block
