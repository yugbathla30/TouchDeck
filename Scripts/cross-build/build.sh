#!/bin/bash
# Compiles, links and signs build/TouchDeck.app for Apple silicon. See README.md.
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${SDK:?Set SDK to a macOS SDK, for example MacOSX15.4.sdk}"
TC=${TC:-$HOME/tc}; R=$TC/root; SW=$R/usr/libexec/swift; W=${WORK:-$TC/work}
res=$TC/resources; [ -d "$res" ] || res=$TC/resmac
loader=$R/usr/lib/ld-linux-aarch64.so.1
libs=$R/usr/lib/aarch64-linux-gnu:$SW/lib/swift/host/compiler:$SW/lib/swift/host:$SW/lib/swift/linux:$SW/lib
tool() { "$loader" --library-path "$R/usr/lib/llvm-22/lib:$libs" --argv0 "$1" "$@"; }
mkdir -p "$W" build
flags=(-target arm64-apple-macosx14.0 -sdk "$SDK" -swift-version 6 -O -parse-as-library -enable-objc-interop -resource-dir "$res"
       -module-cache-path "$W/cache" -plugin-path "$SW/lib/swift/host/plugins" -in-process-plugin-server-path "$SW/lib/swift/host/libSwiftInProcPluginServer.so"
       -I "$W" -I Sources/CMultitouch/include)
objects=()
for module in TouchDeckCore TouchDeckSystem TouchDeck; do
  echo "Compiling $module"
  mapfile -t files < <(find "Sources/$module" -name '*.swift' | sort)
  tool "$SW/bin/swift-frontend" -frontend -c "${files[@]}" "${flags[@]}" -module-name $module -emit-module-path "$W/$module.swiftmodule" -o "$W/$module.o"
  objects+=("$W/$module.o")
done
# "if #available" calls this. Xcode links it from its own runtime library.
cat > "$W/version.c" <<'C'
#include <stdbool.h>
#include <stdint.h>
typedef struct { uint32_t platform, version; } build_version;
extern bool _availability_version_check(uint32_t count, build_version versions[]);
int32_t __isPlatformVersionAtLeast(uint32_t platform, uint32_t major, uint32_t minor, uint32_t patch) {
    build_version v[] = {{platform, (major & 0xffff) << 16 | (minor & 0xff) << 8 | (patch & 0xff)}};
    return _availability_version_check(1, v);
}
C
tool "$SW/bin/clang-17" -resource-dir "$SW/lib/clang/17" --target=arm64-apple-macosx14.0 -isysroot "$SDK" -O2 -c "$W/version.c" -o "$W/version.o"
echo "Linking"
frameworks=(); for f in Foundation AppKit SwiftUI CoreGraphics ApplicationServices CoreAudio AudioToolbox IOKit ServiceManagement UniformTypeIdentifiers Carbon; do frameworks+=(-framework $f); done
version=$(sed -n 's/.*"Version" *: *"\([0-9.]*\)".*/\1/p' "$SDK/SDKSettings.json" | head -1)
"$loader" --library-path "$R/usr/lib/llvm-22/lib:$libs" --argv0 ld64.lld "$R/usr/lib/llvm-22/bin/ld64.lld" -arch arm64 -platform_version macos 14.0 "${version:-15.4}" \
  -syslibroot "$SDK" -lSystem -lobjc -L"$SDK/usr/lib/swift" -L"$SDK/usr/lib" -rpath /usr/lib/swift -dead_strip "${frameworks[@]}" "${objects[@]}" "$W/version.o" -o "$W/TouchDeck"
app=$W/TouchDeck.app; rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$W/TouchDeck" "$app/Contents/MacOS/"; cp Resources/Info.plist "$app/Contents/"; cp Resources/AppIcon.icns "$app/Contents/Resources/"; printf 'APPL????' > "$app/Contents/PkgInfo"
echo "Signing"
"$TC/bin/rcodesign" sign --code-signature-flags runtime --entitlements-xml-file Resources/TouchDeck.entitlements "$app" > "$W/sign.log" 2>&1 || { cat "$W/sign.log"; exit 1; }
rm -rf build/TouchDeck.app; cp -R "$app" build/TouchDeck.app
echo "Built build/TouchDeck.app"
