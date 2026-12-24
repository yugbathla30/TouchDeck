# TouchDeck research

Done on 24 December 2026, before the gesture engine was designed. Three parts: the apps that exist, what the trackpad and
macOS really allow, and how each system action can be done. Sources stand beside each claim. `ref/` means a local clone of the
public repository named in the text. Code was read for facts only; none was copied.

## The short version

**The market.** Edge sliders for volume and brightness are a crowded idea in late 2026. Kinara (free, MIT) is the strongest: four edges,
four corners, app profiles, palm rejection, haptics, a test view and external-display brightness. BetterTouchTool does more
automation than TouchDeck will. fadr, Glide and SlideSense could not be found as trackpad apps.

**What TouchDeck does differently.**
1. It works before anything is allowed. Brightness, volume and keyboard light need no permission, and TouchDeck does not ask for one at launch.
   macOS 27.3 made Accessibility harder to grant, so this matters more than it did a year ago.
2. Any part of the trackpad can be a control. Zones are drawn on a picture of the pad, may overlap, and may split an edge into
   places to tap.
3. A profile changes one thing about one zone and follows everything else, including later changes to the shared zone.
4. Media is scrubbed to an exact time in Spotify, Music, QuickTime Player, Safari and Chrome, and TouchDeck says so when an app offers less.
5. An imported setup cannot run a command, shortcut or link until the person approves it.

**What macOS allows.**
- Raw finger positions come only from MultitouchSupport, a private framework. Public APIs see touches in TouchDeck's own window only, or need
  Accessibility and give no contact size, which palm rejection depends on.
- Private APIs rule out the Mac App Store. Developer ID signing and notarisation remain possible.
- Holding the pointer still, brightness, volume, keyboard light and haptics need no permission. Pressing keys, scrolling, moving windows and
  stopping a tap from also clicking need Accessibility.
- Since macOS 15.4 an ordinary app cannot read Now Playing. TouchDeck talks to each player instead.
- Nothing here can seek every video in every app, and TouchDeck does not claim to.

**What only the hardware can confirm** is listed in `TESTING.md` and `KNOWN_LIMITATIONS.md`.



---

# Part 1. Competitors

Checked 24 December 2026 from the products' own pages and local clones of their repositories, read for facts only.
"Not stated" means the pages or code I read do not say. CPU and battery numbers are always the maker's own.

### 1. What matters most

1. **Kinara 1.0.2 already ships most of TouchDeck's plan**, free under MIT: four edges, four corners, app profiles that change one
   edge, haptic detents, palm rejection, a held pointer, a test view that explains ignored touches, DDC brightness, import and export.
2. **BetterTouchTool has continuous edge slides**, ignores palms on them, and does far more automation than TouchDeck will.
3. **Volume and brightness on the edges is a crowded idea.** Seven other small apps are described that way: Brink, TrackEdge, MacFader,
   EdgeBar, Padrail, EdgeVolume and Haptiker.
4. Two things I did not find in any of the seven products in the matrix: **zones drawn anywhere**, and **an edge cut into more than two
   cells**. I checked three of the seven in source code and four only through their pages.
5. **macOS 27.3 made the Accessibility permission harder to grant** and added a mode that fools the usual checks (section 5).
   Working without that permission is worth more now.

### 2. Products

| Product | What it does | Price and licence | Needs | Last release | Source open? |
|---|---|---|---|---|---|
| [Kinara](https://github.com/0x1p0/kinara) | 53 actions on edges and corners, per-app volume, clipboard history | free, MIT | macOS 13 | 1.0.2, 12 Nov 2026 | yes |
| [EdgePad](https://github.com/forkiron/EdgePad) | fixed edge actions in three modes | free, MIT | macOS 13 | 0.1.0, 5 May 2026 | yes |
| [BetterTouchTool](https://folivora.ai) | remaps most input devices | $15, or $25 lifetime, 45-day trial (a) | macOS 12 (b) | 6.1253, build stamp 22 Dec 2026 (b) | not stated |
| [Brink](https://zerowing.in/brink/) | four edges and one corner | free, licence not stated | macOS 13 | 1.0.12, date not stated (c) | no, [release repo](https://github.com/MuhammadaliMS/brink-releases) has builds only |
| [TrackEdge](https://producthunt.com/products/trackedge-2) | three edges and the top corners | $5, later $9, one payment | macOS 14, Apple silicon | not stated, launched about Nov 2026 | not stated |
| [WheelClick](https://wheelclick.app) | middle click, successor to MiddleClick | two gestures free, the rest $4.99 | macOS 12 | 1.1.24, 12 Dec 2026 | no |
| [MiddleClick](https://github.com/artginzburg/MiddleClick) | middle click, declared finished | free, GPL-3.0 | macOS 10.13 | 3.3.1, 7 Nov 2026 | yes |
| [Jitouch](https://github.com/aaronkollasch/jitouch) | gestures by finger arrangement, side scroll | free, GPL-3.0 | macOS 10.13 | 2.82.1, 2 Jan 2023 | yes |
| [Swish](https://highlyopinionated.co/swish/) | window control from the trackpad (b) | not checked | macOS 12 (b) | 1.13.4, 14 Sep 2026 (d) | not checked |
| [Multitouch](https://multitouch.app) | extra trackpad and Magic Mouse gestures (b) | $19.99, 30-day trial (a) | macOS 14 (b) | 2.4, date not stated (b) | not checked |
| Haptiker | volume, brightness, keyboard light on edges (e) | not stated | not stated | not stated | official site not found |
| fadr | **not found**; nearest name is [MacFader](https://peerlist.io/milansurelia/project/macfader-faders-on-your-trackpad-edges), not read | | | | |
| Glide | **not found** as a trackpad app; the Homebrew cask `glide` is a tiling window manager (b) | | | | |
| SlideSense | **not found**; the search returned only the other edge apps | | | | |

(a) [WheelClick's comparison table](https://github.com/artginzburg/WheelClick-Community), so a competitor's, dated 10 Nov 2026.
(b) `ref/homebrew-cask`, `Casks/<letter>/<name>.rb`. (c) All tags point to one commit of 2 Nov 2026. (d) `ref/swish-dl` tags.
(e) One line among the similar products on [Brink's Product Hunt page](https://producthunt.com/products/brink-2).

Found but not read: [EdgeBar](https://producthunt.com/products/edgebar), [Padrail](https://www.producthunt.com/posts/padrail) and EdgeVolume,
each with a one-line description on Brink's page; [Slidr](https://setapp.com/apps/slidr), which came up in every edge search; and an app covered by
[Digital Trends](https://www.digitaltrends.com/computing/i-just-found-a-mac-app-that-puts-volume-and-brightness-sliders-on-your-macbooks-touchpad-edges/).

### 3. Feature matrix

| Feature | Kinara | EdgePad | BetterTouchTool | Brink | TrackEdge | Jitouch | WheelClick |
|---|---|---|---|---|---|---|---|
| Four edges | yes; top and bottom in one-finger mode only | yes, preset actions | partial; which edges is not stated | yes | partial; no top edge listed | partial; left and right scroll | not stated |
| Corners | yes, all four | no | partial; users mention corner clicks (2023) | partial; one | partial; top two | no | not stated |
| Zones drawn anywhere | no | no | not stated | not stated | not stated | no | not stated |
| Shortcut strip (cells on an edge) | partial; top edge in two slide halves | no | not stated | not stated | not stated | no | not stated |
| Tap, double tap and hold in zones | partial; double tap, and tap then hold | no | not stated | partial; double tap on one corner | partial; double tap on top corners | no; taps go by finger, not place | not stated |
| Per-app profiles | yes | partial; automatic, not editable | yes (a) | not stated; a reviewer asks for it | not stated | yes | partial; on or off per app |
| Profile inherits, one zone overridden | yes, for actions | no | not stated | not stated | not stated | yes, per gesture | not stated |
| Live touches in the editor | yes, one dot and a trail | no, a static drawing | not stated | not stated | not stated | no | not stated |
| Media seeking | partial; Music, Spotify, few others | yes; slider, arrow keys or 15 s skips | partial; in Now Playing, on an edge not stated | no, skips tracks | not stated; skips tracks | no | not stated |
| Haptic detents | yes, every 1, 5 or 10% | no | partial; haptics per gesture | yes | yes | no | not stated |
| Palm rejection | yes, contact size in mm | yes, size, shape, typing | yes | not stated | yes | partial | not stated |
| Pointer held still in a slide | yes, one-finger slides | yes | yes | yes | yes | no | not stated |
| Works without Accessibility | no | partial; volume and brightness, by its code | not stated | not stated | not stated | no | no |
| Import and export | yes | no | not stated | not stated | not stated | no | not stated |
| Shell or automation actions | partial; Shortcuts, keys, URL links, no shell | no | partial; shell not checked | not stated | partial; Shortcuts, apps, sites, keys | yes; AppleScript files, links, keys | not stated |
| External display brightness | yes, DDC on Apple silicon | no | not stated | not stated | not stated | no | not stated |
| macOS 27.3 handled | no mention in the source | no mention in the source | yes, 6.1166 and 6.1250 | not stated | not stated | no | yes |
| Open source | yes, MIT | yes, MIT | not stated | no | not stated | yes, GPL-3.0 | no |

Evidence by column:
- **Kinara**: `ref/kinara/Kinara/TrackpadSettings.swift:335-370`, `PalmRejectionManager.swift:31-32,194,548`,
  `TrackpadMonitor.swift:197-201`, `docs/USER-GUIDE.md:91-126,190-207`, `README.md:139-168`.
- **EdgePad**: `ref/EdgePad/README.md`, `Sources/AppDelegate.swift:65-124,545-625`, `EdgeDetector.swift:50-69`, `SettingsPanel.swift:296`.
- **BetterTouchTool**: [trackpad docs](https://docs.folivora.ai/docs/601_magic_mouse_trackpad.html),
  [release notes](https://updates.folivora.ai/bettertouchtool_release_notes.html) (first five sixths of the page),
  [forum thread, January 2023](https://community.folivora.ai/t/how-to-use-the-edges-of-the-trackpad-as-sliders/30032).
- **Brink**, **TrackEdge**: their Product Hunt pages, linked above. **WheelClick**: its site and `ref/WheelClick-Community/README.md`.
- **Jitouch**: gesture list in `ref/jitouch/prefpane/TrackpadTab.m`; `jitouch/Jitouch/Gesture.m:608-618,918-945,2059`; `README.md`.

### 4. The ones that matter

**Kinara, strong.** Profiles fall back one edge at a time, and a second profile applies while a display is connected
(`TrackpadSettings.swift:836-841`). "Test safely" names the reason for each refused touch: typing, a palm, a late frame, a start outside
the edges (`PalmRejectionManager.swift:300-438,978`, `TrackpadMonitor.swift:482`). It has 19 test suites and a watchdog that switches its
event taps off when the app stalls (`README.md:39,109`).

**Kinara, weak**, from its own code and docs:
- Places are fixed: two sides, the top whole or in halves, the bottom, four corners (`TrackpadSettings.swift:335-344`).
- No single tap. Its "tap and hold" is a tap followed by a hold (`PalmRejectionManager.swift:548`, `USER-GUIDE.md:97`).
- Two fingers is the default, and the top and bottom edges only work with one (`TrackpadSettings.swift:736`, `TrackpadMonitor.swift:351-353`).
- Gestures do not start until Accessibility is granted (`TrackpadMonitor.swift:197-201`).
- A profile changes actions and finger count, never a zone's size or place (`TrackpadSettings.swift:366-370`).
- The live map shows the average position, not every contact (`PalmRejectionManager.swift:304`, `ContentView.swift:2454`).
- Not notarized, so the first launch needs a trip to System Settings (`README.md:265-269`).

**BetterTouchTool.** Volume, brightness and MIDI can follow a one- or two-finger edge slide (docs). The late 2026 notes add better thumb
and palm recognition, palms ignored on edge swipes, a still pointer (6.1166) and seeking in Now Playing (6.1250). Resting thumbs are the
reason it disregards the top and bottom edges unless told otherwise, its developer wrote in the 2023 thread, where one user counted about 7
successes in 10. I did not check whether its advanced conditions can imitate free zones. Assume a determined user could.

**EdgePad.** For video it tries the page's own slider, then arrow keys, then 15-second skips (`Sources/AXScrubber.swift:1-26`,
`MediaController.swift:1-45`). Its touch capture, volume and brightness never check for Accessibility, although the app asks for it at
launch. It has no action editor, no tests, and no code that saves settings.

### 5. macOS 27.3 (whether it is final or beta: not checked)

- **New name, longer path.** The old Accessibility pane is "Device Control and Data Access" on 27.0 to 27.2, then "System & App Protection
  Override". LinearMouse now guides people through five steps, several warnings and a password or Touch ID (`ref/linearmouse/ACCESSIBILITY.md:5-24`).
- **Chosen apps only.** Access can now stop at a hand-picked list of apps. The plain trust call cannot tell that from full access, and such an
  app still gets its system-wide event tap, but no events arrive through it
  (`ref/Rectangle/Rectangle/AccessibilityAuthorization/AppControlAccess.swift:5-7`, `ref/Rectangle/Rectangle/Utilities/EventMonitor.swift:57-59`).
- **The right check** passes `kAXTrustedCheckOptionTargetBundleIdentifier` with `kAXTrustedCheckTargetAllApplications`. Rectangle and
  LinearMouse both look these up at run time, because older systems lack them.
- **Kinara probably misses it.** Its check is a trust call plus a trial tap (`TrackpadMonitor.swift:130-139`), and both should pass in that
  mode. Its typing guard, click handling and pointer hold would then stop silently. I infer this from two codebases; it is untested.
- **Built-in trackpads.** BetterTouchTool 6.1166 had to bring back their gestures and haptics on 27.3, and 6.1250 repaired quiet haptics
  that felt loud. No cause is given. This contradicts `02-input.md`, which knows of no such report on 27, so run the probe on 27.3.

### 6. Twelve short answers

1. **How are touches captured?** Kinara, EdgePad, MiddleClick and Jitouch take raw contact frames (`ref/kinara/Kinara/MultitouchBridge.c:144-152`,
   `ref/MiddleClick/CONTRIBUTING.md:59`). WheelClick reads gesture events through a listen-only event tap
   (`ref/WheelClick-Community/perf/README.md:30`). BetterTouchTool, Brink and TrackEdge do not say.
2. **Which frameworks?** Kinara: SwiftUI, AppKit, Core Audio, DisplayServices, CoreBrightness, IOKit. EdgePad: AppKit, Core Audio,
   DisplayServices, OSD, MediaRemote, SkyLight. Brink: Rust and Tauri.
3. **Which rely on private APIs?** The four raw-frame apps need MultitouchSupport; Kinara and EdgePad also load private display and media
   frameworks. WheelClick says it stays with public ones, except a helper for the Magic Mouse ([site](https://wheelclick.app)).
4. **What needs Accessibility?** Pressing keys, scrolling, moving windows, swallowing clicks and noticing typing. Kinara, WheelClick and
   Jitouch need it for every gesture. Without it EdgePad expects only scrolling and scrubbing to fail (`AppDelegate.swift:121-122`).
5. **What needs Input Monitoring?** Nothing here. WheelClick rules it out on its site, and none of the four cloned apps requests it.
6. **How are app-specific gestures handled?** Kinara and Jitouch look up the app, then fall back gesture by gesture. EdgePad guesses from
   app names, window titles and playing audio (`ContextDetector.swift`). WheelClick has an ignore list or an allow list.
7. **How is the pointer held?** Kinara drops movement in an event tap and puts the pointer back. EdgePad detaches it from the finger, which
   needs no tap (`AppDelegate.swift:593-622`). BetterTouchTool, Brink and TrackEdge say it stays put, not how.
8. **How are palms rejected?** Kinara by measured width (10 mm) or, for a still contact, length (17 mm). EdgePad by contact size and shape.
   Gesture events carry no contact size, so WheelClick's route cannot do this (`ref/alt-tab-macos/src/events/TrackpadEvents.swift:164-166`).
9. **How is media scrubbed?** Kinara scripts Music and Spotify, because macOS 15.4 closed Now Playing to most apps (`NowPlaying.swift:6-15`).
   EdgePad drives sliders and keys. A library, `mediaremote-adapter` (BSD-3), can seek whichever player macOS counts as playing; its author
   last tested it on 27.0 (`ref/mediaremote-adapter/README.md:11-12,352-357`).
10. **Battery and CPU?** Kinara: about 0.015% of a core and 12 MB **with gestures paused** (`docs/VERIFYING.md:56-80`). WheelClick: 0.05% idle
    and 94.5 µs per touch event, or about 1.1% of a core at 120 events a second (my arithmetic). The others publish no figure.
11. **What do users complain about?**
    - Kinara: gestures dead after sleep on an M1 MacBook Air until reopened, fixed in 1.0.2 ([#3](https://github.com/0x1p0/kinara/issues/3)).
    - Brink: one Mac stopped taking clicks and keys after installing; the keyboard light ignored slides; a reviewer wants mappings per app
      ([comments](https://producthunt.com/products/brink-2)).
    - TrackEdge: a commenter worries about a palm on the bottom edge while typing ([comments](https://producthunt.com/products/trackedge-2)).
    - BetterTouchTool: stray triggers and missed edge gestures (2023 [thread](https://community.folivora.ai/t/how-to-use-the-edges-of-the-trackpad-as-sliders/30032)).
    - MiddleClick: fights three-finger drag ([#125](https://github.com/artginzburg/MiddleClick/issues/125)), loses its permission after updates.
12. **What is missing?** Not found in the seven products of the matrix: free zones, edges with several tap cells, volume and brightness offered
    openly without a permission, and CPU figures for an edge app in real use. Brink and TrackEdge do not state their permissions, so the
    third is unproven. Section 10 lists what else I could not rule out.

### 7. TouchDeck's settled choices, judged

| Choice | Who has it | Verdict | Suggested change |
|---|---|---|---|
| Zones anywhere, with overlap rules | not found | **Real difference.** But an inner slide looks like pointing, which is probably why others stay at the edges | A zone that touches no edge should start with a modifier, two fingers, or rest then slide |
| Edge cells with tap, double tap, hold | not found; Kinara has two slide halves | **Real difference, highest risk.** A tap also clicks under the pointer unless an event tap swallows it, and thumbs rest on these edges | Keep the strip off by default. Offer double tap or hold first. Delay a single tap only when a double tap is set |
| Brightness and volume, no permission | EdgePad's code could, but it asks at launch | **Best single reason to pick TouchDeck** since 27.3, if raw frames arrive there | Ask for nothing at first launch. Say what each permission adds |
| Profiles that inherit, one zone overridden | Kinara, Jitouch | **Parity.** Only moving, adding or hiding zones per app is new | An override now copies the whole zone (`Configuration.swift:78-92`), so resizing the shared edge leaves old sizes in profiles. Store only what changed |
| Scrubbing in Spotify, Music, QuickTime, Safari, Chrome | Kinara the first two; EdgePad browsers, roughly | **Partial difference**: exact seeking in browser video | Compare `mediaremote-adapter` with one script per app, and keep the scripts as fallback |
| Live view that says why a touch was ignored | Kinara | **Parity** | Draw every contact with its outline, mark palms, show which zone won an overlap |
| Shell and Shortcuts, approval on import | not found | **Small real difference**, about safety | Only shell is approved today (`AppModel.swift:91-94`). Imported Shortcuts, links, key presses and pasted text run unasked |

### 8. Ranked opportunities

1. **Useful before any permission.** No Kinara gesture works without one, and 27.3 made granting it harder. Confidence: medium until the probe
   shows raw frames, haptics and the pointer hold working on 27.3 with nothing granted.
2. **Zones and cells you place yourself.** Confidence: high against Kinara, EdgePad and Jitouch, medium against the rest.
3. **Correct on macOS 27.3.** Detect chosen-apps mode, name it, and keep the permission-free part running. Confidence: medium.
4. **Exact scrubbing of browser video.** Confidence: medium; EdgePad gets part of the way.
5. **Honest energy numbers during use**, with the script published. Kinara measures while paused. Confidence: high.
6. **Profiles that move, add or hide zones.** Confidence: high against Kinara; BetterTouchTool not checked.
7. **Approval for imported actions.** Cheap and right, but I found nobody asking for it.

Not opportunities, because Kinara has them: per-app overrides, haptic detents, palm rejection, pointer hold, corners, DDC brightness, import
and export, a test view. TouchDeck needs all but DDC to feel finished, and gains nothing by advertising them.

### 9. Strategy

1. **Say who should not switch.** Kinara is the better pick today for edges, corners, a volume mixer and clipboard history. BetterTouchTool is the
   better pick for broad automation. Matching Kinara's breadth would be a lot of work for little gain.
2. **Lead with two promises:** it works before you grant anything, and any part of the trackpad can be a control.
3. **Make cells safe before clever.** Accidental triggers are the shared fear in the BetterTouchTool and TrackEdge comments.
4. **Treat macOS updates as part of the product.** Check at launch what still works, and show it. 27.3 already caught BetterTouchTool out.
5. **Publish measurements from daily use on one MacBook Air:** CPU while sliding, false triggers per day, battery over a week.

### 10. What I could not verify

- Kinara's issue list could not be loaded. Issue #3 comes from the release notes.
- Hacker News and Reddit were not searched. Swish and Multitouch features were not checked.
- Slidr, MacFader, EdgeBar, Padrail, EdgeVolume and Haptiker were not read, so "not found" does not cover them. Brink's page describes TrackEdge
  as hidden buttons, which could mean tap zones. Look at both before claiming that cells are unique.
- Brink's, WheelClick's and TrackEdge's pages were stored copies (TrackEdge's from 7 November), so details may differ from the live pages.

---

# Part 2. Trackpad input

Researched 24 December 2026. Marks: **C** confirmed by the source named, **I** inferred, **U** unknown.
Repos: KIN = 0x1p0/kinara 1.0.2 (Nov 2026), EP = EdgePad, MC = MiddleClick 3.3.1 (Nov 2026), KE = Karabiner-Elements
(Dec 2026), AT = alt-tab-macos 11.12 (Dec 2026), MAC = MatMercer/mactic, HK = HapticKey, JT = jitouch,
OMS = OpenMultitouchSupport, TW = TrackWeight, HS = asmagill hs touchdevice, SA = SwipeAeroSpace (Nov 2026),
LM = LinearMouse, DF = Deskflow. "Probe" = our own test in `Probe/`, results not in yet.

### Defaults

| Setting | Quick | Balanced | Careful | Why |
|---|---|---|---|---|
| Activation distance along the axis | 2 mm | 3 mm | 5 mm | KIN 0.65 mm, 4.9 mm on tap spots; EP 1.2 mm (at 81 mm height) |
| Along : across | 1.3 | 1.6 | 2.2 | KIN rejects at 1.2 across, EP at 1.5 across |
| Largest angle off the axis | 38° | 32° | 24° | follows from the ratio |

Tap at most 0.24 s and 1.8 mm; double tap gap 0.28 s, lift to landing (KIN 0.25 s, 0.025 of the pad, 0.35 s; MC 0.3 s).
Hold 0.42 s (KIN 0.45). Typing guard 0.4 s (KIN 0.45, EP 0.30). Swipe 10 mm. Side edges 9 to 10 mm, top and bottom 9 mm.
Palm: width 10 mm at any speed, or length 17 mm while slower than 120 mm/s. Undecided for 1 s: leave it to the pointer.

### 1. Hardware

- **C** Contacts carry capacitance figures (`total`, `density`) as well as `pressure` (OMS README). TW reads `pressure` as grams,
  checked against a scale, and only while something conductive touches the glass. **I** So position is capacitive and force separate
  (strain gauges, general knowledge, no source fetched). The click is a motor: the registry says `ActuationSupported` (HK).
- **C** About 125 reports a second while touched (MAC docs; KIN tests use 8 ms). One library counted 49 a second on average over a
  minute on an M4 Max (pkg.go.dev/github.com/go-macos/multitouch), idle time perhaps included. Speed must come from timestamps.
- **C** One M3 MacBook Pro: 155 x 99 mm, 30 x 22 sensors, family 0x6f (MAC). **U** Every other current model: Apple publishes no
  figure and nobody answered discussions.apple.com/thread/256141688. Ask the device; fall back to 130 x 81 mm.

### 2. MultitouchSupport

- **C** `CFArrayRef MTDeviceCreateList(void)`, `MTRegisterContactFrameCallback(dev, cb)`, `int MTDeviceStart(dev, 0)`, `int MTDeviceStop(dev)`,
  `MTDeviceGetSensorSurfaceDimensions(dev, int *w, int *h)` in 1/100 mm, `MTDeviceGetSensorDimensions(dev, int *rows, int *cols)`,
  `MTDeviceGetFamilyID(dev, int *)`, `MTDeviceGetDeviceID(dev, uint64_t *)`, `bool MTDeviceIsBuiltIn(dev)` (HS header, KIN).
  Callback: `(dev, contact *, int32 count, double time, int32 frame)`. MAC says linking directly can crash on arm64e: use dlsym.
- **C** The record is 96 bytes in every repo. Offsets: 0 frame, 8 time, 16 id, 20 state, 32 position 0 to 1, 40 velocity, 48 total,
  52 pressure, 56 angle, 60 major mm, 64 minor mm, 68 absolute mm, 92 density. MAC names 68 `density`; that is absolute x.
- Trust: time, id, state, position, axes. Not `pressure`: grams to TW, a running total to MAC, always 0 on old hardware (HS). Not
  finger or hand ids. **C** Origin bottom left; absolute x is 0 in the middle, absolute y 0 at the bottom (HS internal.m).
- **C** States 1 and 2 hover, 3 lands, 4 rests, 5 to 7 leave. Only 3 and 4 are fingers down (KIN). Ids are reused after a lift.
- **C** `MTDeviceCreateDefault` can return a 60 x 2 strip instead of the trackpad (EP). List everything and filter by size.
  Family 112 is Magic Mouse, 128 to 130 Magic Trackpad (JT).
- Hot-plug: IOKit matching on `AppleMultitouchDevice` (MC, KE, JT). **C** JT retries because the list lags behind the notice.
- Sleep: **C** after waking, an M1 Air gets a new device and the old one never starts (KIN issue #3, fixed by listing again, with
  retries over 30 s). SA found the new device can arrive before the old one leaves. MC waits 10 s, KE stops before sleep.
- Fast user switching: **C** clients in two sessions break frame delivery, still on 26.5 (MC Controller.swift). Stop when switched out.
- Display changes: MC restarts, but its author saw no difference without it. We do not.
- Thread: **C** a framework thread, one frame at a time (MAC, KIN). Several apps in one session: **I** fine, each has its own client.
- macOS 27: **C** KIN has logs from 27 and a 27.0 profile. No report found of raw frames stopping on 15, 26 or 27.
  BetterTouchTool 6.1166 did have to restore its gestures and haptics on built-in trackpads on 27.3; no cause is given (its release notes).
  **C** 27 adds a layer (PKGCore) between the sensor and AppKit (eclecticlight.co, 3 Nov 2026). It affects AppKit, not raw frames (**I**).

**Permission for raw frames.** **C** go-macos/multitouch says it needs none. MAC, OMS and TW document none, only "sandbox off".
MC registers for frames before it checks Accessibility. **U** on 26 and 27 specifically: nobody states it for those versions, and KIN
cannot tell us because it demands Accessibility first. The probe logs permission state beside the frames and will settle it.

### 3. Public alternatives

| Route | Gives | Does not give |
|---|---|---|
| `NSTouch` in our own window | position, identity, phase, pad size | anything while another app is in front; contact size |
| Event tap on gesture events, then `allTouches()` | the same, for the whole Mac (AT, SA, Touch-Tab) | contact size; needs Accessibility |
| `NSEvent` global monitor | clicks, scrolls, keys to watch (EP) | any way to stop an event |
| IOHIDManager, CoreHID | 8-byte pointer reports | fingers: a Magic Mouse on 27.0.1 gave none, forum thread 852054 |
| HIDDriverKit | a driver of our own | **I** needs an Apple entitlement and a system extension |

- **C** AT: an active tap on gesture events made the pointer lag; listen-only fixed it (#5911). `isResting` never helps.
  `normalizedPosition` raises for touches sent by Universal Control (#5499). SA: after some wakes AppKit loses the device.
- Fallback chosen: `NSTouch` in TouchDeck's own window, for the live view and for learning zones, with no permission. It cannot run
  gestures in other apps. If the private framework ever goes, a listen-only gesture tap is the next step.

### 4. Holding the pointer

| Call | Permission | Effect | Used by |
|---|---|---|---|
| `CGAssociateMouseAndMouseCursorPosition(false)` | none | finger stops driving the pointer | EP, DF |
| `CGWarpMouseCursorPosition` | none | moves it, no event; local input then pauses about 0.25 s (**I**) | EP, KIN, DF, LM |
| Tap that drops `mouseMoved` | Accessibility | apps see no movement; **C** the pointer still moves (LM) | KIN |
| `SetsCursorInBackground` (private) | none | lets a background app hide the pointer | EP, DF |

- EP detaches and warps every frame, with a 3 s watchdog. KIN warps to where the finger landed, then drops moves and warps again.
- **C** EP: scroll events it posts do not arrive while the pointer is detached. LM posts them while warping, in a shipping feature.
  So for the scroll action we only warp.
- Chosen: (1) note the pointer when a finger lands in a zone; (2) on acceptance detach and put it back there; (3) on each frame warp
  only if it drifted; (4) on the end re-attach, which also ends the pause after a warp (**I**); (5) let go after 1 s without frames,
  on quit and on failure. We do not hide the pointer. **U** Whether detach alone works from the background on 26 and 27: probe.

### 5. The click after a zone tap

- **C** KIN: active session tap on button events; swallows a click within 0.4 s of the lift if no finger is down, and its mouse-up.
- Failure modes. The click can overtake the lift frame: wait a few ms, only for a finger that may still be a tap. A finger on the glass
  means a real press: let it through. **C** If Accessibility is removed while a tap is on, input can freeze (MC MIGRATIONS.md).
  **C** On 27 `AXIsProcessTrusted()` said yes for minutes after removal, so KIN creates a throwaway tap to check. macOS switches off
  slow taps: run ours on its own thread. With tap dragging on, macOS delays the click (MC docs), so a double tap may miss (**I**).
- Chosen: no tap exists unless a zone uses taps or holds, Tap to click is on, and Accessibility is granted. Everything else works
  without it. In a zone with only a double tap, a lone tap's click is given back after the double tap gap, so it is late, not lost.

### 6. Palms and thumbs

| Contact | Width x length, mm | Source |
|---|---|---|
| Fingertip | 5.9 to 8.5 x 7.5 to 12.3, smeared to 14 | KIN, MacBook Air |
| Palm landing, or brushing a corner | 10.0 to 11.4 x 12.9 to 15.4 | KIN |
| Palm; side of a hand; flat thumb | 15.5 x 26.4; 8.6 x 22; 11.5 x 17.5 | KIN |

- Width is the honest signal, because speed stretches only the length. KIN: palm at 10 mm wide, or 17 mm long while nearly still.
- EP uses `total` above 2.2, or above 1.3 with a 1.8 aspect ratio. We do not: the scale differs between machines (**I**).
- A palm often lands on its edge, so it stays a palm until it lifts and an extra contact gets 50 ms to show what it is.
- `CGEventSource.secondsSinceLastEventType` on the hardware state needs no permission (**I**) and ignores keys TouchDeck presses.

### 7. A slide, or just pointing?

- The first finger must land in the zone. Drifting in from the middle never counts (KIN, EP agree).
- Then 3 mm along the axis at 1.6 : 1 within 1 s, one finger, no key in the last 0.4 s, no click during the touch.
- A second finger ends it. A jump faster than 2.5 m/s, or silence over 0.25 s followed by movement, cancels it.

### 8. Haptics

- **C** `NSHapticFeedbackManager.defaultPerformer` is used by background apps (AT, KIN). A finger must be on the glass to feel it.
- **C** `CFTypeRef MTActuatorCreateFromDeviceID(uint64)`, `IOReturn MTActuatorOpen(ref)`, `MTActuatorActuate(ref, int32 id, uint32, float,
  float)`, `MTActuatorClose(ref)` (HK). Ids 1 to 6, 15, 16. MAC: 4 light tap, 5 medium, 6 strong, 3 buzz. HK: 3 weak, 4 medium, 6 strong.
- Chosen for firm: 4 for a step, 6 for a limit, 5 for a confirmation. MAC says one opening fires once; HK and KIN reuse it. We reopen on
  failure. **U** Whether "Force Click and haptic feedback" silences either path.

### 9. Distribution

- **I** App Store: no. Review allows public API only, and raw touches need the sandbox off (OMS, TW). MC's successor went public-API-only,
  which its author ties to a store build (github.com/artginzburg/MiddleClick/issues/174).
- **I** Developer ID: yes. Notarisation scans for malware and does not judge API use. dlsym keeps a missing symbol from stopping launch.

---

# Part 3. System integrations

Researched 24 December 2026. Marks: **C** confirmed by the source named, **I** inferred, **U** unknown.
Repos: KIN = 0x1p0/kinara 1.0.2 (Nov 2026), AT = alt-tab-macos 11.12 (Dec 2026), LM = LinearMouse (Dec 2026), RE = Rectangle
(Dec 2026), MON = MonitorControl (Dec 2026), MRA = ungive/mediaremote-adapter (Nov 2026), BN = boring.notch (Oct 2026),
EP = EdgePad (May 2026), GH = go-macos/hotkey (Dec 2026), CR = chromium main, VLC = videolan/vlc master.
SDK = headers and symbol lists of the 15.4 and 26.2 SDKs on the user's Mac. There is no 27 SDK there, so every 27 statement
comes from a repo or a forum thread. "Private" means it can vanish in any update: each one is loaded by name and checked.

### The news that matters: Accessibility changed twice in macOS 27

- **C** (LM ACCESSIBILITY.md) The pane is "Accessibility" up to 26, "Device Control and Data Access" on 27.0 to 27.2, and
  "System & App Protection Override" from 27.3. On 27.3 a person can allow control of chosen apps only, or of the whole Mac.
- **C** (RE AppControlAccess, AT SystemPermissions) From 27.3 `AXIsProcessTrusted()` says yes as soon as one app is allowed. To ask
  about all apps: `AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionTargetBundleIdentifier: kAXTrustedCheckTargetAllApplications])`.
  Both constants are new, so look them up with `dlsym`.
- **C** (developer.apple.com/forums/thread/860570) On 27.3 the prompt option shows no alert and does not add the app to the list. The
  person must press + in the pane. The old deep link still opens it. Apple mentions fixes in beta 3; **U** the released state.
- **C** (KIN log, 2 Nov 2026) On 27 `AXIsProcessTrusted()` can keep saying yes for minutes after access is removed.
  **C** (LM) `IOHIDCheckAccess(kIOHIDRequestTypePostEvent)` notices the removal; it blocks on tccd, so call it off the main thread. We ask it on 27 only.
- **C** (AT) tccd posts the Darwin notification `com.apple.tcc.access.changed` about 30 ms after every change, for any app. No polling needed.

### 1. Brightness

- Approach: DisplayServices, private. `int DisplayServicesGetBrightness(CGDirectDisplayID, float *)`,
  `int DisplayServicesSetBrightness(CGDirectDisplayID, float)`, 0 means success (**C** KIN, MON, EP; symbols in both SDKs). Permission: none.
- **I** It is the value the brightness keys and Control Center use, so both stay in step, and auto-brightness goes on from the new level.
- `DisplayServicesRegisterForBrightnessChangeNotifications` exists (**C** SDK); its callback is undocumented, so we read when a slide begins.
- **C** (MON README) MonitorControl works on 27 from 4.4.0. Lid closed: the built-in display leaves `CGGetActiveDisplayList`. Report unavailable.
- External displays: `IOAVServiceCreateWithService`, `IOAVServiceReadI2C`, `IOAVServiceWriteI2C` (private). **C** (KIN, MON) 30 to 50 ms per
  command, four tries for a read, ambiguous matching with two equal monitors, no DisplayLink, few TVs. **Not in v1**; the keys keep working.

### 2. Keyboard light

- `KeyboardBrightnessClient` in CoreBrightness, private: `copyKeyboardBacklightIDs`, `brightnessForKeyboard:` (float),
  `setBrightness:forKeyboard:` (BOOL, float, uint64), `isKeyboardBuiltIn:` (**C** BN, KIN, mac-brightnessctl; class in both SDKs).
- Permission: none. Check each method's type encoding first (**C** KIN does). **U** whether 27 still accepts the setter: KIN sends the media
  keys 21 and 22 instead. Read back after writing; if nothing changed, say so.

### 3. Volume and mute

- Public CoreAudio, no permission. Volume: `kAudioHardwareServiceDeviceProperty_VirtualMainVolume` ('vmvc', **C** SDK), which keeps the
  left/right balance; then `kAudioDevicePropertyVolumeScalar` on the main element, then on the stereo channels (**C** KIN, EP).
- No volume control (HDMI, some USB): nothing settable. Report it by the device's name. **C** (EP) some Bluetooth devices answer 0 on the main element.
- Mute: `kAudioDevicePropertyMute`, output scope. If missing, remember the level and set 0. Listeners: default device, volume, mute.
- Reaching 0 mutes, moving up again unmutes, like the volume keys (**C** KIN does the same). Writes come from a queue: Bluetooth can block.

### 4. Now playing

- **C** (MRA, KIN, EP) Since 15.4 `MRMediaRemoteGetNowPlayingInfo` gives ordinary apps nothing. Processes whose identifier starts with
  `com.apple.` still get it (MRA README, from mediaremoted's log).
- **C** (BN) `bool MRMediaRemoteSendCommand(int, id)` (0 play, 1 pause, 2 toggle, 4 next, 5 previous) and
  `void MRMediaRemoteSetElapsedTime(double seconds)` are still sent from the app's own process, with no permission. EP says the same for 26.
  **U** on 27.3. The call reports success even when the player ignores it.
- Reading without a bundled binary: `/usr/bin/osascript -l JavaScript` loads MediaRemote and asks `MRNowPlayingRequest`
  (`localNowPlayingItem.nowPlayingInfo`, `localNowPlayingPlayerPath.client`, `localIsPlaying`). **C** MRA lists it as the simpler route,
  class in both SDKs. **I** works where the perl route does. About 0.1 to 0.2 s per call (**I**), so once per slide, never on a timer.
- The perl adapter: BSD-3, `/usr/bin/perl` loads a helper framework; its badge says tested on 27.0 beta (26A5425a). Live updates and artwork, at the
  cost of a permanent perl process and a second binary to sign. **Not bundled**: we need neither.
- Chosen: our own scripts for known players, then this route for everything else, then media keys. After a move through MediaRemote we read the position
  again and say so if the player stayed where it was. If sound is playing but macOS reports nothing, the route is closed and we ask for Automation.

### 5. Seeking, app by app

All positions are seconds unless noted. Every script checks `is running` first and wraps the call in `with timeout of 2 seconds`.

| App | Read | Set | Notes |
|---|---|---|---|
| Spotify | `player position`, `duration of current track`, `player state`, `name of current track` | `set player position to x` | **C** (KIN, BN) duration is in **milliseconds**, position in seconds |
| Music | same words | same | **C** (KIN) both in seconds. **C** forum threads 798267 and 801357: on 26 `current track` can fail for streamed songs. Read each value in its own `try` |
| TV | same words as Music | same | **I** |
| QuickTime Player | `current time`, `duration`, `playing`, `rate`, `name` of `document 1` | `set current time of document 1 to x` | **I**, `rate` also sets speed |
| VLC | `current time`, `duration of current item`, `name of current item`, `playing` | `set current time to x` | **C** (VLC source) whole seconds; `play` is really play/pause |
| IINA | none | none | **C** (IINA source) no dictionary, and `iina://` only opens things. Arrow keys |
| Safari | `do JavaScript js in current tab of window 1` | same | **C** Apple: Settings, Developer, Automation, "Allow JavaScript from Apple Events". Show developer features in Advanced first |
| Chrome, Brave, Edge, Arc | `execute active tab of window 1 javascript js` | same | **C** (CR) View, Developer, "Allow JavaScript from Apple Events", off by default. Runs in an isolated world: page elements yes, page variables no |

- Transport words: `playpause`, `next track`, `previous track` (**C** BN).
- Page script: choose the playing `video` or `audio` element, else the largest with a duration. Set `currentTime`, `playbackRate`. Netflix breaks when a
  script moves the video itself (**I**, widely reported), so we do not seek there.
- Permission: Automation, once per app. Info.plist needs `NSAppleEventsUsageDescription`; a hardened app also `com.apple.security.automation.apple-events` (**C** KIN).
- Without asking: Spotify posts `com.spotify.client.PlaybackStateChanged` and Music `com.apple.Music.playerInfo` as distributed notifications, with
  title, state and times (**C** BN uses them). They tell us who is playing with no permission.
- NSAppleScript: Apple's older threading guide lists it as main thread only (**I**, not fetched). **C** KIN runs all of its scripts on one private serial
  queue, on 13 to 27. We do the same: one queue, compiled once, called through a handler so numbers never pass through a locale.
  osascript starts a process each time, so it is wrong for seeking at 8 a second.

### 6. Media keys

- `NSEvent.otherEvent(with: .systemDefined, subtype: 8, data1: key << 16 | (0xA or 0xB) << 8)` posted to `.cghidEventTap`. Play 16, next 17,
  previous 18 (**C** SDK ev_keymap.h, KIN). Public, needs Accessibility. macOS decides which player gets them. Last resort only.

### 7. Screenshots and recording

- Area and whole display: press the person's own shortcut. IDs 28 display to file, 29 to clipboard, 30 area to file, 31 to clipboard, 184 the toolbar
  (**C** CGSInternal, GH). macOS takes the picture, so Accessibility is enough and Screen Recording is not needed.
- **C** (GH, measured on 26.6) `com.apple.symbolichotkeys` holds only changed entries, often without keys. Ask the window server first:
  `CGSGetSymbolicHotKeyValue(int id, UniChar *char, UniChar *key, uint32 *flags)`, `CGSIsSymbolicHotKeyEnabled(int)` (private, no permission, in both SDKs).
  Key 0xFFFF means unassigned (**C** LM). Then the preference file, then Apple's defaults.
- Toolbar: open `/System/Applications/Utilities/Screenshot.app`. No permission.
- Front window: `/usr/sbin/screencapture -o -l<windowID> file`, id from `CGWindowListCopyWindowInfo`. Recording: `screencapture -v file`
  (**C** man page for the flags). macOS charges the capture to TouchDeck, so Screen Recording is needed (**I**).
- Stopping a recording: the man page is silent. **I** it waits for a key on its input, or SIGINT, then finishes the file. We keep its input open, send
  a byte, then SIGINT, and wait for the file. No force kill: that loses the movie. **C** ⇧⌘6 is taken on 27 (support.apple.com/102650).
- Folder: `com.apple.screencapture` `location`, else the Desktop.

### 8. Lock, display, sleep

- Lock: `int SACLockScreenImmediate(void)` in login.framework (private, in both SDKs, no permission). Its answer is undocumented, so we check
  `CGSessionCopyCurrentDictionary()["CGSSessionScreenIsLocked"]`. Fallback: ⌃⌘Q with Accessibility (**C** Apple 102650).
- Display off: `/usr/bin/pmset displaysleepnow` (**C** KIN). Sleep: `/usr/bin/pmset sleepnow`. No permission, no root (**I**).
- Screen saver: open `/System/Library/CoreServices/ScreenSaverEngine.app`. Not an action in v1.

### 9. Do Not Disturb

- No public way to set a Focus. Symbolic hot key 175 is "Turn Do Not Disturb On/Off" (**I**, not in GH's table), with no keys by default. If the person gives
  it keys in System Settings, Keyboard, Keyboard Shortcuts, Mission Control, we press them (Accessibility). Otherwise unavailable, with that explanation.
- Alternative the person can build: a shortcut with "Set Focus", run by "Run a shortcut". No Accessibility needed.

### 10. Mission Control, spaces, Spotlight, emoji, clipboard

- `CGError CoreDockSendNotification(CFStringRef, int)` with `com.apple.expose.awake`, `com.apple.expose.front.awake`, `com.apple.showdesktop.awake`
  (private, no permission; **C** LM still uses it, symbol in both SDKs). **C** (AT) on 27 another process draws Mission Control, and the Dock no longer announces it.
  **U** whether 27.3 obeys the call. Fallbacks: hot keys 32, 33, 36, and `/System/Applications/Mission Control.app`.
- Spaces: hot keys 79 left, 81 right (**C** CGSInternal, LM). **C** (KIN) arrow keys need the fn and keypad flags or the system ignores them.
- App switcher: hold ⌘, press ⇥ per step, release ⌘. Spotlight: 64. Emoji: ⌃⌘Space, id 50 when assigned. fn-E also works (**C** Apple).
- Clipboard history, 26 and later: ⌘Space, then ⌘4 (**C** macrumors.com how-to). Settings, Spotlight can switch it off (26.1).

### 11. Windows

- `kAXFocusedWindowAttribute`, `kAXPositionAttribute`, `kAXSizeAttribute`, `kAXMinimizedAttribute`. Public, Accessibility.
- **C** (RE, KIN) Set size, position, size again. Accessibility counts down from the top left of the first screen, AppKit up from its bottom left:
  `y = primaryHeight - rect.maxY`. The first screen is `NSScreen.screens[0]`, never `NSScreen.main`.
- **C** (RE) `AXEnhancedUserInterface` makes Chromium animate frames and land wrong. Switch it off for the move, back on after, but not for Chromium browsers.
- Skip full-screen windows (`AXFullScreen`). Set a 0.25 s messaging timeout. **C** (RE) on 27.3 one app may be off limits while others work.

### 12. Posting keys and text

- `CGEventPost` to `.cghidEventTap` for system shortcuts, to the session for app shortcuts. Accessibility.
- Set `flags` on every event. Arrows need `.maskNumericPad` and `.maskSecondaryFn`, F-keys `.maskSecondaryFn` (**C** KIN).
  Release modifiers with their own `flagsChanged` events or ⌘ sticks (**C** LM, KIN). **C** (LM) a private event source leaks 16 KB each: make one.
- Key codes are positions, not letters. ⌘Z, ⌘V and others are looked up in the current layout with `UCKeyTranslate` (**C** LM, Sauce).
- Text: put it on the pasteboard, press ⌘V, put the old contents back if nothing else changed them. **C** (SDK NSPasteboard.h) from 15.4 macOS can ask
  before an app reads the clipboard (`accessBehavior`). Where it asks or refuses, we type the text as Unicode events and leave the clipboard alone.
- Secure input (a password field, or Terminal's own setting) stops apps from reading keys, not from pressing them (**I**), so we do not check it.

### 13. App in front

- `NSWorkspace.didActivateApplicationNotification`, public. Skip TouchDeck itself and keep the last real app (**C** KIN). Full screen changes nothing.

### 14. Login item

- `SMAppService.mainApp.register()`, `.status`. **C** (KIN) `.notFound` when macOS does not know the app, `.requiresApproval` when the person switched it off.
  **I** ad-hoc signing works; a rebuild may ask again.

### 15. Permission checks

| Need | Ask quietly | Request | Pane |
|---|---|---|---|
| Accessibility | above, off the main thread | prompt option up to 27.2, then the pane | `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` |
| Screen Recording | `CGPreflightScreenCaptureAccess()`; **C** (AT) frozen until relaunch, but other apps' window titles appear at once | `CGRequestScreenCaptureAccess()` | `…?Privacy_ScreenCapture` |
| Automation | `AEDeterminePermissionToAutomateTarget(…, false)`: 0 yes, -1743 no, -1744 not asked, -600 not running. **C** (SDK) not on the main thread | same with `true` | `…?Privacy_Automation` |

- **C** (AT, measured on 27) `TCCAccessPreflight(service, nil)` (private) answers 2 while the app has no entry in the list, and 0 once it has one, on or off.
  So it says "never asked", not "allowed". We use it for nothing else.
- **C** (KIN, EP) An ad-hoc signature is a hash of the build, so each rebuild is a new app to macOS and loses its grants. A fixed certificate keeps them,
  self-signed or a free "Apple Development" one (**I**, valid one year). Build with the same one each time.

### 16. Commands and Shortcuts

- `/usr/bin/shortcuts run <name>` and `list`, with the name as an argument, never through a shell (**C** KIN). No permission.
- Shell: `/bin/zsh -lc <text>` in its own process group through `posix_spawn`, so a timeout can end the whole tree with `kill(-pid)`.
  Finder-launched apps get a bare PATH; `-l` reads the person's profile. Input is closed. Never as root.

### Risks to check on the real Mac

1. 27.3 Accessibility scope: we ask for the whole Mac and say so when only some apps are allowed.
2. MediaRemote commands from our own process, and the osascript read.
3. `CoreDockSendNotification` for Mission Control.
4. Keyboard light setter.
5. Recording stop: the file must open afterwards.
