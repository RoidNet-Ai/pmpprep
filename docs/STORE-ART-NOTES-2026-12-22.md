# pmpprep store art - harness notes

What has actually gone wrong building this app's capture path, so the next
person does not rediscover it. Every item below produced a run that looked
finished and was not.

## The app's own screenshot path, and why it is used
`MainActivity` exposes the launch intent's extras over a `roidnet/launch`
channel and `lib/core/debug/shot_mode.dart` seeds the app past onboarding, the
disclaimer and the first paywall, then routes to `shot_route`. Language is
`shot_locale`, theme is `shot_theme`. `debugShowCheckedModeBanner` is false, so
a debug build carries no banner. The shot mode is debug-only, which is why the
captures build is debug; `tool/store_equivalence.sh` is what makes that fair.

## A check is only as good as the screen it looks at
Three separate ways this harness reported success while looking at the wrong
screen:

1. **A fixed sleep instead of waiting for the app.** The first discovery run
   photographed the launcher's "isn't responding" dialog and called it a
   capture. The app has to own the focused window before anything is taken.
2. **A dump that is not cleared.** `adb pull` of a failed `uiautomator dump`
   leaves the previous `ui.xml` in place, so a marker can match a screen the app
   is no longer showing. Clear the device-side path too, and prefer a fresh path
   per attempt: clearing depends on remembering to clear.
3. **A splash screen is not the screen.** The debug build starts slower than the
   release build; the first comparison captured the splash and reported a 33%
   difference that was only the app still starting. Wait for a label the screen
   itself carries.

## Thresholds are not checks
The splash guard went through three versions. A contrast threshold
(standard deviation > 0.10) rejected a real dark-theme screen at 0.0908. A
brightness threshold (mean < 0.85) then rejected a real light-theme screen at
0.89. A threshold tuned until today's capture passes is not a check. The
marker poll on a fresh dump is the only one of the three that looks at the
screen.

## Compare like with like
The debug-vs-release comparison failed at 33% twice for two different reasons
before it was a fair comparison at all: once because the debug capture was the
splash, and once because the shot mode seeds `themeCode: dark` while the release
build, launched with nothing seeded, follows the device and shows light. Pass
`--es shot_theme light` for the equivalence capture.

The language chip is the one region that legitimately differs: the debug build
is seeded with `shot_locale=en` and shows English selected, the release build
shows "Device language". That region is blanked out of the pixel diff and
asserted on its own (exactly one chip is `selected="true"`, and it is the one
the seed asks for). Blanking a region without checking it is how a comparison
quietly stops covering part of the screen.

## The seeded launch is not reliable on the first try
`am start` on an activity that is already running brings it to the front and
drops the extras, so the seed does not apply and the app shows the unseeded
screen. Force-stop first, use `am start -W`, and relaunch until the chip
assertion says the seed took effect. Two of four runs came up unseeded before
this was handled.

## Screens that can never be frames
The onboarding steps carry "Pass your PMP exam on the next attempt" and "Timed
mock exams with the real passing score"; the disclaimer carries legal text and
PMI marks; the paywall carries "Free" and "Pro". All three are gates to walk
through, never frames to shoot, and the banned-token gate refuses them anyway.
