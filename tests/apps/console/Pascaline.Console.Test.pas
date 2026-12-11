unit Pascaline.Console.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry,
  Pascaline.Term, Pascaline.Core.Style, Pascaline.Core.Render,
  Pascaline.Style.Theme, Pascaline.Style.Panel, Pascaline.Console;

type
  TConsoleTests = class(TTestCase)
  published
    procedure WritesPlainAndStyledTextToBuffer;
    procedure RendersPanelsWithDetectedOptions;
    procedure LiveRegionHidesAndRestoresCursorInTty;
    procedure UpdateLiveSkipsIdenticalFrames;
    procedure UpdateLiveThrottlesRapidFramesAndAllowsForcedUpdate;
    procedure NonTtyFallsBackToFinalStatusLineOnly;
    procedure DestroyRestoresCursorWhenLiveWasLeftOpen;
  end;

implementation

var
  GFakeNowMs: QWord = 1000;

function FakeClock: QWord;
begin
  Result := GFakeNowMs;
end;

procedure TConsoleTests.WritesPlainAndStyledTextToBuffer;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
begin
  Con := NewBufferedConsole(False, True, 80, cpAnsi16, Buf);
  try
    Con.Write('hello ');
    Con.WriteLine('world');
    Con.WriteLineStyled('ok', trSuccess);
    Con.WriteError('bad');
    AssertEquals('hello world' + LineEnding + #27'[32mok'#27'[0m' + LineEnding, Buf.Output);
    AssertEquals(#27'[1;31mbad'#27'[0m' + LineEnding, Buf.Errors);
    AssertTrue('flushed at least twice', Buf.FlushCount >= 2);
  finally
    Con.Free;
  end;
end;

procedure TConsoleTests.RendersPanelsWithDetectedOptions;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
  Panel: IPanel;
begin
  Con := NewBufferedConsole(False, False, 40, cpNone, Buf);
  try
    Panel := NewPanel(NewText('hi'), 'Box');
    Con.Render(Panel);
    AssertTrue('contains Box header', Pos('Box', Buf.Output) > 0);
    AssertTrue('contains hi body', Pos('hi', Buf.Output) > 0);
  finally
    Con.Free;
  end;
end;

procedure TConsoleTests.LiveRegionHidesAndRestoresCursorInTty;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
begin
  Con := NewBufferedConsole(True, True, 80, cpNone, Buf);
  try
    Con.BeginLive;
    AssertTrue('live active', Con.LiveActive);
    AssertEquals(#27'[?25l', Buf.Output);

    Con.UpdateLive(NewText('step 1'));
    AssertTrue('renders step 1', Pos('step 1', Buf.Output) > 0);

    Con.UpdateLive(NewText('step 2'));
    AssertTrue('overwrites inline then clears line tail', Pos(#13'step 2'#27'[K', Buf.Output) > 0);

    Con.EndLive('all done');
    AssertFalse('live stopped', Con.LiveActive);
    AssertTrue('restores cursor', Pos(#27'[?25h', Buf.Output) > 0);
    AssertTrue('writes final line', Pos('all done', Buf.Output) > 0);
  finally
    Con.Free;
  end;
end;

procedure TConsoleTests.UpdateLiveSkipsIdenticalFrames;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
  SnapLen, SnapFlushes: Integer;
begin
  Con := NewBufferedConsole(True, True, 80, cpNone, Buf);
  try
    Con.BeginLive;
    Con.UpdateLive(NewText('same frame'));
    SnapLen := Length(Buf.Output);
    SnapFlushes := Buf.FlushCount;

    Con.UpdateLive(NewText('same frame'));
    AssertEquals('identical frame emits no extra output', SnapLen, Length(Buf.Output));
    AssertEquals('identical frame does not flush again', SnapFlushes, Buf.FlushCount);

    Con.EndLive('');
  finally
    Con.Free;
  end;
end;

procedure TConsoleTests.UpdateLiveThrottlesRapidFramesAndAllowsForcedUpdate;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
begin
  GFakeNowMs := 1000;
  Con := NewBufferedConsole(True, True, 80, cpNone, Buf);
  try
    Con.MinUpdateIntervalMs := 60;
    Con.Clock := @FakeClock;
    Con.BeginLive;

    Con.UpdateLive(NewText('frame 1'));
    AssertTrue('first frame renders immediately', Pos('frame 1', Buf.Output) > 0);

    GFakeNowMs := 1020;
    Con.UpdateLive(NewText('frame 2 dropped'));
    AssertEquals('intermediate frame within 60 ms is skipped', 0, Pos('frame 2 dropped', Buf.Output));

    Con.UpdateLive(NewText('frame 2 forced'), True);
    AssertTrue('forced update bypasses throttle', Pos('frame 2 forced', Buf.Output) > 0);

    GFakeNowMs := 1090;
    Con.UpdateLive(NewText('frame 3'));
    AssertTrue('frame after interval elapsed renders', Pos('frame 3', Buf.Output) > 0);

    Con.EndLive('');
  finally
    Con.Free;
  end;
end;

procedure TConsoleTests.NonTtyFallsBackToFinalStatusLineOnly;
var
  Buf: TConsoleBufferSink;
  Con: TConsole;
begin
  Con := NewBufferedConsole(False, False, 80, cpNone, Buf);
  try
    Con.BeginLive;
    Con.UpdateLive(NewText('frame 1'));
    Con.UpdateLive(NewText('frame 2'));
    AssertEquals('no cursor escapes or live frames on pipe', '', Buf.Output);

    Con.EndLiveStatus(True, 'Pipeline complete');
    AssertEquals('[OK] Pipeline complete' + LineEnding, Buf.Output);
  finally
    Con.Free;
  end;
end;

procedure TConsoleTests.DestroyRestoresCursorWhenLiveWasLeftOpen;
var
  Buf: TConsoleBufferSink;
  SinkRef: IConsoleSink;
  Con: TConsole;
begin
  Con := NewBufferedConsole(True, True, 80, cpNone, Buf);
  SinkRef := Buf;
  Con.BeginLive;
  Con.UpdateLive(NewText('aborted'));
  Con.Free;
  AssertTrue('destructor restores cursor', Pos(#27'[?25h', Buf.Output) > 0);
  SinkRef := nil;
end;

initialization
  RegisterTest(TConsoleTests);

end.
