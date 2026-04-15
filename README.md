# tmux-claude-preview

Preview Claude Code's pending file changes in a tmux popup **before** you
approve them. A `PreToolUse` hook captures each proposed `Edit` / `MultiEdit`
/ `Write` / `NotebookEdit` and stashes a full-file diff. Press
`prefix + C-p` inside tmux to open a popup showing the entire file with the
change highlighted — syntax-highlighted via [delta][delta] when available.

## Features

- **Full-file view** — shows the complete "after" file with changed lines
  marked, not just the hunk. Easier to review than a stripped diff.
- **Syntax highlighting** — delta renders each language (Python, shell, Go,
  TS, tmux.conf, …) with proper colors, line numbers on both sides, and
  green/red gutters for added/removed lines.
- **Works for every edit tool** — `Edit`, `MultiEdit`, `Write`, `NotebookEdit`.
  `MultiEdit` is rendered as sequential hunks.
- **Zero config** — one `run-shell` line + one installer script. Key is
  rebindable, popup dimensions are tmux defaults.
- **Graceful fallback** — if delta isn't installed, the popup falls back to
  plain colored `diff -U` output.

## Requirements

| Tool      | Required | Used for                                     |
|-----------|:--------:|----------------------------------------------|
| tmux      |    ✅    | popup rendering (`display-popup -E`)         |
| bash      |    ✅    | hook + viewer scripts                        |
| **jq**    |  **✅**  | **parsing the JSON payload from Claude Code hooks** |
| python3   |    ✅    | applying literal string edits reliably       |
| diff      |    ✅    | producing the unified diff (GNU diffutils)   |
| less      |    ✅    | pager inside the popup                       |
| git       |    ✅    | TPM uses it to clone the plugin              |
| git-delta |    ⭐    | syntax-highlighted diff (highly recommended) |

> ⚠️ **`jq` is the most common missing dependency.** Without it the
> `PreToolUse` hook silently fails and the popup stays empty. Don't confuse
> it with `jd` (JSON diff) or `jp` (JSON path) — those are different tools
> and won't work.

### One-line install

```sh
# Debian / Ubuntu
sudo apt install -y tmux jq python3 diffutils less git git-delta

# macOS (Homebrew)
brew install tmux jq python3 diffutils less git git-delta

# Arch
sudo pacman -S tmux jq python diffutils less git git-delta

# Fedora
sudo dnf install tmux jq python3 diffutils less git git-delta
```

All except `git-delta` are pre-installed on most systems. `git-delta` is
optional but strongly recommended — it's what gives the popup proper
syntax highlighting. Without it the popup falls back to plain colored
`diff -U` output.

### Verify everything is present

```sh
for t in tmux bash jq python3 diff less git delta; do
  printf '%-10s %s\n' "$t" "$(command -v "$t" 2>/dev/null || echo MISSING)"
done
```

## Installation

### 1. Install the plugin

With [TPM][tpm], add to `~/.tmux.conf`:

```tmux
set -g @plugin 'jkhas8/tmux-claude-preview'
```

Then `prefix + I` to fetch.

Or clone manually and source it:

```sh
git clone https://github.com/jkhas8/tmux-claude-preview.git \
  ~/.tmux/plugins/tmux-claude-preview
```

```tmux
# ~/.tmux.conf
run-shell ~/.tmux/plugins/tmux-claude-preview/preview.tmux
```

Reload tmux: `prefix + r` (or `tmux source-file ~/.tmux.conf`).

### 2. Register the Claude Code hook (once per machine)

```sh
~/.tmux/plugins/tmux-claude-preview/scripts/install_hook.sh
```

This patches `~/.claude/settings.json` to register a `PreToolUse` hook for
`Edit|MultiEdit|Write|NotebookEdit`. Existing hooks are preserved.

To uninstall the hook, edit `~/.claude/settings.json` and remove the entry
whose command points to `scripts/claude_hook.sh`.

## Usage

1. Have Claude Code propose an edit.
2. While the approval prompt is open (or after the edit lands), press
   `prefix + C-p` in any tmux pane.
3. A popup opens with the full file, pending change highlighted. Scroll
   with `j/k`, quit with `q`.

## Configuration

All options are tmux user options (set before the `run-shell` line) or
environment variables.

| Option                    | Default            | Description                                                    |
|---------------------------|--------------------|----------------------------------------------------------------|
| `@claude-preview-key`     | `C-p`              | tmux key (used with prefix) to open the popup                  |
| `CLAUDE_PREVIEW_THEME`    | `Monokai Extended` | delta/bat syntax theme (e.g. `Dracula`, `Nord`, `OneHalfDark`) |
| `CLAUDE_PREVIEW_CONTEXT`  | `5`                | Lines of context above the first changed line when the popup opens |
| `CLAUDE_PREVIEW_COLORBLIND` | `0`              | Set to `1` to swap red/green gutters for blue/orange (colorblind-safe) |
| `CLAUDE_PREVIEW_AUTO`     | `0`                | Set to `1` in Claude's env to auto-open the popup on every edit |

Example — bind to `prefix + d` and use Dracula:

```tmux
set -g @claude-preview-key 'd'
run-shell ~/.tmux/plugins/tmux-claude-preview/preview.tmux
```

```sh
export CLAUDE_PREVIEW_THEME='Dracula'
```

List available delta themes:

```sh
delta --list-syntax-themes
```

### Using Tokyo Night (or any custom theme)

Tokyo Night isn't bundled with delta. To use it, install `bat`, drop the
`.tmTheme` file(s) in bat's themes folder, rebuild bat's cache (delta reads
themes from the same cache), then set `CLAUDE_PREVIEW_THEME`.

```sh
# 1. Install bat (Debian/Ubuntu packages the binary as `batcat`).
sudo apt install -y bat                    # Debian / Ubuntu
brew install bat                           # macOS

# 2. Download the Tokyo Night variants from folke/tokyonight.nvim.
THEMES_DIR="$(batcat --config-dir)/themes" # use `bat` on macOS / Arch
mkdir -p "$THEMES_DIR"
for v in night storm moon day; do
  curl -fsSL -o "$THEMES_DIR/tokyonight_$v.tmTheme" \
    "https://raw.githubusercontent.com/folke/tokyonight.nvim/main/extras/sublime/tokyonight_$v.tmTheme"
done

# 3. Rebuild bat's theme cache so delta can pick the themes up.
batcat cache --build                       # use `bat cache --build` elsewhere

# 4. Verify delta sees them.
delta --list-syntax-themes | grep -i tokyo
# → dark  tokyonight_day
#   dark  tokyonight_moon
#   dark  tokyonight_night
#   dark  tokyonight_storm
```

Then export the theme name you want (pick one of `tokyonight_night`,
`tokyonight_storm`, `tokyonight_moon`, `tokyonight_day`):

```sh
# ~/.zshrc or ~/.bashrc
export CLAUDE_PREVIEW_THEME=tokyonight_night
```

`CLAUDE_PREVIEW_THEME` is read by the popup viewer at render time, so it
must be visible to tmux. Two reliable ways:

```sh
# Option A — export from your shell rc so any tmux session inherits it.
echo 'export CLAUDE_PREVIEW_THEME=tokyonight_night' >> ~/.zshrc
# then restart your terminal / tmux server

# Option B — set it as a tmux global env var (no restart required).
tmux setenv -g CLAUDE_PREVIEW_THEME tokyonight_night
```

### Colorblind-safe mode

The default `+` / `-` gutters use green and red, which are indistinguishable
for many people with deuteranopia or protanopia. Flip `CLAUDE_PREVIEW_COLORBLIND=1`
to switch to an IBM-style blue / orange palette:

```sh
tmux setenv -g CLAUDE_PREVIEW_COLORBLIND 1
```

Added lines render on a dark blue background, removed lines on a dark
orange background. Works with any syntax theme.

Open a new popup (`prefix + C-p`) and the diff will render with your
chosen theme. Same steps work for any other `.tmTheme` — e.g. Nightfox,
Catppuccin, GruvBox Material — just drop the file in `$THEMES_DIR`,
rebuild the cache, and reference its internal name.

## How it works

```
Claude Code                              tmux
   │  proposes Edit → PreToolUse hook
   │      (JSON on stdin)
   │                                         prefix + C-p
   │                                             │
   ▼                                             ▼
claude_hook.sh                            show_preview.sh
   │ build new content (python3)             │ read state files
   │ diff -U 99999 → raw + colored           │ pipe raw through delta
   │ write last.diff, last.diff.raw,         │ render in display-popup -E
   │       last.meta                         ▼
   ▼                                      [popup with highlighted diff]
state dir: $XDG_STATE_HOME/claude-tmux-preview/
```

State files live under `${XDG_STATE_HOME:-$HOME/.local/state}/claude-tmux-preview/`:

- `last.diff.raw` — uncolored unified diff (consumed by delta)
- `last.diff` — ANSI-colored diff (fallback when delta is missing)
- `last.meta` — `file=`, `tool=`, `time=`, `state=` metadata

The hook uses `diff -U 99999` so the entire file is in the unified diff,
giving delta full context for its gutter + line numbers.

## Troubleshooting

**Popup says "No Claude Code change recorded yet."**
The hook hasn't fired. Run `install_hook.sh` and confirm
`~/.claude/settings.json` contains a `PreToolUse` entry with `claude_hook.sh`.

**Popup shows an unrelated file.**
You're looking at the *last* proposed change. Trigger a fresh edit in
Claude Code, then press `prefix + C-p` again.

**Colors look plain / no syntax highlighting.**
`delta` isn't on `PATH`. Install it (see Requirements). The fallback is
green/red diff without language colors.

**Key conflict with another plugin.**
Change the key via `set -g @claude-preview-key 'KEY'` before the
`run-shell` line.

## License

MIT

[delta]: https://github.com/dandavison/delta
[tpm]:   https://github.com/tmux-plugins/tpm
