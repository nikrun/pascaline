{
  Pascaline.Markdown.Inline - inline Markdown as flat runs of text.

  Turns text such as  **bold** and `code` and [a link](https://example.com)
  into a list of runs. Each run is a piece of text with the flags that apply to
  it (strong, emphasis, strikethrough, code) and an optional link target.
  Nothing here knows about colors or terminals.

  Supported: **strong** / __strong__, *emphasis* / _emphasis_, ***both***,
  ~~strikethrough~~, `code spans`, [links](url), ![images](url) (shown as their
  description, linked), <autolinks>, bare http(s) URLs and backslash escapes.
  Delimiters that do not form a valid pair stay literal text.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Markdown.Inline;

{$mode objfpc}{$H+}

interface

type
  { Single parsed run of inline Markdown text with formatting flags and an
    optional link target. }
  TInlineRun = record
    Text: string;      // Unescaped plain text of the run
    Strong: Boolean;   // True when inside `**...**` or `__...__`
    Emphasis: Boolean; // True when inside `*...*` or `_..._`
    Strike: Boolean;   // True when inside `~~...~~`
    Code: Boolean;     // True when inside a backtick code span
    Link: string;      // Target URL for links, images, and autolinks, or `''` when unlinked
  end;

  { Sequence of `TInlineRun` items produced by `ParseInline`. }
  TInlineRuns = array of TInlineRun;

{ Parses inline Markdown `Source` into a flat array of `TInlineRun` values.

  Supports:
  * `**strong**` / `__strong__`, `*emphasis*` / `_emphasis_`, `***both***`, and `~~strikethrough~~`
  * `` `code spans` `` (including multi-backtick spans)
  * `[text](url)`, `![alt](url)` (rendered as linked description), `<autolinks>`, and bare `http(s)` URLs
  * Backslash escapes (`\*`, `` \` ``, etc.); unmatched delimiters remain literal text }
function ParseInline(const Source: string): TInlineRuns;

{ Concatenates the plain `Text` of all `Runs`, stripping all formatting flags
  and link targets. }
function InlineToPlain(const Runs: TInlineRuns): string;

implementation

uses
  SysUtils;

type
  TFlags = record
    Strong, Emphasis, Strike: Boolean;
    Link: string;
  end;

function IsPunctuation(Value: Char): Boolean;
begin
  Result := Value in ['!', '"', '#', '$', '%', '&', '''', '(', ')', '*', '+', ',', '-', '.',
    '/', ':', ';', '<', '=', '>', '?', '@', '[', '\', ']', '^', '_', '`', '{', '|', '}', '~'];
end;

function IsSpaceChar(Value: Char): Boolean;
begin
  Result := Value in [' ', #9, #10, #13];
end;

function IsWordChar(Value: Char): Boolean;
begin
  // bytes of multi-byte characters count as letters
  Result := (Value in ['0'..'9', 'a'..'z', 'A'..'Z']) or (Ord(Value) >= 128);
end;

function RunLength(const S: string; Index: Integer; Value: Char): Integer;
begin
  Result := 0;
  while (Index + Result <= Length(S)) and (S[Index + Result] = Value) do
    Inc(Result);
end;

procedure AddRun(var Runs: TInlineRuns; const Value: string; const Flags: TFlags;
  IsCode: Boolean; const Link: string);
var
  Last: Integer;
begin
  if Value = '' then
    Exit;
  Last := High(Runs);
  if (not IsCode) and (Last >= 0) and (not Runs[Last].Code) and
     (Runs[Last].Strong = Flags.Strong) and (Runs[Last].Emphasis = Flags.Emphasis) and
     (Runs[Last].Strike = Flags.Strike) and (Runs[Last].Link = Link) then
  begin
    Runs[Last].Text := Runs[Last].Text + Value;
    Exit;
  end;
  SetLength(Runs, Length(Runs) + 1);
  Runs[High(Runs)].Text := Value;
  Runs[High(Runs)].Strong := Flags.Strong;
  Runs[High(Runs)].Emphasis := Flags.Emphasis;
  Runs[High(Runs)].Strike := Flags.Strike;
  Runs[High(Runs)].Code := IsCode;
  Runs[High(Runs)].Link := Link;
end;

{ Start of the backtick run that closes a code span opened at Index with Count
  backticks, or 0. }
function FindCodeSpanEnd(const S: string; Index, Count: Integer): Integer;
var
  J, M: Integer;
begin
  J := Index + Count;
  while J <= Length(S) do
  begin
    if S[J] = '`' then
    begin
      M := RunLength(S, J, '`');
      if M = Count then
        Exit(J);
      Inc(J, M);
    end
    else
      Inc(J);
  end;
  Result := 0;
end;

{ Index of the bracket that closes the one at Index, or 0. }
function FindClosing(const S: string; Index: Integer; Open, Close: Char): Integer;
var
  J, Depth, M, E: Integer;
begin
  Depth := 0;
  J := Index;
  while J <= Length(S) do
  begin
    if S[J] = '\' then
      Inc(J, 2)
    else if S[J] = '`' then
    begin
      M := RunLength(S, J, '`');
      E := FindCodeSpanEnd(S, J, M);
      if E > 0 then
        J := E + M
      else
        Inc(J, M);
    end
    else
    begin
      if S[J] = Open then
        Inc(Depth)
      else if S[J] = Close then
      begin
        Dec(Depth);
        if Depth = 0 then
          Exit(J);
      end;
      Inc(J);
    end;
  end;
  Result := 0;
end;

{ Start of the delimiter run that closes an emphasis opened before From, or 0.
  The closing run must have exactly Count characters and must not follow a space. }
function FindCloser(const S: string; From: Integer; Delimiter: Char; Count: Integer): Integer;
var
  J, M, E: Integer;
begin
  J := From;
  while J <= Length(S) do
  begin
    if S[J] = '\' then
      Inc(J, 2)
    else if S[J] = '`' then
    begin
      M := RunLength(S, J, '`');
      E := FindCodeSpanEnd(S, J, M);
      if E > 0 then
        J := E + M
      else
        Inc(J, M);
    end
    else if S[J] = Delimiter then
    begin
      M := RunLength(S, J, Delimiter);
      if (M = Count) and (J > From) and (not IsSpaceChar(S[J - 1])) and
         ((Delimiter <> '_') or (J + M > Length(S)) or (not IsWordChar(S[J + M]))) then
        Exit(J);
      Inc(J, M);
    end
    else
      Inc(J);
  end;
  Result := 0;
end;

function TrimUrl(const Url: string): string;
begin
  Result := Url;
  while (Result <> '') and
        ((Result[Length(Result)] in ['.', ',', ';', ':', '!', '?', '''', '"', '*', '_', '~']) or
         ((Result[Length(Result)] = ')') and (Pos('(', Result) = 0))) do
    SetLength(Result, Length(Result) - 1);
end;

procedure ParseSegment(const S: string; Flags: TFlags; var Runs: TInlineRuns);
var
  Buf: string;
  I, N, J, Next: Integer;
  C: Char;
  Inner: string;
  Opens, Done: Boolean;
  NewFlags: TFlags;

  procedure FlushBuf;
  begin
    AddRun(Runs, Buf, Flags, False, Flags.Link);
    Buf := '';
  end;

  function TryLink(Start: Integer; IsImage: Boolean; out After: Integer): Boolean;
  var
    Open, CloseBracket, CloseParen, Space: Integer;
    LabelText, Dest: string;
  begin
    Result := False;
    Open := Start;
    if IsImage then
      Inc(Open);
    if (Open > Length(S)) or (S[Open] <> '[') then
      Exit;
    CloseBracket := FindClosing(S, Open, '[', ']');
    if (CloseBracket = 0) or (CloseBracket >= Length(S)) or (S[CloseBracket + 1] <> '(') then
      Exit;
    CloseParen := FindClosing(S, CloseBracket + 1, '(', ')');
    if CloseParen = 0 then
      Exit;

    LabelText := Copy(S, Open + 1, CloseBracket - Open - 1);
    Dest := Trim(Copy(S, CloseBracket + 2, CloseParen - CloseBracket - 2));
    Space := Pos(' ', Dest);
    if Space > 0 then
      Dest := Copy(Dest, 1, Space - 1);     // drop an optional title
    if (Length(Dest) >= 2) and (Dest[1] = '<') and (Dest[Length(Dest)] = '>') then
      Dest := Copy(Dest, 2, Length(Dest) - 2);

    FlushBuf;
    if IsImage then
    begin
      if LabelText = '' then
        LabelText := Dest;
      AddRun(Runs, LabelText, Flags, False, Dest);
    end
    else
    begin
      NewFlags := Flags;
      NewFlags.Link := Dest;
      ParseSegment(LabelText, NewFlags, Runs);
    end;
    After := CloseParen + 1;
    Result := True;
  end;

begin
  Buf := '';
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    case C of
      '\':
        if (I < Length(S)) and IsPunctuation(S[I + 1]) then
        begin
          Buf := Buf + S[I + 1];
          Inc(I, 2);
        end
        else
        begin
          Buf := Buf + C;
          Inc(I);
        end;

      '`':
        begin
          N := RunLength(S, I, '`');
          J := FindCodeSpanEnd(S, I, N);
          if J > 0 then
          begin
            Inner := StringReplace(Copy(S, I + N, J - I - N), #10, ' ', [rfReplaceAll]);
            if (Length(Inner) >= 2) and (Inner[1] = ' ') and (Inner[Length(Inner)] = ' ') and
               (Trim(Inner) <> '') then
              Inner := Copy(Inner, 2, Length(Inner) - 2);
            FlushBuf;
            AddRun(Runs, Inner, Flags, True, Flags.Link);
            I := J + N;
          end
          else
          begin
            Buf := Buf + StringOfChar('`', N);
            Inc(I, N);
          end;
        end;

      '!', '[':
        begin
          if (C = '!') and ((I >= Length(S)) or (S[I + 1] <> '[')) then
          begin
            Buf := Buf + C;
            Inc(I);
          end
          else if TryLink(I, C = '!', Next) then
            I := Next
          else
          begin
            Buf := Buf + C;
            Inc(I);
          end;
        end;

      '<':
        begin
          J := I + 1;
          while (J <= Length(S)) and (S[J] <> '>') and (not IsSpaceChar(S[J])) do
            Inc(J);
          Inner := Copy(S, I + 1, J - I - 1);
          if (J <= Length(S)) and (S[J] = '>') and
             ((Pos('://', Inner) > 1) or (Copy(Inner, 1, 7) = 'mailto:')) then
          begin
            FlushBuf;
            AddRun(Runs, Inner, Flags, False, Inner);
            I := J + 1;
          end
          else
          begin
            Buf := Buf + C;
            Inc(I);
          end;
        end;

      '*', '_', '~':
        begin
          N := RunLength(S, I, C);
          Done := False;
          if ((C = '~') and (N = 2)) or ((C <> '~') and (N <= 3)) then
          begin
            Opens := (I + N <= Length(S)) and (not IsSpaceChar(S[I + N]));
            if (C = '_') and (I > 1) and IsWordChar(S[I - 1]) then
              Opens := False;
            if Opens then
            begin
              J := FindCloser(S, I + N, C, N);
              if J > 0 then
              begin
                Inner := Copy(S, I + N, J - I - N);
                FlushBuf;
                NewFlags := Flags;
                if C = '~' then
                  NewFlags.Strike := True
                else
                begin
                  if N >= 2 then NewFlags.Strong := True;
                  if (N = 1) or (N = 3) then NewFlags.Emphasis := True;
                end;
                ParseSegment(Inner, NewFlags, Runs);
                I := J + N;
                Done := True;
              end;
            end;
          end;
          if not Done then
          begin
            Buf := Buf + StringOfChar(C, N);
            Inc(I, N);
          end;
        end;

      'h':
        begin
          if (Flags.Link = '') and ((I = 1) or (not IsWordChar(S[I - 1]))) and
             ((Copy(S, I, 7) = 'http://') or (Copy(S, I, 8) = 'https://')) then
          begin
            J := I;
            while (J <= Length(S)) and (not IsSpaceChar(S[J])) and (S[J] <> '<') do
              Inc(J);
            Inner := TrimUrl(Copy(S, I, J - I));
            if Pos('://', Inner) + 3 <= Length(Inner) then
            begin
              FlushBuf;
              AddRun(Runs, Inner, Flags, False, Inner);
              Inc(I, Length(Inner));
              Continue;
            end;
          end;
          Buf := Buf + C;
          Inc(I);
        end;
    else
      Buf := Buf + C;
      Inc(I);
    end;
  end;
  FlushBuf;
end;

function ParseInline(const Source: string): TInlineRuns;
var
  Flags: TFlags;
begin
  Result := nil;
  Flags.Strong := False;
  Flags.Emphasis := False;
  Flags.Strike := False;
  Flags.Link := '';
  ParseSegment(Source, Flags, Result);
end;

function InlineToPlain(const Runs: TInlineRuns): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Runs) do
    Result := Result + Runs[I].Text;
end;

end.
