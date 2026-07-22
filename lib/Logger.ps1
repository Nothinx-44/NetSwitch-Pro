function Write-Log {
    param([string]$msg, [string]$level = 'INFO')
    try {
        $entry = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$level] $msg"
        $dir = Split-Path $Script:LogFile -Parent
        if (-not (Test-Path $dir)) { New-Item $dir -ItemType Directory -Force | Out-Null }
        Add-Content -Path $Script:LogFile -Value $entry -Encoding UTF8
        $lines = @(Get-Content $Script:LogFile -ErrorAction SilentlyContinue)
        if ($lines.Count -gt 500) {
            $lines | Select-Object -Last 500 | Set-Content $Script:LogFile -Encoding UTF8
        }
    } catch {}
}

$Script:Palette = @(
    '#00FF41','#39FF14','#00C32E','#00FF85',
    '#7FFF00','#00FA9A','#32CD32','#ADFF2F','#00E676','#76FF03'
)

