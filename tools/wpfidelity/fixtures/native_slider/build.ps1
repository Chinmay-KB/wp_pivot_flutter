param([string]$MSBuild = 'C:/Program Files (x86)/MSBuild/14.0/Bin/MSBuild.exe')
$ErrorActionPreference = 'Stop'
& $MSBuild (Join-Path $PSScriptRoot 'SliderReference.csproj') /t:Rebuild /p:Configuration=Release /nologo /verbosity:minimal
if ($LASTEXITCODE -ne 0) { throw 'Native Slider reference build failed.' }
