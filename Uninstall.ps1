<#
.SYNOPSIS
    Portable uninstall: removes the shortcuts created by Install.ps1.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$shell = New-Object -ComObject WScript.Shell
$desktop = $shell.SpecialFolders('Desktop')
$programs = $shell.SpecialFolders('Programs')
$appFolder = Join-Path $programs 'DisplayTool'

$targets = @(
    (Join-Path $desktop 'DisplayTool Toggle.lnk'),
    (Join-Path $appFolder 'DisplayTool Toggle.lnk')
)

foreach ($t in $targets) {
    if (Test-Path -LiteralPath $t) {
        if ($PSCmdlet.ShouldProcess($t, 'Remove shortcut')) {
            Remove-Item -LiteralPath $t -Force
            Write-Output ('Removed: {0}' -f $t)
        }
    }
    else {
        Write-Output ('Not found (skipped): {0}' -f $t)
    }
}

$count = 0
if (Test-Path -LiteralPath $appFolder) {
    $count = (Get-ChildItem -LiteralPath $appFolder -Force | Measure-Object).Count
}
if ((Test-Path -LiteralPath $appFolder) -and $count -eq 0) {
    if ($PSCmdlet.ShouldProcess($appFolder, 'Remove empty Start Menu folder')) {
        Remove-Item -LiteralPath $appFolder -Force
        Write-Output ('Removed empty folder: {0}' -f $appFolder)
    }
}
Write-Output 'Portable uninstall done.'
