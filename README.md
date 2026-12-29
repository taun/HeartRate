# Just Heart Rate

An iPhone and iPad app that shows the heart rate from a Bluetooth chest strap: now, over time, and against a target range.
It was made for a Polar H10 and works with any strap that has the standard Bluetooth Heart Rate Service. There is no
account and it never uses the internet.

[Get it on the App Store](https://apps.apple.com/app/just-heart-rate/id6851873204): free, in the U.S. and Canada.

## Put it on a device

1. Run `xcodegen generate`, then open `HeartRate.xcodeproj` in Xcode.
2. Connect the iPhone or iPad, choose it at the top of the window, and press Run.

## TestFlight

Once, by an Admin or the Account Holder of the developer team:

1. [Register the App ID](https://developer.apple.com/account/resources/identifiers/list): **+** › App IDs › App,
   description `Just Heart Rate`, explicit bundle ID `com.moedae.HeartRate`, no capabilities.
2. [Create the app](https://appstoreconnect.apple.com/apps): **+** › New App, iOS, that bundle ID, any SKU. The name has
   to be unique in the App Store; it is what TestFlight shows, while the Home Screen says "Just Heart Rate".

For each release:

1. Go through the checklist below on a device.
2. For a new version, raise `MARKETING_VERSION` in `project.yml`, and commit.
3. Run `scripts/testflight.sh`. It uses the account signed in to Xcode (Settings › Accounts).

**Inviting someone outside the team:** in the app's TestFlight tab, add an external group, add the build and their email
address. Apple reviews the first build of a version before they can install it. In the review notes, say that the app needs
a Bluetooth heart rate strap. They install Apple's TestFlight app and open the invitation on the device.

**A TestFlight build stops opening 90 days after it was uploaded,** so upload a new one before then.

## App Store

The texts are in [AppStore/listing.md](AppStore/listing.md). The support page, privacy policy and accessibility page are
in `docs/`, which GitHub Pages serves at https://www.taun.org/HeartRate/ once it is turned on for the `docs` folder of
`main` (the repository's Settings › Pages). Check that all three pages open before submitting: the listing links to
them, and the app to the first two. Upload the build as for TestFlight, choose it for the version in App Store Connect,
and submit it.

## Checking on a device

The Simulator has no Bluetooth, so check these with a real strap:

- [ ] Find My Monitor asks for Bluetooth, then finds the strap within a few seconds. Connect shows a heart rate.
- [ ] Closing the app and opening it again connects without asking anything.
- [ ] Taking the strap off removes the number within a few seconds, and putting it back on brings it back.
- [ ] With the screen locked for ten minutes, the graph has no gap afterward.
- [ ] With the app in the background, take the strap off, lock the phone for an hour, then exercise with it on without
      opening the app. The graph has the exercise afterward.
- [ ] Walking out of range and back reconnects by itself.
- [ ] Turning Bluetooth off says so, and turning it on again reconnects.
