# Renders every variant/page of index.html with headless Edge, then builds one sheet per variant.
# Usage: powershell -ExecutionPolicy Bypass -File render.ps1
$ErrorActionPreference = 'Stop'
$src  = $PSScriptRoot
$out  = Split-Path $src -Parent
$edge = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
$pages = 'overview', 'boost', 'lambda', 'oiltemp', 'oilwarn'
$html = ((Join-Path $src 'index.html') -replace '\\', '/') -replace ' ', '%20'
$prof = Join-Path $env:TEMP 'mmi-edge-profile'
Add-Type -AssemblyName System.Drawing

foreach ($v in 1, 2, 3) {
    foreach ($p in $pages) {
        $png = Join-Path $out ("v{0}_{1}.png" -f $v, $p)
        if (Test-Path $png) { Remove-Item $png }
        $ErrorActionPreference = 'Continue'   # Edge logs harmless errors on stderr
        & $edge --headless=new --disable-gpu --hide-scrollbars "--user-data-dir=$prof" `
            --force-device-scale-factor=2 --window-size=320,420 --virtual-time-budget=3000 `
            "--screenshot=$png" "file:///$html`?v=$v&p=$p" 2>$null | Out-Null
        $ErrorActionPreference = 'Stop'
        for ($w = 0; $w -lt 50 -and -not (Test-Path $png); $w++) { Start-Sleep -Milliseconds 200 }
        if (-not (Test-Path $png)) { throw "render failed: $png" }
        Start-Sleep -Milliseconds 300
    }
    # sheet: five 640x840 screens in a row with a 40 px gap on a dark grey board
    $W = 5 * 640 + 6 * 40; $H = 840 + 80
    $sheet = New-Object System.Drawing.Bitmap $W, $H
    $g = [System.Drawing.Graphics]::FromImage($sheet)
    $g.Clear([System.Drawing.Color]::FromArgb(28, 28, 28))
    for ($i = 0; $i -lt $pages.Count; $i++) {
        $im = [System.Drawing.Image]::FromFile((Join-Path $out ("v{0}_{1}.png" -f $v, $pages[$i])))
        $g.DrawImage($im, 40 + $i * 680, 40, 640, 840)
        $im.Dispose()
    }
    $g.Dispose()
    $sheet.Save((Join-Path $out ("Varyant-{0}.png" -f $v)), [System.Drawing.Imaging.ImageFormat]::Png)
    $sheet.Dispose()
}
"rendered into $out"
