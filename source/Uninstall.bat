<# :
@echo off
title Uninstall ProConToXbox
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression ([System.IO.File]::ReadAllText('%~f0'))"
exit /b
#>

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process cmd.exe -ArgumentList "/c `"%~f0`"" -Verb RunAs
    exit
}

Write-Host "Removing ProConToXbox background service..." -ForegroundColor Yellow
Stop-ScheduledTask -TaskName "ProConToXboxNative" -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "ProConToXboxNative" -Confirm:$false -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "CommandLine LIKE '%ProConXbox.ps1%'" | Invoke-CimMethod -MethodName Terminate -ErrorAction SilentlyContinue
Remove-Item "C:\ProConToXbox" -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "Uninstalled cleanly!" -ForegroundColor Green
Read-Host "Press Enter to close this window"
