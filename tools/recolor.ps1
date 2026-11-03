<#
Recolour maroon/red Nextion pictures to pure black + Audi red (#E0001B, RGB565 0xE003).

  t = clamp((V - 41) / (214 - 41), 0, 1)
    V = 8-bit red channel; if green/blue sit clearly above the red-family ramp
        (G > 24t+16 or B > 41t+16) V = max(R, Rec.601 luma) so grey/white detail is kept.
  out = t * (224,0,27), computed directly in 565 space as r5 = round(28t), b5 = round(3.375t)
        so t=1 is exactly 0xE003 and t=0 is 0x0000. PNGs are written with the exact
        565-expanded values, so they can be patched back without loss.

  bg 0x2800 (41,0,0) -> 0x0000 black; graphic 0xD0C5 (214,24,41) -> 0xE003;
  pure red 0xF800 -> 0xE003; black -> black; white -> 0xE003 (t=1).
  Anything darker than the old background (shadows 0x2000/0x1800) clamps to black;
  anything brighter than 0xD0C5 (glow highlights) clamps to Audi red.
#>
param(
    [Parameter(Mandatory)] [string]$InDir,
    [Parameter(Mandatory)] [string]$OutDir,
    [int[]]$Ids = ((0..90) + 100)
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'hmilib.ps1')
$InDir = (Resolve-Path $InDir).Path
New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$n = 0
foreach ($id in $Ids) {
    $src = Join-Path $InDir "pic_$id.png"
    if (-not (Test-Path $src)) { Write-Warning "missing $src"; continue }
    $w = 0; $h = 0
    $px = [Hmi]::LoadPng565($src, [ref]$w, [ref]$h)
    $out = [Hmi]::RecolorAll($px)
    [Hmi]::SavePng($out, $w, $h, (Join-Path $OutDir "pic_$id.png"))
    $n++
}
"recoloured $n pictures -> $OutDir"
