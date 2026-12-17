{
  Pascaline.Cli.Command - the declarative model of a command line interface.

  A program is a tree of commands. Each command has a name, a summary, a long
  description (Markdown), flags, positional arguments, examples and optionally
  a handler. Help pages, shell completion and argument parsing are all derived
  from this one tree, so they cannot disagree.

  The root command owns the tree: freeing it frees all sub commands.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Cli.Command;

{$mode objfpc}{$H+}

interface

uses
  Classes, Contnrs, Pascaline.Text, Pascaline.Core.Render, Pascaline.Style.Theme;

type
  { Value type accepted by a CLI flag. }
  TFlagKind = (
    fkBool,   // Boolean switch (`--flag`, `--flag=true|false`, or short cluster `-abc`)
    fkString, // String-valued option (`--flag value` or `--flag=value`)
    fkInteger // Integer-valued option validated as 32-bit signed integer
  );

  { Maturity badge shown next to a command in generated help output. }
  TStability = (
    stStable,      // Production-ready command (no badge shown)
    stBeta,        // Beta command (shown with `(BETA)`)
    stExperimental // Experimental command (shown with `(EXPERIMENTAL)`)
  );

  { Controls automatic registration of the built-in root `completion` subcommand by `TCliApp`. }
  TCompletionOptions = record
    DisableDefaultCommand: Boolean; // When True, TCliApp omits the built-in root `completion` subcommand
    HiddenDefaultCommand: Boolean;  // When True, TCliApp registers the built-in root `completion` subcommand with `Hidden = True`
  end;

  { Declarative specification of a CLI flag. Construct with `BoolFlag`,
    `StringFlag`, or `IntegerFlag`. }
  TFlagSpec = record
    Name: string;        // Long flag name without leading dashes
    Short: Char;         // Single-character short flag, or `#0` when none
    Kind: TFlagKind;     // Value kind (`fkBool`, `fkString`, or `fkInteger`)
    Description: string; // Help text shown beside the flag
    ValueName: string;   // Placeholder name in help (e.g. `'file'`)
    Default: string;     // Default string value when omitted
    Required: Boolean;   // True when omitting the flag produces `peMissingFlag`
    Persistent: Boolean; // True to inherit the flag across all subcommands
    Hidden: Boolean;     // True to omit the flag from help and shell completions
  end;

  { Array of `TFlagSpec` flag definitions. }
  TFlagSpecs = array of TFlagSpec;

  { Declarative specification of a positional command-line argument. }
  TArgSpec = record
    Name: string;        // Placeholder name shown in usage and help
    Description: string; // Help description of the argument
    Required: Boolean;   // True when omitting it produces `peMissingArgument`
    Variadic: Boolean;   // True to accept zero/one or more trailing positional arguments
  end;

  { Array of `TArgSpec` positional argument definitions. }
  TArgSpecs = array of TArgSpec;

  { Output sink used by `TCliApp` and `TCommandContext` for stdout and stderr.
    Implement this interface (or use `TBufferSink`) to capture output in tests. }
  ICliSink = interface
    { Writes text to standard output. }
    procedure WriteOut(const Value: string);
    { Writes text to standard error. }
    procedure WriteErr(const Value: string);
  end;

  TCommand = class;
  THelpTopic = class;
  TParseResult = class;
  TCommandContext = class;

  { Command execution callback receiving parsed input and output helpers via
    `Context`. Returns the process exit code (`0` for success). }
  TCommandHandler = function(Context: TCommandContext): Integer;

  { Additional reference topic listed under `HELP TOPICS` and displayed by `<root> help <topic>`. }
  THelpTopic = class
  private
    FName: string;
    FSummary: string;
    FDescription: string;
    FAliases: TTextLines;
    FHidden: Boolean;
    FHandler: TCommandHandler;
  public
    { Creates a help topic named `Name` with one-line `Summary` and optional Markdown `Description`. }
    constructor Create(const Name, Summary: string; const Description: string = '');
    { Sets alternative names accepted by `help <topic>` in place of `Name`. }
    procedure SetAliases(const Values: array of string);
    { Returns `True` when `Candidate` matches `Name` or any entry in `Aliases`. }
    function HasName(const Candidate: string): Boolean;

    { Primary topic name used in `help <topic>`. }
    property Name: string read FName;
    { Short one-line summary shown in the `HELP TOPICS` table. }
    property Summary: string read FSummary write FSummary;
    { Markdown body rendered by `help <topic>` when `Handler` is `nil`. }
    property Description: string read FDescription write FDescription;
    { Alternative names accepted for this topic. }
    property Aliases: TTextLines read FAliases;
    { When `True`, hides this topic from help pages, JSON exports, and completions. }
    property Hidden: Boolean read FHidden write FHidden;
    { Optional custom handler invoked for `help <topic> [args...]` (with `Context.Args` starting at the topic name). }
    property Handler: TCommandHandler read FHandler write FHandler;
  end;

  { Classification of a command-line parsing failure in `TParseResult.Error`. }
  TParseError = (
    peNone,            // Parsing succeeded without error
    peUnknownCommand,  // Unrecognized subcommand name when a subcommand was expected
    peUnknownFlag,     // Unrecognized `--flag` or `-f` option
    peMissingValue,    // Value-taking flag reached end of arguments without a value
    peInvalidValue,    // Value could not be converted to the flag's `TFlagKind`
    peMissingFlag,     // Required flag was not supplied
    peMissingArgument, // Required positional argument was not supplied
    peTooManyArguments // More positional arguments were passed than `Arguments` allows
  );

  { Node in the declarative CLI command tree.

    Help pages, shell completions, and command-line parsing are all derived from
    this model. The root `TCommand` owns all added child commands.

    ```pascal
    Root := TCommand.Create('tool', 'Manage widgets');
    Root.Version := '1.0.0';
    Root.AddFlag(BoolFlag('verbose', 'v', 'Enable verbose output'));
    ``` }
  TCommand = class
  private
    FName: string;
    FSummary: string;
    FDescription: string;
    FExamples: string;
    FGroup: string;
    FVersion: string;
    FAliases: TTextLines;
    FStability: TStability;
    FHidden: Boolean;
    FPassThrough: Boolean;
    FHandler: TCommandHandler;
    FParent: TCommand;
    FChildren: TObjectList;
    FTopics: TObjectList;
    FFlags: TFlagSpecs;
    FArgs: TArgSpecs;
    FCompletionOptions: TCompletionOptions;
    function GetChild(Index: Integer): TCommand;
    function GetChildCount: Integer;
    function GetTopic(Index: Integer): THelpTopic;
    function GetTopicCount: Integer;
  public
    { Creates a command named `Name` with one-line `Summary` (default stability: `stStable`). }
    constructor Create(const Name, Summary: string);
    { Frees the command, all child subcommands, and all help topics. }
    destructor Destroy; override;

    { Adds `Child` as a subcommand and returns `Child`.

      **Ownership:** `Self` takes ownership of `Child`. }
    function AddCommand(Child: TCommand): TCommand;
    { Adds `Topic` as an additional help topic and returns `Topic`.

      **Ownership:** `Self` takes ownership of `Topic`. }
    function AddTopic(Topic: THelpTopic): THelpTopic;
    { Registers `Flag` on this command. }
    procedure AddFlag(const Flag: TFlagSpec);
    { Appends a positional argument specification (`Name`, `Description`,
      `Required`, `Variadic`) to this command. }
    procedure AddArgument(const Name, Description: string; Required, Variadic: Boolean);
    { Sets alternative command names accepted in place of `Name`. }
    procedure SetAliases(const Values: array of string);

    { Finds a direct subcommand matching `Name` by primary `Name` or `Aliases`,
      or `nil` when none matches. }
    function FindChild(const Name: string): TCommand;
    { Finds a help topic matching `Name` by primary `Name` or `Aliases`,
      or `nil` when none matches. }
    function FindTopic(const Name: string): THelpTopic;
    { Returns `True` when `Candidate` matches `Name` or any entry in `Aliases`. }
    function HasName(const Candidate: string): Boolean;
    { Searches this command's own flags and persistent ancestor flags for long
      flag `Name`. Returns `True` and populates `Flag` if found. }
    function FindFlag(const Name: string; out Flag: TFlagSpec): Boolean;
    { Searches this command's own flags and persistent ancestor flags for short
      flag `Short`. Returns `True` and populates `Flag` if found. }
    function FindShortFlag(Short: Char; out Flag: TFlagSpec): Boolean;
    { Returns a copy of the flags declared directly on this command. }
    function OwnFlags: TFlagSpecs;
    { Returns persistent flags inherited from ancestors, excluding any flag
      names overridden on this command. }
    function InheritedFlags: TFlagSpecs;
    { Returns a copy of the positional argument specifications for this command. }
    function Arguments: TArgSpecs;

    { Full space-separated command path from the root down (e.g. `'nik sdk install'`). }
    function Path: string;
    { Walks up `Parent` links and returns the root `TCommand` of the tree. }
    function Root: TCommand;

    { Primary name of the command. }
    property Name: string read FName;
    { Short one-line description shown in command listings. }
    property Summary: string read FSummary write FSummary;
    { Long Markdown description shown at the top of the command's help page. }
    property Description: string read FDescription write FDescription;
    { Markdown examples section (typically fenced code blocks) shown in help. }
    property Examples: string read FExamples write FExamples;
    { Title of the help section this command is grouped under (`''` for default `COMMANDS`). }
    property Group: string read FGroup write FGroup;
    { Version string; when non-empty on the root command, enables `--version` / `-V`. }
    property Version: string read FVersion write FVersion;
    { Maturity level shown in help listings (`stStable`, `stBeta`, `stExperimental`). }
    property Stability: TStability read FStability write FStability;
    { When `True`, hides this command from help pages and shell completion scripts. }
    property Hidden: Boolean read FHidden write FHidden;
    { When `True`, arguments after `--` are passed untouched in `PassThroughArgs`
      (useful for wrapper commands launching another executable), while arguments
      before `--` are validated as usual. }
    property PassThrough: Boolean read FPassThrough write FPassThrough;
    { Callback executed when this command is invoked; `nil` shows help instead. }
    property Handler: TCommandHandler read FHandler write FHandler;
    { Parent command, or `nil` for the root command. }
    property Parent: TCommand read FParent;
    { Alternative names accepted for this command. }
    property Aliases: TTextLines read FAliases;
    { Number of direct subcommands. }
    property ChildCount: Integer read GetChildCount;
    { 0-based indexed access to direct subcommands. }
    property Children[Index: Integer]: TCommand read GetChild;
    { Number of registered help topics. }
    property TopicCount: Integer read GetTopicCount;
    { 0-based indexed access to registered help topics. }
    property Topics[Index: Integer]: THelpTopic read GetTopic;
    { Options controlling the built-in `completion` command when this command is the root of a `TCliApp`. }
    property CompletionOptions: TCompletionOptions read FCompletionOptions write FCompletionOptions;
  end;

  { Result produced by `ParseCommandLine`, holding the matched command, flag
    values, positional arguments, and any parse error. }
  TParseResult = class
  private
    FValues: TStringList;
    FCommand: TCommand;
    FArgs: TTextLines;
    FPassThroughArgs: TTextLines;
    FHelpRequested: Boolean;
    FVersionRequested: Boolean;
    FError: TParseError;
    FErrorMessage: string;
    FSuggestion: string;
  public
    { Initializes an empty parse result with `Error = peNone`. }
    constructor Create;
    { Frees internal flag storage. }
    destructor Destroy; override;
    { Stores a parsed flag value under `Name`, replacing any previous value. }
    procedure SetValue(const Name, Value: string);
    { Returns `True` when flag `Name` was explicitly supplied on the command line. }
    function IsSet(const Name: string): Boolean;
    { Returns the string value of flag `Name`, or its declared `Default` when
      not explicitly supplied. }
    function GetString(const Name: string): string;
    { Returns `True` when `GetString(Name)` equals `'true'` (case-insensitive). }
    function GetBool(const Name: string): Boolean;
    { Returns `GetString(Name)` parsed as an `Integer`, or `0` on fallback. }
    function GetInteger(const Name: string): Integer;
    { Records a parse failure with `Kind`, human-readable `Message`, and optional
      `Suggestion`. }
    procedure Fail(Kind: TParseError; const Message, Suggestion: string);

    { Resolved target `TCommand` (the deepest matched command, or nearest parent on error). }
    property Command: TCommand read FCommand write FCommand;
    { Positional arguments matched before `--` (or all positional arguments when
      `Command.PassThrough` is `False`). }
    property Args: TTextLines read FArgs write FArgs;
    { Unparsed arguments appearing after `--` when `Command.PassThrough` is `True`. }
    property PassThroughArgs: TTextLines read FPassThroughArgs write FPassThroughArgs;
    { `True` when `--help` or `-h` was requested. }
    property HelpRequested: Boolean read FHelpRequested write FHelpRequested;
    { `True` when `--version` or `-V` was requested on a root with `Version <> ''`. }
    property VersionRequested: Boolean read FVersionRequested write FVersionRequested;
    { Parse failure classification, or `peNone` on success. }
    property Error: TParseError read FError;
    { Human-readable description of the parse error, or `''` when `Error = peNone`. }
    property ErrorMessage: string read FErrorMessage;
    { Closest matching command or flag name for a mistyped token, or `''`. }
    property Suggestion: string read FSuggestion;
  end;

  { Execution context passed to a `TCommandHandler`, providing flag/argument
    accessors and themed terminal output helpers. }
  TCommandContext = class
  private
    FParsed: TParseResult;
    FSink: ICliSink;
    FTheme: TTheme;
    FOptions: TRenderOptions;
    function GetCommand: TCommand;
    function GetArgs: TTextLines;
    function GetPassThroughArgs: TTextLines;
  public
    { Creates an execution context from `Parsed`, output `Sink`, `Theme`, and
      rendering `Options`. Does not own `Parsed`. }
    constructor Create(const Parsed: TParseResult; const Sink: ICliSink; const Theme: TTheme;
      const Options: TRenderOptions);
    { Returns `True` when flag `Name` was explicitly passed on the command line. }
    function FlagIsSet(const Name: string): Boolean;
    { Returns the string value of flag `Name` (or its default). }
    function FlagString(const Name: string): string;
    { Returns the boolean value of flag `Name` (or its default). }
    function FlagBool(const Name: string): Boolean;
    { Returns the integer value of flag `Name` (or its default). }
    function FlagInteger(const Name: string): Integer;

    { Renders `Renderable` to `Options` width and writes it to stdout followed by
      `LineEnding`. }
    procedure Emit(const Renderable: IRenderable);
    { Writes `'error: ' + Message` styled with `trError` to stderr followed by
      `LineEnding`. The handler must still return a non-zero exit code. }
    procedure EmitError(const Message: string);
    { Writes plain text `Value` followed by `LineEnding` to stdout. }
    procedure WriteLine(const Value: string);
    { Writes plain text `Value` followed by `LineEnding` to stderr. }
    procedure WriteErrorLine(const Value: string);

    { Active `TCommand` being executed. }
    property Command: TCommand read GetCommand;
    { Positional arguments passed to the command. }
    property Args: TTextLines read GetArgs;
    { Arguments after `--` for a command with `PassThrough = True`. }
    property PassThroughArgs: TTextLines read GetPassThroughArgs;
    { Theme configured on the `TCliApp`. }
    property Theme: TTheme read FTheme;
    { Rendering options (`Width`, `Profile`, `Hyperlinks`, `Unicode`) for stdout. }
    property Options: TRenderOptions read FOptions;
  end;

{ Creates a boolean `TFlagSpec` with long `Name`, optional `Short` char (`#0`
  for none), and help `Description`. }
function BoolFlag(const Name: string; Short: Char; const Description: string): TFlagSpec;

{ Creates a string `TFlagSpec` with long `Name`, optional `Short` char,
  placeholder `ValueName`, and help `Description`. }
function StringFlag(const Name: string; Short: Char; const ValueName, Description: string): TFlagSpec;

{ Creates an integer `TFlagSpec` with long `Name`, optional `Short` char,
  placeholder `ValueName`, and help `Description`. }
function IntegerFlag(const Name: string; Short: Char; const ValueName, Description: string): TFlagSpec;

implementation

uses
  SysUtils;

function MakeFlag(const Name: string; Short: Char; Kind: TFlagKind;
  const ValueName, Description: string): TFlagSpec;
begin
  Result.Name := Name;
  Result.Short := Short;
  Result.Kind := Kind;
  Result.Description := Description;
  Result.ValueName := ValueName;
  Result.Default := '';
  Result.Required := False;
  Result.Persistent := False;
  Result.Hidden := False;
end;

function BoolFlag(const Name: string; Short: Char; const Description: string): TFlagSpec;
begin
  Result := MakeFlag(Name, Short, fkBool, '', Description);
end;

function StringFlag(const Name: string; Short: Char; const ValueName, Description: string): TFlagSpec;
begin
  Result := MakeFlag(Name, Short, fkString, ValueName, Description);
end;

function IntegerFlag(const Name: string; Short: Char; const ValueName, Description: string): TFlagSpec;
begin
  Result := MakeFlag(Name, Short, fkInteger, ValueName, Description);
end;

{ THelpTopic }

constructor THelpTopic.Create(const Name, Summary: string; const Description: string);
begin
  inherited Create;
  FName := Name;
  FSummary := Summary;
  FDescription := Description;
end;

procedure THelpTopic.SetAliases(const Values: array of string);
var
  I: Integer;
begin
  SetLength(FAliases, Length(Values));
  for I := 0 to High(Values) do
    FAliases[I] := Values[I];
end;

function THelpTopic.HasName(const Candidate: string): Boolean;
var
  I: Integer;
begin
  Result := FName = Candidate;
  for I := 0 to High(FAliases) do
    if FAliases[I] = Candidate then
      Result := True;
end;

{ TCommand }

constructor TCommand.Create(const Name, Summary: string);
begin
  inherited Create;
  FName := Name;
  FSummary := Summary;
  FStability := stStable;
  FChildren := TObjectList.Create(True);
  FTopics := TObjectList.Create(True);
end;

destructor TCommand.Destroy;
begin
  FTopics.Free;
  FChildren.Free;
  inherited Destroy;
end;

function TCommand.GetChild(Index: Integer): TCommand;
begin
  Result := TCommand(FChildren[Index]);
end;

function TCommand.GetChildCount: Integer;
begin
  Result := FChildren.Count;
end;

function TCommand.GetTopic(Index: Integer): THelpTopic;
begin
  Result := THelpTopic(FTopics[Index]);
end;

function TCommand.GetTopicCount: Integer;
begin
  Result := FTopics.Count;
end;

function TCommand.AddCommand(Child: TCommand): TCommand;
begin
  Child.FParent := Self;
  FChildren.Add(Child);
  Result := Child;
end;

function TCommand.AddTopic(Topic: THelpTopic): THelpTopic;
begin
  FTopics.Add(Topic);
  Result := Topic;
end;

procedure TCommand.AddFlag(const Flag: TFlagSpec);
begin
  SetLength(FFlags, Length(FFlags) + 1);
  FFlags[High(FFlags)] := Flag;
end;

procedure TCommand.AddArgument(const Name, Description: string; Required, Variadic: Boolean);
begin
  SetLength(FArgs, Length(FArgs) + 1);
  FArgs[High(FArgs)].Name := Name;
  FArgs[High(FArgs)].Description := Description;
  FArgs[High(FArgs)].Required := Required;
  FArgs[High(FArgs)].Variadic := Variadic;
end;

procedure TCommand.SetAliases(const Values: array of string);
var
  I: Integer;
begin
  SetLength(FAliases, Length(Values));
  for I := 0 to High(Values) do
    FAliases[I] := Values[I];
end;

function TCommand.HasName(const Candidate: string): Boolean;
var
  I: Integer;
begin
  Result := FName = Candidate;
  for I := 0 to High(FAliases) do
    if FAliases[I] = Candidate then
      Result := True;
end;

function TCommand.FindChild(const Name: string): TCommand;
var
  I: Integer;
begin
  for I := 0 to FChildren.Count - 1 do
    if GetChild(I).HasName(Name) then
      Exit(GetChild(I));
  Result := nil;
end;

function TCommand.FindTopic(const Name: string): THelpTopic;
var
  I: Integer;
begin
  for I := 0 to FTopics.Count - 1 do
    if GetTopic(I).HasName(Name) then
      Exit(GetTopic(I));
  Result := nil;
end;

function TCommand.FindFlag(const Name: string; out Flag: TFlagSpec): Boolean;
var
  Current: TCommand;
  I: Integer;
begin
  Current := Self;
  while Current <> nil do
  begin
    for I := 0 to High(Current.FFlags) do
      if (Current.FFlags[I].Name = Name) and ((Current = Self) or Current.FFlags[I].Persistent) then
      begin
        Flag := Current.FFlags[I];
        Exit(True);
      end;
    Current := Current.FParent;
  end;
  Result := False;
end;

function TCommand.FindShortFlag(Short: Char; out Flag: TFlagSpec): Boolean;
var
  Current: TCommand;
  I: Integer;
begin
  Current := Self;
  while Current <> nil do
  begin
    for I := 0 to High(Current.FFlags) do
      if (Current.FFlags[I].Short = Short) and ((Current = Self) or Current.FFlags[I].Persistent) then
      begin
        Flag := Current.FFlags[I];
        Exit(True);
      end;
    Current := Current.FParent;
  end;
  Result := False;
end;

function TCommand.OwnFlags: TFlagSpecs;
begin
  Result := Copy(FFlags, 0, Length(FFlags));
end;

function TCommand.InheritedFlags: TFlagSpecs;
var
  Current: TCommand;
  I, J: Integer;
  Known: Boolean;
begin
  Result := nil;
  Current := FParent;
  while Current <> nil do
  begin
    for I := 0 to High(Current.FFlags) do
      if Current.FFlags[I].Persistent then
      begin
        Known := False;
        for J := 0 to High(Result) do
          if Result[J].Name = Current.FFlags[I].Name then
            Known := True;
        for J := 0 to High(FFlags) do
          if FFlags[J].Name = Current.FFlags[I].Name then
            Known := True;
        if not Known then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)] := Current.FFlags[I];
        end;
      end;
    Current := Current.FParent;
  end;
end;

function TCommand.Arguments: TArgSpecs;
begin
  Result := Copy(FArgs, 0, Length(FArgs));
end;

function TCommand.Path: string;
begin
  if FParent = nil then
    Result := FName
  else
    Result := FParent.Path + ' ' + FName;
end;

function TCommand.Root: TCommand;
begin
  Result := Self;
  while Result.FParent <> nil do
    Result := Result.FParent;
end;

{ TParseResult }

constructor TParseResult.Create;
begin
  inherited Create;
  FValues := TStringList.Create;
  FError := peNone;
end;

destructor TParseResult.Destroy;
begin
  FValues.Free;
  inherited Destroy;
end;

procedure TParseResult.SetValue(const Name, Value: string);
var
  Index: Integer;
begin
  Index := FValues.IndexOfName(Name);
  if Index >= 0 then
    FValues.Delete(Index);
  FValues.Add(Name + '=' + Value);
end;

function TParseResult.IsSet(const Name: string): Boolean;
begin
  Result := FValues.IndexOfName(Name) >= 0;
end;

function TParseResult.GetString(const Name: string): string;
var
  Flag: TFlagSpec;
begin
  if IsSet(Name) then
    Result := FValues.Values[Name]
  else if (FCommand <> nil) and FCommand.FindFlag(Name, Flag) then
    Result := Flag.Default
  else
    Result := '';
end;

function TParseResult.GetBool(const Name: string): Boolean;
begin
  Result := LowerCase(GetString(Name)) = 'true';
end;

function TParseResult.GetInteger(const Name: string): Integer;
begin
  Result := StrToIntDef(GetString(Name), 0);
end;

procedure TParseResult.Fail(Kind: TParseError; const Message, Suggestion: string);
begin
  FError := Kind;
  FErrorMessage := Message;
  FSuggestion := Suggestion;
end;

{ TCommandContext }

constructor TCommandContext.Create(const Parsed: TParseResult; const Sink: ICliSink;
  const Theme: TTheme; const Options: TRenderOptions);
begin
  inherited Create;
  FParsed := Parsed;
  FSink := Sink;
  FTheme := Theme;
  FOptions := Options;
end;

function TCommandContext.GetCommand: TCommand;
begin
  Result := FParsed.Command;
end;

function TCommandContext.GetArgs: TTextLines;
begin
  Result := FParsed.Args;
end;

function TCommandContext.GetPassThroughArgs: TTextLines;
begin
  Result := FParsed.PassThroughArgs;
end;

function TCommandContext.FlagIsSet(const Name: string): Boolean;
begin
  Result := FParsed.IsSet(Name);
end;

function TCommandContext.FlagString(const Name: string): string;
begin
  Result := FParsed.GetString(Name);
end;

function TCommandContext.FlagBool(const Name: string): Boolean;
begin
  Result := FParsed.GetBool(Name);
end;

function TCommandContext.FlagInteger(const Name: string): Integer;
begin
  Result := FParsed.GetInteger(Name);
end;

procedure TCommandContext.Emit(const Renderable: IRenderable);
begin
  FSink.WriteOut(RenderToString(Renderable, FOptions) + LineEnding);
end;

procedure TCommandContext.EmitError(const Message: string);
begin
  FSink.WriteErr(RenderToString(
    NewStyledText('error: ' + Message, ThemeStyle(FTheme, trError)), FOptions) + LineEnding);
end;

procedure TCommandContext.WriteLine(const Value: string);
begin
  FSink.WriteOut(Value + LineEnding);
end;

procedure TCommandContext.WriteErrorLine(const Value: string);
begin
  FSink.WriteErr(Value + LineEnding);
end;

end.
