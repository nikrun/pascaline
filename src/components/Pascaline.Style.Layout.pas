{
  Pascaline.Style.Layout - composing renderables.

  A stack puts renderables below each other with a gap in between. A prefixed
  renderable puts a prefix (a bullet, a quote bar, an indentation) in front of
  every line of its content, with a different prefix on the first line. Both are
  IRenderables themselves, so they nest freely.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Style.Layout;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Segment, Pascaline.Core.Render;

type
  { Vertical container that renders child `IRenderable` items one below another
    with a configurable blank-line gap between non-empty items. }
  IStack = interface(IRenderable)
    { Appends `Item` to the stack. Items that render zero lines are skipped
      without inserting a gap. }
    procedure Add(const Item: IRenderable);
  end;

{ Creates an empty `IStack` with `Gap` blank lines between non-empty items
  (negative values are clamped to `0`). }
function NewStack(Gap: Integer): IStack;

{ Renders `Content` within the width remaining after the wider of `FirstPrefix`
  and `RestPrefix`, prepending `FirstPrefix` to the first line and `RestPrefix`
  to every subsequent line. Both prefixes are padded to the same cell width. }
function RenderWithPrefix(const Content: IRenderable; const FirstPrefix, RestPrefix: TSegmentLine; const Options: TRenderOptions): TSegmentLines;

{ Wraps `Content` in an `IRenderable` that delegates rendering to
  `RenderWithPrefix` using `FirstPrefix` and `RestPrefix`. }
function NewPrefixed(const Content: IRenderable; const FirstPrefix, RestPrefix: TSegmentLine): IRenderable;

implementation

type
  TStack = class(TInterfacedObject, IStack)
  private
    FItems: array of IRenderable;
    FGap: Integer;
  public
    constructor Create(Gap: Integer);
    procedure Add(const Item: IRenderable);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

  TPrefixed = class(TInterfacedObject, IRenderable)
  private
    FContent: IRenderable;
    FFirst, FRest: TSegmentLine;
  public
    constructor Create(const Content: IRenderable; const FirstPrefix, RestPrefix: TSegmentLine);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

procedure AppendLine(var Lines: TSegmentLines; const Line: TSegmentLine);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Line;
end;

function PrefixWidth(const First, Rest: TSegmentLine): Integer;
begin
  Result := SegmentLineWidth(First);
  if SegmentLineWidth(Rest) > Result then
    Result := SegmentLineWidth(Rest);
end;

{ TStack }

constructor TStack.Create(Gap: Integer);
begin
  inherited Create;
  if Gap < 0 then
    Gap := 0;
  FGap := Gap;
end;

procedure TStack.Add(const Item: IRenderable);
begin
  SetLength(FItems, Length(FItems) + 1);
  FItems[High(FItems)] := Item;
end;

function TStack.Measure(MaxWidth: Integer): TMeasurement;
var
  I: Integer;
  Item: TMeasurement;
begin
  Result := MakeMeasurement(0, 0);
  for I := 0 to High(FItems) do
  begin
    Item := FItems[I].Measure(MaxWidth);
    if Item.Minimum > Result.Minimum then Result.Minimum := Item.Minimum;
    if Item.Maximum > Result.Maximum then Result.Maximum := Item.Maximum;
  end;
end;

function TStack.Render(const Options: TRenderOptions): TSegmentLines;
var
  I, L, G: Integer;
  Lines: TSegmentLines;
begin
  Result := nil;
  for I := 0 to High(FItems) do
  begin
    Lines := FItems[I].Render(Options);
    if Length(Lines) = 0 then
      Continue;
    if Length(Result) > 0 then
      for G := 1 to FGap do
        AppendLine(Result, nil);
    for L := 0 to High(Lines) do
      AppendLine(Result, Lines[L]);
  end;
end;

{ TPrefixed }

constructor TPrefixed.Create(const Content: IRenderable; const FirstPrefix, RestPrefix: TSegmentLine);
begin
  inherited Create;
  FContent := Content;
  FFirst := FirstPrefix;
  FRest := RestPrefix;
end;

function TPrefixed.Measure(MaxWidth: Integer): TMeasurement;
var
  Inner: TMeasurement;
  Prefix, InnerMax: Integer;
begin
  Prefix := PrefixWidth(FFirst, FRest);
  InnerMax := MaxWidth - Prefix;
  if InnerMax < 1 then
    InnerMax := 1;
  Inner := FContent.Measure(InnerMax);
  Result := MakeMeasurement(Inner.Minimum + Prefix, Inner.Maximum + Prefix);
  if Result.Minimum > MaxWidth then Result.Minimum := MaxWidth;
  if Result.Maximum > MaxWidth then Result.Maximum := MaxWidth;
end;

function TPrefixed.Render(const Options: TRenderOptions): TSegmentLines;
begin
  Result := RenderWithPrefix(FContent, FFirst, FRest, Options);
end;

function RenderWithPrefix(const Content: IRenderable; const FirstPrefix, RestPrefix: TSegmentLine;
  const Options: TRenderOptions): TSegmentLines;
var
  Prefix, I, S: Integer;
  ChildOptions: TRenderOptions;
  Lines: TSegmentLines;
  Head, Line: TSegmentLine;
begin
  Result := nil;
  Prefix := PrefixWidth(FirstPrefix, RestPrefix);
  ChildOptions := Options;
  ChildOptions.Width := Options.Width - Prefix;
  if ChildOptions.Width < 1 then
    ChildOptions.Width := 1;
  Lines := Content.Render(ChildOptions);

  if Length(Lines) = 0 then
  begin
    AppendLine(Result, FirstPrefix);
    Exit;
  end;

  for I := 0 to High(Lines) do
  begin
    if I = 0 then
      Head := Copy(FirstPrefix, 0, Length(FirstPrefix))
    else
      Head := Copy(RestPrefix, 0, Length(RestPrefix));
    PadSegmentLine(Head, Prefix);
    Line := Head;
    for S := 0 to High(Lines[I]) do
      AddSegment(Line, Lines[I][S]);
    AppendLine(Result, Line);
  end;
end;

function NewStack(Gap: Integer): IStack;
begin
  Result := TStack.Create(Gap);
end;

function NewPrefixed(const Content: IRenderable; const FirstPrefix, RestPrefix: TSegmentLine): IRenderable;
begin
  Result := TPrefixed.Create(Content, FirstPrefix, RestPrefix);
end;

end.
