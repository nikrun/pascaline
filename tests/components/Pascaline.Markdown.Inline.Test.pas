unit Pascaline.Markdown.Inline.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Markdown.Inline;

type
  TInlineTests = class(TTestCase)
  published
    procedure KeepsPlainTextAsOneRun;
    procedure ParsesStrongAndEmphasis;
    procedure ParsesStrongEmphasisTogether;
    procedure ParsesStrikethrough;
    procedure NestsStyles;
    procedure ParsesCodeSpans;
    procedure CodeSpansProtectTheirContent;
    procedure ParsesLinks;
    procedure ParsesLinkTitlesAndBalancedParentheses;
    procedure KeepsStyleInsideLinkText;
    procedure ParsesImagesAsLinkedDescriptions;
    procedure ParsesAutolinks;
    procedure RecognizesBareUrls;
    procedure ExcludesTrailingPunctuationFromUrls;
    procedure HonorsEscapes;
    procedure KeepsUnpairedDelimitersLiteral;
    procedure IgnoresIntrawordUnderscores;
    procedure ConvertsToPlainText;
  end;

implementation

procedure TInlineTests.KeepsPlainTextAsOneRun;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('just some text');
  AssertEquals(1, Length(Runs));
  AssertEquals('just some text', Runs[0].Text);
  AssertFalse(Runs[0].Strong or Runs[0].Emphasis or Runs[0].Strike or Runs[0].Code);
  AssertEquals('', Runs[0].Link);
  AssertEquals(0, Length(ParseInline('')));
end;

procedure TInlineTests.ParsesStrongAndEmphasis;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('a **b** c');
  AssertEquals(3, Length(Runs));
  AssertEquals('b', Runs[1].Text);
  AssertTrue(Runs[1].Strong);
  AssertFalse(Runs[1].Emphasis);

  Runs := ParseInline('*x* and _y_ and __z__');
  AssertEquals(5, Length(Runs));
  AssertTrue(Runs[0].Emphasis);
  AssertTrue(Runs[2].Emphasis);
  AssertTrue(Runs[4].Strong);
end;

procedure TInlineTests.ParsesStrongEmphasisTogether;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('***x***');
  AssertEquals(1, Length(Runs));
  AssertTrue(Runs[0].Strong);
  AssertTrue(Runs[0].Emphasis);
end;

procedure TInlineTests.ParsesStrikethrough;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('a ~~gone~~ b');
  AssertEquals(3, Length(Runs));
  AssertTrue(Runs[1].Strike);
  AssertEquals('gone', Runs[1].Text);
end;

procedure TInlineTests.NestsStyles;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('**a *b* c**');
  AssertEquals(3, Length(Runs));
  AssertEquals('a ', Runs[0].Text);
  AssertTrue(Runs[0].Strong);
  AssertFalse(Runs[0].Emphasis);
  AssertEquals('b', Runs[1].Text);
  AssertTrue(Runs[1].Strong);
  AssertTrue(Runs[1].Emphasis);
  AssertEquals(' c', Runs[2].Text);
  AssertTrue(Runs[2].Strong);
  AssertFalse(Runs[2].Emphasis);
end;

procedure TInlineTests.ParsesCodeSpans;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('run `nik build` now');
  AssertEquals(3, Length(Runs));
  AssertTrue(Runs[1].Code);
  AssertEquals('nik build', Runs[1].Text);

  Runs := ParseInline('`` a`b ``');
  AssertEquals(1, Length(Runs));
  AssertEquals('a`b', Runs[0].Text);
  AssertTrue(Runs[0].Code);

  Runs := ParseInline('an `unclosed span');
  AssertEquals(1, Length(Runs));
  AssertEquals('an `unclosed span', Runs[0].Text);
end;

procedure TInlineTests.CodeSpansProtectTheirContent;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('`*x*` and **`y`**');
  AssertEquals(3, Length(Runs));
  AssertEquals('*x*', Runs[0].Text);
  AssertTrue(Runs[0].Code);
  AssertFalse(Runs[0].Emphasis);
  AssertTrue(Runs[2].Code);
  AssertTrue(Runs[2].Strong);
end;

procedure TInlineTests.ParsesLinks;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('see [the docs](https://x.test/docs) now');
  AssertEquals(3, Length(Runs));
  AssertEquals('the docs', Runs[1].Text);
  AssertEquals('https://x.test/docs', Runs[1].Link);
  AssertEquals('', Runs[0].Link);
  AssertEquals('', Runs[2].Link);
end;

procedure TInlineTests.ParsesLinkTitlesAndBalancedParentheses;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('[t](u "a title")');
  AssertEquals(1, Length(Runs));
  AssertEquals('u', Runs[0].Link);

  Runs := ParseInline('[t](https://x.test/a_(b))');
  AssertEquals(1, Length(Runs));
  AssertEquals('https://x.test/a_(b)', Runs[0].Link);

  Runs := ParseInline('[not a link] (nope)');
  AssertEquals(1, Length(Runs));
  AssertEquals('[not a link] (nope)', Runs[0].Text);
end;

procedure TInlineTests.KeepsStyleInsideLinkText;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('[**x** y](u)');
  AssertEquals(2, Length(Runs));
  AssertTrue(Runs[0].Strong);
  AssertEquals('u', Runs[0].Link);
  AssertFalse(Runs[1].Strong);
  AssertEquals('u', Runs[1].Link);
end;

procedure TInlineTests.ParsesImagesAsLinkedDescriptions;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('![logo](u.png)');
  AssertEquals(1, Length(Runs));
  AssertEquals('logo', Runs[0].Text);
  AssertEquals('u.png', Runs[0].Link);

  Runs := ParseInline('![](u.png)');
  AssertEquals('u.png', Runs[0].Text);

  Runs := ParseInline('wow! really');
  AssertEquals(1, Length(Runs));
  AssertEquals('wow! really', Runs[0].Text);
end;

procedure TInlineTests.ParsesAutolinks;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('<https://x.test>');
  AssertEquals(1, Length(Runs));
  AssertEquals('https://x.test', Runs[0].Text);
  AssertEquals('https://x.test', Runs[0].Link);

  Runs := ParseInline('1 < 2 > 0');
  AssertEquals(1, Length(Runs));
  AssertEquals('1 < 2 > 0', Runs[0].Text);
end;

procedure TInlineTests.RecognizesBareUrls;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('see https://x.test/a/b now');
  AssertEquals(3, Length(Runs));
  AssertEquals('https://x.test/a/b', Runs[1].Text);
  AssertEquals('https://x.test/a/b', Runs[1].Link);
end;

procedure TInlineTests.ExcludesTrailingPunctuationFromUrls;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('(https://x.test/a)');
  AssertEquals(3, Length(Runs));
  AssertEquals('(', Runs[0].Text);
  AssertEquals('https://x.test/a', Runs[1].Link);
  AssertEquals(')', Runs[2].Text);

  Runs := ParseInline('see https://x.test/a.');
  AssertEquals(3, Length(Runs));
  AssertEquals('https://x.test/a', Runs[1].Link);
  AssertEquals('.', Runs[2].Text);
end;

procedure TInlineTests.HonorsEscapes;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('\*x\* \[y\] \\');
  AssertEquals(1, Length(Runs));
  AssertEquals('*x* [y] \', Runs[0].Text);
  AssertFalse(Runs[0].Emphasis);
end;

procedure TInlineTests.KeepsUnpairedDelimitersLiteral;
begin
  AssertEquals('2 * 3 * 4', ParseInline('2 * 3 * 4')[0].Text);
  AssertEquals('**unclosed', ParseInline('**unclosed')[0].Text);
  AssertEquals('~single~', ParseInline('~single~')[0].Text);
  AssertEquals('****', ParseInline('****')[0].Text);
  AssertEquals(1, Length(ParseInline('2 * 3 * 4')));
end;

procedure TInlineTests.IgnoresIntrawordUnderscores;
var
  Runs: TInlineRuns;
begin
  Runs := ParseInline('snake_case_name');
  AssertEquals(1, Length(Runs));
  AssertEquals('snake_case_name', Runs[0].Text);
  AssertFalse(Runs[0].Emphasis);

  Runs := ParseInline('_it_');
  AssertEquals(1, Length(Runs));
  AssertTrue(Runs[0].Emphasis);
end;

procedure TInlineTests.ConvertsToPlainText;
begin
  AssertEquals('bold and code and link',
    InlineToPlain(ParseInline('**bold** and `code` and [link](u)')));
  AssertEquals('', InlineToPlain(nil));
end;

initialization
  RegisterTest(TInlineTests);

end.
