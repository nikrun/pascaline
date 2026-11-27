<#
.SYNOPSIS
    Generates the Unicode character width tables inside src/Pascaline.Text.pas
    (the region between the BEGIN GENERATED and END GENERATED markers).
    from the official Unicode Character Database.

.DESCRIPTION
    Inputs (downloaded from unicode.org):
      UnicodeData.txt     general categories Mn, Me, Cf  -> zero-width
      EastAsianWidth.txt  W and F                        -> wide (2 cells)
      emoji/emoji-data.txt
                          Emoji_Presentation             -> wide (2 cells)
                          Emoji                          -> emoji-capable (for U+FE0F)

    Run it again with a newer -UnicodeVersion to update the tables, then run
    test.ps1. The generated file is committed so that building the library
    never needs network access.

.EXAMPLE
    .\scripts\generate-tables.ps1
    .\scripts\generate-tables.ps1 -UnicodeVersion 16.0.0
#>
[CmdletBinding()]
param(
    [string]$UnicodeVersion = '16.0.0'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Root = Split-Path -Parent $PSScriptRoot
$SourceFile = Join-Path $Root 'src/Pascaline.Text.pas'
$Base = "https://www.unicode.org/Public/$UnicodeVersion/ucd"

function Get-UcdLines([string]$RelativePath) {
    $client = New-Object System.Net.WebClient
    $client.Encoding = [Text.Encoding]::UTF8
    $text = $client.DownloadString("$Base/$RelativePath")
    return $text -split "`r?`n"
}

function ConvertTo-Range([string]$Text) {
    $parts = $Text.Trim() -split '\.\.'
    $lo = [Convert]::ToInt32($parts[0], 16)
    $hi = if ($parts.Count -gt 1) { [Convert]::ToInt32($parts[1], 16) } else { $lo }
    return [pscustomobject]@{ Lo = $lo; Hi = $hi }
}

# Reads "RANGE ; PROPERTY # comment" files and returns the ranges of the wanted properties.
function Read-PropertyRanges([string[]]$Lines, [string[]]$Wanted) {
    $result = New-Object System.Collections.Generic.List[object]
    foreach ($line in $Lines) {
        $content = ($line -replace '#.*$', '').Trim()
        if ($content -eq '') { continue }
        $fields = $content -split ';'
        if ($fields.Count -lt 2) { continue }
        if ($Wanted -contains $fields[1].Trim()) {
            $result.Add((ConvertTo-Range $fields[0]))
        }
    }
    return $result
}

function Merge-Ranges($Ranges) {
    $sorted = @($Ranges | Sort-Object Lo, Hi)
    $merged = New-Object System.Collections.Generic.List[object]
    foreach ($range in $sorted) {
        if ($merged.Count -gt 0 -and $range.Lo -le $merged[$merged.Count - 1].Hi + 1) {
            if ($range.Hi -gt $merged[$merged.Count - 1].Hi) {
                $merged[$merged.Count - 1].Hi = $range.Hi
            }
        } else {
            $merged.Add([pscustomobject]@{ Lo = $range.Lo; Hi = $range.Hi })
        }
    }
    return $merged
}

function Format-Table([string]$Name, [string]$Comment, $Ranges) {
    $items = @($Ranges | ForEach-Object { '(Lo: ${0:X4}; Hi: ${1:X4})' -f $_.Lo, $_.Hi })
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("  { $Comment }")
    [void]$sb.AppendLine("  ${Name}: array[0..$($items.Count - 1)] of TCodePointRange = (")
    for ($i = 0; $i -lt $items.Count; $i += 4) {
        $chunk = $items[$i..([Math]::Min($i + 3, $items.Count - 1))]
        $sep = if ($i + 4 -lt $items.Count) { ',' } else { '' }
        [void]$sb.AppendLine('    ' + ($chunk -join ', ') + $sep)
    }
    [void]$sb.AppendLine('  );')
    return $sb.ToString()
}

Write-Host "Downloading UCD $UnicodeVersion ..."
$unicodeData = Get-UcdLines 'UnicodeData.txt'
$eastAsian   = Get-UcdLines 'EastAsianWidth.txt'
$emojiData   = Get-UcdLines 'emoji/emoji-data.txt'

# Zero width: Mn, Me, Cf (soft hyphen U+00AD stays one cell wide in terminals),
# plus Hangul Jamo medial vowels and final consonants.
$zero = New-Object System.Collections.Generic.List[object]
foreach ($line in $unicodeData) {
    if ($line -eq '') { continue }
    $f = $line -split ';'
    if (@('Mn', 'Me', 'Cf') -contains $f[2]) {
        $cp = [Convert]::ToInt32($f[0], 16)
        if ($cp -ne 0xAD) {
            $zero.Add([pscustomobject]@{ Lo = $cp; Hi = $cp })
        }
    }
}
$zero.Add([pscustomobject]@{ Lo = 0x1160; Hi = 0x11FF })
$zero.Add([pscustomobject]@{ Lo = 0xD7B0; Hi = 0xD7FF })

$wide = New-Object System.Collections.Generic.List[object]
$wide.AddRange((Read-PropertyRanges $eastAsian @('W', 'F')))
$wide.AddRange((Read-PropertyRanges $emojiData @('Emoji_Presentation')))

$emoji = Read-PropertyRanges $emojiData @('Emoji')

$zeroMerged  = Merge-Ranges $zero
$wideMerged  = Merge-Ranges $wide
$emojiMerged = Merge-Ranges $emoji

$block = @"
{ ---- BEGIN GENERATED: Unicode width tables ----
  Do not edit by hand. Regenerate with scripts/generate-tables.ps1.
  Source: Unicode Character Database $UnicodeVersion (https://www.unicode.org/Public/$UnicodeVersion/ucd/) }

const

"@ +
    (Format-Table 'ZeroWidthRanges' 'Mn, Me, Cf (except U+00AD) and Hangul Jamo medials/finals: occupy no cell' $zeroMerged) + "`n" +
    (Format-Table 'WideRanges' 'East Asian Width W/F and Emoji_Presentation: occupy two cells' $wideMerged) + "`n" +
    (Format-Table 'EmojiRanges' 'Emoji property: may be widened to two cells by U+FE0F' $emojiMerged) +
    "`n{ ---- END GENERATED ---- }"

$block = $block -replace "`r`n", "`n"

$source = [IO.File]::ReadAllText($SourceFile)
$pattern = '(?s)\{ ---- BEGIN GENERATED: Unicode width tables ----.*?\{ ---- END GENERATED ---- \}'
if (-not [regex]::IsMatch($source, $pattern)) {
    throw "Markers not found in $SourceFile. Expected a 'BEGIN GENERATED: Unicode width tables' ... 'END GENERATED' region."
}
$updated = [regex]::Replace($source, $pattern, { param($m) $block })
[IO.File]::WriteAllText($SourceFile, $updated, (New-Object Text.UTF8Encoding($false)))
Write-Host ("Updated {0} (zero: {1}, wide: {2}, emoji: {3} ranges)" -f $SourceFile, $zeroMerged.Count, $wideMerged.Count, $emojiMerged.Count)
