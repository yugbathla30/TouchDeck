# Architecture

TouchDeck is a menu bar app for macOS 14 and later on Apple silicon, written in Swift 6 with no third-party code. This document covers the parts, the rules between
them, how a touch becomes an action, what the app depends on, and how it is packaged.

1. [Overview](#1-overview)
2. [Modules and their boundaries](#2-modules-and-their-boundaries)
3. [Components](#3-components)
4. [Data flow](#4-data-flow)
5. [Zones and conflicts](#5-zones-and-conflicts)
6. [Actions](#6-actions)
7. [Profiles and storage](#7-profiles-and-storage)
8. [Media](#8-media)
9. [Threads](#9-threads)
10. [Dependencies](#10-dependencies)
11. [Packaging and releases](#11-packaging-and-releases)
12. [Tests](#12-tests)
13. [Decisions](#13-decisions)

## 1. Overview

Everything worth testing runs without a Mac, and everything private or fragile sits behind one small file.

```mermaid
flowchart LR
    finger([Finger]) --> input[Trackpad input]
    input --> engine[Gesture engine]
    engine --> runner[Action runner]
    runner --> mac([Brightness, volume, media, keys, windows])
    runner --> hud[HUD and haptics]
    studio[Studio and settings] --> setup[(Setup.json)]
    setup --> engine
    front[App in front] --> engine
```

## 2. Modules and their boundaries

```mermaid
flowchart TD
    app["TouchDeck<br/>windows, menu bar, HUD, diagnostics"]
    system["TouchDeckSystem<br/>trackpad, pointer, displays, audio, media, keys"]
    core["TouchDeckCore<br/>zones, gestures, actions, profiles, storage"]
    c["CMultitouch<br/>layout of one touch record"]
    coreTests["TouchDeckCoreTests"]
    systemTests["TouchDeckSystemTests"]
    app --> system
    app --> core
    system --> core
    system --> c
    coreTests -.-> core
    systemTests -.-> system
```

| Module | May use | Must not |
|---|---|---|
| `TouchDeckCore` | Foundation | import an Apple interface framework, read a clock, start a timer or touch hardware. It builds and is tested on Linux as well |
| `CMultitouch` | C types | link against the private framework. It is one header, with a check that a record is 96 bytes |
| `TouchDeckSystem` | AppKit, CoreGraphics, CoreAudio, IOKit and other system frameworks | draw interface or know about windows of the app |
| `TouchDeck` | SwiftUI, AppKit and the modules above | call a private API or name a touch record |

`Package.swift` enforces the direction. On Linux it defines only `TouchDeckCore` and its tests.

The modules meet at these protocols and closures:

| Boundary | Defined in | Implemented in |
|---|---|---|
| `TrackpadInputProvider`: a source of touch frames | Core | System: `MultitouchProvider`, `WindowTouchProvider` |
| `LevelAction`, `ScrubAction`, `StepAction`, `CommandAction` | Core | System |
| `FeedbackPresenting` | Core | App: `AppModel` |
| `HapticPlaying` | Core | System: `Haptics` |
| `MediaIntegration`: one way of talking to a player | System | System |
| `confirm`, `needsApproval`, `onMissingPermission` | Core: `ActionRunner` | App |

## 3. Components

```mermaid
flowchart TB
    subgraph App[TouchDeck]
        delegate[AppDelegate] --> model[AppModel]
        model --> views[Overview, Studio, Actions, Profiles, Settings]
        model --> hud[HUDController]
        menu[StatusMenu] --> model
    end
    subgraph System[TouchDeckSystem]
        runtime[GestureRuntime]
        provider[MultitouchProvider]
        hold[PointerHold]
        guard[ClickGuard]
        services[SystemServices]
        runtime --> provider
        runtime --> hold
        runtime --> guard
    end
    subgraph Core[TouchDeckCore]
        engine[GestureEngine]
        runner[ActionRunner]
        registry[ActionRegistry]
        catalog[ActionCatalog]
        store[ConfigurationStore]
        runner --> registry
    end
    model --> runtime
    model --> runner
    model --> store
    model --> services
    runtime --> engine
    services -- registers actions --> registry
    services --> catalog
```

| Component | Does |
|---|---|
| `AppModel` | owns the setup, its undo and its saving; passes zones to the runtime and events to the runner |
| `GestureRuntime` | runs the engine behind a lock, sets its one timer, holds the pointer, hands events to the main thread |
| `MultitouchProvider` | finds trackpads, starts and stops them around sleep, reconnection and user switching, checks each record, turns it into a `TouchFrame` |
| `GestureEngine` | decides what a touch is. A plain value: frames in, events out |
| `PalmFilter`, `SlideShaper` | tell palms from fingertips; turn raw travel into travel with sensitivity, acceleration and a dead zone |
| `PointerHold` | keeps the pointer where it was, and always lets go: at the lift, after a second without frames, and when the app quits |
| `ClickGuard` | drops the click macOS makes from a tap that TouchDeck used. Exists only when a zone needs it and Accessibility is allowed |
| `SystemServices` | creates everything that touches macOS and registers the 49 actions |
| `PermissionCenter` | knows what is allowed without asking, and asks only when told to |
| `HUDController` | shows what a gesture did in a panel that ignores the pointer and never takes the keyboard |
| `Diagnostics`, `LiveReport` | the self-test, the pictures of every screen, and the live measurements |

## 4. Data flow

```mermaid
sequenceDiagram
    participant T as Trackpad
    participant P as MultitouchProvider
    participant R as GestureRuntime
    participant E as GestureEngine
    participant M as Main thread
    participant A as ActionRunner
    participant S as System action
    T->>P: contact records
    P->>R: TouchFrame
    R->>E: process(frame)
    E-->>R: events, often none
    Note over R: holds the pointer on "began"
    opt there are events
        R->>M: events
        M->>A: handle(event)
        A->>S: setLevel, move, step or run
        S-->>A: Feedback
        A-->>M: HUD and haptic tick
    end
    Note over R,E: one timer wakes the engine for a hold or a pending tap
```

The state of one touch in the engine:

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> ignored: lands outside every zone, or is a palm
    idle --> considering: lands in a zone
    considering --> active: slide or swipe recognised
    considering --> spent: hold recognised
    considering --> idle: tap, fires at the lift
    considering --> ignored: wrong direction, too slow, typing, extra finger
    active --> spent: swipe long enough
    active --> ignored: cancelled
    active --> idle: lift
    spent --> idle: lift
    ignored --> idle: every finger lifted
```

- **Ordinary pointing never reaches the main thread.** A touch is judged once, where its first finger lands. Outside every zone it is ignored until all fingers lift.
- **The engine has no clock.** It is given time with each frame and says when it next needs waking (`nextDeadline`). Nothing polls while the trackpad is untouched, with one
  exception: while the click filter is installed it checks once a minute that TouchDeck still has access, because a filter without access can hold up all input.
- **Distances are millimetres.** The trackpad reports its own size, so a 3 mm slide is 3 mm on every Mac.
- **One coordinate system.** 0 to 1 from the top left, as on screen. The provider flips Apple's bottom-left origin at the border.
- **Nothing is stored.** Frames live in memory for as long as they are being judged. See `PRIVACY.md`.

## 5. Zones and conflicts

A zone is a rectangle with a list of gestures. Each gesture has a trigger, held keys, a finger count and an action.

```mermaid
flowchart TD
    land[First finger lands] --> inside{In a zone or an edge's corner?}
    inside -- no --> leave[Left to macOS]
    inside -- yes --> list["Candidates: zones under the finger, then edges that end near this corner"]
    list --> move{What does the finger do?}
    move -- slides --> axis[First candidate with a slide along that axis]
    move -- taps or rests --> still[First candidate with that tap or hold]
    axis --> keys{Fitting keys, not typing, no click?}
    still --> keys
    keys -- yes --> go[The gesture begins]
    keys -- no --> leave
```

- "First" is the smaller zone, or the one higher in the list, as the person prefers. A corner that only has a double tap does not block the edge slide beneath it.
- **Corners lend themselves to edges.** People start a slide along an edge from the very corner. An edge zone therefore also accepts slides along its own axis that start up to
  14 mm beyond its end. Taps in the corner still belong to the zone drawn there.

## 6. Actions

`ActionCatalog` is data: identifier, name, description, symbol, category, style, settings, permissions. `ActionRegistry` pairs each entry with the code that runs it and with an
availability check. The gesture code never names an action, and the editor builds its forms from the catalogue.

| Style | Driven by | Example |
|---|---|---|
| `level` | slides; a 0 to 1 value with the person's own limits | volume |
| `scrub` | slides; relative, with a beginning and an end | seeking, scrolling, the app switcher |
| `step` | slides; one call per few millimetres | undo and redo, tabs |
| `command` | taps, holds, swipes | lock screen |

To add an action: add a descriptor to `ActionCatalog`, implement the protocol for its style in `TouchDeckSystem`, and register it in
`SystemServices.register(into:)`. Registration fails if the style does not match, and a test checks that every catalogue entry is registered with a description.

## 7. Profiles and storage

```mermaid
flowchart LR
    everywhere[Zones used everywhere] --> resolve[Resolve]
    changes["Profile: only what differs"] --> resolve
    own["Profile: zones of its own"] --> resolve
    front[App in front] --> resolve
    resolve --> active[Zones the engine uses]
```

`Configuration` holds the zones used everywhere and the profiles. A profile stores a `ZoneChange` per shared zone with only the parts that differ,
plus zones of its own. Moving a shared edge therefore moves it in every profile that did not move it itself. `FrontmostApp` follows
`NSWorkspace` notifications and matches bundle identifiers; window titles are never used.

`ConfigurationStore` writes readable JSON atomically and keeps the previous version. A damaged file is set aside, the backup is used, and the Overview says
so. A file from a newer version is set aside untouched. Approvals for commands, shortcuts, links and projects are kept as fingerprints in the app's preferences, so they never
travel with an export.

## 8. Media

There is no public way to seek every video in every app. `MediaRouter` asks a list of integrations, each of which declares what it can do.

```mermaid
flowchart TD
    slide[Slide on the media edge] --> router[MediaRouter]
    router --> pick{Which player?}
    pick -- in front, else playing --> script["PlayerIntegration<br/>Spotify, Music, QuickTime Player, VLC"]
    pick -- browser --> page["BrowserIntegration<br/>the video in the page"]
    pick -- any other --> now["SystemNowPlaying<br/>if macOS shares it"]
    now -- closed --> keys[Media keys: play, pause, skip]
```

What cannot be done is said on the HUD rather than pretended. `README.md` has the table of players.

## 9. Threads

| Work | Where |
|---|---|
| Touch frames, recognition, pointer hold | the framework's callback thread, one frame at a time, behind a lock |
| Click filter | its own thread, so a busy interface cannot delay clicks |
| Actions, HUD, interface, settings | main actor |
| AppleScript, shell commands, Shortcuts | their own serial queues |
| Brightness and volume writes | `LatestWriter`: a queue each, at most 60 writes a second, the newest value wins |

## 10. Dependencies

**No packages.** Everything comes with macOS. The build needs Xcode 16 or later, or its command line tools.

| Public framework | For |
|---|---|
| SwiftUI, AppKit, Observation | interface, windows, menu bar, haptics |
| CoreGraphics, Carbon key codes | pointer, event tap, key presses |
| CoreAudio, AudioToolbox | volume, mute, output devices |
| IOKit | trackpads coming and going, permission checks |
| ApplicationServices | Accessibility: windows and permission |
| ServiceManagement | open at login |
| CryptoKit | fingerprints of approved commands |

**Private APIs.** Each is loaded by name when first needed, checked, and kept in one file. If a symbol is gone, the feature reports itself unavailable and the rest runs.

| Framework | For | If it disappears |
|---|---|---|
| MultitouchSupport | finger positions for the whole Mac | gestures stop; `WindowTouchProvider` still shows touches inside TouchDeck's window |
| DisplayServices | built-in display brightness | the action reports unavailable |
| CoreBrightness | keyboard light | the action reports unavailable |
| login.framework | locking at once | ⌃⌘Q through Accessibility |
| ApplicationServices, CoreGraphics (undocumented functions) | Mission Control; reading the person's system shortcuts | documented defaults and key presses |
| MediaRemote | play, pause and skip in players without a script | media keys |
| TCC | telling "never asked" from "refused", without asking | the public checks |

## 11. Packaging and releases

```mermaid
flowchart TD
    src[Sources, Info.plist, icon, entitlements] --> build["Scripts/build-app.sh<br/>swift build -c release"]
    build --> bundle[build/TouchDeck.app]
    bundle --> sign{Certificate?}
    sign -- none --> adhoc[Ad hoc signature]
    sign -- Developer ID --> devid[Signature with time stamp]
    adhoc --> dmg["Scripts/package-dmg.sh<br/>app, Applications link, window layout"]
    devid --> dmg
    dmg --> check[hdiutil verify]
    check --> notary{Notary profile?}
    notary -- yes --> staple[Notarise and staple]
    notary -- no --> sum[SHA-256 file]
    staple --> sum
    sum --> dist[dist/TouchDeck-version.dmg]
```

A release is made by pushing a tag:

```mermaid
sequenceDiagram
    participant D as Maintainer
    participant G as GitHub
    participant W as release.yml on macOS
    D->>G: push tag v1.0.0
    G->>W: start
    W->>W: compare the tag with Info.plist
    W->>W: core tests
    W->>W: package-dmg.sh
    W->>G: draft release with the disk image and its checksum
    D->>G: read it over and publish
```

- **`Info.plist` holds the version.** The disk image's name and the tag check both come from it.
- **The app runs hardened, with one entitlement**, for sending Apple events to players. It is not sandboxed: reading the trackpad for the whole Mac is not possible from a sandbox.
- **`package-dmg.sh` refuses an Apple Development signature.** That certificate's name often holds a phone number or an email address, and anyone can read it from the app.
- **Without a Developer ID the app is not notarised**, and macOS asks people to allow it once. Setting `SIGN_IDENTITY` and `NOTARY_PROFILE` closes that gap without other changes.
- **`Scripts/cross-build`** builds and packs the same app on Linux against the macOS SDK. It is a second route, for a machine without Xcode.
- **`website`** holds touchdeck.vercel.app: plain HTML, CSS and one script, no build step. Vercel publishes it from `main`. `/download` looks up the newest release, so it needs no edit when
  a version comes out; the version number in `index.html` does.
- `ci.yml` runs the core tests and a build for every push to `main` and every pull request.

## 12. Tests

| Layer | How | Where it runs |
|---|---|---|
| Engine, runner, setup | synthetic frames, a seeded random test, and touches recorded on a real trackpad | macOS and Linux |
| System code | `TouchDeckSystemTests`, which change nothing and ask for nothing | a Mac |
| Integrations | `--self-test`, which moves levels and puts them back | a Mac |
| Interface | `--render`, which draws every screen | a Mac |
| The whole app | `Live Check.command`, with a finger | a MacBook |

`TESTING.md` has the results, and says what has not been tried.

## 13. Decisions

- **AppKit windows around SwiftUI views**, instead of the SwiftUI app lifecycle. Windows are created when opened and released when closed, which keeps a
  background utility small.
- **`NSStatusItem` with a plain menu.** Built when opened, native in every way, free while closed.
- **Swift 6 language mode everywhere**, with a Swift 5 fallback in the build script for future SDKs whose annotations are stricter.
- **TouchDeck keeps macOS from napping it** while it is on. Otherwise a hold or a double tap could be recognised late once its window is closed. The Mac itself may still sleep.
- **No plugin loading.** Third-party code inside an app that holds Accessibility would be a poor trade. Shell commands and Shortcuts are the way to extend it.
