function Import-Clients {
    $list = [System.Collections.Generic.List[PSCustomObject]]::new()
    if (Test-Path $Script:DataFile) {
        try {
            (Get-Content $Script:DataFile -Raw | ConvertFrom-Json) | ForEach-Object {
                $d1  = if ($_.DNS1)  { $_.DNS1  } else { '' }
                $d2  = if ($_.DNS2)  { $_.DNS2  } else { '' }
                $grp = if ($_.Group) { $_.Group } else { 'General' }
                # Profils anterieurs a 1.3.1 : IPv6 etait desactive sans condition,
                # on conserve ce comportement pour ne pas changer leur effet en silence.
                $v6  = if ($null -ne $_.DisableIPv6) { [bool]$_.DisableIPv6 } else { $true }
                $list.Add((New-Client $_.ID $_.Name $_.NIC ([bool]$_.DHCP) `
                           $_.IP $_.Mask $_.Gateway $d1 $d2 $_.Notes $grp $v6))
            }
        } catch {
            Write-Log "Import-Clients: $_" 'ERROR'
        }
    }
    $list
}

function Export-Clients([object]$clients) {
    $data = @($clients | Select-Object ID,Name,NIC,DHCP,IP,Mask,Gateway,DNS1,DNS2,Notes,Group,DisableIPv6)
    $tmp  = "$Script:DataFile.tmp"
    try {
        ConvertTo-Json -InputObject $data -Depth 4 | Set-Content -Path $tmp -Encoding UTF8
        Move-Item -Path $tmp -Destination $Script:DataFile -Force
    } catch {
        Write-Log "Export-Clients: $_" 'ERROR'
    }
}

function Import-Groups {
    $Script:Groups = [System.Collections.Generic.List[string]]::new()
    if (Test-Path $Script:GroupsFile) {
        try {
            $parsed = Get-Content $Script:GroupsFile -Raw | ConvertFrom-Json
            $list   = if ($parsed -is [array]) { $parsed } else { @($parsed) }
            foreach ($s in $list) {
                $str = [string]$s
                if ($str -and $str.Trim() -and $str.Length -le 80 -and -not $Script:Groups.Contains($str)) {
                    $Script:Groups.Add($str)
                }
            }
        } catch {
            Write-Log "Import-Groups: $_" 'ERROR'
        }
    }
    if ($Script:Groups.Count -eq 0) { $Script:Groups.Add('General') }
}

function Export-Groups {
    $tmp = "$Script:GroupsFile.tmp"
    try {
        ConvertTo-Json -InputObject $Script:Groups.ToArray() | Set-Content -Path $tmp -Encoding UTF8
        Move-Item -Path $tmp -Destination $Script:GroupsFile -Force
    } catch {
        Write-Log "Export-Groups: $_" 'ERROR'
    }
}

function Load-History {
    if (Test-Path $Script:HistoryFile) {
        try { return @(Get-Content $Script:HistoryFile -Raw | ConvertFrom-Json) }
        catch { Write-Log "Load-History: $_" 'ERROR' }
    }
    return @()
}

function Add-HistoryEntry([PSCustomObject]$client) {
    $entry = [PSCustomObject]@{
        Timestamp  = (Get-Date).ToString('o')
        ClientName = $client.Name
        NIC        = $client.NIC
        Mode       = if ($client.DHCP) { 'DHCP' } else { 'Statique' }
        IP         = if ($client.DHCP) { 'DHCP' } else { $client.IP }
    }
    $history = [System.Collections.Generic.List[PSCustomObject]]::new()
    $history.Add($entry)
    Load-History | Select-Object -First 19 | ForEach-Object { $history.Add($_) }
    $tmp = "$Script:HistoryFile.tmp"
    try {
        ConvertTo-Json -InputObject @($history) -Depth 3 | Set-Content -Path $tmp -Encoding UTF8
        Move-Item -Path $tmp -Destination $Script:HistoryFile -Force
    } catch {
        Write-Log "Add-HistoryEntry: $_" 'ERROR'
    }
}

function Save-LastConfigToDisk {
    if (-not $Script:LastConfig) { return }
    try {
        $tmp = "$Script:LastConfigFile.tmp"
        ConvertTo-Json -InputObject $Script:LastConfig | Set-Content -Path $tmp -Encoding UTF8
        Move-Item -Path $tmp -Destination $Script:LastConfigFile -Force
    } catch {
        Write-Log "Save-LastConfigToDisk: $_" 'WARN'
    }
}

function Load-LastConfigFromDisk {
    if (-not (Test-Path $Script:LastConfigFile)) { return }
    try {
        $obj = Get-Content $Script:LastConfigFile -Raw | ConvertFrom-Json
        if ($obj -and $obj.NIC) { $Script:LastConfig = $obj }
    } catch {
        Write-Log "Load-LastConfigFromDisk: $_" 'WARN'
    }
}

function Clear-LastConfigFromDisk {
    $Script:LastConfig = $null
    try {
        if (Test-Path $Script:LastConfigFile) { Remove-Item $Script:LastConfigFile -Force }
    } catch {
        Write-Log "Clear-LastConfigFromDisk: $_" 'WARN'
    }
}

function Export-ClientsFile {
    $dlg          = [System.Windows.Forms.SaveFileDialog]::new()
    $dlg.Title    = 'Exporter les profils clients'
    $dlg.Filter   = 'Fichier JSON (*.json)|*.json|Tous les fichiers (*.*)|*.*'
    $dlg.FileName = "NetSwitchPro_clients_$(Get-Date -Format 'yyyyMMdd').json"
    if ($dlg.ShowDialog() -eq 'OK') {
        try {
            Copy-Item $Script:DataFile $dlg.FileName -Force
            Set-Status "Profils exportes : $($dlg.FileName)" '#107C10'
        } catch {
            Write-Log "Export-ClientsFile: $_" 'ERROR'
            Set-Status "Erreur export : $_" '#C50F1F'
        }
    }
}

function Import-ClientsFile {
    $dlg        = [System.Windows.Forms.OpenFileDialog]::new()
    $dlg.Title  = 'Importer des profils clients'
    $dlg.Filter = 'Fichier JSON (*.json)|*.json|Tous les fichiers (*.*)|*.*'
    if ($dlg.ShowDialog() -ne 'OK') { return }
    try {
        $imported = @(Get-Content $dlg.FileName -Raw | ConvertFrom-Json)
        $added = 0; $skipped = 0; $invalid = 0
        foreach ($c in $imported) {
            if ($Script:Clients | Where-Object { $_.ID -eq $c.ID }) { $skipped++; continue }
            # Un JSON edite a la main ou venu d'ailleurs peut contenir n'importe quoi :
            # on refuse ce qui ne s'appliquerait pas, plutot que de le decouvrir au clic.
            if (-not $c.Name -or -not (Test-IPFormat $c.IP) -or -not (Test-SubnetMask $c.Mask)) {
                $invalid++; continue
            }
            $d1  = if ($c.DNS1)  { $c.DNS1  } else { '' }
            $d2  = if ($c.DNS2)  { $c.DNS2  } else { '' }
            $grp = if ($c.Group) { $c.Group } else { $Script:Groups[0] }
            $v6  = if ($null -ne $c.DisableIPv6) { [bool]$c.DisableIPv6 } else { $true }
            if (-not $Script:Groups.Contains([string]$grp)) {
                $Script:Groups.Add([string]$grp); Export-Groups; Refresh-GroupCombo
            }
            $Script:Clients.Add((New-Client $c.ID $c.Name $c.NIC ([bool]$c.DHCP) `
                                 $c.IP $c.Mask $c.Gateway $d1 $d2 $c.Notes $grp $v6))
            $added++
        }
        Export-Clients $Script:Clients
        Refresh-List
        $msg = "$added client(s) importe(s)"
        if ($skipped -gt 0) { $msg += ", $skipped ignore(s) (ID deja existant)" }
        if ($invalid -gt 0) { $msg += ", $invalid rejete(s) (donnees invalides)" }
        Set-Status $msg '#107C10'
    } catch {
        Write-Log "Import-ClientsFile: $_" 'ERROR'
        Set-Status "Erreur import : $_" '#C50F1F'
    }
}

