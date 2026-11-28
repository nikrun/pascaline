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
  TFlagKind = (fkBool, fkString, fkInteger);
  TStability = (stStable, stBeta, stExperimental);

  TFlagSpec = record
    Name: string;          // long name without dashes
    Short: Char;           // #0 when there is no short form
    Kind: TFlagKind;
    Description: string;
    ValueName: string;     // placeholder in help, for example 'file'
    Default: string;
    Required: Boolean;
    Persistent: Boolean;   // also valid on all sub commands
    Hidden: Boolean;
  end;
  TFlagSpecs = array of TFlagSpec;

  TArgSpec = record
    Name: string;
    Description: string;
    Required: Boolean;
    Variadic: Boolean;
  end;
  TArgSpecs = array of TArgSpec;

  { Where a program writes. Implement it to capture output in tests. }
  ICliSink = interface
    procedure WriteOut(const Value: string);
    procedure WriteErr(const Value: string);
  end;

  TCommand = class;
  TParseResult = class;
  TCommandContext = class;

  { Returns the exit code of the command. }
  TCommandHandler = function(Context: TCommandContext): Integer;

  TParseError = (peNone, peUnknownCommand, peUnknownFlag, peMissingValue, peInvalidValue,
    peMissingFlag, peMissingArgument, peTooManyArguments);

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
    FFlags: TFlagSpecs;
    FArgs: TArgSpecs;
    function GetChild(Index: Integer): TCommand;
    function GetChildCount: Integer;
  public
    constructor Create(const Name, Summary: string);
    destructor Destroy; override;

    { Takes ownership of Child and returns it. }
    function AddCommand(Child: TCommand): TCommand;
    procedure AddFlag(const Flag: TFlagSpec);
    procedure AddArgument(const Name, Description: string; Required, Variadic: Boolean);
    procedure SetAliases(const Values: array of string);

    function FindChild(const Name: string): TCommand;
    function HasName(const Candidate: string): Boolean;
    { Own flags and persistent flags of the ancestors. }
    function FindFlag(const Name: string; out Flag: TFlagSpec): Boolean;
    function FindShortFlag(Short: Char; out Flag: TFlagSpec): Boolean;
    function OwnFlags: TFlagSpecs;
    function InheritedFlags: TFlagSpecs;
    function Arguments: TArgSpecs;

    { Names from the root down, separated by spaces, for example 'nik sdk install'. }
    function Path: string;
    function Root: TCommand;

    property Name: string read FName;
    property Summary: string read FSummary write FSummary;
    { Markdown. }
    property Description: string read FDescription write FDescription;
    { Markdown, typically a fenced code block. }
    property Examples: string read FExamples write FExamples;
    { Title of the help section the command is listed under; '' for the default. }
    property Group: string read FGroup write FGroup;
    { Only used on the root command: enables --version. }
    property Version: string read FVersion write FVersion;
    property Stability: TStability read FStability write FStability;
    property Hidden: Boolean read FHidden write FHidden;
    { True: everything after "--" is handed to the handler untouched (PassThroughArgs),
      for commands that start another program. The arguments before "--" are checked as usual. }
    property PassThrough: Boolean read FPassThrough write FPassThrough;
    property Handler: TCommandHandler read FHandler write FHandler;
    property Parent: TCommand read FParent;
    property Aliases: TTextLines read FAliases;
    property ChildCount: Integer read GetChildCount;
    property Children[Index: Integer]: TCommand read GetChild;
  end;

  { The result of parsing a command line. }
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
    constructor Create;
    destructor Destroy; override;
    procedure SetValue(const Name, Value: string);
    function IsSet(const Name: string): Boolean;
    { Value of a flag, or its default when it was not given. }
    function GetString(const Name: string): string;
    function GetBool(const Name: string): Boolean;
    function GetInteger(const Name: string): Integer;
    procedure Fail(Kind: TParseError; const Message, Suggestion: string);

    property Command: TCommand read FCommand write FCommand;
    property Args: TTextLines read FArgs write FArgs;
    property PassThroughArgs: TTextLines read FPassThroughArgs write FPassThroughArgs;
    property HelpRequested: Boolean read FHelpRequested write FHelpRequested;
    property VersionRequested: Boolean read FVersionRequested write FVersionRequested;
    property Error: TParseError read FError;
    property ErrorMessage: string read FErrorMessage;
    { A close match for a mistyped command or flag, or ''. }
    property Suggestion: string read FSuggestion;
  end;

  { What a handler gets: its parsed input and the ways to produce output. }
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
    constructor Create(const Parsed: TParseResult; const Sink: ICliSink; const Theme: TTheme;
      const Options: TRenderOptions);
    function FlagIsSet(const Name: string): Boolean;
    function FlagString(const Name: string): string;
    function FlagBool(const Name: string): Boolean;
    function FlagInteger(const Name: string): Integer;

    { Renders something (a table, Markdown, a panel, ...) for the terminal, wrapped
      to its width, followed by a line break. }
    procedure Emit(const Renderable: IRenderable);
    { Reports an error on stderr as "error: <message>". The handler still has to
      return a non-zero exit code. }
    procedure EmitError(const Message: string);
    procedure WriteLine(const Value: string);
    procedure WriteErrorLine(const Value: string);

    property Command: TCommand read GetCommand;
    property Args: TTextLines read GetArgs;
    { Arguments after "--" of a command with PassThrough. }
    property PassThroughArgs: TTextLines read GetPassThroughArgs;
    property Theme: TTheme read FTheme;
    property Options: TRenderOptions read FOptions;
  end;

function BoolFlag(const Name: string; Short: Char; const Description: string): TFlagSpec;
function StringFlag(const Name: string; Short: Char; const ValueName, Description: string): TFlagSpec;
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

{ TCommand }

constructor TCommand.Create(const Name, Summary: string);
begin
  inherited Create;
  FName := Name;
  FSummary := Summary;
  FStability := stStable;
  FChildren := TObjectList.Create(True);
end;

destructor TCommand.Destroy;
begin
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

function TCommand.AddCommand(Child: TCommand): TCommand;
begin
  Child.FParent := Self;
  FChildren.Add(Child);
  Result := Child;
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
