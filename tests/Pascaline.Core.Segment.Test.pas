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

initialization
  RegisterTest(TSegmentTests);

end.
