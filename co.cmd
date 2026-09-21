@echo off
rem DisplayTool launcher - silent, portable, re-locatable (%~dp0).
rem Bat-To-Exe build metadata removed from source (see tools/Build-Exe.ps1).
rem Prefers DisplayTool.ps1 v2 (optimal-based toggle); falls back to legacy ChangeOrientation.ps1.
setlocal
if exist "%~dp0DisplayTool.ps1" (
    powershell.exe -windowstyle hidden -ExecutionPolicy Bypass -File "%~dp0DisplayTool.ps1" -Action Toggle
) else (
    powershell.exe -windowstyle hidden -ExecutionPolicy Bypass -File "%~dp0ChangeOrientation.ps1"
)
endlocal
