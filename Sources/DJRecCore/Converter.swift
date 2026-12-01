import AVFoundation
import Foundation

/// File settings for the formats we can write natively.
/// WAV (24-bit) and FLAC are lossless, so they are good "master" formats.
func fileSettings(forExtension ext: String, sampleRate: Double, channels: AVAudioChannelCount) throws -> [String: Any] {
    switch ext.lowercased() {
    case "wav":
        return [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
    case "flac":
        return [
            AVFormatIDKey: kAudioFormatFLAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitDepthHintKey: 24,
        ]
    default:
        throw DJRecError.message("Unsupported native output format '.\(ext)'. Use wav or flac (mp3 goes through ffmpeg).")
    }
}

/// Converts between wav / flac / mp3. Input can be anything AVFoundation can read.
/// MP3 *encoding* is not provided by Core Audio, so it shells out to ffmpeg.
public func convertAudio(input: URL, output: URL) throws {
    let ext = output.pathExtension.lowercased()
    if ext == "mp3" {
        try convertWithFFmpeg(input: input, output: output)
        return
    }

    let source = try AVAudioFile(forReading: input)
    let fmt = source.processingFormat
    let settings = try fileSettings(forExtension: ext, sampleRate: fmt.sampleRate, channels: fmt.channelCount)
    let dest = try AVAudioFile(
        forWriting: output,
        settings: settings,
        commonFormat: fmt.commonFormat,
        interleaved: fmt.isInterleaved
    )

    let chunk: AVAudioFrameCount = 65_536
    guard let buffer = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: chunk) else {
        throw DJRecError.message("Could not allocate conversion buffer")
    }
    while source.framePosition < source.length {
        try source.read(into: buffer, frameCount: chunk)
        if buffer.frameLength == 0 { break }
        try dest.write(from: buffer)
    }
}

private func convertWithFFmpeg(input: URL, output: URL) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", input.path,
        "-codec:a", "libmp3lame", "-b:a", "320k",
        output.path,
    ]
    do {
        try process.run()
    } catch {
        throw DJRecError.message("Could not start ffmpeg: \(error). Install it with: brew install ffmpeg")
    }
    process.waitUntilExit()
    if process.terminationStatus != 0 {
        throw DJRecError.message("ffmpeg failed (exit \(process.terminationStatus)). Is it installed? brew install ffmpeg")
    }
}
