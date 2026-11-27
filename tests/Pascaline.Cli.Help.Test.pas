unit Pascaline.Cli.Help.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Term, Pascaline.Core.Render,
  Pascaline.Style.Theme, Pascaline.Cli.Command, Pascaline.Cli.Help, Pascaline.Cli.TestKit;

type
  THelpTests = class(TTestCase)
  private
    FRoot: TCommand;
    function Help(const Command: TCommand): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RendersTheRootHelp;
    procedure RendersLeafHelpWithArgumentsAndGlobalFlags;
    procedure ShowsDefaultsAndRequiredFlags;
    procedure ShowsExamplesAsMarkdown;
    procedure HidesHiddenCommandsAndFlags;
    procedure ListsGroupsAsOwnSections;
    procedure StylesHeadingsFromTheTheme;
    procedure BuildsUsageLinesAndSignatures;
    procedure FallsBackToTheSummary;
    procedure WrapsToTheWidth;
  end;

implementation

function Dummy(Context: TCommandContext): Integer;
begin
  Result := 0;
end;

function Blanks(Count: Integer): string;
begin
  Result := StringOfChar(' ', Count);
end;

function THelpTests.Help(const Command: TCommand): string;
var
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(80, cpNone, False);
  Options.Unicode := False;
  Result := RenderToString(NewHelp(Command, PlainTheme), Options);
end;

procedure THelpTests.SetUp;
begin
  FRoot := BuildSampleTree;
end;

procedure THelpTests.TearDown;
begin
  FRoot.Free;
end;

procedure THelpTests.RendersTheRootHelp;
begin
  AssertEquals(
    Join(['Toolchain for Free Pascal',
          '',
          'USAGE',
          '',
          '  nik <command> [--flags]',
          '',
          'COMMANDS',
          '',
          '  build [path] [--flags]  Compile a project',
          '  exp [--flags]' + Blanks(11) + 'Try it (EXPERIMENTAL)',
          '',
          'CORE',
          '',
          '  sdk <command> [--flags]  Manage SDKs',
          '',
          'FLAGS',
          '',
          '  -c, --config <file>  Path to the config file',
          '  -v, --verbose' + Blanks(8) + 'Show details',
          '  -h, --help' + Blanks(11) + 'Show help for this command.',
          '  -V, --version' + Blanks(8) + 'Show version information.',
          '',
          'Use "nik <command> --help" for more information about a command.']),
    Help(FRoot));
end;

procedure THelpTests.RendersLeafHelpWithArgumentsAndGlobalFlags;
begin
  AssertEquals(
    Join(['Install an SDK',
          '',
          'USAGE',
          '',
          '  nik sdk install <version> [--flags]',
          '',
          'ARGUMENTS',
          '',
          '  version  Free Pascal version',
          '',
          'FLAGS',
          '',
          '  -h, --help  Show help for this command.',
          '',
          'GLOBAL FLAGS',
          '',
          '  -c, --config <file>  Path to the config file',
          '  -v, --verbose' + Blanks(8) + 'Show details']),
    Help(FRoot.FindChild('sdk').FindChild('install')));
end;

procedure THelpTests.ShowsDefaultsAndRequiredFlags;
var
  Output: string;
  Required: TFlagSpec;
begin
  Required := StringFlag('token', #0, 'value', 'Access token');
  Required.Required := True;
  FRoot.FindChild('build').AddFlag(Required);
  Output := Help(FRoot.FindChild('build'));
  AssertTrue(Pos('Build profile (default: debug)', Output) > 0);
  AssertTrue(Pos('Parallel jobs (default: 1)', Output) > 0);
  AssertTrue(Pos('-p, --profile <name>', Output) > 0);
  AssertTrue(Pos('-j, --jobs <n>', Output) > 0);
  AssertTrue(Pos('    --token <value>', Output) > 0);
  AssertTrue(Pos('Access token (required)', Output) > 0);
  AssertTrue(Pos('-x, --clean', Output) > 0);
  AssertTrue(Pos('  path  Project directory', Output) > 0);
end;

procedure THelpTests.ShowsExamplesAsMarkdown;
var
  Output: string;
begin
  Output := Help(FRoot.FindChild('build'));
  AssertTrue(Pos('Compile a project with nik.yaml.', Output) > 0);
  AssertTrue(Pos('EXAMPLES', Output) > 0);
  AssertTrue(Pos('    nik build -p release', Output) > 0);
end;

procedure THelpTests.HidesHiddenCommandsAndFlags;
var
  Secret: TFlagSpec;
  Output: string;
begin
  Secret := BoolFlag('internal', #0, 'Internal switch');
  Secret.Hidden := True;
  FRoot.FindChild('build').AddFlag(Secret);
  Output := Help(FRoot);
  AssertEquals(0, Pos('secret', Output));
  AssertEquals(0, Pos('boom', Output));
  AssertEquals(0, Pos('internal', Help(FRoot.FindChild('build'))));
end;

procedure THelpTests.ListsGroupsAsOwnSections;
var
  Output: string;
begin
  Output := Help(FRoot);
  AssertTrue(Pos('COMMANDS', Output) > 0);
  AssertTrue(Pos('CORE', Output) > Pos('COMMANDS', Output));
  AssertTrue(Pos('sdk <command>', Output) > Pos('CORE', Output));
  AssertTrue(Pos('build [path]', Output) < Pos('CORE', Output));
end;

procedure THelpTests.StylesHeadingsFromTheTheme;
var
  Output: string;
begin
  Output := RenderToString(NewHelp(FRoot.FindChild('sdk').FindChild('install'), DefaultTheme),
    MakeRenderOptions(80, cpAnsi16, False));
  AssertTrue(Pos(#27'[1;36mUSAGE' + #27'[0m', Output) > 0);
  AssertTrue(Pos(#27'[33mnik sdk install <version> [--flags]' + #27'[0m', Output) > 0);
end;

procedure THelpTests.BuildsUsageLinesAndSignatures;
begin
  AssertEquals('nik sdk <command> [--flags]', UsageLine(FRoot.FindChild('sdk')));
  AssertEquals('build [path] [--flags]', CommandSignature(FRoot.FindChild('build')));
  AssertEquals('sdk <command> [--flags]', CommandSignature(FRoot.FindChild('sdk')));
  FRoot.FindChild('sdk').Handler := @Dummy;
  AssertEquals('sdk [command] [--flags]', CommandSignature(FRoot.FindChild('sdk')));
  FRoot.FindChild('exp').AddArgument('files', 'Files', True, True);
  AssertEquals('exp <files...> [--flags]', CommandSignature(FRoot.FindChild('exp')));
end;

procedure THelpTests.FallsBackToTheSummary;
var
  Output: string;
begin
  Output := Help(FRoot.FindChild('exp'));
  AssertEquals('Try it', Copy(Output, 1, 6));
end;

procedure THelpTests.WrapsToTheWidth;
var
  Output: string;
  Options: TRenderOptions;
begin
  Options := MakeRenderOptions(30, cpNone, False);
  Options.Unicode := False;
  FRoot.FindChild('build').Description :=
    'This is a long description that needs to be wrapped to a narrow terminal.';
  Output := RenderToString(NewHelp(FRoot.FindChild('build'), PlainTheme), Options);
  AssertTrue(Pos('This is a long description' + LineEnding + 'that needs', Output) > 0);
end;

initialization
  RegisterTest(THelpTests);

end.
