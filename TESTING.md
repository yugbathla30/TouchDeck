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
| `Verify TouchDeck.command` | all of the above, plus the trackpad test, a native build, and CPU and memory while idle, sliding and pointing |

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

## On the Mac

See `verification/results` for the raw logs of each run.

