program markdown;

{$mode objfpc}{$H+}

uses
  SysUtils, Pascaline.Term, Pascaline.Core.Render, Pascaline.Style.Theme, Pascaline.Markdown;

const
  Notes =
    '## v1.133.0'#10 +
    #10 +
    '### Features'#10 +
    #10 +
    '- **feat(repo):** support cloning from a leaf group (a68930d9 https://gitlab.com/gitlab-org/cli/-/commit/a68930d9) by Himanshu Jha'#10 +
    #10 +
    '### Bug Fixes'#10 +
    #10 +
    '- **fix(attestation):** stop passing deprecated `--new-bundle-format` to cosign ' +
      '([bc2ec324](https://gitlab.com/gitlab-org/cli/-/commit/bc2ec324)) by Saahil Sabu Hameed'#10 +
    '- **fix(config):** stop repository-local config choosing programs glab runs'#10 +
    '- **fix(mr):** resolve an all-digit discussion ID prefix'#10 +
    #10 +
    '### Dependencies'#10 +
    #10 +
    '1. update module `github.com/docker/cli` to v29.10.0'#10 +
    '2. update module `golang.org/x/net` to v0.63.0'#10 +
    #10 +
    '> Release notes are rendered from Markdown. Colors come from the theme, never from the renderer.'#10 +
    #10 +
    '| Platform | Status |'#10 +
    '|----------|-------:|'#10 +
    '| Windows  | ready |'#10 +
    '| Linux    | ready |'#10 +
    #10 +
    '---'#10 +
    #10 +
    '```pascal'#10 +
    'WriteLn(RenderToString(NewMarkdown(Source, DefaultTheme), Options));'#10 +
    '```'#10;

var
  Caps: TTermCapabilities;
  Options: TRenderOptions;
begin
  EnableUtf8Output;
  Caps := DetectCapabilities(tsStdOut);
  Options := RenderOptionsFor(Caps);
  if Options.Width > 100 then
    Options.Width := 100;
  WriteLn(RenderToString(NewMarkdown(Notes, DefaultTheme), Options));
end.
