# Pascaline

Layered terminal libraries for Free Pascal: terminal detection, Unicode- and ANSI-aware text, styling, Markdown, live console output, command-line interfaces and text user interfaces.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/showcase-dark.png">
  <img alt="Pascaline Showcase" src="docs/images/showcase-light.png">
</picture>

Pascaline is **one repository with small, strictly layered units**. Pascal's unit of dependency is the `uses` clause: units you do not use are not compiled, so you take only what you need. No dependencies beyond the Free Pascal RTL. Requires Free Pascal 3.2.2 or newer.

## Architecture & Components

Pascaline organizes its units into **three abstraction tiers** (`src/foundation`, `src/components`, `src/apps`), while keeping Pascal unit names clean and flat (`Pascaline.<Component>[.<Part>].pas`):

| Tier | Component | Units | Status | Purpose |
|---|---|---|---|---|
| **Foundation** | Term | `Pascaline.Term` | usable | Terminal capabilities: TTY, color profile, size, hyperlinks, Unicode, Windows ANSI |
| **Foundation** | Text | `Pascaline.Text` | usable | UTF-8, display width in cells, ANSI-aware align, truncate and word wrap |
| **Foundation** | Core | `Pascaline.Core.Style`, `.Segment`, `.Render` | usable | Colors and styles as data with automatic downgrade, styled `Segment`s, the `IRenderable` contract |
| **Components** | Style | `Pascaline.Style.Theme`, `.Border`, `.Table`, `.Panel`, `.Layout` | usable | Themes with semantic roles, border sets, tables that fit the terminal, panels, rules, stacks and prefixes |
| **Components** | Markdown | `Pascaline.Markdown`, `.Inline` | usable | Markdown documents as renderables; every style comes from the theme |
| **Apps** | Console | `Pascaline.Console`, `.Spinner`, `.Progress` | usable | Scrollback console output, inline live regions with CI/non-TTY fallback, animated spinners, progress bars |
| **Apps** | Cli | `Pascaline.Cli.Command`, `.Parser`, `.Help`, `.Completion`, `.Json`, `.App` | usable | Command model, parser, generated help, shell completion, JSON metadata export, program runner (CLI = Command Line Interface) |
| **Apps** | Tui | `Pascaline.Tui.*` | planned | Full-screen event-driven terminal applications: alternate buffer, windows, menus, controls (TUI = Text User Interface) |

Layering and directory placement are enforced by `scripts/check-layers.ps1`: a unit may only use units of its own component or a lower layer.

```text
Cli ──► Console, Markdown ──► Style ──► Core ──► Term, Text
Tui ────────────────────────► Style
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

### Core: `Pascaline.Core.*`

Styling as plain data, and the one contract everything that draws text implements:

- `Style`: colors (default, 16/256 palette index, RGB) and effects as data, with automatic downgrade TrueColor → 256 → 16 → none
- `Segment`: styled pieces of text with optional hyperlinks; the only place that turns styles into escape codes
- `Render`: `IRenderable` (`Measure` and `Render`), so tables, panels and later Markdown can be nested and combined

### Style: `Pascaline.Style.*`

- `Theme`: semantic roles (`trError`, `trMuted`, `trHeading`, …) instead of hard-coded colors. The default theme uses only the 16 ANSI colors, so the terminal's color scheme decides the look and text stays readable on light and dark backgrounds
- `Border`: box drawing sets (square, rounded, heavy, double) with an automatic ASCII fallback
- `Table`: columns get the width their content wants; when the table is too wide, narrow columns stay whole and only the widest ones shrink and wrap. Without a border it is a plain aligned list
- `Panel`: a frame with title around any renderable, plus horizontal rules
- `Layout`: stacks (renderables below each other with a gap) and prefixes (bullets, quote bars, indentation)

### Markdown: `Pascaline.Markdown.*`

`NewMarkdown(Source, Theme)` returns an `IRenderable`. **Markdown brings no styles of its own**: headings come from `trHeading`, inline code from `trCode`, links from `trLink`, borders from `trBorder` and so on, so the theme decides the look and `PlainTheme` yields unstyled text.

- Blocks: headings (shown with their `#`), paragraphs with soft and hard breaks, fenced code, bullet, numbered, nested, loose and task lists, block quotes, rules, pipe tables
- Inline: **strong**, *emphasis*, ~~strikethrough~~, `code`, links, images (as their description), autolinks and bare URLs
- Links become hyperlinks where the terminal supports them and read `text (url)` otherwise
- Not supported: setext headings, indented code blocks, HTML, reference-style links, styled text inside table cells

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/markdown-dark.png">
  <img alt="Pascaline Markdown Rendering" src="docs/images/markdown-light.png">
</picture>

### Console: `Pascaline.Console.*`

Scrollback output and inline dynamic feedback without taking over the whole screen (see [`examples/console`](examples/console/console.pas)):

- **`Pascaline.Console`**: `TConsole` bundles capability detection (`DetectCapabilities`), `TRenderOptions`, `TTheme`, and an injectable `IConsoleSink` (`TStdConsoleSink` or `TConsoleBufferSink` for tests). `BeginLive` / `UpdateLive` / `EndLive` emit atomic overwrite-in-place redraws (no erase-before-draw flicker), skip identical frames, throttle updates to `MinUpdateIntervalMs` (`DefaultLiveIntervalMs = 60` ms, injectable `Clock` for deterministic tests, bypassable via `Force`), restore the cursor on exit, and degrade automatically to clean status lines when stdout is piped or running in CI.
- **`Pascaline.Console.Spinner`**: `TSpinner` (`skBraille`, `skDots`, `skPulse`, `skLine`) with automatic ASCII fallback, color-wave pulse animation, throttled tick rotation, and `Succeed`/`Fail` completion lines.
- **`Pascaline.Console.Progress`**: `IProgressBar` (pure `IRenderable` width-adapting bar) and `TProgress` live controller that throttles intermediate updates while always rendering completion (`100%`).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/console-dark.gif">
  <img alt="Pascaline Console Live Spinners and Progress" src="docs/images/console-light.gif">
</picture>

### Cli: `Pascaline.Cli.*`

A program is a tree of `TCommand`s with flags, arguments, Markdown descriptions and examples. **Help, completion and parsing are all derived from that one tree.**

- `Command`: the declarative model (name, summary, group, aliases, stability label, hidden, persistent flags, handler)
- `Parser`: `--flag value`, `--flag=value`, `-f value`, `-fvalue`, short flag clusters, `--`, persistent flags, required flags and arguments, and "did you mean" suggestions for mistyped commands and flags
- `Help`: pages in the layout of the GitHub and GitLab tools (USAGE, COMMANDS in groups, ARGUMENTS, FLAGS, GLOBAL FLAGS, EXAMPLES), styled by the theme. Command lists show names only and line up across groups
- `Completion`: static completion scripts for bash, zsh, fish and PowerShell
- `Json`: `ExportCommandJson` serializes the declarative command tree (usage, arguments, own and inherited flags, subcommands) as RFC 8259 JSON for documentation generators and tooling
- `App`: `TCliApp.Run` runs the tree on the console and adds `help` (including `help --json`), `completion`, `--help` and `--version`. `Execute` takes a sink instead, so a whole program can be tested

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/cli-help-dark.png">
  <img alt="Pascaline CLI Help" src="docs/images/cli-help-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/cli-error-dark.png">
  <img alt="Pascaline CLI Error Suggestions" src="docs/images/cli-error-light.png">
</picture>

Handlers write through the context (`WriteLine`, `Emit` for any renderable, `EmitError`). Handler runtime output is left to the program (if a command wants `--json` results, it builds them itself), while `Pascaline.Cli.Json` exports the declarative command tree metadata as JSON.

Two hooks let a program decide how failures are reported, for example as a JSON object: `TCliApp.OnException` (an exception in a handler: report it and return the exit code) and `TCliApp.OnUsageError` (an unknown command or flag, a missing argument). A command with `PassThrough` hands everything after `--` untouched to its handler (`Context.PassThroughArgs`), for commands that start another program.

See [`examples/cli`](examples/cli/cli.pas).

## Layout

```text
nik.yaml           package manifest (units, toolchain)
src/
  foundation/      Term, Text, Core (Pascaline.Term, .Text, .Core.*)
  components/      Style, Markdown (Pascaline.Style.*, .Markdown*)
  apps/
    console/       Pascaline.Console.*
    cli/           Pascaline.Cli.*
tests/             <tier>/Pascaline.<Part>.Test.pas (run by nik test)
examples/          one folder per runnable program, each with its own nik.yaml
scripts/           generate-tables.ps1, check-layers.ps1
```

## Usage

Declare Pascaline as a dependency in your `nik.yaml` (a local path or a Git URL with a version) and use what you need:

```yaml
dependencies:
  pascaline: https://github.com/nikrun/pascaline@^0.1.0
```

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

Pascaline is built and tested with [`nik`](https://github.com/nikrun/cli); `nik.yaml` declares a `package:` (a collection of units) and pins Free Pascal 3.2.2. `nik` installs the SDK on first use.

```powershell
nik test                        # discovers tests/<tier>/*.Test.pas and runs them
nik build -m examples/probe     # builds an example, which depends on this package
nik build -m examples/demo
nik run -m examples/console     # runs the Console spinner and progress bar demo
```

CI (`.github/workflows/ci.yml`) uses [`nikrun/github-setup`](https://github.com/nikrun/github-setup) and runs the same commands on Windows, Linux and macOS, plus the layering check:

```powershell
.\scripts\check-layers.ps1
```

The Unicode width tables are generated from the Unicode Character Database: `.\scripts\generate-tables.ps1 -UnicodeVersion 16.0.0`.

## License

MIT
