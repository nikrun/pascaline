{
  Pascaline.Console - scrollback console writer and inline live-region manager.

  Wraps terminal capability detection, rendering options, a semantic theme,
  and an injectable output sink so command-line tools and scripts can emit
  styled renderables and update inline regions (spinners, progress bars)
  cleanly in interactive terminals while degrading to plain log lines in
  pipes and CI logs.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Console;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Pascaline.Term, Pascaline.Core.Style, Pascaline.Core.Render,
  Pascaline.Style.Theme;

const
  DefaultLiveIntervalMs = 60;

type
  TConsoleClock = function: QWord;

  IConsoleSink = interface
    procedure WriteRaw(const Value: string);
    procedure WriteErrRaw(const Value: string);
    procedure FlushOut;
  end;

  { Collects output in strings and counts flushes; for tests. }
  TConsoleBufferSink = class(TInterfacedObject, IConsoleSink)
  private
    FOutput: string;
    FErrors: string;
    FFlushCount: Integer;
  public
    procedure WriteRaw(const Value: string);
    procedure WriteErrRaw(const Value: string);
    procedure FlushOut;
    procedure Clear;
    property Output: string read FOutput;
    property Errors: string read FErrors;
    property FlushCount: Integer read FFlushCount;
  end;

  { Writes to process stdout and stderr and flushes stdout on demand. }
  TStdConsoleSink = class(TInterfacedObject, IConsoleSink)
  public
    procedure WriteRaw(const Value: string);
    procedure WriteErrRaw(const Value: string);
    procedure FlushOut;
  end;

  TConsole = class
  private
    FCapabilities: TTermCapabilities;
    FOptions: TRenderOptions;
    FTheme: TTheme;
    FSink: IConsoleSink;
    FLiveActive: Boolean;
    FLiveLines: Integer;
    FCursorHidden: Boolean;
    FLastLiveFrame: string;
    FMinUpdateIntervalMs: QWord;
    FClock: TConsoleClock;
    FLastUpdateMs: QWord;
    FHasLastUpdate: Boolean;
    procedure ClearLiveRegion;
    procedure RestoreCursor;
  public
    constructor Create(const Caps: TTermCapabilities; const AppTheme: TTheme;
      const OutputSink: IConsoleSink);
    destructor Destroy; override;

    procedure Write(const Value: string);
    procedure WriteLine(const Value: string = '');
    procedure WriteStyled(const Value: string; TargetRole: TThemeRole);
    procedure WriteLineStyled(const Value: string; TargetRole: TThemeRole);
    procedure WriteError(const Value: string);
    procedure Render(const Item: IRenderable);

    procedure BeginLive;
    function ShouldUpdateLive(Force: Boolean = False): Boolean;
    procedure UpdateLive(const Item: IRenderable; Force: Boolean = False);
    procedure EndLive(const FinalText: string = '');
    procedure EndLiveRenderable(const Item: IRenderable);
    procedure EndLiveStatus(Success: Boolean; const Caption: string);

    property Capabilities: TTermCapabilities read FCapabilities;
    property Options: TRenderOptions read FOptions write FOptions;
    property Theme: TTheme read FTheme write FTheme;
    property Sink: IConsoleSink read FSink;
    property LiveActive: Boolean read FLiveActive;
    property MinUpdateIntervalMs: QWord read FMinUpdateIntervalMs write FMinUpdateIntervalMs;
    property Clock: TConsoleClock read FClock write FClock;
  end;

function SystemConsoleClock: QWord;
function NewConsole: TConsole; overload;
function NewConsole(const AppTheme: TTheme): TConsole; overload;
function NewBufferedConsole(IsTty, Unicode: Boolean; Columns: Integer;
  Profile: TColorProfile; out BufferSink: TConsoleBufferSink): TConsole;

implementation

uses
  Pascaline.Core.Segment;

const
  AnsiHideCursor = #27'[?25l';
  AnsiShowCursor = #27'[?25h';
  AnsiClearBelow = #27'[J';
  AnsiClearLineTail = #27'[K';
  CheckMarkUtf8 = #$E2#$9C#$93;
  CrossMarkUtf8 = #$E2#$9C#$97;

function SystemConsoleClock: QWord;
begin
  Result := SysUtils.GetTickCount64;
end;

function AppendClearTailPerLine(const Value: string): string;
var
  I, StartIdx: Integer;
  Ch: Char;
begin
  if Value = '' then
    Exit('');
  Result := '';
  StartIdx := 1;
  I := 1;
  while I <= Length(Value) do
  begin
    Ch := Value[I];
    if (Ch = #13) or (Ch = #10) then
    begin
      Result := Result + Copy(Value, StartIdx, I - StartIdx) + AnsiClearLineTail;
      if (Ch = #13) and (I < Length(Value)) and (Value[I + 1] = #10) then
      begin
        Result := Result + #13#10;
        Inc(I, 2);
      end
      else
      begin
        Result := Result + Ch;
        Inc(I);
      end;
      StartIdx := I;
    end
    else
      Inc(I);
  end;
  Result := Result + Copy(Value, StartIdx, Length(Value) - StartIdx + 1) + AnsiClearLineTail;
end;

function CountLines(const Value: string): Integer;
var
  I: Integer;
begin
  if Value = '' then
    Exit(0);
  Result := 1;
  for I := 1 to Length(Value) do
    if Value[I] = #10 then
      Inc(Result);
end;

{ TConsoleBufferSink }

procedure TConsoleBufferSink.WriteRaw(const Value: string);
begin
  FOutput := FOutput + Value;
end;

procedure TConsoleBufferSink.WriteErrRaw(const Value: string);
begin
  FErrors := FErrors + Value;
end;

procedure TConsoleBufferSink.FlushOut;
begin
  Inc(FFlushCount);
end;

procedure TConsoleBufferSink.Clear;
begin
  FOutput := '';
  FErrors := '';
  FFlushCount := 0;
end;

{ TStdConsoleSink }

procedure TStdConsoleSink.WriteRaw(const Value: string);
begin
  System.Write(Value);
end;

procedure TStdConsoleSink.WriteErrRaw(const Value: string);
begin
  System.Write(ErrOutput, Value);
end;

procedure TStdConsoleSink.FlushOut;
begin
  Flush(Output);
end;

{ TConsole }

constructor TConsole.Create(const Caps: TTermCapabilities; const AppTheme: TTheme;
  const OutputSink: IConsoleSink);
begin
  inherited Create;
  FCapabilities := Caps;
  FOptions := RenderOptionsFor(Caps);
  FTheme := AppTheme;
  FMinUpdateIntervalMs := DefaultLiveIntervalMs;
  FClock := @SystemConsoleClock;
  if OutputSink <> nil then
    FSink := OutputSink
  else
    FSink := TStdConsoleSink.Create;
end;

destructor TConsole.Destroy;
begin
  if FCursorHidden then
    RestoreCursor;
  inherited Destroy;
end;

procedure TConsole.ClearLiveRegion;
begin
  if not FCapabilities.IsTerminal then
    Exit;
  if FLiveLines > 1 then
    FSink.WriteRaw(#13 + #27'[' + IntToStr(FLiveLines - 1) + 'A' + AnsiClearBelow)
  else if FLiveLines = 1 then
    FSink.WriteRaw(#13 + AnsiClearBelow);
  FLiveLines := 0;
end;

procedure TConsole.RestoreCursor;
begin
  if FCursorHidden then
  begin
    FCursorHidden := False;
    if FCapabilities.IsTerminal then
      FSink.WriteRaw(AnsiShowCursor);
  end;
end;

procedure TConsole.Write(const Value: string);
begin
  FSink.WriteRaw(Value);
end;

procedure TConsole.WriteLine(const Value: string);
begin
  FSink.WriteRaw(Value + LineEnding);
  FSink.FlushOut;
end;

procedure TConsole.WriteStyled(const Value: string; TargetRole: TThemeRole);
var
  Line: TSegmentLine;
begin
  SetLength(Line, 1);
  Line[0] := MakeSegment(Value, ThemeStyle(FTheme, TargetRole));
  FSink.WriteRaw(RenderSegmentLine(Line, FOptions.Profile, FOptions.Hyperlinks));
end;

procedure TConsole.WriteLineStyled(const Value: string; TargetRole: TThemeRole);
begin
  WriteStyled(Value, TargetRole);
  FSink.WriteRaw(LineEnding);
  FSink.FlushOut;
end;

procedure TConsole.WriteError(const Value: string);
var
  Line: TSegmentLine;
begin
  SetLength(Line, 1);
  Line[0] := MakeSegment(Value, ThemeStyle(FTheme, trError));
  FSink.WriteErrRaw(RenderSegmentLine(Line, FOptions.Profile, FOptions.Hyperlinks) + LineEnding);
end;

procedure TConsole.Render(const Item: IRenderable);
var
  Rendered: string;
begin
  if Item = nil then
    Exit;
  Rendered := RenderToString(Item, FOptions);
  if Rendered <> '' then
    FSink.WriteRaw(Rendered + LineEnding)
  else
    FSink.WriteRaw(LineEnding);
  FSink.FlushOut;
end;

procedure TConsole.BeginLive;
begin
  if FLiveActive then
    Exit;
  FLiveActive := True;
  FLiveLines := 0;
  FLastLiveFrame := '';
  FLastUpdateMs := 0;
  FHasLastUpdate := False;
  if FCapabilities.IsTerminal then
  begin
    FSink.WriteRaw(AnsiHideCursor);
    FCursorHidden := True;
    FSink.FlushOut;
  end;
end;

function TConsole.ShouldUpdateLive(Force: Boolean): Boolean;
var
  NowMs: QWord;
begin
  if not FCapabilities.IsTerminal then
    Exit(False);
  if Force or (not FHasLastUpdate) or (FMinUpdateIntervalMs = 0) or (not Assigned(FClock)) then
    Exit(True);
  NowMs := FClock();
  Result := (NowMs < FLastUpdateMs) or ((NowMs - FLastUpdateMs) >= FMinUpdateIntervalMs);
end;

procedure TConsole.UpdateLive(const Item: IRenderable; Force: Boolean);
var
  Rendered, Prefix, Frame, Tail: string;
  NewLines: Integer;
begin
  if not FLiveActive then
    BeginLive;
  if (not FCapabilities.IsTerminal) or (Item = nil) then
    Exit;
  if not ShouldUpdateLive(Force) then
    Exit;

  Rendered := RenderToString(Item, FOptions);
  if Rendered = '' then
  begin
    ClearLiveRegion;
    FLastLiveFrame := '';
    if Assigned(FClock) then
      FLastUpdateMs := FClock();
    FHasLastUpdate := True;
    FSink.FlushOut;
    Exit;
  end;

  if (not Force) and (FLiveLines > 0) and (Rendered = FLastLiveFrame) then
    Exit;

  NewLines := CountLines(Rendered);
  if FLiveLines > 1 then
    Prefix := #13 + #27'[' + IntToStr(FLiveLines - 1) + 'A'
  else if FLiveLines = 1 then
    Prefix := #13
  else
    Prefix := '';

  if NewLines < FLiveLines then
    Tail := AnsiClearBelow
  else
    Tail := '';

  Frame := Prefix + AppendClearTailPerLine(Rendered) + Tail;
  FSink.WriteRaw(Frame);
  FLiveLines := NewLines;
  FLastLiveFrame := Rendered;
  if Assigned(FClock) then
    FLastUpdateMs := FClock();
  FHasLastUpdate := True;
  FSink.FlushOut;
end;

procedure TConsole.EndLive(const FinalText: string);
var
  Prefix, OutChunk: string;
begin
  if FLiveActive then
  begin
    OutChunk := '';
    if FCapabilities.IsTerminal then
    begin
      if FLiveLines > 1 then
        Prefix := #13 + #27'[' + IntToStr(FLiveLines - 1) + 'A'
      else if FLiveLines = 1 then
        Prefix := #13
      else
        Prefix := '';

      if FinalText <> '' then
        OutChunk := Prefix + AppendClearTailPerLine(FinalText) + AnsiClearBelow + LineEnding
      else if Prefix <> '' then
        OutChunk := Prefix + AnsiClearBelow;

      if FCursorHidden then
      begin
        OutChunk := OutChunk + AnsiShowCursor;
        FCursorHidden := False;
      end;
    end
    else if FinalText <> '' then
      OutChunk := FinalText + LineEnding;

    FLiveLines := 0;
    FLastLiveFrame := '';
    FLastUpdateMs := 0;
    FHasLastUpdate := False;
    FLiveActive := False;
    if OutChunk <> '' then
      FSink.WriteRaw(OutChunk);
  end
  else if FinalText <> '' then
    FSink.WriteRaw(FinalText + LineEnding);
  FSink.FlushOut;
end;

procedure TConsole.EndLiveRenderable(const Item: IRenderable);
var
  Rendered: string;
begin
  if Item <> nil then
    Rendered := RenderToString(Item, FOptions)
  else
    Rendered := '';
  EndLive(Rendered);
end;

procedure TConsole.EndLiveStatus(Success: Boolean; const Caption: string);
var
  Mark: string;
  MarkRole: TThemeRole;
  Line: TSegmentLine;
begin
  if Success then
  begin
    if FOptions.Unicode then
      Mark := CheckMarkUtf8
    else
      Mark := '[OK]';
    MarkRole := trSuccess;
  end
  else
  begin
    if FOptions.Unicode then
      Mark := CrossMarkUtf8
    else
      Mark := '[FAIL]';
    MarkRole := trError;
  end;

  Line := nil;
  AddSegment(Line, MakeSegment(Mark + ' ', ThemeStyle(FTheme, MarkRole)));
  AddSegment(Line, MakeSegment(Caption, PlainStyle));
  EndLive(RenderSegmentLine(Line, FOptions.Profile, FOptions.Hyperlinks));
end;

function NewConsole: TConsole;
begin
  Result := NewConsole(DefaultTheme);
end;

function NewConsole(const AppTheme: TTheme): TConsole;
begin
  EnableUtf8Output;
  Result := TConsole.Create(DetectCapabilities(tsStdOut), AppTheme, nil);
end;

function NewBufferedConsole(IsTty, Unicode: Boolean; Columns: Integer;
  Profile: TColorProfile; out BufferSink: TConsoleBufferSink): TConsole;
var
  Caps: TTermCapabilities;
begin
  Caps.Stream := tsStdOut;
  Caps.IsTerminal := IsTty;
  Caps.ColorProfile := Profile;
  Caps.Width := Columns;
  Caps.Height := DefaultTermHeight;
  Caps.Hyperlinks := False;
  Caps.Unicode := Unicode;
  BufferSink := TConsoleBufferSink.Create;
  Result := TConsole.Create(Caps, DefaultTheme, BufferSink);
  Result.MinUpdateIntervalMs := 0;
end;

end.
