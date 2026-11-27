unit Pascaline.Style.Panel.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Text,
  Pascaline.Core.Style, Pascaline.Core.Segment, Pascaline.Core.Render,
  Pascaline.Style.Border, Pascaline.Style.Panel;

type
  TPanelTests = class(TTestCase)
  published
    procedure WrapsContentTightly;
    procedure FitsTheTitleIntoTheTopEdge;
    procedure ExpandsToTheFullWidth;
    procedure WrapsLongContent;
    procedure TruncatesATitleThatCannotFit;
    procedure WithoutBorderOnlyPads;
    procedure UsesRoundedUnicodeByDefault;
    procedure MeasuresContentPlusChrome;
    procedure PanelsNest;
  end;

  TRuleTests = class(TTestCase)
  published
    procedure DrawsAPlainLine;
    procedure PutsTheTitleOnTheLeft;
    procedure UsesBoxDrawingWithUnicode;
    procedure NeverExceedsTheWidth;
  end;

implementation

function Plain(const Renderable: IRenderable; Width: Integer; Unicode: Boolean): string;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(Width, cpNone, False);
  Options.Unicode := Unicode;
  Result := RenderToString(Renderable, Options);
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

function AsciiPanel(const Text, Title: string): IPanel;
begin
  Result := NewPanel(NewText(Text), Title);
  Result.SetBorder(bkAscii, PlainStyle);
end;

{ TPanelTests }

procedure TPanelTests.WrapsContentTightly;
begin
  AssertEquals(Join(['+----+', '| hi |', '+----+']), Plain(AsciiPanel('hi', ''), 80, True));
end;

procedure TPanelTests.FitsTheTitleIntoTheTopEdge;
begin
  AssertEquals(Join(['+- T -+', '| hi  |', '+-----+']), Plain(AsciiPanel('hi', 'T'), 80, True));
end;

procedure TPanelTests.ExpandsToTheFullWidth;
var
  Panel: IPanel;
begin
  Panel := AsciiPanel('hi', '');
  Panel.SetExpand(True);
  AssertEquals(Join(['+--------+', '| hi     |', '+--------+']), Plain(Panel, 10, True));
end;

procedure TPanelTests.WrapsLongContent;
var
  Lines: TSegmentLines;
  I: Integer;
begin
  Lines := AsciiPanel('hello world', '').Render(MakeRenderOptions(8, cpNone, False));
  AssertEquals(6, Length(Lines));   // border, hell/o/worl/d, border
  for I := 0 to High(Lines) do
    AssertEquals(8, SegmentLineWidth(Lines[I]));
end;

procedure TPanelTests.TruncatesATitleThatCannotFit;
var
  Lines: TSegmentLines;
  I: Integer;
begin
  Lines := AsciiPanel('hi', 'a very long title').Render(MakeRenderOptions(12, cpNone, False));
  for I := 0 to High(Lines) do
    AssertEquals(12, SegmentLineWidth(Lines[I]));
end;

procedure TPanelTests.WithoutBorderOnlyPads;
var
  Panel: IPanel;
begin
  Panel := NewPanel(NewText('hi'), 'ignored');
  Panel.SetBorder(bkNone, PlainStyle);
  AssertEquals(' hi ', Plain(Panel, 80, True));
end;

procedure TPanelTests.UsesRoundedUnicodeByDefault;
var
  Output: string;
begin
  Output := Plain(NewPanel(NewText('hi'), ''), 80, True);
  AssertEquals(EncodeUtf8($256D), Copy(Output, 1, 3));
  Output := Plain(NewPanel(NewText('hi'), ''), 80, False);
  AssertEquals('+----+', Copy(Output, 1, 6));
end;

procedure TPanelTests.MeasuresContentPlusChrome;
var
  Measured: TMeasurement;
begin
  Measured := AsciiPanel('hello world', '').Measure(80);
  AssertEquals(5 + 4, Measured.Minimum);
  AssertEquals(11 + 4, Measured.Maximum);
  Measured := AsciiPanel('hello world', '').Measure(8);
  AssertEquals(8, Measured.Maximum);
end;

procedure TPanelTests.PanelsNest;
var
  Inner, Outer: IPanel;
begin
  Inner := AsciiPanel('x', '');
  Outer := NewPanel(Inner, '');
  Outer.SetBorder(bkAscii, PlainStyle);
  AssertEquals(
    Join(['+-------+',
          '| +---+ |',
          '| | x | |',
          '| +---+ |',
          '+-------+']),
    Plain(Outer, 80, True));
end;

{ TRuleTests }

procedure TRuleTests.DrawsAPlainLine;
begin
  AssertEquals('-----', Plain(NewRule('', PlainStyle), 5, False));
end;

procedure TRuleTests.PutsTheTitleOnTheLeft;
begin
  AssertEquals('-- Title ---', Plain(NewRule('Title', PlainStyle), 12, False));
end;

procedure TRuleTests.UsesBoxDrawingWithUnicode;
var
  Output: string;
begin
  Output := Plain(NewRule('', PlainStyle), 3, True);
  AssertEquals(EncodeUtf8($2500) + EncodeUtf8($2500) + EncodeUtf8($2500), Output);
end;

procedure TRuleTests.NeverExceedsTheWidth;
var
  Width: Integer;
begin
  for Width := 1 to 14 do
    AssertEquals(Width, TextWidth(Plain(NewRule('a long rule title', PlainStyle), Width, False)));
end;

initialization
  RegisterTest(TPanelTests);
  RegisterTest(TRuleTests);

end.
