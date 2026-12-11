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
  TRenderOptions = record
    Width: Integer;
    Profile: TColorProfile;
    Hyperlinks: Boolean;
    { False: renderers must stay within ASCII (no box drawing characters). }
    Unicode: Boolean;
  end;

  { Narrowest width that avoids breaking a word, and the width that avoids any
    wrapping. }
  TMeasurement = record
    Minimum: Integer;
    Maximum: Integer;
  end;

  IRenderable = interface
    { Measurement for the given maximum width; both values are at most MaxWidth. }
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

  { Plain text in one style, wrapped to the available width. }
  TTextRenderable = class(TInterfacedObject, IRenderable)
  private
    FValue: string;
    FStyle: TStyle;
  public
    constructor Create(const Value: string; const Style: TStyle);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

function MakeRenderOptions(Width: Integer; Profile: TColorProfile;
  Hyperlinks: Boolean): TRenderOptions;
function RenderOptionsFor(const Capabilities: TTermCapabilities): TRenderOptions;

function MakeMeasurement(Minimum, Maximum: Integer): TMeasurement;

{ Measures plain text: Maximum is the widest line, Minimum the widest word. }
function MeasureText(const Value: string): TMeasurement;

function NewText(const Value: string): IRenderable;
function NewStyledText(const Value: string; const Style: TStyle): IRenderable;

{ Renders to a string with escape codes according to Options. }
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
