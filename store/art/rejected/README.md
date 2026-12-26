# Rejected art

Sets that exist in this repo and are not the set. Kept, not deleted, so the files
and their history travel together and the reason can be read next to them.

## `fastlane-set/` - the second Play-bound set, moved out 26 Dec 2026

This was a full 10-panel set per locale at `store/fastlane/screenshots/{en-US,ar-SA,es-MX}`.
It disagreed with `store/art/current` on three panels (`06_dark_quiz`, `07_dark_home`,
`09_settings` against `current`'s `05_weak`, `07_search`, `08_daily`), it was 10 panels
in a Play slot that takes 8, and there was no renderer behind it.

The owner's decision: `store/art/current` is the set. The composer reproduces that
folder, not the goldens, and not this one. So this set is out.

It is kept outside `fastlane/` on purpose. Fastlane's deliver walks
`fastlane/screenshots/<locale>/`, so a `rejected/` folder inside that path could be
read as another locale and uploaded. Nothing in this folder is uploaded.

## Two rules that go with this folder

**Keep rejected art out of `fastlane/`.** Fastlane's deliver walks
`fastlane/screenshots/<locale>/` and treats every folder there as a locale, so a
`rejected/` folder inside that path can be uploaded as one. That is why rejected
sets live under `store/art/rejected/` and not beside the shipped ones. If you are
tidying and it feels natural to move these back under `fastlane/`, this line is why
you should not.

**A caption written twice is a caption that will disagree with itself.** The caption
on a panel is the alt text for that panel in `manifest.json`. It is the single source
of truth: a composer reads it, it does not restate it. If the copy changes, change the
manifest and redraw; never keep a second copy in the renderer.
