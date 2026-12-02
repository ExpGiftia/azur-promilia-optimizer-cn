[CmdletBinding(SupportsShouldProcess)]
param([switch]$ConfirmReset)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools-All.psm1') -ErrorAction Stop

$links = @(Get-AzurRestoreLinks @(Get-AzurCachePathsAll))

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

Invoke-AzurCacheLocked {
    if (@(Get-RunningGameProcessesAll).Count) {
        throw 'Close Azur Promilia and its launchers before restoring cache paths.'
    }

    $currentLinks = @(Get-AzurRestoreLinks @(Get-AzurCachePathsAll))
    $currentTasks = @(Get-ScheduledTask | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -in $taskNames })
    # If a task or link changed after the preview, show the new plan before writing.
    $before = @(@($links | ForEach-Object { "$($_.FullName)|$($_.Target)" }) + @($tasks | ForEach-Object TaskName) | Sort-Object)
    $now = @(@($currentLinks | ForEach-Object { "$($_.FullName)|$($_.Target)" }) + @($currentTasks | ForEach-Object TaskName) | Sort-Object)
    if (($before -join [char]0) -ne ($now -join [char]0)) { throw 'Restore plan changed. Run the preview again.' }
    $undo = [Collections.Generic.Stack[object]]::new()
    try {
        foreach ($task in $currentTasks) {
            if ($task.State -eq 'Running') { throw "Task is running: $($task.TaskName)" }
            $xml = Export-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -ErrorAction Stop
            Unregister-ScheduledTask -InputObject $task -Confirm:$false -ErrorAction Stop
            $undo.Push(@('task',$task.TaskName,$xml))
        }
        foreach ($link in $currentLinks) {
            $dest = @($link.Target)[0]
            [IO.Directory]::Delete($link.FullName,$false)
            $undo.Push(@('junction',$link.FullName,$dest))
        }
    } catch {
        while ($undo.Count) {
            $op = $undo.Pop()
            try {
                if ($op[0] -eq 'task') {
                    Register-ScheduledTask -TaskName $op[1] -TaskPath '\' -Xml $op[2] -ErrorAction Stop | Out-Null
                } else {
                    New-Item -ItemType Junction -Path $op[1] -Target $op[2] -ErrorAction Stop | Out-Null
                }
            } catch { Write-Warning "Restore rollback $($op[1]): $_" }
        }
        throw
    }
}

Write-Host 'The game will recreate its cache under %TEMP% on the next launch.'

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCrz6rMEnYD1HyO
# 96+jsLOTdWqgkdhIAYRvgGV/KhHHWaCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCtx9kH6AiBJB+5phq6s7UF
# 3sD/lNNiaTF4X4O2HlPkpTANBgkqhkiG9w0BAQEFAASCAYA2kJ5etLYmS+qKxhkw
# zQyjsraVIdFHv2eB9YAavcK9wbtMoRANG3X2GZvQ3NuQI4TZwqZNd2IIA4Nfd3nz
# lShtE+s7kiRChs2m+9t6O4APlSSKhuUhWH7yHfGrnFJoEDOpY4gp+o6JoVwt8D5/
# SNf7SChY3q4mSXjsGOeVucGeVGLKfOQwEUNRWebEUF3KMQKR1rbIdnMIlInsuBWb
# tpHGmMxTQze6ZN0D16uX0X5nUSipAePrT8AX1OV3cYEmIvJovxZ1jKmdxpdXzbgE
# eSB46zrC2wo9aYC0mVKZsgW3OeJ5ABeDkUtIrHh96q3HoxwGf57JS4mIleI6ru6G
# emK+5knv5yU755f7Z2HhBYeQeJiBkKHF0i31RX+vDN7AxiQLG9bwGoh59fK3Ez2C
# RKGIl75/QE+VcB62HiG3znyl4sUuDo6nsame1ZokYN630yzht2JryZLchw8hehE1
# 1lAdxNHTuHr/kAKwwAWjG97LRyLrQkqVB3Cy7W1RICTr55g=
# SIG # End signature block
