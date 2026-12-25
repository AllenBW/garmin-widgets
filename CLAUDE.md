# garmin-widgets

Connect IQ (Monkey C) watch faces, glances/widgets and device apps for
Garmin's round AMOLED watches, built on the fēnix 8 family. This tree is
the published source of the apps on the Connect IQ Store; the design
notes behind them are not part of it.

## Building

- SDK 9.3.0 from Garmin's Connect IQ page, with the device files for
  the watches in `scripts/devices.py` (`connect-iq-sdk-manager device
  download -F -d <ids>`), and a developer key at
  `~/.garmin/developer_key.der`. `scripts/sdk-env.sh` finds both.
- `scripts/build.sh <app> [device]` builds one app;
  `CIQ_JUNGLE="monkey.jungle;sample.jungle"` builds it with the sample
  readings the screenshots use. `scripts/sim.sh <app>` loads it into the
  simulator; `scripts/test.sh <app> [device]` runs the unit tests in
  `apps/<app>/tests/` (exit 0 on a pass). `scripts/package.sh <app>`
  writes the store package `dist/<app>.iq`.
- `scripts/simpool.py` hands out simulators of its own to every checkout
  on the computer, in order (`test.sh` asks it; `simpool.py status`); the
  SDK's own is one process per machine, for `sim.sh`. `scripts/watch.sh` sideloads to a fēnix 8 over MTP.
- Shared code is the `Lib` barrel in `lib/`, linked per app by
  annotation (`apps/<app>/monkey.jungle`); every annotation is declared in
  `lib/manifest.xml`, or each app compiles that module in whether it links
  it or not. Generated sources
  (`lib/source/Ink.mc`, `apps/nightsky/source/Stars.mc`,
  `apps/strata/source/Field.mc`, the stretch tables, `Numerals.mc`,
  `Digits.mc`, Clack's `Layout.mc`, `Drops.mc` and bitmap fonts, the
  settings resources) come from `designs/gen_*.py`; regenerate, never
  edit. The previews `designs/preview_*.py` render each face with sample
  readings (Pillow).
- Every app lists the watches in `scripts/devices.py`, which writes the
  manifests; lay out in fractions of the screen; keep always-on under
  10 % of pixels lit; gate anything a watch may lack (`Lib.Ink.resolve`,
  `Lib.Fmt.faces`, `Lib.Cues`, `has`).
- Fail softly: a bitmap is made in a `try` and its `get()` checked (the
  graphics pool may have no room), a refusal latched and the face drawn
  without it; the watch's settings come from `Lib.Device.settings()`; a
  face whose only reading needs a sensor leaves out the watches without it;
  a call or a sensor's field a listed watch lacks (the Forerunner 165 has
  no `drawScaledBitmap`, the vívoactive 6's `Activity.Info` no
  `meanSeaLevelPressure`) is asked with `has` first.
- Size words for the wrist, not the screen: the round AMOLED watches all
  have about 326 pixels to the inch, so a fraction of a smaller screen is a
  smaller word. Make a full-screen view's word fonts with
  `Lib.Fmt.wordFont` or `Lib.Ink.wordFont` (grown by `Lib.Size.grow(h)`
  on an AMOLED screen below 454 px and by the wearer's text size), fit each
  line to its room (`Lib.Size.chord`, `Lib.Fmt.fitFont`: grown, then
  `wordFloor`, then the size it had; never past its room), and make the always-on view's words with `standbyFont`.
- Never commit developer keys (`*.der`, `*.pem`) or build output.

The store listings and their descriptions are in `docs/STORE.md`; the
screenshots in `docs/store/`.
