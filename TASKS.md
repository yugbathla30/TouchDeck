# Tasks

`x` done. `Mac` needs the real MacBook Air, and is not called done until it has run there.

## Phase 1. Reconnaissance
- [x] Research competitors, trackpad input and system integrations: `RESEARCH.md`
- [x] Cross-compile for macOS from Linux

## Phase 2. Architecture
- [x] Modules, protocols, event and action models, profiles, storage: `ARCHITECTURE.md`

## Phase 3. Hardware proof of concept
- [x] Standalone probe that logs raw contacts and compares four ways of holding the pointer
- [x] Mac: run the probe

## Phase 4. Design
- [x] Design tokens, icon, main window, Studio, settings, introduction, HUD, menu bar
- [x] Mac: look at every screen, light and dark

## Phase 5. Core engineering
- [x] Gesture engine, trackpad provider, public fallback, pointer hold, click filter, haptics
- [x] Action registry, 49 actions, runner, system integrations
- [x] Saving, backup, import and export

## Phase 6. Advanced features
- [x] App profiles with inheritance; five ready-made ones
- [x] Media integrations: Spotify, Music, QuickTime Player, VLC, Safari, Chrome and its relatives, arrow keys elsewhere
- [x] Custom zones drawn on the pad
- [x] Approvals for imported commands, shortcuts, links and projects

## Phase 7. Validation
- [x] Unit tests in Swift 6 mode
- [x] Independent review: 30 findings, all fixed or answered
- [x] Mac: native build and system tests with Xcode
- [x] Mac: self-test; replaying recorded touches found and fixed two faults
- [ ] Mac: live check of the finished app, with CPU and memory while sliding and pointing
- [ ] Mac: media, permissions, sleep and wake, several displays

## Phase 8. Delivery
- [x] `Scripts/package-dmg.sh`, and a GitHub workflow that drafts a release from a tag
- [ ] Notarised with a Developer ID
- [x] README, TESTING, KNOWN_LIMITATIONS, BUILD_AND_INSTALL, PRIVACY
