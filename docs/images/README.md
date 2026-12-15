# Screenshots

This directory contains the screenshots displayed in the main repository `README.md`.

All screenshots are generated directly from the real Pascal programs in `examples/` rather than mockups or manual snapshots.

## Overview

| Screenshot | Source program | Command | What it shows |
|---|---|---|---|
| `showcase-{dark,light}.png` | [`examples/showcase/showcase.pas`](../../examples/showcase/showcase.pas) | `./showcase` | Auto-fitting tables, borders, panels, rules |
| `markdown-{dark,light}.png` | [`examples/markdown/markdown.pas`](../../examples/markdown/markdown.pas) | `./markdown` | Rendered Markdown with headings, lists, code blocks, OSC-8 hyperlinks |
| `cli-help-{dark,light}.png` | [`examples/cli/cli.pas`](../../examples/cli/cli.pas) | `./greet --help` | Auto-generated CLI help page in GitHub/GitLab style |
| `cli-error-{dark,light}.png` | [`examples/cli/cli.pas`](../../examples/cli/cli.pas) | `./greet helo` | Levenshtein suggestion (*"unknown command 'helo'. Did you mean 'help'?"*) |
| `console-{dark,light}.{gif,mp4,webm}` | [`examples/console/console.pas`](../../examples/console/console.pas) | `nik run -q examples/console` | Animated live regions: `skPulse` color-wave spinner, `skBraille` spinner, `TProgress` bar, and status panel (captured via `scene-runner` from [`scenes/console.json`](../../scenes/console.json)) |

## How they are generated

The generation process is automated by [`scripts/screenshots.ps1`](../../scripts/screenshots.ps1):

1. **Build**: The examples are built with `nik build -m examples/<name>`.
2. **Deterministic execution**: Environment variables are fixed so output is 100% reproducible:
   - `COLUMNS=96` (fixed terminal width)
   - `FORCE_COLOR=3` (forces ANSI/TrueColor detection)
   - `LC_ALL=C.UTF-8` (ensures UTF-8 box drawing and symbols)
3. **Rendering with `freeze`**: The raw ANSI stream is piped to [freeze](https://github.com/charmbracelet/freeze) (`--language ansi --window --padding 20`) twice, once with the `github-dark` theme and once with the `github` theme, which renders terminal window PNG and SVG images. Every screenshot therefore exists as `<name>-dark.*` and `<name>-light.*`; the `README.md` picks the right one with a `<picture>` element and `prefers-color-scheme`.
4. **Resizing**: In the GitHub Actions workflow the PNGs are scaled by 50% with ImageMagick (`mogrify -resize 50%`) to maintain crisp high-DPI (Retina) quality on GitHub while keeping the repository lightweight. The script itself and the SVGs stay at full size, so a local run must be scaled the same way before the images are copied here. The light PNGs additionally get a 2 px gray frame (`#d0d7de`) in the workflow, because their white background would otherwise blend into the white README page.

## Regenerating

### Locally
Requires [`nik`](https://github.com/nikrun/cli) and [`freeze`](https://github.com/charmbracelet/freeze) (`go install github.com/charmbracelet/freeze@latest`):

```powershell
pwsh scripts/screenshots.ps1
```

To regenerate the animated console clips (`console-{dark,light}.{gif,mp4,webm}` and `-poster.png`) using [`scene-runner`](https://github.com/nikrun/scene-runner):

```powershell
node ../scene-runner/bin/scene-runner.mjs ./scenes
```

### In GitHub Actions
Go to **Actions → Screenshots → Run workflow** (`.github/workflows/screenshots.yml`). The action runs on `ubuntu-latest`, compiles the examples, runs `freeze`, scales the PNGs by 50% and provides the generated images as a downloadable artifact.
