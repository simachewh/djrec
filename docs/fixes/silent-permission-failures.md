# Fix: silent recordings gave no warning

## Symptom

If djrec's process lacks "Screen & System Audio Recording" permission,
`AudioHardwareCreateProcessTap` and `AudioHardwareCreateAggregateDevice`
both succeed with no error — Core Audio just delivers all-zero buffers.
Before this fix, djrec had no way to tell the difference between "silent
because of missing permission" and "recorded fine," so a misconfigured
permission produced a normal-looking, completely silent file with zero
indication anything was wrong.

## Where

`Sources/DJRecCore/Recorder.swift` (`TapRecorder`), plus the two callers:
`Sources/djrec/main.swift` (CLI) and `Sources/DJRecApp/RecorderViewModel.swift`
(app).

## Fix

`TapRecorder` now exposes `hasCapturedSound`, set the first time a captured
buffer contains any non-zero byte. The check is cheap: it only scans up to
the first 1024 bytes of each buffer via `memcmp` against a static
zero-filled array, and stops scanning entirely once real audio has been
seen (the common case, almost immediately).

Both callers read `hasCapturedSound` right after `stop()` and, if it's
still `false`, show a message pointing at System Settings → Privacy &
Security → Screen & System Audio Recording instead of silently reporting
success.

## Limitation

This is a heuristic, not a permission check — there's no public API to ask
macOS for process-tap permission status directly. A genuinely silent source
(e.g. the tapped app paused immediately) would also trip this warning. That
trade-off is intentional: a false-positive warning on a real edge case is
far less costly than silently handing someone an empty recording.
