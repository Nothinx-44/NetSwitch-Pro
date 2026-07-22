<#
.SYNOPSIS
    Compile NetSwitch Pro en executable autonome et prepare les fichiers de release.
.DESCRIPTION
    PS2EXE n'inline pas les fichiers charges par dot-sourcing : un exe compile
    directement depuis NetSwitchPro.ps1 exigerait que lib\ soit livre a cote.
    Ce script fusionne donc les modules dans un fichier unique avant compilation,
    ce qui preserve a la fois des sources modulaires et un exe reellement autonome.

    Produit dans dist\ :
      NetSwitchPro.exe
      NetSwitchPro-<version>.zip
      NetSwitchPro-<version>.zip.sha256   (verifie par la mise a jour automatique)
.EXAMPLE
    .\build\Build.ps1
    .\build\Build.ps1 -SkipZip
#>
[CmdletBinding()]
param(
    [switch]$SkipZip,
    [string]$OutputDir
)

$ErrorActionPreference = 'Stop'

$root   = Split-Path $PSScriptRoot -Parent
$source = Join-Path $root 'NetSwitchPro.ps1'
$libDir = Join-Path $root 'lib'
$dist   = if ($OutputDir) { $OutputDir } else { Join-Path $root 'dist' }

if (-not (Test-Path $source)) { throw "Introuvable : $source" }
if (-not (Test-Path $libDir)) { throw "Introuvable : $libDir" }

# --- Version lue depuis la source, jamais saisie a la main -------------------
$verLine = Select-String -Path $source -Pattern "^\s*\`$Script:Ver\s*=\s*'([^']+)'" |
           Select-Object -First 1
if (-not $verLine) { throw "Version introuvable dans $source (attendu : `$Script:Ver = '...')" }
$version = $verLine.Matches[0].Groups[1].Value
Write-Host "NetSwitch Pro $version" -ForegroundColor Green

# --- Fusion des modules -----------------------------------------------------
$modules = 'Logger','Helpers','Persistence','Network','Tray','Updater','UI'
$merged  = [System.Text.StringBuilder]::new()

$lines     = Get-Content $source
$inLoader  = $false
$injected  = $false
foreach ($line in $lines) {
    # Le bloc de chargement des modules est remplace par leur contenu.
    if ($line -match '^\$Script:LibDir\s*=') { $inLoader = $true }
    if ($inLoader) {
        if (-not $injected) {
            [void]$merged.AppendLine("# --- modules fusionnes par build\Build.ps1 ---")
            foreach ($m in $modules) {
                $mp = Join-Path $libDir "$m.ps1"
                if (-not (Test-Path $mp)) { throw "Module manquant : $mp" }
                [void]$merged.AppendLine("# ---- lib\$m.ps1 ----")
                [void]$merged.AppendLine((Get-Content $mp -Raw))
            }
            $injected = $true
        }
        # Fin du bloc loader : la ligne fermant la boucle foreach.
        if ($line -match '^\}\s*$') { $inLoader = $false }
        continue
    }
    [void]$merged.AppendLine($line)
}
if (-not $injected) { throw "Bloc de chargement des modules introuvable dans $source" }

if (-not (Test-Path $dist)) { New-Item -ItemType Directory -Path $dist -Force | Out-Null }
$mergedPath = Join-Path $env:TEMP "NetSwitchPro_merged_$version.ps1"
[System.IO.File]::WriteAllText($mergedPath, $merged.ToString(), [System.Text.UTF8Encoding]::new($false))

# --- Le script fusionne doit parser avant d'etre compile --------------------
$parseErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile(
    $mergedPath, [ref]$null, [ref]$parseErrors)
if ($parseErrors -and $parseErrors.Count -gt 0) {
    $parseErrors | Select-Object -First 10 | ForEach-Object {
        Write-Host "  L$($_.Extent.StartLineNumber): $($_.Message)" -ForegroundColor Red
    }
    throw "$($parseErrors.Count) erreur(s) de syntaxe dans le script fusionne."
}
Write-Host "Fusion OK ($((Get-Content $mergedPath).Count) lignes, 0 erreur de syntaxe)" -ForegroundColor Green

# --- Compilation ------------------------------------------------------------
if (-not (Get-Module -ListAvailable -Name PS2EXE)) {
    throw "Module PS2EXE absent. Installez-le : Install-Module -Name PS2EXE -Scope CurrentUser"
}
Import-Module PS2EXE

$exePath = Join-Path $dist 'NetSwitchPro.exe'
Invoke-PS2EXE -InputFile $mergedPath -OutputFile $exePath `
              -Title 'NetSwitch Pro' -Product 'NetSwitch Pro' `
              -Company 'Nothinx-44' -Copyright 'MIT' `
              -Version "$version.0" `
              -RequireAdmin -NoConsole -DPIAware | Out-Null
Remove-Item $mergedPath -Force
if (-not (Test-Path $exePath)) { throw "La compilation n'a produit aucun executable." }
Write-Host "Compile : $exePath" -ForegroundColor Green

# --- Archive + empreinte ----------------------------------------------------
# L'empreinte est publiee comme asset separe : la mise a jour automatique refuse
# d'installer une archive dont le SHA-256 ne correspond pas.
if (-not $SkipZip) {
    $zipPath = Join-Path $dist "NetSwitchPro-$version.zip"
    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
    Compress-Archive -Path $exePath -DestinationPath $zipPath
    $hash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToUpper()
    [System.IO.File]::WriteAllText("$zipPath.sha256", $hash, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Archive : $zipPath" -ForegroundColor Green
    Write-Host "SHA-256 : $hash" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "Publier la release avec les DEUX fichiers :" -ForegroundColor Yellow
    Write-Host "  gh release create $version `"$zipPath`" `"$zipPath.sha256`" --title `"v$version`" --notes-file CHANGELOG.md"
}
