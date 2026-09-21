# CLAUDE.md — Memoria permanente del proyecto

> **Regla nº 1 — OBLIGATORIA:** antes de realizar cualquier cambio importante
> (nuevo script, refactor, cambio de resolución/orientación, compilación a `.exe`,
> modificación de `co.cmd` o del `README`), **Claude debe leer y tener en cuenta
> `CLAUDE_CONTEXT.md`**. Ese archivo es la memoria viva: estado, bugs conocidos,
> decisiones y próximos pasos. No duplicar aquí tareas temporales.

## 1. Qué es este proyecto

Utilidades **portables para Windows (7 / 10 / 11)** que permiten:

1. **Rotar la orientación de la pantalla principal** (landscape ↔ portrait) con un
   doble clic o atajo de teclado (`ChangeOrientation.ps1` + `co.cmd` + `.exe`).
2. **Cambiar la resolución, lanzar un programa, esperar a que termine y restaurar
   la resolución original** (`Powershell Script for Change Resolution Run Program
   close and Restore Resolution on Windows.ps1`).

Origen: respuesta de Stack Overflow
`http://stackoverflow.com/questions/12644786/powershell-script-to-change-screen-orientation`
(fork / variante del proyecto `Clicketyclick/ChangeScreenOrientation`).

No hay backend, ni dependencias npm/pip. Todo es **PowerShell 5.1 + Win32 API +
Batch + binarios generados con conversores Ps1/Bat To Exe**.

## 2. Arquitectura y cómo funciona

```
Usuario hace doble clic en co.cmd (o atajo de teclado → .lnk)
  └─> co.cmd ejecuta:
      powershell.exe -windowstyle hidden -ExecutionPolicy Bypass -File "%~dp0ChangeOrientation.ps1"
        └─> ChangeOrientation.ps1
              ├─> Define struct DEVMODE + clase NativeMethods (P/Invoke a user32.dll)
              ├─> EnumDisplaySettings(NULL, ENUM_CURRENT_SETTINGS, ref dm)
              ├─> Intercambia dmPelsWidth ↔ dmPelsHeight
              ├─> Conmuta dmDisplayOrientation (0→1→0 …)
              ├─> ChangeDisplaySettings(ref dm, CDS_TEST) → valida
              └─> ChangeDisplaySettings(ref dm, CDS_UPDATEREGISTRY) → aplica

Flujo alternativo (script "Run Program"):
  Install-Module DisplaySettings
  → Set-ScreenResolutionAndOrientation() (mismo P/Invoke)
  → Get-DisplayResolution (guarda original)
  → Start-Process $appPath
  → Set-DisplayResolution -Width $newWidth -Height $newHeight
  → Bucle Get-Process + Start-Sleep 5 hasta que el proceso muera
  → Set-DisplayResolution de restauración
```

API Win32 usada (`user32.dll`):

| Función / constante | Valor | Uso |
|---|---|---|
| `EnumDisplaySettings` | — | Lee el `DEVMODE` actual (`ENUM_CURRENT_SETTINGS = -1`) |
| `ChangeDisplaySettings` | — | Prueba (`CDS_TEST = 0x02`) y aplica (`CDS_UPDATEREGISTRY = 0x01`) |
| `DISP_CHANGE_SUCCESSFUL` | `0` | Éxito |
| `DISP_CHANGE_RESTART` | `1` | Requiere reinicio |
| `DISP_CHANGE_FAILED` | `-1` | Fallo |
| `DMDO_DEFAULT` / `_90` / `_180` / `_270` | `0/1/2/3` | Landscape / portrait antihorario / invertido / horario |

## 3. Tecnologías

- **PowerShell 5.1** (compatible Windows 7+; no requiere PowerShell 7).
  `Add-Type` con código C# inline (`DEVMODE`, `EnumDisplaySettings`,
  `ChangeDisplaySettings`).
- **Módulo `DisplaySettings`** (solo el script "Run Program"): cmdlets
  `Get-DisplayResolution` / `Set-DisplayResolution`. Requiere internet +
  PSGallery en la primera ejecución.
- **Batch (`co.cmd`)**: lanzador silencioso (`-windowstyle hidden`).
  `%~dp0` = carpeta del script → el proyecto es reubicable si `.ps1` y `.cmd`
  viajan juntos.
- **Compiladores de terceros** (no incluidos en el repo):
  `Ps1 To Exe` (cabecera `##[Ps1 To Exe]` en `ChangeOrientation.ps1`) y
  `Bat To Exe Converter` (cabecera `::[Bat To Exe Converter]` en `co.cmd`).
- **Recursos**: `Iconos/` (`.ico`, `.png`, `.psd`, `.jpg`) para los `.exe`.
- **GitHub Pages**: `_config.yml` (theme remoto, sin lógica).

## 4. Estructura de carpetas

```
./
├─ DisplayTool.ps1                              # v2 portable: óptima + toggle + run (canónico a futuro)
├─ DisplayTool-GUI.ps1                          # GUI WinForms autocontenida (mismo núcleo P/Invoke)
├─ DisplayTool.json                             # Config por defecto de DisplayTool.ps1
├─ ChangeOrientation.ps1                        # Rota orientación (legacy, corregido; co.cmd lo usa como fallback)
├─ co.cmd                                       # Lanzador silencioso (prefiere DisplayTool.ps1, fallback legacy)
├─ Powershell Script for Change Resolution Run Program close and Restore Resolution on Windows.ps1
│                                               # Cambia resolución → ejecuta app → restaura (corregido B1–B6)
├─ Install.ps1 / Uninstall.ps1                  # "Instalación" portable per-user (accesos + hotkey, sin admin)
├─ Pin-ToTaskbar.ps1                            # Anclado a taskbar asistido (Win10/11 bloquea el silencioso)
├─ installer/DisplayTool.iss                    # Instalador Inno Setup 7 (sin admin)
├─ tools/Build-Installer.ps1                    # Compila el .iss con ISCC.exe
├─ tools/Build-Exe.ps1                          # Compila DisplayTool.ps1 → dist\DisplayTool.exe (ps2exe)
├─ dist/DisplayTool-Setup-2.0.0.exe             # Instalador compilado (artefacto, no editar)
├─ dist/DisplayTool.exe                         # Programa compilado noConsole+icono (artefacto)
├─ dist/DisplayTool-GUI.exe                     # GUI compilada (ps2exe -STA -noConsole, artefacto)
├─ dist/DisplayTool-console.exe                 # Variante con consola, solo para verificar (artefacto)
├─ ChangeScreenOrientation.exe / _old.exe / .sfx.exe  # Binarios legacy (ver §6)
├─ Iconos/                                      # Iconos para los .exe (.ico/.png/.psd)
├─ README.md                                    # Documentación de usuario
├─ CLAUDE.md                                    # Este archivo (permanente)
├─ CLAUDE_CONTEXT.md                            # Memoria viva (leer siempre antes de cambios)
├─ _config.yml                                  # Config GitHub Pages
├─ .gitattributes                               # Normalización de finales de línea
└─ .idea/                                       # Configuración JetBrains (ignorable)
```

## 5. Convenciones

- Los `.ps1` fuente son la verdad; los `.exe` son artefactos. Nunca editar un
  `.exe` directamente: editar el `.ps1` y recompilar.
- No commitear las cabeceras de conversor (`##[Ps1 To Exe]`, `::[Bat To Exe …]`)
  como si fueran código: son metadatos de compilación. Mantenerlas al inicio del
  archivo y no mezclarlas con la lógica.
- `co.cmd` debe seguir usando `%~dp0` y `-windowstyle hidden -ExecutionPolicy Bypass -File`.
  No usar `-noexit` en producción (deja consolas abiertas).
- Nombres de archivo largos con espacios existen por historia
  (`Powershell Script for … .ps1`); no renombrar sin actualizar `README`,
  accesos directos y `CLAUDE_CONTEXT.md`.
- Codificación: UTF-8 con BOM para `.ps1` (seguro con `Add-Type` y tildes);
  CRLF en Windows (respetar `.gitattributes`).
- Idioma: código y comentarios en inglés; `README` / `CLAUDE_*` en español con
  resumen en inglés cuando aplique.

## 6. Política de binarios

Los `.exe` / `.sfx.exe` están actualmente commiteados por conveniencia
(portabilidad sin PowerShell visible), pero son **artefactos opacos**: no se
puede auditar qué `.ps1` contienen. Reglas:

1. Todo `.exe` debe indicar en `CLAUDE_CONTEXT.md` desde qué commit del `.ps1`
   se compiló y con qué herramienta/versión.
2. No commitear `_old.exe` ni duplicados `.sfx` sin documentarlos; preferir
   Releases de GitHub para distribuir binarios.
3. A futuro: compilar con `ps2exe` / `Win-PS2EXE` versionable o script de build
   (`tools/Build-Exe.ps1`) en lugar de conversores GUI. **Hecho desde v2.0.0**:
   `dist/DisplayTool.exe` se compila de `DisplayTool.ps1` con ps2exe
   (módulo instalado `CurrentUser`, `-NoConsole`, icono de `Iconos/`).
   Los `.exe` legacy siguen siendo opacos (origen desconocido).

## 7. Comandos importantes

```powershell
# — v2 portable (recomendado): ver resolución óptima / actual / modos —
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action ShowOptimal
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action ShowCurrent
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action ListModes

# — v2: rotar a partir de la óptima (simular con -WhatIf, no toca la pantalla) —
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action Toggle -WhatIf

# — v2 multi-monitor: listar pantallas y operar sobre una concreta —
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action ListDisplays -NoLog
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action Toggle -DeviceName 1 -WhatIf

# — v2: ejecutar programa a otra resolución y restaurar —
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action RunProgram -AppPath "C:\Windows\System32\notepad.exe" -Width 1400 -Height 1050

# — Portable per-user (accesos + hotkey Ctrl+Shift+Alt+F12, sin admin) —
powershell.exe -ExecutionPolicy Bypass -File ".\Install.ps1"
powershell.exe -ExecutionPolicy Bypass -File ".\Uninstall.ps1"

# — Anclado a taskbar asistido (Win10/11 bloquea el silencioso; guía al usuario) —
powershell.exe -ExecutionPolicy Bypass -File ".\Pin-ToTaskbar.ps1"

# — Compilar programa a .exe (ps2exe versionable, requiere PSGallery 1ª vez) —
powershell.exe -ExecutionPolicy Bypass -File ".\tools\Build-Exe.ps1" -NoConsole
# Variante con consola para verificar: .\tools\Build-Exe.ps1  →  dist\DisplayTool-console.exe
# GUI (WinForms, STA, sin consola): .\tools\Build-Exe.ps1 -GUI  →  dist\DisplayTool-GUI.exe
# Smoke-test GUI sin mostrar ventana: .\dist\DisplayTool-GUI.exe -SmokeTest -NoLog  (exit 0)

# — Compilar instalador (requiere Inno Setup 7; auto-compila el .exe si falta) —
powershell.exe -ExecutionPolicy Bypass -File ".\tools\Build-Installer.ps1"
# Alternativa directa: & "C:\Program Files\Inno Setup 7\ISCC.exe" .\installer\DisplayTool.iss

# — Rotar orientación legacy (uso normal) —
powershell.exe -ExecutionPolicy Bypass -File ".\ChangeOrientation.ps1"

# — Vía lanzador silencioso (doble clic / atajo de teclado) —
.\co.cmd

# — Script cambia-resolución-ejecuta-restaura (editar $appPath/$newWidth/$newHeight antes) —
powershell.exe -ExecutionPolicy Bypass -File ".\Powershell Script for Change Resolution Run Program close and Restore Resolution on Windows.ps1"

# — Desarrollo: permitir scripts en la sesión (solo máquina de dev) —
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned

# — Verificar sintaxis sin ejecutar —
$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile('.\ChangeOrientation.ps1', [ref]$null, [ref]$errors)
$errors | Format-List

# — Crear acceso directo con atajo Ctrl+Shift+Alt+F12 (ejemplo, ajustar ruta) —
# Manual: clic derecho en co.cmd → Crear acceso directo → Propiedades → Tecla de método abreviado.

# — Compilación a .exe (herramientas externas GUI, no hay build automatizado aún) —
# Ps1 To Exe: abrir ChangeOrientation.ps1 → asignar icono de Iconos\*.ico → compilar a ChangeScreenOrientation.exe
# Bat To Exe Converter: abrir co.cmd → modo invisible → compilar
```

No hay tests automatizados, linter ni pipeline CI. La "prueba" es ejecutar en
una VM o segunda pantalla y confirmar `DISP_CHANGE_SUCCESSFUL` / retorno
`"Success"`. Probar siempre con una resolución segura antes de automatizar.

## 8. Reglas de trabajo para Claude

1. **Leer `CLAUDE_CONTEXT.md` antes de cualquier cambio importante** y
   actualizarlo al terminar tareas relevantes (bugs corregidos, decisiones,
   próximos pasos). No escribir estado temporal en este `CLAUDE.md`.
2. **Seguridad primero**: estos scripts tocan `ChangeDisplaySettings` del
   registro. Todo cambio debe incluir `CDS_TEST` previo, manejo de
   `DISP_CHANGE_FAILED/RESTART`, y vía de escape (timeout, tecla o restauración
   automática). Nunca dejar al usuario sin pantalla legible.
3. **Preservar compatibilidad Windows 7+ / PowerShell 5.1**: no usar sintaxis
   solo de PS 7 (`??`, `?.` en exceso, `ForEach-Object -Parallel`) en los
   scripts de producción.
4. **Eliminar dependencias frágiles**: preferir P/Invoke puro frente a
   `Install-Module DisplaySettings` salvo que el usuario lo pida; si se usa,
   hacerlo con `-Scope CurrentUser`, comprobación de existencia y `try/catch`.
5. **No hardcodear**: rutas (`TeamViewer.exe`), resoluciones (`1400x1050`,
   `1920x1080`) y orientación (`DMDO_90` vs `DMDO_270`) deben ser parámetros
   (`param(...)`) o configuración, nunca constantes enterradas.
6. **Multi-monitor**: la v2 (`DisplayTool.ps1`/GUI) soporta `-DeviceName`
   (`1`, `2` o `\\.\DISPLAY1`) vía `EnumDisplayDevices` +
   `ChangeDisplaySettingsEx` (`-Action ListDisplays` para verlos; la GUI
   trae ComboBox y auto-elige el primario). El legacy
   (`ChangeOrientation.ps1`) sigue siendo solo primario
   (`EnumDisplaySettings(null, …)`).
7. **Verificación**: tras editar un `.ps1`, hacer parse-check (ver §7) y, si es
   posible, prueba de `CDS_TEST`. Informar claramente qué se probó y qué no.
8. **Idioma de respuesta**: responder al usuario en español (el usuario escribe
   en español). Código y mensajes de commit en inglés cuando sea posible.
9. **Commits**: no commitear, pushear ni crear PRs salvo petición explícita.
   No commitear secretos ni credenciales.
