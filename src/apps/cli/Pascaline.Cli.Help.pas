{
  Pascaline.Cli.Help - help pages generated from the command tree.

  The layout follows the GitHub and GitLab command line tools: a description,
  then sections in capitals (USAGE, COMMANDS, ARGUMENTS, FLAGS, GLOBAL FLAGS,
  EXAMPLES) with indented bodies. Commands with a group are listed in a section
  named after the group. Descriptions and examples are Markdown. All styling
  comes from the theme.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Cli.Help;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Core.Render, Pascaline.Style.Theme, Pascaline.Cli.Command;

{ Builds an `IRenderable` help page for `Command` styled using `Theme`,
  containing its description and sections (`USAGE`, `COMMANDS` or custom command
  groups, `HELP TOPICS`, `ARGUMENTS`, `FLAGS`, `GLOBAL FLAGS`, and `EXAMPLES`). }
function NewHelp(const Command: TCommand; const Theme: TTheme): IRenderable;

{ Builds an `IRenderable` Markdown page for `Topic` styled using `Theme`. }
function NewTopicHelp(const Topic: THelpTopic; const Theme: TTheme): IRenderable;

{ Formats the usage synopsis line for `Command` (for example
  `'nik sdk install <version> [--flags]'`). }
function UsageLine(const Command: TCommand): string;

implementation

uses
  SysUtils, Pascaline.Text, Pascaline.Core.Style, Pascaline.Core.Segment,
  Pascaline.Style.Border, Pascaline.Style.Table, Pascaline.Style.Layout,
  Pascaline.Markdown;

function ArgumentsSignature(const Command: TCommand): string;
var
  Specs: TArgSpecs;
  I: Integer;
  Part: string;
begin
  Result := '';
  Specs := Command.Arguments;
  for I := 0 to High(Specs) do
  begin
    Part := Specs[I].Name;
    if Specs[I].Variadic then
      Part := Part + '...';
    if Specs[I].Required then
      Part := '<' + Part + '>'
    else
      Part := '[' + Part + ']';
    Result := Result + ' ' + Part;
  end;
end;

function HasVisibleFlags(const Command: TCommand): Boolean;
var
  Own, FromParents: TFlagSpecs;
  I: Integer;
begin
  Result := False;
  Own := Command.OwnFlags;
  FromParents := Command.InheritedFlags;
  for I := 0 to High(Own) do
    if not Own[I].Hidden then
      Result := True;
  for I := 0 to High(FromParents) do
    if not FromParents[I].Hidden then
      Result := True;
end;

function UsageLine(const Command: TCommand): string;
begin
  Result := Command.Path;
  if Command.ChildCount > 0 then
  begin
    if Assigned(Command.Handler) then
      Result := Result + ' [command]'
    else
      Result := Result + ' <command>';
  end;
  Result := Result + ArgumentsSignature(Command);
  if HasVisibleFlags(Command) then
    Result := Result + ' [--flags]';
  if Command.PassThrough then
    Result := Result + ' [-- args...]';
end;

function StabilitySuffix(Stability: TStability): string;
begin
  case Stability of
    stBeta:         Result := ' (BETA)';
    stExperimental: Result := ' (EXPERIMENTAL)';
  else
    Result := '';
  end;
end;

function FlagSignature(const Flag: TFlagSpec): string;
begin
  if Flag.Short <> #0 then
    Result := '-' + Flag.Short + ', --' + Flag.Name
  else
    Result := '    --' + Flag.Name;
  if Flag.Kind <> fkBool then
  begin
    if Flag.ValueName <> '' then
      Result := Result + ' <' + Flag.ValueName + '>'
    else if Flag.Kind = fkInteger then
      Result := Result + ' <number>'
    else
      Result := Result + ' <value>';
  end;
end;

function FlagDescription(const Flag: TFlagSpec): string;
begin
  Result := Flag.Description;
  if Flag.Required then
    Result := Result + ' (required)'
  else if (Flag.Default <> '') and (Flag.Kind <> fkBool) then
    Result := Result + ' (default: ' + Flag.Default + ')';
end;

function Indent(const Content: IRenderable): IRenderable;
var
  Margin: TSegmentLine;
begin
  Margin := nil;
  AddSegment(Margin, MakeSegment('  ', PlainStyle));
  Result := NewPrefixed(Content, Margin, Margin);
end;

procedure AddSection(const Stack: IStack; const Title: string; const Body: IRenderable;
  const Theme: TTheme);
begin
  Stack.Add(NewStyledText(UpperCase(Title), ThemeStyle(Theme, trHeading)));
  Stack.Add(Indent(Body));
end;

function TwoColumns(const Theme: TTheme): ITable;
begin
  Result := NewTable;
  Result.AddColumn('', caLeft);
  Result.AddColumn('', caLeft);
  Result.SetShowHeader(False);
  Result.SetColumnStyle(0, ThemeStyle(Theme, trPrimary));
end;

function HasVisibleTopics(const Command: TCommand): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Command.TopicCount - 1 do
    if not Command.Topics[I].Hidden then
      Exit(True);
end;

procedure AddCommandSections(const Stack: IStack; const Command: TCommand; const Theme: TTheme);
var
  Titles: array of string;
  I, J, NameWidth: Integer;
  Title: string;
  Known: Boolean;
  Table: ITable;
begin
  Titles := nil;
  NameWidth := 0;
  for I := 0 to Command.ChildCount - 1 do
    if not Command.Children[I].Hidden then
    begin
      if TextWidth(Command.Children[I].Name) > NameWidth then
        NameWidth := TextWidth(Command.Children[I].Name);
      Known := False;
      for J := 0 to High(Titles) do
        if Titles[J] = Command.Children[I].Group then
          Known := True;
      if not Known then
      begin
        SetLength(Titles, Length(Titles) + 1);
        Titles[High(Titles)] := Command.Children[I].Group;
      end;
    end;
  for I := 0 to Command.TopicCount - 1 do
    if not Command.Topics[I].Hidden then
      if TextWidth(Command.Topics[I].Name) > NameWidth then
        NameWidth := TextWidth(Command.Topics[I].Name);

  // Names only, padded to one width, so the summaries line up across all groups.
  for J := 0 to High(Titles) do
  begin
    Table := TwoColumns(Theme);
    for I := 0 to Command.ChildCount - 1 do
      if (not Command.Children[I].Hidden) and (Command.Children[I].Group = Titles[J]) then
        Table.AddRow([AlignLeft(Command.Children[I].Name, NameWidth),
          Command.Children[I].Summary + StabilitySuffix(Command.Children[I].Stability)]);
    Title := Titles[J];
    if Title = '' then
      Title := 'Commands';
    AddSection(Stack, Title, Table, Theme);
  end;

  if HasVisibleTopics(Command) then
  begin
    Table := TwoColumns(Theme);
    for I := 0 to Command.TopicCount - 1 do
      if not Command.Topics[I].Hidden then
        Table.AddRow([AlignLeft(Command.Topics[I].Name, NameWidth), Command.Topics[I].Summary]);
    AddSection(Stack, 'Help topics', Table, Theme);
  end;
end;

procedure AddFlagTable(const Stack: IStack; const Title: string; const Flags: TFlagSpecs;
  const Theme: TTheme);
var
  Table: ITable;
  I: Integer;
  Visible: Boolean;
begin
  Visible := False;
  Table := TwoColumns(Theme);
  for I := 0 to High(Flags) do
    if not Flags[I].Hidden then
    begin
      Table.AddRow([FlagSignature(Flags[I]), FlagDescription(Flags[I])]);
      Visible := True;
    end;
  if Visible then
    AddSection(Stack, Title, Table, Theme);
end;

function NewHelp(const Command: TCommand; const Theme: TTheme): IRenderable;
var
  Stack: IStack;
  Specs: TArgSpecs;
  Flags: TFlagSpecs;
  Declared: TFlagSpec;
  Table: ITable;
  I: Integer;
  Body: string;
begin
  Stack := NewStack(1);

  Body := Command.Description;
  if Body = '' then
    Body := Command.Summary;
  if Body <> '' then
    Stack.Add(NewMarkdown(Body, Theme));

  AddSection(Stack, 'Usage', NewStyledText(UsageLine(Command), ThemeStyle(Theme, trCode)), Theme);

  AddCommandSections(Stack, Command, Theme);

  Specs := Command.Arguments;
  if Length(Specs) > 0 then
  begin
    Table := TwoColumns(Theme);
    for I := 0 to High(Specs) do
    begin
      Body := Specs[I].Name;
      if Specs[I].Variadic then
        Body := Body + '...';
      Table.AddRow([Body, Specs[I].Description]);
    end;
    AddSection(Stack, 'Arguments', Table, Theme);
  end;

  Flags := Command.OwnFlags;
  if not Command.FindFlag('help', Declared) then
  begin
    SetLength(Flags, Length(Flags) + 1);
    Flags[High(Flags)] := BoolFlag('help', 'h', 'Show help for this command.');
  end;
  if (Command.Parent = nil) and (Command.Version <> '') and (not Command.FindFlag('version', Declared)) then
  begin
    SetLength(Flags, Length(Flags) + 1);
    Flags[High(Flags)] := BoolFlag('version', 'V', 'Show version information.');
  end;
  AddFlagTable(Stack, 'Flags', Flags, Theme);
  AddFlagTable(Stack, 'Global flags', Command.InheritedFlags, Theme);

  if Command.Examples <> '' then
    AddSection(Stack, 'Examples', NewMarkdown(Command.Examples, Theme), Theme);

  if Command.ChildCount > 0 then
    Stack.Add(NewStyledText(
      'Use "' + Command.Path + ' <command> --help" for more information about a command.',
      ThemeStyle(Theme, trMuted)));
  if HasVisibleTopics(Command) then
    Stack.Add(NewStyledText(
      'Use "' + Command.Root.Name + ' help <topic>" for more information about a topic.',
      ThemeStyle(Theme, trMuted)));

  Result := Stack;
end;

function NewTopicHelp(const Topic: THelpTopic; const Theme: TTheme): IRenderable;
var
  Body: string;
begin
  Body := Topic.Description;
  if Body = '' then
    Body := Topic.Summary;
  Result := NewMarkdown(Body, Theme);
end;

end.
