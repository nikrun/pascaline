{
  Pascaline.Console.Spinner - animated inline status spinners.

  Renders a spinner frame plus status label into a TConsole live region,
  automatically falling back to ASCII glyphs when Unicode is unavailable and
  emitting clean completion lines in non-terminal environments.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Console.Spinner;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Render, Pascaline.Console;

type
  { Animation glyph set used by `TSpinner`. }
  TSpinnerKind = (
    skBraille, // 10-frame Unicode Braille dot spinner
    skDots,    // 8-frame Unicode Braille ring spinner
    skLine     // 4-frame ASCII line spinner (`|`, `/`, `-`, `\`)
  );

  { Animated inline status spinner backed by a `TConsole` live region.

    ```pascal
    Spinner := TSpinner.Create(Console, 'Resolving packages...');
    try
      Spinner.Start;
      // ... work loop calling Spinner.Tick ...
      Spinner.Succeed('Packages resolved');
    finally
      Spinner.Free;
    end;
    ``` }
  TSpinner = class
  private
    FConsole: TConsole;
    FKind: TSpinnerKind;
    FMessage: string;
    FFrame: Integer;
    FStarted: Boolean;
  public
    { Creates a spinner writing to `ConsoleOut` with initial `LabelText` and
      animation `Kind`. Does not take ownership of `ConsoleOut`. }
    constructor Create(ConsoleOut: TConsole; const LabelText: string;
      Kind: TSpinnerKind = skBraille);

    { Resets the frame counter to `0`, starts the live region, and renders the
      initial frame. Updates `Message` when `NewMessage` is non-empty. }
    procedure Start(const NewMessage: string = '');
    { Advances the animation by one frame when `Console.ShouldUpdateLive`
      allows it, or starts the spinner if `Start` has not been called yet.
      Updates `Message` when `NewMessage` is non-empty. }
    procedure Tick(const NewMessage: string = '');
    { Ends the live region with a success status line (`EndLiveStatus(True, ...)`),
      using `FinalMessage` or the current `Message` when `FinalMessage = ''`. }
    procedure Succeed(const FinalMessage: string = '');
    { Ends the live region with a failure status line (`EndLiveStatus(False, ...)`),
      using `FinalMessage` or the current `Message` when `FinalMessage = ''`. }
    procedure Fail(const FinalMessage: string = '');
    { Ends the live region via `EndLive(FinalMessage)` without adding a status icon. }
    procedure Stop(const FinalMessage: string = '');
    { Builds the `IRenderable` for the current spinner frame and `Message`. }
    function RenderFrame: IRenderable;

    { Status text displayed next to the spinner glyph. }
    property Message: string read FMessage write FMessage;
    { Glyph set used when `Console.Options.Unicode` is `True`. }
    property Kind: TSpinnerKind read FKind write FKind;
    { Current 0-based frame counter incremented by `Tick`. }
    property FrameIndex: Integer read FFrame;
  end;

{ Returns the spinner glyph string for `Kind` at `FrameIndex` (negative values
  use `Abs(FrameIndex)`). Falls back to `skLine` when `Unicode` is `False`. }
function SpinnerFrame(Kind: TSpinnerKind; FrameIndex: Integer;
  Unicode: Boolean): string;

implementation

uses
  Pascaline.Core.Style, Pascaline.Core.Segment, Pascaline.Style.Theme;

const
  BrailleFrames: array[0..9] of string = (
    #$E2#$A0#$8B, #$E2#$A0#$99, #$E2#$A0#$B9, #$E2#$A0#$B8, #$E2#$A0#$BC,
    #$E2#$A0#$B4, #$E2#$A0#$A6, #$E2#$A0#$A7, #$E2#$A0#$87, #$E2#$A0#$8F
  );
  DotsFrames: array[0..7] of string = (
    #$E2#$A3#$BE, #$E2#$A3#$BD, #$E2#$A3#$BB, #$E2#$A2#$BF,
    #$E2#$A1#$BF, #$E2#$A3#$AF, #$E2#$A3#$B7, #$E2#$A3#$BF
  );
  LineFrames: array[0..3] of string = ('|', '/', '-', '\');

type
  TSegmentLineRenderable = class(TInterfacedObject, IRenderable)
  private
    FLine: TSegmentLine;
  public
    constructor Create(const Segments: TSegmentLine);
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

constructor TSegmentLineRenderable.Create(const Segments: TSegmentLine);
begin
  inherited Create;
  FLine := Copy(Segments, 0, Length(Segments));
end;

function TSegmentLineRenderable.Measure(MaxWidth: Integer): TMeasurement;
var
  W: Integer;
begin
  W := SegmentLineWidth(FLine);
  if W > MaxWidth then
    W := MaxWidth;
  Result := MakeMeasurement(W, W);
end;

function TSegmentLineRenderable.Render(const Options: TRenderOptions): TSegmentLines;
var
  Wrapped: TSegmentLines;
begin
  Wrapped := WrapSegments(FLine, Options.Width);
  Result := Wrapped;
end;

function SpinnerFrame(Kind: TSpinnerKind; FrameIndex: Integer;
  Unicode: Boolean): string;
var
  Idx: Integer;
begin
  if FrameIndex < 0 then
    FrameIndex := -FrameIndex;

  if not Unicode then
    Kind := skLine;

  case Kind of
    skBraille:
      begin
        Idx := FrameIndex mod Length(BrailleFrames);
        Result := BrailleFrames[Idx];
      end;
    skDots:
      begin
        Idx := FrameIndex mod Length(DotsFrames);
        Result := DotsFrames[Idx];
      end;
    else
      begin
        Idx := FrameIndex mod Length(LineFrames);
        Result := LineFrames[Idx];
      end;
  end;
end;

{ TSpinner }

constructor TSpinner.Create(ConsoleOut: TConsole; const LabelText: string;
  Kind: TSpinnerKind);
begin
  inherited Create;
  FConsole := ConsoleOut;
  FMessage := LabelText;
  FKind := Kind;
end;

function TSpinner.RenderFrame: IRenderable;
var
  Glyph: string;
  Line: TSegmentLine;
  GlyphStyle: TStyle;
begin
  Glyph := SpinnerFrame(FKind, FFrame, FConsole.Options.Unicode);
  GlyphStyle := ThemeStyle(FConsole.Theme, trPrimary);
  Line := nil;
  AddSegment(Line, MakeSegment(Glyph + ' ', GlyphStyle));
  AddSegment(Line, MakeSegment(FMessage, PlainStyle));
  Result := TSegmentLineRenderable.Create(Line);
end;

procedure TSpinner.Start(const NewMessage: string);
begin
  if NewMessage <> '' then
    FMessage := NewMessage;
  FFrame := 0;
  FStarted := True;
  FConsole.BeginLive;
  FConsole.UpdateLive(RenderFrame, True);
end;

procedure TSpinner.Tick(const NewMessage: string);
begin
  if not FStarted then
  begin
    Start(NewMessage);
    Exit;
  end;
  if NewMessage <> '' then
    FMessage := NewMessage;
  if not FConsole.ShouldUpdateLive then
    Exit;
  Inc(FFrame);
  FConsole.UpdateLive(RenderFrame, True);
end;

procedure TSpinner.Succeed(const FinalMessage: string);
var
  Caption: string;
begin
  if FinalMessage <> '' then
    Caption := FinalMessage
  else
    Caption := FMessage;
  FStarted := False;
  FConsole.EndLiveStatus(True, Caption);
end;

procedure TSpinner.Fail(const FinalMessage: string);
var
  Caption: string;
begin
  if FinalMessage <> '' then
    Caption := FinalMessage
  else
    Caption := FMessage;
  FStarted := False;
  FConsole.EndLiveStatus(False, Caption);
end;

procedure TSpinner.Stop(const FinalMessage: string);
begin
  FStarted := False;
  FConsole.EndLive(FinalMessage);
end;

end.
