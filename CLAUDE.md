# CLAUDE.md

Just Heart Rate is an iPhone and iPad app (iOS 17 and later) made for one older person. It connects to his Polar H10
chest strap and shows his heart rate now, his heart rate over time, and whether it is within his target.

The app's name is "Just Heart Rate" in everything a person sees. The code, the target, the bundle ID and the repository
stay `HeartRate`.

## Principles

- **Simple enough to use alone.** One main screen, large text, plain words. A new feature has to earn its place.
- **No account, no internet, no networking code.** Everything stays in the app's own storage.
- **No dependencies.** The H10 offers the standard Bluetooth Heart Rate Service, so Core Bluetooth is enough. Polar's SDK
  is only needed for its ECG and accelerometer.
- **Status is a word and a symbol, never only a color.**
- **Not a medical device.** The app shows numbers against a target he chose. It never advises or diagnoses.

## Structure

- `Packages/HeartRateKit`: everything that can be tested without a device, with Swift Testing: reading the strap's packets,
  the target, the history files, the graph's points and scale, moving through time.
- `App/`: the SwiftUI app. `HeartRateMonitor` is the Bluetooth connection, `AppModel` what the app knows, and
  `SampleLaunch` the sample data for the Simulator, which has no Bluetooth.
- `docs/`: the public support page, privacy policy and accessibility page (`accessibility.html`), which GitHub Pages serves
  at https://www.taun.org/HeartRate/. Keep the policy true when the app changes what it stores or does, and the
  accessibility page true when a change affects what it says.
- `AppStore/listing.md`: what goes in each field of the App Store listing.
- `project.yml` is the XcodeGen spec. `HeartRate.xcodeproj` and `App/Info.plist` are generated and not committed.

## Commands

```
scripts/test.sh                  # HeartRateKit's tests
scripts/build.sh                 # generate the project and build for the Simulator
scripts/testflight.sh            # archive and upload to TestFlight (--check: only archive; README.md › TestFlight)
swift scripts/make-icon.swift    # draw the app icon again
python3 -I Tools/hig-text/hig-text.py PAGE…   # HIG pages as text, e.g. charts
xcrun simctl launch <udid> com.moedae.HeartRate -sample reading   # a debug build with sample data
```

The sample states are the cases of `SampleLaunch`. Bluetooth itself can only be checked on a real iPhone with a real strap
(README.md › Checking on a device).

## Guidelines

Follow these when writing, and review against them:

- **Usability:** `.claude/skills/usability-review`, from the Nielsen Norman Group's ten heuristics.
- **Apple's Human Interface Guidelines:** read the pages that bear on a screen before changing it, and choose each control
  from them.
- **Swift:** the [API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/), Swift 6 with full
  concurrency checking.

## Reviewing a change

1. Run `scripts/test.sh` and `scripts/build.sh`, and commit.
2. Run `diff-reviewer` and `consistency-reviewer` in parallel on the range, with `hig-reviewer` and `usability-reviewer`
   when a screen changes, given screenshots.
3. Check every finding against the code before acting on it. Fix the real ones, with a test where the fix is logic.
4. Run `diff-reviewer` on the fixes, then `fresh-reviewer` last, given only the range.
