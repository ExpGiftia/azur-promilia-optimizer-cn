# Works offline. Use -Native only on Windows with a verified v2.3.1 signed release.
param([Parameter(Mandatory)][string]$Archive, [switch]$Native)
$ErrorActionPreference='Stop'
$zipPath=(Resolve-Path -LiteralPath $Archive).Path
. (Join-Path $PSScriptRoot '../native/MirrorUpdate.ps1')
function RejectPackage {
    $rejected=$false
    try { $null=VerifyPackage $fixture } catch { $rejected=$true }
    if(!$rejected) { throw 'unexpected package acceptance' }
}
function ExpectCode([int]$expected,[string]$arg='--verify-package') {
    $proc=Start-Process -FilePath $binary -ArgumentList $arg -PassThru
    if(!$proc.WaitForExit(30000)){ $proc.Kill(); throw 'startup timeout' }
    if($proc.ExitCode -ne $expected){throw "expected $expected, got $($proc.ExitCode)"}
}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('CN-integrity-'+[guid]::NewGuid().ToString('N'))
try {
    [IO.Compression.ZipFile]::ExtractToDirectory($zipPath,$fixture)
    $files=VerifyPackage $fixture
    $binary=Join-Path $fixture 'Optimizer.exe'
    if($Native) {
        if([Diagnostics.FileVersionInfo]::GetVersionInfo($binary).ProductVersion -ne '2.3.1'){throw 'wrong release'}
        ExpectCode 0
        ExpectCode 0 '"--verify-package"'
        ExpectCode 0 '--verify-package '
        ExpectCode 0 '--ram-cache-smoke'
    }
    foreach($name in 'SHA256SUMS.txt','SHA256SUMS.txt.p7s','Optimizer.exe','AzurPromilia-CodeSigning.cer'){
        $file=Join-Path $fixture $name
        $original=[IO.File]::ReadAllBytes($file)
        [IO.File]::Delete($file)
        RejectPackage
        if($Native -and $name -like 'SHA256SUMS*'){ExpectCode 13; ExpectCode 13 '--ram-cache-smoke'}
        [IO.File]::WriteAllBytes($file,[byte[]]@(1,2,3))
        RejectPackage
        $at=[int]($original.Length/2)
        $original[$at]=$original[$at] -bxor 1
        [IO.File]::WriteAllBytes($file,$original)
        RejectPackage
        if($Native -and $name -like 'SHA256SUMS*'){ExpectCode 13}
        $original[$at]=$original[$at] -bxor 1
        [IO.File]::WriteAllBytes($file,$original)
        $null=VerifyPackage $fixture
    }
    # A valid signature under an unrelated temporary key must never establish trust.
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        $rsa=[Security.Cryptography.RSA]::Create(2048)
        try {
            $request=[Security.Cryptography.X509Certificates.CertificateRequest]::new(
                'CN=Offline negative fixture',$rsa,[Security.Cryptography.HashAlgorithmName]::SHA256,
                [Security.Cryptography.RSASignaturePadding]::Pkcs1)
            $tempCert=$request.CreateSelfSigned([DateTimeOffset]::UtcNow.AddMinutes(-1),[DateTimeOffset]::UtcNow.AddHours(1))
            $sigFile=Join-Path $fixture 'SHA256SUMS.txt.p7s'
            $saved=[IO.File]::ReadAllBytes($sigFile)
            $list=[IO.File]::ReadAllBytes((Join-Path $fixture 'SHA256SUMS.txt'))
            $other=[Security.Cryptography.Pkcs.SignedCms]::new([Security.Cryptography.Pkcs.ContentInfo]::new($list),$true)
            $other.ComputeSignature([Security.Cryptography.Pkcs.CmsSigner]::new($tempCert))
            $other.CheckSignature($true)
            [IO.File]::WriteAllBytes($sigFile,$other.Encode())
            RejectPackage
            if($Native){ExpectCode 13}
            [IO.File]::WriteAllBytes($sigFile,$saved)
            $null=VerifyPackage $fixture
            'PASS unrelated valid CMS rejected'
        } finally { if($tempCert){$tempCert.Dispose()}; $rsa.Dispose() }
    }
    $foreign=Join-Path $fixture 'unexpected.dll'
    [IO.File]::WriteAllText($foreign,'fixture')
    RejectPackage
    [IO.File]::Delete($foreign)
    $null=VerifyPackage $fixture
    if($Native){ExpectCode 0}
    "PASS $($files.Count) files, missing/truncated/changed contents, extra file, restore (native=$Native)"
} finally {
    if([IO.Directory]::Exists($fixture)){ [IO.Directory]::Delete($fixture,$true) }
}
