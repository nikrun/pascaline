{
  Pascaline.Cli.App - runs a command tree as a program.

  Execute parses the arguments, shows help or the version when asked, reports
  usage mistakes with a hint and, when there is a close match, a suggestion,
  and otherwise calls the handler of the selected command. Built in: the
  `help` command, `--help` / `-h`, `--version` / `-V` (when the root has a
  version) and a `completion` command.

  Output goes through an ICliSink, so a whole program can be run and checked
  in a test. Run does the same with the real command line and the console.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Cli.App;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Pascaline.Text, Pascaline.Core.Render, Pascaline.Style.Theme, Pascaline.Cli.Command;

const
  ExitOk = 0;      // Process exit code for successful execution
  ExitFailure = 1; // Process exit code for runtime/handler errors
  ExitUsage = 2;   // Process exit code for command-line usage errors

type
  { In-memory `ICliSink` that captures stdout and stderr strings for testing. }
  TBufferSink = class(TInterfacedObject, ICliSink)
  private
    FOutput: string;
    FErrors: string;
  public
    { Appends `Value` to `Output`. }
    procedure WriteOut(const Value: string);
    { Appends `Value` to `Errors`. }
    procedure WriteErr(const Value: string);
    { Accumulated standard output written through `WriteOut`. }
    property Output: string read FOutput;
    { Accumulated standard error output written through `WriteErr`. }
    property Errors: string read FErrors;
  end;

  { Hook called when a command handler raises an `Exception`. Should report
    `Error` through `Context` and return the desired exit code. When unassigned,
    `TCliApp` prints `error: <message>` and returns `ExitFailure`. }
  TExceptionHandler = function(Context: TCommandContext; Error: Exception): Integer;

  { Hook called when command-line parsing fails (`Parsed.Error <> peNone`).
    Should report the error to `Sink` using `Options` and return the exit code.
    When unassigned, `TCliApp` prints the error, suggestion, and help hint and
    returns `ExitUsage`. }
  TUsageErrorHandler = function(Parsed: TParseResult; const Options: TRenderOptions; const Sink: ICliSink): Integer;

  { Top-level CLI application runner wrapping a `TCommand` tree.

    Automatically adds built-in `help` and `completion` subcommands (unless
    already defined), handles `--help` / `-h` and `--version` / `-V`, formats
    usage errors with suggestions, and dispatches command handlers.

    ```pascal
    App := TCliApp.Create(Root, DefaultTheme);
    try
      ExitCode := App.Run;
    finally
      App.Free;
    end;
    ``` }
  TCliApp = class
  private
    FRoot: TCommand;
    FTheme: TTheme;
    FOnException: TExceptionHandler;
    FOnUsageError: TUsageErrorHandler;
    procedure ReportUsageError(const Command: TCommand; const Message, Suggestion: string; const Options: TRenderOptions; const Sink: ICliSink);
  public
    { Creates the application for `Root` and `Theme`, adding built-in `help`
      and `completion` commands if they are not already present.

      **Ownership:** Takes ownership of `Root` and frees it on `Destroy`. }
    constructor Create(Root: TCommand; const Theme: TTheme);
    { Frees the `Root` command tree. }
    destructor Destroy; override;

    { Parses `Args` and executes the matched command writing through `Sink`
      with `Options`.

      Execution flow:
      * On parse error: invokes `OnUsageError` or prints error + suggestion + help hint (`ExitUsage`).
      * On `--version` / `-V`: prints `<root> <version>` (`ExitOk`).
      * On `--help` / `-h` or missing `Handler`: prints generated help (`ExitOk`).
      * Otherwise calls `Handler(Context)`, catching exceptions via `OnException` or `Context.EmitError` (`ExitFailure`). }
    function Execute(const Args: TTextLines; const Options: TRenderOptions;
      const Sink: ICliSink): Integer;

    { Enables UTF-8 output, detects `tsStdOut` terminal capabilities, reads
      process arguments (`ParamStr`), and runs `Execute` against the console.
      Returns the resulting exit code. }
    function Run: Integer;

    { Root `TCommand` owned by this application. }
    property Root: TCommand read FRoot;
    { Semantic `TTheme` used for help pages and error output. }
    property Theme: TTheme read FTheme;
    { Optional custom handler for exceptions raised inside command handlers. }
    property OnException: TExceptionHandler read FOnException write FOnException;
    { Optional custom handler for command-line parse and usage errors. }
    property OnUsageError: TUsageErrorHandler read FOnUsageError write FOnUsageError;
  end;

{ Creates a `completion <shell>` command (`bash`, `zsh`, `fish`, or `powershell`)
  that generates shell completions for `Context.Command.Root`. Can be mounted
  anywhere in a command tree (for example under an `export` command when
  `Root.CompletionOptions.DisableDefaultCommand` is `True`). }
function NewCompletionCommand: TCommand;

implementation

uses
  Pascaline.Term, Pascaline.Core.Style, Pascaline.Cli.Parser, Pascaline.Cli.Help,
  Pascaline.Cli.Completion, Pascaline.Cli.Json;

type
  TConsoleSink = class(TInterfacedObject, ICliSink)
  public
    procedure WriteOut(const Value: string);
    procedure WriteErr(const Value: string);
  end;

procedure TBufferSink.WriteOut(const Value: string);
begin
  FOutput := FOutput + Value;
end;

procedure TBufferSink.WriteErr(const Value: string);
begin
  FErrors := FErrors + Value;
end;

procedure TConsoleSink.WriteOut(const Value: string);
begin
  Write(Value);
end;

procedure TConsoleSink.WriteErr(const Value: string);
begin
  Write(ErrOutput, Value);
end;

function HelpHandler(Context: TCommandContext): Integer;
var
  Target, Child: TCommand;
  Topic: THelpTopic;
  I: Integer;
begin
  Target := Context.Command.Root;
  for I := 0 to High(Context.Args) do
  begin
    Child := Target.FindChild(Context.Args[I]);
    if Child <> nil then
    begin
      Target := Child;
      Continue;
    end;
    if I = 0 then
    begin
      Topic := Target.FindTopic(Context.Args[0]);
      if Topic <> nil then
      begin
        if Assigned(Topic.Handler) then
          Exit(Topic.Handler(Context));
        if Length(Context.Args) > 1 then
        begin
          Context.EmitError('unknown help topic "' + Context.Args[1] + '"');
          Exit(ExitUsage);
        end;
        if Context.FlagBool('json') then
          Context.WriteLine(ExportTopicJson(Topic))
        else
          Context.WriteLine(RenderToString(NewTopicHelp(Topic, Context.Theme), Context.Options));
        Exit(ExitOk);
      end;
    end;
    Context.EmitError('unknown help topic "' + Context.Args[I] + '"');
    Exit(ExitUsage);
  end;
  if Context.FlagBool('json') then
    Context.WriteLine(ExportCommandJson(Target))
  else
    Context.WriteLine(RenderToString(NewHelp(Target, Context.Theme), Context.Options));
  Result := ExitOk;
end;

function CompletionHandler(Context: TCommandContext): Integer;
var
  Shell: TShell;
begin
  if not TryParseShell(Context.Args[0], Shell) then
  begin
    Context.EmitError('unknown shell "' + Context.Args[0] + '" (use bash, zsh, fish or powershell)');
    Exit(ExitUsage);
  end;
  Context.WriteLine(GenerateCompletion(Context.Command.Root, Shell));
  Result := ExitOk;
end;

function NewCompletionCommand: TCommand;
begin
  Result := TCommand.Create('completion', 'Generate shell completion scripts');
  Result.Description :=
    'Generates a completion script for your shell (`bash`, `zsh`, `fish` or `powershell`).';
  Result.AddArgument('shell', 'bash, zsh, fish or powershell', True, False);
  Result.Handler := @CompletionHandler;
end;

{ TCliApp }

constructor TCliApp.Create(Root: TCommand; const Theme: TTheme);
var
  HelpCommand, CompletionCommand: TCommand;
begin
  inherited Create;
  FRoot := Root;
  FTheme := Theme;

  if FRoot.FindChild('help') = nil then
  begin
    HelpCommand := FRoot.AddCommand(TCommand.Create('help', 'Help about any command'));
    HelpCommand.AddArgument('command', 'The command to show help for', False, True);
    HelpCommand.AddFlag(BoolFlag('json', #0, 'Output command metadata as JSON'));
    HelpCommand.Handler := @HelpHandler;
  end;

  if (not FRoot.CompletionOptions.DisableDefaultCommand) and
     (FRoot.FindChild('completion') = nil) then
  begin
    CompletionCommand := FRoot.AddCommand(NewCompletionCommand);
    CompletionCommand.Description :=
      'Generates a completion script for your shell. Load it from your shell profile, ' +
      'for example `source <(' + FRoot.Name + ' completion bash)`.';
    CompletionCommand.Hidden := FRoot.CompletionOptions.HiddenDefaultCommand;
  end;
end;

destructor TCliApp.Destroy;
begin
  FRoot.Free;
  inherited Destroy;
end;

procedure TCliApp.ReportUsageError(const Command: TCommand; const Message, Suggestion: string;
  const Options: TRenderOptions; const Sink: ICliSink);
var
  Combined: string;
begin
  Combined := Message;
  if Suggestion <> '' then
    Combined := Combined + #10'Did you mean "' + Suggestion + '"?';
  Sink.WriteErr(RenderToString(
    NewStyledText('error: ' + Combined, ThemeStyle(FTheme, trError)), Options) + LineEnding);
  Sink.WriteErr(RenderToString(NewStyledText(
    'Run "' + Command.Path + ' --help" for usage.', ThemeStyle(FTheme, trMuted)), Options) + LineEnding);
end;

function TCliApp.Execute(const Args: TTextLines; const Options: TRenderOptions;
  const Sink: ICliSink): Integer;
var
  Parsed: TParseResult;
  Context: TCommandContext;
begin
  Parsed := ParseCommandLine(FRoot, Args);
  try
    if Parsed.Error <> peNone then
    begin
      if Assigned(FOnUsageError) then
        Exit(FOnUsageError(Parsed, Options, Sink));
      ReportUsageError(Parsed.Command, Parsed.ErrorMessage, Parsed.Suggestion, Options, Sink);
      Exit(ExitUsage);
    end;

    if Parsed.VersionRequested then
    begin
      Sink.WriteOut(FRoot.Name + ' ' + FRoot.Version + LineEnding);
      Exit(ExitOk);
    end;

    if Parsed.HelpRequested or (not Assigned(Parsed.Command.Handler)) then
    begin
      Sink.WriteOut(RenderToString(NewHelp(Parsed.Command, FTheme), Options) + LineEnding);
      Exit(ExitOk);
    end;

    Context := TCommandContext.Create(Parsed, Sink, FTheme, Options);
    try
      try
        Result := Parsed.Command.Handler(Context);
      except
        on E: Exception do
          if Assigned(FOnException) then
            Result := FOnException(Context, E)
          else
          begin
            Context.EmitError(E.Message);
            Result := ExitFailure;
          end;
      end;
    finally
      Context.Free;
    end;
  finally
    Parsed.Free;
  end;
end;

function TCliApp.Run: Integer;
var
  Args: TTextLines;
  I: Integer;
  Caps: TTermCapabilities;
  Options: TRenderOptions;
begin
  EnableUtf8Output;
  Caps := DetectCapabilities(tsStdOut);
  Options := RenderOptionsFor(Caps);

  Args := nil;
  SetLength(Args, ParamCount);
  for I := 1 to ParamCount do
    Args[I - 1] := ParamStr(I);

  Result := Execute(Args, Options, TConsoleSink.Create);
end;

end.
