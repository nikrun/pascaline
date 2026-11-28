program demo;

{$mode objfpc}{$H+}

uses
  SysUtils, Pascaline.Term, Pascaline.Text;

const
  Esc = #27;

var
  Lines: TTextLines;
  Line: string;
  Sample: string;
  Rows: array[0..2] of array[0..1] of string;
  I: Integer;
begin
  EnableUtf8Output;
  Sample := 'Pascaline ' + EncodeUtf8($1F680) + ' measures text in terminal cells: ' +
    EncodeUtf8($65E5) + EncodeUtf8($672C) + EncodeUtf8($8A9E) + ' takes two cells per character, ' +
    Esc + '[1;36mstyles' + Esc + '[0m survive a line break, and long words like ' +
    'Donaudampfschifffahrtsgesellschaft are broken by cell.';

  WriteLn('Wrapped at 40 cells:');
  Lines := WordWrap(Sample, 40);
  for Line in Lines do
    WriteLn('| ', AlignLeft(Line, 40), ' |');

  WriteLn;
  WriteLn('Aligned table:');
  Rows[0][0] := 'name';  Rows[0][1] := 'value';
  Rows[1][0] := EncodeUtf8($65E5) + EncodeUtf8($672C);  Rows[1][1] := '2 cells each';
  Rows[2][0] := 'rocket ' + EncodeUtf8($1F680);  Rows[2][1] := 'emoji';
  for I := Low(Rows) to High(Rows) do
    WriteLn(AlignLeft(Rows[I][0], 12), AlignRight(Rows[I][1], 14));

  WriteLn;
  WriteLn('Truncated: ', TruncateText('This line is much too long for the column', 20));
end.
