# Known limitations

## By design of macOS

- **The trackpad is read through a private Apple framework.** Public APIs show touches only inside an app's own window. A macOS update can break this. TouchDeck
  then says it cannot read the trackpad instead of failing silently. It can never be in the Mac App Store.
- **There is no universal seeking.** See the table in `README.md`. Browsers need a developer setting switched on once: Safari in Settings, Developer; Chrome in
  View, Developer, Allow JavaScript from Apple Events.
- **Netflix and Prime Video** break when a script moves their video, so TouchDeck presses the arrow keys there.
- **A tap in a zone also clicks** when "Tap to click" is on and Accessibility is not allowed. The Studio says so where it applies.
- **Do Not Disturb** works only if you give it a shortcut in System Settings, Keyboard. macOS offers apps no direct way.
- **Clipboard history** opens the one built into Spotlight, which came with macOS 26. TouchDeck keeps no history of its own, because macOS has no way to follow the
  clipboard without checking it all the time.
- **macOS 27.3 and later** no longer show a prompt for Accessibility: you add TouchDeck with + yourself. If you allow only some apps, TouchDeck reports
  "Some apps only", because shortcuts would work in some places and not in others.

## Left out of this version

- **External display brightness.** Investigated: possible over DDC on Apple silicon, but slow (30 to 50 ms per command), unreliable with docks, DisplayLink, TVs and
  two equal monitors. The brightness edge controls the built-in display.
- **Universal binary.** Apple silicon only. The source has nothing specific to it, but Intel was never tried.
- **Plugins.** Shell commands and Shortcuts are the extension points.

## Choices you may want to change

- The bottom edge plays and pauses with a **double** tap. Thumbs rest there, and a single tap would fire by accident. Trackpad Studio changes it in two clicks.
- The shortcut strip starts switched off, because it presses keys and needs Accessibility.
- Lock in the strip needs a hold, not a tap.
- Shortcuts are not sent while TouchDeck itself is in front. Otherwise trying "Undo" would undo your setup.
- A plain slide in a zone away from the edges is easily mistaken for pointing. The Studio warns about it.
