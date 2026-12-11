{
  Pascaline.Core.Render - the common contract of everything that draws text.

  A renderable can say how wide it wants to be (Measure) and produces lines of
  styled segments for a given width and color capability (Render). Tables,
  Markdown documents and help pages all implement IRenderable, so they can be
  nested and combined, and RenderToString is the only step that creates escape
  codes.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Core.Render;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Term, Pascaline.Core.Style, Pascaline.Core.Segment;

type
  { Target constraints and capabilities passed to `IRenderable.Render`. }
  TRenderOptions = record
    Width: Integer;            // Available width in terminal cells (columns)
    Profile: TColorProfile;    // Color depth used when turning styles into ANSI codes
    Hyperlinks: Boolean;       // True to emit OSC 8 hyperlink sequences
    Unicode: Boolean;          // False restricts renderers to plain ASCII glyphs (no box drawing)
  end;

  { Width requirements returned by `IRenderable.Measure`. }
  TMeasurement = record
    Minimum: Integer; // Narrowest width in cells that avoids breaking a word
    Maximum: Integer; // Preferred width in cells that avoids any line wrapping
  end;

  { Common contract implemented by all drawable elements (text, tables, panels,
    Markdown, progress bars, and help pages). }
  IRenderable = interface
    { Returns the `Minimum` and `Maximum` widths needed within `MaxWidth` cells;
      both returned values are clamped to at most `MaxWidth`. }
    function Measure(MaxWidth: Integer): TMeasurement;
    { Renders the element as styled segment lines constrained to `Options`. }
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

  { `IRenderable` implementation for plain text wrapped in a single `TStyle`. }
  TTextRenderable = class(TInterfacedObject, IRenderable)
  private
    FValue: string;
    FStyle: TStyle;
  public
    { Creates a text renderable displaying `Value` in `Style`. }
    constructor Create(const Value: string; const Style: TStyle);
    { Measures the wrapped text width requirements, clamped to `MaxWidth`. }
    function Measure(MaxWidth: Integer): TMeasurement;
    { Word-wraps `FValue` to `Options.Width` and applies `FStyle`. }
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

{ Builds a `TRenderOptions` record with `Unicode = True`, clamping `Width < 1` to `1`. }
function MakeRenderOptions(Width: Integer; Profile: TColorProfile;
  Hyperlinks: Boolean): TRenderOptions;

{ Derives `TRenderOptions` directly from detected `Capabilities`. }
function RenderOptionsFor(const Capabilities: TTermCapabilities): TRenderOptions;

{ Constructs a `TMeasurement` from `Minimum` and `Maximum` cell widths. }
function MakeMeasurement(Minimum, Maximum: Integer): TMeasurement;

{ Measures plain text without clamping: `Maximum` is the widest line and
  `Minimum` is the widest whitespace-delimited word. }
function MeasureText(const Value: string): TMeasurement;

{ Creates an unstyled `IRenderable` containing `Value`. }
function NewText(const Value: string): IRenderable;

{ Creates an `IRenderable` displaying `Value` in `Style`. }
function NewStyledText(const Value: string; const Style: TStyle): IRenderable;

{ Renders `Renderable` to a single string with ANSI escape codes according to
  `Options`, joining lines with `LineEnding`. }
function RenderToString(const Renderable: IRenderable; const Options: TRenderOptions): string;

implementation

uses
  Pascaline.Text;

function MakeRenderOptions(Width: Integer; Profile: TColorProfile;
  Hyperlinks: Boolean): TRenderOptions;
begin
  if Width < 1 then
    Width := 1;
  Result.Width := Width;
  Result.Profile := Profile;
  Result.Hyperlinks := Hyperlinks;
  Result.Unicode := True;
end;

function RenderOptionsFor(const Capabilities: TTermCapabilities): TRenderOptions;
begin
  Result := MakeRenderOptions(Capabilities.Width, Capabilities.ColorProfile,
    Capabilities.Hyperlinks);
  Result.Unicode := Capabilities.Unicode;
end;

function MakeMeasurement(Minimum, Maximum: Integer): TMeasurement;
begin
  Result.Minimum := Minimum;
  Result.Maximum := Maximum;
end;

function MeasureText(const Value: string): TMeasurement;
var
  I, Start, LineStart: Integer;
  WordWidth, LineWidth: Integer;
begin
  Result := MakeMeasurement(0, 0);
  LineStart := 1;
  I := 1;
  while I <= Length(Value) + 1 do
  begin
    if (I > Length(Value)) or (Value[I] = #10) then
    begin
      LineWidth := TextWidth(Copy(Value, LineStart, I - LineStart));
      if LineWidth > Result.Maximum then
        Result.Maximum := LineWidth;
      LineStart := I + 1;
    end;
    Inc(I);
  end;

  Start := 1;
  I := 1;
  while I <= Length(Value) + 1 do
  begin
    if (I > Length(Value)) or (Value[I] in [' ', #9, #10, #13]) then
    begin
      if I > Start then
      begin
        WordWidth := TextWidth(Copy(Value, Start, I - Start));
        if WordWidth > Result.Minimum then
          Result.Minimum := WordWidth;
      end;
      Start := I + 1;
    end;
    Inc(I);
  end;
end;

{ TTextRenderable }

constructor TTextRenderable.Create(const Value: string; const Style: TStyle);
begin
  inherited Create;
  FValue := Value;
  FStyle := Style;
end;

function TTextRenderable.Measure(MaxWidth: Integer): TMeasurement;
begin
  Result := MeasureText(FValue);
  if Result.Maximum > MaxWidth then
    Result.Maximum := MaxWidth;
  if Result.Minimum > MaxWidth then
    Result.Minimum := MaxWidth;
end;

function TTextRenderable.Render(const Options: TRenderOptions): TSegmentLines;
var
  Wrapped: TTextLines;
  I: Integer;
begin
  Wrapped := WordWrap(FValue, Options.Width);
  Result := nil;
  SetLength(Result, Length(Wrapped));
  for I := 0 to High(Wrapped) do
  begin
    SetLength(Result[I], 1);
    Result[I][0] := MakeSegment(Wrapped[I], FStyle);
  end;
end;

function NewText(const Value: string): IRenderable;
begin
  Result := TTextRenderable.Create(Value, PlainStyle);
end;

function NewStyledText(const Value: string; const Style: TStyle): IRenderable;
begin
  Result := TTextRenderable.Create(Value, Style);
end;

function RenderToString(const Renderable: IRenderable; const Options: TRenderOptions): string;
begin
  Result := RenderSegmentLines(Renderable.Render(Options), Options.Profile, Options.Hyperlinks);
end;

end.
