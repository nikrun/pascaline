{
  Pascaline.Style.Theme - semantic styles ("roles") instead of hard-coded colors.

  Code asks for "the error style" or "the muted style", never for red. A theme
  maps each role to a style, so the look of an application can change in one
  place. The default theme uses only the 16 ANSI colors: the terminal's own
  color scheme decides how they look, which keeps text readable on light and
  dark backgrounds alike (the approach of Spectre.Console and the GitHub CLI).

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Style.Theme;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Style;

type
  { Semantic UI style role mapped to concrete styling by a `TTheme`. }
  TThemeRole = (
    trPrimary,       // Main emphasis, such as command names and primary bars
    trAccent,        // Secondary emphasis, such as percentages and highlights
    trSuccess,       // Positive completion status and success indicators
    trWarning,       // Non-fatal caution or beta/experimental notices
    trError,         // Error messages and failure indicators
    trMuted,         // Secondary text such as hints, brackets, and metadata
    trCode,          // Inline code spans and literal values
    trHeading,       // Section headings and Markdown titles
    trLink,          // Hyperlinks and URLs
    trStrong,        // Strong/bold inline emphasis
    trEmphasis,      // Italic inline emphasis
    trStrikethrough, // Struck-through text
    trQuote,         // Block quote bars and quoted text
    trBorder,        // Panel frames, rules, and table borders
    trListMarker     // Bullet and numbered list markers
  );

  { Mapping from every `TThemeRole` to its `TStyle`. }
  TTheme = record
    Styles: array[TThemeRole] of TStyle; // Style assigned to each semantic role
  end;

{ Returns the default theme using only the 16 standard ANSI colors so text
  adapts automatically to both light and dark terminal color schemes. }
function DefaultTheme: TTheme;

{ Returns a theme where every `TThemeRole` is mapped to `PlainStyle`. }
function PlainTheme: TTheme;

{ Looks up the `TStyle` configured for `Role` in `Theme`. }
function ThemeStyle(const Theme: TTheme; Role: TThemeRole): TStyle;

{ Overrides the `TStyle` for `Role` in `Theme`. }
procedure SetThemeStyle(var Theme: TTheme; Role: TThemeRole; const Style: TStyle);

{ Returns the stable lowercase identifier of `Role` (for example `'primary'`,
  `'error'`, or `'list-marker'`) for markup and configuration. }
function ThemeRoleName(Role: TThemeRole): string;

{ Parses a role name (case-insensitive, trimmed) into `Role`. Returns `False`
  and sets `Role` to `trPrimary` when `Name` is not recognized. }
function TryParseThemeRole(const Name: string; out Role: TThemeRole): Boolean;

implementation

uses
  SysUtils;

function ColorStyle(Index: Integer; Effects: TTextEffects): TStyle;
begin
  Result := MakeStyle(ColorIndexed(Index), ColorDefault, Effects);
end;

function PlainTheme: TTheme;
var
  Role: TThemeRole;
begin
  for Role := Low(TThemeRole) to High(TThemeRole) do
    Result.Styles[Role] := PlainStyle;
end;

function DefaultTheme: TTheme;
begin
  Result := PlainTheme;
  Result.Styles[trPrimary] := ColorStyle(AnsiCyan, []);
  Result.Styles[trAccent] := ColorStyle(AnsiMagenta, []);
  Result.Styles[trSuccess] := ColorStyle(AnsiGreen, []);
  Result.Styles[trWarning] := ColorStyle(AnsiYellow, []);
  Result.Styles[trError] := ColorStyle(AnsiRed, [teBold]);
  Result.Styles[trMuted] := ColorStyle(AnsiBrightBlack, []);
  Result.Styles[trCode] := ColorStyle(AnsiYellow, []);
  Result.Styles[trHeading] := ColorStyle(AnsiCyan, [teBold]);
  Result.Styles[trLink] := ColorStyle(AnsiBrightBlue, [teUnderline]);
  Result.Styles[trStrong] := MakeStyle(ColorDefault, ColorDefault, [teBold]);
  Result.Styles[trEmphasis] := MakeStyle(ColorDefault, ColorDefault, [teItalic]);
  Result.Styles[trStrikethrough] := MakeStyle(ColorDefault, ColorDefault, [teStrike]);
  Result.Styles[trQuote] := ColorStyle(AnsiBrightBlack, []);
  Result.Styles[trBorder] := ColorStyle(AnsiBrightBlack, []);
  Result.Styles[trListMarker] := ColorStyle(AnsiCyan, []);
end;

function ThemeStyle(const Theme: TTheme; Role: TThemeRole): TStyle;
begin
  Result := Theme.Styles[Role];
end;

procedure SetThemeStyle(var Theme: TTheme; Role: TThemeRole; const Style: TStyle);
begin
  Theme.Styles[Role] := Style;
end;

function ThemeRoleName(Role: TThemeRole): string;
begin
  case Role of
    trPrimary: Result := 'primary';
    trAccent:  Result := 'accent';
    trSuccess: Result := 'success';
    trWarning: Result := 'warning';
    trError:   Result := 'error';
    trMuted:   Result := 'muted';
    trCode:    Result := 'code';
    trHeading: Result := 'heading';
    trLink:    Result := 'link';
    trStrong:  Result := 'strong';
    trEmphasis: Result := 'emphasis';
    trStrikethrough: Result := 'strikethrough';
    trQuote:   Result := 'quote';
    trBorder:  Result := 'border';
    trListMarker: Result := 'list-marker';
  else
    Result := '';
  end;
end;

function TryParseThemeRole(const Name: string; out Role: TThemeRole): Boolean;
var
  Candidate: TThemeRole;
  Wanted: string;
begin
  Wanted := LowerCase(Trim(Name));
  for Candidate := Low(TThemeRole) to High(TThemeRole) do
    if ThemeRoleName(Candidate) = Wanted then
    begin
      Role := Candidate;
      Exit(True);
    end;
  Role := trPrimary;
  Result := False;
end;

end.
