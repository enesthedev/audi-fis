# render-oem.ps1'in tek sayfalik kopyasi (varsayilan page_ign, id 11): diger sayfalarin bg'si ve spec.json'a dokunmaz
# (spec.json'da elle yapilmis +4 px deger hizalamasi var; tam yeniden render onu bozar).
# Cikti: ..\oem\ign@1x.png, ..\oem\ign.png (2x), ..\oem\bg\p11_ign.png (320x420), ..\oem\spec_ign.json
param([string]$Page = 'ign', [int]$Id = 11)
$ErrorActionPreference = 'Stop'
$src   = $PSScriptRoot
$out   = Join-Path (Split-Path $src -Parent) 'oem'
$bgDir = Join-Path $out 'bg'
$edge  = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
$html  = ((Join-Path $src 'oem.html') -replace '\\', '/') -replace ' ', '%20'
$prof  = Join-Path $env:TEMP 'mmi-edge-profile-ign'
Add-Type -AssemblyName System.Drawing

function Edge([string[]]$a) {
    $ErrorActionPreference = 'Continue'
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

Shot "p=$Page" (Join-Path $out "$Page@1x.png")
Enlarge (Join-Path $out "$Page@1x.png") (Join-Path $out "$Page.png")
Shot "p=$Page&bg=1" (Join-Path $bgDir "p${Id}_$Page.png")
$script:run++; $tmp = Join-Path $env:TEMP 'mmi-dump-ign.html'
Start-Process -FilePath $edge -Wait -NoNewWindow -RedirectStandardOutput $tmp -ArgumentList '--headless=new', '--disable-gpu',
    "--user-data-dir=$prof-$script:run", '--virtual-time-budget=4000', '--dump-dom', "file:///$html`?p=$Page"
$dom = Get-Content $tmp -Raw -Encoding utf8
if ($dom -notmatch '<script type="application/json" id="spec">(.*?)</script>') { throw 'spec not found' }
$spec = $Matches[1] | ConvertFrom-Json
# canli deger kutulari diger sayfalar gibi 4 px asagi (spec.json hizalamasi, font 1/2)
foreach ($b in $spec) { if ($null -ne $b.font -and $b.font -ge 1) { $b.y += 4 } }
$spec | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $out "spec_$Page.json") -Encoding utf8
$spec | Format-Table page, name, type, x, y, w, h, font, xcen, pco, vvs0, vvs1 -AutoSize | Out-String -Width 200

