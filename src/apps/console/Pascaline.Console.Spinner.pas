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
  Pascaline.Core.Style, Pascaline.Core.Render, Pascaline.Style.Theme,
  Pascaline.Console;

type
  { Animation glyph set used by `TSpinner`. }
  TSpinnerKind = (
    skBraille, // 10-frame Unicode Braille dot spinner
    skDots,    // 8-frame Unicode Braille ring spinner
    skPulse,   // 21-frame Unicode Braille fill, shimmer, and collapse spinner with color wave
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

{ Returns the glyph `TStyle` for `Kind` at `FrameIndex` under `AppTheme`
  (negative values use `Abs(FrameIndex)`). `skPulse` cycles through a smooth
  cyan-cobalt-violet color wave unless `AppTheme` is unstyled (`PlainTheme`);
  custom RGB `trPrimary`/`trAccent` themes interpolate between those two roles.
  All other spinner kinds return `ThemeStyle(AppTheme, trPrimary)`. }
function SpinnerStyle(Kind: TSpinnerKind; FrameIndex: Integer;
  const AppTheme: TTheme): TStyle;

implementation

uses
  Pascaline.Core.Segment;

const
  BrailleFrames: array[0..9] of string = (
    #$E2#$A0#$8B, #$E2#$A0#$99, #$E2#$A0#$B9, #$E2#$A0#$B8, #$E2#$A0#$BC,
    #$E2#$A0#$B4, #$E2#$A0#$A6, #$E2#$A0#$A7, #$E2#$A0#$87, #$E2#$A0#$8F
  );
  DotsFrames: array[0..7] of string = (
    #$E2#$A3#$BE, #$E2#$A3#$BD, #$E2#$A3#$BB, #$E2#$A2#$BF,
    #$E2#$A1#$BF, #$E2#$A3#$AF, #$E2#$A3#$B7, #$E2#$A3#$BF
  );
  PulseFrames: array[0..20] of string = (
    #$E2#$A0#$82, #$E2#$A0#$A2, #$E2#$A0#$B2, #$E2#$A0#$B3, #$E2#$A0#$BB,
    #$E2#$A0#$BF, #$E2#$A0#$BF, #$E2#$A0#$B7, #$E2#$A0#$87, #$E2#$A0#$83,
    #$E2#$A0#$82, #$E2#$A0#$90, #$E2#$A0#$AA, #$E2#$A0#$9F, #$E2#$A0#$BF,
    #$E2#$A0#$BF, #$E2#$A0#$B7, #$E2#$A0#$B6, #$E2#$A0#$A6, #$E2#$A0#$A4,
    #$E2#$A0#$84
  );
  PulseColorStops: array[0..3] of TRgb = (
    (Red: 14;  Green: 148; Blue: 210), // Cyan-blue
    (Red: 37;  Green: 104; Blue: 235), // Cobalt blue
    (Red: 132; Green: 72;  Blue: 235), // Violet
    (Red: 45;  Green: 118; Blue: 238)  // Electric blue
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
    skPulse:
      begin
        Idx := FrameIndex mod Length(PulseFrames);
        Result := PulseFrames[Idx];
      end;
    else
      begin
        Idx := FrameIndex mod Length(LineFrames);
        Result := LineFrames[Idx];
      end;
  end;
end;

function LerpChannel(FromVal, ToVal, Numerator, Denominator: Integer): Byte;
var
  Mixed: Integer;
begin
  if Denominator <= 0 then
    Exit(Byte(FromVal));
  Mixed := FromVal + ((ToVal - FromVal) * Numerator) div Denominator;
  if Mixed < 0 then
    Mixed := 0
  else if Mixed > 255 then
    Mixed := 255;
  Result := Byte(Mixed);
end;

function LerpRgb(const FromRgb, ToRgb: TRgb;
  Numerator, Denominator: Integer): TRgb;
begin
  Result.Red := LerpChannel(FromRgb.Red, ToRgb.Red, Numerator, Denominator);
  Result.Green := LerpChannel(FromRgb.Green, ToRgb.Green, Numerator, Denominator);
  Result.Blue := LerpChannel(FromRgb.Blue, ToRgb.Blue, Numerator, Denominator);
end;

function ResolveColorRgb(const Color: TTextColor;
  const Fallback: TRgb): TRgb;
begin
  case Color.Kind of
    ckRgb: Result := Color.Rgb;
    ckIndexed: Result := PaletteColor(Color.Index);
  else
    Result := Fallback;
  end;
end;

function SpinnerStyle(Kind: TSpinnerKind; FrameIndex: Integer;
  const AppTheme: TTheme): TStyle;
const
  Scale = 1000;
var
  Primary, Accent: TStyle;
  CycleLen, Idx, StopCount, ScaledPos, SegIdx, NextIdx, LocalNum, HalfLen: Integer;
  StartRgb, EndRgb, FrameRgb: TRgb;
begin
  Primary := ThemeStyle(AppTheme, trPrimary);
  if Kind <> skPulse then
    Exit(Primary);

  Accent := ThemeStyle(AppTheme, trAccent);
  if StyleIsPlain(Primary) and StyleIsPlain(Accent) then
    Exit(PlainStyle);

  if FrameIndex < 0 then
    FrameIndex := -FrameIndex;
  CycleLen := Length(PulseFrames);
  Idx := FrameIndex mod CycleLen;

  if (Primary.Foreground.Kind = ckRgb) or (Accent.Foreground.Kind = ckRgb) then
  begin
    StartRgb := ResolveColorRgb(Primary.Foreground, PulseColorStops[0]);
    EndRgb := ResolveColorRgb(Accent.Foreground, StartRgb);
    HalfLen := CycleLen div 2;
    if Idx <= HalfLen then
      FrameRgb := LerpRgb(StartRgb, EndRgb, Idx, HalfLen)
    else
      FrameRgb := LerpRgb(EndRgb, StartRgb, Idx - HalfLen, CycleLen - HalfLen);
    Result := MakeStyle(ColorRgb(FrameRgb.Red, FrameRgb.Green, FrameRgb.Blue),
      Primary.Background, Primary.Effects);
    Exit;
  end;

  StopCount := Length(PulseColorStops);
  ScaledPos := (Idx * StopCount * Scale) div CycleLen;
  SegIdx := (ScaledPos div Scale) mod StopCount;
  NextIdx := (SegIdx + 1) mod StopCount;
  LocalNum := ScaledPos mod Scale;
  FrameRgb := LerpRgb(PulseColorStops[SegIdx], PulseColorStops[NextIdx],
    LocalNum, Scale);
  Result := MakeStyle(ColorRgb(FrameRgb.Red, FrameRgb.Green, FrameRgb.Blue),
    Primary.Background, Primary.Effects);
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
  GlyphStyle := SpinnerStyle(FKind, FFrame, FConsole.Theme);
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
