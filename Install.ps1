<#
.SYNOPSIS
    Portable install: creates Desktop + Start Menu shortcuts for DisplayTool (no admin).
.DESCRIPTION
    Creates .lnk shortcuts pointing to co.cmd with hotkey Ctrl+Shift+Alt+F12.
    Per-user only (Desktop + %APPDATA%\Microsoft\Windows\Start Menu\Programs).
    PowerShell 5.1 compatible. Run Uninstall.ps1 to remove them.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Hotkey = 'CTRL+SHIFT+ALT+F12',
    [string]$TargetDir = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($TargetDir)) {
    $TargetDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}
$launcher = Join-Path $TargetDir 'DisplayTool.exe'
if (-not (Test-Path -LiteralPath $launcher)) {
    # Portable folder without the compiled exe: fall back to the silent launcher.
    $launcher = Join-Path $TargetDir 'co.cmd'
}
if (-not (Test-Path -LiteralPath $launcher)) {
    throw ('Launcher not found: {0}' -f $launcher)
}

$shell = New-Object -ComObject WScript.Shell
$desktop = $shell.SpecialFolders('Desktop')
$programs = $shell.SpecialFolders('Programs')
$appFolder = Join-Path $programs 'DisplayTool'
if (-not (Test-Path -LiteralPath $appFolder)) {
    if ($PSCmdlet.ShouldProcess($appFolder, 'Create Start Menu folder')) {
        New-Item -ItemType Directory -Path $appFolder -Force | Out-Null
    }
}

$icon = Join-Path $TargetDir 'Iconos\Iconsmind-Outline-Orientation-2-2.ico'
if (-not (Test-Path -LiteralPath $icon)) { $icon = $launcher }

$shortcuts = @(
    (Join-Path $desktop 'DisplayTool Toggle.lnk'),
    (Join-Path $appFolder 'DisplayTool Toggle.lnk')
)

foreach ($lnk in $shortcuts) {
    if ($PSCmdlet.ShouldProcess($lnk, 'Create shortcut')) {
        $sc = $shell.CreateShortcut($lnk)
        $sc.TargetPath = $launcher
        $sc.WorkingDirectory = $TargetDir
        $sc.Description = 'DisplayTool - toggle screen orientation (optimal-based)'
        $sc.Hotkey = $Hotkey
        if (Test-Path -LiteralPath $icon) { $sc.IconLocation = $icon }
        $sc.Save()
        Write-Output ('Created: {0} (hotkey {1})' -f $lnk, $Hotkey)
    }
    else {
        Write-Output ('WhatIf: would create {0}' -f $lnk)
    }
}
Write-Output 'Portable install done. No registry changes, no admin needed.'
