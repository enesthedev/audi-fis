# Colour statistics of pictures in an HMI (or of PNGs in a folder with -PngDir).
param([string]$Hmi, [string]$PngDir, [int[]]$Ids = (0..100), [int]$Top = 6)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'hmilib.ps1')
if ($Hmi) {
    $b = [IO.File]::ReadAllBytes((Resolve-Path $Hmi).Path)
    $pics = [Hmi]::PicMap($b)
    foreach ($id in $Ids) { $p = $pics[$id]; "pic {0,3} ({1,-6}) {2}" -f $id, $p.EntryName, [Hmi]::Stats([Hmi]::ReadPixels($b, $p), $Top) }
} else {
    $PngDir = (Resolve-Path $PngDir).Path
    foreach ($id in $Ids) {
        $f = Join-Path $PngDir "pic_$id.png"; if (-not (Test-Path $f)) { continue }
        $w = 0; $h = 0; $px = [Hmi]::LoadPng565($f, [ref]$w, [ref]$h)
        "pic {0,3} {1}" -f $id, [Hmi]::Stats($px, $Top)
    }
}
