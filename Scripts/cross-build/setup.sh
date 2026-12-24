#!/bin/bash
# Fetches Swift 6.1.3, LLVM's linker and a signing tool, and unpacks them into ~/tc
# without root and without touching the system.
set -euo pipefail
TC=${TC:-$HOME/tc}; R=$TC/root
mirror=http://ports.ubuntu.com/ubuntu-ports
mkdir -p "$R" "$TC/bin" "$TC/resources/macosx"; cd "$TC"
for part in main universe; do curl -sSf "$mirror/dists/resolute/$part/binary-arm64/Packages.xz" | xz -dc > "packages-$part.txt"; done
for package in swiftlang libswiftlang libc6 libstdc++6 libgcc-s1 libedit2 libncurses6 libtinfo6 libsqlite3-0 libuuid1 libxml2-16 libzstd1 zlib1g liblzma5 \
               libbsd0 libmd0 libpython3.14 libexpat1 libicu78 libcurl4t64 lld-22 libllvm22 liblld-22 libffi8 libz3-4; do
  file=$(cat packages-main.txt packages-universe.txt | awk -v p="$package" '$1 == "Package:" { found = ($2 == p) } found && $1 == "Filename:" { print $2; exit }')
  echo "$package"
  curl -sSf -o package.deb "$mirror/$file" && dpkg-deb -x package.deb "$R" && rm package.deb
done
rm packages-*.txt
# Only the compiler's own parts: the Linux copies of dispatch and CoreFoundation clash with Apple's.
for part in clang shims host embedded; do ln -sfn "$(readlink -f "$R/usr/libexec/swift/lib/swift/$part")" "resources/$part"; done
v=0.29.0
curl -sSfL "https://github.com/indygreg/apple-platform-rs/releases/download/apple-codesign%2F$v/apple-codesign-$v-aarch64-unknown-linux-musl.tar.gz" | tar xz --strip-components=1 -C bin --wildcards '*/rcodesign'
echo "Ready in $TC"
