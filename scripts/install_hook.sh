#!/usr/bin/env bash
# Registers claude_hook.sh as a PostToolUse hook in ~/.claude/settings.json.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK_CMD="$DIR/claude_hook.sh"
SETTINGS="${CLAUDE_SETTINGS:-$HOME/.claude/settings.json}"

mkdir -p "$(dirname "$SETTINGS")"
[ -f "$SETTINGS" ] || printf '{}\n' >"$SETTINGS"

tmp="$(mktemp)"
jq --arg cmd "$HOOK_CMD" '
  .hooks = (.hooks // {})
  # Remove any previous PostToolUse entry for this command (legacy install).
  | .hooks.PostToolUse = ((.hooks.PostToolUse // [])
      | map(select((.hooks // []) | map(.command) | index($cmd) | not)))
  | if (.hooks.PostToolUse | length) == 0 then del(.hooks.PostToolUse) else . end
  | .hooks.PreToolUse = (.hooks.PreToolUse // [])
  | (.hooks.PreToolUse | map(.matcher) | index("Edit|MultiEdit|Write|NotebookEdit")) as $idx
  | if $idx == null then
      .hooks.PreToolUse += [{
        matcher: "Edit|MultiEdit|Write|NotebookEdit",
        hooks: [{ type: "command", command: $cmd }]
      }]
    else
      .hooks.PreToolUse[$idx].hooks = [{ type: "command", command: $cmd }]
    end
' "$SETTINGS" >"$tmp" && mv "$tmp" "$SETTINGS"

printf 'Registered PreToolUse hook in %s\n' "$SETTINGS"
printf 'Command: %s\n' "$HOOK_CMD"
