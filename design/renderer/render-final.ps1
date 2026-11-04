# Renders a design page (final.html or fis.html) for every screen: 2x PNGs, 1x PNGs at device size, and one sheet.
# Usage: powershell -ExecutionPolicy Bypass -File render-final.ps1 [-Html fis.html -OutName fis -Sheet B5-FIS.png]
param([string]$Html = 'final.html', [string]$OutName = 'final', [string]$Sheet = 'Varyant-1-final.png')
$ErrorActionPreference = 'Stop'
$src   = $PSScriptRoot
$out   = Join-Path (Split-Path $src -Parent) $OutName
$edge  = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
$pages = 'overview', 'boost', 'lambda', 'oiltemp', 'oilwarn', 'oiltempe', 'clte', 'knock', 'brake'
$html  = ((Join-Path $src $Html) -replace '\\', '/') -replace ' ', '%20'
$prof  = Join-Path $env:TEMP 'mmi-edge-profile'
New-Item -ItemType Directory -Force $out | Out-Null
Add-Type -AssemblyName System.Drawing

function Shot($page, $scale, $png) {
    if (Test-Path $png) { Remove-Item $png }
    $ErrorActionPreference = 'Continue'   # Edge logs harmless errors on stderr
    & $edge --headless=new --disable-gpu --hide-scrollbars "--user-data-dir=$prof" `
        "--force-device-scale-factor=$scale" --window-size=320,420 --virtual-time-budget=4000 `
        "--screenshot=$png" "file:///$html`?p=$page" 2>$null | Out-Null
    $ErrorActionPreference = 'Stop'
    for ($w = 0; $w -lt 50 -and -not (Test-Path $png); $w++) { Start-Sleep -Milliseconds 200 }
    if (-not (Test-Path $png)) { throw "render failed: $png" }
    Start-Sleep -Milliseconds 300
}

foreach ($p in $pages) {
    Shot $p 2 (Join-Path $out "$p.png")
    Shot $p 1 (Join-Path $out "$p@1x.png")
}

# sheet: data pages on the first row, warnings on the second
$cols = 5; $W = $cols * 640 + ($cols + 1) * 40; $H = 2 * 840 + 3 * 40
$board = New-Object System.Drawing.Bitmap $W, $H
$g = [System.Drawing.Graphics]::FromImage($board)
$g.Clear([System.Drawing.Color]::FromArgb(28, 28, 28))
$slots = @(@('overview', 0, 0), @('boost', 1, 0), @('lambda', 2, 0), @('oiltemp', 3, 0),
           @('oilwarn', 0, 1), @('oiltempe', 1, 1), @('clte', 2, 1), @('knock', 3, 1), @('brake', 4, 1))
foreach ($s in $slots) {
    $im = [System.Drawing.Image]::FromFile((Join-Path $out ($s[0] + '.png')))
    $g.DrawImage($im, 40 + $s[1] * 680, 40 + $s[2] * 880, 640, 840)
    $im.Dispose()
}
$g.Dispose()
$board.Save((Join-Path $out $Sheet), [System.Drawing.Imaging.ImageFormat]::Png)
$board.Dispose()
"rendered into $out"

