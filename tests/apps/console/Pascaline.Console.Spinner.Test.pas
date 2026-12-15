unit Pascaline.Console.Spinner.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry,
  Pascaline.Term, Pascaline.Core.Style, Pascaline.Style.Theme,
  Pascaline.Console, Pascaline.Console.Spinner;

type
  TSpinnerTests = class(TTestCase)
  published
    procedure CyclesUnicodeAndAsciiFrames;
    procedure PulseSpinnerBloomsCollapsesAndShiftsColors;
    procedure AnimatesAndCompletesOnTty;
    procedure TickAdvancesFrameOnlyWhenThrottleAllows;
    procedure NonTtyEmitsOnlyFinalStatusLine;
  end;

implementation

var
  GSpinnerClockMs: QWord = 2000;

function SpinnerFakeClock: QWord;
begin
  Result := GSpinnerClockMs;
end;

procedure TSpinnerTests.CyclesUnicodeAndAsciiFrames;
begin
  AssertEquals('|', SpinnerFrame(skBraille, 0, False));
  AssertEquals('/', SpinnerFrame(skBraille, 1, False));
  AssertEquals('-', SpinnerFrame(skBraille, 2, False));
  AssertEquals('\', SpinnerFrame(skBraille, 3, False));
  AssertEquals('|', SpinnerFrame(skBraille, 4, False));

  AssertTrue('braille frame non-empty', SpinnerFrame(skBraille, 0, True) <> '');
  AssertTrue('braille frames differ', SpinnerFrame(skBraille, 0, True) <> SpinnerFrame(skBraille, 1, True));
  AssertTrue('dots frame non-empty', SpinnerFrame(skDots, 2, True) <> '');
  AssertEquals('|', SpinnerFrame(skPulse, 0, False));
  AssertEquals('/', SpinnerFrame(skPulse, 1, False));
end;

procedure TSpinnerTests.PulseSpinnerBloomsCollapsesAndShiftsColors;
var
  Theme, CustomTheme: TTheme;
  S0, S5, S6, CustomMid: TStyle;
  Buf: TConsoleBufferSink;
  Con: TConsole;
  Spin: TSpinner;
begin
  // Choreography: starts at single dot, reaches full 6-dot block, collapses back, and wraps at 21.
  AssertEquals(#$E2#$A0#$82, SpinnerFrame(skPulse, 0, True));
  AssertEquals(#$E2#$A0#$BF, SpinnerFrame(skPulse, 5, True));
  AssertEquals(#$E2#$A0#$BF, SpinnerFrame(skPulse, 6, True));
  AssertEquals(#$E2#$A0#$82, SpinnerFrame(skPulse, 10, True));
  AssertEquals(#$E2#$A0#$BF, SpinnerFrame(skPulse, 14, True));
  AssertEquals(SpinnerFrame(skPulse, 0, True), SpinnerFrame(skPulse, 21, True));
  AssertEquals(SpinnerFrame(skPulse, 3, True), SpinnerFrame(skPulse, -3, True));

  // Color wave shifts across frames — including across consecutive full-block frames (5 and 6).
  Theme := DefaultTheme;
  S0 := SpinnerStyle(skPulse, 0, Theme);
  S5 := SpinnerStyle(skPulse, 5, Theme);
  S6 := SpinnerStyle(skPulse, 6, Theme);
  AssertTrue('pulse uses RGB color wave on default theme', S0.Foreground.Kind = ckRgb);
  AssertFalse('color shifts into full bloom', StylesEqual(S0, S5));
  AssertFalse('consecutive full-block frames shimmer in color', StylesEqual(S5, S6));

  // Other spinner kinds keep static trPrimary styling; PlainTheme stays completely unstyled.
  AssertTrue('braille uses static primary role',
    StylesEqual(ThemeStyle(Theme, trPrimary), SpinnerStyle(skBraille, 4, Theme)));
  AssertTrue('plain theme disables pulse color wave',
    StyleIsPlain(SpinnerStyle(skPulse, 5, PlainTheme)));

  // Custom RGB themes interpolate smoothly between trPrimary and trAccent.
  CustomTheme := DefaultTheme;
  SetThemeStyle(CustomTheme, trPrimary, MakeStyle(ColorRgb(10, 200, 100), ColorDefault));
  SetThemeStyle(CustomTheme, trAccent, MakeStyle(ColorRgb(210, 100, 20), ColorDefault));
  CustomMid := SpinnerStyle(skPulse, 5, CustomTheme);
  AssertTrue('custom theme produces interpolated RGB', CustomMid.Foreground.Kind = ckRgb);
  AssertTrue('interpolated red lies between primary and accent',
    (CustomMid.Foreground.Rgb.Red > 10) and (CustomMid.Foreground.Rgb.Red < 210));

  // End-to-end TrueColor rendering through TConsole + TSpinner.
  Con := NewBufferedConsole(True, True, 80, cpTrueColor, Buf);
  Spin := TSpinner.Create(Con, 'Thinking', skPulse);
  try
    Spin.Start;
    AssertTrue('emits truecolor SGR escape', Pos(#27'[38;2;14;148;210m', Buf.Output) > 0);
    AssertTrue('emits initial braille spark',
      Pos(#$E2#$A0#$82 + ' ' + AnsiReset + 'Thinking', Buf.Output) > 0);
    Spin.Succeed('Ready');
  finally
    Spin.Free;
    Con.Free;
  end;
end;

procedure TSpinnerTests.AnimatesAndCompletesOnTty;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
  Spin: TSpinner;
begin
  Con := NewBufferedConsole(True, False, 80, cpNone, Buf);
  Spin := TSpinner.Create(Con, 'Fetching', skLine);
  try
    Spin.Start;
    AssertTrue('first frame uses pipe', Pos('| Fetching', Buf.Output) > 0);
    Spin.Tick;
    AssertTrue('second frame uses slash', Pos('/ Fetching', Buf.Output) > 0);
    Spin.Tick('Installing');
    AssertTrue('updated message rendered', Pos('- Installing', Buf.Output) > 0);
    Spin.Succeed('Installed');
    AssertTrue('final check rendered', Pos('[OK] Installed', Buf.Output) > 0);
    AssertFalse('live ended', Con.LiveActive);
  finally
    Spin.Free;
    Con.Free;
  end;
end;

procedure TSpinnerTests.TickAdvancesFrameOnlyWhenThrottleAllows;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
  Spin: TSpinner;
begin
  GSpinnerClockMs := 2000;
  Con := NewBufferedConsole(True, False, 80, cpNone, Buf);
  Con.MinUpdateIntervalMs := 60;
  Con.Clock := @SpinnerFakeClock;
  Spin := TSpinner.Create(Con, 'Step', skLine);
  try
    Spin.Start;
    AssertEquals(0, Spin.FrameIndex);

    GSpinnerClockMs := 2025;
    Spin.Tick('Still early');
    AssertEquals('throttled tick does not advance frame', 0, Spin.FrameIndex);

    GSpinnerClockMs := 2070;
    Spin.Tick('Ready now');
    AssertEquals('tick after 60 ms advances frame', 1, Spin.FrameIndex);
    AssertTrue('latest message shown after throttle opens', Pos('/ Ready now', Buf.Output) > 0);

    Spin.Stop;
  finally
    Spin.Free;
    Con.Free;
  end;
end;

procedure TSpinnerTests.NonTtyEmitsOnlyFinalStatusLine;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
  Spin: TSpinner;
begin
  Con := NewBufferedConsole(False, True, 80, cpNone, Buf);
  Spin := TSpinner.Create(Con, 'Building');
  try
    Spin.Start;
    Spin.Tick;
    Spin.Tick;
    AssertEquals('no intermediate output on pipe', '', Buf.Output);
    Spin.Fail('Build failed');
    AssertTrue('contains cross mark', Pos(#$E2#$9C#$97 + ' Build failed', Buf.Output) > 0);
  finally
    Spin.Free;
    Con.Free;
  end;
end;

initialization
  RegisterTest(TSpinnerTests);

end.
