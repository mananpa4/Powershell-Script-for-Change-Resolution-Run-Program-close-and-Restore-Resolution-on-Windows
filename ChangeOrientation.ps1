<# Ps1-To-Exe build metadata removed from source (see tools/Build-Exe.ps1).
   Original header was: ##[Ps1 To Exe] + obfuscated Kd3HDZ... lines.
   Keep this file clean; the builder injects metadata at compile time.
#>
<#
.SYNOPSIS
    Toggles the primary display orientation (landscape <-> portrait).
.DESCRIPTION
    Uses P/Invoke to user32.dll (EnumDisplaySettings / ChangeDisplaySettings).
    Validates with CDS_TEST before applying with CDS_UPDATEREGISTRY.
    PowerShell 5.1 compatible (Windows 7+). Primary monitor only.
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File ".\ChangeOrientation.ps1"
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File ".\ChangeOrientation.ps1" -Direction Clockwise
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File ".\ChangeOrientation.ps1" -Direction CounterClockwise -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('Toggle', 'Clockwise', 'CounterClockwise')]
    [string]$Direction = 'Toggle',

    # Reserved for future multi-monitor support (currently informational only).
    [string]$DeviceName = ''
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
        public const int DMDO_DEFAULT = 0;
        public const int DMDO_90 = 1;
        public const int DMDO_180 = 2;
        public const int DMDO_270 = 3;
        // dmFields flags so the driver honours width/height/orientation.
        public const int DM_PELSWIDTH = 0x00080000;
        public const int DM_PELSHEIGHT = 0x00100000;
        public const int DM_DISPLAYORIENTATION = 0x00000080;
    }
}
"@

function Ensure-NativeType {
    # B5 fix: do not re-Add-Type blindly (old code used SilentlyContinue and
    # failed silently on second run in the same session).
    if (([System.Management.Automation.PSTypeName]'DisplayTool.NativeMethods').Type -eq $null) {
        Add-Type -TypeDefinition $pinvokeCode -ErrorAction Stop
    }
}

function Set-ScreenResolutionAndOrientation {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [ValidateSet('Toggle', 'Clockwise', 'CounterClockwise')]
        [string]$Direction = 'Toggle'
    )

    Ensure-NativeType

    $dm = New-Object DisplayTool.DEVMODE
    $dm.dmDeviceName = New-Object String ([char]0, 32)
    $dm.dmFormName = New-Object String ([char]0, 32)
    $dm.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($dm)

    $ok = [DisplayTool.NativeMethods]::EnumDisplaySettings(
        $null, [DisplayTool.NativeMethods]::ENUM_CURRENT_SETTINGS, [ref]$dm)
    if ($ok -eq 0) {
        # Virtual/RDP drivers may answer 0; fall back to CIM for dimensions
        # (orientation unknown -> assume landscape). Real ChangeDisplaySettings
        # would fail there anyway; this keeps -WhatIf testable everywhere.
        try {
            $vc = Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop |
                Where-Object { $_.CurrentHorizontalResolution -ne $null } |
                Sort-Object -Property CurrentHorizontalResolution -Descending |
                Select-Object -First 1
            if ($vc -eq $null) { throw 'No video controller data.' }
            $dm.dmPelsWidth = [int]$vc.CurrentHorizontalResolution
            $dm.dmPelsHeight = [int]$vc.CurrentVerticalResolution
            $dm.dmDisplayOrientation = [DisplayTool.NativeMethods]::DMDO_DEFAULT
        }
        catch {
            Write-Error 'Failed To Change The Resolution (EnumDisplaySettings returned 0).'
            exit 2
        }
    }

    # Swap width and height (landscape <-> portrait dimensions).
    $temp = $dm.dmPelsHeight
    $dm.dmPelsHeight = $dm.dmPelsWidth
    $dm.dmPelsWidth = $temp

    # Orientation: Toggle preserves legacy behaviour (DEFAULT<->90);
    # explicit directions force 270 (clockwise) or 90 (counter-clockwise).
    switch ($Direction) {
        'Clockwise'        { $dm.dmDisplayOrientation = [DisplayTool.NativeMethods]::DMDO_270; break }
        'CounterClockwise' { $dm.dmDisplayOrientation = [DisplayTool.NativeMethods]::DMDO_90; break }
        default {
            if ($dm.dmDisplayOrientation -eq [DisplayTool.NativeMethods]::DMDO_DEFAULT -or
                $dm.dmDisplayOrientation -eq [DisplayTool.NativeMethods]::DMDO_180) {
                $dm.dmDisplayOrientation = [DisplayTool.NativeMethods]::DMDO_90
            }
            else {
                $dm.dmDisplayOrientation = [DisplayTool.NativeMethods]::DMDO_DEFAULT
            }
        }
    }

    # B6 fix: tell the driver which fields are valid.
    $dm.dmFields = ([DisplayTool.NativeMethods]::DM_PELSWIDTH -bor `
                    [DisplayTool.NativeMethods]::DM_PELSHEIGHT -bor `
                    [DisplayTool.NativeMethods]::DM_DISPLAYORIENTATION)

    if ($PSCmdlet.ShouldProcess(
            ('{0}x{1} orientation={2}' -f $dm.dmPelsWidth, $dm.dmPelsHeight, $dm.dmDisplayOrientation),
            'ChangeDisplaySettings')) {
        $iRet = [DisplayTool.NativeMethods]::ChangeDisplaySettings(
            [ref]$dm, [DisplayTool.NativeMethods]::CDS_TEST)
        if ($iRet -ne [DisplayTool.NativeMethods]::DISP_CHANGE_SUCCESSFUL) {
            $msg = switch ($iRet) {
                -1 { 'CDS_TEST failed (DISP_CHANGE_FAILED).' }
                -2 { 'Mode not supported by the driver (DISP_CHANGE_BADMODE). Expected on virtual/RDP displays.' }
                default { ('CDS_TEST returned code {0}.' -f $iRet) }
            }
            Write-Error ('Unable To Process Your Request. {0}' -f $msg)
            exit 1
        }

        $iRet = [DisplayTool.NativeMethods]::ChangeDisplaySettings(
            [ref]$dm, [DisplayTool.NativeMethods]::CDS_UPDATEREGISTRY)
        switch ($iRet) {
            ([DisplayTool.NativeMethods]::DISP_CHANGE_SUCCESSFUL) { Write-Output 'Success'; exit 0 }
            ([DisplayTool.NativeMethods]::DISP_CHANGE_RESTART) {
                Write-Warning 'You Need To Reboot For The Change To Happen. If You Feel Any Problem After Rebooting Then Try Safe Mode.'
                exit 3
            }
            default { Write-Error ('Failed To Change The Resolution (code {0})' -f $iRet); exit 1 }
        }
    }
    else {
        Write-Output ('WhatIf: would apply {0}x{1} orientation={2}' -f `
            $dm.dmPelsWidth, $dm.dmPelsHeight, $dm.dmDisplayOrientation)
    }
}

Set-ScreenResolutionAndOrientation -Direction $Direction
