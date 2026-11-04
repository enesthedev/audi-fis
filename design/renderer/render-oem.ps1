# Renders oem.html: for every page the device-size preview (@1x), a 2x nearest-neighbour enlargement of it,
# the Nextion background without live values (bg\pN.png, 320x420), one sheet, and spec.json (component boxes).
# Usage: powershell -ExecutionPolicy Bypass -File render-oem.ps1
$ErrorActionPreference = 'Stop'
$src   = $PSScriptRoot
$out   = Join-Path (Split-Path $src -Parent) 'oem'
$bgDir = Join-Path $out 'bg'
$edge  = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
$pages = [ordered]@{ overview = 1; boost = 2; lambda = 3; oiltemp = 4; knock = 5; oiltempe = 6; clte = 7; brake = 8; oilwarn = 9; cold = 10 }
$html  = ((Join-Path $src 'oem.html') -replace '\\', '/') -replace ' ', '%20'
$prof  = Join-Path $env:TEMP 'mmi-edge-profile'
New-Item -ItemType Directory -Force $out, $bgDir | Out-Null
Add-Type -AssemblyName System.Drawing

function Edge([string[]]$a) {
    $ErrorActionPreference = 'Continue'   # Edge logs harmless errors on stderr
    # a fresh profile per call: a lingering Edge from the previous call would otherwise swallow this one
    $script:run++
    & $edge --headless=new --disable-gpu --hide-scrollbars "--user-data-dir=$prof-$script:run" --window-size=320,420 --virtual-time-budget=4000 @a 2>$null
    $ErrorActionPreference = 'Stop'
}
function Shot($query, $png) {
    if (Test-Path $png) { Remove-Item $png }
    Edge @('--force-device-scale-factor=1', "--screenshot=$png", "file:///$html`?$query") | Out-Null
    for ($w = 0; $w -lt 50 -and -not (Test-Path $png); $w++) { Start-Sleep -Milliseconds 200 }
    if (-not (Test-Path $png)) { throw "render failed: $png" }
    Start-Sleep -Milliseconds 300
}
function Enlarge($from, $to) {
    $im = [System.Drawing.Image]::FromFile($from)
    $bm = New-Object System.Drawing.Bitmap ($im.Width * 2), ($im.Height * 2)
    $g = [System.Drawing.Graphics]::FromImage($bm)
    $g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'
    $g.DrawImage($im, 0, 0, $bm.Width, $bm.Height)
    $g.Dispose(); $im.Dispose(); $bm.Save($to, [System.Drawing.Imaging.ImageFormat]::Png); $bm.Dispose()
}

$spec = @()
foreach ($p in $pages.Keys) {
    Shot "p=$p" (Join-Path $out "$p@1x.png")
    Enlarge (Join-Path $out "$p@1x.png") (Join-Path $out "$p.png")
    Shot "p=$p&bg=1" (Join-Path $bgDir ("p{0}_{1}.png" -f $pages[$p], $p))
    # Edge is a GUI-subsystem exe: its stdout only arrives through a redirected Start-Process
    $script:run++; $tmp = Join-Path $env:TEMP 'mmi-dump.html'
    Start-Process -FilePath $edge -Wait -NoNewWindow -RedirectStandardOutput $tmp -ArgumentList '--headless=new', '--disable-gpu',
        "--user-data-dir=$prof-$script:run", '--virtual-time-budget=4000', '--dump-dom', "file:///$html`?p=$p"
    $dom = Get-Content $tmp -Raw -Encoding utf8
    if ($dom -match '<script type="application/json" id="spec">(.*?)</script>') { $spec += ($Matches[1] | ConvertFrom-Json) }
}
$spec | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $out 'spec.json') -Encoding utf8

# sheet: data pages on the first row, warnings on the second
$W = 5 * 640 + 6 * 40; $H = 2 * 840 + 3 * 40
$board = New-Object System.Drawing.Bitmap $W, $H
$g = [System.Drawing.Graphics]::FromImage($board)
$g.Clear([System.Drawing.Color]::FromArgb(28, 28, 28))
$slots = @(@('overview', 0, 0), @('boost', 1, 0), @('lambda', 2, 0), @('oiltemp', 3, 0), @('cold', 4, 0),
           @('oilwarn', 0, 1), @('oiltempe', 1, 1), @('clte', 2, 1), @('knock', 3, 1), @('brake', 4, 1))
foreach ($s in $slots) {
    $im = [System.Drawing.Image]::FromFile((Join-Path $out ($s[0] + '.png')))
    $g.DrawImage($im, 40 + $s[1] * 680, 40 + $s[2] * 880, 640, 840)
    $im.Dispose()
}
$g.Dispose()
$board.Save((Join-Path $out 'OEM.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$board.Dispose()
"rendered into $out ($($spec.Count) components)"
