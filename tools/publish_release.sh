#!/bin/bash
# Puts a build from tools/build_release.sh on GitHub as the newest release, so:
#   - the download page's buttons (releases/latest/download/...) get it,
#   - the cloud server installs it next time nobody is playing (tools/server/bulletman-update),
#   - older copies of the game say "new version out" (scripts/update_check.gd).
# Usage: tools/publish_release.sh [DIR]   (DIR: where build_release.sh put the zips)
# Needs gh with write access to the repository.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="${BM_REPO:-joewright329/bulletman}"
DIR="${1:-/mnt/project-files/game}"
BUILD="$(cat "$DIR/BUILD")"
case "$BUILD" in *+*) echo "Build $BUILD has uncommitted changes: build from a clean commit"; exit 1;; esac
SHA="$(git rev-parse "$BUILD")"
TAG="build-$BUILD"
if gh api "repos/$REPO/releases/tags/$TAG" >/dev/null 2>&1; then
	echo "Release $TAG already exists"
	exit 0
fi
ID="$(gh api "repos/$REPO/releases" -f tag_name="$TAG" -f target_commitish="$SHA" -f name="BulletMan $BUILD" \
	-f body="Download the game from the BulletMan download page. Mac: BulletMan-Mac.zip. Windows: BulletMan-Windows.zip. The server installs BulletMan-Server-Linux.zip by itself." \
	-f make_latest=true --jq .id)"
echo "Release $TAG (id $ID)"
for f in BulletMan-Mac.zip BulletMan-Windows.zip BulletMan-Server-Linux.zip; do
	echo "Uploading $f ($(du -h "$DIR/$f" | cut -f1))"
	gh api --method POST "https://uploads.github.com/repos/$REPO/releases/$ID/assets?name=$f" \
		-H "Content-Type: application/zip" --input "$DIR/$f" --jq .browser_download_url
done
echo "Done: https://github.com/$REPO/releases/tag/$TAG"
