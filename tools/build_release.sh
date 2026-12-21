#!/bin/bash
# Builds everything Joe and friends play from, into OUT (default /mnt/project-files/game):
#   BulletMan.zip             the project, to open in Godot (folder BulletMan, no .git/.godot)
#   BulletMan-Mac.zip         the game as a Mac app (unsigned: right-click > Open the first time)
#   BulletMan-Windows.zip     the game for Windows (BulletMan.exe)
#   BulletMan-Server-Linux.zip  the dedicated server (no graphics) for the cloud server
#                             (tools/server/install.sh). tools/publish_release.sh puts these
#                             on GitHub, where the download page and the server get them.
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

# Recorded Sonniss sounds, if SONNISS_KEY is set (tools/music/sonniss.py; else the synth ones).
if [ -z "${SONNISS_KEY:-}" ] && [ -f /mnt/project-files/audio/sonniss/SONNISS_KEY.txt ]; then   # cloud sessions
  export SONNISS_KEY="$(cat /mnt/project-files/audio/sonniss/SONNISS_KEY.txt)"
fi
python3 tools/music/sonniss.py unpack || echo "Sonniss sounds not unlocked: building with the synthesised ones"

# Game builds. 3D textures use GPU compression (smaller download, less graphics memory).
python3 tools/vram_textures.py
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --export-release "macOS" "$TMP/BulletMan-Mac.zip" >/dev/null 2>&1
mkdir -p "$TMP/win/BulletMan-Windows"
godot --headless --path . --export-release "Windows" "$TMP/win/BulletMan-Windows/BulletMan.exe" >/dev/null 2>&1
(cd "$TMP/win" && zip -qr "$TMP/BulletMan-Windows.zip" BulletMan-Windows)
mkdir -p "$TMP/srv/BulletMan-Server"
godot --headless --path . --export-release "Linux Server" "$TMP/srv/BulletMan-Server/BulletMan.x86_64" >/dev/null 2>&1
echo "$BUILD" > "$TMP/srv/BulletMan-Server/BUILD"
(cd "$TMP/srv" && zip -qr "$TMP/BulletMan-Server-Linux.zip" BulletMan-Server)

mkdir -p "$OUT"
cp "$TMP/BulletMan.zip" "$TMP/BulletMan-Mac.zip" "$TMP/BulletMan-Windows.zip" "$TMP/BulletMan-Server-Linux.zip" "$OUT/"
echo "$BUILD" > "$OUT/BUILD"
ls -la "$OUT"/BulletMan*.zip
rm -r "$TMP"
