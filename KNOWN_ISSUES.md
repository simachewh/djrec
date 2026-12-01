# Known issues

## Fixed

### Recorded audio was sped up / pitched up

**Cause:** `TapRecorder.start()` read the tap's sample rate right after
creating it, before the aggregate device existed — but the aggregate (and
real audio) runs at its main sub-device's actual rate, which could differ.
Every sample got written under the wrong rate label, so playback was
pitched/sped up or down.

**Fix:** after creating the aggregate device, re-read its actual nominal
sample rate and rebuild the format from that instead of the earlier
premature reading.
