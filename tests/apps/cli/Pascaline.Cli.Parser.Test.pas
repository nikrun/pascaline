unit Pascaline.Cli.Parser.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Cli.Command, Pascaline.Cli.Parser,
  Pascaline.Cli.TestKit;

type
  TParserTests = class(TTestCase)
  private
    FRoot: TCommand;
    FParsed: TParseResult;
    procedure Parse(const Items: array of string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SelectsNestedCommands;
    procedure SelectsCommandsByAlias;
    procedure ParsesLongFlagsInAllForms;
    procedure ParsesShortFlagsInAllForms;
    procedure UsesDefaultsForFlagsThatWereNotGiven;
    procedure ParsesBooleanFlags;
    procedure RejectsInvalidBooleanValues;
    procedure ParsesIntegerFlags;
    procedure ParsesClustersOfShortFlags;
    procedure AcceptsPersistentFlagsBeforeAndAfterSubcommands;
    procedure RejectsNonPersistentFlagsOnTheParent;
    procedure SuggestsCloseFlags;
    procedure SuggestsCloseCommands;
    procedure ReportsMissingValues;
    procedure RecognizesHelpAndVersion;
    procedure RejectsVersionWithoutAVersion;
    procedure ChecksRequiredArguments;
    procedure ChecksTooManyArguments;
    procedure RejectsArgumentsForLeafCommandsWithoutArguments;
    procedure DoubleDashEndsTheFlags;
    procedure HandsEverythingAfterDoubleDashToPassThroughCommands;
    procedure SelectsAGroupCommandWithoutError;
    procedure ChecksRequiredFlags;
    procedure AcceptsVariadicArguments;
  end;

  TDistanceTests = class(TTestCase)
  published
    procedure CountsEdits;
    procedure SuggestsTheClosestCandidate;
  end;

implementation

procedure TParserTests.Parse(const Items: array of string);
begin
  FreeAndNil(FParsed);
  FParsed := ParseCommandLine(FRoot, Args(Items));
end;

procedure TParserTests.SetUp;
begin
  FRoot := BuildSampleTree;
  FParsed := nil;
end;

procedure TParserTests.TearDown;
begin
  FParsed.Free;
  FRoot.Free;
end;

procedure TParserTests.SelectsNestedCommands;
begin
  Parse(['sdk', 'install', '3.2.2']);
  AssertTrue(FParsed.Error = peNone);
  AssertEquals('install', FParsed.Command.Name);
  AssertEquals(1, Length(FParsed.Args));
  AssertEquals('3.2.2', FParsed.Args[0]);
end;

procedure TParserTests.SelectsCommandsByAlias;
begin
  Parse(['sdk', 'ls']);
  AssertTrue(FParsed.Error = peNone);
  AssertEquals('list', FParsed.Command.Name);
end;

procedure TParserTests.ParsesLongFlagsInAllForms;
begin
  Parse(['build', '--profile', 'release']);
  AssertEquals('release', FParsed.GetString('profile'));
  Parse(['build', '--profile=release']);
  AssertEquals('release', FParsed.GetString('profile'));
  Parse(['build', '--profile=a=b']);
  AssertEquals('a=b', FParsed.GetString('profile'));
end;

procedure TParserTests.ParsesShortFlagsInAllForms;
begin
  Parse(['build', '-p', 'release']);
  AssertEquals('release', FParsed.GetString('profile'));
  Parse(['build', '-prelease']);
  AssertEquals('release', FParsed.GetString('profile'));
  Parse(['build', '-p=release']);
  AssertEquals('release', FParsed.GetString('profile'));
end;

procedure TParserTests.UsesDefaultsForFlagsThatWereNotGiven;
begin
  Parse(['build']);
  AssertEquals('debug', FParsed.GetString('profile'));
  AssertFalse(FParsed.IsSet('profile'));
  AssertEquals(1, FParsed.GetInteger('jobs'));
  AssertFalse(FParsed.GetBool('clean'));
end;

procedure TParserTests.ParsesBooleanFlags;
begin
  Parse(['build', '--clean']);
  AssertTrue(FParsed.GetBool('clean'));
  Parse(['build', '--clean=false']);
  AssertFalse(FParsed.GetBool('clean'));
  AssertTrue(FParsed.IsSet('clean'));
  Parse(['build', '--clean=TRUE']);
  AssertTrue(FParsed.GetBool('clean'));
end;

procedure TParserTests.RejectsInvalidBooleanValues;
begin
  Parse(['build', '--clean=maybe']);
  AssertTrue(FParsed.Error = peInvalidValue);
  AssertTrue(Pos('--clean', FParsed.ErrorMessage) > 0);
end;

procedure TParserTests.ParsesIntegerFlags;
begin
  Parse(['build', '--jobs', '4']);
  AssertEquals(4, FParsed.GetInteger('jobs'));
  Parse(['build', '-j8']);
  AssertEquals(8, FParsed.GetInteger('jobs'));
  Parse(['build', '--jobs', 'many']);
  AssertTrue(FParsed.Error = peInvalidValue);
end;

procedure TParserTests.ParsesClustersOfShortFlags;
begin
  Parse(['build', '-vx']);
  AssertTrue(FParsed.Error = peNone);
  AssertTrue(FParsed.GetBool('verbose'));
  AssertTrue(FParsed.GetBool('clean'));
  Parse(['build', '-vxp', 'release']);
  AssertTrue(FParsed.GetBool('verbose'));
  AssertEquals('release', FParsed.GetString('profile'));
end;

procedure TParserTests.AcceptsPersistentFlagsBeforeAndAfterSubcommands;
begin
  Parse(['--verbose', 'build']);
  AssertTrue(FParsed.Error = peNone);
  AssertTrue(FParsed.GetBool('verbose'));
  AssertEquals('build', FParsed.Command.Name);
  Parse(['build', '--config', 'x.yaml', '--verbose']);
  AssertEquals('x.yaml', FParsed.GetString('config'));
  AssertTrue(FParsed.GetBool('verbose'));
end;

procedure TParserTests.RejectsNonPersistentFlagsOnTheParent;
begin
  Parse(['--profile', 'release', 'build']);
  AssertTrue(FParsed.Error = peUnknownFlag);
  AssertEquals('unknown flag: --profile', FParsed.ErrorMessage);
end;

procedure TParserTests.SuggestsCloseFlags;
begin
  Parse(['build', '--claen']);
  AssertTrue(FParsed.Error = peUnknownFlag);
  AssertEquals('--clean', FParsed.Suggestion);
  Parse(['build', '--zzzzzz']);
  AssertEquals('', FParsed.Suggestion);
end;

procedure TParserTests.SuggestsCloseCommands;
begin
  Parse(['biuld']);
  AssertTrue(FParsed.Error = peUnknownCommand);
  AssertEquals('unknown command "biuld" for "nik"', FParsed.ErrorMessage);
  AssertEquals('build', FParsed.Suggestion);
  Parse(['sdk', 'instal']);
  AssertEquals('install', FParsed.Suggestion);
end;

procedure TParserTests.ReportsMissingValues;
begin
  Parse(['build', '--profile']);
  AssertTrue(FParsed.Error = peMissingValue);
  Parse(['build', '-p']);
  AssertTrue(FParsed.Error = peMissingValue);
end;

procedure TParserTests.RecognizesHelpAndVersion;
begin
  Parse(['build', '--help']);
  AssertTrue(FParsed.HelpRequested);
  AssertEquals('build', FParsed.Command.Name);
  Parse(['-h']);
  AssertTrue(FParsed.HelpRequested);
  Parse(['--version']);
  AssertTrue(FParsed.VersionRequested);
  Parse(['-V']);
  AssertTrue(FParsed.VersionRequested);
  Parse(['sdk', 'install', '--help']);
  AssertTrue(FParsed.Error = peNone);          // help skips the argument check
  AssertTrue(FParsed.HelpRequested);
end;

procedure TParserTests.RejectsVersionWithoutAVersion;
begin
  FRoot.Version := '';
  Parse(['--version']);
  AssertTrue(FParsed.Error = peUnknownFlag);
end;

procedure TParserTests.ChecksRequiredArguments;
begin
  Parse(['sdk', 'install']);
  AssertTrue(FParsed.Error = peMissingArgument);
  AssertEquals('missing required argument <version>', FParsed.ErrorMessage);
end;

procedure TParserTests.ChecksTooManyArguments;
begin
  Parse(['sdk', 'install', '1', '2']);
  AssertTrue(FParsed.Error = peTooManyArguments);
  AssertEquals('unexpected argument "2"', FParsed.ErrorMessage);
end;

procedure TParserTests.RejectsArgumentsForLeafCommandsWithoutArguments;
begin
  Parse(['exp', 'x']);
  AssertTrue(FParsed.Error = peTooManyArguments);
  Parse(['build', 'src']);                       // build declares [path]
  AssertTrue(FParsed.Error = peNone);
  AssertEquals('src', FParsed.Args[0]);
end;

procedure TParserTests.DoubleDashEndsTheFlags;
begin
  Parse(['build', '--', '--clean']);
  AssertTrue(FParsed.Error = peNone);
  AssertFalse(FParsed.GetBool('clean'));
  AssertEquals('--clean', FParsed.Args[0]);
end;

procedure TParserTests.HandsEverythingAfterDoubleDashToPassThroughCommands;
var
  Tree, Runner: TCommand;
  Flag: TFlagSpec;
begin
  Tree := TCommand.Create('x', 'Tool');
  try
    Runner := Tree.AddCommand(TCommand.Create('run', 'Run a program'));
    Runner.PassThrough := True;
    Runner.AddArgument('source', 'What to run', False, False);
    Flag := BoolFlag('clean', #0, 'Rebuild');
    Runner.AddFlag(Flag);

    FreeAndNil(FParsed);
    FParsed := ParseCommandLine(Tree, Args(['run', 'app.pas', '--clean', '--', '--port', '8080', 'a b']));
    AssertTrue(FParsed.Error = peNone);
    AssertTrue(FParsed.GetBool('clean'));
    AssertEquals(1, Length(FParsed.Args));
    AssertEquals('app.pas', FParsed.Args[0]);
    AssertEquals(3, Length(FParsed.PassThroughArgs));
    AssertEquals('--port', FParsed.PassThroughArgs[0]);
    AssertEquals('a b', FParsed.PassThroughArgs[2]);

    FreeAndNil(FParsed);
    FParsed := ParseCommandLine(Tree, Args(['run', '--', '--port']));
    AssertTrue(FParsed.Error = peNone);
    AssertEquals(0, Length(FParsed.Args));
    AssertEquals('--port', FParsed.PassThroughArgs[0]);

    FreeAndNil(FParsed);
    FParsed := ParseCommandLine(Tree, Args(['run', 'a', 'b', '--', 'c']));
    AssertTrue(FParsed.Error = peTooManyArguments);
  finally
    FreeAndNil(FParsed);
    Tree.Free;
  end;
end;

procedure TParserTests.SelectsAGroupCommandWithoutError;
begin
  Parse(['sdk']);
  AssertTrue(FParsed.Error = peNone);
  AssertEquals('sdk', FParsed.Command.Name);
  Parse([]);
  AssertTrue(FParsed.Error = peNone);
  AssertEquals('nik', FParsed.Command.Name);
end;

procedure TParserTests.ChecksRequiredFlags;
var
  Name: TFlagSpec;
begin
  Name := StringFlag('name', #0, 'value', 'A name');
  Name.Required := True;
  FRoot.FindChild('exp').AddFlag(Name);
  Parse(['exp']);
  AssertTrue(FParsed.Error = peMissingFlag);
  AssertEquals('required flag --name not set', FParsed.ErrorMessage);
  Parse(['exp', '--name', 'a']);
  AssertTrue(FParsed.Error = peNone);
end;

procedure TParserTests.AcceptsVariadicArguments;
begin
  FRoot.FindChild('exp').AddArgument('files', 'Files', False, True);
  Parse(['exp', 'a', 'b', 'c']);
  AssertTrue(FParsed.Error = peNone);
  AssertEquals(3, Length(FParsed.Args));
end;

{ TDistanceTests }

procedure TDistanceTests.CountsEdits;
begin
  AssertEquals(0, EditDistance('same', 'same'));
  AssertEquals(3, EditDistance('kitten', 'sitting'));
  AssertEquals(3, EditDistance('', 'abc'));
  AssertEquals(3, EditDistance('abc', ''));
  AssertEquals(2, EditDistance('build', 'biuld'));
end;

procedure TDistanceTests.SuggestsTheClosestCandidate;
begin
  AssertEquals('build', SuggestClosest('biuld', ['init', 'build', 'run']));
  AssertEquals('', SuggestClosest('zzz', ['init', 'build', 'run']));
  AssertEquals('Build', SuggestClosest('BUILD', ['Build']));
  AssertEquals('', SuggestClosest('', ['a']));
end;

initialization
  RegisterTest(TParserTests);
  RegisterTest(TDistanceTests);

end.
