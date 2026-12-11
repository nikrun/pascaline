{
  Pascaline.Style.Panel - a framed box around any renderable, and horizontal rules.

  A panel measures its content, draws a border with an optional title in the top
  edge and pads the content. By default it is only as wide as its content needs;
  with SetExpand it fills the available width. Because content is an IRenderable,
  panels can hold tables, text, or other panels.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Style.Panel;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Style, Pascaline.Core.Segment, Pascaline.Core.Render, Pascaline.Style.Border;

type
  { Framed container around an `IRenderable` with configurable border, title,
    horizontal padding, and width expansion. }
  IPanel = interface(IRenderable)
    { Sets the box-drawing border kind and border color/effect style. }
    procedure SetBorder(Kind: TBorderKind; const Style: TStyle);
    { Sets the style used for the panel title rendered in the top border. }
    procedure SetTitleStyle(const Style: TStyle);
    { Sets the number of space cells between the border and content on the left
      and right edges (negative values are clamped to `0`). }
    procedure SetPadding(Horizontal: Integer);
    { Controls whether the panel expands to `Options.Width` (`True`) or shrinks
      to fit its content (`False`). }
    procedure SetExpand(Value: Boolean);
  end;

{ Creates an `IPanel` wrapping `Content` with an optional `Title`.

  **Defaults:** `bkRounded` border in `PlainStyle`, bold `Title`, horizontal
  padding of `1`, and `Expand = False`. A `bkNone` border draws no frame or
  title, keeping only the padding.

  ```pascal
  Panel := NewPanel(NewText('Ready'), 'Status');
  Panel.SetBorder(bkRounded, ThemeStyle(Theme, trBorder));
  ``` }
function NewPanel(const Content: IRenderable; const Title: string): IPanel;

{ Creates an `IRenderable` horizontal rule spanning the full `Options.Width`,
  with an optional left-aligned `Title`. }
function NewRule(const Title: string; const Style: TStyle): IRenderable;

implementation

uses
  Pascaline.Text;

type
  TPanel = class(TInterfacedObject, IPanel)
  private
    FContent: IRenderable;
    FTitle: string;
    FBorder: TBorderKind;
    FBorderStyle: TStyle;
    FTitleStyle: TStyle;
    FPadding: Integer;
    FExpand: Boolean;
    function Chrome: Integer;
  public
    constructor Create(const Content: IRenderable; const Title: string);
    procedure SetBorder(Kind: TBorderKind; const Style: TStyle);
    procedure SetTitleStyle(const Style: TStyle);
    procedure SetPadding(Horizontal: Integer);
    procedure SetExpand(Value: Boolean);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

  TRule = class(TInterfacedObject, IRenderable)
  private
    FTitle: string;
    FStyle: TStyle;
  public
    constructor Create(const Title: string; const Style: TStyle);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

function Spaces(Count: Integer): string;
begin
  if Count > 0 then
    Result := StringOfChar(' ', Count)
  else
    Result := '';
end;

function SingleLine(const Segment: TSegment): TSegmentLines;
begin
  Result := nil;
  SetLength(Result, 1);
  Result[0] := nil;
  AddSegment(Result[0], Segment);
end;

procedure AppendLine(var Lines: TSegmentLines; const Line: TSegmentLine);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Line;
end;

{ TPanel }

constructor TPanel.Create(const Content: IRenderable; const Title: string);
begin
  inherited Create;
  FContent := Content;
  FTitle := Title;
  FBorder := bkRounded;
  FBorderStyle := PlainStyle;
  FTitleStyle := MakeStyle(ColorDefault, ColorDefault, [teBold]);
  FPadding := 1;
  FExpand := False;
end;

procedure TPanel.SetBorder(Kind: TBorderKind; const Style: TStyle);
begin
  FBorder := Kind;
  FBorderStyle := Style;
end;

procedure TPanel.SetTitleStyle(const Style: TStyle);
begin
  FTitleStyle := Style;
end;

procedure TPanel.SetPadding(Horizontal: Integer);
begin
  if Horizontal < 0 then
    Horizontal := 0;
  FPadding := Horizontal;
end;

procedure TPanel.SetExpand(Value: Boolean);
begin
  FExpand := Value;
end;

function TPanel.Chrome: Integer;
begin
  Result := 2 * FPadding;
  if FBorder <> bkNone then
    Inc(Result, 2);
end;

function TPanel.Measure(MaxWidth: Integer): TMeasurement;
var
  Inner: TMeasurement;
  InnerMax: Integer;
begin
  InnerMax := MaxWidth - Chrome;
  if InnerMax < 1 then
    InnerMax := 1;
  Inner := FContent.Measure(InnerMax);
  Result := MakeMeasurement(Inner.Minimum + Chrome, Inner.Maximum + Chrome);
  if Result.Minimum > MaxWidth then Result.Minimum := MaxWidth;
  if Result.Maximum > MaxWidth then Result.Maximum := MaxWidth;
end;

function TPanel.Render(const Options: TRenderOptions): TSegmentLines;
var
  Chars: TBorderChars;
  Bordered: Boolean;
  InnerMax, InnerWidth, Total, NeededTop, TitleRoom, I, Inner: Integer;
  Title: string;
  Measured: TMeasurement;
  ChildOptions: TRenderOptions;
  Content: TSegmentLines;
  Line, Piece: TSegmentLine;
begin
  Result := nil;
  Bordered := FBorder <> bkNone;
  Chars := BorderChars(FBorder, Options.Unicode);

  InnerMax := Options.Width - Chrome;
  if InnerMax < 1 then
    InnerMax := 1;
  Measured := FContent.Measure(InnerMax);
  if FExpand then
    InnerWidth := InnerMax
  else
    InnerWidth := Measured.Maximum;

  Title := '';
  if Bordered then
    Title := FTitle;
  if Title <> '' then
  begin
    // corner, dash, space, title, space, ..., corner
    NeededTop := TextWidth(Title) + 6;
    if InnerWidth + Chrome < NeededTop then
    begin
      InnerWidth := NeededTop - Chrome;
      if InnerWidth + Chrome > Options.Width then
        InnerWidth := Options.Width - Chrome;
    end;
  end;
  if InnerWidth < 1 then
    InnerWidth := 1;
  Total := InnerWidth + Chrome;

  ChildOptions := Options;
  ChildOptions.Width := InnerWidth;
  Content := FContent.Render(ChildOptions);

  if Bordered then
  begin
    TitleRoom := Total - 6;
    if (Title <> '') and (TitleRoom < 1) then
      Title := '';
    if (Title <> '') and (TextWidth(Title) > TitleRoom) then
      Title := TruncateText(Title, TitleRoom);

    Line := nil;
    if Title = '' then
      AddSegment(Line, MakeSegment(Chars.TopLeft + RepeatText(Chars.Horizontal, Total - 2) +
        Chars.TopRight, FBorderStyle))
    else
    begin
      AddSegment(Line, MakeSegment(Chars.TopLeft + Chars.Horizontal, FBorderStyle));
      AddSegment(Line, MakeSegment(' ' + Title + ' ', FTitleStyle));
      AddSegment(Line, MakeSegment(RepeatText(Chars.Horizontal, Total - 3 - TextWidth(Title) - 2) +
        Chars.TopRight, FBorderStyle));
    end;
    AppendLine(Result, Line);
  end;

  for I := 0 to High(Content) do
  begin
    Piece := Copy(Content[I], 0, Length(Content[I]));
    PadSegmentLine(Piece, InnerWidth);

    Line := nil;
    if Bordered then
      AddSegment(Line, MakeSegment(Chars.Vertical, FBorderStyle));
    if FPadding > 0 then
      AddSegment(Line, MakeSegment(Spaces(FPadding), PlainStyle));
    for Inner := 0 to High(Piece) do
      AddSegment(Line, Piece[Inner]);
    if FPadding > 0 then
      AddSegment(Line, MakeSegment(Spaces(FPadding), PlainStyle));
    if Bordered then
      AddSegment(Line, MakeSegment(Chars.Vertical, FBorderStyle));
    AppendLine(Result, Line);
  end;

  if Bordered then
  begin
    Total := InnerWidth + Chrome;
    Line := nil;
    AddSegment(Line, MakeSegment(Chars.BottomLeft + RepeatText(Chars.Horizontal, Total - 2) +
      Chars.BottomRight, FBorderStyle));
    AppendLine(Result, Line);
  end;
end;

{ TRule }

constructor TRule.Create(const Title: string; const Style: TStyle);
begin
  inherited Create;
  FTitle := Title;
  FStyle := Style;
end;

function TRule.Measure(MaxWidth: Integer): TMeasurement;
var
  Wanted: Integer;
begin
  Wanted := 1;
  if FTitle <> '' then
    Wanted := TextWidth(FTitle) + 4;
  if Wanted > MaxWidth then
    Wanted := MaxWidth;
  Result := MakeMeasurement(Wanted, MaxWidth);
end;

function TRule.Render(const Options: TRenderOptions): TSegmentLines;
var
  Horizontal: string;
  Title: string;
  TitleRoom: Integer;
begin
  Horizontal := BorderChars(bkSquare, Options.Unicode).Horizontal;
  Title := FTitle;
  TitleRoom := Options.Width - 4;
  if TitleRoom < 1 then
    Title := '';
  if (Title <> '') and (TextWidth(Title) > TitleRoom) then
    Title := TruncateText(Title, TitleRoom);

  if Title = '' then
    Result := SingleLine(MakeSegment(RepeatText(Horizontal, Options.Width), FStyle))
  else
    Result := SingleLine(MakeSegment(
      RepeatText(Horizontal, 2) + ' ' + Title + ' ' +
      RepeatText(Horizontal, Options.Width - 2 - 1 - TextWidth(Title) - 1), FStyle));
end;

function NewPanel(const Content: IRenderable; const Title: string): IPanel;
begin
  Result := TPanel.Create(Content, Title);
end;

function NewRule(const Title: string; const Style: TStyle): IRenderable;
begin
  Result := TRule.Create(Title, Style);
end;

end.
