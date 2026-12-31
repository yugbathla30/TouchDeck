<div align="center">

<!-- Demo recording: docs/CAPTURES.md, number 1. When docs/assets/demo.gif exists, put it under the banner:
<img src="docs/assets/demo.gif" width="860" alt="A finger slides up the left edge of a MacBook trackpad and the display gets brighter">
-->

<img src="docs/assets/banner.svg" width="100%" alt="TouchDeck: your trackpad has edges, put them to work. A finger slides up the left edge of a trackpad and a brightness level follows it.">

### Turn any part of your MacBook trackpad into a control.

[![Latest release](https://img.shields.io/github/v/release/yugbathla30/TouchDeck?label=download&color=E8890C)](https://github.com/yugbathla30/TouchDeck/releases/latest)
[![macOS 14 or later](https://img.shields.io/badge/macOS-14%2B-1E1F22?logo=apple)](#set-up-and-use-touchdeck)
[![Apple silicon](https://img.shields.io/badge/Mac-Apple%20silicon-1E1F22)](#set-up-and-use-touchdeck)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](#build-from-source)
[![CI](https://github.com/yugbathla30/TouchDeck/actions/workflows/ci.yml/badge.svg)](https://github.com/yugbathla30/TouchDeck/actions/workflows/ci.yml)
[![License: all rights reserved](https://img.shields.io/badge/license-all%20rights%20reserved-5B5E66)](LICENSE)

**[Download for Mac](https://github.com/yugbathla30/TouchDeck/releases/latest)** ·
[Website](https://touchdeck.vercel.app) ·
[Set up and use](#set-up-and-use-touchdeck) ·
[Features](#features) ·
[Permissions](#permissions) ·
[How it reads your fingers](#how-it-reads-your-fingers) ·
[Architecture](#architecture) ·
[Build](#build-from-source) ·
[Troubleshooting](#troubleshooting)

</div>

---

TouchDeck is a native macOS menu bar app that gives your trackpad a second job. Slide along the left edge and the display gets brighter. Slide along the right and the
volume follows. Draw a zone of your own, give it an action, and it is there in every app, without a key to remember and without moving the pointer.

- **Zones where you want them.** Draw a control anywhere on the pad, at the size that suits your hand. Not only the four edges.
- **Works the moment you open it.** Brightness, volume, mute and the keyboard light need no permission at all.
- **Follows your finger.** Levels move with every millimetre, and the pointer stays exactly where you left it.
- **Knows the app in front.** An edge can zoom in your editor, scrub in your browser and scroll in your terminal.
- **Stays on your Mac.** No account, no analytics, no network requests of its own.

## Set up and use TouchDeck

Five minutes from download to your own zone. You need macOS 14 or later and a Mac with Apple silicon.

### 1. Install it

![Setup in four steps: open the disk image, drag to Applications, choose Open Anyway, slide](docs/assets/setup.svg)

1. **[Download the latest disk image](https://github.com/yugbathla30/TouchDeck/releases/latest)**, the file ending in `.dmg`, and open it.
2. Drag **TouchDeck** onto **Applications**.
3. Open TouchDeck from Applications. The first time, macOS blocks it, as it does every app that is not notarised by Apple. Close the message, go to **System Settings, Privacy &
   Security**, scroll down to the line about TouchDeck and choose **Open Anyway**. You do this once.

<!-- Gatekeeper picture: docs/CAPTURES.md, number 5. When docs/assets/open-anyway.png exists, uncomment:
<p align="center"><img src="docs/assets/open-anyway.png" width="620" alt="System Settings, Privacy and Security, with the Open Anyway button beside TouchDeck"></p>
-->

### 2. Choose your edges

A short introduction opens by itself. It shows what each edge does, and then lets you choose. Leave the first three on to start with. Nothing asks for a permission yet.

<table>
<tr>
<td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/assets/setup-1-dark.png"><img src="docs/assets/setup-1-light.png" alt="Introduction, step 1: a trackpad with display brightness on the left edge, volume on the right and scrub media along the bottom"></picture></td>
<td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/assets/setup-2-dark.png"><img src="docs/assets/setup-2-light.png" alt="Introduction, step 2: switches for the left, right, bottom and top edge"></picture></td>
</tr>
<tr><td align="center"><sub>What each edge does</sub></td><td align="center"><sub>Choose what to switch on</sub></td></tr>
</table>

### 3. Try your first slides

Put **one finger** on the very edge of the trackpad and slide. A small panel on the screen shows the level.

1. **Left edge,** up and down: the display gets brighter and darker.
2. **Right edge,** up and down: the volume changes. Tap twice to mute.
3. **Bottom edge,** left and right: scrubs the song or video that is playing. Tap twice to play or pause. The first time, macOS asks whether TouchDeck may control the player. Choose **Allow**.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/assets/try-dark.png"><img src="docs/assets/try-light.png" width="560" alt="Introduction, step 3: a trackpad with its three edges and a list of slides to try"></picture></p>
<p align="center"><sub>Each line gets a tick when your slide has worked.</sub></p>

For small changes, **rest your finger for a moment before you slide**. Everything then moves four times slower.

On the last page, switch on **Open TouchDeck at login**. From now on TouchDeck lives in the menu bar at the top of the screen.

### 4. Change what an edge does

Click the TouchDeck icon in the menu bar and choose **Trackpad Studio**.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/assets/studio-dark.png"><img src="docs/assets/studio-light.png" alt="Trackpad Studio: a drawing of the trackpad with the left edge selected, and its gestures, sensitivity and acceleration beside it"></picture></p>

1. **Click a zone** on the trackpad picture. Its gestures appear on the right.
2. **Click a gesture** to change its trigger, its keys or its action.
3. **Adjust it** with Sensitivity and Acceleration, or drag the round handles to change its size.
4. Press **Test** to see your finger live. Changes save themselves, and <kbd>⌘</kbd><kbd>Z</kbd> takes them back.

### 5. Draw a zone of your own

![A zone of your own in three steps: drag on empty glass, add a gesture, choose the action](docs/assets/own-zone.svg)

1. In Trackpad Studio, **drag across an empty part** of the trackpad picture.
2. On the right, choose **Add** and pick a gesture. **Double tap** is a good one away from the edges, where you also move the pointer.
3. Click the **Action** button and choose what it should do, for example **Mission Control**.
4. Tap twice in that spot on your real trackpad.

If an action shows **Allow**, it needs a macOS permission. Press it, switch TouchDeck on in System Settings, and come back. [Permissions](#permissions) says what each one is for.

### 6. Give an app its own controls

Open **App Profiles** and add a ready-made one, such as Browsers or VS Code, or choose **Add App** for any other. **Edit Zones** then opens the Studio for that app only. The profile takes over
whenever the app is in front.

### Good to know

| To do this | Go here |
|---|---|
| Pause everything | Menu bar icon, **Turn TouchDeck Off** |
| Make slides react sooner or later | Settings, Trackpad, **Recognise slides** |
| Move or hide the on-screen panel | Settings, Feedback |
| Take your setup to another Mac | Settings, Setup file, **Export**, then open the `.touchdeck` file there |
| See the introduction again | Settings, About, **Show the Introduction** |

A slide does nothing, or macOS will not open the app? See [Troubleshooting](#troubleshooting).

<details>
<summary><b>Check the download, or remove TouchDeck</b></summary>
<br>

Download the `.sha256` file from the same release into the same folder, then:

```sh
cd ~/Downloads && shasum -a 256 -c TouchDeck-*.dmg.sha256
```

To remove TouchDeck, switch off "Open at login" in its Settings, quit it and delete the app. Its settings go with:

```sh
rm -r ~/Library/Application\ Support/TouchDeck
defaults delete com.yug.TouchDeck
```

</details>

## Features

### Ready from the first minute

![The default zones on a trackpad, drawn to scale, with one custom zone](docs/assets/zones.svg)

| Where | Gesture | What it does |
|---|---|---|
| Left edge | Slide | Display brightness |
| | Hold <kbd>⌥</kbd> and slide | Keyboard light |
| Right edge | Slide | Volume |
| | Double tap | Mute |
| Bottom edge | Slide | Scrub the song or video that is playing |
| | Double tap | Play or pause |
| | Hold <kbd>⌥</kbd> and slide | Next or previous track |
| Top strip | Tap a cell, or hold for Lock | Screenshot, Mission Control, Spotlight, Lock. Switch it on when you want it |

**Rest your finger before you slide** and brightness, volume and scrubbing run at a quarter of their speed, for the last few percent or the exact second.

### Gestures

| Gesture | Behaviour |
|---|---|
| Slide up and down, or left and right | The action follows your finger |
| Rest, then slide | The same, four times finer, or an action of its own |
| Swipe up, down, left or right | One action per swipe |
| Tap, double tap, hold | One action |

Every gesture works with one or two fingers and with any combination of <kbd>fn</kbd> <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd>, so a single zone can hold many controls.

### Trackpad Studio

- Draw, move and resize zones on a picture of your own trackpad, with snapping. Add the top strip or four corners in one click.
- Tune each zone: sensitivity from 0.25× to 3×, acceleration, dead zone, direction, and the lowest and highest level a slide may reach.
- **Test** shows your fingers live and says why a touch was left alone.
- Every change can be undone.

<!-- Zone drawing recording: docs/CAPTURES.md, number 2. When docs/assets/draw-a-zone.gif exists, uncomment:
<p align="center"><img src="docs/assets/draw-a-zone.gif" width="760" alt="Dragging on the empty middle of the trackpad picture draws a new zone, which then gets an action"></p>
-->

### 49 actions

| Group | Actions |
|---|---|
| **System** | Display brightness, keyboard light, volume, a fixed brightness or volume, mute, lock, display off, sleep, Do Not Disturb, Spotlight, emoji, System Settings |
| **Media** | Scrub, play or pause, next and previous, skip by seconds, playback speed |
| **Screenshots** | Area, display, front window, the macOS capture bar, screen recording |
| **Windows and spaces** | Mission Control, windows of the app, desktop, move between spaces, app switcher, minimise, fill, left and right half |
| **Apps and text** | Any keyboard shortcut or two-part shortcut, a shortcut for each direction, undo and redo, zoom, tabs, scrolling, open an app or link, paste text, clipboard history, your own shortcuts from the Shortcuts app |
| **Developer** | A terminal in any folder, a project in your editor, any shell command |

<details>
<summary><b>What scrubbing can do in each player</b></summary>
<br>

| Player | Slide along the edge | Allow once |
|---|---|---|
| Spotify, Music, TV, QuickTime Player, VLC | Moves to the exact position | Automation |
| Safari, Chrome, Brave, Edge, Arc | Moves the video in the page | Automation, and "Allow JavaScript from Apple Events" in the browser |
| Netflix and other players that hold their position | Steps with the arrow keys | Accessibility |

In Safari the browser setting is under Settings, Developer. In Chrome and its relatives it is under View, Developer.

</details>

### Profiles for your apps

A profile changes zones while a certain app is in front. It stores only what differs, so moving an edge once moves it everywhere. Five are ready to add:

| Profile | For | What changes |
|---|---|---|
| **Browsers** | Safari, Chrome, Arc, Brave, Edge, Firefox | Tabs, reopen tab and screenshot along the top, new tab in the corner |
| **VS Code** | VS Code, VS Code Insiders, Cursor | Zoom left, scroll right, Save, Format, Terminal and Commands along the top, run tests in the corner |
| **Terminal** | Terminal, iTerm2, Ghostty, Warp | Scrollback on the right, tabs along the top, a command you type often |
| **Figma** | Figma | Zoom left, scroll right, undo and redo at the bottom, tools along the top |
| **Video editors** | Final Cut Pro, iMovie, Premiere Pro, DaVinci Resolve | Frames at the bottom, zoom left, J K L playback on the right |

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/profile-dark.png">
  <img src="docs/assets/profile-light.png" alt="The VS Code profile in Trackpad Studio: zoom on the left edge, scrolling on the right, and Save, Format, Terminal and Commands along the top">
</picture>
<br><br>
<sub>The VS Code profile. Everything you did not change keeps following your main setup.</sub>
</p>

<details>
<summary><b>More of the app</b></summary>
<br>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/actions-dark.png">
  <img src="docs/assets/actions-light.png" alt="The Actions page: the list of actions on the left, and on the right what display brightness works with and which zone uses it">
</picture>
<br><br>
<sub>Every action, what it works with, and which zones use it.</sub>
</p>

<!-- Feedback panel picture: docs/CAPTURES.md, number 3. When docs/assets/hud.png exists, uncomment:
<p align="center"><img src="docs/assets/hud.png" width="420" alt="The small on-screen panel showing brightness at 62 percent"></p>
-->
<!-- Settings picture: docs/CAPTURES.md, number 4. When docs/assets/settings.png exists, uncomment:
<p align="center"><img src="docs/assets/settings.png" width="760" alt="TouchDeck settings: recognition speed, palms, overlapping zones and feedback"></p>
-->

</details>

## Permissions

TouchDeck asks for nothing when it starts. A permission comes up only when you choose something that needs it, and the app says what for.

| Permission | What it unlocks |
|---|---|
| **None** | Reading the trackpad, brightness, keyboard light, volume, mute, lock, sleep, Mission Control, opening apps and links, Shortcuts, shell commands, haptic ticks, holding the pointer still |
| **Accessibility** | Keyboard shortcuts, scrolling, window moves, tabs, zoom, undo, pasting text, Spotlight, and keeping a zone tap from also clicking |
| **Automation**, once per player | Reading and moving the position in Spotify, Music, Safari and the other players above |
| **Screen Recording** | A picture of the front window, and recording the display |

Input Monitoring is never used. TouchDeck asks macOS how long ago a key was pressed, and never learns which one.

<!-- Permissions picture: docs/CAPTURES.md, number 6. When docs/assets/permissions.png exists, uncomment:
<p align="center"><img src="docs/assets/permissions.png" width="760" alt="The permissions section of TouchDeck settings, each with its reason and its state"></p>
-->

**To allow Accessibility:** choose an action that needs it, press **Allow** in TouchDeck, and switch TouchDeck on in System Settings, Privacy & Security, Accessibility. On macOS
27.3 and later, add TouchDeck there with **+** and allow it for all apps.

## How it reads your fingers

TouchDeck works from raw finger contacts, the way the trackpad itself sees them, and not from pointer movement. That is why it can tell an edge slide from pointing, and a
fingertip from a palm.

```mermaid
flowchart TB
    pad([Trackpad]) -->|"about 125 frames a second"| read["Read, check and map<br/>position from 0 to 1, size in mm"]
    read --> palm[Palm filter]
    palm --> hit{In a zone?}
    hit -- no --> mac([Left to macOS])
    hit -- yes --> judge{"Slide, swipe,<br/>tap or hold?"}
    keys["Time since the last key and click,<br/>modifier keys held"] --> judge
    judge -- none of these --> mac
    judge -- yes --> shape["Dead zone, acceleration, sensitivity"]
    shape --> act([Brightness, volume, media, keys])
    shape --> hud([On-screen panel and haptic tick])
```

### Inputs

| Source | What TouchDeck takes from it | API |
|---|---|---|
| Trackpad contacts | For each finger: identity, state, position, and the long and short axis of its footprint in millimetres | `MultitouchSupport` |
| Trackpad size | Real width and height, so distances are millimetres on every Mac | `MTDeviceGetSensorSurfaceDimensions` |
| Keyboard and clicks | Seconds since the last one, and which modifier keys are held | `CGEventSource` |
| App in front | Its identifier, to choose the profile | `NSWorkspace` |
| Trackpads, sleep, user switching | When to stop and start listening | `IOKit`, `NSWorkspace` |
| Clicks and scrolling, only if a zone needs it and Accessibility is allowed | Whether macOS made this click from a tap TouchDeck used | `CGEventTap` |

Force, sound and camera play no part. Finger data stays in memory while a touch is judged and is then dropped. See [PRIVACY.md](PRIVACY.md).

### From contact to action

1. **Read and check.** Frames arrive on the system's own thread. Each record is checked for a valid state and position. If records stop making sense, TouchDeck stops acting on them.
2. **Map.** Positions run from 0 to 1 from the top left corner, and the pad's real size turns them into millimetres. A 3 mm slide is 3 mm everywhere.
3. **Filter palms.** A contact is a palm when it is 11 mm wide, 17 mm long at rest, or both long and wide. A palm stays a palm until it lifts.
4. **Find the zone.** A touch is judged once, by where its first finger lands. Outside every zone it belongs to macOS until all fingers lift. Where zones overlap, the smaller one goes first.
5. **Decide.** Direction, distance, time, fingers and keys pick the gesture. In a corner the direction decides: up is the side edge, across is the bottom edge.
6. **Shape.** Dead zone, acceleration and sensitivity turn millimetres into change. One slide of 70 mm covers a full range at the normal setting.
7. **Act.** The action runs, the pointer goes back to where it was, and the panel and a haptic tick confirm it.

<details>
<summary><b>Thresholds</b></summary>
<br>

| Decision | Default | In Settings |
|---|---|---|
| A slide begins | 3 mm along the zone, at least 1.6 times as far along as across | 1.5 to 8 mm, 1 to 3 times |
| Tap | At most 350 ms and 2.4 mm | 150 to 400 ms, 1 to 4 mm |
| Double tap | At most 280 ms between the two | 150 to 500 ms |
| Hold | 420 ms | 250 to 1,000 ms |
| Swipe | 10 mm | 6 to 25 mm |
| Speed after resting first | 25% | 10 to 60% |
| Pause after typing | 400 ms | 0 to 1,000 ms |
| Time between two gestures in a zone | 120 ms | 0 to 600 ms |
| Palm width | 11 mm | 10.5 to 18 mm |
| Edges reach into a corner | 14 mm | fixed |

**Quickly**, **Balanced** and **Carefully** in Settings set the first row for you: 2, 3 or 5 mm.

</details>

<details>
<summary><b>Smoothing and debouncing</b></summary>
<br>

![Acceleration curves: Even is flat, Gentle runs from 0.6 to 1.6 times, Strong from 0.35 to 2.4 times, and all meet at 60 mm per second](docs/assets/curves.svg)

- **Speed** is smoothed over 30 ms, which hides sensor jitter without lagging behind the finger. Acceleration depends on speed alone.
- **Movement** is saved up until it reaches 0.08 mm, so a resting finger sends nothing.
- **Impossible jumps** end the gesture: a step of more than 15 mm from one frame to the next, or a finger that comes back elsewhere after 250 ms of silence.
- **A second contact** gets 50 ms to show whether it is a palm or a finger. Fingers of one gesture may land up to 100 ms apart.
- **Writes** to the display, keyboard light and sound output are limited to 60 a second. The newest value always wins, so a slow output never holds up your finger.
- **Haptic ticks** come at every tenth of the range, at both ends, and never closer than 50 ms apart in between.

</details>

<details>
<summary><b>When something is missing</b></summary>
<br>

| Situation | What happens |
|---|---|
| The system framework cannot be read | TouchDeck falls back to AppKit touches, which reach its own window, so the Studio still shows your fingers |
| The Mac sleeps, or a trackpad is connected or removed | Listening stops cleanly and resumes, with retries for half a minute |
| Another user is switched in | TouchDeck stops until you are back |
| No frame for a second during a slide | The pointer is let go |
| Accessibility is withdrawn | The click filter removes itself right away, so input is never held up |
| An action is unavailable | The panel says why in a sentence |

</details>

### Built to disappear

Nothing polls the trackpad. While your hands are off the trackpad there is no work to do, and ordinary pointing costs one check per frame and never reaches the main thread.

| Measured on a MacBook Air (M4), macOS 26.6 | |
|---|---|
| Trackpad frames | one every 8 ms |
| Pointer drift during a slide | at most 1 point |
| Processor time while idle for a minute | below what macOS can report (10 ms) |
| Memory in the menu bar | 12 MB |
| Download | 1.5 MB |

## Architecture

Four modules, one direction, no third-party packages. The engine that recognises gestures is a plain value with no clock and no Apple interface code, so 145 tests can drive
it frame by frame, including touches recorded on a real trackpad.

```mermaid
flowchart TB
    subgraph app["TouchDeck: the app"]
        ui["Studio, Actions, Profiles, Settings<br/>SwiftUI in AppKit windows"]
        model[AppModel]
        hud[On-screen panel]
        ui <--> model --> hud
    end
    subgraph system["TouchDeckSystem: everything that talks to macOS"]
        input["Trackpad input<br/>GestureRuntime, PointerHold, ClickGuard"]
        services["Display, sound, media, keys,<br/>windows, permissions"]
    end
    subgraph core["TouchDeckCore: no Apple interface code"]
        engine[GestureEngine]
        runner[ActionRunner and registry]
        store[Setup and profiles]
    end
    model --> input --> engine
    model --> runner --> services
    model --> store
    store --> file[("Setup.json")]
```

What happens between a finger and the display:

```mermaid
sequenceDiagram
    participant F as Finger
    participant I as Trackpad input
    participant E as GestureEngine
    participant R as ActionRunner
    participant B as Brightness
    F->>I: lands on the left edge
    I->>E: frame
    E-->>I: considering
    F->>I: moves 3 mm up
    I->>E: frame
    E-->>I: slide began
    Note over I: pointer held
    loop every frame
        I->>E: frame
        E->>R: moved, in mm
        R->>B: new level
        B-->>F: panel and haptic tick
    end
    F->>I: lifts
    E-->>I: slide ended
    Note over I: pointer let go
```

- **Setup** is one readable JSON file, saved atomically with the previous version beside it. Damaged files are set aside and the backup takes over.
- **Imported setups** cannot run a command, shortcut or link until you approve exactly that one.
- **Releases** are built, tested and packed by GitHub Actions, straight from the source in this repository.

[ARCHITECTURE.md](ARCHITECTURE.md) has the full specification: components, boundaries, state machine, threads, system interfaces and the packaging pipeline.

## Build from source

You need a Mac with Apple silicon and Xcode 16 or later, or its command line tools.

```sh
git clone https://github.com/yugbathla30/TouchDeck.git
cd TouchDeck
Scripts/build-app.sh             # build/TouchDeck.app
Scripts/build-app.sh --install   # build, copy to ~/Applications and open
swift test                       # unit tests
Scripts/package-dmg.sh           # dist/TouchDeck-<version>.dmg and its checksum
```

[BUILD_AND_INSTALL.md](BUILD_AND_INSTALL.md) covers signing, notarisation and releases. [TESTING.md](TESTING.md) covers the checks, including `Live Check.command`, which measures
the app while you use it.

## Troubleshooting

<details>
<summary><b>macOS will not open the app</b></summary>
<br>

Open it once and close the message. Then go to System Settings, Privacy & Security, scroll down and choose **Open Anyway**. The button stays for about an hour after you tried to open the
app, so open it again if the button is gone.

</details>

<details>
<summary><b>A slide does nothing</b></summary>
<br>

1. Look at the menu bar icon: TouchDeck may be off, or the app in front may have a profile that changes that edge.
2. Open Trackpad Studio and press **Test**. It shows your finger and says why a touch was left alone.
3. Start on the zone itself. A finger that drifts in from the middle keeps pointing, on purpose.
4. Set Settings, Trackpad, Recognise slides to **Quickly**.

</details>

<details>
<summary><b>Zones react when I do not want them to</b></summary>
<br>

Set Recognise slides to **Carefully**, make the zone narrower in the Studio, or use a double tap instead of a tap.

</details>

<details>
<summary><b>A tap in a zone also clicks</b></summary>
<br>

"Tap to click" is on in macOS. Allow Accessibility, and TouchDeck keeps those clicks to itself.

</details>

<details>
<summary><b>Scrubbing does not move the video in my browser</b></summary>
<br>

Switch on "Allow JavaScript from Apple Events": in Safari under Settings, Developer, and in Chrome, Brave, Edge and Arc under View, Developer. Then allow TouchDeck to control the
browser when macOS asks.

</details>

<details>
<summary><b>Spotlight or Do Not Disturb is greyed out</b></summary>
<br>

TouchDeck presses the shortcut macOS has for them. Switch it on in System Settings, Keyboard, Keyboard Shortcuts.

</details>

<details>
<summary><b>Permissions are gone after I built it myself</b></summary>
<br>

macOS ties permissions to an app's signature. Create a free Apple Development certificate in Xcode under Settings, Accounts, Manage Certificates, and `build-app.sh` uses it from then on.

</details>

Something else? [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) has the details, and [Issues](https://github.com/yugbathla30/TouchDeck/issues) is open.

## Documents

| | |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | Components, boundaries, data flow, threads and packaging, with diagrams |
| [BUILD_AND_INSTALL.md](BUILD_AND_INSTALL.md) | Installing, building, signing and releasing |
| [PRIVACY.md](PRIVACY.md) | What TouchDeck reads and what it saves |
| [TESTING.md](TESTING.md) | How it is tested, and the results |
| [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) | Behaviour set by macOS, and design choices |

## License

© 2026 Yug Bathla. All rights reserved. The app is free to download and use on your own Macs, and the source is here to read. [LICENSE](LICENSE) has the terms.

<div align="center"><br>

**[Download TouchDeck](https://github.com/yugbathla30/TouchDeck/releases/latest)**

</div>
