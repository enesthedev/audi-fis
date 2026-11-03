# Writes WORK\design\preview\index.html: every preview at 1x and 2x, base64-embedded, one Turkish design note per page.
$ErrorActionPreference = 'Stop'
$work = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$pv = Join-Path $work 'design\preview'
$pages = @(
  @('page_overview','Genel bakış (pic 91)','Altı değer üç anlamlı gruba ayrıldı (basınç / sıcaklık / karışım); etiket, değer ve birim aynı taban çizgisine oturdu, birimler değerin hemen sağında.'),
  @('page_boost','Boost (pic 92)','80 px değer tek odak; etiket değerin üstüne yaklaştırıldı, turbo ikonu %33 tonla geri çekildi, alt satırlar tek satıra indi.'),
  @('page_lamda','Lambda (pic 93)','0.95 sol hizalı hero kutusunu tam dolduruyor; λ ikonu sönük tonda kimlik işareti, hedef/trim/boost satırları ortak sağ kenarda.'),
  @('page_oiltemp','Yağ sıcaklığı (pic 94)','°C (pic 100) yeniden çizildi: font 0 C + 2 px halka, rakamların üst hizasında; satır etiketleri kısaltmasız ve taban çizgisine hizalı.'),
  @('page_knock','Vuruntu uyarısı (pic 95)','Uyarı kalıbı: tam genişlik kırmızı alan içinde siyah oyma 35 px metin, altında dolu kırmızı ikon; noktalı doku kapatılarak düz şekle çevrildi.'),
  @('page_oiltempe','Yağ sıcaklığı yüksek (pic 96)','Aynı uyarı kalıbı; piksel ikonun 1 px ızgara boşlukları dolduruldu, metin "OIL TEMP / HIGH" problemi ve durumu adlandırıyor.'),
  @('page_clte','Soğutma suyu sıcaklığı yüksek (pic 97)','Aynı uyarı kalıbı; termometre ikonu düz kırmızı, metin alanın içinde dikeyde ortalı ve sola hizalı.'),
  @('page_brake','Fren uyarısı (pic 98)','Aynı uyarı kalıbı; "BRAKE / CHECK" kısa ve eyleme dönük, ikon temizlenip tam kırmızıya çekildi.'),
  @('page_oiler','Yağ basıncı düşük (pic 99)','Aynı uyarı kalıbı; yağdanlık ikonu zaten temiz vektör olduğu için yalnızca tek renge indirildi.')
)
function B64($name) { [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $pv "$name.png"))) }
$sb = New-Object Text.StringBuilder
[void]$sb.Append(@'
<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark">
<meta name="theme-color" content="#000000">
<title>MMI Gösterge Önizleme</title>
<style>
:root { --bg:#000000; --ink:#E70018; --dim:#4A0008; }
html { color-scheme: dark; background: var(--bg); }
body { margin: 0; padding: 32px 16px 64px; background: var(--bg); color: var(--ink);
       font: 15px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
h1 { font-size: 24px; font-weight: 600; margin: 0 0 4px; }
h2 { font-size: 17px; font-weight: 600; margin: 48px 0 16px; }
p.lead { margin: 0; max-width: 70ch; }
.grid { display: flex; flex-wrap: wrap; gap: 32px 24px; align-items: flex-start; }
figure { margin: 0; }
figure.x1 { width: 320px; }
figure.x2 { width: 640px; max-width: 100%; }
img { display: block; image-rendering: pixelated; image-rendering: crisp-edges; background: #000; outline: 2px solid var(--dim); }
figure.x1 img { width: 320px; height: 480px; }
figure.x2 img { width: 640px; height: 960px; max-width: 100%; height: auto; }
figcaption { margin-top: 10px; }
figcaption b { display: block; font-weight: 600; }
::selection { background: var(--ink); color: #000; }
</style>
</head>
<body>
<h1>Audi Sport MMI · arka plan önizlemesi</h1>
<p class="lead">NX4832K035, 320×480; görünür alan üstteki 320×420. Kesikli çerçeve, montajın kapattığı 420–479 ölü bölgesini gösterir (yalnızca önizlemede). Değerler projenin Audi Type .zi fontlarıyla, bileşen kutularına Nextion hizalamasıyla çizildi.</p>
<h2>1×</h2>
<div class="grid">
'@)
foreach ($p in $pages) {
  $d = B64 $p[0]
  [void]$sb.AppendFormat('<figure class="x1"><img src="data:image/png;base64,{0}" width="320" height="480" alt="{1}"><figcaption><b>{1}</b>{2}</figcaption></figure>{3}', $d, $p[1], $p[2], "`n")
}
[void]$sb.Append("</div>`n<h2>2×</h2>`n<div class=`"grid`">`n")
foreach ($p in $pages) {
  $d = B64 $p[0]
  [void]$sb.AppendFormat('<figure class="x2"><img src="data:image/png;base64,{0}" width="640" height="960" alt="{1}, 2x"><figcaption><b>{1}</b>{2}</figcaption></figure>{3}', $d, $p[1], $p[2], "`n")
}
[void]$sb.Append("</div>`n</body>`n</html>`n")
[IO.File]::WriteAllText((Join-Path $pv 'index.html'), $sb.ToString(), (New-Object Text.UTF8Encoding $false))
"wrote index.html"
