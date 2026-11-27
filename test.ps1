<#
.SYNOPSIS
    Checks layering, builds all examples and runs the unit tests.

.EXAMPLE
    .\test.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$Root = $PSScriptRoot
$Out  = Join-Path $Root '.out'
New-Item -ItemType Directory -Force -Path $Out | Out-Null

$ExeExt = if ($env:OS -eq 'Windows_NT') { '.exe' } else { '' }

function Invoke-Fpc([string]$Source) {
    & fpc -Mobjfpc -Fu"$Root/src" -FU"$Out" -FE"$Out" -vewn $Source
    if ($LASTEXITCODE -ne 0) { throw "fpc failed for $Source" }
}

& (Join-Path $Root 'scripts/check-layers.ps1')
if ($LASTEXITCODE -ne 0) { throw 'layering check failed' }

foreach ($example in Get-ChildItem (Join-Path $Root 'examples') -Filter '*.pas') {
    Invoke-Fpc $example.FullName
}
Invoke-Fpc (Join-Path $Root 'tests/Runner.pas')

& (Join-Path $Out "Runner$ExeExt") --all --format=plain
if ($LASTEXITCODE -ne 0) { throw "tests failed (exit code $LASTEXITCODE)" }
