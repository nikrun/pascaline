program probe;

{$mode objfpc}{$H+}

uses
  SysUtils, Pascaline.Term;

procedure Show(AStream: TTermStream; const ALabel: string);
var
  C: TTermCapabilities;
begin
  C := DetectCapabilities(AStream);
  WriteLn(Format('%-7s terminal=%-5s color=%-9s size=%dx%d hyperlinks=%-5s unicode=%s',
    [ALabel, BoolToStr(C.IsTerminal, True), ColorProfileName(C.ColorProfile),
     C.Width, C.Height, BoolToStr(C.Hyperlinks, True), BoolToStr(C.Unicode, True)]));
end;

begin
  EnableUtf8Output;
  Show(tsStdIn, 'stdin');
  Show(tsStdOut, 'stdout');
  Show(tsStdErr, 'stderr');
end.
