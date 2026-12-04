param([string]$Current,[ValidateSet('cn','en')]$Package,[int]$Manual,[int]$Ui,[string]$TargetVersion,[string]$Destination,[string]$Scratch,[string]$InstallRoot,[switch]$RecoverOnly)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$ProgressPreference='SilentlyContinue'
$publisher='5363DEB7FEFA6A34F4354A020887521F16FCDF34'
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
    try {
        # The JSON response is UTF-8 even when its Content-Type omits the charset.
        $response=Invoke-WebRequest -UseBasicParsing -Uri $uri -TimeoutSec 12 -MaximumRedirection 0
        $stream=$response.RawContentStream
        $stream.Position=0
        $reader=[IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true),$true)
        try { $reply=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    } catch {
        $problem=$_
        if($problem.Exception.Status -eq [Net.WebExceptionStatus]::Timeout){throw 'request timeout'}
        $reply=$null
        if($problem.ErrorDetails.Message){
            try {$reply=$problem.ErrorDetails.Message | ConvertFrom-Json} catch {}
        }
        if(!$reply){throw 'request failed'}
    }
    switch ($reply.code) {
        7001 { throw 'key expired' }
        7002 { throw 'invalid CDK' }
        7003 { throw 'daily limit' }
        7004 { throw 'key type' }
        7005 { throw 'key blocked' }
        8001 { throw 'resource unavailable' }
    }
    $channels=@('stable','beta','alpha')
    $allowed=$channels[0..$channels.IndexOf($channel)]
    if($null -eq $reply.code -or $reply.code -ne 0 -or !$reply.data.version_name -or $reply.data.channel -notin $allowed -or
       $reply.data.os -notin 'win','windows' -or $reply.data.arch -notin 'x64','amd64'){throw 'metadata'}
    return $reply.data
}
function Format-OfferNotes([string]$Text) {
    # The native dialog displays plain text. The release page retains the original links and formatting.
    $plain=$Text -replace '\[([^\]\r\n]+)\]\(https?://[^\s)]+\)','$1'
    $plain=$plain -replace '(?m)^\s{0,3}(?:#{1,6}|>) +','' -replace '\*\*','' -replace '\x60',''
    $plain=($plain -replace '\r\n?|\n',[Environment]::NewLine).Trim()
    if ($plain.Length -gt 1600) {
        $length=1599
        if ([char]::IsHighSurrogate($plain[$length-1])) { $length-- }
        $plain=$plain.Substring(0,$length).TrimEnd()+[char]0x2026
    }
    return $plain
}
function ReadManifest($folder){
    $list=Join-Path $folder 'SHA256SUMS.txt'
    $cms=[Security.Cryptography.Pkcs.SignedCms]::new([Security.Cryptography.Pkcs.ContentInfo]::new([IO.File]::ReadAllBytes($list)),$true)
    $cms.Decode([IO.File]::ReadAllBytes("$list.p7s"))
    $cms.CheckSignature($true)
    if($cms.SignerInfos.Count -ne 1 -or $cms.SignerInfos[0].Certificate.Thumbprint -ne $publisher){throw 'publisher'}
    $files=@{}
    foreach($line in [IO.File]::ReadAllLines($list)){
        if($line -notmatch '^([a-f0-9]{64})  (.+)$'){throw 'manifest'}
        $hash=$Matches[1]; $name=$Matches[2].Replace('\','/')
        Assert-UpdateName $name
        if($files.ContainsKey($name) -or $name -in 'SHA256SUMS.txt','SHA256SUMS.txt.p7s'){throw 'manifest'}
        $files[$name]=$hash
    }
    if(!$files.ContainsKey('Optimizer.exe')){throw 'executable'}
    return $files
}
function VerifyPackage($folder){
    $files=ReadManifest $folder
    foreach($entry in (Get-ChildItem -LiteralPath $folder -File -Force -Recurse)){
        $name=$entry.FullName.Substring($folder.Length+1).Replace('\','/')
        if($name -notin 'SHA256SUMS.txt','SHA256SUMS.txt.p7s' -and !$files.ContainsKey($name)){throw 'extra files'}
    }
    foreach($name in $files.Keys){
        if((FileDigest (UpdatePath $folder $name)) -ne $files[$name]){throw 'checksum'}
    }
    foreach($name in 'SHA256SUMS.txt','SHA256SUMS.txt.p7s'){$files[$name]=FileDigest (Join-Path $folder $name)}
    return $files
}
function Assert-UpdateName([string]$name) {
    if ($name.StartsWith('.azur-', [StringComparison]::OrdinalIgnoreCase)) { throw 'update path' }
    foreach ($part in ($name -split '[/\\]')) {
        if (!$part -or $part -in '.','..' -or $part -match '[\x00-\x1f:*?"<>|]|[. ]$|^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') { throw 'update path' }
    }
}
function UpdatePath($root,[string]$name) {
    Assert-UpdateName $name
    $path=$root
    foreach ($part in ($name -split '[/\\]')) {
        $path=[IO.Path]::Combine($path,$part)
        $item=Get-Item -Force -LiteralPath $path -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'update path' }
    }
    return $path
}
function FileDigest($path) {
    if ([IO.File]::Exists($path)) { return (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash }
    if ([IO.Directory]::Exists($path)) { throw 'local conflict' }
    return ''
}
function PackageLock($root) {
    try {
        return [IO.FileStream]::new((Join-Path $root '.azur-mirror.lock'),[IO.FileMode]::CreateNew,
            [IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
    } catch [IO.IOException] { throw 'update busy' }
}
function InstallFile($source,$target) {
    if ([IO.File]::Exists($target)) { [IO.File]::Replace($source,$target,[NullString]::Value,$true) }
    else { [IO.File]::Move($source,$target) }
}
function ClearUpdateState($state) {
    # Keep the completion marker until all backups have been released. Never recurse into an unknown tree.
    foreach ($item in [IO.Directory]::EnumerateFiles($state)) {
        if ([IO.Path]::GetFileName($item) -match '^\d+\.bak$|^restore\.tmp$') { [IO.File]::Delete($item) }
    }
    [IO.File]::Delete((Join-Path $state 'plan.json'))
    [IO.File]::Delete((Join-Path $state 'done'))
    [IO.Directory]::Delete($state)
}
function RestoreUpdate($root) {
    $state=Join-Path $root '.azur-mirror-state'
    if (![IO.Directory]::Exists($state)) { return }
    if ([IO.File]::GetAttributes($state) -band [IO.FileAttributes]::ReparsePoint) { throw 'recovery required' }
    if (![IO.File]::Exists((Join-Path $state 'done'))) {
        $planPath=Join-Path $state 'plan.json'
        if (![IO.File]::Exists($planPath)) { [IO.Directory]::Delete($state); return }
        $plan=[IO.File]::ReadAllText($planPath) | ConvertFrom-Json
        if ($plan.format -ne 1 -or !$plan.files) { throw 'recovery required' }
        for ($i=$plan.files.Count-1; $i -ge 0; $i--) {
            $op=$plan.files[$i]
            $target=UpdatePath $root $op.name
            $current=FileDigest $target
            if ($current -eq $op.old) { continue }
            if ($current -and $current -ne $op.new) { throw 'recovery required' }
            if ($op.old) {
                $backup=Join-Path $state "$i.bak"
                if ((FileDigest $backup) -ne $op.old) { throw 'recovery required' }
                $tmp=Join-Path $state 'restore.tmp'
                [IO.File]::Copy($backup,$tmp,$true)
                InstallFile $tmp $target
            } elseif ($current) { [IO.File]::Delete($target) }
        }
        foreach ($dir in $plan.directories) {
            $path=UpdatePath $root $dir
            if ([IO.Directory]::Exists($path) -and ![IO.Directory]::GetFileSystemEntries($path).Length) { [IO.Directory]::Delete($path) }
        }
        [IO.File]::WriteAllText((Join-Path $state 'done'),'restored')
    }
    ClearUpdateState $state
}
function RemoveStageTree([IO.FileSystemInfo]$item) {
    if ($item -is [IO.DirectoryInfo] -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        foreach ($child in $item.GetFileSystemInfos()) { RemoveStageTree $child }
    }
    $item.Delete()
}
function ClearAbandonedStages($root) {
    if (!$root) { return }
    foreach ($item in (Get-ChildItem -LiteralPath $root -Directory -Force -Filter '.azur-update-*' -ErrorAction SilentlyContinue)) {
        if ($item.Name -notmatch '^\.azur-update-\{[0-9a-fA-F-]{36}\}$' -or
            ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        $marker=Join-Path $item.FullName '.owner'
        try {
            # The active downloader denies this exclusive open. Only claim this updater's own directories.
            if (![IO.File]::Exists($marker) -or ([IO.File]::GetAttributes($marker) -band [IO.FileAttributes]::ReparsePoint)) { continue }
            $guard=[IO.File]::Open($marker,'Open','Read','None')
            try {
                $bytes=[Text.Encoding]::ASCII.GetBytes('Azur Mirror staging '+$item.Name)
                if ($guard.Length -ne $bytes.Length) { continue }
                $found=[byte[]]::new($bytes.Length)
                if ($guard.Read($found,0,$found.Length) -ne $bytes.Length -or
                    [Convert]::ToBase64String($found) -ne [Convert]::ToBase64String($bytes)) { continue }
            } finally { $guard.Dispose() }
            RemoveStageTree $item
        } catch [IO.IOException] { continue } catch [UnauthorizedAccessException] { continue }
    }
}
function RecoverIfNeeded($root) {
    if ($root -and [IO.Directory]::Exists((Join-Path $root '.azur-mirror-state'))) {
        $lock=PackageLock $root
        try { RestoreUpdate $root } catch { throw 'recovery required' } finally { $lock.Dispose() }
    }
}
function IsSignedOptimizer($exe) {
    $auth=Get-AuthenticodeSignature -LiteralPath $exe
    return ($auth.Status -in 'Valid','NotTrusted','UnknownError' -and $auth.SignerCertificate.Thumbprint -eq $publisher -and
        [Diagnostics.FileVersionInfo]::GetVersionInfo($exe).FileDescription -eq 'Azur Promilia Optimizer')
}
function ApplyVerifiedPackage($source,$root,$work,$next,$version) {
    $lock=PackageLock $root
    try {
        RestoreUpdate $root
        $exe=UpdatePath $root 'Optimizer.exe'
        if (![IO.File]::Exists($exe)) { throw 'local conflict' }
        $installed=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion
        $incoming=[Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $source 'Optimizer.exe')).ProductVersion
        if ((VersionKey $incoming) -cne (VersionKey $version)) { throw 'package version' }
        if ([string]::CompareOrdinal((VersionKey $installed),(VersionKey $incoming)) -ge 0) { throw 'already installed' }
        $list=UpdatePath $root 'SHA256SUMS.txt'
        $sig=UpdatePath $root 'SHA256SUMS.txt.p7s'
        if ([IO.File]::Exists($list) -or [IO.File]::Exists($sig)) {
            $old=ReadManifest $root
            $old['SHA256SUMS.txt']=FileDigest $list
            $old['SHA256SUMS.txt.p7s']=FileDigest $sig
        } else {
            if (!(IsSignedOptimizer $exe)) { throw 'local conflict' }
            $old=@{'Optimizer.exe'=(FileDigest $exe)}
        }
        $pending=Join-Path $work 'pending'
        [void][IO.Directory]::CreateDirectory($pending)
        $files=[Collections.Generic.List[object]]::new()
        $dirs=@{}
        # Publish the executable last so a newly started GUI sees its supporting files.
        $names=@($next.Keys | Where-Object {$_ -notin 'Optimizer.exe','SHA256SUMS.txt','SHA256SUMS.txt.p7s'} | Sort-Object)
        foreach ($name in ($names+@('SHA256SUMS.txt','SHA256SUMS.txt.p7s','Optimizer.exe'))) {
            $target=UpdatePath $root $name
            $digest=FileDigest $target
            if ($digest -eq $next[$name]) { continue }
            if ($digest -and $digest -ne $old[$name] -and
                !($name -eq 'Optimizer.exe' -and (IsSignedOptimizer $exe))) { throw 'local conflict' }
            if ($digest) {
                $backup=Join-Path $pending ($files.Count.ToString()+'.bak')
                [IO.File]::Copy($target,$backup)
                if ((FileDigest $backup) -ne $digest) { throw 'local conflict' }
            }
            $dir=[IO.Path]::GetDirectoryName($name)
            while ($dir -and ![IO.Directory]::Exists((Join-Path $root $dir))) {
                $dirs[$dir]=$true
                $dir=[IO.Path]::GetDirectoryName($dir)
            }
            $files.Add(@{name=$name;old=$digest;new=$next[$name]})
        }
        if (!$files.Count) { return }
        $plan=@{format=1;files=$files.ToArray();directories=@($dirs.Keys | Sort-Object Length -Descending)}
        [IO.File]::WriteAllText((Join-Path $pending 'plan.json'),($plan|ConvertTo-Json -Depth 4 -Compress))
        $state=Join-Path $root '.azur-mirror-state'
        [IO.Directory]::Move($pending,$state)
        try {
            foreach ($op in $files) {
                $target=UpdatePath $root $op.name
                if ((FileDigest $target) -ne $op.old) { throw 'local conflict' }
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
                InstallFile (Join-Path $source $op.name) $target
            }
            [IO.File]::WriteAllText((Join-Path $state 'done'),'installed')
        } catch {
            $reason=$_
            try { RestoreUpdate $root } catch { throw 'recovery required' }
            throw $reason
        }
        ClearUpdateState $state
    } finally { $lock.Dispose() }
}

function InstallFull($data,$parent){
    if(($data.update_type -and $data.update_type -ne 'full') -or $data.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or ([uri]$data.url).Scheme -ne 'https'){throw 'full package'}
    $null=VersionKey $data.version_name
    $parent=[IO.DirectoryInfo]::new($parent).FullName
    if(!$Scratch){
        $work=Join-Path $parent ('.azur-update-'+[guid]::NewGuid().ToString('B'))
        [void][IO.Directory]::CreateDirectory($work)
    }else{
        $scratchDir=[IO.DirectoryInfo]::new($Scratch)
        if(!$scratchDir.Exists -or ($scratchDir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $scratchDir.Parent.FullName.TrimEnd('\') -ne $parent.TrimEnd('\') -or
            $scratchDir.Name -notmatch '^\.azur-update-\{[0-9a-fA-F-]{36}\}$'){throw 'invalid staging directory'}
        $work=$scratchDir.FullName
    }
    $tmp=Join-Path $work 'package'
    $zip=Join-Path $work 'download.zip'
    $owner=$null
    try{
        $owner=[IO.File]::Open((Join-Path $work '.owner'),'CreateNew','Write','Read')
        $marker=[Text.Encoding]::ASCII.GetBytes('Azur Mirror staging '+[IO.Path]::GetFileName($work))
        $owner.Write($marker,0,$marker.Length)
        $owner.Flush()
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
        $verified=VerifyPackage $tmp
        ApplyVerifiedPackage $tmp $parent $work $verified $data.version_name
    }finally{
        if($owner){$owner.Dispose()}
        if(!$Scratch -and [IO.Directory]::Exists($work)){
            $owned=[IO.DirectoryInfo]::new($work)
            if($owned.Parent.FullName.TrimEnd('\') -eq $parent.TrimEnd('\') -and $owned.Name -match '^\.azur-update-\{[0-9a-fA-F-]{36}\}$'){RemoveStageTree $owned}
        }
    }
}

function ReadDownloadKey {
    $bytes = Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\ExpGiftia\AzurPromiliaOptimizer\CN' -Name MirrorCDK -ErrorAction SilentlyContinue
    if (!$bytes) { return '' }
    try { $plain = [Security.Cryptography.ProtectedData]::Unprotect($bytes,$null,[Security.Cryptography.DataProtectionScope]::CurrentUser) }
    catch { throw 'invalid CDK' }
    try { return [Text.Encoding]::Unicode.GetString($plain).Trim() }
    finally { [Array]::Clear($plain,0,$plain.Length) }
}
function RunUpdate {
    if ($InstallRoot) { RecoverIfNeeded ([IO.Path]::GetFullPath($InstallRoot)) }
    ClearAbandonedStages $InstallRoot
    if ($RecoverOnly) { return 0 }
    if ($InstallRoot) {
        $onDisk=Join-Path $InstallRoot 'Optimizer.exe'
        if ([IO.File]::Exists($onDisk)) {
            $version=[Diagnostics.FileVersionInfo]::GetVersionInfo($onDisk).ProductVersion
            if ($version -and [string]::CompareOrdinal((VersionKey $version),(VersionKey $Current)) -gt 0) { $Current=$version }
        }
    }
    $channel=if($Current -match '-(beta|rc)\.'){'beta'}elseif($Current -match '-alpha\.'){'alpha'}else{'stable'}
    $data=Latest ''
    if([string]::CompareOrdinal((VersionKey $data.version_name),(VersionKey $Current)) -le 0){
        if($TargetVersion -and (VersionKey $TargetVersion) -ne (VersionKey $Current)){throw 'offer changed'}
        return 3
    }
    if (!$TargetVersion) {
        $notes=Format-OfferNotes ([string]$data.release_note)
        $summary=$data.version_name + [char]10 + $notes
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
    try {exit (RunUpdate)} catch {
        switch ($_.Exception.Message) {
            'invalid CDK' {exit 4}
            'request timeout' {exit 6}
            'local conflict' {exit 7}
            'update busy' {exit 8}
            'recovery required' {exit 9}
            'key expired' {exit 10}
            'daily limit' {exit 11}
            'key type' {exit 12}
            'key blocked' {exit 13}
            'resource unavailable' {exit 14}
            'already installed' {exit 3}
        }
        if($_.Exception.Status -eq [Net.WebExceptionStatus]::Timeout){exit 6}
        exit 1
    }
}

# SIG # Begin signature block
# MIId0wYJKoZIhvcNAQcCoIIdxDCCHcACAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCKQ6AfzFTLBDu8
# bFKh7ml9sPTtsDY26pzUVfP+n9KrJKCCF4AwggRCMIICqqADAgECAhAkrpYa0MrH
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
# hvcNAQkEMSIEIMsJR3zB3VmPN6TxqomgEkdadEYbICB7LnoPA/qutXJUMA0GCSqG
# SIb3DQEBAQUABIIBgDdRpb455XOaEuAjlSEM7z3KRT0dz/BIRJGNyc93UmqYbWUH
# fIM31GNt3Eb6BCQKnvZRtpNG2dVJDpZ1wZIjcUSqNxtnjE2AkGEV+bbLjzolROYb
# aT1RrMogWrCSRPMi612KrF3LSbdrNWCyNWbarEEXzdMB0lUh/nophvbyhBsLvxck
# bLV0/cFyt1Cole4N+F4AKapnVNG3Q3D44U+5IhEfpKLw9sWjfR7Oh6G4+3d+B9F6
# tpct4UkiHD8Er2YtWR43BlfT37IPVvwcwyIaQ5lmsSt8UqQMJNNFrDV1Q/baXr1u
# /yCrlCXJEkDmHrznnCj+IY1/nJPcipwOuMuCjjbeq13MxlRCgZ2mFOla+jZMXCib
# 3i5oIbUjMGc249vL5LKrluyqMqikBL1gIj5rEXF+SwugDh9gtRV+6LX6lIbMvGZk
# 5zgTfTmt+I3ZtZPblF/tdvr11yEgKIaOoqI9lYhxBfyHtq6U1/+iqYqciFc1ojxw
# DNlHxhUj5Uq69ubK4aGCAyYwggMiBgkqhkiG9w0BCQYxggMTMIIDDwIBATB9MGkx
# CzAJBgNVBAYTAlVTMRcwFQYDVQQKEw5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4
# RGlnaUNlcnQgVHJ1c3RlZCBHNCBUaW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYg
# MjAyNSBDQTECEAhP3DNPfkVO28MPj/mSGDUwDQYJYIZIAWUDBAIBBQCgaTAYBgkq
# hkiG9w0BCQMxCwYJKoZIhvcNAQcBMBwGCSqGSIb3DQEJBTEPFw0yNjEyMDQwNzQy
# MzFaMC8GCSqGSIb3DQEJBDEiBCBVLuyVnSOtwfvufelpvBzOAYJQpZf0tXtIy2e4
# oc/H4DANBgkqhkiG9w0BAQEFAASCAgCOuCWgujokQDAZGPeYisxQcXJ3cEa4h7MS
# WJnizFhbwCqBJNPpCdmmTAp+3473XUZxluCwTPffLsJ4+a9mOt5LUiSnlrPNThmu
# XMSCyHTNkjKaAEIxzSKpf5i4hbOBAQQKFD/MuDbwlsHiMqM9aisy8eTSpUug20f3
# Zi0IQiAp6FhhSJqTm0hd12z1qn34OjH/oqsaJntcfO4lovFRbSZ08CrSGyLsLpQH
# jIvUcpxD1DXU0YrWOch1BBv/yPNkCJ9e59HLzCF/fJNpdsE1ZCfN5Cn2Jye1qGfh
# kcSEPSGBQA2Fqb+YaKHgjhOWILwe2Qj4Mwd/DDDgqWYb885UoFv9FcgZanpK+xvL
# tgMB8YEz07fTLLgl32kakKb2KDQB9IHUP36qndgzUvUUjifEbkXG8L7y1dZMZyfl
# 11T2hNEVSjrKxVStYZRkT19jRcvuuTNNnR0djCTI5BhYSIpWn1AKcHmSceh/NJw0
# qFjpghE/b4tKsN5FpsWNG2S/+3ONQZr9fvabhViTWnc82T6qc337mCryrzWVn+cI
# FDzt9VQ6NR+YEyrgGfONoL1vJ6e9m5V3qC/r9QEHMb3kDWUsBBYpbnqAwp9ByEKz
# cAL4NOAq1n+5AkdC68u5+31OBH502dgl3Vsio12XHcGiA6Xcvna8XZZjDAfDrTii
# SoOeB8sOqg==
# SIG # End signature block
