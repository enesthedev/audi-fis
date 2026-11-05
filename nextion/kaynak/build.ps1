# build.ps1 (v4) - tm_warn_core.txt + sayfa bazli bloklardan tam tm_warn ve Preinitialize metinlerini uretir.
# Ciktilar bir ust klasore (v4\kod) yazilir: pNN_<ad>_tm_warn.txt, pNN_<ad>_preinit.txt.
# Postinitialize ve b0 kodlari v3 ile ayni (degismeyen\ klasorunde, yapistirilmaz).
# Calistirma: powershell -ExecutionPolicy Bypass -File build.ps1
$ErrorActionPreference = 'Stop'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$outDir = Split-Path -Parent $dir

# Sayfa id -> (ad, dosya kisa adi, sayfadaki tum deger bilesenleri: gorunur + gizli)
$pages = @{
  1 = @('page_overview', 'overview', @('map','oilp','oilt','iat','wbo','eth','clt','knock','rpm'))
  2 = @('page_boost',    'boost',    @('map','oilt','iat','oilp','clt','knock','rpm'))
  3 = @('page_lamda',    'lamda',    @('lcorr','map','wbotgt','wbo','oilp','clt','knock','oilt','rpm'))
  4 = @('page_oiltemp',  'oiltemp',  @('clt','tps','oilt','oilp','knock','rpm'))
  5 = @('page_knock',    'knock',    @('oilp','clt','oilt','knock','rpm'))
  6 = @('page_oiltempe', 'oiltempe', @('oilp','clt','oilt','knock','rpm'))
  7 = @('page_clte',     'clte',     @('oilp','clt','oilt','knock','rpm'))
  8 = @('page_brake',    'brake',    @('oilp','clt','oilt','knock','rpm'))
  9 = @('page_oiler',    'oiler',    @('oilp','clt','oilt','knock','rpm'))
  10 = @('page_cold',    'cold',     @('oilt','oilp','clt','knock','rpm'))
  11 = @('page_ign',     'ign',      @('ign','dwell','map','rpm','oilp','oilt','clt','knock'))
  12 = @('page_warn',    'warn',     @('oilp','oilt','clt','knock','rpm'))
}
# Uyari girisleri: tm_warn her sayfada bunlari okur. Sayfada gorunur bileseni yoksa gizli Number eklenir
# (y>=420, 15x15, pco=bco=0). v4: pw (enjektor suresi, ms*100) her sayfada gizli (lambda durumu icin).
$alarmInputs = @('map','bsttgt','baro','wbo','wbotgt','iat','batt','cel','emutemp','pw')
$hidden = @{}
foreach ($id in @($pages.Keys)) {
  $have = $pages[$id][2]; $add = @($alarmInputs | Where-Object { $have -notcontains $_ })
  $hidden[$id] = $add; $pages[$id][2] = @($have) + $add
}

$RED = 63680   # v4 LED kirmizisi (eski 63488)

function Clamp($v, $lo, $hi) {
  @("if($v<$lo)", "{", "  $v=$lo", "}", "if($v>$hi)", "{", "  $v=$hi", "}")
}
function SetIfChanged($comp, $v) { @("if($comp.val!=$v)", "{", "  $comp.val=$v", "}") }
function Indent($lines) { $lines | ForEach-Object { "  $_" } }
# Hedef centigi: cubugun altindaki 280x8 serit (x 20, y 186..193) silinir, centik 2x8 kirmizi cizilir.
# vtgt (Variable) son cizilen hedefi tutar; sayfa acilinca 0 olur ve centik yeniden cizilir.
function Notch($v, $min, $span) {
  @("if(vtgt.val!=$v)", "{", "  vtgt.val=$v", "  fill 20,186,280,8,0", "  sys0=$v-$min", "  sys0=sys0*278/$span", "  sys0+=20",
    "  fill sys0,186,2,8,$RED", "}")
}
$bars = @{
  2 = @('// ===== Hedef satiri: mutlak hedef = baro + bsttgt (ESP bsttgt''yi bagil gonderir) =====', 'sys2=g_bsttgt+g_baro') + (SetIfChanged 'btabs' 'sys2') + @('// ===== Gosterge: j0 = map 0..250 kPa -> 0..100 =====', 'sys1=g_map*100/250') + (Clamp 'sys1' 0 100) + (SetIfChanged 'j0' 'sys1')
  # lambda: 0.70..1.30 (x100); sadece gecerli deger gosterilirken (lst==0), diger durumlarda bos
  3 = @('// ===== Gosterge: j0 = lambda 0.70..1.30 -> 0..100 (sadece lst==0 iken, WAIT/ERR/-.--/LEAN/RICH durumunda bos) =====', 'sys1=g_wbo-70', 'sys1=sys1*100/60', 'if(lst!=0)', '{', '  sys1=0', '}') + (Clamp 'sys1' 0 100) + (SetIfChanged 'j0' 'sys1')
  4 = @('// ===== Gosterge: j0 = yag sicakligi 40..150 C -> 0..100 =====', 'sys1=g_oilt-40', 'sys1=sys1*100/110') + (Clamp 'sys1' 0 100) + (SetIfChanged 'j0' 'sys1')
  11 = @('// ===== Gosterge: j0 = atesleme avansi 0..40 derece (x10) -> 0..100 =====', 'sys1=g_ign/4') + (Clamp 'sys1' 0 100) + (SetIfChanged 'j0' 'sys1')
}
$notches = @{
  2 = @('// ===== Centik = mutlak hedef boost (sys2, yukarida hesaplandi) =====') + (Clamp 'sys2' 0 250) + (Notch 'sys2' 0 250)
  # lambda: centik sadece lst==0 iken; diger durumlarda serit bir kez silinir (vtgt=0, donuste yeniden cizilir)
  3 = @('// ===== Centik = hedef lambda (sadece lst==0 iken) =====', 'if(lst==0)', '{') +
      (Indent (@('sys2=g_wbotgt') + (Clamp 'sys2' 70 130) + (Notch 'sys2' 70 60))) +
      @('}else if(vtgt.val!=0)', '{', '  vtgt.val=0', '  fill 20,186,280,8,0', '}')
}

# ===== Lambda durumu: her sayfanin tm_warn'inda (SYNC'ten hemen sonra, alarm bolumunden once) =====
$lambdaState = @(
  '// ===== Lambda durumu (lst): 0 deger, 1 WAIT, 2 ERR, 3 -.--, 4 LEAN, 5 RICH =====',
  '// lwt: ekran acildiktan sonraki tm_warn tick sayaci (100 ms), 300''de (30 sn) durur; motor durunca sifirlanmaz',
  'if(lwt<300)', '{', '  lwt++', '}',
  '// aday durum (oncelik sirasiyla) sys1''e; cel bit 3 (8) = EMU ERR_WBO',
  'sys0=g_cel&8',
  'if(lwt<300)', '{', '  sys1=1',
  '}else if(sys0!=0)', '{', '  sys1=2',
  '}else if(g_pw==0)', '{', '  // enjektor suresi 0: gaz kesik / yakit kesme / motor duruyor', '  sys1=3',
  '}else if(g_wbo>=160)', '{', '  // lambda 1.60 ve ustu (AFR 23.5): serbest hava / sensor hazir degil', '  sys1=4',
  '}else if(g_wbo<65)', '{', '  // lambda 0.65 alti (AFR 9.6)', '  sys1=5',
  '}else', '{', '  sys1=0', '}',
  '// titreme onlemi: ayni aday 3 tick (0.3 sn) surerse gosterilen durum (lst) olur',
  'if(sys1!=lcand)', '{', '  lcand=sys1', '  ldb=0', '}',
  'if(lcand!=lst)', '{', '  ldb++', '  if(ldb>=3)', '  {', '    lst=lcand', '    ldb=0', '  }',
  '}else', '{', '  ldb=0', '}'
)
# ===== Lambda gosterimi (overview, lamda): lmtx Text wbo kutusunun ustunde; sadece durum degisince =====
$lambdaShow = @(
  '// ===== Lambda gosterimi: lst==0 -> wbo degeri, diger durumlar -> lmtx yazisi (lsh = ekranda olan durum) =====',
  'if(lst!=lsh)', '{', '  lsh=lst',
  '  if(lst==0)', '  {', '    vis lmtx,0', '    vis wbo,1',
  '  }else', '  {', '    vis wbo,0',
  '    if(lst==1)', '    {', '      lmtx.txt="WAIT"',
  '    }else if(lst==2)', '    {', '      lmtx.txt="ERR"',
  '    }else if(lst==3)', '    {', '      lmtx.txt="-.--"',
  '    }else if(lst==4)', '    {', '      lmtx.txt="LEAN"',
  '    }else', '    {', '      lmtx.txt="RICH"', '    }',
  '    vis lmtx,1', '  }', '}'
)
$showPages = @(1, 3)

function Chain($cases) {
  $o = @(); $first = $true
  foreach ($c in $cases) {
    if ($first) { $o += "if($($c[0]))" } else { $o[-1] = "}else if($($c[0]))" }
    $o += '{'; $o += (Indent $c[1]); $o += '}'; $first = $false
  }
  $o
}
$warnVal = @(@(1, 'wvn', 'g_map'), @(2, 'wvx2', 'g_wbo'), @(3, 'wvx1', 'g_batt'), @(4, 'wvx1', 'g_batt'), @(6, 'wvn', 'g_emutemp'), @(7, 'wvn', 'g_iat'))
function WarnPic {
  @("if(wcode>0)", "{", "  sys0=wcode+72", "  p0.pic=sys0", "}",
    "// canli deger: sadece kodun bileseni gorunur", "vis wvn,0", "vis wvx1,0", "vis wvx2,0") +
  (Chain @($warnVal | ForEach-Object { , @("wcode==$($_[0])", @("vis $($_[1]),1")) }))
}
function WarnVal {
  @("// ===== page_warn canli deger =====") +
  (Chain @($warnVal | ForEach-Object { , @("wcode==$($_[0])", (SetIfChanged $_[1] $_[2])) }))
}
$core = Get-Content -LiteralPath (Join-Path $dir 'tm_warn_core.txt') -Encoding UTF8
$enc = New-Object System.Text.UTF8Encoding($false)
function WriteOut($file, $lines) { [IO.File]::WriteAllText((Join-Path $outDir $file), ((@($lines) -join "`r`n") + "`r`n"), $enc) }

foreach ($id in 1..12) {
  $name = $pages[$id][0]; $short = $pages[$id][1]; $comps = $pages[$id][2]
  $pfx = 'p{0:D2}_{1}' -f $id, $short
  $w = @("// tm_warn (tim=100, en=1) - $name (id $id)", "// ===== (a) SYNC: bu sayfadaki bilesenlerden veri deposuna =====")
  $w += @($comps | ForEach-Object { "g_$_=$_.val" })
  $w += $lambdaState
  if ($bars.ContainsKey($id)) { $w += $bars[$id] }
  if ($notches.ContainsKey($id)) { $w += $notches[$id] }
  if ($showPages -contains $id) { $w += $lambdaShow }
  if ($id -eq 9) {
    $w += "// ===== Uyari: guncel yag basinci esigi ====="
    $w += (SetIfChanged 'xlim' 'lim')
  }
  if ($id -eq 12) {
    $w += @("// ===== page_warn: aktif uyari degisince arka plani (ikon + yazi) degistir =====", "if(wshow!=wcode)", "{", "  wshow=wcode")
    $w += (Indent (WarnPic)); $w += "}"
    $w += (WarnVal)
  }
  $w += $core
  WriteOut "${pfx}_tm_warn.txt" $w

  $r = @("// Preinitialize - $name (id $id)",
    "// son bilinen degerleri sayfa cizilmeden once geri yukle: ekranda bir an '0' gorunmez",
    "// (parlaklik burada degismez; gecis %40'ta cizilir, tm_fadein 85'e acar)")
  $r += @($comps | ForEach-Object { "$_.val=g_$_" })
  if ($bars.ContainsKey($id)) { $r += $bars[$id] }
  if ($showPages -contains $id) { $r += @('// lambda durumu sayfa cizilmeden once (lsh=-1: blok her zaman calisir)', 'lsh=-1') + $lambdaShow }
  if ($id -eq 12) { $r += @("// uyari resmi cizimden once", "wshow=wcode"); $r += (WarnPic); $r += (WarnVal) }
  WriteOut "${pfx}_preinit.txt" $r
}
"built p01..p12 *_tm_warn.txt and *_preinit.txt in $outDir"
"gizli eklenecek bilesenler (v3'e gore yeni: pw):"
foreach ($id in 1..12) { "  {0,-14} {1}" -f $pages[$id][0], ($hidden[$id] -join ',') }
