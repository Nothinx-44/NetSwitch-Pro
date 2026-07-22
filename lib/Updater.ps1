function Start-UpdateCheck {
    $Script:UpdateRS = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
    $Script:UpdateRS.Open()
    $Script:UpdateRS.SessionStateProxy.SetVariable('o', $Script:GHOwner)
    $Script:UpdateRS.SessionStateProxy.SetVariable('r', $Script:GHRepo)
    $Script:UpdateRS.SessionStateProxy.SetVariable('v', $Script:Ver)

    $Script:UpdatePS = [PowerShell]::Create()
    $Script:UpdatePS.Runspace = $Script:UpdateRS
    [void]$Script:UpdatePS.AddScript({
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $rel = Invoke-RestMethod `
                -Uri "https://api.github.com/repos/$o/$r/releases/latest" `
                -Headers @{ 'User-Agent' = "NetSwitchPro/$v" } `
                -UseBasicParsing -TimeoutSec 8
            $lv = $rel.tag_name -replace '^v', ''
            $parsed = [version]'0.0.0'
            if (-not [version]::TryParse($lv, [ref]$parsed)) { return @{ OK=$false } }
            if ($parsed -gt [version]$v) {
                $zip = $rel.assets | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1
                $sha = $rel.assets | Where-Object { $_.name -like '*.zip.sha256' } | Select-Object -First 1
                return @{
                    OK      = $true
                    Ver     = [string]$parsed
                    PageUrl = [string]$rel.html_url
                    ZipUrl  = [string]$zip.browser_download_url
                    ShaUrl  = [string]$sha.browser_download_url
                }
            }
        } catch { }
        return @{ OK=$false }
    })
    $Script:UpdateHandle = $Script:UpdatePS.BeginInvoke()

    $Script:UpdateTimer          = [System.Windows.Threading.DispatcherTimer]::new()
    $Script:UpdateTimer.Interval = [TimeSpan]::FromMilliseconds(400)
    $Script:UpdateTimer.Add_Tick({
        if (-not $Script:UpdateHandle.IsCompleted) { return }
        $Script:UpdateTimer.Stop()
        try {
            $res = $Script:UpdatePS.EndInvoke($Script:UpdateHandle)[0]
            if ($res -and $res.OK) {
                $Script:UpdateVer              = $res.Ver
                $Script:UpdateUrl              = $res.PageUrl
                $Script:UpdateZipUrl           = $res.ZipUrl
                $Script:UpdateShaUrl           = $res.ShaUrl
                $Script:UpdateLabel.Text       = "  v$($Script:UpdateVer) disponible"
                $Script:UpdateLabel.Visibility = 'Visible'
                Write-Log "Mise a jour disponible : v$($Script:UpdateVer)"
            }
        } catch {
            Write-Log "Start-UpdateCheck tick: $_" 'WARN'
        } finally {
            try { $Script:UpdatePS.Dispose() } catch {}
            try { $Script:UpdateRS.Dispose() } catch {}
        }
    })
    $Script:UpdateTimer.Start()
}

# Telecharge l'archive ET son empreinte, puis refuse d'installer si elles divergent.
# Le processus tourne en administrateur : ecraser le dossier de l'app avec un contenu
# non verifie reviendrait a executer n'importe quel binaire servi a la place.
function Install-Update {
    if (-not $Script:UpdateZipUrl) {
        [System.Windows.MessageBox]::Show(
            "Aucun fichier ZIP dans la release GitHub.`nRendez-vous sur la page de release.",
            'NetSwitch Pro', 'OK', 'Warning') | Out-Null
        return
    }
    if (-not $Script:UpdateShaUrl) {
        [System.Windows.MessageBox]::Show(
            "Cette release ne publie pas d'empreinte SHA-256 (.zip.sha256).`n" +
            "L'installation automatique est annulee : la page de release va s'ouvrir.",
            'NetSwitch Pro - mise a jour non verifiable', 'OK', 'Warning') | Out-Null
        Start-Process $Script:UpdateUrl
        return
    }
    if (-not $Script:AppDir -or -not (Test-Path $Script:AppDir)) {
        Set-Status "Chemin d'installation introuvable : mise a jour manuelle requise." '#C50F1F'
        Start-Process $Script:UpdateUrl
        return
    }

    $Script:UpdateLabel.IsEnabled = $false
    Set-Status 'Telechargement en cours...' '#0078D4'

    $dlDest = Join-Path $env:TEMP 'NetSwitchPro_update.zip'
    $Script:DlRS = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
    $Script:DlRS.Open()
    $Script:DlRS.SessionStateProxy.SetVariable('url',    $Script:UpdateZipUrl)
    $Script:DlRS.SessionStateProxy.SetVariable('shaUrl', $Script:UpdateShaUrl)
    $Script:DlRS.SessionStateProxy.SetVariable('dest',   $dlDest)

    $Script:DlPS = [PowerShell]::Create()
    $Script:DlPS.Runspace = $Script:DlRS
    [void]$Script:DlPS.AddScript({
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
        # L'empreinte passe par un fichier : GitHub sert l'asset en
        # application/octet-stream, et .Content vaut alors un byte[] qu'un cast
        # en chaine transforme en valeurs decimales, jamais en hexadecimal.
        $shaFile = "$dest.sha256"
        Invoke-WebRequest -Uri $shaUrl -OutFile $shaFile -UseBasicParsing
        $raw = Get-Content $shaFile -Raw
        Remove-Item $shaFile -Force -ErrorAction SilentlyContinue
        # Accepte l'empreinte seule comme le format "<hash>  <fichier>".
        $m        = [regex]::Match([string]$raw, '[0-9A-Fa-f]{64}')
        $expected = if ($m.Success) { $m.Value } else { '' }
        $actual   = (Get-FileHash -Path $dest -Algorithm SHA256).Hash
        return @{ Expected = $expected.ToUpper(); Actual = $actual.ToUpper() }
    })
    $Script:DlHandle = $Script:DlPS.BeginInvoke()

    $Script:DlTimer          = [System.Windows.Threading.DispatcherTimer]::new()
    $Script:DlTimer.Interval = [TimeSpan]::FromMilliseconds(500)
    $Script:DlTimer.Add_Tick({
        if (-not $Script:DlHandle.IsCompleted) { return }
        $Script:DlTimer.Stop()
        $verified = $false
        try {
            $res = $Script:DlPS.EndInvoke($Script:DlHandle) | Select-Object -Last 1
            if (-not $res -or -not $res.Expected) {
                Set-Status 'Empreinte SHA-256 illisible : installation annulee.' '#C50F1F'
                Write-Log 'Install-Update: empreinte absente ou illisible' 'ERROR'
            } elseif ($res.Expected -ne $res.Actual) {
                Set-Status 'Empreinte SHA-256 incorrecte : archive rejetee.' '#C50F1F'
                Write-Log "Install-Update: hash attendu $($res.Expected), obtenu $($res.Actual)" 'ERROR'
                [System.Windows.MessageBox]::Show(
                    "L'archive telechargee ne correspond pas a son empreinte publiee.`n" +
                    "L'installation a ete annulee.",
                    'NetSwitch Pro - archive rejetee', 'OK', 'Error') | Out-Null
            } else {
                $verified = $true
            }
        } catch {
            Write-Log "Install-Update download: $_" 'ERROR'
            Set-Status "Erreur telechargement : $_" '#C50F1F'
        } finally {
            try { $Script:DlPS.Dispose() } catch {}
            try { $Script:DlRS.Dispose() } catch {}
        }
        if (-not $verified) { $Script:UpdateLabel.IsEnabled = $true; return }

        try {
            $dlDest = Join-Path $env:TEMP 'NetSwitchPro_update.zip'
            $tmpDir = Join-Path $env:TEMP 'NetSwitchPro_update'
            if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
            Expand-Archive $dlDest $tmpDir -Force

            # L'archive doit contenir ce qu'on remplace, sinon on ecraserait
            # le dossier d'installation avec un contenu arbitraire.
            $payload = Get-ChildItem $tmpDir -Filter 'NetSwitchPro.*' -Recurse -ErrorAction SilentlyContinue
            if (-not $payload) {
                Set-Status "Archive inattendue (NetSwitchPro.* absent) : installation annulee." '#C50F1F'
                Write-Log 'Install-Update: archive sans NetSwitchPro.*' 'ERROR'
                $Script:UpdateLabel.IsEnabled = $true
                return
            }

            $here    = $Script:AppDir
            $restart = if ($Script:IsCompiled) { "`"$($Script:AppPath)`"" }
                       else { "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$($Script:AppPath)`"" }
            $oemEnc = [System.Text.Encoding]::GetEncoding(
                [System.Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
            $bat = "@echo off`r`n" +
                   "timeout /t 3 /nobreak >nul`r`n" +
                   "robocopy `"$tmpDir`" `"$here`" /E /IS /IT /R:5 /W:1 >nul`r`n" +
                   "start `"`" $restart`r`n" +
                   "rd /s /q `"$tmpDir`" >nul 2>&1`r`n" +
                   "del `"$dlDest`" >nul 2>&1`r`n" +
                   "del `"%~f0`""
            $batPath = Join-Path $env:TEMP 'NetSwitchPro_upd.bat'
            [System.IO.File]::WriteAllText($batPath, $bat, $oemEnc)
            Write-Log "Install-Update: v$($Script:UpdateVer) verifiee, remplacement de $here"
            Start-Process cmd.exe -ArgumentList "/c `"$batPath`"" -WindowStyle Hidden
            $Script:ReallyClosing = $true
            [System.Windows.Application]::Current.Shutdown()
        } catch {
            Write-Log "Install-Update apply: $_" 'ERROR'
            Set-Status "Erreur installation : $_" '#C50F1F'
            $Script:UpdateLabel.IsEnabled = $true
        }
    })
    $Script:DlTimer.Start()
}
