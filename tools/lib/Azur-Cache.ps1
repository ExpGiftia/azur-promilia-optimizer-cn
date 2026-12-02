# Internal cache operations shared by the script entry points.
function Get-AzurGameRoots([bool]$AllServers) {
    foreach ($name in 'manjuu\AzurPromilia','manju\AzurPromilia') { Join-Path $env:TEMP $name }
    if (!$AllServers) { return }
    Join-Path $env:TEMP 'YostarJP\AzurPromiliaJP'
    $nexon = Join-Path $env:TEMP 'nexon'
    if ([IO.Directory]::Exists($nexon) -and !(Test-IsJunction $nexon)) {
        Get-ChildItem -LiteralPath $nexon -Directory -Filter 'AzurPromilia*' -ErrorAction Stop | ForEach-Object FullName
    }
}

function Get-AzurRedirect($Path) {
    $parent = Split-Path -Parent $Path
    foreach ($candidate in $parent,$Path) {
        if ($candidate -eq $parent -and (Split-Path -Leaf $parent) -notin 'manjuu','manju','YostarJP') { continue }
        $item = Get-Item -LiteralPath $candidate -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            if ($item.LinkType -ne 'Junction' -or !$item.Target) { throw "Unsupported redirect: $candidate" }
            return $item
        }
    }
}

function Get-AzurExistingBase($Paths) {
    foreach ($path in $Paths) {
        $link = Get-AzurRedirect $path
        if (!$link) { continue }
        $base = Split-Path -Parent (@($link.Target)[0])
        if ($link.FullName -eq $path -and (Split-Path -Leaf (Split-Path -Parent $path)) -ne 'nexon') {
            $base = Split-Path -Parent $base
        }
        return $base
    }
}

function Get-AzurRestoreLinks($Paths) {
    foreach ($path in $Paths) {
        $link = Get-AzurRedirect $path
        if (!$link) { continue }
        if ($link.FullName -ne $path) {
            $target = @($link.Target)[0]
            $other = Get-ChildItem -LiteralPath $target -Force -ErrorAction Stop |
                Where-Object Name -ne (Split-Path -Leaf $path) | Select-Object -First 1
            if ($other) { throw "Shared publisher junction: $($other.FullName)" }
        }
        $link
    }
}

function Get-AzurShaderFiles($Directory, [bool]$Active = $false, [int]$Depth = 0) {
    if ($Depth -gt 60) { throw "Cache directory nesting limit: $Directory" }
    foreach ($item in Get-ChildItem -LiteralPath $Directory -Force -ErrorAction Stop) {
        $shader = $item.PSIsContainer -and $item.Name -eq 'ShaderProgramCodeCache'
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and !($shader -and $item.LinkType -eq 'Junction')) { continue }
        if ($item.PSIsContainer) {
            if ($item.Name -notlike '*.ram-backup*') { Get-AzurShaderFiles $item.FullName ($Active -or $shader) ($Depth+1) }
        } elseif ($Active -and $item.Extension -eq '.spcb') { $item }
    }
}

function Invoke-AzurCleanFiles($Paths, [bool]$Preview, [bool]$Chinese) {
    $staged = [Collections.Generic.List[object]]::new()
    $rows = [Collections.Generic.List[object]]::new()
    $count = 0L
    $total = 0L
    try {
        foreach ($path in $Paths) {
            $redirect = Get-AzurRedirect $path
            $exists = [IO.Directory]::Exists($path)
            $files = @(if ($exists) { Get-AzurShaderFiles $path })
            $bytes = 0L
            foreach ($file in $files) {
                $bytes += $file.Length
                if ($Preview) { continue }
                if ($file.IsReadOnly) { throw "Read-only cache file: $($file.FullName)" }
                $pending = $file.FullName + '.' + [guid]::NewGuid().ToString('N') + '.pending'
                [IO.File]::Move($file.FullName,$pending)
                $staged.Add(@($pending,$file.FullName))
            }
            $count += $files.Count
            $total += $bytes
            $action = if ($Preview) { if ($Chinese) {'预览'} else {'Preview'} } else { if ($Chinese) {'已清理'} else {'Cleared'} }
            $rows.Add([pscustomobject]@{Path=$path;Exists=$exists;IsJunction=[bool]$redirect;Files=$files.Count;Bytes=$bytes;Action=$action})
        }
        foreach ($pair in $staged) { [IO.File]::Delete($pair[0]) }
    } catch {
        foreach ($pair in $staged) {
            if ([IO.File]::Exists($pair[0])) {
                try { [IO.File]::Move($pair[0],$pair[1]) } catch { Write-Warning "$($pair[0]): $_" }
            }
        }
        throw
    }
    $label = if ($Chinese) {'(合计)'} else {'(total)'}
    $rows.Add([pscustomobject]@{Path=$label;Exists=$true;IsJunction=$false;Files=$count;Bytes=$total;Action=''})
    return $rows.ToArray()
}

function Assert-AzurPhysical($Path) {
    $dir = [IO.DirectoryInfo]::new($Path)
    while ($dir) {
        $item = Get-Item -LiteralPath $dir.FullName -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked destination: $($dir.FullName)" }
        $dir = $dir.Parent
    }
}

function New-AzurTrackedDirectory($Path,$Undo) {
    if ([IO.Directory]::Exists($Path)) { return }
    $parent = [IO.Directory]::GetParent($Path)
    if (!$parent) { throw "Unavailable volume: $Path" }
    New-AzurTrackedDirectory $parent.FullName $Undo
    [void][IO.Directory]::CreateDirectory($Path)
    $Undo.Push(@('rmdir',$Path))
}

function Move-AzurCacheFile($Source,$Target) {
    if ([IO.Path]::GetPathRoot($Source) -eq [IO.Path]::GetPathRoot($Target)) {
        [IO.File]::Move($Source,$Target)
    } else {
        [IO.File]::Copy($Source,$Target,$false)
        try { [IO.File]::Delete($Source) } catch { [IO.File]::Delete($Target); throw }
    }
}
function Move-AzurTree($Source,$Target,$Undo) {
    Assert-AzurPhysical $Target
    New-AzurTrackedDirectory $Target $Undo
    foreach ($item in Get-ChildItem -LiteralPath $Source -Force -ErrorAction Stop) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Nested redirect: $($item.FullName)" }
        $to = Join-Path $Target $item.Name
        if ($item.PSIsContainer) { Move-AzurTree $item.FullName $to $Undo }
        else {
            Move-AzurCacheFile $item.FullName $to
            $Undo.Push(@('move',$to,$item.FullName))
        }
    }
    [IO.Directory]::Delete($Source,$false)
    $Undo.Push(@('mkdir',$Source))
}

function Invoke-AzurMoveGameRoots($Paths,$TargetDir) {
    $target = [IO.Path]::GetFullPath($TargetDir).TrimEnd('\')
    $temp = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\')
    if ($target.Length -le 3 -or $target.StartsWith('\\') -or ($target+'\').StartsWith($temp+'\',[StringComparison]::OrdinalIgnoreCase) -or
        ($temp+'\').StartsWith($target+'\',[StringComparison]::OrdinalIgnoreCase)) { throw "Invalid cache destination: $target" }
    Assert-AzurPhysical $target
    $undo = [Collections.Generic.Stack[object]]::new()
    $rows = [Collections.Generic.List[object]]::new()
    try {
        foreach ($path in $Paths) {
            $relative = $path.Substring($temp.Length+1)
            if ($relative -like 'nexon\*') { $relative = $relative.Replace('\','-') }
            $to = Join-Path $target $relative
            Assert-AzurPhysical $to
            $link = Get-AzurRedirect $path
            if ($link) {
                $expected = if ($link.FullName -eq $path) { $to } else { Split-Path -Parent $to }
                if ((@($link.Target)[0]).TrimEnd('\') -ne $expected) { throw "Junction points elsewhere: $($link.FullName)" }
                New-AzurTrackedDirectory $to $undo
            } else {
                New-AzurTrackedDirectory $to $undo
                if ([IO.Directory]::Exists($path)) { Move-AzurTree $path $to $undo }
                New-AzurTrackedDirectory (Split-Path -Parent $path) $undo
                [void](New-Item -ItemType Junction -Path $path -Target $to -ErrorAction Stop)
                $undo.Push(@('rmdir',$path))
            }
            if (![IO.Directory]::Exists($to) -or ![IO.Directory]::Exists($path)) { throw "Redirect verification failed: $path" }
            $rows.Add([pscustomobject]@{Path=$path;Target=$to;State='OK'})
        }
    } catch {
        while ($undo.Count) {
            $op = $undo.Pop()
            try {
                switch ($op[0]) {
                    'move' { Move-AzurCacheFile $op[1] $op[2] }
                    'mkdir' { [void][IO.Directory]::CreateDirectory($op[1]) }
                    'rmdir' { [IO.Directory]::Delete($op[1],$false) }
                }
            } catch { Write-Warning "Cache rollback $($op[1]): $_" }
        }
        throw
    }
    return $rows.ToArray()
}

function Invoke-AzurCacheLocked([scriptblock]$Action) {
    $gate = [Threading.Mutex]::new($false,'Local\ExpGiftia.Optimizer.Native.Operation')
    $held = $false
    try {
        try { $held = $gate.WaitOne(0) } catch [Threading.AbandonedMutexException] { $held = $true }
        if (!$held) { throw 'Another optimizer operation is running.' }
        & $Action
    } finally {
        if ($held) { $gate.ReleaseMutex() }
        $gate.Dispose()
    }
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBYdCi7sVQ5vDtg
# RuhdZ91depnjocXL5SCi5pt4a9RcoKCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCCUXqUgPIF0m7Foxd5v1pgW
# jcIRSUFX0qIljQ+0owpe8zANBgkqhkiG9w0BAQEFAASCAYCZaJF8wyglpH8My9Dh
# kr2rAlG8TOWW98GD4mPC1GjKVWUsUqks5Ugyv3XBpJqfg+Hs4TNVPRaTHBo583bD
# 1zpbuuzRfagSHrGd6F31r3d7neHKX0n586gbHj8AEz3iV6Hq+YiuS4T1NsB7+DcD
# YKq5py7MgcPzIQio6Xxtd123GDEF2WpSUvlo0U8bT+IqkVlcgchyUfiSh8PEMDGs
# ARN3jK2XnMqSrkwjh21VhrEwbjUzQ2+vZW6oE0q7odCOlF3z+1CMqwvBJtOjnWEi
# MKXUG02kD6fH+E9IaNNpPiHl/g8QTNmaq4Qgh4Y4I1clJr8ASsBzDEWjpxPNP9oR
# fM//FERUoTAtDMde3FMFdWecX6wewxYnG7Kz2HWRh53QfJIYV0cGRCrGgLMgtGgQ
# TMtgFJhhgqbnXWuwHKf9bOu1EX/jFuHwXLI9zN3+t2JKUT3km5axlwpEsH0e6rxn
# uCFzQvHmVY6jzSjmADuu7mx+2RZ5Gh1p3bCfrRwTVe5du54=
# SIG # End signature block
