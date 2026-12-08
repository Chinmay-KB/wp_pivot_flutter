param([string]$MSBuild = 'C:/Program Files (x86)/MSBuild/14.0/Bin/MSBuild.exe', [switch]$Wns)
$ErrorActionPreference = 'Stop'
# Default: the MPN app (ProductID 339bb894-...). -Wns: the same source with NotificationService="WNS" (ProductID 6765cc08-..., spike S3).
$variant = if ($Wns) { 'Wns' } else { 'Mpn' }
& $MSBuild (Join-Path $PSScriptRoot 'LiveTilesReference.csproj') /t:Rebuild /p:Configuration=Release /p:Variant=$variant /nologo /verbosity:minimal
if ($LASTEXITCODE -ne 0) { throw "Native live tiles reference build failed ($variant)." }
