{
  Pascaline.Text - Unicode- and ANSI-aware text primitives for Free Pascal.

  Everything a terminal layout needs to measure and shape text correctly:
    - UTF-8 decoding and encoding
    - display width in terminal cells (CJK and emoji take two, combining marks none)
    - ANSI escape sequences (colors, hyperlinks) are invisible and zero width
    - aligning, truncating and word-wrapping text without breaking styles

  Strings are UTF-8 encoded byte strings (the Free Pascal default string).
  Character width follows the Unicode Character Database (generated tables),
  plus the common grapheme rules terminals implement: zero width joiner
  sequences, skin tone modifiers, regional indicator pairs (flags) and the
  emoji presentation selector U+FE0F.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Text;

{$mode objfpc}{$H+}

interface

type
  { Dynamic array of UTF-8 text lines. }
  TTextLines = array of string;

const
  { `U+2026` HORIZONTAL ELLIPSIS in UTF-8, used as the default truncation marker. }
  DefaultEllipsis = #$E2#$80#$A6;

{ ---- UTF-8 ---------------------------------------------------------------- }

{ Returns the UTF-8 byte sequence for `CodePoint`. Invalid or surrogate values
  yield the replacement character `U+FFFD`. }
function EncodeUtf8(CodePoint: Cardinal): string;

{ Decodes the UTF-8 code point starting at 1-based `Index` and advances `Index`
  past it. Invalid, overlong, or truncated byte sequences yield `U+FFFD` and
  advance `Index` by one byte. }
function DecodeUtf8(const Value: string; var Index: Integer): Cardinal;

{ ---- Width ---------------------------------------------------------------- }

{ Context-free display width of `CodePoint` in terminal cells: `0`, `1`, or `2`.
  `TextWidth` additionally applies grapheme cluster rules such as ZWJ sequences,
  skin tone modifiers, regional indicator pairs, and `U+FE0F`. }
function CodePointWidth(CodePoint: Cardinal): Integer;

{ Returns the byte length of the ANSI escape sequence starting at 1-based `Index`,
  or `0` when no escape sequence begins there.

  Recognizes:
  * CSI sequences (`ESC [` ...) such as colors and cursor movement
  * OSC sequences (`ESC ]` ...) such as OSC 8 hyperlinks and window titles
  * DCS, APC, PM, and SOS control strings (`ESC P`, `ESC _`, `ESC ^`, `ESC X`)
  * Two-byte escape sequences (`ESC` followed by a single byte) }
function ScanAnsi(const Value: string; Index: Integer): Integer;

{ Removes all ANSI escape sequences recognized by `ScanAnsi` from `Value`,
  returning the plain visible text. }
function StripAnsi(const Value: string): string;

{ Returns the visible display width of `Value` in terminal cells. ANSI escape
  sequences and control characters (including tab and line feed) count `0`:
  expand tabs and split lines before measuring. Applies Unicode Character Database
  widths plus common terminal grapheme rules (ZWJ, skin tones, flags, `U+FE0F`). }
function TextWidth(const Value: string): Integer;

{ ---- Shaping -------------------------------------------------------------- }

{ Pads `Value` on the right with spaces to `Width` visible cells. Text already
  at least `Width` cells wide is returned unchanged. }
function AlignLeft(const Value: string; Width: Integer): string;

{ Pads `Value` on the left with spaces to `Width` visible cells. Text already
  at least `Width` cells wide is returned unchanged. }
function AlignRight(const Value: string; Width: Integer): string;

{ Centers `Value` within `Width` visible cells by padding both sides with spaces.
  Text already at least `Width` cells wide is returned unchanged. }
function AlignCenter(const Value: string; Width: Integer): string;

{ Shortens `Value` to at most `MaxWidth` visible cells and appends `Ellipsis`.
  Trailing ANSI escape sequences are preserved so styles opened before the cut
  still close cleanly. }
function TruncateText(const Value: string; MaxWidth: Integer;
  const Ellipsis: string = DefaultEllipsis): string;

{ Breaks `Value` into lines of at most `Width` visible cells.

  * Breaks at spaces; words wider than `Width` are broken by cell.
  * Existing `#10` line feeds and leading paragraph indentation are preserved; spaces at wrap breaks are dropped.
  * Active ANSI styles and OSC 8 hyperlinks are closed at the end of a wrapped line and reopened on the next line so each line renders independently. }
function WordWrap(const Value: string; Width: Integer): TTextLines;

implementation

type
  TCodePointRange = record
    Lo, Hi: Cardinal;
  end;

{ ---- BEGIN GENERATED: Unicode width tables ----
  Do not edit by hand. Regenerate with scripts/generate-tables.ps1.
  Source: Unicode Character Database 16.0.0 (https://www.unicode.org/Public/16.0.0/ucd/) }

const
  { Mn, Me, Cf (except U+00AD) and Hangul Jamo medials/finals: occupy no cell }
  ZeroWidthRanges: array[0..368] of TCodePointRange = (
    (Lo: $0300; Hi: $036F), (Lo: $0483; Hi: $0489), (Lo: $0591; Hi: $05BD), (Lo: $05BF; Hi: $05BF),
    (Lo: $05C1; Hi: $05C2), (Lo: $05C4; Hi: $05C5), (Lo: $05C7; Hi: $05C7), (Lo: $0600; Hi: $0605),
    (Lo: $0610; Hi: $061A), (Lo: $061C; Hi: $061C), (Lo: $064B; Hi: $065F), (Lo: $0670; Hi: $0670),
    (Lo: $06D6; Hi: $06DD), (Lo: $06DF; Hi: $06E4), (Lo: $06E7; Hi: $06E8), (Lo: $06EA; Hi: $06ED),
    (Lo: $070F; Hi: $070F), (Lo: $0711; Hi: $0711), (Lo: $0730; Hi: $074A), (Lo: $07A6; Hi: $07B0),
    (Lo: $07EB; Hi: $07F3), (Lo: $07FD; Hi: $07FD), (Lo: $0816; Hi: $0819), (Lo: $081B; Hi: $0823),
    (Lo: $0825; Hi: $0827), (Lo: $0829; Hi: $082D), (Lo: $0859; Hi: $085B), (Lo: $0890; Hi: $0891),
    (Lo: $0897; Hi: $089F), (Lo: $08CA; Hi: $0902), (Lo: $093A; Hi: $093A), (Lo: $093C; Hi: $093C),
    (Lo: $0941; Hi: $0948), (Lo: $094D; Hi: $094D), (Lo: $0951; Hi: $0957), (Lo: $0962; Hi: $0963),
    (Lo: $0981; Hi: $0981), (Lo: $09BC; Hi: $09BC), (Lo: $09C1; Hi: $09C4), (Lo: $09CD; Hi: $09CD),
    (Lo: $09E2; Hi: $09E3), (Lo: $09FE; Hi: $09FE), (Lo: $0A01; Hi: $0A02), (Lo: $0A3C; Hi: $0A3C),
    (Lo: $0A41; Hi: $0A42), (Lo: $0A47; Hi: $0A48), (Lo: $0A4B; Hi: $0A4D), (Lo: $0A51; Hi: $0A51),
    (Lo: $0A70; Hi: $0A71), (Lo: $0A75; Hi: $0A75), (Lo: $0A81; Hi: $0A82), (Lo: $0ABC; Hi: $0ABC),
    (Lo: $0AC1; Hi: $0AC5), (Lo: $0AC7; Hi: $0AC8), (Lo: $0ACD; Hi: $0ACD), (Lo: $0AE2; Hi: $0AE3),
    (Lo: $0AFA; Hi: $0AFF), (Lo: $0B01; Hi: $0B01), (Lo: $0B3C; Hi: $0B3C), (Lo: $0B3F; Hi: $0B3F),
    (Lo: $0B41; Hi: $0B44), (Lo: $0B4D; Hi: $0B4D), (Lo: $0B55; Hi: $0B56), (Lo: $0B62; Hi: $0B63),
    (Lo: $0B82; Hi: $0B82), (Lo: $0BC0; Hi: $0BC0), (Lo: $0BCD; Hi: $0BCD), (Lo: $0C00; Hi: $0C00),
    (Lo: $0C04; Hi: $0C04), (Lo: $0C3C; Hi: $0C3C), (Lo: $0C3E; Hi: $0C40), (Lo: $0C46; Hi: $0C48),
    (Lo: $0C4A; Hi: $0C4D), (Lo: $0C55; Hi: $0C56), (Lo: $0C62; Hi: $0C63), (Lo: $0C81; Hi: $0C81),
    (Lo: $0CBC; Hi: $0CBC), (Lo: $0CBF; Hi: $0CBF), (Lo: $0CC6; Hi: $0CC6), (Lo: $0CCC; Hi: $0CCD),
    (Lo: $0CE2; Hi: $0CE3), (Lo: $0D00; Hi: $0D01), (Lo: $0D3B; Hi: $0D3C), (Lo: $0D41; Hi: $0D44),
    (Lo: $0D4D; Hi: $0D4D), (Lo: $0D62; Hi: $0D63), (Lo: $0D81; Hi: $0D81), (Lo: $0DCA; Hi: $0DCA),
    (Lo: $0DD2; Hi: $0DD4), (Lo: $0DD6; Hi: $0DD6), (Lo: $0E31; Hi: $0E31), (Lo: $0E34; Hi: $0E3A),
    (Lo: $0E47; Hi: $0E4E), (Lo: $0EB1; Hi: $0EB1), (Lo: $0EB4; Hi: $0EBC), (Lo: $0EC8; Hi: $0ECE),
    (Lo: $0F18; Hi: $0F19), (Lo: $0F35; Hi: $0F35), (Lo: $0F37; Hi: $0F37), (Lo: $0F39; Hi: $0F39),
    (Lo: $0F71; Hi: $0F7E), (Lo: $0F80; Hi: $0F84), (Lo: $0F86; Hi: $0F87), (Lo: $0F8D; Hi: $0F97),
    (Lo: $0F99; Hi: $0FBC), (Lo: $0FC6; Hi: $0FC6), (Lo: $102D; Hi: $1030), (Lo: $1032; Hi: $1037),
    (Lo: $1039; Hi: $103A), (Lo: $103D; Hi: $103E), (Lo: $1058; Hi: $1059), (Lo: $105E; Hi: $1060),
    (Lo: $1071; Hi: $1074), (Lo: $1082; Hi: $1082), (Lo: $1085; Hi: $1086), (Lo: $108D; Hi: $108D),
    (Lo: $109D; Hi: $109D), (Lo: $1160; Hi: $11FF), (Lo: $135D; Hi: $135F), (Lo: $1712; Hi: $1714),
    (Lo: $1732; Hi: $1733), (Lo: $1752; Hi: $1753), (Lo: $1772; Hi: $1773), (Lo: $17B4; Hi: $17B5),
    (Lo: $17B7; Hi: $17BD), (Lo: $17C6; Hi: $17C6), (Lo: $17C9; Hi: $17D3), (Lo: $17DD; Hi: $17DD),
    (Lo: $180B; Hi: $180F), (Lo: $1885; Hi: $1886), (Lo: $18A9; Hi: $18A9), (Lo: $1920; Hi: $1922),
    (Lo: $1927; Hi: $1928), (Lo: $1932; Hi: $1932), (Lo: $1939; Hi: $193B), (Lo: $1A17; Hi: $1A18),
    (Lo: $1A1B; Hi: $1A1B), (Lo: $1A56; Hi: $1A56), (Lo: $1A58; Hi: $1A5E), (Lo: $1A60; Hi: $1A60),
    (Lo: $1A62; Hi: $1A62), (Lo: $1A65; Hi: $1A6C), (Lo: $1A73; Hi: $1A7C), (Lo: $1A7F; Hi: $1A7F),
    (Lo: $1AB0; Hi: $1ACE), (Lo: $1B00; Hi: $1B03), (Lo: $1B34; Hi: $1B34), (Lo: $1B36; Hi: $1B3A),
    (Lo: $1B3C; Hi: $1B3C), (Lo: $1B42; Hi: $1B42), (Lo: $1B6B; Hi: $1B73), (Lo: $1B80; Hi: $1B81),
    (Lo: $1BA2; Hi: $1BA5), (Lo: $1BA8; Hi: $1BA9), (Lo: $1BAB; Hi: $1BAD), (Lo: $1BE6; Hi: $1BE6),
    (Lo: $1BE8; Hi: $1BE9), (Lo: $1BED; Hi: $1BED), (Lo: $1BEF; Hi: $1BF1), (Lo: $1C2C; Hi: $1C33),
    (Lo: $1C36; Hi: $1C37), (Lo: $1CD0; Hi: $1CD2), (Lo: $1CD4; Hi: $1CE0), (Lo: $1CE2; Hi: $1CE8),
    (Lo: $1CED; Hi: $1CED), (Lo: $1CF4; Hi: $1CF4), (Lo: $1CF8; Hi: $1CF9), (Lo: $1DC0; Hi: $1DFF),
    (Lo: $200B; Hi: $200F), (Lo: $202A; Hi: $202E), (Lo: $2060; Hi: $2064), (Lo: $2066; Hi: $206F),
    (Lo: $20D0; Hi: $20F0), (Lo: $2CEF; Hi: $2CF1), (Lo: $2D7F; Hi: $2D7F), (Lo: $2DE0; Hi: $2DFF),
    (Lo: $302A; Hi: $302D), (Lo: $3099; Hi: $309A), (Lo: $A66F; Hi: $A672), (Lo: $A674; Hi: $A67D),
    (Lo: $A69E; Hi: $A69F), (Lo: $A6F0; Hi: $A6F1), (Lo: $A802; Hi: $A802), (Lo: $A806; Hi: $A806),
    (Lo: $A80B; Hi: $A80B), (Lo: $A825; Hi: $A826), (Lo: $A82C; Hi: $A82C), (Lo: $A8C4; Hi: $A8C5),
    (Lo: $A8E0; Hi: $A8F1), (Lo: $A8FF; Hi: $A8FF), (Lo: $A926; Hi: $A92D), (Lo: $A947; Hi: $A951),
    (Lo: $A980; Hi: $A982), (Lo: $A9B3; Hi: $A9B3), (Lo: $A9B6; Hi: $A9B9), (Lo: $A9BC; Hi: $A9BD),
    (Lo: $A9E5; Hi: $A9E5), (Lo: $AA29; Hi: $AA2E), (Lo: $AA31; Hi: $AA32), (Lo: $AA35; Hi: $AA36),
    (Lo: $AA43; Hi: $AA43), (Lo: $AA4C; Hi: $AA4C), (Lo: $AA7C; Hi: $AA7C), (Lo: $AAB0; Hi: $AAB0),
    (Lo: $AAB2; Hi: $AAB4), (Lo: $AAB7; Hi: $AAB8), (Lo: $AABE; Hi: $AABF), (Lo: $AAC1; Hi: $AAC1),
    (Lo: $AAEC; Hi: $AAED), (Lo: $AAF6; Hi: $AAF6), (Lo: $ABE5; Hi: $ABE5), (Lo: $ABE8; Hi: $ABE8),
    (Lo: $ABED; Hi: $ABED), (Lo: $D7B0; Hi: $D7FF), (Lo: $FB1E; Hi: $FB1E), (Lo: $FE00; Hi: $FE0F),
    (Lo: $FE20; Hi: $FE2F), (Lo: $FEFF; Hi: $FEFF), (Lo: $FFF9; Hi: $FFFB), (Lo: $101FD; Hi: $101FD),
    (Lo: $102E0; Hi: $102E0), (Lo: $10376; Hi: $1037A), (Lo: $10A01; Hi: $10A03), (Lo: $10A05; Hi: $10A06),
    (Lo: $10A0C; Hi: $10A0F), (Lo: $10A38; Hi: $10A3A), (Lo: $10A3F; Hi: $10A3F), (Lo: $10AE5; Hi: $10AE6),
    (Lo: $10D24; Hi: $10D27), (Lo: $10D69; Hi: $10D6D), (Lo: $10EAB; Hi: $10EAC), (Lo: $10EFC; Hi: $10EFF),
    (Lo: $10F46; Hi: $10F50), (Lo: $10F82; Hi: $10F85), (Lo: $11001; Hi: $11001), (Lo: $11038; Hi: $11046),
    (Lo: $11070; Hi: $11070), (Lo: $11073; Hi: $11074), (Lo: $1107F; Hi: $11081), (Lo: $110B3; Hi: $110B6),
    (Lo: $110B9; Hi: $110BA), (Lo: $110BD; Hi: $110BD), (Lo: $110C2; Hi: $110C2), (Lo: $110CD; Hi: $110CD),
    (Lo: $11100; Hi: $11102), (Lo: $11127; Hi: $1112B), (Lo: $1112D; Hi: $11134), (Lo: $11173; Hi: $11173),
    (Lo: $11180; Hi: $11181), (Lo: $111B6; Hi: $111BE), (Lo: $111C9; Hi: $111CC), (Lo: $111CF; Hi: $111CF),
    (Lo: $1122F; Hi: $11231), (Lo: $11234; Hi: $11234), (Lo: $11236; Hi: $11237), (Lo: $1123E; Hi: $1123E),
    (Lo: $11241; Hi: $11241), (Lo: $112DF; Hi: $112DF), (Lo: $112E3; Hi: $112EA), (Lo: $11300; Hi: $11301),
    (Lo: $1133B; Hi: $1133C), (Lo: $11340; Hi: $11340), (Lo: $11366; Hi: $1136C), (Lo: $11370; Hi: $11374),
    (Lo: $113BB; Hi: $113C0), (Lo: $113CE; Hi: $113CE), (Lo: $113D0; Hi: $113D0), (Lo: $113D2; Hi: $113D2),
    (Lo: $113E1; Hi: $113E2), (Lo: $11438; Hi: $1143F), (Lo: $11442; Hi: $11444), (Lo: $11446; Hi: $11446),
    (Lo: $1145E; Hi: $1145E), (Lo: $114B3; Hi: $114B8), (Lo: $114BA; Hi: $114BA), (Lo: $114BF; Hi: $114C0),
    (Lo: $114C2; Hi: $114C3), (Lo: $115B2; Hi: $115B5), (Lo: $115BC; Hi: $115BD), (Lo: $115BF; Hi: $115C0),
    (Lo: $115DC; Hi: $115DD), (Lo: $11633; Hi: $1163A), (Lo: $1163D; Hi: $1163D), (Lo: $1163F; Hi: $11640),
    (Lo: $116AB; Hi: $116AB), (Lo: $116AD; Hi: $116AD), (Lo: $116B0; Hi: $116B5), (Lo: $116B7; Hi: $116B7),
    (Lo: $1171D; Hi: $1171D), (Lo: $1171F; Hi: $1171F), (Lo: $11722; Hi: $11725), (Lo: $11727; Hi: $1172B),
    (Lo: $1182F; Hi: $11837), (Lo: $11839; Hi: $1183A), (Lo: $1193B; Hi: $1193C), (Lo: $1193E; Hi: $1193E),
    (Lo: $11943; Hi: $11943), (Lo: $119D4; Hi: $119D7), (Lo: $119DA; Hi: $119DB), (Lo: $119E0; Hi: $119E0),
    (Lo: $11A01; Hi: $11A0A), (Lo: $11A33; Hi: $11A38), (Lo: $11A3B; Hi: $11A3E), (Lo: $11A47; Hi: $11A47),
    (Lo: $11A51; Hi: $11A56), (Lo: $11A59; Hi: $11A5B), (Lo: $11A8A; Hi: $11A96), (Lo: $11A98; Hi: $11A99),
    (Lo: $11C30; Hi: $11C36), (Lo: $11C38; Hi: $11C3D), (Lo: $11C3F; Hi: $11C3F), (Lo: $11C92; Hi: $11CA7),
    (Lo: $11CAA; Hi: $11CB0), (Lo: $11CB2; Hi: $11CB3), (Lo: $11CB5; Hi: $11CB6), (Lo: $11D31; Hi: $11D36),
    (Lo: $11D3A; Hi: $11D3A), (Lo: $11D3C; Hi: $11D3D), (Lo: $11D3F; Hi: $11D45), (Lo: $11D47; Hi: $11D47),
    (Lo: $11D90; Hi: $11D91), (Lo: $11D95; Hi: $11D95), (Lo: $11D97; Hi: $11D97), (Lo: $11EF3; Hi: $11EF4),
    (Lo: $11F00; Hi: $11F01), (Lo: $11F36; Hi: $11F3A), (Lo: $11F40; Hi: $11F40), (Lo: $11F42; Hi: $11F42),
    (Lo: $11F5A; Hi: $11F5A), (Lo: $13430; Hi: $13440), (Lo: $13447; Hi: $13455), (Lo: $1611E; Hi: $16129),
    (Lo: $1612D; Hi: $1612F), (Lo: $16AF0; Hi: $16AF4), (Lo: $16B30; Hi: $16B36), (Lo: $16F4F; Hi: $16F4F),
    (Lo: $16F8F; Hi: $16F92), (Lo: $16FE4; Hi: $16FE4), (Lo: $1BC9D; Hi: $1BC9E), (Lo: $1BCA0; Hi: $1BCA3),
    (Lo: $1CF00; Hi: $1CF2D), (Lo: $1CF30; Hi: $1CF46), (Lo: $1D167; Hi: $1D169), (Lo: $1D173; Hi: $1D182),
    (Lo: $1D185; Hi: $1D18B), (Lo: $1D1AA; Hi: $1D1AD), (Lo: $1D242; Hi: $1D244), (Lo: $1DA00; Hi: $1DA36),
    (Lo: $1DA3B; Hi: $1DA6C), (Lo: $1DA75; Hi: $1DA75), (Lo: $1DA84; Hi: $1DA84), (Lo: $1DA9B; Hi: $1DA9F),
    (Lo: $1DAA1; Hi: $1DAAF), (Lo: $1E000; Hi: $1E006), (Lo: $1E008; Hi: $1E018), (Lo: $1E01B; Hi: $1E021),
    (Lo: $1E023; Hi: $1E024), (Lo: $1E026; Hi: $1E02A), (Lo: $1E08F; Hi: $1E08F), (Lo: $1E130; Hi: $1E136),
    (Lo: $1E2AE; Hi: $1E2AE), (Lo: $1E2EC; Hi: $1E2EF), (Lo: $1E4EC; Hi: $1E4EF), (Lo: $1E5EE; Hi: $1E5EF),
    (Lo: $1E8D0; Hi: $1E8D6), (Lo: $1E944; Hi: $1E94A), (Lo: $E0001; Hi: $E0001), (Lo: $E0020; Hi: $E007F),
    (Lo: $E0100; Hi: $E01EF)
  );

  { East Asian Width W/F and Emoji_Presentation: occupy two cells }
  WideRanges: array[0..121] of TCodePointRange = (
    (Lo: $1100; Hi: $115F), (Lo: $231A; Hi: $231B), (Lo: $2329; Hi: $232A), (Lo: $23E9; Hi: $23EC),
    (Lo: $23F0; Hi: $23F0), (Lo: $23F3; Hi: $23F3), (Lo: $25FD; Hi: $25FE), (Lo: $2614; Hi: $2615),
    (Lo: $2630; Hi: $2637), (Lo: $2648; Hi: $2653), (Lo: $267F; Hi: $267F), (Lo: $268A; Hi: $268F),
    (Lo: $2693; Hi: $2693), (Lo: $26A1; Hi: $26A1), (Lo: $26AA; Hi: $26AB), (Lo: $26BD; Hi: $26BE),
    (Lo: $26C4; Hi: $26C5), (Lo: $26CE; Hi: $26CE), (Lo: $26D4; Hi: $26D4), (Lo: $26EA; Hi: $26EA),
    (Lo: $26F2; Hi: $26F3), (Lo: $26F5; Hi: $26F5), (Lo: $26FA; Hi: $26FA), (Lo: $26FD; Hi: $26FD),
    (Lo: $2705; Hi: $2705), (Lo: $270A; Hi: $270B), (Lo: $2728; Hi: $2728), (Lo: $274C; Hi: $274C),
    (Lo: $274E; Hi: $274E), (Lo: $2753; Hi: $2755), (Lo: $2757; Hi: $2757), (Lo: $2795; Hi: $2797),
    (Lo: $27B0; Hi: $27B0), (Lo: $27BF; Hi: $27BF), (Lo: $2B1B; Hi: $2B1C), (Lo: $2B50; Hi: $2B50),
    (Lo: $2B55; Hi: $2B55), (Lo: $2E80; Hi: $2E99), (Lo: $2E9B; Hi: $2EF3), (Lo: $2F00; Hi: $2FD5),
    (Lo: $2FF0; Hi: $303E), (Lo: $3041; Hi: $3096), (Lo: $3099; Hi: $30FF), (Lo: $3105; Hi: $312F),
    (Lo: $3131; Hi: $318E), (Lo: $3190; Hi: $31E5), (Lo: $31EF; Hi: $321E), (Lo: $3220; Hi: $3247),
    (Lo: $3250; Hi: $A48C), (Lo: $A490; Hi: $A4C6), (Lo: $A960; Hi: $A97C), (Lo: $AC00; Hi: $D7A3),
    (Lo: $F900; Hi: $FAFF), (Lo: $FE10; Hi: $FE19), (Lo: $FE30; Hi: $FE52), (Lo: $FE54; Hi: $FE66),
    (Lo: $FE68; Hi: $FE6B), (Lo: $FF01; Hi: $FF60), (Lo: $FFE0; Hi: $FFE6), (Lo: $16FE0; Hi: $16FE4),
    (Lo: $16FF0; Hi: $16FF1), (Lo: $17000; Hi: $187F7), (Lo: $18800; Hi: $18CD5), (Lo: $18CFF; Hi: $18D08),
    (Lo: $1AFF0; Hi: $1AFF3), (Lo: $1AFF5; Hi: $1AFFB), (Lo: $1AFFD; Hi: $1AFFE), (Lo: $1B000; Hi: $1B122),
    (Lo: $1B132; Hi: $1B132), (Lo: $1B150; Hi: $1B152), (Lo: $1B155; Hi: $1B155), (Lo: $1B164; Hi: $1B167),
    (Lo: $1B170; Hi: $1B2FB), (Lo: $1D300; Hi: $1D356), (Lo: $1D360; Hi: $1D376), (Lo: $1F004; Hi: $1F004),
    (Lo: $1F0CF; Hi: $1F0CF), (Lo: $1F18E; Hi: $1F18E), (Lo: $1F191; Hi: $1F19A), (Lo: $1F1E6; Hi: $1F202),
    (Lo: $1F210; Hi: $1F23B), (Lo: $1F240; Hi: $1F248), (Lo: $1F250; Hi: $1F251), (Lo: $1F260; Hi: $1F265),
    (Lo: $1F300; Hi: $1F320), (Lo: $1F32D; Hi: $1F335), (Lo: $1F337; Hi: $1F37C), (Lo: $1F37E; Hi: $1F393),
    (Lo: $1F3A0; Hi: $1F3CA), (Lo: $1F3CF; Hi: $1F3D3), (Lo: $1F3E0; Hi: $1F3F0), (Lo: $1F3F4; Hi: $1F3F4),
    (Lo: $1F3F8; Hi: $1F43E), (Lo: $1F440; Hi: $1F440), (Lo: $1F442; Hi: $1F4FC), (Lo: $1F4FF; Hi: $1F53D),
    (Lo: $1F54B; Hi: $1F54E), (Lo: $1F550; Hi: $1F567), (Lo: $1F57A; Hi: $1F57A), (Lo: $1F595; Hi: $1F596),
    (Lo: $1F5A4; Hi: $1F5A4), (Lo: $1F5FB; Hi: $1F64F), (Lo: $1F680; Hi: $1F6C5), (Lo: $1F6CC; Hi: $1F6CC),
    (Lo: $1F6D0; Hi: $1F6D2), (Lo: $1F6D5; Hi: $1F6D7), (Lo: $1F6DC; Hi: $1F6DF), (Lo: $1F6EB; Hi: $1F6EC),
    (Lo: $1F6F4; Hi: $1F6FC), (Lo: $1F7E0; Hi: $1F7EB), (Lo: $1F7F0; Hi: $1F7F0), (Lo: $1F90C; Hi: $1F93A),
    (Lo: $1F93C; Hi: $1F945), (Lo: $1F947; Hi: $1F9FF), (Lo: $1FA70; Hi: $1FA7C), (Lo: $1FA80; Hi: $1FA89),
    (Lo: $1FA8F; Hi: $1FAC6), (Lo: $1FACE; Hi: $1FADC), (Lo: $1FADF; Hi: $1FAE9), (Lo: $1FAF0; Hi: $1FAF8),
    (Lo: $20000; Hi: $2FFFD), (Lo: $30000; Hi: $3FFFD)
  );

  { Emoji property: may be widened to two cells by U+FE0F }
  EmojiRanges: array[0..149] of TCodePointRange = (
    (Lo: $0023; Hi: $0023), (Lo: $002A; Hi: $002A), (Lo: $0030; Hi: $0039), (Lo: $00A9; Hi: $00A9),
    (Lo: $00AE; Hi: $00AE), (Lo: $203C; Hi: $203C), (Lo: $2049; Hi: $2049), (Lo: $2122; Hi: $2122),
    (Lo: $2139; Hi: $2139), (Lo: $2194; Hi: $2199), (Lo: $21A9; Hi: $21AA), (Lo: $231A; Hi: $231B),
    (Lo: $2328; Hi: $2328), (Lo: $23CF; Hi: $23CF), (Lo: $23E9; Hi: $23F3), (Lo: $23F8; Hi: $23FA),
    (Lo: $24C2; Hi: $24C2), (Lo: $25AA; Hi: $25AB), (Lo: $25B6; Hi: $25B6), (Lo: $25C0; Hi: $25C0),
    (Lo: $25FB; Hi: $25FE), (Lo: $2600; Hi: $2604), (Lo: $260E; Hi: $260E), (Lo: $2611; Hi: $2611),
    (Lo: $2614; Hi: $2615), (Lo: $2618; Hi: $2618), (Lo: $261D; Hi: $261D), (Lo: $2620; Hi: $2620),
    (Lo: $2622; Hi: $2623), (Lo: $2626; Hi: $2626), (Lo: $262A; Hi: $262A), (Lo: $262E; Hi: $262F),
    (Lo: $2638; Hi: $263A), (Lo: $2640; Hi: $2640), (Lo: $2642; Hi: $2642), (Lo: $2648; Hi: $2653),
    (Lo: $265F; Hi: $2660), (Lo: $2663; Hi: $2663), (Lo: $2665; Hi: $2666), (Lo: $2668; Hi: $2668),
    (Lo: $267B; Hi: $267B), (Lo: $267E; Hi: $267F), (Lo: $2692; Hi: $2697), (Lo: $2699; Hi: $2699),
    (Lo: $269B; Hi: $269C), (Lo: $26A0; Hi: $26A1), (Lo: $26A7; Hi: $26A7), (Lo: $26AA; Hi: $26AB),
    (Lo: $26B0; Hi: $26B1), (Lo: $26BD; Hi: $26BE), (Lo: $26C4; Hi: $26C5), (Lo: $26C8; Hi: $26C8),
    (Lo: $26CE; Hi: $26CF), (Lo: $26D1; Hi: $26D1), (Lo: $26D3; Hi: $26D4), (Lo: $26E9; Hi: $26EA),
    (Lo: $26F0; Hi: $26F5), (Lo: $26F7; Hi: $26FA), (Lo: $26FD; Hi: $26FD), (Lo: $2702; Hi: $2702),
    (Lo: $2705; Hi: $2705), (Lo: $2708; Hi: $270D), (Lo: $270F; Hi: $270F), (Lo: $2712; Hi: $2712),
    (Lo: $2714; Hi: $2714), (Lo: $2716; Hi: $2716), (Lo: $271D; Hi: $271D), (Lo: $2721; Hi: $2721),
    (Lo: $2728; Hi: $2728), (Lo: $2733; Hi: $2734), (Lo: $2744; Hi: $2744), (Lo: $2747; Hi: $2747),
    (Lo: $274C; Hi: $274C), (Lo: $274E; Hi: $274E), (Lo: $2753; Hi: $2755), (Lo: $2757; Hi: $2757),
    (Lo: $2763; Hi: $2764), (Lo: $2795; Hi: $2797), (Lo: $27A1; Hi: $27A1), (Lo: $27B0; Hi: $27B0),
    (Lo: $27BF; Hi: $27BF), (Lo: $2934; Hi: $2935), (Lo: $2B05; Hi: $2B07), (Lo: $2B1B; Hi: $2B1C),
    (Lo: $2B50; Hi: $2B50), (Lo: $2B55; Hi: $2B55), (Lo: $3030; Hi: $3030), (Lo: $303D; Hi: $303D),
    (Lo: $3297; Hi: $3297), (Lo: $3299; Hi: $3299), (Lo: $1F004; Hi: $1F004), (Lo: $1F0CF; Hi: $1F0CF),
    (Lo: $1F170; Hi: $1F171), (Lo: $1F17E; Hi: $1F17F), (Lo: $1F18E; Hi: $1F18E), (Lo: $1F191; Hi: $1F19A),
    (Lo: $1F1E6; Hi: $1F1FF), (Lo: $1F201; Hi: $1F202), (Lo: $1F21A; Hi: $1F21A), (Lo: $1F22F; Hi: $1F22F),
    (Lo: $1F232; Hi: $1F23A), (Lo: $1F250; Hi: $1F251), (Lo: $1F300; Hi: $1F321), (Lo: $1F324; Hi: $1F393),
    (Lo: $1F396; Hi: $1F397), (Lo: $1F399; Hi: $1F39B), (Lo: $1F39E; Hi: $1F3F0), (Lo: $1F3F3; Hi: $1F3F5),
    (Lo: $1F3F7; Hi: $1F4FD), (Lo: $1F4FF; Hi: $1F53D), (Lo: $1F549; Hi: $1F54E), (Lo: $1F550; Hi: $1F567),
    (Lo: $1F56F; Hi: $1F570), (Lo: $1F573; Hi: $1F57A), (Lo: $1F587; Hi: $1F587), (Lo: $1F58A; Hi: $1F58D),
    (Lo: $1F590; Hi: $1F590), (Lo: $1F595; Hi: $1F596), (Lo: $1F5A4; Hi: $1F5A5), (Lo: $1F5A8; Hi: $1F5A8),
    (Lo: $1F5B1; Hi: $1F5B2), (Lo: $1F5BC; Hi: $1F5BC), (Lo: $1F5C2; Hi: $1F5C4), (Lo: $1F5D1; Hi: $1F5D3),
    (Lo: $1F5DC; Hi: $1F5DE), (Lo: $1F5E1; Hi: $1F5E1), (Lo: $1F5E3; Hi: $1F5E3), (Lo: $1F5E8; Hi: $1F5E8),
    (Lo: $1F5EF; Hi: $1F5EF), (Lo: $1F5F3; Hi: $1F5F3), (Lo: $1F5FA; Hi: $1F64F), (Lo: $1F680; Hi: $1F6C5),
    (Lo: $1F6CB; Hi: $1F6D2), (Lo: $1F6D5; Hi: $1F6D7), (Lo: $1F6DC; Hi: $1F6E5), (Lo: $1F6E9; Hi: $1F6E9),
    (Lo: $1F6EB; Hi: $1F6EC), (Lo: $1F6F0; Hi: $1F6F0), (Lo: $1F6F3; Hi: $1F6FC), (Lo: $1F7E0; Hi: $1F7EB),
    (Lo: $1F7F0; Hi: $1F7F0), (Lo: $1F90C; Hi: $1F93A), (Lo: $1F93C; Hi: $1F945), (Lo: $1F947; Hi: $1F9FF),
    (Lo: $1FA70; Hi: $1FA7C), (Lo: $1FA80; Hi: $1FA89), (Lo: $1FA8F; Hi: $1FAC6), (Lo: $1FACE; Hi: $1FADC),
    (Lo: $1FADF; Hi: $1FAE9), (Lo: $1FAF0; Hi: $1FAF8)
  );

{ ---- END GENERATED ---- }

const
  Esc = #27;
  ReplacementChar = $FFFD;

{ ---- UTF-8 ---------------------------------------------------------------- }

function EncodeUtf8(CodePoint: Cardinal): string;
begin
  if (CodePoint > $10FFFF) or ((CodePoint >= $D800) and (CodePoint <= $DFFF)) then
    CodePoint := ReplacementChar;
  if CodePoint < $80 then
    Result := Chr(CodePoint)
  else if CodePoint < $800 then
    Result := Chr($C0 or (CodePoint shr 6)) +
              Chr($80 or (CodePoint and $3F))
  else if CodePoint < $10000 then
    Result := Chr($E0 or (CodePoint shr 12)) +
              Chr($80 or ((CodePoint shr 6) and $3F)) +
              Chr($80 or (CodePoint and $3F))
  else
    Result := Chr($F0 or (CodePoint shr 18)) +
              Chr($80 or ((CodePoint shr 12) and $3F)) +
              Chr($80 or ((CodePoint shr 6) and $3F)) +
              Chr($80 or (CodePoint and $3F));
end;

function DecodeUtf8(const Value: string; var Index: Integer): Cardinal;
var
  Lead, Next: Byte;
  Extra, I: Integer;
  CodePoint, Smallest: Cardinal;
begin
  Lead := Ord(Value[Index]);
  if Lead < $80 then
  begin
    Inc(Index);
    Exit(Lead);
  end;

  if (Lead and $E0) = $C0 then
  begin
    Extra := 1;
    CodePoint := Lead and $1F;
    Smallest := $80;
  end
  else if (Lead and $F0) = $E0 then
  begin
    Extra := 2;
    CodePoint := Lead and $0F;
    Smallest := $800;
  end
  else if (Lead and $F8) = $F0 then
  begin
    Extra := 3;
    CodePoint := Lead and $07;
    Smallest := $10000;
  end
  else
  begin
    Inc(Index);
    Exit(ReplacementChar);
  end;

  if Index + Extra > Length(Value) then
  begin
    Inc(Index);
    Exit(ReplacementChar);
  end;

  for I := 1 to Extra do
  begin
    Next := Ord(Value[Index + I]);
    if (Next and $C0) <> $80 then
    begin
      Inc(Index);
      Exit(ReplacementChar);
    end;
    CodePoint := (CodePoint shl 6) or (Next and $3F);
  end;

  if (CodePoint < Smallest) or (CodePoint > $10FFFF) or
     ((CodePoint >= $D800) and (CodePoint <= $DFFF)) then
  begin
    Inc(Index);
    Exit(ReplacementChar);
  end;

  Inc(Index, Extra + 1);
  Result := CodePoint;
end;

{ ---- Width ---------------------------------------------------------------- }

function InRanges(const Ranges: array of TCodePointRange; CodePoint: Cardinal): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := High(Ranges);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if CodePoint < Ranges[Mid].Lo then
      Hi := Mid - 1
    else if CodePoint > Ranges[Mid].Hi then
      Lo := Mid + 1
    else
      Exit(True);
  end;
  Result := False;
end;

function CodePointWidth(CodePoint: Cardinal): Integer;
begin
  if (CodePoint < $20) or ((CodePoint >= $7F) and (CodePoint < $A0)) then
    Exit(0);
  if CodePoint < $300 then
    Exit(1);
  if InRanges(ZeroWidthRanges, CodePoint) then
    Exit(0);
  if InRanges(WideRanges, CodePoint) then
    Exit(2);
  Result := 1;
end;

type
  { Tracks the grapheme context while walking code points, so that a code point
    can be measured relative to what came before it. }
  TWidthState = record
    PrevCodePoint: Cardinal;
    PrevWidth: Integer;
    AfterJoiner: Boolean;
    RegionalOpen: Boolean;
  end;

procedure InitWidthState(out State: TWidthState);
begin
  State.PrevCodePoint := 0;
  State.PrevWidth := 0;
  State.AfterJoiner := False;
  State.RegionalOpen := False;
end;

{ Returns the number of cells this code point adds to the text so far. }
function AdvanceWidth(var State: TWidthState; CodePoint: Cardinal): Integer;
var
  Base: Integer;
begin
  Base := CodePointWidth(CodePoint);

  // Zero width joiner: the next visible code point joins the previous one.
  if CodePoint = $200D then
  begin
    State.AfterJoiner := True;
    Exit(0);
  end;
  if State.AfterJoiner then
  begin
    State.AfterJoiner := False;
    if Base > 0 then
    begin
      State.PrevCodePoint := CodePoint;
      Exit(0);
    end;
  end;

  // Emoji skin tone modifiers fuse with the preceding emoji.
  if (CodePoint >= $1F3FB) and (CodePoint <= $1F3FF) and (State.PrevWidth > 0) then
  begin
    State.PrevCodePoint := CodePoint;
    Exit(0);
  end;

  // Emoji presentation selector: a one-cell emoji character becomes two cells.
  if CodePoint = $FE0F then
  begin
    if (State.PrevWidth = 1) and InRanges(EmojiRanges, State.PrevCodePoint) then
    begin
      State.PrevWidth := 2;
      Exit(1);
    end;
    Exit(0);
  end;

  // Regional indicators pair up into one flag of two cells.
  if (CodePoint >= $1F1E6) and (CodePoint <= $1F1FF) then
  begin
    State.PrevCodePoint := CodePoint;
    State.PrevWidth := 2;
    if State.RegionalOpen then
    begin
      State.RegionalOpen := False;
      Exit(0);
    end;
    State.RegionalOpen := True;
    Exit(2);
  end;

  State.RegionalOpen := False;
  if Base > 0 then
  begin
    State.PrevCodePoint := CodePoint;
    State.PrevWidth := Base;
  end;
  Result := Base;
end;

function ScanAnsi(const Value: string; Index: Integer): Integer;
var
  Last, I: Integer;
begin
  Result := 0;
  Last := Length(Value);
  if (Index < 1) or (Index > Last) or (Value[Index] <> Esc) then
    Exit;
  if Index = Last then
    Exit(1);

  case Value[Index + 1] of
    Esc:
      Exit(1);
    '[':
      begin
        I := Index + 2;
        while (I <= Last) and (Ord(Value[I]) >= $30) and (Ord(Value[I]) <= $3F) do
          Inc(I);
        while (I <= Last) and (Ord(Value[I]) >= $20) and (Ord(Value[I]) <= $2F) do
          Inc(I);
        if (I <= Last) and (Ord(Value[I]) >= $40) and (Ord(Value[I]) <= $7E) then
          Exit(I - Index + 1);
        Exit(I - Index);
      end;
    ']', 'P', 'X', '^', '_':
      begin
        I := Index + 2;
        while I <= Last do
        begin
          if Value[I] = #7 then
            Exit(I - Index + 1);
          if (Value[I] = Esc) and (I < Last) and (Value[I + 1] = '\') then
            Exit(I - Index + 2);
          Inc(I);
        end;
        Exit(Last - Index + 1);
      end;
  else
    I := Index + 1;
    while (I <= Last) and (Ord(Value[I]) >= $20) and (Ord(Value[I]) <= $2F) do
      Inc(I);
    if I <= Last then
      Inc(I);
    Exit(I - Index);
  end;
end;

function StripAnsi(const Value: string): string;
var
  I, Count: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(Value) do
  begin
    Count := ScanAnsi(Value, I);
    if Count > 0 then
      Inc(I, Count)
    else
    begin
      Result := Result + Value[I];
      Inc(I);
    end;
  end;
end;

function TextWidth(const Value: string): Integer;
var
  I, Count: Integer;
  State: TWidthState;
begin
  Result := 0;
  InitWidthState(State);
  I := 1;
  while I <= Length(Value) do
  begin
    Count := ScanAnsi(Value, I);
    if Count > 0 then
      Inc(I, Count)
    else
      Inc(Result, AdvanceWidth(State, DecodeUtf8(Value, I)));
  end;
end;

{ ---- Shaping -------------------------------------------------------------- }

function AlignLeft(const Value: string; Width: Integer): string;
var
  Missing: Integer;
begin
  Missing := Width - TextWidth(Value);
  if Missing > 0 then
    Result := Value + StringOfChar(' ', Missing)
  else
    Result := Value;
end;

function AlignRight(const Value: string; Width: Integer): string;
var
  Missing: Integer;
begin
  Missing := Width - TextWidth(Value);
  if Missing > 0 then
    Result := StringOfChar(' ', Missing) + Value
  else
    Result := Value;
end;

function AlignCenter(const Value: string; Width: Integer): string;
var
  Missing, Before: Integer;
begin
  Missing := Width - TextWidth(Value);
  if Missing <= 0 then
    Exit(Value);
  Before := Missing div 2;
  Result := StringOfChar(' ', Before) + Value + StringOfChar(' ', Missing - Before);
end;

function TruncateText(const Value: string; MaxWidth: Integer; const Ellipsis: string): string;
var
  I, Count, Start, Budget, Used, Added: Integer;
  Marker: string;
  State: TWidthState;
  Cut: Boolean;
begin
  if TextWidth(Value) <= MaxWidth then
    Exit(Value);

  Marker := Ellipsis;
  if TextWidth(Marker) > MaxWidth then
    Marker := '';
  Budget := MaxWidth - TextWidth(Marker);
  if Budget < 0 then
    Budget := 0;

  Result := '';
  Used := 0;
  Cut := False;
  InitWidthState(State);
  I := 1;
  while I <= Length(Value) do
  begin
    Count := ScanAnsi(Value, I);
    if Count > 0 then
    begin
      // Escape sequences are always kept so that styles and links get closed.
      Result := Result + Copy(Value, I, Count);
      Inc(I, Count);
      Continue;
    end;

    Start := I;
    Added := AdvanceWidth(State, DecodeUtf8(Value, I));
    if Cut then
      Continue;
    if (Added > 0) and (Used + Added > Budget) then
    begin
      Cut := True;
      Result := Result + Marker;
    end
    else
    begin
      Result := Result + Copy(Value, Start, I - Start);
      Inc(Used, Added);
    end;
  end;
end;

{ Tracks the colors and hyperlink that are active after Chunk, so that wrapped
  lines can be closed and reopened. }
procedure TrackState(const Chunk: string; var Sgr, Link: string);
var
  I, Count, SecondSemicolon, TerminatorLength: Integer;
  Sequence, Params, Uri: string;
  OnlySgrChars: Boolean;
  K: Integer;
begin
  I := 1;
  while I <= Length(Chunk) do
  begin
    Count := ScanAnsi(Chunk, I);
    if Count = 0 then
    begin
      Inc(I);
      Continue;
    end;
    Sequence := Copy(Chunk, I, Count);
    Inc(I, Count);

    if (Count >= 3) and (Sequence[2] = '[') and (Sequence[Count] = 'm') then
    begin
      Params := Copy(Sequence, 3, Count - 3);
      OnlySgrChars := True;
      for K := 1 to Length(Params) do
        if not (Params[K] in ['0'..'9', ';', ':']) then
          OnlySgrChars := False;
      if not OnlySgrChars then
        Continue;
      if (Params = '') or (Params = '0') then
        Sgr := ''
      else if Copy(Params, 1, 2) = '0;' then
        Sgr := Sequence
      else
        Sgr := Sgr + Sequence;
    end
    else if (Count >= 5) and (Sequence[2] = ']') and (Sequence[3] = '8') and
            (Sequence[4] = ';') then
    begin
      // ESC ] 8 ; params ; URI terminator
      SecondSemicolon := Pos(';', Copy(Sequence, 5, Count)) ;
      if SecondSemicolon = 0 then
        Continue;
      SecondSemicolon := SecondSemicolon + 4;
      if Sequence[Count] = #7 then
        TerminatorLength := 1
      else if (Sequence[Count] = '\') and (Sequence[Count - 1] = Esc) then
        TerminatorLength := 2
      else
        TerminatorLength := 0;
      Uri := Copy(Sequence, SecondSemicolon + 1, Count - SecondSemicolon - TerminatorLength);
      if Uri = '' then
        Link := ''
      else
        Link := Sequence;
    end;
  end;
end;

function CloseSequences(const Sgr, Link: string): string;
begin
  Result := '';
  if Sgr <> '' then
    Result := Esc + '[0m';
  if Link <> '' then
    Result := Result + Esc + ']8;;' + Esc + '\';
end;

procedure AddLine(var Lines: TTextLines; const Line: string);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Line;
end;

procedure WrapParagraph(const Paragraph: string; Width: Integer;
  var Lines: TTextLines; var Sgr, Link: string);
var
  Line, Pending, Word: string;
  LineWidth, PendingWidth, WordWidth, PrefixLength: Integer;
  LineHasText, FirstWord: Boolean;
  I, Count, Start: Integer;
  State: TWidthState;

  procedure Emit(const Chunk: string);
  begin
    Line := Line + Chunk;
    TrackState(Chunk, Sgr, Link);
  end;

  procedure StartLine;
  begin
    Line := Sgr + Link;
    PrefixLength := Length(Line);
    LineWidth := 0;
    LineHasText := False;
  end;

  procedure FlushLine;
  begin
    if Length(Line) = PrefixLength then
      AddLine(Lines, '')
    else
      AddLine(Lines, Line + CloseSequences(Sgr, Link));
    StartLine;
    Pending := '';
    PendingWidth := 0;
  end;

  procedure PlaceWord;
  var
    J, N, S, Added: Integer;
    WordState: TWidthState;
  begin
    if WordWidth = 0 then
    begin
      Emit(Word);
      Exit;
    end;

    if LineHasText and (LineWidth + PendingWidth + WordWidth > Width) then
      FlushLine;

    if (LineHasText or FirstWord) and (Pending <> '') then
    begin
      Emit(Pending);
      Inc(LineWidth, PendingWidth);
    end;
    Pending := '';
    PendingWidth := 0;
    FirstWord := False;

    if WordWidth <= Width - LineWidth then
    begin
      Emit(Word);
      Inc(LineWidth, WordWidth);
      LineHasText := True;
      Exit;
    end;

    // The word is wider than a whole line: break it by cell.
    InitWidthState(WordState);
    J := 1;
    while J <= Length(Word) do
    begin
      N := ScanAnsi(Word, J);
      if N > 0 then
      begin
        Emit(Copy(Word, J, N));
        Inc(J, N);
        Continue;
      end;
      S := J;
      Added := AdvanceWidth(WordState, DecodeUtf8(Word, J));
      if (Added > 0) and (LineWidth + Added > Width) and LineHasText then
        FlushLine;
      Emit(Copy(Word, S, J - S));
      Inc(LineWidth, Added);
      LineHasText := True;
    end;
  end;

begin
  Pending := '';
  PendingWidth := 0;
  Word := '';
  WordWidth := 0;
  FirstWord := True;
  StartLine;
  InitWidthState(State);

  I := 1;
  while I <= Length(Paragraph) do
  begin
    Count := ScanAnsi(Paragraph, I);
    if Count > 0 then
    begin
      Word := Word + Copy(Paragraph, I, Count);
      Inc(I, Count);
      Continue;
    end;

    if (Paragraph[I] = ' ') or (Paragraph[I] = #9) then
    begin
      if Word <> '' then
      begin
        PlaceWord;
        Word := '';
        WordWidth := 0;
        InitWidthState(State);
      end;
      Pending := Pending + ' ';
      Inc(PendingWidth);
      Inc(I);
      Continue;
    end;

    Start := I;
    Inc(WordWidth, AdvanceWidth(State, DecodeUtf8(Paragraph, I)));
    Word := Word + Copy(Paragraph, Start, I - Start);
  end;

  if Word <> '' then
    PlaceWord;
  FlushLine;
end;

function WordWrap(const Value: string; Width: Integer): TTextLines;
var
  Start, I: Integer;
  Sgr, Link, Paragraph: string;
begin
  Result := nil;
  if Width < 1 then
    Width := 1;
  Sgr := '';
  Link := '';
  Start := 1;
  I := 1;
  while I <= Length(Value) + 1 do
  begin
    if (I > Length(Value)) or (Value[I] = #10) then
    begin
      Paragraph := Copy(Value, Start, I - Start);
      if (Paragraph <> '') and (Paragraph[Length(Paragraph)] = #13) then
        SetLength(Paragraph, Length(Paragraph) - 1);
      WrapParagraph(Paragraph, Width, Result, Sgr, Link);
      Start := I + 1;
    end;
    Inc(I);
  end;
end;

end.
