// Private API: CoreBrightness.framework, class KeyboardBrightnessClient (copyKeyboardBacklightIDs,
// isKeyboardBuiltIn:, brightnessForKeyboard:, setBrightness:forKeyboard:).
import Foundation
import ObjectiveC

final class KeyboardLightAPI: @unchecked Sendable {
    private typealias Read = @convention(c) (NSObject, Selector, UInt64) -> Float
    private typealias Write = @convention(c) (NSObject, Selector, Float, UInt64) -> ObjCBool
    private typealias Ask = @convention(c) (NSObject, Selector, UInt64) -> ObjCBool

    private static let readName = NSSelectorFromString("brightnessForKeyboard:")
    private static let writeName = NSSelectorFromString("setBrightness:forKeyboard:")
    private static let builtInName = NSSelectorFromString("isKeyboardBuiltIn:")
    private static let listName = NSSelectorFromString("copyKeyboardBacklightIDs")

    private let client: NSObject
    private let read: Read
    private let write: Write
    private let keyboard: UInt64

    /// Nil when the class or a method changed, or when no keyboard has a light.
    init?() {
        guard Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework")?.load() == true,
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        let client = type.init()
        guard let read = Self.method(Self.readName, "f@:Q", of: client, as: Read.self),
              let write = Self.method(Self.writeName, "B@:fQ", of: client, as: Write.self),
              Self.method(Self.listName, "@@:", of: client, as: UnsafeRawPointer.self) != nil,
              let ids = client.perform(Self.listName)?.takeRetainedValue() as? [NSNumber], !ids.isEmpty else { return nil }
        let isBuiltIn = Self.method(Self.builtInName, "B@:Q", of: client, as: Ask.self)
        self.client = client
        self.read = read
        self.write = write
        keyboard = (ids.first { isBuiltIn?(client, Self.builtInName, $0.uint64Value).boolValue == true } ?? ids[0]).uint64Value
    }

    var brightness: Float? {
        let value = read(client, Self.readName, keyboard)
        return value.isFinite ? min(1, max(0, value)) : nil
    }

    func setBrightness(_ value: Float) -> Bool { write(client, Self.writeName, value, keyboard).boolValue }

    /// The method's code, only if its arguments and result are still the expected ones.
    private static func method<T>(_ name: Selector, _ expected: String, of object: NSObject, as type: T.Type) -> T? {
        guard let method = class_getInstanceMethod(Swift.type(of: object), name), let encoding = method_getTypeEncoding(method) else { return nil }
        // BOOL is "B" on Apple silicon and "c" on Intel. Digits are stack offsets.
        let found = String(cString: encoding).filter { !$0.isNumber }.replacingOccurrences(of: "c", with: "B")
        guard found == expected else { return nil }
        return unsafeBitCast(method_getImplementation(method), to: type)
    }
}
