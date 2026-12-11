unit Pascaline.Style.Border.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Text, Pascaline.Style.Border;

type
  TBorderTests = class(TTestCase)
  published
    procedure AsciiUsesPlainCharacters;
    procedure UnicodeKindsUseBoxDrawing;
    procedure RoundedChangesOnlyTheCorners;
    procedure WithoutUnicodeEverythingIsAscii;
    procedure NoneHasNoCharacters;
    procedure EveryUnicodeCharacterIsOneCellWide;
    procedure RepeatsText;
  end;

implementation

procedure TBorderTests.AsciiUsesPlainCharacters;
var
  Chars: TBorderChars;
begin
  Chars := BorderChars(bkAscii, True);
  AssertEquals('-', Chars.Horizontal);
  AssertEquals('|', Chars.Vertical);
  AssertEquals('+', Chars.TopLeft);
  AssertEquals('+', Chars.Cross);
end;

procedure TBorderTests.UnicodeKindsUseBoxDrawing;
begin
  AssertEquals(EncodeUtf8($250C), BorderChars(bkSquare, True).TopLeft);
  AssertEquals(EncodeUtf8($2501), BorderChars(bkHeavy, True).Horizontal);
  AssertEquals(EncodeUtf8($2554), BorderChars(bkDouble, True).TopLeft);
end;

procedure TBorderTests.RoundedChangesOnlyTheCorners;
var
  Square, Rounded: TBorderChars;
begin
  Square := BorderChars(bkSquare, True);
  Rounded := BorderChars(bkRounded, True);
  AssertEquals(EncodeUtf8($256D), Rounded.TopLeft);
  AssertEquals(EncodeUtf8($256F), Rounded.BottomRight);
  AssertEquals(Square.Horizontal, Rounded.Horizontal);
  AssertEquals(Square.Vertical, Rounded.Vertical);
  AssertEquals(Square.Cross, Rounded.Cross);
end;

procedure TBorderTests.WithoutUnicodeEverythingIsAscii;
var
  Kind: TBorderKind;
begin
  for Kind := bkAscii to bkDouble do
  begin
    AssertEquals('-', BorderChars(Kind, False).Horizontal);
    AssertEquals('+', BorderChars(Kind, False).TopLeft);
  end;
end;

procedure TBorderTests.NoneHasNoCharacters;
var
  Chars: TBorderChars;
begin
  Chars := BorderChars(bkNone, True);
  AssertEquals('', Chars.Horizontal);
  AssertEquals('', Chars.Vertical);
  AssertEquals('', Chars.TopLeft);
  AssertEquals('', Chars.TeeLeft);
end;

procedure TBorderTests.EveryUnicodeCharacterIsOneCellWide;
var
  Kind: TBorderKind;
  Chars: TBorderChars;
begin
  for Kind := bkAscii to bkDouble do
  begin
    Chars := BorderChars(Kind, True);
    AssertEquals(1, TextWidth(Chars.Horizontal));
    AssertEquals(1, TextWidth(Chars.Vertical));
    AssertEquals(1, TextWidth(Chars.TopLeft));
    AssertEquals(1, TextWidth(Chars.TopRight));
    AssertEquals(1, TextWidth(Chars.BottomLeft));
    AssertEquals(1, TextWidth(Chars.BottomRight));
    AssertEquals(1, TextWidth(Chars.Cross));
    AssertEquals(1, TextWidth(Chars.TeeDown));
    AssertEquals(1, TextWidth(Chars.TeeUp));
    AssertEquals(1, TextWidth(Chars.TeeRight));
    AssertEquals(1, TextWidth(Chars.TeeLeft));
  end;
end;

procedure TBorderTests.RepeatsText;
begin
  AssertEquals('ababab', RepeatText('ab', 3));
  AssertEquals('', RepeatText('ab', 0));
  AssertEquals('', RepeatText('ab', -2));
end;

initialization
  RegisterTest(TBorderTests);

end.
