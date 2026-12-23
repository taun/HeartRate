# Heart Rate

An iPhone and iPad app that shows the heart rate from a Bluetooth chest strap: now, over time, and against a target range.
It was made for a Polar H10 and works with any strap that has the standard Bluetooth Heart Rate Service. There is no
account and it never uses the internet.

## Put it on a device

1. Run `xcodegen generate`, then open `HeartRate.xcodeproj` in Xcode.
2. Connect the iPhone or iPad, choose it at the top of the window, and press Run.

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
