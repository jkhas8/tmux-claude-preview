#!/usr/bin/env bash
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/claude-tmux-preview"
LAST_DIFF="$STATE_DIR/last.diff"
LAST_RAW="$STATE_DIR/last.diff.raw"
LAST_META="$STATE_DIR/last.meta"
LOG_FILE="$STATE_DIR/hook.log"
mkdir -p "$STATE_DIR"
