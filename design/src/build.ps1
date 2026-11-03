# Rebuilds WORK\design\bg\*.png and WORK\design\preview\*.png.  Usage: powershell -File build.ps1
$ErrorActionPreference = 'Stop'
$src  = $PSScriptRoot
$work = (Resolve-Path (Join-Path $src '..\..')).Path
Add-Type -AssemblyName System.Drawing
Add-Type -Path (Join-Path $src 'ZiFont.cs'), (Join-Path $src 'Canvas.cs'), (Join-Path $src 'Art.cs'), (Join-Path $src 'Design.cs') -ReferencedAssemblies System.Drawing
[Design]::Init($work)
[Design]::Build()
"built backgrounds and previews in $work\design"
