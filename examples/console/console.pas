program console;

{$mode objfpc}{$H+}

uses
  SysUtils, Pascaline.Core.Render, Pascaline.Style.Theme, Pascaline.Style.Panel,
  Pascaline.Console, Pascaline.Console.Spinner, Pascaline.Console.Progress;

var
  Con: TConsole;
  Spin: TSpinner;
  Prog: TProgress;
  Panel: IPanel;
  I: Integer;
begin
  Con := NewConsole;
  try
    Con.WriteLineStyled('Nikrun Console Layer Demo', trHeading);
    Con.WriteLine;

    Spin := TSpinner.Create(Con, 'Synthesizing build plan', skPulse);
    try
      Spin.Start;
      for I := 1 to 32 do
      begin
        Sleep(80);
        Spin.Tick;
      end;
      Spin.Succeed('Build plan ready');
    finally
      Spin.Free;
    end;

    Spin := TSpinner.Create(Con, 'Resolving offline cache');
    try
      Spin.Start;
      for I := 1 to 15 do
      begin
        Sleep(80);
        Spin.Tick;
      end;
      Spin.Succeed('Offline cache verified');
    finally
      Spin.Free;
    end;

    Prog := TProgress.Create(Con, 100, 'Compiling');
    try
      Prog.Bar.SetBarWidth(24);
      Prog.Start;
      for I := 1 to 20 do
      begin
        Sleep(65);
        Prog.Update(I * 5);
      end;
      Prog.Complete('Built target cleanly');
    finally
      Prog.Free;
    end;

    Con.WriteLine;
    Panel := NewPanel(NewStyledText('Ready to ship.', ThemeStyle(Con.Theme, trSuccess)), 'Status');
    Con.Render(Panel);
  finally
    Con.Free;
  end;
end.
