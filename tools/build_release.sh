#!/bin/bash
# Builds everything Joe and friends play from, into OUT (default /mnt/project-files/game):
#   BulletMan.zip             the project, to open in Godot (folder BulletMan, no .git/.godot)
#   BulletMan-Mac.zip         the game as a Mac app (unsigned: right-click > Open the first time)
#   BulletMan-Windows.zip     the game for Windows (BulletMan.exe)
# Every copy is stamped with the git commit, so the lobby can spot mismatched versions.
# Needs godot 4.8 on PATH with export templates installed.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-/mnt/project-files/game}"
BUILD="$(git rev-parse --short HEAD)$(git diff --quiet HEAD -- . ':!scripts/version.gd' || echo '+')"
TMP="$(mktemp -d)"
trap 'git checkout -- scripts/version.gd' EXIT
sed -i "s/^const BUILD := .*/const BUILD := \"$BUILD\"/" scripts/version.gd
echo "Build $BUILD"

# Project zip.
mkdir -p "$TMP/src/BulletMan"
git ls-files -z --cached --others --exclude-standard | grep -zv '^builds/' | xargs -0 -I{} cp --parents {} "$TMP/src/BulletMan/"
(cd "$TMP/src" && zip -qr "$TMP/BulletMan.zip" BulletMan)

# Game builds. 3D textures use GPU compression (smaller download, less graphics memory).
python3 tools/vram_textures.py
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --export-release "macOS" "$TMP/BulletMan-Mac.zip" >/dev/null 2>&1
mkdir -p "$TMP/win/BulletMan-Windows"
godot --headless --path . --export-release "Windows" "$TMP/win/BulletMan-Windows/BulletMan.exe" >/dev/null 2>&1
(cd "$TMP/win" && zip -qr "$TMP/BulletMan-Windows.zip" BulletMan-Windows)

mkdir -p "$OUT"
cp "$TMP/BulletMan.zip" "$TMP/BulletMan-Mac.zip" "$TMP/BulletMan-Windows.zip" "$OUT/"
ls -la "$OUT"/BulletMan*.zip
rm -r "$TMP"
