unit Pascaline.Style.Theme.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Core.Style, Pascaline.Style.Theme;

type
  TThemeTests = class(TTestCase)
  published
    procedure DefaultThemeUsesOnlyAnsiColors;
    procedure DefaultThemeEmphasizesErrorsAndHeadings;
    procedure DefaultThemeStylesMarkdownElements;
    procedure PlainThemeHasNoStyling;
    procedure SetsAndReadsRoles;
    procedure RoleNamesRoundTrip;
    procedure UnknownRoleNameIsRejected;
  end;

implementation

procedure TThemeTests.DefaultThemeUsesOnlyAnsiColors;
var
  Theme: TTheme;
  Role: TThemeRole;
begin
  Theme := DefaultTheme;
  for Role := Low(TThemeRole) to High(TThemeRole) do
  begin
    AssertTrue(ThemeRoleName(Role), ThemeStyle(Theme, Role).Foreground.Kind <> ckRgb);
    AssertTrue(ThemeRoleName(Role), ThemeStyle(Theme, Role).Background.Kind <> ckRgb);
    if ThemeStyle(Theme, Role).Foreground.Kind = ckIndexed then
      AssertTrue(ThemeRoleName(Role), ThemeStyle(Theme, Role).Foreground.Index < 16);
  end;
end;

procedure TThemeTests.DefaultThemeEmphasizesErrorsAndHeadings;
var
  Theme: TTheme;
begin
  Theme := DefaultTheme;
  AssertTrue(teBold in ThemeStyle(Theme, trError).Effects);
  AssertEquals(AnsiRed, ThemeStyle(Theme, trError).Foreground.Index);
  AssertTrue(teBold in ThemeStyle(Theme, trHeading).Effects);
  AssertTrue(teUnderline in ThemeStyle(Theme, trLink).Effects);
  AssertEquals(AnsiBrightBlack, ThemeStyle(Theme, trMuted).Foreground.Index);
end;

procedure TThemeTests.DefaultThemeStylesMarkdownElements;
var
  Theme: TTheme;
begin
  Theme := DefaultTheme;
  AssertTrue(ThemeStyle(Theme, trStrong).Effects = [teBold]);
  AssertTrue(ThemeStyle(Theme, trEmphasis).Effects = [teItalic]);
  AssertTrue(ThemeStyle(Theme, trStrikethrough).Effects = [teStrike]);
  AssertEquals(AnsiBrightBlack, ThemeStyle(Theme, trBorder).Foreground.Index);
  AssertEquals(AnsiBrightBlack, ThemeStyle(Theme, trQuote).Foreground.Index);
  AssertEquals(AnsiCyan, ThemeStyle(Theme, trListMarker).Foreground.Index);
end;

procedure TThemeTests.PlainThemeHasNoStyling;
var
  Theme: TTheme;
  Role: TThemeRole;
begin
  Theme := PlainTheme;
  for Role := Low(TThemeRole) to High(TThemeRole) do
    AssertTrue(ThemeRoleName(Role), StyleIsPlain(ThemeStyle(Theme, Role)));
end;

procedure TThemeTests.SetsAndReadsRoles;
var
  Theme: TTheme;
begin
  Theme := PlainTheme;
  SetThemeStyle(Theme, trSuccess, MakeStyle(ColorRgb(1, 2, 3), ColorDefault));
  AssertTrue(StylesEqual(MakeStyle(ColorRgb(1, 2, 3), ColorDefault), ThemeStyle(Theme, trSuccess)));
  AssertTrue(StyleIsPlain(ThemeStyle(Theme, trWarning)));
end;

procedure TThemeTests.RoleNamesRoundTrip;
var
  Role, Parsed: TThemeRole;
begin
  for Role := Low(TThemeRole) to High(TThemeRole) do
  begin
    AssertTrue(ThemeRoleName(Role) <> '');
    AssertTrue(TryParseThemeRole(ThemeRoleName(Role), Parsed));
    AssertTrue(Role = Parsed);
  end;
  AssertTrue(TryParseThemeRole('  ERROR ', Parsed));
  AssertTrue(Parsed = trError);
end;

procedure TThemeTests.UnknownRoleNameIsRejected;
var
  Parsed: TThemeRole;
begin
  AssertFalse(TryParseThemeRole('', Parsed));
  AssertFalse(TryParseThemeRole('purple', Parsed));
end;

initialization
  RegisterTest(TThemeTests);

end.
