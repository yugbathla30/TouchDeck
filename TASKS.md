# Tasks

Kept up to date while TouchDeck was built. `x` done, `~` done but only provable on the real Mac, blank not done.

## Phase 1. Reconnaissance
- [x] Research competitors, trackpad input and system integrations, `RESEARCH.md`
- [x] Find a way to compile for macOS without a shell on the Mac

## Phase 2. Architecture
- [x] Modules, protocols, event and action models, profiles, storage, `ARCHITECTURE.md`

## Phase 3. Hardware proof of concept
- [x] Standalone probe that logs raw contacts and compares four ways of holding the pointer
- [ ] Probe run on the MacBook Air

## Phase 4. Design
- [x] Design tokens, icon, main window, Studio, settings, onboarding, HUD, menu bar

## Phase 5. Core engineering
- [x] Gesture engine
- [ ] Trackpad provider, pointer hold, click filter, haptics
- [x] Action registry, catalogue and runner
- [ ] System integrations
- [x] Saving, backup, import and export

## Phase 6. Advanced features
- [x] App profiles with inheritance and per-zone changes
- [ ] Media integrations
- [x] Custom zones drawn on the pad
- [x] Approvals for imported commands, shortcuts and links

## Phase 7. Validation
- [ ] Unit tests on Linux
- [ ] Unit tests, self-test, screens and measurements on the Mac
- [ ] Independent review

## Phase 8. Delivery
- [ ] Signed `TouchDeck.app`
- [ ] README, TESTING, KNOWN_LIMITATIONS, BUILD_AND_INSTALL
