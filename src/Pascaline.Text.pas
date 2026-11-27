{
  Pascaline.Text - Unicode- and ANSI-aware text primitives for Free Pascal.

  Everything a terminal layout needs to measure and shape text correctly:
    - UTF-8 decoding and encoding
    - display width in terminal cells (CJK and emoji take two, combining marks none)
    - ANSI escape sequences (colors, hyperlinks) are invisible and zero width
    - aligning, truncating and word-wrapping text without breaking styles

  Strings are UTF-8 encoded byte strings (the Free Pascal default string).
  Character width follows the Unicode Character Database (generated tables),
  plus the common grapheme rules terminals implement: zero width joiner
  sequences, skin tone modifiers, regional indicator pairs (flags) and the
  emoji presentation selector U+FE0F.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Text;

{$mode objfpc}{$H+}

interface

type
  TTextLines = array of string;

const
  { U+2026 HORIZONTAL ELLIPSIS in UTF-8. }
  DefaultEllipsis = #$E2#$80#$A6;

{ ---- UTF-8 ---------------------------------------------------------------- }

{ Appends the UTF-8 encoding of a code point. Invalid values yield U+FFFD. }
function EncodeUtf8(CodePoint: Cardinal): string;

{ Decodes the code point at Index and advances Index past it. Invalid, overlong
  or truncated sequences yield U+FFFD and advance by one byte. }
function DecodeUtf8(const Value: string; var Index: Integer): Cardinal;

{ ---- Width ---------------------------------------------------------------- }

{ Width of one code point in terminal cells: 0, 1 or 2. This is the context-free
  width; TextWidth additionally applies the grapheme rules. }
function CodePointWidth(CodePoint: Cardinal): Integer;

{ Length of the ANSI escape sequence starting at Index, or 0 when there is none.
  Recognizes CSI (colors, cursor), OSC (hyperlinks, titles), DCS/APC/PM/SOS and
  two-byte escapes. }
function ScanAnsi(const Value: string; Index: Integer): Integer;

function StripAnsi(const Value: string): string;

{ Visible width in terminal cells. Escape sequences count 0. Control characters
  (including tab and line feed) count 0: expand tabs and split lines first. }
function TextWidth(const Value: string): Integer;

{ ---- Shaping -------------------------------------------------------------- }

{ Pad with spaces to Width cells. Text that is already wider is returned as is. }
function AlignLeft(const Value: string; Width: Integer): string;
function AlignRight(const Value: string; Width: Integer): string;
function AlignCenter(const Value: string; Width: Integer): string;

{ Shortens Value to at most MaxWidth cells and appends Ellipsis. Escape
  sequences are kept, so styles opened before the cut are still closed. }
function TruncateText(const Value: string; MaxWidth: Integer;
  const Ellipsis: string = DefaultEllipsis): string;

{ Breaks Value into lines of at most Width cells at spaces; words longer than
  Width are broken by cell. Existing line feeds are kept. Leading spaces of a
  paragraph are kept, spaces at a break are dropped. Colors and hyperlinks that
  are active at a break are closed at the end of the line and reopened on the
  next one, so every line renders correctly on its own. }
function WordWrap(const Value: string; Width: Integer): TTextLines;

implementation

type
  TCodePointRange = record
    Lo, Hi: Cardinal;
  end;

{$I Pascaline.Text.Tables.inc}

const
  Esc = #27;
  ReplacementChar = $FFFD;

{ ---- UTF-8 ---------------------------------------------------------------- }

function EncodeUtf8(CodePoint: Cardinal): string;
begin
  if (CodePoint > $10FFFF) or ((CodePoint >= $D800) and (CodePoint <= $DFFF)) then
    CodePoint := ReplacementChar;
  if CodePoint < $80 then
    Result := Chr(CodePoint)
  else if CodePoint < $800 then
    Result := Chr($C0 or (CodePoint shr 6)) +
              Chr($80 or (CodePoint and $3F))
  else if CodePoint < $10000 then
    Result := Chr($E0 or (CodePoint shr 12)) +
              Chr($80 or ((CodePoint shr 6) and $3F)) +
              Chr($80 or (CodePoint and $3F))
  else
    Result := Chr($F0 or (CodePoint shr 18)) +
              Chr($80 or ((CodePoint shr 12) and $3F)) +
              Chr($80 or ((CodePoint shr 6) and $3F)) +
              Chr($80 or (CodePoint and $3F));
end;

function DecodeUtf8(const Value: string; var Index: Integer): Cardinal;
var
  Lead, Next: Byte;
  Extra, I: Integer;
  CodePoint, Smallest: Cardinal;
begin
  Lead := Ord(Value[Index]);
  if Lead < $80 then
  begin
    Inc(Index);
    Exit(Lead);
  end;

  if (Lead and $E0) = $C0 then
  begin
    Extra := 1;
    CodePoint := Lead and $1F;
    Smallest := $80;
  end
  else if (Lead and $F0) = $E0 then
  begin
    Extra := 2;
    CodePoint := Lead and $0F;
    Smallest := $800;
  end
  else if (Lead and $F8) = $F0 then
  begin
    Extra := 3;
    CodePoint := Lead and $07;
    Smallest := $10000;
  end
  else
  begin
    Inc(Index);
    Exit(ReplacementChar);
  end;

  if Index + Extra > Length(Value) then
  begin
    Inc(Index);
    Exit(ReplacementChar);
  end;

  for I := 1 to Extra do
  begin
    Next := Ord(Value[Index + I]);
    if (Next and $C0) <> $80 then
    begin
      Inc(Index);
      Exit(ReplacementChar);
    end;
    CodePoint := (CodePoint shl 6) or (Next and $3F);
  end;

  if (CodePoint < Smallest) or (CodePoint > $10FFFF) or
     ((CodePoint >= $D800) and (CodePoint <= $DFFF)) then
  begin
    Inc(Index);
    Exit(ReplacementChar);
  end;

  Inc(Index, Extra + 1);
  Result := CodePoint;
end;

{ ---- Width ---------------------------------------------------------------- }

function InRanges(const Ranges: array of TCodePointRange; CodePoint: Cardinal): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := High(Ranges);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if CodePoint < Ranges[Mid].Lo then
      Hi := Mid - 1
    else if CodePoint > Ranges[Mid].Hi then
      Lo := Mid + 1
    else
      Exit(True);
  end;
  Result := False;
end;

function CodePointWidth(CodePoint: Cardinal): Integer;
begin
  if (CodePoint < $20) or ((CodePoint >= $7F) and (CodePoint < $A0)) then
    Exit(0);
  if CodePoint < $300 then
    Exit(1);
  if InRanges(ZeroWidthRanges, CodePoint) then
    Exit(0);
  if InRanges(WideRanges, CodePoint) then
    Exit(2);
  Result := 1;
end;

type
  { Tracks the grapheme context while walking code points, so that a code point
    can be measured relative to what came before it. }
  TWidthState = record
    PrevCodePoint: Cardinal;
    PrevWidth: Integer;
    AfterJoiner: Boolean;
    RegionalOpen: Boolean;
  end;

procedure InitWidthState(out State: TWidthState);
begin
  State.PrevCodePoint := 0;
  State.PrevWidth := 0;
  State.AfterJoiner := False;
  State.RegionalOpen := False;
end;

{ Returns the number of cells this code point adds to the text so far. }
function AdvanceWidth(var State: TWidthState; CodePoint: Cardinal): Integer;
var
  Base: Integer;
begin
  Base := CodePointWidth(CodePoint);

  // Zero width joiner: the next visible code point joins the previous one.
  if CodePoint = $200D then
  begin
    State.AfterJoiner := True;
    Exit(0);
  end;
  if State.AfterJoiner then
  begin
    State.AfterJoiner := False;
    if Base > 0 then
    begin
      State.PrevCodePoint := CodePoint;
      Exit(0);
    end;
  end;

  // Emoji skin tone modifiers fuse with the preceding emoji.
  if (CodePoint >= $1F3FB) and (CodePoint <= $1F3FF) and (State.PrevWidth > 0) then
  begin
    State.PrevCodePoint := CodePoint;
    Exit(0);
  end;

  // Emoji presentation selector: a one-cell emoji character becomes two cells.
  if CodePoint = $FE0F then
  begin
    if (State.PrevWidth = 1) and InRanges(EmojiRanges, State.PrevCodePoint) then
    begin
      State.PrevWidth := 2;
      Exit(1);
    end;
    Exit(0);
  end;

  // Regional indicators pair up into one flag of two cells.
  if (CodePoint >= $1F1E6) and (CodePoint <= $1F1FF) then
  begin
    State.PrevCodePoint := CodePoint;
    State.PrevWidth := 2;
    if State.RegionalOpen then
    begin
      State.RegionalOpen := False;
      Exit(0);
    end;
    State.RegionalOpen := True;
    Exit(2);
  end;

  State.RegionalOpen := False;
  if Base > 0 then
  begin
    State.PrevCodePoint := CodePoint;
    State.PrevWidth := Base;
  end;
  Result := Base;
end;

function ScanAnsi(const Value: string; Index: Integer): Integer;
var
  Last, I: Integer;
begin
  Result := 0;
  Last := Length(Value);
  if (Index < 1) or (Index > Last) or (Value[Index] <> Esc) then
    Exit;
  if Index = Last then
    Exit(1);

  case Value[Index + 1] of
    Esc:
      Exit(1);
    '[':
      begin
        I := Index + 2;
        while (I <= Last) and (Ord(Value[I]) >= $30) and (Ord(Value[I]) <= $3F) do
          Inc(I);
        while (I <= Last) and (Ord(Value[I]) >= $20) and (Ord(Value[I]) <= $2F) do
          Inc(I);
        if (I <= Last) and (Ord(Value[I]) >= $40) and (Ord(Value[I]) <= $7E) then
          Exit(I - Index + 1);
        Exit(I - Index);
      end;
    ']', 'P', 'X', '^', '_':
      begin
        I := Index + 2;
        while I <= Last do
        begin
          if Value[I] = #7 then
            Exit(I - Index + 1);
          if (Value[I] = Esc) and (I < Last) and (Value[I + 1] = '\') then
            Exit(I - Index + 2);
          Inc(I);
        end;
        Exit(Last - Index + 1);
      end;
  else
    I := Index + 1;
    while (I <= Last) and (Ord(Value[I]) >= $20) and (Ord(Value[I]) <= $2F) do
      Inc(I);
    if I <= Last then
      Inc(I);
    Exit(I - Index);
  end;
end;

function StripAnsi(const Value: string): string;
var
  I, Count: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(Value) do
  begin
    Count := ScanAnsi(Value, I);
    if Count > 0 then
      Inc(I, Count)
    else
    begin
      Result := Result + Value[I];
      Inc(I);
    end;
  end;
end;

function TextWidth(const Value: string): Integer;
var
  I, Count: Integer;
  State: TWidthState;
begin
  Result := 0;
  InitWidthState(State);
  I := 1;
  while I <= Length(Value) do
  begin
    Count := ScanAnsi(Value, I);
    if Count > 0 then
      Inc(I, Count)
    else
      Inc(Result, AdvanceWidth(State, DecodeUtf8(Value, I)));
  end;
end;

{ ---- Shaping -------------------------------------------------------------- }

function AlignLeft(const Value: string; Width: Integer): string;
var
  Missing: Integer;
begin
  Missing := Width - TextWidth(Value);
  if Missing > 0 then
    Result := Value + StringOfChar(' ', Missing)
  else
    Result := Value;
end;

function AlignRight(const Value: string; Width: Integer): string;
var
  Missing: Integer;
begin
  Missing := Width - TextWidth(Value);
  if Missing > 0 then
    Result := StringOfChar(' ', Missing) + Value
  else
    Result := Value;
end;

function AlignCenter(const Value: string; Width: Integer): string;
var
  Missing, Before: Integer;
begin
  Missing := Width - TextWidth(Value);
  if Missing <= 0 then
    Exit(Value);
  Before := Missing div 2;
  Result := StringOfChar(' ', Before) + Value + StringOfChar(' ', Missing - Before);
end;

function TruncateText(const Value: string; MaxWidth: Integer; const Ellipsis: string): string;
var
  I, Count, Start, Budget, Used, Added: Integer;
  Marker: string;
  State: TWidthState;
  Cut: Boolean;
begin
  if TextWidth(Value) <= MaxWidth then
    Exit(Value);

  Marker := Ellipsis;
  if TextWidth(Marker) > MaxWidth then
    Marker := '';
  Budget := MaxWidth - TextWidth(Marker);
  if Budget < 0 then
    Budget := 0;

  Result := '';
  Used := 0;
  Cut := False;
  InitWidthState(State);
  I := 1;
  while I <= Length(Value) do
  begin
    Count := ScanAnsi(Value, I);
    if Count > 0 then
    begin
      // Escape sequences are always kept so that styles and links get closed.
      Result := Result + Copy(Value, I, Count);
      Inc(I, Count);
      Continue;
    end;

    Start := I;
    Added := AdvanceWidth(State, DecodeUtf8(Value, I));
    if Cut then
      Continue;
    if (Added > 0) and (Used + Added > Budget) then
    begin
      Cut := True;
      Result := Result + Marker;
    end
    else
    begin
      Result := Result + Copy(Value, Start, I - Start);
      Inc(Used, Added);
    end;
  end;
end;

{ Tracks the colors and hyperlink that are active after Chunk, so that wrapped
  lines can be closed and reopened. }
procedure TrackState(const Chunk: string; var Sgr, Link: string);
var
  I, Count, SecondSemicolon, TerminatorLength: Integer;
  Sequence, Params, Uri: string;
  OnlySgrChars: Boolean;
  K: Integer;
begin
  I := 1;
  while I <= Length(Chunk) do
  begin
    Count := ScanAnsi(Chunk, I);
    if Count = 0 then
    begin
      Inc(I);
      Continue;
    end;
    Sequence := Copy(Chunk, I, Count);
    Inc(I, Count);

    if (Count >= 3) and (Sequence[2] = '[') and (Sequence[Count] = 'm') then
    begin
      Params := Copy(Sequence, 3, Count - 3);
      OnlySgrChars := True;
      for K := 1 to Length(Params) do
        if not (Params[K] in ['0'..'9', ';', ':']) then
          OnlySgrChars := False;
      if not OnlySgrChars then
        Continue;
      if (Params = '') or (Params = '0') then
        Sgr := ''
      else if Copy(Params, 1, 2) = '0;' then
        Sgr := Sequence
      else
        Sgr := Sgr + Sequence;
    end
    else if (Count >= 5) and (Sequence[2] = ']') and (Sequence[3] = '8') and
            (Sequence[4] = ';') then
    begin
      // ESC ] 8 ; params ; URI terminator
      SecondSemicolon := Pos(';', Copy(Sequence, 5, Count)) ;
      if SecondSemicolon = 0 then
        Continue;
      SecondSemicolon := SecondSemicolon + 4;
      if Sequence[Count] = #7 then
        TerminatorLength := 1
      else if (Sequence[Count] = '\') and (Sequence[Count - 1] = Esc) then
        TerminatorLength := 2
      else
        TerminatorLength := 0;
      Uri := Copy(Sequence, SecondSemicolon + 1, Count - SecondSemicolon - TerminatorLength);
      if Uri = '' then
        Link := ''
      else
        Link := Sequence;
    end;
  end;
end;

function CloseSequences(const Sgr, Link: string): string;
begin
  Result := '';
  if Sgr <> '' then
    Result := Esc + '[0m';
  if Link <> '' then
    Result := Result + Esc + ']8;;' + Esc + '\';
end;

procedure AddLine(var Lines: TTextLines; const Line: string);
begin
  SetLength(Lines, Length(Lines) + 1);
  Lines[High(Lines)] := Line;
end;

procedure WrapParagraph(const Paragraph: string; Width: Integer;
  var Lines: TTextLines; var Sgr, Link: string);
var
  Line, Pending, Word: string;
  LineWidth, PendingWidth, WordWidth, PrefixLength: Integer;
  LineHasText, FirstWord: Boolean;
  I, Count, Start: Integer;
  State: TWidthState;

  procedure Emit(const Chunk: string);
  begin
    Line := Line + Chunk;
    TrackState(Chunk, Sgr, Link);
  end;

  procedure StartLine;
  begin
    Line := Sgr + Link;
    PrefixLength := Length(Line);
    LineWidth := 0;
    LineHasText := False;
  end;

  procedure FlushLine;
  begin
    if Length(Line) = PrefixLength then
      AddLine(Lines, '')
    else
      AddLine(Lines, Line + CloseSequences(Sgr, Link));
    StartLine;
    Pending := '';
    PendingWidth := 0;
  end;

  procedure PlaceWord;
  var
    J, N, S, Added: Integer;
    WordState: TWidthState;
  begin
    if WordWidth = 0 then
    begin
      Emit(Word);
      Exit;
    end;

    if LineHasText and (LineWidth + PendingWidth + WordWidth > Width) then
      FlushLine;

    if (LineHasText or FirstWord) and (Pending <> '') then
    begin
      Emit(Pending);
      Inc(LineWidth, PendingWidth);
    end;
    Pending := '';
    PendingWidth := 0;
    FirstWord := False;

    if WordWidth <= Width - LineWidth then
    begin
      Emit(Word);
      Inc(LineWidth, WordWidth);
      LineHasText := True;
      Exit;
    end;

    // The word is wider than a whole line: break it by cell.
    InitWidthState(WordState);
    J := 1;
    while J <= Length(Word) do
    begin
      N := ScanAnsi(Word, J);
      if N > 0 then
      begin
        Emit(Copy(Word, J, N));
        Inc(J, N);
        Continue;
      end;
      S := J;
      Added := AdvanceWidth(WordState, DecodeUtf8(Word, J));
      if (Added > 0) and (LineWidth + Added > Width) and LineHasText then
        FlushLine;
      Emit(Copy(Word, S, J - S));
      Inc(LineWidth, Added);
      LineHasText := True;
    end;
  end;

begin
  Pending := '';
  PendingWidth := 0;
  Word := '';
  WordWidth := 0;
  FirstWord := True;
  StartLine;
  InitWidthState(State);

  I := 1;
  while I <= Length(Paragraph) do
  begin
    Count := ScanAnsi(Paragraph, I);
    if Count > 0 then
    begin
      Word := Word + Copy(Paragraph, I, Count);
      Inc(I, Count);
      Continue;
    end;

    if (Paragraph[I] = ' ') or (Paragraph[I] = #9) then
    begin
      if Word <> '' then
      begin
        PlaceWord;
        Word := '';
        WordWidth := 0;
        InitWidthState(State);
      end;
      Pending := Pending + ' ';
      Inc(PendingWidth);
      Inc(I);
      Continue;
    end;

    Start := I;
    Inc(WordWidth, AdvanceWidth(State, DecodeUtf8(Paragraph, I)));
    Word := Word + Copy(Paragraph, Start, I - Start);
  end;

  if Word <> '' then
    PlaceWord;
  FlushLine;
end;

function WordWrap(const Value: string; Width: Integer): TTextLines;
var
  Start, I: Integer;
  Sgr, Link, Paragraph: string;
begin
  Result := nil;
  if Width < 1 then
    Width := 1;
  Sgr := '';
  Link := '';
  Start := 1;
  I := 1;
  while I <= Length(Value) + 1 do
  begin
    if (I > Length(Value)) or (Value[I] = #10) then
    begin
      Paragraph := Copy(Value, Start, I - Start);
      if (Paragraph <> '') and (Paragraph[Length(Paragraph)] = #13) then
        SetLength(Paragraph, Length(Paragraph) - 1);
      WrapParagraph(Paragraph, Width, Result, Sgr, Link);
      Start := I + 1;
    end;
    Inc(I);
  end;
end;

end.
