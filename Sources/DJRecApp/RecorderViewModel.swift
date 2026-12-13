import AppKit
import AVFoundation
import DJRecCore
import Foundation

/// Drives the window: lists audio processes, starts/stops a recording, and
/// publishes state so the view can show elapsed time without polling itself.
@MainActor
final class RecorderViewModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var processes: [AudioProcess] = []
    @Published var selectedProcessID: UInt32?
    @Published var format: String = "wav"
    @Published var isRecording = false
    @Published var recDotVisible = true
    @Published var isWaitingForAudio = false
    @Published var elapsedSeconds: Double = 0
    @Published var errorMessage: String?
    @Published var lastSavedPath: String?
    @Published var isPlaying = false
    @Published var playbackElapsed: Double = 0
    @Published var playbackDuration: Double = 0

    private let recorder = TapRecorder()
    private var elapsedTimer: Timer?
    private var blinkTimer: Timer?
    private var player: AVAudioPlayer?
    private var playbackTimer: Timer?

    func refreshProcesses() {
        do {
            let all = try listAudioProcesses()
            let myPID = ProcessInfo.processInfo.processIdentifier

            // Core Audio reports every process it knows about, including background
            // daemons and helper processes (and djrec itself). Only show processes
            // that are actual foreground apps — NSRunningApplication's activationPolicy
            // is .regular for those, and something else (or nil) for everything else.
            processes = all
                .filter { process in
                    process.pid != myPID
                        && NSRunningApplication(processIdentifier: process.pid)?.activationPolicy == .regular
                }
                .sorted { lhs, rhs in
                    if lhs.isRunningOutput != rhs.isRunningOutput {
                        return lhs.isRunningOutput
                    }
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }

            // Keep the selection if it's still there; otherwise pick the first
            // process that's actually making sound, if any.
            if let selectedProcessID, processes.contains(where: { $0.objectID == selectedProcessID }) {
                return
            }
            selectedProcessID = processes.first(where: { $0.isRunningOutput })?.objectID
        } catch {
            errorMessage = "Could not list audio processes: \(error)"
        }
    }

    func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        guard let selectedProcessID, let process = processes.first(where: { $0.objectID == selectedProcessID }) else {
            errorMessage = "Pick an app to record first."
            return
        }

        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmm"
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/djrec")
        let outputURL = dir.appendingPathComponent("set-\(stamp.string(from: Date())).\(format)")

        do {
            try recorder.start(processes: [process], outputURL: outputURL)
        } catch {
            errorMessage = "Could not start recording: \(error)"
            return
        }

        errorMessage = nil
        isRecording = true
        isWaitingForAudio = true
        elapsedSeconds = 0
        lastSavedPath = outputURL.path
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.elapsedSeconds = self.recorder.elapsedSeconds
                if self.isWaitingForAudio && self.recorder.hasCapturedSound {
                    self.isWaitingForAudio = false
                }
            }
        }
        recDotVisible = true
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.recDotVisible.toggle()
            }
        }
    }

    private func stopRecording() {
        let hasCapturedSound = recorder.hasCapturedSound
        recorder.stop()
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        blinkTimer?.invalidate()
        blinkTimer = nil
        recDotVisible = true
        isWaitingForAudio = false
        isRecording = false
        if !hasCapturedSound {
            errorMessage = """
            No audio was captured — the file is likely silent. Check System Settings → \
            Privacy & Security → Screen & System Audio Recording, and make sure this app \
            is listed there and enabled.
            """
        }
    }

    func togglePlayback() {
        isPlaying ? stopPlayback() : startPlayback()
    }

    private func startPlayback() {
        guard let lastSavedPath else { return }
        let url = URL(fileURLWithPath: lastSavedPath)
        let player: AVAudioPlayer
        do {
            player = try AVAudioPlayer(contentsOf: url)
        } catch {
            errorMessage = "Could not open \(url.lastPathComponent): \(error)"
            return
        }
        player.delegate = self
        guard player.play() else {
            errorMessage = "Playback did not start for \(url.lastPathComponent)."
            return
        }

        self.player = player
        errorMessage = nil
        isPlaying = true
        playbackDuration = player.duration
        playbackElapsed = 0
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.playbackElapsed = self?.player?.currentTime ?? 0
            }
        }
    }

    private func stopPlayback() {
        player?.stop()
        player = nil
        playbackTimer?.invalidate()
        playbackTimer = nil
        isPlaying = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.stopPlayback()
        }
    }
}
