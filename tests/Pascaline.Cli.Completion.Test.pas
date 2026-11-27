unit Pascaline.Cli.Completion.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Cli.Command, Pascaline.Cli.Completion,
  Pascaline.Cli.TestKit;

type
  TCompletionTests = class(TTestCase)
  private
    FRoot: TCommand;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ParsesShellNames;
    procedure GeneratesBashWithEveryCommandPath;
    procedure GeneratesFishWithConditionsAndDescriptions;
    procedure GeneratesPowerShellNodeTable;
    procedure GeneratesZshDescriptions;
    procedure LeavesHiddenCommandsOut;
    procedure QuotesApostrophes;
  end;

implementation

const
  Q = '''';

procedure TCompletionTests.SetUp;
begin
  FRoot := BuildSampleTree;
end;

procedure TCompletionTests.TearDown;
begin
  FRoot.Free;
end;

procedure TCompletionTests.ParsesShellNames;
var
  Shell: TShell;
begin
  AssertTrue(TryParseShell('bash', Shell));
  AssertTrue(Shell = shBash);
  AssertTrue(TryParseShell('ZSH', Shell));
  AssertTrue(Shell = shZsh);
  AssertTrue(TryParseShell(' fish ', Shell));
  AssertTrue(Shell = shFish);
  AssertTrue(TryParseShell('powershell', Shell));
  AssertTrue(Shell = shPowerShell);
  AssertTrue(TryParseShell('pwsh', Shell));
  AssertTrue(Shell = shPowerShell);
  AssertFalse(TryParseShell('tcsh', Shell));
  AssertEquals('powershell', ShellName(shPowerShell));
end;

procedure TCompletionTests.GeneratesBashWithEveryCommandPath;
var
  Script: string;
begin
  Script := GenerateCompletion(FRoot, shBash);
  AssertTrue(Pos('_nik_words()', Script) > 0);
  AssertTrue(Pos('complete -F _nik nik', Script) > 0);
  AssertTrue(Pos(Q + Q + ') echo ' + Q + 'build sdk exp --config -c --verbose -v --help -h' + Q + ' ;;', Script) > 0);
  AssertTrue(Pos('''sdk'') echo ''list ls install --config -c --verbose -v --help -h'' ;;', Script) > 0);
  AssertTrue(Pos('''sdk ls'') echo', Script) > 0);
  AssertTrue(Pos('''build'') echo ''--profile -p --jobs -j --clean -x --config -c --verbose -v --help -h'' ;;', Script) > 0);
end;

procedure TCompletionTests.GeneratesFishWithConditionsAndDescriptions;
var
  Script: string;
begin
  Script := GenerateCompletion(FRoot, shFish);
  AssertTrue(Pos('complete -c nik -f', Script) > 0);
  AssertTrue(Pos('complete -c nik -n ''__fish_use_subcommand'' -a ''build'' -d ''Compile a project''', Script) > 0);
  AssertTrue(Pos('complete -c nik -n ''__fish_seen_subcommand_from build'' -l profile -d ''Build profile''', Script) > 0);
  AssertTrue(Pos('complete -c nik -n ''__fish_seen_subcommand_from build'' -s p -d ''Build profile''', Script) > 0);
  AssertTrue(Pos('''__fish_seen_subcommand_from sdk; and __fish_seen_subcommand_from install''', Script) > 0);
end;

procedure TCompletionTests.GeneratesPowerShellNodeTable;
var
  Script: string;
begin
  Script := GenerateCompletion(FRoot, shPowerShell);
  AssertTrue(Pos('Register-ArgumentCompleter -Native -CommandName ''nik''', Script) > 0);
  AssertTrue(Pos('$nodes[''<root>''] = @(''build'', ''sdk'', ''exp'', ''--config'', ''-c'', ''--verbose'', ''-v'', ''--help'', ''-h'')', Script) > 0);
  AssertTrue(Pos('$nodes[''sdk install''] = @(', Script) > 0);
  AssertTrue(Pos('[System.Management.Automation.CompletionResult]::new', Script) > 0);
end;

procedure TCompletionTests.GeneratesZshDescriptions;
var
  Script: string;
begin
  Script := GenerateCompletion(FRoot, shZsh);
  AssertTrue(Pos('#compdef nik', Script) > 0);
  AssertTrue(Pos('compdef _nik nik', Script) > 0);
  AssertTrue(Pos('''build:Compile a project''', Script) > 0);
  AssertTrue(Pos('''--profile:Build profile''', Script) > 0);
end;

procedure TCompletionTests.LeavesHiddenCommandsOut;
var
  Shell: TShell;
begin
  for Shell := Low(TShell) to High(TShell) do
  begin
    AssertEquals(ShellName(Shell), 0, Pos('secret', GenerateCompletion(FRoot, Shell)));
    AssertEquals(ShellName(Shell), 0, Pos('boom', GenerateCompletion(FRoot, Shell)));
  end;
end;

procedure TCompletionTests.QuotesApostrophes;
begin
  FRoot.FindChild('exp').Summary := 'Don''t panic';
  AssertTrue(Pos('-d ''Don''\''''t panic''', GenerateCompletion(FRoot, shFish)) > 0);
  AssertTrue(Pos('''exp:Don''\''''t panic''', GenerateCompletion(FRoot, shZsh)) > 0);
end;

initialization
  RegisterTest(TCompletionTests);

end.
