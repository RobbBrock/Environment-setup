@echo off
pwsh.exe -ExecutionPolicy Bypass -File "%~dp0clean-temp.ps1" %*
