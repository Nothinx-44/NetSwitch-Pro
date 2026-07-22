function New-AppIcon {
    $bmp = [System.Drawing.Bitmap]::new(32, 32)
    $g   = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $blue = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(0, 120, 212))
    $g.FillEllipse($blue, 1, 1, 30, 30)
    $font = [System.Drawing.Font]::new('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    $sf   = [System.Drawing.StringFormat]::new()
    $sf.Alignment     = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString('IP', $font, [System.Drawing.Brushes]::White,
        [System.Drawing.RectangleF]::new(0, 0, 32, 32), $sf)
    $g.Dispose(); $font.Dispose(); $blue.Dispose(); $sf.Dispose()
    $hicon = $bmp.GetHicon()
    $bmp.Dispose()
    [System.Drawing.Icon]::FromHandle($hicon)
}

function Initialize-TrayIcon {
    $Script:TrayIcon         = [System.Windows.Forms.NotifyIcon]::new()
    $Script:TrayIcon.Icon    = New-AppIcon
    $Script:TrayIcon.Text    = "NetSwitch Pro v$($Script:Ver)"
    $Script:TrayIcon.Visible = $true

    $Script:TrayIcon.Add_DoubleClick({
        $Script:MainWindow.Show()
        $Script:MainWindow.WindowState = 'Normal'
        $Script:MainWindow.Activate()
    })

    Update-TrayMenu
}

function Update-TrayMenu {
    $menu = [System.Windows.Forms.ContextMenuStrip]::new()

    $header         = $menu.Items.Add("NetSwitch Pro v$($Script:Ver)")
    $header.Enabled = $false
    $header.Font    = [System.Drawing.Font]::new('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    [void]$menu.Items.Add([System.Windows.Forms.ToolStripSeparator]::new())

    $sorted = @($Script:Clients | Sort-Object Name)
    if ($sorted.Count -eq 0) {
        $none         = $menu.Items.Add('Aucun client configure')
        $none.Enabled = $false
    } else {
        foreach ($c in $sorted) {
            $label          = if ($c.DHCP) { "$($c.Name)  [DHCP]" } else { "$($c.Name)  [$($c.IP)]" }
            $item           = $menu.Items.Add($label)
            $capturedClient = $c
            # GetNewClosure() est obligatoire : sans lui les handlers partagent
            # la variable de boucle et toutes les entrees appliquent le dernier profil.
            $item.Add_Click(({
                Save-ConfigBackup $capturedClient.NIC
                $ok = Invoke-ApplyProfile $capturedClient
                $tipText = if ($ok) { "Profil '$($capturedClient.Name)' applique sur $($capturedClient.NIC)." }
                           else     { "Echec de l'application de '$($capturedClient.Name)'." }
                $tipIcon = if ($ok) { [System.Windows.Forms.ToolTipIcon]::Info }
                           else     { [System.Windows.Forms.ToolTipIcon]::Error }
                if ($ok) { Add-HistoryEntry $capturedClient }
                $Script:TrayIcon.ShowBalloonTip(3000, 'NetSwitch Pro', $tipText, $tipIcon)
                if ($Script:MainWindow -and $Script:MainWindow.IsVisible) {
                    if ($ok) {
                        Set-Status "Tray : '$($capturedClient.Name)' applique sur $($capturedClient.NIC)." '#107C10'
                        Update-LastApplied
                        $Script:RollbackLabel.Visibility = 'Visible'
                        $selNic = $Script:CmbNIC.SelectedItem
                        if ($selNic -eq $capturedClient.NIC) { Update-NicInfoBar $capturedClient.NIC }
                    } else {
                        Set-Status "Tray : echec sur $($capturedClient.NIC)." '#C50F1F'
                    }
                }
            }).GetNewClosure())
        }
    }

    [void]$menu.Items.Add([System.Windows.Forms.ToolStripSeparator]::new())

    $openItem      = $menu.Items.Add('Ouvrir NetSwitch Pro')
    $openItem.Font = [System.Drawing.Font]::new('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    $openItem.Add_Click({
        $Script:MainWindow.Show()
        $Script:MainWindow.WindowState = 'Normal'
        $Script:MainWindow.Activate()
    })

    $quitItem = $menu.Items.Add('Quitter')
    $quitItem.Add_Click({
        $Script:ReallyClosing = $true
        $Script:TrayIcon.Visible = $false
        $Script:TrayIcon.Dispose()
        $Script:MainWindow.Close()
    })

    $Script:TrayIcon.ContextMenuStrip = $menu
}

