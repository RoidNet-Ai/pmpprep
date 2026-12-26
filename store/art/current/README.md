# Current store art

> **This folder is the set. The goldens are its input.**
>
> The composer reproduces the composed set in this folder, not the goldens. The goldens are
> captures, which are the composer's input, and they are never shipped. If the composer and this
> folder disagree, this folder is what a shopper sees and the composer is wrong. Do not treat
> `test/goldens/` as a set to be shipped, and do not regenerate this folder from goldens alone
> without checking it against what is here.
>
> Recorded 26 Dec 2026, on the owner's decision, so this does not get reopened.

1.3.0+4, captured from `0596048`. AR, EN, ES. 126 RGB PNGs.

| Path under this folder | Per locale | Pixels |
| --- | ---: | --- |
| `phone/<locale>/` | 10 | 1290 × 2796 |
| `small/<locale>/` | 10 | 1179 × 2556 |
| `tablet/<locale>/` | 10 | 2048 × 2732 |
| `play/<locale>/` | 8 screenshots | 1080 × 1920 |
| `play/<locale>/feature.png` | 1 | 1024 × 500 |
| `promotional/<locale>/header.png` | 1 | 3840 × 1646 |
| `promotional/<locale>/search.png` | 1 | 3840 × 2560 |
| `play/<locale>/icon.png` | 1 (existing app icon) | 512 × 512 |

`manifest.json` lists every image with its locale, dimensions and localized alt text. Use this folder, not legacy frames. The two promotional graphics are separate from the Apple screenshot sets.

The interface is English, Arabic and Spanish. Questions are English; explanation text displays a translation when the app has one and otherwise falls back to English. The shipped bank has 2,000 questions (559/681/386/374), 400 free, and the full mock shows 180 questions/240 minutes. Daily goal comes from actual onboarding. A populated Bookmarks view replaces Settings so no About or developer row is in the frames. In this PR, Bookmarks and Search keep the Arabic controls right-to-left and render the English question titles left-to-right. The Search field also has a visible border and inset in RTL and LTR. The recaptured tablet Bookmarks frame has 36 saved questions from the app’s current bank, using a local demo profile. The current board’s pass estimate remains visible as in the app and is explicitly labelled as an estimate rather than a prediction; no marketing headline makes a pass claim.

The screen pixels are rendered from the current Flutter app widgets and original question data, at distinct phone and iPad logical sizes. The capture test uses a local demonstration learner for progress screens, not a live account. The only outside artwork is the frame, backdrop and title. No prices or personal data are seeded into the captures. No store upload or submission was done.

