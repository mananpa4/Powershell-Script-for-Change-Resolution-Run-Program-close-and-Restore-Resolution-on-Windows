<#
.SYNOPSIS
    DisplayTool v2 - portable display manager (optimal resolution + orientation + run-program).
.DESCRIPTION
    Pure P/Invoke to user32.dll. No Install-Module, no internet needed.
    PowerShell 5.1 compatible (Windows 7+). Primary monitor only.

    - Detects the OPTIMAL (native, max-area) resolution by enumerating all
      display modes, and toggles orientation FROM that baseline instead of
      from whatever degraded mode happens to be active.
    - Every change goes through CDS_TEST first, then CDS_UPDATEREGISTRY,
      and RunProgram always restores the saved mode in a finally block.
    - Supports -WhatIf and logs to %TEMP%\DisplayTool.log (use -NoLog to disable).
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\DisplayTool.ps1 -Action ShowOptimal
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\DisplayTool.ps1 -Action Toggle
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\DisplayTool.ps1 -Action Toggle -Direction Clockwise -WhatIf
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\DisplayTool.ps1 -Action RunProgram -AppPath "C:\Windows\System32\notepad.exe" -Width 1400 -Height 1050
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('Toggle', 'Landscape', 'Portrait', 'PortraitClockwise',
                 'ShowCurrent', 'ShowOptimal', 'ListModes', 'ListDisplays', 'RunProgram')]
    [string]$Action = 'Toggle',

    [ValidateSet('Toggle', 'Clockwise', 'CounterClockwise')]
    [string]$Direction = 'Toggle',

    [string]$AppPath = '',
    [string]$AppArgs = '',
    [int]$Width = 0,
    [int]$Height = 0,
    [int]$PollSeconds = 2,
    [int]$TimeoutMinutes = 0,
    [string]$Config = '',
    [string]$LogPath = '',
    [switch]$NoLog,
    [string]$DeviceName = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:LogFile = $null
if (-not $NoLog) {
    if ([string]::IsNullOrWhiteSpace($LogPath)) {
        $tmp = [System.Environment]::GetEnvironmentVariable('TEMP')
        if ([string]::IsNullOrWhiteSpace($tmp)) { $tmp = $env:TEMP }
        $script:LogFile = Join-Path $tmp 'DisplayTool.log'
    }
    else {
        $script:LogFile = $LogPath
    }
}

function Write-Log {
    param([string]$Message)
    $line = ('{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $Message)
    Write-Verbose $line
    if ($script:LogFile -ne $null -and -not [string]::IsNullOrWhiteSpace($script:LogFile)) {
        try { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue } catch { }
    }
}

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
        [DllImport("user32.dll", CharSet = CharSet.Ansi)]
        public static extern int ChangeDisplaySettingsEx(string deviceName, ref DEVMODE devMode, System.IntPtr hwnd, int flags, System.IntPtr lParam);
        [DllImport("user32.dll", CharSet = CharSet.Ansi)]
        public static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum, ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);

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
        public const int DM_PELSWIDTH = 0x00080000;
        public const int DM_PELSHEIGHT = 0x00100000;
        public const int DM_DISPLAYORIENTATION = 0x00000080;
        public const int DM_DISPLAYFREQUENCY = 0x00400000;
        public const int DISPLAY_DEVICE_ATTACHED_TO_DESKTOP = 0x1;
        public const int DISPLAY_DEVICE_PRIMARY_DEVICE = 0x4;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DISPLAY_DEVICE
    {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string DeviceKey;
    }
}
"@

function Ensure-NativeType {
    if (([System.Management.Automation.PSTypeName]'DisplayTool.NativeMethods').Type -eq $null) {
        Add-Type -TypeDefinition $pinvokeCode -ErrorAction Stop
    }
}

function New-DevMode {
    $dm = New-Object DisplayTool.DEVMODE
    $dm.dmDeviceName = New-Object String ([char]0, 32)
    $dm.dmFormName = New-Object String ([char]0, 32)
    $dm.dmSize = [System.Runtime.InteropServices.Marshal]::SizeOf($dm)
    return $dm
}

function Get-FallbackResolution {
    # Virtual/RDP drivers (e.g. "Honor Virtual Display Device") sometimes
    # answer 0 to EnumDisplaySettings(NULL). Fall back to CIM + SystemMetrics.
    $w = 0
    $h = 0
    $freq = 0
    $bpp = 0
    try {
        $vc = Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue |
            Where-Object { $_.CurrentHorizontalResolution -ne $null } |
            Sort-Object -Property CurrentHorizontalResolution -Descending |
            Select-Object -First 1
        if ($vc -ne $null) {
            $w = [int]$vc.CurrentHorizontalResolution
            $h = [int]$vc.CurrentVerticalResolution
            if ($vc.CurrentRefreshRate -ne $null) { $freq = [int]$vc.CurrentRefreshRate }
            if ($vc.CurrentBitsPerPixel -ne $null) { $bpp = [int]$vc.CurrentBitsPerPixel }
        }
    }
    catch { }
    if ($w -le 0 -or $h -le 0) {
        try {
            Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
            $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $w = $b.Width
            $h = $b.Height
        }
        catch { }
    }
    if ($w -le 0 -or $h -le 0) { throw 'Could not detect display resolution (EnumDisplaySettings + CIM + WinForms all failed).' }
    return @{ Width = $w; Height = $h; Frequency = $freq; Bpp = $bpp }
}

function Get-DisplayDevices {
    # Lists active display adapters (\\.\DISPLAY1...) with monitor friendly name.
    Ensure-NativeType
    $list = @()
    $i = [uint32]0
    while ($i -lt 32) {
        $dd = New-Object DisplayTool.DISPLAY_DEVICE
        $dd.cb = [System.Runtime.InteropServices.Marshal]::SizeOf($dd)
        $ok = [DisplayTool.NativeMethods]::EnumDisplayDevices($null, $i, [ref]$dd, 0)
        if (-not $ok) { break }
        $i++
        if (($dd.StateFlags -band [DisplayTool.NativeMethods]::DISPLAY_DEVICE_ATTACHED_TO_DESKTOP) -eq 0) { continue }
        $monitor = ''
        $m = New-Object DisplayTool.DISPLAY_DEVICE
        $m.cb = [System.Runtime.InteropServices.Marshal]::SizeOf($m)
        if ([DisplayTool.NativeMethods]::EnumDisplayDevices($dd.DeviceName, 0, [ref]$m, 0)) {
            $monitor = $m.DeviceString
        }
        $list += (New-Object PSObject -Property @{
            DisplayName = $dd.DeviceName
            Adapter     = $dd.DeviceString
            Monitor     = $monitor
            IsPrimary   = (($dd.StateFlags -band [DisplayTool.NativeMethods]::DISPLAY_DEVICE_PRIMARY_DEVICE) -ne 0)
        })
    }
    return $list
}

function Resolve-DeviceName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
    $t = $Name.Trim()
    if ($t -match '^\d+$') { return ('\\.\DISPLAY{0}' -f $t) }
    $devs = Get-DisplayDevices
    foreach ($d in $devs) {
        if ($d.DisplayName -ieq $t) { return $d.DisplayName }
    }
    $known = ($devs | ForEach-Object { $_.DisplayName }) -join ', '
    throw ('Unknown display "{0}". Available: {1} (or number 1, 2...).' -f $Name, $known)
}

function Get-EnumDeviceParam {
    param([string]$DeviceName)
    if ([string]::IsNullOrWhiteSpace($DeviceName)) { return $null }
    return $DeviceName
}

function Get-CurrentDisplay {
    param([string]$DeviceName = '')
    Ensure-NativeType
    $dm = New-DevMode
    $ok = [DisplayTool.NativeMethods]::EnumDisplaySettings(
        (Get-EnumDeviceParam $DeviceName), [DisplayTool.NativeMethods]::ENUM_CURRENT_SETTINGS, [ref]$dm)
    if ($ok -ne 0) { return $dm }
    if ([string]::IsNullOrWhiteSpace($DeviceName)) {
        # Fallback for virtual/RDP displays: synthesize DEVMODE from CIM data.
        Write-Log 'EnumDisplaySettings(current) returned 0; using CIM fallback.'
        $fb = Get-FallbackResolution
        $dm.dmPelsWidth = $fb.Width
        $dm.dmPelsHeight = $fb.Height
        $dm.dmDisplayOrientation = [DisplayTool.NativeMethods]::DMDO_DEFAULT
        $dm.dmDisplayFrequency = $fb.Frequency
        $dm.dmBitsPerPel = [int16]$fb.Bpp
        return $dm
    }
    throw ('EnumDisplaySettings failed for device "{0}".' -f $DeviceName)
}

function Get-AllDisplayModes {
    param([string]$DeviceName = '')
    Ensure-NativeType
    $modes = @()
    $modeNum = 0
    while ($modeNum -lt 1000) {
        $dm = New-DevMode
        $ok = [DisplayTool.NativeMethods]::EnumDisplaySettings((Get-EnumDeviceParam $DeviceName), $modeNum, [ref]$dm)
        if ($ok -eq 0) { break }
        if ($dm.dmPelsWidth -gt 0 -and $dm.dmPelsHeight -gt 0) { $modes += $dm }
        $modeNum++
    }
    return $modes
}

function Get-OptimalResolution {
    param([string]$DeviceName = '')
    # Optimal = largest area; tie-break: higher frequency, then wider.
    $modes = Get-AllDisplayModes -DeviceName $DeviceName
    if ($modes -ne $null -and $modes.Count -gt 0) {
        $best = $modes[0]
        $bestArea = $best.dmPelsWidth * $best.dmPelsHeight
        foreach ($m in $modes) {
            $area = $m.dmPelsWidth * $m.dmPelsHeight
            $better = $false
            if ($area -gt $bestArea) { $better = $true }
            elseif ($area -eq $bestArea) {
                if ($m.dmDisplayFrequency -gt $best.dmDisplayFrequency) { $better = $true }
                elseif ($m.dmDisplayFrequency -eq $best.dmDisplayFrequency -and $m.dmPelsWidth -gt $best.dmPelsWidth) { $better = $true }
            }
            if ($better) { $best = $m; $bestArea = $area }
        }
        return $best
    }
    # Fallback: enumeration empty (virtual/RDP driver) -> assume current is optimal.
    Write-Log 'Mode enumeration empty; assuming current resolution is optimal (fallback).'
    return (Get-CurrentDisplay -DeviceName $DeviceName)
}

function Get-EffectiveFrequency {
    # Only pin the refresh rate when it comes from a real mode enumeration.
    # Stale CIM fallback values (e.g. 59 Hz on a 165 Hz panel) cause BADMODE.
    param($Mode, [string]$DeviceName = '')
    $modes = Get-AllDisplayModes -DeviceName $DeviceName
    if ($modes -ne $null -and $modes.Count -gt 0) { return $Mode.dmDisplayFrequency }
    return 0
}

function Get-DispChangeMessage {
    param([int]$Code)
    switch ($Code) {
        0 { return 'OK' }
        1 { return 'Reboot required (DISP_CHANGE_RESTART).' }
        -1 { return 'Generic failure (DISP_CHANGE_FAILED).' }
        -2 { return 'Mode not supported by the driver (DISP_CHANGE_BADMODE). Expected on virtual/RDP displays.' }
        -3 { return 'Could not write to registry (DISP_CHANGE_NOTUPDATED).' }
        -4 { return 'Invalid flags (DISP_CHANGE_BADFLAGS).' }
        -5 { return 'Invalid parameter (DISP_CHANGE_BADPARAM).' }
        -6 { return 'DualView not supported (DISP_CHANGE_BADDUALVIEW).' }
    }
    return ('Unknown code {0}.' -f $Code)
}

function Invoke-ApplyMode {
    param($Dm, [string]$DeviceName = '')
    if ([string]::IsNullOrWhiteSpace($DeviceName)) {
        $t = [DisplayTool.NativeMethods]::ChangeDisplaySettings(
            [ref]$Dm, [DisplayTool.NativeMethods]::CDS_TEST)
        if ($t -ne [DisplayTool.NativeMethods]::DISP_CHANGE_SUCCESSFUL) {
            throw ('Mode rejected (CDS_TEST): {0}' -f (Get-DispChangeMessage $t))
        }
        return ([DisplayTool.NativeMethods]::ChangeDisplaySettings(
            [ref]$Dm, [DisplayTool.NativeMethods]::CDS_UPDATEREGISTRY))
    }
    $t = [DisplayTool.NativeMethods]::ChangeDisplaySettingsEx(
        $DeviceName, [ref]$Dm, [System.IntPtr]::Zero,
        [DisplayTool.NativeMethods]::CDS_TEST, [System.IntPtr]::Zero)
    if ($t -ne [DisplayTool.NativeMethods]::DISP_CHANGE_SUCCESSFUL) {
        throw ('Mode rejected (CDS_TEST) on {0}: {1}' -f $DeviceName, (Get-DispChangeMessage $t))
    }
    return ([DisplayTool.NativeMethods]::ChangeDisplaySettingsEx(
        $DeviceName, [ref]$Dm, [System.IntPtr]::Zero,
        [DisplayTool.NativeMethods]::CDS_UPDATEREGISTRY, [System.IntPtr]::Zero))
}

function Set-DisplayMode {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([int]$W, [int]$H, [int]$Orientation, [int]$Frequency = 0, [string]$DeviceName = '')

    $dm = Get-CurrentDisplay -DeviceName $DeviceName
    $dm.dmPelsWidth = $W
    $dm.dmPelsHeight = $H
    $dm.dmDisplayOrientation = $Orientation
    $dm.dmFields = ([DisplayTool.NativeMethods]::DM_PELSWIDTH -bor `
                    [DisplayTool.NativeMethods]::DM_PELSHEIGHT -bor `
                    [DisplayTool.NativeMethods]::DM_DISPLAYORIENTATION)
    if ($Frequency -gt 0) {
        $dm.dmDisplayFrequency = $Frequency
        $dm.dmFields = $dm.dmFields -bor [DisplayTool.NativeMethods]::DM_DISPLAYFREQUENCY
    }

    $label = ('{0}x{1} orientation={2}' -f $W, $H, $Orientation)
    if (-not [string]::IsNullOrWhiteSpace($DeviceName)) { $label = ('[{0}] {1}' -f $DeviceName, $label) }
    if ($PSCmdlet.ShouldProcess($label, 'ChangeDisplaySettings')) {
        Write-Log ('Applying {0}' -f $label)
        $r = Invoke-ApplyMode $dm -DeviceName $DeviceName
        if ($r -eq -2 -and $Frequency -gt 0) {
            # BADMODE is often caused by the frequency: retry without pinning it.
            Write-Log 'BADMODE with frequency; retrying without DM_DISPLAYFREQUENCY.'
            $dm.dmDisplayFrequency = 0
            $dm.dmFields = $dm.dmFields -band (-bnot [DisplayTool.NativeMethods]::DM_DISPLAYFREQUENCY)
            $r = Invoke-ApplyMode $dm -DeviceName $DeviceName
        }
        if ($r -eq [DisplayTool.NativeMethods]::DISP_CHANGE_SUCCESSFUL) {
            Write-Log ('Applied {0}' -f $label)
            Write-Output 'Success'
            return 0
        }
        elseif ($r -eq [DisplayTool.NativeMethods]::DISP_CHANGE_RESTART) {
            Write-Warning 'You Need To Reboot For The Change To Happen.'
            return 3
        }
        else {
            throw ('ChangeDisplaySettings: {0}' -f (Get-DispChangeMessage $r))
        }
    }
    else {
        Write-Output ('WhatIf: would apply {0}' -f $label)
        return 0
    }
}

function Get-PortraitOrientation {
    param([string]$Direction)
    if ($Direction -eq 'Clockwise') { return [DisplayTool.NativeMethods]::DMDO_270 }
    return [DisplayTool.NativeMethods]::DMDO_90
}

function Invoke-OrientationToggle {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$Direction, [string]$DeviceName = '')

    $optimal = Get-OptimalResolution -DeviceName $DeviceName
    $ow = $optimal.dmPelsWidth
    $oh = $optimal.dmPelsHeight
    $freq = Get-EffectiveFrequency -Mode $optimal -DeviceName $DeviceName
    Write-Log ('Optimal detected: {0}x{1} @{2}Hz' -f $ow, $oh, $freq)

    $cur = Get-CurrentDisplay -DeviceName $DeviceName
    $isLandscape = ($cur.dmDisplayOrientation -eq [DisplayTool.NativeMethods]::DMDO_DEFAULT -or `
                    $cur.dmDisplayOrientation -eq [DisplayTool.NativeMethods]::DMDO_180)
    $atOptimalLandscape = ($isLandscape -and $cur.dmPelsWidth -eq $ow -and $cur.dmPelsHeight -eq $oh)
    $atOptimalPortrait = ((-not $isLandscape) -and $cur.dmPelsWidth -eq $oh -and $cur.dmPelsHeight -eq $ow)

    if ($atOptimalLandscape) {
        $po = Get-PortraitOrientation -Direction $Direction
        Write-Log 'At optimal landscape -> switching to portrait (from optimal).'
        return (Set-DisplayMode -W $oh -H $ow -Orientation $po -Frequency 0 -DeviceName $DeviceName)
    }
    elseif ($atOptimalPortrait) {
        Write-Log 'At optimal portrait -> restoring optimal landscape.'
        return (Set-DisplayMode -W $ow -H $oh `
            -Orientation ([DisplayTool.NativeMethods]::DMDO_DEFAULT) -Frequency $freq -DeviceName $DeviceName)
    }
    else {
        # Degraded/unknown mode: landscape-ish -> portrait-optimal, else optimal landscape.
        if ($cur.dmPelsWidth -ge $cur.dmPelsHeight) {
            $po = Get-PortraitOrientation -Direction $Direction
            Write-Log ('Degraded mode {0}x{1}; jumping to portrait-from-optimal.' -f $cur.dmPelsWidth, $cur.dmPelsHeight)
            return (Set-DisplayMode -W $oh -H $ow -Orientation $po -Frequency 0 -DeviceName $DeviceName)
        }
        else {
            Write-Log ('Degraded portrait {0}x{1}; restoring optimal landscape.' -f $cur.dmPelsWidth, $cur.dmPelsHeight)
            return (Set-DisplayMode -W $ow -H $oh `
                -Orientation ([DisplayTool.NativeMethods]::DMDO_DEFAULT) -Frequency $freq -DeviceName $DeviceName)
        }
    }
}

function Get-CandidateDirs {
    # B11: under a compiled ps2exe, $MyInvocation.ScriptName may be empty;
    # never pass possibly-empty strings to Split-Path/Join-Path/Test-Path.
    $dirs = @()
    try {
        $exePath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if (-not [string]::IsNullOrWhiteSpace($exePath)) {
            $exeDir = Split-Path -Parent $exePath
            if (-not [string]::IsNullOrWhiteSpace($exeDir)) {
                $dirs += $exeDir
                $up = Split-Path -Parent $exeDir
                if (-not [string]::IsNullOrWhiteSpace($up)) { $dirs += $up }
            }
        }
    }
    catch { }
    $sn = ''
    try { $sn = $MyInvocation.ScriptName } catch { $sn = '' }
    if (-not [string]::IsNullOrWhiteSpace($sn)) {
        $sd = Split-Path -Parent $sn
        if (-not [string]::IsNullOrWhiteSpace($sd)) { $dirs += $sd }
    }
    try {
        $cwd = (Get-Location).Path
        if (-not [string]::IsNullOrWhiteSpace($cwd)) { $dirs += $cwd }
    }
    catch { }
    return $dirs
}

function Read-ToolConfig {
    param([string]$Path)
    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        if (-not (Test-Path -LiteralPath $Path)) { return $null }
        try {
            $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
            return $json
        }
        catch {
            Write-Warning ('Could not parse config {0}: {1}' -f $Path, $_.Exception.Message)
            return $null
        }
    }
    # No explicit path: look beside the .exe / script / working dir.
    foreach ($d in (Get-CandidateDirs)) {
        $candidate = Join-Path $d 'DisplayTool.json'
        if (Test-Path -LiteralPath $candidate) {
            try {
                return (Get-Content -LiteralPath $candidate -Raw -Encoding UTF8 | ConvertFrom-Json)
            }
            catch {
                Write-Warning ('Could not parse config {0}: {1}' -f $candidate, $_.Exception.Message)
                return $null
            }
        }
    }
    return $null
}

# ---- Main ----
try {
    $dev = Resolve-DeviceName -Name $DeviceName

    switch ($Action) {
        'ListDisplays' {
            $devs = Get-DisplayDevices
            if ($devs -eq $null -or $devs.Count -eq 0) {
                Write-Output 'No active displays enumerated (driver exposes no device list).'
                exit 0
            }
            foreach ($d in $devs) {
                $tag = ''
                if ($d.IsPrimary) { $tag = ' [Primary]' }
                Write-Output ('{0} | {1} | Monitor: {2}{3}' -f $d.DisplayName, $d.Adapter, $d.Monitor, $tag)
            }
            exit 0
        }
        'ShowCurrent' {
            $c = Get-CurrentDisplay -DeviceName $dev
            Write-Output ('Current: {0}x{1} orientation={2} @{3}Hz {4}bpp' -f `
                $c.dmPelsWidth, $c.dmPelsHeight, $c.dmDisplayOrientation, $c.dmDisplayFrequency, $c.dmBitsPerPel)
            exit 0
        }
        'ShowOptimal' {
            $o = Get-OptimalResolution -DeviceName $dev
            Write-Output ('Optimal: {0}x{1} @{2}Hz {3}bpp' -f `
                $o.dmPelsWidth, $o.dmPelsHeight, $o.dmDisplayFrequency, $o.dmBitsPerPel)
            Write-Output ('Portrait-from-optimal: {0}x{1}' -f $o.dmPelsHeight, $o.dmPelsWidth)
            exit 0
        }
        'ListModes' {
            $modes = Get-AllDisplayModes -DeviceName $dev
            if ($modes -eq $null -or $modes.Count -eq 0) {
                $fb = Get-FallbackResolution
                Write-Output ('{0}x{1} @{2}Hz (fallback: driver exposes no mode list)' -f `
                    $fb.Width, $fb.Height, $fb.Frequency)
                exit 0
            }
            $sorted = $modes | Sort-Object -Property dmPelsWidth, dmPelsHeight, dmDisplayFrequency -Unique
            $seen = @{}
            foreach ($m in $sorted) {
                $key = ('{0}x{1}' -f $m.dmPelsWidth, $m.dmPelsHeight)
                if (-not $seen.ContainsKey($key)) {
                    $seen[$key] = $true
                    Write-Output ('{0} @{1}Hz' -f $key, $m.dmDisplayFrequency)
                }
            }
            exit 0
        }
        'Toggle' {
            $code = Invoke-OrientationToggle -Direction $Direction -DeviceName $dev
            exit $code
        }
        'Landscape' {
            $o = Get-OptimalResolution -DeviceName $dev
            $code = Set-DisplayMode -W $o.dmPelsWidth -H $o.dmPelsHeight `
                -Orientation ([DisplayTool.NativeMethods]::DMDO_DEFAULT) `
                -Frequency (Get-EffectiveFrequency -Mode $o -DeviceName $dev) -DeviceName $dev
            exit $code
        }
        'Portrait' {
            $o = Get-OptimalResolution -DeviceName $dev
            $code = Set-DisplayMode -W $o.dmPelsHeight -H $o.dmPelsWidth `
                -Orientation ([DisplayTool.NativeMethods]::DMDO_90) -Frequency 0 -DeviceName $dev
            exit $code
        }
        'PortraitClockwise' {
            $o = Get-OptimalResolution -DeviceName $dev
            $code = Set-DisplayMode -W $o.dmPelsHeight -H $o.dmPelsWidth `
                -Orientation ([DisplayTool.NativeMethods]::DMDO_270) -Frequency 0 -DeviceName $dev
            exit $code
        }
        'RunProgram' {
            $cfg = Read-ToolConfig -Path $Config
            if ([string]::IsNullOrWhiteSpace($AppPath) -and $cfg -ne $null -and $cfg.AppPath -ne $null) {
                $AppPath = [string]$cfg.AppPath
            }
            if ($Width -le 0 -and $cfg -ne $null -and $cfg.Width -ne $null) { $Width = [int]$cfg.Width }
            if ($Height -le 0 -and $cfg -ne $null -and $cfg.Height -ne $null) { $Height = [int]$cfg.Height }
            if ([string]::IsNullOrWhiteSpace($AppArgs) -and $cfg -ne $null -and $cfg.AppArgs -ne $null) {
                $AppArgs = [string]$cfg.AppArgs
            }
            if ([string]::IsNullOrWhiteSpace($AppPath)) { throw 'RunProgram needs -AppPath (or Config.AppPath).' }
            if (-not (Test-Path -LiteralPath $AppPath)) { throw ('App not found: {0}' -f $AppPath) }
            if ($Width -le 0 -or $Height -le 0) { throw 'RunProgram needs -Width and -Height (or Config).' }

            $original = Get-CurrentDisplay -DeviceName $dev
            Write-Log ('RunProgram save original {0}x{1}' -f $original.dmPelsWidth, $original.dmPelsHeight)
            Write-Output ('Original resolution: {0}x{1}.' -f $original.dmPelsWidth, $original.dmPelsHeight)
            try {
                Set-DisplayMode -W $Width -H $Height `
                    -Orientation $original.dmDisplayOrientation -Frequency 0 -DeviceName $dev | Out-Null
                Write-Output ('Launching: {0} {1}' -f $AppPath, $AppArgs)
                if ($PSCmdlet.ShouldProcess($AppPath, 'Start process and wait')) {
                    if ([string]::IsNullOrWhiteSpace($AppArgs)) {
                        $proc = Start-Process -FilePath $AppPath -PassThru -ErrorAction Stop
                    }
                    else {
                        $proc = Start-Process -FilePath $AppPath -ArgumentList $AppArgs -PassThru -ErrorAction Stop
                    }
                    $deadline = $null
                    if ($TimeoutMinutes -gt 0) { $deadline = (Get-Date).AddMinutes($TimeoutMinutes) }
                    while (-not $proc.HasExited) {
                        $proc.WaitForExit($PollSeconds * 1000) | Out-Null
                        if ($deadline -ne $null -and (Get-Date) -gt $deadline) {
                            Write-Warning ('Timeout of {0} min reached; restoring resolution.' -f $TimeoutMinutes)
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
                try {
                    Set-DisplayMode -W $original.dmPelsWidth -H $original.dmPelsHeight `
                        -Orientation $original.dmDisplayOrientation -Frequency 0 -DeviceName $dev | Out-Null
                    Write-Output 'Original resolution restored.'
                    Write-Log 'Original resolution restored.'
                }
                catch {
                    Write-Warning ('Could not restore original resolution: {0}' -f $_.Exception.Message)
                    exit 1
                }
            }
            exit 0
        }
    }
}
catch {
    Write-Log ('ERROR: {0}' -f $_.Exception.Message)
    Write-Error $_.Exception.Message
    exit 1
}
