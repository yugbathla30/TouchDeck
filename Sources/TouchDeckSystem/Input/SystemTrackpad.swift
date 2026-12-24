import CoreFoundation

/// What the person chose for the trackpad in System Settings, as far as it matters here.
public enum SystemTrackpad {
    /// Whether macOS turns a tap into a click. Built-in and wireless trackpads each have their own setting.
    public static var tapToClick: Bool {
        ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"].contains { domain in
            CFPreferencesAppSynchronize(domain as CFString)
            return CFPreferencesGetAppBooleanValue("Clicking" as CFString, domain as CFString, nil)
        }
    }
}
