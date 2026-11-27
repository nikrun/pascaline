{
  Pascaline.Core.Style - colors, text effects and styles as plain data.

  A style is only data: it does no I/O and knows nothing about terminals.
  Turning a style into escape codes for a given color capability is a pure
  function (StyleToAnsi), including the automatic downgrade
  TrueColor -> 256 colors -> 16 colors -> nothing.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Core.Style;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Term;

type
  TTextColorKind = (ckDefault, ckIndexed, ckRgb);

  TRgb = record
    Red, Green, Blue: Byte;
  end;

  { Default terminal color, an index into the 256 color palette (0..15 are the
    16 ANSI colors), or a 24 bit RGB value. }
  TTextColor = record
    Kind: TTextColorKind;
    Index: Byte;
    Rgb: TRgb;
  end;

  TTextEffect = (teBold, teDim, teItalic, teUnderline, teBlink, teReverse, teStrike);
  TTextEffects = set of TTextEffect;

  TStyle = record
    Foreground: TTextColor;
    Background: TTextColor;
    Effects: TTextEffects;
  end;

const
  { Indexes of the 16 ANSI colors. }
  AnsiBlack = 0;
  AnsiRed = 1;
  AnsiGreen = 2;
  AnsiYellow = 3;
  AnsiBlue = 4;
  AnsiMagenta = 5;
  AnsiCyan = 6;
  AnsiWhite = 7;
  AnsiBrightBlack = 8;
  AnsiBrightRed = 9;
  AnsiBrightGreen = 10;
  AnsiBrightYellow = 11;
  AnsiBrightBlue = 12;
  AnsiBrightMagenta = 13;
  AnsiBrightCyan = 14;
  AnsiBrightWhite = 15;

  { SGR sequence that clears all styling. }
  AnsiReset = #27'[0m';

{ ---- Colors --------------------------------------------------------------- }

function ColorDefault: TTextColor;
function ColorIndexed(Index: Integer): TTextColor;
function ColorRgb(Red, Green, Blue: Integer): TTextColor;
function ColorsEqual(const Left, Right: TTextColor): Boolean;

{ Accepts 'default', '#RGB', '#RRGGBB', the names black, red, green, yellow,
  blue, magenta, cyan, white, gray/grey, and 'bright-<name>'. }
function TryParseColor(const Value: string; out Color: TTextColor): Boolean;

{ The conventional RGB value of a palette entry (16 ANSI, 6x6x6 cube, 24 grays). }
function PaletteColor(Index: Integer): TRgb;

{ Closest palette entries by color distance. }
function NearestIndexed256(const Rgb: TRgb): Integer;
function NearestIndexed16(const Rgb: TRgb): Integer;

{ Reduces a color to what the profile can show. cpNone yields the default color. }
function DowngradeColor(const Color: TTextColor; Profile: TColorProfile): TTextColor;

{ ---- Styles --------------------------------------------------------------- }

function PlainStyle: TStyle;
function MakeStyle(const Foreground, Background: TTextColor;
  Effects: TTextEffects = []): TStyle;
function StyleIsPlain(const Style: TStyle): Boolean;
function StylesEqual(const Left, Right: TStyle): Boolean;

{ Colors of Over replace those of Base when they are not the default color;
  effects are combined. }
function MergeStyle(const Base, Over: TStyle): TStyle;

{ Escape sequence that switches to Style, or '' when the style is plain or the
  profile is cpNone. It does not reset first: emit AnsiReset between styles. }
function StyleToAnsi(const Style: TStyle; Profile: TColorProfile): string;

implementation

uses
  SysUtils;

const
  Palette16: array[0..15] of TRgb = (
    (Red: $00; Green: $00; Blue: $00), (Red: $80; Green: $00; Blue: $00),
    (Red: $00; Green: $80; Blue: $00), (Red: $80; Green: $80; Blue: $00),
    (Red: $00; Green: $00; Blue: $80), (Red: $80; Green: $00; Blue: $80),
    (Red: $00; Green: $80; Blue: $80), (Red: $C0; Green: $C0; Blue: $C0),
    (Red: $80; Green: $80; Blue: $80), (Red: $FF; Green: $00; Blue: $00),
    (Red: $00; Green: $FF; Blue: $00), (Red: $FF; Green: $FF; Blue: $00),
    (Red: $00; Green: $00; Blue: $FF), (Red: $FF; Green: $00; Blue: $FF),
    (Red: $00; Green: $FF; Blue: $FF), (Red: $FF; Green: $FF; Blue: $FF)
  );

  CubeLevels: array[0..5] of Integer = (0, 95, 135, 175, 215, 255);

  ColorNames: array[0..7] of string = (
    'black', 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan', 'white');

function Clamp(Value, Lowest, Highest: Integer): Integer;
begin
  if Value < Lowest then
    Result := Lowest
  else if Value > Highest then
    Result := Highest
  else
    Result := Value;
end;

function MakeRgb(Red, Green, Blue: Integer): TRgb;
begin
  Result.Red := Clamp(Red, 0, 255);
  Result.Green := Clamp(Green, 0, 255);
  Result.Blue := Clamp(Blue, 0, 255);
end;

function ColorDefault: TTextColor;
begin
  Result.Kind := ckDefault;
  Result.Index := 0;
  Result.Rgb := MakeRgb(0, 0, 0);
end;

function ColorIndexed(Index: Integer): TTextColor;
begin
  Result := ColorDefault;
  Result.Kind := ckIndexed;
  Result.Index := Clamp(Index, 0, 255);
end;

function ColorRgb(Red, Green, Blue: Integer): TTextColor;
begin
  Result := ColorDefault;
  Result.Kind := ckRgb;
  Result.Rgb := MakeRgb(Red, Green, Blue);
end;

function ColorsEqual(const Left, Right: TTextColor): Boolean;
begin
  if Left.Kind <> Right.Kind then
    Exit(False);
  case Left.Kind of
    ckDefault: Result := True;
    ckIndexed: Result := Left.Index = Right.Index;
  else
    Result := (Left.Rgb.Red = Right.Rgb.Red) and (Left.Rgb.Green = Right.Rgb.Green) and
              (Left.Rgb.Blue = Right.Rgb.Blue);
  end;
end;

function HexDigit(Digit: Char): Integer;
begin
  case Digit of
    '0'..'9': Result := Ord(Digit) - Ord('0');
    'a'..'f': Result := Ord(Digit) - Ord('a') + 10;
    'A'..'F': Result := Ord(Digit) - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function ColorNameIndex(const Name: string): Integer;
var
  I: Integer;
begin
  for I := Low(ColorNames) to High(ColorNames) do
    if ColorNames[I] = Name then
      Exit(I);
  Result := -1;
end;

function TryParseColor(const Value: string; out Color: TTextColor): Boolean;
var
  V, Name: string;
  Digits: array[0..5] of Integer;
  I, Index, Bright: Integer;
begin
  Color := ColorDefault;
  Result := False;
  V := LowerCase(Trim(Value));
  if V = '' then
    Exit;
  if V = 'default' then
    Exit(True);

  if V[1] = '#' then
  begin
    if not (Length(V) in [4, 7]) then
      Exit;
    for I := 2 to Length(V) do
    begin
      Digits[I - 2] := HexDigit(V[I]);
      if Digits[I - 2] < 0 then
        Exit;
    end;
    if Length(V) = 4 then
      Color := ColorRgb(Digits[0] * 17, Digits[1] * 17, Digits[2] * 17)
    else
      Color := ColorRgb(Digits[0] * 16 + Digits[1], Digits[2] * 16 + Digits[3],
                        Digits[4] * 16 + Digits[5]);
    Exit(True);
  end;

  Name := V;
  Bright := 0;
  if Copy(Name, 1, 7) = 'bright-' then
  begin
    Bright := 8;
    Delete(Name, 1, 7);
  end;
  if (Name = 'gray') or (Name = 'grey') then
  begin
    if Bright <> 0 then
      Exit;
    Color := ColorIndexed(AnsiBrightBlack);
    Exit(True);
  end;
  Index := ColorNameIndex(Name);
  if Index < 0 then
    Exit;
  Color := ColorIndexed(Index + Bright);
  Result := True;
end;

function PaletteColor(Index: Integer): TRgb;
var
  Step: Integer;
begin
  Index := Clamp(Index, 0, 255);
  if Index < 16 then
    Exit(Palette16[Index]);
  if Index < 232 then
  begin
    Step := Index - 16;
    Exit(MakeRgb(CubeLevels[Step div 36], CubeLevels[(Step div 6) mod 6],
                 CubeLevels[Step mod 6]));
  end;
  Step := 8 + 10 * (Index - 232);
  Result := MakeRgb(Step, Step, Step);
end;

function SquaredDistance(const Left, Right: TRgb): Integer;
var
  DeltaRed, DeltaGreen, DeltaBlue: Integer;
begin
  DeltaRed := Left.Red - Right.Red;
  DeltaGreen := Left.Green - Right.Green;
  DeltaBlue := Left.Blue - Right.Blue;
  Result := DeltaRed * DeltaRed + DeltaGreen * DeltaGreen + DeltaBlue * DeltaBlue;
end;

function NearestCubeLevel(Value: Integer): Integer;
var
  I, Best, BestDistance, Distance: Integer;
begin
  Best := 0;
  BestDistance := MaxInt;
  for I := Low(CubeLevels) to High(CubeLevels) do
  begin
    Distance := Abs(Value - CubeLevels[I]);
    if Distance < BestDistance then
    begin
      BestDistance := Distance;
      Best := I;
    end;
  end;
  Result := Best;
end;

function NearestIndexed256(const Rgb: TRgb): Integer;
var
  CubeRed, CubeGreen, CubeBlue, GrayStep, Average, CubeIndex, GrayIndex: Integer;
begin
  CubeRed := NearestCubeLevel(Rgb.Red);
  CubeGreen := NearestCubeLevel(Rgb.Green);
  CubeBlue := NearestCubeLevel(Rgb.Blue);
  CubeIndex := 16 + 36 * CubeRed + 6 * CubeGreen + CubeBlue;

  Average := (Rgb.Red + Rgb.Green + Rgb.Blue) div 3;
  GrayStep := Clamp((Average - 8 + 5) div 10, 0, 23);
  if Average < 8 then
    GrayStep := 0;
  GrayIndex := 232 + GrayStep;

  if SquaredDistance(Rgb, PaletteColor(GrayIndex)) <
     SquaredDistance(Rgb, PaletteColor(CubeIndex)) then
    Result := GrayIndex
  else
    Result := CubeIndex;
end;

function NearestIndexed16(const Rgb: TRgb): Integer;
var
  I, BestDistance, Distance: Integer;
begin
  Result := 0;
  BestDistance := MaxInt;
  for I := 0 to 15 do
  begin
    Distance := SquaredDistance(Rgb, Palette16[I]);
    if Distance < BestDistance then
    begin
      BestDistance := Distance;
      Result := I;
    end;
  end;
end;

function DowngradeColor(const Color: TTextColor; Profile: TColorProfile): TTextColor;
begin
  case Profile of
    cpNone:
      Result := ColorDefault;
    cpAnsi16:
      case Color.Kind of
        ckRgb: Result := ColorIndexed(NearestIndexed16(Color.Rgb));
        ckIndexed:
          if Color.Index < 16 then
            Result := Color
          else
            Result := ColorIndexed(NearestIndexed16(PaletteColor(Color.Index)));
      else
        Result := Color;
      end;
    cpAnsi256:
      if Color.Kind = ckRgb then
        Result := ColorIndexed(NearestIndexed256(Color.Rgb))
      else
        Result := Color;
  else
    Result := Color;
  end;
end;

function PlainStyle: TStyle;
begin
  Result.Foreground := ColorDefault;
  Result.Background := ColorDefault;
  Result.Effects := [];
end;

function MakeStyle(const Foreground, Background: TTextColor; Effects: TTextEffects): TStyle;
begin
  Result.Foreground := Foreground;
  Result.Background := Background;
  Result.Effects := Effects;
end;

function StyleIsPlain(const Style: TStyle): Boolean;
begin
  Result := (Style.Foreground.Kind = ckDefault) and (Style.Background.Kind = ckDefault) and
            (Style.Effects = []);
end;

function StylesEqual(const Left, Right: TStyle): Boolean;
begin
  Result := ColorsEqual(Left.Foreground, Right.Foreground) and
            ColorsEqual(Left.Background, Right.Background) and
            (Left.Effects = Right.Effects);
end;

function MergeStyle(const Base, Over: TStyle): TStyle;
begin
  Result := Base;
  if Over.Foreground.Kind <> ckDefault then
    Result.Foreground := Over.Foreground;
  if Over.Background.Kind <> ckDefault then
    Result.Background := Over.Background;
  Result.Effects := Base.Effects + Over.Effects;
end;

function ColorParams(const Color: TTextColor; IsBackground: Boolean): string;
var
  Base: Integer;
begin
  Result := '';
  case Color.Kind of
    ckIndexed:
      begin
        if Color.Index < 8 then
        begin
          if IsBackground then Base := 40 else Base := 30;
          Result := IntToStr(Base + Color.Index);
        end
        else if Color.Index < 16 then
        begin
          if IsBackground then Base := 100 else Base := 90;
          Result := IntToStr(Base + Color.Index - 8);
        end
        else
        begin
          if IsBackground then Result := '48;5;' else Result := '38;5;';
          Result := Result + IntToStr(Color.Index);
        end;
      end;
    ckRgb:
      begin
        if IsBackground then Result := '48;2;' else Result := '38;2;';
        Result := Result + IntToStr(Color.Rgb.Red) + ';' + IntToStr(Color.Rgb.Green) + ';' +
                  IntToStr(Color.Rgb.Blue);
      end;
  end;
end;

procedure AddParam(var Params: string; const Param: string);
begin
  if Param = '' then
    Exit;
  if Params <> '' then
    Params := Params + ';';
  Params := Params + Param;
end;

function StyleToAnsi(const Style: TStyle; Profile: TColorProfile): string;
var
  Params: string;
begin
  Result := '';
  if Profile = cpNone then
    Exit;

  Params := '';
  if teBold in Style.Effects then AddParam(Params, '1');
  if teDim in Style.Effects then AddParam(Params, '2');
  if teItalic in Style.Effects then AddParam(Params, '3');
  if teUnderline in Style.Effects then AddParam(Params, '4');
  if teBlink in Style.Effects then AddParam(Params, '5');
  if teReverse in Style.Effects then AddParam(Params, '7');
  if teStrike in Style.Effects then AddParam(Params, '9');
  AddParam(Params, ColorParams(DowngradeColor(Style.Foreground, Profile), False));
  AddParam(Params, ColorParams(DowngradeColor(Style.Background, Profile), True));

  if Params <> '' then
    Result := #27'[' + Params + 'm';
end;

end.
