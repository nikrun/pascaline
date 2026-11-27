unit Pascaline.Term.Tests;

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

implementation

var
  GEnv: TStringList;

function FakeLookup(const AName: string): string;
begin
  Result := GEnv.Values[AName];
end;

procedure ResetEnv;
begin
  GEnv.Clear;
end;

procedure SetEnv(const AName, AValue: string);
begin
  GEnv.Values[AName] := AValue;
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

initialization
  GEnv := TStringList.Create;
  RegisterTest(TColorProfileTests);
  RegisterTest(THyperlinkTests);
  RegisterTest(TUnicodeAndCapabilityTests);

finalization
  GEnv.Free;

end.
