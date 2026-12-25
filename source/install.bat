@echo off
title ProConToXbox v1.1.0 Installer
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell.exe -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File \"%~dp0Source\Install.ps1\"' -Verb RunAs -Wait"
