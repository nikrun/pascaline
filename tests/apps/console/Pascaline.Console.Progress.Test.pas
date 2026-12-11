unit Pascaline.Console.Progress.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry,
  Pascaline.Term, Pascaline.Text, Pascaline.Core.Render,
  Pascaline.Console, Pascaline.Console.Progress;

type
  TProgressTests = class(TTestCase)
  published
    procedure RendersAsciiProgressBarAtZeroHalfAndFull;
    procedure ClampsWidthToRenderOptions;
    procedure LiveProgressAnimatesAndCompletesCleanly;
    procedure UpdateThrottlesIntermediateValuesAndForcesCompletion;
    procedure ZeroTotalDoesNotDivideByZero;
  end;

implementation

var
  GProgClockMs: QWord = 3000;

function ProgFakeClock: QWord;
begin
  Result := GProgClockMs;
end;

procedure TProgressTests.RendersAsciiProgressBarAtZeroHalfAndFull;
var
  Bar: IProgressBar;
  Opts: TRenderOptions;
  Rendered: string;
begin
  Opts := MakeRenderOptions(40, cpNone, False);
  Opts.Unicode := False;

  Bar := NewProgressBar(100, 'Load');
  Bar.SetBarWidth(10);

  Bar.SetValue(0);
  Rendered := RenderToString(Bar, Opts);
  AssertEquals('Load [----------]   0%', Rendered);

  Bar.SetValue(50);
  Rendered := RenderToString(Bar, Opts);
  AssertEquals('Load [#####-----]  50%', Rendered);

  Bar.SetValue(150);
  Rendered := RenderToString(Bar, Opts);
  AssertEquals('Load [##########] 100%', Rendered);
end;

procedure TProgressTests.ClampsWidthToRenderOptions;
var
  Bar: IProgressBar;
  Opts: TRenderOptions;
  Rendered: string;
begin
  Opts := MakeRenderOptions(20, cpNone, False);
  Opts.Unicode := False;

  Bar := NewProgressBar(10, 'VeryLongStepLabel');
  Bar.SetBarWidth(28);
  Bar.SetValue(5);
  Rendered := RenderToString(Bar, Opts);
  AssertTrue('single rendered line fits in MaxWidth', TextWidth(Rendered) <= 20);
end;

procedure TProgressTests.LiveProgressAnimatesAndCompletesCleanly;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
  Prog: TProgress;
begin
  Con := NewBufferedConsole(True, False, 60, cpNone, Buf);
  Prog := TProgress.Create(Con, 4, 'Units');
  try
    Prog.Start;
    Prog.Advance(2);
    AssertTrue('50 percent frame rendered', Pos(' 50%', Buf.Output) > 0);
    Prog.Complete('Compiled 4 units');
    AssertTrue('final completion emitted', Pos('[OK] Compiled 4 units', Buf.Output) > 0);
    AssertFalse('live cleared', Con.LiveActive);
  finally
    Prog.Free;
    Con.Free;
  end;
end;

procedure TProgressTests.UpdateThrottlesIntermediateValuesAndForcesCompletion;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
  Prog: TProgress;
begin
  GProgClockMs := 3000;
  Con := NewBufferedConsole(True, False, 60, cpNone, Buf);
  Con.MinUpdateIntervalMs := 60;
  Con.Clock := @ProgFakeClock;
  Prog := TProgress.Create(Con, 100, 'Fetch');
  try
    Prog.Start;
    AssertTrue('0% initial frame drawn', Pos('  0%', Buf.Output) > 0);

    GProgClockMs := 3015;
    Prog.Update(25);
    AssertEquals('25% within 60 ms is skipped', 0, Pos(' 25%', Buf.Output));

    GProgClockMs := 3030;
    Prog.Update(100);
    AssertTrue('100% completion bypasses throttle', Pos('100%', Buf.Output) > 0);

    Prog.Complete('Fetched');
  finally
    Prog.Free;
    Con.Free;
  end;
end;

procedure TProgressTests.ZeroTotalDoesNotDivideByZero;
var
  Bar: IProgressBar;
  Opts: TRenderOptions;
begin
  Opts := MakeRenderOptions(30, cpNone, False);
  Opts.Unicode := False;
  Bar := NewProgressBar(0, 'Empty');
  Bar.SetBarWidth(8);
  Bar.SetValue(5);
  AssertEquals('Empty [--------]   0%', RenderToString(Bar, Opts));
end;

initialization
  RegisterTest(TProgressTests);

end.
