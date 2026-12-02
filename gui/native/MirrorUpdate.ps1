param([string]$Current,[ValidateSet('cn','en')]$Package,[int]$Manual,[int]$Ui)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$ProgressPreference='SilentlyContinue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,System.IO.Compression.FileSystem,System.Security
function T($en,$cn){if($Ui -eq 0){$en}else{$cn}}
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
function OpenRelease {Start-Process $release}
function RunUpdate {
    $release='https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases'
    $channel=if($Current -match '-(beta|rc)\.'){'beta'}elseif($Current -match '-alpha\.'){'alpha'}else{'stable'}
    try{
        $data=Latest ''
        $latest=VersionKey $data.version_name
        $newer=[string]::CompareOrdinal($latest,(VersionKey $Current)) -gt 0
        $release+='/tag/'+$data.version_name
    }catch{
        if($Manual -and [Windows.Forms.MessageBox]::Show((T 'Update check failed. Open GitHub Releases?' '检查更新失败。打开 GitHub 发布页？'),'MirrorChyan','YesNo') -eq 'Yes'){OpenRelease}
        return
    }
    if(!$newer){
        if($Manual){[void][Windows.Forms.MessageBox]::Show((T "Up to date ($Current)." "已是当前通道的最新版本（$Current）。"),'MirrorChyan')}
        return
    }
    $form=[Windows.Forms.Form]::new()
    $form.Text="MirrorChyan · $($data.version_name)"
    $form.StartPosition='CenterScreen';$form.ClientSize=[Drawing.Size]::new(500,265)
    $form.FormBorderStyle='FixedDialog';$form.MaximizeBox=$false
    $notes=[Windows.Forms.TextBox]::new();$notes.Multiline=$true;$notes.ReadOnly=$true;$notes.ScrollBars='Vertical';$notes.SetBounds(12,12,476,130);$notes.Text=[string]$data.release_note
    $label=[Windows.Forms.Label]::new();$label.SetBounds(12,151,476,24);$label.Text=T 'MirrorChyan CDK (optional, used for this download only)' 'Mirror酱 CDK（选填，仅用于本次下载）'
    $box=[Windows.Forms.TextBox]::new();$box.UseSystemPasswordChar=$true;$box.SetBounds(12,177,476,28)
    $mirror=[Windows.Forms.Button]::new();$mirror.SetBounds(12,218,245,32);$mirror.Text=T 'Install full package to a new folder' '将完整包安装到新目录';$mirror.DialogResult='OK'
    $github=[Windows.Forms.Button]::new();$github.SetBounds(270,218,218,32);$github.Text='GitHub Releases';$github.DialogResult='Retry'
    $form.Controls.AddRange(@($notes,$label,$box,$mirror,$github))
    try{
        $choice=$form.ShowDialog()
        if($choice -eq 'Retry'){OpenRelease;return}
        if($choice -ne 'OK'){return}
        if(!$box.Text.Trim()){OpenRelease;return}
        $download=Latest $box.Text.Trim()
        if(!$download.url -or $download.version_name -cne $data.version_name){throw 'download unavailable'}
        $picker=[Windows.Forms.FolderBrowserDialog]::new()
        try{
            $picker.Description=T 'Choose the parent folder for the new version' '请选择新版的存放位置，工具将在其中创建独立目录'
            if($picker.ShowDialog() -eq 'OK'){InstallFull $download $picker.SelectedPath}
        }finally{$picker.Dispose()}
    }catch{
        $message = switch ($_.Exception.Message) {
            'destination exists' { T 'This version already has a folder at that location. Choose a different location next time.' '所选位置已有同名版本目录，请重试并选择其他位置。' }
            'download digest' { T 'The downloaded ZIP failed its SHA-256 check.' '下载的 ZIP 未通过 SHA-256 校验。' }
            default { T 'Could not download or verify the update. Check your CDK and network connection.' '下载或校验失败，请检查 CDK 和网络连接。' }
        }
        if([Windows.Forms.MessageBox]::Show(($message + (T ' Open GitHub Releases?' ' 打开 GitHub 发布页？')),'MirrorChyan','YesNo') -eq 'Yes'){OpenRelease}
    }finally{$box.Clear();$form.Dispose()}
}
if($MyInvocation.InvocationName -ne '.'){RunUpdate}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBm7rdjg9jqCoFH
# MHSoturJ4cDlEtnn1zSbOpsETsIHO6CCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCDP5WR30uOLmqLKP/0wK2T+
# nCleUYfmEsW4Z4ipCErL6TANBgkqhkiG9w0BAQEFAASCAYDO4dAtHLw5EN166gAg
# AOAyizZuiFLH+j6JAlw2EBBjGAS42nGjefLWLHv8BvnLVct+CBfNDamA2f0IjZZF
# F+CLAy4c3hL2B8Rua8hS3vtATBqB9OuFYdjVHDQV7gTOBSRBNYMbns1ZM4e2boto
# UYnHBA2nV0JSQ8BcglvZb4ETDshSAigBpMHy2mz77TjTDjKp12NBkT97TZx30+3u
# gbebMSCPMbdS3XeqoUpLGBCkHkUpwJ7N4TsyAgq37X70UObaj37FTTGmOk87Fw6p
# DX58HMl+bWxTovPqqkCWcrLK+lvUzelfuaXO5djna0lCm4rGZGlD3FTOLz7N2gIm
# wrChxZJi+pSNWZsilPAlnBqO2ny3KJu/bDFb0BbNQ0u3rcIS6Ocq6w6/JxwBVoLO
# hkwJqQuyX9S90jPeNhQTT2//Ay+sgE64wmw6kwKa7ifQZyFJ/JdTMrRTFP6j2M/A
# eoz4XbsR2yPZeHA2smSHPYfcE2jTO8QO+O6ifnlET3SpBbQ=
# SIG # End signature block
