import CMultitouch
import CoreFoundation
import TouchDeckCore

/// Apple's private MultitouchSupport framework. Nothing links against it.
struct MultitouchLibrary: @unchecked Sendable {
    typealias Device = UnsafeMutableRawPointer
    typealias Actuator = UnsafeMutableRawPointer

    let createList: @convention(c) () -> Unmanaged<CFArray>?
    let register: @convention(c) (Device, CMTFrameCallback) -> Void
    let unregister: @convention(c) (Device, CMTFrameCallback) -> Void
    /// Zero means success.
    let start: @convention(c) (Device, Int32) -> Int32
    let stop: @convention(c) (Device) -> Int32

    // Nice to have: without these TouchDeck still reads fingers.
    let createDefault: (@convention(c) () -> Unmanaged<AnyObject>?)?
    let surface: (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32)?
    let grid: (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32)?
    let family: (@convention(c) (Device, UnsafeMutablePointer<Int32>) -> Int32)?
    let identifier: (@convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32)?
    let isBuiltIn: (@convention(c) (Device) -> Bool)?
    let supportsForce: (@convention(c) (Device) -> Bool)?
    let supportsActuation: (@convention(c) (Device) -> Bool)?
    let createActuator: (@convention(c) (UInt64) -> Actuator?)?
    let openActuator: (@convention(c) (Actuator, UInt32) -> Int32)?
    let closeActuator: (@convention(c) (Actuator) -> Int32)?
    let actuate: (@convention(c) (Actuator, Int32, UInt32, Float, Float) -> Int32)?

    static let shared: Result<MultitouchLibrary, InputError> = {
        guard let library = SystemLibrary("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport") else {
            return .failure(.frameworkUnavailable("This version of macOS does not let TouchDeck read the trackpad."))
        }
        guard let createList = library.function("MTDeviceCreateList", as: (@convention(c) () -> Unmanaged<CFArray>?).self),
              let register = library.function("MTRegisterContactFrameCallback", as: (@convention(c) (Device, CMTFrameCallback) -> Void).self),
              let unregister = library.function("MTUnregisterContactFrameCallback", as: (@convention(c) (Device, CMTFrameCallback) -> Void).self),
              let start = library.function("MTDeviceStart", as: (@convention(c) (Device, Int32) -> Int32).self),
              let stop = library.function("MTDeviceStop", as: (@convention(c) (Device) -> Int32).self) else {
            return .failure(.frameworkUnavailable("macOS changed how trackpads are read. TouchDeck needs an update."))
        }
        return .success(MultitouchLibrary(
            createList: createList, register: register, unregister: unregister, start: start, stop: stop,
            createDefault: library.function("MTDeviceCreateDefault"),
            surface: library.function("MTDeviceGetSensorSurfaceDimensions"), grid: library.function("MTDeviceGetSensorDimensions"),
            family: library.function("MTDeviceGetFamilyID"), identifier: library.function("MTDeviceGetDeviceID"),
            isBuiltIn: library.function("MTDeviceIsBuiltIn"), supportsForce: library.function("MTDeviceSupportsForce"),
            supportsActuation: library.function("MTDeviceSupportsActuation"), createActuator: library.function("MTActuatorCreateFromDeviceID"),
            openActuator: library.function("MTActuatorOpen"), closeActuator: library.function("MTActuatorClose"),
            actuate: library.function("MTActuatorActuate")))
    }()

    /// Every trackpad connected now, and what keeps them alive.
    func trackpads() -> (owner: AnyObject, trackpads: [(device: Device, info: TrackpadDevice)])? {
        if let list = createList()?.takeRetainedValue() {
            let devices = (0..<CFArrayGetCount(list)).compactMap { CFArrayGetValueAtIndex(list, $0).map { UnsafeMutableRawPointer(mutating: $0) } }
            let trackpads = devices.compactMap { device in trackpad(device).map { (device, $0) } }
            if !trackpads.isEmpty { return (list, trackpads) }
        }
        // Second choice only: on some Macs the default device is not the trackpad at all.
        guard let owner = createDefault?()?.takeRetainedValue() else { return nil }
        let device = Unmanaged.passUnretained(owner).toOpaque()
        return trackpad(device).map { (owner, [(device, $0)]) }
    }

    /// Describes a trackpad, or returns nil for a surface that is not one.
    ///
    /// A Magic Mouse is 5 cm wide and taller than it is wide, and the strip above some
    /// keyboards is a few millimetres tall, so size tells them apart from every trackpad
    /// Apple has made. The family number is only needed when a device reports no size.
    private func trackpad(_ device: Device) -> TrackpadDevice? {
        func pair(_ read: (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32)?) -> (Int32, Int32)? {
            var a: Int32 = 0, b: Int32 = 0
            guard let read, read(device, &a, &b) == 0, a > 0, b > 0 else { return nil }
            return (a, b)
        }
        let size: SurfaceSize
        if let (width, height) = pair(surface) {
            // Hundredths of a millimetre.
            size = SurfaceSize(width: Double(width) / 100, height: Double(height) / 100)
            guard size.width >= 80, size.height >= 45 else { return nil }
        } else {
            var number: Int32 = 0
            let magicMouse: Int32 = 112
            if let family, family(device, &number) == 0, number == magicMouse { return nil }
            if let (rows, columns) = pair(grid), min(rows, columns) < 10 { return nil }
            size = .fallback
        }
        var id: UInt64 = 0
        if let identifier, identifier(device, &id) != 0 { id = 0 }
        return TrackpadDevice(id: id, isBuiltIn: isBuiltIn?(device) ?? false, surface: size,
                              supportsForce: supportsForce?(device) ?? false, supportsHaptics: supportsActuation?(device) ?? false)
    }
}
