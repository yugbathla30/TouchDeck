// Private API: DisplayServices.framework (DisplayServicesGetBrightness, DisplayServicesSetBrightness).
import CoreGraphics

struct DisplayServicesAPI: @unchecked Sendable {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private let get: Get
    private let set: Set

    init?() {
        guard let library = SystemLibrary("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"),
              let get = library.function("DisplayServicesGetBrightness", as: Get.self),
              let set = library.function("DisplayServicesSetBrightness", as: Set.self) else { return nil }
        self.get = get
        self.set = set
    }

    func brightness(of display: CGDirectDisplayID) -> Float? {
        var value: Float = 0
        guard get(display, &value) == 0, value.isFinite else { return nil }
        return min(1, max(0, value))
    }

    func setBrightness(_ value: Float, of display: CGDirectDisplayID) -> Bool { set(display, value) == 0 }
}
