# TODO

## Waveform in the recording indicator

Alongside the blinking REC dot (done), show a live, moving waveform in the
app while recording — more reassuring than a timer alone that audio is
actually coming in.

- Needs a live level meter (peak or RMS) read out of the Core Audio IO
  callback in `Sources/DJRecCore/Recorder.swift`. Per `CLAUDE.md`, that
  callback must stay free of locks and blocking work, so push the level
  into a lock-free/atomic slot each callback (same shape as the existing
  `hasCapturedSound` flag) rather than touching UI state directly.
- Have the UI poll that slot on the existing timer cadence (same pattern
  as `elapsedTimer` / the blink timer in `RecorderViewModel`), not a new
  per-sample callback into SwiftUI.
- CLI-only for now — this is an app (`DJRecApp`) feature; no clear use
  for it in the headless CLI.

## Menu bar recording indicator

A system-wide indicator (`NSStatusItem`) that shows while recording,
regardless of whether the main window is focused, minimized, or behind
other apps — the scenario a DJ mid-set is actually in.

- More implementation work than the in-window dot: needs an `NSStatusItem`
  set up and kept in sync alongside the SwiftUI window, not just a view
  change.
- Caveat: it only helps if the dock/menu bar is visible on screen during a
  set (e.g. not obscured by a full-screen DAW) — doesn't fully replace the
  in-window indicator, it complements it.
- Decide on idle appearance: nothing at all vs. a static neutral icon.
  Nothing is less clutter but means "no icon" has to be legible as "not
  recording," which is weaker than "icon present = recording."
