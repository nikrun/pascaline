program pascaline_term_tests;

{$mode objfpc}{$H+}

uses
  Classes, consoletestrunner, Pascaline.Term.Tests;

type
  TRunner = class(TTestRunner)
  end;

var
  App: TRunner;

begin
  App := TRunner.Create(nil);
  App.Initialize;
  App.Title := 'Pascaline.Term tests';
  App.Run;
  App.Free;
end.
