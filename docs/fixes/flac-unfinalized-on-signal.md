# Fix: FLAC recordings were unrecoverable if stopped by anything but Ctrl-C

## Symptom

`Sources/djrec/main.swift` only installed a signal handler for `SIGINT`
(Ctrl-C). Any other way of stopping the CLI recorder — `kill -TERM`,
Activity Monitor "Quit", a crash, a shell `timeout` without
`--signal=INT` — skipped `AVAudioFile`'s close/finalize path entirely.

For WAV this is often survivable: many readers tolerate a wrong/zero RIFF
size field and still play the file. For FLAC it is not — the
`STREAMINFO` header block is left all-zero, and no reader (`afinfo`,
`afplay`, ffmpeg, ...) can open the file at all. Reproduced directly:
a `kill -TERM` on the recorder process produced a `.flac` file with a
zeroed header, confirmed via `afinfo` ("AudioFileOpenURL failed") and by
inspecting the raw header bytes.

This matters specifically for this project's use case: an unattended,
long-running DJ-set recording is exactly the kind of process that can get
killed by something other than a clean Ctrl-C (a crash, a sleep, an
accidental quit), and losing the whole set outright is a much worse
failure mode than a slightly truncated file.

## Where

`Sources/djrec/main.swift`.

## Fix

Install the same stop handler for both `SIGINT` and `SIGTERM`, so any of
those signals now triggers the normal `recorder.stop()` path and
finalizes the file. Verified by recording real audio, sending `SIGTERM`,
and confirming `afinfo` reads the resulting FLAC correctly (24-bit
source, correct duration, no corruption) — before the fix, the same test
produced an unopenable file.

## Remaining limitation

This covers the signals a user or the OS would ordinarily send to stop a
foreground process cleanly. It does **not** cover `SIGKILL` (which cannot
be caught by any process) or a hard crash inside djrec itself — both
still skip `AVAudioFile`'s finalize step, so the same zeroed-header FLAC
failure can still happen in those cases. `AVEncoderBitDepthHintKey`
itself was separately confirmed correct (24-bit honored end to end) once
the file is finalized at all, so the remaining risk is specifically
"never got the chance to finalize," not the encoder settings.
