#!/bin/zsh
# Tries the real app with your finger and measures it. About a minute and a half.
# Writes verification/results/<date>-live. Nothing leaves the Mac.
cd "${0:A:h}" || exit 1
out="$PWD/verification/results/$(date +%Y%m%d-%H%M%S)-live"
mkdir -p "$out"
report="$out/live.jsonl"
app=build/TouchDeck.app; [[ "$1" == "--no-build" ]] || {
  print -P "\n  %BTouchDeck live check%b\n\n  Building the newest version first, about half a minute."
  Scripts/build-app.sh > "$out/build.log" 2>&1 || { app=TouchDeck.app; print "  That build failed, so the ready-made app is used."; }
}

pkill -x TouchDeck && sleep 1
open -n -g "$app" --args --live-report "$report" -hasFinishedOnboarding YES -opensWindowAtLaunch NO
for i in {1..20}; do [[ -s "$report" ]] && break; sleep 0.5; done
pid=$(pgrep -nx TouchDeck)
if [[ -z "$pid" || ! -s "$report" ]]; then print "  TouchDeck did not start."; exit 1; fi

mark() { kill -USR1 $pid; sleep 0.4; }
volume() { osascript -e 'output volume of (get volume settings)' 2>/dev/null; }
# step <name> <seconds> <what to do>
step() {
  print -P "\n  %B$3%b"
  print -n "  Press Return, then do it for $2 seconds. "
  read -r < /dev/tty
  mark
  for (( i = $2; i > 0; i-- )); do print -n "\r  $i seconds left, keep going...                         "; sleep 1; done
  mark
  print "\r  Done.                                                    "
  print -r -- "$1 $2" >> "$out/steps.txt"
}
ask() {
  local key
  print -n "  $2 (y/n) "
  read -rk1 key < /dev/tty; print
  print -r -- "$1: $key" >> "$out/answers.txt"
}

sleep 8
print "\n  Volume before: $(volume)" | tee -a "$out/answers.txt"
step left 10 "1. Slide one finger up and down the LEFT edge"
ask "left: brightness followed" "Did the brightness follow your finger?"
ask "left: pointer stayed" "Did the pointer stay where it was?"
step right 10 "2. Slide one finger up and down the RIGHT edge"
print "  Volume after: $(volume)" >> "$out/answers.txt"
ask "right: volume followed" "Did the volume follow your finger?"
ask "right: ticks felt" "Did you feel small ticks while sliding?"
step middle 10 "3. Move the pointer and scroll in the MIDDLE, as you always do"
ask "middle: normal" "Did that feel completely normal?"
step idle 30 "4. Take your hands off the trackpad and the keyboard"

kill $pid 2>/dev/null
print "\n  Finished. Go back to the chat and say it is done.\n"
