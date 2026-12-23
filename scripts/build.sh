#!/bin/sh
# Regenerates the Xcode project and builds the app, unsigned, for the iOS Simulator (Apple silicon only, which halves the build).
set -eu
cd "$(dirname "$0")/.."
xcodegen generate --quiet
DD="${TMPDIR:-/tmp}/heartrate-dd"
xcodebuild -project HeartRate.xcodeproj -scheme HeartRate -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$DD" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build -quiet
echo "Built $DD/Build/Products/Debug-iphonesimulator/HeartRate.app"
