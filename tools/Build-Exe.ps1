<#
.SYNOPSIS
    Builds dist\DisplayTool.exe from DisplayTool.ps1 using ps2exe (versionable, no GUI tools).
.DESCRIPTION
    Installs the ps2exe module from PSGallery (CurrentUser, first run only),
    then compiles. Two flavors:
      -Console (default): keeps the console, used to verify read-only actions.
      -NoConsole: silent, for daily use / taskbar pin (logs to %TEMP%\DisplayTool.log).
    PowerShell 5.1 compatible.
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\tools\Build-Exe.ps1
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\tools\Build-Exe.ps1 -NoConsole
#>
[CmdletBinding()]
param(
    [switch]$NoConsole,
    [switch]$GUI,
    [string]$OutputFile = '',
    [string]$IconFile = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
if ($GUI) {
    $inputFile = Join-Path $root 'DisplayTool-GUI.ps1'
    if ([string]::IsNullOrWhiteSpace($OutputFile)) { $OutputFile = Join-Path $root 'dist\DisplayTool-GUI.exe' }
    # GUI always silent (no console window); WinForms requires STA.
    $NoConsole = $true
    $useSTA = $true
    $title = 'DisplayTool GUI'
    $desc = 'DisplayTool GUI - display manager with windows interface'
}
else {
    $inputFile = Join-Path $root 'DisplayTool.ps1'
    $useSTA = $false
    $title = 'DisplayTool'
    $desc = 'DisplayTool - optimal-based display orientation and resolution manager'
}
if (-not (Test-Path -LiteralPath $inputFile)) { throw ('Input not found: {0}' -f $inputFile) }
if ([string]::IsNullOrWhiteSpace($OutputFile)) {
    if ($NoConsole) { $OutputFile = Join-Path $root 'dist\DisplayTool.exe' }
    else { $OutputFile = Join-Path $root 'dist\DisplayTool-console.exe' }
}
if ([string]::IsNullOrWhiteSpace($IconFile)) {
    $IconFile = Join-Path $root 'Iconos\Iconsmind-Outline-Orientation-2-2.ico'
}

if (([System.Management.Automation.PSTypeName]'System.Management.Automation.PS2EXE').Type -eq $null -and
    (Get-Module -ListAvailable -Name ps2exe -ErrorAction SilentlyContinue) -eq $null) {
    Write-Output 'Installing ps2exe module (CurrentUser, first run only)...'
    Install-Module -Name ps2exe -Scope CurrentUser -Force -ErrorAction Stop
}
Import-Module ps2exe -ErrorAction Stop

$dist = Split-Path -Parent $OutputFile
if (-not (Test-Path -LiteralPath $dist)) { New-Item -ItemType Directory -Path $dist -Force | Out-Null }

$params = @{
    inputFile  = $inputFile
    outputFile = $OutputFile
    title      = $title
    description = $desc
    company    = 'DisplayTool Contributors'
    product    = 'DisplayTool'
    version    = '2.0.0'
    noConfigFile = $true
}
if (Test-Path -LiteralPath $IconFile) { $params['iconFile'] = $IconFile }
if ($NoConsole) { $params['noConsole'] = $true }
if ($useSTA) { $params['STA'] = $true }

Write-Output ('Compiling {0} ...' -f $OutputFile)
Invoke-ps2exe @params
Write-Output ('Built: {0}' -f $OutputFile)
Get-ChildItem -LiteralPath $OutputFile | Format-Table Name, Length, LastWriteTime -AutoSize | Out-String | Write-Output
