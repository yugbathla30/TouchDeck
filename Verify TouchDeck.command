#!/bin/zsh
# Checks TouchDeck on this Mac and saves what it finds in verification/results.
# Builds with your Xcode, runs the tests, exercises the system integrations, draws
# every screen and measures the app while idle and in use. Nothing leaves the Mac.
cd "${0:A:h}" || exit 1
out="verification/results/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
say() { print -P "\n  %B$1%b"; }
note() { print "  $1"; print -r -- "$1" >> "$out/summary.txt"; }

clear
print -P "\n  %BTouchDeck verification%b\n  About five minutes. You are needed only for the trackpad parts, which say so."

{ sw_vers; sysctl -n hw.model machdep.cpu.brand_string hw.memsize; xcodebuild -version; xcrun swift --version; } > "$out/environment.txt" 2>&1
pkill -x TouchDeck

probes=(Probe/results/*.jsonl(N))
if (( ! ${#probes} )); then
  say "1. Trackpad test (needs your finger, about a minute)"
  zsh "Probe/Trackpad Test.command"
else
  say "1. Trackpad test: already done"
fi

say "2. Building with your Xcode"
if Scripts/build-app.sh > "$out/build.log" 2>&1; then
  app="build/TouchDeck.app"; note "Native build: ok ($(tail -2 "$out/build.log" | head -1))"
else
  app="TouchDeck.app"; note "Native build: FAILED, see build.log. Using the ready-made app for the rest."
fi

say "3. Unit tests"
if xcrun swift test > "$out/tests.log" 2>&1; then note "Unit tests: ok. $(grep -E 'Test run with' "$out/tests.log" | tail -1 | sed 's/^[^T]*//')"
else note "Unit tests: FAILED, see tests.log"; fi

# Started through macOS, not from this window: a program started here would count as Terminal
# and use Terminal's permissions.
say "4. System integrations (brightness, volume and keyboard light move briefly)"
open -n -W "$app" --args --self-test "$PWD/$out" 2>> "$out/open.log"
if [[ -s "$out/self-test.md" ]]; then
  grep '^- ' "$out/self-test.md" | sed 's/^/  /'
  note "Self-test: $(grep -c '^- PASS' "$out/self-test.md") passed, $(grep -c '^- FAIL' "$out/self-test.md") failed, $(grep -c '^- SKIPPED' "$out/self-test.md") skipped"
else note "Self-test: did not finish, see open.log"; fi

say "5. Drawing every screen (windows open out of sight)"
open -n -W "$app" --args --render "$PWD/$out/screens" 2>> "$out/open.log"
screens=("$out"/screens/*.png(N)); note "Screens drawn: ${#screens}"

say "6. Idle cost: keep your hands off the trackpad for 60 seconds"
open -n -g "$app" --args -hasFinishedOnboarding YES -opensWindowAtLaunch NO 2>> "$out/open.log"
sleep 2; pid=$(pgrep -nx TouchDeck)
seconds() { ps -o cputime= -p $pid | awk -F: '{ s = 0; for (i = 1; i <= NF; i++) s = s * 60 + $i; print s }'; }
memory() { footprint -p $pid 2>/dev/null | awk '/phys_footprint:/ { print $2, $3; exit }'; }
sleep 12
if [[ -z "$pid" ]] || ! kill -0 $pid 2>/dev/null; then note "The app did not stay open, see open.log"; else
  a=$(seconds); sleep 60; b=$(seconds)
  note "Idle for 60 s: $(( (b - a) * 100 / 60.0 ))% of one core, memory $(memory)"
  say "7. Cost in use (needs your finger): slide up and down the right edge for 20 seconds"
  a=$(seconds); sleep 20; b=$(seconds)
  note "Sliding for 20 s: $(( (b - a) * 100 / 20.0 ))% of one core, memory $(memory)"
  say "8. Cost while pointing: move the pointer around the middle of the trackpad for 15 seconds"
  a=$(seconds); sleep 15; b=$(seconds)
  note "Pointing for 15 s: $(( (b - a) * 100 / 15.0 ))% of one core, memory $(memory)"
  kill $pid 2>/dev/null
fi

say "Summary"
sed 's/^/  /' "$out/summary.txt"
print "\n  Saved in $out\n  You can close this window.\n"
