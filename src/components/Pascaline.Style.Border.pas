{
  Pascaline.Style.Border - box drawing character sets.

  Unicode borders (square, rounded, heavy, double) fall back to plain ASCII when
  the terminal cannot show them. bkNone means "no border": all characters are
  empty and the renderers lay out without frames.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Style.Border;

{$mode objfpc}{$H+}

interface

type
  { Box-drawing border style for panels and tables. }
  TBorderKind = (
    bkNone,    // No border frame; renderers omit border characters
    bkAscii,   // Plain ASCII box characters (`+`, `-`, `|`)
    bkSquare,  // Single-line Unicode box drawing with sharp corners
    bkRounded, // Single-line Unicode box drawing with rounded corners
    bkHeavy,   // Thick Unicode box drawing
    bkDouble   // Double-line Unicode box drawing
  );

  { Character set used to draw borders, dividers, and table grid junctions. }
  TBorderChars = record
    Horizontal: string;  // Horizontal line glyph (top, bottom, and row dividers)
    Vertical: string;    // Vertical line glyph (left, right, and column dividers)
    TopLeft: string;     // Top-left corner glyph
    TopRight: string;    // Top-right corner glyph
    BottomLeft: string;  // Bottom-left corner glyph
    BottomRight: string; // Bottom-right corner glyph
    Cross: string;       // Four-way interior grid intersection glyph
    TeeDown: string;     // Top-edge T-junction connecting downward
    TeeUp: string;       // Bottom-edge T-junction connecting upward
    TeeRight: string;    // Left-edge T-junction connecting rightward
    TeeLeft: string;     // Right-edge T-junction connecting leftward
  end;

{ Returns the border glyphs for `Kind`. When `Unicode` is `False`, every kind
  other than `bkNone` falls back to `bkAscii`. }
function BorderChars(Kind: TBorderKind; Unicode: Boolean): TBorderChars;

{ Returns `Value` repeated `Count` times, or `''` when `Count <= 0`. }
function RepeatText(const Value: string; Count: Integer): string;

implementation

uses
  Pascaline.Text;

function Chars(const Horizontal, Vertical, TopLeft, TopRight, BottomLeft, BottomRight,
  Cross, TeeDown, TeeUp, TeeRight, TeeLeft: string): TBorderChars;
begin
  Result.Horizontal := Horizontal;
  Result.Vertical := Vertical;
  Result.TopLeft := TopLeft;
  Result.TopRight := TopRight;
  Result.BottomLeft := BottomLeft;
  Result.BottomRight := BottomRight;
  Result.Cross := Cross;
  Result.TeeDown := TeeDown;
  Result.TeeUp := TeeUp;
  Result.TeeRight := TeeRight;
  Result.TeeLeft := TeeLeft;
end;

function U(CodePoint: Cardinal): string;
begin
  Result := EncodeUtf8(CodePoint);
end;

function BorderChars(Kind: TBorderKind; Unicode: Boolean): TBorderChars;
begin
  if Kind = bkNone then
    Exit(Chars('', '', '', '', '', '', '', '', '', '', ''));
  if (Kind = bkAscii) or (not Unicode) then
    Exit(Chars('-', '|', '+', '+', '+', '+', '+', '+', '+', '+', '+'));

  case Kind of
    bkRounded:
      Result := Chars(U($2500), U($2502), U($256D), U($256E), U($2570), U($256F),
                      U($253C), U($252C), U($2534), U($251C), U($2524));
    bkHeavy:
      Result := Chars(U($2501), U($2503), U($250F), U($2513), U($2517), U($251B),
                      U($254B), U($2533), U($253B), U($2523), U($252B));
    bkDouble:
      Result := Chars(U($2550), U($2551), U($2554), U($2557), U($255A), U($255D),
                      U($256C), U($2566), U($2569), U($2560), U($2563));
  else
    Result := Chars(U($2500), U($2502), U($250C), U($2510), U($2514), U($2518),
                    U($253C), U($252C), U($2534), U($251C), U($2524));
  end;
end;

function RepeatText(const Value: string; Count: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Count do
    Result := Result + Value;
end;

end.
