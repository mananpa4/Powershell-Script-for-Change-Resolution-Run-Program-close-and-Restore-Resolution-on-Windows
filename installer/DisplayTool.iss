; DisplayTool installer for Inno Setup 7.
; Builds with: ISCC.exe installer\DisplayTool.iss
;   or: powershell -ExecutionPolicy Bypass -File tools\Build-Installer.ps1
; No admin required (PrivilegesRequired=lowest). Primary monitor tools only.

#define MyAppName "DisplayTool"
#define MyAppVersion "2.0.0"
#define MyAppPublisher "DisplayTool Contributors"
#define MyAppURL "https://github.com/Clicketyclick/ChangeScreenOrientation"

[Setup]
AppId={{8E2B4F1A-3C5D-4E6F-9A01-DisplayTool20}}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=..\dist
OutputBaseFilename=DisplayTool-Setup-{#MyAppVersion}
SetupIconFile=..\Iconos\Iconsmind-Outline-Orientation-2-2.ico
UninstallDisplayIcon={app}\Iconos\Iconsmind-Outline-Orientation-2-2.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes
UninstallDisplayName={#MyAppName} {#MyAppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\dist\DisplayTool.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\dist\DisplayTool-GUI.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\DisplayTool-GUI.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\DisplayTool.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\DisplayTool.json"; DestDir: "{app}"; Flags: ignoreversion onlyifdoesntexist; Permissions: users-modify
Source: "..\co.cmd"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\ChangeOrientation.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\Powershell Script for Change Resolution Run Program close and Restore Resolution on Windows.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\Install.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\Uninstall.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\Pin-ToTaskbar.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion isreadme
Source: "..\Iconos\Iconsmind-Outline-Orientation-2-2.ico"; DestDir: "{app}\Iconos"; Flags: ignoreversion
Source: "..\Iconos\Iconsmind-Outline-Orientation-2-2.png"; DestDir: "{app}\Iconos"; Flags: ignoreversion
Source: "..\Iconos\paypal-donate-button.png"; DestDir: "{app}\Iconos"; Flags: ignoreversion
Source: "..\Iconos\kofi-donate-button.png"; DestDir: "{app}\Iconos"; Flags: ignoreversion

[Icons]
Name: "{group}\DisplayTool Toggle"; Filename: "{app}\DisplayTool.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Iconos\Iconsmind-Outline-Orientation-2-2.ico"; HotKey: "ctrl+shift+alt+F12"; Comment: "Toggle screen orientation (optimal-based)"
Name: "{group}\DisplayTool GUI"; Filename: "{app}\DisplayTool-GUI.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Iconos\Iconsmind-Outline-Orientation-2-2.ico"; Comment: "DisplayTool with windows interface"
Name: "{group}\Uninstall DisplayTool"; Filename: "{uninstallexe}"; Comment: "Uninstall DisplayTool"
Name: "{autodesktop}\DisplayTool Toggle"; Filename: "{app}\DisplayTool.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Iconos\Iconsmind-Outline-Orientation-2-2.ico"; HotKey: "ctrl+shift+alt+F12"; Tasks: desktopicon; Comment: "Toggle screen orientation (optimal-based)"

[Run]
; NOTE: Windows 10/11 block silent taskbar pinning (no supported API).
; The helper tries the legacy Shell verb and otherwise guides the user
; through the 2-click manual pin. Enterprise: use MDM/GP taskbar layout.
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\Pin-ToTaskbar.ps1"""; Description: "Anclar DisplayTool a la barra de tareas (asistido)"; Flags: postinstall runascurrentuser skipifsilent
Filename: "{app}\README.md"; Description: "{cm:LaunchProgram,README}"; Flags: shellexec postinstall skipifsilent unchecked
