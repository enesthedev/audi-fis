# Minikss FIS v4: kod yapıştırma listesi

Temel dosya: `MinikssB5-v3-red.HMI` (22:07). Bu klasördeki kod, `-red.HMI` içindeki kodun birebir kopyası üzerine yapıldı. Kontrol edildi: 12 sayfanın tüm olayları ve Program.s, `v3-calisma\code` ile aynı.

Değişenler:
- Parlaklık 90 yerine 85.
- Lambda durum göstergesi: WAIT, ERR, -.--, LEAN, RICH.
- Koddaki kırmızı 63488 yerine 63680.

Bunların dışında her şey byte byte aynı kaldı. Aynı kalanlar:
- vuruntu integratörü,
- yağ basıncı kompanzasyonu,
- alarm öncelikleri,
- page_warn,
- fade (fpage/fout),
- `printh 66 01`,
- p1cnt.

**Her `.txt` dosyası ilgili olayın TAM metnidir.** Editor'de olayın içindeki her şeyi silip dosyanın tamamını yapıştır.

## 0. Sıra
1. `MinikssB5-v4.HMI` dosyasını aç. Resimleri yamalanmış kopya olmalı (`tools/patch_i.ps1`).
2. Program.s'i yapıştır.
3. page_splash'i yapıştır.
4. Sayfaları sırayla 1'den 12'ye kadar yapıştır. Her sayfada şu sırayı izle:
   1. bileşenleri ekle,
   2. renkleri değiştir,
   3. kodu yapıştır.
5. Derle. Önce `pw` / `lmtx` bileşenleri eklenmeli, yoksa "Invalid component" hatası çıkar.
6. Debug testlerini yap (bölüm 4).

## 1. Program.s
- **Olay:** Program.s. **Dosya:** `Program.s.txt`, tamamını değiştir.
- **Silinen:** `int fcut=0` ve açıklaması.
- **Eklenen:**
  - `int g_pw=0`
  - `int lwt=160` (splash ~16 sn önceden sayılmış; WAIT kontak açılışından ~30 sn sonra biter)
  - `int lst=1`
  - `int lcand=1`
  - `int ldb=0`
  - `int lsh=-1`
- **Değişen:** `dim=90` → `dim=85`.
- `int sys0=0,sys1=0,sys2=0` satırı yerinde kalıyor. Silinirse derleme bozulur.

## 2. page_splash (id 0)
| Olay | Dosya | Değişiklik |
|---|---|---|
| Postinitialize | `page_splash_postinit.txt` | `dim=90` → `dim=85` |
| tm_anim, Timer | `page_splash_tm_anim.txt` | `dims=90` → `dims=85`, açıklamalar |
| Preinitialize | değişmiyor | `dim=0` |

Bileşen ya da renk değişikliği yok.

## 3. Sayfa 1–12

### 3.1 Tüm sayfalarda (1–12) ortak
**Olay: tm_fadein, Timer.**
- **Dosya:** `tm_fadein.txt`. 12 sayfada aynı metin.
- **Değişiklik:** `if(dim>=85){ dim=85 ...}` olur.
- **Giriş:** 40 → 55 → 70 → 85.
- **Çıkış:** 85 → 65 → 45 → 40.

**Olay: tm_warn, Timer.** Dosya: `pNN_<ad>_tm_warn.txt`, aşağıdaki tabloya bak.

**Olay: sayfa Preinitialize.** Dosya: `pNN_<ad>_preinit.txt`.

**Değişmeyenler:** Postinitialize ve b0 Touch Press. Kopyaları `degismeyen\` klasöründe, sadece simülatör için duruyor. Postinitialize açıklamasında hâlâ "90'a yumuşak aç" yazıyor; bu yalnızca bir yorum, kodu etkilemez.

**Yeni bileşen: `pw` (Number).** 12 sayfanın HEPSİNE eklenecek:

| Özellik | Değer |
|---|---|
| objname | `pw` |
| type | Number |
| x, y, w, h | 200, 465, 15, 15 |
| font | 0 |
| sta | solid color |
| pco | 0 |
| bco | 0 |
| val | 0 |
| xcen, ycen | varsayılan |

Konum her sayfada boş:
- `rpm` 188,446'da duruyor ve y=460'ta bitiyor.
- Diğer gizli bileşenler x≤184 aralığında.
- ESP her 50 ms `pw.val` gönderir. tm_warn bu değeri `g_pw=pw.val` ile okur, Preinitialize de `pw.val=g_pw` ile geri yükler.

### 3.2 Sayfa tablosu
| id | Sayfa | tm_warn dosyası | Preinitialize dosyası | Eklenecek bileşen | Renk düzenlemeleri (Editor) |
|---|---|---|---|---|---|
| 1 | page_overview | `p01_overview_tm_warn.txt` | `p01_overview_preinit.txt` | pw, **lmtx** | map, oilp, oilt, iat, wbo, eth: pco 63488→63680 |
| 2 | page_boost | `p02_boost_tm_warn.txt` | `p02_boost_preinit.txt` | pw | map, oilt, iat, btabs: pco 63488→63680; **j0: pco 63488→63680, bco 24576→24640** |
| 3 | page_lamda | `p03_lamda_tm_warn.txt` | `p03_lamda_preinit.txt` | pw, **lmtx** | map, wbotgt, wbo, lcorr: pco 63488→63680; **j0: pco 63488→63680, bco 24576→24640** |
| 4 | page_oiltemp | `p04_oiltemp_tm_warn.txt` | `p04_oiltemp_preinit.txt` | pw | clt, tps, oilt, oilp: pco 63488→63680; **j0: pco 63488→63680, bco 24576→24640** |
| 5 | page_knock | `p05_knock_tm_warn.txt` | `p05_knock_preinit.txt` | pw | yok |
| 6 | page_oiltempe | `p06_oiltempe_tm_warn.txt` | `p06_oiltempe_preinit.txt` | pw | oilt: bco 63488→63680 |
| 7 | page_clte | `p07_clte_tm_warn.txt` | `p07_clte_preinit.txt` | pw | clt: bco 63488→63680 |
| 8 | page_brake | `p08_brake_tm_warn.txt` | `p08_brake_preinit.txt` | pw | yok |
| 9 | page_oiler | `p09_oiler_tm_warn.txt` | `p09_oiler_preinit.txt` | pw | oilp, xlim: bco 63488→63680 |
| 10 | page_cold | `p10_cold_tm_warn.txt` | `p10_cold_preinit.txt` | pw | oilp, clt, oilt: bco 63488→63680 |
| 11 | page_ign | `p11_ign_tm_warn.txt` | `p11_ign_preinit.txt` | pw | map, rpm, dwell, ign: pco 63488→63680; **j0: pco 63488→63680, bco 24576→24640** |
| 12 | page_warn | `p12_warn_tm_warn.txt` | `p12_warn_preinit.txt` | pw | wvn, wvx1, wvx2: bco 63488→63680 |

Renk listesi `-red.HMI` içindeki bütün bileşenler taranarak çıkarıldı: pco, bco ve diğer tüm 2 baytlık öznitelikler. Bu listenin dışında 63488 ya da 24576 değeri yok. page_warn **kodunda** 63488 yok; oradaki kırmızılar bileşen bco'su ve resim.

Koddaki renkler (dosyalarda zaten değişti):
- Boost ve lamda çentiği `fill sys0,186,2,8,63680`.
- Eski `xstr ...63488...` satırları silindi.

### 3.3 Yeni Text bileşeni `lmtx` (sadece overview ve lamda)
`wbo` kutusunun üstüne konacak. Bileşen `wbo`'dan SONRA eklenmeli, yani üstte (z-sırası) durmalı.

| Özellik | page_overview | page_lamda |
|---|---|---|
| objname | `lmtx` | `lmtx` |
| type | Text | Text |
| x, y, w, h | **180, 285, 84, 35** | **20, 97, 244, 80** |
| font | 1 (Audi Type 35px) | 2 (Audi Type 80px) |
| sta | solid color | solid color |
| pco | 63680 | 63680 |
| bco | 0 | 0 |
| xcen | **2 (sağ)** | **2 (sağ)** |
| ycen | 1 | 1 |
| txt | boş | boş |
| txt_maxl | 5 | 5 |
| isbr | 0 | 0 |

**Neden kutu wbo'dan geniş? Font ölçümü (genişlik, piksel):**

| Yazı | font 1 (35px) | font 2 (80px) |
|---|---|---|
| WAIT | 78 | 178 |
| LEAN | 74 | 170 |
| RICH | 70 | 162 |
| ERR | 55 | 128 |
| -.-- | 43 | 95 |
| 0.95 | 67 | 152 |

- **Overview:** wbo kutusu 69 px genişliğinde, yani WAIT, LEAN ve RICH sığmıyor. Kutu sola, x=180'e kadar uzatıldı. Sağ kenar 263'te, wbo ile aynı. "Lambda" etiketi x≈110'da bitiyor, 180–194 arası resimde boş.
- **Lamda:** 154 px'lik kutuya font 2 ile WAIT, LEAN ve RICH sığmıyor. Kutu x=20'ye kadar uzatıldı. Sağ kenar 263; y 97..176 aralığında resimde başka bir şey yok, "LAMBDA" etiketi y≈88'de, j0 y=180'de.
- **xcen=2:** plandaki değer 1'di. 2 seçildi çünkü wbo değeri ve eski "-.--" yazısı da sağa yaslıydı. Yazı, rakamların bittiği yerde (263) biter. İstenirse 1 yapılabilir; o zaman yazı geniş kutunun ortasına kayar.
- **Glif kontrolü:** font 0, 1 ve 2'nin üçünde de W, A, I, T, E, R, L, N, C, H, '-', '.' glifleri var ve hepsi mürekkepli (boş değil). Font 2 kullanılabilir.
- **Görünürlük:** Editor'de vis ayarı yok. lmtx'i Preinitialize kodu gizler ya da gösterir: `lsh=-1`, ardından gösterim bloğu çalışır.

## 4. Mantık özeti (lambda)
- **lwt:** her tm_warn tikinde (100 ms) 300'e kadar sayar. rpm'e bakılmaz, motor durunca sıfırlanmaz.
- **Aday durum (sys1):** her tikte öncelik sırasıyla seçilir. `sys0=g_cel&8` ayrı satırda hesaplanır.

| Öncelik | Koşul | sys1 | Ekranda |
|---|---|---|---|
| 1 | `lwt<300` | 1 | WAIT |
| 2 | `sys0!=0` | 2 | ERR |
| 3 | `g_pw==0` | 3 | -.-- |
| 4 | `g_wbo>=160` | 4 | LEAN |
| 5 | `g_wbo<65` | 5 | RICH |
| – | diğer | 0 | değer |

- **Titreme önlemi:** aday değişince `lcand=aday`, `ldb=0`. `lcand!=lst` olduğu her tikte ldb artar; 3 olunca `lst=lcand`. Yani aynı aday 3 tik üst üste sürmeli. 159/160 arasında gidip gelen değer durumu değiştirmez.
- **Gösterim (overview / lamda):** `if(lst!=lsh)` ise:
  - `lst==0` → `vis lmtx,0` + `vis wbo,1`,
  - diğer durumlar → `vis wbo,0` + `lmtx.txt=...` + `vis lmtx,1`.
- **page_lamda j0 ve çentik:** sadece `lst==0` iken çizilir. Diğer durumlarda `j0.val=0` olur ve çentik şeridi bir kez silinir (`vtgt.val=0`).
- **LEAN UNDER BOOST:** `g_wbo<189` koşulunun yerine iki ayrı `if(lst==0)` / `if(lst==4)` geldi; `||` kullanılmadı. Kod 12 sayfanın tm_warn'ında aynı.

## 5. Plandan küçük sapmalar ve dikkat edilecekler
1. **`int lst=1`, `int lcand=1`** (planda 0). Açılış zaten WAIT durumunda. lst=0 ile başlasaydı, splash'ten sonra ilk 0.3 sn wbo değeri (0.00) görünür, sonra WAIT'e geçerdi.
2. **Splash süresi WAIT'e dahil değil.** lwt yalnızca tm_warn'da sayar (talimat böyle). Splash yaklaşık 16 sn sürdüğü için WAIT, ekran açıldıktan yaklaşık **46 sn** sonra biter. Bu kısaltılabilir:
   - 30 sn kontak açılışından itibaren sayılsın istenirse: tm_anim'e `lwt+=1` eklenir (80 ms tik, yaklaşık 204 tik). Ya da Program.s'te `int lwt=160` yapılır (splash'in yaklaşık 16 sn'si önceden sayılmış olur).
   - **Karar: `int lwt=160` uygulandı** (kullanıcı: WAIT kontak açıldıktan sonraki 30 sn).
3. **`sys0=g_cel&8`:** Nextion Editor 1.6x bit AND'i destekler. Derleme hata verirse aynı sonucu veren yedek iki satır şu: `sys0=g_cel/8` ve `sys0=sys0%2`.
4. **`lsh=-1`:** negatif sabit. Program.s'te `int lsh=-1`, Preinitialize'da `lsh=-1` var. Derleyici kabul etmezse ikisi de `99` yapılabilir; herhangi bir geçersiz durum numarası olması yeterli.
5. **cel=8 (ERR_WBO):** mevcut kural (`g_cel!=0`) yüzünden 1 sn sonra CHECK ENGINE sayfası da açılır. Bu davranış v3 ile aynı ve değiştirilmedi. Overview'a dönünce ERR görünür.
6. **Donanımda kontrol edilecek:** `wbo` gizliyken ESP saniyede 20 kez `wbo.val` gönderiyor. Nextion gizli bileşeni yeniden çizmemeli, yani lmtx üstüne boyamamalı.
   - Simülatör bunu varsayıyor.
   - Debug'da ve ekranda bakılmalı: `wbo.val=189` sürekli gönderilirken LEAN yazısı kalmalı.
   - Silinirse lmtx'i wbo'nun yanına taşımak gerekir.

## 6. Simülatör
`powershell -ExecutionPolicy Bypass -File sim.ps1`. Bu klasördeki dosyaları olduğu gibi okur.

**v4 değişiklikleri:**
- `xstr` kalıcı değil: ESP her tik yazınca siliniyor, sayfa yüklenince de temizleniyor.
- `lmtx` ve `vis` modellendi. Her tikte ve her Preinitialize sonunda kontrol ediliyor:
  - wbo / lmtx ikilisinden tam olarak biri görünür olmalı,
  - kutu boş kalmamalı,
  - kutudaki yazı lst'e uymalı.
- `&` operatörü ve negatif sabit eklendi.
- Parlaklık en fazla 85.
- Kodda çizilen renkler toplanıyor; 63488 kalmadığı kontrol ediliyor.

**Testler:**
- Eski testlerin hepsi geçiyor.
- X3 (LEAN), X10, G3 ve G3b `-Warm` ile çalışır, yani ekran 30 sn'den beri açık sayılır. İlk 30 sn LEAN uyarısı bilerek yok.
- Eski FC1/FC3 (xstr "-.--") testleri kaldırıldı; yerlerine L1–L11 geldi.

| Test | Senaryo | Beklenen |
|---|---|---|
| L1 | Açılıştan sonraki ilk 30 sn, rpm 0/250/3000 | WAIT. t=302'de 0.95 (marş, pw 800) |
| L1b | page_lamda, WAIT sırasında | j0=0, çentik yok |
| L2 | 30 sn sonra rpm=0, pw=0 | -.-- |
| L3 | Yakıt kesme, wbo her tik değişiyor | -.-- kalıcı |
| L4 | pw=500, wbo=189 | LEAN |
| L5 | wbo=60 | RICH |
| L6 | cel=8 | ERR (page_warn'da da lst=2) |
| L6b | cel=4 | değer görünür, ERR değil |
| L7 | 159/160 titremesi | yazı değişmez |
| L8 | Sayfa değiştirip dönme | durum korunur; lamda j0 ve çentik kuralları |
| L9 | LEAN UNDER BOOST | pw=500 → uyarı; pw=0 → uyarı yok; WAIT'te uyarı yok |
| L10 | Parlaklık | dim=85, dims=85; fade 55,70,85 / 65,45,40 |
| L11 | Renkler | sadece 63680 |

**Kaynak üretimi:** `kaynak\build.ps1` (`kaynak\tm_warn_core.txt` ile birlikte) bütün `pNN_*` dosyalarını yeniden üretir.
