# Store metadata (fastlane layout, metadata-only upload)

Two copies of the same text metadata, kept byte-identical per file:
- Root: fastlane/metadata/android/<locale>/ and fastlane/metadata/ios/<locale>/
- Here: store/fastlane/metadata/android/<locale>/ and store/fastlane/metadata/<locale>/
Locales with text metadata: en-US, ar and es-ES (Play) / ar-SA and
es-MX (Apple). Spanish metadata added 2026-12-17 with the same PMI
disclaimer and the note that questions are in English; Spanish
screenshots exist under store/fastlane/screenshots/es-MX/. Spanish
feature graphic still needs Omar's board-style image before a Spanish
Play listing upload.

Identity: PMP Board: Exam Prep 2027 / لوحة PMP لاختبار 2027. Project
board (Gantt timeline, kanban, exam-day milestone) in title, subtitle,
short description, feature graphic, icon and first screenshot.

- Play: title (30), short description (80), full description with
  emoji section markers, changelog (500).
- Apple: name (30), subtitle (30, no word repeated from the name),
  keywords (100, no spaces, no name/subtitle words), promotional text
  (170), plain description with dash bullets (no emoji), release notes.
- Every locale description ends with the PMI non-affiliation and
  original-questions disclaimer, Terms of Use (EULA)
  https://roidnet.com/links/app-terms.html, Privacy Policy
  https://roidnet.com/links/app-privacy.html and support
  info@roidnet.com. Arabic description states questions and
  explanations are in English.
- Feature graphics (1024x500, board identity) are synced in both
  metadata copies under android/<locale>/images/featureGraphic.png,
  from store/frames/google/<lang>/feature_graphic.png.
- Screenshots live only here: store/fastlane/screenshots/<locale>/
  (10 each, en-US/ar-SA/es-MX, 1170x2532); store/frames/apple/ holds
  byte-identical copies. Play uses 8 per language, Apple 10.
  Apple header/search assets are not built yet.
- Review notes: docs/store/app-review-notes.txt (distinctness first).
- Nothing here is published to a store by editing these files; upload
  only after Muhammad's APK test and his upload order.
