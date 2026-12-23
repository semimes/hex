#!/bin/zsh
# Builds the combined iOS keyboard branch for TestFlight on a Mac (this fork's com.semimes.hex app).
# Usage: ios/scripts/testflight-integration.sh <build-number> [--upload]
# Needs $ASC_KEY_ID, $ASC_ISSUER_ID, $ASC_KEY_PATH and $APPLE_TEAM_ID (Amp's mac_sidecar signing).
set -euo pipefail
BUILD=$1; UPLOAD=${2:-}
cd "$(dirname "$0")/.."
which xcodegen >/dev/null || brew install xcodegen
xcodegen generate -q
mkdir -p HEXMobile.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
cp Package.resolved HEXMobile.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/
RT=$(xcrun simctl list runtimes | grep -oE "com.apple.CoreSimulator.SimRuntime.iOS-27-[0-9]+" | tail -1)
SIM=$(xcrun simctl create integ com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$RT")
echo "$SIM" > /tmp/udid
echo "== simulator build"
xcodebuild build-for-testing -project HEXMobile.xcodeproj -scheme HEXMobile -destination "id=$SIM" \
  -derivedDataPath /tmp/dd CODE_SIGNING_ALLOWED=YES -quiet
echo "== targeted tests"
rm -rf /tmp/targeted.xcresult /tmp/Vox.xcarchive /tmp/export
xcodebuild test-without-building -project HEXMobile.xcodeproj -scheme HEXMobile -destination "id=$SIM" \
  -derivedDataPath /tmp/dd -resultBundlePath /tmp/targeted.xcresult \
  -only-testing:HEXMobileTests/CustomKeyboardLayoutTests -only-testing:HEXMobileTests/SettingsSearchTests \
  -only-testing:HEXMobileTests/KeyboardMacroTests 2>&1 | grep -E "Test Suite .* (passed|failed)|error:|failed \(" | tail -20
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
echo "== archive build $BUILD"
# A private Romanian diacritics list (never committed: this repository is public) replaces the
# committed one for the archive only, when $PRIVATE_RO_DIACRITICS names it.
LIST=HEXKeyboard/TypingModel/ro.diacritics
if [ -n "${PRIVATE_RO_DIACRITICS:-}" ]; then
  cp "$LIST" /tmp/ro.diacritics.committed
  trap 'cp /tmp/ro.diacritics.committed "$LIST"' EXIT
  cp "$PRIVATE_RO_DIACRITICS" "$LIST"
  echo "using the private $LIST ($(wc -c < "$LIST") bytes)"
fi
xcodebuild archive -project HEXMobile.xcodeproj -scheme HEXMobile -destination generic/platform=iOS \
  -archivePath /tmp/Vox.xcarchive CURRENT_PROJECT_VERSION="$BUILD" DEVELOPMENT_TEAM="$APPLE_TEAM_ID" "${AUTH[@]}" -quiet
if [ -n "${PRIVATE_RO_DIACRITICS:-}" ]; then cp /tmp/ro.diacritics.committed "$LIST"; trap - EXIT; fi
cat > /tmp/export.plist <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>$([ "$UPLOAD" = --upload ] && echo upload || echo export)</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$APPLE_TEAM_ID</string>
</dict></plist>
PL
echo "== export ($UPLOAD)"
xcodebuild -exportArchive -archivePath /tmp/Vox.xcarchive -exportOptionsPlist /tmp/export.plist -exportPath /tmp/export "${AUTH[@]}"
echo "== done"
