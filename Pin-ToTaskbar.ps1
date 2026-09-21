<#
.SYNOPSIS
    Assisted taskbar pin for DisplayTool (best effort + guided fallback).
.DESCRIPTION
    Windows 10/11 block silent programmatic taskbar pinning (no supported API;
    only the user via right-click, or enterprise MDM/Group Policy layouts).
    This helper tries the legacy Shell "Pin to Taskbar" verb (works on
    Windows 7/8, some Windows 10 builds) and, when the OS blocks it
    (Windows 11 / recent Windows 10), opens the Start Menu folder and shows
    the 2-click manual steps. PowerShell 5.1 compatible.
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\Pin-ToTaskbar.ps1
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ShortcutName = 'DisplayTool Toggle.lnk'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-IsWindows11 {
    $v = [System.Environment]::OSVersion.Version
    return ($v.Major -eq 10 -and $v.Build -ge 22000) -or ($v.Major -gt 10)
}

$programs = [System.Environment]::GetFolderPath('Programs')
$folder = Join-Path $programs 'DisplayTool'
$lnk = Join-Path $folder $ShortcutName

if (-not (Test-Path -LiteralPath $lnk)) {
    Write-Warning ('Shortcut not found: {0}' -f $lnk)
    Write-Output 'Run Install.ps1 first (portable) or reinstall with the Setup, then run this helper again.'
    exit 2
}

$pinned = $false
try {
    $shell = New-Object -ComObject Shell.Application
    $ns = $shell.Namespace($folder)
    $item = $ns.ParseName($ShortcutName)
    if ($item -ne $null) {
        foreach ($verb in $item.Verbs()) {
            $name = [string]$verb.Name
            # Verb text is localized ("Anclar a la barra de tareas", "Pin to Taskbar", ...).
            if ($name -match 'taskbar|barra de tareas|barre des titiv') {
                if ($PSCmdlet.ShouldProcess($lnk, 'Pin to taskbar via Shell verb')) {
                    $verb.DoIt()
                    Start-Sleep -Seconds 2
                    $pinned = $true
                    Write-Output 'Pin verb executed. Check the taskbar.'
                }
                else {
                    Write-Output 'WhatIf: would execute the taskbar pin verb.'
                    exit 0
                }
                break
            }
        }
    }
}
catch {
    Write-Verbose ('Verb pin attempt failed (expected on Win10/11): {0}' -f $_.Exception.Message)
}

if (-not $pinned) {
    if (Get-IsWindows11) {
        $why = 'Windows 11 blocks programmatic pinning.'
    }
    else {
        $why = 'This Windows build blocks programmatic pinning.'
    }
    Write-Output ('{0} Finish with 2 clicks:' -f $why)
    Write-Output '  1. In the folder window that just opened, RIGHT-CLICK "DisplayTool Toggle".'
    Write-Output '  2. Choose "Pin to taskbar" (Anclar a la barra de tareas).'
    Write-Output 'Enterprise alternative: deploy via MDM/Group Policy taskbar layout (LayoutModification.xml).'
    if ($PSCmdlet.ShouldProcess($folder, 'Open Start Menu folder for manual pin')) {
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $folder)
    }
    $wshell = New-Object -ComObject WScript.Shell
    [void]$wshell.Popup(
        "Windows bloquea el anclado automatico.`n`n" +
        'Haz clic derecho en "DisplayTool Toggle" y elige "Anclar a la barra de tareas".',
        0, 'DisplayTool - anclar a la barra de tareas', 0x40)
    exit 3
}

exit 0
