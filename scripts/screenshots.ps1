<#
.SYNOPSIS
    Renders the examples to SVG and PNG screenshots for the README, each in a
    dark and a light variant (<name>-dark.png, <name>-light.png).

.DESCRIPTION
    Builds the examples with nik, runs them with colors forced and a fixed width
    (so the result is the same on every run) and converts their ANSI output with
    freeze (https://github.com/charmbracelet/freeze), which must be on the PATH.
    The 16 ANSI colors of the default theme take their look from the palette of
    the freeze theme.

.EXAMPLE
    pwsh scripts/screenshots.ps1
    pwsh scripts/screenshots.ps1 -OutDir docs/images -Columns 100
#>
[CmdletBinding()]
param(
    [string]$OutDir = 'screenshots',
    [int]$Columns = 96,
    [string]$DarkTheme = 'github-dark',
    [string]$LightTheme = 'github'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$Root = Split-Path -Parent $PSScriptRoot
$Out = Join-Path $Root $OutDir
$Extension = if ($IsWindows) { '.exe' } else { '' }

if (-not (Get-Command freeze -ErrorAction SilentlyContinue)) {
    throw 'freeze not found. Install it with: go install github.com/charmbracelet/freeze@latest'
}

# Every screenshot is rendered twice: <name>-dark.* and <name>-light.*
$Variants = [ordered]@{ dark = $DarkTheme; light = $LightTheme }

# name, program, arguments (stderr is captured as well)
$Shots = @(
    @{ Name = 'markdown';  Program = 'examples/markdown/.nik/bin/markdown'; Arguments = @() },
    @{ Name = 'showcase';  Program = 'examples/showcase/.nik/bin/showcase'; Arguments = @() },
    @{ Name = 'cli-help';  Program = 'examples/cli/.nik/bin/greet';         Arguments = @('--help') },
    @{ Name = 'cli-error'; Program = 'examples/cli/.nik/bin/greet';         Arguments = @('helo') }
)

foreach ($example in 'cli', 'markdown', 'showcase') {
    nik build -m (Join-Path $Root "examples/$example")
    if ($LASTEXITCODE -ne 0) { throw "nik build failed for examples/$example" }
}

New-Item -ItemType Directory -Force -Path $Out | Out-Null

# Force colors and Unicode, fix the width: the programs detect these from the environment.
$env:FORCE_COLOR = '3'
$env:COLUMNS = "$Columns"
$env:LC_ALL = 'C.UTF-8'

foreach ($shot in $Shots) {
    $ansi = Join-Path $Out "$($shot.Name).ansi"
    $program = $null
    # Newer nik versions build into .nik/bin, older ones into bin.
    foreach ($dir in '.nik/bin', 'bin') {
        $candidate = Join-Path $Root ($shot.Program.Replace('/.nik/bin/', "/$dir/") + $Extension)
        if (Test-Path $candidate) { $program = $candidate; break }
    }
    if (-not $program) { throw "Built program not found for $($shot.Program)" }

    $ErrorActionPreference = 'Continue'
    & $program @($shot.Arguments) 2>&1 | ForEach-Object { "$_" } | Set-Content -Encoding utf8 $ansi
    $ErrorActionPreference = 'Stop'

    # freeze reads standard input when it is not a terminal, so the file goes in through the pipe.
    $text = Get-Content -Raw -Encoding utf8 $ansi
    foreach ($variant in $Variants.Keys) {
        foreach ($format in 'svg', 'png') {
            $text | freeze --language ansi --theme $Variants[$variant] --window --padding 20 `
                --output (Join-Path $Out "$($shot.Name)-$variant.$format")
            if ($LASTEXITCODE -ne 0) { throw "freeze failed for $($shot.Name)-$variant.$format" }
        }
    }
    Write-Host "Rendered $($shot.Name) (dark, light)"
}
