{
  Pascaline.Core.Segment - styled text fragments and their rendering to escape codes.

  A segment is a piece of text with one style and an optional hyperlink. A line
  is a list of segments. Everything above this layer (tables, Markdown, help
  pages) produces lines of segments, so there is exactly one place that turns
  styled text into escape sequences.

  Segment text is plain text without escape sequences.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Core.Segment;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Term, Pascaline.Core.Style;

type
  TSegment = record
    Text: string;
    Style: TStyle;
    Link: string;
  end;

  TSegmentLine = array of TSegment;
  TSegmentLines = array of TSegmentLine;

function MakeSegment(const Value: string; const Style: TStyle;
  const Link: string = ''): TSegment;

{ Number of terminal cells of the whole line. }
function SegmentLineWidth(const Line: TSegmentLine): Integer;

{ Appends a segment to a line. }
procedure AddSegment(var Line: TSegmentLine; const Segment: TSegment);

{ Appends plain spaces so that the line is at least Width cells wide. }
procedure PadSegmentLine(var Line: TSegmentLine; Width: Integer);

{ Renders one line. Neighbouring segments with the same style share one escape
  sequence. Styling is dropped for cpNone, links are dropped unless Hyperlinks
  is set. Control characters in link targets are removed. }
function RenderSegmentLine(const Line: TSegmentLine; Profile: TColorProfile;
  Hyperlinks: Boolean): string;

{ Renders lines separated by LineEnding. }
function RenderSegmentLines(const Lines: TSegmentLines; Profile: TColorProfile;
  Hyperlinks: Boolean): string;

implementation

uses
  Pascaline.Text;

function MakeSegment(const Value: string; const Style: TStyle; const Link: string): TSegment;
begin
  Result.Text := Value;
  Result.Style := Style;
  Result.Link := Link;
end;

function SegmentLineWidth(const Line: TSegmentLine): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Line) do
    Inc(Result, TextWidth(Line[I].Text));
end;

procedure AddSegment(var Line: TSegmentLine; const Segment: TSegment);
begin
  SetLength(Line, Length(Line) + 1);
  Line[High(Line)] := Segment;
end;

procedure PadSegmentLine(var Line: TSegmentLine; Width: Integer);
var
  Missing: Integer;
begin
  Missing := Width - SegmentLineWidth(Line);
  if Missing > 0 then
    AddSegment(Line, MakeSegment(StringOfChar(' ', Missing), PlainStyle));
end;

function SafeLinkTarget(const Target: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(Target) do
    if (Ord(Target[I]) >= $20) and (Ord(Target[I]) <> $7F) then
      Result := Result + Target[I];
end;

function RenderSegmentLine(const Line: TSegmentLine; Profile: TColorProfile;
  Hyperlinks: Boolean): string;
var
  I: Integer;
  Codes, ActiveCodes, Link, ActiveLink: string;
begin
  Result := '';
  ActiveCodes := '';
  ActiveLink := '';
  for I := 0 to High(Line) do
  begin
    if Line[I].Text = '' then
      Continue;

    Codes := StyleToAnsi(Line[I].Style, Profile);
    if Codes <> ActiveCodes then
    begin
      if ActiveCodes <> '' then
        Result := Result + AnsiReset;
      Result := Result + Codes;
      ActiveCodes := Codes;
    end;

    if Hyperlinks and (Profile <> cpNone) then
      Link := SafeLinkTarget(Line[I].Link)
    else
      Link := '';
    if Link <> ActiveLink then
    begin
      if ActiveLink <> '' then
        Result := Result + #27']8;;'#27'\';
      if Link <> '' then
        Result := Result + #27']8;;' + Link + #27'\';
      ActiveLink := Link;
    end;

    Result := Result + Line[I].Text;
  end;

  if ActiveLink <> '' then
    Result := Result + #27']8;;'#27'\';
  if ActiveCodes <> '' then
    Result := Result + AnsiReset;
end;

function RenderSegmentLines(const Lines: TSegmentLines; Profile: TColorProfile;
  Hyperlinks: Boolean): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Lines) do
  begin
    if I > 0 then
      Result := Result + LineEnding;
    Result := Result + RenderSegmentLine(Lines[I], Profile, Hyperlinks);
  end;
end;

end.
