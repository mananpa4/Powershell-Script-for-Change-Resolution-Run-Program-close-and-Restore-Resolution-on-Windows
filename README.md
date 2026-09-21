# 🖥️ Change Resolution & Screen Orientation — Windows (PowerShell)

> Utilidades **portables para Windows 7 / 10 / 11** para **rotar la pantalla**
> con un doble clic y para **cambiar la resolución, ejecutar un programa y
> restaurarla al salir**. Sin instalación, sin dependencias npm/pip.
>
> *EN summary: portable PowerShell tools to toggle screen orientation
> (landscape ↔ portrait) and to change resolution → run an app → restore.
> Uses Win32 `ChangeDisplaySettings` via P/Invoke. See [English usage](#english-usage).*

---
<p align="center"><img src="https://github.com/mananpa4/Powershell-Script-for-Change-Resolution-Run-Program-close-and-Restore-Resolution-on-Windows/blob/main/Captura.jpg" width="500"></p>

## ✨ Qué incluye

| Archivo | Para qué sirve |
|---|---|
| **`DisplayTool.ps1`** ⭐ | **v2 portable (recomendada)**: detecta la **resolución óptima**, rota desde ella, ejecuta programas y restaura. Sin internet ni módulos. |
| `DisplayTool.json` | Config por defecto de la v2 (programa, resolución, dirección). |
| `co.cmd` | Lanzador silencioso: doble clic para rotar (usa la v2, con fallback a legacy). |
| `ChangeOrientation.ps1` | Rota la pantalla (legacy, corregido). Lo usa `co.cmd` si falta la v2. |
| `Powershell Script for Change Resolution … .ps1` | Cambia resolución → abre programa → restaura (legacy, corregido). |
| `Install.ps1` / `Uninstall.ps1` | "Instalación" portable **sin admin**: crea/borra accesos + hotkey `Ctrl+Shift+Alt+F12`. |
| `Pin-ToTaskbar.ps1` | Asistente de anclado a la barra de tareas (ver [nota](#-anclar-a-la-barra-de-tareas)). |
| `installer/DisplayTool.iss` | Instalador Inno Setup 7 (sin admin). Compilado en `dist/`. |
| `dist/DisplayTool.exe` | **El programa compilado** (doble clic = rotar, silencioso, con icono). Acepta los mismos `-Action` que el `.ps1`. |
| `dist/DisplayTool-GUI.exe` | **🪟 GUI real con ventana**: ver actual/óptima, botones Rotar/Horizontal/Vertical, ejecutar programa con explorador, simular y confirmar. |
| `dist/DisplayTool-console.exe` | Variante con consola, solo para verificar/diagnosticar. |
| `ChangeScreenOrientation.exe` (+ `_old`, `.sfx`) | Binarios legacy (ver [Binarios](#-binarios)). |
| `Iconos/` | Iconos `.ico/.png/.psd` para accesos y `.exe`. |

Cómo funciona (resumen técnico): P/Invoke a `user32.dll` →
`EnumDisplaySettings` enumera los modos → se elige el de mayor área como
**óptima** → la rotación parte siempre de la óptima (portrait = óptima
intercambiada) → se valida con `CDS_TEST` y se aplica con
`CDS_UPDATEREGISTRY`. Todo cambio de `RunProgram` se restaura en `finally`.

---

## 📦 Instalación: portable o setup

**Opción A — Portable (recomendada, sin admin):** descomprime el zip donde
quieras (incluso USB) y ejecuta:

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\Install.ps1"
```

Crea accesos en Escritorio + Menú inicio con hotkey `Ctrl+Shift+Alt+F12`.
Para quitarlos: `Uninstall.ps1`. No toca el registro ni necesita admin.

**Opción B — Setup:** ejecuta `dist/DisplayTool-Setup-2.0.0.exe`
(lo generas con `tools\Build-Installer.ps1` si tienes Inno Setup 7).
Instala per-user en `%LocalAppData%\Programs\DisplayTool` (o
`Program Files`, a elegir), crea los mismos accesos y ofrece el anclado a
la barra de tareas. Se desinstala desde *Aplicaciones* como cualquier programa.

**Ver tu resolución óptima** (solo lectura, no cambia nada):

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action ShowOptimal
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action ListModes
```

**¿Varios monitores o un display virtual?** (p. ej. Honor Virtual Display,
RDP): la GUI trae un **desplegable para elegir el monitor** (auto-elige el
principal) y la CLI acepta `-DeviceName`:

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action ListDisplays -NoLog
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action Toggle -DeviceName 1 -WhatIf
```

> Si ves `DISP_CHANGE_BADMODE`, es el driver rechazando el modo (típico en
> displays virtuales; en paneles de 144/165 Hz la herramienta usa la
> frecuencia real enumerada y reintenta sin fijarla si hace falta).

---

## 📌 Anclar a la barra de tareas

Al terminar el setup se ofrece **anclar DisplayTool a la barra de tareas**.
Nota honesta: **Windows 10/11 bloquea el anclado 100% silencioso**
(no existe API soportada; solo vale el clic del usuario o políticas MDM de
empresa). Por eso el instalador ejecuta `Pin-ToTaskbar.ps1`, que lo intenta
por la vía clásica (funciona en Windows 7/8) y, si el sistema lo bloquea,
te abre la carpeta y te guía: **clic derecho en "DisplayTool Toggle" →
"Anclar a la barra de tareas"** (2 clics). También puedes ejecutarlo a mano:

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\Pin-ToTaskbar.ps1"
```

---

## 🚀 Uso rápido

### 1. Rotar pantalla con un clic

```bat
:: Doble clic (recomendado: programa compilado, silencioso):
dist\DisplayTool.exe

:: O el lanzador portable (usa DisplayTool.ps1, fallback a legacy):
co.cmd
```

El `.exe` se genera de forma reproducible con
`tools\Build-Exe.ps1` (ps2exe, requiere PSGallery la primera vez) y acepta
los mismos parámetros, p. ej. `DisplayTool.exe -Action ShowOptimal`.
Con consola para diagnosticar: `dist\DisplayTool-console.exe`.
GUI con ventana: `dist\DisplayTool-GUI.exe`
(o `.\DisplayTool-GUI.ps1` sin compilar). Se compila con
`tools\Build-Exe.ps1 -GUI` (modo STA, sin consola). La GUI incluye abajo el
grupo **Apoya el proyecto** con los botones de donativo
(☕ Buy me a coffee y ♥ PayPal).

O directamente con PowerShell:

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\ChangeOrientation.ps1"
```

- 1ª ejecución: landscape → **portrait** (90° antihorario).
- 2ª ejecución: portrait → landscape.
- El script imprime `Success` si todo fue bien.

### 2. Atajo de teclado (recomendado)

1. Clic derecho en `co.cmd` → **Crear acceso directo**.
2. Clic derecho en el acceso directo → **Propiedades** → campo
   **Tecla de método abreviado** → pulsa p. ej. `Ctrl + Shift + Alt + F12`.
3. Aceptar. Ya puedes rotar sin tocar el ratón.

### 3. Cambiar resolución → ejecutar programa → restaurar (v2)

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action RunProgram -AppPath "C:\Windows\System32\notepad.exe" -Width 1400 -Height 1050
```

Guarda tu resolución actual **antes** de cambiar nada, lanza el programa,
espera a que se cierre y **restaura la original** (aunque pulses Ctrl+C o
falle algo, gracias al bloque `finally`). Los valores por defecto salen de
`DisplayTool.json`, así que también vale:

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\DisplayTool.ps1" -Action RunProgram
```

> Simula sin tocar la pantalla con `-WhatIf`.

---

## 🔄 Horario vs antihorario

Por defecto gira **antihorario** (`DMDO_90`). Para girar en sentido
**horario** edita `ChangeOrientation.ps1`, bloque `switch(dm.dmDisplayOrientation)`:

```powershell
# Antihorario (actual):
case NativeMethods.DMDO_DEFAULT:
    dm.dmDisplayOrientation = NativeMethods.DMDO_90;

# Horario (cámbialo a esto):
case NativeMethods.DMDO_DEFAULT:
    dm.dmDisplayOrientation = NativeMethods.DMDO_270;
    break;
case NativeMethods.DMDO_270:
    dm.dmDisplayOrientation = NativeMethods.DMDO_DEFAULT;
    break;
```

Valores: `DMDO_DEFAULT=0` landscape · `DMDO_90=1` portrait antihorario ·
`DMDO_180=2` invertido · `DMDO_270=3` portrait horario.

---

## 📁 Estructura

```
./
├─ DisplayTool.ps1 / DisplayTool.json     # v2 portable (canónica)
├─ co.cmd                                 # lanzador silencioso (doble clic)
├─ ChangeOrientation.ps1                  # legacy (fallback)
├─ Powershell Script for Change Resolution Run Program close and Restore Resolution on Windows.ps1  # legacy
├─ Install.ps1 / Uninstall.ps1 / Pin-ToTaskbar.ps1
├─ installer/DisplayTool.iss + tools/Build-Installer.ps1 → dist/DisplayTool-Setup-2.0.0.exe
├─ ChangeScreenOrientation*.exe           # binarios legacy
├─ Iconos/                                # .ico/.png/.psd/.jpg
├─ CLAUDE.md / CLAUDE_CONTEXT.md          # docs para desarrollo con IA
└─ _config.yml                            # GitHub Pages
```

Requisitos: **Windows 7+ con PowerShell 5.1** (el que trae Windows).
No necesitas PowerShell 7. Para el script de resolución se usa además el
módulo `DisplaySettings` de PSGallery (solo primera vez, con internet).

---

## 📦 Binarios

Los `.exe` permiten usar la herramienta en PCs con la ejecución de scripts
restringida o sin mostrar consola. Se generan con herramientas externas
(`Ps1 To Exe` para el `.ps1`, `Bat To Exe Converter` en modo invisible para
el `.cmd`) usando los iconos de `Iconos/`.

> Nota: los `.exe` commiteados son artefactos opacos (no se puede auditar
> qué `.ps1` contienen). A futuro se distribuirán por **GitHub Releases** y
> se compilarán con `ps2exe` versionable. Los fuentes `.ps1` son la verdad.

---

## ⚠️ Limitaciones conocidas

- Solo afecta al **monitor primario** (`EnumDisplaySettings(null, …)`).
  Multi-monitor: pendiente (ver `CLAUDE_CONTEXT.md`).
- Probar siempre primero con `CDS_TEST` y en una **resolución segura**; ten a
  mano `Win + Ctrl + Shift + B` (reinicia el driver de pantalla) por si la
  imagen queda ilegible.
- Si tu Política de Ejecución bloquea scripts:
  `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned`
  (solo en tu máquina de desarrollo).

---

## 🗺️ Hoja de ruta

- [x] Script único `DisplayTool.ps1` con `param()` + `DisplayTool.json`.
- [x] **Detección de resolución óptima/nativa** + rotación desde ella.
- [x] `Install.ps1` / `Uninstall.ps1` (sin admin) + instalador Inno Setup.
- [x] Anclado a taskbar asistido (`Pin-ToTaskbar.ps1`).
- [ ] Probar cambio real en hardware físico (hasta ahora solo `-WhatIf`).
- [ ] Mover `.exe` legacy a GitHub Releases.
- Detalle técnico en `CLAUDE_CONTEXT.md`.

---

## 🙏 Créditos

Basado en la respuesta de Stack Overflow
[`powershell-script-to-change-screen-orientation`](http://stackoverflow.com/questions/12644786/powershell-script-to-change-screen-orientation)
y en el fork [`Clicketyclick/ChangeScreenOrientation`](https://github.com/Clicketyclick/ChangeScreenOrientation/tree/All-in-one).

---

## English usage

Toggle orientation: double-click `co.cmd` (or run
`powershell.exe -ExecutionPolicy Bypass -File ".\ChangeOrientation.ps1"`).
First run: landscape → portrait (counter-clockwise, `DMDO_90`); second run:
back to landscape. For keyboard shortcut, create a `.lnk` to `co.cmd` and set
a hotkey (e.g. `Ctrl+Shift+Alt+F12`). To run an app at a custom resolution,
edit `$appPath/$newWidth/$newHeight` at the top of the long `.ps1` and run it
the same way — note the known restore bug described above.
