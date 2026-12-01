# djrec — context for Claude Code

## Goal
A macOS tool that records the audio output of chosen apps (Rekordbox, Apple Music) to a lossless
file, with conversion between WAV / FLAC / MP3. It replaces the combination of Loopback plus a
separate recorder app for the owner's DJ-set recordings. This is a clean-room project built on
Apple's public Core Audio APIs; do not decompile or copy anything from Rogue Amoeba's Loopback.

## State
The first draft was written on Linux with no way to compile Swift for macOS. **Nothing has been
built or run yet.** Your first job: `swift build`, fix compile errors, then test with real audio.

## Layout
- `Sources/djrec/AudioProcesses.swift` — Core Audio property helpers, process listing and matching
- `Sources/djrec/Recorder.swift` — process tap -> private aggregate device -> IO proc -> AVAudioFile
- `Sources/djrec/Converter.swift` — file settings, wav/flac conversion, mp3 via ffmpeg
- `Sources/djrec/main.swift` — CLI: `list`, `record`, `convert`

## Things most likely to need fixing
1. Aggregate-device dictionary keys and the `kAudioSubTap*` constants (SDK spelling).
2. Tap buffer layout vs `AVAudioFile` processing format (`write(from:)` throws if they differ).
3. TCC permission handling when launched from Terminal versus an app bundle.
4. `AVAudioFile` FLAC writing settings.

## Rules
- Target macOS 14.2+; Swift language mode 5.
- Keep the audio IO callback free of locks and blocking work; the allocation there is a known TODO.
- Master recordings are lossless (wav/flac). MP3 is output-only.
- Always ask for approval before `git commit` or `git push` — never do either on your own.
