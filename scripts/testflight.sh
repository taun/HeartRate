#!/bin/bash
# Archives the app and uploads it to TestFlight (README.md › TestFlight). It signs with the account that is signed in to
# Xcode, or with an App Store Connect API key when ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH are set.
# Usage: scripts/testflight.sh [--check]
#   --check        only archive, unsigned, to see that it works; uploads nothing
#   BUILD_NUMBER   optional; defaults to the UTC time, so each upload is higher than the last
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${TMPDIR:-/tmp}/heartrate-testflight"
ARCHIVE="$OUT/HeartRate.xcarchive"
BUILD="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
TEAM=$(sed -n 's/^ *DEVELOPMENT_TEAM: *//p' project.yml)
VERSION=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml)

case "${1:-}" in
  "") SIGNING=(-allowProvisioningUpdates) ;;
  --check) SIGNING=(CODE_SIGNING_ALLOWED=NO) ;;
  *) echo "Unknown option $1 (use --check to archive without uploading)" >&2; exit 1 ;;
esac
if [ -z "${1:-}" ]; then
  if [ -n "$(git status --porcelain)" ]; then
    echo "Commit the changes first, so that the build can be found again in the history." >&2
    exit 1
  fi
  if [ -n "${ASC_KEY_ID:-}" ]; then
    SIGNING+=(-authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "${ASC_ISSUER_ID:?set ASC_ISSUER_ID}"
      -authenticationKeyPath "${ASC_KEY_PATH:?set ASC_KEY_PATH}")
  fi
fi

mkdir -p "$OUT"
find "$OUT" -mindepth 1 -delete
xcodegen generate --quiet
echo "== Archiving Just Heart Rate $VERSION ($BUILD)"
xcodebuild archive -project HeartRate.xcodeproj -scheme HeartRate -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" -quiet CURRENT_PROJECT_VERSION="$BUILD" "${SIGNING[@]}"
if [ "${1:-}" = --check ]; then
  echo "Archived $VERSION ($BUILD), unsigned. Nothing was uploaded."
  exit 0
fi

cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>teamID</key><string>$TEAM</string>
	<key>signingStyle</key><string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
EOF
echo "== Uploading to App Store Connect"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT/ExportOptions.plist" \
  -exportPath "$OUT/export" "${SIGNING[@]}"
echo "Uploaded $VERSION ($BUILD). It appears in TestFlight once App Store Connect has processed it."
