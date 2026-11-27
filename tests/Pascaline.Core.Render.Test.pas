unit Pascaline.Core.Render.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Core.Style,
  Pascaline.Core.Segment, Pascaline.Core.Render;

type
  TMeasureTests = class(TTestCase)
  published
    procedure MeasuresWordsAndLines;
    procedure MeasuresMultipleLines;
    procedure MeasuresEmptyText;
    procedure MeasuresWideCharacters;
  end;

  TRenderTests = class(TTestCase)
  published
    procedure BuildsOptions;
    procedure DerivesOptionsFromCapabilities;
    procedure WrapsTextToTheWidth;
    procedure AppliesTheStyle;
    procedure ClampsMeasurementToMaxWidth;
  end;

implementation

const
  Esc = #27;

{ TMeasureTests }

procedure TMeasureTests.MeasuresWordsAndLines;
var
  Measured: TMeasurement;
begin
  Measured := MeasureText('hello wide world');
  AssertEquals(5, Measured.Minimum);
  AssertEquals(16, Measured.Maximum);
end;

procedure TMeasureTests.MeasuresMultipleLines;
var
  Measured: TMeasurement;
begin
  Measured := MeasureText('ab'#10'cdef');
  AssertEquals(4, Measured.Minimum);
  AssertEquals(4, Measured.Maximum);
end;

procedure TMeasureTests.MeasuresEmptyText;
var
  Measured: TMeasurement;
begin
  Measured := MeasureText('');
  AssertEquals(0, Measured.Minimum);
  AssertEquals(0, Measured.Maximum);
end;

procedure TMeasureTests.MeasuresWideCharacters;
var
  Measured: TMeasurement;
begin
  Measured := MeasureText(#$E6#$97#$A5#$E6#$9C#$AC' a');   // two wide characters, space, a
  AssertEquals(4, Measured.Minimum);
  AssertEquals(6, Measured.Maximum);
end;

{ TRenderTests }

procedure TRenderTests.BuildsOptions;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(0, cpAnsi256, True);
  AssertEquals(1, Options.Width);
  AssertTrue(Options.Profile = cpAnsi256);
  AssertTrue(Options.Hyperlinks);
  AssertTrue(Options.Unicode);
end;

procedure TRenderTests.DerivesOptionsFromCapabilities;
var
  Caps: TTermCapabilities;
  Options: TRenderOptions;
begin
  Caps.Stream := tsStdOut;
  Caps.IsTerminal := True;
  Caps.ColorProfile := cpTrueColor;
  Caps.Width := 100;
  Caps.Height := 30;
  Caps.Hyperlinks := True;
  Caps.Unicode := False;
  Options := RenderOptionsFor(Caps);
  AssertEquals(100, Options.Width);
  AssertTrue(Options.Profile = cpTrueColor);
  AssertTrue(Options.Hyperlinks);
  AssertFalse(Options.Unicode);
end;

procedure TRenderTests.WrapsTextToTheWidth;
var
  Renderable: IRenderable;
  Lines: TSegmentLines;
  Options: TRenderOptions;
begin
  Renderable := NewText('hello world');
  Options := MakeRenderOptions(5, cpNone, False);
  Lines := Renderable.Render(Options);
  AssertEquals(2, Length(Lines));
  AssertEquals('hello', Lines[0][0].Text);
  AssertEquals('world', Lines[1][0].Text);
  AssertEquals('hello' + LineEnding + 'world', RenderToString(Renderable, Options));
end;

procedure TRenderTests.AppliesTheStyle;
var
  Renderable: IRenderable;
begin
  Renderable := NewStyledText('hi', MakeStyle(ColorIndexed(AnsiRed), ColorDefault, []));
  AssertEquals(Esc + '[31mhi' + Esc + '[0m',
    RenderToString(Renderable, MakeRenderOptions(80, cpAnsi16, False)));
  AssertEquals('hi', RenderToString(Renderable, MakeRenderOptions(80, cpNone, False)));
end;

procedure TRenderTests.ClampsMeasurementToMaxWidth;
var
  Measured: TMeasurement;
begin
  Measured := NewText('aaaa bbbb').Measure(6);
  AssertEquals(4, Measured.Minimum);
  AssertEquals(6, Measured.Maximum);
  Measured := NewText('aaaaaaaaaa').Measure(6);
  AssertEquals(6, Measured.Minimum);
  AssertEquals(6, Measured.Maximum);
end;

initialization
  RegisterTest(TMeasureTests);
  RegisterTest(TRenderTests);

end.
