{
  Pascaline.Cli.Json - JSON export of the declarative CLI command tree.

  Serializes a `TCommand` tree (metadata, usage synopsis, arguments, own and
  inherited flags, and subcommands) as RFC 8259 JSON without external JSON
  dependencies. Built-in `--help`/`-h` and `--version`/`-V` flags can be
  included alongside user-declared flags so documentation generators and tooling
  see the exact interface exposed by `TCliApp` and `Pascaline.Cli.Help`.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Cli.Json;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Cli.Command;

const
  { Version of the JSON schema emitted by `ExportCommandJson`. }
  CliJsonSchemaVersion = 1;

type
  { Controls visibility and formatting for `ExportCommandJson`. }
  TCommandJsonOptions = record
    { Include commands and flags marked `Hidden = True` when `True`. }
    IncludeHidden: Boolean;
    { Synthesize implicit `--help`/`-h` and root `--version`/`-V` flags when not
      explicitly declared on the command. }
    IncludeBuiltInFlags: Boolean;
    { Format JSON with two-space indentation and newlines when `True`, or
      compact single-line JSON when `False`. }
    Pretty: Boolean;
  end;

{ Returns default export options (`IncludeHidden = False`,
  `IncludeBuiltInFlags = True`, `Pretty = True`). }
function DefaultCommandJsonOptions: TCommandJsonOptions;

{ Serializes `Command` and its subcommand tree as JSON using
  `DefaultCommandJsonOptions`. }
function ExportCommandJson(const Command: TCommand): string; overload;

{ Serializes `Command` and its subcommand tree as JSON using `Options`. }
function ExportCommandJson(const Command: TCommand;
  const Options: TCommandJsonOptions): string; overload;

{ Serializes `Topic` as JSON using `DefaultCommandJsonOptions`. }
function ExportTopicJson(const Topic: THelpTopic): string; overload;

{ Serializes `Topic` as JSON using `Options`. }
function ExportTopicJson(const Topic: THelpTopic;
  const Options: TCommandJsonOptions): string; overload;

implementation

uses
  SysUtils, Pascaline.Text, Pascaline.Cli.Help;

type
  TJsonWriter = record
    Buf: string;
    Len: Integer;
    Pretty: Boolean;
    Indent: Integer;
  end;

procedure WriterInit(out Writer: TJsonWriter; PrettyFormat: Boolean);
begin
  Writer.Buf := '';
  Writer.Len := 0;
  Writer.Pretty := PrettyFormat;
  Writer.Indent := 0;
end;

procedure WriterEnsure(var Writer: TJsonWriter; Needed: Integer);
var
  NewCap: Integer;
begin
  if Writer.Len + Needed <= Length(Writer.Buf) then
    Exit;
  NewCap := Length(Writer.Buf);
  if NewCap < 256 then
    NewCap := 256;
  while NewCap < Writer.Len + Needed do
    NewCap := NewCap * 2;
  SetLength(Writer.Buf, NewCap);
end;

procedure WriterAppend(var Writer: TJsonWriter; const Text: string);
var
  Count: Integer;
begin
  Count := Length(Text);
  if Count = 0 then
    Exit;
  WriterEnsure(Writer, Count);
  Move(Text[1], Writer.Buf[Writer.Len + 1], Count);
  Inc(Writer.Len, Count);
end;

procedure WriterAppendChar(var Writer: TJsonWriter; Ch: Char);
begin
  WriterEnsure(Writer, 1);
  Inc(Writer.Len);
  Writer.Buf[Writer.Len] := Ch;
end;

procedure WriterAppendLine(var Writer: TJsonWriter);
begin
  if Writer.Pretty then
    WriterAppendChar(Writer, #10);
end;

procedure WriterAppendIndent(var Writer: TJsonWriter);
begin
  if Writer.Pretty and (Writer.Indent > 0) then
    WriterAppend(Writer, StringOfChar(' ', Writer.Indent * 2));
end;

procedure WriterAppendString(var Writer: TJsonWriter; const Value: string);
var
  I: Integer;
  Ch: Char;
begin
  WriterAppendChar(Writer, '"');
  for I := 1 to Length(Value) do
  begin
    Ch := Value[I];
    case Ch of
      '"': WriterAppend(Writer, '\"');
      '\': WriterAppend(Writer, '\\');
      #8:  WriterAppend(Writer, '\b');
      #9:  WriterAppend(Writer, '\t');
      #10: WriterAppend(Writer, '\n');
      #12: WriterAppend(Writer, '\f');
      #13: WriterAppend(Writer, '\r');
    else
      if Ord(Ch) < 32 then
        WriterAppend(Writer, '\u00' + LowerCase(IntToHex(Ord(Ch), 2)))
      else
        WriterAppendChar(Writer, Ch);
    end;
  end;
  WriterAppendChar(Writer, '"');
end;

procedure WriterAppendBool(var Writer: TJsonWriter; Value: Boolean);
begin
  if Value then
    WriterAppend(Writer, 'true')
  else
    WriterAppend(Writer, 'false');
end;

procedure WriterAppendInt(var Writer: TJsonWriter; Value: Integer);
begin
  WriterAppend(Writer, IntToStr(Value));
end;

procedure WriterBeginObject(var Writer: TJsonWriter);
begin
  WriterAppendChar(Writer, '{');
  Inc(Writer.Indent);
end;

procedure WriterEndObject(var Writer: TJsonWriter; HasFields: Boolean);
begin
  Dec(Writer.Indent);
  if HasFields then
  begin
    WriterAppendLine(Writer);
    WriterAppendIndent(Writer);
  end;
  WriterAppendChar(Writer, '}');
end;

procedure WriterBeginField(var Writer: TJsonWriter; const Key: string;
  var First: Boolean);
begin
  if not First then
    WriterAppendChar(Writer, ',');
  First := False;
  WriterAppendLine(Writer);
  WriterAppendIndent(Writer);
  WriterAppendString(Writer, Key);
  if Writer.Pretty then
    WriterAppend(Writer, ': ')
  else
    WriterAppendChar(Writer, ':');
end;

procedure WriterBeginArray(var Writer: TJsonWriter);
begin
  WriterAppendChar(Writer, '[');
  Inc(Writer.Indent);
end;

procedure WriterBeginArrayItem(var Writer: TJsonWriter; var First: Boolean);
begin
  if not First then
    WriterAppendChar(Writer, ',');
  First := False;
  WriterAppendLine(Writer);
  WriterAppendIndent(Writer);
end;

procedure WriterEndArray(var Writer: TJsonWriter; HasItems: Boolean);
begin
  Dec(Writer.Indent);
  if HasItems then
  begin
    WriterAppendLine(Writer);
    WriterAppendIndent(Writer);
  end;
  WriterAppendChar(Writer, ']');
end;

function WriterResult(const Writer: TJsonWriter): string;
begin
  Result := Copy(Writer.Buf, 1, Writer.Len);
end;

function StabilityName(Stability: TStability): string;
begin
  case Stability of
    stBeta:         Result := 'beta';
    stExperimental: Result := 'experimental';
  else
    Result := 'stable';
  end;
end;

function FlagKindName(Kind: TFlagKind): string;
begin
  case Kind of
    fkBool:    Result := 'bool';
    fkInteger: Result := 'integer';
  else
    Result := 'string';
  end;
end;

procedure WriteFlagObject(var Writer: TJsonWriter; const Flag: TFlagSpec;
  BuiltIn: Boolean);
var
  First: Boolean;
  ShortText: string;
begin
  First := True;
  if Flag.Short <> #0 then
    ShortText := Flag.Short
  else
    ShortText := '';

  WriterBeginObject(Writer);
  WriterBeginField(Writer, 'name', First);
  WriterAppendString(Writer, Flag.Name);
  WriterBeginField(Writer, 'short', First);
  WriterAppendString(Writer, ShortText);
  WriterBeginField(Writer, 'kind', First);
  WriterAppendString(Writer, FlagKindName(Flag.Kind));
  WriterBeginField(Writer, 'description', First);
  WriterAppendString(Writer, Flag.Description);
  WriterBeginField(Writer, 'valueName', First);
  WriterAppendString(Writer, Flag.ValueName);
  WriterBeginField(Writer, 'default', First);
  WriterAppendString(Writer, Flag.Default);
  WriterBeginField(Writer, 'required', First);
  WriterAppendBool(Writer, Flag.Required);
  WriterBeginField(Writer, 'persistent', First);
  WriterAppendBool(Writer, Flag.Persistent);
  WriterBeginField(Writer, 'hidden', First);
  WriterAppendBool(Writer, Flag.Hidden);
  WriterBeginField(Writer, 'builtIn', First);
  WriterAppendBool(Writer, BuiltIn);
  WriterEndObject(Writer, not First);
end;

procedure WriteArgumentObject(var Writer: TJsonWriter; const Arg: TArgSpec);
var
  First: Boolean;
begin
  First := True;
  WriterBeginObject(Writer);
  WriterBeginField(Writer, 'name', First);
  WriterAppendString(Writer, Arg.Name);
  WriterBeginField(Writer, 'description', First);
  WriterAppendString(Writer, Arg.Description);
  WriterBeginField(Writer, 'required', First);
  WriterAppendBool(Writer, Arg.Required);
  WriterBeginField(Writer, 'variadic', First);
  WriterAppendBool(Writer, Arg.Variadic);
  WriterEndObject(Writer, not First);
end;

procedure WriteStringArray(var Writer: TJsonWriter; const Items: TTextLines);
var
  I: Integer;
  First: Boolean;
begin
  First := True;
  WriterBeginArray(Writer);
  for I := 0 to High(Items) do
  begin
    WriterBeginArrayItem(Writer, First);
    WriterAppendString(Writer, Items[I]);
  end;
  WriterEndArray(Writer, not First);
end;

procedure WriteArgumentsArray(var Writer: TJsonWriter; const Args: TArgSpecs);
var
  I: Integer;
  First: Boolean;
begin
  First := True;
  WriterBeginArray(Writer);
  for I := 0 to High(Args) do
  begin
    WriterBeginArrayItem(Writer, First);
    WriteArgumentObject(Writer, Args[I]);
  end;
  WriterEndArray(Writer, not First);
end;

procedure WriteFlagSpecsArray(var Writer: TJsonWriter; const Flags: TFlagSpecs;
  const Options: TCommandJsonOptions; IncludeBuiltInFor: TCommand);
var
  I: Integer;
  First: Boolean;
  Declared: TFlagSpec;
begin
  First := True;
  WriterBeginArray(Writer);
  for I := 0 to High(Flags) do
    if Options.IncludeHidden or (not Flags[I].Hidden) then
    begin
      WriterBeginArrayItem(Writer, First);
      WriteFlagObject(Writer, Flags[I], False);
    end;

  if (IncludeBuiltInFor <> nil) and Options.IncludeBuiltInFlags then
  begin
    if not IncludeBuiltInFor.FindFlag('help', Declared) then
    begin
      WriterBeginArrayItem(Writer, First);
      WriteFlagObject(Writer, BoolFlag('help', 'h', 'Show help for this command.'), True);
    end;
    if (IncludeBuiltInFor.Parent = nil) and (IncludeBuiltInFor.Version <> '') and
       (not IncludeBuiltInFor.FindFlag('version', Declared)) then
    begin
      WriterBeginArrayItem(Writer, First);
      WriteFlagObject(Writer, BoolFlag('version', 'V', 'Show version information.'), True);
    end;
  end;
  WriterEndArray(Writer, not First);
end;

procedure WriteTopicObject(var Writer: TJsonWriter; const Topic: THelpTopic);
var
  First: Boolean;
begin
  First := True;
  WriterBeginObject(Writer);
  WriterBeginField(Writer, 'name', First);
  WriterAppendString(Writer, Topic.Name);
  WriterBeginField(Writer, 'summary', First);
  WriterAppendString(Writer, Topic.Summary);
  WriterBeginField(Writer, 'description', First);
  WriterAppendString(Writer, Topic.Description);
  WriterBeginField(Writer, 'aliases', First);
  WriteStringArray(Writer, Topic.Aliases);
  WriterBeginField(Writer, 'hidden', First);
  WriterAppendBool(Writer, Topic.Hidden);
  WriterEndObject(Writer, not First);
end;

procedure WriteCommandObject(var Writer: TJsonWriter; const Command: TCommand;
  const Options: TCommandJsonOptions);
var
  First, FirstChild, FirstTopic: Boolean;
  I: Integer;
begin
  First := True;
  WriterBeginObject(Writer);

  WriterBeginField(Writer, 'name', First);
  WriterAppendString(Writer, Command.Name);
  WriterBeginField(Writer, 'path', First);
  WriterAppendString(Writer, Command.Path);
  WriterBeginField(Writer, 'usage', First);
  WriterAppendString(Writer, UsageLine(Command));
  WriterBeginField(Writer, 'summary', First);
  WriterAppendString(Writer, Command.Summary);
  WriterBeginField(Writer, 'description', First);
  WriterAppendString(Writer, Command.Description);
  WriterBeginField(Writer, 'examples', First);
  WriterAppendString(Writer, Command.Examples);
  WriterBeginField(Writer, 'group', First);
  WriterAppendString(Writer, Command.Group);
  WriterBeginField(Writer, 'version', First);
  WriterAppendString(Writer, Command.Version);

  WriterBeginField(Writer, 'aliases', First);
  WriteStringArray(Writer, Command.Aliases);

  WriterBeginField(Writer, 'stability', First);
  WriterAppendString(Writer, StabilityName(Command.Stability));
  WriterBeginField(Writer, 'hidden', First);
  WriterAppendBool(Writer, Command.Hidden);
  WriterBeginField(Writer, 'passThrough', First);
  WriterAppendBool(Writer, Command.PassThrough);
  WriterBeginField(Writer, 'runnable', First);
  WriterAppendBool(Writer, Assigned(Command.Handler));

  WriterBeginField(Writer, 'arguments', First);
  WriteArgumentsArray(Writer, Command.Arguments);

  WriterBeginField(Writer, 'flags', First);
  WriteFlagSpecsArray(Writer, Command.OwnFlags, Options, Command);

  WriterBeginField(Writer, 'inheritedFlags', First);
  WriteFlagSpecsArray(Writer, Command.InheritedFlags, Options, nil);

  WriterBeginField(Writer, 'commands', First);
  FirstChild := True;
  WriterBeginArray(Writer);
  for I := 0 to Command.ChildCount - 1 do
    if Options.IncludeHidden or (not Command.Children[I].Hidden) then
    begin
      WriterBeginArrayItem(Writer, FirstChild);
      WriteCommandObject(Writer, Command.Children[I], Options);
    end;
  WriterEndArray(Writer, not FirstChild);

  WriterBeginField(Writer, 'topics', First);
  FirstTopic := True;
  WriterBeginArray(Writer);
  for I := 0 to Command.TopicCount - 1 do
    if Options.IncludeHidden or (not Command.Topics[I].Hidden) then
    begin
      WriterBeginArrayItem(Writer, FirstTopic);
      WriteTopicObject(Writer, Command.Topics[I]);
    end;
  WriterEndArray(Writer, not FirstTopic);

  WriterEndObject(Writer, not First);
end;

function DefaultCommandJsonOptions: TCommandJsonOptions;
begin
  Result.IncludeHidden := False;
  Result.IncludeBuiltInFlags := True;
  Result.Pretty := True;
end;

function ExportCommandJson(const Command: TCommand): string;
begin
  Result := ExportCommandJson(Command, DefaultCommandJsonOptions);
end;

function ExportCommandJson(const Command: TCommand;
  const Options: TCommandJsonOptions): string;
var
  Writer: TJsonWriter;
  First: Boolean;
begin
  WriterInit(Writer, Options.Pretty);
  First := True;
  WriterBeginObject(Writer);
  WriterBeginField(Writer, 'schemaVersion', First);
  WriterAppendInt(Writer, CliJsonSchemaVersion);
  WriterBeginField(Writer, 'command', First);
  if Command = nil then
    WriterAppend(Writer, 'null')
  else
    WriteCommandObject(Writer, Command, Options);
  WriterEndObject(Writer, not First);
  Result := WriterResult(Writer);
end;

function ExportTopicJson(const Topic: THelpTopic): string;
begin
  Result := ExportTopicJson(Topic, DefaultCommandJsonOptions);
end;

function ExportTopicJson(const Topic: THelpTopic;
  const Options: TCommandJsonOptions): string;
var
  Writer: TJsonWriter;
  First: Boolean;
begin
  WriterInit(Writer, Options.Pretty);
  First := True;
  WriterBeginObject(Writer);
  WriterBeginField(Writer, 'schemaVersion', First);
  WriterAppendInt(Writer, CliJsonSchemaVersion);
  WriterBeginField(Writer, 'topic', First);
  if Topic = nil then
    WriterAppend(Writer, 'null')
  else
    WriteTopicObject(Writer, Topic);
  WriterEndObject(Writer, not First);
  Result := WriterResult(Writer);
end;

end.
