unit Pascaline.Term.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term;

type
  TColorProfileTests = class(TTestCase)
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NoColorWinsOverEverything;
    procedure PipeHasNoColor;
    procedure PlainXtermIsAnsi16;
    procedure Term256ColorIsAnsi256;
    procedure ColorTermTrueColor;
    procedure WindowsTerminalIsTrueColor;
    procedure DumbTerminalHasNoColor;
    procedure CliColorZeroDisablesColor;
    procedure ForceColorLevels;
    procedure ForceColorZeroDisables;
    procedure CliColorForceEnablesOnPipe;
    procedure VtAvailableDefaultsToTrueColor;
  end;

  THyperlinkTests = class(TTestCase)
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NeverWithoutColor;
    procedure WindowsTerminalSupportsLinks;
    procedure ForceHyperlinkOverrides;
    procedure VteVersionThreshold;
  end;

  TUnicodeAndCapabilityTests = class(TTestCase)
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Utf8LocaleDetected;
    procedure NonUtf8LocaleRejected;
    procedure CapabilitiesFallBackToEnvironmentSize;
    procedure CapabilitiesUseDefaultSize;
  end;

  TConsoleCodePageTests = class(TTestCase)
  published
    procedure Utf8OutputIsUndoneAtTheEnd;
  end;

implementation

{$IFDEF WINDOWS}
function GetConsoleOutputCP: LongWord; stdcall; external 'kernel32.dll';
function SetConsoleOutputCP(CodePage: LongWord): LongBool; stdcall; external 'kernel32.dll';
function GetConsoleCP: LongWord; stdcall; external 'kernel32.dll';
function SetConsoleCP(CodePage: LongWord): LongBool; stdcall; external 'kernel32.dll';
{$ENDIF}

var
  GEnv: TStringList;

function FakeLookup(const Name: string): string;
begin
  Result := GEnv.Values[Name];
end;

procedure ResetEnv;
begin
  GEnv.Clear;
end;

procedure SetEnv(const Name, Value: string);
begin
  GEnv.Values[Name] := Value;
end;

{ TColorProfileTests }

procedure TColorProfileTests.SetUp;
begin
  ResetEnv;
end;

procedure TColorProfileTests.TearDown;
begin
  ResetEnv;
end;

procedure TColorProfileTests.NoColorWinsOverEverything;
begin
  SetEnv('NO_COLOR', '1');
  SetEnv('FORCE_COLOR', '3');
  SetEnv('COLORTERM', 'truecolor');
  AssertTrue(DetectColorProfile(True, True, @FakeLookup) = cpNone);
end;

procedure TColorProfileTests.PipeHasNoColor;
begin
  SetEnv('TERM', 'xterm-256color');
  AssertTrue(DetectColorProfile(False, False, @FakeLookup) = cpNone);
end;

procedure TColorProfileTests.PlainXtermIsAnsi16;
begin
  SetEnv('TERM', 'xterm');
  AssertTrue(DetectColorProfile(True, False, @FakeLookup) = cpAnsi16);
end;

procedure TColorProfileTests.Term256ColorIsAnsi256;
begin
  SetEnv('TERM', 'xterm-256color');
  AssertTrue(DetectColorProfile(True, False, @FakeLookup) = cpAnsi256);
end;

procedure TColorProfileTests.ColorTermTrueColor;
begin
  SetEnv('TERM', 'xterm');
  SetEnv('COLORTERM', '24bit');
  AssertTrue(DetectColorProfile(True, False, @FakeLookup) = cpTrueColor);
end;

procedure TColorProfileTests.WindowsTerminalIsTrueColor;
begin
  SetEnv('WT_SESSION', 'abc');
  AssertTrue(DetectColorProfile(True, True, @FakeLookup) = cpTrueColor);
end;

procedure TColorProfileTests.DumbTerminalHasNoColor;
begin
  SetEnv('TERM', 'dumb');
  AssertTrue(DetectColorProfile(True, False, @FakeLookup) = cpNone);
end;

procedure TColorProfileTests.CliColorZeroDisablesColor;
begin
  SetEnv('TERM', 'xterm-256color');
  SetEnv('CLICOLOR', '0');
  AssertTrue(DetectColorProfile(True, False, @FakeLookup) = cpNone);
end;

procedure TColorProfileTests.ForceColorLevels;
begin
  SetEnv('FORCE_COLOR', '1');
  AssertTrue(DetectColorProfile(False, False, @FakeLookup) = cpAnsi16);
  SetEnv('FORCE_COLOR', '2');
  AssertTrue(DetectColorProfile(False, False, @FakeLookup) = cpAnsi256);
  SetEnv('FORCE_COLOR', '3');
  AssertTrue(DetectColorProfile(False, False, @FakeLookup) = cpTrueColor);
end;

procedure TColorProfileTests.ForceColorZeroDisables;
begin
  SetEnv('FORCE_COLOR', '0');
  SetEnv('COLORTERM', 'truecolor');
  AssertTrue(DetectColorProfile(True, True, @FakeLookup) = cpNone);
end;

procedure TColorProfileTests.CliColorForceEnablesOnPipe;
begin
  SetEnv('CLICOLOR_FORCE', '1');
  AssertTrue(DetectColorProfile(False, False, @FakeLookup) = cpAnsi16);
end;

procedure TColorProfileTests.VtAvailableDefaultsToTrueColor;
begin
  AssertTrue(DetectColorProfile(True, True, @FakeLookup) = cpTrueColor);
end;

{ THyperlinkTests }

procedure THyperlinkTests.SetUp;
begin
  ResetEnv;
end;

procedure THyperlinkTests.TearDown;
begin
  ResetEnv;
end;

procedure THyperlinkTests.NeverWithoutColor;
begin
  SetEnv('WT_SESSION', 'abc');
  AssertFalse(DetectHyperlinks(True, cpNone, @FakeLookup));
  AssertFalse(DetectHyperlinks(False, cpTrueColor, @FakeLookup));
end;

procedure THyperlinkTests.WindowsTerminalSupportsLinks;
begin
  SetEnv('WT_SESSION', 'abc');
  AssertTrue(DetectHyperlinks(True, cpTrueColor, @FakeLookup));
end;

procedure THyperlinkTests.ForceHyperlinkOverrides;
begin
  SetEnv('FORCE_HYPERLINK', '1');
  AssertTrue(DetectHyperlinks(False, cpNone, @FakeLookup));
  SetEnv('FORCE_HYPERLINK', '0');
  SetEnv('WT_SESSION', 'abc');
  AssertFalse(DetectHyperlinks(True, cpTrueColor, @FakeLookup));
end;

procedure THyperlinkTests.VteVersionThreshold;
begin
  SetEnv('VTE_VERSION', '4000');
  AssertFalse(DetectHyperlinks(True, cpAnsi256, @FakeLookup));
  SetEnv('VTE_VERSION', '6000');
  AssertTrue(DetectHyperlinks(True, cpAnsi256, @FakeLookup));
end;

{ TUnicodeAndCapabilityTests }

procedure TUnicodeAndCapabilityTests.SetUp;
begin
  ResetEnv;
end;

procedure TUnicodeAndCapabilityTests.TearDown;
begin
  ResetEnv;
end;

procedure TUnicodeAndCapabilityTests.Utf8LocaleDetected;
begin
  SetEnv('LANG', 'de_DE.UTF-8');
  AssertTrue(DetectUnicode(@FakeLookup));
end;

procedure TUnicodeAndCapabilityTests.NonUtf8LocaleRejected;
begin
  SetEnv('LANG', 'C');
  AssertFalse(DetectUnicode(@FakeLookup));
end;

procedure TUnicodeAndCapabilityTests.CapabilitiesFallBackToEnvironmentSize;
var
  Caps: TTermCapabilities;
begin
  // Only meaningful when stdout is redirected (as under a test runner pipe);
  // on a real console the measured size is used instead.
  SetEnv('COLUMNS', '132');
  SetEnv('LINES', '50');
  Caps := DetectCapabilities(tsStdOut, @FakeLookup);
  if not Caps.IsTerminal then
  begin
    AssertEquals(132, Caps.Width);
    AssertEquals(50, Caps.Height);
  end
  else
  begin
    AssertTrue(Caps.Width > 0);
    AssertTrue(Caps.Height > 0);
  end;
end;

procedure TUnicodeAndCapabilityTests.CapabilitiesUseDefaultSize;
var
  Caps: TTermCapabilities;
begin
  Caps := DetectCapabilities(tsStdOut, @FakeLookup);
  AssertTrue(Caps.Width > 0);
  AssertTrue(Caps.Height > 0);
  if not Caps.IsTerminal then
  begin
    AssertEquals(DefaultTermWidth, Caps.Width);
    AssertEquals(DefaultTermHeight, Caps.Height);
  end;
end;

procedure TConsoleCodePageTests.Utf8OutputIsUndoneAtTheEnd;
{$IFDEF WINDOWS}
var
  OutputBefore, InputBefore: LongWord;
begin
  OutputBefore := GetConsoleOutputCP;
  InputBefore := GetConsoleCP;
  if OutputBefore = 0 then
  begin
    Ignore('The test runner has no console.');
    Exit;
  end;
  try
    // The code pages of a console a program is started in, e.g. after 'chcp 850'
    RestoreConsoleCodePages;
    SetConsoleOutputCP(850);
    SetConsoleCP(850);
    EnableUtf8Output;
    AssertEquals('UTF-8 while the program runs', 65001, GetConsoleOutputCP);
    AssertEquals(65001, GetConsoleCP);
    EnableUtf8Output;
    RestoreConsoleCodePages;
    AssertEquals('the console has its own output code page again', 850, GetConsoleOutputCP);
    AssertEquals('and its input code page', 850, GetConsoleCP);
    SetConsoleOutputCP(437);
    RestoreConsoleCodePages;
    AssertEquals('only once per EnableUtf8Output', 437, GetConsoleOutputCP);
  finally
    SetConsoleOutputCP(OutputBefore);
    SetConsoleCP(InputBefore);
  end;
end;
{$ELSE}
begin
  Ignore('Only Windows consoles have code pages.');
end;
{$ENDIF}

initialization
  GEnv := TStringList.Create;
  RegisterTest(TColorProfileTests);
  RegisterTest(THyperlinkTests);
  RegisterTest(TUnicodeAndCapabilityTests);
  RegisterTest(TConsoleCodePageTests);

finalization
  GEnv.Free;

end.
