program probe;

{$mode objfpc}{$H+}

uses
  SysUtils, Pascaline.Term;

procedure Show(Stream: TTermStream; const Title: string);
var
  C: TTermCapabilities;
begin
  C := DetectCapabilities(Stream);
  WriteLn(Format('%-7s terminal=%-5s color=%-9s size=%dx%d hyperlinks=%-5s unicode=%s',
    [Title, BoolToStr(C.IsTerminal, True), ColorProfileName(C.ColorProfile),
     C.Width, C.Height, BoolToStr(C.Hyperlinks, True), BoolToStr(C.Unicode, True)]));
end;

begin
  EnableUtf8Output;
  Show(tsStdIn, 'stdin');
  Show(tsStdOut, 'stdout');
  Show(tsStdErr, 'stderr');
end.
