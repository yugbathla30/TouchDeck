import AppKit

/// What a script answered, in types that can cross threads.
enum ScriptReply: Equatable, Sendable {
    case none, text(String), number(Double), flag(Bool), list([ScriptReply])

    init(_ reply: NSAppleEventDescriptor) {
        switch reply.descriptorType {
        case typeAEList: self = .list((0..<max(0, reply.numberOfItems)).map { reply.atIndex($0 + 1).map(ScriptReply.init) ?? .none })
        case typeTrue: self = .flag(true)
        case typeFalse: self = .flag(false)
        case typeBoolean: self = .flag(reply.booleanValue)
        case typeSInt16, typeSInt32, typeUInt32, typeSInt64, typeIEEE32BitFloatingPoint, typeIEEE64BitFloatingPoint: self = .number(reply.doubleValue)
        case typeType, typeNull: self = .none
        default: self = reply.stringValue.map(ScriptReply.text) ?? .none
        }
    }

    var text: String? { if case .text(let v) = self { v } else { nil } }
    var number: Double? { if case .number(let v) = self, v.isFinite { v } else { nil } }
    var flag: Bool? { if case .flag(let v) = self { v } else { nil } }
    var list: [ScriptReply] { if case .list(let v) = self { v } else { [] } }
}

enum ScriptArgument: Sendable {
    case text(String), number(Double), integer(Int)

    var descriptor: NSAppleEventDescriptor {
        switch self {
        case .text(let v): NSAppleEventDescriptor(string: v)
        case .number(let v): NSAppleEventDescriptor(double: v)
        case .integer(let v): NSAppleEventDescriptor(int32: Int32(clamping: v))
        }
    }
}

enum ScriptProblem: Error, Equatable, Sendable {
    /// macOS has not been asked, or the person said no.
    case notAllowed
    case notRunning
    case timedOut
    /// The browser refuses JavaScript from other apps until a setting is switched on.
    case javaScriptIsOff
    case failed(Int, String)
}

/// Runs AppleScript away from the main thread. Every script runs on this one queue: the
/// language keeps shared state, and two threads must not use it at once. A script is
/// compiled the first time and then called through its handlers, so a seek costs one
/// Apple event and its number never passes through text.
final class ScriptRunner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "TouchDeck.scripts", qos: .userInitiated)
    // Used only on `queue`.
    private var compiled: [String: NSAppleScript] = [:]

    /// Calls a handler. Never starts the app, and never makes macOS ask for permission.
    func call(_ handler: String, _ arguments: [ScriptArgument] = [], in source: String, app bundleID: String, timeout: TimeInterval = 3) async throws -> ScriptReply {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ScriptReply, any Error>) in
            let first = FirstResult(continuation)
            queue.async { first.finish(Result { try self.execute(handler, arguments, source, bundleID) }) }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + timeout) { first.finish(.failure(ScriptProblem.timedOut)) }
        }
    }

    private func execute(_ handler: String, _ arguments: [ScriptArgument], _ source: String, _ bundleID: String) throws -> ScriptReply {
        switch AutomationAccess.check(bundleID) {
        case .granted, .unknown: break
        case .notRunning: throw ScriptProblem.notRunning
        case .denied, .notAsked: throw ScriptProblem.notAllowed
        }
        return try autoreleasepool {
            let script = try compiled[source] ?? compile(source)
            compiled[source] = script
            var error: NSDictionary?
            let reply = script.executeAppleEvent(Self.event(calling: handler, arguments), error: &error)
            if let error { throw Self.problem(error) }
            return ScriptReply(reply)
        }
    }

    private func compile(_ source: String) throws -> NSAppleScript {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source), script.compileAndReturnError(&error) else {
            throw error.map(Self.problem) ?? ScriptProblem.failed(0, "The script could not be read.")
        }
        return script
    }

    /// The event AppleScript understands as "call this handler with these values".
    private static func event(calling handler: String, _ arguments: [ScriptArgument]) -> NSAppleEventDescriptor {
        let list = NSAppleEventDescriptor.list()
        for (i, argument) in arguments.enumerated() { list.insert(argument.descriptor, at: i + 1) }
        let event = NSAppleEventDescriptor(eventClass: fourCharCode("ascr"), eventID: fourCharCode("psbr"),
                                           targetDescriptor: .currentProcess(), returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setDescriptor(NSAppleEventDescriptor(string: handler), forKeyword: fourCharCode("snam"))
        event.setDescriptor(list, forKeyword: keyDirectObject)
        return event
    }

    private static func problem(_ error: NSDictionary) -> ScriptProblem {
        let number = (error[NSAppleScript.errorNumber] as? NSNumber)?.intValue ?? 0
        let message = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
        return switch number {
        case -1743, -1744: .notAllowed
        case -600, -609, -10810: .notRunning
        case -1712: .timedOut
        // Safari answers 8 and Chromium 12 when their Apple events setting is off.
        case 8, 12: .javaScriptIsOff
        default: message.contains("JavaScript") && message.contains("Apple") ? .javaScriptIsOff : .failed(number, message)
        }
    }
}

func fourCharCode(_ text: StaticString) -> FourCharCode {
    text.withUTF8Buffer { $0.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
