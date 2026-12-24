# Building without Xcode

Compiles TouchDeck on Linux for ARM, in a virtual machine on a Mac, against the macOS SDK that Xcode installed there. You do not need
this if you have Xcode; use `Scripts/build-app.sh` and `Scripts/package-dmg.sh`.

```sh
export SDK=/path/to/MacOSX15.4.sdk    # from /Library/Developer/CommandLineTools/SDKs
Scripts/cross-build/setup.sh          # once: about 600 MB, into ~/tc
Scripts/cross-build/build.sh          # makes build/TouchDeck.app
Scripts/cross-build/make-dmg.sh       # packs it into dist; see the file for what it needs
```

- The compiler is Ubuntu 26.04's Swift 6.1.3. It understands SDKs up to 15.4. The 26 SDKs need Swift 6.2.
- Apple's licence allows its SDK on Apple hardware only, so do this in a virtual machine on a Mac.
- The Swift package's own linker refuses to make macOS programs, so LLVM's is used.
