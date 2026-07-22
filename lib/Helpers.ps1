function Get-AvatarColor([string]$n) {
    if (-not $n) { return '#888888' }
    $Script:Palette[[Math]::Abs($n.GetHashCode()) % $Script:Palette.Count]
}

function New-Brush([string]$hex) {
    $col = [System.Windows.Media.ColorConverter]::ConvertFromString($hex)
    [System.Windows.Media.SolidColorBrush]::new($col)
}

function New-Client {
    param([string]$ID,[string]$Name,[string]$NIC,[bool]$DHCP,
          [string]$IP,[string]$Mask,[string]$Gateway,
          [string]$DNS1,[string]$DNS2,[string]$Notes,[string]$Group,
          [bool]$DisableIPv6 = $true)
    $col  = Get-AvatarColor $Name
    $init = if ($Name -and $Name.Length) { $Name.Substring(0,1).ToUpper() } else { '?' }
    $sum  = if ($IP) { $IP } else { '--' }
    [PSCustomObject]@{
        ID=if($ID){$ID}else{[Guid]::NewGuid().ToString()}
        Name=$Name; NIC=$NIC; DHCP=$DHCP
        IP=$IP; Mask=$Mask; Gateway=$Gateway
        DNS1=$DNS1; DNS2=$DNS2; Notes=$Notes
        Group=$Group; DisableIPv6=$DisableIPv6
        AvatarColor=$col; Initial=$init; IPSummary=$sum
    }
}

function Test-IPFormat([string]$ip) {
    if ($ip -notmatch '^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$') { return $false }
    foreach ($o in $ip.Split('.')) { if ([int]$o -gt 255) { return $false } }
    return $true
}

# Un masque valide est une suite contigue de bits a 1 suivie de bits a 0.
# 255.0.255.0 a beau etre 4 octets valides, ce n'est pas un masque.
function Test-SubnetMask([string]$mask) {
    if (-not (Test-IPFormat $mask)) { return $false }
    $bits = Convert-IPToUInt32 $mask
    if ($null -eq $bits) { return $false }
    if ($bits -eq 0) { return $false }
    # ~bits + 1 doit etre une puissance de 2 pour un masque contigu
    $inv = (-bnot $bits) -band 0xFFFFFFFFL
    return (($inv -band ($inv + 1)) -eq 0)
}

function Convert-IPToUInt32([string]$ip) {
    if (-not (Test-IPFormat $ip)) { return $null }
    $o = $ip.Split('.')
    return ([uint32]$o[0] -shl 24) -bor ([uint32]$o[1] -shl 16) -bor `
           ([uint32]$o[2] -shl 8)  -bor  [uint32]$o[3]
}

# Retourne $null si le masque est invalide : aucun repli silencieux sur /24.
function Convert-MaskToPrefix([string]$mask) {
    if (-not (Test-SubnetMask $mask)) { return $null }
    $bits  = Convert-IPToUInt32 $mask
    $count = 0
    for ($i = 31; $i -ge 0; $i--) {
        if ((($bits -shr $i) -band 1) -eq 1) { $count++ } else { break }
    }
    return $count
}

function Convert-PrefixToMask([int]$prefix) {
    if ($prefix -lt 0 -or $prefix -gt 32) { return '255.255.255.0' }
    $octets = @(0, 0, 0, 0)
    $full   = [Math]::Floor($prefix / 8)
    $rem    = $prefix % 8
    for ($i = 0; $i -lt $full; $i++) { $octets[$i] = 255 }
    if ($full -lt 4 -and $rem -gt 0) { $octets[$full] = 256 - [Math]::Pow(2, 8 - $rem) }
    $octets -join '.'
}

# Une passerelle hors du sous-reseau produit une config qui s'applique
# sans erreur mais ne route rien : on refuse en amont.
function Test-SameSubnet([string]$ip, [string]$gateway, [string]$mask) {
    $i = Convert-IPToUInt32 $ip
    $g = Convert-IPToUInt32 $gateway
    $m = Convert-IPToUInt32 $mask
    if ($null -eq $i -or $null -eq $g -or $null -eq $m) { return $false }
    return (($i -band $m) -eq ($g -band $m))
}

# Rejette adresse reseau et broadcast, qui ne sont pas assignables a une carte.
function Test-AssignableHost([string]$ip, [string]$mask) {
    $i = Convert-IPToUInt32 $ip
    $m = Convert-IPToUInt32 $mask
    if ($null -eq $i -or $null -eq $m) { return $false }
    $prefix = Convert-MaskToPrefix $mask
    if ($null -eq $prefix -or $prefix -ge 31) { return $true }  # /31 et /32 : cas point-a-point
    $network   = $i -band $m
    $broadcast = $network -bor ((-bnot $m) -band 0xFFFFFFFFL)
    return ($i -ne $network -and $i -ne $broadcast)
}

function Show-InputDialog([string]$prompt, [string]$title, [string]$default = '') {
    [xml]$dlgXml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Height="150" Width="370" ResizeMode="NoResize"
        WindowStartupLocation="CenterOwner"
        Background="#0D0D0D" FontFamily="Consolas">
    <StackPanel Margin="18,14,18,14">
        <TextBlock x:Name="Prompt" Foreground="#C8FFC8" Margin="0,0,0,8" FontSize="13"/>
        <TextBox x:Name="InputBox" Background="#050F05" Foreground="#C8FFC8"
                 BorderBrush="#2A5A2A" BorderThickness="1" Padding="7,5"
                 FontFamily="Consolas" FontSize="13" CaretBrush="#00FF41"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,0,0">
            <Button x:Name="BtnOk" Content="OK" Width="72" Margin="0,0,8,0"
                    Background="#00FF41" Foreground="#000000" FontWeight="SemiBold"
                    BorderThickness="0" Padding="0,6" Cursor="Hand"/>
            <Button x:Name="BtnCancel" Content="Annuler" Width="72"
                    Background="#0A150A" Foreground="#00FF41"
                    BorderBrush="#2A5A2A" BorderThickness="1" Padding="0,6" Cursor="Hand"/>
        </StackPanel>
    </StackPanel>
</Window>
'@
    $reader = [System.Xml.XmlNodeReader]::new($dlgXml)
    $dlg = [System.Windows.Markup.XamlReader]::Load($reader)
    $dlg.Title = $title
    $dlg.Owner = $Script:MainWindow
    $dlg.FindName('Prompt').Text = $prompt
    $inputBox = $dlg.FindName('InputBox')
    $inputBox.Text = $default
    $dlg.FindName('BtnOk').Add_Click({ $dlg.DialogResult = $true; $dlg.Close() })
    $dlg.FindName('BtnCancel').Add_Click({ $dlg.DialogResult = $false; $dlg.Close() })
    $dlg.Add_ContentRendered({ $inputBox.SelectAll(); $inputBox.Focus() })
    $dlg.Add_KeyDown({
        param($s,$e)
        if ($e.Key -eq 'Return') { $dlg.DialogResult = $true; $dlg.Close() }
        elseif ($e.Key -eq 'Escape') { $dlg.DialogResult = $false; $dlg.Close() }
    })
    if ($dlg.ShowDialog()) { return $inputBox.Text.Trim() }
    return $null
}
