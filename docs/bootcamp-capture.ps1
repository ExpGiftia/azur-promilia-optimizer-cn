# Boot Camp Windows 侧证据采集（只读）
# 用法：
#   powershell -ExecutionPolicy Bypass -File .\bootcamp-capture.ps1
#   powershell -ExecutionPolicy Bypass -File .\bootcamp-capture.ps1 -WatchMinutes 10 -Screenshot
# 产物：桌面 promilia-bootcamp-<时间戳>\

param(
    [string]$OutDir = "",
    [int]$WatchMinutes = 0,
    [switch]$Screenshot
)

$ErrorActionPreference = "Continue"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $OutDir = Join-Path ([Environment]::GetFolderPath("Desktop")) "promilia-bootcamp-$stamp"
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log = Join-Path $OutDir "capture.log"

function Say($msg) {
    $line = "{0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $msg
    $line | Tee-Object -FilePath $log -Append
}
function Dump($name, $script) {
    $path = Join-Path $OutDir $name
    try { & $script *>&1 | Out-File -FilePath $path -Encoding utf8 } catch { "ERROR: $_" | Out-File $path -Encoding utf8 }
}

Say "evidence dir: $OutDir"

# ---------- 系统与硬件 ----------
Dump "systeminfo.txt" { systeminfo }
Dump "computer.json" {
    Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer,Model,SystemFamily,TotalPhysicalMemory |
        ConvertTo-Json -Depth 3
    Get-CimInstance Win32_BIOS | Select-Object Manufacturer,SMBIOSBIOSVersion,ReleaseDate | ConvertTo-Json -Depth 3
    Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors,MaxClockSpeed | ConvertTo-Json -Depth 3
    Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,OSArchitecture,InstallDate | ConvertTo-Json -Depth 3
    Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion,DriverDate,AdapterRAM,VideoProcessor |
        ConvertTo-Json -Depth 3
}
Dump "boot-and-security.txt" {
    "== bcdedit =="; bcdedit /enum firmware 2>&1
    "== device guard / core isolation =="
    Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard -ErrorAction SilentlyContinue |
        Select-Object VirtualizationBasedSecurityStatus,SecurityServicesRunning,SecurityServicesConfigured | Format-List
    "== hypervisor =="
    Get-CimInstance Win32_ComputerSystem | Select-Object HypervisorPresent | Format-List
    "== defender =="
    Get-MpComputerStatus -ErrorAction SilentlyContinue |
        Select-Object AntivirusEnabled,RealTimeProtectionEnabled,AMServiceEnabled,IsTamperProtected | Format-List
    "== power =="; powercfg /getactivescheme
}
Dump "drivers.csv" { driverquery /v /fo csv }
Dump "signed-drivers-gpu.csv" {
    Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue |
        Where-Object { $_.DeviceName -match "AMD|Radeon|NVIDIA|Intel.*Graphics|Apple" } |
        Select-Object DeviceName,DriverVersion,DriverDate,Manufacturer,InfName | ConvertTo-Csv -NoTypeInformation
}

# ---------- ACE ----------
Dump "ace.json" {
    $roots = @("$env:ProgramFiles\AntiCheatExpert", "${env:ProgramFiles(x86)}\AntiCheatExpert",
               "$env:ProgramData\AntiCheatExpert", "$env:SystemRoot\System32\drivers")
    $items = @()
    foreach ($r in $roots) {
        if (Test-Path $r) {
            Get-ChildItem $r -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match "ACE|AntiCheat" } |
                ForEach-Object {
                    $h = $null
                    try { $h = (Get-FileHash $_.FullName -Algorithm SHA256).Hash } catch {}
                    $items += [pscustomobject]@{
                        Path = $_.FullName
                        Size = $_.Length
                        FileVersion = $_.VersionInfo.FileVersion
                        ProductVersion = $_.VersionInfo.ProductVersion
                        SHA256 = $h
                    }
                }
        }
    }
    $items | ConvertTo-Json -Depth 4
}
Dump "ace-services.txt" {
    Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match "ACE|AntiCheat" } |
        Select-Object Name,Status,StartType,DisplayName | Format-Table -AutoSize
    foreach ($s in @("ACE-BASE", "ACE-CORE", "ACE-Service64", "AntiCheatExpert Service")) {
        "== sc query $s =="
        sc.exe query $s 2>&1
    }
}

# ---------- 游戏 ----------
$gameRoots = @("C:\AzurPromilia", "D:\AzurPromilia", "E:\AzurPromilia",
               "$env:ProgramFiles\AzurPromilia", "${env:ProgramFiles(x86)}\AzurPromilia")
$exe = $null
foreach ($r in $gameRoots) {
    $c = Join-Path $r "AzurPromilia_Game\AzurPromilia.exe"
    if (Test-Path $c) { $exe = $c; break }
}
if (-not $exe) {
    foreach ($d in Get-PSDrive -PSProvider FileSystem) {
        $c = Join-Path $d.Root "AzurPromilia\AzurPromilia_Game\AzurPromilia.exe"
        if (Test-Path $c) { $exe = $c; break }
    }
}
Dump "game.json" {
    if ($exe) {
        $fi = Get-Item $exe
        [pscustomobject]@{
            Exe = $exe
            Size = $fi.Length
            FileVersion = $fi.VersionInfo.FileVersion
            ProductVersion = $fi.VersionInfo.ProductVersion
            LastWrite = $fi.LastWriteTime
            SHA256 = (Get-FileHash $exe -Algorithm SHA256).Hash
        } | ConvertTo-Json -Depth 3
    } else { "AzurPromilia.exe not found in common roots" }
}

$logs = @()
foreach ($r in $gameRoots) {
    $c = Join-Path $r "AppData\logs\main.log"
    if (Test-Path $c) { $logs += $c }
    $c2 = Join-Path $r "AzurPromilia_Game\AppData\logs\main.log"
    if (Test-Path $c2) { $logs += $c2 }
}
if ($logs.Count -gt 0) {
    $i = 0
    foreach ($l in $logs) {
        Copy-Item $l (Join-Path $OutDir ("launcher-main-{0}.log" -f $i)) -Force
        $i++
    }
} else {
    "no main.log found" | Out-File (Join-Path $OutDir "launcher-logs.txt") -Encoding utf8
}

# ---------- 采样 ----------
function Snapshot($tag) {
    $path = Join-Path $OutDir ("process-{0}.txt" -f $tag)
    Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessName -match "Azur|ACE|AntiCheat|launcher|winedevice" } |
        Select-Object Id,ProcessName,CPU,WorkingSet,StartTime,Path |
        Format-Table -AutoSize | Out-File $path -Encoding utf8
}
Snapshot "now"

function Grab($tag) {
    if (-not $Screenshot) { return }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $b = [System.Windows.Forms.SystemInformation]::VirtualScreen
        $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
        $bmp.Save((Join-Path $OutDir ("screen-{0}.png" -f $tag)), [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $bmp.Dispose()
    } catch { Say "screenshot failed: $_" }
}
Grab "now"

if ($WatchMinutes -gt 0) {
    Say "watching for $WatchMinutes minute(s); start the game now."
    $end = (Get-Date).AddMinutes($WatchMinutes)
    $n = 0
    while ((Get-Date) -lt $end) {
        $n++
        $tag = "{0:HHmmss}-{1:d3}" -f (Get-Date), $n
        Snapshot $tag
        Grab $tag
        Start-Sleep -Seconds 5
    }
    Say "watch finished."
    Snapshot "after"
    Grab "after"
}

# ---------- 最近事件 ----------
Dump "events-ace.txt" {
    $since = (Get-Date).AddHours(-2)
    Get-WinEvent -FilterHashtable @{ LogName = "System"; StartTime = $since } -ErrorAction SilentlyContinue |
        Where-Object { $_.ProviderName -match "Service Control Manager|ACE|AntiCheat" -or $_.Message -match "ACE|AntiCheat" } |
        Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,Message |
        Format-List
}
Dump "events-app.txt" {
    $since = (Get-Date).AddHours(-2)
    Get-WinEvent -FilterHashtable @{ LogName = "Application"; StartTime = $since } -ErrorAction SilentlyContinue |
        Where-Object { $_.Message -match "Azur|Promilia|ACE|AntiCheat" } |
        Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,Message |
        Format-List
}

Say "done. evidence dir: $OutDir"
Write-Host "`nEvidence written to: $OutDir" -ForegroundColor Green
