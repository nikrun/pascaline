unit Pascaline.Cli.Json.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, fpcunit, testregistry,
  Pascaline.Cli.Command, Pascaline.Cli.Json, Pascaline.Cli.TestKit;

type
  TCliJsonTests = class(TTestCase)
  private
    FRoot: TCommand;
    FSavedCodePage: TSystemCodePage;
    function ParseExport(const Command: TCommand): TJSONObject; overload;
    function ParseExport(const Command: TCommand;
      const Options: TCommandJsonOptions): TJSONObject; overload;
    function FindObjectByName(const Items: TJSONArray; const Name: string): TJSONObject;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ExportsFullCommandTreeWithMetadata;
    procedure ExcludesHiddenCommandsAndFlagsByDefault;
    procedure IncludesHiddenCommandsAndFlagsWhenRequested;
    procedure OmitsBuiltInFlagsWhenDisabled;
    procedure DoesNotDuplicateUserDeclaredHelpOrVersionFlags;
    procedure ExportsSubcommandWithInheritedFlags;
    procedure ExportsPassThroughAndVariadicArguments;
    procedure EscapesSpecialCharactersAndPreservesUtf8;
    procedure SupportsCompactOutput;
    procedure HandlesNilCommand;
  end;

implementation

function DummyHandler(Context: TCommandContext): Integer;
begin
  Result := 0;
end;

function TCliJsonTests.ParseExport(const Command: TCommand): TJSONObject;
begin
  Result := GetJSON(ExportCommandJson(Command)) as TJSONObject;
end;

function TCliJsonTests.ParseExport(const Command: TCommand;
  const Options: TCommandJsonOptions): TJSONObject;
begin
  Result := GetJSON(ExportCommandJson(Command, Options)) as TJSONObject;
end;

function TCliJsonTests.FindObjectByName(const Items: TJSONArray;
  const Name: string): TJSONObject;
var
  I: Integer;
  Candidate: TJSONObject;
begin
  Result := nil;
  for I := 0 to Items.Count - 1 do
  begin
    Candidate := Items.Objects[I];
    if Candidate.Strings['name'] = Name then
      Exit(Candidate);
  end;
end;

procedure TCliJsonTests.SetUp;
begin
  // FPC 3.2.2's jsonreader corrupts UTF-8 strings when DefaultSystemCodePage <> CP_UTF8
  // (as on Unix without cwstring). Align the test process code page with UTF-8.
  FSavedCodePage := DefaultSystemCodePage;
  SetMultiByteConversionCodePage(CP_UTF8);
  FRoot := BuildSampleTree;
end;

procedure TCliJsonTests.TearDown;
begin
  FRoot.Free;
  SetMultiByteConversionCodePage(FSavedCodePage);
end;

procedure TCliJsonTests.ExportsFullCommandTreeWithMetadata;
var
  RootDoc, Cmd, BuildCmd, SdkCmd, ListCmd, ExpCmd, FlagObj, ArgObj: TJSONObject;
  Flags, Commands, Args, Aliases: TJSONArray;
begin
  RootDoc := ParseExport(FRoot);
  try
    AssertEquals(CliJsonSchemaVersion, RootDoc.Integers['schemaVersion']);
    Cmd := RootDoc.Objects['command'];
    AssertEquals('nik', Cmd.Strings['name']);
    AssertEquals('nik', Cmd.Strings['path']);
    AssertEquals('nik <command> [--flags]', Cmd.Strings['usage']);
    AssertEquals('Toolchain for Free Pascal', Cmd.Strings['summary']);
    AssertEquals('1.2.3', Cmd.Strings['version']);
    AssertEquals('stable', Cmd.Strings['stability']);
    AssertFalse(Cmd.Booleans['hidden']);
    AssertFalse(Cmd.Booleans['passThrough']);
    AssertFalse(Cmd.Booleans['runnable']);
    AssertEquals(0, Cmd.Arrays['inheritedFlags'].Count);

    Flags := Cmd.Arrays['flags'];
    AssertEquals(4, Flags.Count);
    FlagObj := FindObjectByName(Flags, 'config');
    AssertNotNull(FlagObj);
    AssertEquals('c', FlagObj.Strings['short']);
    AssertEquals('string', FlagObj.Strings['kind']);
    AssertEquals('file', FlagObj.Strings['valueName']);
    AssertTrue(FlagObj.Booleans['persistent']);
    AssertFalse(FlagObj.Booleans['builtIn']);

    FlagObj := FindObjectByName(Flags, 'help');
    AssertNotNull(FlagObj);
    AssertEquals('h', FlagObj.Strings['short']);
    AssertEquals('bool', FlagObj.Strings['kind']);
    AssertTrue(FlagObj.Booleans['builtIn']);

    FlagObj := FindObjectByName(Flags, 'version');
    AssertNotNull(FlagObj);
    AssertEquals('V', FlagObj.Strings['short']);
    AssertTrue(FlagObj.Booleans['builtIn']);

    Commands := Cmd.Arrays['commands'];
    AssertEquals(3, Commands.Count);

    BuildCmd := FindObjectByName(Commands, 'build');
    AssertNotNull(BuildCmd);
    AssertEquals('nik build', BuildCmd.Strings['path']);
    AssertEquals('nik build [path] [--flags]', BuildCmd.Strings['usage']);
    AssertEquals('Compile a project with `nik.yaml`.', BuildCmd.Strings['description']);
    AssertEquals('```'#10'nik build -p release'#10'```', BuildCmd.Strings['examples']);
    AssertTrue(BuildCmd.Booleans['runnable']);
    AssertEquals(2, BuildCmd.Arrays['inheritedFlags'].Count);

    Args := BuildCmd.Arrays['arguments'];
    AssertEquals(1, Args.Count);
    ArgObj := Args.Objects[0];
    AssertEquals('path', ArgObj.Strings['name']);
    AssertEquals('Project directory', ArgObj.Strings['description']);
    AssertFalse(ArgObj.Booleans['required']);
    AssertFalse(ArgObj.Booleans['variadic']);

    FlagObj := FindObjectByName(BuildCmd.Arrays['flags'], 'profile');
    AssertNotNull(FlagObj);
    AssertEquals('debug', FlagObj.Strings['default']);
    FlagObj := FindObjectByName(BuildCmd.Arrays['flags'], 'jobs');
    AssertNotNull(FlagObj);
    AssertEquals('integer', FlagObj.Strings['kind']);
    AssertEquals('1', FlagObj.Strings['default']);

    SdkCmd := FindObjectByName(Commands, 'sdk');
    AssertNotNull(SdkCmd);
    AssertEquals('Core', SdkCmd.Strings['group']);
    AssertFalse(SdkCmd.Booleans['runnable']);

    ListCmd := FindObjectByName(SdkCmd.Arrays['commands'], 'list');
    AssertNotNull(ListCmd);
    Aliases := ListCmd.Arrays['aliases'];
    AssertEquals(1, Aliases.Count);
    AssertEquals('ls', Aliases.Strings[0]);

    ExpCmd := FindObjectByName(Commands, 'exp');
    AssertNotNull(ExpCmd);
    AssertEquals('experimental', ExpCmd.Strings['stability']);
  finally
    RootDoc.Free;
  end;
end;

procedure TCliJsonTests.ExcludesHiddenCommandsAndFlagsByDefault;
var
  HiddenFlag: TFlagSpec;
  RootDoc, Cmd, BuildCmd: TJSONObject;
begin
  HiddenFlag := BoolFlag('internal', #0, 'Internal option');
  HiddenFlag.Hidden := True;
  FRoot.FindChild('build').AddFlag(HiddenFlag);

  RootDoc := ParseExport(FRoot);
  try
    Cmd := RootDoc.Objects['command'];
    AssertNull(FindObjectByName(Cmd.Arrays['commands'], 'secret'));
    AssertNull(FindObjectByName(Cmd.Arrays['commands'], 'boom'));
    BuildCmd := FindObjectByName(Cmd.Arrays['commands'], 'build');
    AssertNull(FindObjectByName(BuildCmd.Arrays['flags'], 'internal'));
  finally
    RootDoc.Free;
  end;
end;

procedure TCliJsonTests.IncludesHiddenCommandsAndFlagsWhenRequested;
var
  HiddenFlag: TFlagSpec;
  Options: TCommandJsonOptions;
  RootDoc, Cmd, BuildCmd, FlagObj, SecretCmd: TJSONObject;
begin
  HiddenFlag := BoolFlag('internal', #0, 'Internal option');
  HiddenFlag.Hidden := True;
  FRoot.FindChild('build').AddFlag(HiddenFlag);

  Options := DefaultCommandJsonOptions;
  Options.IncludeHidden := True;
  RootDoc := ParseExport(FRoot, Options);
  try
    Cmd := RootDoc.Objects['command'];
    SecretCmd := FindObjectByName(Cmd.Arrays['commands'], 'secret');
    AssertNotNull(SecretCmd);
    AssertTrue(SecretCmd.Booleans['hidden']);
    AssertNotNull(FindObjectByName(Cmd.Arrays['commands'], 'boom'));

    BuildCmd := FindObjectByName(Cmd.Arrays['commands'], 'build');
    FlagObj := FindObjectByName(BuildCmd.Arrays['flags'], 'internal');
    AssertNotNull(FlagObj);
    AssertTrue(FlagObj.Booleans['hidden']);
  finally
    RootDoc.Free;
  end;
end;

procedure TCliJsonTests.OmitsBuiltInFlagsWhenDisabled;
var
  Options: TCommandJsonOptions;
  RootDoc, Cmd, BuildCmd: TJSONObject;
begin
  Options := DefaultCommandJsonOptions;
  Options.IncludeBuiltInFlags := False;
  RootDoc := ParseExport(FRoot, Options);
  try
    Cmd := RootDoc.Objects['command'];
    AssertEquals(2, Cmd.Arrays['flags'].Count);
    AssertNull(FindObjectByName(Cmd.Arrays['flags'], 'help'));
    AssertNull(FindObjectByName(Cmd.Arrays['flags'], 'version'));

    BuildCmd := FindObjectByName(Cmd.Arrays['commands'], 'build');
    AssertNull(FindObjectByName(BuildCmd.Arrays['flags'], 'help'));
  finally
    RootDoc.Free;
  end;
end;

procedure TCliJsonTests.DoesNotDuplicateUserDeclaredHelpOrVersionFlags;
var
  Root: TCommand;
  RootDoc: TJSONObject;
  Flags: TJSONArray;
  I, HelpCount, VersionCount: Integer;
begin
  Root := TCommand.Create('tool', 'Custom flags');
  try
    Root.Version := '2.0.0';
    Root.AddFlag(BoolFlag('help', '?', 'Custom help'));
    Root.AddFlag(BoolFlag('version', 'v', 'Custom version'));

    RootDoc := ParseExport(Root);
    try
      Flags := RootDoc.Objects['command'].Arrays['flags'];
      HelpCount := 0;
      VersionCount := 0;
      for I := 0 to Flags.Count - 1 do
      begin
        if Flags.Objects[I].Strings['name'] = 'help' then
        begin
          Inc(HelpCount);
          AssertFalse(Flags.Objects[I].Booleans['builtIn']);
          AssertEquals('Custom help', Flags.Objects[I].Strings['description']);
        end;
        if Flags.Objects[I].Strings['name'] = 'version' then
        begin
          Inc(VersionCount);
          AssertFalse(Flags.Objects[I].Booleans['builtIn']);
          AssertEquals('Custom version', Flags.Objects[I].Strings['description']);
        end;
      end;
      AssertEquals(1, HelpCount);
      AssertEquals(1, VersionCount);
    finally
      RootDoc.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TCliJsonTests.ExportsSubcommandWithInheritedFlags;
var
  InstallCmd: TCommand;
  RootDoc, Cmd, ArgObj: TJSONObject;
begin
  InstallCmd := FRoot.FindChild('sdk').FindChild('install');
  RootDoc := ParseExport(InstallCmd);
  try
    Cmd := RootDoc.Objects['command'];
    AssertEquals('nik sdk install', Cmd.Strings['path']);
    AssertEquals('nik sdk install <version> [--flags]', Cmd.Strings['usage']);
    AssertEquals(1, Cmd.Arrays['arguments'].Count);
    ArgObj := Cmd.Arrays['arguments'].Objects[0];
    AssertEquals('version', ArgObj.Strings['name']);
    AssertTrue(ArgObj.Booleans['required']);
    AssertNotNull(FindObjectByName(Cmd.Arrays['flags'], 'help'));
    AssertNull(FindObjectByName(Cmd.Arrays['flags'], 'version'));
    AssertEquals(2, Cmd.Arrays['inheritedFlags'].Count);
    AssertNotNull(FindObjectByName(Cmd.Arrays['inheritedFlags'], 'config'));
    AssertNotNull(FindObjectByName(Cmd.Arrays['inheritedFlags'], 'verbose'));
  finally
    RootDoc.Free;
  end;
end;

procedure TCliJsonTests.ExportsPassThroughAndVariadicArguments;
var
  Root, ExecCmd: TCommand;
  RootDoc, Cmd, ArgObj: TJSONObject;
begin
  Root := TCommand.Create('nik', 'Runner');
  try
    ExecCmd := Root.AddCommand(TCommand.Create('exec', 'Run external command'));
    ExecCmd.PassThrough := True;
    ExecCmd.AddArgument('filters', 'Optional filters', False, True);
    ExecCmd.Handler := @DummyHandler;

    RootDoc := ParseExport(ExecCmd);
    try
      Cmd := RootDoc.Objects['command'];
      AssertTrue(Cmd.Booleans['passThrough']);
      AssertEquals('nik exec [filters...] [-- args...]', Cmd.Strings['usage']);
      ArgObj := Cmd.Arrays['arguments'].Objects[0];
      AssertEquals('filters', ArgObj.Strings['name']);
      AssertFalse(ArgObj.Booleans['required']);
      AssertTrue(ArgObj.Booleans['variadic']);
    finally
      RootDoc.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TCliJsonTests.EscapesSpecialCharactersAndPreservesUtf8;
const
  Utf8Tail = #$C3#$A4#$C3#$B6#$C3#$BC' '#$E3#$81#$93#$E3#$82#$93;
  ExpectedJsonValue = '"Quote \"hi\" \\ slash \b\t\n\f\r ctrl \u0001\u001b utf8 ' + Utf8Tail + '"';
var
  Root, AsciiRoot: TCommand;
  RootDoc, Cmd: TJSONObject;
  TrickyText, RawJson, AsciiCpJson: string;
begin
  TrickyText := 'Quote "hi" \ slash '#8#9#10#12#13' ctrl '#$01#$1B' utf8 ' + Utf8Tail;
  Root := TCommand.Create('tool', TrickyText);
  try
    Root.Description := TrickyText;
    RawJson := ExportCommandJson(Root);
    AssertTrue(Pos('"summary": ' + ExpectedJsonValue, RawJson) > 0);
    AssertTrue(Pos('"description": ' + ExpectedJsonValue, RawJson) > 0);

    // ExportCommandJson itself must emit identical UTF-8 bytes even when
    // DefaultSystemCodePage is CP_ASCII (the Unix default without cwstring).
    SetMultiByteConversionCodePage(CP_ASCII);
    try
      AsciiRoot := TCommand.Create(Copy('tool', 1, 4), Copy(TrickyText, 1, Length(TrickyText)));
      try
        AsciiRoot.Description := Copy(TrickyText, 1, Length(TrickyText));
        AsciiCpJson := ExportCommandJson(AsciiRoot);
        AssertTrue(Pos('"summary": ' + ExpectedJsonValue, AsciiCpJson) > 0);
      finally
        AsciiRoot.Free;
      end;
    finally
      SetMultiByteConversionCodePage(CP_UTF8);
    end;

    RootDoc := ParseExport(Root);
    try
      Cmd := RootDoc.Objects['command'];
      AssertEquals(TrickyText, Cmd.Strings['summary']);
      AssertEquals(TrickyText, Cmd.Strings['description']);
    finally
      RootDoc.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TCliJsonTests.SupportsCompactOutput;
var
  Options: TCommandJsonOptions;
  JsonText: string;
  RootDoc: TJSONObject;
begin
  Options := DefaultCommandJsonOptions;
  Options.Pretty := False;
  JsonText := ExportCommandJson(FRoot, Options);
  AssertEquals(0, Pos(#10, JsonText));
  AssertEquals(0, Pos(#13, JsonText));

  RootDoc := GetJSON(JsonText) as TJSONObject;
  try
    AssertEquals(CliJsonSchemaVersion, RootDoc.Integers['schemaVersion']);
    AssertEquals('nik', RootDoc.Objects['command'].Strings['name']);
  finally
    RootDoc.Free;
  end;
end;

procedure TCliJsonTests.HandlesNilCommand;
var
  RootDoc: TJSONObject;
begin
  RootDoc := ParseExport(nil);
  try
    AssertEquals(CliJsonSchemaVersion, RootDoc.Integers['schemaVersion']);
    AssertTrue(RootDoc.Find('command').JSONType = jtNull);
  finally
    RootDoc.Free;
  end;
end;

initialization
  RegisterTest(TCliJsonTests);

end.
