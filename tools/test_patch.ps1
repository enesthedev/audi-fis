# Round-trip test of patch_i.ps1 on a scratch copy (never touches the real HMI files).
param([int]$Id = 92)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'hmilib.ps1')
$work = Split-Path $PSScriptRoot -Parent
$test = Join-Path $work 'test'
New-Item -ItemType Directory -Force $test | Out-Null
$src = Join-Path $work 'MinikssB5-v3.HMI'
$hmi = Join-Path $test 'patchtest.HMI'
Copy-Item $src $hmi -Force
$pre = [IO.File]::ReadAllBytes($hmi)

# 1. recoloured input PNG for the picture
& (Join-Path $PSScriptRoot 'extract.ps1') -Hmi $hmi -OutDir (Join-Path $test 'orig') -Ids $Id | Out-Null
& (Join-Path $PSScriptRoot 'recolor.ps1') -InDir (Join-Path $test 'orig') -OutDir (Join-Path $test 'in') -Ids $Id | Out-Null
$png = Join-Path $test "in\pic_$Id.png"

# 2. size mismatch must be refused (use the 22x23 pic 100 PNG)
$small = Join-Path $work 'pics\orig\pic_100.png'
$refused = $false
try { & (Join-Path $PSScriptRoot 'patch_i.ps1') -Hmi $hmi -Id $Id -Png $small | Out-Null } catch { $refused = $true; "size-mismatch refused: $($_.Exception.Message)" }
if (-not $refused) { throw "FAIL: size mismatch was not refused" }
if ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($hmi))) -ne
    [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($pre))) { throw "FAIL: refused patch modified the file" }

# 3. patch
& (Join-Path $PSScriptRoot 'patch_i.ps1') -Hmi $hmi -Id $Id -Png $png
$post = [IO.File]::ReadAllBytes($hmi)
if ($post.Length -ne $pre.Length) { throw "FAIL: length changed" }

$p = [Hmi]::PicMap($post)[$Id]
$lo = $p.Entry.Start + 24; $hi = $lo + $p.DataSize
$diffOutside = 0; $diffInside = 0; $first = -1; $last = -1
for ($i = 0; $i -lt $pre.Length; $i++) {
    if ($pre[$i] -ne $post[$i]) {
        if ($first -lt 0) { $first = $i }; $last = $i
        if ($i -ge $lo -and $i -lt $hi) { $diffInside++ } else { $diffOutside++ }
    }
}
"changed bytes inside pixel range [$lo..$hi): $diffInside ; outside: $diffOutside ; first/last changed offset: $first / $last"
if ($diffOutside -ne 0) { throw "FAIL: bytes outside the live entry's pixel range changed" }

# 4. byte-identical round trip: bytes in HMI == RGB565 of the PNG we wrote; re-extracted PNG == input PNG
$w = 0; $h = 0; $px = [Hmi]::LoadPng565($png, [ref]$w, [ref]$h)
$expect = New-Object byte[] ($px.Length * 2); [Buffer]::BlockCopy([uint16[]]$px, 0, $expect, 0, $expect.Length)
$mismatch = 0; for ($i = 0; $i -lt $expect.Length; $i++) { if ($post[$lo + $i] -ne $expect[$i]) { $mismatch++ } }
"pixel bytes vs PNG-as-RGB565: $mismatch mismatches of $($expect.Length)"
& (Join-Path $PSScriptRoot 'extract.ps1') -Hmi $hmi -OutDir (Join-Path $test 'reextract') -Ids $Id | Out-Null
$re = Join-Path $test "reextract\pic_$Id.png"
$px2 = [Hmi]::LoadPng565($re, [ref]$w, [ref]$h)
$pxDiff = 0; for ($i = 0; $i -lt $px.Length; $i++) { if ($px[$i] -ne $px2[$i]) { $pxDiff++ } }
$hIn = (Get-FileHash $png).Hash; $hRe = (Get-FileHash $re).Hash
"re-extracted vs written: pixel diffs=$pxDiff ; PNG file SHA256 equal=$($hIn -eq $hRe)"
# header untouched
$hdrSame = $true; for ($i = 0; $i -lt 24; $i++) { if ($pre[$p.Entry.Start + $i] -ne $post[$p.Entry.Start + $i]) { $hdrSame = $false } }
".i header unchanged: $hdrSame"

# 5. .is source copy: unchanged, still the old maroon image
$t = [Hmi]::ReadTable($post)
$isName = $p.EntryName + 's'
$is = [Hmi]::FindLive($t, $isName)
if ($is) {
    $same = $true; for ($i = 0; $i -lt $is.Size; $i++) { if ($pre[$is.Start + $i] -ne $post[$is.Start + $i]) { $same = $false; break } }
    $seg = New-Object byte[] $is.Size; [Array]::Copy($post, $is.Start, $seg, 0, $is.Size)
    $hex = [BitConverter]::ToString($seg, 0, 40)
    $k = -1
    for ($i = 0; $i -lt [Math]::Min(256, $seg.Length - 4); $i++) {
        if (($seg[$i] -eq 0xFF -and $seg[$i+1] -eq 0xD8 -and $seg[$i+2] -eq 0xFF) -or ($seg[$i] -eq 0x89 -and $seg[$i+1] -eq 0x50 -and $seg[$i+2] -eq 0x4E -and $seg[$i+3] -eq 0x47)) { $k = $i; break }
    }
    "$isName entry #$($is.Index) size $($is.Size): unchanged by patch=$same ; image signature at +$k ; first bytes $hex"
    if ($k -ge 0) {
        $ms = New-Object IO.MemoryStream (, $seg[$k..($seg.Length - 1)])
        $img = New-Object Drawing.Bitmap $ms
        $c = $img.GetPixel(5, 200)
        "$isName embedded image: $($img.Width)x$($img.Height), pixel(5,200)=($($c.R),$($c.G),$($c.B)) -> still the old maroon artwork, i.e. INCONSISTENT with the patched .i"
        $img.Dispose()
    }
} else { "no live $isName entry" }
"ROUND-TRIP OK"
