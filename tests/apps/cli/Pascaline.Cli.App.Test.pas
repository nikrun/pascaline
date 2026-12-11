unit Pascaline.Cli.App.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Core.Render,
  Pascaline.Style.Theme, Pascaline.Cli.Command, Pascaline.Cli.App, Pascaline.Cli.TestKit;

type
  TAppTests = class(TTestCase)
  private
    FApp: TCliApp;
    FSink: TBufferSink;
    FSinkLifetime: ICliSink;
    FOptions: TRenderOptions;
    function Invoke(const Items: array of string): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CallsTheHandlerWithFlagsAndArguments;
    procedure ReadsPersistentFlagsInHandlers;
    procedure PrintsTheVersion;
    procedure ShowsHelpForTheHelpCommandAndFlags;
    procedure ListsBuiltInCommandsInTheRootHelp;
    procedure ReportsUnknownHelpTopics;
    procedure ShowsHelpForCommandsWithoutHandler;
    procedure ReportsUsageErrorsWithSuggestionAndHint;
    procedure EmitsRenderablesForHumans;
    procedure TurnsExceptionsIntoErrors;
    procedure LetsTheCallerDecideWhatAnExceptionMeans;
    procedure ExposesPassThroughArgumentsToHandlers;
    procedure LetsTheCallerDecideHowUsageErrorsAreReported;
    procedure GeneratesCompletionScripts;
    procedure RejectsUnknownShells;
    procedure ChecksArgumentsOfBuiltInCommands;
    procedure KeepsHandlersTheCallerAlreadyDefined;
  end;

  TBufferSinkTests = class(TTestCase)
  published
    procedure CollectsOutputAndErrorsSeparately;
  end;

implementation

function WithLineEnding(Value: string): string;
begin
  Result := Value + LineEnding;
end;

procedure TAppTests.SetUp;
begin
  FApp := TCliApp.Create(BuildSampleTree, PlainTheme);
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;
  FOptions := MakeRenderOptions(80, cpNone, False);
  FOptions.Unicode := False;
end;

procedure TAppTests.TearDown;
begin
  FSinkLifetime := nil;
  FApp.Free;
end;

function TAppTests.Invoke(const Items: array of string): Integer;
begin
  Result := FApp.Execute(Args(Items), FOptions, FSinkLifetime);
end;

procedure TAppTests.CallsTheHandlerWithFlagsAndArguments;
begin
  AssertEquals(0, Invoke(['build', '-p', 'release', 'src']));
  AssertEquals(WithLineEnding('build profile=release jobs=1 clean=False verbose=False path=src'), FSink.Output);
  AssertEquals('', FSink.Errors);
end;

procedure TAppTests.ReadsPersistentFlagsInHandlers;
begin
  AssertEquals(0, Invoke(['--verbose', 'build', '--clean', '--jobs=3']));
  AssertEquals(WithLineEnding('build profile=debug jobs=3 clean=True verbose=True path=-'), FSink.Output);
end;

procedure TAppTests.PrintsTheVersion;
begin
  AssertEquals(0, Invoke(['--version']));
  AssertEquals(WithLineEnding('nik 1.2.3'), FSink.Output);
end;

procedure TAppTests.ShowsHelpForTheHelpCommandAndFlags;
var
  FromFlag, FromCommand: string;
begin
  AssertEquals(0, Invoke(['sdk', 'install', '--help']));
  FromFlag := FSink.Output;
  AssertTrue(Pos('nik sdk install <version> [--flags]', FromFlag) > 0);

  FSinkLifetime := nil;
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;
  AssertEquals(0, Invoke(['help', 'sdk', 'install']));
  FromCommand := FSink.Output;
  AssertEquals(FromFlag, FromCommand);
end;

procedure TAppTests.ListsBuiltInCommandsInTheRootHelp;
begin
  AssertEquals(0, Invoke([]));
  AssertTrue(Pos('Help about any command', FSink.Output) > 0);
  AssertTrue(Pos('Generate shell completion scripts', FSink.Output) > 0);
end;

procedure TAppTests.ReportsUnknownHelpTopics;
begin
  AssertEquals(ExitUsage, Invoke(['help', 'nope']));
  AssertEquals('', FSink.Output);
  AssertTrue(Pos('unknown help topic "nope"', FSink.Errors) > 0);
end;

procedure TAppTests.ShowsHelpForCommandsWithoutHandler;
begin
  AssertEquals(0, Invoke(['sdk']));
  AssertTrue(Pos('nik sdk <command> [--flags]', FSink.Output) > 0);
  AssertEquals('', FSink.Errors);
end;

procedure TAppTests.ReportsUsageErrorsWithSuggestionAndHint;
begin
  AssertEquals(ExitUsage, Invoke(['biuld']));
  AssertEquals('', FSink.Output);
  AssertEquals(
    Join(['error: unknown command "biuld" for "nik"',
          'Did you mean "build"?',
          'Run "nik --help" for usage.']) + LineEnding,
    FSink.Errors);
end;

procedure TAppTests.EmitsRenderablesForHumans;
begin
  AssertEquals(0, Invoke(['sdk', 'list']));
  AssertEquals(Join(['Name   Version', 'alpha  3.2.2', 'beta   3.3.1']) + LineEnding, FSink.Output);
  AssertEquals(0, Invoke(['sdk', 'ls']));
  AssertEquals(2 * Length(Join(['Name   Version', 'alpha  3.2.2', 'beta   3.3.1']) + LineEnding), Length(FSink.Output));
end;

procedure TAppTests.TurnsExceptionsIntoErrors;
begin
  AssertEquals(ExitFailure, Invoke(['boom']));
  AssertEquals('', FSink.Output);
  AssertEquals('error: kaboom' + LineEnding, FSink.Errors);
end;

function PassThroughHandler(Context: TCommandContext): Integer;
begin
  Context.WriteLine(IntToStr(Length(Context.Args)) + ':' + IntToStr(Length(Context.PassThroughArgs)) +
    ':' + Context.PassThroughArgs[0]);
  Result := 0;
end;

procedure TAppTests.ExposesPassThroughArgumentsToHandlers;
var
  Command: TCommand;
begin
  Command := FApp.Root.AddCommand(TCommand.Create('exec', 'Starts a program'));
  Command.PassThrough := True;
  Command.AddArgument('file', 'Program', False, False);
  Command.Handler := @PassThroughHandler;
  AssertEquals(0, Invoke(['exec', 'tool', '--', '--flag', 'x']));
  AssertEquals(WithLineEnding('1:2:--flag'), FSink.Output);
end;

function ReportCode42(Context: TCommandContext; Error: Exception): Integer;
begin
  Context.WriteErrorLine('custom: ' + Error.Message);
  Result := 42;
end;

procedure TAppTests.LetsTheCallerDecideWhatAnExceptionMeans;
begin
  FApp.OnException := @ReportCode42;
  AssertEquals(42, Invoke(['boom']));
  AssertEquals('custom: kaboom' + LineEnding, FSink.Errors);
end;

function ReportUsageAsOutput(Parsed: TParseResult; const Options: TRenderOptions;
  const Sink: ICliSink): Integer;
begin
  Sink.WriteOut('usage: ' + Parsed.ErrorMessage + ' / ' + Parsed.Suggestion + LineEnding);
  Result := 7;
end;

procedure TAppTests.LetsTheCallerDecideHowUsageErrorsAreReported;
begin
  FApp.OnUsageError := @ReportUsageAsOutput;
  AssertEquals(7, Invoke(['bild']));
  AssertEquals('usage: unknown command "bild" for "nik" / build' + LineEnding, FSink.Output);
  AssertEquals('', FSink.Errors);
end;

procedure TAppTests.GeneratesCompletionScripts;
begin
  AssertEquals(0, Invoke(['completion', 'bash']));
  AssertTrue(Pos('complete -F _nik nik', FSink.Output) > 0);
  AssertTrue(Pos('completion', FSink.Output) > 0);
end;

procedure TAppTests.RejectsUnknownShells;
begin
  AssertEquals(ExitUsage, Invoke(['completion', 'tcsh']));
  AssertTrue(Pos('unknown shell "tcsh"', FSink.Errors) > 0);
end;

procedure TAppTests.ChecksArgumentsOfBuiltInCommands;
begin
  AssertEquals(ExitUsage, Invoke(['completion']));
  AssertTrue(Pos('missing required argument <shell>', FSink.Errors) > 0);
end;

procedure TAppTests.KeepsHandlersTheCallerAlreadyDefined;
var
  Root: TCommand;
  App: TCliApp;
  Count: Integer;
begin
  Root := TCommand.Create('tool', 'A tool');
  Root.AddCommand(TCommand.Create('help', 'My own help'));
  Root.AddCommand(TCommand.Create('completion', 'My own completion'));
  App := TCliApp.Create(Root, PlainTheme);
  try
    Count := Root.ChildCount;
    AssertEquals(2, Count);
    AssertEquals('My own help', Root.FindChild('help').Summary);
  finally
    App.Free;
  end;
end;

{ TBufferSinkTests }

procedure TBufferSinkTests.CollectsOutputAndErrorsSeparately;
var
  Sink: TBufferSink;
  Lifetime: ICliSink;
begin
  Sink := TBufferSink.Create;
  Lifetime := Sink;
  Lifetime.WriteOut('a');
  Lifetime.WriteErr('x');
  Lifetime.WriteOut('b');
  AssertEquals('ab', Sink.Output);
  AssertEquals('x', Sink.Errors);
end;

initialization
  RegisterTest(TAppTests);
  RegisterTest(TBufferSinkTests);

end.
