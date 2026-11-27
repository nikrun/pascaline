# pascaline-text

Unicode- and ANSI-aware text primitives for Free Pascal. Part of **Pascaline**, a family of small, layered terminal libraries.

Terminal layout breaks as soon as `Length(S)` is used as the width of a string: ANSI color codes, UTF-8 multi-byte characters, CJK and emoji all make bytes, characters and cells differ. This library measures and shapes text by **terminal cells**:

- UTF-8 decoding and encoding
- `TextWidth`: CJK and emoji take two cells, combining marks none, ANSI escape sequences (colors, OSC 8 hyperlinks) are invisible
- `AlignLeft`, `AlignRight`, `AlignCenter`
- `TruncateText` with ellipsis, never splits a wide character, keeps styles closed
- `WordWrap`: breaks at spaces and, if needed, by cell. Colors and hyperlinks active at a break are closed and reopened per line
- No dependencies beyond the Free Pascal RTL. Requires Free Pascal 3.2.2 or newer.

## Usage

```pascal
uses Pascaline.Text;

var
  Lines: TTextLines;
  Line: string;
begin
  WriteLn(TextWidth(#27'[31mred'#27'[0m'));          // 3
  WriteLn(AlignLeft('name', 12), '|');
  WriteLn(TruncateText('A very long title', 10));     // A very lo…
  Lines := WordWrap('some long paragraph of text', 12);
  for Line in Lines do
    WriteLn(Line);
end.
```

Strings are UTF-8 byte strings, the Free Pascal default.

## How width is determined

| Rule | Source |
|---|---|
| Zero width: general categories Mn, Me, Cf (except soft hyphen), Hangul Jamo medials and finals, controls | Unicode Character Database |
| Two cells: East Asian Width `W` and `F`, `Emoji_Presentation` | Unicode Character Database |
| Zero width joiner sequences, skin tone modifiers, flags (regional indicator pairs), `U+FE0F` emoji selector | grapheme rules as implemented by terminals |

The tables in `src/Pascaline.Text.Tables.inc` are **generated**:

```powershell
.\scripts\generate-tables.ps1 -UnicodeVersion 16.0.0
```

The generated file is committed, so building never needs network access.

Terminals disagree on some edge cases (for example how many cells a flag or a ZWJ sequence takes). This library follows the behavior of modern terminals (Windows Terminal, iTerm2, WezTerm, kitty).

## Build and test

```powershell
.\test.ps1
```

## License

MIT
