# sim.ps1 (v4) - kucuk Nextion yorumlayicisi: Program.s.txt, pNN_*_tm_warn.txt, pNN_*_preinit.txt,
# tm_fadein.txt, page_splash_*.txt ve degismeyen\ (postinit, b0, splash Preinitialize) dosyalarini OLDUGU GIBI okur ve
# calistirir. Tamsayi, oncelik yok, soldan saga aritmetik. 1 tick = 100 ms. Text bilesenleri (.txt) ayri tutulur.
# v4: xstr kalici DEGIL (ESP her tick degerleri yazar, alan yenilenir -> xstr cizimi silinir);
#     sayfa yuklenince Text/cizimler sifirlanir; lmtx (Text) + vis modellenir; '&' (bit AND) desteklenir.
# Calistirma: powershell -ExecutionPolicy Bypass -File sim.ps1
$ErrorActionPreference = 'Stop'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path

# ---- Bagimsiz sayfa tablosu (spesifikasyondan, build.ps1'den degil) ----
$comps = @{
  1 = 'map','oilp','oilt','iat','wbo','eth','clt','knock','rpm','b0'
  2 = 'map','oilt','iat','btabs','oilp','clt','knock','rpm','j0','vtgt','b0'
  3 = 'lcorr','map','wbotgt','wbo','oilp','clt','knock','oilt','rpm','j0','vtgt','lcx','b0'
  4 = 'clt','tps','oilt','oilp','knock','rpm','j0','b0'
  # uyari sayfalarinda dokunma yok (b1 kaldirildi): uyari ariza bitince kendiliginden kapanir
  # v6: kullanici page_ign'i 5. siraya tasidi (veri sayfalari 1..5, alarm sayfalari 6..12)
  5 = 'ign','dwell','map','rpm','oilp','oilt','clt','knock','j0','b0'
  6 = 'oilp','clt','oilt','knock','rpm'
  7 = 'oilp','clt','oilt','knock','rpm'
  8 = 'oilp','clt','oilt','knock','rpm'
  9 = 'oilp','clt','oilt','knock','rpm'
  10 = 'oilp','clt','oilt','knock','rpm','xlim'
  11 = 'oilt','oilp','clt','knock','rpm'
  # page_warn: genel uyari sayfasi, tum girisler gizli, wmsg = uyari yazisi (Text)
  12 = 'oilp','oilt','clt','knock','rpm','wvn','wvx1','wvx2'
}
# uyari girisleri: sayfada yoksa gizli bilesen olarak eklenir (her sayfada tum alarm girisleri olmali)
foreach ($p in 1..12) { foreach ($x in 'map','bsttgt','baro','wbo','wbotgt','iat','batt','cel','emutemp','pw') { if ($comps[$p] -notcontains $x) { $comps[$p] = @($comps[$p]) + $x } } }
# MCU'nun yazmadigi bilesenler (gostergeler, esik): Tick bunlara giris degeri vermez
$derived = 'j0','vtgt','xlim','btabs','wvn','wvx1','wvx2','lcx'
$pageIds = @{ page_splash=0; page_overview=1; page_boost=2; page_lamda=3; page_oiltemp=4;
              page_ign=5; page_knock=6; page_oiltempe=7; page_clte=8; page_brake=9; page_oiler=10; page_cold=11; page_warn=12 }

# ---------------- parser ----------------
function Clean-Lines([string[]]$raw) {
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($l in $raw) {
    $k = $l.IndexOf('//'); if ($k -ge 0) { $l = $l.Substring(0, $k) }
    $l = $l.Trim(); if ($l -ne '') { $out.Add($l) }
  }
  return ,$out.ToArray()
}
function Expect($t) {
  if ($script:L[$script:i] -ne $t) { throw "expected '$t' got '$($script:L[$script:i])' (line $($script:i))" }
  $script:i++
}
function Parse-Block {
  $nodes = New-Object System.Collections.ArrayList
  while ($script:i -lt $script:L.Count) {
    $line = $script:L[$script:i]
    if ($line -eq '}' -or $line.StartsWith('}else')) { return ,$nodes }
    if ($line -eq '{') { throw "unexpected '{' (line $($script:i))" }
    if ($line -match '^if\((.+)\)$') {
      $branches = New-Object System.Collections.ArrayList
      $cond = $Matches[1]; $script:i++; Expect '{'
      $body = Parse-Block
      [void]$branches.Add(@{ cond = $cond; body = $body })
      $elseBody = $null
      while ($true) {
        $cur = $script:L[$script:i]
        if ($cur -match '^\}else if\((.+)\)$') {
          $c = $Matches[1]; $script:i++; Expect '{'
          $b = Parse-Block; [void]$branches.Add(@{ cond = $c; body = $b })
        } elseif ($cur -eq '}else') {
          $script:i++; Expect '{'; $elseBody = Parse-Block; Expect '}'; break
        } elseif ($cur -eq '}') { $script:i++; break }
        else { throw "parse error at '$cur'" }
      }
      [void]$nodes.Add(@{ type = 'if'; branches = $branches; else = $elseBody })
      continue
    }
    if ($line -match '&&|\|\|') { throw "&&/|| not allowed: $line" }
    [void]$nodes.Add(@{ type = 'stmt'; text = $line })
    $script:i++
  }
  return ,$nodes
}
function Compile-Text([string[]]$raw) {
  $script:L = Clean-Lines $raw; $script:i = 0
  $n = Parse-Block
  if ($script:i -ne $script:L.Count) { throw "unbalanced braces near '$($script:L[$script:i])'" }
  return ,$n
}
function Compile([string]$file) { Compile-Text (Get-Content -LiteralPath (Join-Path $dir $file) -Encoding UTF8) }

# ---------------- evaluator ----------------
function Get-Val($tok) {
  if ($tok -match '^\d+$') { return [int]$tok }
  if ($script:V.ContainsKey($tok)) { return [int]$script:V[$tok] }
  throw "undefined '$tok' on page $($script:V['dp'])"
}
function Eval-Expr([string]$e) {
  # negatif sabit (lsh=-1): 0-1 olarak hesaplanir
  if ($e -match '^-\d+$') { $e = "0$e" }
  $toks = @([regex]::Matches($e, '[A-Za-z_][A-Za-z0-9_\.]*|\d+|[-+*/%&]') | ForEach-Object { $_.Value })
  if (($toks -join '') -ne ($e -replace '\s', '')) { throw "bad expr '$e'" }
  $acc = Get-Val $toks[0]
  for ($k = 1; $k -lt $toks.Count; $k += 2) {
    $b = Get-Val $toks[$k + 1]
    switch ($toks[$k]) {
      '+' { $acc = $acc + $b } '-' { $acc = $acc - $b } '*' { $acc = $acc * $b }
      '/' { $acc = [int][Math]::Truncate($acc / $b) } '%' { $acc = $acc % $b } '&' { $acc = $acc -band $b }
    }
  }
  return [int]$acc
}
function Eval-Cond([string]$c) {
  if ($c -notmatch '^(.+?)(==|!=|>=|<=|>|<)(.+)$') { throw "bad cond '$c'" }
  $a = Eval-Expr $Matches[1]; $op = $Matches[2]; $b = Eval-Expr $Matches[3]
  switch ($op) { '==' { $a -eq $b } '!=' { $a -ne $b } '>=' { $a -ge $b } '<=' { $a -le $b } '>' { $a -gt $b } '<' { $a -lt $b } }
}
function Set-Var($n, $v) {
  # dp=x Nextion'da sayfayi degistirir (page x gibi): sayfa yeniden yuklenir
  if ($n -eq 'dp') { $script:pageReq = [int]$v; return }
  if (-not $script:V.ContainsKey($n)) { throw "assign to undefined '$n' on page $($script:V['dp'])" }
  $script:V[$n] = [int]$v
}
function Exec-Stmt([string]$t) {
  if ($t -match '^page\s+(\S+)$') {
    $a = $Matches[1]
    if ($pageIds.ContainsKey($a)) { $script:pageReq = $pageIds[$a] } else { $script:pageReq = Eval-Expr $a }
    return
  }
  if ($t -match '^fill\s+(.+)$') {
    # cizim komutu: argumanlar degerlendirilir (tanimsiz ad hatasi yakalanir), son centik x'i kaydedilir
    $a = $Matches[1].Split(','); $vals = @($a | ForEach-Object { Eval-Expr $_ })
    if ($vals[4] -ne 0) { $script:V['notch.x'] = $vals[0]; $script:fillColors.Add($vals[4]) }
    # 280 genisliginde siyah fill = centik seridi silindi
    elseif ($vals[2] -eq 280) { $script:V['notch.x'] = -1 }
    return
  }
  # printh: seri porta giden ham bayt; sadece sabit "sayfa 1" bildirimine izin var (ESP hep page 1 sansin)
  if ($t -match '^printh\s+(.+)$') {
    if ($Matches[1] -ne '66 01 FF FF FF') { throw "unexpected printh '$($Matches[1])'" }
    $script:tx.Add($script:t); return
  }
  # xstr x,y,w,h,font,pco,bco,xcen,ycen,sta,"yazi": cizim, son yazi ve kutusu kaydedilir
  # (v4: kalici degil - Tick basinda ESP yenilemesi ve sayfa yuklemesi siler)
  if ($t -match '^xstr\s+([\d,]+),"([^"]*)"$') { $script:S['xstr'] = $Matches[2]; $script:S['xstrbox'] = $Matches[1]; $script:fillColors.Add([int]($Matches[1].Split(',')[5])); return }
  # vis bilesen,0/1: gorunurluk, sadece kaydedilir
  # Text: wmsg.txt="..." (\r satir sonu) - yalnizca kaydedilir
  if ($t -match '^(\w+)\.txt="([^"]*)"$') { $script:S[$Matches[1]] = $Matches[2]; if ($Matches[1] -eq 'lmtx') { $script:lmtxWrites++ }; return }
  # v5: metin islemleri - covx sayi,metin.txt,0,0 / a.txt+="x" / a.txt+=b.txt / a.txt=b.txt
  if ($t -match '^covx\s+(.+),(\w+)\.txt,0,0$') { $script:S[$Matches[2]] = [string](Eval-Expr $Matches[1]); return }
  if ($t -match '^(\w+)\.txt\+="([^"]*)"$') { $script:S[$Matches[1]] = [string]$script:S[$Matches[1]] + $Matches[2]; return }
  if ($t -match '^(\w+)\.txt\+=(\w+)\.txt$') { $script:S[$Matches[1]] = [string]$script:S[$Matches[1]] + [string]$script:S[$Matches[2]]; return }
  if ($t -match '^(\w+)\.txt=(\w+)\.txt$') { $script:S[$Matches[1]] = [string]$script:S[$Matches[2]]; if ($Matches[1] -eq 'lmtx') { $script:lmtxWrites++ }; return }
  # v5: wbo/lmtx icin vis yasak (tam sayfa yeniden cizim yapar)
  if ($t -match '^vis\s+(wbo|lmtx),') { throw "forbidden: '$t' (vis redraws the full-screen p0)" }
  if ($t -match '^vis\s+(\w+),([01])$') { $script:V["$($Matches[1]).vis"] = [int]$Matches[2]; return }
  if ($t -match '^([A-Za-z_][\w\.]*)\+\+$') { Set-Var $Matches[1] ((Get-Val $Matches[1]) + 1); return }
  if ($t -match '^([A-Za-z_][\w\.]*)--$')   { Set-Var $Matches[1] ((Get-Val $Matches[1]) - 1); return }
  if ($t -match '^([A-Za-z_][\w\.]*)\+=(.+)$') { $n = $Matches[1]; Set-Var $n ((Get-Val $n) + (Eval-Expr $Matches[2])); return }
  if ($t -match '^([A-Za-z_][\w\.]*)-=(.+)$')  { $n = $Matches[1]; Set-Var $n ((Get-Val $n) - (Eval-Expr $Matches[2])); return }
  if ($t -match '^([A-Za-z_][\w\.]*)=(.+)$')   { $n = $Matches[1]; Set-Var $n (Eval-Expr $Matches[2]); return }
  throw "unknown statement '$t'"
}
function Exec-Nodes($nodes) {
  foreach ($n in $nodes) {
    if ($null -ne $script:pageReq) { return }   # 'page' komutu kalan kodu iptal eder
    if ($n.type -eq 'if') {
      $done = $false
      foreach ($br in $n.branches) { if (Eval-Cond $br.cond) { Exec-Nodes $br.body; $done = $true; break } }
      if (-not $done -and $null -ne $n.else) { Exec-Nodes $n.else }
    } else { Exec-Stmt $n.text }
  }
}

# ---------------- compile all sources ----------------
$PRE = Compile 'degismeyen\preinit_common.txt'
$TW = @{}; $POST = @{}
$PREP = @{}
# v6: sayfa id -> kod dosyasi (dosya adlari eski numarali kaldi: p11_ign = page_ign, simdi id 5)
$filePf = @{ 1 = 'p01_overview'; 2 = 'p02_boost'; 3 = 'p03_lamda'; 4 = 'p04_oiltemp'; 5 = 'p11_ign'; 6 = 'p05_knock'; 7 = 'p06_oiltempe'; 8 = 'p07_clte'; 9 = 'p08_brake'; 10 = 'p09_oiler'; 11 = 'p10_cold'; 12 = 'p12_warn' }
foreach ($p in 1..12) { $pf = $filePf[$p]; $TW[$p] = Compile "${pf}_tm_warn.txt"; $POST[$p] = Compile "degismeyen\postinit_p$p.txt"; $PREP[$p] = Compile "${pf}_preinit.txt" }
$BTN = @{ 1 = (Compile 'degismeyen\b0_p1_overview.txt'); 2 = (Compile 'degismeyen\b0_p2_boost.txt'); 3 = (Compile 'degismeyen\b0_p3_lamda.txt'); 4 = (Compile 'degismeyen\b0_p4_oiltemp.txt'); 5 = (Compile 'degismeyen\b0_p11_ign.txt') }
$FADE = Compile 'tm_fadein.txt'
$ANIM = Compile 'page_splash_tm_anim.txt'; $SPOST = Compile 'page_splash_postinit.txt'
$MAXDIM = 80
# lmtx (Text) wbo kutusunun ustunde: sadece bu sayfalarda
$lmtxPages = 1, 3
# Kod icinde kullanilan tum renkler (fill/xstr) burada toplanir: 63488 kalmamali
$script:fillColors = New-Object System.Collections.Generic.List[int]
# v5: lmtx.txt yazim sayaci (gereksiz yeniden cizim / titreme testi)
$script:lmtxWrites = 0

# Program.s: 'int' bildirimleri + diger satirlar
$progRaw = Clean-Lines (Get-Content -LiteralPath (Join-Path $dir 'Program.s.txt') -Encoding UTF8)
function Reset-State {
  $script:V = @{ dp = 0; dim = 0; dims = 0; baud = 9600; recmod = 0; bkcmd = 2 }; $script:S = @{}
  $rest = New-Object System.Collections.Generic.List[string]
  foreach ($l in $progRaw) {
    if ($l -match '^int\s+(.+)$') {
      foreach ($d in $Matches[1].Split(',')) {
        $nm, $val = $d.Trim().Split('=')
        if ($nm.Length -gt 14) { throw "name too long: $nm" }
        if ($script:V.ContainsKey($nm)) { throw "duplicate: $nm" }
        $script:V[$nm] = [int]$val
      }
    } else { $rest.Add($l) }
  }
  $script:pageReq = $null
  Exec-Nodes (Compile-Text $rest.ToArray())
  if ($script:pageReq -ne 0) { throw "Program.s must end on page_splash" }
  $script:t = 0; $script:log = New-Object System.Collections.Generic.List[string]
  $script:maxK = 0
  # printh 66 01 FF FF FF gonderilen tick'ler
  $script:tx = New-Object System.Collections.Generic.List[int]
  $script:onTick = $null
}
# wbo kutusunda kullanicinin gordugu: lmtx yazisi, wbo degeri (x.xx), (kalici olmayan) xstr veya bos
function Lambda-Shown {
  $p = $script:V['dp']
  if ($lmtxPages -contains $p) { return [string]$script:S['lmtx'] }
  if ($script:V['wbo.vis'] -eq 1) { $w = [int]$script:V['wbo.val']; return ('{0}.{1:D2}' -f [Math]::Floor($w / 100), ($w % 100)) }
  if ($script:S['xstr']) { return $script:S['xstr'] }
  return ''
}
# overview/lamda: wbo ile lmtx ust uste; ikisinden tam olarak biri gorunur olmali ve yazi bos olmamali
function Check-LambdaBox($where) {
  $p = $script:V['dp']
  if ($lmtxPages -notcontains $p) { return }
  # v5: lmtx hep gorunur (vis yok), deger de lmtx'e yazilir
  if ($script:V['lmtx.vis'] -ne 1) { throw "${where}: lmtx hidden" }
  if ((Lambda-Shown) -eq '') { throw "${where}: lambda box blank" }
  $w = [int]$script:V['g_wbo']
  $want = @{ 0 = ('{0}.{1:D2}' -f [Math]::Floor($w / 100), ($w % 100)); 1 = 'WAIT'; 2 = 'ERR'; 3 = '-.--'; 4 = 'LEAN'; 5 = 'RICH' }[[int]$script:V['lst']]
  if ((Lambda-Shown) -ne $want) { throw "${where}: lst=$($script:V['lst']) but box shows '$(Lambda-Shown)' (want '$want')" }
}
function Load-Page($p) {
  foreach ($k in @($script:V.Keys)) { if ($k.Contains('.')) { $script:V.Remove($k) } }
  $script:V['dp'] = $p
  foreach ($c in $comps[$p]) { if ($c -notmatch '^b\d') { $script:V["$c.val"] = 0 } }
  $script:V['tm_fadein.tim'] = 50; $script:V['tm_fadein.en'] = 0; $script:V['tm_warn.en'] = 1
  if ($p -eq 12) { $script:V['p0.pic'] = 2 }
  # sayfa yuklenince Text bilesenleri editor degerine doner, xstr/fill cizimleri silinir
  $script:S = @{}
  # Editor'de her bilesen gorunur baslar; lmtx'i gizlemek Preinitialize'in isi
  $script:V['wbo.vis'] = 1
  if ($lmtxPages -contains $p) { $script:V['lmtx.vis'] = 1; $script:S['lmtx'] = '' }
  $script:pageReq = $null
  # sayfa en az %40 parlaklikta cizilir (ekran hic tamamen kararmaz)
  if ($script:V['dim'] -lt 40) { throw "page $p drawn at dim=$($script:V['dim'])" }
  Exec-Nodes $PREP[$p]
  # Preinitialize degerleri cizimden once geri yuklemeli: ekranda '0' gorunmez
  foreach ($c in $comps[$p]) { if ($c -notmatch '^b\d' -and $derived -notcontains $c -and $script:V["$c.val"] -ne $script:V["g_$c"]) { throw "page ${p}: $c not restored in Preinitialize" } }
  Check-LambdaBox "page $p Preinitialize"
  Exec-Nodes $POST[$p]
  if ($script:V['tm_fadein.tim'] -ne 50) { throw "tm_fadein.tim must be 50 on page $p" }
  # giris animasyonu: hizli calistir (tm_fadein), dim 80'e ulasmali (en yuksek 80), dims yazilmamali
  $dimsBefore = $script:V['dims']
  $n = 0; $script:lastIn = New-Object System.Collections.Generic.List[int]
  while ($script:V['tm_fadein.en'] -eq 1) { Exec-Nodes $FADE; $script:lastIn.Add($script:V['dim']); if ($script:V['dim'] -gt $MAXDIM) { throw "fade-in went above $MAXDIM" }; $n++; if ($n -gt 20) { throw "fadein never ends" } }
  if ($script:V['dim'] -ne $MAXDIM) { throw "fade ended at dim=$($script:V['dim'])" }
  if ($script:V['dims'] -ne $dimsBefore) { throw "tm_fadein wrote dims (EEPROM)" }
  $script:pageReq = $null
}
# cikis animasyonu (fout=1): tm_fadein ekrani %40'a indirip 'page fpage' yapar
function Run-FadeOut {
  if ($null -ne $script:pageReq -or $script:V['fout'] -ne 1) { return }
  if ($script:V['tm_fadein.en'] -ne 1) { throw "fout=1 but tm_fadein not running" }
  $dimsBefore = $script:V['dims']
  $n = 0; $script:lastOut = New-Object System.Collections.Generic.List[int]
  while ($null -eq $script:pageReq) {
    Exec-Nodes $FADE; $script:lastOut.Add($script:V['dim']); $n++
    if ($script:V['dim'] -lt 40) { throw "fade-out went below 40 (dim=$($script:V['dim']))" }
    if ($n -gt 20) { throw "fade-out never changes page" }
  }
  if ($script:V['dims'] -ne $dimsBefore) { throw "fade-out wrote dims (EEPROM)" }
}
function Follow-Page {
  Run-FadeOut
  if ($null -ne $script:pageReq) {
    $p = $script:pageReq; $script:log.Add("  t=$($script:t): page $($script:V['dp']) -> $p (alarm=$($script:V['alarm']), home=$($script:V['home']))")
    Load-Page $p
  }
}
function Press {
  $script:pageReq = $null
  Exec-Nodes $BTN[$script:V['dp']]
  if ($null -ne $script:pageReq) { throw "button must not change page directly" }
  $script:log.Add("  t=$($script:t): BUTTON on page $($script:V['dp'])")
  Follow-Page
}
# saglikli yag basinci 4.0 bar (aksi belirtilmedikce)
$base = @{ map = 150; oilp = 40; oilt = 85; iat = 30; wbo = 100; eth = 0; clt = 90; knock = 0; rpm = 3000; bsttgt = 150; lcorr = 100; wbotgt = 100; tps = 20; ign = 145; dwell = 320; batt = 140; cel = 0; emutemp = 60; baro = 100; pw = 500 }
function Tick($over, [int]$n = 1) {
  for ($j = 0; $j -lt $n; $j++) {
    $script:t++
    $inp = $base.Clone()
    $o = $over; if ($over -is [scriptblock]) { $o = & $over $script:t }
    foreach ($k in $o.Keys) { $inp[$k] = $o[$k] }
    # MCU tum isimleri gonderir, sadece mevcut sayfadaki bilesenler alir
    foreach ($c in $comps[$script:V['dp']]) { if ($inp.ContainsKey($c) -and $derived -notcontains $c) { $script:V["$c.val"] = $inp[$c] } }
    # ESP degerleri 50 ms'de bir yazar: alanlar yenilenir, onceki xstr cizimi silinir (kalici degil)
    $script:S.Remove('xstr'); $script:S.Remove('xstrbox')
    $prevA = $script:V['alarm']
    $script:pageReq = $null
    Exec-Nodes $TW[$script:V['dp']]
    if ($null -ne $script:pageReq) { throw "tm_warn must not change page directly" }
    Check-LambdaBox "t=$($script:t) page $($script:V['dp'])"
    if ($null -ne $script:onTick) { & $script:onTick }
    if ($script:V['kacc'] -gt $script:maxK) { $script:maxK = $script:V['kacc'] }
    if ($script:V['alarm'] -ne $prevA) { $script:log.Add("  t=$($script:t): alarm $prevA -> $($script:V['alarm']) (lim=$($script:V['lim']) c1=$($script:V['c1']) kacc=$($script:V['kacc']) wcode=$($script:V['wcode']) hold=$($script:V['hold']) snz=$($script:V['snz']))") }
    Follow-Page
  }
}
# -Warm: ekran 30 sn'den uzun suredir acik ve lambda gecerli (lwt=300, lst=0); varsayilan: yeni acilmis (WAIT)
function Start-On($p, [switch]$Warm) { Reset-State; if ($Warm) { $script:V['lwt'] = 300; $script:V['lst'] = 0; $script:V['lcand'] = 0 }; Load-Page 1; while ($script:V['dp'] -ne $p) { Press } }
# acilis: splash animasyonu sonuna kadar oynatilir, MCU her karede gizli clt'ye yazar
function Boot($clt) {
  Reset-State
  $script:V['dp'] = 0; $script:V['clt.val'] = 0; $script:V['v_frame.val'] = 0
  # logo bilesenleri: editordeki baslangic resmi = ilk kare, sayfa acilinca gorunur
  $logos = 'p_audi', 'p_ecu', 'p_gtech', 'p_hipo'
  for ($k = 0; $k -lt 4; $k++) { $script:V["$($logos[$k]).pic"] = 11 + 15 * $k; $script:V["$($logos[$k]).vis"] = 1 }
  $script:V['tm_anim.tim'] = 0; $script:V['tm_anim.en'] = 0
  $script:pageReq = $null   # Program.s 'page page_splash' istegi burada karsilandi
  Exec-Nodes $PRE; Exec-Nodes $SPOST
  if ($script:V['dim'] -ne $MAXDIM) { throw "splash must run at max brightness $MAXDIM" }
  foreach ($c in $logos) { if ($script:V["$c.vis"] -ne 0) { throw "$c visible at start" } }
  # her tick: gorunen logo ve resmi kaydedilir (logo bileseni gizliyken '-')
  $n = 0; $script:splashSeq = New-Object System.Collections.Generic.List[string]
  while ($null -eq $script:pageReq) {
    $script:V['clt.val'] = $clt
    Exec-Nodes $ANIM; $n++; if ($n -gt 400) { throw "splash never ends" }
    if ($null -eq $script:pageReq -and $script:V['dim'] -ne $MAXDIM) { throw "dim changed during splash" }
    $vis = @($logos | Where-Object { $script:V["$_.vis"] -eq 1 })
    if ($vis.Count -gt 1) { throw "two logos visible at tick $n" }
    if ($null -eq $script:pageReq) { if ($vis.Count -eq 1) { $c = $vis[0]; $script:splashSeq.Add("$c=$($script:V["$c.pic"])") } else { $script:splashSeq.Add('-') } }
  }
  foreach ($c in $logos) { if ($script:V["$c.vis"] -ne 0) { throw "$c still visible at end" } }
  if ($script:V['dim'] -ne 40) { throw "splash must hand over at dim 40 (got $($script:V['dim']))" }
  if ($script:V['dims'] -ne $MAXDIM) { throw "dims (EEPROM) must be $MAXDIM after splash (got $($script:V['dims']))" }
  $script:log.Add("  splash end after $n ticks x $($script:V['tm_anim.tim']) ms (clt=$clt): page 0 -> $($script:pageReq)")
  Load-Page $script:pageReq
}
function Report($name, $expect) {
  $s = "dp=$($script:V['dp']) alarm=$($script:V['alarm']) shown=$($script:V['shown']) home=$($script:V['home']) lim=$($script:V['lim']) c1=$($script:V['c1']) kacc=$($script:V['kacc']) maxKacc=$($script:maxK) wcode=$($script:V['wcode']) wmsg='$($script:S['wmsg'])' hold=$($script:V['hold']) snz=$($script:V['snz'])"
  Write-Output "== $name"
  Write-Output "   expect: $expect"
  foreach ($l in $script:log) { Write-Output $l }
  Write-Output "   end($($script:t) ticks): $s"
}

# ---------------- scenarios ----------------
Start-On 1; Tick @{ rpm = 3000; oilt = 85; oilp = 32 } 50
Report 'A rpm3000 oilt85 oilp32' 'no alarm, lim=30'

Start-On 1; Tick @{ rpm = 3000; oilt = 85; oilp = 26 } 8
Report 'A2 rpm3000 oilt85 oilp26' 'alarm 1 at t=5 (2.6 bar < 3.0 bar curve) -> page 9'

Start-On 1; Tick @{ rpm = 3000; oilt = 102; oilp = 26 } 50
Report 'B rpm3000 oilt102 oilp26' 'no alarm, lim=24'

Start-On 1; Tick @{ rpm = 3000; oilt = 102; oilp = 20 } 5
Report 'C rpm3000 oilt102 oilp20 (5 ticks, page 1)' 'alarm 1 at t=5 -> page 9'

Start-On 3; Tick @{ rpm = 3000; oilt = 102; oilp = 20 } 5
Report 'C2 same on page_lamda (oilp/oilt hidden there)' 'alarm 1 at t=5, home=3'

Start-On 2; Tick @{ rpm = 3000; oilt = 102; oilp = 20 } 20; Tick @{ rpm = 3000; oilt = 102; oilp = 26 } 30
Report 'D1 short fault on page_boost, recovered at t=21' 'release at t=35 (hold 30 from t=5) -> page 2'

Start-On 1; Tick @{ rpm = 3000; oilt = 102; oilp = 20 } 60; Tick @{ rpm = 3000; oilt = 102; oilp = 26 } 5
Report 'D2 long fault (60 ticks), recovered at t=61' 'release at t=61 (hold already 0) -> page 1'

Start-On 1; Tick { param($t) if ($t % 10 -eq 0) { @{ rpm = 4000; knock = 1 } } else { @{ rpm = 4000; knock = 0 } } } 200
Report 'E rpm4000 knock pulse every 10th tick' 'no alarm, kacc stays <=2'

Start-On 1; Tick @{ rpm = 4000; knock = 1 } 12
Report 'F rpm4000 knock constant 1' 'alarm 2 at t=10 -> page 5'
Start-On 1; Tick @{ rpm = 1500; knock = 1 } 100
Report 'G rpm1500 knock 1' 'no alarm, kacc=0'

Start-On 4; Tick @{ oilt = 140 } 10; Tick @{ oilt = 140; oilp = 10 } 10
Report 'H escalation on page_oiltemp: oilt 140, then oilp 10 from t=11' 'alarm 5 at t=5 -> p6, alarm 1 at t=15 -> p9, home=4'

Start-On 1; Tick @{ oilp = 20; oilt = 102 } 100
Report 'S1 lasting low oil pressure, no touch' 'alarm 1 at t=5 -> page 9 and stays there (no snooze, no jumps)'

# gostergeler (j0 cubugu 0..100, h0 hedef centigi, xlim esik)
function Gauge($name, $expect) { Write-Output "== $name"; Write-Output "   expect: $expect"
  Write-Output ("   got: j0={0} target={1} notch.x={2} xlim={3}" -f $script:V['j0.val'], $script:V['vtgt.val'], $script:V['notch.x'], $script:V['xlim.val']) }
Start-On 2; Tick @{ map = 152; bsttgt = 60 } 2;  Gauge 'G2 boost 152, target 60 rel + baro 100' 'j0=60 target=160 notch.x=197'
if ($script:V['btabs.val'] -ne 160) { throw "btabs (target row) must be baro+bsttgt=160, got $($script:V['btabs.val'])" }
Start-On 2; Tick @{ map = 300; bsttgt = 400 } 2;  Gauge 'G2b boost over range' 'j0=100 target=250 notch.x=298'
Start-On 3 -Warm; Tick @{ wbo = 95; wbotgt = 92 } 2;    Gauge 'G3 lambda 0.95/0.92' 'j0=41 target=92 notch.x=121'
Start-On 3 -Warm; Tick @{ wbo = 60; wbotgt = 50 } 2;    Gauge 'G3b lambda under range' 'j0=0 target=70 notch.x=20'
Start-On 4; Tick @{ oilt = 96 } 2;                Gauge 'G4 oil temp 96' 'j0=50'
Start-On 1; Tick @{ oilp = 10; oilt = 102 } 7;    Gauge 'G9 page 9 limit at 3000 rpm, 102 C' 'xlim=24'

Start-On 1; Tick @{ rpm = 3000; oilt = 85; oilp = 40; clt = 115 } 8
Report 'J coolant 115' 'alarm 3 at t=5 -> page 7'

Start-On 1; Tick @{ rpm = 0; oilp = 0 } 20
Report 'K engine off oilp 0' 'no alarm'

# motor soguk (ENGINE COLD, alarm 5): su 70 C'ye ulasana kadar kilitli, en dusuk oncelik
Start-On 1; Tick @{ clt = 40 } 30
Report 'W1 cold start, clt 40' 'alarm 6 at t=20 -> page 10, stays'

Start-On 3; Tick @{ clt = 40 } 30; Tick @{ clt = 70 } 25
Report 'W2 cold on page_lamda, clt 70 from t=31' 'alarm 6 at t=20, release at t=50 (hold) -> page 3, warm=1'

Start-On 1; Tick @{ clt = 40 } 30; Tick @{ clt = 72 } 25; Tick @{ clt = 65 } 50
Report 'W3 warmed up, then clt drops to 65' 'release at t=50, no alarm after (warm latch)'

Start-On 1; Tick @{ clt = 0 } 10; Tick @{ clt = 90 } 30
Report 'W4 no MCU data for 1 s at boot, warm engine' 'no alarm'

Start-On 1; Tick @{ clt = 40; oilp = 20; oilt = 85 } 30; Tick @{ clt = 40 } 20; Tick @{ clt = 75 } 40
Report 'W5 cold + low oil pressure, oilp ok from t=31, clt 75 from t=51' 'alarm 1 at t=5 -> p9, alarm 6 at t=35 -> p10, release at t=65 -> page 1'

# acilis karari (splash sonu): soguk motorda overview hic gorunmez
Boot 40; Tick @{ clt = 40 } 30
Report 'B1 cold boot, clt 40' 'splash -> page 10 directly, no page change after'

Boot 40; Tick @{ clt = 40 } 5; Tick @{ clt = 75 } 35
Report 'B2 cold boot, clt 75 from t=6' 'release at t=30 (hold from boot) -> page 1'

Boot 90; Tick @{ clt = 90 } 30
Report 'B3 warm boot, clt 90' 'splash -> page 1, no alarm'

Boot 0; Tick @{ clt = 90 } 40
Report 'B4 no data during splash, clt 90 after' 'splash -> page 10, release at t=30 -> page 1'

Boot 40; Tick @{ clt = 40; oilp = 20; oilt = 85 } 8
Report 'B5 cold boot + low oil pressure' 'splash -> page 10, alarm 1 at t=5 -> page 9'

# splash: 4 logo, her biri kendi bileseninde 15 kare acilir, 1.5 sn tam kalir, ayni karelerle kapanir
Boot 90
$q = $script:splashSeq
$full = @($q | Where-Object { $_ -match '=(25|40|55|70)$' }).Count
Write-Output "== SP splash frames"
Write-Output "   expect: 204 ticks (16.3 s); logo k tick 51k: in 11+15k..25+15k, full 19 ticks each (1.52 s), out 24+15k..11+15k, then 4 dark"
Write-Output ("   got   : ticks={0} fullTicks={1}" -f ($q.Count + 1), $full)
foreach ($k in 0..3) { Write-Output ("   logo {0}: {1}" -f $k, (($q[(51 * $k)..(51 * $k + 50)] | ForEach-Object { ($_ -split '=')[-1] }) -join ',')) }

# sayfa gecisi: ekran hic tamamen kararmaz (100 -> 40 -> yeni sayfa -> 100)
Start-On 1; Press
Write-Output "== FD fade transition (button 1 -> 2)"
Write-Output "   expect: out 60,40 -> page 2 drawn at 40, values restored before draw -> in 55,70,80"
Write-Output ("   got   : dp={0} out={1} in={2}" -f $script:V['dp'], ($script:lastOut -join ','), ($script:lastIn -join ','))
if (($script:lastOut -join ',') -ne '60,40' -or ($script:lastIn -join ',') -ne '55,70,80') { throw "FD fade sequence" }

# ESP'ye sayfa bildirimi: sadece "66 01 FF FF FF" (printh baska bir sey gonderirse yukarida hata atilir),
# her sayfa acilisinda bir kez ve aralarinda en fazla ~1 sn (splash'te 12 x 80 ms, sayfalarda 10 x 100 ms)
Boot 90; $splashTx = $script:tx.Count
Tick @{} 15; Press; Tick @{} 15; Press; Tick @{} 15; Press; Tick @{} 15; Press; Tick @{ rpm = 3000; oilp = 20 } 12
$gaps = @(); for ($k = 1; $k -lt $script:tx.Count; $k++) { $gaps += $script:tx[$k] - $script:tx[$k - 1] }
$maxGap = ($gaps | Measure-Object -Maximum).Maximum
Write-Output "== P1 page report to ESP"
Write-Output "   expect: only '66 01 FF FF FF'; sent during splash, on every page load (1,2,3,4,1,9) and at most every 10 ticks"
Write-Output ("   got   : splashReports={0} total={1} maxGapTicks={2} endPage={3}" -f $splashTx, $script:tx.Count, $maxGap, $script:V['dp'])
if ($splashTx -lt 10 -or $maxGap -gt 10) { throw "page report too rare" }

# page_ign (11): gezinme dongusu overview -> boost -> lamda -> oiltemp -> ign -> overview
Start-On 1; $nav = @(); for ($k = 0; $k -lt 5; $k++) { Press; $nav += $script:V['dp'] }
Write-Output "== N1 navigation loop with page_ign"
Write-Output "   expect: 2,3,4,5,1"
Write-Output ("   got   : {0}" -f ($nav -join ','))
if (($nav -join ',') -ne '2,3,4,5,1') { throw "nav loop wrong" }

# page_ign'de yag basinci alarmi: alarm sayfasi 9, bitince page_ign'e (home=11) donmeli
Start-On 5; Tick @{ rpm = 3000; oilt = 85; oilp = 20 } 10; Tick @{ rpm = 3000; oilt = 85; oilp = 40 } 30
Report 'I1 low oil pressure raised on page_ign' 'alarm 1 at t=5 -> page 10 (home=5), release at t=35 -> page 5'
if ($script:V['dp'] -ne 5 -or $script:V['home'] -ne 5) { throw "page_ign alarm did not return to page 5" }

# page_ign'de alarm yokken (alarm 0 -> 0) sayfa kendi kendine degismemeli
Start-On 5; Tick @{} 40
Report 'I2 page_ign idle' 'stays on page 5, no page change'
if ($script:V['dp'] -ne 5) { throw "page_ign left by itself" }

# ---------------- genel uyarilar (page_warn, alarm 4) ----------------
function WarnCase($name, $start, $over, $code, $msg) {
  # -Warm: lambda gecerli (ilk 30 sn WAIT sirasinda LEAN uyarisi bilerek yok)
  Start-On $start -Warm; Tick $over 12
  $ok = ($script:V['dp'] -eq 12 -and $script:V['wcode'] -eq $code -and $script:V['p0.pic'] -eq (72 + $code))
  $vis = @('wvn','wvx1','wvx2' | ? { $script:V["$_.vis"] -eq 1 }); $want = @{1='wvn';2='wvx2';3='wvx1';4='wvx1';5=$null;6='wvn';7='wvn'}[$code]
  if (($vis -join ',') -ne [string]$want) { throw "wrong value component visible for code ${code}: $($vis -join ',')" }
  if ($want) { $val = $script:V["$want.val"]; $src = @{1='map';2='wbo';3='batt';4='batt';6='emutemp';7='iat'}[$code]; if ($val -ne $over[$src]) { throw "value $want=$val expected $($over[$src])" }; Write-Output "   value: $want=$val" }
  Tick @{} 40
  $back = $script:V['dp']
  Write-Output ("== {0}" -f $name)
  Write-Output ("   expect: page 12 '{0}' (pic {2}) at t=10, back to page {1} after recovery" -f $msg, $start, (72 + $code))
  foreach ($l in $script:log) { Write-Output $l }
  Write-Output ("   got   : warnPage={0} p0.pic={1} back={2}" -f $ok, (72 + $code), $back)
  if (-not $ok -or $back -ne $start) { throw "warn case failed: $name" }
}
WarnCase 'X1 OVERBOOST map 190 > baro 100 + target 50 + 30'   2  @{ map = 190; bsttgt = 50 } 1 'OVERBOOST'
WarnCase 'X2 OVERBOOST map 245, no target yet'    1  @{ map = 245; bsttgt = 0 } 1 'OVERBOOST'
WarnCase 'X3 LEAN map 200 wbo 1.10 tgt 0.85'      3  @{ map = 200; bsttgt = 210; wbo = 110; wbotgt = 85 } 2 'LEAN\rUNDER BOOST'
WarnCase 'X4 BATTERY LOW 11.5 V at 3000 rpm'      4  @{ batt = 115 } 3 'BATTERY\rLOW'
WarnCase 'X5 VOLTAGE HIGH 15.8 V'                 5 @{ batt = 158 } 4 'VOLTAGE\rHIGH'
WarnCase 'X6 CHECK ENGINE cel=4'                  1  @{ cel = 4 } 5 'CHECK\rENGINE'
WarnCase 'X7 ECU TEMP 85'                         1  @{ emutemp = 85 } 6 'ECU TEMP\rHIGH'
WarnCase 'X8 INTAKE AIR 65'                       2  @{ iat = 65 } 7 'INTAKE AIR\rHOT'

Start-On 1; Tick @{ map = 200; bsttgt = 0 } 30
Report 'X9 map 200 with bsttgt=0 (startup)' 'no alarm (only absolute 240 limit without target)'
if ($script:V['alarm'] -ne 0) { throw "X9" }
Start-On 1 -Warm; Tick @{ map = 200; wbo = 110; wbotgt = 0; bsttgt = 210 } 30
Report 'X10 lean check without target (wbotgt=0)' 'no alarm'
if ($script:V['alarm'] -ne 0) { throw "X10" }
Start-On 1; Tick @{ rpm = 0; oilp = 0; batt = 110 } 30
Report 'X11 battery 11.0 V with engine off' 'no alarm'
if ($script:V['alarm'] -ne 0) { throw "X11" }
Start-On 1; Tick @{ map = 190; bsttgt = 50 } 9; Tick @{} 20
Report 'X12 overboost only 0.9 s' 'no alarm'
if ($script:V['alarm'] -ne 0) { throw "X12" }
Start-On 1; Tick @{ iat = 65 } 12; Tick @{ iat = 65; clt = 115 } 8
if ($script:V['p0.pic'] -ne $null) { }
Report 'X13 intake hot (page_warn), then coolant 115 from t=13' 'alarm 4 at t=10 -> p12, alarm 3 at t=17 -> p8'
if ($script:V['dp'] -ne 8) { throw "X13" }
Start-On 4; Tick @{ iat = 65; oilt = 140 } 15
Report 'X14 intake hot + oil temp 140 (page_oiltemp)' 'warning (4) outranks oil temp (5): page 12, home=4'
if ($script:V['dp'] -ne 12 -or $script:V['home'] -ne 4) { throw "X14" }

Start-On 1; Tick @{ map = 175; bsttgt = 50 } 30
Report 'X15 map 175 <= baro 100 + target 50 + 30' 'no alarm'
if ($script:V['alarm'] -ne 0) { throw "X15" }

Start-On 1; Tick @{ rpm = 3000; batt = 0 } 30
Report 'X16 rpm 3000 before any batt data (batt=0)' 'no alarm'
if ($script:V['alarm'] -ne 0) { throw "X16" }


# ================= v4: lambda durumu (lst / lmtx), parlaklik 85, renkler =================
function Ok($name, $expect, $got, [bool]$pass) {
  Write-Output "== $name"; Write-Output "   expect: $expect"; Write-Output "   got   : $got"
  if (-not $pass) { throw "FAILED: $name" }
}
# kutudaki yazinin tick tick kaydi
function Track { $script:seen = New-Object System.Collections.Generic.List[string]; $script:onTick = { $script:seen.Add("$($script:t)=$(Lambda-Shown)") } }
function Changes { $c = 0; $prev = $null; foreach ($s in $script:seen) { $v = ($s -split '=', 2)[1]; if ($null -ne $prev -and $v -ne $prev) { $c++ }; $prev = $v }; $c }
function FirstTick($val) { foreach ($s in $script:seen) { $a = $s -split '=', 2; if ($a[1] -eq $val) { return [int]$a[0] } }; -1 }

# L1: acilistan sonraki ilk 30 sn WAIT (rpm ne olursa olsun), sonra marsta (rpm 250, pw 800, wbo 0.95) deger
Boot 90
$atLoad = Lambda-Shown
Track
Tick { param($t) @{ rpm = @(0, 250, 3000)[$t % 3]; pw = 800; wbo = 95 } } 139
$allWait = @($script:seen | Where-Object { ($_ -split '=', 2)[1] -ne 'WAIT' }).Count -eq 0
Tick @{ rpm = 250; pw = 800; wbo = 95; oilp = 0 } 10
$sw = FirstTick '0.95'
Ok 'L1 boot: WAIT for 30 s regardless of rpm, then value while cranking' 'WAIT at page draw and t=1..141 (lwt starts at 160 = splash pre-counted), 0.95 from t=142' "atLoad='$atLoad' allWait(1..139)=$allWait first0.95=t$sw end='$(Lambda-Shown)' dp=$($script:V['dp'])" ($atLoad -eq 'WAIT' -and $allWait -and $sw -eq 142 -and (Lambda-Shown) -eq '0.95')

# L1b: page_lamda WAIT sirasinda cubuk ve centik bos
Start-On 3; Track; Tick @{ wbo = 95; wbotgt = 92 } 50
Ok 'L1b page_lamda during WAIT' "box 'WAIT', j0=0, no notch drawn" "box='$(Lambda-Shown)' j0=$($script:V['j0.val']) notch.x=$($script:V['notch.x']) vtgt=$($script:V['vtgt.val'])" ((Lambda-Shown) -eq 'WAIT' -and $script:V['j0.val'] -eq 0 -and $null -eq $script:V['notch.x'] -and $script:V['vtgt.val'] -eq 0)

# L2: 30 sn sonra kontak acik, motor duruyor (rpm 0, pw 0) -> -.--
Start-On 1; Tick @{} 305; $before = Lambda-Shown
Track; Tick @{ rpm = 0; pw = 0; oilp = 0 } 10
Ok 'L2 after 30 s, rpm=0 pw=0 (ignition on, engine off)' "1.00 before, '-.--' from 3rd tick, no alarm" "before='$before' first-.--=t$((FirstTick '-.--') - 305) end='$(Lambda-Shown)' alarm=$($script:V['alarm'])" ($before -eq '1.00' -and (FirstTick '-.--') -eq 308 -and (Lambda-Shown) -eq '-.--' -and $script:V['alarm'] -eq 0)

# L3: surus sirasinda yakit kesme (pw=0), ESP wbo'yu her tick farkli yazarken yazi kalici
Start-On 1 -Warm; Track
Tick { param($t) @{ pw = 0; wbo = @(189, 100, 120)[$t % 3] } } 40
$after3 = @($script:seen | Select-Object -Skip 2 | Where-Object { ($_ -split '=', 2)[1] -ne '-.--' }).Count
Ok 'L3 fuel cut pw=0 while wbo.val changes every tick' "'-.--' from t=3 and stays (Text component, not xstr)" "first-.--=t$(FirstTick '-.--') nonDashAfter=$after3 xstrUsed=$($script:S.ContainsKey('xstr'))" ((FirstTick '-.--') -eq 3 -and $after3 -eq 0 -and -not $script:S.ContainsKey('xstr'))

# L4 / L5 / L6: LEAN, RICH, ERR
Start-On 1 -Warm; Track; Tick @{ pw = 500; wbo = 189 } 20
Ok 'L4 pw=500 wbo=189' "'LEAN' from t=3" "first=t$(FirstTick 'LEAN') end='$(Lambda-Shown)' changes=$(Changes)" ((FirstTick 'LEAN') -eq 3 -and (Lambda-Shown) -eq 'LEAN' -and (Changes) -eq 1)
Start-On 1 -Warm; Track; Tick @{ wbo = 60 } 20
Ok 'L5 wbo=60' "'RICH' from t=3" "first=t$(FirstTick 'RICH') end='$(Lambda-Shown)'" ((FirstTick 'RICH') -eq 3 -and (Lambda-Shown) -eq 'RICH')
Start-On 1 -Warm; Track; Tick @{ cel = 8 } 9; $e9 = Lambda-Shown; Tick @{ cel = 8 } 5; $onWarn = "dp=$($script:V['dp']) wcode=$($script:V['wcode']) lst=$($script:V['lst'])"
$okWarn = ($script:V['dp'] -eq 12 -and $script:V['wcode'] -eq 5 -and $script:V['lst'] -eq 2)
Tick @{} 40
Ok 'L6 cel=8 (ERR_WBO)' "'ERR' from t=3 (t=9 still ERR), CHECK ENGINE page at t=10 with lst=2, back to page 1 showing 1.00 after recovery" "first=t$(FirstTick 'ERR') t9='$e9' warn: $onWarn back: dp=$($script:V['dp']) box='$(Lambda-Shown)'" ((FirstTick 'ERR') -eq 3 -and $e9 -eq 'ERR' -and $okWarn -and $script:V['dp'] -eq 1 -and (Lambda-Shown) -eq '1.00')
Start-On 1 -Warm; Track; Tick @{ cel = 4; wbo = 95 } 8
Ok 'L6b cel=4 (other EMU error, bit 3 clear)' "value 0.95 (not ERR)" "box='$(Lambda-Shown)' lst=$($script:V['lst'])" ((Lambda-Shown) -eq '0.95' -and $script:V['lst'] -eq 0)

# L7: 1.59 / 1.60 arasi hizli gidip gelme: titreme yok
Start-On 1 -Warm; Track
Tick { param($t) @{ wbo = @(159, 160)[$t % 2] } } 60
Tick { param($t) @{ wbo = @(159, 159, 160, 160)[$t % 4] } } 60
$flap1 = @($script:seen | Where-Object { ($_ -split '=', 2)[1] -eq 'LEAN' }).Count; $ls1 = $script:V['lsh']
Track; Tick @{ wbo = 160 } 3; $lean3 = Lambda-Shown
Track; Tick { param($t) @{ wbo = @(159, 160)[$t % 2] } } 60; Tick { param($t) @{ wbo = @(159, 159, 160, 160)[$t % 4] } } 60
$flap2 = @($script:seen | Where-Object { ($_ -split '=', 2)[1] -ne 'LEAN' }).Count
Ok 'L7 wbo flapping 159/160 (1- and 2-tick periods)' "value never replaced by LEAN while flapping from value; steady 160 -> LEAN at 3rd tick; flapping from LEAN keeps LEAN" "LEANwhileFlapping=$flap1 lsh=$ls1 steady160@3='$lean3' nonLEANwhileFlapping=$flap2" ($flap1 -eq 0 -and $ls1 -eq 0 -and $lean3 -eq 'LEAN' -and $flap2 -eq 0)

# L8: sayfa degisince durum korunur; page_lamda cubuk/centik sadece lst==0 iken
Start-On 1 -Warm; Tick @{ wbo = 189 } 5
Press; Tick @{ wbo = 189 } 3; Press
$lamLoad = "box='$(Lambda-Shown)' j0=$($script:V['j0.val']) notch.x=$($script:V['notch.x'])"
$okLoad = ($script:V['dp'] -eq 3 -and (Lambda-Shown) -eq 'LEAN' -and $script:V['j0.val'] -eq 0 -and $null -eq $script:V['notch.x'])
Tick @{ wbo = 189 } 5; $okStay = (Lambda-Shown) -eq 'LEAN'
Tick @{ wbo = 95 } 4; $val = "box='$(Lambda-Shown)' j0=$($script:V['j0.val']) notch.x=$($script:V['notch.x'])"
$okVal = ((Lambda-Shown) -eq '0.95' -and $script:V['j0.val'] -eq 41 -and $script:V['notch.x'] -eq 159)
Tick @{ wbo = 95; pw = 0 } 4; $cut = "box='$(Lambda-Shown)' j0=$($script:V['j0.val']) notch.x=$($script:V['notch.x'])"
$okCut = ((Lambda-Shown) -eq '-.--' -and $script:V['j0.val'] -eq 0 -and $script:V['notch.x'] -eq -1)
$path = @(); for ($k = 0; $k -lt 3; $k++) { Tick @{ wbo = 95; pw = 0 } 2; Press; if ($lmtxPages -contains $script:V['dp']) { $path += "$($script:V['dp']):'$(Lambda-Shown)'" } else { $path += "$($script:V['dp'])" } }
$okBack = ($script:V['dp'] -eq 1 -and (Lambda-Shown) -eq '-.--')
Ok 'L8 page change keeps lambda state' "lamda drawn with LEAN, j0=0, no notch; 0.95 -> j0=41 notch.x=159; pw=0 -> '-.--', j0=0, notch cleared; overview drawn with '-.--'" "lamda@load: $lamLoad | value: $val | cut: $cut | nav: $($path -join ' ')" ($okLoad -and $okStay -and $okVal -and $okCut -and $okBack)

# L9: LEAN UNDER BOOST sadece gecerli olcumde
Start-On 1 -Warm; Tick @{ map = 180; wbotgt = 80; wbo = 95; pw = 500 } 12; $a1 = "dp=$($script:V['dp']) wcode=$($script:V['wcode'])"; $ok1 = ($script:V['dp'] -eq 12 -and $script:V['wcode'] -eq 2)
Start-On 1 -Warm; Tick @{ map = 180; wbotgt = 80; wbo = 95; pw = 0 } 30; $a2 = "dp=$($script:V['dp']) alarm=$($script:V['alarm']) box='$(Lambda-Shown)'"; $ok2 = ($script:V['alarm'] -eq 0 -and $script:V['dp'] -eq 1)
Start-On 1; Tick @{ map = 180; wbotgt = 80; wbo = 95; pw = 500 } 30; $a3 = "dp=$($script:V['dp']) alarm=$($script:V['alarm']) box='$(Lambda-Shown)'"; $ok3 = ($script:V['alarm'] -eq 0)
Start-On 1 -Warm; Tick @{ map = 180; wbotgt = 80; wbo = 189; pw = 500 } 12; $a4 = "dp=$($script:V['dp']) wcode=$($script:V['wcode'])"; $ok4 = ($script:V['dp'] -eq 12 -and $script:V['wcode'] -eq 2)
Ok 'L9 LEAN UNDER BOOST map=180 wbotgt=80 wbo=95' "pw=500 -> page_warn code 2; pw=0 -> none; during WAIT -> none; wbo=189 (LEAN state) pw=500 -> code 2" "pw500: $a1 | pw0: $a2 | WAIT: $a3 | LEAN state: $a4" ($ok1 -and $ok2 -and $ok3 -and $ok4)

# L10: parlaklik en fazla 80
Boot 90; $d1 = "dim=$($script:V['dim']) dims=$($script:V['dims'])"; Press; $d2 = "dim=$($script:V['dim']) in=$($script:lastIn -join ',') out=$($script:lastOut -join ',')"
Ok 'L10 brightness' 'after splash dim=80 dims=80; after page change dim=80 (in 55,70,80 / out 60,40)' "$d1 | $d2" ($script:V['dim'] -eq 80 -and $d1 -eq 'dim=80 dims=80')

# L11 (v5): kod icindeki renkler: saf kirmizi 63488; kaynak metinlerde 63680/24640 yok
$src = Get-ChildItem -LiteralPath $dir -Filter '*.txt' | ForEach-Object { $n = $_.Name; Select-String -LiteralPath $_.FullName -Pattern '63680|24640' | ForEach-Object { "${n}:$($_.LineNumber)" } }
$cols = @($script:fillColors | Sort-Object -Unique) -join ','
Ok 'L11 colours in code' 'fill colours drawn = 63488 only; no 63680/24640 in v5 code files' "fillColors=$cols oldInFiles=$(@($src).Count) $($src -join ' ')" ($cols -eq '63488' -and @($src).Count -eq 0)

# V1 (v5): deger lmtx'e "x.xx" bicimde yazilir; ayni deger tekrar gelince lmtx yeniden yazilmaz (titreme yok)
$res = @()
foreach ($pg in 1, 3) {
  Start-On $pg -Warm
  $shown = @(); foreach ($w in 95, 105, 120) { Tick @{ wbo = $w; pw = 500 } 4; $shown += (Lambda-Shown) }
  Tick @{ wbo = 105; pw = 500 } 4; $before = $script:lmtxWrites; Tick @{ wbo = 105; pw = 500 } 20; $extra = $script:lmtxWrites - $before
  Tick @{ wbo = 189; pw = 500 } 4; $lean = Lambda-Shown; Tick @{ wbo = 95; pw = 500 } 4; $back = Lambda-Shown
  $res += "p${pg}: $($shown -join ',') rewrites=$extra LEAN->'$lean' back->'$back'"
  $ok = (($shown -join ',') -eq '0.95,1.05,1.20' -and $extra -eq 0 -and $lean -eq 'LEAN' -and $back -eq '0.95')
  if (-not $ok) { break }
}
Ok 'V1 lambda value text in lmtx' 'p1/p3: 0.95,1.05,1.20; same value 20 ticks -> 0 rewrites; LEAN <-> 0.95' ($res -join ' | ') $ok

# T1 (v6): kisa sure trim EMU %100 tabanli gelir (lcorr = %*10): 1070 -> lcx 70 (7.0), 970 -> -30 (-3.0), 1000 -> 0, veri yok (0) -> 0
$tr = @(); foreach ($lc in 1070, 970, 1000, 0) { Start-On 3 -Warm; Tick @{ lcorr = $lc } 2; $tr += "$lc->$($script:V['lcx.val'])" }
$pre = @(); foreach ($lc in 1070, 970) { Start-On 3 -Warm; Tick @{ lcorr = $lc } 2; for ($k = 0; $k -lt 5; $k++) { Press }; if ($script:V['dp'] -ne 3) { throw 'T1: not back on page 3' }; $pre += "$lc->$($script:V['lcx.val'])" }
Ok 'T1 short term trim offset' '1070->70 970->-30 1000->0 0->0; on page entry (Preinitialize) 1070->70 970->-30' "tick: $($tr -join ' ') | preinit: $($pre -join ' ')" (($tr -join ' ') -eq '1070->70 970->-30 1000->0 0->0' -and ($pre -join ' ') -eq '1070->70 970->-30')

# P2 (v6): yeni sayfa sirasi - her alarm dogru sayfaya gider ve geldigi veri sayfasina doner (page_ign = 5 dahil)
$res = @()
foreach ($c in @(@('oilp',@{ rpm = 3000; oilt = 85; oilp = 20 },10), @('knock',@{ rpm = 4000; knock = 1 },6), @('clt',@{ clt = 115 },8), @('oilt',@{ oilt = 140 },7))) {
  foreach ($hp in 1, 5) {
    Start-On $hp -Warm; Tick $c[1] 15; $open = $script:V['dp']; Tick @{} 60; $back = $script:V['dp']
    $res += "$($c[0])@${hp}: open=$open back=$back"
    if ($open -ne $c[2] -or $back -ne $hp) { throw "P2 $($c[0]) from ${hp}: open=$open (want $($c[2])) back=$back" }
  }
}
Start-On 5; Tick @{ clt = 40 } 30; $cold = $script:V['dp']; Tick @{ clt = 80 } 40; $res += "cold@5: open=$cold back=$($script:V['dp'])"; if ($cold -ne 11 -or $script:V['dp'] -ne 5) { throw 'P2 cold' }
Ok 'P2 alarm pages with new ids' 'oilp->10 knock->6 clt->8 oilt->7 cold->11; each returns to page 1 or 5 (ign)' ($res -join ' | ') $true

Write-Output ''
Write-Output 'ALL TESTS PASSED'
