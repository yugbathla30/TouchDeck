#!/bin/bash
# Packs dist/TouchDeck-<version>.dmg on Linux, for a build made by build.sh. On a Mac use
# Scripts/package-dmg.sh. Needs mkfs.hfsplus (package hfsprogs) and the `hfsplus` and `dmg`
# programs of https://github.com/mozilla/libdmg-hfsplus on the PATH.
#
#   Scripts/cross-build/make-dmg.sh [app]
set -euo pipefail
cd "$(dirname "$0")/../.."
app=${1:-build/TouchDeck.app}
version=$(sed -n 's/.*CFBundleShortVersionString<\/key><string>\([^<]*\).*/\1/p' "$app/Contents/Info.plist")
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$work/TouchDeck.app" dist
cp -r "$app/." "$work/TouchDeck.app/"
truncate -s "$(( $(du -sk "$app" | cut -f1) / 1024 + 8 ))M" "$work/image"
mkfs.hfsplus -v TouchDeck "$work/image" > /dev/null
hfsplus "$work/image" mkdir TouchDeck.app > /dev/null
hfsplus "$work/image" addall "$work/TouchDeck.app" TouchDeck.app > /dev/null
hfsplus "$work/image" chmod 100755 TouchDeck.app/Contents/MacOS/TouchDeck > /dev/null
hfsplus "$work/image" symlink Applications /Applications > /dev/null
hfsplus "$work/image" add Resources/dmg-layout .DS_Store > /dev/null
dmg build "$work/image" "dist/TouchDeck-$version.dmg" > /dev/null
(cd dist && sha256sum "TouchDeck-$version.dmg" > "TouchDeck-$version.dmg.sha256")
echo "Packed dist/TouchDeck-$version.dmg"
