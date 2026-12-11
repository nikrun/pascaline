{
  Pascaline.Style.Table - tables that fit the terminal.

  Columns get the width their content wants. When the table is wider than the
  terminal, the columns share the available width fairly: narrow columns stay
  whole and only the widest ones shrink, and cell text is word-wrapped. Without a border the table
  looks like a plain list of aligned columns (the style of command overviews).

  A table is an IRenderable, so it can be wrapped in a panel or combined with
  other renderables. Cells hold plain text.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Style.Table;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Style, Pascaline.Core.Segment, Pascaline.Core.Render, Pascaline.Style.Border;

type
  { Horizontal alignment of cell text inside a table column. }
  TColumnAlign = (
    caLeft,  // Left-aligned text padded on the right
    caRight, // Right-aligned text padded on the left
    caCenter // Centered text padded on both sides
  );

  { Width-adaptive table `IRenderable` with plain-text cells and optional
    borders, headers, and row separators. }
  ITable = interface(IRenderable)
    { Appends a column with `Header` and `Align`, returning its 0-based index. }
    function AddColumn(const Header: string; Align: TColumnAlign): Integer;
    { Appends a row of plain-text cells. Missing cells default to `''`;
      surplus cells beyond the column count are ignored. }
    procedure AddRow(const Cells: array of string);
    { Sets the `Style` for the 0-based `Column` index; out-of-range indexes are
      ignored. }
    procedure SetColumnStyle(Column: Integer; const Style: TStyle);
    { Sets the table border `Kind` and border `Style`. }
    procedure SetBorder(Kind: TBorderKind; const Style: TStyle);
    { Sets the `Style` applied to the header row. }
    procedure SetHeaderStyle(const Style: TStyle);
    { Shows or hides the column header row. }
    procedure SetShowHeader(Visible: Boolean);
    { Enables or disables horizontal separator lines between data rows (only
      drawn when a border is active). }
    procedure SetRowSeparators(Visible: Boolean);
  end;

{ Creates a new `ITable`.

  **Defaults:** `bkNone` border (plain aligned columns), visible header when at
  least one header is non-empty, `PlainStyle` cells/borders, and no row
  separators.

  ```pascal
  Table := NewTable;
  Table.AddColumn('Name', caLeft);
  Table.AddColumn('Count', caRight);
  Table.AddRow(['units', '20']);
  ``` }
function NewTable: ITable;

implementation

uses
  SysUtils, Pascaline.Text;

const
  CellPadding = 1;     // spaces on each side of a cell in bordered tables
  ColumnGap = 2;       // spaces between columns in tables without border

type
  TIntArray = array of Integer;
  TCells = array of string;

  TColumn = record
    Header: string;
    Align: TColumnAlign;
    Style: TStyle;
  end;

  TTable = class(TInterfacedObject, ITable)
  private
    FColumns: array of TColumn;
    FRows: array of TCells;
    FBorder: TBorderKind;
    FBorderStyle: TStyle;
    FHeaderStyle: TStyle;
    FShowHeader: Boolean;
    FRowSeparators: Boolean;
    function HasHeader: Boolean;
    function Overhead: Integer;
    procedure Naturals(out MinWidths, MaxWidths: TIntArray);
    function RuleLine(const Chars: TBorderChars; const Left, Middle, Right: string;
      const Widths: TIntArray): TSegmentLine;
    procedure AddRowLines(var Lines: TSegmentLines; const Cells: TCells; IsHeader: Boolean;
      const Widths: TIntArray; const Chars: TBorderChars);
  public
    constructor Create;
    function AddColumn(const Header: string; Align: TColumnAlign): Integer;
    procedure AddRow(const Cells: array of string);
    procedure SetColumnStyle(Column: Integer; const Style: TStyle);
    procedure SetBorder(Kind: TBorderKind; const Style: TStyle);
    procedure SetHeaderStyle(const Style: TStyle);
    procedure SetShowHeader(Visible: Boolean);
    procedure SetRowSeparators(Visible: Boolean);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

function Sum(const Values: TIntArray): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Values) do
    Inc(Result, Values[I]);
end;

{ The width every column gets at "water level" Level: as wide as it wants, but
  at least Floor and at most Cap. }
function WidthAtLevel(Level, Floor, Cap: Integer): Integer;
begin
  Result := Level;
  if Result < Floor then
    Result := Floor;
  if Result > Cap then
    Result := Cap;
end;

{ Shares Available cells: all columns are raised to the same width, except that
  no column gets less than its Floor or more than its Cap. Narrow columns reach
  their Cap first, so only the widest columns wrap. Cells that remain after the
  highest whole level go to the columns that can still grow, from the left. }
function ShareWidths(const Floors, Caps: TIntArray; Available: Integer): TIntArray;
var
  Count, I, Level, Total, Leftover, Highest: Integer;
  Progress: Boolean;
begin
  Count := Length(Floors);
  Result := nil;
  SetLength(Result, Count);

  Highest := 0;
  for I := 0 to Count - 1 do
    if Caps[I] > Highest then
      Highest := Caps[I];

  Level := Highest;
  repeat
    Total := 0;
    for I := 0 to Count - 1 do
      Inc(Total, WidthAtLevel(Level, Floors[I], Caps[I]));
    if (Total <= Available) or (Level <= 0) then
      Break;
    Dec(Level);
  until False;

  Leftover := Available;
  for I := 0 to Count - 1 do
  begin
    Result[I] := WidthAtLevel(Level, Floors[I], Caps[I]);
    Dec(Leftover, Result[I]);
  end;

  while Leftover > 0 do
  begin
    Progress := False;
    for I := 0 to Count - 1 do
      if (Leftover > 0) and (Result[I] < Caps[I]) then
      begin
        Inc(Result[I]);
        Dec(Leftover);
        Progress := True;
      end;
    if not Progress then
      Break;
  end;
end;

{ Distributes Available cells over columns that want between Min and Max. When
  every word fits, columns keep their words whole; when it cannot, the widest
  columns are cut first and narrow ones stay whole. }
function FitWidths(const MinWidths, MaxWidths: TIntArray; Available: Integer): TIntArray;
var
  Count, I: Integer;
  Ones: TIntArray;
begin
  Count := Length(MinWidths);
  if Available < Count then
    Available := Count;

  if Sum(MaxWidths) <= Available then
  begin
    Result := Copy(MaxWidths, 0, Count);
    Exit;
  end;

  if Sum(MinWidths) <= Available then
    Exit(ShareWidths(MinWidths, MaxWidths, Available));

  Ones := nil;
  SetLength(Ones, Count);
  for I := 0 to Count - 1 do
    Ones[I] := 1;
  Result := ShareWidths(Ones, MaxWidths, Available);
end;

function AlignCell(const Value: string; Width: Integer; Align: TColumnAlign): string;
begin
  case Align of
    caRight:  Result := AlignRight(Value, Width);
    caCenter: Result := AlignCenter(Value, Width);
  else
    Result := AlignLeft(Value, Width);
  end;
end;

procedure AppendLine(var Lines: TSegmentLines; const Line: TSegmentLine);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Line;
end;

{ TTable }

constructor TTable.Create;
begin
  inherited Create;
  FBorder := bkNone;
  FBorderStyle := PlainStyle;
  FHeaderStyle := MakeStyle(ColorDefault, ColorDefault, [teBold]);
  FShowHeader := True;
  FRowSeparators := False;
end;

function TTable.AddColumn(const Header: string; Align: TColumnAlign): Integer;
begin
  SetLength(FColumns, Length(FColumns) + 1);
  Result := High(FColumns);
  FColumns[Result].Header := Header;
  FColumns[Result].Align := Align;
  FColumns[Result].Style := PlainStyle;
end;

procedure TTable.AddRow(const Cells: array of string);
var
  Row: TCells;
  I: Integer;
begin
  SetLength(Row, Length(FColumns));
  for I := 0 to High(Row) do
    if I <= High(Cells) then
      Row[I] := Cells[I]
    else
      Row[I] := '';
  SetLength(FRows, Length(FRows) + 1);
  FRows[High(FRows)] := Row;
end;

procedure TTable.SetColumnStyle(Column: Integer; const Style: TStyle);
begin
  if (Column >= 0) and (Column <= High(FColumns)) then
    FColumns[Column].Style := Style;
end;

procedure TTable.SetBorder(Kind: TBorderKind; const Style: TStyle);
begin
  FBorder := Kind;
  FBorderStyle := Style;
end;

procedure TTable.SetHeaderStyle(const Style: TStyle);
begin
  FHeaderStyle := Style;
end;

procedure TTable.SetShowHeader(Visible: Boolean);
begin
  FShowHeader := Visible;
end;

procedure TTable.SetRowSeparators(Visible: Boolean);
begin
  FRowSeparators := Visible;
end;

function TTable.HasHeader: Boolean;
var
  I: Integer;
begin
  Result := False;
  if not FShowHeader then
    Exit;
  for I := 0 to High(FColumns) do
    if FColumns[I].Header <> '' then
      Exit(True);
end;

function TTable.Overhead: Integer;
var
  Count: Integer;
begin
  Count := Length(FColumns);
  if Count = 0 then
    Exit(0);
  if FBorder = bkNone then
    Result := (Count - 1) * ColumnGap
  else
    Result := Count * 2 * CellPadding + Count + 1;
end;

procedure TTable.Naturals(out MinWidths, MaxWidths: TIntArray);
var
  Column, Row: Integer;
  Measured: TMeasurement;
begin
  SetLength(MinWidths, Length(FColumns));
  SetLength(MaxWidths, Length(FColumns));
  for Column := 0 to High(FColumns) do
  begin
    MinWidths[Column] := 1;
    MaxWidths[Column] := 1;
    if HasHeader then
    begin
      Measured := MeasureText(FColumns[Column].Header);
      if Measured.Minimum > MinWidths[Column] then MinWidths[Column] := Measured.Minimum;
      if Measured.Maximum > MaxWidths[Column] then MaxWidths[Column] := Measured.Maximum;
    end;
    for Row := 0 to High(FRows) do
    begin
      Measured := MeasureText(FRows[Row][Column]);
      if Measured.Minimum > MinWidths[Column] then MinWidths[Column] := Measured.Minimum;
      if Measured.Maximum > MaxWidths[Column] then MaxWidths[Column] := Measured.Maximum;
    end;
  end;
end;

function TTable.RuleLine(const Chars: TBorderChars; const Left, Middle, Right: string;
  const Widths: TIntArray): TSegmentLine;
var
  Text: string;
  I: Integer;
begin
  Text := Left;
  for I := 0 to High(Widths) do
  begin
    Text := Text + RepeatText(Chars.Horizontal, Widths[I] + 2 * CellPadding);
    if I < High(Widths) then
      Text := Text + Middle;
  end;
  Text := Text + Right;
  Result := nil;
  AddSegment(Result, MakeSegment(Text, FBorderStyle));
end;

procedure TTable.AddRowLines(var Lines: TSegmentLines; const Cells: TCells; IsHeader: Boolean;
  const Widths: TIntArray; const Chars: TBorderChars);
var
  Wrapped: array of TTextLines;
  Height, Column, LineIndex: Integer;
  Line: TSegmentLine;
  Piece, Cell: string;
  CellStyle: TStyle;
  Bordered: Boolean;
begin
  Bordered := FBorder <> bkNone;
  SetLength(Wrapped, Length(Widths));
  Height := 1;
  for Column := 0 to High(Widths) do
  begin
    Wrapped[Column] := WordWrap(Cells[Column], Widths[Column]);
    if Length(Wrapped[Column]) > Height then
      Height := Length(Wrapped[Column]);
  end;

  for LineIndex := 0 to Height - 1 do
  begin
    Line := nil;
    if Bordered then
      AddSegment(Line, MakeSegment(Chars.Vertical, FBorderStyle));

    for Column := 0 to High(Widths) do
    begin
      if LineIndex < Length(Wrapped[Column]) then
        Cell := Wrapped[Column][LineIndex]
      else
        Cell := '';

      if IsHeader then
        CellStyle := FHeaderStyle
      else
        CellStyle := FColumns[Column].Style;

      if (not Bordered) and (Column = High(Widths)) and (FColumns[Column].Align = caLeft) then
        Piece := Cell   // no trailing spaces after the last column
      else
        Piece := AlignCell(Cell, Widths[Column], FColumns[Column].Align);
      if Bordered then
        Piece := StringOfChar(' ', CellPadding) + Piece + StringOfChar(' ', CellPadding);
      AddSegment(Line, MakeSegment(Piece, CellStyle));

      if Bordered then
        AddSegment(Line, MakeSegment(Chars.Vertical, FBorderStyle))
      else if Column < High(Widths) then
        AddSegment(Line, MakeSegment(StringOfChar(' ', ColumnGap), PlainStyle));
    end;
    AppendLine(Lines, Line);
  end;
end;

function TTable.Measure(MaxWidth: Integer): TMeasurement;
var
  MinWidths, MaxWidths: TIntArray;
begin
  if Length(FColumns) = 0 then
    Exit(MakeMeasurement(0, 0));
  Naturals(MinWidths, MaxWidths);
  Result := MakeMeasurement(Sum(MinWidths) + Overhead, Sum(MaxWidths) + Overhead);
  if Result.Minimum > MaxWidth then Result.Minimum := MaxWidth;
  if Result.Maximum > MaxWidth then Result.Maximum := MaxWidth;
end;

function TTable.Render(const Options: TRenderOptions): TSegmentLines;
var
  Chars: TBorderChars;
  MinWidths, MaxWidths, Widths: TIntArray;
  Row: Integer;
  Bordered: Boolean;
  Headers: TCells;
  Column: Integer;
begin
  Result := nil;
  if Length(FColumns) = 0 then
    Exit;

  Bordered := FBorder <> bkNone;
  Chars := BorderChars(FBorder, Options.Unicode);
  Naturals(MinWidths, MaxWidths);
  Widths := FitWidths(MinWidths, MaxWidths, Options.Width - Overhead);

  if Bordered then
    AppendLine(Result, RuleLine(Chars, Chars.TopLeft, Chars.TeeDown, Chars.TopRight, Widths));

  if HasHeader then
  begin
    SetLength(Headers, Length(FColumns));
    for Column := 0 to High(FColumns) do
      Headers[Column] := FColumns[Column].Header;
    AddRowLines(Result, Headers, True, Widths, Chars);
    if Bordered then
      AppendLine(Result, RuleLine(Chars, Chars.TeeRight, Chars.Cross, Chars.TeeLeft, Widths));
  end;

  for Row := 0 to High(FRows) do
  begin
    if Bordered and FRowSeparators and (Row > 0) then
      AppendLine(Result, RuleLine(Chars, Chars.TeeRight, Chars.Cross, Chars.TeeLeft, Widths));
    AddRowLines(Result, FRows[Row], False, Widths, Chars);
  end;

  if Bordered then
    AppendLine(Result, RuleLine(Chars, Chars.BottomLeft, Chars.TeeUp, Chars.BottomRight, Widths));
end;

function NewTable: ITable;
begin
  Result := TTable.Create;
end;

end.
