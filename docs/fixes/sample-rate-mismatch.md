# Fix: recordings were sped up / pitched up

## Symptom

A recording finished, the file played, but the music sounded faster and
higher-pitched than the source — from the CLI, from the DJRecApp window, and
even in a plain Finder preview. Since Finder's own playback was affected too,
this ruled out any bug in djrec's own playback code: the recorded file
itself was bad.

## Where

`Sources/DJRecCore/Recorder.swift`, `TapRecorder.start()`.

## Root cause

`start()` builds the whole pipeline in order:

1. Create the process tap (`AudioHardwareCreateProcessTap`).
2. Read the tap's declared format (`kAudioTapPropertyFormat`) — this is
   where the sample rate used to come from.
3. Create a private aggregate device, with the Mac's real output device as
   its "main sub-device" (this provides the clock) and the tap wired in as
   an additional tap stream.
4. Open the output file using the sample rate from step 2.
5. Start IO on the aggregate device — this is the point where audio
   actually starts flowing.

The bug: step 2 happens *before* the aggregate device exists. At that point
the tap can only report a provisional/declared format — it isn't actually
producing synchronized audio yet. Once the aggregate device is created and
started (steps 3–5), the real IO rate is dictated by the aggregate's main
sub-device (the physical output device's actual nominal sample rate at that
moment). If that differs at all from what the tap reported back in step 2 —
even by a fraction of a percent — every sample written to disk carries the
wrong rate label. A WAV/FLAC file's sample rate field just says "play N
samples per second"; if N is wrong relative to how much audio data actually
represents one second, playback speed and pitch shift proportionally.

This is a case of reading a value one step too early: the number that
matters is "what rate will this pipeline actually run at", and that wasn't
knowable until the aggregate device existed.

## Fix

After `AudioHardwareCreateAggregateDevice` succeeds, read the aggregate
device's actual nominal sample rate
(`kAudioDevicePropertyNominalSampleRate` on the aggregate's `AudioObjectID`).
If it differs from the tap's earlier reading, overwrite the stream
description's sample rate with the corrected value and rebuild the
`AVAudioFormat` from it. Everything downstream — the PCM buffer format used
in the IO callback, the frame-count arithmetic, and the file's
`AVSampleRateKey` — now derives from this corrected format instead of the
premature one.

## Why this is the right fix (not a workaround)

It doesn't change the audio data being captured at all — only the rate
label applied to it, by asking the component that's actually authoritative
(the aggregate device, once it exists) instead of a component that was
guessing (the tap, before it had a clock to run against). It also costs
nothing extra at runtime: one more property read, done once per recording
at startup, not per audio callback.

## Verified

Confirmed fixed by ear: recorded a clip from rekordbox, played it back, and
pitch/tempo matched the source.
