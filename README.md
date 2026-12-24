# TouchDeck

A Mac menu bar app that turns the edges, corners and any other part of your trackpad into controls.

- **Left edge:** slide for display brightness, or for the keyboard light with ⌥.
- **Right edge:** slide for volume, double tap to mute.
- **Bottom edge:** slide to move through a song or video, double tap to play or pause.
- **Top edge:** tap for a screenshot, Mission Control or Spotlight, hold to lock. Off until you switch it on.
- **Anywhere else:** draw your own zone.

Brightness, volume and the keyboard light work without granting any permission. TouchDeck asks for access only when you switch on something
that needs it, and it says why.

Needs macOS 14 or later on Apple silicon.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/studio-dark.png">
  <img src="docs/images/studio-light.png" alt="Trackpad Studio with the left edge selected and its gestures beside it">
</picture>

## Install

1. Download the disk image from the Releases page, open it, and drag TouchDeck to Applications.
2. Open TouchDeck. The build is not notarised by Apple, so the first time macOS stops it. Go to System Settings, Privacy & Security, and choose **Open Anyway**.
3. The introduction shows the edges and lets you try them. There is nothing to configure.

`BUILD_AND_INSTALL.md` covers building it yourself, removing it, and making a release.

## Using it

- **Rest your finger, then slide,** and brightness, volume, scrubbing and scrolling run at a quarter of their speed.
- The pointer stays where it was while a zone is in use. Two-finger scrolling, clicking and pinching are left alone.
- **Trackpad Studio** shows your trackpad at its real proportions. Click a zone to change it, drag to move it, pull a handle to resize it, or drag
  on empty glass to draw a new one. **Test** shows your fingers live and says why a touch was ignored.
- **App Profiles** change zones while a certain app is in front. A profile stores only what differs, so moving the left edge moves it everywhere.
  There are ready-made ones for browsers, VS Code, Figma, terminals and video editors.
- Your setup is one readable file. Export it from Settings, or from the File menu.

## What it can do

49 actions: brightness, volume, mute, keyboard light, lock, sleep, Spotlight, emoji, media control and scrubbing, screenshots and screen recording, Mission
Control, spaces, window snapping, keyboard shortcuts, undo and redo, zoom, tabs, scrolling, apps, links, text, your own shortcuts from the Shortcuts app, and
shell commands.

Media scrubbing works by talking to each player. Nothing on a Mac can seek every video in every app, and TouchDeck does not pretend to:

| Player | Position and seeking | Needs |
|---|---|---|
| Spotify, Music, QuickTime Player, VLC | yes | Automation, asked once per app |
| Safari, Chrome, Brave, Edge, Arc | yes, in the page's video | Automation, and "Allow JavaScript from Apple Events" in the browser |
| IINA, Prime Video, Netflix | steps with the arrow keys | Accessibility |
| Others | play, pause and skip; position if macOS shares it | nothing |

## The documents

| File | Holds |
|---|---|
| `BUILD_AND_INSTALL.md` | installing, building, signing, distribution |
| `RESEARCH.md` | competing apps, what the trackpad and macOS allow, how each action works |
| `ARCHITECTURE.md` | components, module boundaries, data flow, dependencies and packaging, with diagrams |
| `TESTING.md` | what was tested, where, and what was not |
| `KNOWN_LIMITATIONS.md` | what does not work, or only sometimes |
| `PRIVACY.md` | what TouchDeck reads and saves |

## If you mainly want edge sliders

[Kinara](https://github.com/0x1p0/kinara) is free, open source and more mature at edges and corners, with an audio mixer and clipboard history.
[BetterTouchTool](https://folivora.ai) does far more automation. TouchDeck is for zones you place yourself, and for working before you grant anything.
