# djrec

Record the audio of specific Mac apps (for example Rekordbox and Apple Music) straight to a file.
No virtual audio driver, no separate recorder app.

It uses Apple's Core Audio **process taps**, so it needs **macOS 14.2 or later**.

> **Status: untested first draft.** It was written without access to a Mac, so it has never been
> compiled. Expect a few build errors and some debugging on first run. See `CLAUDE.md`.

## Build

Requires Xcode (or the Command Line Tools) with Swift 5.9+.

```sh
swift build -c release
.build/release/djrec --help
```

## Use

Start playback in the apps first (they only show up once they have an audio stream), then:

```sh
djrec list
djrec record --app rekordbox --app Music              # records a 24-bit WAV master
djrec record --app rekordbox --format flac -o ~/Music/set.flac
# Ctrl-C to stop

djrec convert ~/Music/djrec/set-2026-11-29-2100.wav set.flac
djrec convert set.wav set.mp3                         # needs: brew install ffmpeg
```

Record in a lossless format (WAV or FLAC), then convert to anything else later. You cannot get
quality back from an MP3, so MP3 is output-only.

## Permissions

The first run triggers a macOS prompt to allow **system audio recording** for the app you launched
it from (for example Terminal). If it is denied, enable it under
System Settings → Privacy & Security → *Screen & System Audio Recording* (the audio-only section).

## Known limits / roadmap

- [ ] Compile and fix on a real Mac; verify the aggregate-device dictionary keys.
- [ ] Verify the tap's buffer layout (interleaved vs not) matches the file's processing format.
- [ ] Replace the per-callback allocation in `TapRecorder.handle` with a lock-free ring buffer.
- [ ] Choose a specific output device instead of the default system output.
- [ ] SwiftUI window: app picker, level meter, record button, "convert to…" action (needs an app
      bundle with `NSAudioCaptureUsageDescription` in Info.plist).
- [ ] Later, optional: a Loopback-style virtual device (AudioServerPlugIn driver) so other apps
      such as OBS can use the audio as an input. That is a much bigger project.
