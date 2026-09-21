# CLAUDE_CONTEXT.md — Memoria viva del proyecto

> Este archivo se actualiza en cada sesión relevante. `CLAUDE.md` es permanente;
> aquí va todo lo temporal: estado, decisiones, bugs y próximos pasos.
> Última actualización: 2026-09-20 (sesión 8: botones de donativos en GUI).

## 1. Estado actual

- **Bugs B1–B6 corregidos** (ver §4). Scripts legacy reescritos con `param()`,
  guard `Add-Type`, `dmFields` y `SupportsShouldProcess`.
- **v2 portable creada**: `DisplayTool.ps1` + `DisplayTool.json` (detección de
  resolución óptima por enumeración + fallback CIM/WinForms, toggle desde la
  óptima, `RunProgram` con `finally`, log en `%TEMP%\DisplayTool.log`).
- **Instalable creado**: `Install.ps1`/`Uninstall.ps1` (per-user, sin admin) +
  `installer/DisplayTool.iss` (Inno Setup 7, `PrivilegesRequired=lowest`,
  ES+EN, hotkey Ctrl+Shift+Alt+F12) + `tools/Build-Installer.ps1`.
  **Compilado OK**: `dist/DisplayTool-Setup-2.0.0.exe` (2,2 MB, ISCC 7.0.0-dev,
  solo warnings benignos de mensajes ES). **No instalado en esta máquina**
  (pendiente de orden del usuario).
- **Anclado a taskbar**: `Pin-ToTaskbar.ps1` asistido (ver decisión §5:
  Win10/11 bloquea el anclado silencioso). Integrado al instalador como paso
  postinstall + accesos con `HotKey` en el `.iss`.
- Verificación 2026-09-20: parse OK en 7 `.ps1`; `ShowCurrent/ShowOptimal/
  ListModes/Toggle -WhatIf/RunProgram -WhatIf/Install -WhatIf` OK con salida
  correcta (óptima detectada 1920x1080 → portrait 1080x1920). **No se ejecutó
  ningún cambio real de pantalla** (Todo `-WhatIf` / solo lectura).
- Sin commits (pendiente de orden del usuario).

## 2. Funcionalidades implementadas

- [x] `ChangeOrientation.ps1` (corregido): `-Direction Toggle/Clockwise/
  CounterClockwise`, `-WhatIf`, guard `Add-Type` (B5), `dmFields` (B6),
  fallback CIM si `EnumDisplaySettings` devuelve 0 (displays virtuales/RDP).
- [x] Script "Run Program" (corregido B1–B4): guarda original primero,
  restaura lo guardado (no 1920x1080), sin `Install-Module` (P/Invoke puro),
  espera con `Start-Process -PassThru + WaitForExit` + timeout, `param()` +
  `-WhatIf` + `finally`.
- [x] `co.cmd` limpio (cabeceras Bat-To-Exe fuera): prefiere
  `DisplayTool.ps1 -Action Toggle`, fallback a legacy.
- [x] `DisplayTool.ps1` v2: `Toggle/Landscape/Portrait/PortraitClockwise/
  ShowCurrent/ShowOptimal/ListModes/RunProgram`; óptima = mayor área
  (desempate frecuencia); toggle siempre desde la óptima; fallbacks
  CIM → WinForms; log `%TEMP%\DisplayTool.log`; `-Config` JSON.
- [x] `DisplayTool.json` por defecto (notepad, 1400x1050).
- [x] `Install.ps1`/`Uninstall.ps1` + `Pin-ToTaskbar.ps1`.
- [x] `installer/DisplayTool.iss` + `tools/Build-Installer.ps1` +
  `dist/DisplayTool-Setup-2.0.0.exe` compilado.
- [x] `dist/DisplayTool.exe` (ps2exe, `-NoConsole`, icono) + variante
  `dist/DisplayTool-console.exe` para verificar; `tools/Build-Exe.ps1`
  versionable; accesos del instalador/portable apuntan al `.exe`
  (mejor anclado a taskbar que un `.cmd`).
- [x] `DisplayTool-GUI.ps1` (WinForms, autocontenida, ES, `-SmokeTest`) +
  `dist/DisplayTool-GUI.exe` (ps2exe `-STA -noConsole`, icono) integrada al
  instalador con acceso "DisplayTool GUI" en el menú inicio.
- [x] Binarios legacy preexistentes (sin tocar).

## 3. En progreso / pendiente

- [x] ~~Corregir script "Run Program" (B1–B6)~~ — hecho 2026-09-20.
- [x] ~~Parametrizar~~ — hecho (`param()` en los 3 scripts + JSON).
- [x] ~~Versión portable + instalable + resolución óptima~~ — hecho (ver §1).
- [x] ~~Limpiar cabeceras Ps1/Bat To Exe~~ — hecho (nota de build en comentarios).
- [x] ~~`tools/Build-Exe.ps1` + `Install/Uninstall`~~ — hecho como
  `tools/Build-Installer.ps1` + `Install.ps1`/`Uninstall.ps1` (+ `.iss`).
- [x] ~~`try/catch`, `-WhatIf`, log y `finally`~~ — hecho en v2 y legacy.
- [ ] Probar cambio REAL de pantalla en hardware físico (esta sesión solo
  `-WhatIf`; el entorno de dev tiene display virtual que responde 0 a
  `EnumDisplaySettings` → verificar `Toggle`/`RunProgram` en Win10/11 físico).
- [ ] Ejecutar `dist/DisplayTool-Setup-2.0.0.exe` y validar install/uninstall +
  anclado asistido (no ejecutado: modifica el sistema; pedir orden).
- [ ] Decidir binarios legacy: mover `.exe`/`_old`/`.sfx` a Releases.
- [ ] Multi-monitor fase 2 (`-DeviceName` hoy solo advierte).

## 4. Problemas conocidos (inferidos del código, no probados en pantalla)

| ID | Gravedad | Descripción |
|---|---|---|
| B1 | 🔴 Alta | "Run Program" llama a `Set-ScreenResolutionAndOrientation` (rota pantalla) **antes** de guardar la resolución → la "original" ya está rotada. El orden correcto es: guardar → cambiar → lanzar → restaurar. |
| B2 | 🔴 Alta | La restauración final es `Set-DisplayResolution -Width 1920 -Height 1080` hardcodeado, ignorando `$originalResolution` que se guardó dos líneas arriba. En monitores no-1080p deja mal la pantalla. |
| B3 | 🔴 Alta | `Install-Module -Scope CurrentUser -Force -Name DisplaySettings` se ejecuta **en cada run**, exige internet + PSGallery + posible prompt admin. Debe ir tras `if (-not (Get-Module …))` + `try/catch`. |
| B4 | 🟡 Media | Bucle de espera `Get-Process \| ? Path -eq $appPath`: `Path` puede ser `$null` por permisos → bucle infinito; polling fijo de 5 s sin timeout. Usar el objeto devuelto por `Start-Process -PassThru` + `WaitForExit()`. |
| B5 | 🟡 Media | `Add-Type … -ErrorAction SilentlyContinue` oculta errores de recompilación si el tipo `Resolution.PrmaryScreenResolution` ya existe en la sesión (segunda ejecución falla en silencio). Comprobar `([System.Management.Automation.PSTypeName]'Resolution.PrmaryScreenResolution').Type`. Además el nombre `Prmary` tiene typo histórico. |
| B6 | 🟡 Media | Falta `dmFields` (`DM_PELSWIDTH|DM_PELSHEIGHT|DM_DISPLAYORIENTATION`). En algunos drivers el cambio se ignora sin esas flags. |
| B7 | 🟢 Baja | `co.cmd` tiene líneas comentadas con `-noexit` que dejan consolas abiertas; la válida es la última (`-windowstyle hidden … -File`). |
| B8 | 🟢 Baja | `README.md` en `HEAD` describía solo "Run Program"; el working-tree lo sobrescribió con contenido del fork `Clicketyclick/ChangeScreenOrientation`. Hay que fusionar ambas historias (hecho en el nuevo `README`). |
| B9 | 🟢 Baja | Tres `.exe` legacy sin trazabilidad. Pendiente mover a Releases. |
| B10 | 🟡 Media | En displays virtuales/RDP (`Honor Virtual Display Device`)
  `EnumDisplaySettings(NULL)` devuelve 0. Mitigado con fallback CIM → WinForms
  en `DisplayTool.ps1` y legacy (verificado: detecta 1920x1080). `Set` real
  seguirá fallando ahí (límite del driver), pero lectura y `-WhatIf` funcionan. |
| B11 | 🔴 Alta (corregido 2026-09-20) | `DisplayTool-GUI.exe` sin args moría al
  arrancar ("Cannot bind argument to parameter 'Path'... empty string"):
  bajo ps2exe `$MyInvocation.ScriptName` puede venir vacío y `Get-AppDir` /
  `Read-ToolConfig` pasaban `''` a `Split-Path`/`Join-Path`. El `-SmokeTest`
  no lo detectó. Fix: `Get-CandidateDirs()` (exe-dir → parent → script-dir →
  CWD, todo con guards de vacío) en GUI y CLI. Verificado: exe sin args abre
  la ventana real (`DisplayTool 2.0 - Pantalla`) + log OK. Lección: probar
  siempre el exe **sin argumentos**, no solo `-SmokeTest`. |
  Display Device`) `EnumDisplaySettings(NULL)` devuelve 0. Mitigado con
  fallback CIM → WinForms en `DisplayTool.ps1` y legacy (verificado:
  detecta 1920x1080). `Set` real seguirá fallando ahí (límite del driver),
  pero la lectura y `-WhatIf` funcionan. |

## 5. Decisiones técnicas tomadas

- 2026-09-20: `CLAUDE.md` = permanente, `CLAUDE_CONTEXT.md` = vivo,
  `README.md` = usuario (ES principal + EN resumen). Evitar redundancia:
  detalle técnico → `CLAUDE.md`, estado → aquí, uso → `README`.
- 2026-09-20: mantener compatibilidad **Windows 7+ / PowerShell 5.1**, sin
  sintaxis exclusiva de PS 7.
- 2026-09-20: a futuro, **P/Invoke puro > `Install-Module DisplaySettings`**
  para la versión portable (cero internet).
- 2026-09-20: no renombrar todavía el `.ps1` largo con espacios (rompería
  accesos directos existentes); hacerlo junto con la v2 portable.
- 2026-09-20: no commitear nada sin orden explícita del usuario.
- 2026-09-20 (v2): **taskbar**: Win10/11 bloquean el anclado programático
  silencioso (sin API soportada; solo usuario manual o MDM/GPO
  `LayoutModification.xml`). Decisión: instalador con accesos + `HotKey` y
  `Pin-ToTaskbar.ps1` asistido (intenta verbo Shell en Win7/8; en Win10/11
  abre la carpeta y guía los 2 clics). No fingir anclado silencioso.
- 2026-09-20 (v2): `.iss` con `PrivilegesRequired=lowest` (sin admin),
  `DisplayTool.json` con `onlyifdoesntexist` (no pisar config del usuario al
  reinstalar), `dist/` como carpeta de artefactos compilados.

## 6. Propuesta v2 portable + instalable + resolución óptima — IMPLEMENTADA 2026-09-20

Diseño aplicado (ver §1–§2 para archivos). Notas de implementación:

- Óptima por enumeración `EnumDisplaySettings(modeNum 0…N)`, mayor área,
  desempate frecuencia → ancho. Fallback CIM (`Win32_VideoController`) →
  WinForms si el driver no expone modos (B10).
- Toggle parte de la óptima (no del modo actual degradado); portrait =
  óptima intercambiada + `DMDO_90` (o `270` con `-Direction Clockwise`).
- `RunProgram`: guardar → cambiar → `Start-Process -PassThru` → `WaitForExit`
  con timeout → `finally` restaura. Sin `Install-Module`.
- Esbozo original (conservado como referencia):

```powershell
$mode = 0; $best = $null
while ([Resolution.Native]::EnumDisplaySettings($null, $mode, [ref]$dm)) {
  $area = $dm.dmPelsWidth * $dm.dmPelsHeight
  if ($null -eq $best -or $area -gt ($best.dmPelsWidth * $best.dmPelsHeight)) { $best = $dm }
  $mode++
}
# $best.dmPelsWidth x $best.dmPelsHeight = resolución óptima
```

```
DisplayTool/                      # carpeta portable (USB / zip)
├─ DisplayTool.ps1                # script único: param + sin Install-Module
├─ DisplayTool.json               # config: AppPath, Width, Height, Orientation
├─ co.cmd                         # lanzador silencioso (ya existe)
├─ Install.ps1                    # crea .lnk escritorio + inicio + hotkey Ctrl+Shift+Alt+F12
├─ Uninstall.ps1                  # borra .lnk
└─ Iconos/*.ico
```

- **Detección de resolución óptima (nativa)**: enumerar todos los modos con
  `EnumDisplaySettings(device, modeNum, ref dm)` para `modeNum = 0,1,2…`
  hasta que devuelva 0, y quedarse con el de mayor `dmPelsWidth × dmPelsHeight`
  (a igual área, mayor `dmDisplayFrequency`). Alternativa sin P/Invoke:
  `Get-CimInstance Win32_VideoController` (rápido pero menos fiable en
  multi-GPU). Guardar la óptima en `$config.OptimalResolution` y usarla como
  base: `portrait = swap(óptima)`.
- **Cambio de orientación a partir de la óptima**: en vez de intercambiar el
  modo *actual* (que puede ser ya degradado), partir siempre de la óptima
  detectada y aplicar `DMDO_90`/`DMDO_270` + dimensiones intercambiadas +
  `dmFields` correctos + `CDS_TEST` → `CDS_UPDATEREGISTRY` + `finally` que
  restaura.
- **Portable**: cero instalación, cero internet, todo `param()` + `.json`
  junto al `.ps1`; log en `%TEMP%\DisplayTool.log`; `-WhatIf` para simular.
- **Instalable** (opcional, mismo zip): `Install.ps1` crea accesos directos
  (`WScript.Shell`) con hotkey y `Uninstall.ps1` los borra; desinstalación
  limpia porque no escribe en `HKLM` salvo el `.lnk`.
- **Multi-monitor** (fase 2): aceptar `-DeviceName '\\.\DISPLAY2'` y pasarla a
  `EnumDisplaySettings` en vez de `null`.

Esbozo de detección óptima (PS 5.1, P/Invoke puro):

```powershell
$mode = 0; $best = $null
while ([Resolution.Native]::EnumDisplaySettings($null, $mode, [ref]$dm)) {
  $area = $dm.dmPelsWidth * $dm.dmPelsHeight
  if ($null -eq $best -or $area -gt ($best.dmPelsWidth * $best.dmPelsHeight)) { $best = $dm }
  $mode++
}
# $best.dmPelsWidth x $best.dmPelsHeight = resolución óptima
```

## 7. Próximos pasos recomendados

1. Probar cambio REAL en hardware físico Win10/11 (1080p/1440p/4K): `Toggle`,
   `Landscape`, `RunProgram`; anotar resultados aquí.
2. Ejecutar `dist/DisplayTool-Setup-2.0.0.exe` (con orden del usuario):
   validar install per-user, hotkey, anclado asistido y uninstall limpio.
3. Mover `.exe` legacy a GitHub Releases y borrar `_old` / `.sfx` del repo.
4. Multi-monitor fase 2 (`-DeviceName` real con `ChangeDisplaySettingsEx`).

## 8. Historial de sesiones

- 2026-09-20 (sesión 8) — Botones de donativos en la GUI (grupo "Apoya el
  proyecto"): replicado el estilo de Apk-to-Android-Project (café `#FFDD00`
  → buymeacoffee.com/mananpa4g, PayPal `#003087` → paypal donate
  `DVGCZBQZCAFYU`). Hallazgo: en CompactFiles solo existe
  `paypal-donate-button.png` (el café es vector XAML); se copió el png y se
  descargó el badge oficial Ko-Fi a `Iconos/` (backup, incluidos en el setup).
  Incidente: el emoji 💙 (fuera del BMP) se corrompió al escribir el `.ps1`;
  regla: **usar BMP o escapes `$([char]0x…)` para glifos no-ASCII**
  (♥ = 0x2665, ☕ = 0x2615 literal verificado OK). Recompilado + setup OK.
- 2026-09-20 (sesión 7) — B13: captura del usuario mostró monitor físico real
  (Intel UHD + W2712RU @165Hz) + Honor virtual coexistiendo. El `NULL`
  podía resolver al virtual y se fijaban 59 Hz obsoletos → BADMODE.
  Implementado multi-monitor real: `EnumDisplayDevices` + `ChangeDisplaySettingsEx`,
  `-DeviceName` (nº o `\\.\DISPLAYn`) + `-Action ListDisplays` en CLI,
  ComboBox de monitor en GUI (auto-selecciona el primario), y
  `Get-EffectiveFrequency` (no fija Hz de fallback). Además fix de
  reentrancia `SelectedIndexChanged` (flag `$script:Refreshing`).
  Recompilados 3 exes + setup (2,26 MB). Pendiente: usuario debe elegir el
  monitor Intel en la GUI y probar Rotar (antes fallaba contra el virtual).
- 2026-09-20 (sesión 6) — B12: usuario reportó "ChangeDisplaySettings falló
  con código -2" al pulsar Rotar (= DISP_CHANGE_BADMODE, normal en el display
  virtual Honor de este PC, que no implementa cambios de modo). Mejoras:
  mapa completo de códigos (0/1/-1…-6) en GUI+CLI+legacy, CDS_TEST estricto
  (cualquier ≠0 rechaza), reintento sin fijar frecuencia ante BADMODE, y
  aviso en la GUI si el driver no expone modos. Recompilados 3 exes + setup
  (2,26 MB). Pendiente: probar rotación REAL en monitor físico.
- 2026-09-20 (sesión 5) — Bug B11: `DisplayTool-GUI.exe` sin args mostraba
  diálogo "Cannot bind ... 'Path' ... empty string" (reportado por el usuario
  con captura). Reproducido aquí; causa: `Split-Path`/`Join-Path` con
  `$MyInvocation.ScriptName` vacío bajo ps2exe. Fix con `Get-CandidateDirs()`
  en GUI y CLI. Recompilados los 3 exes + setup (2,26 MB, ISCC OK);
  verificado exe sin args abre ventana real + log, y `RunProgram -WhatIf` OK.
  Nota: hubo que matar un proceso zombie vía `Invoke-CimMethod Terminate`
  (`taskkill`/`Stop-Process` daban acceso denegado) para liberar el exe.
- 2026-09-20 (sesión 4) — GUI real WinForms (`DisplayTool-GUI.ps1`:
  pantalla actual/óptima, Rotar/Horizontal/Vertical, giro horario/antihorario,
  RunProgram con explorador de .exe, simular, confirmación previa, accesos,
  taskbar, ver log). Compilada `dist/DisplayTool-GUI.exe` (ps2exe -STA
  -noConsole + icono, 222 KB); smoke-test exe exit 0 sin mostrar ventana.
  Integrada al setup (acceso "DisplayTool GUI") y recompilado (2,26 MB).
  Pendiente: revisión visual de la ventana en máquina con pantalla física.
- 2026-09-20 (sesión 3) — Compilado `dist/DisplayTool.exe` con ps2exe
  (módulo instalado `CurrentUser`, `-NoConsole` + icono `Iconos/`; variante
  `-console` para verificar). Verificado: exe responde `ShowCurrent/
  ShowOptimal` idéntico al `.ps1` + exit 0; versión noConsole verificada vía
  log. Integrado al `.iss` (accesos apuntan al exe) y setup recompilado
  (2,25 MB, ISCC OK). `Build-Installer.ps1` auto-compila el exe si falta.
  Sin cambios reales de pantalla ni commits.
- 2026-09-20 (sesión 2) — Bugs B1–B6 corregidos; creada v2 portable
  (`DisplayTool.ps1/.json`), `Install/Uninstall`, `Pin-ToTaskbar.ps1`,
  `installer/DisplayTool.iss`, `tools/Build-Installer.ps1`; compilado
  `dist/DisplayTool-Setup-2.0.0.exe` con ISCC 7 (OK). Verificación:
  parse 7/7 OK + 6 pruebas `-WhatIf`/lectura OK; sin cambios reales de
  pantalla ni commits.
- 2026-09-20 (sesión 1) — Análisis completo del repo + creación de `CLAUDE.md`,
  `CLAUDE_CONTEXT.md` y reescritura de `README.md`. Sin ejecución de cambios
  de pantalla. Sin commits (pendiente de orden del usuario).
