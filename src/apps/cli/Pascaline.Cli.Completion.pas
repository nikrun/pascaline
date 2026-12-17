{
  Pascaline.Cli.Completion - shell completion scripts generated from the command tree.

  The scripts are static: they list the sub commands and flags of every command,
  so completion needs no running program. Supported shells: bash, zsh, fish and
  PowerShell. Hidden commands and flags are left out.

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Cli.Completion;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Cli.Command;

type
  { Target shell supported by static completion script generation. }
  TShell = (
    shBash,      // GNU Bash completion script
    shZsh,       // Zsh `compdef` completion script
    shFish,      // Fish `complete` commands
    shPowerShell // PowerShell `Register-ArgumentCompleter` script
  );

{ Returns the canonical lowercase shell name for `Shell` (`'bash'`, `'zsh'`,
  `'fish'`, or `'powershell'`). }
function ShellName(Shell: TShell): string;

{ Parses a shell name (case-insensitive, trimmed; also accepts `'pwsh'` for
  `shPowerShell`) into `Shell`. Returns `False` and sets `Shell` to `shBash`
  when `Name` is not recognized. }
function TryParseShell(const Name: string; out Shell: TShell): Boolean;

{ Generates a static shell completion script for the command tree rooted at
  `Root` targeting `Shell`, with lines separated by `#10`. Hidden commands and
  hidden flags are excluded. }
function GenerateCompletion(Root: TCommand; Shell: TShell): string;

implementation

uses
  SysUtils;

type
  TItem = record
    Text: string;
    Description: string;
    IsFlag: Boolean;
  end;
  TItems = array of TItem;

  TNode = record
    Path: string;          // names below the root separated by spaces, '' for the root
    Items: TItems;
  end;
  TNodes = array of TNode;

function ShellName(Shell: TShell): string;
begin
  case Shell of
    shBash: Result := 'bash';
    shZsh:  Result := 'zsh';
    shFish: Result := 'fish';
  else
    Result := 'powershell';
  end;
end;

function TryParseShell(const Name: string; out Shell: TShell): Boolean;
var
  Candidate: TShell;
  Wanted: string;
begin
  Wanted := LowerCase(Trim(Name));
  if Wanted = 'pwsh' then
    Wanted := 'powershell';
  for Candidate := Low(TShell) to High(TShell) do
    if ShellName(Candidate) = Wanted then
    begin
      Shell := Candidate;
      Exit(True);
    end;
  Shell := shBash;
  Result := False;
end;

procedure AddItem(var Items: TItems; const Text, Description: string; IsFlag: Boolean);
var
  I: Integer;
begin
  for I := 0 to High(Items) do
    if Items[I].Text = Text then
      Exit;
  SetLength(Items, Length(Items) + 1);
  Items[High(Items)].Text := Text;
  Items[High(Items)].Description := Description;
  Items[High(Items)].IsFlag := IsFlag;
end;

procedure AddFlags(var Items: TItems; const Flags: TFlagSpecs);
var
  I: Integer;
begin
  for I := 0 to High(Flags) do
    if not Flags[I].Hidden then
    begin
      AddItem(Items, '--' + Flags[I].Name, Flags[I].Description, True);
      if Flags[I].Short <> #0 then
        AddItem(Items, '-' + Flags[I].Short, Flags[I].Description, True);
    end;
end;

procedure CollectNodes(Command: TCommand; const Path: string; var Nodes: TNodes);
var
  Node: TNode;
  I, J: Integer;
  ChildPath: string;
  Flags: TFlagSpecs;
begin
  Node.Path := Path;
  Node.Items := nil;
  for I := 0 to Command.ChildCount - 1 do
    if not Command.Children[I].Hidden then
    begin
      AddItem(Node.Items, Command.Children[I].Name, Command.Children[I].Summary, False);
      for J := 0 to High(Command.Children[I].Aliases) do
        AddItem(Node.Items, Command.Children[I].Aliases[J], Command.Children[I].Summary, False);
    end;
  if (Path = 'help') and (Command.Parent <> nil) then
  begin
    for I := 0 to Command.Parent.ChildCount - 1 do
      if not Command.Parent.Children[I].Hidden then
        AddItem(Node.Items, Command.Parent.Children[I].Name, Command.Parent.Children[I].Summary, False);
    for I := 0 to Command.Parent.TopicCount - 1 do
      if not Command.Parent.Topics[I].Hidden then
        AddItem(Node.Items, Command.Parent.Topics[I].Name, Command.Parent.Topics[I].Summary, False);
  end;
  Flags := Command.OwnFlags;
  AddFlags(Node.Items, Flags);
  Flags := Command.InheritedFlags;
  AddFlags(Node.Items, Flags);
  AddItem(Node.Items, '--help', 'Show help for this command.', True);
  AddItem(Node.Items, '-h', 'Show help for this command.', True);

  SetLength(Nodes, Length(Nodes) + 1);
  Nodes[High(Nodes)] := Node;

  for I := 0 to Command.ChildCount - 1 do
    if not Command.Children[I].Hidden then
    begin
      if Path = '' then
        ChildPath := Command.Children[I].Name
      else
        ChildPath := Path + ' ' + Command.Children[I].Name;
      CollectNodes(Command.Children[I], ChildPath, Nodes);
      for J := 0 to High(Command.Children[I].Aliases) do
      begin
        if Path = '' then
          ChildPath := Command.Children[I].Aliases[J]
        else
          ChildPath := Path + ' ' + Command.Children[I].Aliases[J];
        CollectNodes(Command.Children[I], ChildPath, Nodes);
      end;
    end;
end;

function Identifier(const Name: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(Name) do
    if Name[I] in ['a'..'z', 'A'..'Z', '0'..'9'] then
      Result := Result + Name[I]
    else
      Result := Result + '_';
end;

function ShellQuote(const Value: string): string;
begin
  Result := '''' + StringReplace(Value, '''', '''\''''', [rfReplaceAll]) + '''';
end;

function PowerShellQuote(const Value: string): string;
begin
  Result := '''' + StringReplace(Value, '''', '''''', [rfReplaceAll]) + '''';
end;

function WordsOf(const Node: TNode): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Node.Items) do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + Node.Items[I].Text;
  end;
end;

function BashScript(Root: TCommand; const Nodes: TNodes): string;
var
  Name, Known: string;
  I: Integer;
begin
  Name := Identifier(Root.Name);
  Result := '# bash completion for ' + Root.Name + #10 +
            '_' + Name + '_words() {'#10 +
            '  case "$1" in'#10;
  Known := '';
  for I := 0 to High(Nodes) do
  begin
    Result := Result + '    ' + ShellQuote(Nodes[I].Path) + ') echo ' +
              ShellQuote(WordsOf(Nodes[I])) + ' ;;'#10;
    if I > 0 then
      Known := Known + ' | ';
    Known := Known + ShellQuote(Nodes[I].Path);
  end;
  Result := Result + '  esac'#10'}'#10#10 +
            '_' + Name + '_known() {'#10 +
            '  case "$1" in'#10 +
            '    ' + Known + ') return 0 ;;'#10 +
            '  esac'#10 +
            '  return 1'#10'}'#10#10 +
            '_' + Name + '() {'#10 +
            '  local cur="${COMP_WORDS[COMP_CWORD]}" path="" candidate word i'#10 +
            '  for ((i=1; i<COMP_CWORD; i++)); do'#10 +
            '    word="${COMP_WORDS[i]}"'#10 +
            '    case "$word" in -*) continue ;; esac'#10 +
            '    if [ -z "$path" ]; then candidate="$word"; else candidate="$path $word"; fi'#10 +
            '    if _' + Name + '_known "$candidate"; then path="$candidate"; fi'#10 +
            '  done'#10 +
            '  COMPREPLY=($(compgen -W "$(_' + Name + '_words "$path")" -- "$cur"))'#10 +
            '}'#10 +
            'complete -F _' + Name + ' ' + Root.Name + #10;
end;

function ZshScript(Root: TCommand; const Nodes: TNodes): string;
var
  Name, Known, Entry: string;
  I, J: Integer;
begin
  Name := Identifier(Root.Name);
  Result := '#compdef ' + Root.Name + #10 +
            '_' + Name + '() {'#10 +
            '  local path="" candidate word i'#10 +
            '  local -a items'#10 +
            '  for ((i=2; i<CURRENT; i++)); do'#10 +
            '    word="${words[i]}"'#10 +
            '    [[ "$word" == -* ]] && continue'#10 +
            '    if [[ -z "$path" ]]; then candidate="$word"; else candidate="$path $word"; fi'#10 +
            '    case "$candidate" in'#10;
  Known := '';
  for I := 0 to High(Nodes) do
  begin
    if I > 0 then
      Known := Known + ' | ';
    Known := Known + ShellQuote(Nodes[I].Path);
  end;
  Result := Result + '      ' + Known + ') path="$candidate" ;;'#10 +
            '    esac'#10 +
            '  done'#10 +
            '  case "$path" in'#10;
  for I := 0 to High(Nodes) do
  begin
    Result := Result + '    ' + ShellQuote(Nodes[I].Path) + ')'#10 + '      items=(';
    for J := 0 to High(Nodes[I].Items) do
    begin
      Entry := StringReplace(Nodes[I].Items[J].Text, ':', '\:', [rfReplaceAll]) + ':' +
               Nodes[I].Items[J].Description;
      if J > 0 then
        Result := Result + ' ';
      Result := Result + ShellQuote(Entry);
    end;
    Result := Result + ')'#10'      ;;'#10;
  end;
  Result := Result + '  esac'#10 +
            '  _describe -t commands ''' + Root.Name + ''' items'#10 +
            '}'#10 +
            'compdef _' + Name + ' ' + Root.Name + #10;
end;

function FishScript(Root: TCommand; const Nodes: TNodes): string;
var
  I, J, Start, Next: Integer;
  Condition, Path, Part: string;
  Item: TItem;
begin
  Result := '# fish completion for ' + Root.Name + #10 +
            'complete -c ' + Root.Name + ' -f'#10;
  for I := 0 to High(Nodes) do
  begin
    Path := Nodes[I].Path;
    if Path = '' then
      Condition := '__fish_use_subcommand'
    else
    begin
      Condition := '';
      Start := 1;
      while Start <= Length(Path) do
      begin
        Next := Start;
        while (Next <= Length(Path)) and (Path[Next] <> ' ') do
          Inc(Next);
        Part := Copy(Path, Start, Next - Start);
        if Condition <> '' then
          Condition := Condition + '; and ';
        Condition := Condition + '__fish_seen_subcommand_from ' + Part;
        Start := Next + 1;
      end;
    end;

    for J := 0 to High(Nodes[I].Items) do
    begin
      Item := Nodes[I].Items[J];
      if Item.IsFlag then
      begin
        if Copy(Item.Text, 1, 2) = '--' then
          Result := Result + 'complete -c ' + Root.Name + ' -n ' + ShellQuote(Condition) +
                    ' -l ' + Copy(Item.Text, 3, MaxInt) + ' -d ' + ShellQuote(Item.Description) + #10
        else
          Result := Result + 'complete -c ' + Root.Name + ' -n ' + ShellQuote(Condition) +
                    ' -s ' + Copy(Item.Text, 2, MaxInt) + ' -d ' + ShellQuote(Item.Description) + #10;
      end
      else
        Result := Result + 'complete -c ' + Root.Name + ' -n ' + ShellQuote(Condition) +
                  ' -a ' + ShellQuote(Item.Text) + ' -d ' + ShellQuote(Item.Description) + #10;
    end;
  end;
end;

function PowerShellScript(Root: TCommand; const Nodes: TNodes): string;
var
  I, J: Integer;
  Key: string;
begin
  Result := '# PowerShell completion for ' + Root.Name + #10 +
            'Register-ArgumentCompleter -Native -CommandName ' + PowerShellQuote(Root.Name) +
            ' -ScriptBlock {'#10 +
            '  param($wordToComplete, $commandAst, $cursorPosition)'#10 +
            '  $nodes = @{}'#10;
  for I := 0 to High(Nodes) do
  begin
    Key := Nodes[I].Path;
    if Key = '' then
      Key := '<root>';
    Result := Result + '  $nodes[' + PowerShellQuote(Key) + '] = @(';
    for J := 0 to High(Nodes[I].Items) do
    begin
      if J > 0 then
        Result := Result + ', ';
      Result := Result + PowerShellQuote(Nodes[I].Items[J].Text);
    end;
    Result := Result + ')'#10;
  end;
  Result := Result +
            '  $elements = @($commandAst.CommandElements | Select-Object -Skip 1 | ForEach-Object { $_.ToString() })'#10 +
            '  if ($wordToComplete -ne '''' -and $elements.Count -gt 0) { $elements = @($elements | Select-Object -SkipLast 1) }'#10 +
            '  $path = ''<root>'''#10 +
            '  foreach ($element in $elements) {'#10 +
            '    if ($element.StartsWith(''-'')) { continue }'#10 +
            '    $candidate = if ($path -eq ''<root>'') { $element } else { "$path $element" }'#10 +
            '    if ($nodes.ContainsKey($candidate)) { $path = $candidate }'#10 +
            '  }'#10 +
            '  $nodes[$path] | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {'#10 +
            '    [System.Management.Automation.CompletionResult]::new($_, $_, ''ParameterValue'', $_)'#10 +
            '  }'#10 +
            '}'#10;
end;

function GenerateCompletion(Root: TCommand; Shell: TShell): string;
var
  Nodes: TNodes;
begin
  Nodes := nil;
  CollectNodes(Root, '', Nodes);
  case Shell of
    shBash: Result := BashScript(Root, Nodes);
    shZsh:  Result := ZshScript(Root, Nodes);
    shFish: Result := FishScript(Root, Nodes);
  else
    Result := PowerShellScript(Root, Nodes);
  end;
end;

end.
