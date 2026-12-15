$ErrorActionPreference='Stop'
$locator=Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs=& $locator -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
& (Join-Path $vs 'Common7\Tools\Launch-VsDevShell.ps1') -Arch amd64 -HostArch amd64 -SkipAutomaticLocation | Out-Null
$dir = Join-Path (Split-Path $PSScriptRoot) 'native'
$testDir = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ('AzurText-'+[guid]::NewGuid()))
Push-Location $dir
try {
    & rc.exe /nologo /fo "$testDir\ui.res" resources.rc
    if ($LASTEXITCODE) { throw 'resource build failed' }
    & cl.exe /nologo /TC /utf-8 /std:c17 /O2 /MT /W3 /DUNICODE /D_UNICODE /I. "/Fo$testDir\\" "/Fe$testDir\Rendering.exe" ..\tests\rendering.c fonts.c gpu.c /link "$testDir\ui.res" /SUBSYSTEM:CONSOLE /MANIFEST:NO user32.lib gdi32.lib
    if ($LASTEXITCODE) { throw 'test build failed' }
    & "$testDir\Rendering.exe"
    if ($LASTEXITCODE) { throw 'rendering checks failed' }
} finally {
    Pop-Location
    for ($attempt=0; $attempt -lt 20; $attempt++) {
        try {
            Get-ChildItem -LiteralPath $testDir.FullName -File | Remove-Item -Force -ErrorAction Stop
            [IO.Directory]::Delete($testDir.FullName)
            break
        } catch {
            if ($attempt -eq 19) { throw }
            Start-Sleep -Milliseconds 250
        }
    }
}
