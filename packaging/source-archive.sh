#!/usr/bin/env bash
# Build the GitHub release asset. The PKGBUILD verifies this payload and is
# intentionally outside it, so its checksum never depends on itself.
set -euo pipefail
cd "$(dirname -- "$0")/.."
version=$(sed -n "s/^VERSION='\([^']*\)'$/\1/p" bin/cachy-game)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
export LC_ALL=C
tar --format=gnu --mtime=@0 --owner=0 --group=0 --numeric-owner \
    --mode='u+rwX,go+rX,go-w' --transform="s,^,cachy-game-$version/," \
    -cf - LICENSE README.md CHANGELOG.md bin/cachy-game config/games.conf.example \
    install.sh uninstall.sh tests/test_cachy_game.sh | gzip -n -9
