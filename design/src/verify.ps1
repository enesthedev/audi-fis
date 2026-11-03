# Checks the backgrounds: size, value boxes pure black, single hue (G=0), colour inventory, contrast.
$ErrorActionPreference = 'Stop'
$work = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Add-Type -AssemblyName System.Drawing
$boxes = @{
  91 = @(@(212,83,58,30),@(212,133,58,30),@(212,181,58,30),@(212,230,58,30),@(212,279,58,30),@(212,327,58,30))
  92 = @(@(21,106,132,81),@(156,142,66,30),@(210,228,58,30),@(210,279,58,30),@(210,329,58,30))
  93 = @(@(21,106,152,81),@(198,226,70,30),@(210,279,58,30),@(210,330,58,30))
  94 = @(@(21,106,132,81),@(156,120,22,23),@(210,227,58,30),@(210,278,58,30),@(210,327,58,30))
}
function Lum([int]$r,[int]$g,[int]$b){ $f={ param($c) $s=$c/255.0; if($s -le 0.04045){$s/12.92}else{[Math]::Pow(($s+0.055)/1.055,2.4)} }; 0.2126*(& $f $r)+0.7152*(& $f $g)+0.0722*(& $f $b) }
foreach ($id in 91..100) {
  $bmp = New-Object Drawing.Bitmap (Join-Path $work "design\bg\pic_$id.png")
  $bad = 0; $hues = @{}
  for ($y=0; $y -lt $bmp.Height; $y++) { for ($x=0; $x -lt $bmp.Width; $x++) { $c=$bmp.GetPixel($x,$y); if ($c.G -ne 0) { $bad++ }; $hues["$($c.R),$($c.B)"]=1 } }
  $nonBlack = 0
  if ($boxes.ContainsKey($id)) { foreach ($bx in $boxes[$id]) { for ($y=$bx[1]; $y -lt $bx[1]+$bx[3]; $y++) { for ($x=$bx[0]; $x -lt $bx[0]+$bx[2]; $x++) { $c=$bmp.GetPixel($x,$y); if ($c.R+$c.G+$c.B -ne 0) { $nonBlack++ } } } } }
  "pic_{0}: {1}x{2}  pixels with G>0: {3}  non-black px inside value boxes: {4}  distinct colours: {5}" -f $id,$bmp.Width,$bmp.Height,$bad,$nonBlack,$hues.Count
  $bmp.Dispose()
}
$ink = Lum 231 0 24; $k = 0.0
"contrast #E70018 (0xE003) on black: {0:N2}:1" -f (($ink+0.05)/0.05)
foreach ($t in 0.20,0.25,0.30,0.33,0.35) { $r5=[Math]::Round($t*28); $b5=[Math]::Round($t*3); $r=($r5*8)+[Math]::Floor($r5/4); $b=($b5*8)+[Math]::Floor($b5/4); $l=Lum $r 0 $b; "tint {0:P0} -> 0x{1:X4} ({2},0,{3}) on black {4:N2}:1, vs ink {5:N2}:1" -f $t,(($r5 -shl 11) -bor $b5),$r,$b,(($l+0.05)/0.05),(($ink+0.05)/($l+0.05)) }
