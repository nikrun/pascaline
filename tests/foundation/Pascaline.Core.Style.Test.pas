unit Pascaline.Core.Style.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Core.Style;

type
  TColorTests = class(TTestCase)
  published
    procedure ParsesHexColors;
    procedure ParsesNamedColors;
    procedure RejectsInvalidColors;
    procedure ConstructorsClampValues;
    procedure PaletteHoldsAnsiCubeAndGrays;
    procedure FindsNearestIndexed256;
    procedure FindsNearestIndexed16;
    procedure DowngradeFollowsProfile;
  end;

  TStyleTests = class(TTestCase)
  published
    procedure PlainStyleIsPlain;
    procedure StylesCompareByValue;
    procedure MergeKeepsBaseWhereOverIsDefault;
    procedure EmitsEffectsAndAnsiColors;
    procedure EmitsBrightAndBackgroundColors;
    procedure EmitsIndexedAndTrueColor;
    procedure DowngradesRgbForLowProfiles;
    procedure EmitsNothingWithoutColorOrWhenPlain;
  end;

implementation

const
  Esc = #27;

function Red: TStyle;
begin
  Result := MakeStyle(ColorIndexed(AnsiRed), ColorDefault);
end;

{ TColorTests }

procedure TColorTests.ParsesHexColors;
var
  Color: TTextColor;
begin
  AssertTrue(TryParseColor('#ff8000', Color));
  AssertTrue(Color.Kind = ckRgb);
  AssertEquals(255, Color.Rgb.Red);
  AssertEquals(128, Color.Rgb.Green);
  AssertEquals(0, Color.Rgb.Blue);

  AssertTrue(TryParseColor('#F80', Color));
  AssertEquals(255, Color.Rgb.Red);
  AssertEquals(136, Color.Rgb.Green);
  AssertEquals(0, Color.Rgb.Blue);
end;

procedure TColorTests.ParsesNamedColors;
var
  Color: TTextColor;
begin
  AssertTrue(TryParseColor('red', Color));
  AssertTrue(Color.Kind = ckIndexed);
  AssertEquals(AnsiRed, Color.Index);

  AssertTrue(TryParseColor(' Bright-Red ', Color));
  AssertEquals(AnsiBrightRed, Color.Index);

  AssertTrue(TryParseColor('gray', Color));
  AssertEquals(AnsiBrightBlack, Color.Index);

  AssertTrue(TryParseColor('default', Color));
  AssertTrue(Color.Kind = ckDefault);
end;

procedure TColorTests.RejectsInvalidColors;
var
  Color: TTextColor;
begin
  AssertFalse(TryParseColor('', Color));
  AssertFalse(TryParseColor('#12', Color));
  AssertFalse(TryParseColor('#gggggg', Color));
  AssertFalse(TryParseColor('nonsense', Color));
  AssertFalse(TryParseColor('bright-gray', Color));
end;

procedure TColorTests.ConstructorsClampValues;
var
  Color: TTextColor;
begin
  Color := ColorRgb(300, -5, 7);
  AssertEquals(255, Color.Rgb.Red);
  AssertEquals(0, Color.Rgb.Green);
  AssertEquals(7, Color.Rgb.Blue);
  AssertEquals(255, ColorIndexed(999).Index);
  AssertEquals(0, ColorIndexed(-1).Index);
end;

procedure TColorTests.PaletteHoldsAnsiCubeAndGrays;
begin
  AssertEquals(128, PaletteColor(AnsiRed).Red);
  AssertEquals(0, PaletteColor(AnsiRed).Green);
  AssertEquals(255, PaletteColor(AnsiBrightWhite).Blue);
  AssertEquals(0, PaletteColor(16).Red);
  AssertEquals(255, PaletteColor(196).Red);
  AssertEquals(0, PaletteColor(196).Green);
  AssertEquals(255, PaletteColor(231).Green);
  AssertEquals(8, PaletteColor(232).Red);
  AssertEquals(238, PaletteColor(255).Red);
end;

procedure TColorTests.FindsNearestIndexed256;
begin
  AssertEquals(196, NearestIndexed256(ColorRgb(255, 0, 0).Rgb));
  AssertEquals(16, NearestIndexed256(ColorRgb(0, 0, 0).Rgb));
  AssertEquals(231, NearestIndexed256(ColorRgb(255, 255, 255).Rgb));
  AssertEquals(244, NearestIndexed256(ColorRgb(128, 128, 128).Rgb));   // gray ramp wins
end;

procedure TColorTests.FindsNearestIndexed16;
begin
  AssertEquals(AnsiBrightRed, NearestIndexed16(ColorRgb(255, 0, 0).Rgb));
  AssertEquals(AnsiBlack, NearestIndexed16(ColorRgb(0, 0, 0).Rgb));
  AssertEquals(AnsiBrightBlack, NearestIndexed16(ColorRgb(128, 128, 128).Rgb));
  AssertEquals(AnsiBrightWhite, NearestIndexed16(ColorRgb(250, 250, 250).Rgb));
end;

procedure TColorTests.DowngradeFollowsProfile;
var
  Source: TTextColor;
begin
  Source := ColorRgb(255, 0, 0);
  AssertTrue(DowngradeColor(Source, cpTrueColor).Kind = ckRgb);
  AssertEquals(196, DowngradeColor(Source, cpAnsi256).Index);
  AssertEquals(AnsiBrightRed, DowngradeColor(Source, cpAnsi16).Index);
  AssertTrue(DowngradeColor(Source, cpNone).Kind = ckDefault);

  AssertEquals(AnsiBrightRed, DowngradeColor(ColorIndexed(196), cpAnsi16).Index);
  AssertEquals(AnsiRed, DowngradeColor(ColorIndexed(AnsiRed), cpAnsi16).Index);
  AssertEquals(200, DowngradeColor(ColorIndexed(200), cpAnsi256).Index);
  AssertTrue(DowngradeColor(ColorDefault, cpAnsi16).Kind = ckDefault);
end;

{ TStyleTests }

procedure TStyleTests.PlainStyleIsPlain;
begin
  AssertTrue(StyleIsPlain(PlainStyle));
  AssertFalse(StyleIsPlain(Red));
  AssertFalse(StyleIsPlain(MakeStyle(ColorDefault, ColorDefault, [teBold])));
end;

procedure TStyleTests.StylesCompareByValue;
begin
  AssertTrue(StylesEqual(Red, Red));
  AssertFalse(StylesEqual(Red, PlainStyle));
  AssertFalse(StylesEqual(Red, MakeStyle(ColorIndexed(AnsiRed), ColorDefault, [teBold])));
  AssertFalse(StylesEqual(Red, MakeStyle(ColorRgb(128, 0, 0), ColorDefault)));
end;

procedure TStyleTests.MergeKeepsBaseWhereOverIsDefault;
var
  Merged: TStyle;
begin
  Merged := MergeStyle(
    MakeStyle(ColorIndexed(AnsiRed), ColorIndexed(AnsiBlue), [teBold]),
    MakeStyle(ColorDefault, ColorIndexed(AnsiGreen), [teItalic]));
  AssertEquals(AnsiRed, Merged.Foreground.Index);
  AssertEquals(AnsiGreen, Merged.Background.Index);
  AssertTrue(Merged.Effects = [teBold, teItalic]);
end;

procedure TStyleTests.EmitsEffectsAndAnsiColors;
begin
  AssertEquals(Esc + '[1;31m', StyleToAnsi(MakeStyle(ColorIndexed(AnsiRed), ColorDefault, [teBold]), cpAnsi16));
  AssertEquals(Esc + '[2;3;4m',
    StyleToAnsi(MakeStyle(ColorDefault, ColorDefault, [teUnderline, teItalic, teDim]), cpAnsi16));
  AssertEquals(Esc + '[5;7;9m',
    StyleToAnsi(MakeStyle(ColorDefault, ColorDefault, [teBlink, teReverse, teStrike]), cpAnsi16));
end;

procedure TStyleTests.EmitsBrightAndBackgroundColors;
begin
  AssertEquals(Esc + '[91;44m',
    StyleToAnsi(MakeStyle(ColorIndexed(AnsiBrightRed), ColorIndexed(AnsiBlue)), cpAnsi16));
  AssertEquals(Esc + '[104m',
    StyleToAnsi(MakeStyle(ColorDefault, ColorIndexed(AnsiBrightBlue)), cpAnsi16));
end;

procedure TStyleTests.EmitsIndexedAndTrueColor;
begin
  AssertEquals(Esc + '[38;5;200;48;5;17m',
    StyleToAnsi(MakeStyle(ColorIndexed(200), ColorIndexed(17)), cpAnsi256));
  AssertEquals(Esc + '[38;2;1;2;3m',
    StyleToAnsi(MakeStyle(ColorRgb(1, 2, 3), ColorDefault), cpTrueColor));
  AssertEquals(Esc + '[48;2;10;20;30m',
    StyleToAnsi(MakeStyle(ColorDefault, ColorRgb(10, 20, 30)), cpTrueColor));
end;

procedure TStyleTests.DowngradesRgbForLowProfiles;
var
  Source: TStyle;
begin
  Source := MakeStyle(ColorRgb(255, 0, 0), ColorDefault);
  AssertEquals(Esc + '[38;5;196m', StyleToAnsi(Source, cpAnsi256));
  AssertEquals(Esc + '[91m', StyleToAnsi(Source, cpAnsi16));
end;

procedure TStyleTests.EmitsNothingWithoutColorOrWhenPlain;
begin
  AssertEquals('', StyleToAnsi(MakeStyle(ColorIndexed(AnsiRed), ColorDefault, [teBold]), cpNone));
  AssertEquals('', StyleToAnsi(PlainStyle, cpTrueColor));
end;

initialization
  RegisterTest(TColorTests);
  RegisterTest(TStyleTests);

end.
