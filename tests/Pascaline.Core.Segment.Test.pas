unit Pascaline.Core.Segment.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Core.Style,
  Pascaline.Core.Segment;

type
  TSegmentTests = class(TTestCase)
  published
    procedure MeasuresWidthInCells;
    procedure AddSegmentAppends;
    procedure PadsLinesWithPlainSpaces;
    procedure RendersStyleAndResetBetweenSegments;
    procedure MergesNeighboursWithTheSameStyle;
    procedure SwitchesStylesWithReset;
    procedure SkipsEmptySegments;
    procedure DropsStylingWithoutColor;
    procedure RendersHyperlinksWhenEnabled;
    procedure DropsHyperlinksWhenDisabled;
    procedure ClosesAndReopensLinksBetweenTargets;
    procedure RemovesControlCharactersFromLinkTargets;
    procedure JoinsLinesWithLineEnding;
  end;

  TWrapSegmentsTests = class(TTestCase)
  published
    procedure WrapsPlainText;
    procedure KeepsStylesOnEachLine;
    procedure KeepsWordsThatSpanSegments;
    procedure BreaksLongWordsByCell;
    procedure StartsNewLinesAtLineFeeds;
    procedure DropsSpacesAtBreaksAndStart;
    procedure WrapsWideCharactersByCell;
    procedure ReturnsOneEmptyLineForNothing;
    procedure KeepsLinksOnWrappedLines;
  end;

implementation

const
  Esc = #27;

function Red: TStyle;
begin
  Result := MakeStyle(ColorIndexed(AnsiRed), ColorDefault);
end;

function Blue: TStyle;
begin
  Result := MakeStyle(ColorIndexed(AnsiBlue), ColorDefault);
end;

function LineOf(const A, B: TSegment): TSegmentLine;
begin
  Result := nil;
  AddSegment(Result, A);
  AddSegment(Result, B);
end;

procedure TSegmentTests.MeasuresWidthInCells;
var
  Line: TSegmentLine;
begin
  Line := LineOf(MakeSegment(#$E6#$97#$A5#$E6#$9C#$AC, PlainStyle), MakeSegment('ab', Red));
  AssertEquals(6, SegmentLineWidth(Line));
end;

procedure TSegmentTests.AddSegmentAppends;
var
  Line: TSegmentLine;
begin
  Line := nil;
  AddSegment(Line, MakeSegment('a', PlainStyle));
  AddSegment(Line, MakeSegment('b', PlainStyle));
  AssertEquals(2, Length(Line));
  AssertEquals('b', Line[1].Text);
end;

procedure TSegmentTests.PadsLinesWithPlainSpaces;
var
  Line: TSegmentLine;
begin
  Line := nil;
  AddSegment(Line, MakeSegment('ab', Red));
  PadSegmentLine(Line, 5);
  AssertEquals(5, SegmentLineWidth(Line));
  AssertEquals(Esc + '[31mab' + Esc + '[0m   ', RenderSegmentLine(Line, cpAnsi16, False));
  PadSegmentLine(Line, 3);
  AssertEquals(5, SegmentLineWidth(Line));
end;

procedure TSegmentTests.RendersStyleAndResetBetweenSegments;
var
  Line: TSegmentLine;
begin
  Line := LineOf(MakeSegment('red', Red), MakeSegment(' x', PlainStyle));
  AssertEquals(Esc + '[31mred' + Esc + '[0m x', RenderSegmentLine(Line, cpAnsi16, False));
end;

procedure TSegmentTests.MergesNeighboursWithTheSameStyle;
var
  Line: TSegmentLine;
begin
  Line := LineOf(MakeSegment('a', Red), MakeSegment('b', Red));
  AssertEquals(Esc + '[31mab' + Esc + '[0m', RenderSegmentLine(Line, cpAnsi16, False));
end;

procedure TSegmentTests.SwitchesStylesWithReset;
var
  Line: TSegmentLine;
begin
  Line := LineOf(MakeSegment('a', Red), MakeSegment('b', Blue));
  AssertEquals(Esc + '[31ma' + Esc + '[0m' + Esc + '[34mb' + Esc + '[0m',
    RenderSegmentLine(Line, cpAnsi16, False));
end;

procedure TSegmentTests.SkipsEmptySegments;
var
  Line: TSegmentLine;
begin
  Line := LineOf(MakeSegment('', Red), MakeSegment('x', PlainStyle));
  AssertEquals('x', RenderSegmentLine(Line, cpAnsi16, False));
end;

procedure TSegmentTests.DropsStylingWithoutColor;
var
  Line: TSegmentLine;
begin
  Line := LineOf(MakeSegment('red', Red), MakeSegment(' x', PlainStyle));
  AssertEquals('red x', RenderSegmentLine(Line, cpNone, False));
end;

procedure TSegmentTests.RendersHyperlinksWhenEnabled;
var
  Line: TSegmentLine;
begin
  Line := nil;
  AddSegment(Line, MakeSegment('docs', PlainStyle, 'https://x.test'));
  AssertEquals(Esc + ']8;;https://x.test' + Esc + '\docs' + Esc + ']8;;' + Esc + '\',
    RenderSegmentLine(Line, cpAnsi16, True));
end;

procedure TSegmentTests.DropsHyperlinksWhenDisabled;
var
  Line: TSegmentLine;
begin
  Line := nil;
  AddSegment(Line, MakeSegment('docs', PlainStyle, 'https://x.test'));
  AssertEquals('docs', RenderSegmentLine(Line, cpAnsi16, False));
  AssertEquals('docs', RenderSegmentLine(Line, cpNone, True));
end;

procedure TSegmentTests.ClosesAndReopensLinksBetweenTargets;
var
  Line: TSegmentLine;
begin
  Line := LineOf(MakeSegment('a', PlainStyle, 'https://one.test'),
                 MakeSegment('b', PlainStyle, 'https://two.test'));
  AssertEquals(
    Esc + ']8;;https://one.test' + Esc + '\a' +
    Esc + ']8;;' + Esc + '\' + Esc + ']8;;https://two.test' + Esc + '\b' +
    Esc + ']8;;' + Esc + '\',
    RenderSegmentLine(Line, cpAnsi16, True));
end;

procedure TSegmentTests.RemovesControlCharactersFromLinkTargets;
var
  Line: TSegmentLine;
begin
  Line := nil;
  AddSegment(Line, MakeSegment('x', PlainStyle, 'ht' + Esc + 'tp' + #7 + '://a'));
  AssertEquals(Esc + ']8;;http://a' + Esc + '\x' + Esc + ']8;;' + Esc + '\',
    RenderSegmentLine(Line, cpAnsi16, True));
end;

procedure TSegmentTests.JoinsLinesWithLineEnding;
var
  Lines: TSegmentLines;
begin
  Lines := nil;
  SetLength(Lines, 2);
  AddSegment(Lines[0], MakeSegment('one', PlainStyle));
  AddSegment(Lines[1], MakeSegment('two', PlainStyle));
  AssertEquals('one' + LineEnding + 'two', RenderSegmentLines(Lines, cpNone, False));
end;

function OneSegment(const Value: string; const Style: TStyle): TSegmentLine;
begin
  Result := nil;
  AddSegment(Result, MakeSegment(Value, Style));
end;

procedure TWrapSegmentsTests.WrapsPlainText;
var
  Lines: TSegmentLines;
begin
  Lines := WrapSegments(OneSegment('hello world', PlainStyle), 5);
  AssertEquals(2, Length(Lines));
  AssertEquals('hello', Lines[0][0].Text);
  AssertEquals('world', Lines[1][0].Text);
end;

procedure TWrapSegmentsTests.KeepsStylesOnEachLine;
var
  Line: TSegmentLine;
  Lines: TSegmentLines;
begin
  Line := LineOf(MakeSegment('hello ', Red), MakeSegment('world', Blue));
  Lines := WrapSegments(Line, 5);
  AssertEquals(2, Length(Lines));
  AssertEquals(Esc + '[31mhello' + Esc + '[0m', RenderSegmentLine(Lines[0], cpAnsi16, False));
  AssertEquals(Esc + '[34mworld' + Esc + '[0m', RenderSegmentLine(Lines[1], cpAnsi16, False));
end;

procedure TWrapSegmentsTests.KeepsWordsThatSpanSegments;
var
  Line: TSegmentLine;
  Lines: TSegmentLines;
begin
  Line := LineOf(MakeSegment('foo', Red), MakeSegment('bar baz', PlainStyle));
  Lines := WrapSegments(Line, 6);
  AssertEquals(2, Length(Lines));
  AssertEquals(2, Length(Lines[0]));
  AssertEquals('foo', Lines[0][0].Text);
  AssertEquals('bar', Lines[0][1].Text);
  AssertEquals('baz', Lines[1][0].Text);
end;

procedure TWrapSegmentsTests.BreaksLongWordsByCell;
var
  Lines: TSegmentLines;
begin
  Lines := WrapSegments(OneSegment('abcdefgh', Red), 3);
  AssertEquals(3, Length(Lines));
  AssertEquals('abc', Lines[0][0].Text);
  AssertEquals('def', Lines[1][0].Text);
  AssertEquals('gh', Lines[2][0].Text);
  AssertEquals(1, Length(Lines[0]));
end;

procedure TWrapSegmentsTests.StartsNewLinesAtLineFeeds;
var
  Lines: TSegmentLines;
begin
  Lines := WrapSegments(OneSegment('a'#10'b', PlainStyle), 10);
  AssertEquals(2, Length(Lines));
  AssertEquals('a', Lines[0][0].Text);
  AssertEquals('b', Lines[1][0].Text);
end;

procedure TWrapSegmentsTests.DropsSpacesAtBreaksAndStart;
var
  Lines: TSegmentLines;
begin
  Lines := WrapSegments(OneSegment('  ab  cd', PlainStyle), 4);
  AssertEquals(2, Length(Lines));
  AssertEquals('ab', Lines[0][0].Text);
  AssertEquals(1, Length(Lines[0]));
  AssertEquals('cd', Lines[1][0].Text);
end;

procedure TWrapSegmentsTests.WrapsWideCharactersByCell;
var
  Lines: TSegmentLines;
begin
  Lines := WrapSegments(OneSegment(#$E6#$97#$A5#$E6#$9C#$AC#$E8#$AA#$9E, PlainStyle), 4);
  AssertEquals(2, Length(Lines));
  AssertEquals(#$E6#$97#$A5#$E6#$9C#$AC, Lines[0][0].Text);
  AssertEquals(#$E8#$AA#$9E, Lines[1][0].Text);
end;

procedure TWrapSegmentsTests.ReturnsOneEmptyLineForNothing;
var
  Lines: TSegmentLines;
begin
  Lines := WrapSegments(nil, 10);
  AssertEquals(1, Length(Lines));
  AssertEquals(0, Length(Lines[0]));
end;

procedure TWrapSegmentsTests.KeepsLinksOnWrappedLines;
var
  Lines: TSegmentLines;
  Line: TSegmentLine;
begin
  Line := nil;
  AddSegment(Line, MakeSegment('aaa bbb', PlainStyle, 'https://x.test'));
  Lines := WrapSegments(Line, 3);
  AssertEquals(2, Length(Lines));
  AssertEquals('https://x.test', Lines[0][0].Link);
  AssertEquals('https://x.test', Lines[1][0].Link);
end;

initialization
  RegisterTest(TSegmentTests);
  RegisterTest(TWrapSegmentsTests);

end.
