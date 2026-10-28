@echo off
pwsh.exe -ExecutionPolicy Bypass -File "%~dp0update-packages.ps1" %*
