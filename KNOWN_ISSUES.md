# Known issues

## Recorded audio is sped up / pitched up

**Symptom:** recording completes, file plays, but music sounds faster and
higher-pitched than the source.

**Likely cause:** in `Recorder.swift`, `start()` reads the tap's declared
sample rate (`kAudioTapPropertyFormat` on `tapID`) *before* the aggregate
device is created, and uses that rate for the PCM buffer format, the
frame-count math in `handle()`, and the `AVAudioFile`'s `AVSampleRateKey`.
But the aggregate actually runs IO at the nominal sample rate of its main
sub-device (the default output device), set up a few lines later. If that
differs from what the tap reported at creation time, every sample is
written under the wrong rate label, and the file plays back faster/slower
with a pitch shift.

**Fix (not yet applied):** after `AudioHardwareCreateAggregateDevice`,
re-read `kAudioDevicePropertyNominalSampleRate` on `aggregateID` and rebuild
the `AVAudioFormat` from that rate (keeping the tap's channel count/layout)
before opening the output file, instead of relying on the pre-aggregate tap
reading.
