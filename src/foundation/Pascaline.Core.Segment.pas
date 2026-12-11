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
  { Single styled piece of plain text with an optional OSC 8 hyperlink target. }
  TSegment = record
    Text: string;  // Plain UTF-8 text without ANSI escape sequences
    Style: TStyle; // Visual style applied when rendering this text
    Link: string;  // Target URL for OSC 8 terminal hyperlinks, or `''` when unlinked
  end;

  { One visual terminal line composed of consecutive `TSegment` runs. }
  TSegmentLine = array of TSegment;

  { Multi-line sequence of rendered `TSegmentLine` rows. }
  TSegmentLines = array of TSegmentLine;

{ Creates a `TSegment` from plain `Value`, `Style`, and an optional hyperlink
  `Link` target. }
function MakeSegment(const Value: string; const Style: TStyle;
  const Link: string = ''): TSegment;

{ Returns the total visible display width of `Line` in terminal cells. }
function SegmentLineWidth(const Line: TSegmentLine): Integer;

{ Appends `Segment` to the end of `Line`. }
procedure AddSegment(var Line: TSegmentLine; const Segment: TSegment);

{ Appends a plain-style space segment so `Line` reaches at least `Width` terminal
  cells. Does nothing if `Line` is already at least `Width` cells wide. }
procedure PadSegmentLine(var Line: TSegmentLine; Width: Integer);

{ Renders `Line` into a single terminal string with ANSI escape codes.

  * Adjacent segments with identical SGR codes share one escape sequence.
  * Styling is omitted when `Profile = cpNone`.
  * OSC 8 hyperlinks are emitted only when `Hyperlinks` is `True` and `Profile <> cpNone`, with control characters stripped from targets. }
function RenderSegmentLine(const Line: TSegmentLine; Profile: TColorProfile;
  Hyperlinks: Boolean): string;

{ Renders `Lines` joined by `LineEnding` using `RenderSegmentLine`. }
function RenderSegmentLines(const Lines: TSegmentLines; Profile: TColorProfile;
  Hyperlinks: Boolean): string;

{ Word-wraps `Line` to at most `Width` terminal cells per output line.

  * Words spanning multiple segments preserve each part's style and link.
  * Spaces at wrap breaks are dropped; words wider than `Width` are split by cell.
  * Embedded `#10` line feeds start a new line, and every returned line is self-contained. }
function WrapSegments(const Line: TSegmentLine; Width: Integer): TSegmentLines;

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

type
  TTokenKind = (tkWord, tkSpace, tkBreak);

  TToken = record
    Kind: TTokenKind;
    Fragments: TSegmentLine;
    Width: Integer;
  end;

  TTokens = array of TToken;

{ Appends a segment, merging it into the last one when style and link match. }
procedure AppendMerged(var Line: TSegmentLine; const Segment: TSegment);
var
  Last: Integer;
begin
  Last := High(Line);
  if (Last >= 0) and (Line[Last].Link = Segment.Link) and
     StylesEqual(Line[Last].Style, Segment.Style) then
    Line[Last].Text := Line[Last].Text + Segment.Text
  else
    AddSegment(Line, Segment);
end;

procedure AppendAll(var Target: TSegmentLine; const Source: TSegmentLine);
var
  I: Integer;
begin
  for I := 0 to High(Source) do
    AppendMerged(Target, Source[I]);
end;

procedure AddToken(var Tokens: TTokens; const Token: TToken);
begin
  SetLength(Tokens, Length(Tokens) + 1);
  Tokens[High(Tokens)] := Token;
end;

function Tokenize(const Line: TSegmentLine): TTokens;
var
  Segment, I, Start: Integer;
  Word, Token: TToken;
  InWord: Boolean;
  Piece: string;

  procedure CloseWord;
  begin
    if InWord then
    begin
      AddToken(Result, Word);
      InWord := False;
    end;
    Word.Kind := tkWord;
    Word.Fragments := nil;
    Word.Width := 0;
  end;

begin
  Result := nil;
  InWord := False;
  CloseWord;
  for Segment := 0 to High(Line) do
  begin
    I := 1;
    while I <= Length(Line[Segment].Text) do
    begin
      case Line[Segment].Text[I] of
        #10:
          begin
            CloseWord;
            Token.Kind := tkBreak;
            Token.Fragments := nil;
            Token.Width := 0;
            AddToken(Result, Token);
            Inc(I);
          end;
        ' ', #9:
          begin
            CloseWord;
            Start := I;
            while (I <= Length(Line[Segment].Text)) and (Line[Segment].Text[I] in [' ', #9]) do
              Inc(I);
            Token.Kind := tkSpace;
            Token.Fragments := nil;
            AddSegment(Token.Fragments, MakeSegment(StringOfChar(' ', I - Start),
              Line[Segment].Style, Line[Segment].Link));
            Token.Width := I - Start;
            AddToken(Result, Token);
          end;
      else
        Start := I;
        while (I <= Length(Line[Segment].Text)) and
              (not (Line[Segment].Text[I] in [#10, ' ', #9])) do
          Inc(I);
        Piece := Copy(Line[Segment].Text, Start, I - Start);
        InWord := True;
        AddSegment(Word.Fragments, MakeSegment(Piece, Line[Segment].Style, Line[Segment].Link));
        Inc(Word.Width, TextWidth(Piece));
      end;
    end;
  end;
  CloseWord;
end;

function WrapSegments(const Line: TSegmentLine; Width: Integer): TSegmentLines;
var
  Tokens: TTokens;
  Current, Pending: TSegmentLine;
  CurrentWidth, PendingWidth, T: Integer;
  HasText: Boolean;

  procedure Flush;
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Current;
    Current := nil;
    CurrentWidth := 0;
    Pending := nil;
    PendingWidth := 0;
    HasText := False;
  end;

  procedure PlaceWord(const Token: TToken);
  var
    F, I, Start, Added: Integer;
    CodePoint: Cardinal;
  begin
    if HasText and (CurrentWidth + PendingWidth + Token.Width > Width) then
      Flush;
    if HasText then
    begin
      AppendAll(Current, Pending);
      Inc(CurrentWidth, PendingWidth);
    end;
    Pending := nil;
    PendingWidth := 0;

    if Token.Width <= Width - CurrentWidth then
    begin
      AppendAll(Current, Token.Fragments);
      Inc(CurrentWidth, Token.Width);
      HasText := True;
      Exit;
    end;

    // The word is wider than a whole line: break it by cell.
    for F := 0 to High(Token.Fragments) do
    begin
      I := 1;
      while I <= Length(Token.Fragments[F].Text) do
      begin
        Start := I;
        CodePoint := DecodeUtf8(Token.Fragments[F].Text, I);
        Added := CodePointWidth(CodePoint);
        if (Added > 0) and (CurrentWidth + Added > Width) and HasText then
          Flush;
        AppendMerged(Current, MakeSegment(Copy(Token.Fragments[F].Text, Start, I - Start),
          Token.Fragments[F].Style, Token.Fragments[F].Link));
        Inc(CurrentWidth, Added);
        HasText := True;
      end;
    end;
  end;

begin
  Result := nil;
  if Width < 1 then
    Width := 1;
  Current := nil;
  Pending := nil;
  CurrentWidth := 0;
  PendingWidth := 0;
  HasText := False;

  Tokens := Tokenize(Line);
  for T := 0 to High(Tokens) do
    case Tokens[T].Kind of
      tkBreak:
        Flush;
      tkSpace:
        if HasText then
        begin
          AppendAll(Pending, Tokens[T].Fragments);
          Inc(PendingWidth, Tokens[T].Width);
        end;
      tkWord:
        PlaceWord(Tokens[T]);
    end;

  if HasText or (Length(Result) = 0) then
    Flush;
end;

end.
