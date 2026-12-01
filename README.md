# djrec

Record the audio of specific Mac apps (for example Rekordbox and Apple Music) straight to a file.
No virtual audio driver, no separate recorder app.

It uses Apple's Core Audio **process taps**, so it needs **macOS 14.2 or later**.

## Download (for DJ friends — no coding needed)

1. Go to the [latest release](https://github.com/simachewh/djrec/releases/latest) and download
   `djrec.dmg`.
2. Open it, then drag **djrec.app** onto the **Applications** shortcut in the window that opens.
3. **First launch:** macOS will say it can't verify the app (it's not notarized by Apple — this is
   a free, independently-built tool). Don't choose "Move to Bin." Instead:
   - Right-click (or Control-click) `djrec.app` → **Open** → confirm **Open** in the dialog that
     appears, **or**
   - if that doesn't offer an Open button, go to **System Settings → Privacy & Security**, scroll
     down to *"djrec.app was blocked from use because it is not from an identified developer,"* and
     click **Open Anyway**. Authenticate, then try opening the app again (it may ask to confirm once
     more).

   You only need to do this once.
4. The first time you hit Record, grant it access under
   **System Settings → Privacy & Security → Screen & System Audio Recording**, then try again.

## Use

Start playback in the app you want to record (it only shows up once it has an audio stream), pick
it from the dropdown, choose WAV or FLAC, and hit **Record**. Press **Stop** when you're done, then
**▶ Play** to listen back right there.

There's also a CLI (`djrec`) for scripting — see [Build from source](#build-from-source) below.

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

## Build from source

Requires Xcode (or the Command Line Tools) with Swift 5.9+.

```sh
swift build -c release          # builds both the CLI and the app
.build/release/djrec --help

./scripts/package-app.sh        # packages DJRecApp.app into dist/djrec.zip
```

## Permissions

The first time it tries to record, grant **system audio recording** access for djrec (or for
whichever terminal app you ran it from, if using the CLI during development) under
System Settings → Privacy & Security → *Screen & System Audio Recording*.

## Project layout / docs

- `Sources/DJRecCore/` — shared recording/conversion logic (used by both targets below)
- `Sources/djrec/` — the CLI (`list`, `record`, `convert`)
- `Sources/DJRecApp/` — the windowed app
- `docs/KNOWN_ISSUES.md` — open issues and write-ups of bugs that have been fixed
