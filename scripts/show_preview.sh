#!/usr/bin/env bash
# Opens a tmux popup (or prints to stdout when called from a popup shell)
# showing the last Claude Code change diff.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/common.sh"

no_tmux_check=0
[ "${1:-}" = "--no-tmux-check" ] && no_tmux_check=1

first_change=1
if [ -f "$LAST_META" ]; then
  # shellcheck disable=SC1090
  . "$LAST_META"
fi

render() {
  if [ ! -s "$LAST_DIFF" ] && [ ! -s "$LAST_RAW" ]; then
    printf '\033[33mNo Claude Code change recorded yet.\033[0m\n'
    printf 'Install the hook: %s/install_hook.sh\n' "$DIR"
    return
  fi
  [ -f "$LAST_META" ] && printf '\033[1;36m%s\033[0m  \033[90m(%s, %s)\033[0m\n\n' \
    "${file:-?}" "${tool:-?}" "${time:-?}"
  if command -v delta >/dev/null 2>&1 && [ -s "$LAST_RAW" ]; then
    width="$(tput cols 2>/dev/null </dev/tty || echo "${COLUMNS:-160}")"
    delta_args=(
      --paging never --line-numbers
      --file-style omit --hunk-header-style omit
      --width "$width"
      --syntax-theme "${CLAUDE_PREVIEW_THEME:-Monokai Extended}"
    )
    # IBM colorblind-safe palette: blue for additions, orange for removals.
    # Flat white text on solid bg (no per-token syntax highlighting inside
    # changed lines) to match Claude Code's inline-diff look. Unchanged
    # lines keep their syntax highlighting for readability.
    if [ "${CLAUDE_PREVIEW_COLORBLIND:-0}" = "1" ]; then
      delta_args+=(
        --plus-style            "#ffffff #0b2a4a"
        --plus-emph-style       "#ffffff #1e4d88"
        --minus-style           "#ffffff #4a0b0b"
        --minus-emph-style      "#ffffff #882020"
        --plus-empty-line-marker-style  "normal #0b2a4a"
        --minus-empty-line-marker-style "normal #4a0b0b"
        --keep-plus-minus-markers
        --line-numbers-left-format  ""
        --line-numbers-right-format "{np:>4} "
      )
    fi
    # Delta doesn't pad lines to full width, and less -R strips the ESC[K
    # erase-to-EOL escape, so explicitly pad each line with spaces before
    # the trailing reset — the spaces inherit the active background.
    pad_width="$width"
    delta "${delta_args[@]}" <"$LAST_RAW" \
      | PAD_WIDTH="$pad_width" python3 -c '
import os, re, sys
ANSI = re.compile(r"\x1b\[[0-9;]*m")
W = int(os.environ.get("PAD_WIDTH", "160"))
for line in sys.stdin:
    line = line.rstrip("\n")
    visible = ANSI.sub("", line)
    pad = max(0, W - len(visible))
    if line.endswith("\x1b[0m"):
        sys.stdout.write(line[:-4] + (" " * pad) + "\x1b[0m\n")
    else:
        sys.stdout.write(line + (" " * pad) + "\n")
'
  else
    cat "$LAST_DIFF"
  fi
}

# Place the change ~5 lines below the top of the viewport so there's a bit
# of context above it. Header printed by render() occupies 2 lines.
context=${CLAUDE_PREVIEW_CONTEXT:-5}
jump_line=$(( first_change + 2 - context ))
[ "$jump_line" -lt 1 ] && jump_line=1

# If we're already inside a tmux popup/pane, just render and pager.
# Quitting less closes stdin and SIGPIPEs delta/python; with pipefail that
# would make this script exit non-zero, which tmux run-shell surfaces as
# "returned 1". Swallow the upstream pipe failure.
if [ "$no_tmux_check" = 1 ] || [ -n "${TMUX_PANE:-}" ] && [ "${CLAUDE_PREVIEW_INLINE:-0}" = 1 ]; then
  render | less -RS "+${jump_line}g" || true
  exit 0
fi

if [ -z "${TMUX:-}" ]; then
  render | less -RS "+${jump_line}g" || true
  exit 0
fi

tmux display-popup -E -w 85% -h 85% -T " Claude Code: last change " \
  "CLAUDE_PREVIEW_INLINE=1 '$0' --no-tmux-check"
