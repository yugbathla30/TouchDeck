# Testing

Three kinds of evidence are kept apart on purpose:

- **Simulated:** gestures made of synthetic touch frames, run for real by the test suite.
- **Compiled:** the whole app, built for Apple silicon against Apple's SDK. Proves the code is valid, not that it behaves.
- **On the Mac:** run on a real MacBook. Nothing is called working without this.

## How to run the checks

| Command | What it does |
|---|---|
| `swift test` | unit tests; on a Mac also the system tests, which change nothing and ask for nothing |
| `TouchDeck.app/Contents/MacOS/TouchDeck --self-test <folder>` | moves brightness, volume and the keyboard light a little and puts them back; checks players, shortcuts, private functions and permissions; writes `self-test.md` |
| `TouchDeck.app/Contents/MacOS/TouchDeck --render <folder>` | draws every screen in light and dark to PNG files |
| `Live Check.command` | runs the real app while you slide on both edges, point and rest; asks what you saw; records gestures, ignored touches, delay, CPU and memory |
| `Verify TouchDeck.command` | all of the above, plus the trackpad test and a native build |

## Unit tests (simulated)

Run with Swift 6.1.3 in Swift 6 language mode.

| Area | Covers |
|---|---|
| Gesture engine | all four edges, corners over edges, both overlap rules, activation distance and straightness, tap against double tap timing, holds, rest then slide, swipes, held keys, finger counts, reversal, limits, curves, dead zones, changes to the setup in the middle of a gesture |
| Accidental touches | palms by width and by length, a palm beside a working finger, typing, a second finger, physical clicks, touches that start elsewhere, implausible jumps, gaps and clocks that run backwards |
| Invariants | a seeded random test of long touch sequences: every `began` has exactly one `ended` or `cancelled`, and nothing moves after the end |
| Action runner | full range in one slide, limits, haptic ticks, steps with remainders, scrubs that always end, missing permission, actions that must ask first |
| Setup | profile matching, inheritance, storing only differences, switching off in one app, repair of damaged values, saving, backup, damaged and newer files, import warnings |
| Catalogue | unique identifiers, full descriptions, default gestures their actions accept, and that a fresh setup asks for no permission |

To check that the engine tests can fail, 29 mistakes were planted one at a time in a copy of the engine. The tests caught all 29.

## Recorded touches

`Tests/TouchDeckCoreTests/Fixtures/macbook-air-m4.json` holds touches recorded on a MacBook Air by the trackpad test. The suite replays them through the engine. This
is how two faults were found that synthetic touches had missed: slides that began in a bottom corner were ignored, and one firm slide was taken for a palm.

## The disk image

`TouchDeck-1.0.0.dmg`, packed with `Scripts/cross-build/make-dmg.sh`: the file system passes `fsck.hfsplus`, the app inside is identical to the build, its executable bit and
the Applications link are in place. **Not yet done:** opening it in Finder, launching the app from it, and running `Scripts/package-dmg.sh` or the GitHub workflows.

## On the Mac

24 December 2026, MacBook Air M4 (Mac16,13), macOS 26.6.2, Xcode 27.2, Swift 6.4.2. The raw logs stay on that Mac, because they name its signing certificate.

| Checked | Result |
|---|---|
| Native build, signed with an Apple Development certificate | ok |
| Unit tests (141 at the time) and 9 system tests | all passed |
| Raw contacts for the whole Mac, with Terminal in front and Accessibility not granted | yes, 125 frames a second; trackpad 142.7 × 85.1 mm |
| Holding the pointer from the background | detaching alone does nothing (it drifted up to 708 points); putting it back works (1 point at most); both together 0 points |
| Display brightness, keyboard brightness, volume, mute | changed, read back and restored |
| Private functions TouchDeck looks for | all 7 present |
| Now playing | read a paused Spotify track |
| Ticks through AppKit | felt |
| Ticks through the private motor calls | calls succeed, nothing felt; removed |
| Every screen in light and dark | 34 pictures drawn and looked at |
| Idle for 60 s | no measurable CPU time (resolution 10 ms), 12 MB |

Not valid: the CPU figure for sliding in that run was zero, and it did not record whether any gesture arrived. `Live Check.command` replaces it.

**Not yet tried on the Mac:** the finished app acting on a real slide, the corner and palm fixes, media scrubbing in any player, anything that needs Accessibility, sleep and
wake, several displays, several days of use.
