<#
.SYNOPSIS
  《蓝色星原：旅谣》缓存迁移：把 %TEMP% 下的着色器缓存目录搬到其他盘（目录联接方案）。

.DESCRIPTION
  游戏把着色器缓存写在系统盘 %TEMP% 下，每次启动重写约 450 MB 且不清理旧文件。
  本脚本把缓存目录搬到指定盘并用「目录联接」(junction) 指回原路径：
  游戏无感知、无需改快捷方式、不需要管理员，之后系统盘不再增长。

  幂等，可反复运行；联接丢失（被清理软件删除）后重跑即可重建。

  powershell -ExecutionPolicy Bypass -File .\迁移缓存到其他盘.ps1                       # 交互询问目标盘
  powershell -ExecutionPolicy Bypass -File .\迁移缓存到其他盘.ps1 -TargetDir D:\AzurPromilia_Cache
  powershell -ExecutionPolicy Bypass -File .\迁移缓存到其他盘.ps1 -TargetDir D:\AzurPromilia_Cache -WaitForExit

  -TargetDir      迁移目标目录（缺省交互选择，推荐：剩余空间最大的固定盘）
  -Force          游戏运行中也强制迁移（不推荐）
  -WaitForExit    等待游戏退出后自动迁移
  -TimeoutMinutes 配合 -WaitForExit 的最长等待分钟数（默认 480）
  -Quiet          不交互：用推荐目录，适合计划任务调用
#>
[CmdletBinding()]
param(
    [string]$TargetDir = '',
    [switch]$Force,
    [switch]$WaitForExit,
    [int]$TimeoutMinutes = 480,
    [switch]$Quiet
)

$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'lib\Azur-Tools.psm1') -Force

# 等待游戏退出（供自动迁移用）
if ($WaitForExit) {
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    Write-Host "等待游戏退出后自动迁移（最多 $TimeoutMinutes 分钟）……" -ForegroundColor Yellow
    $idle = 0
    while ((Get-Date) -lt $deadline -and $idle -lt 3) {
        $running = @(Get-RunningGameProcesses)
        if ($running.Count -gt 0) { $idle = 0 } else { $idle++ }
        if ($idle -lt 3) { Start-Sleep -Seconds 20 }
    }
    if ($idle -lt 3) { Write-Host "等待超时，按当前状态处理。" -ForegroundColor Yellow }
    else { Write-Host "游戏已退出，开始迁移。" -ForegroundColor Green }
}

# 目标目录：交互 / 参数 / 推荐
if (-not $TargetDir) {
    $suggest = Get-AzurSuggestionTarget
    if ($Quiet) {
        $TargetDir = $suggest
    } else {
        $answer = Read-Host "缓存要迁到哪个目录？（推荐: $suggest）直接回车用推荐，输入 0 取消"
        if ($null -eq $answer -or $answer -eq '0') { return }
        $TargetDir = if ($answer.Trim()) { $answer.Trim() } else { $suggest }
    }
}
if (-not $TargetDir) { Write-Host "没有可用目标目录。" -ForegroundColor Red; return }

Write-Host ("迁移目标目录: {0}" -f $TargetDir) -ForegroundColor Cyan
$rows = @(Invoke-AzurJunctionMigrate -TargetDir $TargetDir -Force:$Force)

foreach ($r in $rows) {
    Write-Host ("  [{0}] {1}  ->  {2}" -f $r.State, $r.Path, $r.Target) -ForegroundColor $(if ($r.State -like '*正常*') { 'Green' } elseif ($r.State -like '*失败*') { 'Red' } else { 'Yellow' })
}

# 验证：写穿透测试
Write-Host ""
foreach ($r in $rows) {
    if ($r.State -like '*失败*' -or -not (Test-IsJunction $r.Path)) { continue }
    $probe = Join-Path $r.Path '_link_test.txt'
    try {
        Set-Content -LiteralPath $probe -Value 'ok' -ErrorAction Stop
        $ok = Test-Path -LiteralPath (Join-Path $r.Target '_link_test.txt')
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
        Write-Host ("[{0}] 链接验证: {1}" -f $r.Path, $(if ($ok) { '通过，写入落在 ' + $r.Target } else { '失败' })) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
    } catch {
        Write-Host ("[{0}] 链接验证失败: {1}" -f $r.Path, $_.Exception.Message) -ForegroundColor Red
    }
}

if ($rows | Where-Object { $_.State -like '*跳过*' }) {
    Write-Host "`n提示：游戏正在运行的部分已跳过，完全退出后再运行一次即可完成迁移。" -ForegroundColor Yellow
}
Write-Host "`n说明：迁移后建议运行 .\登录自愈.ps1 -Install，登录时自动检查并重建联接。" -ForegroundColor DarkGray
