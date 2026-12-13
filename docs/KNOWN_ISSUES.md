# Known issues

## Open

- **FLAC is still unrecoverable on `SIGKILL` or a crash.** `SIGINT` and
  `SIGTERM` are now handled (see fix below) and finalize the file
  correctly, but `SIGKILL` can't be caught by any process, and a hard
  crash inside djrec skips `AVAudioFile`'s finalize step the same way.
  Either case still leaves a FLAC with a zeroed `STREAMINFO` header that
  no reader can open. No fix planned yet — would likely need periodic
  checkpointing/re-opening of the file, which is more invasive.

## Fixed

- [Recordings were sped up / pitched up](fixes/sample-rate-mismatch.md)
- [Audio callback allocated memory on every call](fixes/io-callback-allocation.md)
- [Silent recordings gave no warning](fixes/silent-permission-failures.md)
- [FLAC recordings were unrecoverable if stopped by anything but Ctrl-C](fixes/flac-unfinalized-on-signal.md)
