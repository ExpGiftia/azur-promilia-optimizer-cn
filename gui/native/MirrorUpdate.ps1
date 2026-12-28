param([string]$Current,[ValidateSet('cn','en')]$Package,[int]$Manual,[int]$Ui,[string]$TargetVersion,[string]$Destination,[string]$Scratch,[string]$InstallRoot,[switch]$RecoverOnly)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$ProgressPreference='SilentlyContinue'
$publisher='281E42AD58BAC17DAD58DDD3B3B2CD06DCFF8AC18C953733686CC77A1021CE82'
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
function BytesHash([byte[]]$bytes) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','') }
    finally { $sha.Dispose() }
}
function ReadBounded([string]$path) {
    $file=[IO.File]::Open($path,'Open','Read','Read')
    try {
        if ($file.Length -lt 1 -or $file.Length -gt 1MB) { throw 'manifest size' }
        $reader=[IO.BinaryReader]::new($file)
        $bytes=$reader.ReadBytes([int]$file.Length)
        if ($bytes.Length -ne $file.Length) { throw 'manifest size' }
        return ,$bytes
    } finally { $file.Dispose() }
}
function ReadManifest($folder,[switch]$IncludeSignature){
    $raw=ReadBounded (UpdatePath $folder 'SHA256SUMS.txt')
    $sig=ReadBounded (UpdatePath $folder 'SHA256SUMS.txt.p7s')
    $cms=[Security.Cryptography.Pkcs.SignedCms]::new([Security.Cryptography.Pkcs.ContentInfo]::new($raw),$true)
    $cms.Decode($sig)
    if($cms.SignerInfos.Count -ne 1){throw 'publisher'}
    $signer=$cms.SignerInfos[0]
    if(!$signer.Certificate -or (BytesHash $signer.Certificate.RawData) -cne $publisher -or
       $signer.DigestAlgorithm.Value -ne '2.16.840.1.101.3.4.2.1'){throw 'publisher'}
    $cms.CheckSignature($true)
    # Never reopen the signed list to parse a second, potentially different file.
    $text=[Text.UTF8Encoding]::new($false,$true).GetString($raw)
    if($text.Length -and $text[0] -eq [char]0xFEFF){$text=$text.Substring(1)}
    $lines=[IO.StringReader]::new($text)
    $files=@{}
    while($null -ne ($line=$lines.ReadLine())){
        if($line -notmatch '^([a-f0-9]{64})  (.+)$'){throw 'manifest'}
        $hash=$Matches[1]; $name=$Matches[2].Replace('\','/')
        Assert-UpdateName $name
        if($files.ContainsKey($name) -or $name -in 'SHA256SUMS.txt','SHA256SUMS.txt.p7s'){throw 'manifest'}
        $files[$name]=$hash
    }
    if($files.Keys -cnotcontains 'Optimizer.exe'){throw 'executable'}
    if($IncludeSignature){
        $files['SHA256SUMS.txt']=BytesHash $raw
        $files['SHA256SUMS.txt.p7s']=BytesHash $sig
    }
    return $files
}
function VerifyPackage($folder){
    $files=ReadManifest $folder -IncludeSignature
    foreach($entry in (Get-ChildItem -LiteralPath $folder -File -Force -Recurse)){
        $name=$entry.FullName.Substring($folder.Length+1).Replace('\','/')
        if($name -notin 'SHA256SUMS.txt','SHA256SUMS.txt.p7s' -and !$files.ContainsKey($name)){throw 'extra files'}
    }
    foreach($name in $files.Keys){
        if((FileDigest (UpdatePath $folder $name)) -ne $files[$name]){throw 'checksum'}
    }
    if($files['AzurPromilia-CodeSigning.cer'] -ne $publisher){throw 'publisher'}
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
function ApplyVerifiedPackage($source,$root,$work,$next,$version) {
    $lock=PackageLock $root
    try {
        RestoreUpdate $root
        $exe=UpdatePath $root 'Optimizer.exe'
        if (![IO.File]::Exists($exe)) { throw 'local conflict' }
        $installed=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion
        $info=[Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $source 'Optimizer.exe'))
        if ($Package -notin 'cn','en' -or $info.InternalName -cne "CN-$Package-popup") { throw 'package identity' }
        $incoming=$info.ProductVersion
        if ((VersionKey $incoming) -cne (VersionKey $version)) { throw 'package version' }
        if ([string]::CompareOrdinal((VersionKey $installed),(VersionKey $incoming)) -ge 0) { throw 'already installed' }
        $old=ReadManifest $root -IncludeSignature
        if ((FileDigest $exe) -ne $old['Optimizer.exe']) { throw 'local conflict' }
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
            if ($digest -and $digest -ne $old[$name]) { throw 'local conflict' }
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
                $incomingFile=UpdatePath $source $op.name
                if ((FileDigest $incomingFile) -ne $op.new) { throw 'checksum' }
                InstallFile $incomingFile $target
                if ((FileDigest $target) -ne $op.new) { throw 'checksum' }
            }
            foreach($name in $next.Keys){
                if ((FileDigest (UpdatePath $root $name)) -ne $next[$name]) { throw 'checksum' }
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
            $seen=@{}
            [long]$total = 0
            foreach($e in $archive.Entries){
                $entryName=$e.FullName.Replace('\','/').TrimEnd('/')
                Assert-UpdateName $entryName
                if ($seen.ContainsKey($entryName)) { throw 'archive entry' }
                $seen[$entryName]=$true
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
# MIIe4AYJKoZIhvcNAQcCoIIe0TCCHs0CAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCD8OMQ65DwtJrm0
# qgYGDJXU610GDguO6+7Q/PFwSabYoqCCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# MwhWJMCeOup41EXo1TV7eDGCGfAwghnsAgEBME0wOTE3MDUGA1UEAwwuRXhwR2lm
# dGlhIEF6dXIgUHJvbWlsaWEgT3B0aW1pemVyIENvZGUgU2lnbmluZwIQJK6WGtDK
# x7hH+j+rd0tfiDANBglghkgBZQMEAgEFAKB8MBAGCisGAQQBgjcCAQwxAjAAMBkG
# CSqGSIb3DQEJAzEMBgorBgEEAYI3AgEEMBwGCisGAQQBgjcCAQsxDjAMBgorBgEE
# AYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDaHt3u9d2yPoY2iLSmEgVQKxh2ah8+Q39M
# pu0gzO60cDANBgkqhkiG9w0BAQEFAASCAYBxe0NA4En5Wbm0wrBAKHZJo6eMJQIn
# W39lhnb027wDxbTSRSpa7nvad+iC8Db15t98gV3fBARiThYcvWOM9LGcC4MNp1bw
# nMSAsyY+KpddEsPl40QGPuFYYzu+KsqNnNZvarvhsnOYsLfZ2A+qFpxjyKORp6UY
# /28irdMNIVt5D1+rm4zhq9gpWbk4u7ZruIGZ+Tyw18pErO/mf67wgyQ2e5wCrXXR
# NjUiI93IfOYXcrhiTppmfaRiwt2HzFSkwXBswbE1Cm5JgcFnuF39lcsbUeYCEYsF
# 3b4gbsWYC6miDsbjqDeD3I/atcTvzeNdnIUWiXcMfGqmRdDpHeTtkM5BBBnPPhrX
# Y2z1mOia+CDbu2POBocxTBE3IBZ8MBUf0WrlawcUVrfoeyncZ2mrT7QtYEnQY9fW
# 1GqZMMT2Rr057gimf3+A0S+C4jlSEXzujfZE/DDPC5+SlQ3Z+Lctwb9yJTJr75mF
# o2J0VRtLPpS0leXW3t8DxW+zdAsbPOu2Dqehghd2MIIXcgYKKwYBBAGCNwMDATGC
# F2IwghdeBgkqhkiG9w0BBwKgghdPMIIXSwIBAzEPMA0GCWCGSAFlAwQCAQUAMHcG
# CyqGSIb3DQEJEAEEoGgEZjBkAgEBBglghkgBhv1sBwEwMTANBglghkgBZQMEAgEF
# AAQgIu/fSL24Apu1y8yjvNbZ+wXY9SwYvLr05lZvDFBZuVMCEAQVx/ATyYdH/Dzw
# l7DBtkMYDzIwMjYxMjI4MTkwNDQ3WqCCEzowggbtMIIE1aADAgECAhAIT9wzT35F
# TtvDD4/5khg1MA0GCSqGSIb3DQEBCwUAMGkxCzAJBgNVBAYTAlVTMRcwFQYDVQQK
# Ew5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4RGlnaUNlcnQgVHJ1c3RlZCBHNCBU
# aW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYgMjAyNSBDQTEwHhcNMjYwODA1MDAw
# MDAwWhcNMzcxMTA0MjM1OTU5WjBjMQswCQYDVQQGEwJVUzEXMBUGA1UEChMORGln
# aUNlcnQsIEluYy4xOzA5BgNVBAMTMkRpZ2lDZXJ0IFNIQTI1NiBSU0E0MDk2IFRp
# bWVzdGFtcCBSZXNwb25kZXIgMjAyNiAxMIICIjANBgkqhkiG9w0BAQEFAAOCAg8A
# MIICCgKCAgEAtnum8sn+zUr41JtMZbP9OMYw+HwJDpG5xkIu/lqcfNYmMX81YmsU
# iHLbh9ykpeWBGKTLhYBrAN9Tdg/QEzG32XcObmgIblnr0CoQ3WSAeDZ6nH6X6VkF
# yYkJw3QBJREwvm4UhLzSxmwPA7cFKRTEOMsmEEj6qJk/dqLEAL+oQYuOwE2UuiX1
# Vnul8YReIyWd4kgLn9gq6LNXM0UplkR6jL/QHxmb6fMoGBJYbnaUI7XD6cKDpekK
# 2SVMld4iDbzeHDtOaaxldH5IxuNusQ69nd8/ZXEiB5Hbxj3RlK13cX1W4DlFXKdv
# /CEhM8Cj1vvlmvhNroyPdRGbbpBlgyf8Wdu5N6ByhFwURn0U6ozlPoxN22v+fviU
# hP+6DR547OZnpBMWDfei1f5sVGwiiW/KQTWOK97g+4RJpPzPNV4VYMAwO2jM2Aty
# 2QYPVmOQTJm0msuXnJrSbl2gf9JylpkJlWXqk1Q4LJsxz+TELoQCZIljbgvTJgoP
# U2R12ydv8i1UqL/adelA0y7U9Pmmtbze9Xx3rtajC5SzQd1jgfwAwsa90v9YcSPd
# meoyoBBA/27cCL237l5DTYYPDLQ4ON3OLTGWnvRb6jDrf/T75gMRfUzSLCBQfBus
# m9+mSWRlC/Df6S/e9Q8i13CuhzOT2Jx+V/nlbXM4QoBwlUAhelwwJT0CAwEAAaOC
# AZUwggGRMAwGA1UdEwEB/wQCMAAwHQYDVR0OBBYEFBTJY4owLtRK+26U8+bjQH71
# 7M3iMB8GA1UdIwQYMBaAFO9vU0rp5AZ8esrikFb2L9RJ7MtOMA4GA1UdDwEB/wQE
# AwIHgDAWBgNVHSUBAf8EDDAKBggrBgEFBQcDCDCBlQYIKwYBBQUHAQEEgYgwgYUw
# JAYIKwYBBQUHMAGGGGh0dHA6Ly9vY3NwLmRpZ2ljZXJ0LmNvbTBdBggrBgEFBQcw
# AoZRaHR0cDovL2NhY2VydHMuZGlnaWNlcnQuY29tL0RpZ2lDZXJ0VHJ1c3RlZEc0
# VGltZVN0YW1waW5nUlNBNDA5NlNIQTI1NjIwMjVDQTEuY3J0MF8GA1UdHwRYMFYw
# VKBSoFCGTmh0dHA6Ly9jcmwzLmRpZ2ljZXJ0LmNvbS9EaWdpQ2VydFRydXN0ZWRH
# NFRpbWVTdGFtcGluZ1JTQTQwOTZTSEEyNTYyMDI1Q0ExLmNybDAgBgNVHSAEGTAX
# MAgGBmeBDAEEAjALBglghkgBhv1sBwEwDQYJKoZIhvcNAQELBQADggIBAI3FOmEe
# nVIK35msCYB+fShAsWvSYvLBItoNdAgQ2jIqrGsVsluXMJU/+mRebBc52s6lbKAv
# OVPXaizmKkMLLflEEKDZQx4CkS2t8aHPjkXha3hYZ010htFa3dhNgmalH5vuWvh3
# tTCf4frTS7gPtGc4Z/xaPhQ2AB1mR8eEe/WbH0RWHvVIl6VwQ3+g5FKNfN2N/DWJ
# kf13w2H+2GfqEfbd35Ww8CvoYBjLNIDTadcPWdgsjsiOaK/7EsKJgLjUNIVgvcaF
# OLLQ/GlrA+0ZHJoFUbOr5SJN8zykPspXIXlpDJY/gqFUZRROeab9GVgmhbdOJcD/
# 63RhxPahFUGbckRONqMe6DYAv6/mOG0pWd3cPStsdcS7buj5DyniwRY8yooMH6pt
# x5vpP/pZzBPBeZD2U4IsthyxB5Jaa8qrOkB5z160TXiM5ADMspZ0TfD9MJoq0tFp
# FPssKRFhWeEDYPvcUuN7U7lvcdHl4ezQ3NT/7Ffs1sR1yh/LRbdZ3B3Vc6q2WmD8
# mDC0p9kzl2o73iVtS946IkEj7FkRsZGww1teYxERROC745xrtjvcw9ZyyUjHZWGR
# IpJeMNsPquCDf0fkyHtB+J4AiNZqCQk23rxh+KbpyMTNVKItJ5l92Svl20U9NbqM
# BOVYl1h54NEYLJq1/xHWFKPNK903zJZA9P2DMIIGtDCCBJygAwIBAgIQDcesVwX/
# IZkuQEMiDDpJhjANBgkqhkiG9w0BAQsFADBiMQswCQYDVQQGEwJVUzEVMBMGA1UE
# ChMMRGlnaUNlcnQgSW5jMRkwFwYDVQQLExB3d3cuZGlnaWNlcnQuY29tMSEwHwYD
# VQQDExhEaWdpQ2VydCBUcnVzdGVkIFJvb3QgRzQwHhcNMjUwNTA3MDAwMDAwWhcN
# MzgwMTE0MjM1OTU5WjBpMQswCQYDVQQGEwJVUzEXMBUGA1UEChMORGlnaUNlcnQs
# IEluYy4xQTA/BgNVBAMTOERpZ2lDZXJ0IFRydXN0ZWQgRzQgVGltZVN0YW1waW5n
# IFJTQTQwOTYgU0hBMjU2IDIwMjUgQ0ExMIICIjANBgkqhkiG9w0BAQEFAAOCAg8A
# MIICCgKCAgEAtHgx0wqYQXK+PEbAHKx126NGaHS0URedTa2NDZS1mZaDLFTtQ2oR
# jzUXMmxCqvkbsDpz4aH+qbxeLho8I6jY3xL1IusLopuW2qftJYJaDNs1+JH7Z+Qd
# SKWM06qchUP+AbdJgMQB3h2DZ0Mal5kYp77jYMVQXSZH++0trj6Ao+xh/AS7sQRu
# QL37QXbDhAktVJMQbzIBHYJBYgzWIjk8eDrYhXDEpKk7RdoX0M980EpLtlrNyHw0
# Xm+nt5pnYJU3Gmq6bNMI1I7Gb5IBZK4ivbVCiZv7PNBYqHEpNVWC2ZQ8BbfnFRQV
# ESYOszFI2Wv82wnJRfN20VRS3hpLgIR4hjzL0hpoYGk81coWJ+KdPvMvaB0WkE/2
# qHxJ0ucS638ZxqU14lDnki7CcoKCz6eum5A19WZQHkqUJfdkDjHkccpL6uoG8pbF
# 0LJAQQZxst7VvwDDjAmSFTUms+wV/FbWBqi7fTJnjq3hj0XbQcd8hjj/q8d6ylgx
# CZSKi17yVp2NL+cnT6Toy+rN+nM8M7LnLqCrO2JP3oW//1sfuZDKiDEb1AQ8es9X
# r/u6bDTnYCTKIsDq1BtmXUqEG1NqzJKS4kOmxkYp2WyODi7vQTCBZtVFJfVZ3j7O
# gWmnhFr4yUozZtqgPrHRVHhGNKlYzyjlroPxul+bgIspzOwbtmsgY1MCAwEAAaOC
# AV0wggFZMBIGA1UdEwEB/wQIMAYBAf8CAQAwHQYDVR0OBBYEFO9vU0rp5AZ8esri
# kFb2L9RJ7MtOMB8GA1UdIwQYMBaAFOzX44LScV1kTN8uZz/nupiuHA9PMA4GA1Ud
# DwEB/wQEAwIBhjATBgNVHSUEDDAKBggrBgEFBQcDCDB3BggrBgEFBQcBAQRrMGkw
# JAYIKwYBBQUHMAGGGGh0dHA6Ly9vY3NwLmRpZ2ljZXJ0LmNvbTBBBggrBgEFBQcw
# AoY1aHR0cDovL2NhY2VydHMuZGlnaWNlcnQuY29tL0RpZ2lDZXJ0VHJ1c3RlZFJv
# b3RHNC5jcnQwQwYDVR0fBDwwOjA4oDagNIYyaHR0cDovL2NybDMuZGlnaWNlcnQu
# Y29tL0RpZ2lDZXJ0VHJ1c3RlZFJvb3RHNC5jcmwwIAYDVR0gBBkwFzAIBgZngQwB
# BAIwCwYJYIZIAYb9bAcBMA0GCSqGSIb3DQEBCwUAA4ICAQAXzvsWgBz+Bz0RdnEw
# vb4LyLU0pn/N0IfFiBowf0/Dm1wGc/Do7oVMY2mhXZXjDNJQa8j00DNqhCT3t+s8
# G0iP5kvN2n7Jd2E4/iEIUBO41P5F448rSYJ59Ib61eoalhnd6ywFLerycvZTAz40
# y8S4F3/a+Z1jEMK/DMm/axFSgoR8n6c3nuZB9BfBwAQYK9FHaoq2e26MHvVY9gCD
# A/JYsq7pGdogP8HRtrYfctSLANEBfHU16r3J05qX3kId+ZOczgj5kjatVB+NdADV
# ZKON/gnZruMvNYY2o1f4MXRJDMdTSlOLh0HCn2cQLwQCqjFbqrXuvTPSegOOzr4E
# Wj7PtspIHBldNE2K9i697cvaiIo2p61Ed2p8xMJb82Yosn0z4y25xUbI7GIN/TpV
# fHIqQ6Ku/qjTY6hc3hsXMrS+U0yy+GWqAXam4ToWd2UQ1KYT70kZjE4YtL8Pbzg0
# c1ugMZyZZd/BdHLiRu7hAWE6bTEm4XYRkA6Tl4KSFLFk43esaUeqGkH/wyW4N7Oi
# gizwJWeukcyIPbAvjSabnf7+Pu0VrFgoiovRDiyx3zEdmcif/sYQsfch28bZeUz2
# rtY/9TCA6TD8dC3JE3rYkrhLULy7Dc90G6e8BlqmyIjlgp2+VqsS9/wQD7yFylIz
# 0scmbKvFoW2jNrbM1pD2T7m3XDCCBY0wggR1oAMCAQICEA6bGI750C3n79tQ4ghA
# GFowDQYJKoZIhvcNAQEMBQAwZTELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lD
# ZXJ0IEluYzEZMBcGA1UECxMQd3d3LmRpZ2ljZXJ0LmNvbTEkMCIGA1UEAxMbRGln
# aUNlcnQgQXNzdXJlZCBJRCBSb290IENBMB4XDTIyMDgwMTAwMDAwMFoXDTMxMTEw
# OTIzNTk1OVowYjELMAkGA1UEBhMCVVMxFTATBgNVBAoTDERpZ2lDZXJ0IEluYzEZ
# MBcGA1UECxMQd3d3LmRpZ2ljZXJ0LmNvbTEhMB8GA1UEAxMYRGlnaUNlcnQgVHJ1
# c3RlZCBSb290IEc0MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAv+aQ
# c2jeu+RdSjwwIjBpM+zCpyUuySE98orYWcLhKac9WKt2ms2uexuEDcQwH/MbpDgW
# 61bGl20dq7J58soR0uRf1gU8Ug9SH8aeFaV+vp+pVxZZVXKvaJNwwrK6dZlqczKU
# 0RBEEC7fgvMHhOZ0O21x4i0MG+4g1ckgHWMpLc7sXk7Ik/ghYZs06wXGXuxbGrzr
# yc/NrDRAX7F6Zu53yEioZldXn1RYjgwrt0+nMNlW7sp7XeOtyU9e5TXnMcvak17c
# jo+A2raRmECQecN4x7axxLVqGDgDEI3Y1DekLgV9iPWCPhCRcKtVgkEy19sEcypu
# kQF8IUzUvK4bA3VdeGbZOjFEmjNAvwjXWkmkwuapoGfdpCe8oU85tRFYF/ckXEaP
# ZPfBaYh2mHY9WV1CdoeJl2l6SPDgohIbZpp0yt5LHucOY67m1O+SkjqePdwA5EUl
# ibaaRBkrfsCUtNJhbesz2cXfSwQAzH0clcOP9yGyshG3u3/y1YxwLEFgqrFjGESV
# GnZifvaAsPvoZKYz0YkH4b235kOkGLimdwHhD5QMIR2yVCkliWzlDlJRR3S+Jqy2
# QXXeeqxfjT/JvNNBERJb5RBQ6zHFynIWIgnffEx1P2PsIV/EIFFrb7GrhotPwtZF
# X50g/KEexcCPorF+CiaZ9eRpL5gdLfXZqbId5RsCAwEAAaOCATowggE2MA8GA1Ud
# EwEB/wQFMAMBAf8wHQYDVR0OBBYEFOzX44LScV1kTN8uZz/nupiuHA9PMB8GA1Ud
# IwQYMBaAFEXroq/0ksuCMS1Ri6enIZ3zbcgPMA4GA1UdDwEB/wQEAwIBhjB5Bggr
# BgEFBQcBAQRtMGswJAYIKwYBBQUHMAGGGGh0dHA6Ly9vY3NwLmRpZ2ljZXJ0LmNv
# bTBDBggrBgEFBQcwAoY3aHR0cDovL2NhY2VydHMuZGlnaWNlcnQuY29tL0RpZ2lD
# ZXJ0QXNzdXJlZElEUm9vdENBLmNydDBFBgNVHR8EPjA8MDqgOKA2hjRodHRwOi8v
# Y3JsMy5kaWdpY2VydC5jb20vRGlnaUNlcnRBc3N1cmVkSURSb290Q0EuY3JsMBEG
# A1UdIAQKMAgwBgYEVR0gADANBgkqhkiG9w0BAQwFAAOCAQEAcKC/Q1xV5zhfoKN0
# Gz22Ftf3v1cHvZqsoYcs7IVeqRq7IviHGmlUIu2kiHdtvRoU9BNKei8ttzjv9P+A
# ufih9/Jy3iS8UgPITtAq3votVs/59PesMHqai7Je1M/RQ0SbQyHrlnKhSLSZy51P
# pwYDE3cnRNTnf+hZqPC/Lwum6fI0POz3A8eHqNJMQBk1RmppVLC4oVaO7KTVPeix
# 3P0c2PR3WlxUjG/voVA9/HYJaISfb8rbII01YBwCA8sgsKxYoA5AY8WYIsGyWfVV
# a88nq2x2zm8jLfR+cWojayL/ErhULSd+2DrZ8LaHlv1b0VysGMNNn3O3AamfV6pe
# KOK5lDGCA3wwggN4AgEBMH0waTELMAkGA1UEBhMCVVMxFzAVBgNVBAoTDkRpZ2lD
# ZXJ0LCBJbmMuMUEwPwYDVQQDEzhEaWdpQ2VydCBUcnVzdGVkIEc0IFRpbWVTdGFt
# cGluZyBSU0E0MDk2IFNIQTI1NiAyMDI1IENBMQIQCE/cM09+RU7bww+P+ZIYNTAN
# BglghkgBZQMEAgEFAKCB0TAaBgkqhkiG9w0BCQMxDQYLKoZIhvcNAQkQAQQwHAYJ
# KoZIhvcNAQkFMQ8XDTI2MTIyODE5MDQ0N1owKwYLKoZIhvcNAQkQAgwxHDAaMBgw
# FgQUUdmr2gNJc9hPQmaspIJI5rNpxDkwLwYJKoZIhvcNAQkEMSIEIFZu4yi7IyaR
# HN4WQ1bEcDe3zetAPKcMwXeYe+tH5aBKMDcGCyqGSIb3DQEJEAIvMSgwJjAkMCIE
# IC2gnaf0Ex+f5y22xebpyWVnVa8EPx6nQswNISDhQev8MA0GCSqGSIb3DQEBAQUA
# BIICAEi25DM7i0z5d83GKozMi1zrewvPq4/BffeHf9ZsF7pWJ50PkhIOTA2hVTr4
# B6J7GW1k4Zuh9IAVZo1wsrFDTzHFeqJRcR1AU4OL8wYl7Yt42jfgL2iQm+ddtC8C
# +VnQ6s4+wIz3Vq0nmXh1eG6yrx8Ycas3VDeSZxOb2fmE+fJVpLhWe+6o4UcsuJKQ
# ygAF6tGBwg1xptioWDwJ/AfdePihoFUdUU5AaQKpzpwotKE1F2ajwA6+ZnKlD03H
# flprrG6os5nGArsRfjjhvftBt4g0PWgbPL1wQNNcxXVyPHpIymJA1GWEE3Zw3jnI
# XNA14i+nS0PfEzjrYny/gwnBzCiRWGH6PmsrkocjfUpnX7GhLQZ34bL85JybRt+y
# 3ILZMEdHuSNyNPpTbEBXwvkYk19F+X3yA7JP8UM+2N9VLUgy67y/P9CA++CJEtWp
# /nE7ZmDU0vjUgfHhBsk9OvAX0Ml1Aj5mmvN463pGM6adM6dzbbu6wVcJHz9Nro96
# iioHy39e9cWLMsUq77ixsUghRTxuxJ8Eoh2D4PagLr/q5QxGAHxHJN+vY192/1r+
# MdDEj65hldCBznzTohRR9fNFjFF90jSAbBeZ4f3qrTGza283aW6JCmr6zddLL9Kh
# yaO7AaYO1k22+3M1NyCxXf8EInEzlVL1VXLECinX6GLSfVfE
# SIG # End signature block
