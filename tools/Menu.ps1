$tools = @('一键启动', '性能优化', '性能恢复', '性能诊断', '清理缓存', '登录自愈', '系统设置', '缓存监控', '迁移缓存到其他盘')

function Start-Tool($name, $options) {
    $file = Join-Path $PSScriptRoot ($name + '.ps1')
    & "$PSHOME\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $file @options
}

if ($args.Count -and $args[0] -eq '-RestorePerformance') {
    $options = @($args | Select-Object -Skip 1)
    Start-Tool '性能恢复' (@('-AllServers') + $options)
    exit $LASTEXITCODE
}

if ($args.Count -and $args[0] -eq '-PerformanceMonitor') {
    $options = @($args | Select-Object -Skip 1)
    Start-Tool '性能诊断' $options
    exit $LASTEXITCODE
}

if ($args.Count) {
    $name = $tools[0]
    $options = @($args)
    if ($args[0] -in $tools) {
        $name = $args[0]
        $options = @($args | Select-Object -Skip 1)
    } elseif ($args[0] -notlike '-*') {
        Write-Error "Unknown tool: $($args[0])"
        exit 2
    }
    Start-Tool $name $options
    exit $LASTEXITCODE
}

while ($true) {
    for ($i = 0; $i -lt $tools.Count; $i++) {
        Write-Host ("[{0}] {1}" -f ($i + 1), $tools[$i])
    }
    Write-Host '[0] 退出'
    $pick = Read-Host '输入编号'
    if ($null -eq $pick -or $pick -eq '0') { return }
    $index = 0
    if (![int]::TryParse($pick,[ref]$index) -or $index -lt 1 -or $index -gt $tools.Count) { continue }
    $name = $tools[$index - 1]
    $options = @()
    if ($name -eq '登录自愈') {
        Write-Host '[1] -Status  [2] -Install  [3] -Heal  [4] -Uninstall  [0] 返回'
        $pick = Read-Host '输入编号'
        if ($pick -notmatch '^[1-4]$') { continue }
        $options = @(@('-Status','-Install','-Heal','-Uninstall')[[int]$pick - 1])
    }
    Start-Tool $name $options
}
