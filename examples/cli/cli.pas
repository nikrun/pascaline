program cli;

{$mode objfpc}{$H+}

uses
  SysUtils, Pascaline.Core.Render, Pascaline.Style.Theme, Pascaline.Style.Table,
  Pascaline.Markdown, Pascaline.Cli.Command, Pascaline.Cli.App;

function HelloHandler(Context: TCommandContext): Integer;
var
  Greeting: string;
  I: Integer;
begin
  Greeting := 'Hello, ' + Context.Args[0] + '!';
  if Context.FlagBool('shout') then
    Greeting := UpperCase(Greeting);
  for I := 1 to Context.FlagInteger('times') do
    Context.WriteLine(Greeting);
  Result := 0;
end;

function ListHandler(Context: TCommandContext): Integer;
var
  Table: ITable;
begin
  Table := NewTable;
  Table.AddColumn('LANGUAGE', caLeft);
  Table.AddColumn('GREETING', caLeft);
  Table.SetHeaderStyle(ThemeStyle(Context.Theme, trHeading));
  Table.SetColumnStyle(0, ThemeStyle(Context.Theme, trPrimary));
  Table.AddRow(['English', 'Hello']);
  Table.AddRow(['German', 'Hallo']);
  Table.AddRow(['Japanese', #$E3#$81#$93#$E3#$82#$93#$E3#$81#$AB#$E3#$81#$A1#$E3#$81#$AF]);
  Context.Emit(Table);
  Result := 0;
end;

function NotesHandler(Context: TCommandContext): Integer;
begin
  Context.Emit(NewMarkdown(
    '## Notes'#10#10 +
    'Help pages, completion and parsing all come from **one command tree**.'#10#10 +
    '- run `greet --help` for the overview'#10 +
    '- run `greet completion powershell` to get tab completion'#10, Context.Theme));
  Result := 0;
end;

function BuildGreet: TCommand;
var
  Shout, Times: TFlagSpec;
  Hello, List, Notes: TCommand;
begin
  Result := TCommand.Create('greet', 'A tiny greeting tool built with Pascaline');
  Result.Version := '0.1.0';
  Result.Description :=
    'Greets people in a few languages. Every part of this help page is **generated** ' +
    'from the command tree, and styled by the theme.';

  Hello := Result.AddCommand(TCommand.Create('hello', 'Greet someone'));
  Hello.Description := 'Prints a greeting for the given name.';
  Hello.Examples := '```'#10'greet hello World --shout --times 2'#10'```';
  Hello.AddArgument('name', 'Who to greet', True, False);
  Shout := BoolFlag('shout', 's', 'Greet loudly');
  Hello.AddFlag(Shout);
  Times := IntegerFlag('times', 't', 'count', 'How often to greet');
  Times.Default := '1';
  Hello.AddFlag(Times);
  Hello.Handler := @HelloHandler;

  List := Result.AddCommand(TCommand.Create('list', 'List the greetings'));
  List.SetAliases(['ls']);
  List.Handler := @ListHandler;

  Notes := Result.AddCommand(TCommand.Create('notes', 'Show the notes'));
  Notes.Group := 'Documentation';
  Notes.Stability := stBeta;
  Notes.Handler := @NotesHandler;
end;

var
  App: TCliApp;
  ExitCode: Integer;
begin
  App := TCliApp.Create(BuildGreet, DefaultTheme);
  try
    ExitCode := App.Run;
  finally
    App.Free;
  end;
  Halt(ExitCode);
end.
