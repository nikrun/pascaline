{
  Pascaline.Cli.Parser - turns a list of arguments into a command and its input.

  Rules (the conventions of cobra and clap):
    - the first words that name sub commands select the command
    - --name, --name=value, --name value, -n, -n value, -nvalue, and clusters
      of boolean short flags (-abc)
    - -- ends the flags, everything after it is a positional argument (for a command
      with PassThrough: handed over untouched, see TParseResult.PassThroughArgs)
    - persistent flags of a command are accepted on all its sub commands
    - --help / -h always ask for help, --version / -V when the root has a version
    - mistakes yield an error and, when a close match exists, a suggestion

  Part of Pascaline (https://github.com/nikrun). License: MIT.
}
unit Pascaline.Cli.Parser;

{$mode objfpc}{$H+}

interface

uses
  Pascaline.Text, Pascaline.Cli.Command;

{ Parses `Args` against the command tree rooted at `Root`.

  Parsing rules:
  * Leading non-flag words resolve subcommands (or their aliases).
  * Supports `--name`, `--name=value`, `--name value`, `-n`, `-n value`, `-nvalue`, and boolean short-flag clusters (`-abc`).
  * `--` ends flag parsing; remaining tokens become positional arguments (or `PassThroughArgs` when `Command.PassThrough` is `True`).
  * Persistent flags on ancestor commands are accepted on all subcommands.
  * `--help` / `-h` sets `HelpRequested`; `--version` / `-V` sets `VersionRequested` when `Root.Version <> ''`.
  * Validates required flags, integer values, and positional argument counts, attaching a `Suggestion` when a close match exists.

  **Ownership:** The caller is responsible for freeing the returned `TParseResult`. }
function ParseCommandLine(Root: TCommand; const Args: TTextLines): TParseResult;

{ Computes the Levenshtein single-character edit distance between `Left` and `Right`. }
function EditDistance(const Left, Right: string): Integer;

{ Returns the candidate from `Candidates` closest to `Word` (case-insensitive,
  at most 2 edits away and strictly fewer edits than `Length(Word)`), or `''`. }
function SuggestClosest(const Word: string; const Candidates: array of string): string;

implementation

uses
  SysUtils;

function EditDistance(const Left, Right: string): Integer;
var
  Previous, Current: array of Integer;
  I, J, Cost: Integer;
begin
  SetLength(Previous, Length(Right) + 1);
  SetLength(Current, Length(Right) + 1);
  for J := 0 to Length(Right) do
    Previous[J] := J;
  for I := 1 to Length(Left) do
  begin
    Current[0] := I;
    for J := 1 to Length(Right) do
    begin
      if Left[I] = Right[J] then
        Cost := 0
      else
        Cost := 1;
      Current[J] := Previous[J] + 1;
      if Current[J - 1] + 1 < Current[J] then
        Current[J] := Current[J - 1] + 1;
      if Previous[J - 1] + Cost < Current[J] then
        Current[J] := Previous[J - 1] + Cost;
    end;
    Previous := Copy(Current, 0, Length(Current));
  end;
  Result := Previous[Length(Right)];
end;

function SuggestClosest(const Word: string; const Candidates: array of string): string;
var
  I, Distance, Best: Integer;
begin
  Result := '';
  Best := 3;
  for I := 0 to High(Candidates) do
  begin
    Distance := EditDistance(LowerCase(Word), LowerCase(Candidates[I]));
    if (Distance < Best) and (Distance < Length(Word)) then
    begin
      Best := Distance;
      Result := Candidates[I];
    end;
  end;
end;

type
  TParser = class
  private
    FRoot: TCommand;
    FCurrent: TCommand;
    FArgs: TTextLines;
    FIndex: Integer;
    FResult: TParseResult;
    FPositional: TTextLines;
    FPassThrough: TTextLines;
    FFlagsDone: Boolean;
    procedure AddPositional(const Value: string);
    function VisibleFlagNames: TTextLines;
    function ChildNames: TTextLines;
    procedure Assign(const Flag: TFlagSpec; const Display: string; HasValue: Boolean;
      const Value: string);
    procedure HandleWord(const Arg: string);
    procedure HandleLong(const Arg: string);
    procedure HandleShort(const Arg: string);
    procedure Validate;
  public
    constructor Create(Root: TCommand; const Args: TTextLines);
    function Run: TParseResult;
  end;

constructor TParser.Create(Root: TCommand; const Args: TTextLines);
begin
  inherited Create;
  FRoot := Root;
  FCurrent := Root;
  FArgs := Args;
end;

procedure TParser.AddPositional(const Value: string);
begin
  SetLength(FPositional, Length(FPositional) + 1);
  FPositional[High(FPositional)] := Value;
end;

function TParser.VisibleFlagNames: TTextLines;
var
  Own, FromParents: TFlagSpecs;
  I: Integer;
begin
  Result := nil;
  Own := FCurrent.OwnFlags;
  FromParents := FCurrent.InheritedFlags;
  for I := 0 to High(Own) do
    if not Own[I].Hidden then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Own[I].Name;
    end;
  for I := 0 to High(FromParents) do
    if not FromParents[I].Hidden then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FromParents[I].Name;
    end;
  SetLength(Result, Length(Result) + 1);
  Result[High(Result)] := 'help';
  if FRoot.Version <> '' then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := 'version';
  end;
end;

function TParser.ChildNames: TTextLines;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FCurrent.ChildCount - 1 do
    if not FCurrent.Children[I].Hidden then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FCurrent.Children[I].Name;
    end;
end;

procedure TParser.Assign(const Flag: TFlagSpec; const Display: string; HasValue: Boolean;
  const Value: string);
var
  Given: string;
  Number: Integer;
begin
  Given := Value;
  if Flag.Kind = fkBool then
  begin
    if not HasValue then
      Given := 'true'
    else
    begin
      Given := LowerCase(Given);
      if (Given <> 'true') and (Given <> 'false') then
      begin
        FResult.Fail(peInvalidValue,
          Format('invalid value "%s" for flag %s (expected true or false)', [Value, Display]), '');
        Exit;
      end;
    end;
  end
  else if not HasValue then
  begin
    if FIndex >= Length(FArgs) then
    begin
      FResult.Fail(peMissingValue, 'flag needs a value: ' + Display, '');
      Exit;
    end;
    Given := FArgs[FIndex];
    Inc(FIndex);
  end;

  if (Flag.Kind = fkInteger) and (not TryStrToInt(Given, Number)) then
  begin
    FResult.Fail(peInvalidValue,
      Format('invalid value "%s" for flag %s (expected a whole number)', [Given, Display]), '');
    Exit;
  end;
  FResult.SetValue(Flag.Name, Given);
end;

procedure TParser.HandleWord(const Arg: string);
var
  Child: TCommand;
begin
  if (Length(FPositional) = 0) and (FCurrent.ChildCount > 0) then
  begin
    Child := FCurrent.FindChild(Arg);
    if Child <> nil then
    begin
      FCurrent := Child;
      Exit;
    end;
    if Length(FCurrent.Arguments) = 0 then
    begin
      FResult.Fail(peUnknownCommand,
        Format('unknown command "%s" for "%s"', [Arg, FCurrent.Path]),
        SuggestClosest(Arg, ChildNames));
      Exit;
    end;
  end;
  AddPositional(Arg);
end;

procedure TParser.HandleLong(const Arg: string);
var
  Body, Name, Value, Close: string;
  EqualsAt: Integer;
  HasValue: Boolean;
  Flag: TFlagSpec;
begin
  Body := Copy(Arg, 3, MaxInt);
  EqualsAt := Pos('=', Body);
  HasValue := EqualsAt > 0;
  if HasValue then
  begin
    Name := Copy(Body, 1, EqualsAt - 1);
    Value := Copy(Body, EqualsAt + 1, MaxInt);
  end
  else
  begin
    Name := Body;
    Value := '';
  end;

  if FCurrent.FindFlag(Name, Flag) then
    Assign(Flag, '--' + Name, HasValue, Value)
  else if Name = 'help' then
    FResult.HelpRequested := True
  else if (Name = 'version') and (FRoot.Version <> '') then
    FResult.VersionRequested := True
  else
  begin
    Close := SuggestClosest(Name, VisibleFlagNames);
    if Close <> '' then
      Close := '--' + Close;
    FResult.Fail(peUnknownFlag, 'unknown flag: --' + Name, Close);
  end;
end;

procedure TParser.HandleShort(const Arg: string);
var
  J: Integer;
  Letter: Char;
  Rest: string;
  Flag: TFlagSpec;
begin
  J := 2;
  while (J <= Length(Arg)) and (FResult.Error = peNone) do
  begin
    Letter := Arg[J];
    if FCurrent.FindShortFlag(Letter, Flag) then
    begin
      if Flag.Kind = fkBool then
        Assign(Flag, '-' + Letter, False, '')
      else
      begin
        Rest := Copy(Arg, J + 1, MaxInt);
        if (Rest <> '') and (Rest[1] = '=') then
          Delete(Rest, 1, 1);
        Assign(Flag, '-' + Letter, Rest <> '', Rest);
        Break;
      end;
    end
    else if Letter = 'h' then
      FResult.HelpRequested := True
    else if (Letter = 'V') and (FRoot.Version <> '') then
      FResult.VersionRequested := True
    else
      FResult.Fail(peUnknownFlag, 'unknown flag: -' + Letter, '');
    Inc(J);
  end;
end;

procedure TParser.Validate;
var
  Flags: TFlagSpecs;
  Specs: TArgSpecs;
  I: Integer;
begin
  Flags := FCurrent.OwnFlags;
  for I := 0 to High(Flags) do
    if Flags[I].Required and (not FResult.IsSet(Flags[I].Name)) then
    begin
      FResult.Fail(peMissingFlag, 'required flag --' + Flags[I].Name + ' not set', '');
      Exit;
    end;
  Flags := FCurrent.InheritedFlags;
  for I := 0 to High(Flags) do
    if Flags[I].Required and (not FResult.IsSet(Flags[I].Name)) then
    begin
      FResult.Fail(peMissingFlag, 'required flag --' + Flags[I].Name + ' not set', '');
      Exit;
    end;

  Specs := FCurrent.Arguments;
  if Length(Specs) > 0 then
  begin
    for I := 0 to High(Specs) do
      if Specs[I].Required and (I >= Length(FPositional)) then
      begin
        FResult.Fail(peMissingArgument, 'missing required argument <' + Specs[I].Name + '>', '');
        Exit;
      end;
    if (not Specs[High(Specs)].Variadic) and (Length(FPositional) > Length(Specs)) then
      FResult.Fail(peTooManyArguments,
        'unexpected argument "' + FPositional[Length(Specs)] + '"', '');
  end
  else if (FCurrent.ChildCount = 0) and (Length(FPositional) > 0) then
    FResult.Fail(peTooManyArguments, 'unexpected argument "' + FPositional[0] + '"', '');
end;

function TParser.Run: TParseResult;
var
  Arg: string;
begin
  FResult := TParseResult.Create;
  FResult.Command := FRoot;
  while (FIndex < Length(FArgs)) and (FResult.Error = peNone) do
  begin
    Arg := FArgs[FIndex];
    Inc(FIndex);
    if FFlagsDone or (Length(Arg) < 2) or (Arg[1] <> '-') then
      HandleWord(Arg)
    else if (Arg = '--') and FCurrent.PassThrough then
    begin
      FPassThrough := Copy(FArgs, FIndex, Length(FArgs) - FIndex);
      FIndex := Length(FArgs);
    end
    else if Arg = '--' then
      FFlagsDone := True
    else if Copy(Arg, 1, 2) = '--' then
      HandleLong(Arg)
    else
      HandleShort(Arg);
  end;

  FResult.Command := FCurrent;
  FResult.Args := FPositional;
  FResult.PassThroughArgs := FPassThrough;
  if (FResult.Error = peNone) and (not FResult.HelpRequested) and
     (not FResult.VersionRequested) then
    Validate;
  Result := FResult;
end;

function ParseCommandLine(Root: TCommand; const Args: TTextLines): TParseResult;
var
  Parser: TParser;
begin
  Parser := TParser.Create(Root, Args);
  try
    Result := Parser.Run;
  finally
    Parser.Free;
  end;
end;

end.
