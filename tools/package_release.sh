#!/usr/bin/env bash
# Exports ArmourForge for Windows, Linux and macOS and packages the downloads
# for a GitHub release, without GitHub Actions. Run from the repository root:
#
#   tools/package_release.sh v0.1.0            # uses `godot` on PATH
#   GODOT=~/godot/godot tools/package_release.sh v0.1.0
#
# Needs Godot 4.7.1 with its export templates installed (see docs/building.md),
# plus zip and tar (Git Bash or WSL on Windows). Output goes to dist/ (gitignored).
# Upload with:  gh release create v0.1.0 dist/* --title v0.1.0 --notes-file notes.md
set -euo pipefail

TAG="${1:?usage: tools/package_release.sh vX.Y.Z}"
GODOT="${GODOT:-godot}"
NAME="ArmourForge-$TAG"

rm -rf build dist
mkdir -p build/windows build/linux build/macos dist

"$GODOT" --headless --import
"$GODOT" --headless --export-release "Windows" build/windows/ArmourForge.exe
"$GODOT" --headless --export-release "Linux" build/linux/ArmourForge.x86_64
"$GODOT" --headless --export-release "macOS" build/macos/ArmourForge.zip
test -s build/windows/ArmourForge.exe
test -s build/linux/ArmourForge.x86_64
test -s build/macos/ArmourForge.zip

(cd build/macos && unzip -q ArmourForge.zip && rm ArmourForge.zip)

for d in windows linux macos; do
  mkdir -p "build/$d/samples"
  cp -r samples/armour "build/$d/samples/"
  cp LICENSE.md assets/LICENSES.md "build/$d/"
done

(cd build/windows && zip -qr "../../dist/$NAME-windows-x86_64.zip" .)
(cd build/linux && chmod +x ArmourForge.x86_64 && tar -czf "../../dist/$NAME-linux-x86_64.tar.gz" .)
# -y keeps the symlinks inside the .app bundle intact.
(cd build/macos && zip -qry "../../dist/$NAME-macos-universal.zip" .)
(cd dist && sha256sum ./*.zip ./*.tar.gz | sed 's| \./| |' > SHA256SUMS.txt)

ls -la dist
cat dist/SHA256SUMS.txt
