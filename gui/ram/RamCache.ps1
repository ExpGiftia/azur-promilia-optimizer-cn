# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
[CmdletBinding()]
param(
    [ValidateSet('Menu','Setup','Rebuild','Clean','Restore','Status','ArmRelease','StartDisk','StopDisk')]
    [string]$Action = 'Menu',
    [int]$SizeMB = 1024,
    [string]$CallerSid = '',
    [switch]$Force,
    [switch]$NoPause,
    [switch]$NativeReport,
    [switch]$Manual
)
$ErrorActionPreference = 'Stop'
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$appDir = Join-Path (Join-Path $env:ProgramData 'AzurPromiliaRamCache') $sid
$stateFile = Join-Path $appDir 'state.json'
$installedScript = Join-Path $appDir 'RamCache.ps1'
$mountTask = 'AzurPromilia-RamCache-' + $sid
$cleanTask = 'AzurPromilia-RamCache-Clean-' + $sid
$imdisk = Join-Path $env:SystemRoot 'System32\imdisk.exe'
$ramdyn = Join-Path $appDir 'RamDyn.exe'
$ramdynHash = '97E29F5CF28115726A480C5A2289D0C7CDA7ECA10BEE85AB92C6B782971DBE85'
$log = Join-Path $appDir 'activity.log'

function Report([string]$message) {
    Write-Host $message
    if ($reportWriter) { $reportWriter.WriteLine($message) }
}
function Log([string]$message) {
    try {
        New-Item -ItemType Directory -Path $appDir -Force | Out-Null
        Add-Content -LiteralPath $log -Value ('[{0}] {1}' -f (Get-Date -Format s), $message) -Encoding UTF8
    } catch { Write-Verbose ('日志写入失败：' + $_.Exception.Message) }
}
function ProtectAppDir {
    New-Item -ItemType Directory -Path $appDir -Force | Out-Null
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true, $false)
    $inherit = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $propagate = [Security.AccessControl.PropagationFlags]::None
    $allow = [Security.AccessControl.AccessControlType]::Allow
    foreach ($account in 'S-1-5-18','S-1-5-32-544') {
        $rule = [Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]::new($account), 'FullControl', $inherit, $propagate, $allow)
        $acl.AddAccessRule($rule)
    }
    $read = [Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]::new('S-1-5-11'), 'ReadAndExecute', $inherit, $propagate, $allow)
    $acl.AddAccessRule($read)
    Set-Acl -LiteralPath $appDir -AclObject $acl
}
function Test-LiveProcess($process) {
    # A terminated process can remain visible until other processes release their handles.
    try { return -not ($process.Threads.Count -eq 0 -and $process.HandleCount -eq 0) }
    catch { return $true }
}
function RunningGame {
    return [bool](Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match '^(AzurPromilia.*|AZUPRO_JP_Gamelauncher|launcher)$' -and (Test-LiveProcess $_)
    })
}
function RunningClient {
    return [bool](Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^AzurPromilia' -and (Test-LiveProcess $_) })
}
function SaveState($state) {
    $tmp = $stateFile + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    [IO.File]::WriteAllText($tmp, ($state | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($true))
    try {
        if ([IO.File]::Exists($stateFile)) { [IO.File]::Replace($tmp, $stateFile, [NullString]::Value) }
        else { [IO.File]::Move($tmp, $stateFile) }
    } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}
function GetState {
    if (-not (Test-Path -LiteralPath $stateFile -PathType Leaf)) { throw '未找到安装记录。' }
    $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($state.sid -ne $sid -or $state.letter -notmatch '^[D-Z]$' -or $state.sizeMB -lt 640 -or $state.sizeMB -gt 8192) { throw '安装记录无效。' }
    if ($state.letter -isnot [string] -or $state.entries -isnot [array] -or
        ($null -ne $state.releaseWhenIdle -and $state.releaseWhenIdle -isnot [bool]) -or
        ($null -ne $state.manual -and $state.manual -isnot [bool])) { throw '安装记录格式错误。' }
    $index = 0
    $seen = @{}
    if (!$state.entries -or $state.diskType -notin 'dynamic','static' -or ($state.sizeMB -isnot [int] -and $state.sizeMB -isnot [long])) { throw '安装记录格式错误。' }
    foreach ($entry in $state.entries) {
        if ($entry.path -isnot [string] -or $entry.target -isnot [string] -or $entry.backup -isnot [string]) { throw '缓存路径格式错误。' }
        $relative = $entry.path.Substring($env:TEMP.TrimEnd('\').Length)
        if ($relative -notmatch '^\\(manjuu?\\AzurPromilia|YostarJP\\AzurPromiliaJP|nexon\\AzurPromilia[^\\/:]*)\\ShaderProgramCodeCache$' -or
            $entry.path -ine ($env:TEMP.TrimEnd('\') + $relative) -or $seen[$entry.path] -or
            $entry.target -ine ($state.letter + ':\AzurShader\' + $index) -or
            $entry.backup -ine ($entry.path + '.azur-ram-backup') -or $entry.hadOriginal -isnot [bool]) { throw '缓存路径记录无效，已停止操作。' }
        $seen[$entry.path] = $true
        $index++
    }
    return $state
}
function Assert-CacheDirectory([string]$path) {
    $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if ($item -and (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
        throw ('目录异常，停止操作：' + $path)
    }
}
# 计划任务每 5 分钟运行一次；配置类错误重试不会好转，直接暂停。
# 文件占用（共享冲突 32/33）属于临时状态，连续 3 次仍失败才暂停。
function Test-TransientCleanError($errorRecord) {
    $exception = $errorRecord.Exception
    while ($exception.InnerException) { $exception = $exception.InnerException }
    $code = $exception.HResult -band 0xFFFF
    return ($exception -is [IO.IOException] -and $code -in 32, 33)
}
function Pause-CleanTask($state, [string]$reason) {
    $state | Add-Member -NotePropertyName cleanPaused -NotePropertyValue $true -Force
    $state | Add-Member -NotePropertyName cleanPauseReason -NotePropertyValue $reason -Force
    $state | Add-Member -NotePropertyName cleanPausedAt -NotePropertyValue (Get-Date -Format s) -Force
    try { Disable-ScheduledTask -TaskName $cleanTask -ErrorAction Stop | Out-Null }
    catch { Log ('暂停清理任务失败：' + $_.Exception.Message) }
    Log ('自动清理已暂停：' + $reason)
}
function Reset-CleanFailures($state) {
    $changed = ($null -ne $state.cleanFailures) -or $state.cleanPaused
    if (-not $changed) { return }
    $state | Add-Member -NotePropertyName cleanFailures -NotePropertyValue 0 -Force
    $state | Add-Member -NotePropertyName cleanPaused -NotePropertyValue $false -Force
    $state | Add-Member -NotePropertyName cleanPauseReason -NotePropertyValue '' -Force
    $state.PSObject.Properties.Remove('cleanPausedAt')
    if (Get-ScheduledTask -TaskName $cleanTask -ErrorAction SilentlyContinue) {
        try { Enable-ScheduledTask -TaskName $cleanTask -ErrorAction Stop | Out-Null }
        catch { Log ('恢复清理任务失败：' + $_.Exception.Message) }
    }
}
function InvokeImDisk([string]$arguments, [int]$TimeoutSeconds = 20) {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $imdisk
    $start.Arguments = $arguments
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        # 两路输出异步读取，避免管道写满后进程卡住；总时长由超时兜底。
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { if (!$process.HasExited) { throw 'ImDisk 超时，无法确认进程已退出。' } }
            if (!$process.WaitForExit(2000)) { throw 'ImDisk 超时，进程仍在退出中。' }
            throw ('ImDisk 命令超过 {0} 秒未返回，已终止：{1}' -f $TimeoutSeconds, $arguments)
        }
        $text = ''
        if ($stdout.Wait(5000)) { $text += $stdout.Result }
        if ($stderr.Wait(5000)) { $text += $stderr.Result }
        return [pscustomobject]@{ExitCode = $process.ExitCode; Output = $text}
    } finally {
        $process.Dispose()
    }
}
function AssertOwnDisk($state) {
    $drive = [IO.DriveInfo]::new($state.letter)
    if (-not $drive.IsReady -or $drive.VolumeLabel -ne 'AzurShaderRAM') { throw '内存盘未就绪或盘符已被其他设备占用。' }
    $info = InvokeImDisk ('-l -m {0}:' -f $state.letter)
    $expected = if ($state.diskType -eq 'dynamic') { 'Proxy' } else { 'Virtual Memory' }
    if ($info.ExitCode -ne 0 -or $info.Output -notmatch $expected -or [math]::Abs($drive.TotalSize - $state.sizeMB * 1MB) -gt 64MB) { throw '内存盘身份或容量不匹配。' }
}
function Get-OccupiedLetters {
    # Include empty card readers, SUBST, PowerShell drives and disconnected network mappings.
    foreach ($root in [Environment]::GetLogicalDrives()) { $root.Substring(0,1) }
    foreach ($drive in Get-PSDrive) { if ($drive.Name -match '^[A-Z]$') { $drive.Name } }
    if (Test-Path -LiteralPath 'HKCU:\Network') {
        foreach ($key in Get-ChildItem -LiteralPath 'HKCU:\Network') { $key.PSChildName }
    }
}
function Select-FreeLetter([string[]]$occupied, [string]$preferred = 'R') {
    $free = @(68..90 | ForEach-Object { [string][char]$_ } | Where-Object { $_ -notin $occupied })
    if (!$free.Count) { throw '没有可用盘符，请先释放一个 D 至 Z 之间的盘符。' }
    if ($preferred -in $free) { return $preferred }
    return (Get-Random -InputObject $free)
}
function Update-MountLetter($state, [string]$letter) {
    if ($letter -notmatch '^[D-Z]$' -or $letter -in @(Get-OccupiedLetters)) { throw '候选盘符已被占用，请重试。' }
    if (RunningGame) { throw '游戏正在运行，不能更换盘符。' }
    # Resolve the old junctions using their recorded targets before committing the new mapping.
    RestoreLinks $state
    $previous = $state.letter
    $state.letter = $letter
    $index = 0
    foreach ($entry in $state.entries) {
        $entry.target = $letter + ':\AzurShader\' + $index
        $index++
    }
    SaveState $state
    Log ("盘符已占用，改用 {0}:，原盘符 {1}:。" -f $letter,$previous)
}
function EnsureDisk($state, [switch]$NewInstallation) {
    $occupied = @(Get-OccupiedLetters)
    if ($state.letter -in $occupied) {
        $existing = [IO.DriveInfo]::new($state.letter)
        if (!$NewInstallation -and $existing.IsReady -and $existing.VolumeLabel -eq 'AzurShaderRAM') {
            AssertOwnDisk $state
            return
        }
        $letter = Select-FreeLetter $occupied ''
        Update-MountLetter $state $letter
    }
    $drivePath = $state.letter + ':\'
    if ($state.letter -in @(Get-OccupiedLetters) -or (Test-Path -LiteralPath $drivePath)) { throw '盘符刚被占用，已停止挂载，请重试。' }
    if (-not (Test-Path -LiteralPath $imdisk)) { throw 'ImDisk 未安装。' }
    if ($state.diskType -eq 'dynamic') {
        if (-not (Test-Path -LiteralPath $ramdyn -PathType Leaf) -or (Get-FileHash -LiteralPath $ramdyn).Hash -ne $ramdynHash) { throw '动态内存盘组件缺失或校验失败。' }
        $argsText = '{0}: {1} 10 10 10 0 20 "-p \"/fs:ntfs /q /y /v:AzurShaderRAM\""' -f $state.letter, ($state.sizeMB * 1024)
        $process = Start-Process -FilePath $ramdyn -ArgumentList $argsText -PassThru -WindowStyle Hidden
        $deadline = (Get-Date).AddSeconds(30)
        $ready = $false
        do {
            Start-Sleep -Seconds 1
            $process.Refresh()
            if ($process.HasExited) { throw ('动态内存盘启动失败，退出码：' + $process.ExitCode) }
            if (Test-Path -LiteralPath $drivePath) {
                try { AssertOwnDisk $state; $ready = $true } catch { }
            }
        } while (-not $ready -and (Get-Date) -lt $deadline)
        if (-not $ready) {
            if (!(Test-Path -LiteralPath $drivePath) -and !$process.HasExited) {
                $process.Kill()
                if (!$process.WaitForExit(2000)) { throw '内存盘启动超时，组件仍在退出中。' }
            }
            throw '动态内存盘创建或格式化超时。'
        }
    } else {
        $out = InvokeImDisk ('-a -t vm -s {0}M -m {1}: -p "/fs:ntfs /q /y /v:AzurShaderRAM"' -f $state.sizeMB, $state.letter)
        if ($out.ExitCode -ne 0) { throw ('内存盘创建失败：' + $out.Output) }
    }
    AssertOwnDisk $state
}
function Assert-DetachSafe($state) {
    if (-not (Test-Path -LiteralPath ($state.letter + ':\'))) { return }
    AssertOwnDisk $state
    $driveRoot = $state.letter + ':\'
    $cacheRoot = Join-Path $driveRoot 'AzurShader'
    $unexpected = @(Get-ChildItem -LiteralPath $driveRoot -Force | Where-Object { $_.Name -notin @('AzurShader','System Volume Information') })
    $allowed = @($state.entries | ForEach-Object { Split-Path -Leaf $_.target })
    if (Test-Path -LiteralPath $cacheRoot) {
        if ((Get-Item -LiteralPath $cacheRoot -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw '缓存盘目录被联接占用，无法安全卸载。' }
        $unexpected += @(Get-ChildItem -LiteralPath $cacheRoot -Force | Where-Object { $_.Name -notin $allowed -or ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
    }
    if ($unexpected.Count) { throw '内存盘存在其他文件，无法安全卸载；请先移走这些文件。' }
    foreach ($entry in $state.entries) {
        if (Test-Path -LiteralPath $entry.target) {
            Assert-CacheDirectory $entry.target
            if (Get-ChildItem -LiteralPath $entry.target -Force | Where-Object { $_.PSIsContainer -or $_.Extension -ine '.spcb' -or ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) }) { throw '发现非缓存文件，拒绝卸载。' }
        }
    }
}
function DetachDisk($state) {
    $driveRoot = $state.letter + ':\'
    if (!(Test-Path -LiteralPath $driveRoot)) { return }
    $deadline = (Get-Date).AddSeconds(90)
    for ($attempt = 0; $attempt -lt 12 -and (Get-Date) -lt $deadline; $attempt++) {
        if (!(Test-Path -LiteralPath $driveRoot)) { return }
        if (RunningGame) { throw '游戏正在运行，停止卸载。' }
        Assert-DetachSafe $state
        $output = InvokeImDisk ('-d -m {0}:' -f $state.letter) 15
        if (!(Test-Path -LiteralPath $driveRoot)) { return }
        Start-Sleep -Milliseconds 750
    }
    if ($state.diskType -eq 'dynamic' -and -not (RunningGame)) {
        Assert-DetachSafe $state
        if (!(Test-Path -LiteralPath $driveRoot)) { return }
        $output = InvokeImDisk ('-D -m {0}:' -f $state.letter)
        if (!(Test-Path -LiteralPath $driveRoot)) { Log '缓存盘已在空闲状态下强制卸载。'; return }
    }
    throw ('内存盘卸载失败，请关闭占用该盘的程序后重试：' + $output.Output)
}
function EnsureLinks($state) {
    foreach ($entry in $state.entries) {
        $parent = Split-Path -Parent $entry.path
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) { throw ('缓存父目录不存在：' + $parent) }
        Assert-CacheDirectory (Split-Path -Parent $entry.target)
        Assert-CacheDirectory $entry.target
        New-Item -ItemType Directory -Path $entry.target -Force | Out-Null
        $existing = Get-Item -LiteralPath $entry.path -Force -ErrorAction SilentlyContinue
        if ($existing) {
            if ($existing.LinkType -eq 'Junction' -and $existing.Target -ieq $entry.target) { continue }
            throw ('缓存路径已被占用：' + $entry.path)
        }
        New-Item -ItemType Junction -Path $entry.path -Target $entry.target | Out-Null
    }
}
# The normal optimizer redirects the game directory (older builds: publisher).
# Check from the outside in. Never rename a child through an external junction.
function Get-CacheNode([string]$path) {
    try { return Get-Item -LiteralPath $path -Force -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] { return $null }
}
function Assert-LocalCacheParent([string]$path) {
    $parent = [IO.DirectoryInfo]::new((Split-Path -Parent $path))
    while ($parent) {
        $node = Get-CacheNode $parent.FullName
        if (!$node -or !$node.PSIsContainer -or ($node.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw ('缓存父目录不是本地普通目录：' + $parent.FullName)
        }
        $parent = $parent.Parent
    }
}
function Get-MigrationTasks {
    $names = 'AzurPromilia-CacheJunctionHeal','AzurPromilia-CN-CacheJunctionHeal','AzurPromilia-EN-CacheJunctionHeal'
    foreach ($task in @(Get-ScheduledTask -TaskPath '\' -ErrorAction Stop)) {
        if ($task.TaskName -notin $names -or $task.State -eq 'Disabled') { continue }
        $owner = $task.Principal.UserId
        if ($owner -notmatch '^S-1-') {
            $owner = [Security.Principal.NTAccount]::new($owner).Translate([Security.Principal.SecurityIdentifier]).Value
        }
        if ($owner -ne $sid) { continue }
        if ($task.State -ne 'Ready') { throw ('缓存自愈任务忙，请稍后重试：' + $task.TaskName) }
        $task
    }
}
function Restore-TempBeforeMount($entries) {
    if (RunningGame) { throw '请先退出游戏及启动器。' }
    $temp = $env:TEMP.TrimEnd('\')
    if ($temp -notmatch '^[A-Za-z]:\\' -or [IO.DriveInfo]::new($temp.Substring(0,1)).DriveType -ne 'Fixed') {
        throw '当前用户 TEMP 不在本地固定磁盘，已停止。'
    }
    Assert-LocalCacheParent (Join-Path $temp 'cache')
    $plan = @()
    foreach ($entry in $entries) {
        $path = $entry.path
        if (!$path.StartsWith($temp+'\',[StringComparison]::OrdinalIgnoreCase) -or
            $path.Substring($temp.Length) -notmatch '^\\(manjuu?\\AzurPromilia|YostarJP\\AzurPromiliaJP|nexon\\AzurPromilia[^\\/:]*)\\ShaderProgramCodeCache$') {
            throw ('未知缓存目录：' + $path)
        }
        $game = Split-Path -Parent $path
        $publisher = Split-Path -Parent $game
        $link = $null
        foreach ($part in $publisher,$game,$path) {
            $item = Get-CacheNode $part
            if (!$item) {
                if ($part -ne $path) { throw ('缓存父目录不存在：' + $part) }
                break
            }
            if (!$item.PSIsContainer) { throw ('缓存路径不是目录：' + $part) }
            if (!($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
            $target = @($item.Target)[0]
            if ($item.LinkType -notin 'Junction','SymbolicLink' -or !$target) { throw ('无法识别的目录链接：' + $part) }
            if ($part -eq $path -and $item.LinkType -eq 'Junction' -and $entry.target -and $target -ieq $entry.target) { break }
            if ($target -match '(?:^|[\\/])AzurShader(?:[\\/]|$)') { throw ('其他内存盘正在使用缓存：' + $part) }
            if ($part -eq $publisher) {
                if ((Split-Path -Leaf $publisher) -eq 'nexon') { throw ('无法安全还原共享发行商目录：' + $publisher) }
                $other = Get-ChildItem -LiteralPath $publisher -Force -ErrorAction Stop |
                    Where-Object Name -ne (Split-Path -Leaf $game) | Select-Object -First 1
                if ($other) { throw ('发行商目录还包含其他文件，已停止：' + $publisher) }
            }
            $link = $item
            break
        }
        $backup = Get-CacheNode ($path + '.azur-ram-backup')
        if ($backup -and ($link -or !$entry.hadOriginal -or !$backup.PSIsContainer -or
            ($backup.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            ($item -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)))) {
            throw ('存在冲突的缓存备份：' + $path)
        }
        if (!$link) {
            if ($entry.hadOriginal -and !$backup -and (!$item -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
                throw ('找不到原缓存备份：' + $path)
            }
            continue
        }
        $plan += [pscustomobject]@{link=$link.FullName;target=$target;path=$path;kind=$link.LinkType}
    }
    if (!$plan.Count) { return }
    $tasks = @(Get-MigrationTasks)
    $disabled = @()
    $staged = @()
    $created = [Collections.Generic.Stack[string]]::new()
    try {
        foreach ($task in $tasks) {
            Disable-ScheduledTask -InputObject $task -ErrorAction Stop | Out-Null
            $disabled += $task
        }
        foreach ($op in $plan) {
            if (RunningGame) { throw '游戏已启动，已停止还原。' }
            Assert-LocalCacheParent $op.link
            $current = Get-CacheNode $op.link
            if ($current.LinkType -ne $op.kind -or @($current.Target)[0] -ine $op.target) { throw '缓存链接已改变，请重试。' }
            # Stage only the link itself. No recursive deletes and no writes on the old drive.
            $pending = $op.link + '.azur-' + [guid]::NewGuid().ToString('N')
            [IO.Directory]::Move($op.link, $pending)
            $staged += [pscustomobject]@{path=$op.link;pending=$pending}
            $part = $op.link
            foreach ($name in @('') + $op.path.Substring($op.link.Length).Split('\',[StringSplitOptions]::RemoveEmptyEntries)) {
                if ($name) { $part = Join-Path $part $name }
                if (Get-CacheNode $part) { throw ('缓存路径已被占用：' + $part) }
                [void][IO.Directory]::CreateDirectory($part)
                $created.Push($part)
                Assert-CacheDirectory $part
            }
        }
        if (RunningGame) { throw '游戏已启动，已停止还原。' }
    } catch {
        $problem = $_
        while ($created.Count) {
            try { [IO.Directory]::Delete($created.Pop(),$false) } catch { Log $_.Exception.Message }
        }
        foreach ($op in $staged) {
            try { [IO.Directory]::Move($op.pending,$op.path) } catch { Log ('保留原联接：' + $op.pending) }
        }
        foreach ($task in $disabled) { Enable-ScheduledTask -InputObject $task -ErrorAction Continue | Out-Null }
        throw $problem
    }
    foreach ($op in $staged) {
        [IO.Directory]::Delete($op.pending,$false)
        Report ('已恢复本机 TEMP，原迁移盘文件保留：' + $op.path)
    }
    foreach ($task in $disabled) { Report ('已停用旧缓存迁移自愈：' + $task.TaskName) }
}

function PrepareLinks($state) {
    if (RunningGame) { throw '游戏已启动，已停止迁移。' }
    foreach ($entry in $state.entries) {
        $item = Get-Item -LiteralPath $entry.path -Force -ErrorAction SilentlyContinue
        Assert-LocalCacheParent $entry.path
        Assert-CacheDirectory $entry.backup
        if ($item -and $item.LinkType -eq 'Junction' -and $item.Target -ieq $entry.target) {
            if ($entry.hadOriginal -and !(Test-Path -LiteralPath $entry.backup -PathType Container)) { throw '找不到原缓存备份。' }
            continue
        }
        if ($item -and !$item.PSIsContainer) { throw '缓存路径不是目录。' }
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw ('缓存目录被其他联接占用：' + $entry.path) }
        if (-not $item -and $entry.hadOriginal -and -not (Test-Path -LiteralPath $entry.backup)) { throw ('原缓存备份不存在：' + $entry.backup) }
        if ($item -and (Test-Path -LiteralPath $entry.backup)) { throw ('备份已存在：' + $entry.backup) }
        if ($item) { $entry.hadOriginal = $true }
    }
    SaveState $state
    foreach ($entry in $state.entries) {
        $item = Get-Item -LiteralPath $entry.path -Force -ErrorAction SilentlyContinue
        if ($item -and -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { [IO.Directory]::Move($entry.path, $entry.backup) }
    }
    EnsureLinks $state
}
function RestoreLinks($state) {
    # Check every region before changing the first one.
    foreach ($entry in $state.entries) {
        Assert-LocalCacheParent $entry.path
        Assert-CacheDirectory $entry.backup
        $item = Get-Item -LiteralPath $entry.path -Force -ErrorAction SilentlyContinue
        $backup = Test-Path -LiteralPath $entry.backup -PathType Container
        if (!$entry.hadOriginal -and $backup) { throw '出现未登记的备份，已停止还原。' }
        if ($item -and $item.LinkType -eq 'Junction' -and $item.Target -ieq $entry.target) {
            if ($entry.hadOriginal -and !$backup) { throw '找不到原缓存备份。' }
        } elseif ($item) {
            Assert-CacheDirectory $entry.path
            if ($backup) { throw '缓存目录和备份同时存在，已停止还原。' }
        } elseif ($entry.hadOriginal -and !$backup) { throw '找不到原缓存备份。' }
    }
    foreach ($entry in $state.entries) {
        $item = Get-Item -LiteralPath $entry.path -Force -ErrorAction SilentlyContinue
        Assert-LocalCacheParent $entry.path
        Assert-CacheDirectory $entry.backup
        $backupExists = Test-Path -LiteralPath $entry.backup -PathType Container
        if ($item) {
            if ($item.LinkType -ne 'Junction' -or $item.Target -ine $entry.target) {
                if (-not $backupExists -and -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
                throw ('缓存路径不是本工具的联接：' + $entry.path)
            }
            if ($entry.hadOriginal -and -not $backupExists) { throw ('找不到原缓存备份：' + $entry.backup) }
            [IO.Directory]::Delete($entry.path)
        }
        if ($entry.hadOriginal -and $backupExists) {
            [IO.Directory]::Move($entry.backup, $entry.path)
        } elseif ($entry.hadOriginal) { throw ('找不到原缓存备份：' + $entry.backup) }
    }
}
function RestoreInstallation($state) {
    RestoreLinks $state
    DetachDisk $state
    Unregister-ScheduledTask -TaskName $mountTask -Confirm:$false -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $cleanTask -Confirm:$false -ErrorAction SilentlyContinue
    if (Get-ScheduledTask -TaskName $mountTask,$cleanTask -ErrorAction SilentlyContinue) { throw '计划任务未能移除，请重试还原。' }
    Remove-Item -LiteralPath $stateFile
    Log '已恢复缓存目录并释放内存盘。'
}
function GetCandidates {
    $relative = @('manjuu\AzurPromilia\ShaderProgramCodeCache','manju\AzurPromilia\ShaderProgramCodeCache','YostarJP\AzurPromiliaJP\ShaderProgramCodeCache')
    foreach ($r in $relative) {
        $path = Join-Path $env:TEMP $r
        if (Get-CacheNode (Split-Path -Parent $path)) { $path }
    }
    $nexon = Join-Path $env:TEMP 'nexon'
    if (Get-CacheNode $nexon) {
        Assert-CacheDirectory $nexon
        Get-ChildItem -LiteralPath $nexon -Directory -Filter 'AzurPromilia*' -ErrorAction Stop | ForEach-Object { Join-Path $_.FullName 'ShaderProgramCodeCache' }
    }
}
function Elevate($nextAction) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $args = @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $PSCommandPath),'-Action',$nextAction,'-CallerSid',$identity,'-NoPause')
    if ($nextAction -eq 'Setup') { $args += @('-SizeMB', $SizeMB); if ($Manual) { $args += '-Manual' } }
    if ($nextAction -eq 'Clean') { $args += '-Force' }
    $child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs -ArgumentList $args -PassThru
    if (!$child.WaitForExit(900000)) { throw '等待超时，请先检查后台任务和安装状态。' }
    if ($child.ExitCode -ne 0) { Write-Warning ('操作失败，退出码：' + $child.ExitCode) }
}
$reportWriter = $null
if ($NativeReport) {
    $resultFile = Join-Path $PSScriptRoot 'result.txt'
    $stream = [IO.File]::Open($resultFile, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
    $reportWriter = [IO.StreamWriter]::new($stream, [Text.UTF8Encoding]::new($false))
    $reportWriter.AutoFlush = $true
}
$gate = $null
$ownsGate = $false
$setupDiskReady = $false
$state = $null
try {
    if ($Action -eq 'Menu') {
        do {
            Report '1 安装并迁移   2 查看状态   3 清理空闲缓存   4 还原   5 切换游戏结束后释放   6 手动启动   7 手动释放   0 退出'
            $choice = Read-Host '选择'
            switch ($choice) {
                '1' { $value = Read-Host '容量 MB（默认 1024，范围 1024–8192）'; if ($value) { if (-not [int]::TryParse($value,[ref]$SizeMB)) { Write-Warning '请输入整数。'; break } }; $auto = Read-Host '登录后自动重建？输入 Y 启用，其余为手动'; $Manual = $auto -notmatch '^[Yy]$'; Elevate 'Setup' }
                '2' { & $PSCommandPath -Action Status }
                '3' { Elevate 'Clean' }
                '4' { Elevate 'Restore' }
                '5' { Elevate 'ArmRelease' }
                '6' { Elevate 'StartDisk' }
                '7' { Elevate 'StopDisk' }
            }
        } while ($choice -ne '0' -and $null -ne $choice)
        return
    }
    if ($Action -ne 'Status') {
        $gate = [Threading.Mutex]::new($false, 'Global\AzurPromiliaRamCache-' + $sid)
        try { $ownsGate = $gate.WaitOne(0) } catch [Threading.AbandonedMutexException] { $ownsGate = $true }
        if (!$ownsGate) { throw '其他缓存操作正在执行，请稍后重试。' }
        if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw '需要管理员权限。' }
        if ($CallerSid -and $CallerSid -ne $sid) { throw '管理员账户与当前用户不同，请使用同一账户提升权限。' }
        if ($Action -in 'Setup','Restore','StartDisk','StopDisk' -and (RunningGame)) { throw '请先退出游戏及启动器。' }
    }
    if ($Action -eq 'Setup') {
        if ($SizeMB -lt 1024 -or $SizeMB -gt 8192) { throw '容量必须在 1024 至 8192 MB 之间。' }
        if (Test-Path -LiteralPath $stateFile) { throw '已存在安装记录，请先还原。' }
        if (Get-ScheduledTask -TaskName $mountTask,$cleanTask -ErrorAction SilentlyContinue) { throw '计划任务名称已被占用，请检查已有安装。' }
        $paths = @(GetCandidates | Select-Object -Unique)
        if (!$paths.Count) { throw '未检测到游戏缓存父目录，请至少启动游戏一次。' }
        $initial = @($paths | ForEach-Object { [pscustomobject]@{path=$_} })
        Restore-TempBeforeMount $initial
        $letter = Select-FreeLetter @(Get-OccupiedLetters)
        ProtectAppDir
        if (-not (Test-Path -LiteralPath $imdisk)) {
            $installer = Join-Path $appDir 'imdiskinst.exe'
            Invoke-WebRequest 'https://static.ltr-data.se/files/imdiskinst.exe' -OutFile $installer -UseBasicParsing -TimeoutSec 120
            $signature = Get-AuthenticodeSignature -LiteralPath $installer
            if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'LAGERKVIST TEKNISK') { throw 'ImDisk 安装包签名验证失败。' }
            $env:IMDISK_SILENT_SETUP = '1'
            $proc = Start-Process -FilePath $installer -ArgumentList '-y' -WindowStyle Hidden -PassThru
            if (!$proc.WaitForExit(120000)) { throw 'ImDisk 安装等待超时，请检查安装程序后再重试。' }
            if ($proc.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $imdisk)) { throw 'ImDisk 安装失败。' }
        }
        Copy-Item -LiteralPath $PSCommandPath -Destination $installedScript -Force
        $bundledRamDyn = Join-Path (Split-Path -Parent $PSCommandPath) 'RamDyn.exe'
        if (-not (Test-Path -LiteralPath $bundledRamDyn -PathType Leaf) -or (Get-FileHash -LiteralPath $bundledRamDyn).Hash -ne $ramdynHash) { throw '动态内存盘组件缺失或校验失败。' }
        Copy-Item -LiteralPath $bundledRamDyn -Destination $ramdyn -Force
        $entries = @(); $index = 0
        foreach ($path in $paths) {
            $entries += [pscustomobject]@{path=$path;backup=($path+'.azur-ram-backup');target=($letter+':\AzurShader\'+$index);hadOriginal=[bool](Test-Path -LiteralPath $path)}
            $index++
        }
        $state = [pscustomobject]@{sid=$sid;letter=$letter;sizeMB=$SizeMB;diskType='dynamic';manual=[bool]$Manual;entries=$entries}
        SaveState $state
        Restore-TempBeforeMount $state.entries
        EnsureDisk $state -NewInstallation
        $setupDiskReady = $true
        PrepareLinks $state
        $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew
        $exe = Join-Path $PSHOME 'powershell.exe'
        $mountAction = New-ScheduledTaskAction -Execute $exe -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Action Rebuild' -f $installedScript)
        Register-ScheduledTask -TaskName $mountTask -Action $mountAction -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $sid) -Principal $principal -Settings $settings | Out-Null
        if ($Manual) { Disable-ScheduledTask -TaskName $mountTask | Out-Null }
        $cleanAction = New-ScheduledTaskAction -Execute $exe -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Action Clean' -f $installedScript)
        $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration (New-TimeSpan -Days 3650)
        Register-ScheduledTask -TaskName $cleanTask -Action $cleanAction -Trigger $trigger -Principal $principal -Settings $settings | Out-Null
        Log '安装完成。'; Report ('安装完成，内存盘：' + $state.letter + ':')
        return
    }
    if ($Action -eq 'Status' -and !(Test-Path -LiteralPath $stateFile)) {
        Report '尚未安装内存盘。'
        return
    }
    $state = GetState
    if ($Action -in 'StartDisk','Rebuild') {
        Restore-TempBeforeMount $state.entries
    }
    if ($Action -eq 'StartDisk') {
        try { EnsureDisk $state; PrepareLinks $state }
        catch {
            if (!(RunningGame)) {
                try { RestoreLinks $state } catch { Log ('恢复目录失败：' + $_.Exception.Message) }
            }
            throw
        }
        Report ('内存盘已启动：' + $state.letter + ':')
        if (-not $NoPause) { Read-Host '按 Enter 返回' | Out-Null }
        return
    }
    if ($Action -eq 'StopDisk') {
        RestoreLinks $state
        DetachDisk $state
        Report '内存盘已释放，配置保留，可再次手动启动。'
        if (-not $NoPause) { Read-Host '按 Enter 返回' | Out-Null }
        return
    }
    if ($Action -eq 'ArmRelease') {
        if ($state.releaseWhenIdle) {
            $state.releaseWhenIdle = $false
            SaveState $state
            Log '已取消游戏结束后自动释放。'
            Report '已取消游戏结束后自动释放。'
            if (-not $NoPause) { Read-Host '按 Enter 返回' | Out-Null }
            return
        }
        if (-not (RunningClient)) { throw '请先启动游戏，再选择游戏结束后释放。' }
        AssertOwnDisk $state
        $task = Get-ScheduledTask -TaskName $cleanTask -ErrorAction SilentlyContinue
        if (!$task) { throw '未找到缓存清理任务，请重新安装。' }
        if ($state.cleanPaused -or $task.State -eq 'Disabled') { throw '清理任务已暂停，无法预约释放。请先退出游戏并手动清理。' }
        if ($PSCommandPath -ine $installedScript) { Copy-Item -LiteralPath $PSCommandPath -Destination $installedScript -Force }
        $state | Add-Member -NotePropertyName releaseWhenIdle -NotePropertyValue $true -Force
        SaveState $state
        Log '已设置游戏和启动器退出后自动还原并释放。'
        Report '已启用。本局游戏和启动器全部退出后，清理任务将在约 5 分钟内还原目录并释放内存盘。下次需要重新安装。'
        if (-not $NoPause) { Read-Host '按 Enter 返回' | Out-Null }
        return
    }
    if ($Action -eq 'Rebuild') {
        try { if (RunningGame) { throw '游戏或启动器正在运行，已跳过重建。' }; EnsureDisk $state; PrepareLinks $state; Log '登录重建完成。' }
        catch {
            $problem = $_.Exception.Message
            if (-not (RunningGame)) {
                try { RestoreLinks $state; Log '内存盘未就绪，已恢复原缓存目录；请运行还原以完成清理。' }
                catch { Log ('自动恢复目录失败：' + $_.Exception.Message) }
            }
            throw $problem
        }
        return
    }
    if ($Action -eq 'Status') {
        if ($NativeReport) {
            $drive = $state.letter + ':\'
            $ready = 'offline'
            if (Test-Path -LiteralPath $drive) { AssertOwnDisk $state; $ready = 'online' }
            Report ('{0}  {1} MB  {2}  Auto={3}  ReleaseWhenIdle={4}' -f $drive,$state.sizeMB,$ready,(!$state.manual),[bool]$state.releaseWhenIdle)
            foreach ($entry in $state.entries) {
                $link = Get-Item -LiteralPath $entry.path -Force -ErrorAction SilentlyContinue
                $linked = $link -and $link.LinkType -eq 'Junction' -and $link.Target -ieq $entry.target
                Report ('{0} -> {1}  Linked={2}' -f $entry.path,$entry.target,[bool]$linked)
            }
        }
        $tasks = @(Get-ScheduledTask -TaskName $mountTask,$cleanTask -ErrorAction SilentlyContinue)
        if ($NativeReport) {
            foreach ($taskName in $mountTask,$cleanTask) {
                $task = $tasks | Where-Object TaskName -eq $taskName
                $label = if ($taskName -eq $mountTask) { 'Rebuild' } else { 'Clean' }
                $value = if ($task) { $task.State } else { 'Unavailable' }
                Report ("$label = $value")
            }
        } else {
            $state | Format-List | Out-Host
            $tasks | Select-Object TaskName,State | Format-Table | Out-Host
        }
        if ($state.cleanPaused) {
            Report ('自动清理已暂停：' + $state.cleanPauseReason)
            Report '运行“清理缓存”成功后会自动恢复定时清理。'
        } elseif ([int]$state.cleanFailures -gt 0) {
            Report ('上次清理未完成（连续失败 {0} 次）：{1}' -f $state.cleanFailures, $state.cleanLastError)
        }
        return
    }
    if ($Action -eq 'Clean') {
        if (RunningGame) { if ($Force) { throw '游戏或启动器正在运行，未清理。' }; return }
        try {
            if ($state.releaseWhenIdle) {
                RestoreInstallation $state
                if ($Force) { Report '已恢复原缓存目录并释放内存盘。' }
                return
            }
            if (-not (Test-Path -LiteralPath ($state.letter + ':\'))) {
                Reset-CleanFailures $state
                SaveState $state
                if ($Force) { Report '内存盘未启动。' }
                return
            }
            AssertOwnDisk $state
            $drive = [IO.DriveInfo]::new($state.letter)
            if (-not $Force -and $drive.AvailableFreeSpace -ge 550MB) { return }
            foreach ($entry in $state.entries) {
                $link = Get-Item -LiteralPath $entry.path -Force -ErrorAction SilentlyContinue
                if (!$link -or $link.LinkType -ne 'Junction' -or $link.Target -ine $entry.target) { throw '联接状态不符，停止清理。' }
                Assert-CacheDirectory (Split-Path -Parent $entry.target)
                Assert-CacheDirectory $entry.target
            }
            foreach ($entry in $state.entries) {
                Get-ChildItem -LiteralPath $entry.target -File -Force -ErrorAction Stop | ForEach-Object {
                    if (RunningGame) { throw '检测到游戏启动，停止清理。' }
                    if ($_.Extension -ine '.spcb' -or ($_.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw '发现非缓存文件，停止清理。' }
                    Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop
                }
            }
            # 本次成功即视为问题已消失，清零计数并恢复被暂停的计划任务。
            Reset-CleanFailures $state
            SaveState $state
            Log '空闲时清理了内存盘缓存。'
            if ($Force) { Report '已清理内存盘缓存文件。' }
            return
        } catch {
            $problem = $_.Exception.Message
            if ($problem -match '检测到游戏启动') { Log ('清理中止：' + $problem); if ($Force) { throw }; return }
            $transient = Test-TransientCleanError $_
            $state | Add-Member -NotePropertyName cleanFailures -NotePropertyValue ([int]$state.cleanFailures + 1) -Force
            $state | Add-Member -NotePropertyName cleanLastError -NotePropertyValue $problem -Force
            if ($transient -and [int]$state.cleanFailures -lt 3) {
                SaveState $state
                Log ('清理遇到文件占用（第 {0} 次），稍后重试：{1}' -f $state.cleanFailures, $problem)
                if ($Force) { throw ('缓存文件正被占用，请退出游戏和启动器后重试：' + $problem) }
                return
            }
            $reason = if ($transient) { '连续 3 次因文件占用失败：' + $problem } else { '配置检查失败：' + $problem }
            Pause-CleanTask $state $reason
            SaveState $state
            if ($Force) { throw ('自动清理已暂停：' + $reason) }
            return
        }
    }
    if ($Action -eq 'Restore') {
        RestoreInstallation $state
        Report '已恢复原缓存目录。'
    }
} catch {
    if ($Action -eq 'Setup' -and $state -and (Test-Path -LiteralPath $stateFile)) {
        try {
            RestoreLinks $state
            Unregister-ScheduledTask -TaskName $mountTask -Confirm:$false -ErrorAction SilentlyContinue
            Unregister-ScheduledTask -TaskName $cleanTask -Confirm:$false -ErrorAction SilentlyContinue
            if (Get-ScheduledTask -TaskName $mountTask,$cleanTask -ErrorAction SilentlyContinue) { throw '计划任务未能移除。' }
            if ($setupDiskReady) { DetachDisk $state }
            elseif (Test-Path -LiteralPath ($state.letter + ':\')) { throw '挂载未确认，已保留记录，未卸载占用盘。' }
            Remove-Item -LiteralPath $stateFile
        } catch { Write-Warning ('自动回退未完成，请保留安装记录并运行还原：' + $_.Exception.Message) }
    }
    Log ('错误：' + $_.Exception.Message)
    if ($reportWriter) { $reportWriter.WriteLine($_.Exception.Message) }
    Write-Warning $_.Exception.Message
    if ($Action -in 'Setup','Restore','ArmRelease','StartDisk','StopDisk') { if (-not $NoPause) { Read-Host '按 Enter 返回' | Out-Null } }
    exit 1
} finally {
    if ($reportWriter) { $reportWriter.Dispose() }
    if ($ownsGate) { $gate.ReleaseMutex() }
    if ($gate) { $gate.Dispose() }
}

# SIG # Begin signature block
# MIIHbwYJKoZIhvcNAQcCoIIHYDCCB1wCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDJU8/AVD24WdHz
# f3GrKAn649WWv0bpXW9NU4oIXuptZ6CCBEYwggRCMIICqqADAgECAhAkrpYa0MrH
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
# DjAMBgorBgEEAYI3AgEVMC8GCSqGSIb3DQEJBDEiBCBOeUtZuy+1hUwRkJ0Wfd7R
# f7e/F9p+hm/SXJyb1hoDvzANBgkqhkiG9w0BAQEFAASCAYCx6UpTqCb2tGxrE0QL
# 0v+Ocajai3IEtD7Ti/AidOXytbJ+lMmzwg2hUaApg9W5m5dmSb++MUjTBLdaIXPy
# 3oHMHxKPRzIn7di4WmVq0yittDNqAkbttP1eR9Mx9mkCbWgveRQufMMYjSz/tXee
# w8iD+zFtYrhjDyaoPYI/POesS4ktosA4pTU7CT/W3olVcnfmejbh+jyjeEmr/Xsq
# aFY6dCRrJkRfzA3l2KUESsUsN1lrXDd/gfX5yHKDscbShSgf6mC/WGXbDgBX9EaF
# jrEjJLnXA+m6Sjv7JsyT+Pbbs/1+pYQQxurCge+KrmH4Fp4f/32GApRWUgm9jdKx
# iA84zZkr8xAKFKFtQledGTGRuCOuwqLxjYtptUGCMWzwPLE5r+Gy3YKjqR126F+G
# JDU2anH2gx8llhxfHsh7V1v0DjjYsZ3UuubgNV97i0L+ybyMadKVdC6P6A09KXDE
# +2nyjrxyrLtJ4Bu5ZGVAj5eRrlbMq267W+oYfZWjgQQPJHU=
# SIG # End signature block
