# Build and install

## Install from the disk image

1. Open `TouchDeck-<version>.dmg` and drag TouchDeck to Applications.
2. Open it. macOS stops it the first time, because it is not notarised: open System Settings, Privacy & Security, and choose **Open Anyway**.
3. The introduction shows the edges and lets you try them.

To check a download, put the `.sha256` file beside it and run `shasum -a 256 -c TouchDeck-<version>.dmg.sha256`.

TouchDeck lives in the menu bar. If you hide its icon, open the app again from Applications to get the window back.

To remove it: switch off "Open at login" in its Settings, quit it from the menu bar and delete the app. Its files go with

```sh
rm -r ~/Library/Application\ Support/TouchDeck
defaults delete com.yug.TouchDeck
```

## Build it yourself

You need Xcode 16 or later, or its command line tools.

```sh
Scripts/build-app.sh             # makes build/TouchDeck.app
Scripts/build-app.sh --install   # also puts it in ~/Applications and opens it
swift test                       # runs the unit tests
```

The script builds in Swift 6 mode and tries again in Swift 5 mode if a newer SDK is stricter than the one this was written against.

A build with your own Xcode is worth having on macOS 26 and later: macOS gives an app its newer look only when it was built with the matching SDK.

## Signing, and why permissions disappear after a rebuild

macOS ties Accessibility and other permissions to an app's signature.

| Signature | How you get it | After a rebuild |
|---|---|---|
| Ad hoc, "for this Mac only" | default when you have no certificate; also the disk image | every build counts as a new app: allow Accessibility again |
| Apple Development | free, made by Xcode for any Apple ID (Xcode, Settings, Accounts, Manage Certificates) | permissions stay |
| Developer ID | paid developer account | permissions stay, and others can install it |

`build-app.sh` uses an Apple Development or Developer ID certificate if it finds one. If a stale entry stops working, remove TouchDeck from the list in System
Settings and add it again.

## Make a release

```sh
Scripts/package-dmg.sh     # makes dist/TouchDeck-<version>.dmg and its checksum
```

On GitHub, a tag does the same and drafts a release with both files attached. So does **Run workflow** on the Actions page, without a tag:

1. Set the version in `Resources/Info.plist` and commit.
2. `git tag v1.0.0 && git push origin v1.0.0`. The tag must match the version.
3. When the Release workflow has finished, read the draft over and publish it.

### Without the warning

**The disk image is not notarised.** That takes a paid Apple developer account. Save its login once, then name the certificate and the profile:

```sh
xcrun notarytool store-credentials touchdeck
SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE=touchdeck Scripts/package-dmg.sh
```

Notarisation checks for malware and the hardened runtime, not for private API use, so TouchDeck should pass. The Mac App Store is not possible: it allows public
APIs only, and reading the trackpad for the whole Mac needs a private one and no sandbox.

`package-dmg.sh` refuses an Apple Development certificate, because its name often holds a phone number or an email address that anyone could read from the app.

## Without Xcode

`Scripts/cross-build` compiles and packs the app on Linux against the macOS SDK. See the README there.
