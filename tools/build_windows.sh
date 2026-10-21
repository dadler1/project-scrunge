#!/usr/bin/env bash
# Builds the Windows playtest version into build/windows/: Scrunge.exe (game data embedded),
# README.txt for players and, when CHANGELOG is set, CHANGELOG.txt.
#
#   GODOT=/path/to/godot tools/build_windows.sh
#
# Needs Godot 4.7.2 with its export templates installed (the GitHub workflow installs both).
# BUILD_STAMP overrides the build id shown on the main menu (default: <date>.<commit>).
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
VERSION="$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)"
STAMP="${BUILD_STAMP:-$(date -u +%Y.%m.%d).$(git rev-parse --short HEAD)}"

# The main menu reads this to show which build a player is on.
echo "$STAMP" > build_info.txt
trap 'rm -f build_info.txt' EXIT

rm -rf build/windows
mkdir -p build/windows
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --export-release "Windows Desktop" build/windows/Scrunge.exe
if [ ! -s build/windows/Scrunge.exe ]; then
	echo "Export failed: build/windows/Scrunge.exe was not created" >&2
	exit 1
fi

cp tools/playtest_readme.txt build/windows/README.txt
if [ -n "${CHANGELOG:-}" ]; then
	printf 'Scrunge %s (%s)\n\nChanges since the last playtest build:\n%s\n' "$VERSION" "$STAMP" "$CHANGELOG" > build/windows/CHANGELOG.txt
fi
echo "$VERSION+$STAMP" > build/windows/version.txt
echo "Built build/windows: Scrunge $VERSION+$STAMP"
