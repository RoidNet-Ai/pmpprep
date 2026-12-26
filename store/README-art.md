# Store art (pmpprep)

`store/art/current` is the shipped set: 5 surfaces (phone 1290x2796, play
1080x1920, small 1179x2556, tablet 2048x2732, promotional 3840x1646) in en, ar
and es. Nothing in the repo wrote it until 2026-12-26.

`store/make_frames.py` redraws it from the committed captures in
`store/frames/`. Headlines and the capture each card is drawn from live in
`store/art_copy.json`; the design constants in the script were measured off the
shipped frames, not chosen.

    python3 store/make_frames.py --verify      # compose and diff, writes nothing
    SHIPPED=1 python3 store/make_frames.py     # write into store/art/current

The composer writes `store/art_manifest.json` itself; that file is never edited
by hand.

## What reproduces, as of 2026-12-26

Phone, en: 8 of 10 frames compose from a committed capture. Mean absolute
difference against the shipped frame is 10.4 to 25.2 (0-255 scale, all three
channels); the four closest are 10.4, 12.6, 13.6 and 14.6.

Two shipped cards have no committed capture behind them at all: 05_weak (the
home board with a weakest-area banner) and 10_bookmarks (the Review screen). The
composer reports those instead of substituting another screen.

Two more are close but not the same picture: 02_quiz (25.2) and 09_dark (21.5).
Neither a vertical offset nor a scale change on the capture improves them, so
the shipped cards show a screen state the committed captures do not contain.

Surfaces other than phone, and the ar and es locales, are declared in the script
and in the copy file but are not yet composed or verified.

## The manifest travels with the art

A `--target store` run regenerates `store/art_manifest.txt` in the same run, through
`scripts/art_manifest.py` (the shared implementation, vendored here so the composer can call
it). A commit that changes a shipping frame therefore always carries the manifest change:
a manifest written in a separate commit is one that gets forgotten, and the gate then
describes the bytes that used to be there.

    python3 scripts/art_manifest.py --check .    # what CI runs
    python3 scripts/art_manifest.py --write .    # what the composer runs after a store write
