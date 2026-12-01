import AppKit
import CoreAudio

// MARK: - Errors

public enum DJRecError: Error, CustomStringConvertible {
    case status(String, OSStatus)
    case message(String)

    public var description: String {
        switch self {
        case .status(let what, let code):
            return "\(what) failed (OSStatus \(code))"
        case .message(let text):
            return text
        }
    }
}

func check(_ status: OSStatus, _ what: String) throws {
    if status != noErr { throw DJRecError.status(what, status) }
}

// MARK: - Property helpers

private func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: selector,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
}

/// Reads a fixed-size property (UInt32, pid_t, AudioStreamBasicDescription, ...).
func readValue<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, as type: T.Type, initial: T) throws -> T {
    var addr = address(selector)
    var size = UInt32(MemoryLayout<T>.size)
    var value = initial
    try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value), "read property")
    return value
}

/// Reads a CFString property (bundle ID, device UID, ...). Returns nil on any failure.
func readString(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
    var addr = address(selector)
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    var cf: Unmanaged<CFString>? = nil
    let status = AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &cf)
    guard status == noErr, let cf else { return nil }
    return cf.takeRetainedValue() as String
}

// MARK: - Process discovery

public struct AudioProcess {
    public let objectID: AudioObjectID
    public let pid: pid_t
    public let bundleID: String
    public let name: String
    public let isRunningOutput: Bool
}

/// Lists every process that Core Audio currently knows about.
/// Note: an app usually only appears here once it has opened an audio stream,
/// so start playback in Rekordbox / Music first.
public func listAudioProcesses() throws -> [AudioProcess] {
    let system = AudioObjectID(kAudioObjectSystemObject)
    var addr = address(kAudioHardwarePropertyProcessObjectList)
    var size: UInt32 = 0
    try check(AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size), "read process list size")

    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    try check(AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids), "read process list")

    return ids.compactMap { id -> AudioProcess? in
        guard let pid = try? readValue(id, kAudioProcessPropertyPID, as: pid_t.self, initial: 0) else {
            return nil
        }
        let bundle = readString(id, kAudioProcessPropertyBundleID) ?? ""
        let fallback = bundle.isEmpty ? "pid \(pid)" : bundle
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? fallback
        let running = (try? readValue(id, kAudioProcessPropertyIsRunningOutput, as: UInt32.self, initial: 0)) ?? 0
        return AudioProcess(objectID: id, pid: pid, bundleID: bundle, name: name, isRunningOutput: running != 0)
    }
}

/// Case-insensitive substring match on app name or bundle ID.
/// Matches helper processes too (e.g. an app's audio helper), which is what we want.
public func findProcesses(matching queries: [String]) throws -> [AudioProcess] {
    let all = try listAudioProcesses()
    let lowered = queries.map { $0.lowercased() }
    return all.filter { proc in
        lowered.contains { q in
            proc.name.lowercased().contains(q) || proc.bundleID.lowercased().contains(q)
        }
    }
}
