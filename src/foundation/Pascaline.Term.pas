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
  { Standard I/O stream targeted by capability detection and terminal queries. }
  TTermStream = (
    tsStdIn,  // Standard input stream
    tsStdOut, // Standard output stream
    tsStdErr  // Standard error stream
  );

  { Color depth supported by a stream, ordered from least to most capable. }
  TColorProfile = (
    cpNone,      // No color or styling escape sequences
    cpAnsi16,    // Standard 16 ANSI colors (SGR 30..37, 90..97)
    cpAnsi256,   // Extended 256-color palette (SGR 38;5;n)
    cpTrueColor  // 24-bit RGB colors (SGR 38;2;r;g;b)
  );

  { Environment variable lookup callback; returns `''` when `Name` is not set. }
  TEnvLookup = function(const Name: string): string;

  { Detected terminal capabilities and dimensions for a single stream. }
  TTermCapabilities = record
    Stream: TTermStream;         // Standard stream these capabilities apply to
    IsTerminal: Boolean;         // True when the stream is attached to an interactive TTY/console
    ColorProfile: TColorProfile; // Highest color depth the stream can render
    Width: Integer;              // Terminal width in character cells (columns)
    Height: Integer;             // Terminal height in rows (lines)
    Hyperlinks: Boolean;         // True when OSC 8 hyperlinks are supported
    Unicode: Boolean;            // True when UTF-8 box drawing and Unicode glyphs are supported
  end;

const
  { Fallback terminal width in columns when the size cannot be queried. }
  DefaultTermWidth = 80;
  { Fallback terminal height in rows when the size cannot be queried. }
  DefaultTermHeight = 24;

{ Environment variable lookup backed by the real process environment. }
function SystemEnvLookup(const Name: string): string;

{ ---- Pure detection rules ------------------------------------------------- }

{ Determines the color profile without performing I/O, using `Lookup` to inspect
  environment variables.

  Precedence:
  * Non-empty `NO_COLOR` disables all color (`cpNone`).
  * `FORCE_COLOR=0` or `false` disables color; `1`/`2`/`3` select `cpAnsi16`, `cpAnsi256`, or `cpTrueColor`.
  * `FORCE_COLOR` (other non-empty values) or truthy `CLICOLOR_FORCE` forces detection even when `IsTty` is `False`.
  * Non-TTY streams and `CLICOLOR=0` or `TERM=dumb` (unless forced) yield `cpNone`.
  * `COLORTERM`, `WT_SESSION`, `TERM_PROGRAM`, `TERM`, and `VtAvailable` select `cpTrueColor`, `cpAnsi256`, or `cpAnsi16`. }
function DetectColorProfile(IsTty, VtAvailable: Boolean; Lookup: TEnvLookup): TColorProfile;

{ Determines whether OSC 8 terminal hyperlinks should be emitted.

  Checks `FORCE_HYPERLINK` first; otherwise requires `IsTty` and a color profile
  above `cpNone`, then matches `WT_SESSION`, known `TERM_PROGRAM` terminals, or
  `VTE_VERSION >= 5000`. }
function DetectHyperlinks(IsTty: Boolean; Profile: TColorProfile; Lookup: TEnvLookup): Boolean;

{ Determines whether UTF-8 / Unicode output is expected from `WT_SESSION` or
  `LC_ALL`, `LC_CTYPE`, and `LANG` environment variables. }
function DetectUnicode(Lookup: TEnvLookup): Boolean;

{ ---- Operating system queries --------------------------------------------- }

{ Returns `True` when `Stream` refers to an interactive console or TTY. }
function IsTerminal(Stream: TTermStream): Boolean;

{ Queries the current terminal dimensions in character cells for `Stream`.
  Returns `False` and sets `Width` and `Height` to `0` when unavailable. }
function QueryTerminalSize(Stream: TTermStream; out Width, Height: Integer): Boolean;

{ Enables ANSI virtual terminal processing (or input on `tsStdIn`) on Windows
  consoles. Returns `True` unconditionally on non-Windows platforms. }
function EnableVirtualTerminal(Stream: TTermStream): Boolean;

{ Switches Windows console input/output and RTL `Output`/`StdErr` text files to
  UTF-8 (`CP_UTF8`). The console code pages from before the first call are set again
  when the program ends (`RestoreConsoleCodePages`). No-op on non-Windows platforms. }
procedure EnableUtf8Output;

{ Sets the Windows console input/output code pages back to those before the first
  `EnableUtf8Output`, so the console the program ran in keeps its own. Runs when the
  unit is finalized; later calls do nothing until `EnableUtf8Output` runs again. }
procedure RestoreConsoleCodePages;

{ Detects all terminal capabilities for `Stream`. On Windows consoles, also
  enables virtual terminal processing. Uses `SystemEnvLookup` when `Lookup` is `nil`,
  and falls back to `COLUMNS`, `LINES`, `DefaultTermWidth`, and `DefaultTermHeight`
  when the size cannot be queried.

  ```pascal
  EnableUtf8Output;
  Caps := DetectCapabilities(tsStdOut);
  if Caps.ColorProfile >= cpAnsi256 then
    WriteLn('Rich color supported');
  ``` }
function DetectCapabilities(Stream: TTermStream; Lookup: TEnvLookup = nil): TTermCapabilities;

{ Returns the stable lowercase name of `Profile`: `'none'`, `'ansi16'`, `'ansi256'`,
  `'truecolor'`, or `'unknown'`. }
function ColorProfileName(Profile: TColorProfile): string;

implementation

uses
  SysUtils
  {$IFDEF WINDOWS}, Windows{$ELSE}, BaseUnix, termio{$ENDIF};

{$IFDEF WINDOWS}
const
  ENABLE_VIRTUAL_TERMINAL_PROCESSING = $0004;
  ENABLE_VIRTUAL_TERMINAL_INPUT = $0200;
{$ENDIF}

function SystemEnvLookup(const Name: string): string;
begin
  Result := SysUtils.GetEnvironmentVariable(Name);
end;

function IsTruthy(const Value: string): Boolean;
var
  V: string;
begin
  V := LowerCase(Trim(Value));
  Result := (V <> '') and (V <> '0') and (V <> 'false');
end;

function DetectColorProfile(IsTty, VtAvailable: Boolean;
  Lookup: TEnvLookup): TColorProfile;
var
  Force, Term, ColorTerm, Prog: string;
  Forced: Boolean;
begin
  // https://no-color.org: a non-empty NO_COLOR always wins.
  if Lookup('NO_COLOR') <> '' then
    Exit(cpNone);

  Force := LowerCase(Trim(Lookup('FORCE_COLOR')));
  if (Force = '0') or (Force = 'false') then
    Exit(cpNone);

  Forced := (Force <> '') or IsTruthy(Lookup('CLICOLOR_FORCE'));
  if not Forced then
  begin
    if not IsTty then
      Exit(cpNone);
    if Trim(Lookup('CLICOLOR')) = '0' then
      Exit(cpNone);
  end;

  Term := LowerCase(Trim(Lookup('TERM')));
  if (Term = 'dumb') and (not Forced) then
    Exit(cpNone);

  // FORCE_COLOR=1|2|3 selects the level explicitly (same convention as Node).
  if Force = '1' then Exit(cpAnsi16);
  if Force = '2' then Exit(cpAnsi256);
  if Force = '3' then Exit(cpTrueColor);

  ColorTerm := LowerCase(Trim(Lookup('COLORTERM')));
  Prog := LowerCase(Trim(Lookup('TERM_PROGRAM')));

  if (ColorTerm = 'truecolor') or (ColorTerm = '24bit') then
    Exit(cpTrueColor);
  if Lookup('WT_SESSION') <> '' then
    Exit(cpTrueColor);
  if (Prog = 'vscode') or (Prog = 'iterm.app') or (Prog = 'wezterm') or
     (Prog = 'hyper') then
    Exit(cpTrueColor);
  if (Pos('truecolor', Term) > 0) or (Pos('24bit', Term) > 0) then
    Exit(cpTrueColor);
  if Pos('256color', Term) > 0 then
    Exit(cpAnsi256);
  if VtAvailable then
    Exit(cpTrueColor);   // Windows 10+ consoles with ANSI processing
  Result := cpAnsi16;
end;

function DetectHyperlinks(IsTty: Boolean; Profile: TColorProfile;
  Lookup: TEnvLookup): Boolean;
var
  Force, Prog: string;
begin
  Force := LowerCase(Trim(Lookup('FORCE_HYPERLINK')));
  if Force <> '' then
    Exit(IsTruthy(Force));
  if (not IsTty) or (Profile = cpNone) then
    Exit(False);
  Prog := LowerCase(Trim(Lookup('TERM_PROGRAM')));
  if Lookup('WT_SESSION') <> '' then
    Exit(True);
  if (Prog = 'vscode') or (Prog = 'iterm.app') or (Prog = 'wezterm') or
     (Prog = 'hyper') then
    Exit(True);
  Result := StrToIntDef(Trim(Lookup('VTE_VERSION')), 0) >= 5000;
end;

function DetectUnicode(Lookup: TEnvLookup): Boolean;
var
  Names: array[0..2] of string = ('LC_ALL', 'LC_CTYPE', 'LANG');
  I: Integer;
  V: string;
begin
  if Lookup('WT_SESSION') <> '' then
    Exit(True);
  for I := Low(Names) to High(Names) do
  begin
    V := LowerCase(Lookup(Names[I]));
    if V <> '' then
      Exit((Pos('utf-8', V) > 0) or (Pos('utf8', V) > 0));
  end;
  Result := False;
end;

{$IFDEF WINDOWS}
function StreamHandle(Stream: TTermStream): THandle;
begin
  case Stream of
    tsStdIn:  Result := GetStdHandle(STD_INPUT_HANDLE);
    tsStdOut: Result := GetStdHandle(STD_OUTPUT_HANDLE);
  else
    Result := GetStdHandle(STD_ERROR_HANDLE);
  end;
end;

function IsTerminal(Stream: TTermStream): Boolean;
var
  H: THandle;
  Mode: DWORD;
begin
  H := StreamHandle(Stream);
  Result := (H <> INVALID_HANDLE_VALUE) and (H <> 0) and GetConsoleMode(H, Mode);
end;

function QueryTerminalSize(Stream: TTermStream; out Width, Height: Integer): Boolean;
var
  Info: TConsoleScreenBufferInfo;
begin
  Width := 0;
  Height := 0;
  Result := GetConsoleScreenBufferInfo(StreamHandle(Stream), Info);
  if Result then
  begin
    Width := Info.srWindow.Right - Info.srWindow.Left + 1;
    Height := Info.srWindow.Bottom - Info.srWindow.Top + 1;
    Result := (Width > 0) and (Height > 0);
  end;
end;

function EnableVirtualTerminal(Stream: TTermStream): Boolean;
var
  H: THandle;
  Mode, Flag: DWORD;
begin
  Result := False;
  H := StreamHandle(Stream);
  if (H = INVALID_HANDLE_VALUE) or (H = 0) or (not GetConsoleMode(H, Mode)) then
    Exit;
  if Stream = tsStdIn then
    Flag := ENABLE_VIRTUAL_TERMINAL_INPUT
  else
    Flag := ENABLE_VIRTUAL_TERMINAL_PROCESSING;
  Result := SetConsoleMode(H, Mode or Flag);
end;

var
  GCodePagesSaved: Boolean;
  GSavedOutputCodePage, GSavedInputCodePage: UINT;

procedure EnableUtf8Output;
begin
  if not GCodePagesSaved then
  begin
    // 0 when the program has no console
    GSavedOutputCodePage := GetConsoleOutputCP;
    GSavedInputCodePage := GetConsoleCP;
    GCodePagesSaved := True;
  end;
  SetConsoleOutputCP(CP_UTF8);
  SetConsoleCP(CP_UTF8);
  SetMultiByteConversionCodePage(CP_UTF8);
  DefaultSystemCodePage := CP_UTF8;
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(StdErr, CP_UTF8);
end;

procedure RestoreConsoleCodePages;
begin
  if not GCodePagesSaved then
    Exit;
  GCodePagesSaved := False;
  // What is written so far is shown in UTF-8
  {$PUSH}{$I-}
  Flush(Output);
  Flush(StdErr);
  {$POP}
  InOutRes := 0;
  if GSavedOutputCodePage <> 0 then
    SetConsoleOutputCP(GSavedOutputCodePage);
  if GSavedInputCodePage <> 0 then
    SetConsoleCP(GSavedInputCodePage);
end;
{$ELSE}
function StreamHandle(Stream: TTermStream): LongInt;
begin
  Result := Ord(Stream);   // 0 = stdin, 1 = stdout, 2 = stderr
end;

function IsTerminal(Stream: TTermStream): Boolean;
begin
  Result := isatty(StreamHandle(Stream)) = 1;
end;

function QueryTerminalSize(Stream: TTermStream; out Width, Height: Integer): Boolean;
var
  WS: winsize;
begin
  Width := 0;
  Height := 0;
  FillChar(WS, SizeOf(WS), 0);
  Result := (fpioctl(StreamHandle(Stream), TIOCGWINSZ, @WS) = 0) and
            (WS.ws_col > 0) and (WS.ws_row > 0);
  if Result then
  begin
    Width := WS.ws_col;
    Height := WS.ws_row;
  end;
end;

function EnableVirtualTerminal(Stream: TTermStream): Boolean;
begin
  Result := True;
end;

procedure EnableUtf8Output;
begin
end;

procedure RestoreConsoleCodePages;
begin
end;
{$ENDIF}

function DetectCapabilities(Stream: TTermStream; Lookup: TEnvLookup): TTermCapabilities;
var
  W, H: Integer;
  Vt: Boolean;
begin
  if not Assigned(Lookup) then
    Lookup := @SystemEnvLookup;

  Result.Stream := Stream;
  Result.IsTerminal := IsTerminal(Stream);

  Vt := False;
  {$IFDEF WINDOWS}
  if Result.IsTerminal then
    Vt := EnableVirtualTerminal(Stream);
  {$ENDIF}

  Result.ColorProfile := DetectColorProfile(Result.IsTerminal, Vt, Lookup);
  {$IFDEF WINDOWS}
  // A console that refuses ANSI processing cannot render escape codes.
  if Result.IsTerminal and (not Vt) then
    Result.ColorProfile := cpNone;
  {$ENDIF}

  Result.Hyperlinks := DetectHyperlinks(Result.IsTerminal, Result.ColorProfile, Lookup);

  {$IFDEF WINDOWS}
  Result.Unicode := True;
  {$ELSE}
  Result.Unicode := DetectUnicode(Lookup);
  {$ENDIF}

  if not (Result.IsTerminal and QueryTerminalSize(Stream, W, H)) then
  begin
    W := StrToIntDef(Trim(Lookup('COLUMNS')), 0);
    H := StrToIntDef(Trim(Lookup('LINES')), 0);
    if W <= 0 then W := DefaultTermWidth;
    if H <= 0 then H := DefaultTermHeight;
  end;
  Result.Width := W;
  Result.Height := H;
end;

function ColorProfileName(Profile: TColorProfile): string;
begin
  case Profile of
    cpNone:      Result := 'none';
    cpAnsi16:    Result := 'ansi16';
    cpAnsi256:   Result := 'ansi256';
    cpTrueColor: Result := 'truecolor';
  else
    Result := 'unknown';
  end;
end;

finalization
  RestoreConsoleCodePages;

end.
