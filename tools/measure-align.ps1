<#
Deger hizalama olcumu: Debug simulatorunden alinan 2x ekran goruntulerinde (ekran-goruntuleri\align_pN.png)
her deger kutusu icin degerin taban cizgisini (baseline) ayni satirdaki etiket (solda) ve birimin (sagda)
taban cizgisiyle karsilastirir. Taban cizgisi = sutun basina en alttaki murekkep pikselinin en sik degeri
(p, y gibi inen harfler sonucu bozmaz). Sonuc 1x piksel; dy > 0 = deger yukarida, kutu dy kadar asagi inmeli.
#>
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$spec = Get-Content -Raw (Join-Path $root 'design\varyantlar\oem\spec.json') | ConvertFrom-Json
$shots = @{ overview = 'align_p1'; boost = 'align_p2'; lambda = 'align_p3'; oiltemp = 'align_p4'; cold = 'align_p10'; oilwarn = 'align_p9' }

function Baseline($ink, $x0, $x1, $y0, $y1) {
    $h = @{}
    for ($x = $x0; $x -le $x1; $x++) {
        $low = -1
        for ($y = $y0; $y -le $y1; $y++) { if ($ink[$x, $y]) { $low = $y } }
        if ($low -ge 0) { $h[$low] = 1 + [int]$h[$low] }
    }
    if ($h.Count -eq 0) { return $null }
    ($h.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1).Key
}

$rows = @()
foreach ($page in $shots.Keys) {
    $f = Join-Path $root "ekran-goruntuleri\$($shots[$page]).png"
    if (-not (Test-Path $f)) { continue }
    $bmp = [Drawing.Bitmap]::FromFile($f)
    # 1x murekkep haritasi (2x goruntude 2x2 blogun herhangi biri kirmiziysa)
    # kirmizi sayfalarda (cold, oilwarn) yazi siyah: murekkep = kirmizi olmayan piksel
    $W = 320; $H = 420; $ink = New-Object 'bool[,]' $W, $H
    $c0 = $bmp.GetPixel(20, 600); $redPage = $c0.R -gt 120
    for ($y = 0; $y -lt $H; $y++) { for ($x = 0; $x -lt $W; $x++) {
        $on = $false
        foreach ($d in @(@(0,0),@(1,0),@(0,1),@(1,1))) { $c = $bmp.GetPixel(2*$x+$d[0], 2*$y+$d[1]); $red = $c.R -gt 120 -and $c.G -lt 80; if ($red -ne $redPage) { $on = $true } }
        $ink[$x, $y] = $on } }
    $bmp.Dispose()
    foreach ($b in ($spec | Where-Object { $_.page -eq $page -and $_.font -ge 0 -and $_.w -gt 0 })) {
        if ($b.y -ge 420) { continue }
        # satir bandi: kutu + 3 px (alttaki satira tasmasin)
        $y0 = [int]$b.y; $y1 = [int]([math]::Min(419, $b.y + $b.h + 3))
        $val = Baseline $ink ([int]$b.x) ([int]($b.x + $b.w - 1)) $y0 $y1
        $lab = if ($b.x -gt 40) { Baseline $ink 20 ([int]($b.x - 6)) $y0 $y1 } else { $null }
        $ux0 = [int]($b.x + $b.w + 2); $unit = if ($ux0 -lt 305) { Baseline $ink $ux0 304 $y0 $y1 } else { $null }
        $rows += [pscustomobject]@{ page = $page; name = $b.name; font = $b.font; y = $b.y; h = $b.h; valueBase = $val; labelBase = $lab; unitBase = $unit
            dyLabel = $(if ($null -ne $val -and $null -ne $lab) { $lab - $val }); dyUnit = $(if ($null -ne $val -and $null -ne $unit) { $unit - $val }) }
    }
}
$rows | Sort-Object page, y | Format-Table -AutoSize | Out-String -Width 200
