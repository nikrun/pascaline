unit Pascaline.Cli.App.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, fpcunit, testregistry,
  Pascaline.Term, Pascaline.Core.Render, Pascaline.Style.Theme,
  Pascaline.Cli.Command, Pascaline.Cli.App, Pascaline.Cli.Json,
  Pascaline.Cli.TestKit;

type
  TAppTests = class(TTestCase)
  private
    FApp: TCliApp;
    FSink: TBufferSink;
    FSinkLifetime: ICliSink;
    FOptions: TRenderOptions;
    FSavedCodePage: TSystemCodePage;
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
    procedure ExportsHelpAsJsonForRootAndSubcommand;
    procedure ConfiguresBuiltInCompletionAndMountedCompletionCommand;
    procedure RendersAndExportsHelpTopics;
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
  FSavedCodePage := DefaultSystemCodePage;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  SetMultiByteConversionCodePage(FSavedCodePage);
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

procedure TAppTests.ExportsHelpAsJsonForRootAndSubcommand;
var
  Doc, Cmd, HelpCmd, CompCmd: TJSONObject;
  Commands, InheritedFlags: TJSONArray;
  I: Integer;
  HasConfig, HasVerbose, HasJsonFlag: Boolean;
begin
  AssertEquals(ExitOk, Invoke(['help', '--json']));
  AssertEquals('', FSink.Errors);
  Doc := GetJSON(FSink.Output) as TJSONObject;
  try
    AssertEquals(CliJsonSchemaVersion, Doc.Integers['schemaVersion']);
    Cmd := Doc.Objects['command'];
    AssertEquals('nik', Cmd.Strings['name']);
    Commands := Cmd.Arrays['commands'];
    HelpCmd := nil;
    CompCmd := nil;
    for I := 0 to Commands.Count - 1 do
    begin
      if Commands.Objects[I].Strings['name'] = 'help' then
        HelpCmd := Commands.Objects[I];
      if Commands.Objects[I].Strings['name'] = 'completion' then
        CompCmd := Commands.Objects[I];
    end;
    AssertNotNull(HelpCmd);
    AssertNotNull(CompCmd);

    HasJsonFlag := False;
    for I := 0 to HelpCmd.Arrays['flags'].Count - 1 do
      if HelpCmd.Arrays['flags'].Objects[I].Strings['name'] = 'json' then
        HasJsonFlag := True;
    AssertTrue(HasJsonFlag);
  finally
    Doc.Free;
  end;

  FSinkLifetime := nil;
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;

  AssertEquals(ExitOk, Invoke(['help', 'sdk', 'install', '--json']));
  AssertEquals('', FSink.Errors);
  Doc := GetJSON(FSink.Output) as TJSONObject;
  try
    Cmd := Doc.Objects['command'];
    AssertEquals('nik sdk install', Cmd.Strings['path']);
    AssertEquals(1, Cmd.Arrays['arguments'].Count);
    AssertEquals('version', Cmd.Arrays['arguments'].Objects[0].Strings['name']);
    InheritedFlags := Cmd.Arrays['inheritedFlags'];
    HasConfig := False;
    HasVerbose := False;
    for I := 0 to InheritedFlags.Count - 1 do
    begin
      if InheritedFlags.Objects[I].Strings['name'] = 'config' then
        HasConfig := True;
      if InheritedFlags.Objects[I].Strings['name'] = 'verbose' then
        HasVerbose := True;
    end;
    AssertTrue(HasConfig);
    AssertTrue(HasVerbose);
  finally
    Doc.Free;
  end;
end;

function CustomTopicHandler(Context: TCommandContext): Integer;
var
  Section: string;
begin
  if Length(Context.Args) > 1 then
    Section := Context.Args[1]
  else
    Section := 'all';
  Context.WriteLine('topic=' + Context.Args[0] + ' section=' + Section +
    ' json=' + BoolToStr(Context.FlagBool('json'), True));
  Result := ExitOk;
end;

procedure TAppTests.ConfiguresBuiltInCompletionAndMountedCompletionCommand;
var
  Root, ExportCmd: TCommand;
  Opts: TCompletionOptions;
  App: TCliApp;
  Sink: TBufferSink;
  Lifetime: ICliSink;
begin
  Root := TCommand.Create('nik', 'Toolchain');
  Opts := Default(TCompletionOptions);
  Opts.DisableDefaultCommand := True;
  Root.CompletionOptions := Opts;
  ExportCmd := Root.AddCommand(TCommand.Create('export', 'Export files'));
  ExportCmd.AddCommand(NewCompletionCommand);

  App := TCliApp.Create(Root, PlainTheme);
  try
    AssertTrue(Root.FindChild('completion') = nil);
    Sink := TBufferSink.Create;
    Lifetime := Sink;
    AssertEquals(ExitOk, App.Execute(Args(['export', 'completion', 'bash']), FOptions, Lifetime));
    AssertTrue(Pos('complete -F _nik nik', Sink.Output) > 0);
    AssertTrue(Pos('export completion', Sink.Output) > 0);
  finally
    Lifetime := nil;
    App.Free;
  end;

  Root := TCommand.Create('nik', 'Toolchain');
  Opts := Default(TCompletionOptions);
  Opts.HiddenDefaultCommand := True;
  Root.CompletionOptions := Opts;
  App := TCliApp.Create(Root, PlainTheme);
  try
    AssertNotNull(Root.FindChild('completion'));
    AssertTrue(Root.FindChild('completion').Hidden);
    Sink := TBufferSink.Create;
    Lifetime := Sink;
    AssertEquals(ExitOk, App.Execute(Args(['--help']), FOptions, Lifetime));
    AssertEquals(0, Pos('Generate shell completion scripts', Sink.Output));
    AssertEquals(ExitOk, App.Execute(Args(['completion', 'bash']), FOptions, Lifetime));
    AssertTrue(Pos('complete -F _nik nik', Sink.Output) > 0);
  finally
    Lifetime := nil;
    App.Free;
  end;
end;

procedure TAppTests.RendersAndExportsHelpTopics;
var
  Topic, DynamicTopic: THelpTopic;
  Doc: TJSONObject;
begin
  Topic := FApp.Root.AddTopic(THelpTopic.Create('environment', 'Environment variables',
    'Set `NIKRUN_HOME` to override `~/.nikrun`.'));
  Topic.SetAliases(['env']);

  DynamicTopic := FApp.Root.AddTopic(THelpTopic.Create('manifest', 'Declarative nik.yaml reference'));
  DynamicTopic.SetAliases(['nik.yaml']);
  DynamicTopic.Handler := @CustomTopicHandler;

  AssertEquals(ExitOk, Invoke(['--help']));
  AssertTrue(Pos('HELP TOPICS', FSink.Output) > 0);
  AssertTrue(Pos('environment  Environment variables', FSink.Output) > 0);
  AssertTrue(Pos('manifest     Declarative nik.yaml reference', FSink.Output) > 0);
  AssertTrue(Pos('Use "nik help <topic>" for more information about a topic.', FSink.Output) > 0);

  FSinkLifetime := nil;
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;
  AssertEquals(ExitOk, Invoke(['help', 'env']));
  AssertTrue(Pos('NIKRUN_HOME', FSink.Output) > 0);

  FSinkLifetime := nil;
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;
  AssertEquals(ExitOk, Invoke(['help', 'environment', '--json']));
  Doc := GetJSON(FSink.Output) as TJSONObject;
  try
    AssertEquals('environment', Doc.Objects['topic'].Strings['name']);
    AssertEquals('Environment variables', Doc.Objects['topic'].Strings['summary']);
  finally
    Doc.Free;
  end;

  FSinkLifetime := nil;
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;
  AssertEquals(ExitUsage, Invoke(['help', 'environment', 'extra']));
  AssertTrue(Pos('unknown help topic "extra"', FSink.Errors) > 0);

  FSinkLifetime := nil;
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;
  AssertEquals(ExitOk, Invoke(['help', 'nik.yaml', 'build', '--json']));
  AssertEquals(WithLineEnding('topic=nik.yaml section=build json=True'), FSink.Output);

  FSinkLifetime := nil;
  FSink := TBufferSink.Create;
  FSinkLifetime := FSink;
  AssertEquals(ExitOk, Invoke(['help', '--json']));
  Doc := GetJSON(FSink.Output) as TJSONObject;
  try
    AssertEquals(2, Doc.Objects['command'].Arrays['topics'].Count);
  finally
    Doc.Free;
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
