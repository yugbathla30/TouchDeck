# Pictures to capture

The README has a place ready for each of these. Save the file under the name given in `docs/assets`, then remove the comment marks around its line in `README.md`.

Before you start: light appearance, a plain desktop picture, Do Not Disturb on, and no private windows in view. Keep each recording under 10 MB.

| # | File | Size | What to show |
|---|---|---|---|
| 1 | `demo.gif` | 1720 × 968, 8 to 12 s | A phone above the MacBook, trackpad and display both in view. Slide up and down the left edge, then the right edge, then double tap to mute. The panel must be readable |
| 2 | `draw-a-zone.gif` | 1520 × 950, 8 to 12 s | Screen recording of Trackpad Studio. Drag on the empty middle to draw a zone, choose **Add**, pick a double tap, choose an action |
| 3 | `hud.png` | about 840 wide | The panel while you slide for brightness, over a real app |
| 4 | `settings.png` | the whole window | The Settings page with TouchDeck in front, so the switches show their colour |
| 5 | `open-anyway.png` | about 1240 wide | System Settings, Privacy & Security, with the **Open Anyway** button. Shows only right after the first try to open a downloaded copy |
| 6 | `permissions.png` | about 1520 wide | Settings, "Privacy and permissions", with at least one permission granted |

Optional: replace `studio-light.png`, `studio-dark.png`, `profile-*.png` and `actions-*.png` with windows captured in front. They were drawn by the app in the background, so their
switches are grey.

## How

- **A window:** <kbd>⇧</kbd><kbd>⌘</kbd><kbd>4</kbd>, then <kbd>Space</kbd>, then click it. Hold <kbd>⌥</kbd> while clicking to leave out the shadow.
- **A recording:** <kbd>⇧</kbd><kbd>⌘</kbd><kbd>5</kbd>, record a part of the display. Then, with `ffmpeg`:

  ```sh
  ffmpeg -i recording.mov -vf "fps=15,scale=1520:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" draw-a-zone.gif
  ```

- **Every screen at once,** drawn by the app itself in light and dark:

  ```sh
  open -n -W /Applications/TouchDeck.app --args --render "$HOME/Desktop/TouchDeck screens"
  ```

The diagrams come from `Scripts/make-diagrams.py`.
