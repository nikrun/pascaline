program showcase;

{$mode objfpc}{$H+}

uses
  SysUtils, Pascaline.Term, Pascaline.Core.Style, Pascaline.Core.Render,
  Pascaline.Style.Theme, Pascaline.Style.Border, Pascaline.Style.Table, Pascaline.Style.Panel;

var
  Caps: TTermCapabilities;
  Options: TRenderOptions;
  Theme: TTheme;
  Commands, Releases: ITable;
  Panel: IPanel;
begin
  EnableUtf8Output;
  Caps := DetectCapabilities(tsStdOut);
  Options := RenderOptionsFor(Caps);
  if Options.Width > 100 then
    Options.Width := 100;
  Theme := DefaultTheme;

  // A command overview: borderless table, themed columns.
  Commands := NewTable;
  Commands.AddColumn('COMMAND', caLeft);
  Commands.AddColumn('DESCRIPTION', caLeft);
  Commands.SetHeaderStyle(ThemeStyle(Theme, trHeading));
  Commands.SetColumnStyle(0, ThemeStyle(Theme, trPrimary));
  Commands.SetColumnStyle(1, ThemeStyle(Theme, trMuted));
  Commands.AddRow(['alias', 'Create, list, and delete aliases.']);
  Commands.AddRow(['api <endpoint>', 'Make an authenticated request to the API.']);
  Commands.AddRow(['auth <command>', 'Manage authentication.']);
  Commands.AddRow(['changelog', 'Generate changelogs from your commit history.']);
  Commands.AddRow(['completion', 'Generate shell completion scripts.']);

  WriteLn(RenderToString(NewRule('Commands', ThemeStyle(Theme, trHeading)), Options));
  WriteLn(RenderToString(Commands, Options));
  WriteLn;

  // A bordered table in a titled panel.
  Releases := NewTable;
  Releases.AddColumn('Version', caLeft);
  Releases.AddColumn('Features', caRight);
  Releases.AddColumn('Fixes', caRight);
  Releases.SetBorder(bkRounded, ThemeStyle(Theme, trMuted));
  Releases.SetHeaderStyle(ThemeStyle(Theme, trHeading));
  Releases.AddRow(['v1.133.0', '1', '5']);
  Releases.AddRow(['v1.132.0', '4', '2']);

  Panel := NewPanel(Releases, 'Releases');
  Panel.SetBorder(bkRounded, ThemeStyle(Theme, trAccent));
  WriteLn(RenderToString(Panel, Options));
  WriteLn;

  Panel := NewPanel(NewStyledText('Build failed: 2 errors', ThemeStyle(Theme, trError)), 'Error');
  Panel.SetBorder(bkHeavy, ThemeStyle(Theme, trError));
  Panel.SetExpand(True);
  WriteLn(RenderToString(Panel, Options));
end.
