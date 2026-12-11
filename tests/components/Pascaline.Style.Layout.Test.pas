unit Pascaline.Style.Layout.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Core.Style,
  Pascaline.Core.Segment, Pascaline.Core.Render, Pascaline.Style.Layout;

type
  TStackTests = class(TTestCase)
  published
    procedure SeparatesItemsWithTheGap;
    procedure NeedsNoGapWhenZero;
    procedure SkipsItemsWithoutLines;
    procedure MeasuresTheWidestItem;
  end;

  TPrefixTests = class(TTestCase)
  published
    procedure PrefixesFirstAndFollowingLines;
    procedure PadsPrefixesToTheSameWidth;
    procedure ShowsThePrefixOfEmptyContent;
    procedure MeasuresContentPlusPrefix;
  end;

implementation

function Plain(const Renderable: IRenderable; Width: Integer): string;
begin
  Result := RenderToString(Renderable, MakeRenderOptions(Width, cpNone, False));
end;

function Prefix(const Value: string): TSegmentLine;
begin
  Result := nil;
  AddSegment(Result, MakeSegment(Value, PlainStyle));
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

procedure TStackTests.SeparatesItemsWithTheGap;
var
  Stack: IStack;
begin
  Stack := NewStack(1);
  Stack.Add(NewText('a'));
  Stack.Add(NewText('b'));
  AssertEquals(Join(['a', '', 'b']), Plain(Stack, 80));
end;

procedure TStackTests.NeedsNoGapWhenZero;
var
  Stack: IStack;
begin
  Stack := NewStack(0);
  Stack.Add(NewText('a'));
  Stack.Add(NewText('b'));
  AssertEquals(Join(['a', 'b']), Plain(Stack, 80));
end;

procedure TStackTests.SkipsItemsWithoutLines;
var
  Stack: IStack;
begin
  Stack := NewStack(1);
  Stack.Add(NewText('a'));
  Stack.Add(NewStack(0));      // renders nothing
  Stack.Add(NewText('b'));
  AssertEquals(Join(['a', '', 'b']), Plain(Stack, 80));
end;

procedure TStackTests.MeasuresTheWidestItem;
var
  Stack: IStack;
  Measured: TMeasurement;
begin
  Stack := NewStack(1);
  Stack.Add(NewText('aaa bb'));
  Stack.Add(NewText('c'));
  Measured := Stack.Measure(80);
  AssertEquals(3, Measured.Minimum);
  AssertEquals(6, Measured.Maximum);
end;

procedure TPrefixTests.PrefixesFirstAndFollowingLines;
begin
  AssertEquals(Join(['- aa', '  bb']),
    Plain(NewPrefixed(NewText('aa bb'), Prefix('- '), Prefix('  ')), 6));
end;

procedure TPrefixTests.PadsPrefixesToTheSameWidth;
begin
  AssertEquals(Join(['>a', ' b']),
    Plain(NewPrefixed(NewText('a b'), Prefix('>'), Prefix('')), 2));
end;

procedure TPrefixTests.ShowsThePrefixOfEmptyContent;
begin
  AssertEquals('- ', Plain(NewPrefixed(NewStack(0), Prefix('- '), Prefix('  ')), 20));
end;

procedure TPrefixTests.MeasuresContentPlusPrefix;
var
  Measured: TMeasurement;
begin
  Measured := NewPrefixed(NewText('hello world'), Prefix('- '), Prefix('  ')).Measure(80);
  AssertEquals(7, Measured.Minimum);
  AssertEquals(13, Measured.Maximum);
end;

initialization
  RegisterTest(TStackTests);
  RegisterTest(TPrefixTests);

end.
