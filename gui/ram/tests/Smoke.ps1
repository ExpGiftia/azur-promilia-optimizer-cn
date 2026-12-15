# Offline fixture. No elevation, real mount, scheduled tasks or game files.
$ErrorActionPreference = 'Stop'
$backend = Join-Path (Split-Path $PSScriptRoot) 'RamCache.ps1'
$errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($backend,[ref]$null,[ref]$errors)
if ($errors) { throw $errors[0] }
foreach ($node in $ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]},$false)) {
    . ([scriptblock]::Create($node.Extent.Text))
}
function Check($ok,$name) {
    if (!$ok) { throw "FAIL $name" }
    Write-Output "PASS $name"
}
function Reject([scriptblock]$operation,$name,$match='.') {
    $problem = ''
    try { & $operation | Out-Null } catch { $problem = $_.Exception.Message }
    Check ($problem -match $match) "$name ($problem)"
}
$original = $env:TEMP
$root = Join-Path $original ('AzurSmoke-' + [guid]::NewGuid())
[IO.Directory]::CreateDirectory($root) | Out-Null
$stateFile = Join-Path $root 'state.json'
$sid = 'test'
$env:TEMP = $root
try {
    $pool = @(68..90 | ForEach-Object { [string][char]$_ })
    Check ((Select-FreeLetter @('D','Y')) -eq 'R') 'prefer free R'
    Check ((Select-FreeLetter ($pool | Where-Object { $_ -ne 'Z' })) -eq 'Z') 'only free drive'
    Reject { Select-FreeLetter $pool } 'all letters occupied'
    $busy = @('D','E','r','S','Y','Z')
    $choices = @(1..100 | ForEach-Object { Select-FreeLetter $busy })
    Check (!($choices | Where-Object { $_ -in $busy -or $_ -notin $pool })) 'random allocations exclude busy drives'
    Check ((@($choices | Select-Object -Unique)).Count -gt 1) 'random allocation varies'
    Check (!(Test-LiveProcess ([pscustomobject]@{Threads=@();HandleCount=0}))) 'terminated process'
    Check (Test-LiveProcess ([pscustomobject]@{Threads=@(1);HandleCount=0})) 'active process'
    Check (Test-LiveProcess ([pscustomobject]@{Threads=@();HandleCount=1})) 'unknown process'
    $fixture = Join-Path $root 'RamCache.ps1'
    $source = [IO.File]::ReadAllText($backend)
    $unique = 'Fixture-' + [guid]::NewGuid()
    $source = $source.Replace('AzurPromiliaRamCache',$unique).Replace('$env:ProgramData','$env:TEMP')
    [IO.File]::WriteAllText($fixture,$source,[Text.UTF8Encoding]::new($true))
    $gate = [Threading.Mutex]::new($true, ('Global\' + $unique + '-' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value))
    try {
        $reply = & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $fixture -Action StopDisk -NoPause -NativeReport
        Check ($LASTEXITCODE -ne 0 -and [IO.File]::ReadAllText("$root\result.txt").Contains('其他缓存操作')) 'concurrent writer rejected'
    } finally { $gate.ReleaseMutex(); $gate.Dispose() }
    $imdisk = "$PSHOME\powershell.exe"
    $watch = [Diagnostics.Stopwatch]::StartNew()
    Reject { InvokeImDisk '-NoProfile -Command "Start-Sleep -Seconds 30"' 1 } 'timeout' 'ImDisk.*1'
    Check ($watch.Elapsed.TotalSeconds -lt 7) 'bounded wait'
    $out = InvokeImDisk '-NoProfile -Command "[Console]::Out.Write((''a'' * 100000)); [Console]::Error.Write((''b'' * 100000)); exit 7"' 10
    Check ($out.ExitCode -eq 7 -and $out.Output.Length -ge 200000) 'large stdout and stderr plus nonzero exit'
    $entries = @()
    foreach ($region in 'manjuu\AzurPromilia','YostarJP\AzurPromiliaJP') {
        $path = Join-Path $root "$region\ShaderProgramCodeCache"
        [IO.Directory]::CreateDirectory($path) | Out-Null
        [IO.File]::WriteAllText("$path\keep.spcb",'original')
        $entries += [pscustomobject]@{path=$path;target=('Q:\AzurShader\'+$entries.Count);backup=($path+'.azur-ram-backup');hadOriginal=$true}
    }
    $s = [pscustomobject]@{entries=$entries;letter='Q';sid=$sid;sizeMB=1024;diskType='dynamic'}
    SaveState $s
    SaveState $s
    Check ((GetState).entries.Count -eq 2) 'atomic state round trip'
    foreach ($bad in 'C:\Windows','Q:\AzurShader\..\Other') {
        $s.entries[0].target = $bad
        SaveState $s
        Reject { GetState } 'bad target'
    }
    $s.entries[0].target='Q:\AzurShader\0'
    & {
        function Get-OccupiedLetters { 'Q' }
        function RunningGame { $false }
        function Log($message) {}
        Reject { Update-MountLetter $s 'Q' } 'late drive conflict'
        Update-MountLetter $s 'T'
        $updated = GetState
        Check ($updated.letter -eq 'T' -and $updated.entries[0].target -eq 'T:\AzurShader\0' -and $updated.entries[1].target -eq 'T:\AzurShader\1') 'persist all remapped regions'
    }
    $s | Add-Member releaseWhenIdle 'false'
    SaveState $s
    Reject { GetState } 'malformed release flag'
    $s.PSObject.Properties.Remove('releaseWhenIdle')
    $s.entries=@($entries[0])
    SaveState $s
    Check ((GetState).entries.Count -eq 1) 'one installed region'
    $s.entries=$entries
    $s.sizeMB=9000
    SaveState $s
    Reject { GetState } 'invalid size'
    $s.sizeMB=1024
    [IO.File]::WriteAllText($stateFile,'{')
    Reject { GetState } 'truncated state'
    for ($i=0;$i -lt 2;$i++) { $entries[$i].target = Join-Path $root "disk\$i" }
    function RunningGame { return $true }
    Reject { PrepareLinks $s } 'game started'
    function RunningGame { return $false }
    PrepareLinks $s
    PrepareLinks $s
    Check ((Get-Item $entries[0].path).LinkType -eq 'Junction') 'repeat migration'
    [IO.File]::WriteAllText(($entries[1].path+'\new.spcb'),'ram')
    Check ([IO.File]::Exists(($entries[1].target+'\new.spcb'))) 'junction write'
    [IO.Directory]::Move($entries[1].backup, "$root\saved")
    Reject { RestoreLinks $s } 'missing second backup'
    Check ((Get-Item $entries[0].path).LinkType -eq 'Junction') 'no partial restore'
    [IO.Directory]::Move("$root\saved",$entries[1].backup)
    RestoreLinks $s
    RestoreLinks $s
    Check ([IO.File]::ReadAllText(($entries[0].path+'\keep.spcb')) -eq 'original') 'idempotent restore'
    [IO.Directory]::Move($entries[0].path,$entries[0].backup)
    RestoreLinks $s
    Check ([IO.File]::Exists(($entries[0].path+'\keep.spcb'))) 'interrupted move'
    [IO.Directory]::CreateDirectory($entries[1].backup) | Out-Null
    Reject { PrepareLinks $s } 'existing backup'
    [IO.Directory]::Delete($entries[1].backup)
    New-Item -ItemType Junction -Path $entries[1].backup -Target "$root\disk" | Out-Null
    Reject { PrepareLinks $s } 'foreign backup junction'
    [IO.Directory]::Delete($entries[1].backup)
    [IO.Directory]::Delete($entries[0].target)
    New-Item -ItemType Junction -Path $entries[0].target -Target $entries[1].target | Out-Null
    Reject { PrepareLinks $s } 'nested target redirect'
    RestoreLinks $s
    Check ([IO.File]::Exists(($entries[1].path+'\keep.spcb'))) 'rollback after failed link'
} finally {
    $env:TEMP = $original
    if ([IO.Path]::GetDirectoryName($root) -eq $original.TrimEnd('\') -and [IO.Path]::GetFileName($root) -match '^AzurSmoke-[0-9a-f-]{36}$') {
        foreach ($e in $entries) {
            foreach ($p in $e.path,$e.backup,$e.target) {
                if ($p.StartsWith($root+'\') -and (Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue).LinkType -eq 'Junction') { [IO.Directory]::Delete($p) }
            }
        }
        [IO.Directory]::Delete($root,$true)
    }
}
