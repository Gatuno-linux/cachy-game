#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
BIN_DIR="${BIN_DIR:-$PREFIX/bin}"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/cachy-game"

mkdir -p "$BIN_DIR" "$CONF_DIR"

install -m 0755 "$SCRIPT_DIR/bin/cachy-game" "$BIN_DIR/cachy-game"
ln -sfn cachy-game "$BIN_DIR/cachy-wayland"

if [ ! -e "$CONF_DIR/games.conf" ]; then
    install -m 0644 "$SCRIPT_DIR/config/games.conf.example" "$CONF_DIR/games.conf"
    printf 'Created %s\n' "$CONF_DIR/games.conf"
else
    printf 'Kept existing %s\n' "$CONF_DIR/games.conf"
fi

printf 'Installed:\n'
printf '  %s\n' "$BIN_DIR/cachy-game"
printf '  %s -> cachy-game\n' "$BIN_DIR/cachy-wayland"

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *)
        printf '\nNote: %s is not in your PATH.\n' "$BIN_DIR"
        printf 'Add it to your shell / ~/.config/environment.d/ so Steam and other launchers can find cachy-game.\n'
        ;;
esac
