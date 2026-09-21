<#
.SYNOPSIS
    Changes resolution, runs a program, waits, then restores the original resolution.
.DESCRIPTION
    Fixed version (2026-09-20, bugs B1-B6):
      B1: saves the CURRENT resolution BEFORE changing anything (old code rotated first).
      B2: restores the SAVED resolution instead of hardcoded 1920x1080.
      B3: no longer runs Install-Module on every launch; pure P/Invoke, zero internet.
      B4: waits via Start-Process -PassThru + WaitForExit with timeout (no fragile Path polling).
      B5: guards Add-Type so a second run in the same session does not fail silently.
      B6: sets dmFields (DM_PELSWIDTH|DM_PELSHEIGHT) so drivers honour the change.
    PowerShell 5.1 compatible (Windows 7+). Primary monitor only.
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File ".\Powershell Script for Change Resolution Run Program close and Restore Resolution on Windows.ps1" -AppPath "C:\Program Files\TeamViewer\TeamViewer.exe" -Width 1400 -Height 1050
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$AppPath = 'C:\Program Files\TeamViewer\TeamViewer.exe',
    [int]$Width = 1400,
    [int]$Height = 1050,
    [string]$AppArgs = '',
    [int]$PollSeconds = 2,
    [int]$TimeoutMinutes = 0,   # 0 = wait indefinitely
    [switch]$SkipResolutionChange
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$pinvokeCode = @"
using System;
using System.Runtime.InteropServices;

namespace DisplayTool
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DEVMODE
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmDeviceName;
        public short  dmSpecVersion;
        public short  dmDriverVersion;
        public short  dmSize;
        public short  dmDriverExtra;
        public int    dmFields;
        public int    dmPositionX;
        public int    dmPositionY;
        public int    dmDisplayOrientation;
        public int    dmDisplayFixedOutput;
        public short  dmColor;
        public short  dmDuplex;
        public short  dmYResolution;
        public short  dmTTOption;
        public short  dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmFormName;
        public short  dmLogPixels;
        public short  dmBitsPerPel;
        public int    dmPelsWidth;
        public int    dmPelsHeight;
        public int    dmDisplayFlags;
        public int    dmDisplayFrequency;
        public int    dmICMMethod;
        public int    dmICMIntent;
        public int    dmMediaType;
        public int    dmDitherType;
        public int    dmReserved1;
        public int    dmReserved2;
        public int    dmPanningWidth;
        public int    dmPanningHeight;
    };

    public static class NativeMethods
    {
        [DllImport("user32.dll", CharSet = CharSet.Ansi)]
        public static extern int EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);
        [DllImport("user32.dll", CharSet = CharSet.Ansi)]
        public static extern int ChangeDisplaySettings(ref DEVMODE devMode, int flags);

        public const int ENUM_CURRENT_SETTINGS = -1;
        public const int CDS_UPDATEREGISTRY = 0x01;
        public const int CDS_TEST = 0x02;
        public const int DISP_CHANGE_SUCCESSFUL = 0;
        public const int DISP_CHANGE_RESTART = 1;
        public const int DISP_CHANGE_FAILED = -1;
        public const int DM_PELSWIDTH = 0x00080000;
        public const int DM_PELSHEIGHT = 0x00100000;
    }
}
"@

function Ensure-NativeType {
    if (([System.Management.Automation.PSTypeName]'DisplayTool.NativeMethods').Type -eq $null) {
        Add-Type -TypeDefinition $pinvokeCode -ErrorAction Stop
    }
}

function Get-CurrentResolution {
    Ensure-NativeType
    $dm = New-Object DisplayTool.DEVMODE
    $dm.dmDeviceName = New-Object String ([char]0, 32)
    $dm.dmFormName = New-Object String ([char]0, 32)
    $dm.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($dm)
    $ok = [DisplayTool.NativeMethods]::EnumDisplaySettings(
        $null, [DisplayTool.NativeMethods]::ENUM_CURRENT_SETTINGS, [ref]$dm)
    if ($ok -eq 0) { throw 'EnumDisplaySettings failed to read current resolution.' }
    return $dm
}

function Set-ResolutionPure {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([int]$Width, [int]$Height)

    $dm = Get-CurrentResolution
    $dm.dmPelsWidth = $Width
    $dm.dmPelsHeight = $Height
    $dm.dmFields = ([DisplayTool.NativeMethods]::DM_PELSWIDTH -bor `
                    [DisplayTool.NativeMethods]::DM_PELSHEIGHT)

    if ($PSCmdlet.ShouldProcess(('{0}x{1}' -f $Width, $Height), 'Set resolution')) {
        $t = [DisplayTool.NativeMethods]::ChangeDisplaySettings(
            [ref]$dm, [DisplayTool.NativeMethods]::CDS_TEST)
        if ($t -eq [DisplayTool.NativeMethods]::DISP_CHANGE_FAILED) {
            throw ('Resolution {0}x{1} rejected by driver (CDS_TEST failed).' -f $Width, $Height)
        }
        $r = [DisplayTool.NativeMethods]::ChangeDisplaySettings(
            [ref]$dm, [DisplayTool.NativeMethods]::CDS_UPDATEREGISTRY)
        if ($r -ne [DisplayTool.NativeMethods]::DISP_CHANGE_SUCCESSFUL) {
            throw ('ChangeDisplaySettings failed with code {0}.' -f $r)
        }
        Write-Output ('Resolution set to {0}x{1}.' -f $Width, $Height)
    }
    else {
        Write-Output ('WhatIf: would set resolution to {0}x{1}.' -f $Width, $Height)
    }
}

# ---- Validate inputs (before touching the display) ----
if ([string]::IsNullOrWhiteSpace($AppPath)) { throw 'AppPath is empty.' }
if (-not (Test-Path -LiteralPath $AppPath)) { throw ('App not found: {0}' -f $AppPath) }
if ($Width -le 0 -or $Height -le 0) { throw 'Width and Height must be positive.' }

# B1 fix: save ORIGINAL resolution FIRST, before any change.
$original = Get-CurrentResolution
Write-Output ('Original resolution: {0}x{1}.' -f $original.dmPelsWidth, $original.dmPelsHeight)

$proc = $null
try {
    if (-not $SkipResolutionChange) {
        Set-ResolutionPure -Width $Width -Height $Height
    }

    Write-Output ('Launching: {0} {1}' -f $AppPath, $AppArgs)
    if ($PSCmdlet.ShouldProcess($AppPath, 'Start process and wait')) {
        if ([string]::IsNullOrWhiteSpace($AppArgs)) {
            $proc = Start-Process -FilePath $AppPath -PassThru -ErrorAction Stop
        }
        else {
            $proc = Start-Process -FilePath $AppPath -ArgumentList $AppArgs -PassThru -ErrorAction Stop
        }

        # B4 fix: WaitForExit with timeout instead of fragile (Get-Process | ? Path) polling.
        $deadline = $null
        if ($TimeoutMinutes -gt 0) { $deadline = (Get-Date).AddMinutes($TimeoutMinutes) }
        while (-not $proc.HasExited) {
            $proc.WaitForExit($PollSeconds * 1000) | Out-Null
            if ($deadline -ne $null -and (Get-Date) -gt $deadline) {
                Write-Warning ('Timeout of {0} min reached; leaving the app running and restoring resolution.' -f $TimeoutMinutes)
                break
            }
        }
        Write-Output 'Application exited (or timeout reached).'
    }
    else {
        Write-Output 'WhatIf: would launch the application here.'
    }
}
finally {
    # B2 fix: restore the SAVED resolution, not a hardcoded one.
    if (-not $SkipResolutionChange) {
        try {
            Set-ResolutionPure -Width $original.dmPelsWidth -Height $original.dmPelsHeight
            Write-Output 'Original resolution restored.'
        }
        catch {
            Write-Warning ('Could not restore original resolution {0}x{1}: {2}' -f `
                $original.dmPelsWidth, $original.dmPelsHeight, $_.Exception.Message)
            exit 1
        }
    }
}
