@echo off
title Install ProConToXbox Background Service
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Source\Install.ps1"
