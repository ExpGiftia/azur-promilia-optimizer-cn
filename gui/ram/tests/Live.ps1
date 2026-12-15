# Elevated integration fixture. Force an occupied preference, mount only on a newly selected free letter. No scheduled tasks or installed state.
$ErrorActionPreference = 'Stop'
$dir = Split-Path $PSScriptRoot
$backend = Join-Path $dir 'RamCache.ps1'
$errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($backend,[ref]$null,[ref]$errors)
if ($errors) { throw $errors[0] }
foreach ($node in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]},$false)) {
    . ([scriptblock]::Create($node.Extent.Text))
}
$imdisk = Join-Path $env:SystemRoot 'System32\imdisk.exe'
$ramdyn = Join-Path $dir 'RamDyn.exe'
$ramdynHash = '97E29F5CF28115726A480C5A2289D0C7CDA7ECA10BEE85AB92C6B782971DBE85'
$root = Join-Path $env:TEMP ('RamLive-' + [guid]::NewGuid())
[IO.Directory]::CreateDirectory($root) | Out-Null
$stateFile = Join-Path $root 'state.json'
$log = Join-Path $root 'activity.log'
$report = Join-Path $root 'test.txt'
function Note($text) { Add-Content -LiteralPath $report -Value $text -Encoding UTF8 }
# This fixture owns only a synthetic client in $root. Real game paths are never discovered.
function RunningGame { return $false }
$cache = Join-Path $root 'ShaderProgramCodeCache'
$entry = [pscustomobject]@{path=$cache;target='D:\AzurShader\0';backup=($cache+'.azur-ram-backup');hadOriginal=$true}
$s = [pscustomobject]@{letter='D';sizeMB=1024;diskType='dynamic';entries=@($entry)}
$owned = $false
try {
    if (!(Test-Path 'D:\')) { throw 'Fixture requires an occupied D: drive' }
    $reserved = @(Get-OccupiedLetters)
    if (!(Test-Path $imdisk)) { throw 'Requires an existing ImDisk installation' }
    [IO.Directory]::CreateDirectory($cache) | Out-Null
    [IO.File]::WriteAllText("$cache\original.spcb",'original')
    for ($round=1; $round -le 2; $round++) {
        $s.letter = 'D'
        $entry.target = 'D:\AzurShader\0'
        if ($round -eq 1) { EnsureDisk $s -NewInstallation }
        else {
            if ([IO.DriveInfo]::new('D').VolumeLabel -eq 'AzurShaderRAM') { throw 'Fixture needs a non-RAM drive' }
            EnsureDisk $s
        }
        if ($s.letter -in $reserved -or $entry.target -ne ($s.letter + ':\AzurShader\0')) { throw 'invalid fallback mapping' }
        $owned = $true
        Note "PASS mount $round on $($s.letter): instead of occupied D:"
        PrepareLinks $s
        [IO.File]::WriteAllText("$cache\new.spcb",'test')
        if ([IO.File]::ReadAllText(($entry.target+'\new.spcb')) -ne 'test') { throw 'redirect failed' }
        Note "PASS redirected write $round"
        $probe = ($entry.target+'\foreign.txt')
        [IO.File]::WriteAllText($probe,'fixture')
        $rejected = $false
        try { Assert-DetachSafe $s } catch { $rejected = $true }
        if (!$rejected) { throw 'unexpected file accepted' }
        [IO.File]::Delete($probe)
        Note "PASS foreign file blocked $round"
        RestoreLinks $s
        if ([IO.File]::ReadAllText("$cache\original.spcb") -ne 'original') { throw 'restore failed' }
        DetachDisk $s
        $owned = $false
        Note "PASS restore and release $round"
        Start-Sleep -Seconds 2
    }
    Note 'DONE'
} catch {
    Note ("FAIL " + $_.Exception.Message + " " + $_.ScriptStackTrace)
    throw
} finally {
    if ($owned) { RestoreLinks $s; DetachDisk $s }
}
