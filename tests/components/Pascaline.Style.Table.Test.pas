unit Pascaline.Style.Table.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Text,
  Pascaline.Core.Style, Pascaline.Core.Segment, Pascaline.Core.Render,
  Pascaline.Style.Border, Pascaline.Style.Table;

type
  TTableTests = class(TTestCase)
  published
    procedure DrawsAsciiBorderWithAlignedColumns;
    procedure DrawsRoundedUnicodeBorder;
    procedure FallsBackToAsciiWithoutUnicode;
    procedure BorderlessTableIsAnAlignedList;
    procedure HidingTheHeaderExcludesItFromSizing;
    procedure SeparatesRowsOnRequest;
    procedure FillsMissingCells;
    procedure ShrinksColumnsAndWrapsCells;
    procedure OverflowsOnlyWhenWordsCannotShrink;
    procedure KeepsNarrowColumnsWholeAndShrinksTheWidestOne;
    procedure KeepsWordsWholeWhileTheyFit;
    procedure MeasuresBorderedWidth;
    procedure AppliesHeaderAndColumnStyles;
    procedure EmptyTableRendersNothing;
  end;

implementation

const
  Esc = #27;

function Fruit(Border: TBorderKind): ITable;
begin
  Result := NewTable;
  Result.AddColumn('Name', caLeft);
  Result.AddColumn('Qty', caRight);
  Result.AddRow(['apple', '3']);
  Result.AddRow(['fig', '12']);
  Result.SetBorder(Border, PlainStyle);
end;

function Plain(const Renderable: IRenderable; Width: Integer; Unicode: Boolean): string;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(Width, cpNone, False);
  Options.Unicode := Unicode;
  Result := RenderToString(Renderable, Options);
end;

function Join(const Lines: array of string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Lines) do
  begin
    if I > 0 then
      Result := Result + LineEnding;
    Result := Result + Lines[I];
  end;
end;

procedure TTableTests.DrawsAsciiBorderWithAlignedColumns;
begin
  AssertEquals(
    Join(['+-------+-----+',
          '| Name  | Qty |',
          '+-------+-----+',
          '| apple |   3 |',
          '| fig   |  12 |',
          '+-------+-----+']),
    Plain(Fruit(bkAscii), 80, True));
end;

procedure TTableTests.DrawsRoundedUnicodeBorder;
var
  Lines: TSegmentLines;
  First, Last: string;
begin
  Lines := Fruit(bkRounded).Render(MakeRenderOptions(80, cpNone, False));
  AssertEquals(6, Length(Lines));
  First := Lines[0][0].Text;
  Last := Lines[5][0].Text;
  AssertEquals(EncodeUtf8($256D), Copy(First, 1, 3));
  AssertEquals(15, TextWidth(First));
  AssertEquals(15, TextWidth(Last));
  AssertEquals(EncodeUtf8($2570), Copy(Last, 1, 3));
end;

procedure TTableTests.FallsBackToAsciiWithoutUnicode;
var
  Output: string;
begin
  Output := Plain(Fruit(bkRounded), 80, False);
  AssertEquals('+-------+-----+', Copy(Output, 1, 15));
end;

procedure TTableTests.BorderlessTableIsAnAlignedList;
begin
  AssertEquals(
    Join(['Name   Qty',
          'apple    3',
          'fig     12']),
    Plain(Fruit(bkNone), 80, True));
end;

procedure TTableTests.HidingTheHeaderExcludesItFromSizing;
var
  Table: ITable;
begin
  Table := Fruit(bkAscii);
  Table.SetShowHeader(False);
  AssertEquals(
    Join(['+-------+----+',
          '| apple |  3 |',
          '| fig   | 12 |',
          '+-------+----+']),
    Plain(Table, 80, True));
end;

procedure TTableTests.SeparatesRowsOnRequest;
var
  Table: ITable;
begin
  Table := Fruit(bkAscii);
  Table.SetRowSeparators(True);
  AssertEquals(
    Join(['+-------+-----+',
          '| Name  | Qty |',
          '+-------+-----+',
          '| apple |   3 |',
          '+-------+-----+',
          '| fig   |  12 |',
          '+-------+-----+']),
    Plain(Table, 80, True));
end;

procedure TTableTests.FillsMissingCells;
var
  Table: ITable;
begin
  Table := NewTable;
  Table.AddColumn('A', caLeft);
  Table.AddColumn('B', caLeft);
  Table.AddRow(['x']);
  Table.AddRow(['y', 'z', 'ignored']);
  AssertEquals(Join(['A  B', 'x  ', 'y  z']), Plain(Table, 80, True));
end;

procedure TTableTests.ShrinksColumnsAndWrapsCells;
var
  Table: ITable;
  Lines: TSegmentLines;
  I: Integer;
begin
  Table := NewTable;
  Table.AddColumn('T', caLeft);
  Table.AddRow(['aaaa bbbb cccc']);
  Table.SetBorder(bkAscii, PlainStyle);
  Lines := Table.Render(MakeRenderOptions(12, cpNone, False));
  AssertEquals(7, Length(Lines));   // top, header, separator, 3 text lines, bottom
  for I := 0 to High(Lines) do
    AssertEquals(12, SegmentLineWidth(Lines[I]));
  AssertEquals('| aaaa     |', Lines[3][0].Text + Lines[3][1].Text + Lines[3][2].Text);
end;

procedure TTableTests.OverflowsOnlyWhenWordsCannotShrink;
var
  Table: ITable;
  Lines: TSegmentLines;
  I: Integer;
begin
  Table := NewTable;
  Table.AddColumn('one', caLeft);
  Table.AddColumn('two', caLeft);
  Table.AddColumn('three', caLeft);
  Table.AddRow(['wwwwwwww', 'wwwwwwww', 'wwwwwwww']);
  Table.SetBorder(bkAscii, PlainStyle);
  Lines := Table.Render(MakeRenderOptions(10, cpNone, False));
  AssertTrue(Length(Lines) >= 5);
  for I := 1 to High(Lines) do
    AssertEquals(SegmentLineWidth(Lines[0]), SegmentLineWidth(Lines[I]));
end;

procedure TTableTests.KeepsNarrowColumnsWholeAndShrinksTheWidestOne;
var
  Table: ITable;
begin
  Table := NewTable;
  Table.AddColumn('SIZE', caRight);
  Table.AddColumn('PATH', caLeft);
  Table.AddRow(['588.3 MB', 'C:/very/long/path/that/cannot/break/at/spaces']);
  // 40 cells: the narrow SIZE column keeps its 8, only PATH is cut.
  AssertEquals(
    Join(['    SIZE  PATH',
          '588.3 MB  C:/very/long/path/that/cannot/',
          '          break/at/spaces']),
    Plain(Table, 40, True));
end;

procedure TTableTests.KeepsWordsWholeWhileTheyFit;
var
  Table: ITable;
begin
  Table := NewTable;
  Table.AddColumn('A', caLeft);
  Table.AddColumn('B', caLeft);
  Table.AddRow(['alpha-beta-gamma', 'one two three four five six seven']);
  // The long word of column A fits next to B, so only B wraps at spaces.
  AssertEquals(
    Join(['A                 B',
          'alpha-beta-gamma  one two three four',
          '                  five six seven']),
    Plain(Table, 40, True));
end;

procedure TTableTests.MeasuresBorderedWidth;
var
  Measured: TMeasurement;
begin
  Measured := Fruit(bkAscii).Measure(80);
  AssertEquals(15, Measured.Minimum);
  AssertEquals(15, Measured.Maximum);
  Measured := Fruit(bkAscii).Measure(10);
  AssertEquals(10, Measured.Maximum);
  Measured := Fruit(bkNone).Measure(80);
  AssertEquals(10, Measured.Maximum);
end;

procedure TTableTests.AppliesHeaderAndColumnStyles;
var
  Table: ITable;
  Red: TStyle;
begin
  Red := MakeStyle(ColorIndexed(AnsiRed), ColorDefault);
  Table := NewTable;
  Table.AddColumn('A', caLeft);
  Table.AddRow(['x']);
  Table.SetColumnStyle(0, Red);
  AssertEquals(Esc + '[1mA' + Esc + '[0m' + LineEnding + Esc + '[31mx' + Esc + '[0m',
    RenderToString(Table, MakeRenderOptions(80, cpAnsi16, False)));
end;

procedure TTableTests.EmptyTableRendersNothing;
begin
  AssertEquals(0, Length(NewTable.Render(MakeRenderOptions(80, cpNone, False))));
  AssertEquals(0, NewTable.Measure(80).Maximum);
end;

initialization
  RegisterTest(TTableTests);

end.
