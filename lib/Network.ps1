function Get-NICList {
    @(Get-NetAdapter | Sort-Object Name | Select-Object -ExpandProperty Name)
}

# Ecarte les adresses APIPA (169.254.x.x) : elles signalent une absence de bail,
# pas une configuration a sauvegarder ou a afficher.
function Get-PrimaryIPv4([string]$nicName) {
    $all = @(Get-NetIPAddress -InterfaceAlias $nicName -AddressFamily IPv4 -ErrorAction SilentlyContinue |
             Where-Object { $_.IPAddress -notlike '169.254.*' })
    if ($all.Count -eq 0) { return $null }
    $manual = $all | Where-Object { $_.PrefixOrigin -eq 'Manual' } | Select-Object -First 1
    if ($manual) { return $manual }
    return ($all | Select-Object -First 1)
}

function Test-NICIPv6Enabled([string]$nicName) {
    try {
        $b = Get-NetAdapterBinding -Name $nicName -ComponentID ms_tcpip6 -ErrorAction Stop
        return [bool]$b.Enabled
    } catch {
        Write-Log "Test-NICIPv6Enabled $nicName : $_" 'WARN'
        return $null
    }
}

function Test-NICIsDHCP([string]$nicName) {
    try {
        $i = Get-NetIPInterface -InterfaceAlias $nicName -AddressFamily IPv4 -ErrorAction Stop
        return ($i.Dhcp -eq 'Enabled')
    } catch {
        Write-Log "Test-NICIsDHCP $nicName : $_" 'WARN'
        return $null
    }
}

function Get-NICCurrentInfo([string]$nicName) {
    try {
        $addr = Get-PrimaryIPv4 $nicName
        if (-not $addr) {
            return @{ Text='Aucune adresse IPv4 (cable debranche ou bail DHCP absent)'; OK=$false }
        }
        $gw   = Get-NetRoute -InterfaceAlias $nicName -DestinationPrefix '0.0.0.0/0' `
                -ErrorAction SilentlyContinue | Select-Object -First 1
        $dns  = (Get-DnsClientServerAddress -InterfaceAlias $nicName `
                -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses
        $mode = if ((Test-NICIsDHCP $nicName) -eq $true) { 'DHCP' } else { 'Statique' }
        $txt  = "[$mode] IP : $($addr.IPAddress)/$($addr.PrefixLength)"
        if ($gw)  { $txt += '   GW : ' + $gw.NextHop }
        if ($dns) { $txt += '   DNS : ' + ($dns -join ', ') }
        return @{ Text=$txt; OK=$true }
    } catch {
        Write-Log "Get-NICCurrentInfo $nicName : $_" 'WARN'
        return @{ Text='Carte deconnectee ou introuvable'; OK=$false }
    }
}

# Releve l'etat complet d'une carte. IsDHCP et IPv6Enabled sont indispensables
# au rollback : sans eux, restaurer un bail DHCP le figeait en statique.
function Get-NICFullConfig([string]$nicName) {
    try {
        $addr = Get-PrimaryIPv4 $nicName
        $gw   = Get-NetRoute -InterfaceAlias $nicName -DestinationPrefix '0.0.0.0/0' `
                -ErrorAction SilentlyContinue | Select-Object -First 1
        $dns  = (Get-DnsClientServerAddress -InterfaceAlias $nicName `
                -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses
        return @{
            IP          = if ($addr) { $addr.IPAddress } else { '' }
            Mask        = if ($addr) { Convert-PrefixToMask $addr.PrefixLength } else { '' }
            Gateway     = if ($gw)  { $gw.NextHop } else { '' }
            DNS1        = if ($dns -and $dns.Count -gt 0) { $dns[0] } else { '' }
            DNS2        = if ($dns -and $dns.Count -gt 1) { $dns[1] } else { '' }
            IsDHCP      = Test-NICIsDHCP $nicName
            IPv6Enabled = Test-NICIPv6Enabled $nicName
        }
    } catch {
        Write-Log "Get-NICFullConfig $nicName : $_" 'WARN'
        return $null
    }
}

function Disable-NICIPv6([string]$nicName) {
    try {
        Disable-NetAdapterBinding -Name $nicName -ComponentID ms_tcpip6 -ErrorAction Stop
        Write-Log "IPv6 desactive sur $nicName"
    } catch {
        Write-Log "Disable-NICIPv6 $nicName : $_" 'WARN'
    }
}

function Enable-NICIPv6([string]$nicName) {
    try {
        Enable-NetAdapterBinding -Name $nicName -ComponentID ms_tcpip6 -ErrorAction Stop
        Write-Log "IPv6 reactive sur $nicName"
    } catch {
        Write-Log "Enable-NICIPv6 $nicName : $_" 'WARN'
    }
}

function Save-ConfigBackup([string]$nicName) {
    $cfg = Get-NICFullConfig $nicName
    if ($cfg) {
        $Script:LastConfig = [PSCustomObject]@{
            NIC         = $nicName
            IP          = $cfg.IP
            Mask        = $cfg.Mask
            Gateway     = $cfg.Gateway
            DNS1        = $cfg.DNS1
            DNS2        = $cfg.DNS2
            IsDHCP      = $cfg.IsDHCP
            IPv6Enabled = $cfg.IPv6Enabled
            SavedAt     = (Get-Date).ToString('o')
        }
        Save-LastConfigToDisk
    }
}

# Bascule une carte en DHCP. Utilise par le bouton de la sidebar et par le rollback,
# d'ou -Backup : le rollback ne doit pas ecraser sa propre sauvegarde.
function Set-DhcpOnNic {
    param([string]$NicName, [bool]$Backup = $true, [bool]$KillIPv6 = $false)
    if (-not $NicName) { return $false }
    if ($Backup) { Save-ConfigBackup $NicName }
    $ok = $false
    try {
        Set-NetIPInterface -InterfaceAlias $NicName -Dhcp Enabled -ErrorAction Stop
        Set-DnsClientServerAddress -InterfaceAlias $NicName -ResetServerAddresses -ErrorAction Stop
        $ok = $true
    } catch {
        Write-Log "Set-DhcpOnNic cmdlets: $_" 'WARN'
        try {
            netsh interface ip set address name="$NicName" source=dhcp | Out-Null
            netsh interface ip set dns     name="$NicName" source=dhcp | Out-Null
            $ok = $true
        } catch {
            Write-Log "Set-DhcpOnNic netsh: $_" 'ERROR'
        }
    }
    if ($ok -and $KillIPv6) { Disable-NICIPv6 $NicName }
    return $ok
}

function Invoke-Rollback {
    if (-not $Script:LastConfig) { return }
    $r  = $Script:LastConfig
    $ok = $false

    # Une carte sauvegardee en DHCP doit repartir en DHCP, et non en statique
    # sur l'adresse que le bail lui avait attribuee.
    if ($r.IsDHCP -eq $true) {
        $ok = Set-DhcpOnNic -NicName $r.NIC -Backup $false
    } elseif ($r.IP) {
        $fake = New-Client '' 'rollback' $r.NIC $false $r.IP $r.Mask $r.Gateway $r.DNS1 $r.DNS2 '' 'General' $false
        $ok   = Invoke-ApplyProfile $fake
    } else {
        # Ni DHCP connu ni IP relevee : DHCP est le repli le moins destructeur.
        $ok = Set-DhcpOnNic -NicName $r.NIC -Backup $false
    }

    # Restaure l'etat IPv6 d'origine, y compris quand l'apply l'avait desactive.
    if ($ok -and $null -ne $r.IPv6Enabled) {
        if ($r.IPv6Enabled) { Enable-NICIPv6 $r.NIC } else { Disable-NICIPv6 $r.NIC }
    }

    if ($ok) {
        Clear-LastConfigFromDisk
        $Script:RollbackLabel.Visibility = 'Collapsed'
        Set-Status "Config restauree sur $($r.NIC)." '#00FF41'
        Update-NicInfoBar ($Script:CmbNIC.SelectedItem)
    } else {
        Set-Status "Echec rollback sur $($r.NIC)." '#FF3333'
    }
}

# Applique un profil IP dans un runspace isole avec timeout 10s.
# IPv6 n'est touche que si le profil le demande explicitement.
function Invoke-ApplyProfile([PSCustomObject]$c) {
    try {
        $prefix = Convert-MaskToPrefix $c.Mask
        if ($null -eq $prefix) {
            Write-Log "Invoke-ApplyProfile: masque invalide '$($c.Mask)' pour '$($c.Name)'" 'ERROR'
            return $false
        }
        $killIPv6 = $true
        if ($c.PSObject.Properties.Name -contains 'DisableIPv6') { $killIPv6 = [bool]$c.DisableIPv6 }

        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $rs.Open()
        $rs.SessionStateProxy.SetVariable('nicName',  $c.NIC)
        $rs.SessionStateProxy.SetVariable('ipAddr',   $c.IP)
        $rs.SessionStateProxy.SetVariable('prefix',   $prefix)
        $rs.SessionStateProxy.SetVariable('gateway',  $c.Gateway)
        $rs.SessionStateProxy.SetVariable('dns1',     $c.DNS1)
        $rs.SessionStateProxy.SetVariable('dns2',     $c.DNS2)
        $rs.SessionStateProxy.SetVariable('killIPv6', $killIPv6)

        $ps = [PowerShell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript({
            try {
                Remove-NetIPAddress  -InterfaceAlias $nicName -AddressFamily IPv4 `
                    -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
                Remove-NetRoute      -InterfaceAlias $nicName -DestinationPrefix '0.0.0.0/0' `
                    -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
                Set-NetIPInterface   -InterfaceAlias $nicName -Dhcp Disabled -ErrorAction Stop
                if ($gateway) {
                    New-NetIPAddress -InterfaceAlias $nicName -IPAddress $ipAddr `
                        -PrefixLength $prefix -DefaultGateway $gateway -ErrorAction Stop | Out-Null
                } else {
                    New-NetIPAddress -InterfaceAlias $nicName -IPAddress $ipAddr `
                        -PrefixLength $prefix -ErrorAction Stop | Out-Null
                }
                if ($dns1) {
                    $dns = @($dns1); if ($dns2) { $dns += $dns2 }
                    Set-DnsClientServerAddress -InterfaceAlias $nicName `
                        -ServerAddresses $dns -ErrorAction Stop
                } else {
                    Set-DnsClientServerAddress -InterfaceAlias $nicName `
                        -ResetServerAddresses -ErrorAction Stop
                }
                if ($killIPv6) {
                    Disable-NetAdapterBinding -Name $nicName -ComponentID ms_tcpip6 `
                        -ErrorAction SilentlyContinue | Out-Null
                }
                return $true
            } catch {
                return $false
            }
        })

        $handle    = $ps.BeginInvoke()
        $completed = $handle.AsyncWaitHandle.WaitOne(10000)

        if (-not $completed) {
            Write-Log "Invoke-ApplyProfile: timeout 10s sur $($c.NIC)" 'ERROR'
            try { $ps.Stop() } catch {}
            try { $ps.Dispose() } catch {}
            try { $rs.Dispose() } catch {}
            return $false
        }

        try {
            $result = $ps.EndInvoke($handle) | Select-Object -Last 1
            return [bool]$result
        } catch {
            Write-Log "Invoke-ApplyProfile EndInvoke: $_" 'ERROR'
            return $false
        } finally {
            try { $ps.Dispose() } catch {}
            try { $rs.Dispose() } catch {}
        }
    } catch {
        Write-Log "Invoke-ApplyProfile: $_" 'ERROR'
        return $false
    }
}
