# Build and install

## Install the ready-made app

`TouchDeck.app` in this folder is built for Apple silicon and macOS 14 or later.

1. Drag `TouchDeck.app` into your Applications folder.
2. Open it. If macOS says it cannot check the app, open System Settings, Privacy & Security, and choose **Open Anyway**. This happens only if the app was
   downloaded; a copy that was made on this Mac opens straight away.
3. The introduction shows the edges and lets you try them.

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
The ready-made app was built with the macOS 15.4 SDK.

## Signing, and why permissions disappear after a rebuild

macOS ties Accessibility and other permissions to an app's signature.

| Signature | How you get it | After a rebuild |
|---|---|---|
| Ad hoc, "for this Mac only" | default when you have no certificate; also the ready-made app | every build counts as a new app: allow Accessibility again |
| Apple Development | free, made by Xcode for any Apple ID (Xcode, Settings, Accounts, Manage Certificates) | permissions stay |
| Developer ID | paid developer account | permissions stay, and others can install it |

`build-app.sh` uses an Apple Development or Developer ID certificate if it finds one. If a stale entry stops working, remove TouchDeck from the list in System
Settings and add it again.

## Giving it to other people

Not done, and not claimed: **this build is not notarised.** It would take a paid developer account and these steps:

```sh
codesign --force --options runtime --timestamp --entitlements Resources/TouchDeck.entitlements --sign "Developer ID Application: …" build/TouchDeck.app
ditto -c -k --keepParent build/TouchDeck.app TouchDeck.zip
xcrun notarytool submit TouchDeck.zip --keychain-profile … --wait
xcrun stapler staple build/TouchDeck.app
```

Notarisation checks for malware and the hardened runtime, not for private API use, so TouchDeck should pass. The Mac App Store is not possible: it allows public
APIs only, and reading the trackpad for the whole Mac needs a private one and no sandbox.

## How the ready-made app was built

It was compiled on Linux, in the virtual machine that runs on this same Mac, with Swift 6.1.3 against the macOS 15.4 SDK installed by Xcode, linked with LLVM's
linker and signed ad hoc. It has not been through Xcode. `Verify TouchDeck.command` builds a second copy with Xcode and compares notes.
