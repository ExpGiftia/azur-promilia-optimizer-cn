# Windows PowerShell 5.1. All cache files and registry values are private fixtures.
[CmdletBinding()]
param([string]$Module)
if (!$Module) { $Module=Join-Path $PSScriptRoot '..\..\tools\lib\Azur-Tools.psm1' }
$Module=(Resolve-Path -LiteralPath $Module).Path
$passed=$false
$ErrorActionPreference = 'Stop'
Import-Module $Module -Force -DisableNameChecking
$dir = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ('optimizer-test-'+[guid]::NewGuid().ToString('N')))).FullName
$oldTemp = $env:TEMP
$reg = 'Software\AzurOptimizer-Test-'+[guid]::NewGuid().ToString('N')
$ledger = $null
function Check($Test,$Name) { if (!$Test) { throw "Failed: $Name" } }
function Sample($Path) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path,'test')
}
try {
    $env:TEMP = [IO.Directory]::CreateDirectory((Join-Path $dir 'temp')).FullName
    $suffix = if ($Module -like '*-All.psm1') { 'All' } else { '' }
    $paths = @(& ('Get-AzurCachePaths'+$suffix))
    $clean = 'Invoke-AzurCacheCleanup'+$suffix
    $move = 'Invoke-AzurJunctionMigrate'+$suffix
    $live = Join-Path $paths[0] 'ShaderProgramCodeCache\cache.spcb'
    $backup = Join-Path $paths[0] 'ShaderProgramCodeCache.ram-backup\cache.spcb'
    $other = Join-Path $env:TEMP 'manjuu\OtherGame\ShaderProgramCodeCache\cache.spcb'
    $plain = Join-Path $paths[0] 'ShaderProgramCodeCache\readme.txt'
    foreach ($p in $live,$backup,$other,$plain) { Sample $p }
    $preview = @(& $clean -DryRun)
    Check ($preview[-1].Files -eq 1 -and [IO.File]::Exists($live)) 'preview'
    $second = Join-Path $paths[1] 'ShaderProgramCodeCache\cache.spcb'
    Sample $second
    $lock = [IO.File]::Open($second,'Open','Read','None')
    try {
        $failed = $false
        try { & $clean -Force | Out-Null } catch { $failed=$true }
        Check ($failed -and [IO.File]::Exists($live)) 'cleanup rollback'
    } finally { $lock.Dispose() }
    $rows = @(& $clean -Force)
    Check ($rows[-1].Files -eq 2 -and ![IO.File]::Exists($live) -and [IO.File]::Exists($backup) -and [IO.File]::Exists($plain) -and [IO.File]::Exists($other)) 'selective cleanup'
    $target = Join-Path $dir 'AzurPromilia_Cache'
    Sample $second
    $lock = [IO.File]::Open($second,'Open','Read','None')
    try {
        $failed=$false
        try { & $move -TargetDir $target -Force | Out-Null } catch { $failed=$true }
        Check ($failed -and [IO.File]::Exists($backup) -and !(Get-AzurRedirect $paths[0]) -and ![IO.Directory]::Exists($target)) 'migration rollback'
    } finally { $lock.Dispose() }
    & $move -TargetDir $target -Force | Out-Null
    Check ((Get-AzurExistingBase $paths) -eq $target -and @(Get-AzurRestoreLinks $paths).Count -eq $paths.Count) 'migration'
    $actual = (Get-AzurRedirect $paths[1]).Target[0]
    [IO.File]::Delete($second)
    [IO.Directory]::Delete((Split-Path -Parent $second))
    [IO.Directory]::Delete($actual)
    & $move -TargetDir $target -Force | Out-Null
    Check ([IO.Directory]::Exists($actual) -and [IO.File]::Exists($other)) 'dangling link repair'
    foreach ($link in @(Get-AzurRestoreLinks $paths)) { [IO.Directory]::Delete($link.FullName) }

    $pub = Join-Path $env:TEMP 'YostarJP'
    $legacyTarget = Join-Path $target 'YostarJP'
    [void][IO.Directory]::CreateDirectory($legacyTarget)
    if ([IO.Directory]::Exists($pub)) { [IO.Directory]::Delete($pub,$false) }
    [void](New-Item -ItemType Junction -Path $pub -Target $legacyTarget)
    $game = Join-Path $pub 'AzurPromiliaJP'
    $foreign = Join-Path $legacyTarget 'OtherGame\data'
    Sample $foreign
    $failed=$false
    try { Get-AzurRestoreLinks @($game) | Out-Null } catch { $failed=$true }
    Check ($failed -and [IO.File]::Exists($foreign)) 'shared publisher protection'
    Invoke-AzurMoveGameRoots @($game) $target | Out-Null
    Check ([IO.Directory]::Exists($game)) 'legacy publisher repair'
    [IO.Directory]::Delete($pub,$false)

    . (Join-Path (Split-Path $Module) 'Azur-Defender.ps1')
    # Stub the policy provider and use an isolated HKCU ledger.
    $script:excluded = @('pre-existing')
    function Get-MpPreference { [pscustomobject]@{ExclusionPath=$script:excluded} }
    function Add-MpPreference($ExclusionPath) { $script:excluded += $ExclusionPath }
    function Remove-MpPreference($ExclusionPath) { $script:excluded = @($script:excluded | Where-Object { $_ -ne $ExclusionPath }) }
    $ledger=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($reg)
    Set-AzurOwnedExclusion $ledger 1 $false 'pre-existing'
    Set-AzurOwnedExclusion $ledger 1 $true 'pre-existing'
    Check ($script:excluded -contains 'pre-existing') 'baseline exclusion'
    Set-AzurOwnedExclusion $ledger 1 $false 'shared'
    Set-AzurOwnedExclusion $ledger 2 $false 'shared'
    Set-AzurOwnedExclusion $ledger 1 $true 'shared'
    Check ($script:excluded -contains 'shared') 'shared exclusion'
    Set-AzurOwnedExclusion $ledger 2 $true 'shared'
    Check ($script:excluded -notcontains 'shared' -and !$ledger.ValueCount) 'last owner release'
    $passed=$true
    "PASS $Module - selective cleanup, migration rollback, game and publisher junctions, exclusion ownership."
} finally {
    $env:TEMP=$oldTemp
    if ($ledger) { $ledger.Dispose(); [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($reg) }
    # Leave a failed fixture available for inspection. Never recurse into live junctions.
    if ($passed) {
        [IO.Directory]::Delete($dir,$true)
    }
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAYMecZZGGvizn8
# oIekWhE2oAlBcFplXRTlsE7gUQk5BaCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBEex1IAWGboz3HhDtHzAaA
# 7uSeBQj9ybpiP31A3bOX2DANBgkqhkiG9w0BAQEFAASCAYDRPG6n3CNUiQlE6DNS
# WixdmzQ++4XoRFIBOffkgrTNiZtMxmSiWD66LiXNBeEoJqmfAQSe82c50ZAg24iQ
# I3NPtxf/r0z+TvmkvM8P6jGbI7bd/VBDjb2e5Ptb84RlMDitRYvZ71fVo7C2k/vD
# RhBeKpNjmlAPcLTsPlPa+kSki09mdUy9EDuXbF+/DLj6tGKiUw90SzIuCQM0ssTs
# ZVbUTh/v1scmrMoPcvrQdn8aMHd8hmoHcTg4xKkrZW3yFgMU4OQVN3pMJr72HNuU
# DUv+V/qtVFYJF/fMw6oD5ftgwnqK8A27/q2hGWT0FR5H9jeWZ1grREemElO7Zzbs
# USUqrJQxMl7L2qp3KNLqiySqBAoN5fFfywZLDSTMzTtM4E1+1IL1GpQr2rWU/Qkm
# DaJ77hjGspK+fbXI74pegG/pH394S7q5W1f8RqZEicRlqvXkj257sSuLqfWNipyh
# CMnqZIshZaQgglBOEkOv23PJSsDy/ZqyE6DeYOx0D0sfFpc=
# SIG # End signature block
