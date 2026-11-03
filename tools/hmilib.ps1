# Dot-source this to load the Hmi C# helper class.
if (-not ('Hmi' -as [type])) {
    Add-Type -Path (Join-Path $PSScriptRoot 'HmiLib.cs') -ReferencedAssemblies System.Drawing
}
