{
  Pascaline.Markdown - Markdown documents as renderables.

  NewMarkdown parses Markdown and returns an IRenderable that wraps to the
  available width. Markdown brings no styles of its own: every color and effect
  comes from the theme you pass in (headings from trHeading, inline code from
  trCode, links from trLink, borders from trBorder, ...). With PlainTheme the
  result has no styling at all.

  Blocks: ATX headings (# .. ######, shown with their hashes), paragraphs with
  soft and hard line breaks, fenced code blocks, bullet and numbered lists
  (nested, tight and loose, task lists), block quotes, thematic breaks and pipe
  tables. Inline: see Pascaline.Markdown.Inline. Links become hyperlinks when
  the terminal supports them and read "text (url)" otherwise.

  Not supported: setext headings, indented code blocks, HTML, reference-style
  links, and styling inside table cells (cells show plain text).

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Markdown;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Render, Pascaline.Style.Theme;

{ Parses a Markdown document `Source` into an `IRenderable` styled strictly
  through `Theme`.

  Supports:
  * ATX headings (`#` .. `######`), paragraphs with soft/hard line breaks, and fenced code blocks
  * Bullet, numbered, nested, tight/loose, and task lists
  * Block quotes, thematic breaks, and pipe tables (plain-text cells)
  * Inline formatting via `Pascaline.Markdown.Inline` (links emit OSC 8 sequences when `Options.Hyperlinks` is `True`, or `text (url)` otherwise)

  Not supported: setext headings, indented code blocks, raw HTML, and reference-style links.

  ```pascal
  Console.Render(NewMarkdown('# Hello' + LineEnding + 'See **docs**.', DefaultTheme));
  ``` }
function NewMarkdown(const Source: string; const Theme: TTheme): IRenderable;

implementation

uses
  SysUtils, Pascaline.Text, Pascaline.Core.Style, Pascaline.Core.Segment,
  Pascaline.Style.Border, Pascaline.Style.Table, Pascaline.Style.Panel,
  Pascaline.Style.Layout, Pascaline.Markdown.Inline;

type
  { A paragraph, heading or other piece of inline text. }
  TRunsRenderable = class(TInterfacedObject, IRenderable)
  private
    FRuns: TInlineRuns;
    FBase: TStyle;
    FTheme: TTheme;
    function RunStyle(const Run: TInlineRun): TStyle;
  public
    constructor Create(const Runs: TInlineRuns; const Base: TStyle; const Theme: TTheme);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

  { Preformatted lines, indented by two cells, broken by cell when too long. }
  TCodeRenderable = class(TInterfacedObject, IRenderable)
  private
    FLines: TTextLines;
    FStyle: TStyle;
  public
    constructor Create(const Lines: TTextLines; const Style: TStyle);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

  { Content with a bullet, number or bar in front; ASCII variants for terminals
    without Unicode. }
  TMarkedRenderable = class(TInterfacedObject, IRenderable)
  private
    FContent: IRenderable;
    FFirstUnicode, FFirstAscii, FRestUnicode, FRestAscii: string;
    FStyle: TStyle;
  public
    constructor Create(const Content: IRenderable; const FirstUnicode, FirstAscii,
      RestUnicode, RestAscii: string; const Style: TStyle);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

procedure AppendLine(var Lines: TSegmentLines; const Line: TSegmentLine);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Line;
end;

procedure AddText(var Lines: TTextLines; const Value: string);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Value;
end;

{ TRunsRenderable }

constructor TRunsRenderable.Create(const Runs: TInlineRuns; const Base: TStyle;
  const Theme: TTheme);
begin
  inherited Create;
  FRuns := Runs;
  FBase := Base;
  FTheme := Theme;
end;

function TRunsRenderable.RunStyle(const Run: TInlineRun): TStyle;
begin
  Result := FBase;
  if Run.Strong then Result := MergeStyle(Result, ThemeStyle(FTheme, trStrong));
  if Run.Emphasis then Result := MergeStyle(Result, ThemeStyle(FTheme, trEmphasis));
  if Run.Strike then Result := MergeStyle(Result, ThemeStyle(FTheme, trStrikethrough));
  if Run.Code then Result := MergeStyle(Result, ThemeStyle(FTheme, trCode));
  if Run.Link <> '' then Result := MergeStyle(Result, ThemeStyle(FTheme, trLink));
end;

function TRunsRenderable.Measure(MaxWidth: Integer): TMeasurement;
begin
  Result := MeasureText(InlineToPlain(FRuns));
  if Result.Minimum > MaxWidth then Result.Minimum := MaxWidth;
  if Result.Maximum > MaxWidth then Result.Maximum := MaxWidth;
end;

function TRunsRenderable.Render(const Options: TRenderOptions): TSegmentLines;
var
  Line: TSegmentLine;
  I: Integer;
  EndsLink: Boolean;
begin
  Line := nil;
  for I := 0 to High(FRuns) do
  begin
    AddSegment(Line, MakeSegment(FRuns[I].Text, RunStyle(FRuns[I]), FRuns[I].Link));

    // Without hyperlink support the target is written out after the link text.
    EndsLink := (FRuns[I].Link <> '') and
                ((I = High(FRuns)) or (FRuns[I + 1].Link <> FRuns[I].Link));
    if EndsLink and (not Options.Hyperlinks) and (FRuns[I].Text <> FRuns[I].Link) then
      AddSegment(Line, MakeSegment(' (' + FRuns[I].Link + ')', ThemeStyle(FTheme, trMuted)));
  end;
  Result := WrapSegments(Line, Options.Width);
end;

{ TCodeRenderable }

constructor TCodeRenderable.Create(const Lines: TTextLines; const Style: TStyle);
begin
  inherited Create;
  FLines := Lines;
  FStyle := Style;
end;

function TCodeRenderable.Measure(MaxWidth: Integer): TMeasurement;
var
  I, Widest: Integer;
begin
  Widest := 0;
  for I := 0 to High(FLines) do
    if TextWidth(FLines[I]) > Widest then
      Widest := TextWidth(FLines[I]);
  Widest := Widest + 2;
  if Widest > MaxWidth then
    Widest := MaxWidth;
  Result := MakeMeasurement(Widest, Widest);
end;

function TCodeRenderable.Render(const Options: TRenderOptions): TSegmentLines;
const
  Indent = 2;
var
  I, Width, Used, Added, Start, Cursor: Integer;
  CodePoint: Cardinal;
  Line: TSegmentLine;
  Piece: string;

  procedure Emit(const Text: string);
  begin
    Line := nil;
    AddSegment(Line, MakeSegment(StringOfChar(' ', Indent), PlainStyle));
    AddSegment(Line, MakeSegment(Text, FStyle));
    AppendLine(Result, Line);
  end;

begin
  Result := nil;
  Width := Options.Width - Indent;
  if Width < 1 then
    Width := 1;
  for I := 0 to High(FLines) do
  begin
    Piece := '';
    Used := 0;
    Cursor := 1;
    while Cursor <= Length(FLines[I]) do
    begin
      Start := Cursor;
      CodePoint := DecodeUtf8(FLines[I], Cursor);
      Added := CodePointWidth(CodePoint);
      if (Added > 0) and (Used + Added > Width) and (Piece <> '') then
      begin
        Emit(Piece);
        Piece := '';
        Used := 0;
      end;
      Piece := Piece + Copy(FLines[I], Start, Cursor - Start);
      Inc(Used, Added);
    end;
    Emit(Piece);
  end;
end;

{ TMarkedRenderable }

constructor TMarkedRenderable.Create(const Content: IRenderable; const FirstUnicode, FirstAscii,
  RestUnicode, RestAscii: string; const Style: TStyle);
begin
  inherited Create;
  FContent := Content;
  FFirstUnicode := FirstUnicode;
  FFirstAscii := FirstAscii;
  FRestUnicode := RestUnicode;
  FRestAscii := RestAscii;
  FStyle := Style;
end;

function TMarkedRenderable.Measure(MaxWidth: Integer): TMeasurement;
var
  Inner: TMeasurement;
  Prefix, InnerMax: Integer;
begin
  Prefix := TextWidth(FFirstAscii);
  if TextWidth(FRestAscii) > Prefix then
    Prefix := TextWidth(FRestAscii);
  InnerMax := MaxWidth - Prefix;
  if InnerMax < 1 then
    InnerMax := 1;
  Inner := FContent.Measure(InnerMax);
  Result := MakeMeasurement(Inner.Minimum + Prefix, Inner.Maximum + Prefix);
  if Result.Minimum > MaxWidth then Result.Minimum := MaxWidth;
  if Result.Maximum > MaxWidth then Result.Maximum := MaxWidth;
end;

function TMarkedRenderable.Render(const Options: TRenderOptions): TSegmentLines;
var
  First, Rest: TSegmentLine;
begin
  First := nil;
  Rest := nil;
  if Options.Unicode then
  begin
    AddSegment(First, MakeSegment(FFirstUnicode, FStyle));
    AddSegment(Rest, MakeSegment(FRestUnicode, FStyle));
  end
  else
  begin
    AddSegment(First, MakeSegment(FFirstAscii, FStyle));
    AddSegment(Rest, MakeSegment(FRestAscii, FStyle));
  end;
  Result := RenderWithPrefix(FContent, First, Rest, Options);
end;

{ ---- Block parsing -------------------------------------------------------- }

function SplitLines(const Source: string): TTextLines;
var
  Text: string;
  Start, I: Integer;
begin
  Result := nil;
  Text := StringReplace(Source, #13#10, #10, [rfReplaceAll]);
  Text := StringReplace(Text, #13, #10, [rfReplaceAll]);
  Text := StringReplace(Text, #9, '    ', [rfReplaceAll]);
  Start := 1;
  for I := 1 to Length(Text) + 1 do
    if (I > Length(Text)) or (Text[I] = #10) then
    begin
      AddText(Result, Copy(Text, Start, I - Start));
      Start := I + 1;
    end;
end;

function LeadingSpaces(const Line: string): Integer;
begin
  Result := 0;
  while (Result < Length(Line)) and (Line[Result + 1] = ' ') do
    Inc(Result);
end;

function IsBlank(const Line: string): Boolean;
begin
  Result := Trim(Line) = '';
end;

function IsFenceStart(const Line: string; out FenceChar: Char; out Count: Integer): Boolean;
var
  Indent: Integer;
begin
  Result := False;
  Indent := LeadingSpaces(Line);
  if (Indent > 3) or (Indent >= Length(Line)) then
    Exit;
  FenceChar := Line[Indent + 1];
  if not (FenceChar in ['`', '~']) then
    Exit;
  Count := 0;
  while (Indent + Count < Length(Line)) and (Line[Indent + Count + 1] = FenceChar) do
    Inc(Count);
  if Count < 3 then
    Exit;
  if (FenceChar = '`') and (Pos('`', Copy(Line, Indent + Count + 1, MaxInt)) > 0) then
    Exit;
  Result := True;
end;

function IsHeading(const Line: string; out Level: Integer; out Title: string): Boolean;
var
  Indent, Cut: Integer;
begin
  Result := False;
  Indent := LeadingSpaces(Line);
  if Indent > 3 then
    Exit;
  Level := 0;
  while (Indent + Level < Length(Line)) and (Line[Indent + Level + 1] = '#') do
    Inc(Level);
  if (Level < 1) or (Level > 6) then
    Exit;
  if (Indent + Level < Length(Line)) and (Line[Indent + Level + 1] <> ' ') then
    Exit;
  Title := Trim(Copy(Line, Indent + Level + 1, MaxInt));
  Cut := Length(Title);
  while (Cut > 0) and (Title[Cut] = '#') do
    Dec(Cut);
  if Cut = 0 then
    Title := ''
  else if (Cut < Length(Title)) and (Title[Cut] = ' ') then
    Title := Trim(Copy(Title, 1, Cut));
  Result := True;
end;

function IsRule(const Line: string): Boolean;
var
  Trimmed: string;
  RuleChar: Char;
  I, Count: Integer;
begin
  Result := False;
  if LeadingSpaces(Line) > 3 then
    Exit;
  Trimmed := Trim(Line);
  if Trimmed = '' then
    Exit;
  RuleChar := Trimmed[1];
  if not (RuleChar in ['-', '*', '_']) then
    Exit;
  Count := 0;
  for I := 1 to Length(Trimmed) do
    if Trimmed[I] = RuleChar then
      Inc(Count)
    else if Trimmed[I] <> ' ' then
      Exit;
  Result := Count >= 3;
end;

function IsQuote(const Line: string): Boolean;
var
  Indent: Integer;
begin
  Indent := LeadingSpaces(Line);
  Result := (Indent <= 3) and (Indent < Length(Line)) and (Line[Indent + 1] = '>');
end;

{ ContentOffset is the number of characters before the item's content; lines of
  the item must be indented at least that far. }
function ParseListMarker(const Line: string; out Indent, ContentOffset: Integer;
  out Ordered: Boolean; out Number: Integer; out Content: string): Boolean;
var
  I, Start, J, Spaces: Integer;
begin
  Result := False;
  Number := 0;
  Ordered := False;
  Content := '';
  ContentOffset := 0;
  Indent := LeadingSpaces(Line);
  if (Indent > 3) or (Indent >= Length(Line)) then
    Exit;
  I := Indent + 1;
  if Line[I] in ['-', '*', '+'] then
    Inc(I)
  else if Line[I] in ['0'..'9'] then
  begin
    Start := I;
    while (I <= Length(Line)) and (Line[I] in ['0'..'9']) do
      Inc(I);
    if (I - Start > 9) or (I > Length(Line)) or (not (Line[I] in ['.', ')'])) then
      Exit;
    Number := StrToInt(Copy(Line, Start, I - Start));
    Ordered := True;
    Inc(I);
  end
  else
    Exit;

  if (I <= Length(Line)) and (Line[I] <> ' ') then
    Exit;

  J := I;
  Spaces := 0;
  while (J <= Length(Line)) and (Line[J] = ' ') do
  begin
    Inc(J);
    Inc(Spaces);
  end;
  if J > Length(Line) then
    ContentOffset := I
  else if Spaces > 4 then
    ContentOffset := I
  else
    ContentOffset := J - 1;
  Content := Copy(Line, ContentOffset + 1, MaxInt);
  Result := True;
end;

function SplitTableRow(const Line: string): TTextLines;
var
  Row, Cell: string;
  I: Integer;
begin
  Result := nil;
  Row := Trim(Line);
  if (Row <> '') and (Row[1] = '|') then
    Delete(Row, 1, 1);
  if (Row <> '') and (Row[Length(Row)] = '|') and
     ((Length(Row) < 2) or (Row[Length(Row) - 1] <> '\')) then
    SetLength(Row, Length(Row) - 1);
  Cell := '';
  I := 1;
  while I <= Length(Row) do
  begin
    if (Row[I] = '\') and (I < Length(Row)) and (Row[I + 1] = '|') then
    begin
      Cell := Cell + '|';
      Inc(I, 2);
    end
    else if Row[I] = '|' then
    begin
      AddText(Result, Trim(Cell));
      Cell := '';
      Inc(I);
    end
    else
    begin
      Cell := Cell + Row[I];
      Inc(I);
    end;
  end;
  AddText(Result, Trim(Cell));
end;

function IsDelimiterCell(const Cell: string): Boolean;
var
  I, Start, Last: Integer;
begin
  Result := False;
  Start := 1;
  Last := Length(Cell);
  if (Last > 0) and (Cell[Start] = ':') then
    Inc(Start);
  if (Last >= Start) and (Cell[Last] = ':') then
    Dec(Last);
  if Last < Start then
    Exit;
  for I := Start to Last do
    if Cell[I] <> '-' then
      Exit;
  Result := True;
end;

function IsTableStart(const Lines: TTextLines; Index: Integer): Boolean;
var
  Header, Delimiter: TTextLines;
  I: Integer;
begin
  Result := False;
  if (Index + 1 >= Length(Lines)) or (Pos('|', Lines[Index]) = 0) then
    Exit;
  Header := SplitTableRow(Lines[Index]);
  Delimiter := SplitTableRow(Lines[Index + 1]);
  if (Length(Header) <> Length(Delimiter)) or (Length(Header) = 0) then
    Exit;
  for I := 0 to High(Delimiter) do
    if not IsDelimiterCell(Delimiter[I]) then
      Exit;
  Result := True;
end;

{ A line that ends the paragraph before it. }
function InterruptsParagraph(const Lines: TTextLines; Index: Integer): Boolean;
var
  FenceChar: Char;
  Count, Level, Indent, Offset, Number: Integer;
  Text, Content: string;
  Ordered: Boolean;
begin
  Result := IsFenceStart(Lines[Index], FenceChar, Count) or
            IsHeading(Lines[Index], Level, Text) or
            IsRule(Lines[Index]) or
            IsQuote(Lines[Index]) or
            IsTableStart(Lines, Index);
  if Result then
    Exit;
  if ParseListMarker(Lines[Index], Indent, Offset, Ordered, Number, Content) then
    Result := (Content <> '') and ((not Ordered) or (Number = 1));
end;

function BuildBlocks(const Lines: TTextLines; const Theme: TTheme; Gap: Integer): IRenderable; forward;

procedure ParseFence(const Lines: TTextLines; var Index: Integer; const Stack: IStack;
  const Theme: TTheme);
var
  FenceChar: Char;
  Count, Indent, Closing, Strip: Integer;
  Body: TTextLines;
  Trimmed: string;
begin
  IsFenceStart(Lines[Index], FenceChar, Count);
  Indent := LeadingSpaces(Lines[Index]);
  Inc(Index);
  Body := nil;
  while Index < Length(Lines) do
  begin
    Trimmed := Trim(Lines[Index]);
    Closing := 0;
    while (Closing < Length(Trimmed)) and (Trimmed[Closing + 1] = FenceChar) do
      Inc(Closing);
    if (Closing >= Count) and (Closing = Length(Trimmed)) and (LeadingSpaces(Lines[Index]) <= 3) then
    begin
      Inc(Index);
      Break;
    end;
    Strip := LeadingSpaces(Lines[Index]);
    if Strip > Indent then
      Strip := Indent;
    AddText(Body, Copy(Lines[Index], Strip + 1, MaxInt));
    Inc(Index);
  end;
  Stack.Add(TCodeRenderable.Create(Body, ThemeStyle(Theme, trCode)));
end;

procedure ParseQuote(const Lines: TTextLines; var Index: Integer; const Stack: IStack;
  const Theme: TTheme);
var
  Collected: TTextLines;
  Line: string;
  Indent: Integer;
begin
  Collected := nil;
  while (Index < Length(Lines)) and IsQuote(Lines[Index]) do
  begin
    Indent := LeadingSpaces(Lines[Index]);
    Line := Copy(Lines[Index], Indent + 2, MaxInt);
    if (Line <> '') and (Line[1] = ' ') then
      Delete(Line, 1, 1);
    AddText(Collected, Line);
    Inc(Index);
  end;
  Stack.Add(TMarkedRenderable.Create(BuildBlocks(Collected, Theme, 1),
    EncodeUtf8($2502) + ' ', '| ', EncodeUtf8($2502) + ' ', '| ', ThemeStyle(Theme, trQuote)));
end;

type
  TListItem = record
    Lines: TTextLines;
    Number: Integer;
  end;

procedure ParseList(const Lines: TTextLines; var Index: Integer; const Stack: IStack;
  const Theme: TTheme);
var
  Items: array of TListItem;
  Ordered, ItemOrdered, Loose, NextIsSibling, ListDone: Boolean;
  Indent, Offset, Number, Next, J, K, Digits, ItemIndex: Integer;
  Content, Line, MarkerUnicode, MarkerAscii, RestText: string;
  ItemLines: TTextLines;
  ListStack: IStack;
  Level, SiblingIndent, SiblingOffset, SiblingNumber, FenceCount: Integer;
  SiblingContent, HeadingText: string;
  SiblingOrdered: Boolean;
  FenceChar: Char;
  Checked, IsTask: Boolean;

  function IsSibling(const Candidate: string): Boolean;
  begin
    Result := ParseListMarker(Candidate, SiblingIndent, SiblingOffset, SiblingOrdered,
      SiblingNumber, SiblingContent) and (SiblingOrdered = Ordered) and (SiblingIndent < Offset);
  end;

begin
  Items := nil;
  Loose := False;
  ParseListMarker(Lines[Index], Indent, Offset, Ordered, Number, Content);

  ListDone := False;
  repeat
    ParseListMarker(Lines[Index], Indent, Offset, ItemOrdered, Number, Content);
    ItemLines := nil;
    AddText(ItemLines, Content);
    Inc(Index);
    NextIsSibling := False;

    while Index < Length(Lines) do
    begin
      Line := Lines[Index];
      if IsBlank(Line) then
      begin
        Next := Index;
        while (Next < Length(Lines)) and IsBlank(Lines[Next]) do
          Inc(Next);
        if Next >= Length(Lines) then
        begin
          Index := Next;
          ListDone := True;
          Break;
        end;
        if LeadingSpaces(Lines[Next]) >= Offset then
        begin
          for J := Index to Next - 1 do
            AddText(ItemLines, '');
          Loose := True;
          Index := Next;
        end
        else if IsSibling(Lines[Next]) then
        begin
          Loose := True;
          Index := Next;
          NextIsSibling := True;
          Break;
        end
        else
        begin
          ListDone := True;
          Break;
        end;
      end
      else if LeadingSpaces(Line) >= Offset then
      begin
        AddText(ItemLines, Copy(Line, Offset + 1, MaxInt));
        Inc(Index);
      end
      else if IsSibling(Line) then
      begin
        NextIsSibling := True;
        Break;
      end
      else if (Trim(ItemLines[High(ItemLines)]) <> '') and
              (not IsFenceStart(Line, FenceChar, FenceCount)) and
              (not IsHeading(Line, Level, HeadingText)) and (not IsRule(Line)) and
              (not IsQuote(Line)) and
              (not ParseListMarker(Line, SiblingIndent, SiblingOffset, SiblingOrdered,
                 SiblingNumber, SiblingContent)) then
      begin
        AddText(ItemLines, Trim(Line));      // lazy continuation of a paragraph
        Inc(Index);
      end
      else
      begin
        ListDone := True;
        Break;
      end;
    end;

    SetLength(Items, Length(Items) + 1);
    Items[High(Items)].Lines := ItemLines;
    Items[High(Items)].Number := Number;
  until (not NextIsSibling) or ListDone or (Index >= Length(Lines));

  if Length(Items) = 0 then
    Exit;

  Digits := Length(IntToStr(Items[High(Items)].Number));
  if Length(IntToStr(Items[0].Number)) > Digits then
    Digits := Length(IntToStr(Items[0].Number));

  if Loose then
    K := 1
  else
    K := 0;
  ListStack := NewStack(K);

  for ItemIndex := 0 to High(Items) do
  begin
    ItemLines := Items[ItemIndex].Lines;

    IsTask := False;
    Checked := False;
    if (Length(ItemLines) > 0) and (Length(ItemLines[0]) >= 4) and (ItemLines[0][1] = '[') and
       (ItemLines[0][2] in [' ', 'x', 'X']) and (ItemLines[0][3] = ']') and (ItemLines[0][4] = ' ') then
    begin
      IsTask := True;
      Checked := ItemLines[0][2] in ['x', 'X'];
      ItemLines[0] := Copy(ItemLines[0], 5, MaxInt);
    end;

    if IsTask then
    begin
      if Checked then
      begin
        MarkerUnicode := EncodeUtf8($2611) + ' ';
        MarkerAscii := '[x] ';
      end
      else
      begin
        MarkerUnicode := EncodeUtf8($2610) + ' ';
        MarkerAscii := '[ ] ';
      end;
      RestText := StringOfChar(' ', Length(MarkerAscii));
      ListStack.Add(TMarkedRenderable.Create(BuildBlocks(ItemLines, Theme, K),
        MarkerUnicode, MarkerAscii, RestText, RestText, ThemeStyle(Theme, trListMarker)));
    end
    else if Ordered then
    begin
      MarkerAscii := Format('%*d. ', [Digits, Items[ItemIndex].Number]);
      RestText := StringOfChar(' ', Length(MarkerAscii));
      ListStack.Add(TMarkedRenderable.Create(BuildBlocks(ItemLines, Theme, K),
        MarkerAscii, MarkerAscii, RestText, RestText, ThemeStyle(Theme, trListMarker)));
    end
    else
      ListStack.Add(TMarkedRenderable.Create(BuildBlocks(ItemLines, Theme, K),
        EncodeUtf8($2022) + ' ', '- ', '  ', '  ', ThemeStyle(Theme, trListMarker)));
  end;
  Stack.Add(ListStack);
end;

procedure ParseTable(const Lines: TTextLines; var Index: Integer; const Stack: IStack;
  const Theme: TTheme);
var
  Header, Delimiter, Cells, Row: TTextLines;
  Table: ITable;
  Align: TColumnAlign;
  I, Column: Integer;
begin
  Header := SplitTableRow(Lines[Index]);
  Delimiter := SplitTableRow(Lines[Index + 1]);
  Inc(Index, 2);

  Table := NewTable;
  Table.SetBorder(bkSquare, ThemeStyle(Theme, trBorder));
  Table.SetHeaderStyle(ThemeStyle(Theme, trStrong));
  for I := 0 to High(Header) do
  begin
    Align := caLeft;
    if (Length(Delimiter[I]) > 1) and (Delimiter[I][1] = ':') and
       (Delimiter[I][Length(Delimiter[I])] = ':') then
      Align := caCenter
    else if Delimiter[I][Length(Delimiter[I])] = ':' then
      Align := caRight;
    Table.AddColumn(InlineToPlain(ParseInline(Header[I])), Align);
  end;

  while (Index < Length(Lines)) and (not IsBlank(Lines[Index])) and
        (Pos('|', Lines[Index]) > 0) do
  begin
    Cells := SplitTableRow(Lines[Index]);
    Row := nil;
    for Column := 0 to High(Header) do
      if Column <= High(Cells) then
        AddText(Row, InlineToPlain(ParseInline(Cells[Column])))
      else
        AddText(Row, '');
    Table.AddRow(Row);
    Inc(Index);
  end;
  Stack.Add(Table);
end;

procedure ParseParagraph(const Lines: TTextLines; var Index: Integer; const Stack: IStack;
  const Theme: TTheme);
var
  Text, Piece: string;
  PreviousWasHard, Hard: Boolean;
  First: Boolean;
begin
  Text := '';
  PreviousWasHard := False;
  First := True;
  while (Index < Length(Lines)) and (not IsBlank(Lines[Index])) do
  begin
    if (not First) and InterruptsParagraph(Lines, Index) then
      Break;
    Piece := Lines[Index];
    Hard := False;
    if (Length(Piece) >= 2) and (Copy(Piece, Length(Piece) - 1, 2) = '  ') then
      Hard := True
    else if (Piece <> '') and (Piece[Length(Piece)] = '\') then
    begin
      Hard := True;
      SetLength(Piece, Length(Piece) - 1);
    end;
    Piece := Trim(Piece);
    if Text <> '' then
    begin
      if PreviousWasHard then
        Text := Text + #10
      else
        Text := Text + ' ';
    end;
    Text := Text + Piece;
    PreviousWasHard := Hard;
    First := False;
    Inc(Index);
  end;
  Stack.Add(TRunsRenderable.Create(ParseInline(Text), PlainStyle, Theme));
end;

function BuildBlocks(const Lines: TTextLines; const Theme: TTheme; Gap: Integer): IRenderable;
var
  Stack: IStack;
  Index, Level, Count, Indent, Offset, Number: Integer;
  FenceChar: Char;
  Text, Content: string;
  Ordered: Boolean;
begin
  Stack := NewStack(Gap);
  Index := 0;
  while Index < Length(Lines) do
  begin
    if IsBlank(Lines[Index]) then
      Inc(Index)
    else if IsFenceStart(Lines[Index], FenceChar, Count) then
      ParseFence(Lines, Index, Stack, Theme)
    else if IsHeading(Lines[Index], Level, Text) then
    begin
      Stack.Add(TRunsRenderable.Create(
        ParseInline(StringOfChar('#', Level) + ' ' + Text),
        ThemeStyle(Theme, trHeading), Theme));
      Inc(Index);
    end
    else if IsRule(Lines[Index]) then
    begin
      Stack.Add(NewRule('', ThemeStyle(Theme, trBorder)));
      Inc(Index);
    end
    else if IsQuote(Lines[Index]) then
      ParseQuote(Lines, Index, Stack, Theme)
    else if ParseListMarker(Lines[Index], Indent, Offset, Ordered, Number, Content) then
      ParseList(Lines, Index, Stack, Theme)
    else if IsTableStart(Lines, Index) then
      ParseTable(Lines, Index, Stack, Theme)
    else
      ParseParagraph(Lines, Index, Stack, Theme);
  end;
  Result := Stack;
end;

function NewMarkdown(const Source: string; const Theme: TTheme): IRenderable;
begin
  Result := BuildBlocks(SplitLines(Source), Theme, 1);
end;

end.
