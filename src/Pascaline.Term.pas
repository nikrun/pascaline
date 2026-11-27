{
  Pascaline.Term - terminal capability detection for Free Pascal.

  Answers, per standard stream, the questions every terminal UI needs first:
  is this a terminal, how many colors can it show, how wide is it, may we use
  hyperlinks and Unicode. The detection rules are pure functions that read
  environment variables through an injectable lookup, so they are fully
  testable without a real terminal.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Term;

{$mode objfpc}{$H+}

interface

type
  TTermStream = (tsStdIn, tsStdOut, tsStdErr);

  { Color depth, ordered from least to most capable. }
  TColorProfile = (cpNone, cpAnsi16, cpAnsi256, cpTrueColor);

  { Reads an environment variable; returns '' when it is not set. }
  TEnvLookup = function(const AName: string): string;

  TTermCapabilities = record
    Stream: TTermStream;
    IsTerminal: Boolean;
    ColorProfile: TColorProfile;
    Width: Integer;
    Height: Integer;
    Hyperlinks: Boolean;
    Unicode: Boolean;
  end;

const
  DefaultTermWidth = 80;
  DefaultTermHeight = 24;

{ Lookup backed by the real process environment. }
function SystemEnvLookup(const AName: string): string;

{ Pure detection rules (no I/O besides ALookup). }
function DetectColorProfile(AIsTerminal, AVtAvailable: Boolean;
  ALookup: TEnvLookup): TColorProfile;
function DetectHyperlinks(AIsTerminal: Boolean; AProfile: TColorProfile;
  ALookup: TEnvLookup): Boolean;
function DetectUnicode(ALookup: TEnvLookup): Boolean;

{ Operating system queries. }
function IsTerminal(AStream: TTermStream): Boolean;
function QueryTerminalSize(AStream: TTermStream; out AWidth, AHeight: Integer): Boolean;

{ Windows: switches the console to UTF-8 and enables ANSI processing for the
  stream. Other platforms: no-op returning True. }
function EnableVirtualTerminal(AStream: TTermStream): Boolean;
procedure EnableUtf8Output;

{ Full detection for one stream. On Windows this enables ANSI processing when
  the stream is a console. ALookup = nil uses the process environment. }
function DetectCapabilities(AStream: TTermStream;
  ALookup: TEnvLookup = nil): TTermCapabilities;

function ColorProfileName(AProfile: TColorProfile): string;

implementation

uses
  SysUtils
  {$IFDEF WINDOWS}, Windows{$ELSE}, BaseUnix, termio{$ENDIF};

{$IFDEF WINDOWS}
const
  ENABLE_VIRTUAL_TERMINAL_PROCESSING = $0004;
  ENABLE_VIRTUAL_TERMINAL_INPUT = $0200;
{$ENDIF}

function SystemEnvLookup(const AName: string): string;
begin
  Result := SysUtils.GetEnvironmentVariable(AName);
end;

function IsTruthy(const AValue: string): Boolean;
var
  V: string;
begin
  V := LowerCase(Trim(AValue));
  Result := (V <> '') and (V <> '0') and (V <> 'false');
end;

function DetectColorProfile(AIsTerminal, AVtAvailable: Boolean;
  ALookup: TEnvLookup): TColorProfile;
var
  Force, Term, ColorTerm, Prog: string;
  Forced: Boolean;
begin
  // https://no-color.org: a non-empty NO_COLOR always wins.
  if ALookup('NO_COLOR') <> '' then
    Exit(cpNone);

  Force := LowerCase(Trim(ALookup('FORCE_COLOR')));
  if (Force = '0') or (Force = 'false') then
    Exit(cpNone);

  Forced := (Force <> '') or IsTruthy(ALookup('CLICOLOR_FORCE'));
  if not Forced then
  begin
    if not AIsTerminal then
      Exit(cpNone);
    if Trim(ALookup('CLICOLOR')) = '0' then
      Exit(cpNone);
  end;

  Term := LowerCase(Trim(ALookup('TERM')));
  if (Term = 'dumb') and (not Forced) then
    Exit(cpNone);

  // FORCE_COLOR=1|2|3 selects the level explicitly (same convention as Node).
  if Force = '1' then Exit(cpAnsi16);
  if Force = '2' then Exit(cpAnsi256);
  if Force = '3' then Exit(cpTrueColor);

  ColorTerm := LowerCase(Trim(ALookup('COLORTERM')));
  Prog := LowerCase(Trim(ALookup('TERM_PROGRAM')));

  if (ColorTerm = 'truecolor') or (ColorTerm = '24bit') then
    Exit(cpTrueColor);
  if ALookup('WT_SESSION') <> '' then
    Exit(cpTrueColor);
  if (Prog = 'vscode') or (Prog = 'iterm.app') or (Prog = 'wezterm') or
     (Prog = 'hyper') then
    Exit(cpTrueColor);
  if (Pos('truecolor', Term) > 0) or (Pos('24bit', Term) > 0) then
    Exit(cpTrueColor);
  if Pos('256color', Term) > 0 then
    Exit(cpAnsi256);
  if AVtAvailable then
    Exit(cpTrueColor);   // Windows 10+ consoles with ANSI processing
  Result := cpAnsi16;
end;

function DetectHyperlinks(AIsTerminal: Boolean; AProfile: TColorProfile;
  ALookup: TEnvLookup): Boolean;
var
  Force, Prog: string;
begin
  Force := LowerCase(Trim(ALookup('FORCE_HYPERLINK')));
  if Force <> '' then
    Exit(IsTruthy(Force));
  if (not AIsTerminal) or (AProfile = cpNone) then
    Exit(False);
  Prog := LowerCase(Trim(ALookup('TERM_PROGRAM')));
  if ALookup('WT_SESSION') <> '' then
    Exit(True);
  if (Prog = 'vscode') or (Prog = 'iterm.app') or (Prog = 'wezterm') or
     (Prog = 'hyper') then
    Exit(True);
  Result := StrToIntDef(Trim(ALookup('VTE_VERSION')), 0) >= 5000;
end;

function DetectUnicode(ALookup: TEnvLookup): Boolean;
var
  Names: array[0..2] of string = ('LC_ALL', 'LC_CTYPE', 'LANG');
  I: Integer;
  V: string;
begin
  if ALookup('WT_SESSION') <> '' then
    Exit(True);
  for I := Low(Names) to High(Names) do
  begin
    V := LowerCase(ALookup(Names[I]));
    if V <> '' then
      Exit((Pos('utf-8', V) > 0) or (Pos('utf8', V) > 0));
  end;
  Result := False;
end;

{$IFDEF WINDOWS}
function StreamHandle(AStream: TTermStream): THandle;
begin
  case AStream of
    tsStdIn:  Result := GetStdHandle(STD_INPUT_HANDLE);
    tsStdOut: Result := GetStdHandle(STD_OUTPUT_HANDLE);
  else
    Result := GetStdHandle(STD_ERROR_HANDLE);
  end;
end;

function IsTerminal(AStream: TTermStream): Boolean;
var
  H: THandle;
  Mode: DWORD;
begin
  H := StreamHandle(AStream);
  Result := (H <> INVALID_HANDLE_VALUE) and (H <> 0) and GetConsoleMode(H, Mode);
end;

function QueryTerminalSize(AStream: TTermStream; out AWidth, AHeight: Integer): Boolean;
var
  Info: TConsoleScreenBufferInfo;
begin
  AWidth := 0;
  AHeight := 0;
  Result := GetConsoleScreenBufferInfo(StreamHandle(AStream), Info);
  if Result then
  begin
    AWidth := Info.srWindow.Right - Info.srWindow.Left + 1;
    AHeight := Info.srWindow.Bottom - Info.srWindow.Top + 1;
    Result := (AWidth > 0) and (AHeight > 0);
  end;
end;

function EnableVirtualTerminal(AStream: TTermStream): Boolean;
var
  H: THandle;
  Mode, Flag: DWORD;
begin
  Result := False;
  H := StreamHandle(AStream);
  if (H = INVALID_HANDLE_VALUE) or (H = 0) or (not GetConsoleMode(H, Mode)) then
    Exit;
  if AStream = tsStdIn then
    Flag := ENABLE_VIRTUAL_TERMINAL_INPUT
  else
    Flag := ENABLE_VIRTUAL_TERMINAL_PROCESSING;
  Result := SetConsoleMode(H, Mode or Flag);
end;

procedure EnableUtf8Output;
begin
  SetConsoleOutputCP(CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(StdErr, CP_UTF8);
end;
{$ELSE}
function StreamHandle(AStream: TTermStream): LongInt;
begin
  Result := Ord(AStream);   // 0 = stdin, 1 = stdout, 2 = stderr
end;

function IsTerminal(AStream: TTermStream): Boolean;
begin
  Result := isatty(StreamHandle(AStream)) = 1;
end;

function QueryTerminalSize(AStream: TTermStream; out AWidth, AHeight: Integer): Boolean;
var
  WS: winsize;
begin
  AWidth := 0;
  AHeight := 0;
  FillChar(WS, SizeOf(WS), 0);
  Result := (fpioctl(StreamHandle(AStream), TIOCGWINSZ, @WS) = 0) and
            (WS.ws_col > 0) and (WS.ws_row > 0);
  if Result then
  begin
    AWidth := WS.ws_col;
    AHeight := WS.ws_row;
  end;
end;

function EnableVirtualTerminal(AStream: TTermStream): Boolean;
begin
  Result := True;
end;

procedure EnableUtf8Output;
begin
end;
{$ENDIF}

function DetectCapabilities(AStream: TTermStream; ALookup: TEnvLookup): TTermCapabilities;
var
  W, H: Integer;
  Vt: Boolean;
begin
  if not Assigned(ALookup) then
    ALookup := @SystemEnvLookup;

  Result.Stream := AStream;
  Result.IsTerminal := IsTerminal(AStream);

  Vt := False;
  {$IFDEF WINDOWS}
  if Result.IsTerminal then
    Vt := EnableVirtualTerminal(AStream);
  {$ENDIF}

  Result.ColorProfile := DetectColorProfile(Result.IsTerminal, Vt, ALookup);
  {$IFDEF WINDOWS}
  // A console that refuses ANSI processing cannot render escape codes.
  if Result.IsTerminal and (not Vt) then
    Result.ColorProfile := cpNone;
  {$ENDIF}

  Result.Hyperlinks := DetectHyperlinks(Result.IsTerminal, Result.ColorProfile, ALookup);

  {$IFDEF WINDOWS}
  Result.Unicode := True;
  {$ELSE}
  Result.Unicode := DetectUnicode(ALookup);
  {$ENDIF}

  if not (Result.IsTerminal and QueryTerminalSize(AStream, W, H)) then
  begin
    W := StrToIntDef(Trim(ALookup('COLUMNS')), 0);
    H := StrToIntDef(Trim(ALookup('LINES')), 0);
    if W <= 0 then W := DefaultTermWidth;
    if H <= 0 then H := DefaultTermHeight;
  end;
  Result.Width := W;
  Result.Height := H;
end;

function ColorProfileName(AProfile: TColorProfile): string;
begin
  case AProfile of
    cpNone:      Result := 'none';
    cpAnsi16:    Result := 'ansi16';
    cpAnsi256:   Result := 'ansi256';
    cpTrueColor: Result := 'truecolor';
  else
    Result := 'unknown';
  end;
end;

end.
