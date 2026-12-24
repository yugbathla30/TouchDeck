#!/bin/zsh
# Builds build/TouchDeck.app with the Swift toolchain that comes with Xcode.
#
#   Scripts/build-app.sh             build
#   Scripts/build-app.sh --install   build, then put it in ~/Applications and open it
#   Scripts/build-app.sh --adhoc     skip the signing certificate even if there is one
#
# Set SIGN_IDENTITY to sign with a certificate of your choice, such as a Developer ID.
set -euo pipefail
cd "${0:A:h}/.."

install=0 adhoc=0
for flag in "$@"; do
  case $flag in
    --install) install=1 ;;
    --adhoc) adhoc=1 ;;
    *) echo "Unknown option: $flag"; exit 64 ;;
  esac
done

if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Swift was not found. Install Xcode or run: xcode-select --install"
  exit 1
fi

echo "Building with $(xcrun swift --version 2>/dev/null | head -1)"
if ! xcrun swift build -c release --product TouchDeck; then
  echo
  echo "Trying again in Swift 5 mode, which is less strict about newer SDKs."
  TOUCHDECK_SWIFT5=1 xcrun swift build -c release --product TouchDeck --scratch-path .build/swift5
  binary=$(TOUCHDECK_SWIFT5=1 xcrun swift build -c release --product TouchDeck --scratch-path .build/swift5 --show-bin-path)/TouchDeck
else
  binary=$(xcrun swift build -c release --product TouchDeck --show-bin-path)/TouchDeck
fi

app=build/TouchDeck.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/TouchDeck"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$app/Contents/PkgInfo"

# With a certificate macOS recognises the next build as the same app and keeps its
# permissions. Without one, Accessibility has to be allowed again after every build.
identity="${SIGN_IDENTITY:--}"
if (( ! adhoc )) && [[ "$identity" == "-" ]]; then
  found=$(security find-identity -v -p codesigning 2>/dev/null | grep -E '"(Developer ID Application|Apple Development)' | head -1 | sed -E 's/.*"(.*)"/\1/' || true)
  [[ -n "$found" ]] && identity="$found"
fi
# Notarisation wants a time stamp from Apple's server, which only a Developer ID gets.
stamp=(); [[ "$identity" == "Developer ID"* ]] && stamp=(--timestamp)
if ! codesign --force $stamp --options runtime --entitlements Resources/TouchDeck.entitlements --sign "$identity" "$app" 2>/dev/null; then
  if [[ -n "${SIGN_IDENTITY:-}" ]]; then echo "Could not sign with $SIGN_IDENTITY."; exit 1; fi
  identity="-"
  codesign --force --options runtime --entitlements Resources/TouchDeck.entitlements --sign - "$app"
fi
codesign --verify --strict "$app"
[[ "$identity" == "-" ]] && echo "Signed for this Mac only." || echo "Signed with $identity."
echo "Built $app"

if (( install )); then
  mkdir -p ~/Applications
  pkill -x TouchDeck || true
  sleep 1
  rm -rf ~/Applications/TouchDeck.app
  ditto "$app" ~/Applications/TouchDeck.app
  open ~/Applications/TouchDeck.app
  echo "Installed in ~/Applications and opened."
fi
