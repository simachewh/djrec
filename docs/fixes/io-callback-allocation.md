# Fix: audio callback allocated memory on every call

## Where

`Sources/DJRecCore/Recorder.swift`, `TapRecorder.handle(input:)` — the
function Core Audio calls every time a new chunk of tapped audio is ready.

## Root cause

`handle()` is invoked on `ioQueue`, a queue running at `.userInteractive`
priority specifically so it can keep up with real-time audio delivery
without falling behind. The original code did:

```swift
let buffer = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: frames)
```

on every single call — allocating a new buffer (and its underlying PCM
storage) each time. This is a textbook real-time-audio mistake: `malloc`
isn't guaranteed to return quickly. Under memory pressure it may need a
lock that's briefly held by another thread, or fault in a fresh page from
the kernel. Either can take long enough to miss the deadline for that
callback, which is what causes clicks, pops, or dropped audio in a
recording — intermittent and hard to reproduce on a quiet, idle Mac, which
is exactly why it had been left as a TODO rather than caught immediately.

## Fix

Preallocate a small, fixed pool of reusable buffers once, in `start()`,
before any audio starts flowing:

```swift
private let ringBufferCount = 4
private let ringBufferCapacity: AVAudioFrameCount = 8192
private var ringBuffers: [AVAudioPCMBuffer] = []
```

`handle()` now just takes the next buffer round-robin (`ringIndex`), copies
into it, and hands it to the writer queue — no allocation in the hot path:

```swift
let buffer = ringBuffers[ringIndex]
ringIndex = (ringIndex + 1) % ringBuffers.count
```

### Why round-robin, and why 4

Each buffer handed off to `writeQueue.async` is being written to disk in
the background while the *next* callbacks keep arriving on `ioQueue`. If
there were only one shared buffer, the IO thread could start overwriting it
before the writer finished reading it — a data race. Cycling through
several buffers means a given buffer isn't reused until several callbacks
later, by which point the writer has almost certainly finished with it.
Four buffers is generous headroom over how far disk writes should ever lag
behind audio callbacks in practice; `ringBufferCapacity` (8192 frames) is
comfortably larger than the chunk sizes Core Audio actually delivers, so in
normal operation no buffer is ever close to full.

### The overrun guard

If a single callback ever somehow delivered more frames than
`ringBufferCapacity`, writing past the buffer would corrupt memory. Instead
`handle()` checks for this and drops that one chunk (logging it once)
rather than crash or overrun — this should not happen in practice, but
costs nothing to guard against.

## Trade-off

The pool is sized for the common case, not every conceivable case. If the
writer queue ever genuinely fell behind by more than 4 callbacks' worth of
audio (e.g. a severely stalled disk), a buffer could be reused while still
being written — in practice this is far less likely than the previous
per-callback allocation stalling, and significantly cheaper to reason
about than a fully lock-free ring buffer, which would be the next step up
in robustness if this ever proves insufficient.
