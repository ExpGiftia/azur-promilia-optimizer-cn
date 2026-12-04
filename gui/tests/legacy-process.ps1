# Windows PowerShell 5.1 regression for the BAT process and launcher paths.
$ErrorActionPreference = 'Stop'
$tools = (Resolve-Path (Join-Path $PSScriptRoot '..\..\tools')).Path
. (Join-Path $tools 'lib\Azur-Process.ps1')
. (Join-Path $tools 'lib\Azur-Launch.ps1')
$international = Test-Path -LiteralPath (Join-Path $tools 'Start-Optimized.ps1')
if ($international) { . (Join-Path $tools 'lib\Azur-Language.ps1') }

function Check($ok, $name) { if (!$ok) { throw "Failed: $name" } }
function FixtureProcess($path, $id) {
    $p = [pscustomobject]@{
        Id = $id; Path = $path; ProcessName = [IO.Path]::GetFileNameWithoutExtension($path)
        PriorityClass = 'Normal'; HasExited = $false; MainWindowHandle = [IntPtr]42
    }
    $p | Add-Member ScriptMethod Refresh {}
    $p | Add-Member ScriptMethod WaitForExit { param($timeout) $this.HasExited }
    $p
}
# Every process, window, sleep and stop in the exercised script sections is a fixture.
function Get-Process { param($Name, $ErrorAction) $processes | Where-Object { $_.ProcessName -in $Name } }
function Stop-Process { param($InputObject, [switch]$Force, $ErrorAction) $InputObject.HasExited = $true }
function Start-Sleep { param($Seconds, $Milliseconds) }
function Get-AzurClients { if ($international -or $client.Key -eq 'CN') { $client } }
function Get-AzurClientsAll { $client }
function Import-Module { param($Name, [switch]$Force) }
function Read-Tree($path) {
    $tokens = $null; $errors = $null
    $tree = [Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
    if ($errors) { throw $errors[0] }
    $tree
}
function ActionCode($file, $first, $last) {
    $tree = Read-Tree (Join-Path $tools $file)
    $text = $tree.Extent.Text
    $start = $text.IndexOf($first)
    $end = $text.IndexOf($last, $start + 1)
    Check ($start -ge 0 -and $end -gt $start) "$file script boundaries"
    [scriptblock]::Create($text.Substring($start, $end - $start))
}

foreach ($region in 'CN','JP','KR','TW') {
    $client = [pscustomobject]@{ Key=$region; ExePath="Q:\test game\$region.exe"; LauncherPath='Q:\official\launcher.exe' }
    if ($region -eq 'CN') {
        foreach ($compat in $false,$true) {
            try { $null = Get-AzurGameStartInfo $client $compat; throw 'CN launch unexpectedly allowed' }
            catch [NotSupportedException] { Check ($_.Exception.Message -match '暂时禁用') 'CN policy notice' }
        }
        continue
    }
    $plain = Get-AzurGameStartInfo $client $false
    Check ($plain.FileName -eq $client.ExePath -and $plain.WorkingDirectory -eq 'Q:\test game' -and $plain.Arguments -ceq '-start=azurpromilia_launcher') "$region direct game"
    $official = Get-AzurGameStartInfo $client $true
    Check ($official.FileName -eq $client.LauncherPath -and $official.WorkingDirectory -eq 'Q:\official') "$region official launcher"
    Check (!$official.Arguments) "$region launcher arguments"
    $client.ExePath = $null
    Check ($null -eq (Get-AzurGameStartInfo $client $false)) 'direct launch requires the game'
    Check ((Get-AzurGameStartInfo $client $true).FileName -eq $client.LauncherPath) 'launcher-only installation'
    $client.ExePath = $client.LauncherPath
    Check ($null -eq (Get-AzurGameStartInfo $client $true)) 'game path cannot be its own launcher'
    $client.ExePath = "Q:\test game\$region.exe"
    $client.LauncherPath = $null
    Check ($null -eq (Get-AzurGameStartInfo $client $true)) 'no direct fallback in compatibility mode'
    Check ((Get-AzurGameStartInfo $client $false).FileName -eq $client.ExePath) 'direct launch without launcher'
}
$starts = if ($international) { @('Start-Optimized.ps1') } else { @('一键启动-全服.ps1') }
$WaitSeconds = 1; $Priority = 'High'; $Mode = 3; $KeepLauncher = $false
foreach ($file in $starts) {
    $code = ActionCode $file '    if (!$client.ExePath)' '    Write-Host ""'
    foreach ($scenario in 'foreign','selected','exited','hidden-path','keep','jp','unchecked') {
        $client = [pscustomobject]@{Key='TW'; ExePath='Q:\A\AzurPromilia.exe'; LauncherPath='Q:\A\launcher.exe'}
        if ($scenario -eq 'jp' -and $file -eq '一键启动.ps1') { continue }
        if ($scenario -eq 'jp') { $client.Key = 'JP' }
        $KeepLauncher = $scenario -eq 'keep'
        $CompatibilityMode = $scenario -ne 'unchecked'
        $other = FixtureProcess 'Q:\B\AzurPromilia.exe' 1
        $launcher = FixtureProcess $client.LauncherPath 2
        $secondLauncher = FixtureProcess 'Q:\B\launcher.exe' 3
        $game = FixtureProcess $client.ExePath 4
        $processes = @($launcher,$secondLauncher,$other)
        if ($scenario -ne 'foreign') { $processes += $game }
        if ($scenario -eq 'hidden-path') { $game.Path = $null }
        if ($scenario -eq 'exited') { $game.HasExited = $true }
        try { & $code *> $null } catch {
            if ($scenario -notin 'foreign','hidden-path' -or $_.Exception.Message -notmatch 'Timed out|超时|逾時|タイムアウト') { throw }
        }
        Check (!$secondLauncher.HasExited -and $other.PriorityClass -eq 'Normal') "$file protects foreign installation"
        Check ($launcher.HasExited -eq ($scenario -eq 'selected')) "$file launcher $scenario"
        if ($scenario -in 'selected','jp','keep','unchecked') { Check ($game.PriorityClass -eq 'High') "$file priority $scenario" }
    }
}
$client = [pscustomobject]@{Key='TW'; ExePath='Q:\TW\AzurPromiliaTW.exe'; LauncherPath='Q:\TW\launcher.exe'}
$tw = FixtureProcess $client.ExePath 10
$foreign = FixtureProcess 'Q:\other\AzurPromiliaTW.exe' 11
$processes = @($tw,$foreign)
$AllServers = $true; $KeepLauncher = $true
if ($international) {
    $optimize = ActionCode 'Optimize-Performance.ps1' '$clients = @(Get-AzurClients)' 'Write-Host ""'
    & $optimize *> $null
    Check ($tw.PriorityClass -eq 'High' -and $foreign.PriorityClass -eq 'Normal') 'standalone Taiwan optimization'
}
$tw.PriorityClass = 'High'; $foreign.PriorityClass = 'High'
$restoreFile = if ($international) { 'Restore-Performance.ps1' } else { '性能恢复.ps1' }
$ast = Read-Tree (Join-Path $tools $restoreFile)
$start = $ast.Extent.Text.IndexOf('$clients = ')
$pipeline = $ast.Find({param($n)
    $n -is [Management.Automation.Language.PipelineAst] -and $n.Extent.Text.StartsWith('Get-AzurProcessAtPath -Path')
}, $true)
Check ($start -ge 0 -and $null -ne $pipeline) 'restore client lookup and pipeline'
$restoreText = $ast.Extent.Text.Substring($start,$pipeline.Extent.EndOffset-$start).Replace('$PSScriptRoot','$tools')
$restore = [scriptblock]::Create($restoreText)
& $restore *> $null
Check ($tw.PriorityClass -eq 'Normal' -and $foreign.PriorityClass -eq 'High') 'restore only detected Taiwan process'
if (!$international) {
    $tw.PriorityClass = 'High'; $AllServers = $false
    & $restore *> $null
    Check ($tw.PriorityClass -eq 'High') 'mainland-only restore excludes Taiwan'
}
"PASS $($starts.Count) launch entry points, installation identity, launcher retention and Taiwan priority"

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCB91Y3GmEMsNTXB
# GGE8I8ItE0fuTfF2ktW+JPRp1VgyQKCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCATKjPkryI9gHxjkyWGQgCG
# FN9TrMFuFQjXWLmpjWtVgjANBgkqhkiG9w0BAQEFAASCAYDQxZdSyf+UwHFEKnnq
# Igg97zgXWc9lcX/hUXHN3KY2VDjYckJnM8NdFm50D5MDoP3/U7m2YSqbjtF1/Tb4
# DFt3zXjjvxonBn7PnzWd4F792UF+3ymcMVVswSeFffm6ZGj902NGfY/UnBsZQ9Yp
# OtR+4bgcJpmOaiSRrpQrcXujFVE0hBw4TAq1RwToyMY2AJXP+NBrY5f60S9JCLto
# exj601wje4tJYb9vm6O/u2k/KdiE/V1RfrhPy88avSwdNMBxV5CPQpYmXW1/Zhoa
# 92RQrwaD1C0P5hILh4KD9KQHPMd3PgpeUN8KigcJCEPrXWnZAB3/EhRBkePXzIGD
# +u6rs+Yi0q1LJefq33KyG07JCXf5PNyQeAfr2xpMhL2cuG4FjKMmMdtuROsnBTcb
# yfogLUQ9BuSvWktq6EY6zQ4bK9VZ3b3x8/q9o/UGc6RErC9hsELKnwC/S1exg3zW
# i7Kn2bx0uEjn8xj6FhqQg2Z2ni+P2L5HpokldMglDT8RMhk=
# SIG # End signature block
