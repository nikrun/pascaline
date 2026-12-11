unit Pascaline.Cli.Command.Test;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Pascaline.Cli.Command, Pascaline.Cli.TestKit;

type
  TCommandTests = class(TTestCase)
  private
    FRoot: TCommand;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure BuildsPathsFromTheRoot;
    procedure FindsChildrenByNameAndAlias;
    procedure FindsOwnAndPersistentFlags;
    procedure DoesNotInheritNonPersistentFlags;
    procedure ListsInheritedFlagsNearestFirst;
    procedure OverridingAFlagHidesTheInheritedOne;
    procedure FindsShortFlags;
    procedure CountsChildren;
    procedure FlagHelpersFillTheSpec;
  end;

implementation

procedure TCommandTests.SetUp;
begin
  FRoot := BuildSampleTree;
end;

procedure TCommandTests.TearDown;
begin
  FRoot.Free;
end;

procedure TCommandTests.BuildsPathsFromTheRoot;
begin
  AssertEquals('nik', FRoot.Path);
  AssertEquals('nik sdk install', FRoot.FindChild('sdk').FindChild('install').Path);
  AssertTrue(FRoot.FindChild('sdk').FindChild('install').Root = FRoot);
  AssertTrue(FRoot.FindChild('sdk').Parent = FRoot);
end;

procedure TCommandTests.FindsChildrenByNameAndAlias;
begin
  AssertTrue(FRoot.FindChild('sdk').FindChild('list') <> nil);
  AssertTrue(FRoot.FindChild('sdk').FindChild('ls') = FRoot.FindChild('sdk').FindChild('list'));
  AssertTrue(FRoot.FindChild('nope') = nil);
  AssertTrue(FRoot.FindChild('sdk').FindChild('list').HasName('ls'));
  AssertFalse(FRoot.FindChild('sdk').FindChild('list').HasName('other'));
end;

procedure TCommandTests.FindsOwnAndPersistentFlags;
var
  Flag: TFlagSpec;
begin
  AssertTrue(FRoot.FindChild('build').FindFlag('profile', Flag));
  AssertEquals('debug', Flag.Default);
  AssertTrue(FRoot.FindChild('build').FindFlag('verbose', Flag));    // inherited
  AssertTrue(FRoot.FindChild('sdk').FindChild('list').FindFlag('config', Flag));
end;

procedure TCommandTests.DoesNotInheritNonPersistentFlags;
var
  Flag: TFlagSpec;
  Child: TCommand;
begin
  Child := FRoot.FindChild('build');
  Child.AddCommand(TCommand.Create('sub', 'Sub command'));
  AssertFalse(Child.FindChild('sub').FindFlag('profile', Flag));
  AssertTrue(Child.FindChild('sub').FindFlag('verbose', Flag));
end;

procedure TCommandTests.ListsInheritedFlagsNearestFirst;
var
  Flags: TFlagSpecs;
  Persistent: TFlagSpec;
begin
  Persistent := BoolFlag('trace', #0, 'Trace');
  Persistent.Persistent := True;
  FRoot.FindChild('sdk').AddFlag(Persistent);
  Flags := FRoot.FindChild('sdk').FindChild('list').InheritedFlags;
  AssertEquals(3, Length(Flags));
  AssertEquals('trace', Flags[0].Name);
  AssertEquals('config', Flags[1].Name);
  AssertEquals('verbose', Flags[2].Name);
end;

procedure TCommandTests.OverridingAFlagHidesTheInheritedOne;
var
  Flags: TFlagSpecs;
begin
  FRoot.FindChild('build').AddFlag(BoolFlag('verbose', #0, 'Own verbose'));
  Flags := FRoot.FindChild('build').InheritedFlags;
  AssertEquals(1, Length(Flags));
  AssertEquals('config', Flags[0].Name);
end;

procedure TCommandTests.FindsShortFlags;
var
  Flag: TFlagSpec;
begin
  AssertTrue(FRoot.FindChild('build').FindShortFlag('p', Flag));
  AssertEquals('profile', Flag.Name);
  AssertTrue(FRoot.FindChild('build').FindShortFlag('v', Flag));
  AssertEquals('verbose', Flag.Name);
  AssertFalse(FRoot.FindChild('build').FindShortFlag('q', Flag));
end;

procedure TCommandTests.CountsChildren;
begin
  AssertEquals(5, FRoot.ChildCount);
  AssertEquals('build', FRoot.Children[0].Name);
  AssertEquals(2, FRoot.FindChild('sdk').ChildCount);
end;

procedure TCommandTests.FlagHelpersFillTheSpec;
var
  Flag: TFlagSpec;
begin
  Flag := StringFlag('out', 'o', 'file', 'Output file');
  AssertEquals('out', Flag.Name);
  AssertEquals('o', Flag.Short);
  AssertTrue(Flag.Kind = fkString);
  AssertEquals('file', Flag.ValueName);
  AssertFalse(Flag.Required or Flag.Persistent or Flag.Hidden);
  AssertTrue(IntegerFlag('n', #0, 'n', '').Kind = fkInteger);
  AssertTrue(BoolFlag('b', #0, '').Kind = fkBool);
end;

initialization
  RegisterTest(TCommandTests);

end.
