param(
    [Parameter(Mandatory)] [string]$Hmi,
    [Parameter(Mandatory)] [string]$OutDir,
    [string]$MapCsv,
    [int[]]$Ids
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'hmilib.ps1')
$Hmi = (Resolve-Path $Hmi).Path
New-Item -ItemType Directory -Force $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
if ($MapCsv) { $MapCsv = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($MapCsv) }
$b = [IO.File]::ReadAllBytes($Hmi)
$pics = [Hmi]::PicMap($b)
$rows = @()
foreach ($p in $pics) {
    if ($Ids -and ($Ids -notcontains $p.Id)) { continue }
    $px = [Hmi]::ReadPixels($b, $p)
    [Hmi]::SavePng($px, $p.Width, $p.Height, (Join-Path $OutDir ("pic_{0}.png" -f $p.Id)))
    $rows += [pscustomobject]@{ id = $p.Id; entryname = $p.EntryName; offset = $p.Entry.Start; size = $p.Entry.Size; width = $p.Width; height = $p.Height }
}
if ($MapCsv) { $rows | Export-Csv -NoTypeInformation -Encoding UTF8 $MapCsv }
"extracted $($rows.Count) pictures to $OutDir"
