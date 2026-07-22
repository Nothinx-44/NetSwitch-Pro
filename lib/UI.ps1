function Set-Status([string]$msg, [string]$color = '#3A7A3A') {
    $Script:StatusLabel.Text       = $msg
    $Script:StatusLabel.Foreground = New-Brush $color
}

function Show-EmptyState {
    $Script:EmptyState.Visibility = 'Visible'
    $Script:FormPanel.Visibility  = 'Collapsed'
}

function Show-Form {
    $Script:EmptyState.Visibility = 'Collapsed'
    $Script:FormPanel.Visibility  = 'Visible'
}

function Update-ClientCount {
    $n = $Script:Clients.Count
    $g = $Script:Groups.Count
    $Script:ClientCount.Text = switch ($n) {
        0       { "Aucun client | $g groupe$(if($g -gt 1){'s'})" }
        1       { "1 client | $g groupe$(if($g -gt 1){'s'})" }
        default { "$n clients | $g groupe$(if($g -gt 1){'s'})" }
    }
}

function Update-LastApplied {
    $history = Load-History
    if ($history -and $history.Count -gt 0) {
        $last = $history[0]
        try {
            $dt  = [datetime]::Parse($last.Timestamp)
            $Script:LastAppliedLabel.Text = "Dernier : $($last.ClientName) - $($dt.ToString('dd/MM HH:mm'))"
        } catch {
            $Script:LastAppliedLabel.Text = "Dernier : $($last.ClientName)"
        }
    } else {
        $Script:LastAppliedLabel.Text = ''
    }
}

function Refresh-List([string]$filter = '') { Rebuild-ClientPanel $filter }

# Le filigrane de recherche est un etat, pas un contenu : le comparer au texte
# saisi (et pire, le retirer via -replace, donc via une regex ou '.' matche tout)
# cassait le filtre des qu'un nom de client y ressemblait.
function Get-SearchFilter {
    if ($Script:SearchIsPlaceholder) { return '' }
    return $Script:SearchBox.Text
}

function Set-SearchPlaceholder {
    $Script:SearchIsPlaceholder  = $true
    $Script:SearchBox.Text       = $Script:SearchPlaceholder
    $Script:SearchBox.Foreground = New-Brush '#2A5A2A'
}

function Clear-SearchPlaceholder {
    $Script:SearchIsPlaceholder  = $false
    $Script:SearchBox.Text       = ''
    $Script:SearchBox.Foreground = New-Brush '#C8FFC8'
}

function Update-ClientFilter([string]$filter) {
    $Script:Refreshing = $true
    $isFiltering = $filter -and $filter.Trim()
    $children = $Script:ClientPanel.Children
    $i = 0
    while ($i -lt $children.Count) {
        $header    = $children[$i]
        $container = if ($i+1 -lt $children.Count) { $children[$i+1] } else { $null }
        if ($header -is [System.Windows.Controls.Border] -and
            $container -is [System.Windows.Controls.StackPanel]) {
            $groupName   = [string]$header.Tag
            $visibleRows = 0
            foreach ($row in $container.Children) {
                if ($row -is [System.Windows.Controls.Border]) {
                    if ($isFiltering) {
                        $cid    = [string]$row.Tag
                        $client = $Script:Clients | Where-Object { $_.ID -eq $cid } | Select-Object -First 1
                        $show   = $client -and $client.Name -like "*$filter*"
                        $row.Visibility = if ($show) { 'Visible' } else { 'Collapsed' }
                        if ($show) { $visibleRows++ }
                    } else {
                        $row.Visibility = 'Visible'
                        $visibleRows++
                    }
                }
            }
            if ($isFiltering -and $visibleRows -eq 0) {
                $header.Visibility    = 'Collapsed'
                $container.Visibility = 'Collapsed'
            } else {
                $header.Visibility    = 'Visible'
                $container.Visibility = if (-not $Script:CollapsedGroups.Contains($groupName)) { 'Visible' } else { 'Collapsed' }
            }
            $i += 2
        } else { $i++ }
    }
    $Script:Refreshing = $false
}

function Rebuild-ClientPanel([string]$filter = '') {
    $Script:Refreshing = $true
    $Script:ClientPanel.Children.Clear()
    $groupsSnapshot  = $Script:Groups.ToArray()
    $clientsSnapshot = $Script:Clients.ToArray()
    foreach ($groupName in $groupsSnapshot) {
        if (-not $groupName) { continue }
        $groupClients = @($clientsSnapshot |
            Where-Object { $_.Group -eq $groupName } |
            Where-Object { if ($filter) { $_.Name -like "*$filter*" } else { $true } } |
            Sort-Object Name)
        if ($filter -and $groupClients.Count -eq 0) { continue }
        $isExpanded = -not $Script:CollapsedGroups.Contains($groupName)
        [void]$Script:ClientPanel.Children.Add((New-GroupHeader -Name $groupName -Count $groupClients.Count -Expanded $isExpanded))
        $cp = [System.Windows.Controls.StackPanel]::new()
        $cp.Visibility = if ($isExpanded) { 'Visible' } else { 'Collapsed' }
        $cp.Tag = "grp_$groupName"
        foreach ($c in $groupClients) { [void]$cp.Children.Add((New-ClientRow -Client $c)) }
        [void]$Script:ClientPanel.Children.Add($cp)
    }
    Update-ClientCount
    if ($Script:TrayIcon) { Update-TrayMenu }
    $Script:Refreshing = $false
}

function New-GroupHeader {
    param([string]$Name, [int]$Count, [bool]$Expanded)
    $border = [System.Windows.Controls.Border]::new()
    $border.Margin          = [System.Windows.Thickness]::new(6,4,6,0)
    $border.Padding         = [System.Windows.Thickness]::new(8,5,8,5)
    $border.Background      = New-Brush '#0A1A0A'
    $border.BorderBrush     = New-Brush '#1A4A1A'
    $border.BorderThickness = [System.Windows.Thickness]::new(1)
    $border.CornerRadius    = [System.Windows.CornerRadius]::new(3)
    $border.Cursor          = [System.Windows.Input.Cursors]::Hand
    $border.Tag             = $Name
    $dp = [System.Windows.Controls.DockPanel]::new()
    $dp.LastChildFill = $true
    $rp = [System.Windows.Controls.StackPanel]::new()
    $rp.Orientation = 'Horizontal'
    [System.Windows.Controls.DockPanel]::SetDock($rp, 'Right')
    $capturedName = $Name
    $btnR = [System.Windows.Controls.Button]::new()
    $btnR.Content = [char]0x270E; $btnR.Foreground = New-Brush '#5A9A5A'
    $btnR.Background = [System.Windows.Media.Brushes]::Transparent
    $btnR.BorderThickness = [System.Windows.Thickness]::new(0)
    $btnR.Cursor = [System.Windows.Input.Cursors]::Hand
    $btnR.Padding = [System.Windows.Thickness]::new(5,0,5,0); $btnR.FontSize = 13
    $btnR.ToolTip = "Renommer le groupe"
    $btnR.Add_Click(({ param($s,$e); $e.Handled=$true; Rename-Group $capturedName }).GetNewClosure())
    [void]$rp.Children.Add($btnR)
    $btnD = [System.Windows.Controls.Button]::new()
    $btnD.Content = [char]0x2715; $btnD.Foreground = New-Brush '#AA3333'
    $btnD.Background = [System.Windows.Media.Brushes]::Transparent
    $btnD.BorderThickness = [System.Windows.Thickness]::new(0)
    $btnD.Cursor = [System.Windows.Input.Cursors]::Hand
    $btnD.Padding = [System.Windows.Thickness]::new(5,0,3,0); $btnD.FontSize = 13
    $btnD.ToolTip = "Supprimer le groupe"
    $btnD.Add_Click(({ param($s,$e); $e.Handled=$true; Delete-Group $capturedName }).GetNewClosure())
    [void]$rp.Children.Add($btnD)
    [void]$dp.Children.Add($rp)
    $lp = [System.Windows.Controls.StackPanel]::new()
    $lp.Orientation = 'Horizontal'; $lp.VerticalAlignment = 'Center'
    $arTB = [System.Windows.Controls.TextBlock]::new()
    $arTB.Text = if ($Expanded) { ([char]0x25BC + ' ') } else { ([char]0x25B6 + ' ') }
    $arTB.Foreground = New-Brush '#00FF41'; $arTB.FontSize = 9; $arTB.VerticalAlignment = 'Center'
    [void]$lp.Children.Add($arTB)
    $nTB = [System.Windows.Controls.TextBlock]::new()
    $nTB.Text = $Name.ToUpper()
    $nTB.Foreground = New-Brush '#00FF41'; $nTB.FontWeight = 'SemiBold'
    $nTB.FontFamily = [System.Windows.Media.FontFamily]::new('Consolas')
    $nTB.FontSize = 11; $nTB.VerticalAlignment = 'Center'
    [void]$lp.Children.Add($nTB)
    $cTB = [System.Windows.Controls.TextBlock]::new()
    $cTB.Text = "  ($Count)"; $cTB.Foreground = New-Brush '#3A7A3A'
    $cTB.FontSize = 10; $cTB.VerticalAlignment = 'Center'
    [void]$lp.Children.Add($cTB)
    [void]$dp.Children.Add($lp)
    $border.Child = $dp
    $capturedToggle = $Name
    $lp.Cursor = [System.Windows.Input.Cursors]::Hand
    $lp.Add_MouseLeftButtonUp(({
        param($s,$e); $e.Handled = $true; Toggle-Group $capturedToggle
    }).GetNewClosure())
    return $border
}

function New-ClientRow {
    param([PSCustomObject]$Client)
    $isSelected = ($Script:SelectedClientID -eq $Client.ID)
    $border = [System.Windows.Controls.Border]::new()
    $border.Margin = [System.Windows.Thickness]::new(6,1,6,0)
    $border.Padding = [System.Windows.Thickness]::new(8,6,8,6)
    $border.CornerRadius = [System.Windows.CornerRadius]::new(3)
    $border.Background = if ($isSelected) { New-Brush '#1A3A1A' } else { [System.Windows.Media.Brushes]::Transparent }
    $border.Cursor = [System.Windows.Input.Cursors]::Hand
    $border.Tag = $Client.ID
    $border.Add_MouseEnter({ if ($this.Tag -ne $Script:SelectedClientID) { $this.Background = New-Brush '#0F1F0F' } })
    $border.Add_MouseLeave({ if ($this.Tag -ne $Script:SelectedClientID) { $this.Background = [System.Windows.Media.Brushes]::Transparent } })
    $grid = [System.Windows.Controls.Grid]::new()
    $c1 = [System.Windows.Controls.ColumnDefinition]::new(); $c1.Width = [System.Windows.GridLength]::new(38)
    $c2 = [System.Windows.Controls.ColumnDefinition]::new(); $c2.Width = [System.Windows.GridLength]::new(1, [System.Windows.GridUnitType]::Star)
    [void]$grid.ColumnDefinitions.Add($c1); [void]$grid.ColumnDefinitions.Add($c2)
    $avBorder = [System.Windows.Controls.Border]::new()
    $avBorder.Width = 34; $avBorder.Height = 34
    $avBorder.CornerRadius = [System.Windows.CornerRadius]::new(17)
    $avBorder.Background = New-Brush $Client.AvatarColor
    [System.Windows.Controls.Grid]::SetColumn($avBorder, 0)
    $initTB = [System.Windows.Controls.TextBlock]::new()
    $initTB.Text = $Client.Initial; $initTB.Foreground = [System.Windows.Media.Brushes]::Black
    $initTB.FontWeight = 'Bold'; $initTB.FontSize = 14
    $initTB.HorizontalAlignment = 'Center'; $initTB.VerticalAlignment = 'Center'
    $avBorder.Child = $initTB
    [void]$grid.Children.Add($avBorder)
    $infoSP = [System.Windows.Controls.StackPanel]::new()
    $infoSP.Margin = [System.Windows.Thickness]::new(10,0,0,0); $infoSP.VerticalAlignment = 'Center'
    [System.Windows.Controls.Grid]::SetColumn($infoSP, 1)
    $nTB = [System.Windows.Controls.TextBlock]::new()
    $nTB.Text = $Client.Name; $nTB.Foreground = New-Brush '#C8FFC8'
    $nTB.FontWeight = 'SemiBold'; $nTB.FontSize = 13; $nTB.TextTrimming = 'CharacterEllipsis'
    [void]$infoSP.Children.Add($nTB)
    $ipTB = [System.Windows.Controls.TextBlock]::new()
    $ipTB.Text = $Client.IPSummary; $ipTB.Foreground = New-Brush '#5A9A5A'
    $ipTB.FontSize = 11; $ipTB.Margin = [System.Windows.Thickness]::new(0,2,0,0)
    [void]$infoSP.Children.Add($ipTB)
    [void]$grid.Children.Add($infoSP)
    $border.Child = $grid
    $capturedClient = $Client
    $capturedBorder = $border
    $border.Add_MouseLeftButtonUp(({
        param($s,$e)
        try {
            foreach ($child in $Script:ClientPanel.Children) {
                if ($child -is [System.Windows.Controls.StackPanel]) {
                    foreach ($row in $child.Children) {
                        if ($row -is [System.Windows.Controls.Border] -and
                            $null -ne $row.Tag -and $row.Tag -ne $capturedClient.ID) {
                            $row.Background = [System.Windows.Media.Brushes]::Transparent
                        }
                    }
                }
            }
            $Script:SelectedClientID = $capturedClient.ID
            $capturedBorder.Background = New-Brush '#1A3A1A'
            Load-IntoForm $capturedClient
            Show-Form
            Set-Status "Client : $($capturedClient.Name)  |  Double-clic pour appliquer directement"
        } catch {
            Write-Log "ClientRow click: $($_.Exception.Message)" 'ERROR'
            Set-Status "ERREUR selection: $($_.Exception.Message)" '#FF3333'
        }
    }).GetNewClosure())
    $border.Add_PreviewMouseLeftButtonDown(({
        param($s,$e)
        try {
            if ($e.ClickCount -ge 2) {
                $e.Handled = $true
                $Script:SelectedClientID = $capturedClient.ID
                Set-Status "Application directe : $($capturedClient.Name) sur $($capturedClient.NIC)..." '#0078D4'
                Save-ConfigBackup $capturedClient.NIC
                $ok = Invoke-ApplyProfile $capturedClient
                if ($ok) {
                    Add-HistoryEntry $capturedClient
                    Update-LastApplied
                    $Script:RollbackLabel.Visibility = 'Visible'
                    Set-Status "'$($capturedClient.Name)' applique sur $($capturedClient.NIC)." '#00FF41'
                    Update-NicInfoBar $capturedClient.NIC
                } else {
                    Set-Status "Echec de l'application de '$($capturedClient.Name)'." '#FF3333'
                }
            }
        } catch {
            Write-Log "ClientRow dbl-clic: $($_.Exception.Message)" 'ERROR'
            Set-Status "ERREUR dbl-clic: $($_.Exception.Message)" '#FF3333'
        }
    }).GetNewClosure())
    return $border
}

function Toggle-Group([string]$name) {
    if ($Script:CollapsedGroups.Contains($name)) { [void]$Script:CollapsedGroups.Remove($name) }
    else { [void]$Script:CollapsedGroups.Add($name) }
    Rebuild-ClientPanel (Get-SearchFilter)
}

function Add-Group {
    $name = Show-InputDialog "Nom du nouveau groupe :" "Nouveau groupe"
    if (-not $name) { return }
    if ($Script:Groups -contains $name) { Set-Status "Le groupe '$name' existe deja." '#FFCC00'; return }
    $Script:Groups.Add($name)
    Export-Groups
    Refresh-GroupCombo
    Rebuild-ClientPanel
    Set-Status "Groupe '$name' cree." '#00FF41'
}

function Rename-Group([string]$oldName) {
    $newName = Show-InputDialog "Nouveau nom du groupe :" "Renommer groupe" $oldName
    if (-not $newName -or $newName -eq $oldName) { return }
    if ($Script:Groups -contains $newName) { Set-Status "Le groupe '$newName' existe deja." '#FFCC00'; return }
    $idx = $Script:Groups.IndexOf($oldName)
    $Script:Groups[$idx] = $newName
    for ($i = 0; $i -lt $Script:Clients.Count; $i++) {
        if ($Script:Clients[$i].Group -eq $oldName) {
            $c = $Script:Clients[$i]
            $Script:Clients[$i] = New-Client $c.ID $c.Name $c.NIC $c.DHCP $c.IP $c.Mask $c.Gateway $c.DNS1 $c.DNS2 $c.Notes $newName
        }
    }
    Export-Groups; Export-Clients $Script:Clients
    Refresh-GroupCombo; Rebuild-ClientPanel
    Set-Status "Groupe renomme : '$oldName' -> '$newName'." '#00FF41'
}

function Delete-Group([string]$name) {
    if ($Script:Groups.Count -le 1) {
        [System.Windows.MessageBox]::Show("Impossible de supprimer le seul groupe.", "Erreur", "OK", "Warning") | Out-Null
        return
    }
    $inGroup     = @($Script:Clients | Where-Object { $_.Group -eq $name })
    $targetGroup = $Script:Groups | Where-Object { $_ -ne $name } | Select-Object -First 1
    $msg = "Supprimer le groupe '$name' ?"
    if ($inGroup.Count -gt 0) { $msg += "`n$($inGroup.Count) client(s) seront deplaces vers '$targetGroup'." }
    $res = [System.Windows.MessageBox]::Show($msg, "Confirmer",
        [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning)
    if ($res -ne 'Yes') { return }
    for ($i = 0; $i -lt $Script:Clients.Count; $i++) {
        if ($Script:Clients[$i].Group -eq $name) {
            $c = $Script:Clients[$i]
            $Script:Clients[$i] = New-Client $c.ID $c.Name $c.NIC $c.DHCP $c.IP $c.Mask $c.Gateway $c.DNS1 $c.DNS2 $c.Notes $targetGroup
        }
    }
    if ($inGroup.Count -gt 0) { Export-Clients $Script:Clients }
    [void]$Script:Groups.Remove($name)
    Export-Groups
    [void]$Script:CollapsedGroups.Remove($name)
    Refresh-GroupCombo; Rebuild-ClientPanel
    Set-Status "Groupe '$name' supprime." '#00FF41'
}

function Update-NicInfoBar([string]$nicName) {
    if (-not $nicName) { $Script:NicInfoBar.Visibility = 'Collapsed'; return }
    $info = Get-NICCurrentInfo $nicName
    $Script:NicInfoBar.Text       = $info.Text
    $Script:NicInfoBar.Foreground = if ($info.OK) { New-Brush '#107C10' } else { New-Brush '#C50F1F' }
    $Script:NicInfoBar.Visibility = 'Visible'
}

function Clear-Form {
    $Script:TxtName.Text    = ''
    $Script:TxtIP.Text      = ''
    $Script:TxtMask.Text    = ''
    $Script:TxtGateway.Text = ''
    $Script:TxtDNS1.Text    = ''
    $Script:TxtDNS2.Text    = ''
    $Script:TxtNotes.Text   = ''
    $Script:ChkDisableIPv6.IsChecked = $true
    $Script:BtnDelete.Visibility    = 'Collapsed'
    $Script:BtnDuplicate.Visibility = 'Collapsed'
    $Script:NicInfoBar.Visibility   = 'Collapsed'
    if ($Script:CmbGroup.Items.Count -gt 0) { $Script:CmbGroup.SelectedIndex = 0 }
    $Script:FormTitle.Text = 'Nouveau client'
    $Script:CurrentID = $null
    $Script:EditMode  = 'new'
}

function Load-IntoForm([PSCustomObject]$c) {
    $Script:TxtName.Text    = $c.Name
    $Script:TxtIP.Text      = $c.IP
    $Script:TxtMask.Text    = $c.Mask
    $Script:TxtGateway.Text = $c.Gateway
    $Script:TxtDNS1.Text    = $c.DNS1
    $Script:TxtDNS2.Text    = $c.DNS2
    $Script:TxtNotes.Text   = $c.Notes
    $Script:ChkDisableIPv6.IsChecked =
        if ($c.PSObject.Properties.Name -contains 'DisableIPv6') { [bool]$c.DisableIPv6 } else { $true }
    $available = Get-NICList
    if ($c.NIC -and ($available -notcontains $c.NIC)) {
        if (-not $Script:CmbNIC.Items.Contains($c.NIC)) { [void]$Script:CmbNIC.Items.Add($c.NIC) }
        Set-Status "La carte '$($c.NIC)' n'est pas disponible sur cet appareil." '#CA5010'
    }
    $Script:CmbNIC.SelectedItem     = $c.NIC
    $Script:CmbGroup.SelectedItem   = $c.Group
    $Script:BtnDelete.Visibility    = 'Visible'
    $Script:BtnDuplicate.Visibility = 'Visible'
    $Script:FormTitle.Text          = $c.Name
    $Script:CurrentID               = $c.ID
    $Script:EditMode                = 'edit'
    Update-NicInfoBar $c.NIC
}

function Build-FormClient {
    $name  = $Script:TxtName.Text.Trim()
    $nic   = $Script:CmbNIC.SelectedItem
    $dhcp  = $false
    $ip    = $Script:TxtIP.Text.Trim()
    $mask  = $Script:TxtMask.Text.Trim()
    $gw    = $Script:TxtGateway.Text.Trim()
    $dns1  = $Script:TxtDNS1.Text.Trim()
    $dns2  = $Script:TxtDNS2.Text.Trim()
    $notes = $Script:TxtNotes.Text.Trim()
    if (-not $name) { Set-Status 'Le nom du client est requis.'           '#CA5010'; return $null }
    if (-not $nic)  { Set-Status 'Selectionnez une carte reseau.'         '#CA5010'; return $null }
    if ($Script:Clients | Where-Object { $_.Name -eq $name -and $_.ID -ne $Script:CurrentID }) {
        Set-Status "Un client nomme '$name' existe deja."                 '#CA5010'; return $null
    }
    if (-not (Test-IPFormat $ip))     { Set-Status 'Adresse IP invalide.' '#CA5010'; return $null }
    if (-not (Test-SubnetMask $mask)) {
        Set-Status "Masque invalide : les bits a 1 doivent etre contigus (ex. 255.255.255.0)." '#CA5010'
        return $null
    }
    if (-not (Test-AssignableHost $ip $mask)) {
        Set-Status "$ip est l'adresse reseau ou le broadcast de ce sous-reseau." '#CA5010'
        return $null
    }
    # La passerelle est facultative (reseau isole), mais si elle est fournie
    # elle doit etre joignable : hors sous-reseau, la config s'applique et ne route rien.
    if ($gw) {
        if (-not (Test-IPFormat $gw)) { Set-Status 'Passerelle invalide.' '#CA5010'; return $null }
        if (-not (Test-SameSubnet $ip $gw $mask)) {
            Set-Status "Passerelle $gw hors du sous-reseau de $ip/$mask." '#CA5010'
            return $null
        }
        if ($gw -eq $ip) { Set-Status "La passerelle ne peut pas etre l'adresse de la carte." '#CA5010'; return $null }
    }
    if ($dns1 -and -not (Test-IPFormat $dns1)) { Set-Status 'DNS primaire invalide.'   '#CA5010'; return $null }
    if ($dns2 -and -not (Test-IPFormat $dns2)) { Set-Status 'DNS secondaire invalide.' '#CA5010'; return $null }
    $group = if ($Script:CmbGroup.SelectedItem) { [string]$Script:CmbGroup.SelectedItem } else { $Script:Groups[0] }
    $v6    = [bool]$Script:ChkDisableIPv6.IsChecked
    New-Client $Script:CurrentID $name $nic $dhcp $ip $mask $gw $dns1 $dns2 $notes $group $v6
}

function Save-AndRefresh([PSCustomObject]$c) {
    if ($Script:EditMode -eq 'edit') {
        for ($i = 0; $i -lt $Script:Clients.Count; $i++) {
            if ($Script:Clients[$i].ID -eq $c.ID) { $Script:Clients[$i] = $c; break }
        }
    } else {
        $Script:Clients.Add($c)
    }
    Export-Clients $Script:Clients
    $Script:SelectedClientID = $c.ID
    Refresh-List (Get-SearchFilter)
    Load-IntoForm $c
}

function Refresh-GroupCombo {
    $cur = $Script:CmbGroup.SelectedItem
    $Script:CmbGroup.Items.Clear()
    foreach ($g in $Script:Groups) { [void]$Script:CmbGroup.Items.Add($g) }
    if ($cur -and $Script:CmbGroup.Items.Contains($cur)) { $Script:CmbGroup.SelectedItem = $cur }
    elseif ($Script:CmbGroup.Items.Count -gt 0) { $Script:CmbGroup.SelectedIndex = 0 }
}


