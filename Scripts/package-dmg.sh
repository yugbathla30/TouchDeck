#!/bin/zsh
# Builds the app and packs dist/TouchDeck-<version>.dmg with its checksum. Needs a Mac.
#
#   Scripts/package-dmg.sh             build, sign ad hoc, pack
#   Scripts/package-dmg.sh --no-build  pack the build/TouchDeck.app that is there
#
# For a download that opens without a warning, set both of these (see BUILD_AND_INSTALL.md):
#   SIGN_IDENTITY    "Developer ID Application: ..."
#   NOTARY_PROFILE   a profile saved with `xcrun notarytool store-credentials`
#
# Never signs with an Apple Development certificate: it does not help other people's Macs,
# and its name, often a phone number or an email address, can be read from the app.
set -euo pipefail
cd "${0:A:h}/.."

app=build/TouchDeck.app
if [[ "${1:-}" != "--no-build" ]]; then
  if [[ -n "${SIGN_IDENTITY:-}" ]]; then Scripts/build-app.sh; else Scripts/build-app.sh --adhoc; fi
fi
[[ -d "$app" ]] || { echo "$app is missing."; exit 1; }
codesign --verify --strict "$app"
if [[ "$(codesign -dvv "$app" 2>&1)" == *"Authority=Apple Development"* ]]; then
  echo "This copy is signed with an Apple Development certificate, which carries personal details. Run without --no-build."
  exit 1
fi

version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
dmg="dist/TouchDeck-$version.dmg"
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto "$app" "$staging/TouchDeck.app"
ln -s /Applications "$staging/Applications"
cp Resources/dmg-layout "$staging/.DS_Store"

mkdir -p dist
rm -f "$dmg" "$dmg.sha256"
hdiutil create -volname TouchDeck -srcfolder "$staging" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$dmg"
hdiutil verify "$dmg"

if [[ -n "${SIGN_IDENTITY:-}" ]]; then codesign --force --timestamp --sign "$SIGN_IDENTITY" "$dmg"; fi
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
else
  echo "Not notarised: macOS will ask people to allow the app once, in Privacy & Security."
fi
(cd dist && shasum -a 256 "${dmg:t}" > "${dmg:t}.sha256")
echo "Packed $dmg"
