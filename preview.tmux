#!/usr/bin/env bash
CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

default_key="C-p"
key_opt="@claude-preview-key"
tmux_key="$(tmux show-option -gqv "$key_opt")"
[ -z "$tmux_key" ] && tmux_key="$default_key"

tmux bind-key "$tmux_key" run-shell "$CURRENT_DIR/scripts/show_preview.sh"
