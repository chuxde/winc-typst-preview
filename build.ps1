$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot 'typst-preview'
$version = (Get-Content "$root/plugin.json" -Raw -Encoding UTF8 | ConvertFrom-Json).version
$zipPath = Join-Path $PSScriptRoot "typst-preview-$version.zip"
$winc = (Get-Command winc.exe -ErrorAction SilentlyContinue).Source
if (!$winc) { $winc = "$env:LOCALAPPDATA\Programs\winc\winc.exe" }
& $winc plugin check $root | Out-Host
if ($LASTEXITCODE) { throw 'Winc plugin check failed' }
powershell.exe -NoProfile -File (Join-Path $PSScriptRoot 'tests\mode.ps1') | Out-Host
if ($LASTEXITCODE) { throw 'Mode toggle tests failed' }
# Winc 0.3.601 pack omits scripts referenced only through command arguments.
$files = 'plugin.json','README.md','split-right.svg','mode-toggle.svg','paste.ps1','paste-macos.js','mode.ps1','mode-macos.js'
$paths = $files | ForEach-Object { (Get-Item -LiteralPath (Join-Path $root $_)).FullName }
Compress-Archive -LiteralPath $paths -DestinationPath $zipPath -Force
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    if (Compare-Object $files $archive.Entries.FullName) { throw 'Unexpected ZIP contents' }
} finally { $archive.Dispose() }
Write-Output $zipPath
