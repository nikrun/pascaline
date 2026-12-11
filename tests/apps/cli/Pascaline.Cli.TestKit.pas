unit Pascaline.Cli.TestKit;

{$mode objfpc}{$H+}

{ Shared by the CLI tests: a small command tree and helpers. Not a test unit. }

interface

uses
  SysUtils, Pascaline.Text, Pascaline.Cli.Command;

{ nik 1.2.3 with the commands build, sdk (list, install), exp, and the hidden
  commands secret and boom. Persistent flags: --config/-c <file>, --verbose/-v. }
function BuildSampleTree: TCommand;

function Args(const Items: array of string): TTextLines;

function Join(const Lines: array of string): string;

implementation

uses
  Pascaline.Style.Table;

function BuildHandler(Context: TCommandContext): Integer;
var
  Path: string;
begin
  Path := '-';
  if Length(Context.Args) > 0 then
    Path := Context.Args[0];
  Context.WriteLine('build profile=' + Context.FlagString('profile') +
    ' jobs=' + IntToStr(Context.FlagInteger('jobs')) +
    ' clean=' + BoolToStr(Context.FlagBool('clean'), True) +
    ' verbose=' + BoolToStr(Context.FlagBool('verbose'), True) +
    ' path=' + Path);
  Result := 0;
end;

function ListHandler(Context: TCommandContext): Integer;
var
  Table: ITable;
begin
  Table := NewTable;
  Table.AddColumn('Name', caLeft);
  Table.AddColumn('Version', caLeft);
  Table.AddRow(['alpha', '3.2.2']);
  Table.AddRow(['beta', '3.3.1']);
  Context.Emit(Table);
  Result := 0;
end;

function InstallHandler(Context: TCommandContext): Integer;
begin
  Context.WriteLine('install ' + Context.Args[0]);
  Result := 0;
end;

function BoomHandler(Context: TCommandContext): Integer;
begin
  raise Exception.Create('kaboom');
  Result := 0;
end;

function BuildSampleTree: TCommand;
var
  Config, Verbose, Profile, Jobs, Clean: TFlagSpec;
  Build, Sdk, List, Install, Experimental, Secret, Boom: TCommand;
begin
  Result := TCommand.Create('nik', 'Toolchain for Free Pascal');
  Result.Version := '1.2.3';

  Config := StringFlag('config', 'c', 'file', 'Path to the config file');
  Config.Persistent := True;
  Result.AddFlag(Config);
  Verbose := BoolFlag('verbose', 'v', 'Show details');
  Verbose.Persistent := True;
  Result.AddFlag(Verbose);

  Build := Result.AddCommand(TCommand.Create('build', 'Compile a project'));
  Build.Description := 'Compile a project with `nik.yaml`.';
  Build.Examples := '```'#10'nik build -p release'#10'```';
  Profile := StringFlag('profile', 'p', 'name', 'Build profile');
  Profile.Default := 'debug';
  Build.AddFlag(Profile);
  Jobs := IntegerFlag('jobs', 'j', 'n', 'Parallel jobs');
  Jobs.Default := '1';
  Build.AddFlag(Jobs);
  Clean := BoolFlag('clean', 'x', 'Rebuild everything');
  Build.AddFlag(Clean);
  Build.AddArgument('path', 'Project directory', False, False);
  Build.Handler := @BuildHandler;

  Sdk := Result.AddCommand(TCommand.Create('sdk', 'Manage SDKs'));
  Sdk.Group := 'Core';
  List := Sdk.AddCommand(TCommand.Create('list', 'List installed SDKs'));
  List.SetAliases(['ls']);
  List.Handler := @ListHandler;
  Install := Sdk.AddCommand(TCommand.Create('install', 'Install an SDK'));
  Install.AddArgument('version', 'Free Pascal version', True, False);
  Install.Handler := @InstallHandler;

  Experimental := Result.AddCommand(TCommand.Create('exp', 'Try it'));
  Experimental.Stability := stExperimental;

  Secret := Result.AddCommand(TCommand.Create('secret', 'Not listed'));
  Secret.Hidden := True;

  Boom := Result.AddCommand(TCommand.Create('boom', 'Always fails'));
  Boom.Hidden := True;
  Boom.Handler := @BoomHandler;
end;

function Args(const Items: array of string): TTextLines;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Items));
  for I := 0 to High(Items) do
    Result[I] := Items[I];
end;

function Join(const Lines: array of string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Lines) do
  begin
    if I > 0 then
      Result := Result + LineEnding;
    Result := Result + Lines[I];
  end;
end;

end.
