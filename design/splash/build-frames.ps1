<#
Splash kare animasyonu, boyutu optimize: her logo icin 15 parlaklik seviyesi, sadece logonun kutusu kadar.
Kapanista ayni kareler ters sirada oynatilir, bu yuzden logo basina 15 kare yeter.
Egri eski 91 karelik animasyonla ayni (ease-out): seviye j icin f = 1-(1-j/15)^2.
Girdi: build-splash.ps1'in urettigi logo0..3 (320x420 tepe kareleri). Cikti: frames\f000..f059.png
(sira = logo*15 + seviye-1; HMI'ye bu sirayla eklenir) ve frames\boxes.txt (bilesen konumlari).
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\tools\hmilib.ps1')
$out = Join-Path $PSScriptRoot 'frames'
New-Item -ItemType Directory -Force $out | Out-Null
Get-ChildItem $out -Filter 'f*.png' | Remove-Item
$logos = 'logo0_audi', 'logo1_eculaz', 'logo2_gtech', 'logo3_hipo'
$N = 15; $pad = 2
$boxes = @()
for ($k = 0; $k -lt 4; $k++) {
    $w = 0; $h = 0
    $px = [Hmi]::LoadPng565((Join-Path $PSScriptRoot "$($logos[$k]).png"), [ref]$w, [ref]$h)
    # kutu: r5>=3 olan pikseller (eski karelerdeki neredeyse siyah gurultu disarida kalir)
    $x0 = $w; $y0 = $h; $x1 = -1; $y1 = -1
    for ($i = 0; $i -lt $px.Length; $i++) {
        if (($px[$i] -shr 11) -ge 3) {
            $x = $i % $w; $y = [math]::Floor($i / $w)
            if ($x -lt $x0) { $x0 = $x }; if ($x -gt $x1) { $x1 = $x }; if ($y -lt $y0) { $y0 = $y }; if ($y -gt $y1) { $y1 = $y }
        }
    }
    $x0 = [math]::Max(0, $x0 - $pad); $y0 = [math]::Max(0, $y0 - $pad)
    $x1 = [math]::Min($w - 1, $x1 + $pad); $y1 = [math]::Min($h - 1, $y1 + $pad)
    $bw = $x1 - $x0 + 1; $bh = $y1 - $y0 + 1
    $boxes += "{0} x={1} y={2} w={3} h={4}" -f $logos[$k], $x0, $y0, $bw, $bh
    for ($j = 1; $j -le $N; $j++) {
        $f = 1 - [math]::Pow(1 - $j / $N, 2)
        $fr = New-Object 'uint16[]' ($bw * $bh)
        for ($y = 0; $y -lt $bh; $y++) {
            for ($x = 0; $x -lt $bw; $x++) {
                $c = $px[($y0 + $y) * $w + $x0 + $x]
                $t = ($c -shr 11) / 28.0 * $f
                $r5 = [int][math]::Round($t * 28.0); $b5 = [int][math]::Round($t * 27.0 / 8.0)
                $fr[$y * $bw + $x] = [uint16](($r5 -shl 11) -bor $b5)
            }
        }
        [Hmi]::SavePng($fr, $bw, $bh, (Join-Path $out ("f{0:D3}.png" -f ($k * $N + $j - 1))))
    }
}
$boxes | Set-Content (Join-Path $out 'boxes.txt')
$boxes
