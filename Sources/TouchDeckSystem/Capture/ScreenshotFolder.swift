import Foundation

/// Where and how the person saves screenshots, as set in the macOS screenshot tools.
struct ScreenshotFolder: Sendable {
    private static func setting(_ key: String) -> Any? { CFPreferencesCopyAppValue(key as CFString, "com.apple.screencapture" as CFString) }

    static var url: URL {
        CFPreferencesAppSynchronize("com.apple.screencapture" as CFString)
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory())
        guard let path = setting("location") as? String else { return desktop }
        let folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder) && isFolder.boolValue ? folder : desktop
    }

    static var pictureType: String {
        let type = (setting("type") as? String)?.lowercased() ?? "png"
        return ["png", "jpg", "heic", "tiff", "pdf"].contains(type) ? type : "png"
    }

    static var hidesShadow: Bool { setting("disable-shadow") as? Bool ?? false }

    /// A name macOS itself could have chosen, never one that exists.
    static func newFile(_ kind: String, _ type: String) -> URL {
        let folder = url, format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let name = "\(kind) \(format.string(from: Date()))"
        var file = folder.appendingPathComponent("\(name).\(type)"), n = 2
        while FileManager.default.fileExists(atPath: file.path) {
            file = folder.appendingPathComponent("\(name) \(n).\(type)")
            n += 1
        }
        return file
    }

    static func hasContent(_ file: URL) -> Bool { ((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) > 0 }
}
