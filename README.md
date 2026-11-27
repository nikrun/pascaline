# Pascaline

Layered terminal libraries for Free Pascal: terminal detection, Unicode- and ANSI-aware text, styling, Markdown, command-line interfaces and text user interfaces.

Pascaline is **one repository with small, strictly layered units**. Pascal's unit of dependency is the `uses` clause: units you do not use are not compiled, so you take only what you need. No dependencies beyond the Free Pascal RTL. Requires Free Pascal 3.2.2 or newer.

## Components

| Component | Units | Status | Purpose |
|---|---|---|---|
| Term | `Pascaline.Term` | usable | Terminal capabilities: TTY, color profile, size, hyperlinks, Unicode, Windows ANSI |
| Text | `Pascaline.Text` | usable | UTF-8, display width in cells, ANSI-aware align, truncate and word wrap |
| Core | `Pascaline.Core.*` | planned | Style data types, `Segment`, `Measurement` |
| Style | `Pascaline.Style.*` | planned | Themes, color downgrade, table, panel |
| Markdown | `Pascaline.Markdown.*` | planned | Markdown renderer for terminals |
| Cli | `Pascaline.Cli.*` | planned | Command model, help, completion (CLI = Command Line Interface) |
| Tui | `Pascaline.Tui.*` | planned | Prompts and full-screen UI (TUI = Text User Interface) |

Layering, enforced by `scripts/check-layers.ps1`: a unit may only use units of its own component or a lower one.

```text
Cli ──► Markdown ──► Style ──► Core ──► Term, Text
Tui ──────────────► Style
```

### Term: `Pascaline.Term`

Answers the questions every terminal UI needs first, per standard stream: is this a terminal, how many colors can it show, how wide is it, may we use hyperlinks and Unicode. The detection rules are pure functions that read environment variables through an injectable lookup, so they are fully testable without a real terminal.

### Text: `Pascaline.Text`

Everything a terminal layout needs to measure and shape text correctly:

- UTF-8 decoding and encoding
- display width in terminal cells (CJK and emoji take two, combining marks none)
- ANSI escape sequences (colors, hyperlinks) are invisible and zero width
- aligning, truncating and word-wrapping text without breaking styles

Strings are UTF-8 byte strings (the Free Pascal default string). Character width follows the Unicode Character Database (generated tables), plus the common grapheme rules terminals implement: zero width joiner sequences, skin tone modifiers, regional indicator pairs (flags) and the emoji presentation selector `U+FE0F`.

## Layout

```text
src/        Pascaline.<Component>[.<Part>].pas
tests/      Pascaline.<Component>.Tests.pas, Runner.pas
examples/   small runnable programs
scripts/    generate-tables.ps1, check-layers.ps1
```

## Usage

Add `src` to the unit search path (`-Fu<path>/src`) and use what you need:

```pascal
uses Pascaline.Term, Pascaline.Text;

var
  Caps: TTermCapabilities;
begin
  EnableUtf8Output;
  Caps := DetectCapabilities(tsStdOut);
  if Caps.ColorProfile >= cpAnsi256 then
    WriteLn(AlignLeft('rich colors', 20), '|');
  WriteLn(TruncateText('A very long title', 10));
end.
```

See the header comment of each unit for its full API, and `examples/`.

## Build and test

```powershell
.\test.ps1
```

Runs the layering check, builds all examples and runs all unit tests. The POSIX code paths are covered by CI (Windows, Linux, macOS).

The Unicode width tables are generated from the Unicode Character Database: `.\scripts\generate-tables.ps1 -UnicodeVersion 16.0.0`.

## License

MIT
