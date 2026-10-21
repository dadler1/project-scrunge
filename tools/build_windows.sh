#!/usr/bin/env bash
# Builds the Windows playtest version into build/windows/Scrunge-v<version>-build<N>/:
# Scrunge.exe (game data embedded), README.txt for players and, when CHANGELOG is set,
# CHANGELOG.txt. Also writes build/name.txt (that folder's name) and build/version.txt
# (the version label for itch.io).
#
#   GODOT=/path/to/godot BUILD_NUMBER=12 tools/build_windows.sh
#
# Needs Godot 4.7.2 with its export templates installed (the GitHub workflow installs both).
# BUILD_NUMBER is the playtest build number (the workflow passes its run number); without it the
# build is labelled "local".
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
COMMIT="$(git rev-parse --short HEAD)"
if [ -n "${BUILD_NUMBER:-}" ]; then
	BUILD="build $BUILD_NUMBER"
	NAME="Scrunge-v$VERSION-build$BUILD_NUMBER"
	LABEL="$VERSION-build$BUILD_NUMBER"
else
	BUILD="local build"
	NAME="Scrunge-v$VERSION-local"
	LABEL="$VERSION-local"
fi

# The main menu reads this to show which build a player is on, e.g. "v0.1.0 build 12 - abc1234".
echo "$BUILD - $COMMIT" > build_info.txt
trap 'rm -f build_info.txt' EXIT

OUT="build/windows/$NAME"
rm -rf build
mkdir -p "$OUT"
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --export-release "Windows Desktop" "$OUT/Scrunge.exe"
if [ ! -s "$OUT/Scrunge.exe" ]; then
	echo "Export failed: $OUT/Scrunge.exe was not created" >&2
	exit 1
fi

cp tools/playtest_readme.txt "$OUT/README.txt"
if [ -n "${CHANGELOG:-}" ]; then
	printf 'Scrunge v%s %s (%s)\n\nChanges since the last playtest build:\n%s\n' "$VERSION" "$BUILD" "$COMMIT" "$CHANGELOG" > "$OUT/CHANGELOG.txt"
fi
echo "$NAME" > build/name.txt
echo "$LABEL" > build/version.txt
echo "Built $OUT"
