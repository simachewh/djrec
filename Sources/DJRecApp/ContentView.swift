import DJRecCore
import SwiftUI

struct ContentView: View {
    @StateObject private var model = RecorderViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("djrec").font(.title2.bold())

            Picker("App", selection: $model.selectedProcessID) {
                Text("Select an app…").tag(UInt32?.none)
                ForEach(model.processes, id: \.objectID) { process in
                    Text(process.isRunningOutput ? "▶︎ \(process.name)" : process.name)
                        .tag(UInt32?.some(process.objectID))
                }
            }
            .disabled(model.isRecording)

            Button("Refresh apps", action: model.refreshProcesses)
                .disabled(model.isRecording)

            Picker("Format", selection: $model.format) {
                Text("WAV").tag("wav")
                Text("FLAC").tag("flac")
            }
            .pickerStyle(.segmented)
            .disabled(model.isRecording)

            Button(model.isRecording ? "Stop" : "Record") {
                model.toggleRecording()
            }
            .buttonStyle(.borderedProminent)
            .tint(model.isRecording ? .red : .accentColor)

            if model.isRecording {
                Text("● \(formatTime(model.elapsedSeconds))").monospacedDigit()
            }

            if let errorMessage = model.errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            } else if !model.isRecording, let lastSavedPath = model.lastSavedPath {
                Text("Saved to \(lastSavedPath)").foregroundStyle(.secondary)
                Button(model.isPlaying ? "Stop playback" : "▶ Play") {
                    model.togglePlayback()
                }
                if model.isPlaying {
                    Text("\(formatTime(model.playbackElapsed)) / \(formatTime(model.playbackDuration))")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .padding()
        .frame(width: 320, height: 320)
        .onAppear { model.refreshProcesses() }
    }
}

private func formatTime(_ seconds: Double) -> String {
    let s = Int(seconds)
    return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
}
