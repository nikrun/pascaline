<#
.SYNOPSIS
    Checks the layering and tier directory rules: a Pascaline unit may only use
    units of its own component or of a lower layer, and must live under its tier
    subdirectory (foundation, components, apps/<component>).

.DESCRIPTION
    The component is the second segment of the unit name (Pascaline.<Component>...).
    Edit $Allowed and $TierDir when a new component is added. Exits with code 1
    on violations.

.EXAMPLE
    .\scripts\check-layers.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$Root = Split-Path -Parent $PSScriptRoot
$SrcRoot = Join-Path $Root 'src'

# Component -> components it is allowed to use (besides itself). Lowest layer first.
$Allowed = [ordered]@{
    Term     = @()
    Text     = @()
    Core     = @('Term', 'Text')
    Style    = @('Core', 'Term', 'Text')
    Markdown = @('Style', 'Core', 'Term', 'Text')
    Console  = @('Style', 'Core', 'Term', 'Text')
    Cli      = @('Console', 'Markdown', 'Style', 'Core', 'Term', 'Text')
    Tui      = @('Style', 'Core', 'Term', 'Text')
}

# Expected relative directory under src/ for each component.
$TierDir = @{
    Term     = 'foundation'
    Text     = 'foundation'
    Core     = 'foundation'
    Style    = 'components'
    Markdown = 'components'
    Console  = 'apps/console'
    Cli      = 'apps/cli'
    Tui      = 'apps/tui'
}

function Remove-Comments([string]$Source) {
    $Source = [regex]::Replace($Source, '(?s)\(\*.*?\*\)', '')
    $Source = [regex]::Replace($Source, '(?s)\{.*?\}', '')
    $Source = [regex]::Replace($Source, '//[^\r\n]*', '')
    return $Source
}

$violations = New-Object System.Collections.Generic.List[string]

foreach ($file in Get-ChildItem $SrcRoot -Recurse -Filter 'Pascaline.*.pas') {
    $parts = $file.BaseName -split '\.'
    $component = $parts[1]
    if (-not $Allowed.Contains($component)) {
        $violations.Add("$($file.Name): unknown component '$component' (add it to scripts/check-layers.ps1)")
        continue
    }

    $relDir = ($file.DirectoryName.Substring($SrcRoot.Length).TrimStart('\', '/') -replace '\\', '/')
    if ($relDir -ne $TierDir[$component]) {
        $violations.Add("$($file.Name): expected in src/$($TierDir[$component]), found in src/$relDir")
    }

    $source = Remove-Comments ([IO.File]::ReadAllText($file.FullName))
    foreach ($clause in [regex]::Matches($source, '(?is)\buses\b(.*?);')) {
        foreach ($used in [regex]::Matches($clause.Groups[1].Value, 'Pascaline\.([A-Za-z0-9]+)')) {
            $target = $used.Groups[1].Value
            if ($target -ne $component -and $Allowed[$component] -notcontains $target) {
                $violations.Add("$($file.Name): component '$component' must not use '$target' ($($used.Value))")
            }
        }
    }
}

if ($violations.Count -gt 0) {
    $violations | ForEach-Object { Write-Error $_ -ErrorAction Continue }
    exit 1
}
Write-Host 'Layering OK'
