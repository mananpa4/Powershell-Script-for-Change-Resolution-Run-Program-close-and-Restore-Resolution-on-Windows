<#
.SYNOPSIS
    DisplayTool GUI - WinForms front-end (optimal resolution + orientation + run-program).
.DESCRIPTION
    Self-contained (single-exe friendly): embeds the same P/Invoke core as
    DisplayTool.ps1. PowerShell 5.1 compatible (Windows 7+). Primary monitor only.
    Every change goes through CDS_TEST first + optional confirm dialog, and
    RunProgram always restores in a finally block. -WhatIf simulates.
    Compile: tools\Build-Exe.ps1 -GUI  (ps2exe -STA -noConsole + icon).
#>
[CmdletBinding()]
param(
    [switch]$SmokeTest,
    [switch]$NoLog,
    [string]$LogPath = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:LogFile = $null
if (-not $NoLog) {
    if ([string]::IsNullOrWhiteSpace($LogPath)) {
        $tmp = [System.Environment]::GetEnvironmentVariable('TEMP')
        $script:LogFile = Join-Path $tmp 'DisplayTool.log'
    }
    else { $script:LogFile = $LogPath }
}

function Write-Log {
    param([string]$Message)
    $line = ('{0:yyyy-MM-dd HH:mm:ss} [GUI] {1}' -f (Get-Date), $Message)
    if ($script:LogFile -ne $null) {
        try { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue } catch { }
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

function Get-AppDir {
    # Next to the .exe after install; next to the .ps1 in dev.
    foreach ($d in (Get-CandidateDirs)) {
        if ((Test-Path -LiteralPath (Join-Path $d 'DisplayTool.json')) -or
            (Test-Path -LiteralPath (Join-Path $d 'Install.ps1')) -or
            (Test-Path -LiteralPath (Join-Path $d 'DisplayTool.ps1'))) { return $d }
    }
    $all = @(Get-CandidateDirs)
    if ($all.Count -gt 0) { return $all[0] }
    return (Get-Location).Path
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
        public short dmSpecVersion; public short dmDriverVersion; public short dmSize;
        public short dmDriverExtra; public int dmFields;
        public int dmPositionX; public int dmPositionY;
        public int dmDisplayOrientation; public int dmDisplayFixedOutput;
        public short dmColor; public short dmDuplex; public short dmYResolution;
        public short dmTTOption; public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmFormName;
        public short dmLogPixels; public short dmBitsPerPel;
        public int dmPelsWidth; public int dmPelsHeight;
        public int dmDisplayFlags; public int dmDisplayFrequency;
        public int dmICMMethod; public int dmICMIntent;
        public int dmMediaType; public int dmDitherType;
        public int dmReserved1; public int dmReserved2;
        public int dmPanningWidth; public int dmPanningHeight;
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
        public const int DMDO_DEFAULT = 0; public const int DMDO_90 = 1;
        public const int DMDO_180 = 2; public const int DMDO_270 = 3;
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
    $w = 0; $h = 0; $freq = 0; $bpp = 0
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
            $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $w = $b.Width; $h = $b.Height
        }
        catch { }
    }
    if ($w -le 0 -or $h -le 0) { throw 'Could not detect display resolution.' }
    return @{ Width = $w; Height = $h; Frequency = $freq; Bpp = $bpp }
}

function Get-DisplayDevices {
    Ensure-NativeType
    $list = @()
    $i = [uint32]0
    while ($i -lt 32) {
        $dd = New-Object DisplayTool.DISPLAY_DEVICE
        $dd.cb = [System.Runtime.InteropServices.Marshal]::SizeOf($dd)
        $ok = [DisplayTool.NativeMethods]::EnumDisplayDevices($null, $i, [ref]$dd, 0)
        if (-not $ok) { break }
        $i++
        if (($dd.StateFlags -band 0x1) -eq 0) { continue }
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
            IsPrimary   = (($dd.StateFlags -band 0x4) -ne 0)
        })
    }
    return $list
}

function Get-CurrentDisplay {
    param([string]$DeviceName = '')
    Ensure-NativeType
    $dm = New-DevMode
    $target = $null
    if (-not [string]::IsNullOrWhiteSpace($DeviceName)) { $target = $DeviceName }
    $ok = [DisplayTool.NativeMethods]::EnumDisplaySettings($target, -1, [ref]$dm)
    if ($ok -ne 0) { return $dm }
    if ([string]::IsNullOrWhiteSpace($DeviceName)) {
        $fb = Get-FallbackResolution
        $dm.dmPelsWidth = $fb.Width; $dm.dmPelsHeight = $fb.Height
        $dm.dmDisplayOrientation = 0
        $dm.dmDisplayFrequency = $fb.Frequency
        $dm.dmBitsPerPel = [int16]$fb.Bpp
        return $dm
    }
    throw ('EnumDisplaySettings fallo para "{0}".' -f $DeviceName)
}

function Get-AllDisplayModes {
    param([string]$DeviceName = '')
    Ensure-NativeType
    $target = $null
    if (-not [string]::IsNullOrWhiteSpace($DeviceName)) { $target = $DeviceName }
    $modes = @()
    $n = 0
    while ($n -lt 1000) {
        $dm = New-DevMode
        if ([DisplayTool.NativeMethods]::EnumDisplaySettings($target, $n, [ref]$dm) -eq 0) { break }
        if ($dm.dmPelsWidth -gt 0 -and $dm.dmPelsHeight -gt 0) { $modes += $dm }
        $n++
    }
    return $modes
}

function Get-OptimalResolution {
    param([string]$DeviceName = '')
    $modes = Get-AllDisplayModes -DeviceName $DeviceName
    if ($modes -ne $null -and $modes.Count -gt 0) {
        $best = $modes[0]
        $bestArea = $best.dmPelsWidth * $best.dmPelsHeight
        foreach ($m in $modes) {
            $area = $m.dmPelsWidth * $m.dmPelsHeight
            if ($area -gt $bestArea) { $best = $m; $bestArea = $area }
            elseif ($area -eq $bestArea -and $m.dmDisplayFrequency -gt $best.dmDisplayFrequency) {
                $best = $m; $bestArea = $area
            }
        }
        return $best
    }
    return (Get-CurrentDisplay -DeviceName $DeviceName)
}

function Get-EffectiveFrequency {
    param($Mode, [string]$DeviceName = '')
    $modes = Get-AllDisplayModes -DeviceName $DeviceName
    if ($modes -ne $null -and $modes.Count -gt 0) { return $Mode.dmDisplayFrequency }
    return 0
}

function Get-DispChangeMessage {
    param([int]$Code)
    switch ($Code) {
        0 { return 'OK' }
        1 { return 'Requiere reinicio (DISP_CHANGE_RESTART).' }
        -1 { return 'Fallo generico (DISP_CHANGE_FAILED).' }
        -2 { return 'Modo no soportado por el driver (DISP_CHANGE_BADMODE). En displays virtuales/RDP es normal; en monitor fisico revisa resolucion y frecuencia.' }
        -3 { return 'No se pudo guardar en el registro (DISP_CHANGE_NOTUPDATED).' }
        -4 { return 'Flags invalidos (DISP_CHANGE_BADFLAGS).' }
        -5 { return 'Parametro invalido (DISP_CHANGE_BADPARAM).' }
        -6 { return 'DualView no soportado (DISP_CHANGE_BADDUALVIEW).' }
    }
    return ('Codigo desconocido {0}.' -f $Code)
}

function Invoke-ApplyMode {
    param($Dm, [string]$DeviceName = '')
    if ([string]::IsNullOrWhiteSpace($DeviceName)) {
        $t = [DisplayTool.NativeMethods]::ChangeDisplaySettings([ref]$Dm, 0x02)
        if ($t -ne 0) { throw ('Prueba rechazada (CDS_TEST): {0}' -f (Get-DispChangeMessage $t)) }
        return ([DisplayTool.NativeMethods]::ChangeDisplaySettings([ref]$Dm, 0x01))
    }
    $t = [DisplayTool.NativeMethods]::ChangeDisplaySettingsEx(
        $DeviceName, [ref]$Dm, [System.IntPtr]::Zero, 0x02, [System.IntPtr]::Zero)
    if ($t -ne 0) { throw ('Prueba rechazada (CDS_TEST) en {0}: {1}' -f $DeviceName, (Get-DispChangeMessage $t)) }
    return ([DisplayTool.NativeMethods]::ChangeDisplaySettingsEx(
        $DeviceName, [ref]$Dm, [System.IntPtr]::Zero, 0x01, [System.IntPtr]::Zero))
}

function Set-DisplayMode {
    param([int]$W, [int]$H, [int]$Orientation, [int]$Frequency = 0, [bool]$Simulate = $false, [string]$DeviceName = '')
    $dm = Get-CurrentDisplay -DeviceName $DeviceName
    $dm.dmPelsWidth = $W; $dm.dmPelsHeight = $H
    $dm.dmDisplayOrientation = $Orientation
    $dm.dmFields = 0x00080000 -bor 0x00100000 -bor 0x00000080
    if ($Frequency -gt 0) {
        $dm.dmDisplayFrequency = $Frequency
        $dm.dmFields = $dm.dmFields -bor 0x00400000
    }
    $label = ('{0}x{1} orientacion={2}' -f $W, $H, $Orientation)
    if (-not [string]::IsNullOrWhiteSpace($DeviceName)) { $label = ('[{0}] {1}' -f $DeviceName, $label) }
    if ($Simulate) { Write-Log ('SIMULATE apply {0}' -f $label); return 'WhatIf: se aplicaria {0}' -f $label }
    Write-Log ('Applying {0}' -f $label)
    $r = Invoke-ApplyMode $dm -DeviceName $DeviceName
    if ($r -eq -2 -and $Frequency -gt 0) {
        # BADMODE suele deberse a la frecuencia: reintentar sin fijarla.
        Write-Log 'BADMODE with frequency; retrying without DM_DISPLAYFREQUENCY.'
        $dm.dmDisplayFrequency = 0
        $dm.dmFields = $dm.dmFields -band (-bnot 0x00400000)
        $r = Invoke-ApplyMode $dm -DeviceName $DeviceName
    }
    if ($r -eq 0) { Write-Log ('Applied {0}' -f $label); return 'Success' }
    throw ('ChangeDisplaySettings: {0}' -f (Get-DispChangeMessage $r))
}

function Read-ToolConfig {
    param([string]$Dir)
    if ([string]::IsNullOrWhiteSpace($Dir)) { return $null }
    $p = Join-Path $Dir 'DisplayTool.json'
    if (-not (Test-Path -LiteralPath $p)) { return $null }
    try { return (Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}

# ---------------- UI ----------------
$appDir = Get-AppDir
$cfg = Read-ToolConfig -Dir $appDir

$form = New-Object System.Windows.Forms.Form
$form.Text = 'DisplayTool 2.0 - Pantalla'
$form.Size = New-Object System.Drawing.Size(460, 666)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$script:SelectedDevice = ''
$script:Refreshing = $false

$y = 10
function Add-Label($text, $x, $yy, $w = 420, $bold = $false) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object System.Drawing.Point($x, $yy)
    $l.Size = New-Object System.Drawing.Size($w, 20)
    if ($bold) { $l.Font = New-Object System.Drawing.Font($l.Font, [System.Drawing.FontStyle]::Bold) }
    $form.Controls.Add($l)
    return $l
}
function Add-Group($text, $yy, $h) {
    $g = New-Object System.Windows.Forms.GroupBox
    $g.Text = $text; $g.Location = New-Object System.Drawing.Point(10, $yy)
    $g.Size = New-Object System.Drawing.Size(424, $h)
    $form.Controls.Add($g)
    return $g
}

Add-Label 'Gestion de pantalla: resolucion optima + orientacion.' 12 $y | Out-Null
$y += 24

$gScr = Add-Group 'Pantalla (solo lectura)' $y 128
$cmbMonitor = New-Object System.Windows.Forms.ComboBox
$cmbMonitor.DropDownStyle = 'DropDownList'
$cmbMonitor.Location = New-Object System.Drawing.Point(10, 20); $cmbMonitor.Size = New-Object System.Drawing.Size(404, 24)
$gScr.Controls.Add($cmbMonitor)
$lblCur = New-Object System.Windows.Forms.Label
$lblCur.Location = New-Object System.Drawing.Point(10, 48); $lblCur.Size = New-Object System.Drawing.Size(300, 20)
$lblCur.Text = 'Actual: ...'
$gScr.Controls.Add($lblCur)
$lblOpt = New-Object System.Windows.Forms.Label
$lblOpt.Location = New-Object System.Drawing.Point(10, 70); $lblOpt.Size = New-Object System.Drawing.Size(300, 20)
$lblOpt.Text = 'Optima: ...'
$gScr.Controls.Add($lblOpt)
$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = 'Actualizar'; $btnRefresh.Location = New-Object System.Drawing.Point(320, 48)
$btnRefresh.Size = New-Object System.Drawing.Size(94, 52)
$gScr.Controls.Add($btnRefresh)
$y += 134

$gOri = Add-Group 'Orientacion (desde la optima)' $y 118
$lblDir = New-Object System.Windows.Forms.Label
$lblDir.Text = 'Giro:'; $lblDir.Location = New-Object System.Drawing.Point(10, 26)
$lblDir.Size = New-Object System.Drawing.Size(40, 20)
$gOri.Controls.Add($lblDir)
$cmbDir = New-Object System.Windows.Forms.ComboBox
$cmbDir.DropDownStyle = 'DropDownList'
$cmbDir.Location = New-Object System.Drawing.Point(52, 23); $cmbDir.Size = New-Object System.Drawing.Size(150, 24)
[void]$cmbDir.Items.Add('Automatico (toggle)')
[void]$cmbDir.Items.Add('Horario')
[void]$cmbDir.Items.Add('Antihorario')
$cmbDir.SelectedIndex = 0
$gOri.Controls.Add($cmbDir)
$chkConfirm = New-Object System.Windows.Forms.CheckBox
$chkConfirm.Text = 'Confirmar antes de aplicar'; $chkConfirm.Checked = $true
$chkConfirm.Location = New-Object System.Drawing.Point(215, 25); $chkConfirm.Size = New-Object System.Drawing.Size(200, 20)
$gOri.Controls.Add($chkConfirm)
$btnToggle = New-Object System.Windows.Forms.Button
$btnToggle.Text = 'Rotar'; $btnToggle.Location = New-Object System.Drawing.Point(10, 55)
$btnToggle.Size = New-Object System.Drawing.Size(130, 40)
$gOri.Controls.Add($btnToggle)
$btnLand = New-Object System.Windows.Forms.Button
$btnLand.Text = 'Horizontal'; $btnLand.Location = New-Object System.Drawing.Point(148, 55)
$btnLand.Size = New-Object System.Drawing.Size(130, 40)
$gOri.Controls.Add($btnLand)
$btnPort = New-Object System.Windows.Forms.Button
$btnPort.Text = 'Vertical'; $btnPort.Location = New-Object System.Drawing.Point(286, 55)
$btnPort.Size = New-Object System.Drawing.Size(128, 40)
$gOri.Controls.Add($btnPort)
$y += 124

$gRun = Add-Group 'Ejecutar programa a otra resolucion' $y 150
$txtApp = New-Object System.Windows.Forms.TextBox
$txtApp.Location = New-Object System.Drawing.Point(10, 24); $txtApp.Size = New-Object System.Drawing.Size(300, 22)
if ($cfg -ne $null -and $cfg.AppPath -ne $null) { $txtApp.Text = [string]$cfg.AppPath }
$gRun.Controls.Add($txtApp)
$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = '...'; $btnBrowse.Location = New-Object System.Drawing.Point(318, 22)
$btnBrowse.Size = New-Object System.Drawing.Size(40, 26)
$gRun.Controls.Add($btnBrowse)
$btnRunApp = New-Object System.Windows.Forms.Button
$btnRunApp.Text = 'Elegir .exe'; $btnRunApp.Location = New-Object System.Drawing.Point(364, 22)
$btnRunApp.Size = New-Object System.Drawing.Size(50, 26)
$gRun.Controls.Add($btnRunApp)
$lblWH = New-Object System.Windows.Forms.Label
$lblWH.Text = 'Ancho x Alto:'; $lblWH.Location = New-Object System.Drawing.Point(10, 56)
$lblWH.Size = New-Object System.Drawing.Size(80, 20)
$gRun.Controls.Add($lblWH)
$numW = New-Object System.Windows.Forms.NumericUpDown
$numW.Location = New-Object System.Drawing.Point(95, 54); $numW.Size = New-Object System.Drawing.Size(70, 22)
$numW.Minimum = 640; $numW.Maximum = 7680
if ($cfg -ne $null -and $cfg.Width -ne $null) { $numW.Value = [int]$cfg.Width } else { $numW.Value = 1400 }
$gRun.Controls.Add($numW)
$numH = New-Object System.Windows.Forms.NumericUpDown
$numH.Location = New-Object System.Drawing.Point(175, 54); $numH.Size = New-Object System.Drawing.Size(70, 22)
$numH.Minimum = 480; $numH.Maximum = 4320
if ($cfg -ne $null -and $cfg.Height -ne $null) { $numH.Value = [int]$cfg.Height } else { $numH.Value = 1050 }
$gRun.Controls.Add($numH)
$btnRun = New-Object System.Windows.Forms.Button
$btnRun.Text = 'Ejecutar y restaurar al salir'; $btnRun.Location = New-Object System.Drawing.Point(10, 86)
$btnRun.Size = New-Object System.Drawing.Size(404, 40)
$gRun.Controls.Add($btnRun)
$y += 156

$gSys = Add-Group 'Sistema' $y 62
$chkWhatIf = New-Object System.Windows.Forms.CheckBox
$chkWhatIf.Text = 'Simular (no cambia nada)'; $chkWhatIf.Location = New-Object System.Drawing.Point(10, 24)
$chkWhatIf.Size = New-Object System.Drawing.Size(180, 20)
$gSys.Controls.Add($chkWhatIf)
$btnInstall = New-Object System.Windows.Forms.Button
$btnInstall.Text = 'Accesos'; $btnInstall.Location = New-Object System.Drawing.Point(196, 18)
$btnInstall.Size = New-Object System.Drawing.Size(70, 30)
$gSys.Controls.Add($btnInstall)
$btnPin = New-Object System.Windows.Forms.Button
$btnPin.Text = 'Taskbar'; $btnPin.Location = New-Object System.Drawing.Point(272, 18)
$btnPin.Size = New-Object System.Drawing.Size(70, 30)
$gSys.Controls.Add($btnPin)
$btnLog = New-Object System.Windows.Forms.Button
$btnLog.Text = 'Ver log'; $btnLog.Location = New-Object System.Drawing.Point(348, 18)
$btnLog.Size = New-Object System.Drawing.Size(66, 30)
$gSys.Controls.Add($btnLog)
$y += 68

# ---- Donations (same style/links as Apk-to-Android-Project header buttons) ----
$script:DonatePayPalUrl = 'https://www.paypal.com/donate/?hosted_button_id=DVGCZBQZCAFYU'
$script:DonateCoffeeUrl = 'https://www.buymeacoffee.com/mananpa4g'

function Open-DonateLink {
    param([string]$Url)
    try {
        Set-Status ('Abriendo: {0}' -f $Url)
        Start-Process -FilePath $Url
    }
    catch { Set-Status ('No se pudo abrir el enlace: {0}' -f $_.Exception.Message) }
}

$gDon = Add-Group 'Apoya el proyecto' $y 60
$btnCoffee = New-Object System.Windows.Forms.Button
$btnCoffee.Text = '☕ Buy me a coffee'
$btnCoffee.Location = New-Object System.Drawing.Point(10, 20); $btnCoffee.Size = New-Object System.Drawing.Size(200, 30)
$btnCoffee.FlatStyle = 'Flat'
$btnCoffee.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(200, 170, 0)
$btnCoffee.FlatAppearance.BorderSize = 1
$btnCoffee.BackColor = [System.Drawing.Color]::FromArgb(255, 221, 0)
$btnCoffee.ForeColor = [System.Drawing.Color]::Black
$btnCoffee.Font = New-Object System.Drawing.Font('Segoe UI', 8.25, [System.Drawing.FontStyle]::Bold)
$btnCoffee.Cursor = 'Hand'
$toolTipDon = New-Object System.Windows.Forms.ToolTip
$toolTipDon.SetToolTip($btnCoffee, $script:DonateCoffeeUrl)
$gDon.Controls.Add($btnCoffee)
$btnDonPayPal = New-Object System.Windows.Forms.Button
$btnDonPayPal.Text = $([char]0x2665 + ' Donate / PayPal')
$btnDonPayPal.Location = New-Object System.Drawing.Point(216, 20); $btnDonPayPal.Size = New-Object System.Drawing.Size(198, 30)
$btnDonPayPal.FlatStyle = 'Flat'
$btnDonPayPal.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(0, 30, 100)
$btnDonPayPal.FlatAppearance.BorderSize = 1
$btnDonPayPal.BackColor = [System.Drawing.Color]::FromArgb(0, 48, 135)
$btnDonPayPal.ForeColor = [System.Drawing.Color]::White
$btnDonPayPal.Font = New-Object System.Drawing.Font('Segoe UI', 8.25, [System.Drawing.FontStyle]::Bold)
$btnDonPayPal.Cursor = 'Hand'
$toolTipDon.SetToolTip($btnDonPayPal, $script:DonatePayPalUrl)
$gDon.Controls.Add($btnDonPayPal)
$btnCoffee.Add_Click({ Open-DonateLink $script:DonateCoffeeUrl })
$btnDonPayPal.Add_Click({ Open-DonateLink $script:DonatePayPalUrl })
$y += 66

$status = New-Object System.Windows.Forms.StatusStrip
$statusLabel = New-Object System.Windows.Forms.ToolStripStatusLabel
$statusLabel.Text = 'Listo.'
$statusLabel.Spring = $true
$statusLabel.TextAlign = 'MiddleLeft'
[void]$status.Items.Add($statusLabel)
$form.Controls.Add($status)

function Set-Status($msg) {
    $statusLabel.Text = $msg
    Write-Log $msg
    [System.Windows.Forms.Application]::DoEvents()
}

function Get-SelectedDevice {
    if ($script:SelectedDevice -ne $null) { return $script:SelectedDevice }
    return ''
}

function Refresh-MonitorList {
    $prev = $script:SelectedDevice
    $cmbMonitor.Items.Clear()
    $devs = $null
    try { $devs = Get-DisplayDevices } catch { $devs = $null }
    if ($devs -eq $null -or $devs.Count -eq 0) {
        $item = New-Object PSObject -Property @{ Label = '(Primario - sin lista del driver)'; DisplayName = '' }
        [void]$cmbMonitor.Items.Add($item)
        $cmbMonitor.DisplayMember = 'Label'
        $cmbMonitor.SelectedIndex = 0
        $script:SelectedDevice = ''
        return
    }
    foreach ($d in $devs) {
        $tag = ''
        if ($d.IsPrimary) { $tag = ' [Principal]' }
        $mon = $d.Monitor
        if ([string]::IsNullOrWhiteSpace($mon)) { $mon = $d.Adapter }
        $item = New-Object PSObject -Property @{
            Label       = ('{0} - {1}{2}' -f $d.DisplayName, $mon, $tag)
            DisplayName = $d.DisplayName
        }
        [void]$cmbMonitor.Items.Add($item)
    }
    $cmbMonitor.DisplayMember = 'Label'
    $idx = 0
    for ($k = 0; $k -lt $cmbMonitor.Items.Count; $k++) {
        if ($cmbMonitor.Items[$k].DisplayName -eq $prev) { $idx = $k }
    }
    if ([string]::IsNullOrWhiteSpace($prev)) {
        for ($k = 0; $k -lt $devs.Count; $k++) {
            if ($devs[$k].IsPrimary) { $idx = $k }
        }
    }
    $cmbMonitor.SelectedIndex = $idx
    $script:SelectedDevice = $cmbMonitor.Items[$idx].DisplayName
}

function Refresh-DisplayInfo {
    # Guard against reentrancy (programmatic SelectedIndex set fires the event).
    if ($script:Refreshing) { return }
    $script:Refreshing = $true
    try {
        Refresh-MonitorList
        $dev = Get-SelectedDevice
        $c = Get-CurrentDisplay -DeviceName $dev
        $o = Get-OptimalResolution -DeviceName $dev
        $lblCur.Text = ('Actual: {0}x{1} orientacion={2}' -f $c.dmPelsWidth, $c.dmPelsHeight, $c.dmDisplayOrientation)
        $lblOpt.Text = ('Optima: {0}x{1}  (vertical: {2}x{3})' -f $o.dmPelsWidth, $o.dmPelsHeight, $o.dmPelsHeight, $o.dmPelsWidth)
        $modes = Get-AllDisplayModes -DeviceName $dev
        if ($modes -eq $null -or $modes.Count -eq 0) {
            Set-Status 'Aviso: el driver no expone modos (display virtual/RDP): los cambios pueden fallar.'
        }
        else { Set-Status 'Listo.' }
    }
    catch { Set-Status ('Error al leer pantalla: {0}' -f $_.Exception.Message) }
    finally { $script:Refreshing = $false }
}

function Confirm-Apply($label) {
    if (-not $chkConfirm.Checked) { return $true }
    $r = [System.Windows.Forms.MessageBox]::Show(
        ('Aplicar {0}?' -f $label), 'DisplayTool - confirmar',
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question)
    return ($r -eq [System.Windows.Forms.DialogResult]::Yes)
}

function Get-WantedPortrait {
    if ($cmbDir.SelectedIndex -eq 1) { return 3 }
    return 1
}

$btnRefresh.Add_Click({ Refresh-DisplayInfo })

$cmbMonitor.Add_SelectedIndexChanged({
    if ($cmbMonitor.SelectedItem -ne $null) {
        $script:SelectedDevice = $cmbMonitor.SelectedItem.DisplayName
        Refresh-DisplayInfo
    }
})

$btnToggle.Add_Click({
    try {
        $dev = Get-SelectedDevice
        $o = Get-OptimalResolution -DeviceName $dev
        $c = Get-CurrentDisplay -DeviceName $dev
        $freq = Get-EffectiveFrequency -Mode $o -DeviceName $dev
        $isLand = ($c.dmDisplayOrientation -eq 0 -or $c.dmDisplayOrientation -eq 2)
        $atLand = ($isLand -and $c.dmPelsWidth -eq $o.dmPelsWidth -and $c.dmPelsHeight -eq $o.dmPelsHeight)
        $atPort = ((-not $isLand) -and $c.dmPelsWidth -eq $o.dmPelsHeight -and $c.dmPelsHeight -eq $o.dmPelsWidth)
        if ($atLand -or ((-not $atPort) -and $c.dmPelsWidth -ge $c.dmPelsHeight)) {
            $po = Get-WantedPortrait
            $label = ('{0}x{1} vertical' -f $o.dmPelsHeight, $o.dmPelsWidth)
            if (Confirm-Apply $label) {
                Set-Status (Set-DisplayMode -W $o.dmPelsHeight -H $o.dmPelsWidth -Orientation $po -Simulate $chkWhatIf.Checked -DeviceName $dev)
            }
            else { Set-Status 'Cancelado por el usuario.' }
        }
        else {
            $label = ('{0}x{1} horizontal (optima)' -f $o.dmPelsWidth, $o.dmPelsHeight)
            if (Confirm-Apply $label) {
                Set-Status (Set-DisplayMode -W $o.dmPelsWidth -H $o.dmPelsHeight -Orientation 0 -Frequency $freq -Simulate $chkWhatIf.Checked -DeviceName $dev)
            }
            else { Set-Status 'Cancelado por el usuario.' }
        }
        Refresh-DisplayInfo
    }
    catch { Set-Status ('Error: {0}' -f $_.Exception.Message) }
})

$btnLand.Add_Click({
    try {
        $dev = Get-SelectedDevice
        $o = Get-OptimalResolution -DeviceName $dev
        $freq = Get-EffectiveFrequency -Mode $o -DeviceName $dev
        $label = ('{0}x{1} horizontal (optima)' -f $o.dmPelsWidth, $o.dmPelsHeight)
        if (Confirm-Apply $label) {
            Set-Status (Set-DisplayMode -W $o.dmPelsWidth -H $o.dmPelsHeight -Orientation 0 -Frequency $freq -Simulate $chkWhatIf.Checked -DeviceName $dev)
        }
        else { Set-Status 'Cancelado por el usuario.' }
        Refresh-DisplayInfo
    }
    catch { Set-Status ('Error: {0}' -f $_.Exception.Message) }
})

$btnPort.Add_Click({
    try {
        $dev = Get-SelectedDevice
        $o = Get-OptimalResolution -DeviceName $dev
        $po = Get-WantedPortrait
        $label = ('{0}x{1} vertical' -f $o.dmPelsHeight, $o.dmPelsWidth)
        if (Confirm-Apply $label) {
            Set-Status (Set-DisplayMode -W $o.dmPelsHeight -H $o.dmPelsWidth -Orientation $po -Simulate $chkWhatIf.Checked -DeviceName $dev)
        }
        else { Set-Status 'Cancelado por el usuario.' }
        Refresh-DisplayInfo
    }
    catch { Set-Status ('Error: {0}' -f $_.Exception.Message) }
})

$pickExe = {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'Programas (*.exe)|*.exe|Todos (*.*)|*.*'
    if ($dlg.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) { $txtApp.Text = $dlg.FileName }
}
$btnBrowse.Add_Click($pickExe)
$btnRunApp.Add_Click($pickExe)

$btnRun.Add_Click({
    $app = $txtApp.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($app) -or -not (Test-Path -LiteralPath $app)) {
        Set-Status 'Elige un programa valido (.exe).'
        return
    }
    $w = [int]$numW.Value
    $h = [int]$numH.Value
    if ($chkWhatIf.Checked) {
        Set-Status ('WhatIf: se usaria {0}x{1} con {2} y se restauraria al salir.' -f $w, $h, $app)
        return
    }
    $original = $null
    try {
        $dev = Get-SelectedDevice
        $original = Get-CurrentDisplay -DeviceName $dev
        Set-Status ('Resolucion original guardada: {0}x{1}.' -f $original.dmPelsWidth, $original.dmPelsHeight)
        Set-DisplayMode -W $w -H $h -Orientation $original.dmDisplayOrientation -DeviceName $dev | Out-Null
        Set-Status ('Ejecutando {0} a {1}x{2}... (cierralo para restaurar)' -f $app, $w, $h)
        $btnRun.Enabled = $false
        $proc = Start-Process -FilePath $app -PassThru -ErrorAction Stop
        while (-not $proc.HasExited) {
            $proc.WaitForExit(500) | Out-Null
            [System.Windows.Forms.Application]::DoEvents()
        }
        Set-Status 'Programa cerrado.'
    }
    catch { Set-Status ('Error: {0}' -f $_.Exception.Message) }
    finally {
        $btnRun.Enabled = $true
        if ($original -ne $null) {
            try {
                Set-DisplayMode -W $original.dmPelsWidth -H $original.dmPelsHeight -Orientation $original.dmDisplayOrientation -DeviceName (Get-SelectedDevice) | Out-Null
                Set-Status 'Resolucion original restaurada.'
            }
            catch { Set-Status ('No se pudo restaurar: {0}' -f $_.Exception.Message) }
        }
        Refresh-DisplayInfo
    }
})

$btnInstall.Add_Click({
    try {
        $p = Join-Path $appDir 'Install.ps1'
        if (-not (Test-Path -LiteralPath $p)) { Set-Status 'Install.ps1 no encontrado.'; return }
        Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $p) -Wait
        Set-Status 'Accesos creados (revisa el escritorio).'
    }
    catch { Set-Status ('Error: {0}' -f $_.Exception.Message) }
})

$btnPin.Add_Click({
    try {
        $p = Join-Path $appDir 'Pin-ToTaskbar.ps1'
        if (-not (Test-Path -LiteralPath $p)) { Set-Status 'Pin-ToTaskbar.ps1 no encontrado.'; return }
        Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $p) -Wait
        Set-Status 'Asistente de taskbar ejecutado.'
    }
    catch { Set-Status ('Error: {0}' -f $_.Exception.Message) }
})

$btnLog.Add_Click({
    if ($script:LogFile -ne $null -and (Test-Path -LiteralPath $script:LogFile)) {
        Start-Process -FilePath 'notepad.exe' -ArgumentList ('"{0}"' -f $script:LogFile)
    }
    else { Set-Status 'Aun no hay log.' }
})

Refresh-DisplayInfo

if ($SmokeTest) {
    Write-Output 'SmokeTest OK: form built, display read.'
    exit 0
}

[void]$form.ShowDialog($null)
