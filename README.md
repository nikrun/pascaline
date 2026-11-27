# pascaline-term

Terminal capability detection for Free Pascal. Part of **Pascaline**, a family of small, layered terminal libraries.

It answers the first questions every terminal UI has, per standard stream:

- Is this a terminal, or a pipe or file?
- How many colors? (`none`, `ansi16`, `ansi256`, `truecolor`)
- How wide and tall is it?
- Are hyperlinks (OSC 8) and Unicode safe to use?

The rules are pure functions over an injectable environment lookup, so they are testable without a real terminal. No dependencies beyond the Free Pascal RTL. Requires Free Pascal 3.2.2 or newer.

## Usage

```pascal
uses Pascaline.Term;

var
  Caps: TTermCapabilities;
begin
  EnableUtf8Output;                       // Windows: UTF-8 console, no-op elsewhere
  Caps := DetectCapabilities(tsStdOut);   // Windows: also enables ANSI processing
  if Caps.ColorProfile >= cpAnsi256 then
    { use rich colors };
  WriteLn(Caps.Width, 'x', Caps.Height);
end.
```

## Detection rules

| Input | Effect |
|---|---|
| `NO_COLOR` (non-empty) | no color, always wins |
| `FORCE_COLOR` = `0`/`false` | no color |
| `FORCE_COLOR` = `1`/`2`/`3` | ansi16 / ansi256 / truecolor, even on a pipe |
| `FORCE_COLOR` other non-empty, `CLICOLOR_FORCE` | color even on a pipe, level detected |
| not a terminal, `CLICOLOR=0`, `TERM=dumb` | no color |
| `COLORTERM=truecolor\|24bit`, `WT_SESSION`, `TERM_PROGRAM` vscode/iTerm/WezTerm/Hyper | truecolor |
| `TERM` contains `256color` | ansi256 |
| Windows console with ANSI processing | truecolor |
| otherwise | ansi16 |
| `FORCE_HYPERLINK` | overrides hyperlink detection |

Size comes from the console (`GetConsoleScreenBufferInfo`, `TIOCGWINSZ`), then `COLUMNS`/`LINES`, then 80x24.

## Build and test

```powershell
.\test.ps1
```

The POSIX code paths are covered by CI (see `.github/workflows/ci.yml`).

## License

MIT
