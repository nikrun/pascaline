unit Pascaline.Text.Tests;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Text;

type
  TUtf8Tests = class(TTestCase)
  published
    procedure RoundTripsCodePoints;
    procedure InvalidBytesBecomeReplacementChar;
    procedure OverlongAndSurrogatesAreRejected;
    procedure TruncatedSequenceIsRejected;
  end;

  TWidthTests = class(TTestCase)
  published
    procedure AsciiIsOneCellPerCharacter;
    procedure ControlCharactersHaveNoWidth;
    procedure CjkAndFullwidthTakeTwoCells;
    procedure CombiningMarksTakeNoCell;
    procedure EmojiTakeTwoCells;
    procedure ZeroWidthJoinerSequenceIsOneEmoji;
    procedure SkinToneModifierFusesWithBase;
    procedure FlagIsTwoCells;
    procedure PresentationSelectorWidensTextEmoji;
    procedure KeycapIsTwoCells;
    procedure AnsiSequencesAreInvisible;
    procedure HyperlinkTextIsMeasuredWithoutUrl;
  end;

  TAnsiTests = class(TTestCase)
  published
    procedure ScanAnsiRecognizesCsi;
    procedure ScanAnsiRecognizesOscWithBellAndStringTerminator;
    procedure ScanAnsiIgnoresPlainText;
    procedure ScanAnsiHandlesTruncatedSequences;
    procedure StripAnsiRemovesAllSequences;
  end;

  TAlignTests = class(TTestCase)
  published
    procedure AlignsByCellsNotBytes;
    procedure LongerTextIsNotChanged;
    procedure CenterSplitsPadding;
    procedure AnsiDoesNotCountForPadding;
  end;

  TTruncateTests = class(TTestCase)
  published
    procedure ShortTextIsUnchanged;
    procedure CutsAndAppendsEllipsis;
    procedure NeverSplitsWideCharacters;
    procedure KeepsStyleResets;
    procedure TooNarrowForEllipsisDropsIt;
  end;

  TWrapTests = class(TTestCase)
  published
    procedure WrapsAtSpaces;
    procedure BreaksLongWords;
    procedure KeepsExistingLineBreaks;
    procedure WrapsByCellWidth;
    procedure DropsSpacesAtBreak;
    procedure KeepsLeadingIndent;
    procedure ColorsContinueOnNextLine;
    procedure HyperlinksContinueOnNextLine;
    procedure HandlesCarriageReturnLineFeed;
  end;

implementation

const
  Esc = #27;

function Cp(CodePoint: Cardinal): string;
begin
  Result := EncodeUtf8(CodePoint);
end;

function Joined(const Lines: TTextLines): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Lines) do
  begin
    if I > 0 then
      Result := Result + '|';
    Result := Result + Lines[I];
  end;
end;

{ TUtf8Tests }

procedure TUtf8Tests.RoundTripsCodePoints;
var
  Values: array[0..5] of Cardinal = ($41, $E9, $20AC, $1F600, $10FFFF, $7FF);
  I, Index: Integer;
  Encoded: string;
begin
  for I := Low(Values) to High(Values) do
  begin
    Encoded := EncodeUtf8(Values[I]);
    Index := 1;
    AssertEquals(Values[I], DecodeUtf8(Encoded, Index));
    AssertEquals(Length(Encoded) + 1, Index);
  end;
end;

procedure TUtf8Tests.InvalidBytesBecomeReplacementChar;
var
  Index: Integer;
begin
  Index := 1;
  AssertEquals($FFFD, DecodeUtf8(#$FF'a', Index));
  AssertEquals(2, Index);
  Index := 1;
  AssertEquals($FFFD, DecodeUtf8(#$80, Index));
  AssertEquals(2, Index);
end;

procedure TUtf8Tests.OverlongAndSurrogatesAreRejected;
var
  Index: Integer;
begin
  Index := 1;
  AssertEquals($FFFD, DecodeUtf8(#$C0#$80, Index));   // overlong NUL
  Index := 1;
  AssertEquals($FFFD, DecodeUtf8(#$ED#$A0#$80, Index)); // U+D800 surrogate
  AssertEquals(Cp($FFFD), EncodeUtf8($D800));            // cannot be encoded either
end;

procedure TUtf8Tests.TruncatedSequenceIsRejected;
var
  Index: Integer;
begin
  Index := 1;
  AssertEquals($FFFD, DecodeUtf8(#$E2#$82, Index));
  AssertEquals(2, Index);
end;

{ TWidthTests }

procedure TWidthTests.AsciiIsOneCellPerCharacter;
begin
  AssertEquals(0, TextWidth(''));
  AssertEquals(3, TextWidth('abc'));
  AssertEquals(1, TextWidth(Cp($E9)));
end;

procedure TWidthTests.ControlCharactersHaveNoWidth;
begin
  AssertEquals(2, TextWidth('a'#9'b'));
  AssertEquals(2, TextWidth('a'#10'b'));
  AssertEquals(0, CodePointWidth(7));
  AssertEquals(0, CodePointWidth($7F));
end;

procedure TWidthTests.CjkAndFullwidthTakeTwoCells;
begin
  AssertEquals(4, TextWidth(Cp($65E5) + Cp($672C)));
  AssertEquals(2, TextWidth(Cp($FF21)));      // fullwidth A
  AssertEquals(2, TextWidth(Cp($AC00)));      // Hangul syllable
end;

procedure TWidthTests.CombiningMarksTakeNoCell;
begin
  AssertEquals(1, TextWidth('e' + Cp($0301)));
  AssertEquals(0, CodePointWidth($0301));
  AssertEquals(0, CodePointWidth($200B));     // zero width space
end;

procedure TWidthTests.EmojiTakeTwoCells;
begin
  AssertEquals(2, TextWidth(Cp($1F600)));
  AssertEquals(2, TextWidth(Cp($2728)));      // sparkles
  AssertEquals(4, TextWidth(Cp($1F600) + Cp($1F41B)));
end;

procedure TWidthTests.ZeroWidthJoinerSequenceIsOneEmoji;
begin
  // man, ZWJ, woman, ZWJ, girl
  AssertEquals(2, TextWidth(Cp($1F468) + Cp($200D) + Cp($1F469) + Cp($200D) + Cp($1F467)));
end;

procedure TWidthTests.SkinToneModifierFusesWithBase;
begin
  AssertEquals(2, TextWidth(Cp($1F44D) + Cp($1F3FD)));
end;

procedure TWidthTests.FlagIsTwoCells;
begin
  AssertEquals(2, TextWidth(Cp($1F1E9) + Cp($1F1EA)));
  AssertEquals(4, TextWidth(Cp($1F1E9) + Cp($1F1EA) + Cp($1F1EB) + Cp($1F1F7)));
end;

procedure TWidthTests.PresentationSelectorWidensTextEmoji;
begin
  AssertEquals(1, TextWidth(Cp($2764)));                 // heart, text presentation
  AssertEquals(2, TextWidth(Cp($2764) + Cp($FE0F)));     // heart + emoji selector
  AssertEquals(1, TextWidth('a' + Cp($FE0F)));           // not an emoji: unchanged
end;

procedure TWidthTests.KeycapIsTwoCells;
begin
  AssertEquals(2, TextWidth('1' + Cp($FE0F) + Cp($20E3)));
end;

procedure TWidthTests.AnsiSequencesAreInvisible;
begin
  AssertEquals(3, TextWidth(Esc + '[31mred' + Esc + '[0m'));
  AssertEquals(3, TextWidth(Esc + '[38;2;1;2;3mred' + Esc + '[0m'));
end;

procedure TWidthTests.HyperlinkTextIsMeasuredWithoutUrl;
begin
  AssertEquals(4, TextWidth(Esc + ']8;;https://example.com' + Esc + '\' + 'link' +
    Esc + ']8;;' + Esc + '\'));
  AssertEquals(4, TextWidth(Esc + ']8;;https://example.com' + #7 + 'link' +
    Esc + ']8;;' + #7));
end;

{ TAnsiTests }

procedure TAnsiTests.ScanAnsiRecognizesCsi;
begin
  AssertEquals(5, ScanAnsi('x' + Esc + '[31mred', 2));
  AssertEquals(3, ScanAnsi(Esc + '[m', 1));
  AssertEquals(6, ScanAnsi(Esc + '[?25h', 1));
end;

procedure TAnsiTests.ScanAnsiRecognizesOscWithBellAndStringTerminator;
begin
  AssertEquals(7, ScanAnsi(Esc + ']0;ab' + #7 + 'x', 1));
  AssertEquals(8, ScanAnsi(Esc + ']0;ab' + Esc + '\' + 'x', 1));
end;

procedure TAnsiTests.ScanAnsiIgnoresPlainText;
begin
  AssertEquals(0, ScanAnsi('abc', 1));
  AssertEquals(0, ScanAnsi('', 1));
  AssertEquals(0, ScanAnsi('abc', 9));
end;

procedure TAnsiTests.ScanAnsiHandlesTruncatedSequences;
begin
  AssertEquals(1, ScanAnsi(Esc, 1));
  AssertEquals(2, ScanAnsi(Esc + '[', 1));
  AssertEquals(4, ScanAnsi(Esc + ']ab', 1));
end;

procedure TAnsiTests.StripAnsiRemovesAllSequences;
begin
  AssertEquals('red and link', StripAnsi(Esc + '[31mred' + Esc + '[0m and ' +
    Esc + ']8;;u' + Esc + '\' + 'link' + Esc + ']8;;' + Esc + '\'));
end;

{ TAlignTests }

procedure TAlignTests.AlignsByCellsNotBytes;
begin
  AssertEquals(Cp($65E5) + Cp($672C) + '  ', AlignLeft(Cp($65E5) + Cp($672C), 6));
  AssertEquals('  ' + Cp($65E5) + Cp($672C), AlignRight(Cp($65E5) + Cp($672C), 6));
  AssertEquals('ab   ', AlignLeft('ab', 5));
end;

procedure TAlignTests.LongerTextIsNotChanged;
begin
  AssertEquals('abcdef', AlignLeft('abcdef', 3));
  AssertEquals('abcdef', AlignRight('abcdef', 3));
  AssertEquals('abcdef', AlignCenter('abcdef', 3));
end;

procedure TAlignTests.CenterSplitsPadding;
begin
  AssertEquals(' ab  ', AlignCenter('ab', 5));
  AssertEquals('  ab  ', AlignCenter('ab', 6));
end;

procedure TAlignTests.AnsiDoesNotCountForPadding;
var
  Styled: string;
begin
  Styled := Esc + '[31mab' + Esc + '[0m';
  AssertEquals(Styled + '   ', AlignLeft(Styled, 5));
end;

{ TTruncateTests }

procedure TTruncateTests.ShortTextIsUnchanged;
begin
  AssertEquals('hello', TruncateText('hello', 5));
  AssertEquals('hello', TruncateText('hello', 10));
end;

procedure TTruncateTests.CutsAndAppendsEllipsis;
begin
  AssertEquals('Hello W' + DefaultEllipsis, TruncateText('Hello World', 8));
  AssertEquals('Hello...', TruncateText('Hello World', 8, '...'));
end;

procedure TTruncateTests.NeverSplitsWideCharacters;
var
  Source, Cut: string;
begin
  // 7 CJK characters = 14 cells, limit 7: budget 6 cells = 3 characters + ellipsis
  Source := Cp($65E5) + Cp($672C) + Cp($8A9E) + Cp($30C6) + Cp($30AD) + Cp($30B9) + Cp($30C8);
  Cut := TruncateText(Source, 7);
  AssertEquals(7, TextWidth(Cut));
  AssertEquals(Cp($65E5) + Cp($672C) + Cp($8A9E) + DefaultEllipsis, Cut);
  // an odd limit leaves one cell unused instead of splitting a character
  Cut := TruncateText(Source, 6);
  AssertEquals(Cp($65E5) + Cp($672C) + DefaultEllipsis, Cut);
end;

procedure TTruncateTests.KeepsStyleResets;
var
  Cut: string;
begin
  Cut := TruncateText(Esc + '[31mHello World' + Esc + '[0m', 8);
  AssertEquals('Hello W' + DefaultEllipsis, StripAnsi(Cut));
  AssertEquals(8, TextWidth(Cut));
  AssertEquals(Esc + '[31mHello W' + DefaultEllipsis + Esc + '[0m', Cut);
end;

procedure TTruncateTests.TooNarrowForEllipsisDropsIt;
begin
  AssertEquals('ab', TruncateText('abcdef', 2, '....'));
end;

{ TWrapTests }

procedure TWrapTests.WrapsAtSpaces;
begin
  AssertEquals('the quick|brown fox', Joined(WordWrap('the quick brown fox', 10)));
  AssertEquals('hello', Joined(WordWrap('hello', 80)));
end;

procedure TWrapTests.BreaksLongWords;
begin
  AssertEquals('abcd|efgh|ij', Joined(WordWrap('abcdefghij', 4)));
  AssertEquals('ab|abcd|efgh', Joined(WordWrap('ab abcdefgh', 4)));
end;

procedure TWrapTests.KeepsExistingLineBreaks;
begin
  AssertEquals('a||b', Joined(WordWrap('a'#10#10'b', 10)));
  AssertEquals('', Joined(WordWrap('', 10)));
end;

procedure TWrapTests.WrapsByCellWidth;
var
  Wide: string;
begin
  Wide := Cp($65E5) + Cp($672C) + Cp($8A9E);   // 6 cells
  AssertEquals(Cp($65E5) + Cp($672C) + '|' + Cp($8A9E), Joined(WordWrap(Wide, 4)));
  // a word that fits on one line is moved as a whole instead of being split
  AssertEquals('ab|' + Cp($65E5) + Cp($672C), Joined(WordWrap('ab ' + Cp($65E5) + Cp($672C), 5)));
  AssertEquals('ab ' + Cp($65E5) + '|' + Cp($672C), Joined(WordWrap('ab ' + Cp($65E5) + ' ' + Cp($672C), 6)));
end;

procedure TWrapTests.DropsSpacesAtBreak;
begin
  AssertEquals('ab|cd', Joined(WordWrap('ab  cd', 4)));
  AssertEquals('ab|cd', Joined(WordWrap('ab cd ', 2)));
end;

procedure TWrapTests.KeepsLeadingIndent;
begin
  AssertEquals('  ab cd', Joined(WordWrap('  ab cd', 10)));
end;

procedure TWrapTests.ColorsContinueOnNextLine;
var
  Lines: TTextLines;
begin
  Lines := WordWrap(Esc + '[31maaa bbb' + Esc + '[0m', 3);
  AssertEquals(2, Length(Lines));
  AssertEquals(Esc + '[31maaa' + Esc + '[0m', Lines[0]);
  AssertEquals(Esc + '[31mbbb' + Esc + '[0m', Lines[1]);
end;

procedure TWrapTests.HyperlinksContinueOnNextLine;
var
  Open, Close: string;
  Lines: TTextLines;
begin
  Open := Esc + ']8;;https://x.test' + Esc + '\';
  Close := Esc + ']8;;' + Esc + '\';
  Lines := WordWrap(Open + 'aaa bbb' + Close, 3);
  AssertEquals(2, Length(Lines));
  AssertEquals(Open + 'aaa' + Close, Lines[0]);
  AssertEquals(Open + 'bbb' + Close, Lines[1]);
end;

procedure TWrapTests.HandlesCarriageReturnLineFeed;
begin
  AssertEquals('a|b', Joined(WordWrap('a'#13#10'b', 10)));
end;

initialization
  RegisterTest(TUtf8Tests);
  RegisterTest(TWidthTests);
  RegisterTest(TAnsiTests);
  RegisterTest(TAlignTests);
  RegisterTest(TTruncateTests);
  RegisterTest(TWrapTests);

end.
