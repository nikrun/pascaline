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
  ExitOk = 0;
  ExitFailure = 1;
  ExitUsage = 2;

type
  { Collects output in strings; for tests. }
  TBufferSink = class(TInterfacedObject, ICliSink)
  private
    FOutput: string;
    FErrors: string;
  public
    procedure WriteOut(const Value: string);
    procedure WriteErr(const Value: string);
    property Output: string read FOutput;
    property Errors: string read FErrors;
  end;

  { Decides what an exception in a handler means: report it (through Context) and
    return the exit code. Without one, the message is shown as "error: <message>"
    and the exit code is ExitFailure. }
  TExceptionHandler = function(Context: TCommandContext; Error: Exception): Integer;

  { Decides how a usage mistake (unknown command or flag, missing argument, ...) is
    reported and returns the exit code. Parsed.Error, ErrorMessage and Suggestion
    describe the mistake. Without one, it is shown as an error with a hint and the
    exit code is ExitUsage. }
  TUsageErrorHandler = function(Parsed: TParseResult; const Options: TRenderOptions; const Sink: ICliSink): Integer;

  TCliApp = class
  private
    FRoot: TCommand;
    FTheme: TTheme;
    FOnException: TExceptionHandler;
    FOnUsageError: TUsageErrorHandler;
    procedure ReportUsageError(const Command: TCommand; const Message, Suggestion: string; const Options: TRenderOptions; const Sink: ICliSink);
  public
    { Takes ownership of Root and adds the built in commands and flags to it. }
    constructor Create(Root: TCommand; const Theme: TTheme);
    destructor Destroy; override;

    function Execute(const Args: TTextLines; const Options: TRenderOptions;
      const Sink: ICliSink): Integer;

    { Runs with the process arguments on the console. Returns the exit code. }
    function Run: Integer;

    property Root: TCommand read FRoot;
    property Theme: TTheme read FTheme;
    property OnException: TExceptionHandler read FOnException write FOnException;
    property OnUsageError: TUsageErrorHandler read FOnUsageError write FOnUsageError;
  end;

implementation

uses
  Pascaline.Term, Pascaline.Core.Style, Pascaline.Cli.Parser, Pascaline.Cli.Help,
  Pascaline.Cli.Completion;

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
  Target: TCommand;
  I: Integer;
begin
  Target := Context.Command.Root;
  for I := 0 to High(Context.Args) do
  begin
    Target := Target.FindChild(Context.Args[I]);
    if Target = nil then
    begin
      Context.EmitError('unknown help topic "' + Context.Args[I] + '"');
      Exit(ExitUsage);
    end;
  end;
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
    HelpCommand.Handler := @HelpHandler;
  end;

  if FRoot.FindChild('completion') = nil then
  begin
    CompletionCommand := FRoot.AddCommand(TCommand.Create('completion',
      'Generate shell completion scripts'));
    CompletionCommand.Description :=
      'Generates a completion script for your shell. Load it from your shell profile, ' +
      'for example `source <(' + FRoot.Name + ' completion bash)`.';
    CompletionCommand.AddArgument('shell', 'bash, zsh, fish or powershell', True, False);
    CompletionCommand.Handler := @CompletionHandler;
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
  s: string;
begin
	s := 'Test';
  EnableUtf8Output;
  Caps := DetectCapabilities(tsStdOut);
  Options := RenderOptionsFor(Caps);

  Args := nil;
  SetLength(Args, ParamCount);
  for I := 1 to ParamCount do
    Args[I - 1] := ParamStr(I);

  Result := Execute(Args, Options, TConsoleSink.Create);
end;

procedure Demo;
var
  Text, Read, Result: string;   // Keywords als Bezeichner
begin
  Text := 'Zeile 1'#13#10'Zeile 2';
  Text := 'Don''t';
  Read := 'x';
  Result := Text;
end;

end.
