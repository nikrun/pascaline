{
  Pascaline.Console.Progress - progress bar renderable and live controller.

  Separates the pure IRenderable bar (IProgressBar, testable without a TTY)
  from the live-updating TProgress controller backed by TConsole. Automatically
  adapts width to the terminal and falls back from Unicode blocks to ASCII.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Console.Progress;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Render, Pascaline.Style.Theme, Pascaline.Console;

type
  IProgressBar = interface(IRenderable)
    procedure SetValue(Value: Int64);
    procedure SetTotal(TotalValue: Int64);
    procedure SetLabel(const Caption: string);
    procedure SetBarWidth(Columns: Integer);
    procedure SetShowPercent(Visible: Boolean);
    procedure SetTheme(const AppTheme: TTheme);
    function GetValue: Int64;
    function GetTotal: Int64;
  end;

  TProgress = class
  private
    FConsole: TConsole;
    FBar: IProgressBar;
    FStarted: Boolean;
  public
    constructor Create(ConsoleOut: TConsole; TotalValue: Int64;
      const Caption: string = '');

    procedure Start;
    procedure Update(CurrentValue: Int64; const NewCaption: string = '');
    procedure Advance(Delta: Int64 = 1; const NewCaption: string = '');
    procedure Complete(const FinalMessage: string = '');
    procedure Fail(const FinalMessage: string = '');

    property Bar: IProgressBar read FBar;
  end;

function NewProgressBar(TotalValue: Int64;
  const Caption: string = ''): IProgressBar;

implementation

uses
  SysUtils, Pascaline.Text, Pascaline.Core.Style, Pascaline.Core.Segment;

const
  BlockFilledUtf8 = #$E2#$96#$88;
  BlockEmptyUtf8 = #$E2#$96#$91;
  DefaultBarWidth = 28;
  MinBarWidth = 6;

function RepeatText(const Piece: string; Count: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Count do
    Result := Result + Piece;
end;

function ClampInt64(Value, MinVal, MaxVal: Int64): Int64;
begin
  if Value < MinVal then
    Result := MinVal
  else if Value > MaxVal then
    Result := MaxVal
  else
    Result := Value;
end;

type
  TProgressBar = class(TInterfacedObject, IProgressBar)
  private
    FValue: Int64;
    FTotal: Int64;
    FCaption: string;
    FBarWidth: Integer;
    FShowPercent: Boolean;
    FTheme: TTheme;
    function RatioPercent: Integer;
  public
    constructor Create(TotalValue: Int64; const Caption: string);
    procedure SetValue(Value: Int64);
    procedure SetTotal(TotalValue: Int64);
    procedure SetLabel(const Caption: string);
    procedure SetBarWidth(Columns: Integer);
    procedure SetShowPercent(Visible: Boolean);
    procedure SetTheme(const AppTheme: TTheme);
    function GetValue: Int64;
    function GetTotal: Int64;
    function Measure(MaxWidth: Integer): TMeasurement;
    function Render(const Options: TRenderOptions): TSegmentLines;
  end;

{ TProgressBar }

constructor TProgressBar.Create(TotalValue: Int64; const Caption: string);
begin
  inherited Create;
  FValue := 0;
  if TotalValue < 0 then
    TotalValue := 0;
  FTotal := TotalValue;
  FCaption := Caption;
  FBarWidth := DefaultBarWidth;
  FShowPercent := True;
  FTheme := DefaultTheme;
end;

procedure TProgressBar.SetValue(Value: Int64);
begin
  if Value < 0 then
    Value := 0;
  FValue := Value;
end;

procedure TProgressBar.SetTotal(TotalValue: Int64);
begin
  if TotalValue < 0 then
    TotalValue := 0;
  FTotal := TotalValue;
end;

procedure TProgressBar.SetLabel(const Caption: string);
begin
  FCaption := Caption;
end;

procedure TProgressBar.SetBarWidth(Columns: Integer);
begin
  if Columns < MinBarWidth then
    Columns := MinBarWidth;
  FBarWidth := Columns;
end;

procedure TProgressBar.SetShowPercent(Visible: Boolean);
begin
  FShowPercent := Visible;
end;

procedure TProgressBar.SetTheme(const AppTheme: TTheme);
begin
  FTheme := AppTheme;
end;

function TProgressBar.GetValue: Int64;
begin
  Result := FValue;
end;

function TProgressBar.GetTotal: Int64;
begin
  Result := FTotal;
end;

function TProgressBar.RatioPercent: Integer;
var
  Clamped: Int64;
begin
  if FTotal <= 0 then
    Exit(0);
  Clamped := ClampInt64(FValue, 0, FTotal);
  Result := Integer((Clamped * 100) div FTotal);
end;

function TProgressBar.Measure(MaxWidth: Integer): TMeasurement;
var
  MinW, MaxW, Extra: Integer;
begin
  Extra := FBarWidth;
  if FShowPercent then
    Inc(Extra, 5); // " 100%"
  if FCaption <> '' then
    Inc(Extra, TextWidth(FCaption) + 1);
  MinW := MinBarWidth;
  if MinW > MaxWidth then
    MinW := MaxWidth;
  MaxW := Extra;
  if MaxW > MaxWidth then
    MaxW := MaxWidth;
  Result := MakeMeasurement(MinW, MaxW);
end;

function TProgressBar.Render(const Options: TRenderOptions): TSegmentLines;
var
  PctText, CaptionText, FillCharStr, EmptyCharStr: string;
  Budget, BarCells, FilledCells, EmptyCells: Integer;
  Line: TSegmentLine;
  UseBrackets: Boolean;
begin
  Result := nil;
  UseBrackets := not Options.Unicode;
  if FShowPercent then
    PctText := Format(' %3d%%', [RatioPercent])
  else
    PctText := '';

  Budget := Options.Width - TextWidth(PctText);
  if UseBrackets then
    Dec(Budget, 2);

  CaptionText := FCaption;
  if CaptionText <> '' then
  begin
    if Budget > MinBarWidth + 4 then
    begin
      if TextWidth(CaptionText) + 1 > Budget - MinBarWidth then
        CaptionText := TruncateText(CaptionText, Budget - MinBarWidth - 1);
      Dec(Budget, TextWidth(CaptionText) + 1);
    end
    else
      CaptionText := '';
  end;

  BarCells := FBarWidth;
  if BarCells > Budget then
    BarCells := Budget;
  if BarCells < 1 then
    BarCells := 1;

  if FTotal > 0 then
    FilledCells := Integer((ClampInt64(FValue, 0, FTotal) * BarCells) div FTotal)
  else
    FilledCells := 0;
  EmptyCells := BarCells - FilledCells;

  if Options.Unicode then
  begin
    FillCharStr := BlockFilledUtf8;
    EmptyCharStr := BlockEmptyUtf8;
  end
  else
  begin
    FillCharStr := '#';
    EmptyCharStr := '-';
  end;

  Line := nil;
  if CaptionText <> '' then
    AddSegment(Line, MakeSegment(CaptionText + ' ', PlainStyle));
  if UseBrackets then
    AddSegment(Line, MakeSegment('[', ThemeStyle(FTheme, trMuted)));
  if FilledCells > 0 then
    AddSegment(Line, MakeSegment(RepeatText(FillCharStr, FilledCells),
      ThemeStyle(FTheme, trPrimary)));
  if EmptyCells > 0 then
    AddSegment(Line, MakeSegment(RepeatText(EmptyCharStr, EmptyCells),
      ThemeStyle(FTheme, trMuted)));
  if UseBrackets then
    AddSegment(Line, MakeSegment(']', ThemeStyle(FTheme, trMuted)));
  if PctText <> '' then
    AddSegment(Line, MakeSegment(PctText, ThemeStyle(FTheme, trAccent)));

  SetLength(Result, 1);
  Result[0] := Line;
end;

function NewProgressBar(TotalValue: Int64;
  const Caption: string): IProgressBar;
begin
  Result := TProgressBar.Create(TotalValue, Caption);
end;

{ TProgress }

constructor TProgress.Create(ConsoleOut: TConsole; TotalValue: Int64;
  const Caption: string);
begin
  inherited Create;
  FConsole := ConsoleOut;
  FBar := NewProgressBar(TotalValue, Caption);
  FBar.SetTheme(ConsoleOut.Theme);
end;

procedure TProgress.Start;
begin
  FStarted := True;
  FConsole.BeginLive;
  FConsole.UpdateLive(FBar, True);
end;

procedure TProgress.Update(CurrentValue: Int64; const NewCaption: string);
var
  AtEnd: Boolean;
begin
  FBar.SetValue(CurrentValue);
  if NewCaption <> '' then
    FBar.SetLabel(NewCaption);
  AtEnd := (FBar.GetTotal > 0) and (CurrentValue >= FBar.GetTotal);
  if not FStarted then
  begin
    FStarted := True;
    FConsole.BeginLive;
  end;
  if not FConsole.ShouldUpdateLive(AtEnd) then
    Exit;
  FConsole.UpdateLive(FBar, AtEnd);
end;

procedure TProgress.Advance(Delta: Int64; const NewCaption: string);
begin
  Update(FBar.GetValue + Delta, NewCaption);
end;

procedure TProgress.Complete(const FinalMessage: string);
var
  Msg: string;
begin
  FBar.SetValue(FBar.GetTotal);
  FStarted := False;
  Msg := FinalMessage;
  if Msg = '' then
    Msg := 'Done';
  FConsole.EndLiveStatus(True, Msg);
end;

procedure TProgress.Fail(const FinalMessage: string);
var
  Msg: string;
begin
  FStarted := False;
  Msg := FinalMessage;
  if Msg = '' then
    Msg := 'Failed';
  FConsole.EndLiveStatus(False, Msg);
end;

end.
