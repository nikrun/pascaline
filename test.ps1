<#
.SYNOPSIS
    Compiles and runs the Pascaline.Term unit tests (and builds the example).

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

Invoke-Fpc (Join-Path $Root 'examples/probe.pas')
Invoke-Fpc (Join-Path $Root 'tests/pascaline_term_tests.pas')

& (Join-Path $Out "pascaline_term_tests$ExeExt") --all --format=plain
if ($LASTEXITCODE -ne 0) { throw "tests failed (exit code $LASTEXITCODE)" }
