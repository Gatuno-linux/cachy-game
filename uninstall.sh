#!/usr/bin/env bash
set -euo pipefail

PREFIX="${PREFIX:-$HOME/.local}"
BIN_DIR="${BIN_DIR:-$PREFIX/bin}"

rm -f "$BIN_DIR/cachy-game" "$BIN_DIR/cachy-wayland"
printf 'Removed %s/cachy-game and %s/cachy-wayland\n' "$BIN_DIR" "$BIN_DIR"
printf 'User config (~/.config/cachy-game) and logs (~/.local/state/cachy-game) were left intact.\n'
