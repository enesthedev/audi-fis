<#
Contact sheet of selected pictures, scaled to half size (13.i-sized icons scaled up x4).
With -PreviewMissing, ids that have no PNG in -Dir but exist in -FallbackDir are recoloured
in memory and labelled "preview" (used for pics 91..99, which recolor.ps1 does not output).
#>
param(
    [Parameter(Mandatory)] [string]$Dir,
    [Parameter(Mandatory)] [string]$Out,
    [string]$FallbackDir,
    [switch]$PreviewMissing,
    [int[]]$Ids = (@(0, 15, 30, 45, 60, 75, 90) + (91..100)),
    [int]$Cols = 6
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'hmilib.ps1')
Add-Type -AssemblyName System.Drawing
$Dir = (Resolve-Path $Dir).Path
if ($FallbackDir) { $FallbackDir = (Resolve-Path $FallbackDir).Path }
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
$cw = 160; $ch = 210; $pad = 8; $lab = 18
$rows = [math]::Ceiling($Ids.Count / $Cols)
$W = $Cols * ($cw + $pad) + $pad; $H = $rows * ($ch + $lab + $pad) + $pad
$sheet = New-Object Drawing.Bitmap $W, $H
$g = [Drawing.Graphics]::FromImage($sheet)
$g.Clear([Drawing.Color]::FromArgb(128, 128, 128))
$g.InterpolationMode = 'HighQualityBicubic'
$font = New-Object Drawing.Font 'Segoe UI', 9
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("contact_{0}.png" -f [guid]::NewGuid())
$k = 0
foreach ($id in $Ids) {
    $f = Join-Path $Dir "pic_$id.png"; $label = "pic $id"
    if (-not (Test-Path $f) -and $PreviewMissing -and $FallbackDir) {
        $w = 0; $h = 0; $px = [Hmi]::LoadPng565((Join-Path $FallbackDir "pic_$id.png"), [ref]$w, [ref]$h)
        [Hmi]::SavePng([Hmi]::RecolorAll($px), $w, $h, $tmp); $f = $tmp; $label += " (preview)"
    }
    $x = $pad + ($k % $Cols) * ($cw + $pad); $y = $pad + [math]::Floor($k / $Cols) * ($ch + $lab + $pad)
    if (Test-Path $f) {
        $img = [Drawing.Image]::FromFile($f)
        if ($img.Width -lt 100) { $g.InterpolationMode = 'NearestNeighbor'; $dw = $img.Width * 4; $dh = $img.Height * 4 }
        else { $g.InterpolationMode = 'HighQualityBicubic'; $dw = $cw; $dh = [int]($img.Height * $cw / $img.Width) }
        $g.FillRectangle([Drawing.Brushes]::Black, $x, $y, $cw, $ch)
        $g.DrawImage($img, $x + [int](($cw - $dw) / 2), $y + [int](($ch - $dh) / 2), $dw, $dh)
        $img.Dispose()
    } else { $label += " (missing)" }
    $g.DrawString($label, $font, [Drawing.Brushes]::White, $x, $y + $ch + 1)
    $k++
}
$g.Dispose(); $sheet.Save($Out, [Drawing.Imaging.ImageFormat]::Png); $sheet.Dispose()
if (Test-Path $tmp) { Remove-Item $tmp }
"wrote $Out"
