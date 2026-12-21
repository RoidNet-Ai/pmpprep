# Current store art: pmpprep

Version 1.4.0+6, captured from the current app (`test/screenshot_test.dart`), composed by
`store/art/make_store_art.py`. 102 RGB PNGs: three locales, one set each.

| Surface | Folder | Per locale | Pixels |
| --- | --- | ---: | --- |
| Apple iPhone 6.9-inch | `apple/<locale>/` | 6 | 1290 x 2796 |
| Apple iPhone 6.9-inch (small) | `small/<locale>/` | 6 | 1179 x 2556 |
| Google Play phone | `play/<locale>/` | 6 | 1080 x 1920 |
| Google Play 7-inch | `play7/<locale>/` | 6 | 1200 x 1920 |
| Google Play 10-inch | `play10/<locale>/` | 6 | 1600 x 2560 |
| Play feature graphic | `play/<locale>/feature.png` | 1 | 1024 x 500 |
| Play icon | `play/<locale>/icon-512x512.png` | 1 | 512 x 512 |
| Apple header | `promotional/<locale>/header.png` | 1 | 3840 x 1646 |
| Apple search results | `promotional/<locale>/search.png` | 1 | 3840 x 2560 |

`manifest.json` lists every file with its surface, locale, dimensions, byte size and SHA-256.

## What each frame carries

Frames are the app's own screens, pasted whole at their own aspect ratio inside a phone frame,
with a headline in the set's own language. Latin digits only. No price, no free wording, no
discount, no phone number, no developer name, no claim of affiliation.

The counts in this app: 2000 questions, 400 free (100 per section across People 559,
Process 681, Business 386, Agile 374). The six frames per locale are quiz with explanation,
180-question mock, stats, practice modes, exam-style question and dark-mode quiz.

## Why six and not ten

The rule for this batch is that no image may show the word "free", including inside the app
screen. Four of this app's ten captured screens print it or would fail another rule:

| Screen | Excluded because |
| --- | --- |
| `01_home` | "400 free questions open", "1600 locked" |
| `08_dark_home` | same board, same wording |
| `09_search` | empty-state screen ("No matches") |
| `10_settings` | "Developed by RoidNet", "Request a custom mobile app", WhatsApp and website rows |

The four excluded screens are the app's own; the wording is in the app's UI, and this batch
changes no app code. Six clean screens are what remain, in all three languages.

## Capture harness

`test/screenshot_test.dart` now names Roboto (Latin) and NotoNaskh (Arabic) on the text theme
and on the filled and outlined button themes. Without that, a widget test draws every style
that names no family with the engine's box-drawing test font, which is why earlier captures had
a solid block where the primary button's label should be, in English and in Arabic. No app code
changed.

Reproduce: `flutter pub get`, `flutter test test/screenshot_test.dart --update-goldens`,
then `python3 store/art/make_store_art.py`. Nothing here was uploaded to either store.
