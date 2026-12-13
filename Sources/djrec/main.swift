import DJRecCore
import Foundation

let usage = """
djrec — record the audio of specific Mac apps (no virtual driver needed)

USAGE
  djrec list
      Show apps that Core Audio currently knows about (start playback first).

  djrec record --app <name> [--app <name> ...] [--format wav|flac] [-o <file>]
      Record one or more apps mixed together. Names match app name or bundle ID,
      case-insensitive (e.g. --app rekordbox --app Music).
      Press Ctrl-C to stop. Default file: ~/Music/djrec/set-<date>.<format>

  djrec convert <input> <output>
      Convert between wav / flac / mp3 (output format chosen by extension).
      mp3 output needs ffmpeg:  brew install ffmpeg
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func formatTime(_ seconds: Double) -> String {
    let s = Int(seconds)
    return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
}

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    print(usage)
    exit(0)
}

switch command {
case "list":
    do {
        let procs = try listAudioProcesses()
        if procs.isEmpty { print("No audio processes found.") }
        for p in procs {
            let playing = p.isRunningOutput ? "▶︎" : " "
            print("\(playing) \(p.name)  [\(p.bundleID.isEmpty ? "-" : p.bundleID)]  pid \(p.pid)")
        }
    } catch {
        fail("Error: \(error)")
    }

case "record":
    var apps: [String] = []
    var format = "wav"
    var outPath: String?
    var i = 1
    while i < args.count {
        switch args[i] {
        case "--app":
            i += 1
            guard i < args.count else { fail("--app needs a value") }
            apps.append(args[i])
        case "--format":
            i += 1
            guard i < args.count else { fail("--format needs a value") }
            format = args[i].lowercased()
        case "-o", "--output":
            i += 1
            guard i < args.count else { fail("-o needs a value") }
            outPath = args[i]
        default:
            fail("Unknown option \(args[i])\n\n\(usage)")
        }
        i += 1
    }
    guard !apps.isEmpty else { fail("Give at least one --app\n\n\(usage)") }
    guard format == "wav" || format == "flac" else {
        fail("--format must be wav or flac (record lossless, then convert to mp3 afterwards)")
    }

    let outputURL: URL
    if let outPath {
        outputURL = URL(fileURLWithPath: (outPath as NSString).expandingTildeInPath)
    } else {
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmm"
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/djrec")
        outputURL = dir.appendingPathComponent("set-\(stamp.string(from: Date())).\(format)")
    }

    let recorder = TapRecorder()
    do {
        let matches = try findProcesses(matching: apps)
        guard !matches.isEmpty else {
            fail("No running audio process matches \(apps). Start playback in the app, then try again. (See: djrec list)")
        }
        print("Recording from:")
        for p in matches { print("  • \(p.name) [\(p.bundleID)]") }
        try recorder.start(processes: matches, outputURL: outputURL)
    } catch {
        recorder.stop()
        fail("Error: \(error)")
    }
    print("→ \(outputURL.path)\nPress Ctrl-C to stop.")

    let stopHandler = {
        let hasCapturedSound = recorder.hasCapturedSound
        recorder.stop()
        print("\nSaved \(formatTime(recorder.elapsedSeconds)) to \(outputURL.path)")
        if !hasCapturedSound {
            print("""
            ⚠️  No audio was captured — the file is likely silent. This usually means \
            djrec's process lacks "Screen & System Audio Recording" permission. Check \
            System Settings → Privacy & Security → Screen & System Audio Recording, \
            and make sure the right app/binary is listed and enabled.
            """)
        }
        exit(0)
    }

    var sigSources: [DispatchSourceSignal] = []
    for sig in [SIGINT, SIGTERM] {
        signal(sig, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        source.setEventHandler(handler: stopHandler)
        source.resume()
        sigSources.append(source)
    }

    // A Foundation Timer needs an active RunLoop to fire, but this process blocks on
    // dispatchMain() (needed so the signal sources above get serviced), which services
    // the GCD main queue, not the RunLoop. A DispatchSourceTimer on that same queue does
    // fire correctly here.
    let ticker = DispatchSource.makeTimerSource(queue: .main)
    ticker.schedule(deadline: .now() + 1, repeating: 1)
    ticker.setEventHandler {
        let waiting = recorder.hasCapturedSound ? "" : "  ⚠️ waiting for audio — is the right app selected and playing?"
        print("\r● \(formatTime(recorder.elapsedSeconds))\(waiting)   ", terminator: "")
        fflush(stdout)
    }
    ticker.resume()
    dispatchMain()

case "convert":
    guard args.count == 3 else { fail("Usage: djrec convert <input> <output>") }
    let input = URL(fileURLWithPath: (args[1] as NSString).expandingTildeInPath)
    let output = URL(fileURLWithPath: (args[2] as NSString).expandingTildeInPath)
    do {
        try convertAudio(input: input, output: output)
        print("Wrote \(output.path)")
    } catch {
        fail("Error: \(error)")
    }

default:
    print(usage)
}
