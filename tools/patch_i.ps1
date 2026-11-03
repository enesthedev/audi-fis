<#
Overwrite the pixel data of one picture (.i entry) of a Nextion .HMI IN PLACE.
  - picture id -> resource name via main.HMI resource list -> the single LIVE file-table entry
  - PNG must have exactly the picture's width/height (refuses otherwise)
  - writes w*h*2 bytes of little-endian RGB565 at entry.start+24; header and every other byte untouched
  - file length is never changed; the matching .is/.ib source copy is NOT updated
Example: .\patch_i.ps1 -Hmi ..\test\patchtest.HMI -Id 92 -Png ..\test\pic_92_recolored.png
#>
param(
    [Parameter(Mandatory)] [string]$Hmi,
    [Parameter(Mandatory)] [int]$Id,
    [Parameter(Mandatory)] [string]$Png
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'hmilib.ps1')
$Hmi = (Resolve-Path $Hmi).Path
$Png = (Resolve-Path $Png).Path
if ($Hmi -match 'Bozuk\.original') { throw "Refusing to patch the untouched backup: $Hmi" }

$b = [IO.File]::ReadAllBytes($Hmi)
$pics = [Hmi]::PicMap($b)
if ($Id -lt 0 -or $Id -ge $pics.Count) { throw "picture id $Id out of range 0..$($pics.Count - 1)" }
$p = $pics[$Id]
$w = 0; $h = 0
$px = [Hmi]::LoadPng565($Png, [ref]$w, [ref]$h)
if ($w -ne $p.Width -or $h -ne $p.Height) {
    throw ("size mismatch: pic {0} ({1}) is {2}x{3}, PNG is {4}x{5}" -f $Id, $p.EntryName, $p.Width, $p.Height, $w, $h)
}
$len = [int]$p.DataSize
$off = [long]$p.Entry.Start + 24
$end = $off + $len
if ($len -ne $px.Length * 2) { throw "internal: datasize $len != pixels*2" }
if ($end -gt ([long]$p.Entry.Start + [long]$p.Entry.Size) -or $end -gt $b.Length) { throw "pixel range exceeds entry/file" }

$data = New-Object byte[] $len
[Buffer]::BlockCopy([uint16[]]$px, 0, $data, 0, $len)   # little-endian on x86/x64
if (-not [BitConverter]::IsLittleEndian) { throw "big-endian host not supported" }

$before = (Get-Item $Hmi).Length
$fs = [IO.File]::Open($Hmi, 'Open', 'ReadWrite', 'None')
try { $fs.Seek($off, 'Begin') | Out-Null; $fs.Write($data, 0, $len) } finally { $fs.Close() }
if ((Get-Item $Hmi).Length -ne $before) { throw "file length changed!" }
"patched pic {0} ({1}, entry #{2}) bytes [{3}..{4}) = {5} bytes, {6}x{7}" -f $Id, $p.EntryName, $p.Entry.Index, $off, $end, $len, $w, $h
