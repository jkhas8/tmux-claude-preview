#!/usr/bin/env bash
# Claude Code PreToolUse hook. Reads JSON from stdin, stashes a colored full-
# file diff (entire file with pending change markers) so a tmux popup can show
# what Claude is about to write.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/common.sh"

payload="$(cat)"
tool_name="$(jq -r '.tool_name // empty' <<<"$payload")"
file_path="$(jq -r '.tool_input.file_path // empty' <<<"$payload")"

case "$tool_name" in
  Edit|MultiEdit|Write|NotebookEdit) ;;
  *) exit 0 ;;
esac
[ -z "$file_path" ] && exit 0

label="${file_path#$HOME/}"
old_content=""
[ -f "$file_path" ] && old_content="$(cat "$file_path")"

build_new() {
  # Apply edits from payload to $old_content and emit new content on stdout.
  PAYLOAD="$payload" TOOL="$tool_name" OLD="$old_content" \
  python3 - <<'PY'
import json, os, sys
payload = json.loads(os.environ["PAYLOAD"])
tool = os.environ["TOOL"]
content = os.environ["OLD"]
ti = payload.get("tool_input", {})

if tool == "Write":
    sys.stdout.write(ti.get("content", ""))
elif tool in ("Edit", "NotebookEdit"):
    old = ti.get("old_string", "")
    new = ti.get("new_string", "")
    ra  = bool(ti.get("replace_all", False))
    sys.stdout.write(content.replace(old, new) if ra else content.replace(old, new, 1))
elif tool == "MultiEdit":
    for e in ti.get("edits", []):
        ra = bool(e.get("replace_all", False))
        content = content.replace(e["old_string"], e["new_string"]) if ra \
            else content.replace(e["old_string"], e["new_string"], 1)
    sys.stdout.write(content)
PY
}

new_content="$(build_new)"

if [ ! -f "$file_path" ]; then
  raw_out="$(diff -U 99999 \
    --label "a/$label" --label "b/$label" \
    /dev/null <(printf '%s' "$new_content") 2>/dev/null || true)"
  diff_out="$({
    printf '\033[1m%s\033[0m \033[90m(new file)\033[0m\n\n' "$label"
    printf '%s\n' "$new_content" | awk '{ printf "\033[32m+ %s\033[0m\n", $0 }'
  })"
else
  raw_out="$(diff -U 99999 \
    --label "a/$label" --label "b/$label" \
    <(printf '%s' "$old_content") <(printf '%s' "$new_content") 2>/dev/null || true)"
  diff_out="$(diff --color=always -U 99999 \
    --label "a/$label" --label "b/$label" \
    <(printf '%s' "$old_content") <(printf '%s' "$new_content") 2>/dev/null || true)"
  if [ -z "$diff_out" ]; then
    diff_out="$(printf '\033[90m(no change)\033[0m\n')"
    raw_out=""
  fi
fi

printf '%s' "$diff_out" >"$LAST_DIFF"
printf '%s' "$raw_out" >"$LAST_RAW"

# First changed line in delta's rendered output (1-based). With delta
# --file-style omit --hunk-header-style omit, the first diff body line maps
# to output line 1, and each subsequent body line to one more output line.
first_change=$(RAW="$raw_out" python3 - <<'PY'
import os
raw = os.environ.get("RAW", "")
lines = raw.splitlines()
in_body = False
out = 0
first = 1
for l in lines:
    if not in_body:
        if l.startswith("@@"):
            in_body = True
        continue
    out += 1
    if l.startswith("+") or l.startswith("-"):
        first = out
        break
print(first)
PY
)

q() { printf '%s' "$1" | sed "s/'/'\\\\''/g"; }
{
  printf "file='%s'\n" "$(q "$file_path")"
  printf "tool='%s'\n" "$(q "$tool_name")"
  printf "time='%s'\n" "$(q "$(date '+%Y-%m-%d %H:%M:%S')")"
  printf "state='%s'\n" "pending"
  printf "first_change='%s'\n" "${first_change:-1}"
} >"$LAST_META"

if [ "${CLAUDE_PREVIEW_AUTO:-0}" = "1" ] && command -v tmux >/dev/null; then
  tmux display-popup -E -w 80% -h 80% \
    "$DIR/show_preview.sh --no-tmux-check" >/dev/null 2>&1 || true
fi

exit 0
