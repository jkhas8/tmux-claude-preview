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
    delta --paging never --line-numbers \
          --file-style omit --hunk-header-style omit \
          --syntax-theme "${CLAUDE_PREVIEW_THEME:-Monokai Extended}" \
          <"$LAST_RAW"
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
if [ "$no_tmux_check" = 1 ] || [ -n "${TMUX_PANE:-}" ] && [ "${CLAUDE_PREVIEW_INLINE:-0}" = 1 ]; then
  render | less -R "+${jump_line}g"
  exit 0
fi

if [ -z "${TMUX:-}" ]; then
  render | less -R "+${jump_line}g"
  exit 0
fi

tmux display-popup -E -w 85% -h 85% -T " Claude Code: last change " \
  "CLAUDE_PREVIEW_INLINE=1 '$0' --no-tmux-check"
