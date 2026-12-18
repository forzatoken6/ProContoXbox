$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

Write-Host "=== Installing ProConToXbox Native Background Translator ===" -ForegroundColor Cyan

Stop-ScheduledTask -TaskName "ProConToXboxNative" -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "CommandLine LIKE '%ProConXbox.ps1%'" | Invoke-CimMethod -MethodName Terminate -ErrorAction SilentlyContinue

$InstallDir = "C:\ProConToXbox"
$LogDir = Join-Path $InstallDir "Logs"
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null

Copy-Item "$PSScriptRoot\ProConXbox.ps1" "$InstallDir\ProConXbox.ps1" -Force
Copy-Item "$PSScriptRoot\Config.xml" "$InstallDir\Config.xml" -Force
Copy-Item "$PSScriptRoot\Test-Input.bat" "$InstallDir\Test-Input.bat" -Force
Copy-Item "$PSScriptRoot\Test-Rumble.bat" "$InstallDir\Test-Rumble.bat" -Force
Copy-Item "$PSScriptRoot\Uninstall.bat" "$InstallDir\Uninstall.bat" -Force

$ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
Add-Content -Path (Join-Path $LogDir "install.log") -Value "[$ts] Installed ProConToXbox to $InstallDir (with Config.xml and Logs)."

Write-Host "[1/3] Checking ViGEmBus signed virtual Xbox bus driver..." -ForegroundColor Yellow
winget install --id Nefarius.ViGEmBus -e --accept-source-agreements --accept-package-agreements

Write-Host "[2/3] Ensuring ViGEm .NET client library is present..." -ForegroundColor Yellow
$DllPath = "$InstallDir\Nefarius.ViGEm.Client.dll"
if (-not (Test-Path $DllPath)) {
    $Nupkg = "$env:TEMP\vigem.zip"
    Invoke-WebRequest "https://www.nuget.org/api/v2/package/Nefarius.ViGEm.Client/1.21.256" -OutFile $Nupkg
    Expand-Archive $Nupkg -DestinationPath "$env:TEMP\vigem" -Force
    Copy-Item "$env:TEMP\vigem\lib\netstandard2.0\Nefarius.ViGEm.Client.dll" $DllPath -Force
}

Write-Host "[3/3] Registering silent background startup task..." -ForegroundColor Yellow
$Action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$InstallDir\ProConXbox.ps1`""
$Trigger = New-ScheduledTaskTrigger -AtLogOn
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit 0
Register-ScheduledTask -TaskName "ProConToXboxNative" -Action $Action -Trigger $Trigger -Settings $Settings -RunLevel Highest -Force | Out-Null
Start-ScheduledTask -TaskName "ProConToXboxNative"

Write-Host "`nDone! BetterJoy logarithmic HD Rumble encoder (160/320 Hz) and Config.xml are active." -ForegroundColor Green
Read-Host "Press Enter to close this window"
