import AVFoundation
import CoreAudio
import Foundation

/// Records the audio output of chosen processes using a Core Audio process tap
/// (macOS 14.2+). No virtual audio driver is needed.
///
/// Flow: process tap -> private aggregate device containing the tap -> IO proc
///       -> copy buffer -> background queue -> AVAudioFile on disk.
public final class TapRecorder {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?

    private var file: AVAudioFile?
    private var format: AVAudioFormat?

    private let ioQueue = DispatchQueue(label: "djrec.io", qos: .userInteractive)
    private let writeQueue = DispatchQueue(label: "djrec.writer")

    private(set) var framesWritten: Int64 = 0
    private(set) var sampleRate: Double = 0
    private var loggedWriteError = false

    /// Set the first time a captured buffer contains actual (non-zero) audio.
    /// Core Audio happily creates a tap and delivers all-zero buffers if the
    /// calling process lacks "Screen & System Audio Recording" permission —
    /// no error, just silence — so callers use this to warn instead of
    /// quietly producing a silent recording.
    public private(set) var hasCapturedSound = false

    // Buffers the IO callback copies into, reused round-robin instead of
    // allocating a fresh AVAudioPCMBuffer on every callback (real-time audio
    // code should never allocate). Four is generous headroom over the writer
    // queue's actual lag.
    private let ringBufferCount = 4
    private let ringBufferCapacity: AVAudioFrameCount = 8192
    private var ringBuffers: [AVAudioPCMBuffer] = []
    private var ringIndex = 0
    private var loggedOverrun = false

    // 1024 zero bytes to compare incoming audio against (see hasCapturedSound).
    private static let silenceProbe = [UInt8](repeating: 0, count: 1024)

    public init() {}

    public var elapsedSeconds: Double {
        sampleRate > 0 ? Double(framesWritten) / sampleRate : 0
    }

    public func start(processes: [AudioProcess], outputURL: URL) throws {
        guard !processes.isEmpty else {
            throw DJRecError.message("No processes to record")
        }
        hasCapturedSound = false

        // 1. Tap the chosen processes (stereo mixdown of all of them).
        let desc = CATapDescription(stereoMixdownOfProcesses: processes.map { $0.objectID })
        desc.uuid = UUID()
        desc.name = "djrec tap"
        desc.muteBehavior = .unmuted   // keep playing through the speakers/DJ gear as normal
        desc.isPrivate = true
        try check(AudioHardwareCreateProcessTap(desc, &tapID), "create process tap")

        // 2. Ask the tap what format it delivers.
        var asbd = try readValue(
            tapID, kAudioTapPropertyFormat,
            as: AudioStreamBasicDescription.self,
            initial: AudioStreamBasicDescription()
        )
        guard var fmt = AVAudioFormat(streamDescription: &asbd) else {
            throw DJRecError.message("Unsupported tap format")
        }
        format = fmt
        sampleRate = fmt.sampleRate

        // 3. Wrap the tap in a private aggregate device (the clock comes from the default output).
        let system = AudioObjectID(kAudioObjectSystemObject)
        let outDevice = try readValue(
            system, kAudioHardwarePropertyDefaultSystemOutputDevice,
            as: AudioDeviceID.self, initial: 0
        )
        guard let outUID = readString(outDevice, kAudioDevicePropertyDeviceUID) else {
            throw DJRecError.message("Could not read the default output device UID")
        }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "djrec aggregate",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: outUID]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: desc.uuid.uuidString,
                ]
            ],
        ]
        try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID), "create aggregate device")

        // The aggregate actually runs IO at its own nominal rate (driven by its main
        // sub-device), which can differ from the rate the tap reported before the
        // aggregate existed. Re-derive the format from the aggregate's real rate so
        // recorded audio isn't written under the wrong sample rate (sped-up/pitched-up playback).
        let aggregateRate = try readValue(
            aggregateID, kAudioDevicePropertyNominalSampleRate,
            as: Float64.self, initial: asbd.mSampleRate
        )
        if aggregateRate > 0, aggregateRate != asbd.mSampleRate {
            asbd.mSampleRate = aggregateRate
            guard let correctedFmt = AVAudioFormat(streamDescription: &asbd) else {
                throw DJRecError.message("Unsupported tap format after sample-rate correction")
            }
            fmt = correctedFmt
            format = correctedFmt
            sampleRate = correctedFmt.sampleRate
        }

        ringBuffers = (0..<ringBufferCount).compactMap { _ in
            AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: ringBufferCapacity)
        }
        guard ringBuffers.count == ringBufferCount else {
            throw DJRecError.message("Could not allocate audio buffers")
        }
        ringIndex = 0

        // 4. Open the output file (lossless master: wav or flac, chosen by extension).
        let settings = try fileSettings(
            forExtension: outputURL.pathExtension,
            sampleRate: fmt.sampleRate,
            channels: fmt.channelCount
        )
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        file = try AVAudioFile(
            forWriting: outputURL,
            settings: settings,
            commonFormat: fmt.commonFormat,
            interleaved: fmt.isInterleaved
        )

        // 5. Start pulling audio.
        try check(
            AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, ioQueue) { [weak self] _, inInput, _, _, _ in
                self?.handle(input: inInput)
            },
            "create IO proc"
        )
        try check(AudioDeviceStart(aggregateID, procID), "start aggregate device")
    }

    /// Runs on the audio IO thread. Copies into a preallocated buffer (no allocation
    /// here) and hands it to the writer queue.
    private func handle(input: UnsafePointer<AudioBufferList>) {
        guard let fmt = format, !ringBuffers.isEmpty else { return }
        let src = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard src.count > 0, fmt.streamDescription.pointee.mBytesPerFrame > 0 else { return }

        let frames = AVAudioFrameCount(src[0].mDataByteSize / fmt.streamDescription.pointee.mBytesPerFrame)
        guard frames > 0 else { return }

        let buffer = ringBuffers[ringIndex]
        ringIndex = (ringIndex + 1) % ringBuffers.count

        guard frames <= ringBufferCapacity else {
            // Shouldn't happen in practice (hardware delivers far smaller chunks
            // than our preallocated capacity); drop rather than overrun the buffer.
            if !loggedOverrun {
                loggedOverrun = true
                FileHandle.standardError.write(Data("audio buffer overrun, dropped a chunk\n".utf8))
            }
            return
        }
        buffer.frameLength = frames

        let dst = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        for i in 0..<min(src.count, dst.count) {
            guard let from = src[i].mData, let to = dst[i].mData else { continue }
            let bytes = Int(min(src[i].mDataByteSize, dst[i].mDataByteSize))
            memcpy(to, from, bytes)

            // Cheap one-time check: without "Screen & System Audio Recording"
            // permission, Core Audio still delivers buffers, just all zeros.
            // Sampling a small prefix (not the whole buffer) keeps this check
            // negligible once we've confirmed real audio is flowing.
            if !hasCapturedSound {
                let checked = min(bytes, 1024)
                if memcmp(to, Self.silenceProbe, checked) != 0 {
                    hasCapturedSound = true
                }
            }
        }

        writeQueue.async { [weak self] in
            guard let self, let file = self.file else { return }
            do {
                try file.write(from: buffer)
                self.framesWritten += Int64(frames)
            } catch {
                if !self.loggedWriteError {
                    self.loggedWriteError = true
                    FileHandle.standardError.write(Data("write error: \(error)\n".utf8))
                }
            }
        }
    }

    public func stop() {
        if let procID, aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
        // Flush pending writes, then close the file.
        writeQueue.sync { self.file = nil }
        ringBuffers = []
        ringIndex = 0
        loggedOverrun = false
        // hasCapturedSound is deliberately left as-is: callers check it after stop()
        // to tell whether the just-finished recording actually captured sound.
    }
}
