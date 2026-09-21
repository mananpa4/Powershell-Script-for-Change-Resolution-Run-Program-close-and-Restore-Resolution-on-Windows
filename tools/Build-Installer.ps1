<#
.SYNOPSIS
    Compiles installer\DisplayTool.iss with Inno Setup 7 (ISCC.exe).
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\tools\Build-Installer.ps1
#>
[CmdletBinding()]
param(
    [string]$IsccPath = 'C:\Program Files\Inno Setup 7\ISCC.exe'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$iss = Join-Path $root 'installer\DisplayTool.iss'
if (-not (Test-Path -LiteralPath $iss)) { throw ('ISS not found: {0}' -f $iss) }
if (-not (Test-Path -LiteralPath $IsccPath)) {
    throw ('ISCC.exe not found. Install Inno Setup 7 or pass -IsccPath. Tried: {0}' -f $IsccPath)
}

$dist = Join-Path $root 'dist'
if (-not (Test-Path -LiteralPath $dist)) { New-Item -ItemType Directory -Path $dist -Force | Out-Null }

# The installer ships dist\DisplayTool.exe: build it first if missing.
$exe = Join-Path $dist 'DisplayTool.exe'
if (-not (Test-Path -LiteralPath $exe)) {
    Write-Output 'DisplayTool.exe missing; building it first...'
    $buildExe = Join-Path $root 'tools\Build-Exe.ps1'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $buildExe -NoConsole
    if ($LASTEXITCODE -ne 0) { throw 'Build-Exe.ps1 failed; aborting installer build.' }
}

Write-Output ('Compiling {0} ...' -f $iss)
& $IsccPath $iss
if ($LASTEXITCODE -ne 0) { throw ('ISCC failed with exit code {0}.' -f $LASTEXITCODE) }
Write-Output 'Installer built. See dist\DisplayTool-Setup-*.exe'
Get-ChildItem -LiteralPath $dist -Filter 'DisplayTool-Setup-*.exe' | Format-Table Name, Length, LastWriteTime -AutoSize | Out-String | Write-Output
