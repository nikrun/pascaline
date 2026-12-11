unit Pascaline.Console.Spinner.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry,
  Pascaline.Term, Pascaline.Console, Pascaline.Console.Spinner;

type
  TSpinnerTests = class(TTestCase)
  published
    procedure CyclesUnicodeAndAsciiFrames;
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
