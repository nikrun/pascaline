unit Pascaline.Markdown.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Text,
  Pascaline.Core.Style, Pascaline.Core.Render, Pascaline.Style.Theme, Pascaline.Markdown;

type
  TMarkdownBlockTests = class(TTestCase)
  published
    procedure RendersHeadingsWithTheirHashes;
    procedure JoinsSoftBreaksAndWrapsParagraphs;
    procedure HonorsHardBreaks;
    procedure SeparatesBlocksWithEmptyLines;
    procedure RendersCodeBlocks;
    procedure RendersRules;
    procedure RendersQuotes;
    procedure RendersBulletLists;
    procedure RendersNumberedLists;
    procedure RendersNestedLists;
    procedure RendersLooseLists;
    procedure RendersTaskLists;
    procedure RendersTables;
    procedure RendersNothingForEmptySource;
  end;

  TMarkdownInlineTests = class(TTestCase)
  published
    procedure ShowsLinkTargetsWithoutHyperlinkSupport;
    procedure EmitsHyperlinksWhenSupported;
    procedure ShowsBareUrlsOnce;
    procedure ShowsImagesAsDescriptions;
    procedure HonorsEscapes;
    procedure StylesInlineElementsFromTheTheme;
    procedure StylesHeadingsFromTheTheme;
    procedure PlainThemeAddsNoStyling;
    procedure UsesTheCustomThemeOnly;
  end;

implementation

const
  Esc = #27;

function Md(const Source: string; Width: Integer): string;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(Width, cpNone, False);
  Options.Unicode := False;
  Result := RenderToString(NewMarkdown(Source, PlainTheme), Options);
end;

function Join(const Lines: array of string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Lines) do
  begin
    if I > 0 then
      Result := Result + LineEnding;
    Result := Result + Lines[I];
  end;
end;

{ TMarkdownBlockTests }

procedure TMarkdownBlockTests.RendersHeadingsWithTheirHashes;
begin
  AssertEquals('# Title', Md('# Title', 80));
  AssertEquals('### Sub', Md('###   Sub  ###', 80));
  AssertEquals('##', Md('##', 80));
  AssertEquals('#hashtag', Md('#hashtag', 80));
end;

procedure TMarkdownBlockTests.JoinsSoftBreaksAndWrapsParagraphs;
begin
  AssertEquals('one two', Md('one'#10'two', 80));
  AssertEquals(Join(['aaaa', 'bbbb']), Md('aaaa bbbb', 7));
end;

procedure TMarkdownBlockTests.HonorsHardBreaks;
begin
  AssertEquals(Join(['one', 'two']), Md('one  '#10'two', 80));
  AssertEquals(Join(['one', 'two']), Md('one\'#10'two', 80));
end;

procedure TMarkdownBlockTests.SeparatesBlocksWithEmptyLines;
begin
  AssertEquals(Join(['# H', '', 'text']), Md('# H'#10'text', 80));
  AssertEquals(Join(['one', '', 'two']), Md('one'#10#10'two', 80));
  AssertEquals(Join(['text', '', '- item']), Md('text'#10'- item', 80));
end;

procedure TMarkdownBlockTests.RendersCodeBlocks;
begin
  AssertEquals('  x = 1', Md('```'#10'x = 1'#10'```', 80));
  AssertEquals(Join(['  a', '  ', '  b']), Md('~~~pascal'#10'a'#10''#10'b'#10'~~~', 80));
  AssertEquals('  *not bold*', Md('```'#10'*not bold*', 80));
  AssertEquals(Join(['  abc', '  def']), Md('```'#10'abcdef'#10'```', 5));
end;

procedure TMarkdownBlockTests.RendersRules;
begin
  AssertEquals('-----', Md('---', 5));
  AssertEquals('-----', Md('* * *', 5));
end;

procedure TMarkdownBlockTests.RendersQuotes;
begin
  AssertEquals('| hi', Md('> hi', 80));
  AssertEquals(Join(['| one', '| ', '| two']), Md('> one'#10'>'#10'> two', 80));
end;

procedure TMarkdownBlockTests.RendersBulletLists;
begin
  AssertEquals(Join(['- a', '- b']), Md('- a'#10'- b', 80));
  AssertEquals(Join(['- a', '- b']), Md('* a'#10'* b', 80));
  AssertEquals(Join(['- aa', '  bb']), Md('- aa bb', 6));
end;

procedure TMarkdownBlockTests.RendersNumberedLists;
begin
  AssertEquals(Join(['1. a', '2. b']), Md('1. a'#10'2. b', 80));
  AssertEquals(Join([' 9. a', '10. b']), Md('9. a'#10'10. b', 80));
end;

procedure TMarkdownBlockTests.RendersNestedLists;
begin
  AssertEquals(Join(['- a', '  - b', '- c']), Md('- a'#10'  - b'#10'- c', 80));
end;

procedure TMarkdownBlockTests.RendersLooseLists;
begin
  AssertEquals(Join(['- a', '', '- b']), Md('- a'#10#10'- b', 80));
end;

procedure TMarkdownBlockTests.RendersTaskLists;
begin
  AssertEquals(Join(['[ ] todo', '[x] done']), Md('- [ ] todo'#10'- [x] done', 80));
end;

procedure TMarkdownBlockTests.RendersTables;
begin
  AssertEquals(
    Join(['+---+---+',
          '| A | B |',
          '+---+---+',
          '| x | 1 |',
          '+---+---+']),
    Md('| A | B |'#10'|---|--:|'#10'| x | 1 |', 80));
end;

procedure TMarkdownBlockTests.RendersNothingForEmptySource;
begin
  AssertEquals('', Md('', 80));
  AssertEquals('', Md(#10#10, 80));
end;

{ TMarkdownInlineTests }

procedure TMarkdownInlineTests.ShowsLinkTargetsWithoutHyperlinkSupport;
begin
  AssertEquals('docs (https://x.test)', Md('[docs](https://x.test)', 80));
end;

procedure TMarkdownInlineTests.EmitsHyperlinksWhenSupported;
var
  Options: TRenderOptions;
  Output: string;
begin
  Options := MakeRenderOptions(80, cpAnsi16, True);
  Output := RenderToString(NewMarkdown('[docs](https://x.test)', DefaultTheme), Options);
  AssertEquals('docs', StripAnsi(Output));
  AssertTrue(Pos(Esc + ']8;;https://x.test' + Esc + '\', Output) > 0);
end;

procedure TMarkdownInlineTests.ShowsBareUrlsOnce;
begin
  AssertEquals('see https://x.test/a.', Md('see https://x.test/a.', 80));
end;

procedure TMarkdownInlineTests.ShowsImagesAsDescriptions;
begin
  AssertEquals('logo (u.png)', Md('![logo](u.png)', 80));
end;

procedure TMarkdownInlineTests.HonorsEscapes;
begin
  AssertEquals('*not bold*', Md('\*not bold\*', 80));
end;

procedure TMarkdownInlineTests.StylesInlineElementsFromTheTheme;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(80, cpAnsi16, False);
  AssertEquals(
    Esc + '[1mbold' + Esc + '[0m and ' + Esc + '[3mit' + Esc + '[0m and ' + Esc + '[33mcode' + Esc + '[0m',
    RenderToString(NewMarkdown('**bold** and *it* and `code`', DefaultTheme), Options));
end;

procedure TMarkdownInlineTests.StylesHeadingsFromTheTheme;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(80, cpAnsi16, False);
  AssertEquals(Esc + '[1;36m# T' + Esc + '[0m',
    RenderToString(NewMarkdown('# T', DefaultTheme), Options));
end;

procedure TMarkdownInlineTests.PlainThemeAddsNoStyling;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(80, cpTrueColor, False);
  AssertEquals('# T' + LineEnding + LineEnding + 'bold code',
    RenderToString(NewMarkdown('# T'#10#10'**bold** `code`', PlainTheme), Options));
end;

procedure TMarkdownInlineTests.UsesTheCustomThemeOnly;
var
  Options: TRenderOptions;
  Theme: TTheme;
begin
  Theme := PlainTheme;
  SetThemeStyle(Theme, trStrong, MakeStyle(ColorIndexed(AnsiGreen), ColorDefault));
  Options := MakeRenderOptions(80, cpAnsi16, False);
  AssertEquals(Esc + '[32mx' + Esc + '[0m',
    RenderToString(NewMarkdown('**x**', Theme), Options));
end;

initialization
  RegisterTest(TMarkdownBlockTests);
  RegisterTest(TMarkdownInlineTests);

end.
