#!/bin/zsh
# Double-click to run the TouchDeck hardware probe.
# It uses the ready-made binary, or compiles the source next to it if that is missing.
cd "${0:A:h}" || exit 1
mkdir -p results
log="results/probe-$(date +%Y%m%d-%H%M%S).jsonl"
bin=./trackpad-probe
if ! "$bin" --version-check >/dev/null 2>&1; then
  tmp=$(mktemp -d)
  if clang -fobjc-arc -O2 -Wno-everything trackpad_probe.m -o "$tmp/trackpad-probe" \
       -framework Cocoa -framework CoreAudio -framework AudioToolbox -framework IOKit 2>"$tmp/err"; then
    bin="$tmp/trackpad-probe"
  else
    cat "$tmp/err"; echo "Could not build the test."; exit 1
  fi
fi
"$bin" "$log"
