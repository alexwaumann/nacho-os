#!/usr/bin/env bash
# Builds Nacho OS for the App Store and uploads it to App Store Connect, where it shows up in
# TestFlight. Run from apps/mobile (README: Releasing):
#
#   bun run testflight                 regenerate ios/, archive and upload
#   bun run testflight -- --archive    regenerate ios/ and archive only (checks the build and
#                                      signing; uploads nothing)
#   bun run testflight -- --dry-run    every check and ios/ regenerated, then stop before archiving
#                                      (talks to no Apple server)
#
# Signs in as the Apple account Xcode has (Xcode > Settings > Accounts), so there is no API key to
# store. Needs:
#   - that account in team ios.appleTeamId (app.json), on the paid developer membership
#   - the app created in App Store Connect with bundle id ios.bundleIdentifier (app.json)
#   - apps/mobile/.env.production.local with the production Convex URL (README: Setup)
#
# The build number is the time in UTC (YYYYMMDDHHMM), so every upload has a new one.
#
# Environment: BUILD_NUMBER (overrides the build number), TESTFLIGHT_DIR (archive, log and export;
# default apps/mobile/build/testflight).
set -euo pipefail

MOBILE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$MOBILE_DIR"
OUT_DIR="${TESTFLIGHT_DIR:-$MOBILE_DIR/build/testflight}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
MODE="${1:-upload}"

case "$MODE" in
  upload | --archive | --dry-run) ;;
  *)
    echo "usage: bun run testflight [-- --archive | --dry-run]" >&2
    exit 2
    ;;
esac

if [[ ! "$BUILD_NUMBER" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
  echo "BUILD_NUMBER \"$BUILD_NUMBER\" must be numbers separated by dots, e.g. 202612021530." >&2
  exit 1
fi

for tool in xcodebuild pod node; do
  if ! command -v "$tool" >/dev/null; then
    echo "$tool is missing (README: Setup needs Xcode, CocoaPods and Node/Bun)." >&2
    exit 1
  fi
done

# The JS inside the build talks to the production Convex deployment. Exported so the bundling step
# in the Xcode build uses them even if a .env file says otherwise.
# shellcheck source=scripts/app-env.sh
source ./scripts/app-env.sh
export_app_env production

app_value() { node -p "require('./app.json').expo.$1 ?? ''"; }
bundle_id="$(app_value ios.bundleIdentifier)"
team="$(app_value ios.appleTeamId)"
version="$(app_value version)"
channel="$(app_value 'updates.requestHeaders["expo-channel-name"]')"

if [[ -z "$bundle_id" || -z "$team" || -z "$version" ]]; then
  echo "app.json needs expo.version, ios.bundleIdentifier and ios.appleTeamId." >&2
  exit 1
fi
if [[ "$channel" != production ]]; then
  echo "app.json's update channel is \"$channel\"; TestFlight builds must use \"production\"." >&2
  exit 1
fi

runtime="$(./scripts/fingerprint.sh)"

echo "==> Nacho OS $version ($BUILD_NUMBER), $bundle_id, team $team"
echo "    Convex $EXPO_PUBLIC_CONVEX_URL, updates channel $channel, runtime $runtime"

# A fresh ios/ from app.json, so nothing left over from a Debug or preview build ends up in it.
# EXPO_NO_GIT_STATUS: ios/ is git-ignored, so don't stop for unrelated uncommitted changes.
echo "==> Regenerating ios/ (expo prebuild --clean)"
EXPO_NO_GIT_STATUS=1 bunx expo prebuild --platform ios --clean >/dev/null

info_plist="ios/NachoOS/Info.plist"
expo_plist="ios/NachoOS/Supporting/Expo.plist"
project="ios/NachoOS.xcodeproj/project.pbxproj"

# Expo writes CFBundleVersion into Info.plist as a fixed "1" (not $(CURRENT_PROJECT_VERSION)), so
# set the build number there; CURRENT_PROJECT_VERSION is passed to xcodebuild too, for consistency.
plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$info_plist"

plist_value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true; }
if [[ "$(plist_value "$info_plist" CFBundleVersion)" != "$BUILD_NUMBER" ]]; then
  echo "Couldn't set CFBundleVersion in $info_plist." >&2
  exit 1
fi
if [[ "$(plist_value "$expo_plist" EXUpdatesRequestHeaders:expo-channel-name)" != production ]]; then
  echo "$expo_plist doesn't use the production update channel." >&2
  exit 1
fi
if ! grep -q "DEVELOPMENT_TEAM = $team;" "$project" ||
  ! grep -q "PRODUCT_BUNDLE_IDENTIFIER = $bundle_id;" "$project"; then
  echo "The generated Xcode project doesn't have team $team and bundle id $bundle_id." >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
archive="$OUT_DIR/NachoOS.xcarchive"
log="$OUT_DIR/testflight.log"
archive_cmd=(
  xcodebuild archive
  -workspace ios/NachoOS.xcworkspace
  -scheme NachoOS
  -configuration Release
  -destination 'generic/platform=iOS'
  -derivedDataPath "$OUT_DIR/DerivedData"
  -archivePath "$archive"
  -allowProvisioningUpdates
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"
)

if [[ "$MODE" == "--dry-run" ]]; then
  echo "Dry run: ios/ is ready and nothing was sent to Apple. Next it would run (in apps/mobile):"
  printf '%q ' "${archive_cmd[@]}"
  echo
  exit 0
fi

# Plain explanations for the failures that usually happen, from the xcodebuild log
explain_failure() {
  if grep -qE "No Accounts|No account for team|Your session has expired|requires a development team|Unable to log in|not signed in" "$log"; then
    echo "Xcode isn't signed in to an Apple account in team $team: Xcode > Settings > Accounts," >&2
    echo "add (or sign in again to) the account, then run this again." >&2
  elif grep -qE "Failed Registering Bundle Identifier|cannot be registered to your development team" "$log"; then
    echo "The bundle id $bundle_id belongs to another team or can't be registered. Check" >&2
    echo "Certificates, Identifiers & Profiles > Identifiers in team $team." >&2
  elif grep -qE "No profiles for|No signing certificate|doesn't include signing certificate|Provisioning profile" "$log"; then
    echo "Signing failed. Check that $bundle_id is an App ID in team $team and that the account in" >&2
    echo "Xcode > Settings > Accounts may manage certificates (Admin or App Manager)." >&2
  elif grep -qE "No suitable application records|Cannot determine the Apple ID from Bundle ID|App Store Connect.*not found|app record" "$log"; then
    echo "App Store Connect has no app with bundle id $bundle_id. Create it (My Apps > + > New" >&2
    echo "App, bundle id $bundle_id), then run this again." >&2
  elif grep -qE "bundle version must be higher|CFBundleVersion.*(already|previously)|redundant binary upload" "$log"; then
    echo "Build number $BUILD_NUMBER was already uploaded. Run again (a new minute gives a new one)." >&2
  elif grep -qE "Pre-Release Train|train.*closed|CFBundleShortVersionString.*(higher|closed)" "$log"; then
    echo "Version $version is closed for new builds. Raise \"version\" in app.json and run again." >&2
  elif grep -qiE "agreement" "$log"; then
    echo "Apple wants a new agreement accepted: App Store Connect > Business (or the developer" >&2
    echo "account page), as the Account Holder." >&2
  fi
}

rm -rf "$archive"
echo "==> Archiving (log: $log)"
if ! "${archive_cmd[@]}" >"$log" 2>&1; then
  grep -E 'error:|\*\* ARCHIVE' "$log" | tail -12 >&2 || true
  explain_failure
  echo "Archive failed (full log: $log)" >&2
  exit 1
fi

# What actually went into the archive
app="$archive/Products/Applications/NachoOS.app"
built_version="$(plist_value "$app/Info.plist" CFBundleVersion)"
built_id="$(plist_value "$app/Info.plist" CFBundleIdentifier)"
if [[ "$built_version" != "$BUILD_NUMBER" || "$built_id" != "$bundle_id" ]]; then
  echo "The archive has $built_id build $built_version, expected $bundle_id build $BUILD_NUMBER." >&2
  exit 1
fi
if ! grep -qa "$EXPO_PUBLIC_CONVEX_URL" "$app/main.jsbundle"; then
  echo "The archived JS doesn't contain $EXPO_PUBLIC_CONVEX_URL; not uploading it." >&2
  exit 1
fi
echo "    Archived $built_id $version ($built_version), JS uses $EXPO_PUBLIC_CONVEX_URL"

if [[ "$MODE" == "--archive" ]]; then
  echo "Archived to $archive. Nothing was uploaded."
  exit 0
fi

options="$OUT_DIR/ExportOptions.plist"
cat >"$options" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>upload</string>
	<key>teamID</key>
	<string>$team</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
EOF

echo "==> Uploading to App Store Connect"
rm -rf "$OUT_DIR/export"
if ! xcodebuild -exportArchive \
  -archivePath "$archive" \
  -exportOptionsPlist "$options" \
  -exportPath "$OUT_DIR/export" \
  -allowProvisioningUpdates >>"$log" 2>&1; then
  grep -E 'error:|Error Domain|\*\* EXPORT' "$log" | tail -12 >&2 || true
  explain_failure
  echo "Upload failed (full log: $log)" >&2
  exit 1
fi

echo "Uploaded Nacho OS $version ($BUILD_NUMBER). It shows up in TestFlight once Apple has processed"
echo "it, usually within 15 minutes. TestFlight builds expire after 90 days."
