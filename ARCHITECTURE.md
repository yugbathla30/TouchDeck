# Architecture

TouchDeck is a menu bar app in Swift 6 with no third-party code. It is split so that everything worth testing runs without a Mac, and
everything private or fragile sits behind a protocol.

```
TouchDeckCore      zones, gestures, actions, profiles, storage      Foundation only, tested on Linux and macOS
CMultitouch        the memory layout of one touch record            a C header, nothing linked
TouchDeckSystem    trackpad, pointer, displays, audio, media, keys  AppKit, CoreAudio, IOKit; private APIs found at run time
TouchDeck          windows, menu bar, HUD, diagnostics              SwiftUI in AppKit windows
```

Dependencies point one way: `TouchDeck → TouchDeckSystem → TouchDeckCore`.

## The path of a gesture

```
MultitouchProvider      frames from MultitouchSupport, on the framework's own thread
  → GestureRuntime      holds the engine behind a lock, keeps the pointer still
    → GestureEngine     a plain value: frame in, events out
      → main actor      only when there are events
        → ActionRunner  looks the action up in the registry
          → an action   brightness, volume, a key press …
            → HUD and haptics
```

Decisions worth knowing:

- **Ordinary pointing never reaches the main thread.** A touch is judged where its first finger lands. Outside every zone it is ignored until
  all fingers lift, at the cost of one comparison per frame.
- **The engine is a struct with no clock.** It is given time with each frame and says when it next needs waking (`nextDeadline`) for a hold or a
  pending tap. The runtime sets one timer for that moment. Nothing polls while the trackpad is untouched, with one exception: while the click filter is
  installed it checks once a minute that TouchDeck still has access, because a filter without access can hold up all input.
- **Distances are millimetres.** The pad reports its own size, so a 3 mm slide is 3 mm on every Mac.
- **One coordinate system.** 0 to 1 from the top left, as on screen. The provider flips Apple's bottom-left origin at the border.

## Zones and conflicts

A zone is a rectangle with a list of gestures; each gesture has a trigger, held keys, a finger count and an action. When zones overlap, every zone
under the finger is a candidate and each trigger goes to the first one that has it. "First" is the smaller zone, or the one higher in the list, as
the person prefers. So a corner that only has a double tap does not block the edge slide beneath it.

## Actions

`ActionCatalog` is data: identifier, name, description, symbol, category, style, settings, permissions. `ActionRegistry` pairs each entry with the
code that runs it and with an availability check. The gesture code never names an action, and the editor builds its forms from the catalogue.

| Style | Driven by | Example |
|---|---|---|
| `level` | slides; a 0 to 1 value with the person's own limits | volume |
| `scrub` | slides; relative, with a beginning and an end | seeking, scrolling, the app switcher |
| `step` | slides; one call per few millimetres | undo and redo, tabs |
| `command` | taps, holds, swipes | lock screen |

To add an action: add a descriptor to `ActionCatalog`, implement the protocol for its style in `TouchDeckSystem`, and register it in
`SystemServices.register(into:)`. Registration fails if the style does not match, and a test checks that every catalogue entry is registered with a description.

## Profiles

`Configuration` holds the zones used everywhere and the profiles. A profile stores a `ZoneChange` per shared zone with only the parts that differ,
plus zones of its own. Moving a shared edge therefore moves it in every profile that did not move it itself. `FrontmostApp` follows
`NSWorkspace` notifications and matches bundle identifiers; window titles are never used.

## Media

There is no public way to seek every video in every app. `MediaRouter` asks a list of integrations, each of which declares what it can do
(play, skip, read the position, seek, change speed). It prefers the app in front, then whatever is playing, and falls back to media keys. What cannot be
done is said on the HUD rather than pretended.

## Private APIs

Each is loaded by name when first needed, checked, and kept in one file. If a symbol is gone, the feature reports itself unavailable and the rest runs.

| Framework | For | If it disappears |
|---|---|---|
| MultitouchSupport | finger positions for the whole Mac; the firm haptic setting | gestures stop; `WindowTouchProvider` still shows touches inside TouchDeck's window |
| DisplayServices | built-in display brightness | the action reports unavailable |
| CoreBrightness | keyboard light | the action reports unavailable |
| login.framework | locking at once | ⌃⌘Q through Accessibility |
| HIServices, SkyLight | Mission Control, reading the person's system shortcuts | documented defaults and key presses |
| MediaRemote | play, pause and skip in players without a script | media keys |

## Storage

`ConfigurationStore` writes readable JSON atomically and keeps the previous version. A damaged file is set aside, the backup is used, and the Overview says
so. A file from a newer version is set aside untouched. Approvals for commands, shortcuts, links and projects are kept as fingerprints in the app's preferences, so they never
travel with an export.

## Threads

| Work | Where |
|---|---|
| Touch frames, recognition, pointer hold | the framework's callback thread, one frame at a time, behind a lock |
| Click filter | its own thread, so a busy interface cannot delay clicks |
| Actions, HUD, interface, settings | main actor |
| AppleScript, shell commands, Shortcuts | their own serial queues |

## Choices made on the way

- **AppKit windows around SwiftUI views**, instead of the SwiftUI app lifecycle. Windows are created when opened and released when closed, which keeps a
  background utility small.
- **`NSStatusItem` with a plain menu.** Built when opened, native in every way, free while closed.
- **Swift 6 language mode everywhere**, with a Swift 5 fallback in the build script for future SDKs whose annotations are stricter.
- **TouchDeck keeps macOS from napping it** while it is on. Otherwise a hold or a double tap could be recognised late once its window is closed. The Mac itself may still sleep.
- **No plugin loading.** Third-party code inside an app that holds Accessibility would be a poor trade. Shell commands and Shortcuts are the way to extend it.
