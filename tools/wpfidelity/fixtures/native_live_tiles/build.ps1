param([string]$MSBuild = 'C:/Program Files (x86)/MSBuild/14.0/Bin/MSBuild.exe', [switch]$Wns)
$ErrorActionPreference = 'Stop'
# Default: the MPN app (ProductID 339bb894-...). -Wns: the same source with NotificationService="WNS"
# as a separate app (ProductID 6765cc08-..., spike S3). The XAP must carry the manifest as WMAppManifest.xml,
# and the SDK targets set its path unconditionally, so the WNS manifest is staged under obj/ and passed globally.
$variant = 'Mpn'
$manifest = 'Properties\WMAppManifest.xml'
if ($Wns) {
    $variant = 'Wns'
    $stage = Join-Path $PSScriptRoot 'obj\Wns\manifest'
    New-Item -ItemType Directory -Force $stage | Out-Null
    Copy-Item (Join-Path $PSScriptRoot 'Properties\WMAppManifest.Wns.xml') (Join-Path $stage 'WMAppManifest.xml') -Force
    $manifest = 'obj\Wns\manifest\WMAppManifest.xml'
}
& $MSBuild (Join-Path $PSScriptRoot 'LiveTilesReference.csproj') /t:Rebuild /p:Configuration=Release /p:Variant=$variant "/p:PathOfWMAppManifestRelativeToProject=$manifest" /nologo /verbosity:minimal
if ($LASTEXITCODE -ne 0) { throw "Native live tiles reference build failed ($variant)." }
