# Shared by the CN and all-server modules. Paths supplied here are cache roots.
function Get-AzurShaderFiles {
    param([string]$Root)
    $shader = 'ShaderProgramCodeCache'
    $games = @(Get-ChildItem -LiteralPath $Root -Directory -Filter 'AzurPromilia*' -Force -ErrorAction Stop |
        Where-Object { $_.Name -notlike '*.ram-backup*' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
    $paths = @((Join-Path $Root $shader)) + @($games | ForEach-Object { Join-Path $_.FullName $shader })
    $stack = [Collections.Generic.Stack[string]]::new()
    foreach ($path in $paths) {
        $dir = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        if ($dir -and $dir.PSIsContainer -and
            (-not ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $dir.LinkType -eq 'Junction')) {
            $stack.Push($dir.FullName)
        }
    }
    while ($stack.Count) {
        foreach ($item in (Get-ChildItem -LiteralPath $stack.Pop() -Force -ErrorAction Stop)) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($item.PSIsContainer) {
                if ($item.Name -notlike '*.ram-backup*') { $stack.Push($item.FullName) }
            } elseif ($item.Extension -ieq '.spcb') { $item }
        }
    }
}

function Move-AzurCacheToJunction {
    param([string]$Source, [string]$Target)
    # Preflight the entire root before moving files, including hidden files.
    $directories = [Collections.Generic.List[string]]::new()
    $files = [Collections.Generic.List[IO.FileInfo]]::new()
    $made = [Collections.Generic.List[string]]::new()
    $moved = [Collections.Generic.List[IO.FileInfo]]::new()
    $removed = [Collections.Generic.List[string]]::new()
    $bytes = [long]0
    $sourceExists = [IO.Directory]::Exists($Source)
    if ($sourceExists) { $directories.Add($Source) }
    for ($i = 0; $i -lt $directories.Count; $i++) {
        foreach ($item in (Get-ChildItem -LiteralPath $directories[$i] -Force -ErrorAction Stop)) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "请先还原缓存内的联接再迁移：$($item.FullName)" }
            if ($i -eq 0 -and (Test-Path -LiteralPath (Join-Path $Target $item.Name))) { throw "迁移目标已存在同名项目：$($item.Name)" }
            if ($item.PSIsContainer) { $directories.Add($item.FullName) }
            else { $files.Add($item); $bytes += $item.Length }
        }
    }
    try {
        if (-not [IO.Directory]::Exists($Target)) {
            [void](New-Item -ItemType Directory -Path $Target -ErrorAction Stop)
            $made.Add($Target)
        }
        foreach ($p in $directories) {
            if ($p -eq $Source) { continue }
            $dest = $Target + $p.Substring($Source.Length)
            [void](New-Item -ItemType Directory -Path $dest -ErrorAction Stop)
            $made.Add($dest)
        }
        foreach ($f in $files) {
            [IO.File]::Move($f.FullName, $Target + $f.FullName.Substring($Source.Length))
            $moved.Add($f)
        }
        for ($i = $directories.Count - 1; $i -ge 0; $i--) {
            [IO.Directory]::Delete($directories[$i], $false)
            $removed.Add($directories[$i])
        }
        [void](New-Item -ItemType Junction -Path $Source -Target $Target -ErrorAction Stop)
    } catch {
        $reason = $_.Exception.Message
        try {
            for ($i = $removed.Count - 1; $i -ge 0; $i--) {
                [void][IO.Directory]::CreateDirectory($removed[$i])
            }
            foreach ($f in $moved) {
                [IO.File]::Move($Target + $f.FullName.Substring($Source.Length), $f.FullName)
            }
            for ($i = $made.Count - 1; $i -ge 0; $i--) { [IO.Directory]::Delete($made[$i], $false) }
        } catch { throw "迁移中断：$reason。未能完全还原，请保留并检查 $Source 和 $Target。$($_.Exception.Message)" }
        throw "迁移未完成：$reason"
    }
    return [math]::Round($bytes / 1MB, 1)
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCAjZXRLguA++4Yr
# qsdwmm1ubQkblG97higlGtJ+4Qz9baCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBfm4KokXDr0Ic6cdz/Nv92
# 4T7mlxbkR0U4dXT3YTLsWjANBgkqhkiG9w0BAQEFAASCAYBZC8N8HFouaM9QNwIx
# Kb0ulG1M46D8Bb/a6i7/jmtBT4nJDHaqDUkTxQV3aNLhdyKN4daOslirmLi5+9cd
# aJqI1nW7Mk6YevAg8irZ8gaMh0bXhDo3yyJcHK2M/DCkyfzIh/3r3ANbI5XPS8gH
# ANbVjI7uoJSaxDPalI4y2Yr+8n1BqoizRVNe07c59hoT+/IjyJc7QSyBrAOuXp+R
# 4Hji3JtsSMRz9S57gmwbbN3fAHtKnzEAtlA1JVXLHArS0IzD2OYdw9nE27KwgZAI
# ct/P3/uSiY7DTFBSqMxVqQf5whVg0DjqAE+L+vposGaocO4EnAM6SH9hrk22vqkJ
# vDHGwI0uKoXWSf1Cjj8DNzs3zqnLiFBuYtwR9VpJ9eGGpwoqQsdJH42UM6BJ0q9V
# 2BwWoJxER9knojRkmMQ9mmxAsrjhDhFzfNj5wjw9PGaOSIUsOiJin4lb23la5jtY
# 1Z/RgbBR568+LP/7/CTBFbpmP5os9G1fJtMoJ95xCC6fIw0=
# SIG # End signature block
