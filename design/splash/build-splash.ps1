<#
Splash logolari (4 x 320x420, ink rampasi 0xE003): Audi Sport, ECU Laz, GTECH, Hipopotam.
Eski 91 karelik animasyonun tepe kareleri (p015, p045, p075) aynen alinir; GTECH Gtech.png'den cizilir.
Gecis artik kare degil parlaklik (dim) ile yapilir, bu yuzden logo basina tek resim yeter.
Calistirma: powershell -File build-splash.ps1
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\tools\hmilib.ps1')
Add-Type -AssemblyName System.Drawing
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..\..')
$seq = Join-Path $PSScriptRoot '..\pics-v3-sirali'
$W = 320; $H = 420

# 0 Audi Sport, 1 ECU Laz, 3 Hipopotam: eski tepe kareleri
Copy-Item (Join-Path $seq 'p015.png') (Join-Path $PSScriptRoot 'logo0_audi.png') -Force
Copy-Item (Join-Path $seq 'p045.png') (Join-Path $PSScriptRoot 'logo1_eculaz.png') -Force
Copy-Item (Join-Path $seq 'p075.png') (Join-Path $PSScriptRoot 'logo3_hipo.png') -Force

# 2 GTECH: 280 px genislik (kenar boslugu 20), dikeyde 210 merkezli
# G (kirmizi) tam INK, TECH/CALIBRATION (krem) %75 INK: tek renkte de iki tonlu logo okunur
$src = [Drawing.Bitmap]::FromFile((Join-Path $root 'Gtech.png'))
$lw = 280; $lh = [int][math]::Round($src.Height * $lw / $src.Width)
$sm = New-Object Drawing.Bitmap $lw, $lh, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [Drawing.Graphics]::FromImage($sm)
$g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'
$g.DrawImage($src, 0, 0, $lw, $lh); $g.Dispose(); $src.Dispose()
$px = New-Object 'uint16[]' ($W * $H)
$x0 = [int](($W - $lw) / 2); $y0 = 210 - [int]($lh / 2)
for ($y = 0; $y -lt $lh; $y++) {
    for ($x = 0; $x -lt $lw; $x++) {
        $c = $sm.GetPixel($x, $y)
        if ($c.A -eq 0) { continue }
        $lvl = if ($c.G -lt $c.R * 0.5) { 1.0 } else { 0.75 }
        $t = $c.A / 255.0 * $lvl
        $r5 = [int][math]::Round($t * 28.0); $b5 = [int][math]::Round($t * 27.0 / 8.0)
        $px[($y0 + $y) * $W + $x0 + $x] = [uint16](($r5 -shl 11) -bor $b5)
    }
}
$sm.Dispose()
[Hmi]::SavePng($px, $W, $H, (Join-Path $PSScriptRoot 'logo2_gtech.png'))
"GTECH ${lw}x$lh at $x0,$y0"
