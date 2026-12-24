# Privacy

TouchDeck has no account, no analytics, no crash reporting and no server. It makes no network requests of its own. The only
way it reaches the network is through something you chose: a link you put on a gesture, or a command or shortcut you wrote.

## What it reads

| Data | Why | Where it goes |
|---|---|---|
| Finger positions, sizes and pressure on the trackpad | To recognise gestures | Used in memory and dropped. Never written to disk, never sent. |
| Which app is in front | To choose its profile | Kept in memory. |
| Seconds since the last key press and the last click | To ignore palms while typing and to tell clicks from taps | A number from macOS. TouchDeck cannot see which key it was. |
| Modifier keys held at the moment you touch a zone | For gestures that use them | Not kept. |
| Title, position and length of what is playing | To show and move the position, only during a media gesture | Kept in memory while the gesture runs. |
| Names of your installed apps and shortcuts | For the lists you choose from | Kept in memory. |

## What it saves

Everything is in `~/Library/Application Support/TouchDeck`, in readable files:

- `Setup.json`: your zones, profiles and gesture settings. `Setup backup.json`: the version before it.
- The commands, shortcuts and links you approved. They are kept apart from the setup, so an exported file never carries them.

App preferences, such as the appearance, are in macOS's own preferences under `com.yug.TouchDeck`.

## Permissions

TouchDeck asks for nothing when it starts. Each permission is requested when you switch on something that needs it.

| Permission | Used for | Without it |
|---|---|---|
| None | Reading the trackpad, brightness, volume, mute, keyboard light, haptics, holding the pointer still, opening apps and links, Mission Control, locking, sleep | |
| Accessibility | Pressing keyboard shortcuts, scrolling, moving windows, pasting text, and stopping a zone tap from also clicking | Those actions say what they need. Everything else keeps working. |
| Automation, once per app | Reading and moving the position in Spotify, Music, QuickTime Player, VLC, Safari or Chrome | Play, pause and track changes may still work. |
| Screen Recording | A picture of the front window, and recording the display | Area and whole-display screenshots still work, because macOS takes them. |
| Input Monitoring | Never used, never requested | |

Accessibility is a broad permission: macOS does not offer a narrower one for pressing keys. TouchDeck's click filter receives
click and scroll events only. It never asks macOS for key events.

## Commands you write

"Run a command" runs with your own account's access, in a separate process, without administrator rights, and is stopped after
60 seconds. A command, shortcut or link that arrives in an imported setup is blocked until you approve that exact text.

## Private Apple frameworks

TouchDeck reads the trackpad through MultitouchSupport and changes brightness through DisplayServices and CoreBrightness. Apple does
not document these. They run on your Mac like any other system library and send nothing anywhere.
