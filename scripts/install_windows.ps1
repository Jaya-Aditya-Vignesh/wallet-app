# Builds Wallet Local (Windows Release) and updates the permanent per-user install.
# Local finance data (SQLite, device_id.txt, delta logs, OAuth token) lives in
# %APPDATA% and is never touched by reinstalling.

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $projectRoot

Write-Host 'Building Windows Release...' -ForegroundColor Cyan
flutter build windows --release --dart-define-from-file=dart_defines.json
if ($LASTEXITCODE -ne 0) {
    throw 'Flutter Windows release build failed.'
}

$source = Join-Path $projectRoot 'build\windows\x64\runner\Release'
$installDir = Join-Path $env:LOCALAPPDATA 'Programs\Wallet Local'
$exePath = Join-Path $installDir 'wallet_clone.exe'

# Stop running installed copy if open and wait briefly for DLL locks to release
$running = Get-Process -Name 'wallet_clone' -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -eq $exePath }
if ($running) {
    $running | Stop-Process -Force
    Start-Sleep -Seconds 1
}

if (Test-Path $installDir) {
    Remove-Item -Path (Join-Path $installDir '*') -Recurse -Force
} else {
    New-Item -ItemType Directory -Path $installDir -Force | Out-Null
}

Copy-Item -Path (Join-Path $source '*') -Destination $installDir -Recurse -Force
Copy-Item -Path (Join-Path $projectRoot 'windows\runner\resources\app_icon.ico') -Destination (Join-Path $installDir 'app_icon.ico') -Force

$iconPath = (Join-Path $installDir 'app_icon.ico') + ',0'
$shell = New-Object -ComObject WScript.Shell

$desktopPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Wallet Local.lnk'
$dShortcut = $shell.CreateShortcut($desktopPath)
$dShortcut.TargetPath = $exePath
$dShortcut.WorkingDirectory = $installDir
$dShortcut.IconLocation = $iconPath
$dShortcut.Description = 'Wallet Local - Offline-First Personal Finance'
$dShortcut.Save()

$startMenuDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$startMenuPath = Join-Path $startMenuDir 'Wallet Local.lnk'
$sShortcut = $shell.CreateShortcut($startMenuPath)
$sShortcut.TargetPath = $exePath
$sShortcut.WorkingDirectory = $installDir
$sShortcut.IconLocation = $iconPath
$sShortcut.Description = 'Wallet Local - Offline-First Personal Finance'
$sShortcut.Save()

Write-Host "Installed permanently to: $installDir" -ForegroundColor Green
Write-Host "Desktop shortcut: $desktopPath" -ForegroundColor Green
Write-Host "Start Menu shortcut: $startMenuPath" -ForegroundColor Green
