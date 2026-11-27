program Runner;

{$mode objfpc}{$H+}

uses
  Classes, consoletestrunner, Pascaline.Text.Tests;

type
  TRunner = class(TTestRunner)
  end;

var
  App: TRunner;

begin
  App := TRunner.Create(nil);
  App.Initialize;
  App.Title := 'Pascaline.Text tests';
  App.Run;
  App.Free;
end.
